extends RefCounted
## Typed chat on this phone: the calls to the server (backend src/typed-chat-routes.ts), what each room's chat holds,
## and the one age answer. No screen uses it yet (the look is at concept stage); every call is dark until the server's
## capabilities say typed_chat_version 1 (RoomsApi.typed_chat_supported).
##
## - Rooms: a room read or turn reply carries `typed_chat` beside the room when this phone sends HEADER with the last
##   message id it holds (rooms_api.gd adds it and hands the view to absorb). Messages are kept per room, newest KEEP.
## - Sending: each message has a client id made once; sending again with the same id (a retry after no answer) lands
##   once on the server, and a second tap while one is on its way is refused here ("request_busy"), so taps in any
##   order never make two messages. A refusal keeps its code, and `restricted` ({until, reason}) when that is why, so a
##   screen can always say why (chat_age_required, chat_quick_only, chat_filtered, chat_restricted, chat_rate_limited).
## - Age: asked once, as a birth year, before the first message. Only "under 13 or not" is kept, here (STORE_PATH, kept
##   apart from the account so a new identity on this phone is not asked again) and on the server; never the year.
##   There is no way to answer again here; support resets it on the server.
## - Reports: hide the message on this phone at once, then send; the server hides it for this player too.
## - Replays: what is taken in is also kept on this phone (services/typed_chat_keep.gd), under the player it was served to.
const HEADER := "X-AfterYou-Typed-Chat"
const MAX_CHARS := 120
const KEEP := 40
const TIERS: Array[String] = ["friends", "strangers"]
const RESTRICT_REASONS: Array[String] = ["filter", "reports", "report_upheld", "safety"]
const STORE_SECTION := "typed_chat"
const Typed = preload("res://services/typed_values.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const SafetyStore = preload("res://services/safety_store.gd")
const Keep = preload("res://services/typed_chat_keep.gd")
## Where the age answer is kept on this phone; tests point it at a scratch file.
static var store_path := "user://typed_chat.cfg"

## Every report reason but a name's (backend CHAT_REPORT_REASONS): the shared list, SafetyStore.REASONS.
static func report_reasons() -> Array:
	return SafetyStore.REASONS.filter(func(reason: String) -> bool: return reason != "bad_name")
## room id -> {"tier": String, "seat_ready": bool, "messages": Array (sorted by id), "hidden": Dictionary, "owner": String}
static var _rooms: Dictionary = {}

var last_code := ""
## The restriction the last refusal or status read named, or {} when none.
var restricted: Dictionary = {}
var _api: Object
var _sending: Dictionary = {}

func _init(api: Object) -> void:
	_api = api

## --- The age answer kept on this phone ---

## -1: not answered on this phone; 0: 13 or over; 1: under 13.
static func local_age() -> int:
	var file := AtomicFile.read_config(store_path)
	if file == null: return -1
	var value: Variant = file.get_value(STORE_SECTION, "under13", null)
	return -1 if not value is bool else (1 if value else 0)

## Keeps the first answer only: a later one never changes it.
static func _note_local(under13: bool) -> void:
	if local_age() != -1: return
	var file := ConfigFile.new()
	file.set_value(STORE_SECTION, "under13", under13)
	AtomicFile.write_text(store_path, file.encode_to_text())

## Support reset the answer (the status says age_reset): the kept one goes, so the question is asked again.
static func _forget_local() -> void:
	var file := AtomicFile.read_config(store_path)
	if file == null or not file.has_section_key(STORE_SECTION, "under13"): return
	file.erase_section_key(STORE_SECTION, "under13")
	AtomicFile.write_text(store_path, file.encode_to_text())

## --- What each room's chat holds ---

static func valid_id(value: Variant) -> bool:
	return value is String and value.length() == 22 and RegEx.create_from_string("^[A-Za-z0-9_-]{22}$").search(value) != null

static func _whole(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and float(value) == floor(float(value)) and float(value) >= low and float(value) <= high

static func valid_message(value: Variant) -> bool:
	if not value is Dictionary or not _whole(value.get("id"), 1, 1e15) or not value.get("mine") is bool or not _whole(value.get("at"), 1, 1e15): return false
	if not value.get("text") is String or value.text.is_empty() or value.text.length() > MAX_CHARS * 2: return false
	if value.size() != (5 if value.has("place") else 4): return false
	if value.has("place"):
		var place: Variant = value.place
		if not place is Dictionary or not _whole(place.get("revision"), 0, 1e15) or place.size() != (2 if place.has("tick") else 1) or (place.has("tick") and not _whole(place.tick, 0, 1e6)): return false
	return true

static func valid_view(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 4 or not Typed.equal(value.get("schema_version"), 1.0): return false
	if not (value.get("tier") == null or value.get("tier") in TIERS) or not value.get("seat_ready") is bool or not value.get("messages") is Array: return false
	return value.messages.size() <= KEEP and value.messages.all(valid_message)

## Takes in a view a room read, turn reply or ready mark carried. False (and nothing kept) when it is not one.
## `owner`: the player the server served this view ("" keeps nothing on disk).
static func absorb(room_id: String, view: Variant, owner: String = "") -> bool:
	if not valid_id(room_id) or not valid_view(view): return false
	var room: Dictionary = _rooms.get(room_id, {"tier": "", "seat_ready": false, "messages": [], "hidden": {}})
	room.tier = "" if view.tier == null else str(view.tier)
	room.seat_ready = bool(view.seat_ready)
	var by_id := {}
	for message: Dictionary in room.messages: by_id[int(message.id)] = message
	var served: Array = []
	for message: Dictionary in view.messages:
		var kept := message.duplicate(true)
		kept.id = int(kept.id)
		kept.at = int(kept.at)
		by_id[kept.id] = kept
		# A report still on its way keeps its message off the disk.
		if not room.hidden.has(kept.id): served.append(kept)
	if not owner.is_empty():
		room["owner"] = owner
		if not served.is_empty(): Keep.keep(owner, room_id, served)
	var ids := by_id.keys()
	ids.sort()
	room.messages = ids.slice(maxi(0, ids.size() - KEEP)).map(func(id: int) -> Dictionary: return by_id[id])
	_rooms[room_id] = room
	return true

## The last message id this phone holds for a room (HEADER's value): 0 for none.
static func cursor(room_id: String) -> int:
	var room: Dictionary = _rooms.get(room_id, {})
	return int(room.messages[-1].id) if not room.is_empty() and not room.messages.is_empty() else 0

## The room's messages to show, oldest first, without any this phone reported.
static func messages(room_id: String) -> Array:
	var room: Dictionary = _rooms.get(room_id, {})
	if room.is_empty(): return []
	return room.messages.filter(func(message: Dictionary) -> bool: return not room.hidden.has(int(message.id)))

## "friends", "strangers", or "" before the server has judged the room.
static func room_tier(room_id: String) -> String:
	return str(_rooms.get(room_id, {}).get("tier", ""))

## Whether the server already counts this phone's seat as a typed chat reader (else send ready()).
static func seat_ready(room_id: String) -> bool:
	return bool(_rooms.get(room_id, {}).get("seat_ready", false))

static func hide_local(room_id: String, message_id: int) -> void:
	if not _rooms.has(room_id): return
	_rooms[room_id].hidden[message_id] = true
	Keep.drop_message(str(_rooms[room_id].get("owner", "")), room_id, message_id)

## A report that did not go out: the message shows again (its report key is kept by the screen for the retry).
static func unhide_local(room_id: String, message_id: int) -> void:
	if not _rooms.has(room_id): return
	_rooms[room_id].hidden.erase(message_id)
	Keep.keep(str(_rooms[room_id].get("owner", "")), room_id, _rooms[room_id].messages.filter(func(message: Dictionary) -> bool: return int(message.id) == message_id))

## Whether a message was sent during turn `revision` at a tick (its bubble belongs in that turn's replay, not at once).
static func is_replay_line(message: Dictionary, revision: int) -> bool:
	var place: Variant = message.get("place")
	return place is Dictionary and place.has("tick") and int(place.revision) == revision

## The friend's lines of turn `revision` placed at or before `tick`, in the order they were sent (hidden ones left out).
static func replay_lines(room_id: String, revision: int, tick: int) -> Array:
	return messages(room_id).filter(func(message: Dictionary) -> bool:
		return not bool(message.get("mine", false)) and is_replay_line(message, revision) and int(message.place.tick) <= tick)

static func forget(room_id: String) -> void:
	_rooms.erase(room_id)

static func clear() -> void:
	_rooms.clear()

## The text as the server will keep it (backend chat-filter.ts cleanChatText, the parts a phone can do): spaces
## collapsed and trimmed, and "" when nothing is left or it is too long.
static func clean(text: String) -> String:
	var flat := RegEx.create_from_string("\\s+").sub(text, " ", true).strip_edges()
	return "" if flat.is_empty() or flat.length() > MAX_CHARS else flat

static func new_client_id() -> String:
	return Crypto.new().generate_random_bytes(18).hex_encode()

## --- Calls ---

func _player() -> String:
	var id: Variant = _api.get("player_id") if _api != null else null
	return str(id) if id is String else ""

func _call(method: int, path: String, body: Dictionary = {}) -> Dictionary:
	if _api == null or not _api.has_method("request_json"): return _refused({"code": "typed_chat_unavailable"})
	var response: Variant = await _api.request_json(method, path, body)
	if not response is Dictionary: return _refused({"code": "typed_chat_unavailable"})
	if response.get("ok", false) != true: return _refused(response)
	last_code = ""
	return response

func _refused(response: Dictionary) -> Dictionary:
	last_code = str(response.get("code", "typed_chat_unavailable"))
	var data: Variant = response.get("data")
	var error: Variant = data.get("error") if data is Dictionary else null
	var said: Variant = error.get("restricted") if error is Dictionary else null
	restricted = _restriction(said)
	var out := {"ok": false, "code": last_code, "status": int(response.get("status", 0))}
	if not restricted.is_empty(): out["restricted"] = restricted.duplicate()
	return out

static func _restriction(value: Variant) -> Dictionary:
	if not value is Dictionary or value.size() != 2 or not _whole(value.get("until"), 1, 1e15) or value.get("reason") not in RESTRICT_REASONS: return {}
	return {"until": int(value.until), "reason": str(value.reason)}

static func valid_status(value: Variant) -> bool:
	if not value is Dictionary or not Typed.equal(value.get("schema_version"), 1.0): return false
	if not value.get("age_set") is bool or not value.get("strangers") is bool: return false
	if value.has("age_reset") and (value.age_reset != true or value.age_set): return false
	return value.size() == 3 + int(value.has("restricted")) + int(value.has("age_reset")) and (not value.has("restricted") or not _restriction(value.restricted).is_empty())

func _status_from(response: Dictionary) -> Dictionary:
	var data: Variant = response.get("data")
	if not valid_status(data): return _refused({"code": "unsupported_typed_chat_response"})
	restricted = _restriction(data.get("restricted"))
	if data.has("age_reset"): _forget_local()
	if bool(data.age_set): _note_local(not bool(data.strangers))
	return {"ok": true, "age_set": bool(data.age_set), "strangers": bool(data.strangers), "restricted": restricted.duplicate()}

## GET /v1/chat. A phone that already holds an answer gives it to an identity the server has none for (a new identity
## on this phone), as a year on the same side of 13, so the question is never asked twice. After a support reset the
## kept answer is gone (_status_from), so the question is asked again.
func refresh_status() -> Dictionary:
	var response := await _call(HTTPClient.METHOD_GET, "/v1/chat")
	if not response.get("ok", false): return response
	var status := _status_from(response)
	if status.get("ok", false) and not status.age_set and local_age() != -1:
		var year: int = Time.get_date_dict_from_system(true).year
		return await answer_age(year - (10 if local_age() == 1 else 30))
	return status

## POST /v1/chat/age, once. The server keeps the first answer whatever follows.
func answer_age(birth_year: int) -> Dictionary:
	var response := await _call(HTTPClient.METHOD_POST, "/v1/chat/age", {"schema_version": 1, "birth_year": birth_year})
	return _status_from(response) if response.get("ok", false) else response

## POST /v2/rooms/<id>/chat. `client_id`: the id of a message sent before with no answer, to send it again.
func send(room_id: String, text: String, client_id: String = "", place: Dictionary = {}) -> Dictionary:
	var said := clean(text)
	if not valid_id(room_id) or said.is_empty(): return _refused({"code": "invalid_chat_text"})
	if _sending.has(room_id): return _refused({"code": "request_busy"})
	var id := client_id if not client_id.is_empty() else new_client_id()
	var body := {"schema_version": 1, "client_id": id, "text": said}
	if not place.is_empty(): body["place"] = place.duplicate()
	_sending[room_id] = id
	var owner := _player()
	var response := await _call(HTTPClient.METHOD_POST, "/v2/rooms/%s/chat" % room_id, body)
	_sending.erase(room_id)
	if not response.get("ok", false):
		response["client_id"] = id
		return response
	var data: Variant = response.get("data")
	if not data is Dictionary or not valid_message(data.get("message")) or data.get("tier") not in TIERS: return _refused({"code": "unsupported_typed_chat_response"})
	absorb(room_id, {"schema_version": 1, "tier": data.tier, "seat_ready": true, "messages": [data.message]}, owner)
	return {"ok": true, "message": data.message.duplicate(true), "tier": str(data.tier), "client_id": id}

## POST /v2/rooms/<id>/chat/ready: this seat reads typed chat; answers every message it may see.
func ready(room_id: String) -> Dictionary:
	if not valid_id(room_id): return _refused({"code": "invalid_chat_request"})
	var owner := _player()
	var response := await _call(HTTPClient.METHOD_POST, "/v2/rooms/%s/chat/ready" % room_id)
	if not response.get("ok", false): return response
	if not absorb(room_id, response.get("data"), owner): return _refused({"code": "unsupported_typed_chat_response"})
	return {"ok": true}

## POST /v2/rooms/<id>/chat/report: hidden here at once, then sent. `key`: a report sent before with no answer.
func report(room_id: String, message_id: int, reason: String, key: String = "") -> Dictionary:
	if not valid_id(room_id) or message_id < 1 or reason not in report_reasons(): return _refused({"code": "invalid_chat_request"})
	hide_local(room_id, message_id)
	var idempotency := key if not key.is_empty() else new_client_id()
	var response := await _call(HTTPClient.METHOD_POST, "/v2/rooms/%s/chat/report" % room_id, {"schema_version": 1, "idempotency_key": idempotency, "message_id": message_id, "reason": reason})
	response["key"] = idempotency
	return response
