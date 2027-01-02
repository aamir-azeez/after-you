extends RefCounted
## Hard mode: a chapter played whole, in one go, with no retries, solo or with
## a friend. One place for its rules, which chapters have it and when it
## unlocks, its completion marks, the archive of hard runs and the hand-off
## that opens a chapter in hard mode. Hard mode changes no chapter's rules,
## recordings, checkpoints or hashes; it only takes the ways to play a turn
## again away and ends the run when one is taken anyway.
##
## - Rules: a hard run offers none of WITHHELD; a second start of a turn
##   (TurnTries count past 1) or a finished turn that cannot be kept ends it.
## - Unlocks come from the keepsake marks (ChapterCompletion): a chapter
##   finished solo or with a friend opens both hard plays. Those marks are
##   rebuilt from the journals and shared replays, so no unlock is kept here.
## - Marks: which hard plays are done, in their own small file (MARKS_PATH).
##   A mark only ever turns on. Cloud save carries them (marks(), adopt()).
## - Runs: the last MAX_FAILED failed runs per chapter and mode, and the last
##   finished solo run, in one file per chapter beside its journal, with a
##   small index of every chapter's runs (INDEX_PATH) for the Replays rows.
##   A run's recordings are read only to watch it. keep_run() writes on a
##   worker, so a slip's frame never parses or writes a run file.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const Typed = preload("res://services/typed_values.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const KeepsakeCatalog = preload("res://services/home_keepsake_catalog.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const MARKS_PATH := "user://hard-mode-v1.json"
const INDEX_PATH := "user://hard-runs-v1.json"
const MAX_INDEX_BYTES := 262144
const VERSION := 1
const SOLO := "solo"
const TOGETHER := "together"
const MODES := [SOLO, TOGETHER]
## A mark's look on the menus.
const LOCKED := "locked"
const OPEN := "open"
const DONE := "done"
## Every way to play a turn or a stage again, or take one back.
const WITHHELD := ["retry", "try_again", "redo_self", "start_over", "redo", "redo_play", "redo_keep", "redo_status", "redo_retry"]
## How a run ended early: a second start of a turn, a turn that could not be
## kept, a turn the water took, an item dropped on a crossing needing both hands.
const REASONS := ["retry", "failed_turn", "drowned", "dropped"]
const FAILED := "failed"
const COMPLETE := "complete"
const MAX_FAILED := 5
## A run holds a whole journal's turns: room for two at relay_journey.gd
## MAX_SAVE_BYTES. test_open_turns.gd checks it.
const MAX_RUNS_BYTES := 8388608
const MAX_MARKS_BYTES := 16384
const MAX_STAGES := 64
## Open turns: a slip on a stage's third turn or later also keeps the turns
## under its memory, oldest first, so the slip replays over them.
const CHAIN := "chain"

static var _launch: Dictionary = {}
## Hears every Hard play recorded in the phone's own marks file (offered key, mode), done before or
## not. Main sets it to TesterSwitches.note_hard.
static var record_observer: Callable
## Counts this phone's own marks writes, so Home hands its keepsakes the marks again only after one.
static var revision := 0
## Run files are written on workers (keep_run) and read here; one at a time.
static var _files := Mutex.new()
static var _tasks: Array[int] = []

var path := MARKS_PATH
var _marks: Dictionary = {}

func _init(marks_path: String = MARKS_PATH) -> void:
	path = marks_path
	_load()


# Rules ------------------------------------------------------------------

## Whether a hard run offers the action (an action_buttons.gd or RoomActions id).
static func offers(action_id: String) -> bool:
	return action_id not in WITHHELD

## A turn started for the second time (its TurnTries count) ends the run.
static func slipped(tries: int) -> bool:
	return tries > 1

