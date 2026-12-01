extends SceneTree
## Real session/controller/disk journal with deferred synthetic HTTP, no provider.
const Session = preload("res://services/relay_online_session.gd")
const PhotoStore = preload("res://services/turn_photo_store.gd")
const Flow = preload("res://presentation/reaction_photo_flow.gd")
const UI = preload("res://tests/test_reaction_photos.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Online = preload("res://tests/test_relay_online.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const OWNER := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "40173cc9d5bee436613f7a"

class Memory:
	extends RefCounted
	var values: Dictionary = {}
	func load_scope(scope: String) -> Dictionary:
		return {"ok":true,"found":values.has(scope),"value":values.get(scope,{}).duplicate(true)}
	func save_scope(scope: String, value: Dictionary) -> Dictionary:
		values[scope] = value.duplicate(true)
		return {"ok":true}

class Identity:
	extends RefCounted
	var player := OWNER
	var epoch := 1
	var ready := true
	func read() -> Dictionary:
		return {"ready":ready,"player_id":player,"epoch":epoch}

class Disk:
	extends RefCounted
	var store: RefCounted
	var writes := 0
	var fail_write := false
	var fail_read := false
	var fail_code := "storage_unavailable"
	func _init(path: String) -> void:
		store = PhotoStore.new(path)
	func load_scope(scope: String) -> Dictionary:
		return {"ok":false} if fail_read else store.load_scope(scope)
	func save_scope(scope: String, value: Dictionary) -> Dictionary:
		if fail_write: return {"ok":false,"error":fail_code}
		writes += 1
		return store.save_scope(scope,value)

class Api:
	extends Node
	signal release
	var player_id := OWNER
	var device_token := "synthetic-not-a-credential"
	var base_url := "https://synthetic.invalid"
	var busy := false
	var hold_receipt := false
	var deny_receipt := false
	var exists := false
	var joined := false
	var server: RefCounted = Online.RoomServer.new(Registry.RELAY, ROOM, OWNER, GUEST)
	var calls: Array = []
	var respond: Callable
	func configured() -> bool:
		return true
	func request_json(method: int, path: String, body: Dictionary = {}, still: Callable = Callable()) -> Dictionary:
		return await request_json_with_headers(method, path, body, PackedStringArray(), still)
	func request_json_with_headers(method: int, path: String, body: Dictionary, headers: PackedStringArray, _still: Callable = Callable()) -> Dictionary:
		busy = true
		var request := {"method":method,"path":path,"body":body.duplicate(true),"owner":player_id,"headers":headers}
		calls.append(request)
		if hold_receipt and "/operations/" in path:
			hold_receipt = false
			await release
		var result: Dictionary = respond.call(request)
		busy = false
		return result

var checks := 0
var failures := 0
var continued := 0
var fixtures: Dictionary = {}
var test_directory := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func _continued() -> void:
	continued += 1

func _ok(value: Dictionary) -> Dictionary:
	return {"ok":true,"status":200,"data":value}

## The room as the server shows it to `owner`; before the friend joins it names no guest.
func _snapshot(api: Api, owner: String) -> Dictionary:
	var state: Dictionary = api.server.view(owner)
	# A room made without asking for other rules names none, as the server sends it.
	state.erase("simulation_version")
	if not api.joined:
		state.guest_id = null
		if state.active_player_id == GUEST: state.active_player_id = null
	return state

func _server(request: Dictionary, api: Api) -> Dictionary:
	var path: String = request.path
	if path == "/v2/capabilities":
		var relay := Registry.descriptor(Registry.RELAY)
		return _ok({"api_version":2,"recording_version":2,"simulation_version":2,"mutations_enabled":true,"photo_uploads_enabled":true,"validation":"structural_client_replay_required","chapters":[{"level_id":relay.level_id,"level_version":relay.level_version,"definition_hash":relay.definition_hash,"premium":relay.premium,"simulation_version":relay.simulation_version,"recording_version":relay.recording_version}]})
	if path == "/v2/rooms":
		if request.method == HTTPClient.METHOD_POST:
			api.exists = true
			return _ok(_snapshot(api,request.owner))
		return _ok({"rooms":[_snapshot(api,request.owner)] if api.exists else []})
	if path == "/v2/rooms/" + ROOM:
		api.server._read(request.owner, request.headers)
		return _ok(_snapshot(api,request.owner))
	if "/operations/" in path:
		var key := path.get_file()
		if api.deny_receipt or not api.server.receipts.has(key): return {"ok":false,"status":404,"code":"operation_not_found"}
		return _ok({"receipt":api.server.receipts[key].duplicate(true),"room":_snapshot(api,request.owner)})
	if "/photos/" in path:
		return _ok({"photo":null,"jpeg_base64":null}) if request.method == HTTPClient.METHOD_GET else {"ok":false,"status":0,"code":"connection_interrupted"}
	if path.begins_with("/v2/rooms/" + ROOM + "/"):
		var answer: Dictionary = api.server.transport({"method":request.method,"path":path,"body":request.body,"headers":request.headers,"owner_player_id":request.owner})
		if answer.get("ok",false) and answer.data is Dictionary and answer.data.has("room"): answer.data.room = _snapshot(api,request.owner)
		return answer
	return {"ok":false,"status":404,"code":"not_found"}

func _run() -> void:
	for player: String in [OWNER, GUEST]: OpenTurnStore.erase_owner(player)
	for name: String in ["relay-a","relay-b","relay-c"]:
		fixtures[name] = Online.FakeApi.fixture(name)
	test_directory = "user://photo-fast-skip-%d" % Time.get_ticks_usec()
	var api := Api.new()
	api.respond = _server.bind(api)
	root.add_child(api)
	var identity := Identity.new()
	var memory := Memory.new()
	var disk := Disk.new(test_directory)
	var session := Session.new(api,identity.read,memory)
	session.photo_store = disk
	_check(await session.load_lobby() and await session.create_room() == ROOM,"Create a real verified coordinator through synthetic transport")
	_check(session.coordinator.save_draft(fixtures["relay-a"]) and await session.coordinator.commit(fixtures["relay-a"]),"Actual first contribution accepted and natively verified")
	var first: Dictionary = session.coordinator.last_receipt()
	var scope := "turn-photo-v1:" + OWNER + ":" + ROOM + ":t0-0-a"
	_check(not disk.load_scope(scope).found,"Fresh accepted turn initially has no optional photo journal")
	var host := UI.Host.new()
	root.add_child(host)
	var capture := UI.Capture.new()
	var flow := Flow.new()
	flow.capture_override = capture
	flow.configure(host,session)
	host.add_child(flow)
	api.hold_receipt = true
	flow.offer(first,_continued)
	_check(api.busy and flow.controller.busy(),"Real photo controller is busy awaiting its initial receipt GET")
	_check(disk.load_scope(scope).found and session.local_photo_key(ROOM,"t0-0-a",first.recording_hash)==first.idempotency_key,"Receipt hint reaches the real disk journal before any await")
	_check(host.has_button("Keep playing"),"Continue remains available during the HTTP wait")
	flow._continue()
	api.release.emit()
	await process_frame
	_check(continued==1 and not flow.active and flow.controller.target().is_empty(),"Fast Skip invalidates late busy-controller response without restoring UI")
	_check(capture.count==0 and api.calls.all(func(call: Dictionary) -> bool: return not ("/photos/" in call.path and call.method != HTTPClient.METHOD_GET)),"Fast Skip starts no camera or media mutation")
	# The partner passes the stage on. The local coordinator then replays that
	# exact turn and genuinely commits its own next turn, the one that closes the stage.
	api.joined = true
	var passed: Dictionary = api.server._turn(GUEST,{"base_revision":api.server.revision,"idempotency_key":"synthetic-partner-pass","branch":0,"recording":fixtures["relay-b"]})
	_check(passed.get("ok",false),"The partner's pass is accepted by the room")
	_check(await session.coordinator.refresh(),"New partner turn passes actual native replay verification")
	_check(session.coordinator.save_draft(fixtures["relay-c"]) and await session.coordinator.commit(fixtures["relay-c"]),"Next own contribution genuinely overwrites the latest gameplay receipt")
	_check(session.coordinator.last_receipt().turn_id=="t0-0-c" and session.coordinator.last_receipt().idempotency_key!=first.idempotency_key,"Latest receipt no longer contains the original key")
	flow.queue_free()
	await process_frame
	session.invalidate_identity()
	var restarted := Session.new(api,identity.read,memory)
	var restarted_disk := Disk.new(test_directory)
	restarted.photo_store = restarted_disk
	_check(await restarted.load_lobby() and await restarted.open_room(ROOM),"Restart loads saved gameplay and current room")
	_check(restarted.local_photo_key(ROOM,"t0-0-a",first.recording_hash)==first.idempotency_key,"Original historical key survives a later own receipt and a fresh disk-store instance")
	# The same regression can be run against the exact pre-fix product files,
	# before tests for the new retention API. This is a test-only early exit.
	if OS.get_cmdline_user_args().has("--regression-only"):
		await _finish(restarted_disk,host,api)
		return
	flow = Flow.new()
	flow.capture_override = UI.Capture.new()
	flow.configure(host,restarted)
	host.add_child(flow)
	var reference := {"room_id":ROOM,"turn_id":"t0-0-a","recording_hash":first.recording_hash}
	await flow.open_owned(reference,_continued)
	_check(flow.controller.target().get("gameplay_key")==first.idempotency_key and host.has_button("PhotoTake"),"Historical entry re-fetches original authenticated receipt before allowing editing")
	_check(api.calls.any(func(call: Dictionary) -> bool: return call.path.ends_with("/operations/"+str(first.idempotency_key))),"Historical editing uses the exact retained operation key")
	flow._continue()
	await _guards(restarted,restarted_disk,api,identity,first,host,flow)
	await _finish(restarted_disk,host,api)

func _finish(disk: Disk, host: Node, api: Api) -> void:
	host.queue_free()
	api.queue_free()
	await process_frame
	_check(disk.store.erase_owner(OWNER).ok,"Erase only synthetic owner journals")
	_check(disk.store.erase_owner(GUEST).ok,"Other synthetic owner has no leaked journal")
	for player: String in [OWNER, GUEST]: OpenTurnStore.erase_owner(player)
	var owner_directory := test_directory.path_join(OWNER.sha256_text())
	if DirAccess.dir_exists_absolute(owner_directory): DirAccess.remove_absolute(owner_directory)
	if DirAccess.dir_exists_absolute(test_directory): DirAccess.remove_absolute(test_directory)
	print("After You photo fast Skip: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _guards(session: RefCounted, disk: Disk, api: Api, identity: Identity, first: Dictionary, host: Control, flow: Node) -> void:
	var latest: Dictionary = session.coordinator.last_receipt()
	var scope := "turn-photo-v1:" + OWNER + ":" + ROOM + ":" + str(latest.turn_id)
	var changed := latest.duplicate(true)
	changed.recording_hash = "f".repeat(64)
	var writes := disk.writes
	_check(not session.remember_photo_receipt(changed) and disk.writes==writes,"Mismatched receipt cannot create a hint even with plausible identifiers")
	var bare := {"room_id":ROOM,"turn_id":latest.turn_id,"recording_hash":latest.recording_hash,"idempotency_key":latest.idempotency_key}
	_check(not session.remember_photo_receipt(bare),"Arbitrary replay reference cannot seed a previously absent hint")
	disk.fail_write = true
	var calls := api.calls.size()
	await flow.offer(latest,_continued)
	_check(host.has_button("PhotoSkip") and host.has_button("PhotoRetry") and api.calls.size()==calls,"Failed synchronous local write reports retry/Continue without dispatching optional HTTP")
	flow._continue()
	_check(not disk.load_scope(scope).found and session.coordinator.last_receipt()==latest,"Failed hint write leaves gameplay receipt and progress intact")
	disk.fail_code = "local_photo_history_full"
	await flow.offer(latest,_continued)
	_check(host.has_button("PhotoSkip") and api.calls.size()==calls and session.coordinator.last_receipt()==latest,"Local photo-history capacity failure remains optional and cannot fail gameplay")
	flow._continue()
	disk.fail_write = false
	_check(session.remember_photo_receipt(latest),"Explicit retry persists the latest verified receipt after storage recovers")
	var saved: Dictionary = disk.load_scope(scope).value
	# A valid outstanding delete request plus cleanup work must remain untouched.
	var body := {"idempotency_key":"synthetic-photo-delete","recording_hash":latest.recording_hash,"expected_photo_revision":0,"expected_photo_hash":null}
	var material := body.duplicate(true)
	material.merge({"operation":"photo_delete","turn_id":latest.turn_id})
	saved.pending = {"operation":"photo_delete","body":body,"request_hash":Canonical.digest(material),"local_photo_id":"","held":false}
	saved.selection = {"status":"kept","photo_id":"2".repeat(32),"mime":"image/jpeg","width":1,"height":1,"byte_count":1,"sha256":"a".repeat(64),"metadata_removed":true,"uploaded":false}
	saved.cleanup = ["1".repeat(32)]
	_check(disk.save_scope(scope,saved).ok,"Store a structurally valid uncertain photo request")
	var before := JSON.stringify(disk.load_scope(scope).value)
	var journal_path: String = disk.store._path(scope)
	var before_bytes := FileAccess.get_file_as_bytes(journal_path)
	writes = disk.writes
	_check(session.remember_photo_receipt(latest) and disk.writes==writes and JSON.stringify(disk.load_scope(scope).value)==before and FileAccess.get_file_as_bytes(journal_path)==before_bytes,"Remembering a matching receipt preserves exact pending/selection/cleanup journal bytes with no write")
	var controller: RefCounted = session.create_photo_controller(Callable())
	_check(await controller.open_owned_turn(ROOM,latest.idempotency_key) and not controller.pending().is_empty(),"Unchanged strict controller accepts the preserved outstanding request")
	controller.invalidate_identity()
	disk.fail_read = true
	writes = disk.writes
	_check(not session.remember_photo_receipt(latest) and disk.writes==writes,"Unreadable journal is held, never overwritten")
	disk.fail_read = false
	api.deny_receipt = true
	await flow.open_owned({"room_id":ROOM,"turn_id":first.turn_id,"recording_hash":first.recording_hash},_continued)
	_check(not host.has_button("PhotoTake") and flow.controller.target().is_empty(),"A durable hint alone cannot bypass authoritative receipt GET denial")
	flow._continue()
	api.deny_receipt = false
	api.hold_receipt = true
	flow.open_owned({"room_id":ROOM,"turn_id":first.turn_id,"recording_hash":first.recording_hash},_continued)
	_check(flow.controller.busy(),"Historical receipt verification is genuinely pending before identity epoch changes")
	writes = disk.writes
	identity.epoch += 1
	session.invalidate_identity()
	flow.invalidate()
	api.release.emit()
	await process_frame
	_check(not flow.active and flow.controller.target().is_empty() and disk.writes==writes,"Changed identity epoch discards the old response without photo journal or UI revival")
	identity.player = GUEST
	api.player_id = GUEST
	writes = disk.writes
	_check(not session.remember_photo_receipt(latest) and disk.writes==writes,"Changed owner cannot reuse the previous owner's coordinator receipt or journal")
	_check(session.local_photo_key(ROOM,first.turn_id,first.recording_hash)=="","Previous owner's historical hint is invisible after identity switch")
	identity.ready = false
	_check(not session.remember_photo_receipt(first) and disk.writes==writes,"Deleted/unready identity cannot retain a new hint")
