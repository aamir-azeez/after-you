extends SceneTree

const Journey = preload("res://services/relay_journey.gd")
const Archive = preload("res://services/attempt_archive.gd")
const Collection = preload("res://services/solo_replay_collection.gd")
const Storage = preload("res://services/local_save.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Retained = preload("res://tests/retained_chapter_fixture.gd")

var checks := 0
var failures := 0
var paths: Array[String] = []
var level := Registry.definition(Registry.RELAY)
var engine: Script = Registry.simulation_script(Registry.RELAY)
## relay-isles@3's recorded turns: a stage is its first turn, a pass and the closing turn.
var first_a: Dictionary = {}
var first_pass: Dictionary = {}
var first_close: Dictionary = {}
var second_a: Dictionary = {}
var second_pass: Dictionary = {}
var second_close: Dictionary = {}
## A finished stage as the journal keeps it: its first and closing turns, the pass between.
var first_pair: Dictionary = {}
var second_pair: Dictionary = {}
var checkpoint_one: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(Journey.PATH != Storage.PATH, "The chapter journal uses a distinct file from the original journey")
	if not _prepare_pairs():
		_finish()
		return
	_progression()
	await _attempt_forks()
	_rejected_inputs()
	_untrusted_saves()
	_interrupted_generation()
	_truncated_generation()
	_io_failure()
	_live_drafts()
	_timings()
	_finish()


func _turn(name: String) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/relay-isles-v3-" + name + ".json"))
	_check(value is Dictionary, "Fixture is readable: " + name)
	return value if value is Dictionary else {}


func _prepare_pairs() -> bool:
	first_a = _turn("relay-a")
	first_pass = _turn("relay-b")
	first_close = _turn("relay-c")
	second_a = _turn("garden-a")
	second_pass = _turn("garden-b")
	second_close = _turn("garden-c")
	checkpoint_one = _turn("relay-checkpoint")
	first_pair = {"a": first_a, "b": first_close, "passes": [first_pass]}
	second_pair = {"a": second_a, "b": second_close, "passes": [second_pass]}
	_check(first_a.role == "a" and first_pass.role == "b" and first_pass.completed == false and first_close.role == "b" and first_close.completed == true, "The relay stage is a first turn, a pass and a closing turn")
	_check(second_a.role == "a" and second_pass.completed == false and second_close.completed == true and second_a.player_slot == "p1", "The garden stage starts with the other pip and closes the chapter")
	return not first_a.is_empty() and not first_pass.is_empty() and not first_close.is_empty() and not second_a.is_empty() and not second_pass.is_empty() and not second_close.is_empty() and not checkpoint_one.is_empty()


func _progression() -> void:
	var path := _path("progress")
	var initial_bytes := FileAccess.get_sha256(path)
	var journey := Journey.new(path)
	journey.load_data()
	_check(not journey.read_only and journey.stage_id() == "relay" and journey.role() == "a", "A new journal starts at its verified relay checkpoint as the first turn")
	_check(FileAccess.get_sha256(path) == initial_bytes, "Reading an empty journal does not rewrite its envelope")
	var draft_sim: RefCounted = engine.new()
	_check(Registry.reset_simulation(draft_sim, Registry.RELAY, level, "relay", journey.checkpoint(), {}, "a"), "Prepare an incomplete first turn")
	draft_sim.step()
	var incomplete: Dictionary = draft_sim.export_recording()
	_check(journey.save_draft(incomplete), "An authentic incomplete rehearsal can be saved")
	journey = Journey.new(path)
	journey.load_data()
	_check(Canonical.same(journey.draft(), incomplete) and journey.role() == "a", "Restart retains the exact incomplete rehearsal without committing it")
	_check(journey.accept_recording(first_a), "Accept the first turn only after a successful save")
	_check(journey.role() == "b" and journey.draft().is_empty() and journey.stage_id() == "relay", "An accepted first turn changes role but not stage")
	journey = Journey.new(path)
	journey.load_data()
	_check(Canonical.same(journey.prior_recording(), first_a) and journey.role() == "b", "Restart mid-stage keeps the exact earlier recording")
	var next: RefCounted = engine.new()
	Registry.reset_simulation(next, Registry.RELAY, level, "relay", journey.checkpoint(), journey.prior_recording(), "b")
	next.step()
	var next_draft: Dictionary = next.export_recording()
	_check(journey.save_draft(next_draft), "A later turn's rehearsal validates against the saved first turn")
	_check(not journey.accept_recording(next_draft) and journey.pairs().is_empty() and journey.passes().is_empty() and journey.role() == "b", "A later turn that stops far too early cannot pass the stage on")
	journey = Journey.new(path)
	journey.load_data()
	_check(Canonical.same(journey.draft(), next_draft) and Canonical.same(journey.prior_recording(), first_a), "Restart with a later draft preserves both source and draft")
	_check(journey.save_draft({}) and journey.draft().is_empty() and Canonical.same(journey.prior_recording(), first_a), "Retrying clears only the rehearsal, never the turn before it")
	_check(journey.accept_recording(first_pass), "Accept the pass")
	_check(journey.role() == "b" and journey.stage_id() == "relay" and journey.pairs().is_empty() and journey.passes().size() == 1 and Canonical.same(journey.prior_recording(), first_pass) and Canonical.same(journey.memory_chain(), [first_a]), "A pass keeps the stage open and becomes the turn the next one plays over")
	journey = Journey.new(path)
	journey.load_data()
	_check(not journey.read_only and Canonical.same(journey.passes(), [first_pass]) and Canonical.same(journey.prior_recording(), first_pass), "Restart keeps the pass")
	_check(journey.accept_recording(first_close), "Accept the closing turn and persist the finished stage")
	_check(journey.stage_id() == "garden" and journey.role() == "a" and journey.pairs().size() == 1 and journey.passes().is_empty(), "One finished stage advances to the next stage and its first turn")
	_check(Canonical.same(journey.pairs(), [first_pair]), "The journal keeps the stage's first turn, pass and closing turn")
	_check(Canonical.same(journey.checkpoint(), checkpoint_one), "Checkpoint is derived from exact validated recordings")
	_check(journey.checkpoint().players.p0.x == checkpoint_one.players.p0.x and second_a.player_slot == "p1", "The other pip starts the next stage and keeps its physical position")
	var detached: Dictionary = journey.checkpoint()
	detached.players.p0.x = 99999
	var detached_pairs := journey.pairs()
	detached_pairs[0].a.role = "b"
	_check(Canonical.same(journey.checkpoint(), checkpoint_one) and journey.pairs()[0].a.role == "a", "Returned progress dictionaries cannot mutate journal state")
	_check(journey.accept_recording(second_a) and journey.accept_recording(second_pass) and journey.accept_recording(second_close), "Accept the second stage's turns in order")
	_check(journey.chapter_complete() and journey.stage_id().is_empty() and journey.pairs().size() == 2, "Completion follows the verified chain")
	var before := FileAccess.get_file_as_string(path)
	_check(not journey.accept_recording(second_close) and not journey.save_draft(second_close), "A complete chapter cannot accept duplicate turns or drafts")
	_check(FileAccess.get_file_as_string(path) == before, "Duplicate completion leaves saved bytes unchanged")
	journey = Journey.new(path)
	journey.load_data()
	_check(not journey.read_only and journey.chapter_complete() and journey.pairs().size() == 2, "Complete chapter survives a new journal instance")
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(not stored.relay.has("checkpoint") and not stored.relay.has("complete") and not stored.relay.has("role"), "Save contains evidence, not trusted cached progress flags")


func _attempt_forks() -> void:
	var path := _path("fork")
	var storage := ForkFailingStorage.new(path)
	var journey := Journey.new(path, storage)
	journey.load_data()
	for record: Dictionary in [first_a, first_pass, first_close, second_a, second_pass, second_close]:
		_check(journey.accept_recording(record), "Archive source accepts verified ordered contributions")
	var completed := journey._state.duplicate(true)
	var bytes_before := FileAccess.get_file_as_string(path)
	_check(not journey.fork_from_stage(-1) and not journey.fork_from_stage(2), "Retry rejects unavailable checkpoints")
	_check(FileAccess.get_file_as_string(path) == bytes_before, "Invalid retry leaves the active journey unchanged")
	storage.reject_write = true
	_check(not journey.fork_from_stage(1) and journey.chapter_complete(), "Failed active-save write leaves the completed journey intact")
	_check(FileAccess.get_file_as_string(path) == bytes_before, "Retry write failure preserves saved progress bytes")
	var archive := path + ".attempt-" + Canonical.digest(completed) + ".json"
	paths.append(archive)
	_check(FileAccess.file_exists(archive), "Write failure retains the safe prior-attempt archive")
	var archive_hash := FileAccess.get_sha256(archive)
	storage.reject_write = false
	_check(journey.fork_from_stage(1) and journey.role() == "a" and journey.stage_id() == "garden", "Retry at stage two creates an immediately playable attempt")
	_check(Canonical.same(journey.pairs(), [first_pair]) and journey.prior_recording().is_empty() and journey.passes().is_empty() and journey.draft().is_empty(), "Retry preserves its exact prefix and clears dependent contributions")
	_check(FileAccess.get_sha256(archive) == archive_hash, "Repeated retry never rewrites the earlier archive")
	_check(journey.archived_attempts().size() == 1 and Canonical.same(await _archived(path, completed), completed.pairs), "Earlier attempts are discoverable and semantically validated after a retry")
	_check(Archive.load_attempt(path, "relay", "../other", Journey.MAX_SAVE_BYTES).is_empty(), "Archive reader rejects paths instead of accepting arbitrary file names")
	var forged := completed.duplicate(true)
	forged.pairs[0].b.role = "a"
	var forged_path := path + ".attempt-" + Canonical.digest(forged) + ".json"
	paths.append(forged_path)
	_write(forged_path, JSON.stringify({"archive_version": 1, "relay": forged}))
	_check((await _archived(path, forged)).is_empty(), "A valid archive digest does not bypass recording semantics")
	var active_before := FileAccess.get_file_as_string(path)
	_write(archive, "corrupt archive")
	_check((await _archived(path, completed)).is_empty() and FileAccess.get_file_as_string(path) == active_before, "Corrupt archived evidence cannot change active progress")

## What Replays lists of this archived attempt: its pairs, or nothing.
func _archived(path: String, state: Dictionary) -> Array:
	var saved := Collection.new({Registry.RELAY: path}, "")
	saved.begin_scan()
	var guard := 0
	while saved.scan_pending() and guard < 4000:
		saved.advance_scan()
		guard += 1
		await process_frame
	var id := Canonical.digest(state)
	return saved.items().filter(func(row: Dictionary) -> bool: return row.archived and str(row.attempt_id).ends_with(id)).map(func(row: Dictionary) -> Dictionary: return row.pair)

class ForkFailingStorage extends "res://services/local_save.gd":
	var reject_write := false
	func update_values(values: Dictionary, erase_keys: Array = []) -> bool:
		if reject_write:
			last_error = "Injected active retry write failure."
			return false
		return super.update_values(values, erase_keys)

func _rejected_inputs() -> void:
	var path := _path("inputs")
	var journey := Journey.new(path)
	journey.load_data()
	_check(not journey.accept_recording(first_pass), "A later turn cannot arrive before the first")
	_check(journey.accept_recording(first_a), "Create the saved first turn for source-binding tests")
	var before := FileAccess.get_file_as_string(path)
	var wrong_source: Dictionary = first_pass.duplicate(true)
	wrong_source.source_recording_hash = "0".repeat(64)
	wrong_source.recording_hash = engine.recording_hash(wrong_source)
	_check(not journey.save_draft(wrong_source) and not journey.accept_recording(wrong_source), "Rehashed draft/commit with a different source turn is rejected")
	_check(not journey.accept_recording(second_a), "Another stage cannot overwrite the current accepted first turn")
	var altered: Dictionary = first_pass.duplicate(true)
	altered.final_state_hash = "f".repeat(64)
	altered.recording_hash = engine.recording_hash(altered)
	_check(not journey.accept_recording(altered), "Rehashed false final state still fails replay verification")
	_check(FileAccess.get_file_as_string(path) == before and journey.role() == "b", "Rejected candidates do not mutate save or role")


func _untrusted_saves() -> void:
	var template_path := _path("template")
	var good := Journey.new(template_path)
	good.load_data()
	good.accept_recording(first_a)
	var template: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(template_path))
	for scenario: String in ["future_nested", "future_envelope", "unknown_field", "false_a", "reordered_pair", "invalid_draft", "foreign_data", "string_version", "list_version", "list_role", "number_level"]:
		var path := _path(scenario)
		var data: Dictionary = template.duplicate(true)
		match scenario:
			"future_nested": data.relay.schema_version = 9
			"future_envelope": data.version = 9
			"unknown_field": data.relay.remote_identity = "synthetic-untrusted-field"
			"false_a": data.relay.a.outcome.source_ready = false
			"reordered_pair":
				data.relay.a = {}
				data.relay.pairs = [second_pair]
			"invalid_draft": data.relay.draft = second_close
			"foreign_data": data.room = {"room_id": "synthetic-foreign-state"}
			"string_version": data.version = "1"
			"list_version": data.version = [1]
			"list_role": data.relay.a.role = [1]
			"number_level": data.relay.level_id = 7
		var bytes := JSON.stringify(data)
		_write(path, bytes)
		var journey := Journey.new(path)
		journey.load_data()
		_check(journey.read_only and not journey.last_error.is_empty(), scenario + " is held read-only")
		_check(journey.checkpoint().is_empty() and journey.draft().is_empty() and journey.pairs().is_empty(), scenario + " is not used as playable state")
		_check(not journey.save_draft(first_a) and not journey.accept_recording(first_a), scenario + " cannot be overwritten by a new turn")
		_check(FileAccess.get_file_as_string(path) == bytes, scenario + " original bytes remain unchanged")
	# A journal with no copy that parses starts over, its bytes kept aside
	# (test_unreadable_chapter_journal.gd).
	var broken := _path("invalid_json")
	_write(broken, "{broken")
	var restarted := Journey.new(broken)
	restarted.load_data()
	_check(not restarted.read_only and restarted.pairs().is_empty() and not FileAccess.file_exists(broken), "invalid_json starts over and moves its bytes aside")
	# A readable backup must not silently replace unknown future primary data.
	var future_path := _path("future_with_backup")
	var future: Dictionary = template.duplicate(true)
	future.relay.schema_version = 3
	_write(future_path, JSON.stringify(future))
	_write(future_path + ".backup", JSON.stringify(template))
	var held := Journey.new(future_path)
	held.load_data()
	_check(held.read_only and not held.accept_recording(first_pass), "Valid older backup cannot overwrite a future primary")