## Why a finished turn ends the run, from its verified check ({valid,
## snapshot, ready}) and its recording: "drowned" (a fall too), "dropped" (an
## item let go on a crossing needing both hands), "failed_turn" (an item a current
## floated away or a throw lost, or it cannot be kept, so the only way on would be a retry), or "" when the turn can be kept
## (OpenTurns.keepable: under open turns a pass is kept too).
static func failure(verified: Dictionary, recording: Dictionary = {}) -> String:
	var snapshot: Variant = verified.get("snapshot", {})
	if snapshot is Dictionary and snapshot.get("drowned") is Dictionary and not snapshot.drowned.is_empty(): return "failed_turn" if snapshot.drowned.has("floated") or snapshot.drowned.has("thrown") else "dropped" if snapshot.drowned.has("dropped") else "drowned"
	if not OpenTurns.keepable(verified, recording): return "failed_turn"
	return ""


## The scope a solo hard run counts tries under, apart from the chapter's own.
static func tries_key(chapter_key: String) -> String:
	return chapter_key + "#hard"


# Chapters and unlocks ----------------------------------------------------

## Whether a chapter has hard plays: every offered chapter with its own solo
## screen, and every earlier version of one (Registry.latest_key).
static func eligible(chapter_key: String) -> bool:
	var key := Registry.latest_key(chapter_key)
	return key in Registry.shared_keys() and not Registry.solo_scene(key).is_empty()

static func eligible_keys() -> Array[String]:
	var keys: Array[String] = []
	for key: String in Registry.shared_keys():
		if eligible(key): keys.append(key)
	return keys

## Both hard plays open once the chapter is finished solo or with a friend.
## `marks` is ChapterCompletion.chapters(...).
static func unlocked(marks: Dictionary, chapter_key: String) -> bool:
	var mark: Variant = marks.get(Registry.latest_key(chapter_key), {})
	return eligible(chapter_key) and mark is Dictionary and (_true(mark.get("solo")) or _true(mark.get("friend")))

## A mark's look: LOCKED, OPEN or DONE.
func state(marks: Dictionary, chapter_key: String, mode: String) -> String:
	if completed(chapter_key, mode): return DONE
	return OPEN if unlocked(marks, chapter_key) else LOCKED

## {chapter_key: {"solo": look, "together": look}} for every eligible chapter,
## also under the older key a newer version's keepsake places keep. Without
## `together` (the server hosts no hard rooms, or has not said) a chapter has
## no together look. `free_only` as in count().
func states(marks: Dictionary, together: bool = true, free_only: bool = false) -> Dictionary:
	var result := {}
	for key: String in eligible_keys():
		if free_only and not _free(key): continue
		result[key] = {SOLO: state(marks, key, SOLO)}
		if together: result[key][TOGETHER] = state(marks, key, TOGETHER)
	return result

## [done, total] over every eligible chapter's hard plays (solo, and together
## when `together`). `free_only` (a build that sells nothing) counts the free
## chapters alone.
func count(together: bool = true, free_only: bool = false) -> Array:
	var done := 0
	var keys := eligible_keys()
	if free_only: keys = keys.filter(_free)
	var modes: Array = MODES if together else [SOLO]
	for key: String in keys:
		for mode: String in modes: done += int(completed(key, mode))
	return [done, keys.size() * modes.size()]

## Whether a chapter is free to play (no Full Journey).
static func _free(key: String) -> bool:
	return not bool(Registry.descriptor(key).get("premium", false))

## Whether any hard play in `states` (states()) is open or done: until one
## is, the menus show no hard marks and no count.
static func any_open(states: Dictionary) -> bool:
	for key: Variant in states:
		for look: Variant in states[key].values():
			if look != LOCKED: return true
	return false

## Play Solo's cards with Hard on (`entries` as main.gd builds them): only
## chapters with hard plays, each locked until finished. A Full Journey card
## the player does not own keeps its own lock and note.
static func picker_entries(entries: Array[Dictionary], marks: Dictionary) -> Array[Dictionary]:
	var shown: Array[Dictionary] = []
	for item: Dictionary in entries:
		if not eligible(str(item.key)): continue
		if not item.get("locked", false):
			var open := unlocked(marks, str(item.key))
			item.locked = not open
			item.note = PlayerCopy.HARD_OPEN_NOTE if open else PlayerCopy.HARD_LOCKED_NOTE
			# A letter follows the mode it is shown in: a chapter Hard has not opened keeps its letter shut.
			item.letter_readable = bool(item.get("letter_readable", false)) and open
		shown.append(item)
	return shown


