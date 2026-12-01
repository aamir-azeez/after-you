extends SceneTree
const Session = preload("res://services/relay_online_session.gd")
const Registry = preload("res://services/chapter_registry.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
const OTHER := "SSSSSSSSSSSSSSSSSSSSSS"

class MemoryStore:
	extends RefCounted
	var values: Dictionary = {}
	var reads := 0
	var fail_next_lobby_scope := ""
	func load_scope(scope: String) -> Dictionary:
		reads += 1
		return {"ok":true,"found":values.has(scope),"value":values.get(scope,{}).duplicate(true)}
	func save_scope(scope: String, value: Dictionary) -> Dictionary:
		if scope == fail_next_lobby_scope:
			fail_next_lobby_scope = ""
			return {"ok":false}
		values[scope] = value.duplicate(true)
		return {"ok":true}

class Identity:
	extends RefCounted
	var player := GUEST
	var epoch := 1
	func current() -> Dictionary:
		return {"ready":true,"player_id":player,"epoch":epoch}

class Api:
	extends Node
	signal release
	var player_id := GUEST
	var device_token := "synthetic-token"
	var base_url := "https://synthetic.invalid"
	var busy := false
	var listed: Array = []
	var fail_list := false
	var hold_read := false
	var lookup: Dictionary = {}
	func request_json(_method: int, path: String, _body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		busy = true
		if hold_read:
			hold_read = false
			await release
		busy = false
		if path == "/v2/capabilities":
			var descriptor := Registry.descriptor(Registry.RELAY)
			return {"ok":true,"data":{"api_version":2,"recording_version":2,"simulation_version":2,"mutations_enabled":true,"validation":"structural_client_replay_required","chapters":[{"level_id":descriptor.level_id,"level_version":descriptor.level_version,"definition_hash":descriptor.definition_hash,"premium":false}]}}
		if path == "/v2/rooms":
			return {"ok":false,"status":503,"code":"unavailable"} if fail_list else {"ok":true,"data":{"rooms":listed.duplicate(true)}}
		var id := path.get_file()
		return {"ok":true,"status":200,"data":lookup[id].duplicate(true)} if lookup.has(id) else {"ok":false,"status":404,"code":"room_not_found"}

var checks := 0
var failures := 0
func _initialize() -> void:
	_run.call_deferred()
func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
func _room(id: String, hosted: bool = false) -> Dictionary:
	var chapter := Registry.descriptor(Registry.RELAY)
	var level := Registry.definition(Registry.RELAY)
	var value := {"api_version":2,"schema_version":2,"room_id":id,"revision":1,"branch":0,"stage_index":0,
		"level_id":chapter.level_id,"level_version":chapter.level_version,"definition_hash":chapter.definition_hash,
		"host_id":GUEST if hosted else HOST,"guest_id":HOST if hosted else GUEST,
		"checkpoint":JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/relay-isles-v3-initial-checkpoint.json")),
		"a_turn_id":null,"completed_pair_ids":[],"invite_expires_at":"2026-09-28T00:00:00Z","created_at":"2026-09-21T00:00:00Z","updated_at":"2026-09-27T00:00:00Z",
		"active_role":"a","first_player_id":GUEST if hosted else HOST,"active_player_id":GUEST if hosted else HOST,
		"player_slot":"p0" if hosted else "p1","stage_id":level.stages[0].id,"recording_a":null,"validation":"structural_client_replay_required","simulation_version":int(level.simulation_version),
		"open_turns":{"turn":1,"cap":OpenTurns.cap(level.stages[0]),"must_finish":false,"pass_bytes":262144,"turn_hashes":[],"newest":null,"closing":null}}
	if hosted: value["invite_code"] = "A1".repeat(10)
	return value
func _run() -> void:
	await _summary_resolution_boundaries()
	await _room_before_update()
	var api := Api.new()
	root.add_child(api)
	var identity := Identity.new()
	var store := MemoryStore.new()
	var scope := "relay-lobby-v2:" + GUEST
	store.values[scope] = {"schema_version":1,"owner_player_id":GUEST,"room_ids":[ROOM],"last_room":ROOM,"pending":{}}
	var session := Session.new(api, identity.current, store)
	_check(session.room_ids().is_empty(), "Cold local hints are not presented as authenticated visible rooms")
	api.listed = [_room(OTHER, true), _room(ROOM)]
	api.lookup = {ROOM:_room(ROOM),OTHER:_room(OTHER)}
	_check(await session.load_lobby(), "A guest and hosted room both load through the same authenticated list")
	var summaries := session.room_summaries()
	_check(session.room_ids() == [ROOM, OTHER], "The most recently opened guest room appears first")
	_check(summaries.size() == 2 and not summaries[0].hosted and summaries[1].hosted, "Summary keeps guest memberships without host-only filtering")
	_check(summaries[0].title == "The Relay Isles" and summaries[0].last_opened, "Summary has the established title and last-opened marker")
	# Main checks the unproven last room once before any room action.
	_check(await session.prepare_archived_navigation(), "The saved last room is checked once")
	_check(await session.open_room(OTHER), "A recent room opens directly without its expired invitation")
	_check(not session.room_summaries().is_empty() and Canonical.same(session.room_summaries()[0], {"room_id":OTHER,"title":"The Relay Isles","hosted":false,
		"active_role":"a","updated_at":"2026-09-27T00:00:00Z","last_opened":true}) and session._room_chapters.get(OTHER) == Registry.RELAY,
		"Direct authenticated open publishes every summary field and its resolved chapter")
	_check(session.room_ids() == [OTHER, ROOM], "Opening a room moves it to the front of the durable recent order")
	var saved_journal: Dictionary = store.values["relay-room-v2:" + GUEST + ":" + OTHER].duplicate(true)
	session = Session.new(api, identity.current, store)
	_check(await session.load_lobby() and session.room_ids() == [OTHER, ROOM], "Reconnection restores guest recent ordering")
	api.listed = [_room(ROOM)]
	_check(await session.load_lobby() and session.room_ids() == [ROOM], "Server-hidden or deleted rooms do not survive through local index hints")
	_check(session.last_room() == OTHER and Canonical.same(saved_journal, store.values["relay-room-v2:" + GUEST + ":" + OTHER]), "Removing a list hint preserves selected recovery target and its journal")
	api.fail_list = true
	_check(not await session.load_lobby() and session.room_summaries().is_empty(), "Failed refresh cannot show an old room as currently accessible")
	api.fail_list = false
	api.listed = [_room(ROOM)]
	_check(await session.load_lobby(), "Successful manual refresh restores currently accessible guest room")
	# The selected room lost its standalone proof with its list row; Main checks it
	# once before any room action.
	_check(await session.prepare_archived_navigation() and session.last_room() == OTHER, "The pruned selected room is checked once and kept")
	api.lookup.erase(ROOM)
	_check(not await session.open_room(ROOM) and session.last_room() == OTHER, "A now-deleted room is refused after its direct authenticated read fails")
	_check(session.room_ids().is_empty() and session.room_summaries().is_empty(), "Its row is dropped at once, before the next refresh")
	api.listed = []
	_check(await session.load_lobby() and session.room_ids().is_empty(), "The next refresh drops the deleted room")
	api.lookup[ROOM] = _room(ROOM)
	# The list dropped the selected room too, and with it the proof from its
	# read. A room action is refused, with a reason, until it is checked again;
	# Main checks after every list refresh, so its tap goes on.
	_check(not await session.open_room(ROOM) and session.last_error == preload("res://presentation/player_copy.gd").MAIN_571E92F64ED1, "An unlisted selected room is not trusted without a new check")
	_check(await session.prepare_archived_navigation() and session.last_room() == OTHER, "The check reads it again and keeps it")
	_check(await session.open_room(ROOM), "Same room can recover without discarding its saved state")
	api.hold_read = true
	var completed := {"done":false,"value":true}
	_open_into(session, completed)
	_check(api.busy, "Identity replacement test holds an actual asynchronous room read")
	identity.player = HOST
	identity.epoch += 1
	api.player_id = HOST
	session.invalidate_identity()
	api.release.emit()
	await process_frame
	_check(completed.done and not completed.value and session.room_ids().is_empty(), "An old-identity room read cannot repopulate recent rooms")
	api.queue_free()
	await process_frame
	print("After You recent rooms: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
## A room made before its level's definition changed (published High and Low @1, since replaced by @2,
## before every lever became solid; ChapterRegistry.retired), kept on this phone
## as the last room mid-stage: it holds no other room, it is named but never
## opens, its kept bytes stay, and a join to a friend's such room settles
## instead of holding the lobby.
const OLD := "OOOOOOOOOOOOOOOOOOOOOO"
const OLD_HASH := "6aa907e802c92445745a6452c6ec0850dd8e98724e689b58a8ec82915fb08956"
const CODE := "A1A1A1A1A1A1A1A1A1A1"
static func _before_update(room: Dictionary) -> Dictionary:
	var value := room.duplicate(true)
	value.level_id = "high-and-low"
	value.level_version = 1
	value.definition_hash = OLD_HASH
	return value
func _room_before_update() -> void:
	var api := Api.new()
	root.add_child(api)
	var identity := Identity.new()
	var store := MemoryStore.new()
	var scope := "relay-lobby-v2:" + GUEST
	store.values[scope] = {"schema_version":1,"owner_player_id":GUEST,"room_ids":[OLD,ROOM],"last_room":OLD,"pending":{}}
	var session := Session.new(api, identity.current, store)
	api.listed = [_room(OLD), _room(ROOM)]
	api.lookup = {OLD:_room(OLD), ROOM:_room(ROOM)}
	_check(await session.load_lobby() and await session.prepare_archived_navigation() and await session.open_room(OLD), "The room opens and is kept here mid-stage")
	var kept_scope := "relay-room-v2:" + GUEST + ":" + OLD
	var kept: Dictionary = store.values[kept_scope].duplicate(true)
	kept.snapshot = _before_update(kept.snapshot)
	store.values[kept_scope] = kept.duplicate(true)
	_check(Registry.retired(kept.snapshot) and not Registry.retired(_room(ROOM)) and Registry.resolve(kept.snapshot).is_empty(), "The kept room names a level this build plays under another definition")
	# The update: a new session over the same saves, the server's room still on the old definition.
	api.listed = [_before_update(_room(OLD)), _room(ROOM)]
	api.lookup = {OLD:_before_update(_room(OLD)), ROOM:_room(ROOM)}
	session = Session.new(api, identity.current, store)
	_check(await session.load_lobby() and await session.prepare_archived_navigation() and session.last_room().is_empty(), "The list loads with the old room in it, and it is no longer the room to go back to")
	var old_row: Array = session.room_summaries().filter(func(row: Dictionary) -> bool: return row.room_id == OLD)
	_check(old_row.size() == 1 and old_row[0].title == str(Registry.descriptor("high-and-low@2").title) and old_row[0].get("before_update", false) and session.room_before_update(OLD) and not session.room_before_update(ROOM), "The old room keeps its level's name and says it is from before the update: " + str(old_row))
	_check(not await session.open_room(OLD) and session.last_error == PlayerCopy.ROOM_BEFORE_UPDATE, "Opening it says to host a new room")
	_check(await session.open_room(ROOM) and not session.coordinator.read_only, "Another room still opens behind it: " + session.last_error)
	_check(Canonical.same(store.values[kept_scope], kept), "The old room's kept bytes are left as they were")
	_check(session.can_leave(), "The friends screen can still be left: " + session.last_error)
	# Kept as the last room on a phone that never proved it: the check lets it go.
	store.values[scope] = {"schema_version":1,"owner_player_id":GUEST,"room_ids":[OLD,ROOM],"last_room":OLD,"pending":{}}
	session = Session.new(api, identity.current, store)
	_check(await session.load_lobby() and await session.prepare_archived_navigation() and session.last_room().is_empty() and session.last_error.is_empty(), "An unproven old last room is let go at its check: " + session.last_error)
	_check(await session.open_room(ROOM) and Canonical.same(store.values[kept_scope], kept), "Another room opens and the old room's bytes stay")
	# A friend's room from an older app: the join settles at once.
	var joined_id := ("v2:" + CODE).sha256_text().substr(0, 22)
	api.lookup["join"] = _before_update(_room(joined_id))
	_check((await session.join_room("room-" + CODE)).is_empty() and session.last_error == PlayerCopy.JOIN_BEFORE_UPDATE, "Joining it says the friend needs to update: " + session.last_error)
	_check(session._index.pending.is_empty() and store.values[scope].pending.is_empty(), "The join is not kept to hold the lobby")
	api.lookup["join"] = _room(joined_id)
	api.lookup[joined_id] = _room(joined_id)
	_check(not (await session.join_room("room-" + CODE)).is_empty(), "A join of a current room goes on: " + session.last_error)
	api.queue_free()
	await process_frame

func _open_into(session: RefCounted, result: Dictionary) -> void:
	result.value = await session.open_room(ROOM)
	result.done = true

func _summary_resolution_boundaries() -> void:
	var api := Api.new()
	root.add_child(api)
	var identity := Identity.new()
	var store := MemoryStore.new()
	var scope := "relay-lobby-v2:" + GUEST
	store.values[scope] = {"schema_version":1,"owner_player_id":GUEST,"room_ids":[OTHER,ROOM],"last_room":ROOM,"pending":{}}
	# Listing has no authority to interpret or rewrite an unselected recovery journal.
	var journal_scope := "relay-room-v2:" + GUEST + ":" + OTHER
	var held_journal := {"future_version":99,"pending":{"operation_key":"retained-operation","body":{"retained":true}}}
	store.values[journal_scope] = held_journal.duplicate(true)
	var session := Session.new(api, identity.current, store)
	var known := _room(ROOM)
	var unknown := _room(OTHER,true)
	unknown.level_id = "future-chapter"
	unknown.level_version = 17
	unknown.definition_hash = "f".repeat(64)
	unknown.active_role = "b"
	unknown.active_player_id = HOST
	unknown.updated_at = "2026-09-28T10:30:00Z"
	api.listed = [unknown,known]
	var input_hash := Canonical.digest(api.listed)
	var known_hash := Canonical.digest(known)
	var unknown_hash := Canonical.digest(unknown)
	_check(await session.load_lobby(), "Known and unknown member chapter descriptors both remain listable")
	_check(session.room_ids() == [ROOM,OTHER] and Canonical.same(session._room_chapters,{ROOM:Registry.RELAY,OTHER:""}),
		"Unknown descriptor keeps an empty resolved key while the last opened room stays first")
	_check(Canonical.same(session.room_summaries(),[
		{"room_id":ROOM,"title":"The Relay Isles","hosted":false,"active_role":"a","updated_at":"2026-09-27T00:00:00Z","last_opened":true},
		{"room_id":OTHER,"title":"Saved chapter","hosted":true,"active_role":"b","updated_at":"2026-09-28T10:30:00Z","last_opened":false}]),
		"Unknown chapter fallback preserves all independently reported summary fields")
	_check(Canonical.digest(api.listed) == input_hash and Canonical.digest(known) == known_hash and Canonical.digest(unknown) == unknown_hash,
		"Listing leaves the supplied room array and its original dictionaries unchanged")
	var duplicate_unknown: Dictionary = unknown.duplicate(true)
	duplicate_unknown.room_id = ROOM
	for known_last: bool in [false,true]:
		api.listed = [duplicate_unknown if known_last else known, _room(OTHER,true), known if known_last else duplicate_unknown]
		input_hash = Canonical.digest(api.listed)
		_check(await session.load_lobby(), "A repeated ID accepts the last known or unknown descriptor")
		_check(session.room_ids() == [ROOM,OTHER] and store.values[scope].room_ids == [ROOM,OTHER],
			"Duplicate rows neither repeat an ID nor disturb durable and last-opened order")
		_check(Canonical.same(session._room_chapters,{ROOM:Registry.RELAY if known_last else "",OTHER:Registry.RELAY}) and
			not session.room_summaries().is_empty() and Canonical.same(session.room_summaries()[0],{"room_id":ROOM,"title":"The Relay Isles" if known_last else "Saved chapter",
			"hosted":not known_last,"active_role":"a" if known_last else "b","updated_at":"2026-09-27T00:00:00Z" if known_last else "2026-09-28T10:30:00Z","last_opened":true}),
			"The final duplicate supplies the complete summary and matching chapter key")
		_check(Canonical.digest(api.listed) == input_hash and Canonical.digest(known) == known_hash and Canonical.digest(unknown) == unknown_hash,
			"Resolving duplicate rows does not mutate any original input")
	var nonmember := _room(OTHER)
	nonmember.guest_id = HOST
	for trailing: Dictionary in [{"api_version":2,"room_id":"invalid"},nonmember]:
		api.listed = [known,_room(OTHER,true)]
		_check(await session.load_lobby(), "A valid lobby is visible before the rejected trailing-row refresh")
		var trailing_saved: Dictionary = store.values.duplicate(true)
		var trailing_selected: String = session.last_room()
		var trailing_index: Dictionary = session._index.duplicate(true)
		api.listed = [_room(OTHER,true),trailing]
		input_hash = Canonical.digest(api.listed)
		_check(not await session.load_lobby(), "An invalid or nonmember trailing row rejects the whole refresh")
		_check(session.room_ids().is_empty() and session.room_summaries().is_empty() and session._room_chapters.is_empty(),
			"Rejected refresh publishes neither partial summaries nor chapter keys")
		_check(Canonical.same(trailing_saved,store.values) and Canonical.same(trailing_index,session._index) and session.last_room() == trailing_selected and Canonical.digest(api.listed) == input_hash,
			"Rejected trailing rows preserve the index, selected recovery target, held journal and inputs")
	api.listed = [known,_room(OTHER,true)]
	_check(await session.load_lobby(), "A valid refresh recovers after rejected list rows")
	var saved: Dictionary = store.values.duplicate(true)
	var index: Dictionary = session._index.duplicate(true)
	var selected: String = session.last_room()
	api.listed = [unknown]
	input_hash = Canonical.digest(api.listed)
	store.fail_next_lobby_scope = scope
	_check(not await session.load_lobby() and store.fail_next_lobby_scope.is_empty(), "Exactly the next lobby save is refused")
	_check(Canonical.same(saved,store.values) and Canonical.same(index,session._index) and session.last_room() == selected,
		"A failed lobby save preserves all durable data and the previous selection")
	_check(session.room_ids().is_empty() and session.room_summaries().is_empty() and session._room_chapters.is_empty(),
		"A failed lobby save cannot publish observations cleared by the capability refresh")
	_check(await session.load_lobby(), "The same refresh succeeds after the one-shot lobby write failure")
	_check(session.room_ids() == [OTHER] and store.values[scope].room_ids == [OTHER] and session.last_room() == ROOM and
		Canonical.same(session._room_chapters,{OTHER:""}) and Canonical.same(session.room_summaries(),[
		{"room_id":OTHER,"title":"Saved chapter","hosted":true,"active_role":"b","updated_at":"2026-09-28T10:30:00Z","last_opened":false}]),
		"Recovery publishes the complete unknown summary without changing the hidden last-room target")
	_check(Canonical.same(held_journal,store.values[journal_scope]) and Canonical.digest(api.listed) == input_hash and Canonical.digest(unknown) == unknown_hash,
		"Recovery leaves the held pending journal and source rooms untouched")
	api.free()