func _interrupted_generation() -> void:
	var path := _path("interrupted")
	var journey := Journey.new(path)
	journey.load_data()
	journey.accept_recording(first_a)
	var primary: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var pending: Dictionary = primary.duplicate(true)
	pending.generation += 1
	pending.relay.a = {}
	pending.relay.pairs = [first_pair.duplicate(true)]
	_write(path + ".tmp", JSON.stringify(pending))
	journey = Journey.new(path)
	journey.load_data()
	_check(not journey.read_only and journey.stage_id() == "garden" and journey.pairs().size() == 1, "A valid higher interrupted generation recovers through LocalSave")
	_check(Canonical.same(journey.checkpoint(), checkpoint_one), "Recovered progress is still replay-verified")
	_check(journey.accept_recording(second_a), "Recovered generation can atomically save the next contribution")


func _io_failure() -> void:
	var directory := "user://relay-io-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var path := directory + "/progress.json"
	paths.append(path)
	var journey := Journey.new(path)
	journey.load_data()
	var initial := journey.checkpoint()
	var live: RefCounted = journey.create_live_simulation()
	for frame: Dictionary in engine.expand_recording_inputs(first_a): live.step(frame)
	var current: Dictionary = live.export_recording()
	_check(live.can_commit() and current.simulation_version == Registry.descriptor(Registry.RELAY).simulation_version, "Missing-path I/O fixture uses the chapter's actual rules")
	_check(not journey.accept_recording(current), "A missing parent directory causes a real write failure")
	_check(journey.role() == "a" and journey.prior_recording().is_empty() and Canonical.same(journey.checkpoint(), initial), "I/O failure cannot advance the role or checkpoint")
	_check(not journey.last_error.is_empty() and not FileAccess.file_exists(path), "Write failure is actionable and produces no false accepted save")
	_check(DirAccess.make_dir_absolute(directory) == OK, "Repair only the isolated test directory")
	_check(journey.accept_recording(current) and journey.role() == "b", "Retry after I/O recovery accepts the same real recording")
	_cleanup(path)
	DirAccess.remove_absolute(directory)


