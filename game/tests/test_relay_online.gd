extends SceneTree

const Main = preload("res://main.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Usernames = preload("res://services/usernames.gd")
const RoomEntry = preload("res://tests/room_entry.gd")
const Preview = preload("res://relay_preview.gd")
const RoomActions = preload("res://presentation/room_actions.gd")
const RoomPageBuilder = preload("res://presentation/room_page_builder.gd")
const Session = preload("res://services/relay_online_session.gd")
const DiskStore = preload("res://services/relay_online_store.gd")
const Save = preload("res://services/local_save.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Recordings = preload("res://core/physical/recording_primitives.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const Connectivity = preload("res://services/connectivity.gd")
const DuelModel = preload("res://services/duel_model.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const LeaderboardScreen = preload("res://presentation/leaderboard_screen.gd")
const DuelsClient = preload("res://services/duels_client.gd")
const LeaderboardClient = preload("res://services/leaderboard_client.gd")
const Icons = preload("res://presentation/kit/icons.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const KnownCheckpoints = preload("res://core/physical/known_checkpoints.gd")
## A paid chapter a guest can join without being able to host it.
const PAID := "long-way-home@3"
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const DisplayNames = preload("res://services/display_names.gd")
const NAMES_PATH := "user://friend_nicknames_relay_online_test.json"
const ROOM := "40173cc9d5bee436613f7a"

class SiblingProbe:
	extends Node
	var frames := 0
	func _process(_delta: float) -> void:
		frames += 1

class MemoryStore:
	extends RefCounted
	var values: Dictionary = {}
	var writes := 0
	var fail := false
	var fail_read_scope := ""
	func load_scope(scope: String) -> Dictionary:
		if scope == fail_read_scope:
			return {"ok":false}
		return {"ok":true,"found":values.has(scope),"value":values.get(scope,{}).duplicate(true)}
	func save_scope(scope: String, value: Dictionary) -> Dictionary:
		if fail:
			return {"ok":false}
		writes += 1
		values[scope] = JSON.parse_string(JSON.stringify(value))
		return {"ok":true}

class Identity:
	extends RefCounted
	var player := HOST
	var epoch := 1
	var ready := true
	func get_value() -> Dictionary:
		return {"ready":ready,"player_id":player,"epoch":epoch}

## The open turns server double, keeping every turn whole so a phone that never
## saw one (a fresh sign-in on the same device) gets it back at once.
class RoomServer:
	extends "res://tests/open_turns_server.gd"
	func _stub(_named: String) -> void:
		pass

class FakeApi:
	extends Node
	signal release
	## Each stage's turns in play order: a first turn, a pass, then the closing turn.
	const TURNS := [["relay-a", "relay-b", "relay-c"], ["garden-a", "garden-b", "garden-c"]]
	## The checkpoint each closing turn reaches.
	const REACHES := {"relay-c": "relay-checkpoint", "garden-c": "final-checkpoint"}
	var player_id := HOST
	var device_token := "synthetic-device-token"
	var base_url := "https://synthetic.invalid"
	var busy := false
	var enabled := true
	var exists := false
	var joined := false
	var server: RoomServer = RoomServer.new(Registry.RELAY, ROOM, HOST, GUEST)
	var creation_keys: Dictionary = {}
	var calls: Array = []
	var drop_next := false
	var hold_next := false
	var responder: Callable
	var wrong_join := false
	var room_failure: Dictionary = {}
	var receipts: Dictionary:
		get: return server.receipts
	var revision: int:
		get: return server.revision
		set(value): server.revision = value
	func configured() -> bool:
		return true
	func request_json(method: int, path: String, body: Dictionary = {}, still: Callable = Callable()) -> Dictionary:
		return await request_json_with_headers(method, path, body, PackedStringArray(), still)
	func request_json_with_headers(method: int, path: String, body: Dictionary, headers: PackedStringArray, _still: Callable = Callable()) -> Dictionary:
		busy = true
		var captured := {"method":method,"path":path,"body":body.duplicate(true),"owner":player_id,"headers":headers}
		calls.append(captured)
		if hold_next:
			hold_next = false
			await release
		var response: Dictionary = responder.call(captured)
		busy = false
		if drop_next and method==HTTPClient.METHOD_POST:
			drop_next = false
			return {"ok":false,"status":0,"code":"connection_interrupted","error":"Synthetic interrupted response."}
		return JSON.parse_string(JSON.stringify(response))
	static func fixture(name: String) -> Dictionary:
		return JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/relay-isles-v3-" + name + ".json"))
	## Puts the room at stage `stage` with its first `turns` turns played and every
	## earlier stage closed, through the same server checks a phone's turns pass.
	## Leaves no receipts behind, so a test counts only its own turns.
	func play_to(stage: int, turns: int) -> void:
		server = RoomServer.new(Registry.RELAY, ROOM, HOST, GUEST)
		var names: Array = (TURNS[0] + TURNS[1]).slice(0, 3 * stage + turns)
		for name: String in names:
			var recording := fixture(name)
			var body := {"base_revision":server.revision,"idempotency_key":"seed-" + name,"branch":0,"recording":recording}
			if REACHES.has(name): body["checkpoint"] = KnownCheckpoints.flat(fixture(REACHES[name]))
			var answer: Dictionary = server._turn(HOST if recording.player_slot == "p0" else GUEST, body)
			if not answer.ok: push_error("Seeding turn %s failed: %s" % [name, answer.code])
		server.receipts.clear()

var fixtures: Dictionary = {}
var level := Registry.definition(Registry.RELAY)
var checks := 0
var failures := 0
var cleanup_paths: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	for name: String in FakeApi.TURNS[0] + FakeApi.TURNS[1]:
		fixtures[name] = FakeApi.fixture(name)
	await _adapter_lobby()
	await _adapter_holds()
	await _declined_hosting_can_join()
	await _capabilities_outage_line()
	await _waiting_viewers()
	await _real_ui_flow()
	await _old_turn_after_an_update()
	_disk_boundaries()
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	for path: String in cleanup_paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path+suffix):
				DirAccess.remove_absolute(path+suffix)
	# This accelerated multi-scene replay queues more audio than a single
	# soundscape test. Allow its audio-thread teardown before engine shutdown;
	# object disposal is asserted separately below, and exit errors still fail QA.
	await create_timer(2.0).timeout
	print("After You online Relay integration: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _api() -> FakeApi:
	var api := FakeApi.new()
	api.responder = _server.bind(api)
	root.add_child(api)
	return api

## The room as the server shows it to `owner`. Before the friend joins it names
## no guest, and a turn that would be the guest's waits for nobody yet.
func _snapshot(api: FakeApi, owner: String) -> Dictionary:
	var value: Dictionary = api.server.view(owner)
	# A room made without asking for other rules names none, as the server sends it.
	value.erase("simulation_version")
	if not api.joined:
		value.guest_id = null
		if value.active_player_id == GUEST: value.active_player_id = null
	return value

func _server(request: Dictionary, api: FakeApi) -> Dictionary:
	var path: String = request.path
	var body: Dictionary = request.body
	var owner: String = request.owner
	if path=="/v2/capabilities":
		var relay := Registry.descriptor(Registry.RELAY)
		return _ok({"api_version":2,"recording_version":2,"simulation_version":2,"mutations_enabled":api.enabled,"validation":"structural_client_replay_required","chapters":[{"level_id":relay.level_id,"level_version":relay.level_version,"definition_hash":relay.definition_hash,"premium":relay.premium,"simulation_version":relay.simulation_version,"recording_version":relay.recording_version}]})
	if path=="/v2/rooms" and request.method==HTTPClient.METHOD_GET:
		return _ok({"rooms":[_snapshot(api,owner)] if api.exists and (owner==HOST or api.joined) else []})
	if path=="/v2/rooms" and request.method==HTTPClient.METHOD_POST:
		api.creation_keys[body.idempotency_key] = true
		api.exists = true
		return _ok(_snapshot(api,owner))
	if path=="/v2/rooms/join":
		if not api.joined:
			api.joined = true
			api.revision += 1
		var joined_room := _snapshot(api,owner)
		if api.wrong_join:
			joined_room["room_id"] = "X".repeat(22)
		return _ok(joined_room)
	if path=="/v2/rooms/"+ROOM:
		if not api.room_failure.is_empty(): return api.room_failure.duplicate(true)
		# A known-room header acknowledges a closing turn, as the server reads it.
		api.server._read(owner, request.get("headers", PackedStringArray()))
		return _ok(_snapshot(api,owner))
	if "/operations/" in path:
		var key := path.get_file()
		return _ok({"receipt":api.receipts[key],"room":_snapshot(api,owner)}) if api.receipts.has(key) else {"ok":false,"status":404,"code":"operation_not_found"}
	if path.begins_with("/v2/rooms/"+ROOM+"/"):
		var answer: Dictionary = api.server.transport({"method":request.method,"path":path,"body":body,"headers":request.get("headers",PackedStringArray()),"owner_player_id":owner})
		if answer.get("ok",false) and answer.data is Dictionary and answer.data.has("room"): answer.data.room = _snapshot(api,owner)
		return answer
	return {"ok":false,"status":404,"code":"not_found","error":"Synthetic missing feature."}

func _adapter_lobby() -> void:
	var api := _api()
	var identity := Identity.new()
	var store := MemoryStore.new()
	var session := Session.new(api,identity.get_value,store)
	api.enabled = false
	_check(await session.load_lobby() and not session.mutations_enabled(),"Capabilities expose an explicit paused service")
	_check((await session.create_room()).is_empty() and api.creation_keys.is_empty(),"Disabled service never receives a create POST")
	api.enabled = true
	_check(await session.load_lobby(),"Matching catalog enables eligible chapter requests")
	store.fail = true
	_check((await session.create_room()).is_empty() and api.creation_keys.is_empty(),"Create is not sent if its key cannot first persist")
	store.fail = false
	api.drop_next = true
	_check((await session.create_room()).is_empty() and not session.pending_lobby().is_empty(),"Accepted create with lost response keeps exact pending request")
	var first: Dictionary = session.pending_lobby()
	session = Session.new(api,identity.get_value,store)
	_check(await session.load_lobby(),"A restarted adapter reloads its own lobby")
	_check(Canonical.same(session.pending_lobby(),first),"Create key and complete body survive restart")
	_check(await session.retry_lobby()==ROOM and api.creation_keys.size()==1,"Retry reuses one create key and verifies the resulting room")
	_check(session.pending_lobby().is_empty() and session.last_room()==ROOM,"Room binding is saved before accepted lobby request is cleared")
	api.hold_next = true
	var result := {"done":false,"value":true}
	_load_into(session,result)
	_check(api.busy,"A real asynchronous adapter call is pending")
	identity.epoch += 1
	identity.ready = false
	session.invalidate_identity()
	api.release.emit()
	await process_frame
	_check(result.done and not result.value and session.room_ids().is_empty(),"Revoked owner callback cannot restore old room list")
	_check(api.calls.back().owner==HOST,"Request headers were captured with the original owner")
	api.queue_free()
	await process_frame

func _adapter_holds() -> void:
	var api := _api()
	var identity := Identity.new()
	var store := MemoryStore.new()
	store.fail_read_scope = "relay-lobby-v2:"+HOST
	var session := Session.new(api,identity.get_value,store)
	_check(not await session.load_lobby() and api.calls.is_empty(),"Unreadable lobby does not dispatch or replace saved state")
	store.fail_read_scope = ""
	_check(await session.load_lobby(),"Same adapter retries a transient lobby read on Refresh")
	_check(await session.create_room()==ROOM,"Hold fixture creates a fully verified room")
	var scope := "relay-room-v2:"+HOST+":"+ROOM
	var saved: Dictionary = store.values[scope].duplicate(true)
	store.fail_read_scope = scope
	session = Session.new(api,identity.get_value,store)
	_check(await session.load_lobby(),"Lobby can load while last room remains unreadable")
	var creations := api.creation_keys.size()
	_check((await session.create_room()).is_empty() and api.creation_keys.size()==creations+1,"An unreadable prior room does not stop a create; this one answers with that same room, which cannot open")
	_check((await session.create_room()).is_empty() and api.creation_keys.size()==creations+1,"The create that is not settled yet is not doubled")
	store.fail_read_scope = ""
	_check(await session.open_room(ROOM),"Explicit same-room open retries a recovered disk read")
	store.values[scope]["schema_version"] = 99
	session = Session.new(api,identity.get_value,store)
	_check(await session.load_lobby() and not await session.open_room(ROOM),"Unsupported saved room is held")
	_check((await session.create_room()).is_empty(),"Repeated actions preserve an unsupported room")
	_check(store.values[scope].schema_version==99,"Unsupported saved bytes were not replaced")
	store.values[scope] = saved
	_check(await session.open_room(ROOM),"Restored compatible room can be reread explicitly")
	var other_room := "Z".repeat(22)
	# Both rooms were proven ordinary by earlier visits, so opening one selects it
	# directly instead of reading it from the server first.
	var index: Dictionary = store.values["relay-lobby-v2:"+HOST]
	index.room_ids = [ROOM,other_room]
	index.schema_version = 2
	index["standalone_ids"] = [ROOM,other_room]
	session = Session.new(api,identity.get_value,store)
	_check(await session.open_room(ROOM),"A proven room reopens directly")
	store.fail_read_scope = "relay-room-v2:"+HOST+":"+other_room
	_check(not await session.open_room(other_room) and session.last_room()==other_room,"Unreadable selected target is recorded before opening it")
	session = Session.new(api,identity.get_value,store)
	_check(await session.load_lobby() and session.last_room()==other_room,"Restart keeps the newly selected room")
	_check(await session.open_room(ROOM) and session.last_room()==ROOM,"A room that cannot be read holds only itself")
	identity.player = GUEST
	identity.epoch += 1
	api.player_id = GUEST
	session = Session.new(api,identity.get_value,store)
	_check(await session.load_lobby(),"Guest can load independent lobby")
	var typed_calls := api.calls.size()
	for wrong: String in ["friend-"+"F".repeat(22),"F".repeat(22),"https://aamirazeez.com/after-you/link#friend-"+"F".repeat(22)]:
		_check((await session.join_room(wrong)).is_empty() and session.last_error==preload("res://presentation/player_copy.gd").SHARE_CODE_FRIEND_NOT_ROOM and session.pending_lobby().is_empty(),"A friend code or invite link in Join gets a clear error: "+wrong)
	_check((await session.join_room("room-ZZ")).is_empty() and session.last_error==preload("res://presentation/player_copy.gd").RELAY_ONLINE_SESSION_DA1FB43C8998,"A malformed room code keeps the existing message")
	_check(api.calls.size()==typed_calls,"Rejected join input never reaches the server")
	api.wrong_join = true
	_check((await session.join_room(" Room-"+"a1".repeat(10)+" ")).is_empty() and not session.pending_lobby().is_empty(),"Wrong invitation-derived room is rejected without clearing request (typed, lower-case input)")
	api.wrong_join = false
	_check(await session.retry_lobby()==ROOM,"Correct matching invitation can reconcile the same join")
	var join_bodies: Array = api.calls.filter(func(call: Dictionary) -> bool: return call.path=="/v2/rooms/join").map(func(call: Dictionary) -> String: return str(call.body.invite_code))
	_check(not join_bodies.is_empty() and join_bodies.all(func(code: String) -> bool: return code=="A1".repeat(10)),"Join sends only the bare invitation code")
	api.queue_free()
	await process_frame

func _declined_hosting_can_join() -> void:
	for refusal: Dictionary in [
		{"status":402,"code":"host_unlock_required","clear":true},
		{"status":503,"code":"entitlement_unavailable","clear":false},
		{"status":0,"code":"connection_interrupted","clear":false},
		{"status":402,"code":"different_error","clear":false},
		{"status":402,"code":"host_unlock_required","clear":false,"fail_save":true},
	]:
		var api := _api()
		api.player_id = GUEST
		var identity := Identity.new()
		identity.player = GUEST
		var store := MemoryStore.new()
		var chosen: Dictionary = Registry.descriptor(PAID)
		api.responder = func(request: Dictionary):
			if request.path == "/v2/rooms" and request.method == HTTPClient.METHOD_POST:
				if refusal.get("fail_save",false): store.fail = true
				return {"ok":false,"status":refusal.status,"code":refusal.code}
			var reply := _server(request, api)
			if request.path == "/v2/capabilities": reply.data.chapters.append(chosen.duplicate(true))
			return reply
		# The host's room is the paid chapter's own.
		api.server = RoomServer.new(PAID, ROOM, HOST, GUEST)
		var session := Session.new(api,identity.get_value,store)
		_check(await session.load_lobby() and session.supports_creation(PAID), "A guest can see the paid chapter without having hosting access")
		_check((await session.create_room(PAID)).is_empty(), "Declined hosting never reports a created room")
		_check(session.pending_lobby().is_empty() == refusal.clear, "Only a definitively refused and durably cleared create releases its lobby intent: " + refusal.code)
		if refusal.clear:
			api.exists = true
			_check(await session.join_room("A1".repeat(10)) == ROOM, "A failed attempt to host does not make the guest buy access before joining the host's Long Way Home")
			_check(session.coordinator.snapshot().host_id == HOST and session.coordinator.snapshot().player_slot == "p1", "Joining preserves the friend's host identity and the visitor's guest slot")
		else:
			var before: Dictionary = session.pending_lobby()
			var calls: int = api.calls.size()
			_check((await session.join_room("A1".repeat(10))).is_empty() and api.calls.size() == calls and Canonical.same(session.pending_lobby(),before), "An ambiguous or unsaved create cannot be silently discarded to join")
		api.queue_free()
		await process_frame

## A dead connection while reading capabilities reads as unreachable; only a real server answer says no online chapters.
func _capabilities_outage_line() -> void:
	var copy := preload("res://presentation/player_copy.gd")
	for status: int in [0, 404, 503]:
		var api := _api()
		var identity := Identity.new()
		identity.player = HOST
		api.responder = func(_request: Dictionary):
			return {"ok":false,"status":status,"code":"connection_interrupted" if status == 0 else ("not_found" if status == 404 else "service_unavailable")}
		var session := Session.new(api,identity.get_value,MemoryStore.new())
		_check(not await session.load_capabilities(), "Capabilities read fails: %d" % status)
		_check((session.last_error == copy.RELAY_ONLINE_SESSION_268ED4C8A12F) == (status == 404), "Only a missing route shows the no-online-chapters line: %d" % status)
		if status == 503: _check(session.last_error == copy.ERR_SERVER_BUSY, "A server outage reads as busy")
		api.queue_free()
		await process_frame

func _waiting_viewers() -> void:
	for entry: Dictionary in [
		{"owner":GUEST,"index":0,"turns":0,"label":"guest before host's first turn"},
		{"owner":HOST,"index":0,"turns":1,"label":"host after its first turn"},
		{"owner":HOST,"index":1,"turns":0,"label":"host before guest's first turn on stage two"},
		{"owner":GUEST,"index":1,"turns":1,"label":"guest after its first turn on stage two"},
	]:
		var api := _api()
		api.exists = true
		api.joined = not (entry.owner == GUEST and entry.index == 0)
		api.player_id = entry.owner
		api.play_to(entry.index, entry.turns)
		for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
		# The phone played the stage before, so it kept that stage's turns.
		var held := OpenTurnStore.new(entry.owner, ROOM)
		for done: int in range(entry.index):
			for name: String in FakeApi.TURNS[done]: _check(held.keep_turn(done, fixtures[name]), "The phone keeps its copy of "+name)
		var identity := Identity.new()
		identity.player = entry.owner
		var store := MemoryStore.new()
		var session := Session.new(api,identity.get_value,store)
		var opened := await session.load_lobby()
		if opened:
			opened = await session.open_room(ROOM) if api.joined else await session.join_room("A1".repeat(10)) == ROOM
		_check(opened,"Waiting viewer fixture admits the real room: "+entry.label)
		if opened:
			var preview := Preview.new()
			preview.online_session = session
			preview.settings = {"haptics":false,"reduced_motion":true,"assistance":true}
			root.add_child(preview)
			preview.set_process(false)
			preview.set_physics_process(false)
			_check_waiting_viewer(preview,api,store,"p0" if entry.owner == HOST else "p1",entry.label)
			preview.queue_free()
		api.queue_free()
		await process_frame

func _check_waiting_viewer(preview, api: FakeApi, store: MemoryStore, viewer: String, context: String) -> void:
	var room: Dictionary = preview.journey.snapshot()
	var pending: Dictionary = preview.journey.pending()
	var saved := Canonical.digest(store.values)
	var writes := store.writes
	var calls := api.calls.size()
	_check(preview.mode=="online_waiting" and not preview.running and _button_named(preview,"Play")==null,"Waiting identity labels do not enable a recording: "+context)
	var display: RefCounted = Registry.simulation_script(Registry.RELAY).new()
	var newest: Variant = room.open_turns.newest
	var reset := Registry.reset_simulation(display,Registry.RELAY,level,room.stage_id,room.checkpoint,newest if newest is Dictionary else {},room.active_role)
	_check(reset,"Original active-role simulation remains valid: "+context)
	if reset:
		preview.world.present(display.snapshot(),true)
	preview._show_online_waiting()
	_check(Canonical.same(room,preview.journey.snapshot()) and Canonical.same(pending,preview.journey.pending()) and Canonical.digest(store.values)==saved and store.writes==writes and api.calls.size()==calls,"Waiting presentation preserves room authority, exact pending request and journals without traffic: "+context)
	var partner_present: bool = (preview.journey.snapshot().get("guest_id") != null) or not preview.journey.pending().is_empty()
	var subline: Label = preview.overlay.find_child("WaitingPartnerLine",true,false)
	if partner_present:
		_check(subline != null and subline.text.ends_with("'s turn"),"Joined waiting panel names whose turn is pending: "+context)
	else:
		_check(subline == null,"Pre-join waiting panel shows no partner sub-line: "+context)
	# A partner who has joined is named; before that the card keeps "your friend".
	if partner_present and preview.journey.snapshot().get("guest_id") != null:
		var partner := GUEST if viewer == "p0" else HOST
		var texts: Array = _visible_labels(preview).map(func(label: Label): return label.text)
		_check(texts.any(func(text: String): return text == "A friend's turn") and not texts.any(func(text: String): return text.contains(partner.substr(0,8))),"Without a nickname the waiting card says 'a friend', never the raw id: "+context+" "+str(texts))
		var scope: Dictionary = preview.online_session.nickname_scope()
		var names = FriendNicknames.new(NAMES_PATH)
		_check(names.set_nickname(str(scope.get("server","")),str(scope.get("owner","")),partner,"Sam"),"A nickname saves for the waiting card: "+context)
		_check(preview._letter_names().is_empty(),"Without a friend's name or the player's own name chosen, the chapter letter keeps its own words: "+context)
		preview.nickname_store = names
		preview._show_online_waiting()
		texts = _visible_labels(preview).map(func(label: Label): return label.text)
		_check(texts.any(func(text: String): return text == "Sam's turn"),"The waiting card names the friend by their nickname: "+context+" "+str(texts))
		# A friends room's letter is from the friend, and written to the player by their own shown name.
		var own_names := DisplayNames.new(NAMES_PATH + ".own")
		own_names.set_enabled(str(scope.get("server","")),str(scope.get("owner","")),true)
		own_names.choose(str(scope.get("server","")),str(scope.get("owner","")),"typed","Alex")
		DisplayNames.use_shared(own_names)
		var letter_names: Dictionary = preview._letter_names()
		_check(letter_names.get("from","") == "Sam" and letter_names.get("to","") == "Alex","A friends room's letter is signed by the friend and addressed to the player's own name: "+context+" "+str(letter_names))
		DisplayNames.use_shared(null)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(NAMES_PATH + ".own"))
		preview.nickname_store = null
		DirAccess.remove_absolute(ProjectSettings.globalize_path(NAMES_PATH))
	var joined: bool = preview.journey.snapshot().get("guest_id") != null
	_check(preview.overlay.find_child("RoomActionsPanel",true,false) != null and preview.controls.modal_stack == null,"Waiting uses the ready state's side panel, not a centred card: "+context)
	_check(preview.overlay.find_children("RoomFriendStrip","HBoxContainer",true,false).size() == 1,"Waiting shows exactly one friend strip: "+context)
	_check(_visible_labels(preview).filter(func(label: Label): return label.text.contains("Waiting for friend")).size() <= 1,"Waiting states the friend's status once: "+context)
	_check(not joined or _visible_labels(preview).all(func(label: Label): return not label.text.contains("Waiting for friend")),"A joined friend is never shown as still waiting to join: "+context)
	_check(_visible_labels(preview).all(func(label: Label): return not label.text.contains("Invitation:")),"The invitation code is never repeated as body text: "+context)
	var copy := _button_named(preview,"Copy invitation code")
	_check(joined == (copy == null or not copy.is_visible_in_tree()),"The invitation code row shows only until a friend joins: "+context)
	_check(_visible_buttons(preview).filter(_is_cream).size() <= 1,"Waiting never shows two cream primaries: "+context)

func _real_ui_flow() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	root.add_child(viewport)
	var app := Main.new()
	var path := "user://relay-online-ui-"+Crypto.new().generate_random_bytes(8).hex_encode()+".json"
	cleanup_paths.append(path)
	app.saves = Save.new(path)
	app.saves.data.settings.assistance = true
	# Chosen after the one-time switch off (LocalSave.settle_settings), so it stays on.
	app.saves.data[Save.SETTINGS_MIGRATION_KEY] = Save.SETTINGS_MIGRATION
	app.saves.flush()
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.api.queue_free()
	var api := _api()
	root.remove_child(api)
	app.add_child(api)
	app.api = api
	app.identity_read_state = Main.IdentityReadState.LOADED
	app.identity_data = {"player_id":HOST,"device_token":"synthetic-device-token"}
	var store := MemoryStore.new()
	app.relay_session = Session.new(api,app._relay_identity,store)
	var original_solo := Canonical.digest(app.saves.data)
	var main_processing: bool = app.is_processing()
	var main_physics: bool = app.is_physics_processing()
	var main_process_mode: int = app.process_mode
	var world_processing: bool = app.world.is_processing()
	var world_physics: bool = app.world.is_physics_processing()
	var world_process_mode: int = app.world.process_mode
	var sibling_probe := SiblingProbe.new()
	app.add_child(sibling_probe)
	api.enabled = false
	await app.relay_lobby_flow.open_lobby(Registry.RELAY)
	var creates_before := api.calls.filter(func(call: Dictionary) -> bool: return call.method==HTTPClient.METHOD_POST and call.path=="/v2/rooms").size()
	await app.relay_lobby_flow.lobby_action("create",Registry.RELAY)
	_check(api.calls.filter(func(call: Dictionary) -> bool: return call.method==HTTPClient.METHOD_POST and call.path=="/v2/rooms").size()==creates_before and app.mode=="rooms" and is_instance_valid(app.room_hub_flow.screen),"While live capability is off, creating sends nothing and returns to the room hub")
	# A first online play without a username asks for one first (display_name_flow.gd require_username): hosting,
	# joining and a friend duel's room wait for the card, and a card closed with no name creates and joins nothing.
	api.enabled = true
	var gate_names := DisplayNames.new(NAMES_PATH + ".gate")
	DisplayNames.use_shared(gate_names)
	var gate_scope: Dictionary = app._names_scope()
	gate_names.set_enabled(str(gate_scope.server), str(gate_scope.owner), true)
	gate_names.set_usernames(str(gate_scope.server), str(gate_scope.owner), true)
	for gated: Array in [["create", Registry.RELAY, {}], ["join", "A1".repeat(10), {}], ["duel", Registry.RELAY, {"duel_id": "gate-duel", "board": "gate-board"}]]:
		var gate_posts := func() -> int: return api.calls.filter(func(call: Dictionary) -> bool: return call.method==HTTPClient.METHOD_POST and str(call.path).begins_with("/v2/rooms")).size()
		var gate_before: int = gate_posts.call()
		var gate_calls: int = api.calls.size()
		app.toast.dismiss()
		# A friend duel's room is made by Play's own step (duels_flow._make_room), so that real path is what runs here.
		if gated[0] == "duel": app.duels_flow._make_room(gated[2],gated[1])
		else: app.relay_lobby_flow.lobby_action(gated[0],gated[1],false,gated[2])
		for gate_frame in 6: await process_frame
		var gate_card: Control = app.find_child("DisplayNameModal",true,false)
		_check(gate_card!=null and gate_posts.call()==gate_before,"%s without a username opens the username card first and sends nothing" % gated[0])
		if gate_card != null: gate_card.close()
		for gate_frame in 6: await process_frame
		_check(gate_posts.call()==gate_before and app.mode=="rooms","%s with the card closed and no name goes back to the room hub" % gated[0])
		# The card itself reads the player's own username once (Usernames.PATH); no room or lobby call may follow it.
		var gate_sent: Array = api.calls.slice(gate_calls).filter(func(call: Dictionary) -> bool: return call.path!=Usernames.PATH)
		_check(gate_sent.is_empty(),"%s with the card closed makes no online call besides the card's own read (sent %s)" % [gated[0], str(gate_sent.map(func(call: Dictionary) -> String: return str(call.path)))])
		var gate_lines: Array = [] if not app.toast.showing() else [str(app.toast._current.get("text",""))]
		for waiting: Dictionary in app.toast.waiting_lines(): gate_lines.append(str(waiting.text))
		_check(gate_lines==[PlayerCopy.USERNAME_NEEDED],"%s with the card closed shows exactly the username toast, once (saw %s)" % [gated[0], str(gate_lines)])
	DisplayNames.use_shared(null)
	for gate_suffix in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(NAMES_PATH + ".gate" + gate_suffix): DirAccess.remove_absolute(NAMES_PATH + ".gate" + gate_suffix)
	await app.relay_lobby_flow.open_lobby(Registry.RELAY)
	await app.relay_lobby_flow.lobby_action("create",Registry.RELAY)
	var preview = await RoomEntry.built(self, app)
	preview.set_physics_process(false)
	preview.set_process(false)
	await process_frame
	_check(is_instance_valid(preview) and api.get_parent()==app and not app.ui.visible and not app.world.visible,"Online child retains the real main/API owner and hides the old world/UI")
	var hidden_time: float = app.world.time
	var sibling_frames := sibling_probe.frames
	await process_frame
	await process_frame
	_check(not app.world.is_processing() and app.world.time==hidden_time,"Hidden retained world stops idle animation during actual frames")
	_check(sibling_probe.frames>sibling_frames and api.get_parent()==app,"Sibling processing continues while only world presentation is suspended")
	_check(app.is_processing()==main_processing and app.is_physics_processing()==main_physics and app.process_mode==main_process_mode,"Presentation suspension leaves Main processing flags unchanged")
	_check(app.world.is_physics_processing()==world_physics and app.world.process_mode==world_process_mode,"World suspension leaves physics and subtree processing policy unchanged")
	app._background_application()
	preview._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app._resume_application()
	preview._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_check(app.soundscape.covered and not app.soundscape.ambience.playing and not preview.soundscape.backgrounded,"Android resume keeps retained parent's audio suspended while child owns sound")
	_check(not app.world.is_processing(),"Android resume keeps the hidden parent world suspended")
	_check(preview.journey==app.relay_session.coordinator and preview.mode=="ready","Online presentation uses tested room coordinator instead of solo save")
	_check(_panel_texts(preview) == ["Copy", "Share current room", "Play"] and _header_texts(preview) == ["[icon] Back"],"The host's ready panel before the friend joins: Copy, Share current room, Play, with only Back in the header %s %s" % [str(_panel_texts(preview)), str(_header_texts(preview))])
	await _check_panel_fits(preview,viewport,"host's turn before the friend joins")
	var clipboard := {"calls":0,"text":"unchanged","works":true}
	preview.clipboard_copy = func(text: String):
		clipboard.calls += 1
		if clipboard.works:
			clipboard.text = text
		return clipboard.works
	var copy_status: Label = preview.overlay.find_child("RelayCopyStatus",true,false)
	_check(is_instance_valid(copy_status),"Verified host invitation exposes copy feedback")
	_check(is_instance_valid(copy_status) and not copy_status.is_visible_in_tree(),"Copy feedback stays hidden until Copy is used")
	preview._copy_invitation(copy_status)
	_check(clipboard.calls==1 and clipboard.text=="room-"+"A1".repeat(10) and copy_status.text.begins_with("Invitation code copied"),"Copy uses only the fresh verified invitation, as a typed room code, and reports successful write")
	var code_field: LineEdit = null
	for field: LineEdit in preview.overlay.find_children("*","LineEdit",true,false):
		if field.tooltip_text == "Invitation code": code_field = field
	_check(code_field != null and code_field.text == "room-"+"A1".repeat(10),"The room card shows the typed room code")
	var code_copy: Button = preview.overlay.find_child("CopyInvitationCode",true,false)
	var code_style := code_field.get_theme_stylebox("read_only") as StyleBoxFlat if code_field != null else null
	_check(code_style != null and code_style.content_margin_left == 16 and code_style.corner_radius_top_left == 12 and code_style.border_width_left == 1 and code_style.border_color == Color("466e63"),"The room code field uses the Friends field style")
	_check(code_copy != null and code_copy.icon != null and not code_copy.expand_icon and code_copy.get_theme_constant("icon_max_width") == 24,"Copy keeps a fixed-size icon beside its label")
	_check(copy_status.is_visible_in_tree(),"Successful copy feedback is visible on the room card")
	clipboard.works = false
	preview._copy_invitation(copy_status)
	_check(copy_status.text.begins_with("Could not copy"),"Clipboard failure never claims successful copy")
	_check(copy_status.is_visible_in_tree(),"Failed copy feedback is visible on the room card")
	var wrong_invite: Dictionary = preview.journey.snapshot()
	wrong_invite["room_id"] = "Z".repeat(22)
	_check(Session.verified_invitation(wrong_invite,HOST).is_empty() and Session.verified_invitation(preview.journey.snapshot(),GUEST).is_empty(),"Mismatched room and non-host values cannot become clipboard invitations")
	await _recent_room_recovery(app, api, store)
	preview = await RoomEntry.built(self, app)
	_check(_panel_texts(preview) == ["Copy", "Share current room", "Resume", "Restart turn"],"A saved rehearsal adds Resume beside Restart turn %s" % [str(_panel_texts(preview))])
	await _check_panel_fits(preview,viewport,"host's turn with a saved rehearsal before the friend joins")
	api.drop_next = true
	await _play(preview,"relay-a")
	_check(preview.mode=="online_waiting" and not preview.journey.pending().is_empty(),"Lost commit reply opens receipt-check state without enabling another turn")
	_check_waiting_viewer(preview,api,store,"p0","host with uncertain saved A")
	preview._leave()
	await app.relay_lobby_flow.lobby_action("open","Z".repeat(22))
	_check(not is_instance_valid(app.relay_child) and app.mode=="rooms" and is_instance_valid(app.room_hub_flow.screen),"Blocked room selection never enters a different cached room and returns to the room hub")
	await app.relay_lobby_flow.lobby_action("open",ROOM)
	preview = await RoomEntry.built(self, app)
	preview.set_physics_process(false)
	preview.set_process(false)
	_check(preview.mode=="online_waiting" and not preview.journey.pending().is_empty(),"Reopening the selected original room retains its exact pending request")
	await preview._online_refresh()
	_check(preview.journey.pending().is_empty() and api.receipts.size()==1,"Receipt check confirms exact original A without duplicate submission")
	var manual_calls := api.calls.size()
	await preview._online_refresh()
	_check(api.calls.size()==manual_calls+1 and api.calls.back().method==HTTPClient.METHOD_GET and api.calls.back().path=="/v2/rooms/"+ROOM,"Manual refresh reads only the active room, without unrelated capability or lobby downloads")
	_check(preview.online_sync_status != null and preview.online_sync_status.text in _checking_lines(),"Waiting room says it keeps checking for the friend's turn")
	await _check_waiting_layout(preview,viewport,"host waiting before the friend joins")
	var creams: Array = _visible_buttons(preview).filter(_is_cream).map(func(button: Button): return button.text)
	_check(creams == ["Share current room"],"Before the friend joins, Share holds the waiting panel's one cream action %s" % [str(creams)])
	_check(_panel_texts(preview) == ["Copy", "Share current room", "Notify me when my friend returns"],"The host's waiting panel before the friend joins: Copy, Share current room, Notify as their own buttons (no Photo row while photos are off), with no Room options or Your rooms row %s" % [str(_panel_texts(preview))])
	var waiting_copy: Label = preview.overlay.find_child("RelayCopyStatus",true,false)
	preview.clipboard_copy = func(_text: String): return true
	if waiting_copy != null: preview._copy_invitation(waiting_copy)
	_check(waiting_copy != null and waiting_copy.is_visible_in_tree() and waiting_copy.text.begins_with("Invitation code copied"),"Waiting invitation row shows its copy feedback")
	preview._leave()
	_check(not is_instance_valid(app.relay_child) and app.mode=="rooms" and is_instance_valid(app.room_hub_flow.screen) and app.world.visible,"Leaving child returns to the room hub without replacing API owner")
	_check(app.world.is_processing()==world_processing,"Leaving the child restores the parent world processing state")
	# Independent owner-scoped stores and sessions share only the fake server.
	app._invalidate_relay_identity()
	api.player_id = GUEST
	app.identity_data.player_id = GUEST
	app.relay_session = Session.new(api,app._relay_identity,store)
	await app.relay_lobby_flow.open_lobby(Registry.RELAY)
	await app.relay_lobby_flow.lobby_action("join","A1".repeat(10))
	preview = await RoomEntry.built(self, app)
	preview.set_physics_process(false)
	preview.set_process(false)
	_check(preview.role=="b" and preview.journey.my_turn(),"Joined friend takes the second turn over the host's exact first turn")
	await _check_panel_fits(preview,viewport,"guest's turn")
	await _check_chapter_letter(preview,"guest's turn")
	_check(preview.overlay.find_child("RelayCopyStatus",true,false)==null,"Guest presentation never offers host-only invitation copy")
	await _play(preview,"relay-b")
	_check(preview.mode in ["ready","online_waiting"] and preview.journey.stage_id()=="relay" and not preview.journey.my_turn(),"The friend's pass keeps the stage and hands it back to the host")
	preview._leave()
	preview = await _open_as(app,api,store,HOST)
	_check(preview.journey.my_turn() and preview.journey.stage_id()=="relay","The host takes the stage's third turn")
	await _play(preview,"relay-c")
	_check(preview.mode in ["ready","online_waiting"] and preview.journey.stage_id()=="garden","The closing turn advances the verified checkpoint")
	preview._leave()
	preview = await _open_as(app,api,store,GUEST)
	_check(preview.role=="a" and preview.journey.my_turn() and preview.journey.snapshot().player_slot=="p1","The friend who did not close the stage starts the next one with its own spirit")
	_check(preview.overlay.find_child("TurnNewsHeading",true,false)!=null,"The kept stage heads the next turn's page")
	await _play(preview,"garden-a")
	await _check_waiting_layout(preview,viewport,"guest waiting after its first stage-two turn")
	preview._leave()
	preview = await _open_as(app,api,store,HOST)
	await _play(preview,"garden-b")
	preview._leave()
	preview = await _open_as(app,api,store,GUEST)
	api.drop_next = true
	await _play(preview,"garden-c")
	_check(preview.mode=="online_waiting" and not preview.journey.pending().is_empty(),"Lost final closing reply keeps a receipt-check state")
	preview._leave()
	await app.relay_lobby_flow.lobby_action("open",ROOM)
	preview = await RoomEntry.built(self, app)
	preview.set_physics_process(false)
	preview.set_process(false)
	_check(preview.journey.chapter_complete() and preview.mode=="online_waiting" and _button_named(preview,"Check again")!=null,"Reopened complete snapshot still exposes reconciliation for its pending final turn")
	await preview._online_refresh()
	_check(preview.mode=="complete" and preview._pairs().size()==2 and api.receipts.size()==6,"Both real UI stages complete as exactly six confirmed turns")
	var board_line: Control = preview.find_child("BoardStatusLine",true,false)
	var board_words: Label = board_line.find_child("BoardStatusText",true,false) if board_line != null else null
	_check(board_line != null and board_line.visible and board_words.text==preload("res://presentation/player_copy.gd").BOARD_LINE_OFF,"The finished room's card says where its time stands (this server has no leaderboards)")
	await _check_board_button(app,preview,"private room")
	DuelsClient._public_read = true
	DuelsClient._public_rooms[ROOM] = true
	await _check_board_button(app,preview,"public room")
	DuelsClient._public_rooms.erase(ROOM)
	_check_hard_card_order(preview)
	await _check_hard_run_posts(app,preview,api)
	await _check_finish_time(preview,viewport)
	preview._show_completed()
	# Replays on the finished room plays it, even when a focus-out never got its focus-in (a popup over the end card).
	var replays_button := _button_named(preview,"Replays")
	_check(replays_button != null and replays_button.is_visible_in_tree(),"The finished room offers a visible Replays button")
	if replays_button != null:
		preview.backgrounded = true
		preview.replay_pair_index = -1
		preview.controls.show_redo_chip(PlayerCopy.REDO_ASK)
		replays_button.pressed.emit()
		await process_frame
		_check(not preview.controls.redo_chip.visible,"A finished room's replay shows no redo chip")
		_check(preview.mode=="replay" and preview.replay_pair_index==0 and not preview.backgrounded,"Tapping Replays on the finished room plays it after a stale focus-out (mode %s)" % preview.mode)
		preview._show_ready()
		await process_frame
	var writes := store.writes
	preview.replay_pair_index = 0
	preview._play_collection_pair()
	for tick in range(6000):
		if preview.mode not in ["replay", "bloom", "turn_wait"]:
			break
		if preview.mode == "bloom": preview._process(preview.COMPLETION_DURATION)
		else:
			preview._physics_process(1.0/30.0)
			preview._process(1.0/30.0)
	_check(preview.mode=="complete" and store.writes==writes,"Whole online chapter replays both verified pairs without writing progression")
	_check(Canonical.digest(app.saves.data)==original_solo,"Legacy journey, attempts and pending fields remain unchanged by online Relay")
	app._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(app.mode=="relay_online","Retained parent does not also handle child's Android Back")
	var before_poll_calls := api.calls.size()
	var before_poll_writes := store.writes
	api.responder = func(_request: Dictionary) -> Dictionary:
		return {"ok":false,"status":429,"code":"rate_limited","retry_after_ms":120000}
	preview.online_refresh_queued = true
	var poll_started := Time.get_ticks_msec()
	await preview._service_online_refresh()
	_check(api.calls.size()==before_poll_calls+1 and api.calls.back().method==HTTPClient.METHOD_GET,"Automatic Relay refresh performs one GET without submission reconciliation")
	_check(preview.refresh_schedule.next_due_ms()>=poll_started+120000,"Actual Relay scheduler retains the server's two-minute Retry-After")
	await preview._online_refresh()
	_check(api.calls.size()==before_poll_calls+1,"Manual Refresh also respects an active provider cooldown")
	preview.online_refresh_queued = true
	await preview._service_online_refresh()
	_check(api.calls.size()==before_poll_calls+1 and store.writes==before_poll_writes,"Resume signals cannot bypass server cooldown or write gameplay state")
	preview.refresh_schedule = preload("res://services/refresh_schedule.gd").new()
	api.responder = func(_request: Dictionary) -> Dictionary:
		return {"ok":false,"status":404,"code":"room_not_found"}
	preview.online_refresh_queued = true
	await preview._service_online_refresh()
	_check(preview.refresh_schedule.stopped(),"Actual Relay polling stops after terminal room absence")
	preview.online_refresh_queued = true
	await preview._service_online_refresh()
	_check(api.calls.size()==before_poll_calls+2,"Terminal status prevents repeated queued automatic reads")
	var released := [weakref(app),weakref(preview),weakref(api),weakref(app.relay_session),weakref(app.relay_session.coordinator),weakref(app.soundscape),weakref(preview.soundscape)]
	preview._leave()
	viewport.queue_free()
	await process_frame
	var all_released := true
	for reference: WeakRef in released:
		all_released = all_released and reference.get_ref()==null
	_check(all_released,"Disposing the real app subtree releases its session, coordinator, API and both soundscapes")

## The finished room's Leaderboards: every refusal says why, one board opens on this level, Back returns to the card.
## The same card again as a public duel's room, whose partner is a stranger.
func _check_board_button(app: Node, preview: Node, context: String) -> void:
	var said: Array = []
	var say := OfflineHold.say_default
	OfflineHold.say_default = func(text: String) -> void: said.append(text)
	var connection := Connectivity.new()
	Connectivity.use_shared(connection)
	preview._show_completed()
	await process_frame
	var button := _button_named(preview,PlayerCopy.LEADERBOARDS)
	_check(button != null and button.is_visible_in_tree() and button.icon == Icons.LEADERBOARD,"The finished room's card offers Leaderboards: "+context)
	if button == null: return
	button.pressed.emit()
	_check(said == [PlayerCopy.REFUSED_UNAVAILABLE] and _boards(preview).is_empty(),"With leaderboards off the tap says why: %s %s" % [context,said])
	var capabilities: Dictionary = app.relay_session.capabilities.duplicate()
	app.relay_session.capabilities["leaderboards_version"] = 1.0
	connection.force(false)
	said.clear()
	button.pressed.emit()
	_check(said.is_empty() == false and said.back() == PlayerCopy.OFFLINE_NEEDS_CONNECTION and _boards(preview).is_empty(),"Offline the tap says why: %s %s" % [context,said])
	connection.force(true)
	button.pressed.emit()
	button.pressed.emit()
	await process_frame
	var boards := _boards(preview)
	_check(boards.size() == 1,"One tap opens one board over the card, a second none: "+context)
	if boards.size() == 1:
		var board: CanvasLayer = boards[0]
		_check(board._selected == preview.chapter_key and not board.watching,"The board is on the level just finished: %s (%s)" % [context,board._selected])
		# The card underneath may be drawn again while the board is up (the friend moved on).
		preview._show_completed()
		await process_frame
		_check(is_instance_valid(board) and _boards(preview).size() == 1,"The board stays while the card under it redraws: "+context)
		var viewport: Viewport = preview.get_viewport()
		preview._process(0.0)
		_check(viewport.disable_3d,"The world behind the board is not drawn: "+context)
		preview._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await process_frame
		preview._process(0.0)
		_check(not viewport.disable_3d,"It draws again once the board closes: "+context)
		_check(_boards(preview).is_empty() and preview.mode == "complete" and app.relay_child == preview and _button_named(preview,PlayerCopy.LEADERBOARDS) != null,"Back returns to the same finish card: "+context)
	# Escape (desktop) closes the board alone.
	button = _button_named(preview,PlayerCopy.LEADERBOARDS)
	button.pressed.emit()
	await process_frame
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	preview.get_viewport().push_input(escape)
	await process_frame
	_check(_boards(preview).is_empty() and app.relay_child == preview and preview.mode == "complete","Escape closes the board and keeps the room: "+context)
	app.relay_session.capabilities = capabilities
	Connectivity.use_shared(null)
	OfflineHold.say_default = say

## A finished Hard room's own card: New room keeps its place and Leaderboards follows it.
func _check_hard_card_order(preview: Node) -> void:
	var run: RefCounted = preview.hard
	preview.hard = HardCardRun.new()
	preview.hard.together = true
	preview.hard.session = preview.online_session
	preview._show_completed()
	var texts := _visible_buttons(preview).map(func(button: Button): return button.text)
	_check(preview.overlay.find_children("*","Label",true,false).any(func(label: Label): return label.text == PlayerCopy.HARD_COMPLETE_TITLE),"The Hard end card is drawn: %s" % [texts])
	_check(texts.has("New room") and texts.find(PlayerCopy.LEADERBOARDS) > texts.find("New room"),"Leaderboards comes after New room: %s" % [texts])
	_check(preview.overlay.find_child("FinishTimeValue",true,false) != null,"The Hard end card shows the pair's time")
	preview.hard = run

## A finished Together Hard run on an open turns level goes to its board through the card, as a normal run does.
func _check_hard_run_posts(app: Node, preview: Node, api: FakeApi) -> void:
	Runs.use_path("user://test-hard-post-runs.json")
	Runs.clear_owner(GUEST)
	var run: RefCounted = preview.hard
	preview.hard = HardCardRun.new()
	preview.hard.together = true
	preview.hard.session = preview.online_session
	var capabilities: Dictionary = app.relay_session.capabilities.duplicate()
	preview._show_completed()
	var kept := Runs.runs_of(GUEST)
	_check(kept.size() == 1,"The Hard end card keeps the run the board ranks")
	if kept.size() == 1:
		# The fixtures may be recorded with Forgiving catches on, which the board never ranks.
		kept[0].assisted = false
		Runs._save(GUEST, kept.duplicate(true))
		app.relay_session.capabilities["leaderboards_version"] = 1.0
		var posts := func() -> int: return api.calls.filter(func(call: Dictionary) -> bool: return str(call.path).begins_with(LeaderboardClient.POST_PATH)).size()
		var before: int = posts.call()
		preview._show_completed()
		for frame in 30: await process_frame
		_check(posts.call() == before + 1,"A Hard open turns run is posted from its end card: %d posts" % [posts.call() - before])
		_check(preview.overlay.find_child("BoardStatusLine",true,false) != null,"The Hard end card says where its time stands")
	app.relay_session.capabilities = capabilities
	preview.hard = run
	Runs.clear_owner(GUEST)
	Runs.use_path(Runs.PATH)

## The finished room's time: the board's own figure, and how it compares with the best earlier run this phone holds.
func _check_finish_time(preview: Node, viewport: SubViewport) -> void:
	Runs.use_path("user://test-finish-time-runs.json")
	Runs.clear_owner(GUEST)
	var connection := Connectivity.new()
	Connectivity.use_shared(connection)
	connection.force(true)
	preview._show_completed()
	var runs := Runs.runs_of(GUEST)
	_check(runs.size() == 1,"Drawing the card keeps the run the board ranks")
	if runs.size() != 1: return
	# The fixtures may be recorded with Forgiving catches on, which the board never ranks; from here the run ranks.
	var run: Dictionary = runs[0]
	run.assisted = false
	var ticks := int(run.ticks)
	_check(ticks == int(Runs.run_time(preview.chapter_key, preview.journey.snapshot().checkpoint).get("ticks", ticks)) and _finish_words(preview) == [Runs.time_text(ticks)],"A first clear shows the time alone: %s" % [_finish_words(preview)])
	await _check_panel_fits(preview,viewport,"first clear")
	var slower := _earlier(run, "slower", ticks + 300)
	_check(_finish_with(preview, [slower, run]) == _new_best(ticks, 300),"A faster run says it is a new best and by how much: %s" % [_finish_words(preview)])
	await _check_panel_fits(preview,viewport,"new best")
	var faster := _earlier(run, "faster", ticks - 30)
	var best := "%s %s" % [PlayerCopy.LEADERBOARD_YOUR_BEST, Runs.time_text(ticks - 30)]
	_check(_finish_with(preview, [slower, faster, run]) == [Runs.time_text(ticks), best],"A slower run shows the earlier best: %s" % [_finish_words(preview)])
	await _check_panel_fits(preview,viewport,"slower")
	_check(_finish_with(preview, [_earlier(run, "equal", ticks), run]) == [Runs.time_text(ticks), "%s %s" % [PlayerCopy.LEADERBOARD_YOUR_BEST, Runs.time_text(ticks)]],"An equal time is no new best")
	# Runs that do not count: another board (a changed level), catch assistance, and one finished after this one.
	var changed := _earlier(run, "changed", ticks - 60)
	changed.board = "another-level@9"
	var helped := _earlier(run, "helped", ticks - 60)
	helped.assisted = true
	var later := _earlier(run, "later", ticks - 60)
	later.finished_at = "9999-01-01T00:00:00.000Z"
	_check(_finish_with(preview, [changed, helped, later, run]) == [Runs.time_text(ticks)],"Other boards, helped runs and later ones are not compared: %s" % [_finish_words(preview)])
	# This pair's best comes before a faster one with someone else; a partner never met before has only the player's own.
	var other := _earlier(run, "other", ticks - 90)
	other.partner = "someone-else"
	_check(_finish_with(preview, [other, slower, run]) == _new_best(ticks, 300),"The pair's best is the one compared: %s" % [_finish_words(preview)])
	_check(_finish_with(preview, [other, run]) == [Runs.time_text(ticks), "%s %s" % [PlayerCopy.LEADERBOARD_YOUR_BEST, Runs.time_text(ticks - 90)]],"With no run as this pair, the player's best is compared: %s" % [_finish_words(preview)])
	connection.force(false)
	_check(_finish_with(preview, [slower, run]) == [Runs.time_text(ticks)],"Offline the time stands alone: %s" % [_finish_words(preview)])
	connection.force(true)
	var assisted := run.duplicate(true)
	assisted.assisted = true
	_check(_finish_with(preview, [slower, assisted]) == [Runs.time_text(ticks)],"A run the board will not rank is no new best: %s" % [_finish_words(preview)])
	Runs.clear_owner(GUEST)
	Connectivity.use_shared(null)
	Runs.use_path(Runs.PATH)

func _new_best(ticks: int, margin: int) -> Array:
	return [Runs.time_text(ticks), PlayerCopy.FINISH_NEW_BEST, PlayerCopy.DUEL_FASTER % DuelModel.margin_text(margin)]

func _earlier(run: Dictionary, id: String, ticks: int) -> Dictionary:
	var other := run.duplicate(true)
	other.entry_id = id
	other.ticks = ticks
	other.finished_at = ""
	return other

func _finish_with(preview: Node, runs: Array) -> Array:
	Runs._save(GUEST, runs.duplicate(true))
	preview._show_completed()
	return _finish_words(preview)

func _finish_words(preview: Node) -> Array:
	var line: Node = preview.overlay.find_child("FinishTime",true,false)
	return [] if line == null else line.find_children("*","Label",true,false).map(func(label: Label) -> String: return label.text)

class HardCardRun:
	extends "res://services/hard_run.gd"
	func active() -> bool: return true
	func complete_together() -> void: pass

func _boards(preview: Node) -> Array:
	return preview.get_children().filter(func(child: Node) -> bool: return child.get_script() == LeaderboardScreen and not child.is_queued_for_deletion())

func _play(preview, name: String) -> void:
	var framed: bool = preview._room_framed
	preview.controls.show_redo_chip(PlayerCopy.REDO_ASK)
	preview._begin()
	if preview.mode == "watch": _check(not preview.controls.redo_chip.visible,"The friend's turn plays with no redo chip: "+name)
	_check(not framed or (not preview._room_framed and preview._camera_tween == null and preview._room_camera.is_empty()),"Recording restores the play camera at once: "+name)
	# A later turn first plays the friend's turn back up to where this one takes over.
	var guard := 0
	while preview.mode == "watch" and guard < 6000:
		preview._physics_process(1.0/30.0)
		guard += 1
	if preview._glancing: preview._end_glance()
	_check(preview.mode == "play" and preview.running, "The turn hands the live pip its controls: "+name)
	_check(preview.controls.redo_chip.visible == (preview.redo_flow.can_ask() or not preview.redo_flow.answer_line().is_empty()),"The player's own turn shows the redo chip only when it applies: "+name)
	var sim: RefCounted = preview.sim
	var frames: Array = sim.get_script().expand_recording_inputs(fixtures[name])
	guard = 0
	while preview.mode == "play" and preview.running and int(sim.tick) < frames.size() and guard < 6000:
		guard += 1
		# The turn's own inputs every tick, so it records exactly the fixture; a pip
		# at the goal dozes on them while the friend's turn plays on.
		preview.advance_input(frames[int(sim.tick)])
	# An unfinished turn passes the stage on.
	if preview.mode == "play": preview._finish()
	guard = 0
	while preview.mode == "bloom" and guard < 20:
		preview._process(preview.COMPLETION_DURATION)
		guard += 1
	_check(preview.mode=="review","Actual input-driven contribution reaches review: "+name)
	await preview._accept()
	if preview.journey.pending().is_empty():
		_check(preview.mode!="photo" and not preview.reaction_photos.active,"Photos are off by default: an acknowledged turn offers no photo card: "+name)

## The same phone signed in as `player`, opening the room through its own owner-scoped session.
func _open_as(app: Node, api: FakeApi, store: MemoryStore, player: String) -> Node:
	app._invalidate_relay_identity()
	api.player_id = player
	app.identity_data.player_id = player
	app.relay_session = Session.new(api,app._relay_identity,store)
	await app.relay_lobby_flow.open_lobby(Registry.RELAY)
	await app.relay_lobby_flow.lobby_action("open",ROOM)
	var preview = await RoomEntry.built(self, app)
	preview.set_physics_process(false)
	preview.set_process(false)
	return preview

func _recent_room_recovery(app: Node, api: FakeApi, store: MemoryStore) -> void:
	var preview = await RoomEntry.built(self, app)
	_check(preview.journey.save_draft(fixtures["relay-a"]), "Recent room starts with a saved rehearsal")
	var scope := "relay-room-v2:"+HOST+":"+ROOM
	var saved_room := Canonical.digest(store.values[scope])
	var codes := {0:"connection_interrupted",429:"rate_limited",503:"service_unavailable",403:"player_blocked",404:"room_not_found",410:"room_deleted"}
	for status: int in [0, 429, 503, 403, 404, 410]:
		preview._leave()
		api.room_failure = {"ok":false,"status":status,"code":codes[status]}
		await app.relay_lobby_flow.lobby_action("open", ROOM)
		preview = await RoomEntry.built(self, app)
		_check(is_instance_valid(preview), "Cached recent room retains its explicit recovery screen")
		if not is_instance_valid(preview): return
		preview.set_process(false)
		preview.set_physics_process(false)
		if status in [403, 404, 410]:
			_check(preview.mode=="online_waiting" and not preview.journey.my_turn() and not preview.running, "Terminal recent-room lookup opens recovery without a playable turn: %d" % status)
			_check(not preview.journey.last_error.is_empty(), "Unavailable room keeps the existing error visible")
			preview._leave()
			api.room_failure = {"ok":false,"status":0,"code":"connection_interrupted"}
			await app.relay_lobby_flow.lobby_action("open", ROOM)
			preview = await RoomEntry.built(self, app)
			_check(is_instance_valid(preview), "Known unavailable room remains reachable for recovery while offline")
			if not is_instance_valid(preview): return
			preview.set_process(false)
			preview.set_physics_process(false)
			_check(preview.mode=="online_waiting" and not preview.journey.my_turn(), "Reopening offline cannot turn a known unavailable room into a rehearsal")
		else:
			_check(preview.mode=="ready" and preview.journey.my_turn(), "Transient recent-room lookup preserves cached offline rehearsal: %d" % status)
		_check(Canonical.digest(store.values[scope])==saved_room and Canonical.same(preview.journey.draft(),fixtures["relay-a"]), "Recent-room recovery preserves the exact saved rehearsal and room journal")
		api.room_failure = {}
		preview.online_refresh_queued = true
		await preview._service_online_refresh()
		_check(preview.mode=="ready" and preview.journey.my_turn(), "Automatic verified unchanged room refresh restores normal rehearsal controls")
	api.room_failure = {"ok":false,"status":404,"code":"room_not_found"}
	preview.online_refresh_queued = true
	await preview._service_online_refresh()
	_check(preview.mode=="online_waiting" and not preview.journey.my_turn(), "Automatic terminal lookup replaces the ready card with recovery controls")
	var calls := api.calls.size()
	api.room_failure = {}
	await preview._online_refresh()
	_check(api.calls.size()==calls and preview.refresh_schedule.stopped(), "Terminal scheduling stays paused until the player returns to rooms")
	preview._leave()
	await app.relay_lobby_flow.lobby_action("open", ROOM)
	preview = await RoomEntry.built(self, app)
	_check(is_instance_valid(preview), "Verified explicit reopen reconnects the retained room")
	if not is_instance_valid(preview): return
	preview.set_process(false)
	preview.set_physics_process(false)
	_check(preview.mode=="ready" and preview.journey.my_turn(), "Explicit reopen restores rehearsal after automatic terminal hold")
	_check(api.receipts.is_empty(), "Opening or recovering recent rooms never submits a turn")

## An update closes the app on an unfinished turn in the last room: a tap on the
## room binds it twice, and the player still hears why the turn went, once.
func _old_turn_after_an_update() -> void:
	OpenTurnStore.erase_owner(HOST)
	var directory := "user://relay-old-turn-"+Crypto.new().generate_random_bytes(8).hex_encode()
	var scope := "relay-room-v2:"+HOST+":"+ROOM
	var path := directory.path_join(scope.sha256_text()+".json")
	var api := _api()
	api.exists = true
	api.joined = true
	var identity := Identity.new()
	var session := Session.new(api,identity.get_value,DiskStore.new(directory))
	_check(await session.load_lobby() and await session.open_room(ROOM) and session.coordinator.save_draft(fixtures["relay-a"]),"A turn is under way in the last room")
	var disk := DiskStore.new(directory)
	var saved: Dictionary = disk.load_scope(scope).value
	saved.draft.recording.final_state_hash = "0".repeat(64)
	saved.draft.recording.recording_hash = Recordings.recording_hash(saved.draft.recording)
	_check(disk.save_scope(scope,saved).ok,"It is from before the level changed")
	var bytes := FileAccess.get_file_as_bytes(path)
	session = Session.new(api,identity.get_value,DiskStore.new(directory))
	_check(await session.load_lobby() and await session.open_room(ROOM) and session.coordinator.draft().is_empty() and session.coordinator.my_turn(),"After the update the room opens without it")
	var preview := Preview.new()
	preview.online_session = session
	preview.settings = {"haptics":false,"reduced_motion":true,"assistance":true}
	root.add_child(preview)
	preview.set_process(false)
	preview.set_physics_process(false)
	_check(preview.mode == "ready" and is_instance_valid(preview._toast_line) and preview._toast_line.text == PlayerCopy.DRAFT_BEFORE_UPDATE,"The room says why the unfinished turn went")
	_check(FileAccess.get_file_as_bytes(path+".retired-"+_sha256(bytes)+".json") == bytes,"The room as it was stays on the phone")
	preview.queue_free()
	await process_frame
	session = Session.new(api,identity.get_value,DiskStore.new(directory))
	_check(await session.load_lobby() and await session.open_room(ROOM) and session.coordinator.take_note().is_empty(),"The next launch says nothing")
	api.queue_free()
	for name: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(name))
	DirAccess.remove_absolute(directory)
	OpenTurnStore.erase_owner(HOST)

static func _sha256(bytes: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish().hex_encode()

func _disk_boundaries() -> void:
	var directory := "user://relay-store-"+Crypto.new().generate_random_bytes(8).hex_encode()
	var store := DiskStore.new(directory)
	var scope := "relay-lobby-v2:"+HOST
	_check(store.load_scope(scope)=={"ok":true,"found":false,"value":{}},"Missing scoped file is explicitly absent")
	_check(store.save_scope(scope,{"probe":1}).ok,"Real recoverable adapter writes separate local generation")
	_check(Session.new(_api(),Identity.new().get_value,store)._ordinary_coordinator().keep_old_room == store.keep_scope,"A room opened in the app keeps its old file before anything replaces it")
	var path := directory.path_join(scope.sha256_text()+".json")
	cleanup_paths.append(path)
	_check(Canonical.same(DiskStore.new(directory).load_scope(scope).value,{"probe":1}),"Fresh adapter reloads actual persisted JSON")
	_check(not store.save_scope("../../journey",{}).ok,"Arbitrary file paths cannot escape the scope mapping")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	raw.version = 99
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
	var before := FileAccess.get_file_as_string(path)
	var future := DiskStore.new(directory)
	_check(not future.load_scope(scope).ok and not future.save_scope(scope,{}).ok and FileAccess.get_file_as_string(path)==before,"Future generation is preserved rather than overwritten with fresh state")
	for version: Variant in ["1",[1],{}]:
		raw.version = version
		file = FileAccess.open(path,FileAccess.WRITE)
		file.store_string(JSON.stringify(raw))
		file.close()
		before = FileAccess.get_file_as_string(path)
		var odd := DiskStore.new(directory)
		_check(odd.load_scope(scope).get("error")=="unsupported_save" and not odd.save_scope(scope,{}).ok and FileAccess.get_file_as_string(path)==before,"A version that is not a number is held unchanged: %s" % [version])
		_check(DiskStore.decode_scope(odd.capture_scope(scope)).get("error")=="unsupported_save","The worker decode holds a version that is not a number: %s" % [version])
	raw.version = 1
	for scope_value: Variant in [7,[1],{},true]:
		raw.relay_online_scope = scope_value
		file = FileAccess.open(path,FileAccess.WRITE)
		file.store_string(JSON.stringify(raw))
		file.close()
		before = FileAccess.get_file_as_string(path)
		var odd := DiskStore.new(directory)
		_check(odd.load_scope(scope).get("error")=="unsupported_save" and not odd.save_scope(scope,{}).ok and FileAccess.get_file_as_string(path)==before,"A scope that is not a string is held unchanged: %s" % [scope_value])
		_check(DiskStore.decode_scope(odd.capture_scope(scope)).get("error")=="unsupported_save","The worker decode holds a scope that is not a string: %s" % [scope_value])

func _load_into(session, result: Dictionary) -> void:
	result.value = await session.load_lobby()
	result.done = true

func _check_waiting_layout(preview, viewport: SubViewport, context: String) -> void:
	for frame in range(3): await process_frame
	var screen := Rect2(Vector2.ZERO,Vector2(viewport.size))
	var panel: Control = preview.overlay.find_child("RoomActionsPanel",true,false)
	_check(preview.mode=="online_waiting" and panel != null and panel.is_visible_in_tree(),"Waiting renders the side panel: "+context)
	if panel == null: return
	var scroll: ScrollContainer = panel.find_child("RoomActionsScroll",true,false)
	var bar := scroll.get_v_scroll_bar()
	_check(bar.max_value - bar.page <= 1.0 and screen.encloses(panel.get_global_rect()),"The waiting panel fits at 720 without scrolling: "+context)
	var back: Button = null
	for button: Button in preview.overlay.find_children("*","Button",true,false):
		if button.accessibility_name == "Back" and button.is_visible_in_tree(): back = button
	_check(back != null and screen.encloses(back.get_global_rect()) and back.size.x >= 48 and back.size.y >= 48,"Back stays reachable in the header without scrolling: "+context)
	var creams := _visible_buttons(preview).filter(_is_cream)
	_check(creams.size() == 1,"Exactly one cream primary on the waiting panel: "+context)
	for button: Button in _visible_buttons(preview):
		_check(button.size.y >= 48 and button.size.x >= 48,"Waiting control keeps a 48-unit target (%s): %s" % [button.text,context])
	# The scene beside the panel is framed; under Reduce motion it lands at once.
	_check(preview._room_framed,"The waiting scene is framed beside the panel: "+context)
	var reduced: bool = preview.settings.get("reduced_motion",false)
	preview.settings.reduced_motion = true
	preview._frame_ready_world()
	_check(preview._room_framed and preview._camera_tween == null,"Reduce motion frames the scene without easing: "+context)
	preview.settings.reduced_motion = reduced
	# A redraw (a poll, a share result) keeps the framing on screen.
	var camera: Camera3D = preview.world.camera
	var settled: Dictionary = preview.WaitFraming.of(camera)
	preview._show_ready()
	await process_frame
	_check(preview._camera_tween == null and preview.WaitFraming.same(preview.WaitFraming.of(camera),settled),"A redraw keeps the settled framing without easing again: "+context)
	# A fresh framing eases in, and a redraw during the ease carries on from
	# what is on screen instead of starting over.
	preview._restore_ready_world()
	await process_frame
	preview._show_ready()
	await process_frame
	if preview._camera_tween != null:
		for frame in range(3): await process_frame
		var mid: float = camera.size
		preview._show_ready()
		await process_frame
		_check(preview._camera_tween != null and absf(camera.size - mid) < absf(settled.size - mid) and camera.size < mid + 0.01,"A redraw during the ease continues from the camera on screen: "+context)
	for frame in range(60):
		if preview._camera_tween == null or not preview._camera_tween.is_running(): break
		await process_frame
	_check(_button_named(preview,"Room options") == null and _button_named(preview,"Your rooms") == null,"The panel has no Room options or Your rooms button: "+context)
	await _check_report_block_buttons(preview,context)
	_check_no_stray_dividers(preview.overlay,context)
	await _check_replays_button(preview,context)

## A divider never sits next to nothing: in every column of the panel, something drawn comes before it and after it,
## and no two dividers touch (empty or hidden sections leave no line).
func _check_no_stray_dividers(top: Node, context: String) -> void:
	for line: Node in top.find_children("*","HSeparator",true,false):
		if not (line as Control).is_visible_in_tree(): continue
		var siblings := line.get_parent().get_children().filter(func(node: Node) -> bool: return node is HSeparator or RoomPageBuilder.has_content(node))
		var at := siblings.find(line)
		_check(at > 0 and at < siblings.size() - 1 and not siblings[at - 1] is HSeparator and not siblings[at + 1] is HSeparator,"A divider sets two drawn sections apart (%s, %s): %s" % [line.get_parent().name,line.name,context])

## Replays: a button on the panel's last line once the room has a turn to watch, hidden before; a tap
## opens this room's replays (the same collection view the finished panel's row opens).
func _check_replays_button(preview, context: String) -> void:
	var button := _button_named(preview,"Replays")
	if preview._pairs().is_empty():
		_check(button == null,"No Replays before the room has a turn to watch: "+context)
		return
	_check(button != null and button.is_visible_in_tree() and button.size.y >= 48.0 and preview._room_ready_panel.actions.is_ancestor_of(button),"Replays is on the panel's button rows with a usable tap target: "+context)
	if button == null: return
	var before: String = preview.mode
	preview.replay_pair_index = -1
	preview.controls.show_redo_chip(PlayerCopy.REDO_ASK)
	button.pressed.emit()
	await process_frame
	_check(not preview.controls.redo_chip.visible,"A replay shows no redo chip left from the last turn: "+context)
	_check(preview.replay_pair_index == 0 and preview.mode == "replay","Replays plays this room's first stage turns again: %s (was %s, now %s)" % [context,before,preview.mode])
	preview._show_ready()
	await process_frame

## Report and Block: small icon buttons at the right of the partner's name row, through the shared pop-ups
## (the reasons over the screen, Block asking first), whenever the room has a partner to report.
func _check_report_block_buttons(preview, context: String) -> void:
	var report := _button_named(preview,RoomActions.label("report"))
	var block := _button_named(preview,RoomActions.label("block"))
	if not preview._safety_available():
		_check(report == null and block == null,"No Report or Block before there is a partner: "+context)
		return
	_check(report != null and block != null and report.is_visible_in_tree() and block.is_visible_in_tree(),"Report and Block are on the panel: "+context)
	if report == null or block == null: return
	var strip: Node = preview.overlay.find_child("RoomFriendStrip",true,false)
	_check(report.get_parent() == strip and block.get_parent() == strip and report.size.x >= 44.0 and report.size.y >= 44.0 and block.size.x >= 44.0 and block.size.y >= 44.0 and report.text.is_empty() and report.icon != null and block.icon != null,"They sit in the friend strip row as icon buttons with usable tap targets: "+context)
	report.pressed.emit()
	await process_frame
	var popup: CanvasLayer = preview._report_popup
	_check(is_instance_valid(popup) and preview.mode == "safety" and popup.find_child("Reason_harassment",true,false) != null and popup.layer >= 50,"Report opens the shared report pop-up over the room: "+context)
	if is_instance_valid(popup):
		popup.modal.go_back()
		await process_frame
	_check(preview.mode != "safety" and not is_instance_valid(preview._report_popup),"Closing it returns to the room: "+context)
	block = _button_named(preview,RoomActions.label("block"))
	_check(block != null,"The panel is drawn again with Block: "+context)
	if block == null: return
	block.pressed.emit()
	await process_frame
	var block_card: CanvasLayer = preview._block_popup
	_check(is_instance_valid(block_card) and preview.mode == "safety" and block_card.find_child("BlockPopupCard",true,false) != null and block_card.layer >= 50 and not preview.get_children().any(func(node: Node) -> bool: return node is CanvasLayer and node.get_script() != null and str(node.get_script().resource_path).ends_with("safety_screen.gd")),"Block asks first in the shared block pop-up, not the old safety page: "+context)
	if is_instance_valid(block_card):
		block_card.modal.go_back()
		await process_frame
	_check(preview.mode != "safety" and not is_instance_valid(preview._block_popup),"Keeping them returns to the room: "+context)

## The envelope sits on the level page, bottom left, and opens the chapter letter
## over it; its Back tag and Android Back return to the level page, never the
## room. The play screen has no envelope.
func _check_chapter_letter(preview, context: String) -> void:
	await process_frame
	var envelope: Button = preview.overlay.find_child("ChapterLetter",true,false)
	_check(preview.mode == "ready" and envelope != null and envelope.is_visible_in_tree(),"The envelope is on the level page: "+context)
	if envelope == null: return
	var view: Rect2 = preview.get_viewport().get_visible_rect()
	var rect := envelope.get_global_rect()
	_check(rect.position.x < view.size.x * 0.25 and rect.end.y > view.size.y * 0.6 and view.encloses(rect),"The envelope sits at the level page's bottom left: "+context+" "+str(rect))
	envelope.pressed.emit()
	await process_frame
	_check(preview.mode == "room_details" and preview.overlay.find_child("ChapterLetter",true,false) != null,"The envelope opens the chapter letter: "+context)
	var back := _button_named(preview,"Back")
	if back != null: back.pressed.emit()
	await process_frame
	_check(preview.mode == "ready" and preview.overlay.find_child("ChapterLetter",true,false) != null,"Back from the letter returns to the level page: "+context)
	preview.overlay.find_child("ChapterLetter",true,false).pressed.emit()
	await process_frame
	preview._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(preview.mode == "ready" and not preview._leaving,"Android Back from the letter returns to the level page: "+context)
	preview._begin()
	await process_frame
	_check(preview.mode == "play" and not (preview.find_child("ChapterLetter",true,false) != null and preview.find_child("ChapterLetter",true,false).is_visible_in_tree()),"The play screen has no envelope: "+context)
	preview._show_ready()
	await process_frame

## The wide panel shows everything without a scroll bar at this size.
func _check_panel_fits(preview, viewport: SubViewport, context: String) -> void:
	for frame in range(3): await process_frame
	var panel: Control = preview.overlay.find_child("RoomActionsPanel",true,false)
	_check(panel != null and panel.is_visible_in_tree(),"The side panel is drawn: "+context)
	if panel == null: return
	var bar: ScrollBar = (panel.find_child("RoomActionsScroll",true,false) as ScrollContainer).get_v_scroll_bar()
	_check(bar.max_value - bar.page <= 1.0 and Rect2(Vector2.ZERO,Vector2(viewport.size)).encloses(panel.get_global_rect()),"The panel fits without scrolling (%.0f of %.0f): %s" % [bar.max_value,bar.page,context])

## The room panel's visible action buttons, top to bottom, as drawn.
func _panel_texts(preview) -> Array:
	if not is_instance_valid(preview._room_ready_panel): return []
	return preview._room_ready_panel.actions.find_children("*","Button",true,false).filter(func(button: Button): return button.is_visible_in_tree()).map(func(button: Button): return button.text if not button.text.is_empty() else "[icon] "+button.accessibility_name)

func _header_texts(preview) -> Array:
	if not is_instance_valid(preview._room_ready_panel): return []
	return preview._room_ready_panel.header.find_children("*","Button",true,false).map(func(button: Button): return button.text if not button.text.is_empty() else "[icon] "+button.accessibility_name)

func _visible_buttons(preview) -> Array:
	return preview.overlay.find_children("*","Button",true,false).filter(func(button: Button): return button.is_visible_in_tree())

func _visible_labels(preview) -> Array:
	return preview.overlay.find_children("*","Label",true,false).filter(func(label: Label): return label.is_visible_in_tree())

func _is_cream(button: Button) -> bool:
	var style := button.get_theme_stylebox("normal")
	return style is StyleBoxFlat and (style as StyleBoxFlat).bg_color.r > 0.7 and (style as StyleBoxFlat).bg_color.g > 0.85

func _button_named(app, text: String) -> Button:
	var roots: Array = [app.overlay]
	for root_node: Node in roots:
		for button: Button in root_node.find_children("*","Button",true,false):
			if button.text==text or button.accessibility_name==text:
				return button
	return null

func _ok(data: Dictionary) -> Dictionary:
	return {"ok":true,"status":200,"data":data}

## A synthetic capability answer as the server gives it: a room-level-1 answer
## holds at most 16 chapters, so more (unreleased ones included) come only as
## the room-level-2 answer this build asks for (rooms_api.gd).
static func room_level_caps(caps: Dictionary) -> Dictionary:
	if caps.chapters.size() > 16: caps.merge({"room_level":2,"max_join_versions":16,"max_stages":8})
	return caps

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _checking_lines() -> Array:
	var copy = preload("res://presentation/player_copy.gd")
	return [copy.RELAY_PREVIEW_AE39B1E4A9F7, copy.RELAY_PREVIEW_F85672E29DEB]
