extends RefCounted
const PlayerCopy = preload("res://presentation/player_copy.gd")
## Authenticated, explicit safety operations. No timer-triggered POSTs.
const Store = preload("res://services/safety_store.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Typed = preload("res://services/typed_values.gd")
const DisplayNames = preload("res://services/display_names.gd")
const TypedChatKeep = preload("res://services/typed_chat_keep.gd")
## The community rules' first version. The server names the current one in its config
## (/v1/safety/config): it moves on when the rules change (public duels add theirs), and
## this phone accepts whichever dated version the server asks for.
const TERMS_VERSION := "2026-09-16"
const PATHS := ["/privacy", "/account-deletion", "/community-rules"]
var busy := false
var last_error := ""
var last_code := ""
## Whether sending again can help after the last failure (false for a refusal that stays a refusal).
var retry_helps := true
var terms_accepted := false
var config: Dictionary = {}
## Strangers this player blocked from public duels: [{handle, label}], never an id (the server keeps those).
var duel_blocks: Array = []
var _api: Node
var _identity: Callable
var _transport: Callable
var _context_factory: RefCounted
var _store: RefCounted
var _owner := ""
var _binding: Dictionary = {}
var _state: Dictionary = {}
var _generation := 0

func _init(api: Node, identity: Callable, store: RefCounted = null, transport: Callable = Callable(), context_factory: RefCounted = null) -> void:
	_api = api
	_identity = identity
	_store = Store.new() if store == null else store
	_transport = transport
	_context_factory = context_factory

func invalidate() -> void:
	_generation += 1
	busy = false
	_binding = {}
	_owner = ""
	_state = {}
	terms_accepted = false
	config = {}

func _context() -> Dictionary:
	var value: Variant = _identity.call() if _identity.is_valid() else null
	if not value is Dictionary or value.get("ready") != true or not Store.id(value.get("player_id")): return {}
	var result: Dictionary = value.duplicate(true)
	if is_instance_valid(_api):
		if _api.player_id != value.player_id or _api.device_token.is_empty(): return {}
		result["credential_hash"] = str(_api.device_token).sha256_text()
	return result

func _bound() -> bool:
	var value := _context()
	if value.is_empty(): return _fail("identity_changed")
	if value != _binding:
		invalidate()
		_binding = value
		_owner = value.player_id
	var loaded: Dictionary = _store.read(_owner)
	if not loaded.get("ok", false): return _fail("safety_storage_unavailable")
	_state = loaded.value.duplicate(true)
	return true

func _same(generation: int) -> bool:
	return generation == _generation and not _binding.is_empty() and _context() == _binding

func _begin() -> int:
	if busy: _fail("request_busy"); return -1
	if not _bound(): return -1
	busy = true
	last_error = ""
	last_code = ""
	retry_helps = true
	return _generation

func _finish(generation: int, result: bool) -> bool:
	if not _same(generation): return _fail("identity_changed")
	busy = false
	return result

func _persist(value: Dictionary) -> bool:
	if _context() != _binding: return _fail("identity_changed")
	if Typed.same(value, _state): return true
	if not _store.write(_owner, value, _state): return _fail("safety_storage_unavailable")
	_state = value.duplicate(true)
	# A blocked player's typed lines leave this phone's replay copies too.
	TypedChatKeep.drop_blocked(_owner, _state.get("blocked_players", []), _state.get("blocked_rooms", {}))
	return true

func _net(generation: int, method: int, path: String, body: Dictionary = {}) -> Dictionary:
	if not _same(generation): return {}
	var context: RefCounted
	# The established wire family for chapter rooms is "relay". Account receipt
	# recovery deliberately bypasses room classification, even after deletion.
	if _context_factory != null and method == HTTPClient.METHOD_POST and path in ["/v1/safety/block", "/v1/safety/report"] and body.get("room_family") == "relay":
		if not _context_factory.has_method("current") or not _context_factory.current() or not _context_factory.has_method("for_room"):
			return _context_hold()
		var resolved: Variant = _context_factory.for_room(str(body.get("room_id", "")), "safety")
		context = resolved if resolved is RefCounted else null
		if context == null or not context.has_method("request") or not context.has_method("current") or not context.current(): return _context_hold()
	var response: Variant
	if context != null:
		var envelope := {"owner_player_id": _owner, "identity_epoch": int(_binding.get("epoch", -1)), "method": method, "path": path, "body": body.duplicate(true)}
		response = await context.request(envelope)
	else:
		response = await _transport.call(method, path, body.duplicate(true)) if _transport.is_valid() else await _api.request_json(method, path, body, _same.bind(generation))
	if not _same(generation): return {}
	if context != null and not context.current(): return _context_hold()
	if not response is Dictionary: _fail("unsupported_safety_response"); return {}
	if response.get("ignored", false): return _context_hold()
	if response.get("ok", false) != true:
		_fail(str(response.get("code", "safety_unavailable")), response)
	return response

func _context_hold() -> Dictionary:
	_fail("safety_unavailable")
	return {"ok": false, "ignored": true, "status": 0, "code": "campaign_context_changed"}

func public_url(path: String) -> String:
	if path not in PATHS or not is_instance_valid(_api): return ""
	var base := str(_api.base_url).trim_suffix("/")
	return base + path if base.begins_with("https://") else ""

func open_public(path: String) -> bool:
	var url := public_url(path)
	return not url.is_empty() and OS.shell_open(url) == OK

## A rules version as the server names one: a date, YYYY-MM-DD.
static func valid_version(value: Variant) -> bool:
	return value is String and value.length() == 10 and RegEx.create_from_string("^\\d{4}-\\d{2}-\\d{2}$").search(value) != null

static func valid_config(value: Variant) -> bool:
	return value is Dictionary and value.size() == 6 and Typed.equal(value.get("schema_version"), 1) and value.get("enforced") is bool and valid_version(value.get("terms_version")) and Typed.equal(value.get("privacy_path"), "/privacy") and Typed.equal(value.get("deletion_path"), "/account-deletion") and Typed.equal(value.get("rules_path"), "/community-rules")

static func valid_terms(value: Variant, version: Variant = null) -> bool:
	return value is Dictionary and value.size() == 4 and Typed.equal(value.get("schema_version"), 1) and valid_version(value.get("terms_version")) and (version == null or Typed.equal(value.get("terms_version"), version)) and value.get("accepted") is bool and value.has("accepted_at") and ((value.accepted_at is String and value.accepted_at.length() >= 20 and value.accepted_at.length() <= 40) if value.accepted else value.accepted_at == null)

func check_terms() -> bool:
	var ticket := _begin()
	if ticket < 0: return false
	terms_accepted = false
	config = {}
	var response := await _net(ticket, HTTPClient.METHOD_GET, "/v1/safety/config")
	if not _same(ticket): return _fail("identity_changed")
	if not response.get("ok", false): return _finish(ticket, false)
	if not valid_config(response.get("data")): return _finish(ticket, _fail("unsupported_safety_response"))
	config = response.data.duplicate(true)
	response = await _net(ticket, HTTPClient.METHOD_GET, "/v1/safety/terms")
	if not _same(ticket): return _fail("identity_changed")
	if not response.get("ok", false): return _finish(ticket, false)
	if not valid_terms(response.get("data"), config.terms_version): return _finish(ticket, _fail("unsupported_safety_response"))
	terms_accepted = response.data.accepted
	return _finish(ticket, true)

func accept_rules() -> bool:
	# This is called only by the explicit acceptance button after showing rules, and by public duels'
	# ask_rules when the server already holds this acceptance (a repeat it keeps, for the lobby's copy).
	if not valid_config(config): return _fail("safety_unavailable")
	var ticket := _begin()
	if ticket < 0: return false
	if not valid_config(config): return _finish(ticket, _fail("safety_unavailable"))
	var response := await _net(ticket, HTTPClient.METHOD_POST, "/v1/safety/terms", {"schema_version": 1, "terms_version": config.terms_version})
	if not _same(ticket): return _fail("identity_changed")
	if not response.get("ok", false): return _finish(ticket, false)
	if not valid_terms(response.get("data"), config.terms_version) or not response.data.accepted: return _finish(ticket, _fail("unsupported_safety_response"))
	terms_accepted = true
	return _finish(ticket, true)

func blocked_players() -> Array:
	return _state.get("blocked_players", []).duplicate() if _bound() else []

func pending_report() -> Dictionary:
	return _state.get("pending", {}).duplicate(true) if _bound() else {}

func partner_allowed(family: String, room: String, peer: String = "") -> bool:
	return _bound() and _store.partner_allowed(_owner, family, room, peer)

static func valid_room(room: Dictionary) -> bool:
	return room.get("room_family") in ["legacy", "relay"] and Store.id(room.get("room_id")) and Store.id(room.get("peer_id"))

func refresh_blocks() -> bool:
	var ticket := _begin()
	if ticket < 0: return false
	var response := await _net(ticket, HTTPClient.METHOD_GET, "/v1/safety/blocks")
	if not _same(ticket): return _fail("identity_changed")
	if not response.get("ok", false): return _finish(ticket, false)
	var value: Variant = response.get("data")
	if not value is Dictionary or value.size() != (3 if value.has("duel_blocks") else 2) or not Typed.equal(value.get("schema_version"), 1) or not value.get("blocked_players") is Array or value.blocked_players.size() > 128: return _finish(ticket, _fail("unsupported_safety_response"))
	var strangers: Variant = valid_duel_blocks(value.get("duel_blocks", []))
	if strangers == null: return _finish(ticket, _fail("unsupported_safety_response"))
	duel_blocks = strangers
	var next := _state.duplicate(true)
	next.blocked_players = value.blocked_players.duplicate()
	for key: String in next.blocked_rooms.keys():
		if next.blocked_rooms[key] not in next.blocked_players: next.blocked_rooms.erase(key)
	if not Store.valid(next, _owner): return _finish(ticket, _fail("unsupported_safety_response"))
	var saved := _persist(next)
	if saved:
		for key: String in Store.suppressed_rooms.keys():
			if key.begins_with(_owner + ":") and Store.suppressed_rooms[key] not in next.blocked_players: Store.suppressed_rooms.erase(key)
	return _finish(ticket, saved)

func block(room: Dictionary) -> bool:
	if not valid_room(room): return _fail("invalid_safety_target")
	var ticket := _begin()
	if ticket < 0: return false
	if room.peer_id == _owner: return _finish(ticket, _fail("invalid_safety_target"))
	var response := await _net(ticket, HTTPClient.METHOD_POST, "/v1/safety/block", {"schema_version": 1, "room_family": room.room_family, "room_id": room.room_id})
	if not _same(ticket): return _fail("identity_changed")
	if not response.get("ok", false): return _finish(ticket, false)
	var value: Variant = response.get("data")
	if not value is Dictionary or value.size() != 3 or not Typed.equal(value.get("schema_version"), 1) or not Typed.equal(value.get("blocked"), true) or not Typed.equal(value.get("player_id"), room.peer_id): return _finish(ticket, _fail("unsupported_safety_response"))
	Store.suppressed_rooms[_owner + ":" + room.room_family + ":" + room.room_id] = room.peer_id
	var next := _state.duplicate(true)
	if room.peer_id not in next.blocked_players: next.blocked_players.append(room.peer_id)
	next.blocked_rooms[room.room_family + ":" + room.room_id] = room.peer_id
	# A blocked player's chosen name is no longer kept on this phone.
	DisplayNames.shared().forget(str(_api.base_url) if is_instance_valid(_api) else "", _owner, room.peer_id)
	return _finish(ticket, _persist(next))

## Blocks a player on the Friends list (a friend, or a request either way) by that
## row, with no shared room. The server also takes the row off both lists.
func block_friend(row: Dictionary) -> bool:
	var peer: Variant = row.get("player_id")
	if not Store.id(peer) or not Store.id(row.get("request_id")): return _fail("invalid_safety_target")
	var ticket := _begin()
	if ticket < 0: return false
	if peer == _owner: return _finish(ticket, _fail("invalid_safety_target"))
	var response := await _net(ticket, HTTPClient.METHOD_POST, "/v1/safety/blocks/" + str(peer), {"schema_version": 1, "request_id": row.request_id})
	if not _same(ticket): return _fail("identity_changed")
	if not response.get("ok", false): return _finish(ticket, false)
	var value: Variant = response.get("data")
	if not value is Dictionary or value.size() != 3 or not Typed.equal(value.get("schema_version"), 1) or not Typed.equal(value.get("blocked"), true) or not Typed.equal(value.get("player_id"), peer): return _finish(ticket, _fail("unsupported_safety_response"))
	var next := _state.duplicate(true)
	if peer not in next.blocked_players: next.blocked_players.append(peer)
	# A blocked player's chosen name is no longer kept on this phone.
	DisplayNames.shared().forget(str(_api.base_url) if is_instance_valid(_api) else "", _owner, str(peer))
	return _finish(ticket, _persist(next))

func unblock(player: String) -> bool:
	if not Store.id(player): return _fail("invalid_safety_target")
	var ticket := _begin()
	if ticket < 0: return false
	var response := await _net(ticket, HTTPClient.METHOD_DELETE, "/v1/safety/blocks/" + player)
	if not _same(ticket): return _fail("identity_changed")
	if not response.get("ok", false): return _finish(ticket, false)
	var value: Variant = response.get("data")
	if not value is Dictionary or value.size() != 3 or not Typed.equal(value.get("schema_version"), 1) or not Typed.equal(value.get("blocked"), false) or not Typed.equal(value.get("player_id"), player): return _finish(ticket, _fail("unsupported_safety_response"))
	var next := _state.duplicate(true)
	next.blocked_players.erase(player)
	var cleared: Array[String] = []
	for key: String in next.blocked_rooms.keys():
		if next.blocked_rooms[key] == player:
			cleared.append(_owner + ":" + key)
			next.blocked_rooms.erase(key)
	var saved := _persist(next)
	if saved:
		for key: String in cleared: Store.suppressed_rooms.erase(key)
	return _finish(ticket, saved)

## Undoes a public duel block by its handle (the server never sends the player's id).
func unblock_duel(handle: String) -> bool:
	if not _handle(handle): return _fail("invalid_safety_target")
	var ticket := _begin()
	if ticket < 0: return false
	var response := await _net(ticket, HTTPClient.METHOD_DELETE, "/v1/safety/blocks/duel/" + handle)
	if not _same(ticket): return _fail("identity_changed")
	if not response.get("ok", false): return _finish(ticket, false)
	var value: Variant = response.get("data")
	if not value is Dictionary or not Typed.equal(value.get("blocked"), false): return _finish(ticket, _fail("unsupported_safety_response"))
	duel_blocks = duel_blocks.filter(func(item: Dictionary) -> bool: return item.handle != handle)
	return _finish(ticket, true)

## A blocks reply's `duel_blocks` as kept ([{handle, label}]), or null when it is not one.
static func valid_duel_blocks(value: Variant) -> Variant:
	if not value is Array or value.size() > 128: return null
	var kept: Array = []
	for item: Variant in value:
		if not item is Dictionary or not _handle(item.get("handle")): return null
		var label: Variant = item.get("label")
		if label != null and (not label is String or label.length() > 40): return null
		kept.append({"handle": item.handle, "label": str(label) if label != null else ""})
	return kept

static func _handle(value: Variant) -> bool:
	return value is String and value.length() >= 8 and value.length() <= 64 and RegEx.create_from_string("^[A-Za-z0-9_-]+$").search(value) != null

func report(room: Dictionary, reason: String, photo: Variant = null) -> bool:
	if not valid_room(room): return _fail("invalid_safety_target")
	var ticket := _begin()
	if ticket < 0: return false
	if not _state.pending.is_empty(): return _finish(ticket, _fail("pending_report"))
	var body := {"schema_version": 1, "idempotency_key": RoomsApi.new_key(), "room_family": room.room_family, "room_id": room.room_id, "reason": reason, "photo": photo.duplicate(true) if photo is Dictionary else photo}
	if not Store.valid_report(body): return _finish(ticket, _fail("invalid_safety_target"))
	var next := _state.duplicate(true)
	next.pending = body
	if not _persist(next): return _finish(ticket, false)
	return await _send_report(ticket, body)

## Reports a friend (or one removed in the last 30 days) from outside a room, with the same reasons, key, saved
## report and retries as a room report; no photo. Needs the server's `friend_report_version` 1 (profiles page).
func report_friend(peer_id: String, reason: String) -> bool:
	if not Store.id(peer_id) or peer_id == _owner: return _fail("invalid_safety_target")
	var ticket := _begin()
	if ticket < 0: return false
	if not _state.pending.is_empty(): return _finish(ticket, _fail("pending_report"))
	var body := {"schema_version": 1, "idempotency_key": RoomsApi.new_key(), "room_family": "friend", "room_id": peer_id, "reason": reason, "photo": null}
	if not Store.valid_report(body): return _finish(ticket, _fail("invalid_safety_target"))
	var next := _state.duplicate(true)
	next.pending = body
	if not _persist(next): return _finish(ticket, false)
	return await _send_report(ticket, body)

## Reports the stranger in `seat` of a public duel the player sat in (the server resolves the seat to the player and never
## names them), with the same reasons, key, saved report and retries. Needs the server's `seat_report_version` 1.
func report_seat(board: String, duel_id: String, seat: int, reason: String) -> bool:
	var ticket := _begin()
	if ticket < 0: return false
	if not _state.pending.is_empty(): return _finish(ticket, _fail("pending_report"))
	var body := {"schema_version": 1, "idempotency_key": RoomsApi.new_key(), "room_family": "duel", "room_id": duel_id.substr(0, 22), "reason": reason, "photo": null, "duel": {"board": board, "duel_id": duel_id, "seat": seat}}
	if not Store.valid_report(body): return _finish(ticket, _fail("invalid_safety_target"))
	var next := _state.duplicate(true)
	next.pending = body
	if not _persist(next): return _finish(ticket, false)
	return await _send_report(ticket, body)

func retry_report() -> bool:
	var ticket := _begin()
	if ticket < 0: return false
	if _state.pending.is_empty(): return _finish(ticket, _fail("no_pending_report"))
	return await _send_report(ticket, _state.pending.duplicate(true))

func _send_report(ticket: int, body: Dictionary) -> bool:
	var response := await _net(ticket, HTTPClient.METHOD_POST, "/v1/safety/report", body)
	if not _same(ticket): return _fail("identity_changed")
	if not response.get("ok", false):
		# The daily limits (per reporter, per player, per room) are final for today: the saved report goes, so Report
		# is open again later. A full inbox keeps it saved to send again.
		# So is a by-id report the server refuses for no recent match (report_needs_match).
		if last_code in ["report_rate_limited", "report_needs_match"] and Typed.same(_state.pending, body):
			var next := _state.duplicate(true)
			next.pending = {}
			_persist(next)
		return _finish(ticket, false)
	return _finish(ticket, _accept_receipt(response.get("data"), body))

func check_report() -> bool:
	var ticket := _begin()
	if ticket < 0: return false
	if _state.pending.is_empty(): return _finish(ticket, _fail("no_pending_report"))
	var body: Dictionary = _state.pending.duplicate(true)
	var response := await _net(ticket, HTTPClient.METHOD_GET, "/v1/safety/reports/" + str(body.idempotency_key))
	if not _same(ticket): return _fail("identity_changed")
	if not response.get("ok", false): return _finish(ticket, false)
	return _finish(ticket, _accept_receipt(response.get("data"), body))

func _accept_receipt(value: Variant, body: Dictionary) -> bool:
	var material := body.duplicate(true)
	material.merge({"operation": "safety_report", "reporter_id": _owner})
	if not Store.valid_receipt(value) or value.request_hash != Canonical.digest(material) or value.report_id != (_owner + ":" + str(body.idempotency_key)).sha256_text() or not Typed.same(_state.pending, body): return _fail("unsupported_safety_response")
	var next := _state.duplicate(true)
	next.pending = {}
	next.receipt = value.duplicate(true)
	return _persist(next)

func clear_pending_report() -> bool:
	if busy: return _fail("request_busy")
	if not _bound(): return _fail("identity_changed")
	var next := _state.duplicate(true)
	next.pending = {}
	return _persist(next) # Explicit local discard; does not retract a sent report.

## Says why a request failed. Codes only this phone makes keep their own line; every server code
## (and an outage or no answer) gets the shared line (RoomsApi.error_message), wait included.
func _fail(code: String, response: Dictionary = {}) -> bool:
	last_code = code
	retry_helps = RoomsApi.result_retry_helps(response) if not response.is_empty() else true
	var messages := {"identity_changed": PlayerCopy.SAFETY_CLIENT_E8DBB96C75E9, "safety_storage_unavailable": PlayerCopy.SAFETY_CLIENT_E5B7BFAD0236, "pending_report": PlayerCopy.SAFETY_CLIENT_AA344A075EF9, "no_pending_report": PlayerCopy.SAFETY_CLIENT_A6DED400422A, "invalid_safety_target": PlayerCopy.photo_words(PlayerCopy.SAFETY_CLIENT_C1E9BD8057C5, PlayerCopy.SAFETY_CLIENT_C1E9BD8057C5_NO_PHOTOS), "player_blocked": PlayerCopy.SAFETY_CLIENT_1F309E690A7E, "terms_acceptance_required": PlayerCopy.photo_words(PlayerCopy.SAFETY_CLIENT_8C5AB045FF64, PlayerCopy.SAFETY_CLIENT_8C5AB045FF64_NO_PHOTOS), "report_inbox_full": PlayerCopy.SAFETY_CLIENT_BF0E05CF44A2, "report_needs_match": PlayerCopy.PROFILE_REPORT_NEEDS_MATCH, "unsupported_safety_response": PlayerCopy.SAFETY_CLIENT_7B9885626C58}
	if messages.has(code): last_error = str(messages[code])
	elif response.is_empty(): last_error = PlayerCopy.SAFETY_CLIENT_C000D9B0CCAE if code == "safety_unavailable" else RoomsApi.error_message(code)
	else: last_error = RoomsApi.error_message(code, HTTPClient.METHOD_GET, "", int(response.get("status", 0)), int(response.get("retry_after_ms", 0)))
	return false