func _truncated_generation() -> void:
	for damaged_suffix: String in [".tmp", ""]:
		var path := _path("truncated")
		var journey := Journey.new(path)
		journey.load_data()
		journey.accept_recording(first_a)
		if damaged_suffix.is_empty():
			_check(DirAccess.copy_absolute(path, path + ".backup") == OK, "Keep a valid backup for primary interruption")
		var damaged := path + damaged_suffix
		var damaged_bytes := "{\"version\":1,\"relay\":{"
		_write(damaged, damaged_bytes)
		var archive := damaged + ".unreadable-" + FileAccess.get_sha256(damaged) + ".json"
		paths.append(archive)
		journey = Journey.new(path)
		journey.load_data()
		_check(not journey.read_only and journey.role() == "b" and Canonical.same(journey.prior_recording(), first_a), "A truncated generation recovers verified prior progress")
		_check(FileAccess.file_exists(archive) and FileAccess.get_file_as_string(archive) == damaged_bytes, "Damaged bytes are preserved in a separate immutable recovery artifact")
		_check(journey.accept_recording(first_pass), "Recovered interrupted write permits the next valid contribution")
		_check(FileAccess.get_file_as_string(archive) == damaged_bytes, "Later saves do not overwrite the preserved damaged artifact")


## The turn's recorded inputs played on `live`; a pass then ends it as the screen does.
func _play(live: RefCounted, recorded: Dictionary) -> void:
	live.catch_assistance = bool(recorded.get("catch_assistance", true))
	for frame: Dictionary in engine.expand_recording_inputs(recorded): live.step(frame)
	if recorded.get("completed") == false and recorded.get("role") == "b": live.pass_turn()


