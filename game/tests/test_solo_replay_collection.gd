extends SceneTree

const Collection = preload("res://services/solo_replay_collection.gd")
const Journey = preload("res://services/relay_journey.gd")
const ChapterChain = preload("res://tests/chapter_chain.gd")
const Archive = preload("res://services/attempt_archive.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Save = preload("res://services/local_save.gd")
const Recordings = preload("res://core/physical/recording_primitives.gd")
const Canonical = preload("res://core/v2/canonical.gd")

var checks := 0
var failures := 0
var path := "user://solo-replay-collection-%d.json" % Time.get_ticks_usec()
var first_path := path + ".first-steps.json"
var verified := path + ".verified.json"

## Counts replay checks per chapter ({chapter key: checks}).
class CountingRelay extends "res://services/relay_journey.gd":
	static var calls := {}
	func _validate_state(value: Variant, trusted: Dictionary = {}) -> Dictionary:
		calls[_chapter_key] = int(calls.get(_chapter_key, 0)) + 1
		return super(value, trusted)

## Counts native replay checks so a test can prove trusted bytes skip them.
class Counting extends "res://services/solo_replay_collection.gd":
	func _validator(job: Dictionary) -> RefCounted:
		return CountingRelay.new(str(job.path), null, str(job.chapter))

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var journey := Journey.new(path, null, Registry.RELAY)
	journey.load_data()
	var chain := ChapterChain.read(Registry.RELAY)
	var accepted := true
	for turn: Dictionary in chain.pairs[0].turns: accepted = accepted and journey.accept_recording(turn)
	_check(accepted, "A valid accepted pair is written to the solo journal")
	_check(journey.accept_recording(chain.pairs[1].turns[0]) and journey.save_draft(chain.pairs[1].turns[1]), "The journal also contains an unpaired turn and a draft")
	var archive_error := Archive.save(path, "relay", journey._state, Journey.MAX_SAVE_BYTES, Journey.MAX_ARCHIVED_ATTEMPTS)
	_check(archive_error.is_empty(), "An immutable accepted journal archive is available")
	var first_level := Registry.definition(Registry.FIRST_STEPS)
	var first_state := {"schema_version": first_level.schema_version, "simulation_version": Registry.preferred_rules(Registry.FIRST_STEPS), "level_id": first_level.id, "level_version": first_level.version,
		"definition_hash": Canonical.digest(first_level), "pairs": _pairs(ChapterChain.read(Registry.FIRST_STEPS)), "a": {}, "draft": {}}
	var first_envelope := Save.defaults()
	first_envelope.generation = 1
	first_envelope["relay"] = first_state
	_write(first_path, first_envelope)
	var before := FileAccess.get_file_as_bytes(path)
	var archive_id := Canonical.digest(journey._state)
	var archive_path := path + ".attempt-" + archive_id + ".json"
	var archive_before := FileAccess.get_file_as_bytes(archive_path)
	Collection._verified.clear()
	var service := Collection.new({Registry.RELAY: path, Registry.FIRST_STEPS: first_path}, verified)
	_check(service.begin_scan(), "Read-only solo discovery starts")
	var started: Dictionary = service.scan_progress()
	_check(started.active and started.sources_total == 3 and started.sources_done == 0 and started.settled == 0 and service.settled_items().is_empty(), "Progress counts the queued current and archive sources without inventing completed work")
	var deadline := Time.get_ticks_msec() + 15000
	var counted: Array[int] = []
	while service.scan_pending() and Time.get_ticks_msec() < deadline:
		service.advance_scan()
		counted.append(int(service.scan_progress().sources_done))
		if service.scan_pending(): _check(service.settled_items().all(func(row: Dictionary) -> bool: return row.chapter_key != Registry.RELAY or (service._jobs.all(func(job: Dictionary) -> bool: return job.chapter != Registry.RELAY) and service._posted.slice(service._taken).all(func(job: Dictionary) -> bool: return job.chapter != Registry.RELAY))), "Settled rows never include a chapter with a source still being checked")
		await process_frame
	var rows := service.items()
	var growing := true
	for index in range(1, counted.size()): growing = growing and counted[index] >= counted[index - 1]
	_check(growing and service.scan_progress().sources_done == 3 and not service.scan_progress().active, "Completed sources only grow and finish at the queued total")
	_check(service.settled_items().size() == rows.size(), "Every row is settled once the scan has finished")
	_check(not service.scan_pending() and rows.size() == 4, "Current, archived and First Steps accepted pairs are discoverable")
	var relay_rows: Array[Dictionary] = rows.filter(func(row: Dictionary) -> bool: return row.get("chapter_key") == Registry.RELAY)
	_check(relay_rows.size() == 2 and relay_rows.all(func(row: Dictionary) -> bool: return row.get("stage_id") == "relay" and row.get("pair", {}).get("a", {}).get("role") == "a" and row.get("pair", {}).get("b", {}).get("role") == "b"), "Draft and unpaired turns stay out of solo replay rows")
	_check(rows.any(func(row: Dictionary) -> bool: return row.get("archived", false)) and rows.any(func(row: Dictionary) -> bool: return not row.get("archived", true)), "Current and immutable archive rows retain separate identities")
	_check(rows.filter(func(row: Dictionary) -> bool: return row.get("chapter_key") == Registry.FIRST_STEPS).map(func(row: Dictionary) -> String: return row.get("stage_id", "")) == ["a-little-lift", "a-place-to-grow"], "First Steps accepted pairs map to their authored stage keys")
	_check(FileAccess.get_file_as_bytes(path) == before and FileAccess.get_file_as_bytes(archive_path) == archive_before, "Scanning does not repair or rewrite gameplay journal files")
	_check(service.last_error.is_empty(), "Valid current and archive snapshots pass native replay validation")
	await _memo_and_cancel(rows, before, archive_path, archive_before)
	await _persisted_trust(archive_path)
	await _from_before_an_update(first_envelope)
	var paths: Dictionary = Collection.new()._paths
	_check(paths.size() == Registry.keys().size(), "The default collection covers every registered chapter")
	_cleanup()
	print("Solo replay collection: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _memo_and_cancel(rows: Array[Dictionary], before: PackedByteArray, archive_path: String, archive_before: PackedByteArray) -> void:
	# Unchanged bytes reuse the earlier native check, so a new screen instance
	# (after a chapter scene) lists them without starting a verifier.
	var again := Collection.new({Registry.RELAY: path, Registry.FIRST_STEPS: first_path}, verified)
	again.begin_scan()
	var steps := 0
	var workers := 0
	while again.scan_pending() and steps < 50:
		again.advance_scan()
		if again._worker != null: workers += 1
		steps += 1
		await process_frame
	_check(not again.scan_pending() and workers == 0 and steps <= 3, "A repeated scan of unchanged sources finishes from remembered checks without a worker")
	_check(Canonical.same(again.items(), rows), "Remembered checks produce exactly the same rows")
	# Changed bytes are never served from the memo.
	var journey := Journey.new(path, null, Registry.RELAY)
	journey.load_data()
	_check(journey.fork_from_stage(0), "Restarting the chapter archives and changes the current journal")
	var changed := Collection.new({Registry.RELAY: path, Registry.FIRST_STEPS: first_path}, verified)
	changed.begin_scan()
	var checked_changed := false
	while changed.scan_pending() and steps < 2000:
		changed.advance_scan()
		if changed._worker != null: checked_changed = true
		steps += 1
		await process_frame
	_check(checked_changed and not changed.scan_pending(), "A changed journal is checked again on a worker rather than served from the memo")
	before = FileAccess.get_file_as_bytes(path)
	# Leaving the list never waits for the verifier, and only one verifier runs.
	Collection._verified.clear()
	var cancelled := Collection.new({Registry.RELAY: path, Registry.FIRST_STEPS: first_path}, "")
	cancelled.begin_scan()
	while cancelled._worker == null and cancelled.scan_pending():
		cancelled.advance_scan()
	var running: Thread = cancelled._worker
	var cancel_started := Time.get_ticks_usec()
	cancelled.cancel_scan()
	var cancel_usec := Time.get_ticks_usec() - cancel_started
	_check(running != null and cancelled._retired == running and running.is_alive() and not cancelled.scan_pending(), "Cancelling retires the live verifier without joining it")
	_check(cancel_usec < 50000, "Cancelling returns at once (%d us)" % cancel_usec)
	cancelled.begin_scan()
	var overlap := false
	while cancelled.scan_pending() and steps < 6000:
		cancelled.advance_scan()
		if cancelled._worker != null and cancelled._retired != null: overlap = true
		steps += 1
		await process_frame
	_check(not overlap and cancelled._retired == null and not cancelled.scan_pending() and cancelled.items().size() == changed.items().size(), "A new scan waits for the retired verifier, then completes with every row")
	var empty_paths := {}
	for chapter: String in Registry.keys(): empty_paths[chapter] = "user://solo-replay-collection-missing/" + chapter.validate_filename() + ".json"
	var empty := Collection.new(empty_paths, "")
	_check(empty.begin_scan() and not empty.scan_pending() and empty.items().is_empty(), "With no saved source the scan is finished as soon as it begins")
	_check(FileAccess.get_file_as_bytes(path) == before and FileAccess.get_file_as_bytes(archive_path) == archive_before, "Remembered, repeated and cancelled scans never rewrite journal files")

func _persisted_trust(archive_path: String) -> void:
	var paths := {Registry.RELAY: path, Registry.FIRST_STEPS: first_path}
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(verified))
	_check(saved is Dictionary and saved.get("stamp") == Collection._verifier_stamp() and saved.get("keys", []).size() >= 3, "Successful checks are recorded in their own versioned file")
	var hashes := _journal_hashes(archive_path)
	# A new launch: no in-process memo, only the recorded digests.
	Collection._verified.clear()
	CountingRelay.calls = {}
	var cold := Counting.new(paths, verified)
	await _drain(cold)
	var trusted_rows := cold.items()
	_check(not trusted_rows.is_empty() and CountingRelay.calls.is_empty(), "A cold start lists unchanged sources without replaying them again")
	Collection._verified.clear()
	var full := Counting.new(paths, "")
	await _drain(full)
	_check(CountingRelay.calls.has(Registry.RELAY) and CountingRelay.calls.has(Registry.FIRST_STEPS) and Canonical.same(full.items(), trusted_rows), "Rows from recorded checks equal a full native check")
	# Changed bytes are replayed again; unchanged ones are not.
	var first: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(first_path))
	first.generation = int(first.generation) + 1
	_write(first_path, first)
	hashes = _journal_hashes(archive_path)
	Collection._verified.clear()
	CountingRelay.calls = {}
	await _drain(Counting.new(paths, verified))
	_check(CountingRelay.calls.has(Registry.FIRST_STEPS) and not CountingRelay.calls.has(Registry.RELAY), "Only the changed source is replayed again")
	await _per_chapter_trust(paths, trusted_rows)
	# A different verifier stamp, or a damaged file, grants no trust.
	var stamped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(verified))
	stamped.stamp = "0|another verifier"
	_write(verified, stamped)
	Collection._verified.clear()
	CountingRelay.calls = {}
	var bumped := Counting.new(paths, verified)
	_check(bumped._trusted.is_empty(), "A verifier version change invalidates every recorded check")
	await _drain(bumped)
	_check(not CountingRelay.calls.is_empty() and _same_rows(bumped.items(), trusted_rows), "Sources are replayed again after a version change")
	var damaged := FileAccess.open(verified, FileAccess.WRITE)
	damaged.store_string("{not json")
	damaged.close()
	Collection._verified.clear()
	CountingRelay.calls = {}
	var corrupt := Counting.new(paths, verified)
	_check(corrupt._trusted.is_empty(), "A damaged record file is ignored")
	await _drain(corrupt)
	var rebuilt: Variant = JSON.parse_string(FileAccess.get_file_as_string(verified))
	_check(not CountingRelay.calls.is_empty() and not corrupt.items().is_empty() and rebuilt is Dictionary and rebuilt.get("keys", []).size() >= 3, "A damaged record file is rebuilt from fresh checks")
	# A failed check is never recorded as trusted.
	var bad_path := path + ".bad.json"
	var bad_verified := path + ".bad-verified.json"
	var level := Registry.definition(Registry.RELAY)
	var bad_chain: Dictionary = ChapterChain.read(Registry.RELAY).pairs[0]
	var tampered: Dictionary = bad_chain.b.duplicate(true)
	tampered.final_state_hash = "0".repeat(64)
	var envelope := Save.defaults()
	envelope.generation = 1
	envelope["relay"] = {"schema_version": level.schema_version, "simulation_version": int(bad_chain.a.simulation_version), "level_id": level.id, "level_version": level.version, "definition_hash": Canonical.digest(level), "pairs": [{"a": bad_chain.a, "b": tampered}], "a": {}, "draft": {}}
	_write(bad_path, envelope)
	var failing := Counting.new({Registry.RELAY: bad_path, Registry.FIRST_STEPS: first_path + ".none"}, bad_verified)
	await _drain(failing)
	var recorded: Variant = JSON.parse_string(FileAccess.get_file_as_string(bad_verified)) if FileAccess.file_exists(bad_verified) else {}
	_check(failing.items().is_empty() and not failing.last_error.is_empty() and recorded.get("keys", []).is_empty(), "A failed check is never recorded as trusted")
	_check(_journal_hashes(archive_path) == hashes, "Recorded checks never rewrite a journal or archive")
	for candidate: String in [bad_path, bad_verified, bad_verified + ".tmp", bad_verified + ".backup"]:
		if FileAccess.file_exists(candidate): DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))