# Marks -------------------------------------------------------------------

func completed(chapter_key: String, mode: String) -> bool:
	var mark: Variant = _marks.get(Registry.latest_key(chapter_key), {})
	return mark is Dictionary and _true(mark.get(mode))

static func _true(value: Variant) -> bool:
	return value is bool and value

## This store drawing `marks` in place of its file's, for the menus (Main's tester view,
## services/tester_switches.gd). It records nothing from then on.
func showing(marks: Dictionary) -> RefCounted:
	path = ""
	_marks = marks.duplicate(true)
	return self

## Records a finished hard play. True when it is on disk.
func record(chapter_key: String, mode: String) -> bool:
	if mode not in MODES or path.is_empty(): return false
	_load()
	var key := Registry.latest_key(chapter_key)
	var saved := completed(key, mode)
	if not saved:
		var mark: Dictionary = _marks.get(key, {SOLO: false, TOGETHER: false}).duplicate()
		mark[mode] = true
		var next := _marks.duplicate(true)
		next[key] = mark
		saved = _write(next)
	if saved and path == MARKS_PATH and record_observer.is_valid(): record_observer.call(key, mode)
	return saved

## Every mark, {offered chapter key: {"solo": bool, "together": bool}}: what
## Home's keepsakes show and what cloud save carries. A copy.
func marks() -> Dictionary:
	_load()
	return _marks.duplicate(true)

## Marks from a cloud copy, kept in one write: marks of chapters without hard
## plays are dropped, and a mark only ever turns on. True when they are on disk
## (or brought nothing new).
func adopt(incoming: Dictionary) -> bool:
	_load()
	var next := _marks.duplicate(true)
	for key: Variant in incoming:
		var mark: Variant = incoming[key]
		# A level that is gone keeps its marks under its own name, for the keepsake in its place (home_keepsake_states.gd).
		if not key is String or key.length() > 64 or not mark is Dictionary or not (eligible(key) or Index.replaced().has(key.get_slice("@", 0))): continue
		var offered := Registry.latest_key(key)
		var had: Dictionary = next.get(offered, {SOLO: false, TOGETHER: false})
		next[offered] = {SOLO: had[SOLO] or _true(mark.get(SOLO)), TOGETHER: had[TOGETHER] or _true(mark.get(TOGETHER))}
	if next == _marks: return true
	return _write(next)

## Writes the marks whole. A copy that does not read (damaged) is first kept
## aside under its digest, as the keepsake ledger keeps its own, so a write
## never replaces the only copy of marks it could not read.
func _write(next: Dictionary) -> bool:
	for candidate: String in AtomicFile.read_candidates(path):
		var text := FileAccess.get_file_as_string(candidate) if FileAccess.file_exists(candidate) else ""
		if text.is_empty() or _parse_marks(text) != null: continue
		if not AtomicFile.keep_unreadable(candidate): return false
	if not AtomicFile.write_text(path, JSON.stringify({"schema_version": VERSION, "marks": next}, "", false), true): return false
	_marks = next
	if path == MARKS_PATH: revision += 1
	return true

func _load() -> void:
	if path.is_empty(): return
	var text := AtomicFile.read_text(path, func(value: String) -> bool: return _parse_marks(value) != null)
	var parsed: Variant = _parse_marks(text)
	_marks = parsed if parsed != null else {}