func _live_drafts() -> void:
	var path := _path("live")
	var journey := Journey.new(path)
	journey.load_data()
	var old := journey.create_live_simulation()
	var live := journey.create_live_simulation()
	_check(old != null and live != null, "Journal creates real context-bound simulation instances")
	old.step()
	live.step()
	_check(not journey.save_live_draft(old) and not journey.save_live_draft(RefCounted.new()) and not journey.save_live_draft(null), "Only the currently registered real engine may use live autosave")
	_check(journey.save_live_draft(live) and journey.role() == "a" and journey.pairs().is_empty(), "Live autosave durably preserves a rehearsal without advancing accepted progress")
	var expected: Dictionary = live.export_recording()
	_check(Canonical.same(journey.draft(), expected), "Accessing a live-saved draft for resume fully verifies it")
	var restarted := Journey.new(path)
	restarted.load_data()
	_check(not restarted.read_only and Canonical.same(restarted.draft(), expected), "Restart replays and verifies the exact live draft")
	_check(not restarted.save_live_draft(live), "A new journal does not inherit another instance's live-producer trust")
	_check(journey.save_draft({}) and not journey.save_live_draft(live), "Explicit retry invalidates the old live producer")
	_check(journey.accept_recording(first_a), "Accept the earlier contribution for live source tests")
	for scenario: String in ["checkpoint", "prior", "definition", "stage", "role", "error"]:
		live = journey.create_live_simulation()
		live.step()
		var before := FileAccess.get_file_as_string(path)
		match scenario:
			"checkpoint": live.get("_checkpoint").players.p0.x += 1
			"prior": live.get("_prior").outcome.source_ready = false
			"definition": live.level.schema_version += 1
			"stage": live.stage.id = "changed"
			"role": live.role = "a"
			"error": live.step({"unsupported": true})
		_check(not journey.save_live_draft(live) and FileAccess.get_file_as_string(path) == before, "Live " + scenario + " mutation cannot reuse unchanged hashes or overwrite saved evidence")
	live = journey.create_live_simulation()
	_play(live, first_pass)
	_check(live.finished and journey.save_live_draft(live) and journey.role() == "b" and journey.pairs().is_empty() and journey.passes().is_empty(), "Even a finished live turn stays a draft until an explicit accepted commit")
	_check(journey.accept_recording(live.export_recording()) and not journey.save_live_draft(live), "Explicit commit replay-verifies the live export and retires its old context")
	_check(journey.passes().size() == 1 and Canonical.same(journey.prior_recording(), first_pass), "The live turn was saved as the pass it was played as")
	# A dishonest internal state cannot advance durable accepted progress: the
	# fast path is draft-only, and Resume must replay every action.
	live = journey.create_live_simulation()
	live.step()
	live.get("_players")[live.active_slot].x += 80
	_check(journey.save_live_draft(live), "Internal live producer exports are structurally saved as drafts only")
	var held_bytes := FileAccess.get_file_as_string(path)
	_check(not journey.accept_recording(live.export_recording()), "A structurally valid but unfaithful live export cannot commit")
	restarted = Journey.new(path)
	restarted.load_data()
	_check(not restarted.read_only and restarted.has_draft() and FileAccess.get_file_as_string(path) == held_bytes, "Reopening keeps an unchecked live draft for Resume without replaying it yet")
	_check(restarted.draft().is_empty() and not restarted.has_draft() and not restarted.read_only, "Resume finds a live draft whose state does not match its recorded actions and leaves it out")
	var copy := path + ".retired-draft-" + held_bytes.sha256_text() + ".json"
	paths.append(copy)
	_check(FileAccess.get_file_as_string(copy) == held_bytes, "The save with that draft stays on the phone, byte for byte")
	restarted = Journey.new(path)
	restarted.load_data()
	_check(not restarted.has_draft() and restarted.passes().size() == 1 and Canonical.same(restarted.prior_recording(), first_pass), "Every finished turn is still there at the next open")
	var directory := _path("live-io").trim_suffix(".json")
	var missing := directory + "/chapter.json"
	paths.append(missing)
	var failing := Journey.new(missing)
	failing.load_data()
	var unfinished := failing.create_live_simulation()
	unfinished.step()
	_check(not failing.save_live_draft(unfinished) and failing.draft().is_empty() and failing.role() == "a" and not failing.last_error.is_empty(), "Failed live-draft I/O changes neither draft nor accepted role")


