extends RefCounted
## This phone's own copy of typed chat for replays: the server keeps a room's
## last 40 messages for 30 days (backend v2/typed-chat.ts), a replay outlives
## both. One small file per identity and room, under ROOT and not beside the
## replay files themselves: shared-replays/ goes to Android backup
## (backup_plan.gd) and typed text never leaves the phone.
##
## Only messages with a place are kept (a room page message is in no replay),
## only as the server served them to this player. A place names a room revision,
## a replay names turns, so the file also keeps each turn's accepted revision
## ("turns", by recording hash), learnt from the room reads and turn replies
## the app already makes: a turn played at revision R is accepted as R + 1.
##
## A reported or blocked message is removed; "gone" remembers the revisions of
## deleted replays, so a later read cannot put their messages back.
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")
const ROOT := "user://room-chat"
const MAX_MESSAGES := 400
const MAX_TURNS := 256
const MAX_BYTES := 512 * 1024
const MAX_ROOMS := 256
## Tests point it at a scratch folder.
static var root := ROOT

static func _path(owner: String, room_id: String) -> String:
	return root.path_join(owner).path_join(room_id + ".json") if Typed.valid_id(owner) and Typed.valid_id(room_id) else ""

## {"peer", "turns": {hash: revision}, "messages": [], "gone": []}; empty for none or a file that is not one.
static func read(owner: String, room_id: String) -> Dictionary:
	var empty := {"schema_version": 1, "peer": "", "turns": {}, "messages": [], "gone": []}
	var path := _path(owner, room_id)
	if path.is_empty() or not FileAccess.file_exists(path): return empty
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES: return empty
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary: return empty
	var value: Dictionary = parser.data
	if not value.get("peer") is String or not value.get("turns") is Dictionary or not value.get("messages") is Array or not value.get("gone") is Array: return empty
	if not value.messages.all(func(message: Variant) -> bool: return message is Dictionary and message.get("place") is Dictionary and message.get("text") is String and message.get("mine") is bool): return empty
	return value

static func _write(owner: String, room_id: String, value: Dictionary) -> void:
	var path := _path(owner, room_id)
	if path.is_empty(): return
	var folder := path.get_base_dir()
	if DirAccess.make_dir_recursive_absolute(folder) != OK: return
	if not FileAccess.file_exists(path): _make_room(folder)
	while value.messages.size() > MAX_MESSAGES: value.messages.pop_front()
	while value.turns.size() > MAX_TURNS: value.turns.erase(value.turns.keys()[0])
	while value.gone.size() > MAX_TURNS: value.gone.pop_front()
	var text := JSON.stringify(value)
	while text.to_utf8_buffer().size() > MAX_BYTES and not value.messages.is_empty():
		value.messages = value.messages.slice(maxi(1, value.messages.size() / 8))
		text = JSON.stringify(value)
	AtomicFile.write_text(path, text)

## The oldest room's file goes when a new one would pass MAX_ROOMS.
static func _make_room(folder: String) -> void:
	var names := Array(DirAccess.get_files_at(folder))
	if names.size() < MAX_ROOMS: return
	names.sort_custom(func(a: String, b: String) -> bool: return FileAccess.get_modified_time(folder.path_join(a)) < FileAccess.get_modified_time(folder.path_join(b)))
	DirAccess.remove_absolute(folder.path_join(names[0]))

## Adds messages the server served `owner` (already checked, TypedChat.valid_message); a kept one is not added twice.
static func keep(owner: String, room_id: String, messages: Array) -> void:
	var value := read(owner, room_id)
	var have := {}
	for message: Dictionary in value.messages: have["%d:%d" % [int(message.id), int(message.at)]] = true
	var changed := false
	for message: Dictionary in messages:
		if not message.get("place") is Dictionary or have.has("%d:%d" % [int(message.id), int(message.at)]) or _gone(value, int(message.place.revision)): continue
		value.messages.append({"id": int(message.id), "mine": bool(message.mine), "text": str(message.text), "at": int(message.at), "place": message.place.duplicate()})
		changed = true
	if not changed: return
	value.messages.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.at) < int(b.at) or (int(a.at) == int(b.at) and int(a.id) < int(b.id)))
	_write(owner, room_id, value)

static func _gone(value: Dictionary, revision: int) -> bool:
	return value.gone.any(func(at: Variant) -> bool: return int(at) == revision)

