extends SceneTree
## Opening a solo chapter reuses what this device already proved about the save.
## The remembered checkpoint, the stage-by-stage check of a save not yet
## remembered, and the live turn set up from the proven checkpoint must all be
## byte-identical (var_to_bytes, so int/float and key order count) to the full
## public chain check and the family's own reset. Changed bytes, a damaged
## proof file and a draft are never trusted.
const RecordedRules = preload("res://tests/recorded_rules.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Journey = preload("res://services/relay_journey.gd")
const Proofs = preload("res://services/journey_proofs.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Preview = preload("res://cooperative_preview.gd")
const Archive = preload("res://services/attempt_archive.gd")
const Recordings = preload("res://core/physical/recording_primitives.gd")
const WrongTypes = preload("res://tests/wrong_types.gd")
const WELL := "the-wishing-well@2"

var checks := 0
var failures := 0
var directory := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	directory = "user://journey-proofs-test-" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(directory)
	Proofs.directory = directory.path_join("proofs")
	# [chapter, stage prefixes to open, roles]: both runtime families, and a
	# chain of earlier stages.
	var covered := 0
	# [completed stages, role]; a finished chapter (2, "a") proves its later
	# stage from the checkpoint built just before it.
	for spec: Array in [
		[WELL, [[0, "a"], [0, "b"], [1, "b"], [2, "a"]]],
		# One Tide replay costs about a second; its first stage covers its family.
		["turn-of-the-tide@3", [[0, "b"]]],
		["long-way-home@3", [[1, "b"], [2, "a"]]],
	]:
		if not Registry.keys().has(str(spec[0])): continue
		var started := Time.get_ticks_msec()
		if _chapter(str(spec[0]), spec[1]): covered += 1
		print("%s: %d ms" % [spec[0], Time.get_ticks_msec() - started])
	_check(covered == 3, "Wishing Well, Turn of the Tide and Long Way Home are covered (%d)" % covered)
	var started := Time.get_ticks_msec()
	await _drafts_and_damage()
	_backup_shares_stages()
	_written_turns_are_remembered()
	print("drafts, damage and backups: %d ms" % (Time.get_ticks_msec() - started))
	started = Time.get_ticks_msec()
	_saves_from_before_an_update()
	await _drafts_from_before_an_update()
	print("saves from before a level changed: %d ms" % (Time.get_ticks_msec() - started))
	_wrong_type_cache()
	print("JOURNEY PROOFS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _chapter(chapter: String, openings: Array) -> bool:
	for opening: Array in openings:
			var prefix: int = opening[0]
			var role: String = opening[1]
			var label := "%s stage %d %s" % [chapter, prefix + 1, role]
			var state := _state(chapter, prefix, role)
			if state.is_empty():
				_check(false, label + ": fixtures exist")
				return false
			var journey := Journey.new(_path(chapter, label), null, chapter)
			journey.load_data()
			# The full public chain check, as every open ran it before.
			var full: Dictionary = journey._validate_state(state)
			_check(full.get("valid", false), label + ": the fixtures pass the full chain check")
			if not full.get("valid", false): return false
			# The stage-by-stage check itself, with nothing remembered.
			_forget()
			var linear: Dictionary = Proofs._prove(journey, state)
			_check(not linear.is_empty() and _bytes(linear.get("checkpoint", {})) == _bytes(full.checkpoint), label + ": the stage-by-stage check builds the full check's checkpoint bytes")
			var path := _write(chapter, state)
			_forget()
			var cold := Journey.new(path, null, chapter)
			cold.load_data()
			_check(not cold.read_only and _bytes(cold._checkpoint) == _bytes(full.checkpoint), label + ": a save not yet remembered is checked stage by stage to the same checkpoint bytes")
			var anything: bool = not state.pairs.is_empty() or not state.a.is_empty()
			_check(Proofs.recall(cold, state).is_empty() != anything, label + (": that check is remembered" if anything else ": a journey with no saved turn has nothing to remember"))
			# A new process: only the file holds the proof.
			Proofs._chapters.clear()
			var warm := Journey.new(path, null, chapter)
			warm.load_data()
			_check(not warm.read_only and _bytes(warm._checkpoint) == _bytes(full.checkpoint) and _bytes(warm._state) == _bytes(cold._state), label + ": reopening reuses the remembered proof with the same bytes")
			# The refusals use the full reset and run once, on a later stage.
			if not warm.chapter_complete(): _live_equals_reset(warm, label, chapter == WELL and prefix == 1 and role == "b")
	return true

## The live turn set up from the proven checkpoint equals the family's own
## reset: every script variable right after setup, and the whole next turn.
func _live_equals_reset(journey: RefCounted, label: String, refusals: bool) -> void:
	var job: Dictionary = journey.next_turn_job({}, true)
	_check(job.get("proven", false) == true, label + ": a journey's next turn is marked proven")
	var trusted: RefCounted = job.family.new()
	var public: RefCounted = job.family.new()
	var reset_ok: bool = Registry.reset_simulation(public, str(job.chapter), job.level, str(job.stage), job.checkpoint, job.prior, str(job.role), job.saved)
	_check(Proofs.reset_live(trusted, job) and reset_ok, label + ": both setups succeed")
	var odd_job: Dictionary = job.duplicate()
	odd_job.saved = {"simulation_version": [1]}
	_check(not Registry.reset_simulation(job.family.new(), str(job.chapter), job.level, str(job.stage), job.checkpoint, job.prior, str(job.role), odd_job.saved) and not Proofs.reset_live(job.family.new(), odd_job), label + ": a saved turn whose rules are not a number sets up nothing")
	_check(_bytes(_dump(trusted)) == _bytes(_dump(public)), label + ": the setup from the proven checkpoint equals the full reset, variable for variable")
	var built: Dictionary = Journey.build_live(job)
	_check(built.get("ok", false) and _bytes(_dump(built.simulation)) == _bytes(_dump(public)), label + ": build_live uses it")
	var recording := _fixture(str(job.chapter), str(job.stage), str(job.role))
	for input: Dictionary in job.family.expand_recording_inputs(recording):
		trusted.step(input)
		public.step(input)
	_check(_bytes(trusted.export_recording()) == _bytes(public.export_recording()) and trusted.state_hash() == public.state_hash() and _bytes(_dump(trusted)) == _bytes(_dump(public)), label + ": the whole turn played on each ends identically")
	# Negative control: the comparison sees a setup that differs in one value.
	var wrong: RefCounted = job.family.new()
	Proofs.reset_live(wrong, job)
	wrong.simulation_version = int(wrong.simulation_version) + 100
	_check(_bytes(_dump(wrong)) != _bytes(_dump(public)), label + ": a setup that differs in one value is told apart")
	# Unproven jobs and refused inputs take the family's own reset (slow on
	# the long chapters, so checked on one).
	if not refusals: return
	if str(job.role) == "b":
		# The proven path really skips the partner turn's replay: a damaged
		# partner turn is refused by the full reset only.
		var damaged := job.duplicate(true)
		damaged.prior.final_state_hash = "0".repeat(64)
		var full_reset: RefCounted = job.family.new()
		var proven_reset: RefCounted = job.family.new()
		_check(not Registry.reset_simulation(full_reset, str(job.chapter), damaged.level, str(job.stage), damaged.checkpoint, damaged.prior, "b", damaged.saved) and Proofs.reset_live(proven_reset, damaged), label + ": the proven setup does not replay the partner turn again")
	var plain := job.duplicate(true)
	plain.erase("proven")
	var unproven: RefCounted = job.family.new()
	var fresh: RefCounted = job.family.new()
	Registry.reset_simulation(fresh, str(job.chapter), job.level, str(job.stage), job.checkpoint, job.prior, str(job.role), job.saved)
	_check(Proofs.reset_live(unproven, plain) and _bytes(_dump(unproven)) == _bytes(_dump(fresh)), label + ": an unproven job takes the full reset")
	var mismatched := job.duplicate(true)
	mismatched.stage = "no-such-stage"
	var refused: RefCounted = job.family.new()
	_check(not Proofs.reset_live(refused, mismatched) and not str(refused.error).is_empty(), label + ": a job for another stage is refused by the full reset")

## Drafts are replayed on every load; changed bytes and damaged proofs are
## checked in full, with the same verdict as before.
func _drafts_and_damage() -> void:
	var chapter := WELL
	var level := Registry.definition(chapter)
	var label := "Wishing Well stage 1 b"
	var state := _state(chapter, 0, "b")
	var journey := Journey.new(_path(chapter, "damage"), null, chapter)
	journey.load_data()
	var full: Dictionary = journey._validate_state(state)
	# A draft is never part of what is remembered.
	var with_draft := state.duplicate(true)
	with_draft.draft = _fixture(chapter, str(level.stages[0].id), "b")
	var drafted: Dictionary = journey._validate_state(with_draft)
	_check(drafted.get("valid", false), label + ": a finished turn is a valid draft for the full check")
	_forget()
	var cold := Journey.new(_write(chapter, with_draft), null, chapter)
	cold.load_data()
	_check(not cold.read_only and _bytes(cold._checkpoint) == _bytes(full.checkpoint) and cold.has_draft() and not cold._draft_replay_verified, label + ": a save with a draft opens with the same checkpoint, its draft not replayed yet")
	_check(cold.expected_wait_usec() >= Proofs.DRAFT_CHECK_ESTIMATE_USEC, label + ": the screen expects a wait before Resume")
	var resumed: RefCounted = cold.create_live_simulation(true)
	_check(resumed != null and cold._draft_replay_verified and not cold.read_only, label + ": Resume replays the draft in full and continues it")
	_check(Proofs.recall(cold, state).get("checkpoint", {}).size() > 0 and Proofs._key(cold, state) == Proofs._key(cold, with_draft), label + ": the draft is left out of what is remembered")
	var bad_draft := with_draft.duplicate(true)
	bad_draft.draft.final_state_hash = "0".repeat(64)
	var expected: Dictionary = journey._validate_state(bad_draft)
	var drafted_load := Journey.new(_write(chapter, bad_draft), null, chapter)
	drafted_load.load_data()
	_check(not expected.get("valid", true) and not drafted_load.read_only and drafted_load.has_draft(), label + ": a damaged draft is only replayed on Resume")
	_check(drafted_load.create_live_simulation(true) == null and drafted_load.read_only and drafted_load.last_error.begins_with(PlayerCopy.LIGHTHOUSE_JOURNEY_BA7ED957F6B2), label + ": Resume refuses a damaged draft and holds the journey (%s)" % drafted_load.last_error)
	# A draft for the wrong turn is refused on load, as before.
	var wrong_turn := with_draft.duplicate(true)
	wrong_turn.draft = state.a.duplicate(true)
	var shape: Dictionary = journey._validate_state(wrong_turn)
	var shaped := Journey.new(_write(chapter, wrong_turn), null, chapter)
	shaped.load_data()
	_check(not shape.get("valid", true) and shaped.read_only and shaped.last_error.ends_with(str(shape.error)), label + ": a draft for the wrong turn is refused on load, as the full check refuses it (%s)" % shaped.last_error)
	await _resume_on_screen(chapter, bad_draft)
	# Changed accepted bytes: nothing remembered applies, the full verdict stands.
	var tampered := state.duplicate(true)
	tampered.a.final_state_hash = "0".repeat(64)
	var refused: Dictionary = journey._validate_state(tampered)
	_check(Proofs.recall(journey, tampered).is_empty(), label + ": a changed turn finds nothing remembered")
	var changed := Journey.new(_write(chapter, tampered), null, chapter)
	changed.load_data()
	_check(not refused.get("valid", true) and changed.read_only and changed.last_error.ends_with(str(refused.error)), label + ": a changed turn is refused as the full check refuses it (%s)" % changed.last_error)
	# A remembered checkpoint that no longer matches its digest is ignored.
	var path := _write(chapter, state)
	Proofs._mutex.lock()
	var entries: Array = Proofs._entries(chapter)
	Proofs._mutex.unlock()
	var found := false
	for entry: Array in entries:
		if entry[0] == Proofs._key(journey, state):
			found = true
			entry[2].stage_index = int(entry[2].stage_index) + 1
	_check(found and Proofs.recall(journey, state).is_empty(), label + ": a remembered checkpoint whose bytes changed is ignored")
	var rechecked := Journey.new(path, null, chapter)
	rechecked.load_data()
	_check(not rechecked.read_only and _bytes(rechecked._checkpoint) == _bytes(full.checkpoint), label + ": the save is then checked again and opens")
	# A damaged proof file is ignored as a whole.
	var file := FileAccess.open(Proofs._path(chapter), FileAccess.WRITE)
	file.store_buffer("not a proof file".to_utf8_buffer())
	file.close()
	Proofs._chapters.clear()
	_check(Proofs.recall(journey, state).is_empty(), label + ": a damaged proof file is ignored")
	var reopened := Journey.new(path, null, chapter)
	reopened.load_data()
	_check(not reopened.read_only and _bytes(reopened._checkpoint) == _bytes(full.checkpoint), label + ": the save still opens after a damaged proof file")
	Proofs._chapters.clear()
	_check(not Proofs.recall(journey, state).is_empty(), label + ": the proof file is rewritten by that open")
	# Another build's rules never inherit a proof.
	var other := Proofs._key(journey, state)
	var other_chapter := Journey.new(_path("high-and-low@2", "other"), null, "high-and-low@2")
	_check(not other.is_empty() and Proofs._key(other_chapter, state) != other, label + ": a proof is bound to its chapter and rules")

## The real screen: Resume shows the wait card first, then refuses a damaged
## draft with the error card.
func _resume_on_screen(chapter: String, state: Dictionary, outdated: bool = false) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var screen := Preview.new()
	screen.chapter_key = chapter
	screen.journey = Journey.new(_write(chapter, state), null, chapter)
	screen.settings = {"haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
	viewport.add_child(screen)
	screen.set_physics_process(false)
	await process_frame
	var resume: Button = null
	for node: Node in screen.overlay.find_children("*", "Button", true, false):
		if (node as Button).text == "Resume": resume = node
	_check(screen.mode == "ready" and resume != null and not screen.journey.read_only, "Wishing Well: the ready card offers Resume without replaying the draft")
	if resume != null:
		resume.pressed.emit()
		_check(screen.mode == "turn_wait", "Wishing Well: Resume shows the wait card before checking the draft")
		for frame in range(6): await process_frame
		if outdated: _check(screen.mode == "ready" and not screen.journey.read_only and is_instance_valid(screen._toast_line) and screen._toast_line.text == PlayerCopy.DRAFT_BEFORE_UPDATE, "Wishing Well: an old draft goes back to the ready card with one message (%s)" % screen.mode)
		else: _check(screen.mode == "error" and screen.journey.read_only, "Wishing Well: a damaged draft ends on the error card")
	viewport.queue_free()
	await process_frame

## A turn as an app before the level changed saved it: whole, its own hash
## right, but it ends in another state than it plays to here.
func _outdated(turn: Dictionary) -> Dictionary:
	var old := turn.duplicate(true)
	old.final_state_hash = "0".repeat(64)
	old.recording_hash = Recordings.recording_hash(old)
	return old

func _aside(path: String, label: String) -> Array:
	return Array(DirAccess.get_files_at(path.get_base_dir())).filter(func(name: String) -> bool: return name.begins_with(path.get_file() + label))

## Turns saved in 0.9.0, before Rolling Home and A House for Two changed in
## place: the save goes aside whole and the level opens fresh with one message.
func _saves_from_before_an_update() -> void:
	var played: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/saves/first-stages-played-in-0.9.0.json"))
	for chapter: String in played:
		var state: Dictionary = Journey.new(_path(chapter, "old"), null, chapter)._empty_state()
		state.pairs = [{"a": played[chapter][0], "b": played[chapter][2], "passes": [played[chapter][1]]}]
		_old_save(chapter, chapter + " from 0.9.0", state)
	# The same for any level, and for a stage under way.
	var first := _state(WELL, 0, "b")
	first.a = _outdated(first.a)
	_old_save(WELL, "An old first turn", first)
	_kept_saves()

func _old_save(chapter: String, label: String, state: Dictionary) -> void:
	_forget()
	var path := _write(chapter, state)
	var bytes := FileAccess.get_file_as_bytes(path)
	var archive := path + ".attempt-" + Canonical.digest(state) + ".json"
	_check(Archive.save(path, "relay", state, Journey.MAX_SAVE_BYTES, Journey.MAX_ARCHIVED_ATTEMPTS).is_empty() and FileAccess.file_exists(archive), label + ": an attempt is archived beside it")
	var opened := Journey.new(path, null, chapter)
	var checked: Dictionary = opened._validate_state(state)
	_check(not checked.valid and checked.get("outdated", false), label + ": its turns no longer play as they were saved (%s)" % checked.error)
	opened.load_data()
	_check(not opened.read_only and opened.last_error.is_empty() and opened.pairs().is_empty() and opened.role() == "a" and opened.stage_id() == str(Registry.definition(chapter).stages[0].id), label + ": the level opens fresh (%s)" % opened.last_error)
	_check(opened.take_note() == PlayerCopy.SAVE_BEFORE_UPDATE and opened.take_note().is_empty(), label + ": the player hears why, once")
	var aside := _aside(path, ".retired-")
	_check(aside.size() == 1 and FileAccess.get_file_as_bytes(path.get_base_dir().path_join(aside[0])) == bytes, label + ": the old save is kept whole beside it")
	_check(state.pairs.is_empty() or (opened.archived_attempts().size() == 1 and opened.archived_pairs(Canonical.digest(state)).is_empty() and opened.last_error.is_empty() and opened.archived_attempts().is_empty() and _aside(path, ".retired-attempt-").size() == 1), label + ": the old attempt leaves the replays without an error")
	var again := Journey.new(path, null, chapter)
	again.load_data()
	_check(not again.read_only and again.take_note().is_empty(), label + ": the next open says nothing")

## Everything else that does not open stays held and where it is.
func _kept_saves() -> void:
	var state := _state(WELL, 0, "b")
	var damaged := state.duplicate(true)
	damaged.a.final_state_hash = "0".repeat(64)
	var newer := state.duplicate(true)
	newer.simulation_version = int(newer.simulation_version) + 1
	newer.a.simulation_version = newer.simulation_version
	for case: Array in [["A damaged save", damaged], ["A save on rules this app does not have", newer]]:
		_forget()
		var path := _write(WELL, case[1])
		var bytes := FileAccess.get_file_as_bytes(path)
		var held := Journey.new(path, null, WELL)
		held.load_data()
		_check(held.read_only and held.take_note().is_empty() and _aside(path, ".retired-").is_empty() and FileAccess.get_file_as_bytes(path) == bytes, case[0] + " is held, never put aside")
	# The old save cannot move (its name is taken): held, and still there.
	var old := state.duplicate(true)
	old.a = _outdated(old.a)
	var blocked := _write(WELL, old)
	var target := blocked + ".retired-" + FileAccess.get_sha256(blocked) + ".json"
	DirAccess.make_dir_recursive_absolute(target)
	var stuck := Journey.new(blocked, null, WELL)
	stuck.load_data()
	_check(stuck.read_only and FileAccess.file_exists(blocked) and stuck.take_note().is_empty(), "An old save that cannot be moved is held where it is")
	DirAccess.remove_absolute(target)
	stuck.load_data()
	_check(not stuck.read_only and stuck.take_note() == PlayerCopy.SAVE_BEFORE_UPDATE, "Once it can move, the level opens fresh")
	# Only the copy behind a good save is old: it goes quietly and the save opens.
	var path := _path(WELL, "old-backup")
	var writer := Journey.new(path, null, WELL)
	writer._storage.load_data()
	_check(writer._storage.update_values({"relay": old}) and writer._storage.update_values({"relay": state}) and FileAccess.file_exists(path + ".backup"), "A good save is written over an old one")
	var opened := Journey.new(path, null, WELL)
	opened.load_data()
	_check(not opened.read_only and opened.role() == "b" and opened.take_note().is_empty() and _aside(path, ".backup.retired-").size() == 1, "A good save opens as it is beside an old backup")

## Only the unfinished turn is old: it is dropped, every accepted turn stays.
func _drafts_from_before_an_update() -> void:
	var state := _state(WELL, 0, "b")
	state.draft = _outdated(_fixture(WELL, str(Registry.definition(WELL).stages[0].id), "b"))
	_forget()
	var path := _write(WELL, state)
	var bytes := FileAccess.get_file_as_bytes(path)
	var opened := Journey.new(path, null, WELL)
	opened.load_data()
	_check(not opened.read_only and opened.has_draft() and opened.take_note().is_empty(), "A save with an old unfinished turn opens")
	_check(opened.create_live_simulation(true) != null and not opened.read_only and not opened.has_draft() and opened.role() == "b", "Resume starts the turn fresh over the turns already saved (%s)" % opened.last_error)
	_check(opened.take_note() == PlayerCopy.DRAFT_BEFORE_UPDATE and opened.take_note().is_empty(), "The player hears once why the unfinished turn went")
	var aside := _aside(path, ".retired-draft-")
	_check(aside.size() == 1 and FileAccess.get_file_as_bytes(path.get_base_dir().path_join(aside[0])) == bytes, "The save as it was is kept beside it")
	var again := Journey.new(path, null, WELL)
	again.load_data()
	_check(not again.read_only and again.role() == "b" and not again.has_draft() and again.prior_recording().recording_hash == state.a.recording_hash, "The saved turn is still there at the next open")
	await _resume_on_screen(WELL, state, true)

## A save and its backup share their earlier stages: each stage is replayed
## once, and both generations get the full check's checkpoint bytes.
func _backup_shares_stages() -> void:
	var chapter := WELL
	var label := "Wishing Well save and backup"
	var older := _state(chapter, 1, "a")
	var newer := _state(chapter, 1, "b")
	var checker := Journey.new(_path(chapter, "backup-check"), null, chapter)
	var expected_older: Dictionary = checker._validate_state(older)
	var expected_newer: Dictionary = checker._validate_state(newer)
	var path := _path(chapter, "backup")
	var writer := Journey.new(path, null, chapter)
	writer._storage.load_data()
	_check(writer._storage.update_values({"relay": older.duplicate(true)}) and writer._storage.update_values({"relay": newer.duplicate(true)}) and FileAccess.file_exists(path + ".backup"), label + ": a save with an older backup is written")
	_forget()
	var opened := Journey.new(path, null, chapter)
	opened.load_data()
	_check(not opened.read_only and _bytes(opened._checkpoint) == _bytes(expected_newer.checkpoint), label + ": the save opens with the full check's checkpoint")
	_check(Proofs._stages.size() == 1, label + ": their shared first stage was proved once (%d)" % Proofs._stages.size())
	var remembered_older: Dictionary = Proofs.recall(opened, older)
	_check(_bytes(remembered_older.get("checkpoint", {})) == _bytes(expected_older.checkpoint) and _bytes(Proofs.recall(opened, newer).get("checkpoint", {})) == _bytes(expected_newer.checkpoint), label + ": both generations are remembered with the full check's bytes")

## A turn this device saves is remembered at once, so the next open of that
## save replays nothing.
func _written_turns_are_remembered() -> void:
	var chapter := WELL
	var level := Registry.definition(chapter)
	_forget()
	var journey := Journey.new(_path(chapter, "written"), null, chapter)
	journey.load_data()
	_check(journey.accept_recording(_fixture(chapter, str(level.stages[0].id), "a")), "Wishing Well: the first turn is saved")
	_check(not Proofs.recall(journey, journey._state).is_empty(), "Wishing Well: a saved first turn is remembered")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(journey._path))
	_check(not Proofs.recall(journey, raw.relay).is_empty(), "Wishing Well: the saved file's own bytes find that proof")

func _state(chapter: String, prefix: int, role: String) -> Dictionary:
	var level := Registry.definition(chapter)
	var journey := Journey.new(_path(chapter, "state"), null, chapter)
	var state: Dictionary = journey._empty_state()
	for index in range(prefix):
		var turns := _turns(chapter, str(level.stages[index].id))
		if turns.size() < 2: return {}
		state.pairs.append({"a": turns[0], "b": turns[-1]})
		if turns.size() > 2: state.pairs[-1]["passes"] = turns.slice(1, turns.size() - 1)
	if role == "b":
		state.a = _fixture(chapter, str(level.stages[prefix].id), "a")
		if state.a.is_empty(): return {}
	return state

## A fresh journal holding state, written by the storage transport alone, so
## nothing is remembered on this write and there is no older generation.
func _write(chapter: String, state: Dictionary) -> String:
	var path := _path(chapter, "save-" + Crypto.new().generate_random_bytes(4).hex_encode())
	var journey := Journey.new(path, null, chapter)
	journey._storage.load_data()
	_check(journey._storage.update_values({"relay": state.duplicate(true)}), "A fixture save is written")
	return path

func _forget() -> void:
	Proofs._chapters.clear()
	Proofs._stages.clear()
	Proofs._last_remembered.clear()
	if not DirAccess.dir_exists_absolute(Proofs.directory): return
	for name: String in DirAccess.get_files_at(Proofs.directory):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Proofs.directory.path_join(name)))

func _path(chapter: String, label: String) -> String:
	return directory.path_join((chapter + "-" + label).validate_filename() + ".json")

## One recorded turn of a stage by its letter (a, b, c ...), or {}.
func _fixture(chapter: String, stage: String, letter: String) -> Dictionary:
	for folder: String in ["cooperative", "journey"]:
		var path := "res://tests/fixtures/%s/%s-%s-%s.json" % [folder, chapter.replace("@", "-v"), stage, letter]
		if FileAccess.file_exists(path): return JSON.parse_string(FileAccess.get_file_as_string(path))
	return {}

## A stage's recorded turns in order.
func _turns(chapter: String, stage: String) -> Array:
	var turns: Array = []
	for letter: String in "abcdefgh":
		var turn := _fixture(chapter, stage, letter)
		if turn.is_empty(): break
		turns.append(turn)
	return turns

## Every script variable, with a partner engine expanded in place.
static func _dump(object: Object, depth: int = 0) -> Dictionary:
	var result := {}
	for property: Dictionary in object.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0: continue
		var value: Variant = object.get(property.name)
		if value is Object: value = _dump(value, depth + 1) if is_instance_valid(value) and depth < 2 else null
		result[property.name] = value
	return result

static func _bytes(value: Variant) -> PackedByteArray:
	return var_to_bytes(value)

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)


## A cache file whose version or chapter has the wrong kind is ignored as a
## whole, and the lock around it is released.
func _wrong_type_cache() -> void:
	DirAccess.make_dir_recursive_absolute(Proofs.directory)
	for value: Dictionary in [{"schema_version": "1", "chapter": "wrong-types-a", "entries": []}, {"schema_version": 1, "chapter": ["wrong-types-b"], "entries": []}]:
		var chapter := "wrong-types-a" if value.chapter is String else "wrong-types-b"
		var file := FileAccess.open(Proofs._path(chapter), FileAccess.WRITE)
		file.store_buffer(var_to_bytes(value))
		file.close()
		Proofs._mutex.lock()
		var entries: Array = Proofs._entries(chapter)
		Proofs._mutex.unlock()
		_check(entries.is_empty() and Proofs._mutex.try_lock(), "A wrongly typed proof cache is ignored: " + chapter)
		Proofs._mutex.unlock()
