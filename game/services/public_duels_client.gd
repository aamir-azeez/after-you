extends RefCounted
## Public duels' own requests (backend src/duels public routes), through the
## app's one request queue (services/rooms_api.gd request_json). Duels come from
## the match queue; these are what a public duel needs:
## - set_on(): the player's Public duels switch, kept through the duels client.
## - block(), report(), befriend(): a stranger is named by seat only; the
##   server finds the player, so no id ever reaches this phone. A report carries
##   the idempotency key of the attempt (the caller keeps it), so a lost answer
##   never reports twice.
## Every answer is checked before it is used.
const Typed = preload("res://services/typed_values.gd")
const PREFIX := "/v1/duels/public"
const REASONS := ["sexual_content", "child_safety", "harassment", "hate", "privacy", "other"]

var _api: Node
## The duels client that keeps the switch and the warning (services/duels_client.gd).
var duels: RefCounted

func _init(api: Node, duels_client: RefCounted) -> void:
	_api = api
	duels = duels_client

## Sets the player's Public duels switch: {ok, on, show_name, paused}.
func set_on(on: bool) -> Dictionary:
	var response: Dictionary = await _api.request_json(HTTPClient.METHOD_PUT, PREFIX + "/me", {"schema_version": 1, "on": on})
	if not response.get("ok", false): return _failure(response)
	var data: Variant = response.get("data")
	if not data is Dictionary or not data.get("on") is bool or not data.get("show_name") is bool or not data.get("paused") is bool: return {"ok": false, "code": "invalid_public_duels"}
	duels.note_public(data.on)
	duels.note_warned(data.get("warned_at"))
	return {"ok": true, "on": data.on, "show_name": data.show_name, "paused": data.paused}

## Blocks the player in `seat`: {ok, left} (blocking your own partner leaves the duel).
func block(board: String, duel_id: String, seat: int) -> Dictionary:
	var response := await _seat_action(board, duel_id, "block", {"seat": seat})
	if not response.get("ok", false): return _failure(response)
	var data: Variant = response.get("data")
	if not data is Dictionary or not Typed.equal(data.get("blocked"), true) or not data.get("left") is bool: return {"ok": false, "code": "invalid_public_duels"}
	return {"ok": true, "left": data.left}

## Reports the player in `seat` for one of the six reasons, with the key of this report (kept across its retries).
func report(board: String, duel_id: String, seat: int, reason: String, key: String) -> Dictionary:
	if not reason in REASONS: return {"ok": false, "code": "invalid_safety_target"}
	var response := await _seat_action(board, duel_id, "report", {"seat": seat, "reason": reason, "idempotency_key": key})
	if not response.get("ok", false): return _failure(response)
	var data: Variant = response.get("data")
	if not data is Dictionary or not Typed.equal(data.get("received"), true): return {"ok": false, "code": "invalid_public_duels"}
	return {"ok": true}

## Sends the player in `seat` an ordinary friend request, once the duel is over.
func befriend(board: String, duel_id: String, seat: int) -> Dictionary:
	var response := await _seat_action(board, duel_id, "friend", {"seat": seat})
	if not response.get("ok", false): return _failure(response)
	var data: Variant = response.get("data")
	if not data is Dictionary or not Typed.equal(data.get("sent"), true): return {"ok": false, "code": "invalid_public_duels"}
	return {"ok": true}

func _seat_action(board: String, duel_id: String, action: String, fields: Dictionary) -> Dictionary:
	if not _board(board) or not _entry(duel_id) or not Typed.whole_number(fields.get("seat")) or int(fields.seat) < 0 or int(fields.seat) > 3: return {"ok": false, "code": "invalid_public_duels"}
	var body := fields.duplicate()
	body["schema_version"] = 1
	return await _api.request_json(HTTPClient.METHOD_POST, "%s/%s/%s/%s" % [PREFIX, board, duel_id, action], body)

static func _failure(response: Dictionary) -> Dictionary:
	return {"ok": false, "code": str(response.get("code", "")), "status": int(response.get("status", 0)), "retry_after_ms": int(response.get("retry_after_ms", 0))}

static func _entry(value: Variant) -> bool:
	return value is String and value.length() == 32 and value.is_valid_hex_number()

static func _board(value: Variant) -> bool:
	return value is String and value.contains("@") and value.length() <= 56 and not value.contains("/")
