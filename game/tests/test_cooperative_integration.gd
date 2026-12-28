extends SceneTree
## New chapter evidence traverses the same durable local and online boundaries.
const Registry = preload("res://services/chapter_registry.gd")
const Journey = preload("res://services/relay_journey.gd")
const Archive = preload("res://services/attempt_archive.gd")
const Storage = preload("res://services/local_save.gd")
const Coordinator = preload("res://services/relay_room_coordinator.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const RecordingCodec = preload("res://core/v2/recording_codec.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const Retained = preload("res://tests/retained_chapter_fixture.gd")
const Golden = preload("res://tests/golden_support.gd")
const Boundaries = preload("res://tests/test_relay_room_coordinator.gd")
const OnlineTests = preload("res://tests/test_relay_online.gd")
const Session = preload("res://services/relay_online_session.gd")
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
var checks := 0
var failures := 0
var documents: Dictionary = {}
var directory := "user://cooperative-integration-" + Crypto.new().generate_random_bytes(8).hex_encode()

class Disk extends Storage:
	var reject := false
	func update_values(changes: Dictionary, erase_keys: Array = []) -> bool:
		if reject:
			last_error = "Synthetic storage failure"
			return false
		return super(changes, erase_keys)

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(directory)
	var keys := Registry.keys().filter(func(key: String) -> bool: return Registry.is_cooperative(key) and not Registry.solo_only(key) and key not in Registry.UNRELEASED)
	_check(not keys.is_empty(), "The registry lists released cooperative chapters to check")
	for key: String in keys:
		var level := Registry.definition(key)
		# Fixtures sit in the family's folder (golden_support.gd fixture_prefixes).
		var prefixes := Golden.fixture_prefixes(key)
		var stages: String = prefixes.stages
		var chapter: String = prefixes.chapter
		var item := {"definition": level, "stages": [], "checkpoints": [_fixture(chapter + "initial-checkpoint")]}
		_check(Canonical.same(level, _fixture(chapter + "definition")), "Backend-shared definition remains exact for " + key)
		for stage: Dictionary in level.stages:
			var turns := _turns(stages + stage.id)
			_check(turns.size() >= 3 and turns[0].role == "a" and turns[-1].completed == true, "%s %s: a first turn, passes and a closing turn are recorded" % [key, stage.id])
			item.stages.append(turns)
			item.checkpoints.append(_fixture(stages + stage.id + "-checkpoint"))
		if failures: break
		documents[key] = item
		_local(key, item)
		await _online(key, item)
	await _retained_join_intents()
	_remove_tree(directory)
	print("COOPERATIVE INTEGRATION: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _local(key: String, item: Dictionary) -> void:
	var path := directory.path_join(key.replace("@", "-") + ".json")
	_check(Retained.seed(path,key),"Retained published recordings start from their exact old journal pin")
	var disk := Disk.new(path)
	var journal := Journey.new(path, disk, key)
	journal.load_data()
	_check(not journal.read_only and journal.stage_id() == item.definition.stages[0].id, "Each chapter opens its own empty journal")
	var live: RefCounted = journal.create_live_simulation()
	_check(live != null and live.get_script() == Registry.simulation_script(key), "The registry supplies the exact physical engine to the actual journal")
	if live == null: return
	live.step({"move_x": 1.0})
	_check(journal.save_live_draft(live), "The registered live engine saves an actual rehearsal interval")
	var draft: Dictionary = journal.draft()
	var restart := Journey.new(path, null, key)
	restart.load_data()
	_check(not restart.read_only and Canonical.same(restart.draft(), draft) and restart.pairs().is_empty(), "Restart retains the exact draft without accepting it")
	var before := _hashes(path)
	var foreign := Journey.new(path, null, Registry.RELAY if key != Registry.RELAY else Registry.FIRST_STEPS)
	foreign.load_data()
	_check(foreign.read_only and _hashes(path) == before, "Opening the journal with another chapter preserves all saved generations")
	var first: Array = item.stages[0]
	disk.reject = true
	_check(not journal.accept_recording(first[0]) and journal.role() == "a" and _hashes(path) == before, "A failed first acceptance rolls back role and exact durable bytes")
	disk.reject = false
	_check(journal.accept_recording(first[0]), "A real verified source advances only after its durable write")
	live = journal.create_live_simulation()
	if live == null:
		_check(false, "Accepted source must permit a live receiver")
		return
	for frame: Dictionary in Registry.simulation_script(key).expand_recording_inputs(first[1]).slice(0, 20): live.step(frame)
	_check(journal.save_live_draft(live), "Receiver rehearsal uses the immutable accepted source")
	before = _hashes(path)
	var source_hash := Canonical.digest(journal.prior_recording())
	var forged := _changed_inputs(first[1])
	_check(not journal.accept_recording(forged) and _hashes(path) == before and Canonical.digest(journal.prior_recording()) == source_hash, "Rehashed receiver tampering preserves the real draft and accepted source")
	for turn: Dictionary in first.slice(1):
		_check(journal.accept_recording(turn), "%s: turn %s is accepted over the turn before it" % [key, str(turn.recording_hash).left(8)])
	_check(journal.pairs().size() == 1 and not journal.chapter_complete(), "One real stage cannot complete a chapter of several")
	for index: int in range(1, item.stages.size()):
		for turn: Dictionary in item.stages[index]:
			_check(journal.accept_recording(turn), "%s: stage %d's turn %s is accepted against its exact carried state" % [key, index + 1, str(turn.recording_hash).left(8)])
	var completed: Array = journal.pairs()
	_check(journal.chapter_complete() and Canonical.same(journal.checkpoint(), item.checkpoints[-1]), "Completion keeps exact native-generated physical proof: " + key)
	_check(journal.fork_from_stage(1) and journal.pairs().size() == 1, "Retrying the second stage preserves the independently completed first stage")
	var archives: Array = journal.archived_attempts()
	_check(archives.size() == 1 and Canonical.same(Archive.load_attempt(journal.save_path(), "relay", str(archives[0].id), Journey.MAX_SAVE_BYTES).get("pairs"), completed), "A retry retains the previous complete attempt for replay")

func _online(key: String, item: Dictionary) -> void:
	var boundary := Boundaries.Boundary.new()
	boundary.turn_root = directory.path_join("turns-" + key.replace("@", "-"))
	var coordinator = _coordinator(boundary)
	_check(coordinator.bind_room(ROOM), "Bind a new room within the injected test owner")
	boundary.responses.append(_ok(_room(item)))
	_check(await coordinator.refresh() and coordinator.chapter_key() == key, "The real coordinator replay-verifies the new chapter snapshot")
	var live: RefCounted = coordinator.create_live_simulation()
	_check(live != null and live.get_script() == Registry.simulation_script(key), "Online admission dispatches the exact bundled physical engine")
	if live == null: return
	live.step({"move_x": 1.0})
	var saved_live: bool = coordinator.save_live_draft(live)
	_check(saved_live, "Online rehearsals persist through the existing live-draft boundary: " + coordinator.last_code + " " + coordinator.last_error)
	if Registry.descriptor(key).premium:
		boundary.responses.append({"ok": false, "status": 402, "code": "host_unlock_required"})
	_check(not await coordinator.commit(item.stages[0][0]), "A lost acknowledgement or host access hold leaves the submitted source pending")
	var pending: Dictionary = coordinator.pending()
	_check(not pending.is_empty() and boundary.all_posts_persisted, "The source request is durable before transport")
	if pending.is_empty(): return
	_check(not pending.held, "A recoverable purchase hold does not retire the original source request")
	var restarted = _coordinator(boundary)
	_check(restarted.bind_room(ROOM) and Canonical.same(restarted.pending(), pending), "Restart preserves the exact idempotent source request")
	if Registry.descriptor(key).premium:
		boundary.responses.append({"ok": false, "status": 404, "code": "operation_not_found"})
	boundary.responses.append(_ok(_receipt(item, pending.body, _room(item, 0, 1, 2))))
	_check(await restarted.reconcile() and restarted.pending().is_empty(), "The matching receipt reconciles the original accepted source")
	if Registry.descriptor(key).premium:
		_check(Canonical.same(boundary.requests[-1].body, pending.body), "Restored paid-host access retries the exact body and key after a missing receipt")
	boundary.responses.append(_ok(_room(item, 0, 1, 3)))
	_check(await restarted.refresh() and restarted.create_live_simulation() == null, "The host waits when the next turn belongs to its partner")
	# The second stage's proof needs the first stage's turns on this phone.
	_hold_turns(boundary, item, 0)
	boundary.responses.append(_ok(_room(item, 1, 1, 4)))
	_check(await restarted.refresh(), "The second stage's first turn arrives with independently replayed prior-stage proof")
	live = restarted.create_live_simulation()
	var mine_next := OpenTurns.slot(OpenTurnStore.first_slot(item.definition.stages[1], item.checkpoints[1]), 2) == "p0"
	_check((live != null) == mine_next and (live == null or live.active_slot == "p0"), "The host plays only its own turns, never switching physical identity")
	var before: Dictionary = restarted.snapshot()
	var wrong := _room(item, 1, 1, 5)
	wrong.definition_hash = "f".repeat(64)
	boundary.responses.append(_ok(wrong))
	_check(not await restarted.refresh() and Canonical.same(restarted.snapshot(), before), "Unknown chapter hashes cannot replace the last verified room")
	for index: int in range(1, item.definition.stages.size()): _hold_turns(boundary, item, index)
	boundary.responses.append(_ok(_room(item, item.definition.stages.size(), 0, 5)))
	_check(await restarted.refresh() and restarted.snapshot().active_role == "complete", "A full room proof reaches completion through the shared coordinator: " + key)
	var valid_snapshot: Dictionary = restarted.snapshot()
	var wrong_version := _room(item, item.definition.stages.size(), 0, 6)
	wrong_version.simulation_version = 6 if Registry.is_journey(key) else 7
	boundary.responses.append(_ok(wrong_version))
	_check(not await restarted.refresh() and Canonical.same(restarted.snapshot(),valid_snapshot), "Foreign physical rules cannot replace a verified retained snapshot")

func _coordinator(boundary: Boundaries.Boundary):
	var coordinator = Coordinator.new(boundary.transport, boundary.load_store, boundary.save_store, boundary.owner, boundary.key)
	coordinator.turn_store_root = boundary.turn_root
	return coordinator

## Keeps on the phone the host's copies of every turn of stage `index`: what a
## phone that played or watched them holds.
func _hold_turns(boundary: Boundaries.Boundary, item: Dictionary, index: int) -> void:
	var store := OpenTurnStore.new(HOST, ROOM, boundary.turn_root)
	for turn: Dictionary in item.stages[index]:
		_check(store.keep_turn(index, turn), "The phone keeps its copy of a turn of stage %d" % index)

## A room view as the server sends it, for the host: stage `index` with its
## first `played` fixture turns played (an index past the last stage is the
## finished room). The newest turn comes whole; earlier ones from the phone.
func _room(item: Dictionary, index: int = 0, played: int = 0, revision: int = 1) -> Dictionary:
	var level: Dictionary = item.definition
	var finished: bool = index == level.stages.size()
	var checkpoint: Dictionary = item.checkpoints[index]
	var turns: Array = [] if finished else item.stages[index].slice(0, played)
	var stage: Dictionary = {} if finished else level.stages[index]
	var first_slot := "" if finished else OpenTurnStore.first_slot(stage, checkpoint)
	var turn := 0 if finished else turns.size() + 1
	var cap := 0 if finished else OpenTurns.cap(stage)
	return {"schema_version": 2, "api_version": 2, "simulation_version": level.simulation_version, "room_id": ROOM, "revision": revision, "branch": 0,
		"stage_index": index, "level_id": level.id, "level_version": level.version, "definition_hash": Canonical.digest(level),
		"host_id": HOST, "guest_id": GUEST, "checkpoint": checkpoint, "a_turn_id": "t0-%d-a" % index if not turns.is_empty() else null,
		"completed_pair_ids": range(index).map(func(done: int) -> String: return "p0-%d" % done), "invite_code": "A1".repeat(10),
		"invite_expires_at": "2026-09-30T12:00:00Z", "created_at": "2026-09-27T12:00:00Z", "updated_at": "2026-09-27T12:00:00Z",
		"active_role": "complete" if finished else "b" if not turns.is_empty() else "a",
		"first_player_id": null if finished else (HOST if first_slot == "p0" else GUEST),
		"active_player_id": null if finished else (HOST if OpenTurns.slot(first_slot, turn) == "p0" else GUEST), "player_slot": "p0",
		"stage_id": "" if finished else stage.id, "recording_a": OpenTurnStore.strip(turns[0]) if not turns.is_empty() else null,
		"validation": "structural_client_replay_required",
		"open_turns": {"turn": turn, "cap": cap, "must_finish": not finished and turn >= cap, "pass_bytes": 0 if finished else 262144,
			"turn_hashes": turns.map(func(record: Dictionary) -> String: return record.recording_hash),
			"newest": turns[-1] if not turns.is_empty() else null, "closing": null}}

## The server's receipt for the host's first turn, with `room` after it.
func _receipt(item: Dictionary, body: Dictionary, room: Dictionary) -> Dictionary:
	return {"room": room, "receipt": {"schema_version": 2, "room_id": ROOM, "idempotency_key": body.idempotency_key,
		"request_hash": Coordinator._request_hash("turns", body), "operation": "turns", "accepted_revision": body.base_revision + 1,
		"branch": 0, "stage_index": 0, "stage_id": body.recording.stage_id, "turn_id": OpenTurns.turn_id(0, 0, 1),
		"recording_hash": body.recording.recording_hash, "pair_id": null, "checkpoint_hash": item.checkpoints[0].checkpoint_hash}}

## `recording` with its first run's stick moved and its hash made again by
## hand: changed inputs that still hash to themselves.
func _changed_inputs(recording: Dictionary) -> Dictionary:
	var runs: Array = RecordingCodec.actions(recording)
	runs[0].x = -100 if int(runs[0].x) != -100 else 100
	var value := recording.duplicate(true)
	value.packed = RecordingCodec.pack(runs, RecordingCodec.checks(recording), int(recording.duration_ticks))
	value.erase("recording_hash")
	value.recording_hash = Canonical.digest(value)
	return value

## A stage's recorded turns in play order: -a, -b, -c and so on while they exist.
func _turns(prefix: String) -> Array:
	var turns: Array = []
	for letter: String in ["a", "b", "c", "d", "e", "f"]:
		if not FileAccess.file_exists("res://tests/fixtures/" + prefix + "-" + letter + ".json"): break
		turns.append(_fixture(prefix + "-" + letter))
	return turns

func _remove_tree(path: String) -> void:
	for sub: String in DirAccess.get_directories_at(path): _remove_tree(path.path_join(sub))
	for filename: String in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(filename))
	DirAccess.remove_absolute(path)

func _fixture(name: String) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/" + name + ".json"))
	_check(value is Dictionary, "Native-generated fixture exists: " + name)
	return value if value is Dictionary else {}

func _retained_join_intents() -> void:
	for versions: Variant in [null,[2,4,5],[2,4,5,6],[2,4,5,6,7],[2,4,5,6,7,8]]:
		var body := {"invite_code":"A1".repeat(10)}
		if versions != null: body.supported_simulation_versions = versions
		var pending := {"path":"/v2/rooms/join","body":body,"request_hash":Canonical.digest({"path":"/v2/rooms/join","body":body})}
		var store := OnlineTests.MemoryStore.new()
		store.save_scope("relay-lobby-v2:"+HOST,{"schema_version":1,"owner_player_id":HOST,"room_ids":[],"last_room":"","pending":pending})
		var identity := OnlineTests.Identity.new()
		var api := OnlineTests.FakeApi.new()
		api.responder = func(request: Dictionary):
			if request.path == "/v2/capabilities":
				return _ok({"api_version":2,"recording_version":2,"simulation_version":2,"mutations_enabled":true,"validation":"structural_client_replay_required","chapters":[]})
			if request.path == "/v2/rooms": return _ok({"rooms":[]})
			return {"ok":false,"status":0,"code":"connection_interrupted"}
		root.add_child(api)
		var session := Session.new(api,identity.get_value,store)
		_check(await session.load_lobby() and Canonical.same(session.pending_lobby(),pending), "Retained join intents load without upgrading their body or hash: " + session.last_error)
		await session.retry_lobby()
		_check(not api.calls.is_empty() and Canonical.same(api.calls[-1].body,body) and Canonical.same(session.pending_lobby(),pending), "Retry sends the exact retained join body after support for seven is added")
		if versions == null:
			var fresh := Session.new(api,identity.get_value,OnlineTests.MemoryStore.new())
			_check(await fresh.load_lobby(),"A fresh lobby can start without any server-creatable chapters")
			await fresh.join_room("A1".repeat(10))
			_check(Canonical.same(api.calls[-1].body.get("supported_simulation_versions"),[2,4,5,6,7,8,9,10]),"New join requests advertise all bundled replay versions independently of creation gates")
		api.queue_free()
		await process_frame

func _hashes(path: String) -> Dictionary:
	var result := {}
	for suffix: String in ["", ".backup", ".tmp"]:
		result[suffix] = FileAccess.get_sha256(path + suffix) if FileAccess.file_exists(path + suffix) else "absent"
	return result

func _ok(value: Dictionary) -> Dictionary: return {"ok": true, "status": 200, "data": value}

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