## What a room read or a turn reply says about turns: the latest turn of a room
## read at revision R was accepted at R or before (the lowest seen stays), and a
## turn reply's receipt names its revision exactly. Also who the partner is.
static func note_reply(owner: String, room_id: String, reply: Variant) -> void:
	if not reply is Dictionary or _path(owner, room_id).is_empty(): return
	var room: Variant = reply.get("room") if reply.get("room") is Dictionary else reply
	var seen := {}
	var receipt: Variant = reply.get("receipt")
	if receipt is Dictionary and receipt.get("recording_hash") is String: seen[receipt.recording_hash] = int(receipt.get("accepted_revision", 0))
	var peer := ""
	if room.has("revision") and room.has("host_id"):
		var other: Variant = room.get("guest_id") if room.host_id == owner else room.host_id
		peer = str(other) if other is String else ""
		var newest := _newest_turn(room)
		if not newest.is_empty() and not seen.has(newest): seen[newest] = int(room.revision)
	if seen.is_empty() and peer.is_empty(): return
	var value := read(owner, room_id)
	var changed := false
	if not peer.is_empty() and value.peer != peer:
		value.peer = peer
		changed = true
	for turn: String in seen:
		if seen[turn] > 0 and (not value.turns.has(turn) or seen[turn] < int(value.turns[turn])):
			value.turns[turn] = seen[turn]
			changed = true
	if changed: _write(owner, room_id, value)

## The hash of the room's latest turn: the open stage's, else the one that closed the last stage.
static func _newest_turn(room: Dictionary) -> String:
	var open: Variant = room.get("open_turns")
	if open is Dictionary and open.get("turn_hashes") is Array and not open.turn_hashes.is_empty(): return str(open.turn_hashes[-1])
	var first: Variant = room.get("recording_a")
	if first is Dictionary: return str(first.get("recording_hash", ""))
	var checkpoint: Variant = room.get("checkpoint")
	if not checkpoint is Dictionary: return ""
	var hashes: Variant = checkpoint.get("turn_hashes")
	if hashes is Array and not hashes.is_empty(): return str(hashes[-1])
	return str(checkpoint.get("b_recording_hash", ""))

## The messages said during the turn `recording_hash`, oldest first. `first`:
## the room's very first turn, which may have been accepted after the guest
## joined (a revision of its own), so anything said before it is its.
static func of_turn(value: Dictionary, recording_hash: String, first: bool = false) -> Array:
	if not value.turns.has(recording_hash): return []
	var accepted := int(value.turns[recording_hash])
	return value.messages.filter(func(message: Dictionary) -> bool:
		var revision := int(message.place.revision)
		return revision < accepted if first else revision == accepted - 1)

## A replay was deleted: what was said during `turns` goes and stays gone.
static func drop_turns(owner: String, room_id: String, turns: Array, first_turn: String = "") -> void:
	var value := read(owner, room_id)
	var revisions := {}
	for turn: Variant in turns:
		if value.turns.has(str(turn)): revisions[int(value.turns[str(turn)]) - 1] = true
		for message: Dictionary in of_turn(value, str(turn), str(turn) == first_turn): revisions[int(message.place.revision)] = true
	if revisions.is_empty(): return
	for revision: int in revisions:
		if not _gone(value, revision): value.gone.append(revision)
	value.messages = value.messages.filter(func(message: Dictionary) -> bool: return not revisions.has(int(message.place.revision)))
	_write(owner, room_id, value)

## A reported message.
static func drop_message(owner: String, room_id: String, id: int) -> void:
	var value := read(owner, room_id)
	var kept: Array = value.messages.filter(func(message: Dictionary) -> bool: return int(message.id) != id)
	if kept.size() == value.messages.size(): return
	value.messages = kept
	_write(owner, room_id, value)

## The partner's messages of every room with a blocked player, or of a blocked room.
static func drop_blocked(owner: String, players: Array, rooms: Dictionary = {}) -> void:
	if not Typed.valid_id(owner) or (players.is_empty() and rooms.is_empty()): return
	var folder := root.path_join(owner)
	if not DirAccess.dir_exists_absolute(folder): return
	for name: String in DirAccess.get_files_at(folder):
		if not name.ends_with(".json"): continue
		var room_id := name.trim_suffix(".json")
		var value := read(owner, room_id)
		if value.peer not in players and not rooms.has("relay:" + room_id): continue
		var kept: Array = value.messages.filter(func(message: Dictionary) -> bool: return bool(message.mine))
		if kept.size() == value.messages.size(): continue
		value.messages = kept
		_write(owner, room_id, value)

## The room's run started over or left the game: its copy goes whole.
static func remove_room(owner: String, room_id: String) -> void:
	var path := _path(owner, room_id)
	if path.is_empty(): return
	for suffix: String in ["", AtomicFile.TMP]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)

## An erased identity (deleted_identity_cache_cleanup.gd). True once its folder is gone.
static func erase_owner(owner: String) -> bool:
	if not Typed.valid_id(owner): return false
	var folder := root.path_join(owner)
	if not DirAccess.dir_exists_absolute(folder): return true
	for name: String in DirAccess.get_files_at(folder):
		if DirAccess.remove_absolute(folder.path_join(name)) != OK: return false
	return DirAccess.remove_absolute(folder) == OK