static func _parse_marks(text: String) -> Variant:
	if text.is_empty() or text.length() > MAX_MARKS_BYTES: return null
	var parser := JSON.new()
	if parser.parse(text) != OK: return null
	var value: Variant = parser.data
	if not value is Dictionary or not Typed.equal(value.get("schema_version"), VERSION) or not value.get("marks") is Dictionary: return null
	var marks := {}
	for key: Variant in value.marks:
		var mark: Variant = value.marks[key]
		if not key is String or key.length() > 64 or not mark is Dictionary: continue
		# A mark kept under an earlier version counts for the one in the game,
		# where record() keeps marks.
		var offered := Registry.latest_key(key)
		var had: Dictionary = marks.get(offered, {SOLO: false, TOGETHER: false})
		marks[offered] = {SOLO: had[SOLO] or _true(mark.get(SOLO)), TOGETHER: had[TOGETHER] or _true(mark.get(TOGETHER))}
	return marks


# Paths ---------------------------------------------------------------------

## The solo hard run's own journal, beside the chapter's.
static func journal_path(chapter_key: String) -> String:
	return _beside(chapter_key, "-hard.json")

## The chapter's hard runs (runs()).
static func runs_path(chapter_key: String) -> String:
	return _beside(chapter_key, "-hard-runs.json")

static func _beside(chapter_key: String, suffix: String) -> String:
	var journal := str(Registry.descriptor(chapter_key).get("local_path", ""))
	return "" if journal.is_empty() else journal.get_basename() + suffix


# Solo journal --------------------------------------------------------------

## Starts the solo hard run again from its first stage: the journal's files
## go (by exact name) and the journey reloads empty. Never an attempt archive:
## that one keeps 32 and would stop resets after 32 slips. The run itself was
## kept by save_run first.
static func clear_journal(journey: RefCounted) -> bool:
	if journey == null or not journey.has_method("finish_live_draft_save"): return false
	journey.finish_live_draft_save()
	var target := journal_path(str(journey.chapter_key()))
	if target.is_empty() or not AtomicFile.remove(target): return false
	journey.load_data()
	return not journey.read_only and journey.pairs().is_empty() and journey.prior_recording().is_empty() and not journey.has_draft()


# Runs ----------------------------------------------------------------------

## A slipped turn as a run keeps it: its recording, the checkpoint it was
## played from, its memory ({} on a first turn) and, under open turns, the
## turns under that memory (`chain`, kept only when there are any, so a
## two-turn slip keeps its three fields).
static func kept_slip(recording: Dictionary, checkpoint: Dictionary, prior: Dictionary, chain: Array = []) -> Dictionary:
	var kept := {"recording": recording.duplicate(true), "checkpoint": checkpoint.duplicate(true), "prior": prior.duplicate(true)}
	if not chain.is_empty() and not prior.is_empty(): kept[CHAIN] = chain.duplicate(true)
	return kept

## Whether a slip's fields beside recording, checkpoint and prior are its own:
## none, or a chain of turns (OpenTurns.turns_valid).
static func slip_fields_valid(slip: Dictionary) -> bool:
	return slip.size() == 3 + int(slip.has(CHAIN)) and (not slip.has(CHAIN) or OpenTurns.turns_valid(slip[CHAIN]))

## A run as kept: {id, mode, kind, reason, by ("you", "friend" or "" when
## finished), friend (their name then), chapter_key, stage_index, role, at,
## room_id, pairs (the stages done before, solo: {a, b}, or with their passes
## under open turns), slip ({} or kept_slip())}, and friend_id (their player
## id) when the room had a friend, so screens name them as they are called now
## (hard_mode_view.gd).
static func run_record(chapter_key: String, mode: String, kind: String, reason: String, by: String, stage_index: int, role: String, pairs: Array, slip: Dictionary, friend: String = "", room_id: String = "", friend_id: String = "") -> Dictionary:
	var at := int(Time.get_unix_time_from_system())
	var record := {"id": "", "mode": mode, "kind": kind, "reason": reason, "by": by, "friend": friend.left(64), "chapter_key": chapter_key,
		"stage_index": stage_index, "role": role, "at": at, "room_id": room_id, "pairs": pairs.duplicate(true), "slip": slip.duplicate(true)}
	if _player_id(friend_id): record.friend_id = friend_id
	# A finished run is the same run whenever its card shows again; each
	# failure is its own, even two in the same second.
	var hashes: Array = []
	for pair: Variant in pairs: hashes.append(str(pair.get("b", {}).get("recording_hash", "")) if pair is Dictionary else "")
	var nonce := Crypto.new().generate_random_bytes(8).hex_encode() if kind == FAILED else ""
	record.id = JSON.stringify([chapter_key, mode, kind, nonce, stage_index, role, room_id, str(slip.get("recording", {}).get("recording_hash", "")), hashes]).sha256_text().left(32)
	return record

