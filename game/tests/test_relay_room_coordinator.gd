extends SceneTree

const Coordinator = preload("res://services/relay_room_coordinator.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const RecordingCodec = preload("res://core/v2/recording_codec.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const KnownCheckpoints = preload("res://core/physical/known_checkpoints.gd")
const RoomFiles = preload("res://services/relay_online_store.gd")
const AccountCleanup = preload("res://services/deleted_identity_cache_cleanup.gd")
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
## relay-isles@3's recorded turns in play order: each stage's first turn, a
## pass, and the turn that closes it. The relay stage starts with the host's
## pip, the garden with the guest's, who did not close the relay.
const TURNS := ["relay-a", "relay-b", "relay-c", "garden-a", "garden-b", "garden-c"]
## The checkpoint each stage starts from, then the finished room's.
const CHECKPOINTS := ["initial-checkpoint", "relay-checkpoint", "final-checkpoint"]
## Where every test phone keeps its open turns copies (one folder per Boundary).
const TURN_ROOT := "user://coordinator-test-turns"

class Boundary:
	extends RefCounted
	signal release
	var identity := {"ready": true, "player_id": HOST, "epoch": 1}
	var disk: Dictionary = {}
	var requests: Array = []
	var writes: Array = []
	var responses: Array = []
	var fail_load := false
	var fail_save := false
	var wait_response := false
	var all_posts_persisted := true
	var on_save: Callable
	var on_request: Callable
	var key_counter := 0
	## This phone's open turns copies: a fresh Boundary is a phone that holds none.
	var turn_root := TURN_ROOT.path_join(Crypto.new().generate_random_bytes(6).hex_encode())
	func owner() -> Dictionary:
		return identity.duplicate(true)
	func load_store(scope: String) -> Dictionary:
		return {"ok": not fail_load, "found": disk.has(scope), "value": disk.get(scope, {}).duplicate(true)}
	func save_store(scope: String, value: Dictionary) -> Dictionary:
		writes.append(scope)
		if fail_save:
			return {"ok": false}
		disk[scope] = JSON.parse_string(JSON.stringify(value))
		if on_save.is_valid():
			on_save.call()
		return {"ok": true}
	func key() -> String:
		key_counter += 1
		return "synthetic-operation-%04d" % key_counter
	func transport(request: Dictionary) -> Dictionary:
		requests.append(request.duplicate(true))
		if request.method == HTTPClient.METHOD_POST:
			var scope := "relay-room-v2:" + str(request.owner_player_id) + ":" + ROOM
			all_posts_persisted = all_posts_persisted and Canonical.same(disk.get(scope, {}).get("pending", {}).get("body"), request.body)
		if on_request.is_valid():
			on_request.call(request)
		if wait_response:
			await release
		if responses.is_empty():
			return {"ok": false, "status": 0, "code": "connection_interrupted"}
		var response: Variant = responses.pop_front()
		var result: Dictionary = response.call(request) if response is Callable else response.duplicate(true)
		# Actual HTTP and persisted JSON have String keys, not GDScript dot-
		# insertion StringName keys or other engine-only values.
		return JSON.parse_string(JSON.stringify(result))

var checks := 0
var failures := 0
var fixtures: Dictionary = {}
var level := Registry.definition(Registry.RELAY)
var engine: Script = Registry.simulation_script(Registry.RELAY)
## Each fixture turn's number in its stage, by recording hash.
var turn_numbers: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_load_fixtures()
	await _native_validation()
	await _durable_submission()
	await _lost_ack_and_exact_retry()
	await _second_turn_and_fork()
	await _errors_and_drafts()
	await _stale_turn_goes_to_the_live_room()
	await _turns_held_for_a_foreign_page()
	await _guest_join_during_first_turn()
	await _identity_boundaries()
	await _refresh_scheduling()
	await _terminal_room_refresh()
	await _terminal_room_pending()
	await _late_terminal_room_refresh()
	await _untrusted_storage_and_memories()
	await _live_autosave()
	await _turns_from_before_an_update()
	_remove_tree(TURN_ROOT)
	print("Relay room coordinator: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _load_fixtures() -> void:
	for name: String in TURNS + CHECKPOINTS:
		fixtures[name] = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/relay-isles-v3-" + name + ".json"))
	for index in range(TURNS.size()): turn_numbers[fixtures[TURNS[index]].recording_hash] = index % 3 + 1

func _coordinator(boundary: Boundary):
	var coordinator = Coordinator.new(boundary.transport, boundary.load_store, boundary.save_store, boundary.owner, boundary.key)
	coordinator.turn_store_root = boundary.turn_root
	return coordinator

func _guest_join_during_first_turn() -> void:
	var waiting := _snapshot(HOST, 0, 0, 0)
	waiting.guest_id = null
	var joined := _snapshot(HOST, 0, 0, 1)
	var boundary := Boundary.new()
	var coordinator = await _open(boundary, waiting)
	_check(coordinator.save_draft(fixtures["relay-a"]), "Host can keep a first rehearsal before the guest joins")
	boundary.responses.append(_ok(joined))
	_check(await coordinator.refresh() and Canonical.same(coordinator.draft(), fixtures["relay-a"]), "Guest arrival preserves a rehearsal with the same gameplay context")
	# Re-open the pre-join cache to reproduce a join racing the actual POST.
	boundary = Boundary.new()
	coordinator = await _open(boundary, waiting)
	boundary.responses.append(_error(409, "stale_revision"))
	boundary.responses.append(_ok(joined))
	boundary.responses.append(func(request: Dictionary): return _ok(_receipt(request, _snapshot(HOST, 0, 1, 2))))
	_check(await coordinator.commit(fixtures["relay-a"]), "An initial host A survives a guest joining before its POST arrives")
	var first: Dictionary = boundary.requests[1].body
	var retried: Dictionary = boundary.requests[3].body
	_check(boundary.requests.size() == 4 and first.base_revision == 0 and retried.base_revision == 1 and first.idempotency_key != retried.idempotency_key, "Only one verified join recovery uses a new revision and new operation key")
	_check(Canonical.same(first.recording, retried.recording) and boundary.all_posts_persisted, "Join recovery keeps every recording byte and persists the replacement before sending")
	_check(coordinator.pending().is_empty() and coordinator.held_drafts().is_empty(), "Recovered A does not become a rejected rehearsal")
	for change: String in ["not_joined", "forked", "already_accepted", "changed_rules", "wrong_code", "second_rejection"]:
		boundary = Boundary.new()
		coordinator = await _open(boundary, waiting)
		boundary.responses.append(_error(409, "wrong_turn" if change == "wrong_code" else "stale_revision"))
		var changed := joined.duplicate(true)
		if change == "not_joined": changed = waiting.duplicate(true)
		elif change == "forked": changed = _snapshot(HOST, 0, 0, 3, 1)
		elif change == "already_accepted": changed = _snapshot(HOST, 0, 1, 2)
		elif change == "changed_rules": changed.simulation_version = int(level.simulation_version) - 1
		if change != "wrong_code": boundary.responses.append(_ok(changed))
		if change == "second_rejection": boundary.responses.append(_error(409, "stale_revision"))
		_check(not await coordinator.commit(fixtures["relay-a"]) and coordinator.pending().held, "Recovery leaves a definitive rejection held for " + change)
		_check(boundary.requests.size() == (2 if change == "wrong_code" else 4 if change == "second_rejection" else 3), "No guessed context or repeated rebase for " + change)
	boundary = Boundary.new()
	coordinator = await _open(boundary, waiting)
	boundary.responses.append(_error(409, "stale_revision"))
	boundary.responses.append(_ok(joined))
	boundary.on_request = func(request: Dictionary):
		if request.method == HTTPClient.METHOD_GET: boundary.fail_save = true
	_check(not await coordinator.commit(fixtures["relay-a"]) and coordinator.pending().body.base_revision == 0 and coordinator.pending().held, "Failed replacement save retains the rejected request and its original key")
	_check(boundary.requests.size() == 3, "A replacement that was not saved cannot be sent")
	boundary.on_request = Callable()
	boundary = Boundary.new()
	coordinator = await _open(boundary, waiting)
	boundary.responses.append(_error(409, "stale_revision"))
	boundary.responses.append(_error(503, "unavailable"))
	_check(not await coordinator.commit(fixtures["relay-a"]), "A failed join lookup retains the original held turn")
	var rejected: Dictionary = coordinator.pending()
	boundary.responses.append(_error(404, "operation_not_found"))
	boundary.responses.append(_ok(joined))
	boundary.responses.append(func(request: Dictionary): return _ok(_receipt(request, _snapshot(HOST, 0, 1, 2))))
	_check(await coordinator.reconcile(), "Explicit reconciliation recovers a previously held initial join race")
	_check(boundary.requests[-3].path.ends_with(str(rejected.body.idempotency_key)) and boundary.requests[-1].body.idempotency_key != rejected.body.idempotency_key, "Held recovery checks the original receipt before replacing its key")
	boundary = Boundary.new()
	coordinator = await _open(boundary, waiting)
	boundary.responses.append(_error(409, "stale_revision"))
	boundary.responses.append(_error(503, "unavailable"))
	await coordinator.commit(fixtures["relay-a"])
	var newer := _snapshot(HOST, 0, 0, 3, 1)
	boundary.responses.append(_ok(newer))
	_check(await coordinator.refresh(), "A newer room can be verified while the rejected request stays held")
	boundary.responses.append(_error(404, "operation_not_found"))
	boundary.responses.append(_ok(joined))
	_check(not await coordinator.reconcile() and Canonical.same(coordinator.snapshot(), newer) and coordinator.pending().held, "An older join projection cannot replace a newer verified fork or rekey its held request")
	boundary = Boundary.new()
	coordinator = await _open(boundary, waiting)
	boundary.responses.append(_error(409, "stale_revision"))
	boundary.responses.append(_ok(joined))
	boundary.on_request = func(request: Dictionary):
		if request.method == HTTPClient.METHOD_GET: boundary.identity.epoch += 1
	_check(not await coordinator.commit(fixtures["relay-a"]) and boundary.requests.size() == 3 and coordinator.snapshot().is_empty(), "Recovery cannot rebase across an identity epoch change")
	_check(boundary.disk["relay-room-v2:" + HOST + ":" + ROOM].pending.body.base_revision == 0, "Identity change preserves the old identity's rejected request on disk")
	boundary.on_request = Callable()

func _open(boundary: Boundary, room: Dictionary = {}):
	var coordinator = _coordinator(boundary)
	_check(coordinator.bind_room(ROOM), "Bind a room using only an injected ready owner")
	boundary.responses.append(_ok(_snapshot(boundary.identity.player_id) if room.is_empty() else room))
	_check(await coordinator.refresh(), "Accept source-verified server snapshot")
	return coordinator

## A room view as the server sends it: stage `index` of relay-isles@3 with the
## stage's first `turns` fixture turns played (index 2 is the finished room). A
## view carries its newest turn in full; the turns before it come from the
## phone's own copies (_hold_turns).
func _snapshot(owner: String = HOST, index: int = 0, turns: int = 0, revision: int = 1, branch: int = 0) -> Dictionary:
	var finished: bool = index == level.stages.size()
	var checkpoint: Dictionary = fixtures[CHECKPOINTS[index]].duplicate(true)
	var played: Array = [] if finished else TURNS.slice(index * 3, index * 3 + turns).map(func(name: String) -> Dictionary: return fixtures[name].duplicate(true))
	var stage: Dictionary = {} if finished else level.stages[index]
	var first_slot := "" if finished else OpenTurnStore.first_slot(stage, checkpoint)
	var turn := 0 if finished else played.size() + 1
	var cap := 0 if finished else OpenTurns.cap(stage)
	var room := {
		"schema_version": 2, "api_version": 2, "room_id": ROOM, "revision": revision,
		"branch": branch, "stage_index": index, "level_id": level.id, "level_version": level.version,
		"definition_hash": Registry.descriptor(Registry.RELAY).definition_hash, "host_id": HOST, "guest_id": GUEST,
		"checkpoint": checkpoint, "a_turn_id": "t%d-%d-a" % [branch, index] if not played.is_empty() else null,
		"completed_pair_ids": ["p0-0", "p0-1"].slice(0, index),
		"invite_expires_at": "2026-09-21T12:00:00Z", "created_at": "2026-09-14T12:00:00Z", "updated_at": "2026-09-14T12:00:00Z",
		"active_role": "complete" if finished else ("b" if not played.is_empty() else "a"),
		"first_player_id": null if finished else (HOST if first_slot == "p0" else GUEST),
		"active_player_id": null if finished else (HOST if OpenTurns.slot(first_slot, turn) == "p0" else GUEST),
		"player_slot": "p0" if owner == HOST else "p1", "stage_id": "" if finished else stage.id,
		"recording_a": OpenTurnStore.strip(played[0]) if not played.is_empty() else null,
		"validation": "structural_client_replay_required", "simulation_version": int(level.simulation_version),
		"open_turns": {"turn": turn, "cap": cap, "must_finish": not finished and turn >= cap, "pass_bytes": 0 if finished else 262144,
			"turn_hashes": played.map(func(record: Dictionary) -> String: return record.recording_hash),
			"newest": played[-1] if not played.is_empty() else null, "closing": null}
	}
	if owner == HOST:
		room.invite_code = "A1".repeat(10)
	return room

## Keeps on `boundary`'s phone, as `owner`'s copies, the first `count` fixture
## turns of stage `index`: what a phone that played or watched them holds.
func _hold_turns(boundary: Boundary, owner: String, index: int, count: int) -> void:
	var store := OpenTurnStore.new(owner, ROOM, boundary.turn_root)
	for name: String in TURNS.slice(index * 3, index * 3 + count):
		_check(store.keep_turn(index, fixtures[name]), "The phone keeps its copy of " + name)

## The server's receipt for `request` (a turn or a fork) with `room` after it.
func _receipt(request: Dictionary, room: Dictionary) -> Dictionary:
	var body: Dictionary = request.body
	var operation: String = request.path.get_file()
	var is_fork := operation == "fork"
	var recording: Dictionary = body.get("recording", {})
	var index: int = int(body.stage_index) if is_fork else (0 if recording.stage_id == "relay" else 1)
	# A fork, or a replaced first turn, starts a new branch.
	var branch := int(body.branch) + (1 if is_fork or body.has("replaces") else 0)
	var closes := body.has("checkpoint")
	var checkpoint: String = body.checkpoint.checkpoint_hash if closes else fixtures[CHECKPOINTS[index]].checkpoint_hash
	var turn := int(turn_numbers.get(recording.get("recording_hash"), 1 if recording.get("role") == "a" else 2))
	return {"receipt": {
		"schema_version": 2, "room_id": ROOM, "idempotency_key": body.idempotency_key,
		"request_hash": Coordinator._request_hash(operation, body), "operation": operation,
		"accepted_revision": int(body.base_revision) + 1, "branch": branch,
		"stage_index": index, "stage_id": level.stages[index].id,
		"turn_id": null if is_fork else OpenTurns.turn_id(branch, index, turn),
		"recording_hash": null if is_fork else recording.recording_hash,
		"pair_id": "p%d-%d" % [branch, index] if closes else null,
		"checkpoint_hash": checkpoint
	}, "room": room.duplicate(true)}

## `recording` with its first run's stick moved and its hash made again by
## hand: changed inputs that still hash to themselves.
func _changed_inputs(recording: Dictionary) -> Dictionary:
	var runs: Array = RecordingCodec.actions(recording)
	runs[0].x = -100 if int(runs[0].x) != -100 else 100
	var value := recording.duplicate(true)
	value.packed = RecordingCodec.pack(runs, RecordingCodec.checks(recording), int(recording.duration_ticks))
	value.recording_hash = _rehash_recording(value)
	return value

func _native_validation() -> void:
	var boundary := Boundary.new()
	var coordinator = await _open(boundary)
	_check(coordinator.my_turn() and coordinator.role() == "a" and coordinator.stage_id() == "relay", "Fresh host owns stable p0/A")
	_check(coordinator.save_draft(fixtures["relay-a"]), "Actual native A rehearsal persists offline")
	var invalid := _changed_inputs(fixtures["relay-a"])
	_check(not coordinator.save_draft(invalid), "Self-rehashed changed actions do not pass replay hashes")
	_check(Canonical.same(coordinator.draft(), fixtures["relay-a"]), "Rejected draft leaves the original intact")
	var wrong := _snapshot(HOST, 1, 0, 3)
	wrong.checkpoint.players.p1.x += 1
	var hash_input: Dictionary = wrong.checkpoint.duplicate(true)
	hash_input.erase("checkpoint_hash")
	hash_input.erase("proof")
	wrong.checkpoint.checkpoint_hash = Canonical.digest(hash_input)
	boundary.responses.append(_ok(wrong))
	_check(not await coordinator.refresh(), "Self-hashed checkpoint with fabricated endpoint fails actual proof replay")
	_check(coordinator.stage_id() == "relay", "Invalid future checkpoint never replaces verified state")
	wrong = _snapshot(HOST, 0, 1, 2)
	wrong.recording_a = OpenTurnStore.strip(invalid)
	wrong.open_turns.newest = invalid
	wrong.open_turns.turn_hashes = [invalid.recording_hash]
	boundary.responses.append(_ok(wrong))
	_check(not await coordinator.refresh(), "Incoming A must pass native replay before B can start")
	wrong = _snapshot()
	wrong.api_version = 3
	boundary.responses.append(_ok(wrong))
	_check(not await coordinator.refresh() and not coordinator.draft().is_empty(), "Unsupported version holds the incoming state without losing rehearsal")
	_check(not coordinator.my_turn() and not await coordinator.commit(fixtures["relay-a"]), "Unsupported incoming version blocks new mutations using an older cached snapshot")
	boundary.responses.append(_ok(_snapshot()))
	_check(await coordinator.refresh() and coordinator.my_turn(), "A fresh supported snapshot explicitly clears the transient remote hold")
	var alone := _snapshot()
	alone.guest_id = null
	boundary = Boundary.new()
	coordinator = await _open(boundary, alone)
	_check(coordinator.my_turn(), "Host may rehearse A before a friend joins")

func _durable_submission() -> void:
	var boundary := Boundary.new()
	var coordinator = await _open(boundary)
	_check(coordinator.last_receipt().is_empty(), "An unsubmitted rehearsal exposes no accepted operation")
	boundary.fail_save = true
	var before := boundary.requests.size()
	_check(not await coordinator.commit(fixtures["relay-a"]), "Failed pending write prevents submission")
	_check(boundary.requests.size() == before, "No POST is sent until exact pending request is durable")
	boundary.fail_save = false
	boundary.responses.append(func(request: Dictionary) -> Dictionary: return _ok(_receipt(request, _snapshot(HOST, 0, 1, 2))))
	_check(await coordinator.commit(fixtures["relay-a"]), "Matching receipt commits actual A")
	var accepted_receipt: Dictionary = coordinator.last_receipt()
	_check(accepted_receipt.operation == "turns" and accepted_receipt.recording_hash == fixtures["relay-a"].recording_hash, "Optional features receive the exact accepted turn receipt")
	accepted_receipt.recording_hash = "changed-copy"
	_check(coordinator.last_receipt().recording_hash == fixtures["relay-a"].recording_hash, "Receipt access never exposes mutable gameplay state")
	_check(boundary.all_posts_persisted and coordinator.pending().is_empty(), "POST body was persisted first; receipt clears pending only afterward")
	_check(coordinator.role() == "b" and not coordinator.my_turn(), "Host waits after accepted A")
	_check(boundary.writes.all(func(scope: String) -> bool: return scope == "relay-room-v2:" + HOST + ":" + ROOM), "Only the explicitly owner/room-scoped store is accessed")
	_check(not JSON.stringify(boundary.disk).contains("device_token"), "Coordinator saves no device credential field")
	coordinator.invalidate_identity()
	_check(coordinator.last_receipt().is_empty(), "Identity invalidation removes access to the former player's receipt")
	boundary = Boundary.new()
	coordinator = await _open(boundary)
	boundary.on_request = func(request: Dictionary) -> void:
		if request.method == HTTPClient.METHOD_POST:
			boundary.fail_save = true
	boundary.responses.append(func(request: Dictionary) -> Dictionary: return _ok(_receipt(request, _snapshot(HOST, 0, 1, 2))))
	_check(not await coordinator.commit(fixtures["relay-a"]), "Lost local receipt write remains incomplete")
	_check(not coordinator.pending().is_empty() and not boundary.disk.values()[0].pending.is_empty(), "Receipt write failure retains both memory and disk pending request")
	var original: Dictionary = boundary.requests.back()
	boundary.on_request = Callable()
	boundary.fail_save = false
	boundary.responses.append(_ok(_receipt(original, _snapshot(HOST, 0, 1, 2))))
	_check(await coordinator.reconcile(), "Exact receipt can finish after local disk recovers")

func _lost_ack_and_exact_retry() -> void:
	var boundary := Boundary.new()
	var coordinator = await _open(boundary)
	_check(not await coordinator.commit(fixtures["relay-a"]), "Lost server response leaves submission unresolved")
	var sent: Dictionary = boundary.requests.back().duplicate(true)
	var expected: Dictionary = coordinator.pending().duplicate(true)
	_check(not coordinator.archive_held_submission(), "An uncertain submission cannot be discarded")
	coordinator = _coordinator(boundary)
	_check(coordinator.bind_room(ROOM) and Canonical.same(coordinator.pending(), expected), "Restart loads the exact request, key and evidence")
	boundary.responses.append(_ok(_snapshot(HOST, 1, 0, 3)))
	_check(await coordinator.refresh() and not coordinator.pending().is_empty(), "Later checkpoint alone does not stand in for the pending receipt")
	boundary.responses.append(_ok(_receipt(sent, _snapshot(HOST, 0, 1, 2))))
	_check(await coordinator.reconcile(), "Old exact receipt remains valid after a newer checkpoint was fetched")
	_check(coordinator.snapshot().revision == 3 and coordinator.stage_id() == "garden", "Delayed receipt does not roll verified room state backward")
	boundary = Boundary.new()
	coordinator = await _open(boundary)
	await coordinator.commit(fixtures["relay-a"])
	sent = boundary.requests.back().duplicate(true)
	coordinator = _coordinator(boundary)
	_check(coordinator.bind_room(ROOM), "Second lost-ack state loads")
	boundary.responses.append(_error(404, "operation_not_found"))
	boundary.responses.append(func(request: Dictionary) -> Dictionary: return _ok(_receipt(request, _snapshot(HOST, 0, 1, 2))))
	_check(await coordinator.reconcile(), "Missing receipt permits one exact retry")
	_check(Canonical.same(boundary.requests.back(), sent), "Retry keeps method, owner, revision, key and complete body identical")
	boundary = Boundary.new()
	coordinator = await _open(boundary)
	boundary.responses.append(func(request: Dictionary) -> Dictionary:
		var value := _receipt(request, _snapshot(HOST, 0, 1, 2))
		value.receipt.recording_hash = "0".repeat(64)
		return _ok(value))
	_check(not await coordinator.commit(fixtures["relay-a"]) and coordinator.last_code == "receipt_mismatch", "Receipt for different content is not acceptance")
	_check(not coordinator.pending().is_empty(), "Mismatched receipt preserves exact pending request")

func _second_turn_and_fork() -> void:
	var boundary := Boundary.new()
	boundary.identity.player_id = GUEST
	var coordinator = await _open(boundary, _snapshot(GUEST, 0, 1, 2))
	_check(coordinator.my_turn() and coordinator.prior_recording().recording_hash == fixtures["relay-a"].recording_hash, "Guest's turn plays over the exact verified first turn")
	boundary.responses.append(func(request: Dictionary) -> Dictionary: return _ok(_receipt(request, _snapshot(GUEST, 0, 2, 3))))
	_check(await coordinator.commit(fixtures["relay-b"]), "Guest passes the stage on with an unfinished turn")
	_check(not boundary.requests.back().body.has("checkpoint") and coordinator.stage_id() == "relay" and not coordinator.my_turn(), "A pass sends no checkpoint and hands the stage back")
	_switch(boundary, coordinator, HOST)
	_hold_turns(boundary, HOST, 0, 1)
	boundary.responses.append(_ok(_snapshot(HOST, 0, 2, 3)))
	_check(await coordinator.refresh() and coordinator.my_turn(), "Fresh host binding replays the guest's pass over its own first turn")
	boundary.responses.append(func(request: Dictionary) -> Dictionary: return _ok(_receipt(request, _snapshot(HOST, 1, 0, 4))))
	_check(await coordinator.commit(fixtures["relay-c"]), "The host's closing turn commits with its checkpoint")
	_check(Canonical.same(boundary.requests.back().body.checkpoint, KnownCheckpoints.flat(fixtures["relay-checkpoint"])), "The closing turn sends the native-derived flat checkpoint, never a guessed endpoint")
	_check(coordinator.stage_id() == "garden" and coordinator.role() == "a" and not coordinator.my_turn(), "The friend who did not close the stage starts the next one")
	_switch(boundary, coordinator, GUEST)
	boundary.responses.append(_ok(_snapshot(GUEST, 1, 0, 4)))
	_check(await coordinator.refresh() and coordinator.my_turn(), "Guest verifies the earlier checkpoint chain before its first garden turn")
	boundary.responses.append(func(request: Dictionary) -> Dictionary: return _ok(_receipt(request, _snapshot(GUEST, 1, 1, 5))))
	_check(await coordinator.commit(fixtures["garden-a"]), "Guest's first garden turn commits")
	_switch(boundary, coordinator, HOST)
	boundary.responses.append(_ok(_snapshot(HOST, 1, 1, 5)))
	_check(await coordinator.refresh() and coordinator.my_turn(), "Host plays over the guest's garden turn")
	boundary.responses.append(func(request: Dictionary) -> Dictionary: return _ok(_receipt(request, _snapshot(HOST, 1, 2, 6))))
	_check(await coordinator.commit(fixtures["garden-b"]), "Host passes the garden on")
	_switch(boundary, coordinator, GUEST)
	boundary.responses.append(_ok(_snapshot(GUEST, 1, 2, 6)))
	_check(await coordinator.refresh() and coordinator.my_turn(), "Guest replays the host's pass over its own garden turn")
	boundary.responses.append(func(request: Dictionary) -> Dictionary: return _ok(_receipt(request, _snapshot(GUEST, 2, 0, 7))))
	_check(await coordinator.commit(fixtures["garden-c"]) and coordinator.chapter_complete(), "The final closing turn completes the chapter")
	_check(not await coordinator.commit(fixtures["garden-c"]), "Completed chapter cannot accidentally send another recording")
	boundary.responses.append(func(request: Dictionary) -> Dictionary: return _ok(_receipt(request, _snapshot(GUEST, 1, 0, 8, 1))))
	_check(await coordinator.fork(1), "Fork receipt restarts reached checkpoint in a new branch")
	_check(coordinator.snapshot().branch == 1 and coordinator.snapshot().completed_pair_ids == ["p0-0"], "Fork preserves prior pair prefix and resets later contribution")
	_check(not await coordinator.fork(1), "Empty current stage has nothing to replace")

## The same phone signed in as `player`: a new identity epoch and its own owner cache.
func _switch(boundary: Boundary, coordinator, player: String) -> void:
	boundary.identity.player_id = player
	boundary.identity.epoch += 1
	coordinator.invalidate_identity()
	_check(coordinator.bind_room(ROOM), "Fresh binding uses a distinct owner cache")

## Check again, or any other read of the room.
func _read_again(coordinator, read: String) -> bool:
	if read == "check again": return await coordinator.reconcile()
	return await coordinator.refresh()

## A turn sent after the room moved on (the friend agreed to a redo, say) is refused and never lands. Check again's missing
## receipt says nothing about the room: the room is read, the turn is kept as a rehearsal and the live room opens.
func _stale_turn_goes_to_the_live_room() -> void:
	var Copy: Script = Coordinator.PlayerCopy
	for read: String in ["check again", "room read"]:
		var boundary := Boundary.new()
		var coordinator = await _open(boundary)
		boundary.responses.append(_error(409, "stale_revision"))
		_check(not await coordinator.commit(fixtures["relay-a"]) and coordinator.pending().held, "The stale turn is refused")
		# The line drops: nothing is settled and the room is not called gone.
		if read == "check again": boundary.responses.append(_error(404, "operation_not_found"))
		boundary.responses.append(_error(0, "connection_interrupted"))
		_check(not await _read_again(coordinator, read) and coordinator.pending().held and coordinator.last_error != Copy.RELAY_ROOM_COORDINATOR_DEB2573FA986, "A dropped line keeps the turn held (%s)" % read)
		if read == "check again": boundary.responses.append(_error(404, "operation_not_found"))
		boundary.responses.append(_ok(_snapshot(HOST, 0, 0, 3, 1)))
		_check(await _read_again(coordinator, read), "The live room is read (%s: %s)" % [read, coordinator.last_error])
		_check(coordinator.pending().is_empty() and coordinator.last_error.is_empty() and not coordinator.room_gone() and int(coordinator.snapshot().branch) == 1, "The room goes on as it is now (%s)" % read)
		_check(coordinator.held_drafts().size() == 1 and Canonical.same(coordinator.held_drafts()[0].recording, fixtures["relay-a"]), "The turn is kept as a rehearsal (%s)" % read)
		_check(coordinator.take_note() == Copy.ROOM_TURN_KEPT and coordinator.take_note().is_empty(), "The player hears so once (%s)" % read)
	# A turn refused while the room still waits for it stays held, with the server's reason.
	var boundary := Boundary.new()
	var coordinator = await _open(boundary)
	boundary.responses.append(_error(422, "client_update_required"))
	_check(not await coordinator.commit(fixtures["relay-a"]) and coordinator.pending().held, "A refused turn is held")
	var reason: String = coordinator.last_error
	boundary.responses.append(_error(404, "operation_not_found"))
	boundary.responses.append(_ok(coordinator.snapshot()))
	_check(not await coordinator.reconcile() and coordinator.pending().held and coordinator.last_error == reason and coordinator.take_note().is_empty(), "Its reason stands when the room has not moved: %s" % coordinator.last_error)
	# The room really is gone.
	boundary.responses.append(_error(404, "operation_not_found"))
	boundary.responses.append(_error(404, "room_not_found"))
	_check(not await coordinator.reconcile() and coordinator.room_gone() and coordinator.pending().is_empty(), "A gone room is still said to be gone")

func _errors_and_drafts() -> void:
	var boundary := Boundary.new()
	var coordinator = await _open(boundary)
	_check(coordinator.save_draft(fixtures["relay-a"]), "Rehearsal exists before a concurrent fork")
	boundary.responses.append(_ok(_snapshot(HOST, 0, 0, 3, 1)))
	_check(await coordinator.refresh(), "A verified different branch can be fetched")
	_check(coordinator.draft().is_empty() and coordinator.held_drafts().size() == 1, "Prior-branch rehearsal is held separately, not replayed against replacement context")
	boundary.responses.append(_error(409, "stale_revision"))
	_check(not await coordinator.commit(fixtures["relay-a"]), "Definitive stale revision is visible")
	_check(coordinator.pending().held and coordinator.last_code == "stale_revision", "Mutation rejection keeps exact request held")
	_check(coordinator.archive_held_submission() and coordinator.held_drafts().size() == 2, "Explicit archive preserves rejected contribution for review")
	boundary.responses.append(_error(503, "v2_mutations_disabled"))
	_check(not await coordinator.commit(fixtures["relay-a"]), "Disabled mutations are not reported as a successful commit")
	_check(not coordinator.pending().held and not coordinator.archive_held_submission(), "Service pause does not falsely resolve uncertain request")
	var waiting: Dictionary = coordinator.pending()
	_check(coordinator.bind_room("N".repeat(22)) and coordinator.pending().is_empty(), "An unresolved request holds no other room and never follows into one")
	_check(coordinator.bind_room(ROOM) and Canonical.same(coordinator.pending(), waiting), "Its own room still has the exact request")
	boundary.responses.append(_error(401, "invalid_identity"))
	_check(not await coordinator.reconcile(), "Authentication loss requests recovery")
	_check(coordinator.snapshot().is_empty() and not coordinator.pending().held, "Revoked auth hides room state without pretending old POST was rejected")
	_check(not coordinator.archive_held_submission(), "Auth error never grants permission to discard uncertain pending")

func _identity_boundaries() -> void:
	for recovery: bool in [false, true]:
		var boundary := Boundary.new()
		var coordinator = await _open(boundary)
		boundary.wait_response = true
		boundary.responses.append(_ok(_snapshot(HOST, 0, 1, 2)))
		var result := {"done": false, "value": true}
		_refresh_into(coordinator, result)
		_check(coordinator.busy() and not result.done, "An injected asynchronous request is in flight")
		var writes := boundary.writes.size()
		boundary.identity.epoch += 1
		if not recovery:
			boundary.identity.player_id = GUEST
		coordinator.invalidate_identity()
		boundary.wait_response = false
		boundary.release.emit()
		await process_frame
		_check(result.done and not result.value and coordinator.snapshot().is_empty(), "Old response cannot revive cache after recovery/account switch")
		_check(boundary.writes.size() == writes, "Late response does not persist under any owner")
		_check(coordinator.bind_room(ROOM), "Current identity may explicitly reload its own scoped data")
		_check(coordinator.snapshot().is_empty() if not recovery else coordinator.snapshot().revision == 1, "Different owner sees no prior cache; same-owner recovery sees only its prior verified state")
	var boundary := Boundary.new()
	var coordinator = await _open(boundary)
	boundary.wait_response = true
	var result := {"done": false, "value": true}
	var sent := boundary.requests.size()
	_commit_into(coordinator, fixtures["relay-a"], result)
	# The turn's replay check runs on a worker first; then the request goes out.
	while boundary.requests.size() == sent and not result.done: await process_frame
	_check(not coordinator.pending().is_empty(), "Mutation is persisted before its response can be interrupted")
	boundary.identity.ready = false
	boundary.release.emit()
	await process_frame
	_check(result.done and not result.value and coordinator.pending().is_empty(), "Identity deletion invalidates outstanding mutation callback")
	_check(not boundary.disk.values()[0].pending.is_empty(), "Old-owner pending remains scoped for deliberate same-owner recovery, never copied to new owner")
	boundary = Boundary.new()
	coordinator = await _open(boundary)
	boundary.on_save = func() -> void: boundary.identity.epoch += 1
	_check(not coordinator.save_draft(fixtures["relay-a"]) and coordinator.snapshot().is_empty(), "Identity change inside injected persistence cannot restore exposed old state")
	boundary.on_save = Callable()

func _refresh_scheduling() -> void:
	var boundary := Boundary.new()
	var coordinator = await _open(boundary)
	_check(coordinator.last_refresh_result() == {"status": 200, "retry_after_ms": 0, "terminal": false}, "Successful refresh exposes scheduling metadata without its payload")
	boundary.responses.append({"ok": false, "status": 429, "code": "rate_limited", "retry_after_ms": 120000, "data": {"private": "not-retained"}})
	_check(not await coordinator.refresh(), "Rate-limited refresh remains unsuccessful")
	var metadata: Dictionary = coordinator.last_refresh_result()
	_check(metadata == {"status": 429, "retry_after_ms": 120000, "terminal": false}, "Server cooldown survives the coordinator boolean API without response data")
	metadata.retry_after_ms = 0
	_check(coordinator.last_refresh_result().retry_after_ms == 120000, "Scheduling accessor cannot mutate the coordinator result")
	for status: int in [401, 403, 404, 410]:
		boundary.responses.append({"ok": false, "status": status, "code": "unavailable"})
		_check(not await coordinator.refresh() and coordinator.last_refresh_result().terminal, "Terminal HTTP status stops polling: %d" % status)
	boundary.responses.append({"ok": false, "status": 503, "code": "unavailable", "retry_after_ms": 999999999})
	_check(not await coordinator.refresh() and coordinator.last_refresh_result() == {"status": 503, "retry_after_ms": 86400000, "terminal": false}, "Transient failure replaces terminal metadata with a bounded cooldown")
	coordinator.invalidate_identity()
	_check(coordinator.last_refresh_result().is_empty(), "Identity invalidation clears transient scheduling metadata")
	_check(coordinator.bind_room(ROOM) and coordinator.last_refresh_result().is_empty(), "Binding a room does not restore prior transport status from disk")
	boundary.responses.append(_ok(_snapshot()))
	_check(await coordinator.refresh() and coordinator.last_refresh_result().retry_after_ms == 0, "New successful refresh contains no stale cooldown")
	boundary.identity.epoch += 1
	_check(not await coordinator.refresh() and coordinator.last_refresh_result().is_empty(), "An ignored old-owner refresh exposes no stale status")


func _terminal_room_refresh() -> void:
	for status: int in [403, 404, 410]:
		var boundary := Boundary.new()
		var coordinator = await _open(boundary)
		var live: RefCounted = coordinator.create_live_simulation()
		live.step({"move_x": 1.0})
		_check(coordinator.save_live_draft(live), "A rehearsal is saved before the room becomes unavailable")
		var saved_room: Dictionary = coordinator.snapshot()
		var saved_draft: Dictionary = coordinator.draft()
		var saved_disk := Canonical.digest(boundary.disk)
		var writes := boundary.writes.size()
		boundary.responses.append(_error(status, "room_unavailable"))
		_check(not await coordinator.refresh() and not coordinator.my_turn(), "Terminal exact-room lookup disables new turns: %d" % status)
		_check(coordinator.create_live_simulation() == null and not await coordinator.commit(fixtures["relay-a"]), "Known unavailable room cannot start or submit a new rehearsal")
		_check(Canonical.same(coordinator.snapshot(), saved_room) and Canonical.same(coordinator.draft(), saved_draft), "Terminal lookup preserves verified room and saved rehearsal")
		boundary.responses.append(_ok(saved_room))
		_check(await coordinator.refresh() and coordinator.my_turn(), "Verified unchanged room releases the remote hold")
		live.step({"move_x": 1.0})
		_check(not coordinator.save_live_draft(live), "The live producer retired by terminal lookup cannot write after recovery")
		boundary.responses.append(_error(status, "room_unavailable"))
		_check(not await coordinator.refresh(), "A later terminal lookup restores the hold")
		for transient: int in [0, 429, 503]:
			_check(coordinator.bind_room(ROOM), "Explicit same-room recovery reloads its existing journal")
			boundary.responses.append(_error(transient, "connection_interrupted"))
			_check(not await coordinator.refresh() and not coordinator.my_turn(), "Same binding retains terminal hold through transient failure: %d" % transient)
		_check(boundary.writes.size() == writes and Canonical.digest(boundary.disk) == saved_disk, "Remote hold and repeated recovery leave every durable byte unchanged")
		boundary.identity.epoch += 1
		_check(coordinator.bind_room(ROOM) and coordinator.my_turn(), "A new identity epoch does not inherit the old binding's transient hold")
		for transient: int in [0, 429, 503]:
			boundary.responses.append(_error(transient, "connection_interrupted"))
			_check(not await coordinator.refresh() and coordinator.my_turn(), "Fresh transient failure preserves cached offline rehearsal: %d" % transient)
		boundary.responses.append(_error(404, "pair_not_found"))
		_check((await coordinator.fetch_pair("p0-0")).is_empty() and coordinator.my_turn(), "Missing historical pair does not hold the active room")

## 0.9.0 held a turn for good on any 4xx, a firewall's own page too; after the update such a turn is sent again.
## A turn the server itself refused stays held.
func _turns_held_for_a_foreign_page() -> void:
	var limited := Boundary.new()
	var waiting = await _open(limited)
	limited.responses.append({"ok": false, "status": 429, "code": "rate_limited", "retry_after_ms": 60000, "data": {}})
	_check(not await waiting.commit(fixtures["relay-a"]) and waiting.last_refresh_result().get("retry_after_ms") == 60000, "A rate limited turn keeps the server's wait for its retry")
	for code: String in ["connection_interrupted", "client_update_required"]:
		var boundary := Boundary.new()
		var coordinator = await _open(boundary)
		boundary.responses.append(_error(403, code))
		_check(not await coordinator.commit(fixtures["relay-a"]) and coordinator.pending().held, "The old phone holds the turn (%s)" % code)
		var foreign := code == "connection_interrupted"
		_check(coordinator.bind_room(ROOM) and coordinator.pending().held != foreign, "Reading the journal %s it (%s)" % ["frees" if foreign else "keeps", code])

func _terminal_room_pending() -> void:
	var boundary := Boundary.new()
	var coordinator = await _open(boundary)
	_check(coordinator.save_draft(fixtures["relay-a"]), "Saved rehearsal exists before uncertain delivery")
	_check(not await coordinator.commit(fixtures["relay-a"]), "Interrupted delivery keeps its exact operation pending")
	var sent: Dictionary = boundary.requests.back().duplicate(true)
	var pending: Dictionary = coordinator.pending()
	var saved_disk := Canonical.digest(boundary.disk)
	for status: int in [403, 404, 410]:
		boundary.responses.append(_error(status, "room_unavailable"))
		_check(not await coordinator.refresh() and coordinator.bind_room(ROOM), "Unavailable room remains explicitly recoverable with a pending operation")
		_check(Canonical.same(coordinator.pending(), pending) and Canonical.digest(boundary.disk) == saved_disk, "Terminal lookup preserves uncertain body, key and rehearsal without marking rejection")
	boundary.responses.append(_error(404, "operation_not_found"))
	boundary.responses.append(func(request: Dictionary) -> Dictionary: return _ok(_receipt(request, _snapshot(HOST, 0, 1, 2))))
	_check(await coordinator.reconcile() and coordinator.pending().is_empty(), "Missing operation receipt still permits exact recovery after terminal room lookup")
	_check(Canonical.same(boundary.requests.back(), sent) and not coordinator.playback_context().is_empty(), "Verified receipt clears the hold and retry preserves the original complete request")

func _late_terminal_room_refresh() -> void:
	var boundary := Boundary.new()
	var coordinator = await _open(boundary)
	boundary.wait_response = true
	boundary.responses.append(_error(404, "room_not_found"))
	var result := {"done": false, "value": true}
	_refresh_into(coordinator, result)
	_check(coordinator.busy() and not result.done, "Terminal lookup can remain in flight while identity changes")
	boundary.identity.epoch += 1
	_check(coordinator.bind_room(ROOM) and coordinator.my_turn(), "New identity epoch restores only its own verified cache")
	boundary.wait_response = false
	boundary.release.emit()
	await process_frame
	_check(result.done and not result.value and coordinator.my_turn() and coordinator.last_refresh_result().is_empty(), "Late terminal error cannot hold the newer binding")

func _untrusted_storage_and_memories() -> void:
	var boundary := Boundary.new()
	var coordinator = await _open(boundary)
	var scope: String = boundary.disk.keys()[0]
	boundary.disk[scope].api_version = 99
	var original: Dictionary = boundary.disk.duplicate(true)
	coordinator = _coordinator(boundary)
	_check(not coordinator.bind_room(ROOM) and coordinator.read_only, "Unknown saved schema remains read-only")
	_check(Canonical.same(boundary.disk, original) and not await coordinator.refresh(), "Unknown data is neither overwritten nor uploaded")
	boundary = Boundary.new()
	boundary.fail_load = true
	coordinator = _coordinator(boundary)
	_check(not coordinator.bind_room(ROOM) and boundary.writes.is_empty(), "Unreadable local save does not become a fresh writable state")
	boundary = Boundary.new()
	_hold_turns(boundary, HOST, 0, 3)
	coordinator = await _open(boundary, _snapshot(HOST, 2, 0, 5))
	# A pair row as the server keeps it: fingerprints and a flat checkpoint, filled from this phone's copies.
	var pair := {"pair_id": "p0-0", "branch": 0, "stage_index": 0, "a": OpenTurnStore.strip(fixtures["relay-a"]), "b": OpenTurnStore.strip(fixtures["relay-c"]), "checkpoint": KnownCheckpoints.flat(fixtures["relay-checkpoint"])}
	boundary.responses.append(_ok(pair))
	var writes := boundary.writes.size()
	_check(not (await coordinator.fetch_pair("p0-0")).is_empty(), "Historical pair is returned only after complete native replay verification")
	_check(boundary.writes.size() == writes, "Memory replay reads do not change live progression")
	pair = pair.duplicate(true)
	pair.branch = "0"
	boundary.responses.append(_ok(pair))
	_check((await coordinator.fetch_pair("p0-0")).is_empty(), "Malformed numeric archive metadata is not silently coerced")
	pair.branch = 0
	# The row names a first turn other than the one the checkpoint was proved from.
	pair.a.recording_hash = fixtures["garden-a"].recording_hash
	boundary.responses.append(_ok(pair))
	_check((await coordinator.fetch_pair("p0-0")).is_empty(), "Memory with a substituted A reference cannot be played")
	_check(coordinator.chapter_complete(), "Rejected memory leaves completed room unchanged")
	# Past the 2 MiB pair cap a memory is refused before replay; at one full
	# server pairs row (1.5 MiB) the cap admits it and native replay decides.
	var padded := {"pair_id": "p0-0", "branch": 0, "stage_index": 0, "a": OpenTurnStore.strip(fixtures["relay-a"]), "b": OpenTurnStore.strip(fixtures["relay-c"]), "checkpoint": KnownCheckpoints.flat(fixtures["relay-checkpoint"])}
	var padding: Array = []
	padded.a["padding"] = padding
	# Each 500-character string adds 503 bytes with its quotes and comma.
	var base := JSON.stringify(padded).to_utf8_buffer().size()
	for index in range((Coordinator.MAX_PAIR_BYTES - base) / 503 + 2): padding.append("x".repeat(500))
	boundary.responses.append(_ok(padded))
	_check(JSON.stringify(padded).to_utf8_buffer().size() > Coordinator.MAX_PAIR_BYTES and (await coordinator.fetch_pair("p0-0")).is_empty() and coordinator.last_error == Coordinator.PlayerCopy.RELAY_ROOM_COORDINATOR_E6C7811105B3, "A memory past the pair cap is refused before replay")
	padding.resize((1572864 - base + 1) / 503)
	boundary.responses.append(_ok(padded))
	await coordinator.fetch_pair("p0-0")
	_check(JSON.stringify(padded).to_utf8_buffer().size() > 1572864 - 503 and coordinator.last_error != Coordinator.PlayerCopy.RELAY_ROOM_COORDINATOR_E6C7811105B3 and boundary.writes.size() == writes, "A memory the size of a full server row passes the cap to native replay")

func _live_autosave() -> void:
	var boundary := Boundary.new()
	var coordinator = await _open(boundary, _snapshot(HOST, 1, 1, 4))
	var live: RefCounted = coordinator.create_live_simulation()
	_check(live != null, "Coordinator creates the exact replay-verified local engine for its own turn")
	var unrelated: RefCounted = engine.new()
	Registry.reset_simulation(unrelated, Registry.RELAY, level, "garden", fixtures["relay-checkpoint"], fixtures["garden-a"], "b")
	unrelated.step()
	_check(not coordinator.save_live_draft(unrelated), "An unrelated but valid engine cannot use the fast path")
	var inputs: Array = engine.expand_recording_inputs(fixtures["garden-b"])
	var timings: Array[float] = []
	for target: int in [10, 20, 30]:
		while live.tick < target:
			live.step(inputs[live.tick])
		var start := Time.get_ticks_usec()
		_check(coordinator.save_live_draft(live), "Growing registered rehearsal persists without replaying all ancestors")
		timings.append(float(Time.get_ticks_usec() - start) / 1000.0)
	_check(coordinator.role() == "b" and coordinator.pending().is_empty() and boundary.requests.size() == 1, "Autosave neither advances progress nor makes a network request")
	var recording: Dictionary = live.export_recording()
	var resumed = _coordinator(boundary)
	_check(resumed.bind_room(ROOM) and Canonical.same(resumed.draft(), recording), "Restart fully replays the live draft before exposing it")
	var start := Time.get_ticks_usec()
	_check(coordinator.save_draft(recording), "External dictionary save retains full replay verification")
	var replay_ms := float(Time.get_ticks_usec() - start) / 1000.0
	print("RELAY ROOM TIMING ms (desktop headless, in-memory atomic adapter, stage2 30-tick draft): " + JSON.stringify({"live_autosave_samples": timings, "fully_verified_save": replay_ms}))
	_check(not coordinator.save_live_draft(live), "External replacement retires the earlier live engine")
	live = coordinator.create_live_simulation()
	live.step()
	_check(coordinator.save_live_draft(live), "Replacement engine is registered explicitly")
	Registry.reset_simulation(live, Registry.RELAY, level, "garden", fixtures["relay-checkpoint"], fixtures["garden-a"], "b")
	live.step()
	_check(not coordinator.save_live_draft(live) and coordinator.last_code == "reset_rehearsal", "Resetting the same engine to identical values still invalidates its registration")
	for mutation: String in ["checkpoint", "prior", "stage", "definition"]:
		live = coordinator.create_live_simulation()
		live.step()
		var before := boundary.disk.duplicate(true)
		match mutation:
			"checkpoint": live.get("_checkpoint").players.p0.x += 1
			"prior": live.get("_prior").outcome.source_ready = false
			"stage": live.stage.receiver_action_ticks += 1
			"definition": live.level.closing_ticks += 1
		_check(not coordinator.save_live_draft(live) and Canonical.same(before, boundary.disk), "Changed live " + mutation + " cannot reuse stale hashes")
	live = coordinator.create_live_simulation()
	live.step()
	boundary.responses.append(_ok(_snapshot(HOST, 1, 1, 6, 1)))
	_check(await coordinator.refresh() and not coordinator.save_live_draft(live), "Another branch invalidates an existing live engine")
	live = coordinator.create_live_simulation()
	live.step()
	boundary.identity.epoch += 1
	_check(not coordinator.save_live_draft(live) and coordinator.snapshot().is_empty(), "Recovery invalidates live engine even before explicit caller cleanup")
	boundary = Boundary.new()
	coordinator = await _open(boundary)
	live = coordinator.create_live_simulation()
	live.step()
	boundary.fail_save = true
	_check(not coordinator.save_live_draft(live) and coordinator.draft().is_empty(), "Live I/O failure cannot advance saved draft or accepted progress")
	boundary.fail_save = false
	live.get("_players")[live.active_slot].x += 80
	_check(coordinator.save_live_draft(live), "Registered internal state can only enter draft storage, never acceptance")
	var before := boundary.requests.size()
	_check(not await coordinator.commit(live.export_recording()) and boundary.requests.size() == before, "Corrupt internal live state cannot bypass native replay at commit")
	_check(coordinator.draft().is_empty() and coordinator.read_only, "Even same-process draft resume replays and holds a corrupt live state")
	var kept: Dictionary = boundary.disk.duplicate(true)
	resumed = _coordinator(boundary)
	_check(resumed.bind_room(ROOM) and resumed.draft().is_empty() and Canonical.same(resumed.snapshot(), coordinator.snapshot()), "Restart leaves out a corrupt live draft and keeps the room")
	_check(not resumed.save_draft(fixtures["relay-a"]) and Canonical.same(boundary.disk, kept), "Nothing is written over it while no copy of it can be kept")

## The friend's app plays the level as it was before it changed in place, so
## its turn is whole but ends elsewhere here: the room says so instead of only
## failing, and a copy kept on this phone never holds the other rooms.
func _turns_from_before_an_update() -> void:
	var good: Dictionary = fixtures["relay-a"]
	var old := good.duplicate(true)
	old.final_state_hash = "0".repeat(64)
	old.recording_hash = _rehash_recording(old)
	var boundary := Boundary.new()
	boundary.identity.player_id = GUEST
	var coordinator = await _open(boundary, _snapshot(GUEST, 0, 0, 1))
	fixtures["relay-a"] = old
	var room := _snapshot(GUEST, 0, 1, 2)
	fixtures["relay-a"] = good
	boundary.responses.append(_ok(room))
	_check(not await coordinator.refresh() and coordinator.before_update() and coordinator.last_error == Coordinator.PlayerCopy.JOIN_BEFORE_UPDATE and not coordinator.read_only, "A friend's turn from before the level changed says to host a new room (%s)" % coordinator.last_error)
	var wrong := room.duplicate(true)
	wrong.open_turns.newest.final_state_hash = "1".repeat(64)
	boundary.responses.append(_ok(wrong))
	_check(not await coordinator.refresh() and not coordinator.before_update() and coordinator.last_error != Coordinator.PlayerCopy.JOIN_BEFORE_UPDATE, "A damaged turn is still refused as before")
	# This phone kept the room while its app still played the old level.
	var scope: String = boundary.disk.keys()[0]
	boundary.disk[scope].snapshot = room
	var kept: Dictionary = boundary.disk.duplicate(true)
	coordinator = _coordinator(boundary)
	_check(coordinator.bind_room(ROOM) and not coordinator.read_only and coordinator.snapshot().is_empty() and Canonical.same(boundary.disk, kept), "A kept room with an old turn binds as if never kept, its bytes untouched")
	# Only the unfinished turn is old: the room stays, the turn goes.
	boundary = Boundary.new()
	coordinator = await _open(boundary)
	_check(coordinator.save_draft(good), "An unfinished turn is saved in the room")
	scope = boundary.disk.keys()[0]
	boundary.disk[scope].draft.recording = old
	coordinator = _coordinator(boundary)
	_check(coordinator.bind_room(ROOM) and not coordinator.read_only and not coordinator.snapshot().is_empty() and coordinator.draft().is_empty(), "A room with an old unfinished turn opens without it (%s)" % coordinator.last_error)
	_check(coordinator.take_note() == Coordinator.PlayerCopy.DRAFT_BEFORE_UPDATE and coordinator.take_note().is_empty(), "The player hears once why it went")
	_old_turns_stay_on_the_phone()

## A room kept in real files: whatever is left out of it for being old, the
## finished turns stay in the room and the file as it was stays beside it.
func _old_turns_stay_on_the_phone() -> void:
	var folder := "user://coordinator-test-rooms-" + Crypto.new().generate_random_bytes(6).hex_encode()
	var boundary := Boundary.new()
	boundary.identity.player_id = GUEST
	var scope := "relay-room-v2:" + GUEST + ":" + ROOM
	var path := folder.path_join(scope.sha256_text() + ".json")
	var old: Dictionary = fixtures["relay-b"].duplicate(true)
	old.final_state_hash = "0".repeat(64)
	old.recording_hash = _rehash_recording(old)
	var room := _snapshot(GUEST, 0, 1, 2)
	var coordinator = _on_disk(boundary, folder)
	_check(coordinator.bind_room(ROOM) and coordinator.accept_room_snapshot(room) and coordinator.save_draft(fixtures["relay-b"]), "A turn is finished and the next one under way")
	var files := RoomFiles.new(folder)
	var saved: Dictionary = files.load_scope(scope).value
	saved.draft.recording = old
	_check(files.save_scope(scope, saved).ok, "The turn under way is from before the level changed")
	var bytes := FileAccess.get_file_as_bytes(path)
	var copy := path + ".retired-" + FileAccess.get_sha256(path) + ".json"
	# The copy cannot be made yet: nothing is lost and nothing is written.
	DirAccess.make_dir_recursive_absolute(copy)
	coordinator = _on_disk(boundary, folder)
	_check(coordinator.bind_room(ROOM) and coordinator.draft().is_empty() and Canonical.same(coordinator.snapshot(), room), "The room opens with its finished turn")
	_check(not coordinator.save_draft(fixtures["relay-b"]) and FileAccess.get_file_as_bytes(path) == bytes, "Without a copy the old turn's file is never written over")
	DirAccess.remove_absolute(copy)
	coordinator = _on_disk(boundary, folder)
	_check(coordinator.bind_room(ROOM) and coordinator.draft().is_empty() and Canonical.same(coordinator.snapshot(), room), "The room opens with its finished turn once the copy is made")
	_check(coordinator.take_note() == Coordinator.PlayerCopy.DRAFT_BEFORE_UPDATE and FileAccess.get_file_as_bytes(copy) == bytes, "The file with the old turn stays beside it, byte for byte")
	coordinator = _on_disk(boundary, folder)
	_check(coordinator.bind_room(ROOM) and coordinator.take_note().is_empty() and Canonical.same(coordinator.snapshot(), room) and coordinator.save_draft(fixtures["relay-b"]), "The next open says nothing, keeps the finished turn and takes a new one")
	# Only a turn kept aside long ago is old: the player had none under way.
	files = RoomFiles.new(folder)
	saved = files.load_scope(scope).value
	var held: Dictionary = saved.draft.duplicate(true)
	held.recording = old
	saved.held_drafts = [held]
	_check(files.save_scope(scope, saved).ok, "A turn kept aside is from before the level changed")
	copy = path + ".retired-" + FileAccess.get_sha256(path) + ".json"
	bytes = FileAccess.get_file_as_bytes(path)
	# An app closed while it copied left half a copy, and half of a new one.
	for half: String in [copy, copy + ".tmp"]:
		var file := FileAccess.open(half, FileAccess.WRITE)
		file.store_buffer(bytes.slice(0, 100))
		file.close()
	coordinator = _on_disk(boundary, folder)
	_check(coordinator.bind_room(ROOM) and coordinator.held_drafts().is_empty() and Canonical.same(coordinator.draft(), fixtures["relay-b"]) and coordinator.take_note().is_empty(), "It goes without a word and the turn under way stays")
	_check(coordinator.save_draft(fixtures["relay-b"]) and FileAccess.get_file_as_bytes(copy) == bytes, "Half a copy never locks the room: a whole one replaces it")
	# The finished turn itself is old: the room is read again, its file kept first.
	files = RoomFiles.new(folder)
	saved = files.load_scope(scope).value
	saved.draft = {}
	saved.snapshot.open_turns.newest.final_state_hash = "0".repeat(64)
	saved.snapshot.open_turns.newest.recording_hash = _rehash_recording(saved.snapshot.open_turns.newest)
	saved.snapshot.open_turns.turn_hashes = [saved.snapshot.open_turns.newest.recording_hash]
	saved.snapshot.recording_a = OpenTurnStore.strip(saved.snapshot.open_turns.newest)
	_check(files.save_scope(scope, saved).ok, "The finished turn is from before the level changed")
	bytes = FileAccess.get_file_as_bytes(path)
	copy = path + ".retired-" + FileAccess.get_sha256(path) + ".json"
	coordinator = _on_disk(boundary, folder)
	_check(coordinator.bind_room(ROOM) and coordinator.snapshot().is_empty() and FileAccess.get_file_as_bytes(path) == bytes, "Such a room binds as if never kept")
	_check(coordinator.accept_room_snapshot(_snapshot(GUEST, 0, 0, 3)) and FileAccess.get_file_as_bytes(copy) == bytes, "Its file is kept before the room starts again over it")
	var torn := FileAccess.open(copy + ".tmp", FileAccess.WRITE)
	torn.store_buffer(bytes.slice(0, 100))
	torn.close()
	var cleanup := AccountCleanup.new()
	cleanup.relay_directory = folder
	cleanup.shared_directory = folder.path_join("shared")
	cleanup.safety_directory = folder.path_join("safety")
	_check(cleanup.erase_owner(GUEST).ok and DirAccess.get_files_at(folder).is_empty(), "Deleting the account takes the kept files too")
	_remove_tree(folder)

func _on_disk(boundary: Boundary, folder: String):
	var files := RoomFiles.new(folder)
	var coordinator = Coordinator.new(boundary.transport, files.load_scope, files.save_scope, boundary.owner, boundary.key)
	coordinator.turn_store_root = boundary.turn_root
	coordinator.keep_old_room = files.keep_scope
	# A Callable does not keep its object: the coordinator does here, as the session does in the app.
	coordinator.set_meta("files", files)
	return coordinator

func _refresh_into(coordinator, result: Dictionary) -> void:
	result.value = await coordinator.refresh()
	result.done = true

func _commit_into(coordinator, recording: Dictionary, result: Dictionary) -> void:
	result.value = await coordinator.commit(recording)
	result.done = true

func _rehash_recording(recording: Dictionary) -> String:
	var value := recording.duplicate(true)
	value.erase("recording_hash")
	return Canonical.digest(value)

func _ok(data: Dictionary) -> Dictionary:
	return {"ok": true, "status": 200, "data": data}

func _error(status: int, code: String) -> Dictionary:
	return {"ok": false, "status": status, "code": code}

func _remove_tree(path: String) -> void:
	for folder: String in DirAccess.get_directories_at(path): _remove_tree(path.path_join(folder))
	for file: String in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
