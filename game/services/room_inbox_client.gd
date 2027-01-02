extends RefCounted
## Explicit, cache-backed reads for the authenticated room inbox.
## Refresh is caller-controlled; this service never starts a timer or polls.
const ExpiredGames = preload("res://services/expired_games.gd")
const Presence = preload("res://services/friend_presence.gd")
const ChatLines = preload("res://core/physical/chat_lines.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const RoomChapterTitle = preload("res://services/room_chapter_title.gd")
const Registry = preload("res://services/chapter_registry.gd")
const RetiredMarks = preload("res://services/retired_room_marks.gd")
const Typed = preload("res://services/typed_values.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const FriendRoster = preload("res://services/friend_roster.gd")
const UnreadMarks = preload("res://services/unread_marks.gd")
const EndReactionStore = preload("res://services/end_reaction_store.gd")
const DisplayNames = preload("res://services/display_names.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const CACHE_PATH := "user://room-inbox-cache.cfg"
const UNAVAILABLE_TITLE := "Unavailable room"
## A room taken off the list for good (closed or left), not just hidden: its
## entry in the hidden map never comes back, and it is not a hidden room.
const FORGOTTEN := 1 << 40
## Rooms one account can have listed once every page is loaded (backend MAX_INDEXED_ROOM_LINKS).
const MAX_CACHED_ROOMS := 500
## Rooms still in play one player may have (backend room-limit.ts MAX_ACTIVE_ROOM_LINKS), and what they read as.
const MAX_ROOMS_IN_PLAY := 20
const IN_PLAY := ["waiting_for_friend", "your_turn", "waiting_for_their_turn"]
var busy := false
var last_error := ""
var _api: Node
var _identity: Callable
var _transport: Callable
## Optional provider of rooms kept in local history (hosted and joined rooms
## from existing endpoints). Lets the hub work before the inbox ships.
var local: Callable
## Optional provider of finished rooms whose replay is saved on this device, in
## the same room shape. It only names a listed room the server can no longer
## read (its replay moved to the phones); it never adds a room to the list.
var finished: Callable
var _binding: Dictionary = {}
var _rooms: Array[Dictionary] = []
var _seen: Dictionary = {}
## Rooms this player removed from the list, by room key, with the activity
## sequence seen then. New activity in such a room shows it again.
var _hidden: Dictionary = {}
var stale := true
## Where the next older page of rooms starts on the server (X-AfterYou-Room-Next), or -1 when none follows.
var _next_offset := -1
## Rooms that came from older pages, by room key; a refresh keeps them while older rooms remain.
var _older: Dictionary = {}
## True while an older page is out.
var loading_older := false
## Where the older pages loaded so far end (the server's next offset after them), -1 once they reach the end, 0 when unknown.
var _older_next := 0
signal settled
## Time.get_ticks_msec() until which the server asked this phone to wait (a 429), 0 when it did not. Home's card, the
## hub and its older pages all read through this client, so one refusal holds every one of them.
var _held_until := 0
## The friends asking this player into their duel party, from the latest read
## that carried them ([{from, at}], oldest first), and when that read was sent
## (ticks). Kept in memory only: Home's card never shows an invite from disk.
var _duel_invites: Array = []
var _duel_invites_sent_ms := -1
## Successful first-page reads so far, and whether the latest one found more friend requests waiting than the
## one before (only when an earlier count was known): presentation/notification_flow.gd service_notices tells news from them.
var reads := 0
var request_rise := false

func _init(api: Node, identity: Callable, transport: Callable = Callable()) -> void:
	_api = api
	_identity = identity
	_transport = transport
	_bind(true)

func context() -> Dictionary:
	var value: Variant = _identity.call() if _identity.is_valid() else null
	if not value is Dictionary or value.get("ready") != true or not Presence.valid_id(value.get("player_id")): return {}
	if not is_instance_valid(_api) or _api.player_id != value.player_id or _api.device_token.is_empty(): return {}
	var server := str(_api.base_url).trim_suffix("/")
	if server.is_empty(): return {}
	return {"player_id":value.player_id,"epoch":value.get("epoch",0),"server":server,"credential_hash":str(_api.device_token).sha256_text()}

func view() -> Dictionary:
	if not _bind():
		var cold := _local_rooms()
		if cold.is_empty(): return {"rooms":[],"stale":true,"error":"Rooms unavailable"}
		return {"rooms":ordered(cold,_seen,""),"stale":true,"error":""}
	var history := _local_rooms()
	var combined := _resolved(_merge(_rooms,history),history).filter(_shown)
	return {"rooms":ordered(combined,_seen,_binding.player_id),"stale":stale,"error":last_error}

## A listed room without a known chapter takes its name, members and state from
## this device's own record of it, or else reads as an unavailable room.
func _resolved(rooms: Array[Dictionary], history: Array[Dictionary]) -> Array[Dictionary]:
	var known := {}
	var replays := {}
	var saved: Variant = finished.call() if finished.is_valid() else []
	var sources: Array = [saved if saved is Array else [], history]
	for index in sources.size():
		for item: Variant in sources[index]:
			if not valid_room(item) or unresolved(item) or retired(item): continue
			var item_key := room_key(int(item.api_version),str(item.room_id))
			if index == 0: replays[item_key] = true
			known[item_key] = item
	var result: Array[Dictionary] = []
	for room: Dictionary in rooms:
		if not unresolved(room):
			result.append(room)
			continue
		var key := room_key(int(room.get("api_version",0)),str(room.get("room_id","")))
		var shown: Dictionary = (known[key] as Dictionary).duplicate(true) if known.has(key) else room.duplicate(true)
		if known.has(key):
			shown.remote_activity_sequence = maxi(int(shown.get("remote_activity_sequence",0)),int(room.get("remote_activity_sequence",0)))
			# Local history only names the room. A room the other player closed
			# stays closed; one whose replay this phone saved still opens it.
			if room.get("status") == "closed" and not replays.has(key): shown.status = "closed"
		else:
			shown.chapter_key = "unknown"
			shown.chapter_title = UNAVAILABLE_TITLE
		result.append(shown)
	return result

## True for a room row with no chapter: the server's placeholder for a room it
## cannot read, including rows a 0.6.0 cache saved as "<null>".
static func unresolved(room: Dictionary) -> bool:
	var key := str(room.get("chapter_key",""))
	return key.is_empty() or key == "unknown" or key.begins_with("<")

## A room on a level version that is no longer in the game (0.9.1): never listed, counted or cached; the server
## retires it too (backend/src/retired-rooms.ts), this drops what an older cache or this phone's history still holds.
func retired(room: Dictionary) -> bool:
	var key := str(room.get("chapter_key",""))
	if not Registry.retired_key(key): return false
	# What the room gave the player (its chapter, its clear) is kept before it goes (services/retired_room_marks.gd).
	if not _binding.is_empty(): RetiredMarks.note(str(_binding.get("player_id","")),key,room.get("status") == "completed")
	return true

func _shown(room: Dictionary) -> bool:
	# Rooms of the earlier islands (version 1) are no longer in the game.
	if int(room.get("api_version",0)) == 1: return false
	var key := room_key(int(room.get("api_version",0)),str(room.get("room_id","")))
	return not _hidden.has(key) or int(room.get("remote_activity_sequence",0)) > int(_hidden[key])

## Rooms carried from local history (existing endpoints) that the inbox summary
## has not already provided. Each local room begins at a read baseline so a room
## we have never seen a server sequence for cannot raise a false unread dot.
func _local_rooms() -> Array[Dictionary]:
	if not local.is_valid(): return []
	var value: Variant = local.call()
	var result: Array[Dictionary] = []
	if not value is Array: return result
	for item: Variant in value:
		if not valid_room(item) or retired(item): continue
		var room: Dictionary = (item as Dictionary).duplicate(true)
		var key := room_key(int(room.api_version),str(room.room_id))
		result.append(room)
		if not _seen.has(key): _seen[key] = int(room.remote_activity_sequence)
	return result

func _merge(primary: Array, secondary: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var keys := {}
	for value: Variant in primary:
		if value is Dictionary:
			result.append((value as Dictionary).duplicate(true))
			keys[room_key(int(value.get("api_version",0)),str(value.get("room_id","")))] = true
	for value: Variant in secondary:
		if not value is Dictionary: continue
		var key := room_key(int(value.get("api_version",0)),str(value.get("room_id","")))
		if keys.has(key): continue
		keys[key] = true
		result.append((value as Dictionary).duplicate(true))
	return result

func refresh() -> bool:
	# An older page in flight finishes first, so the two reads never write the list together.
	while loading_older: await settled
	if not _bind() or busy:
		if busy or not _rooms.is_empty(): stale = true
		return false
	if _held():
		stale = true
		return false
	busy = true
	last_error = ""
	var binding := _binding.duplicate(true)
	var sent := Time.get_ticks_msec()
	var response: Variant = await _read(0,binding)
	if context() != binding:
		busy = false
		_bind(true)
		settled.emit()
		return false
	busy = false
	var data: Variant = response.get("data") if response is Dictionary else null
	if not response is Dictionary or not response.get("ok",false) or not valid_page(data):
		_note_failure(response)
		settled.emit()
		return false
	var previous := _rooms.duplicate()
	_rooms.clear()
	_next_offset = int(response.get("room_next",-1))
	# A server without them (off, or rolled back) lists none.
	_duel_invites = (data.get("duel_invites", []) as Array).duplicate(true)
	_duel_invites_sent_ms = sent
	# Home's Friends count follows this read (a server without the field says nothing, and the last friends list stands).
	request_rise = false
	if data.has("friend_requests"):
		var roster: RefCounted = FriendRoster.shared()
		var known: bool = roster.has_count(str(_binding.server), str(_binding.player_id))
		request_rise = known and int(data.friend_requests) > roster.incoming_count(str(_binding.server), str(_binding.player_id))
		roster.note_incoming_count(str(_binding.server), str(_binding.player_id), int(data.friend_requests))
	var first := {}
	for room: Dictionary in data.rooms: first[_key_of(room)] = true
	for room: Dictionary in data.rooms: _take(room)
	# Rooms already loaded from older pages stay while older rooms remain; the first page wins for a room on both.
	var kept := {}
	if _next_offset >= 0:
		for row: Dictionary in previous:
			var key := room_key(int(row.api_version),str(row.room_id))
			if _older.has(key) and not first.has(key):
				_rooms.append(row)
				kept[key] = true
	_older = kept
	# Older rooms already loaded are not asked for again: the next page starts after them.
	if not kept.is_empty() and _older_next != 0: _next_offset = _older_next
	else: _older_next = 0
	stale = false
	reads += 1
	_save()
	EndReactionStore.new().note_inbox_lines(_rooms)
	UnreadMarks.shared().touch()
	settled.emit()
	return true

## Whether the rooms in play on the last page read (hidden ones too, never this phone's own history or an older page,
## which may be out of date) already reach the room limit. The server may count more, never fewer.
func full() -> bool:
	return _bind() and _rooms.filter(func(room: Dictionary) -> bool:
		return room.get("status") in IN_PLAY and not _older.has(room_key(int(room.api_version), str(room.room_id)))).size() >= MAX_ROOMS_IN_PLAY

## Whether an older page of rooms can be asked for.
func has_older() -> bool:
	return _next_offset >= 0 and _bind()

## Asks for the next older page of rooms and merges it by room id into the list. A failure keeps what is
## listed, leaves the page to ask again and says why in last_error.
func load_older() -> bool:
	while busy and not loading_older: await settled
	if loading_older: return false
	if not _bind() or _next_offset < 0 or _held(): return false
	busy = true
	loading_older = true
	last_error = ""
	var binding := _binding.duplicate(true)
	var response: Variant = await _read(_next_offset,binding)
	loading_older = false
	busy = false
	if context() != binding:
		_bind(true)
		settled.emit()
		return false
	var data: Variant = response.get("data") if response is Dictionary else null
	if not response is Dictionary or not response.get("ok",false) or not valid_page(data):
		_note_failure(response,false)
		settled.emit()
		return false
	_next_offset = int(response.get("room_next",-1))
	_older_next = _next_offset
	var listed := {}
	for row: Dictionary in _rooms: listed[room_key(int(row.api_version),str(row.room_id))] = true
	for room: Dictionary in data.rooms:
		var taken := _take(room,true)
		# A room already listed from the first page stays a first page room.
		if not taken.is_empty() and (not listed.has(taken) or _older.has(taken)): _older[taken] = true
	_save()
	UnreadMarks.shared().touch()
	settled.emit()
	return true

## One inbox read: the first page, or the page that starts at `offset`.
func _read(offset: int, binding: Dictionary) -> Variant:
	if _transport.is_valid(): return await _transport.call(HTTPClient.METHOD_GET,"/v1/room-inbox",{"room_page":offset} if offset > 0 else {})
	var still := func() -> bool: return context() == binding
	if offset <= 0: return await _api.request_json(HTTPClient.METHOD_GET,"/v1/room-inbox",{},still)
	return await _api.request_json_with_headers(HTTPClient.METHOD_GET,"/v1/room-inbox",{},PackedStringArray([RoomsApi.ROOM_PAGE_HEADER + ": %d" % offset]),still)

## Whether the server's wait is still running. The line says the time left, as the refused read did.
func _held() -> bool:
	var left := _held_until - Time.get_ticks_msec()
	if left <= 0: return false
	last_error = RoomsApi.error_message("rate_limited",HTTPClient.METHOD_GET,"/v1/room-inbox",429,left)
	return true

## A refused or failed read keeps the saved rooms and says why, in the player's words (RoomsApi.result_line).
func _note_failure(response: Variant, mark_stale: bool = true) -> void:
	if mark_stale: stale = true
	if response is Dictionary and response.get("cancelled",false): return
	if response is Dictionary and int(response.get("status",0)) == 429: _held_until = Time.get_ticks_msec() + int(response.get("retry_after_ms",0))
	if response is Dictionary and not response.get("ok",false):
		last_error = RoomsApi.result_line(response,HTTPClient.METHOD_GET,"/v1/room-inbox")
	else:
		last_error = "Rooms unavailable"

static func _key_of(room: Dictionary) -> String:
	return room_key(RoomsApi.json_int(room.get("api_version")),str(room.get("room_id","")))

## Takes one room of a read into the list; returns its key, or "" for a room that is not listed.
## `replace` swaps a room already listed for the newer read of it.
func _take(room: Dictionary, replace: bool = false) -> String:
	# Rooms from the earlier islands are no longer in the game: they are not listed.
	if room.get("family") == "legacy": return ""
	var shown_room := _normalize_room(room)
	if retired(shown_room): return ""
	var key := room_key(RoomsApi.json_int(room.api_version),str(room.room_id))
	var at := -1
	if replace:
		for index in _rooms.size():
			if room_key(int(_rooms[index].api_version),str(_rooms[index].room_id)) == key: at = index
	if at >= 0: _rooms[at] = shown_room
	else: _rooms.append(shown_room)
	# A queue match that ended after a week with no turns reads closed with `expired`, one its other player left with
	# `match_left`: each told once, like any expired game (the push may have told the second already).
	if Typed.equal(room.get("expired"), true) and not _binding.is_empty():
		ExpiredGames.note(str(_binding.player_id), ExpiredGames.QUEUE_ROOM, str(room.room_id))
	elif Typed.equal(room.get("match_left"), true) and not _binding.is_empty():
		ExpiredGames.note(str(_binding.player_id), ExpiredGames.QUEUE_ROOM_LEFT, str(room.room_id))
	# Existing rooms begin at a read baseline. Only later remote activity is
	# marked unread, avoiding a false alert for the whole prior room history.
	if not _seen.has(key): _seen[key] = int(room.remote_activity_sequence)
	return key

## The friends asking this player into their duel party, as the latest read
## listed them: [{from, at}], oldest first.
func duel_invites() -> Array:
	return _duel_invites.duplicate(true) if _bind() else []

## When the read that listed duel_invites() was sent (ticks), or -1.
func duel_invites_sent_ms() -> int:
	return _duel_invites_sent_ms

## Call only after the destination room has loaded and rendered successfully.
func confirm_room_rendered(api_version: int, room_id: String) -> bool:
	if not _bind() or api_version != 2 or not Presence.valid_id(room_id): return false
	var identity := room_key(api_version,room_id)
	var found := false
	for row: Dictionary in _rooms:
		if row.api_version == api_version and row.room_id == room_id:
			_seen[identity] = int(row.remote_activity_sequence)
			found = true
	if found:
		_save()
		UnreadMarks.shared().touch()
	return found

func unread(room: Dictionary) -> bool:
	return is_unread(room,_seen)

## The rooms the server last listed (this client's saved copy), each with the
## server's own status. Never named or marked finished from this phone's
## records, as view() names a placeholder row from a saved replay.
func listed() -> Array[Dictionary]:
	if not _bind(): return []
	return _rooms.duplicate(true)

## Whether the saved server list holds any room.
func has_rooms() -> bool:
	return _bind() and not _rooms.is_empty()

## True when the latest successful server read listed this room, so its status
## is current enough to close or remove it.
func confirmed(room: Dictionary) -> bool:
	if stale or not _bind(): return false
	var key := room_key(int(room.get("api_version",0)),str(room.get("room_id","")))
	# A room from an older page was read when that page loaded, not by the latest read.
	if _older.has(key): return false
	for row: Dictionary in _rooms:
		if room_key(int(row.api_version),str(row.room_id)) == key: return true
	return false

## Takes a room off this player's list on this device. A finished room stays
## linked on the server (so identity deletion still erases it); new activity in
## it, such as the friend replaying, brings it back.
func hide(room: Dictionary) -> void:
	if not _bind(): return
	var key := room_key(int(room.get("api_version",0)),str(room.get("room_id","")))
	# The room as the list has it now: a card drawn before a later read holds
	# an older count, and hiding at that count let the newer activity show it.
	var sequence := int(room.get("remote_activity_sequence",0))
	for row: Dictionary in _rooms:
		if room_key(int(row.api_version),str(row.room_id)) == key: sequence = maxi(sequence,int(row.get("remote_activity_sequence",0)))
	_hidden[key] = maxi(0,sequence)
	_save()

## Drops a room the server has closed or no longer links to this player.
func forget(api_version: int, room_id: String) -> void:
	if not _bind(): return
	var key := room_key(api_version,room_id)
	var kept: Array[Dictionary] = []
	for row: Dictionary in _rooms:
		if room_key(int(row.api_version),str(row.room_id)) != key: kept.append(row)
	_rooms = kept
	_older.erase(key)
	_seen.erase(key)
	# Local history may still carry the room; keep it off the list there too.
	_hidden[key] = FORGOTTEN
	_save()

## Finished rooms this player hid on this device that are still hidden, in the
## list's order. A forgotten room is not one of them.
func hidden_rooms() -> Array[Dictionary]:
	if not _bind(): return []
	var history := _local_rooms()
	var hidden := _resolved(_merge(_rooms,history),history).filter(func(room: Dictionary) -> bool:
		var key := room_key(int(room.get("api_version",0)),str(room.get("room_id","")))
		return room.get("status") == "completed" and _hidden.has(key) and int(_hidden[key]) < FORGOTTEN and not _shown(room))
	return ordered(hidden,_seen,_binding.player_id)

## Puts a hidden room back on the list.
func show_again(room: Dictionary) -> void:
	if not _bind(): return
	var key := room_key(int(room.get("api_version",0)),str(room.get("room_id","")))
	if not _hidden.has(key) or int(_hidden[key]) >= FORGOTTEN: return
	_hidden.erase(key)
	_save()

func _bind(force: bool = false) -> bool:
	var current := context()
	if current.is_empty():
		_binding = {}
		_duel_invites = []
		_next_offset = -1
		_older_next = 0
		_held_until = 0
		_older.clear()
		_rooms.clear()
		_seen.clear()
		_hidden.clear()
		stale = true
		return false
	if force or current != _binding:
		_binding = current
		_duel_invites = []
		_duel_invites_sent_ms = -1
		_next_offset = -1
		_older_next = 0
		_held_until = 0
		_older.clear()
		_rooms.clear()
		_seen.clear()
		_hidden.clear()
		stale = true
		_load()
	return true

func _load() -> void:
	var config: ConfigFile = AtomicFile.read_config(CACHE_PATH)
	if config == null: return
	var key := _cache_section()
	var value: Variant = config.get_value(key,"rooms",[])
	if value is Array and valid_page({"schema_version":1,"rooms":value},MAX_CACHED_ROOMS):
		for room: Dictionary in value:
			if not retired(room): _rooms.append(room.duplicate(true))
		var older: Variant = config.get_value(key,"older",[])
		if older is Array:
			for identity: Variant in older:
				if identity is String and identity.length() <= 40: _older[identity] = true
		var older_next: Variant = config.get_value(key,"older_next",0)
		if _older.size() > 0 and older_next is int and older_next >= -1: _older_next = older_next
	var seen: Variant = config.get_value(key,"seen",{})
	if seen is Dictionary:
		for identity: Variant in seen:
			var sequence: Variant = seen[identity]
			if identity is String and (sequence is int or sequence is float) and is_finite(sequence) and sequence >= 0 and sequence == floor(sequence): _seen[identity] = int(sequence)
	var hidden: Variant = config.get_value(key,"hidden",{})
	if hidden is Dictionary and hidden.size() <= 256:
		for identity: Variant in hidden:
			var sequence: Variant = hidden[identity]
			if identity is String and identity.length() <= 40 and (sequence is int or sequence is float) and is_finite(sequence) and sequence >= 0: _hidden[identity] = int(sequence)

func _save() -> void:
	var config: ConfigFile = AtomicFile.read_config(CACHE_PATH)
	if config == null: config = ConfigFile.new()
	var key := _cache_section()
	config.set_value(key,"rooms",_rooms)
	config.set_value(key,"older",_older.keys())
	config.set_value(key,"older_next",_older_next)
	config.set_value(key,"seen",_seen)
	# Bounded, newest kept: the oldest entries hide rooms long gone from the list.
	while _hidden.size() > 256: _hidden.erase(_hidden.keys()[0])
	config.set_value(key,"hidden",_hidden)
	AtomicFile.write_text(CACHE_PATH,config.encode_to_text())

func _cache_section() -> String:
	return "inbox_" + (_binding.server + "|" + _binding.player_id).sha256_text()

func _normalize_room(value: Dictionary) -> Dictionary:
	# The server keeps a nested, versioned metadata contract. Convert it into a
	# compact view model only after validating that contract.
	if value.has("chapter_key"):
		return value.duplicate(true)
	var chapter: Dictionary = value.get("chapter",{})
	var membership: Dictionary = value.get("membership",{})
	# A room the server cannot read sends a null chapter id.
	var id: Variant = chapter.get("id")
	var chapter_key: String = id if id is String else ""
	if not chapter_key.contains("@") and not RoomChapterTitle.key(chapter_key, chapter.get("version")).is_empty():
		# Registry keys are "<id>@<version>"; the server sends them separately.
		chapter_key = RoomChapterTitle.key(chapter_key, chapter.get("version"))
	# A chapter this build does not know keeps a name made from its id.
	var unknown := chapter_key.get_slice("@",0).replace("-"," ").capitalize() if not chapter_key.is_empty() else UNAVAILABLE_TITLE
	var title := RoomChapterTitle.title(chapter_key, unknown)
	var members: Array[String] = []
	for key: String in ["host_id","guest_id"]:
		var member: Variant = membership.get(key)
		if member is String and not member.is_empty(): members.append(member)
	_note_partner_name(value, membership)
	var timestamp := 0
	var activity: Variant = value.get("activity_at")
	if activity is String and not activity.is_empty():
		timestamp = int(Time.get_unix_time_from_datetime_string(activity))
	return {
		"api_version":int(value.get("api_version",0)),
		"room_id":str(value.get("room_id","")),
		"chapter_key":chapter_key if not chapter_key.is_empty() else "unknown",
		"chapter_title":title,
		"member_ids":members,
		"status":str(value.get("status","unavailable")),
		"revision":int(value.get("revision",0)) if value.get("revision") != null else 0,
		"remote_activity_sequence":int(value.get("remote_activity_sequence",0)),
		"activity_at":timestamp,
		"family":str(value.get("family","unknown")),
	}.merged({"partner_left":true} if Typed.equal(value.get("partner_left"), true) else {}).merged(_partner_reaction(value)).merged(_partner_line(value)).merged({"redo":value.redo.duplicate()} if valid_redo(value.get("redo")) else {}).merged(_open_turns(value)).merged({"hard":true} if Typed.equal(value.get("hard"), true) else {}).merged({"duel":true} if Typed.equal(value.get("duel"), true) else {})

## An open turns room in play (to clients that send X-AfterYou-Open-Turns): its
## turn and cap, and the slot that played turn 1, worked out from whose turn
## it is now, so the room list draws the same turn line as the room
## (presentation/kit/turn_line.gd). {} for any other room.
static func _open_turns(value: Dictionary) -> Dictionary:
	var open: Variant = value.get("open_turns")
	if not valid_open_turns(open) or value.get("status") not in ["your_turn","waiting_for_their_turn"] or not value.get("membership") is Dictionary: return {}
	var mine := "p0" if Typed.equal(value.membership.get("you_are_host"), true) else "p1"
	var playing := mine if value.status == "your_turn" else ("p1" if mine == "p0" else "p0")
	var first := playing if int(open.turn) % 2 == 1 else ("p1" if playing == "p0" else "p0")
	return {"open_turns": {"turn": int(open.turn), "cap": int(open.cap), "first_slot": first}}

## The server's open_turns on a room list entry: {turn, cap}, the turn within the cap.
static func valid_open_turns(value: Variant) -> bool:
	return value is Dictionary and value.size() == 2 and _nonnegative_integer(value.get("turn")) and _nonnegative_integer(value.get("cap")) and value.turn >= 1 and value.cap >= 2 and value.cap <= 20 and value.turn <= value.cap

## A kept room's open_turns (the mapped shape): {turn, cap, first_slot}.
static func _valid_kept_open_turns(value: Variant) -> bool:
	return value is Dictionary and value.size() == 3 and valid_open_turns({"turn": value.get("turn"), "cap": value.get("cap")}) and value.get("first_slot") in ["p0","p1"]

## A room's current redo request on Home (to clients that send X-AfterYou-Room-Redo):
## {state: asked_you | you_asked | kept, stage_index}, or a start over request the same way with a
## start_over_ prefix (to clients that send X-AfterYou-Redo-Extras). Never any ids.
static func valid_redo(value: Variant) -> bool:
	return value is Dictionary and value.size() == 2 and value.get("state") in ["asked_you","you_asked","kept","start_over_asked_you","start_over_you_asked","start_over_kept"] and _nonnegative_integer(value.get("stage_index")) and value.stage_index < 64

## The friend's end-of-run face on their latest turn (presentation only), with
## their spirit's colour (the host's slot is p0, the guest's p1). A face this
## build does not know shows as Catalog.FALLBACK_FACE (reaction_catalog.gd).
static func _partner_reaction(value: Dictionary) -> Dictionary:
	var face := EndReactionStore.Catalog.shown_face(value.get("partner_reaction"))
	if face.is_empty() or not value.get("membership") is Dictionary: return {}
	return {"partner_reaction": {"face": face, "color": SpiritLook.SLOT_COLOR_NAMES["p1" if Typed.equal(value.membership.get("you_are_host"), true) else "p0"]}}

## The friend's quick chat line on their latest turn (to clients that send X-AfterYou-Chat), as its
## wire form; a line this build does not know is dropped (core/physical/chat_lines.gd).
static func _partner_line(value: Dictionary) -> Dictionary:
	if ChatLines.parse_code(value.get("partner_line")).is_empty() or not value.get("membership") is Dictionary: return {}
	return {"partner_line": {"line": value.partner_line, "color": SpiritLook.SLOT_COLOR_NAMES["p1" if Typed.equal(value.membership.get("you_are_host"), true) else "p0"]}}

## The room partner's display name an entry carries (to clients that send
## X-AfterYou-Display-Names while the server shows names), kept for every screen.
func _note_partner_name(value: Dictionary, membership: Dictionary) -> void:
	if not value.has("partner_name") or _binding.is_empty(): return
	var partner: Variant = membership.get("guest_id") if Typed.equal(membership.get("you_are_host"), true) else membership.get("host_id")
	if partner is String and partner != _binding.player_id: DisplayNames.shared().note_partner(str(_binding.server), str(_binding.player_id), partner, value.partner_name, str(value.get("room_id", "")))

## How many of the optional keys a room carries: partner_left (true only, to
## clients that send X-AfterYou-Room-Leave), hard (true only, a Hard room, to clients
## that send X-AfterYou-Room-Hard), partner_reaction (to clients that
## send X-AfterYou-End-Reactions while the server shows them) and partner_name
## (to clients that send X-AfterYou-Display-Names while the server shows them).
static func _optional_keys(value: Dictionary) -> int:
	return int(value.has("partner_left")) + int(value.has("partner_reaction")) + int(value.has("partner_line")) + int(value.has("partner_name")) + int(value.has("redo")) + int(value.has("open_turns")) + int(value.has("hard")) + int(value.has("duel")) + int(value.has("expired")) + int(value.has("match_left"))

static func room_key(api_version: int, room_id: String) -> String:
	return str(api_version) + ":" + room_id

static func is_unread(room: Dictionary, seen: Dictionary) -> bool:
	var key := room_key(int(room.get("api_version",0)),str(room.get("room_id","")))
	return int(room.get("remote_activity_sequence",0)) > int(seen.get(key,room.get("remote_activity_sequence",0)))

static func ordered(rooms: Array, seen: Dictionary, current_player: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for value: Variant in rooms:
		if value is Dictionary: result.append(value.duplicate(true))
	result.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		var au := is_unread(a,seen)
		var bu := is_unread(b,seen)
		if au != bu: return au
		var at := int(a.get("activity_at",0))
		var bt := int(b.get("activity_at",0))
		if at != bt: return at > bt
		return str(a.get("room_id","")) < str(b.get("room_id","")))
	return result

static func valid_page(value: Variant, max_rooms: int = 100) -> bool:
	if not value is Dictionary or value.size() != 2 + int(value.has("duel_invites")) + int(value.has("friend_requests")) or not Typed.equal(value.get("schema_version"), 1) or not value.get("rooms") is Array or value.rooms.size() > max_rooms: return false
	if value.has("duel_invites") and not valid_duel_invites(value.duel_invites): return false
	# The first page's count of friend requests waiting (to clients that send X-AfterYou-Friend-Requests); the server caps it at 10.
	if value.has("friend_requests") and (not Typed.whole_number(value.friend_requests) or value.friend_requests < 0 or value.friend_requests > 50): return false
	var keys := {}
	for item: Variant in value.rooms:
		if not valid_server_room(item) and not valid_room(item): return false
		var key := room_key(int(item.api_version),str(item.room_id))
		if keys.has(key): return false
		keys[key] = true
	return true

## The first page's duel party invites (to clients that send X-AfterYou-Duel-Invites):
## [{from: a friend's id, at: when they asked, server ms}], at most 8 (backend duels/rules.ts MAX_PARTY_INVITES).
static func valid_duel_invites(value: Variant) -> bool:
	if not value is Array or value.size() > 8: return false
	for item: Variant in value:
		if not item is Dictionary or item.size() != 2 or not Presence.valid_id(item.get("from")) or not Typed.whole_number(item.get("at")) or item.at < 0: return false
	return true

static func valid_server_room(value: Variant) -> bool:
	# partner_left (true only) and partner_reaction (a short face id) are optional.
	if not value is Dictionary or value.size() != 9 + _optional_keys(value) or not Typed.equal(value.get("partner_left",true), true): return false
	if value.has("partner_reaction") and (not value.partner_reaction is String or value.partner_reaction.length() > 24): return false
	if value.has("partner_line") and (not value.partner_line is String or value.partner_line.length() > 12): return false
	if value.has("redo") and not valid_redo(value.redo): return false
	if value.has("open_turns") and not valid_open_turns(value.open_turns): return false
	if value.has("hard") and not Typed.equal(value.hard, true): return false
	if value.has("duel") and not Typed.equal(value.duel, true): return false
	if value.has("expired") and not Typed.equal(value.expired, true): return false
	if value.has("match_left") and not Typed.equal(value.match_left, true): return false
	# A name is only checked for shape; one that breaks the name rules is ignored later.
	if value.has("partner_name") and value.partner_name != null and (not value.partner_name is String or value.partner_name.length() > 64): return false
	if not value.get("room_id") is String or not Presence.valid_id(value.room_id): return false
	if value.get("family") not in ["legacy","relay","story","unknown"]: return false
	var version: Variant = value.get("api_version")
	if not (version is int or version is float) or version < 0 or version > 4: return false
	if not value.get("chapter") is Dictionary or value.chapter.size() != 2: return false
	if value.chapter.get("id") != null and (not value.chapter.id is String or value.chapter.id.length() > 80): return false
	if value.chapter.get("version") != null and (not _nonnegative_integer(value.chapter.version)): return false
	if not value.get("membership") is Dictionary or value.membership.size() != 3: return false
	var membership: Dictionary = value.membership
	for field: String in ["host_id","guest_id"]:
		if membership.get(field) != null and (not membership[field] is String or not Presence.valid_id(membership[field])): return false
	if not membership.get("you_are_host") is bool: return false
	if membership.host_id == null and membership.guest_id == null and value.status not in ["unavailable","closed"]: return false
	if value.get("status") not in ["waiting_for_friend","your_turn","waiting_for_their_turn","completed","unavailable","closed"]: return false
	if value.get("revision") != null and not _nonnegative_integer(value.revision): return false
	if not _nonnegative_integer(value.get("remote_activity_sequence")): return false
	if value.get("activity_at") != null and (not value.activity_at is String or value.activity_at.length() > 40): return false
	return true

static func _nonnegative_integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 and value == floor(value)

static func valid_room(value: Variant) -> bool:
	if not value is Dictionary or value.size() not in [9 + _optional_keys(value), 10 + _optional_keys(value)] or not Typed.equal(value.get("partner_left",true), true): return false
	if value.has("partner_reaction"):
		var reaction: Variant = value.partner_reaction
		if not reaction is Dictionary or reaction.size() != 2 or not EndReactionStore.is_face(reaction.get("face")) or reaction.get("color") not in ["peach","mint"]: return false
	if value.has("partner_line"):
		var said: Variant = value.partner_line
		if not said is Dictionary or said.size() != 2 or ChatLines.parse_code(said.get("line")).is_empty() or said.get("color") not in ["peach","mint"]: return false
	if value.has("redo") and not valid_redo(value.redo): return false
	if value.has("open_turns") and not _valid_kept_open_turns(value.open_turns): return false
	if value.has("hard") and not Typed.equal(value.hard, true): return false
	if value.has("duel") and not Typed.equal(value.duel, true): return false
	if not value.get("api_version") is int and not value.get("api_version") is float: return false
	if value.api_version not in [1,2] or not Presence.valid_id(value.get("room_id")): return false
	if not value.get("chapter_key") is String or value.chapter_key.is_empty() or value.chapter_key.length() > 80: return false
	if not value.get("chapter_title") is String or value.chapter_title.length() > 100: return false
	if not value.get("member_ids") is Array or value.member_ids.size() > 2: return false
	var members := {}
	for member: Variant in value.member_ids:
		if not Presence.valid_id(member) or members.has(member): return false
		members[member] = true
	if value.get("status") not in ["waiting_for_friend","your_turn","waiting_for_their_turn","completed","unavailable","closed"]: return false
	for field: String in ["revision","remote_activity_sequence","activity_at"]:
		var number: Variant = value.get(field)
		if not (number is int or number is float) or not is_finite(number) or number < 0 or number != floor(number): return false
	if value.has("family") and value.family not in ["legacy","relay","story","unknown"]: return false
	return true
