extends RefCounted
## Sends this player's display name choice to the server (PUT /v1/profile/name)
## and records the answer in DisplayNames. One send at a time; a choice made
## while one is out goes as soon as it returns. A send that fails for the
## network or a server pause stays pending and goes again on flush().
const DisplayNames = preload("res://services/display_names.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Presence = preload("res://services/friend_presence.gd")
const Typed = preload("res://services/typed_values.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const Items = preload("res://services/items.gd")
const PATH := "/v1/profile/name"
## How long Save waits for the server before it closes and sends later.
const SAVE_WAIT_MS := 2000
## Codes that refuse the name itself. Any other failure is sent again later.
## pollen_short and name_change_price come only while the shop is on: the change costs Pollen
## (backend src/pollen/name-price.ts) and the balance is short, or the price is not the one sent.
const REFUSALS := ["invalid_display_name", "display_name_refused", "display_name_limited", "display_name_locked", "pollen_short", "name_change_price", "items_short", "items_disabled"]

## A send came back: {"ok", "code"} as DisplayNames recorded it.
signal settled(answer: Dictionary)

var names: RefCounted
var _api: Node
## () -> {server, owner} of the signed-in player, or {} (Main's _names_scope).
var _scope: Callable
var _transport: Callable
var _sending := false
## The wait line of the last refusal that had one ("" otherwise), for a card that closed.
var last_line := ""
## The name change price the prompt showed for a choice, by its revision. A send carries the price
## shown for its own choice, or 0, so it never pays a price the player did not see.
var _shown := {}
## The same for name tags (services/items.gd): the count the prompt showed, by revision.
var _shown_tags := {}

## transport(method, path, body) -> response, for tests; else the API's queue.
func _init(api: Node, scope_source: Callable, transport: Callable = Callable(), store: RefCounted = null) -> void:
	_api = api
	_scope = scope_source
	_transport = transport
	names = store if store != null else DisplayNames.shared()

## {server, owner} of the signed-in player while the server shows names, or {}:
## with names off nothing is sent (a send would only spend a request on a 503).
func scope() -> Dictionary:
	var value: Variant = _scope.call() if _scope.is_valid() else null
	if not value is Dictionary or value.is_empty() or not Presence.valid_id(value.get("owner")): return {}
	return value if names.enabled(str(value.server), str(value.owner)) else {}

func sending() -> bool:
	return _sending

## Sends the pending choice and waits at most wait_ms for the answer.
## {"done": true, "ok", "code"} once the server answered, else {"done": false}
## (still out, or kept to send later).
func send(wait_ms: int = SAVE_WAIT_MS) -> Dictionary:
	var context := scope()
	if context.is_empty(): return {"done": false}
	var mine: Dictionary = names.own(context.server, context.owner)
	if mine.state != DisplayNames.PENDING: return {"done": true, "ok": mine.state == DisplayNames.SYNCED, "code": str(mine.code)}
	if not _sending: _start(context)
	var tree := _api.get_tree() if is_instance_valid(_api) and _api.is_inside_tree() else null
	var deadline := Time.get_ticks_msec() + wait_ms
	while _sending and tree != null and Time.get_ticks_msec() < deadline: await tree.process_frame
	var now: Dictionary = names.own(context.server, context.owner)
	if int(now.revision) != int(mine.revision) or now.state == DisplayNames.PENDING: return {"done": false}
	return {"done": true, "ok": now.state == DisplayNames.SYNCED, "code": str(now.code), "text": last_line if now.state == DisplayNames.REFUSED else ""}

## The price the prompt showed beside Save for the choice at `revision`.
func note_shown_price(revision: int, price: int) -> void:
	_shown = {revision: maxi(0, price)}

## The name tags the prompt showed beside Save for the choice at `revision` (0 for none).
func note_shown_tags(revision: int, tags: int) -> void:
	_shown_tags = {revision: maxi(0, tags)}

## Sends a choice still waiting, without waiting for it (after a friends read).
func flush() -> void:
	var context := scope()
	if context.is_empty() or _sending: return
	if names.own(context.server, context.owner).state == DisplayNames.PENDING: _start(context)

func _start(context: Dictionary) -> void:
	_sending = true
	var mine: Dictionary = names.own(context.server, context.owner)
	var revision := int(mine.revision)
	var body := {"schema_version": 1, "display_name": null if mine.choice == "anonymous" else str(mine.name), "revision": revision}
	# While the shop is on, a name carries the change price shown beside Save for this choice (0 when
	# none was shown), so the server refuses rather than charges a price the player never saw.
	# Where a name costs a name tag instead, the count shown goes, the same way.
	if mine.choice != "anonymous" and Items.shared().enabled(str(context.server), str(context.owner)): body["name_tags"] = int(_shown_tags.get(revision, 0))
	elif mine.choice != "anonymous" and Wardrobe.shared().shop(str(context.server), str(context.owner)): body["pollen_price"] = int(_shown.get(revision, 0))
	var response: Dictionary = await _request(body)
	_sending = false
	if scope() != context: return
	var code := str(response.get("code", ""))
	var answer := {}
	var data: Variant = response.get("data")
	if response.get("ok", false) and data is Dictionary and Typed.equal(data.get("schema_version"), 1) and (data.get("display_name") == null or DisplayNames.valid_own(data.get("display_name"))):
		answer = {"ok": true, "display_name": data.get("display_name")}
	elif not response.get("ok", false) and code in REFUSALS:
		answer = {"ok": false, "code": code}
	elif not response.get("ok", false) and (code.ends_with("rate_limited") or int(response.get("status", 0)) == 429):
		# A rate limit ends the send: the choice is not saved, so the chip says so instead of "Not sent yet".
		answer = {"ok": false, "code": "rate_limited"}
	if not answer.is_empty():
		names.settle(context.server, context.owner, revision, answer)
		var line := ""
		# A wait says how long, in the shared words (the server's own wait for the name changes).
		if not answer.ok and answer.code in ["rate_limited", "display_name_limited"]:
			line = RoomsApi.error_message(code if not code.is_empty() else "rate_limited", HTTPClient.METHOD_PUT, PATH, int(response.get("status", 429)), int(response.get("retry_after_ms", 0)))
		last_line = line
		settled.emit({"ok": answer.ok, "code": answer.code if not answer.ok else "", "text": line})
	# A newer choice made while this one was out goes now.
	var latest: Dictionary = names.own(context.server, context.owner)
	if latest.state == DisplayNames.PENDING and int(latest.revision) != revision: _start(context)

func _request(body: Dictionary) -> Dictionary:
	if _transport.is_valid(): return await _transport.call(HTTPClient.METHOD_PUT, PATH, body)
	return await _api.request_json(HTTPClient.METHOD_PUT, PATH, body)
