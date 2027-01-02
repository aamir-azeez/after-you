extends RefCounted
## A solo run waiting in a chapter's journal: the Chapters page's strip for the
## mode the Hard chip is not on (presentation/world_picker.gd). A light read of
## the saved journal, never its replay checks: it only counts the stages kept
## and says whether a turn or a draft is under way.
##
## A normal run's journal is the chapter's local_path; a solo Hard run's is
## HardMode.journal_path (services/hard_mode.gd).
const AtomicFile = preload("res://services/atomic_file.gd")
const Registry = preload("res://services/chapter_registry.gd")
const HardMode = preload("res://services/hard_mode.gd")
const NORMAL := "normal"
const HARD := "hard"
## The biggest journal read (the journey's own cap, relay_journey.gd MAX_SAVE_BYTES).
const MAX_BYTES := 3670016
## What each journal held when last parsed, "nothing waiting" included, by its
## path: {"stamp": [time, size, stages], "stage"} (stage 0 for none). Kept in a
## small file, so a journal is parsed again only once it has changed.
const KEPT_PATH := "user://solo-waiting.json"

static var _kept_path := KEPT_PATH
static var _kept: Variant = null
## Journals parsed so far (tests).
static var parses := 0

## Tests use their own file.
static func use_path(path: String) -> void:
	_kept_path = path
	_kept = null

## {"mode", "stage", "stages"} for `chapter_key`'s run waiting in `mode` (NORMAL or HARD),
## the stage being played counted from 1; {} when there is none (no journal, nothing
## started, or every stage done).
static func waiting(chapter_key: String, mode: String) -> Dictionary:
	return in_journal(_path(chapter_key, mode), int(Registry.descriptor(chapter_key).get("stage_count", 0)), mode)

## The run touched last among `keys` in `mode`: {"key", "stage", "stages"}, or {}
## for none. Journals are read newest first and only until one is waiting; one
## unchanged since it was read is not read again.
static func newest(keys: Array, mode: String) -> Dictionary:
	var found: Array[Dictionary] = []
	for key: String in keys:
		var version := version_of_run(key, mode)
		var journal := _first(_path(version, mode))
		if not journal.is_empty(): found.append({"at": FileAccess.get_modified_time(journal), "key": key, "version": version})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at > b.at)
	for entry: Dictionary in found:
		var run := waiting(entry.version, mode)
		if not run.is_empty(): return {"key": entry.key, "stage": run.stage, "stages": run.stages}
	return {}

## The first copy of a journal on disk, or "".
static func _first(path: String) -> String:
	for candidate: String in AtomicFile.read_candidates(path):
		if FileAccess.file_exists(candidate): return candidate
	return ""

## The version of an offered chapter its card opens in `mode`: an earlier one whose
## run is still waiting there, while the offered one has never been started, so a
## new version never costs a player the stages of a run under way; else `chapter_key`.
static func version_of_run(chapter_key: String, mode: String) -> String:
	for earlier: String in Registry.keys():
		if earlier == chapter_key or Registry.latest_key(earlier) != chapter_key: continue
		if not AtomicFile.read_candidates(_path(chapter_key, mode)).any(FileAccess.file_exists) and not waiting(earlier, mode).is_empty(): return earlier
	return chapter_key

static func _path(chapter_key: String, mode: String) -> String:
	return HardMode.journal_path(chapter_key) if mode == HARD else Registry.local_path(chapter_key)

## The same read from a journal file's path, for a given stage count.
static func in_journal(path: String, stages: int, mode: String) -> Dictionary:
	if path.is_empty() or stages <= 0: return {}
	var journal := _first(path)
	if journal.is_empty(): return {}
	var file := FileAccess.open(journal, FileAccess.READ)
	if file == null: return {}
	var stamp := "%d %d %d" % [FileAccess.get_modified_time(journal), file.get_length(), stages]
	file.close()
	var kept := _all()
	var held: Variant = kept.get(path)
	if not held is Dictionary or held.get("stamp") != stamp:
		held = {"stamp": stamp, "stage": _stage(path, stages)}
		kept[path] = held
		AtomicFile.write_text(_kept_path, JSON.stringify(kept))
	var stage := int(held.get("stage", 0))
	return {} if stage <= 0 else {"mode": mode, "stage": stage, "stages": stages}

static func _all() -> Dictionary:
	if _kept == null:
		var parsed: Variant = AtomicFile.read_json(_kept_path, func(value: Variant) -> bool: return value is Dictionary)
		_kept = parsed if parsed is Dictionary else {}
	return _kept

## Whether the journal at `path` holds a run under way of a level of `stages` stages. Read whole, nothing kept.
static func under_way(path: String, stages: int) -> bool:
	return not _first(path).is_empty() and _stage(path, stages) > 0

## The stage waiting in the journal, read whole, or 0.
static func _stage(path: String, stages: int) -> int:
	parses += 1
	var relay := _relay(path)
	if relay.is_empty(): return 0
	var pairs: Variant = relay.get("pairs")
	if not pairs is Array or pairs.size() >= stages: return 0
	var started: bool = pairs.size() > 0 or _filled(relay.get("a")) or _filled(relay.get("draft"))
	return pairs.size() + 1 if started else 0

static func _filled(value: Variant) -> bool:
	return value is Dictionary and not value.is_empty()

## The journal's "relay" state from the first readable copy, or {}.
static func _relay(path: String) -> Dictionary:
	for candidate: String in AtomicFile.read_candidates(path):
		if not FileAccess.file_exists(candidate): continue
		var file := FileAccess.open(candidate, FileAccess.READ)
		if file == null: continue
		var big := file.get_length() > MAX_BYTES
		var text := "" if big else file.get_as_text()
		file.close()
		if big or text.is_empty(): continue
		var json := JSON.new()
		if json.parse(text) == OK and json.data is Dictionary and json.data.get("relay") is Dictionary: return json.data.relay
	return {}