## Keeps a run on a worker (save_run), so the frame that shows a slip never
## parses or writes a run file. Runs kept this way are on disk once
## wait_writes() returns.
static func keep_run(record: Dictionary) -> void:
	_settle_writes(false)
	if not valid_run(record) or not watchable(record): return
	_tasks.append(WorkerThreadPool.add_task(Callable(LazyScripts.fetch("res://services/hard_mode.gd"), "save_run").bind(record.duplicate(true)), false, "Keep a hard run"))

## Waits for every run keep_run() is still writing.
static func wait_writes() -> void:
	_settle_writes(true)

static func _settle_writes(all: bool) -> void:
	var waiting: Array[int] = []
	for task: int in _tasks:
		if all or WorkerThreadPool.is_task_completed(task): WorkerThreadPool.wait_for_task_completion(task)
		else: waiting.append(task)
	_tasks = waiting

## Keeps a run: the newest MAX_FAILED failed runs per mode, the newest
## finished solo run, and never more than MAX_RUNS_BYTES (oldest go first).
## A run with nothing to watch is not kept, and a run already kept (its id)
## is not added twice. True when it is on disk. Safe on a worker.
static func save_run(record: Dictionary) -> bool:
	if not valid_run(record) or not watchable(record): return false
	var chapter_key := str(record.chapter_key)
	var target := runs_path(chapter_key)
	if target.is_empty(): return false
	_files.lock()
	var kept: Array = _read_runs(chapter_key)
	var known := kept.any(func(item: Dictionary) -> bool: return item.id == record.id)
	var saved := known
	if not known:
		kept.append(record.duplicate(true))
		kept = _bounded(kept)
		while not kept.is_empty() and _runs_text(chapter_key, kept).to_utf8_buffer().size() > MAX_RUNS_BYTES: kept.remove_at(0)
		saved = not kept.is_empty() and AtomicFile.write_text(target, _runs_text(chapter_key, kept), true)
	# The index follows the file, also when an earlier write left it behind.
	if saved: _write_index(chapter_key, kept)
	_files.unlock()
	return saved

## The chapter's kept runs, oldest first, with their recordings. A damaged
## file reads as none.
static func runs(chapter_key: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	_files.lock()
	result.assign(_read_runs(chapter_key))
	_files.unlock()
	return result

## One kept run with its recordings, to watch it; {} when it is gone.
static func kept_run(chapter_key: String, id: String) -> Dictionary:
	for item: Dictionary in runs(chapter_key):
		if item.id == id: return item
	return {}

## Every kept run's summary (summary()), newest first, from the small index:
## no run file is read. An index that is missing or damaged is built again
## from the run files once.
static func summaries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	_files.lock()
	var index: Variant = _read_index()
	if index == null:
		index = {}
		for key: String in Registry.keys():
			if not eligible(key): continue
			var kept := _read_runs(key)
			if not kept.is_empty(): index[key] = _summaries(kept)
		if not index.is_empty(): AtomicFile.write_text(INDEX_PATH, JSON.stringify({"schema_version": VERSION, "chapters": index}, "", false), true)
	_files.unlock()
	for key: String in index:
		if eligible(key): result.append_array(index[key])
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.at) > int(b.at) or (int(a.at) == int(b.at) and str(a.id) > str(b.id)))
	return result