func _timings() -> void:
	# The longest recorded turns, played for real through the journal. Report
	# latency; do not turn an unknown device budget into a fictional
	# performance pass. Android frame-hitch measurement is separate.
	var path := _path("timing")
	var journey := Journey.new(path)
	journey.load_data()
	var accept_ms: Array[float] = []
	for recording: Dictionary in [first_a, first_pass, first_close, second_a, second_pass]:
		var start := Time.get_ticks_usec()
		_check(journey.accept_recording(recording), "Accept real recorded turn")
		accept_ms.append(float(Time.get_ticks_usec() - start) / 1000.0)
	var draft_ms: Array[float] = []
	for iteration: int in range(5):
		var start := Time.get_ticks_usec()
		_check(journey.save_draft(second_close), "Repeated warm closing-turn draft still verifies and saves")
		draft_ms.append(float(Time.get_ticks_usec() - start) / 1000.0)
	var live := journey.create_live_simulation()
	_check(live != null, "Live timing uses the journal-owned real engine")
	var live_inputs: Array = engine.expand_recording_inputs(second_close)
	var live_ms: Array[float] = []
	var live_digests: Dictionary = {}
	for target: int in [150, 200, 250, 300, 350, 400]:
		while live.tick < target and not live.finished:
			live.step(live_inputs[live.tick])
		var live_start := Time.get_ticks_usec()
		_check(journey.save_live_draft(live), "Growing live draft saves without replaying its verified ancestors")
		live_ms.append(float(Time.get_ticks_usec() - live_start) / 1000.0)
		live_digests[live.export_recording().recording_hash] = true
	_check(live_digests.size() == 6, "Live timing covers six different growing recordings rather than cached identical dictionaries")
	var load_ms: Array[float] = []
	for iteration: int in range(3):
		var start := Time.get_ticks_usec()
		var reloaded := Journey.new(path)
		reloaded.load_data()
		load_ms.append(float(Time.get_ticks_usec() - start) / 1000.0)
		_check(not reloaded.read_only and reloaded.role() == "b" and reloaded.stage_id() == "garden", "Restart verifies full saved chain and draft")
	var start := Time.get_ticks_usec()
	_check(journey.accept_recording(second_close), "Final commit verifies and completes")
	accept_ms.append(float(Time.get_ticks_usec() - start) / 1000.0)
	print("RELAY TIMING ms (desktop headless; longest recorded turns, 548 ticks): " + JSON.stringify({"save_draft": _summary(draft_ms), "save_live_draft": _summary(live_ms), "load_data": _summary(load_ms), "accept_recording": _summary(accept_ms)}))


func _summary(values: Array[float]) -> Dictionary:
	var sorted := values.duplicate()
	sorted.sort()
	return {"samples": values, "p50": sorted[sorted.size() / 2], "max": sorted[-1]}


func _path(label: String) -> String:
	var path := "user://relay-test-" + label + "-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	paths.append(path)
	_check(Retained.seed(path),"Persist an empty journal envelope before the recording tests")
	return path


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "Write isolated save fixture")
	if file != null:
		file.store_string(text)
		file.close()


func _cleanup(path: String) -> void:
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)


func _finish() -> void:
	for path: String in paths:
		_cleanup(path)
	print("AFTER YOU RELAY JOURNEY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)