func _per_chapter_trust(paths: Dictionary, trusted_rows: Array[Dictionary]) -> void:
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(verified))
	_check(saved.get("schema_version") == 2 and saved.size() == 4 and saved.get("chapters") is Dictionary, "Recorded checks name the chapter whose rules made them")
	_check(saved.get("stamp") == "%d|%d|%s" % [Collection.VERIFIER_VERSION, Collection.MemoryTrace.TRACE_VERSION, Engine.get_version_info().string], "The shared stamp holds only the verifier, the way turns play and the engine, never the chapter list")
	var owners := {}
	for entry: Array in saved.keys: owners[entry[1]] = int(owners.get(entry[1], 0)) + 1
	_check(owners.has(Registry.RELAY) and owners.has(Registry.FIRST_STEPS), "Each chapter's checks are filed under that chapter")
	var digests: Array = []
	for entry: Array in saved.keys: digests.append(entry[0])
	# A build with fewer chapters wrote this file. Adding a registry key leaves
	# every other chapter's recorded checks in place: nothing is replayed.
	var older := saved.duplicate(true)
	older.chapters["retired-chapter@1"] = "[6, 8]"
	_write(verified, older)
	Collection._verified.clear()
	CountingRelay.calls = {}
	var grown := Counting.new(paths, verified)
	_check(grown._trusted.size() == digests.size(), "Loading checks recorded before a chapter was added keeps all of them")
	await _drain(grown)
	_check(CountingRelay.calls.is_empty() and _same_rows(grown.items(), trusted_rows), "Adding a chapter never replays another chapter's recorded checks")
	# Only the chapter whose rules changed is checked again.
	var changed_rules := saved.duplicate(true)
	changed_rules.chapters[Registry.RELAY] = "[2]"
	_write(verified, changed_rules)
	Collection._verified.clear()
	CountingRelay.calls = {}
	var relay_changed := Counting.new(paths, verified)
	var kept_first := true
	for key: String in relay_changed._trusted: kept_first = kept_first and relay_changed._trusted[key] == Registry.FIRST_STEPS
	_check(relay_changed._trusted.size() == int(owners[Registry.FIRST_STEPS]) and kept_first, "Changed rules drop only that chapter's recorded checks")
	await _drain(relay_changed)
	_check(CountingRelay.calls.has(Registry.RELAY) and not CountingRelay.calls.has(Registry.FIRST_STEPS), "Only the chapter with changed rules is replayed again")
	_write(verified, saved)