## A run without its recordings, for a Replays row: its fields but pairs and
## slip, and "parts", the number of turns pairs a watch plays (watch_pairs).
static func summary(run: Dictionary) -> Dictionary:
	var item := run.duplicate()
	item.erase("pairs")
	item.erase("slip")
	item.parts = run.pairs.size() + int(not run.slip.is_empty())
	return item

static func _summaries(kept: Array) -> Array:
	var rows: Array = []
	for item: Dictionary in kept: rows.append(summary(item))
	return rows

## Whether a run has anything to watch.
static func watchable(record: Dictionary) -> bool:
	return not record.get("pairs", []).is_empty() or not record.get("slip", {}).is_empty()

static func _read_runs(chapter_key: String) -> Array:
	var target := runs_path(chapter_key)
	if target.is_empty(): return []
	# Each candidate is parsed once: the check keeps what it parsed.
	var parsed: Array = []
	AtomicFile.read_text(target, func(value: String) -> bool:
		var runs_read: Variant = _parse_runs(value, chapter_key)
		if runs_read != null: parsed.append(runs_read)
		return runs_read != null)
	return parsed[0] if not parsed.is_empty() else []

static func _read_index() -> Variant:
	var parsed: Array = []
	AtomicFile.read_text(INDEX_PATH, func(value: String) -> bool:
		var index: Variant = _parse_index(value)
		if index != null: parsed.append(index)
		return index != null)
	return parsed[0] if not parsed.is_empty() else null

static func _write_index(chapter_key: String, kept: Array) -> void:
	var index: Variant = _read_index()
	var chapters: Dictionary = index if index != null else {}
	chapters[chapter_key] = _summaries(kept)
	var text := JSON.stringify({"schema_version": VERSION, "chapters": chapters}, "", false)
	if text.length() <= MAX_INDEX_BYTES: AtomicFile.write_text(INDEX_PATH, text, true)
	# Too big to grow: the index goes, and the next read builds it again.
	else: AtomicFile.remove(INDEX_PATH)

static func _parse_index(text: String) -> Variant:
	if text.is_empty() or text.length() > MAX_INDEX_BYTES: return null
	var parser := JSON.new()
	if parser.parse(text) != OK: return null
	var value: Variant = parser.data
	if not value is Dictionary or not Typed.equal(value.get("schema_version"), VERSION) or not value.get("chapters") is Dictionary: return null
	var chapters := {}
	for key: Variant in value.chapters:
		var list: Variant = value.chapters[key]
		if not key is String or not list is Array: return null
		var rows: Array = []
		for item: Variant in list:
			if not item is Dictionary or not item.get("parts") is float or int(item.parts) < 1 or int(item.parts) > MAX_STAGES + 1: return null
			var whole: Dictionary = item.duplicate()
			whole.erase("parts")
			whole.pairs = []
			whole.slip = {}
			if not valid_run(whole) or whole.chapter_key != key: return null
			var row := _whole_numbers(item)
			row.parts = int(item.parts)
			rows.append(row)
		chapters[key] = rows
	return chapters

static func _bounded(kept: Array) -> Array:
	var counts := {}
	var result: Array = []
	for index in range(kept.size() - 1, -1, -1):
		var run: Dictionary = kept[index]
		var bucket := str(run.mode) + ":" + str(run.kind)
		var limit := MAX_FAILED if run.kind == FAILED else (1 if run.mode == SOLO else 0)
		counts[bucket] = int(counts.get(bucket, 0)) + 1
		if counts[bucket] <= limit: result.push_front(run)
	return result

static func _runs_text(chapter_key: String, kept: Array) -> String:
	return JSON.stringify({"schema_version": VERSION, "chapter_key": chapter_key, "runs": kept}, "", false)

static func _parse_runs(text: String, chapter_key: String) -> Variant:
	if text.is_empty() or text.length() > MAX_RUNS_BYTES: return null
	var parser := JSON.new()
	if parser.parse(text) != OK: return null
	var value: Variant = parser.data
	if not value is Dictionary or not Typed.equal(value.get("schema_version"), VERSION) or not Typed.equal(value.get("chapter_key"), chapter_key) or not value.get("runs") is Array: return null
	var kept: Array = []
	for run: Variant in value.runs:
		if run is Dictionary and valid_run(run) and run.chapter_key == chapter_key: kept.append(_whole_numbers(run))
	return kept

