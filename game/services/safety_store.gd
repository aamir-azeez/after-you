extends RefCounted
## Separate account-scoped safety state; never shares gameplay/photo journals.
const Save = preload("res://services/local_save.gd")
const Typed = preload("res://services/typed_values.gd")
const RoomStages = preload("res://services/room_stages.gd")
const MAX_FILE := 96 * 1024
## Every report reason the server takes (backend src/safety.ts SAFETY_REPORT_REASONS); the pop-up (presentation/report_popup.gd) names them for the player.
const REASONS := ["sexual_content", "child_safety", "harassment", "hate", "privacy", "bad_name", "spam", "other"]
## "impersonation" was a reason until "spam" replaced it: a report saved on this phone under it still sends.
const LEGACY_REASONS := ["impersonation"]
static var suppressed_rooms: Dictionary = {}
## Photos the player reported on this phone, "room:turn": hidden from then on (the server hides them for the reporter too, v2/photos.ts hidden_for).
static var hidden_photos: Dictionary = {}
static func hide_photo(room: String, turn: String) -> void: hidden_photos[room + ":" + turn] = true
static func photo_hidden(room: String, turn: String) -> bool: return hidden_photos.has(room + ":" + turn)
var directory := "user://safety"

func _init(path: String = "user://safety") -> void:
	directory = path

static func matches(value: Variant, pattern: String) -> bool:
	if not value is String: return false
	var regex := RegEx.new()
	regex.compile(pattern)
	return regex.search(value) != null

static func id(value: Variant) -> bool: return Typed.valid_id(value)
static func empty(owner: String) -> Dictionary:
	return {"schema_version": 1, "owner": owner, "blocked_players": [], "blocked_rooms": {}, "pending": {}, "receipt": {}}

static func valid_report(body: Variant) -> bool:
	if body is Dictionary and body.get("room_family") == "duel": return _valid_seat_report(body)
	if not body is Dictionary or body.size() != 6 or not body.has("photo") or not Typed.equal(body.get("schema_version"), 1) or body.get("room_family") not in ["legacy", "relay", "friend"] or not id(body.get("room_id")) or not matches(body.get("idempotency_key"), "^[A-Za-z0-9_-]{16,80}$") or body.get("reason") not in REASONS + LEGACY_REASONS: return false
	if body.get("photo") == null: return true
	var photo: Variant = body.photo
	if body.room_family != "relay" or not photo is Dictionary or photo.size() != 3 or not matches(photo.get("turn_id"), RoomStages.TURN_ID) or not matches(photo.get("sha256"), "^[a-f0-9]{64}$"): return false
	var revision: Variant = photo.get("photo_revision")
	return (revision is int or revision is float) and is_finite(float(revision)) and revision == floor(float(revision)) and revision >= 1 and revision <= 1000000

## A stranger of a public duel reported by seat (room_family "duel"): room_id is the duel id's first 22 characters, no photo.
static func _valid_seat_report(body: Dictionary) -> bool:
	var duel: Variant = body.get("duel")
	if body.size() != 7 or not Typed.equal(body.get("schema_version"), 1) or body.get("photo") != null or not duel is Dictionary or duel.size() != 3: return false
	var seat: Variant = duel.get("seat")
	if not matches(duel.get("board"), "^[a-z0-9-]{1,48}@[1-9][0-9]{0,3}$") or not matches(duel.get("duel_id"), "^[a-f0-9]{32}$") or not (seat is int or seat is float) or seat != floor(float(seat)) or seat < 0 or seat > 3: return false
	return matches(body.get("idempotency_key"), "^[A-Za-z0-9_-]{16,80}$") and body.get("room_id") == str(duel.duel_id).substr(0, 22) and body.get("reason") in REASONS + LEGACY_REASONS

static func valid_receipt(value: Variant) -> bool:
	return value is Dictionary and value.size() == 4 and Typed.equal(value.get("schema_version"), 1) and Typed.equal(value.get("received"), true) and matches(value.get("report_id"), "^[a-f0-9]{64}$") and matches(value.get("request_hash"), "^[a-f0-9]{64}$")

static func valid(value: Variant, owner: String) -> bool:
	if not value is Dictionary or value.size() != 6 or not Typed.equal(value.get("schema_version"), 1) or not Typed.equal(value.get("owner"), owner) or not value.get("blocked_players") is Array or value.blocked_players.size() > 128 or not value.get("blocked_rooms") is Dictionary or value.blocked_rooms.size() > 128 or not value.get("pending") is Dictionary or not value.get("receipt") is Dictionary: return false
	var seen: Array = []
	for player: Variant in value.blocked_players:
		if not id(player) or player == owner or player in seen: return false
		seen.append(player)
	for room: Variant in value.blocked_rooms:
		if not matches(room, "^(legacy|relay):[A-Za-z0-9_-]{22}$") or not id(value.blocked_rooms[room]) or value.blocked_rooms[room] == owner or value.blocked_rooms[room] not in value.blocked_players: return false
	return (value.pending.is_empty() or valid_report(value.pending)) and (value.receipt.is_empty() or valid_receipt(value.receipt))

func read(owner: String) -> Dictionary:
	if not id(owner): return {"ok": false}
	var path := directory.path_join(owner.sha256_text() + ".json")
	var exists := false
	for suffix: String in ["", ".tmp", ".backup"]:
		if not FileAccess.file_exists(path + suffix): continue
		exists = true
		var file := FileAccess.open(path + suffix, FileAccess.READ)
		if file == null or file.get_length() > MAX_FILE: return {"ok": false}
		var parser := JSON.new()
		var error := parser.parse(file.get_as_text())
		file.close()
		if error == OK and parser.data is Dictionary:
			if not Typed.equal(parser.data.get("version"), 1) or not parser.data.has("safety") or not valid(parser.data.safety, owner): return {"ok": false}
	var save := Save.new(path)
	save.load_data()
	if save.read_only or (exists and save.loaded_from.is_empty()): return {"ok": false}
	var value: Variant = save.data.get("safety", empty(owner))
	return {"ok": true, "value": value.duplicate(true), "save": save} if valid(value, owner) else {"ok": false}

func write(owner: String, value: Dictionary, expected: Dictionary) -> bool:
	if not valid(value, owner): return false
	var latest := read(owner)
	if not latest.get("ok", false) or not Typed.same(latest.value, expected): return false
	if DirAccess.make_dir_recursive_absolute(directory) != OK: return false
	return latest.save.update_values({"safety": value.duplicate(true)})

func partner_allowed(owner: String, family: String, room: String, peer: String = "") -> bool:
	if suppressed_rooms.has(owner + ":" + family + ":" + room): return false
	var result := read(owner)
	return result.get("ok", false) and not result.value.blocked_rooms.has(family + ":" + room) and (peer.is_empty() or peer not in result.value.blocked_players)

func erase(owner: String) -> bool:
	if not id(owner): return false
	var path := directory.path_join(owner.sha256_text() + ".json")
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix) and DirAccess.remove_absolute(path + suffix) != OK: return false
	for key: String in suppressed_rooms.keys():
		if key.begins_with(owner + ":"): suppressed_rooms.erase(key)
	return true