## A journal whose turns were made before the level changed lists nothing and is no error.
func _from_before_an_update(envelope: Dictionary) -> void:
	var old := envelope.duplicate(true)
	var turn: Dictionary = old.relay.pairs[0].b
	turn.final_state_hash = "0".repeat(64)
	turn.recording_hash = Recordings.recording_hash(turn)
	_write(first_path, old)
	var service := Collection.new({Registry.RELAY: "", Registry.FIRST_STEPS: first_path}, "")
	await _drain(service)
	_check(service.items().filter(func(row: Dictionary) -> bool: return row.chapter_key == Registry.FIRST_STEPS).is_empty() and service.last_error.is_empty(), "Old turns are left out without an error: " + service.last_error)
	_write(first_path, envelope)

func _drain(service: RefCounted) -> void:
	service.begin_scan()
	var deadline := Time.get_ticks_msec() + 20000
	while service.scan_pending() and Time.get_ticks_msec() < deadline:
		service.advance_scan()
		await process_frame

func _journal_hashes(archive_path: String) -> Array:
	return [FileAccess.get_sha256(path), FileAccess.get_sha256(first_path), FileAccess.get_sha256(archive_path)]

func _write(target: String, value: Dictionary) -> void:
	var file := FileAccess.open(target, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()

## A journal's pairs from a recorded chain: first turn, passes, closing turn.
static func _pairs(chain: Dictionary) -> Array:
	var pairs: Array = []
	for recorded: Dictionary in chain.pairs:
		var pair := {"a": recorded.a, "b": recorded.b}
		if recorded.turns.size() > 2: pair["passes"] = recorded.turns.slice(1, recorded.turns.size() - 1)
		pairs.append(pair)
	return pairs

func _cleanup() -> void:
	for candidate: String in [path, path + ".tmp", path + ".backup", first_path, first_path + ".tmp", first_path + ".backup", verified, verified + ".tmp", verified + ".backup"]:
		if FileAccess.file_exists(candidate): DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))
	var directory := DirAccess.open(path.get_base_dir())
	if directory == null: return
	var prefix := path.get_file() + ".attempt-"
	for filename: String in directory.get_files():
		if filename.begins_with(prefix) and filename.ends_with(".json"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path.get_base_dir().path_join(filename)))

## The same recordings listed the same way; the first journal has been written again since.
func _same_rows(rows: Array, before: Array) -> bool:
	var timeless := func(row: Dictionary) -> Dictionary:
		var copy := row.duplicate()
		copy.erase("updated_at")
		return copy
	return Canonical.same(rows.map(timeless), before.map(timeless))

func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition: return
	failures += 1
	push_error(message)