## The shape every kept run has. Recordings and checkpoints are checked again
## by the chapter screen's own replay when one is watched.
static func valid_run(run: Dictionary) -> bool:
	if run.size() != 13 + int(run.has("friend_id")) or (run.has("friend_id") and not _player_id(run.friend_id)) or not run.get("id") is String or run.id.is_empty() or run.id.length() > 64: return false
	if run.get("mode") not in MODES or run.get("kind") not in [FAILED, COMPLETE] or not run.get("chapter_key") is String or run.chapter_key.is_empty(): return false
	if run.kind == FAILED and (run.get("reason") not in REASONS or run.get("by") not in ["you", "friend"]): return false
	if run.kind == COMPLETE and (not Typed.equal(run.get("reason"), "") or not Typed.equal(run.get("by"), "")): return false
	if not run.get("friend") is String or run.friend.length() > 64 or not run.get("room_id") is String or run.room_id.length() > 22: return false
	if not Typed.whole_number(run.get("stage_index")) or int(run.stage_index) < 0 or int(run.stage_index) > MAX_STAGES or run.get("role") not in ["a", "b", ""] or not Typed.whole_number(run.get("at")): return false
	if not run.get("pairs") is Array or run.pairs.size() > MAX_STAGES or not run.get("slip") is Dictionary: return false
	for pair: Variant in run.pairs:
		if not OpenTurns.record_valid(pair): return false
	var slip: Dictionary = run.slip
	return slip.is_empty() or (slip_fields_valid(slip) and slip.get("recording") is Dictionary and not slip.recording.is_empty() and slip.get("checkpoint") is Dictionary and not slip.checkpoint.is_empty() and slip.get("prior") is Dictionary and (not slip.has(CHAIN) or not slip.prior.is_empty()))

static func _player_id(value: Variant) -> bool:
	return Typed.valid_id(value)

static func _whole_numbers(run: Dictionary) -> Dictionary:
	var copy := run.duplicate(true)
	copy.stage_index = int(copy.stage_index)
	copy.at = int(copy.at)
	return copy


# Opening a chapter in hard mode ----------------------------------------------

## Main hands the next chapter scene a hard open just before it changes to
## it: {"chapter_key", "kind": "play"} for a solo hard run, or "watch" with
## {"run"} for a kept run. The scene claims it once in _ready.
static func hand_over(request: Dictionary) -> void:
	_launch = request.duplicate(true)

## The hand-off for this chapter, once; {} for any other open. A hand-off for
## another chapter is dropped, so it can never reach a later open.
static func claim(chapter_key: String) -> Dictionary:
	var request := _launch
	_launch = {}
	return request if Typed.equal(request.get("chapter_key"), chapter_key) else {}

## An open that never reached its scene.
static func drop() -> void:
	_launch = {}

## What a watch shows, as the chapter screen's replay collection: the stages
## done before the slip, then the slip itself from its own checkpoint, beside
## its memory ({"a", "b", "start"}). Under open turns a slip over a pass plays
## over every turn before it, as a stage's passes do ({"a", "passes", "b",
## "start"}: OpenTurns.pair_turns).
static func watch_pairs(run: Dictionary) -> Array:
	var pairs: Array = run.get("pairs", []).duplicate(true)
	var slip: Dictionary = run.get("slip", {})
	if slip.is_empty(): return pairs
	var turns: Array = slip.get(CHAIN, []) + [slip.prior]
	var part := {"a": turns[0].duplicate(true), "b": slip.recording.duplicate(true), "start": slip.checkpoint.duplicate(true)}
	if turns.size() > 1: part.passes = turns.slice(1).duplicate(true)
	pairs.append(part)
	return pairs
