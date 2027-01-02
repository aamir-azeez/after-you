class_name RelayJourney
extends RefCounted
const StageFloors = preload("res://core/stage_floors.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
## Local v2 progression. The v1 journey and Android identity vault are untouched.

const AtomicFile = preload("res://services/atomic_file.gd")
const Storage = preload("res://services/local_save.gd")
const Typed = preload("res://services/typed_values.gd")
const CheckpointPairs = preload("res://services/checkpoint_pairs.gd")
const Archive = preload("res://services/attempt_archive.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Keepsakes = preload("res://services/home_keepsakes.gd")
const SoloTally = preload("res://services/solo_tally.gd")
const Proofs = preload("res://services/journey_proofs.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const Frozen = preload("res://services/frozen_simulation.gd")
const PATH := "user://relay-journey-v2.json"
## A chapter's journal, its backup and each archived attempt, raw. The Saved
## Games progress slot sets it (cloud_save_bundle.gd MAX_BYTES): a journal this
## big with the most random recordings still fits the slot after zstd (about
## 0.69 of raw, at most 0.75 for base64). test_open_turns.gd checks it.
const MAX_SAVE_BYTES := 3670016
const MAX_ARCHIVED_ATTEMPTS := 32
## The recovery label of an archived attempt that can no longer be played here.
const RETIRED_ATTEMPT := ".retired-attempt-"
const STATE_KEYS := ["schema_version", "simulation_version", "level_id", "level_version", "definition_hash", "pairs", "a", "draft"]
## Open turns: a state may also hold "passes", the current stage's later turns
## after its first (`a`), oldest first, written only while there are any. The
## next turn plays over the latest of them, which nests the rest.
const PASSES := "passes"
const ENVELOPE_KEYS := ["version", "generation", "settings", "attempts", "completed", "replays", "room", "relay"]

var last_error := ""
var read_only := false
## What the player is told once after a save or draft here was put aside (take_note).
var _note := ""
## The saved game of a level that is gone which _note is about (its journal's hash), "" for any other note.
var _gone_run := ""
const GONE_RUNS_TOLD := "user://gone-runs-told.json"
var _storage: RefCounted
var _chapter_key := Registry.RELAY
var _level: Dictionary = {}
var _simulation: Script
var _state: Dictionary = {}
var _checkpoint: Dictionary = {}
var _loaded := false
var _path := PATH
var _live_simulation: WeakRef
var _draft_replay_verified := true
## Successful turn checks against this journey's own proven checkpoint, so the
## review and the Save that follows replay a turn once. Keyed by the exact
## checkpoint, partner turn and recording; a failed check is never kept.
const VERIFIED_TURNS := 4
var _verified_turns: Dictionary = {}
var _family_statics: Dictionary = {}
## How long the last replay-backed check and next-turn setup took here, so a
## screen can tell the player before a wait it can expect.
var _last_check_usec := 0
var _last_setup_usec := 0
## The turn ticks the last check replayed, so a check's wait can be told ahead
## from its turn's length; before any check here, a guess per replayed tick.
var _last_check_ticks := 0
const CHECK_USEC_PER_TICK := 1000
## A periodic draft save being checked and written on its worker. Only a
## journey that owns its storage (not an injected one) writes there; nothing
## else touches that storage until the writer is joined.
var _draft_writer: Thread
var _background_drafts := false


func _init(save_path: String = "", storage: RefCounted = null, chapter: String = Registry.RELAY) -> void:
	_chapter_key = chapter
	_level = Registry.definition(chapter)
	_simulation = Registry.simulation_script(chapter)
	_path = save_path if not save_path.is_empty() else str(Registry.descriptor(chapter).get("local_path", ""))
	_storage = Storage.new(_path) if storage == null else storage
	_background_drafts = storage == null

func _notification(what: int) -> void:
	# Join a periodic draft writer before this journey is freed. Its job holds
	# only its own copies and the storage, never this journey.
	if what == NOTIFICATION_PREDELETE and _draft_writer != null:
		_draft_writer.wait_to_finish()
		_draft_writer = null

func chapter_key() -> String:
	return _chapter_key

func _wrong_path() -> bool:
	var absolute := ProjectSettings.globalize_path(_path).simplify_path()
	for key: String in Registry.keys():
		if key != _chapter_key and absolute == ProjectSettings.globalize_path(Registry.descriptor(key).local_path).simplify_path():
			return true
	return absolute == ProjectSettings.globalize_path(Storage.PATH).simplify_path()


func load_data() -> void:
	finish_live_draft_save()
	_loaded = true
	_live_simulation = null
	_draft_replay_verified = true
	_replace = {}
	_verified_turns.clear()
	last_error = ""
	_note = ""
	_gone_run = ""
	read_only = false
	if _level.is_empty() or _simulation == null or _path.is_empty():
		_hold(PlayerCopy.RELAY_JOURNEY_AAD38006E9E9)
		return
	_state = _empty_state()
	_checkpoint = Registry.initial_checkpoint(_chapter_key)
	if _wrong_path():
		_hold(PlayerCopy.LIGHTHOUSE_JOURNEY_4C9D52BC9431)
		return
	# Check unfamiliar semantic envelopes before the transport chooses the
	# newest generation. A future/current file must not be erased just because
	# an older backup is readable. Valid interrupted generations still use the
	# established LocalSave selection/recovery behavior.
	var any_existing := false
	var unreadable: Array[String] = []
	# Cache only successful full-state checks within this one disk read. The
	# key covers all evidence, not the checkpoint's user-supplied hash.
	var verified_generations: Dictionary = {}
	var retired: Array[String] = []
	for candidate: String in AtomicFile.read_candidates(_path):
		if not FileAccess.file_exists(candidate):
			continue
		any_existing = true
		var file := FileAccess.open(candidate, FileAccess.READ)
		if file == null or file.get_length() > MAX_SAVE_BYTES:
			_hold(PlayerCopy.LIGHTHOUSE_JOURNEY_11E2E859ADF5)
			return
		var json := JSON.new()
		var parsed := json.parse(file.get_as_text())
		file.close()
		if parsed != OK:
			unreadable.append(candidate)
			continue
		if not json.data is Dictionary:
			_hold(PlayerCopy.LIGHTHOUSE_JOURNEY_EE42C27D88E0)
			return
		var raw: Dictionary = json.data
		if not _envelope_valid(raw):
			_hold(PlayerCopy.LIGHTHOUSE_JOURNEY_D2BF9FC4AD99)
			return
		if _retired(raw.relay):
			retired.append(candidate)
			continue
		var state_digest := Canonical.digest(raw.relay)
		var validation: Dictionary = verified_generations.get(state_digest, {})
		if validation.is_empty():
			validation = Proofs.validate(self, raw.relay)
		if validation.get("outdated", false):
			retired.append(candidate)
			continue
		if not validation.valid:
			_hold(PlayerCopy.LIGHTHOUSE_JOURNEY_9E86081E1033 + str(validation.error))
			return
		verified_generations[state_digest] = validation.duplicate(true)
	if not retired.is_empty():
		if not _move_aside_retired(retired):
			_hold(PlayerCopy.LIGHTHOUSE_JOURNEY_44A358EB95E9)
			return
		any_existing = false
		for candidate: String in AtomicFile.read_candidates(_path):
			any_existing = any_existing or FileAccess.file_exists(candidate)
		# An old copy beside a save that still plays goes quietly.
		if _path in retired or not any_existing: _note = PlayerCopy.SAVE_BEFORE_UPDATE
	_storage.load_data()
	if _background_drafts and _storage.loaded_from.is_empty() and _start_fresh(unreadable):
		return
	if _storage.read_only:
		_hold(str(_storage.last_error))
		return
	if not any_existing:
		if _note.is_empty():
			_gone_run = _gone_run_waiting()
			if not _gone_run.is_empty(): _note = PlayerCopy.SAVE_BEFORE_UPDATE
		return
	var selected: Variant = _storage.data.get("relay")
	var checked: Dictionary = verified_generations.get(Canonical.digest(selected), {})
	if checked.is_empty():
		checked = Proofs.validate(self, selected)
	if not checked.valid:
		_hold(PlayerCopy.LIGHTHOUSE_JOURNEY_194A9F56B459 + str(checked.error))
		return
	for candidate: String in unreadable:
		if not _preserve_unreadable(candidate):
			_hold(PlayerCopy.LIGHTHOUSE_JOURNEY_44A358EB95E9)
			return
	_state = _storage.data.relay.duplicate(true)
	_checkpoint = checked.checkpoint.duplicate(true)
	Proofs.loaded(self)
	last_error = str(_storage.last_error)
	if not unreadable.is_empty():
		last_error = PlayerCopy.LIGHTHOUSE_JOURNEY_02EA99BBE9D2


## The line about a save or draft put aside, once; "" when there is none.
func take_note() -> String:
	var line := _note
	_note = ""
	if not _gone_run.is_empty(): _gone_runs_told().mark(_gone_run)
	_gone_run = ""
	return line


## Start over on a held journal (relay_preview.gd): only a chapter on its own
## path, with a copy saved there, can start over.
func can_start_over() -> bool:
	_ensure_loaded()
	if not read_only or _level.is_empty() or _simulation == null or _path.is_empty() or _wrong_path(): return false
	return AtomicFile.read_candidates(_path).any(func(candidate: String) -> bool: return FileAccess.file_exists(candidate))


## Moves every copy of this held journal aside whole (AtomicFile.set_aside,
## under a recovery name nothing reads) and opens the chapter fresh from its
## first stage. Archived attempts, keepsakes and every other chapter's journal
## stay. False when it cannot start over or a copy could not move.
func start_over() -> bool:
	if not can_start_over(): return false
	finish_live_draft_save()
	if not AtomicFile.set_aside(_path, AtomicFile.STARTED_OVER):
		_hold(PlayerCopy.START_OVER_FAILED)
		return false
	load_data()
	return not read_only


func checkpoint() -> Dictionary:
	_ensure_loaded()
	return {} if read_only else _checkpoint.duplicate(true)


func stage_id() -> String:
	_ensure_loaded()
	return "" if read_only else str(_checkpoint.next_stage_id)


func role() -> String:
	_ensure_loaded()
	return "b" if not read_only and not _state.a.is_empty() else "a"


func prior_recording() -> Dictionary:
	_ensure_loaded()
	return {} if read_only else _memory(_state).duplicate(true)


## Open turns: the current stage's passes, oldest first ([] before open turns).
func passes() -> Array:
	_ensure_loaded()
	return [] if read_only else _state.get(PASSES, []).duplicate(true)


## Open turns: the turn count view a room's coordinator gives (open_turns()),
## for the turn line chip (kit/turn_line.gd): turn, cap, must_finish, stage_index,
## and as player_slot the pip this turn steers, since in Solo every turn is the
## player's. {} on a chapter without open turns.
func open_turns() -> Dictionary:
	if not OpenTurns.pinned(_level): return {}
	var index := _stage_index()
	if index < 0: return {}
	var stage: Dictionary = _level.stages[index]
	var turn := _turn_number()
	return {"turn": turn, "cap": OpenTurns.cap(stage), "must_finish": OpenTurns.must_finish(stage, turn), "player_slot": player_slot(), "stage_index": index}


## The pip the turn to be played steers, on every chapter, whatever the screen shows meanwhile (a turn played back before it).
## "" when there is no turn to play.
func player_slot() -> String:
	var index := _stage_index()
	return "" if index < 0 else OpenTurns.slot(OpenTurnStore.first_slot(_level.stages[index], _checkpoint), _turn_number())


## Where the stage to be played is in the level, -1 when there is none.
func _stage_index() -> int:
	_ensure_loaded()
	if read_only or chapter_complete(): return -1
	for index in range(_level.stages.size()):
		if str(_level.stages[index].get("id", "")) == str(_checkpoint.next_stage_id): return index
	return -1


func _turn_number() -> int:
	return 1 if role() == "a" else _state.get(PASSES, []).size() + 2


## Carry-over turns: the turn the next turn shows before its hand-off, as the
## room's coordinator gives it (playback()): from turn 3 the stage's latest
## turn up to the hand-off, and before a later stage's first turn the stage
## before's closing turn whole. {} when there is nothing to watch.
func playback() -> Dictionary:
	if not OpenTurns.pinned(_level): return {}
	_ensure_loaded()
	if read_only or chapter_complete(): return {}
	var turns: Array = [] if _state.a.is_empty() else [_state.a] + _state.get(PASSES, [])
	var closed: Array = []
	var start := _checkpoint
	if turns.is_empty() and not _state.pairs.is_empty():
		closed = OpenTurns.pair_turns(_state.pairs[-1])
		start = Registry.previous_checkpoint(_chapter_key, _checkpoint)
	var shown := OpenTurnStore.playback(turns, closed)
	if shown.is_empty() or start.is_empty(): return {}
	shown = shown.duplicate(true)
	shown["stage_id"] = str(shown.turns[-1].get("stage_id", ""))
	shown["checkpoint"] = start.duplicate(true)
	return shown


## Open turns: the turns under prior_recording(), oldest first ([] until a
## stage has a pass).
func memory_chain() -> Array:
	_ensure_loaded()
	return [] if read_only else _chain(_state).duplicate(true)


## The turn the next later turn plays over: the latest pass, else the first turn.
static func _memory(state: Dictionary) -> Dictionary:
	var held: Array = state.get(PASSES, [])
	return held[-1] if not held.is_empty() else state.a


## The turns under that memory, oldest first ([] when it is the first turn).
static func _chain(state: Dictionary) -> Array:
	var held: Array = state.get(PASSES, [])
	return [] if held.is_empty() else ([state.a] + held).slice(0, held.size())


func draft() -> Dictionary:
	_ensure_loaded()
	# Live autosave writes an internal engine export without replaying the
	# entire chapter on every frame. Before exposing it for a later rehearsal,
	# perform the same replay verification used for arbitrary incoming data.
	if not read_only and not _draft_replay_verified:
		var checked := _verify_current(_state.draft)
		if checked.get("outdated", false) and _put_draft_aside():
			_note = PlayerCopy.DRAFT_BEFORE_UPDATE
		elif not checked.valid:
			_hold(PlayerCopy.LIGHTHOUSE_JOURNEY_BA7ED957F6B2 + str(checked.error))
		else:
			_draft_replay_verified = true
	return {} if read_only else _state.draft.duplicate(true)


## A draft that no longer plays (two_pair_proof.gd "outdated"): the whole save is
## copied to a recovery name nothing reads, then the draft leaves it and every
## accepted turn stays. False when either step fails; the journey then holds.
func _put_draft_aside() -> bool:
	if replacing() or not finish_live_draft_save(): return false
	if not _storage.keep_copy(".retired-draft-"): return false
	var next := _state.duplicate(true)
	next.draft = {}
	if not _write_verified_state(next, _checkpoint): return false
	_draft_replay_verified = true
	_live_simulation = null
	return true


## Whether a draft is saved, without checking it; draft() checks it.
func has_draft() -> bool:
	_ensure_loaded()
	return not read_only and not _state.draft.is_empty()


func pairs() -> Array:
	_ensure_loaded()
	return [] if read_only else _state.pairs.duplicate(true)


func chapter_complete() -> bool:
	_ensure_loaded()
	return not read_only and str(_checkpoint.next_stage_id).is_empty() and _state.pairs.size() == _level.stages.size()


func save_draft(recording: Dictionary) -> bool:
	finish_live_draft_save()
	_ensure_loaded()
	if read_only:
		return false
	if chapter_complete():
		last_error = PlayerCopy.RELAY_JOURNEY_2AF0FCE9863E
		return false
	if not recording.is_empty():
		var checked := _verify_current(recording)
		if not checked.valid:
			last_error = str(checked.error)
			return false
	var next := _state.duplicate(true)
	next.draft = recording.duplicate(true)
	if replacing():
		_keep_replacing_draft(next)
		_draft_replay_verified = true
		_live_simulation = null
		return true
	# Accepted evidence and checkpoint are unchanged and already verified.
	# Avoid replaying the same candidate twice inside a single explicit save.
	var saved := _write_verified_state(next, _checkpoint)
	if saved:
		_draft_replay_verified = true
		_live_simulation = null
	return saved


func create_live_simulation(resume_draft: bool = false) -> RefCounted:
	## This is the only producer accepted by save_live_draft. The UI owns its
	## controls; imported dictionaries still go through save_draft/replay.
	_ensure_loaded()
	if read_only or chapter_complete():
		last_error = PlayerCopy.LIGHTHOUSE_JOURNEY_A50E1C712793
		return null
	var saved: Dictionary = draft() if resume_draft else {}
	if read_only: return null
	var job := next_turn_job({}, false)
	if not saved.is_empty(): job.saved = saved
	var built := build_live(job)
	_last_setup_usec = int(built.usec)
	if not built.ok:
		last_error = str(built.error)
		return null
	_live_simulation = weakref(built.simulation)
	last_error = ""
	return built.simulation


## Everything a fresh turn's setup reads. With first_turn, the turn that
## follows Save turn of that first turn: B on this same stage, replaying it.
## private gives deep copies a worker can own. create_live_simulation and a
## background prefetch both build from this, so the two cannot drift apart.
func next_turn_job(first_turn: Dictionary = {}, private: bool = true) -> Dictionary:
	_ensure_loaded()
	if read_only or chapter_complete(): return {}
	if not first_turn.is_empty() and role() != "a": return {}
	var prior: Dictionary = _memory(_state) if first_turn.is_empty() else first_turn
	var job := {"chapter": _chapter_key, "family": _simulation, "level": _level, "stage": stage_id(), "checkpoint": _checkpoint, "prior": prior, "chain": _chain(_state) if first_turn.is_empty() else [],
		"role": role() if first_turn.is_empty() else "b", "saved": {"simulation_version": int(_state.simulation_version)}, "proven": true}
	if private:
		for key: String in ["level", "checkpoint", "prior", "saved", "chain"]: job[key] = job[key].duplicate(true)
	return job


## Sets up a fresh live turn from next_turn_job. Static and free of journey
## state, so it also runs on a worker thread; it only reads the job.
## A live simulation's tick. No allocation.
static func tick_of(simulation: Object) -> int:
	return 0 if simulation == null else int(simulation.get("tick"))

static func build_live(job: Dictionary) -> Dictionary:
	var simulation: RefCounted = job.family.new()
	var started := Time.get_ticks_usec()
	var reset := Proofs.reset_live(simulation, job)
	return {"ok": reset, "simulation": simulation if reset else null, "error": "" if reset else str(simulation.error), "usec": Time.get_ticks_usec() - started}


## Takes a turn that build_live set up off the main thread from
## next_turn_job(first_turn), once Save turn has accepted that first turn. It is
## used only when its job equals what a fresh setup would read now and the
## engine is untouched; otherwise null, and the caller sets the turn up here.
func adopt_live_simulation(job: Dictionary, built: Dictionary) -> RefCounted:
	_ensure_loaded()
	if read_only or chapter_complete() or job.is_empty() or not built.get("ok", false): return null
	var simulation: RefCounted = built.get("simulation")
	var now := next_turn_job({}, false)
	if simulation == null or simulation.get_script() != _simulation or job.get("family") != _simulation or now.is_empty(): return null
	for key: String in ["chapter", "stage", "role"]:
		if str(job.get(key)) != str(now[key]): return null
	for key: String in ["level", "checkpoint", "prior", "saved"]:
		if not job.get(key) is Dictionary or not Typed.same(job[key], now[key]): return null
	if not Typed.same(job.get("chain", []), now.chain): return null
	if tick_of(simulation) != 0 or not str(simulation.get("error")).is_empty() or simulation.get("role") != now.role or not Typed.same(simulation.get("_checkpoint"), _checkpoint) or not Typed.same(simulation.get("_prior"), _memory(_state)):
		return null
	_last_setup_usec = int(built.get("usec", 0))
	_live_simulation = weakref(simulation)
	last_error = ""
	return simulation


func save_live_draft(simulation: RefCounted, periodic: bool = false) -> bool:
	## Draft-only durability from the registered internal engine. No accepted
	## role, pair or checkpoint advances here. Full replay is mandatory when
	## loading/resuming this draft and when explicitly accepting a turn.
	## A periodic save (once a second of play) exports, checks and writes on a
	## worker: all three grow with the turn's recording, and on the main thread
	## they were a hitch every second that grew through the turn. Its result is
	## taken by poll_live_draft_save(); every other save, accept, redo and load
	## first joins it. A periodic save while the last one is still being
	## written is skipped: the next one holds everything this one would.
	if periodic and _draft_writer != null and _draft_writer.is_alive():
		return true
	# A turn played again keeps its draft in memory, saved on pause only.
	if periodic and replacing():
		return true
	# This save holds everything an earlier periodic write would have, so that
	# write failing (a full disk, a lost worker) never stops this one.
	finish_live_draft_save()

	_ensure_loaded()
	if read_only or chapter_complete():
		return false
	if simulation == null or _live_simulation == null or _live_simulation.get_ref() != simulation or simulation.get_script() != _simulation:
		last_error = PlayerCopy.LIGHTHOUSE_JOURNEY_39CF13FECD8C
		return false
	if periodic and _background_drafts:
		var writer := Thread.new()
		if writer.start(Callable(get_script(), "_write_draft").bind(_draft_job(simulation, true))) == OK:
			_draft_writer = writer
			return true
	var built := _draft_state(_draft_job(simulation, false))
	if not built.ok:
		last_error = str(built.error)
		return false
	if replacing():
		_keep_replacing_draft(built.next)
		_draft_replay_verified = false
		return true
	var saved := _write_verified_state(built.next, _checkpoint)
	if saved:
		_draft_replay_verified = false
	return saved


## What a draft save checks and writes. For a worker, a still copy of the
## engine; else the live engine. The journey's level, checkpoint and saved
## turns are only ever replaced, never changed in place, so the job shares
## them; the saved state's old draft (the only part that grows) is left out.
func _draft_job(simulation: RefCounted, worker: bool) -> Dictionary:
	var base: Dictionary = _state.duplicate()
	base.draft = {}
	return {"simulation": Frozen.of(simulation) if worker else simulation, "family": _simulation, "chapter": _chapter_key, "level": _level,
		"checkpoint": _checkpoint, "role": role(), "state": base, "storage": _storage}


## The checks of a live draft and the state that saves it. Reads only the job;
## safe on a worker.
static func _draft_state(job: Dictionary) -> Dictionary:
	var simulation: RefCounted = job.simulation
	var family: Script = job.family
	var level: Dictionary = job.level
	var checkpoint: Dictionary = job.checkpoint
	var state: Dictionary = job.state
	# Compare whole dictionaries so mutating an object while keeping its old
	# hash cannot reuse a trusted context. These references never leave local
	# application code; all values are copied before they reach storage.
	# Open turns: a turn over a pass plays over that pass (_memory), not turn 1.
	var memory := _memory(state)
	if not str(simulation.get("error")).is_empty() or simulation.get("role") != job.role or not StageFloors.plays(simulation, level, family.stage_by_id(level, str(checkpoint.next_stage_id))) or not Typed.same(simulation.get("_checkpoint"), checkpoint) or not Typed.same(simulation.get("_prior"), memory):
		return {"ok": false, "error": PlayerCopy.LIGHTHOUSE_JOURNEY_A3F995624F41}
	var recording: Dictionary = simulation.export_recording()
	if recording.get("simulation_version") != state.simulation_version:
		return {"ok": false, "error": "Unsupported recording version."}
	var reason: String = family.recording_error(level, recording, checkpoint)
	var expected_source := str(memory.get("recording_hash", ""))
	if not reason.is_empty() or recording.get("role") != job.role or recording.get("source_recording_hash") != expected_source:
		return {"ok": false, "error": reason if not reason.is_empty() else PlayerCopy.LIGHTHOUSE_JOURNEY_7D1ED48EEACE}
	var next: Dictionary = state.duplicate(true)
	next.draft = recording.duplicate(true)
	return {"ok": true, "next": next}


## The worker: checks and writes one periodic draft. No journey, node or scene.
static func _write_draft(job: Dictionary) -> Dictionary:
	var built := _draft_state(job)
	if not built.ok: return built
	var storage: RefCounted = job.storage
	if not storage.update_values({"relay": built.next.duplicate(true)}):
		return {"ok": false, "error": str(storage.last_error)}
	return built


## Takes a finished periodic draft save, waiting for it if it is still being
## written. False when it failed; last_error then says why and the journey
## keeps its last saved state.
func finish_live_draft_save() -> bool:
	if _draft_writer == null: return true
	var result: Variant = _draft_writer.wait_to_finish()
	_draft_writer = null
	if not result is Dictionary or not result.get("ok", false):
		last_error = str(result.get("error", "")) if result is Dictionary else PlayerCopy.LIGHTHOUSE_JOURNEY_A3F995624F41
		return false
	_adopt_written(result.next, _checkpoint)
	_draft_replay_verified = false
	return true


## True unless a periodic draft save has finished and failed. Call each frame.
func poll_live_draft_save() -> bool:
	return true if _draft_writer == null or _draft_writer.is_alive() else finish_live_draft_save()


func accept_recording(recording: Dictionary) -> bool:
	finish_live_draft_save()
	_ensure_loaded()
	if read_only:
		return false
	if chapter_complete():
		last_error = PlayerCopy.RELAY_JOURNEY_2AF0FCE9863E
		return false
	var checked := _verify_current(recording)
	if not checked.valid:
		last_error = str(checked.error)
		return false
	# Open turns: a later turn that does not finish the stage is a pass, kept to play over next.
	var passing: bool = role() == "b" and Typed.equal(recording.get("completed"), false) and checked.get("ready", false)
	if not passing and not checked.snapshot.get("can_commit", false):
		last_error = PlayerCopy.LIGHTHOUSE_JOURNEY_E16BEB3ABB12
		return false
	var next := _state.duplicate(true)
	var derived := _checkpoint
	if role() == "a":
		next.a = recording.duplicate(true)
	elif passing:
		next[PASSES] = next.get(PASSES, []) + [recording.duplicate(true)]
	else:
		var held: Array = next.get(PASSES, [])
		next.pairs.append({"a": next.a.duplicate(true), "b": recording.duplicate(true)})
		if not held.is_empty(): next.pairs[-1][PASSES] = held
		next.a = {}
		next.erase(PASSES)
		# The finished pair's checkpoint comes from the check just made, the
		# same replay the full derivation would run again.
		var built := _next_checkpoint(next.pairs[-1].a, next.pairs[-1].b, checked, held)
		if not built.get("valid", false):
			last_error = str(built.get("error", ""))
			return false
		derived = built.checkpoint
	next.draft = {}
	# Earlier pairs and the current checkpoint were proven when they were
	# loaded or accepted; every structural and version rule still runs.
	var verdict := _validate_state(next, {"pairs": next.pairs.size(), "checkpoint": derived, "a_verified": role() == "a", "passes_verified": passing})
	if not verdict.valid:
		last_error = str(verdict.error)
		return false
	# A turn played again replaces the saved one here. A reopened stage keeps
	# the attempt it replaces as an archive first, as a checkpoint retry does.
	if replacing() and _replace.plan.kind == "stage":
		last_error = Archive.save(_path, "relay", _replace.state, MAX_SAVE_BYTES, MAX_ARCHIVED_ATTEMPTS)
		if not last_error.is_empty(): return false
	var saved := _write_verified_state(next, verdict.checkpoint)
	if saved:
		_replace = {}
		_live_simulation = null
		_draft_replay_verified = true
		# The phone's own solo count (services/solo_tally.gd): the game when this turn closed the chapter. Its time is counted live (relay_preview.gd).
		if chapter_complete(): SoloTally.shared().record_finish(_chapter_key.get_slice("@", 0))
	return saved


## The review's check of a finished turn. Shares its result with the Save that
## follows, so the turn is replayed once.
func verify_turn(recording: Dictionary) -> Dictionary:
	_ensure_loaded()
	if read_only:
		return _invalid(last_error)
	return _verify_current(recording)


func _verify_current(recording: Dictionary) -> Dictionary:
	if not Typed.equal(recording.get("simulation_version"), _state.simulation_version):
		return _invalid("Unsupported recording version.")
	if not Typed.equal(recording.get("role"), role()) or not Typed.equal(recording.get("stage_id"), stage_id()):
		return {"valid": false, "error": PlayerCopy.LIGHTHOUSE_JOURNEY_1E2666F7F555}
	var key := _turn_key(recording)
	if _verified_turns.has(key):
		return _verified_turns[key].duplicate(true)
	var started := Time.get_ticks_usec()
	var checked := _verify_on_checkpoint(recording)
	_last_check_usec = Time.get_ticks_usec() - started
	_last_check_ticks = _check_ticks(recording)
	_remember_turn(key, checked)
	return checked


func _turn_key(recording: Dictionary) -> String:
	return "|".join(PackedStringArray([_chapter_key, str(_state.simulation_version), str(_checkpoint.get("checkpoint_hash", "")), Canonical.digest(_state.a), Canonical.digest(_state.get(PASSES, [])), Canonical.digest(recording)]))


func _remember_turn(key: String, checked: Dictionary) -> void:
	if not checked.get("valid", false): return
	_verified_turns[key] = checked.duplicate(true)
	while _verified_turns.size() > VERIFIED_TURNS:
		_verified_turns.erase(_verified_turns.keys()[0])


## A finished turn's check for a worker (relay_preview runs it when the turn
## ends), so the review and the Save that follow find it made instead of
## replaying the whole turn in one frame. {} when it is made already, or when
## verify_turn would refuse the turn before any replay (it then says why).
## The job shares this journey's level, checkpoint and first turn, which are
## only ever replaced, never changed in place.
func turn_check_job(recording: Dictionary) -> Dictionary:
	_ensure_loaded()
	if read_only or recording.is_empty(): return {}
	if recording.get("simulation_version") != _state.simulation_version: return {}
	if recording.get("role") != role() or recording.get("stage_id") != stage_id(): return {}
	var key := _turn_key(recording)
	if _verified_turns.has(key): return {}
	return {"key": key, "family": _simulation, "path": _check_path(), "level": _level, "checkpoint": _checkpoint, "prior": _memory(_state), "chain": _chain(_state), "recording": recording.duplicate(true)}


## A finished chapter's final scene, for a worker: its last second turn set
## up from the checkpoint before it and replayed to its end. That checkpoint is
## the one this journey's proven final checkpoint was built from (its proof),
## so it is not proved again, and no earlier stage is replayed. {} when the
## chapter is not finished here or its checkpoint holds no such proof.
func final_scene_job() -> Dictionary:
	_ensure_loaded()
	if read_only or not chapter_complete() or _state.pairs.is_empty(): return {}
	return final_scene_job_for(_chapter_key, _simulation, _level, _checkpoint, _state.pairs[-1])

## final_scene_job() for any finished chapter: its proven final checkpoint and
## last pair (a room's coordinator holds the same verified chain).
## Open turns: the proof holds every turn of the stage, and the closing turn
## replays over the one before it, as it was played and proved.
static func final_scene_job_for(chapter: String, family: Script, level: Dictionary, final_checkpoint: Dictionary, last: Variant) -> Dictionary:
	var proof: Variant = final_checkpoint.get("proof")
	if not last is Dictionary or not proof is Dictionary or not proof.get("checkpoint") is Dictionary or not last.get("b") is Dictionary: return {}
	if not Typed.same(OpenTurns.proof_turns(proof), OpenTurns.pair_turns(last)): return {}
	var memory := OpenTurns.closing_memory(last)
	return {"chapter": chapter, "family": family, "level": level, "stage": str(last.b.get("stage_id", "")), "checkpoint": proof.checkpoint,
		"prior": memory.prior, "chain": memory.chain, "role": "b", "saved": {}, "proven": true, "turn": last.b}


## The worker: sets up and replays final_scene_job()'s turn. {ok, simulation}.
static func build_final_scene(job: Dictionary) -> Dictionary:
	var family: Script = job.family
	var simulation: RefCounted = family.new()
	if not Proofs.reset_live(simulation, job): return {"ok": false, "error": str(simulation.get("error"))}
	simulation.catch_assistance = bool(job.turn.get("catch_assistance", true))
	for input: Dictionary in family.expand_recording_inputs(job.turn):
		simulation.step(input)
	return {"ok": str(simulation.get("error")).is_empty(), "simulation": simulation}


## The static worker that runs turn_check_job()'s job (a room's coordinator has its own).
func turn_check_runner() -> Callable:
	return Callable(get_script(), "run_turn_check")


## The worker: the same replay verify_turn makes. Reads only the job.
static func run_turn_check(job: Dictionary) -> Dictionary:
	var started := Time.get_ticks_usec()
	var checked := _check_on(job.family, str(job.path), job.level, job.recording, job.checkpoint, job.prior, job.get("chain", []))
	return {"checked": checked, "usec": Time.get_ticks_usec() - started}


## Keeps a worker's check while this journey still stands where its job was
## made; a failed check is never kept, so verify_turn makes it again.
func adopt_turn_check(job: Dictionary, result: Dictionary) -> void:
	if read_only or job.is_empty() or not result.get("checked") is Dictionary: return
	if _turn_key(job.recording) != str(job.key): return
	_last_check_usec = int(result.get("usec", 0))
	_last_check_ticks = _check_ticks(job.recording)
	_remember_turn(str(job.key), result.checked)


## How long checking this turn should take here: the last check's time per
## replayed tick (a second turn replays its partner's turn too) times its ticks.
func expected_check_usec(recording: Dictionary) -> int:
	var ticks := _check_ticks(recording)
	if _last_check_ticks > 0: return int(float(_last_check_usec) / _last_check_ticks * ticks)
	return ticks * CHECK_USEC_PER_TICK


func _check_ticks(recording: Dictionary) -> int:
	return int(recording.get("duration_ticks", 0)) + (int(_memory(_state).get("duration_ticks", 0)) if recording.get("role") == "b" else 0)


## The family's replay check of one turn from this journey's checkpoint. Load
## and accept already proved that checkpoint and its chain of earlier pairs,
## so only that chain is skipped; the recording and its partner turn are
## replayed exactly as the public verify_recording replays them.
## True while simulation is the live engine this journey last set up; any
## accepted turn, saved draft, restart or reload releases it.
func is_live_simulation(simulation: RefCounted) -> bool:
	return simulation != null and _live_simulation != null and _live_simulation.get_ref() == simulation


## The longer of the last turn check and next-turn setup, in microseconds.
func expected_wait_usec() -> int:
	return maxi(_last_check_usec, _last_setup_usec)


func _verify_on_checkpoint(recording: Dictionary) -> Dictionary:
	return _check_on(_simulation, _check_path(), _level, recording, _checkpoint, _memory(_state), _chain(_state))


func _check_path() -> String:
	if _has_static("_verify_raw"): return "raw"
	if _has_static("_proof") and _has_static("_record_version"): return "proof"
	return "public"


static func _check_on(family: Script, path: String, level: Dictionary, recording: Dictionary, checkpoint: Dictionary, prior: Dictionary, chain: Array = []) -> Dictionary:
	# Open turns: a turn over a pass replays over the turns that pass nests.
	if not chain.is_empty(): return family._proof(family._record_version(recording))._verify_raw(level, recording, checkpoint, prior, chain)
	if path == "raw":
		return family._verify_raw(level, recording, checkpoint, prior)
	if path == "proof":
		return family._proof(family._record_version(recording))._verify_raw(level, recording, checkpoint, prior)
	return family.verify_recording(level, recording, checkpoint, prior)


## The checkpoint after a finished pair, built from the B check already made
## from this journey's checkpoint, as derive_checkpoint builds it.
func _next_checkpoint(first: Dictionary, second: Dictionary, checked: Dictionary, held: Array = []) -> Dictionary:
	if not held.is_empty():
		if not checked.get("snapshot", {}).get("complete", false): return _simulation.derive_checkpoint(_level, _checkpoint, first, second, held)
		return {"valid": true, "error": "", "checkpoint": _simulation._proof(_simulation._record_version(first))._build_checkpoint(_level, _checkpoint, first, second, checked.snapshot, held)}
	if first.get("role") != "a" or second.get("role") != "b" or not checked.get("snapshot", {}).get("complete", false):
		return _simulation.derive_checkpoint(_level, _checkpoint, first, second)
	if _has_static("_build_checkpoint"):
		return {"valid": true, "error": "", "checkpoint": _simulation._build_checkpoint(_level, _checkpoint, first, second, checked.snapshot)}
	if _has_static("_proof") and _has_static("_record_version"):
		return {"valid": true, "error": "", "checkpoint": _simulation._proof(_simulation._record_version(first))._build_checkpoint(_level, _checkpoint, first, second, checked.snapshot)}
	return _simulation.derive_checkpoint(_level, _checkpoint, first, second)


func _has_static(method: String) -> bool:
	if _family_statics.is_empty():
		_family_statics[""] = true
		for entry: Dictionary in _simulation.get_script_method_list():
			_family_statics[str(entry.name)] = true
	return _family_statics.has(method)


func can_restart() -> bool:
	# UI eligibility only: observing a confirmation must never load or write.
	if not _loaded or read_only: return false
	return not _state.pairs.is_empty() or not _state.a.is_empty() or not _state.draft.is_empty() or _restart_rules_version() != Registry.preferred_rules(_chapter_key)

func simulation_version() -> int:
	return int(_state.simulation_version) if _loaded and not read_only else -1

func _restart_rules_version() -> int:
	return simulation_version()

func fork_from_stage(index: int) -> bool:
	end_replace()
	finish_live_draft_save()
	_ensure_loaded()
	if read_only: return false
	if index < 0 or index >= _level.stages.size() or (index == 0 and not can_restart()) or (index > 0 and index >= _state.pairs.size()):
		last_error = PlayerCopy.LIGHTHOUSE_JOURNEY_66C3BEF32753
		return false
	var next := _state.duplicate(true)
	next.pairs = _state.pairs.slice(0, index).duplicate(true)
	next.a = {}
	next.erase(PASSES)
	next.draft = {}
	# Only a deliberate whole-chapter restart can change its rules. A later
	# checkpoint must keep the retained prefix's pin.
	if index == 0:
		next.simulation_version = Registry.preferred_rules(_chapter_key)
	var checked := _validate_state(next)
	if not checked.valid:
		last_error = str(checked.error)
		return false
	last_error = Archive.save(_path, "relay", _state, MAX_SAVE_BYTES, MAX_ARCHIVED_ATTEMPTS)
	if not last_error.is_empty(): return false
	if not _write_verified_state(next, checked.checkpoint): return false
	_live_simulation = null
	_draft_replay_verified = true
	return true

## Solo Play my turn again: what one step back would take back, for the
## offer only. Like can_restart it never loads or writes. "first_turn" plays
## this stage's accepted first turn again; "pass" (open turns) plays the
## stage's latest pass again, so the turn before it is the memory; "stage"
## reopens the last saved stage at its closing turn, with its earlier turns
## restored. {} before any turn is saved.
## The remaining fields let begin_replace refuse an offer that went stale.
## A stage is not offered while the archive has no room for the attempt it
## would keep.
func redo_plan() -> Dictionary:
	if not _loaded or read_only: return {}
	var count: int = _state.pairs.size()
	var held: Array = _state.get(PASSES, [])
	var first_turn: bool = not _state.a.is_empty()
	if not first_turn and count == 0: return {}
	if not first_turn and Archive.full(_path, _state, MAX_ARCHIVED_ATTEMPTS): return {}
	var taken: Dictionary = held[-1] if not held.is_empty() else _state.a if first_turn else _state.pairs[-1].b
	var kind := "pass" if not held.is_empty() else "first_turn" if first_turn else "stage"
	return {"kind": kind, "stage_index": count if first_turn else count - 1, "pairs": count,
		"checkpoint": str(_checkpoint.get("checkpoint_hash", "")), "turn": str(taken.get("recording_hash", "")), "drops_draft": not _state.draft.is_empty()}

## Play my turn again (presentation/redo_flow.gd), solo, as a room's
## coordinator plays it: while it lasts this journey stands, in memory only,
## where exactly the turn redo_plan() named is taken back. Its drafts stay in
## memory too. The turn saved next replaces the taken-back one in one write
## (accept_recording); Keep it as it is (end_replace), leaving or a reload ends
## it and the saved turn stays as it was. Rules, earlier pairs and keepsakes
## never change here.
var _replace: Dictionary = {}

func begin_replace(expected: Dictionary) -> bool:
	finish_live_draft_save()
	_ensure_loaded()
	if read_only or replacing(): return false
	var plan := redo_plan()
	if plan.is_empty() or plan != expected:
		last_error = PlayerCopy.LIGHTHOUSE_JOURNEY_66C3BEF32753
		return false
	var next := _state.duplicate(true)
	next.draft = {}
	var checked: Dictionary
	if plan.kind == "first_turn":
		next.a = {}
		# The kept pairs and checkpoint are already proven; nothing is replayed.
		checked = _validate_state(next, {"pairs": next.pairs.size(), "checkpoint": _checkpoint})
	elif plan.kind == "pass":
		var held: Array = next[PASSES]
		held.pop_back()
		if held.is_empty(): next.erase(PASSES)
		# The first turn and the passes before the cleared one were proven with it; nothing is replayed.
		checked = _validate_state(next, {"pairs": next.pairs.size(), "checkpoint": _checkpoint, "a_verified": true, "passes_verified": true})
	else:
		var reopened: Dictionary = next.pairs.pop_back()
		next.a = reopened.a
		# Open turns: the stage's passes come back too, so its closing turn is played over the last of them again.
		if reopened.has(PASSES): next[PASSES] = reopened[PASSES]
		# This exact state was proven when its first turn was saved; the
		# kept chain and the restored first turn replay in full only when
		# that proof is no longer remembered or does not hold.
		var trusted := Proofs.recall(self, next)
		if not trusted.is_empty(): checked = _validate_state(next, trusted)
		if not checked.get("valid", false): checked = _validate_state(next)
	if not checked.valid:
		last_error = str(checked.error)
		return false
	_replace = {"plan": plan, "state": _state, "checkpoint": _checkpoint, "draft_verified": _draft_replay_verified}
	_state = next
	_checkpoint = checked.checkpoint.duplicate(true)
	_live_simulation = null
	_draft_replay_verified = true
	last_error = ""
	return true

## Keep it as it is: back to the saved turn, as it was before Play my turn again.
func end_replace() -> void:
	if _replace.is_empty(): return
	finish_live_draft_save()
	_state = _replace.state
	_checkpoint = _replace.checkpoint
	_draft_replay_verified = _replace.draft_verified
	_replace = {}
	_live_simulation = null

func replacing() -> bool:
	return not _replace.is_empty()

## A draft played while replacing stays in memory with the turn it would replace.
func _keep_replacing_draft(next: Dictionary) -> void:
	_state = next
	last_error = ""

## The file its attempts are archived beside (services/attempt_archive.gd).
func save_path() -> String:
	return _path

func archived_attempts() -> Array[Dictionary]:
	_ensure_loaded()
	if read_only: return []
	var current := Canonical.digest(_level)
	return Archive.list_attempts(_path, "relay", MAX_SAVE_BYTES).filter(func(attempt: Dictionary) -> bool: return str(attempt.get("definition_hash", "")) == current)

func _write_verified_state(next: Dictionary, derived_checkpoint: Dictionary) -> bool:
	# The accepted role/checkpoint changes only after the recoverable transport
	# succeeds. A failed write leaves the current A/draft and checkpoint intact.
	finish_live_draft_save()
	if not _storage.update_values({"relay": next.duplicate(true)}):
		last_error = str(_storage.last_error)
		return false
	_adopt_written(next.duplicate(true), derived_checkpoint)
	return true


## A written state becomes this journey's own; `next` is not shared.
func _adopt_written(next: Dictionary, derived_checkpoint: Dictionary) -> void:
	_state = next
	_checkpoint = derived_checkpoint.duplicate(true)
	last_error = ""
	Keepsakes.record_solo_prefix(_chapter_key, _state.pairs.size())
	Proofs.remember(self, _state, _checkpoint)


## With trusted, its checkpoint stands for every listed pair and an A already
## checked from it is not replayed again; all structural and version rules
## still run. Only accept passes it, for pairs it has just proven.
func _validate_state(value: Variant, trusted: Dictionary = {}) -> Dictionary:
	if not value is Dictionary or not (_exact_keys(value, STATE_KEYS) or (_exact_keys(value, STATE_KEYS + [PASSES]) and OpenTurns.turns_valid(value.passes))):
		return _invalid(PlayerCopy.LIGHTHOUSE_JOURNEY_E45D0DDEDD2F)
	if not Typed.equal(value.schema_version, _level.schema_version) or not Registry.plays(_chapter_key, value.simulation_version) or not Typed.equal(value.level_id, _level.id) or not Typed.equal(value.level_version, _level.version) or not Typed.equal(value.definition_hash, Canonical.digest(_level)):
		return _invalid(PlayerCopy.LIGHTHOUSE_JOURNEY_3277AC1A21BD)
	if not value.pairs is Array or value.pairs.size() > _level.stages.size() or not value.a is Dictionary or not value.draft is Dictionary:
		return _invalid("Malformed stage history.")
	var derived := Registry.initial_checkpoint(_chapter_key)
	var proven: bool = not trusted.is_empty() and int(trusted.get("pairs", -1)) == value.pairs.size()
	for pair: Variant in value.pairs:
		# Open turns: a stage's record may carry its passes too (relay_online_session.gd chapter_pairs).
		if not OpenTurns.record_valid(pair):
			return _invalid("Malformed completed pair.")
		if (not Typed.equal(pair.a.get("simulation_version"), value.simulation_version) or not Typed.equal(pair.b.get("simulation_version"), value.simulation_version)): return _invalid("Unsupported recording version.")
		if proven: continue
		var checked: Dictionary = CheckpointPairs.derive(_simulation, _level, derived, pair)
		if not checked.valid:
			return _invalid(str(checked.error), checked)
		derived = checked.checkpoint
	if proven:
		derived = trusted.checkpoint
	if str(derived.next_stage_id).is_empty():
		if not value.a.is_empty() or not value.draft.is_empty():
			return _invalid(PlayerCopy.RELAY_JOURNEY_0B5E838FD37D)
		return {"valid": true, "error": "", "checkpoint": derived}
	if not value.a.is_empty():
		if not Typed.equal(value.a.get("simulation_version"), value.simulation_version): return _invalid("Unsupported recording version.")
		var first: Dictionary = {"valid": true, "snapshot": {"can_commit": true}} if proven and trusted.get("a_verified", false) else _simulation.verify_recording(_level, value.a, derived)
		if not Typed.equal(value.a.get("role"), "a") or not first.valid or not first.get("snapshot", {}).get("can_commit", false):
			return _invalid(PlayerCopy.LIGHTHOUSE_JOURNEY_1393CFB1623B, first)
	# Open turns: the passes follow the first turn, each the next pip's, the latest ready to be played over.
	var held: Array = value.get(PASSES, [])
	if not held.is_empty():
		if value.a.is_empty() or not OpenTurns.pinned(_level): return _invalid(PlayerCopy.LIGHTHOUSE_JOURNEY_E45D0DDEDD2F)
		for turn: Dictionary in held:
			if not Typed.equal(turn.get("simulation_version"), value.simulation_version): return _invalid("Unsupported recording version.")
		if not (proven and trusted.get("passes_verified", false)):
			var latest: Dictionary = Proofs.rehearse(self, held[-1], derived, _memory({"a": value.a, PASSES: held.slice(0, held.size() - 1)}), _chain({"a": value.a, PASSES: held.slice(0, held.size() - 1)}))
			if not latest.get("valid", false) or not latest.get("ready", false): return _invalid(PlayerCopy.LIGHTHOUSE_JOURNEY_1393CFB1623B, latest)
	if not value.draft.is_empty():
		if not Typed.equal(value.draft.get("simulation_version"), value.simulation_version): return _invalid("Unsupported recording version.")
		var expected_role := "a" if value.a.is_empty() else "b"
		if not Typed.equal(value.draft.get("role"), expected_role):
			return _invalid(PlayerCopy.LIGHTHOUSE_JOURNEY_2A6C3206C0FC)
		var rehearsal: Dictionary = Proofs.rehearse(self, value.draft, derived, _memory(value), _chain(value)) if proven or not held.is_empty() else _simulation.verify_recording(_level, value.draft, derived, value.a)
		if not rehearsal.valid:
			return _invalid(PlayerCopy.LIGHTHOUSE_JOURNEY_3E836B83D99B + str(rehearsal.error), rehearsal)
	return {"valid": true, "error": "", "checkpoint": derived}


func _empty_state() -> Dictionary:
	return {"schema_version": _level.schema_version, "simulation_version": Registry.preferred_rules(_chapter_key), "level_id": _level.id, "level_version": _level.version,
		"definition_hash": Canonical.digest(_level), "pairs": [], "a": {}, "draft": {}}


func _envelope_valid(value: Dictionary) -> bool:
	for key: Variant in value:
		if key not in ENVELOPE_KEYS:
			return false
	if not Typed.whole_number(value.get("version")) or value.version != 1 or not value.has("relay"):
		return false
	if not Typed.valid_generation(value.get("generation", 0)):
		return false
	for reserved: String in ["attempts", "completed", "replays", "room"]:
		if value.has(reserved) and (not value[reserved] is Dictionary or not value[reserved].is_empty()):
			return false
	return not value.has("settings") or Storage.default_settings_envelope_valid(value.settings)


## When no copy of this journal parses (a write cut off on its first save
## leaves an empty or half file, or only a half new copy), each copy is renamed
## aside as the main save does (LocalSave.UNREADABLE), the primary last, and
## the chapter starts over with the started-fresh note. Only a journal that
## owns its storage calls this. False when there is nothing to do or a copy
## could not move; the journal is then held as before.
func _start_fresh(unreadable: Array[String]) -> bool:
	if unreadable.is_empty(): return false
	for candidate: String in AtomicFile.read_candidates(_path):
		if FileAccess.file_exists(candidate) and candidate not in unreadable: return false
	var copies := unreadable.duplicate()
	copies.reverse()
	for candidate: String in copies:
		if not AtomicFile.move_aside(candidate, candidate + Storage.UNREADABLE, FileAccess.get_sha256(candidate)): return false
	_storage.load_data()
	if _storage.read_only or not _storage.loaded_from.is_empty(): return false
	last_error = PlayerCopy.LOCAL_SAVE_STARTED_FRESH
	return true


func _preserve_unreadable(candidate: String) -> bool:
	return AtomicFile.keep_copy(candidate, candidate + ".unreadable-")


## A journal (or archived attempt) of this chapter's level and version under
## another definition (Registry.retired) cannot replay here, so load_data
## moves it aside whole and the chapter starts fresh from its first stage:
## every turn names the definition it was played on, so no earlier stage of
## it carries over. load_data moves a journal whose turns no longer play as
## they were saved (two_pair_proof.gd "outdated") aside the same way.
func _retired(value: Variant) -> bool:
	return value is Dictionary and Typed.equal(value.get("level_id"), _level.id) and Typed.equal(value.get("level_version"), _level.version) and Registry.retired(value)


## The run of the level this one replaced (a descriptor's "replaces") that was under way, in the same mode as this
## journal, as its saved file's hash, or "" for none and for one the player was told of already. Nothing of it plays on
## here, and its file is never touched.
func _gone_run_waiting() -> String:
	var own := Registry.local_path(_chapter_key).get_basename()
	if own.is_empty() or not _path.begins_with(own): return ""
	for gone: Dictionary in Index.replaced().values():
		if Index.newest(gone.by) != _chapter_key: continue
		var journal := str(gone.journal).get_basename() + _path.trim_prefix(own)
		for copy: String in AtomicFile.read_candidates(journal):
			if not FileAccess.file_exists(copy): continue
			var saved := FileAccess.get_sha256(copy)
			if not _gone_runs_told().seen(saved) and LazyScripts.fetch("res://services/solo_run_waiting.gd").under_way(journal, gone.stages.size()): return saved
			break
	return ""

## The gone runs the player was told of, by their file's hash: once each is enough.
func _gone_runs_told() -> RefCounted:
	return LazyScripts.fetch("res://services/ending_seen.gd").new(GONE_RUNS_TOLD)


## Renames each retired generation, and every archived attempt of a retired
## definition, to a recovery name nothing reads. Nothing is overwritten or
## deleted unread; a rename that cannot be confirmed holds the journey.
func _move_aside_retired(generations: Array[String]) -> bool:
	for candidate: String in generations:
		if not AtomicFile.move_aside(candidate, candidate + ".retired-"):
			return false
	var prefix := _path.get_file() + ".attempt-"
	for filename: String in DirAccess.get_files_at(_path.get_base_dir()):
		if not filename.begins_with(prefix) or not filename.ends_with(".json"): continue
		var id := filename.trim_prefix(prefix).trim_suffix(".json")
		if not _retired(Archive.load_attempt(_path, "relay", id, MAX_SAVE_BYTES)): continue
		if not AtomicFile.move_aside(_path.get_base_dir().path_join(filename), _path + RETIRED_ATTEMPT):
			return false
	return true


func _ensure_loaded() -> void:
	if not _loaded:
		load_data()


func _hold(reason: String) -> void:
	read_only = true
	last_error = reason
	_checkpoint = {}


static func _exact_keys(value: Dictionary, expected: Array) -> bool:
	if value.size() != expected.size():
		return false
	for key: Variant in value:
		if key not in expected:
			return false
	return true


## `because`: the check that failed, whose "outdated" the verdict passes on.
static func _invalid(reason: String, because: Dictionary = {}) -> Dictionary:
	return {"valid": false, "error": reason, "outdated": true} if because.get("outdated", false) else {"valid": false, "error": reason}
