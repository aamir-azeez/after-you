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

## Journals newest() has read, by path, with the file's time and size then.
static var _read: Dictionary = {}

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
		for candidate: String in AtomicFile.read_candidates(_path(version, mode)):
			if not FileAccess.file_exists(candidate): continue
			found.append({"at": FileAccess.get_modified_time(candidate), "key": key, "version": version, "file": candidate})
			break
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at > b.at)
	for journal: Dictionary in found:
		var file := FileAccess.open(journal.file, FileAccess.READ)
		if file == null: continue
		var stamp := [journal.at, file.get_length()]
		file.close()
		var held: Dictionary = _read.get(journal.file, {})
		if held.get("stamp") != stamp:
			held = {"stamp": stamp, "run": waiting(journal.version, mode)}
			_read[journal.file] = held
		var run: Dictionary = held.run
		if not run.is_empty(): return {"key": journal.key, "stage": run.stage, "stages": run.stages}
	return {}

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
	var relay := _relay(path)
	if relay.is_empty(): return {}
	var pairs: Variant = relay.get("pairs")
	if not pairs is Array or pairs.size() >= stages: return {}
	var started: bool = pairs.size() > 0 or _filled(relay.get("a")) or _filled(relay.get("draft"))
	return {"mode": mode, "stage": pairs.size() + 1, "stages": stages} if started else {}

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
