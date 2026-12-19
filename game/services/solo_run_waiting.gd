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

## {"mode", "stage", "stages"} for `chapter_key`'s run waiting in `mode` (NORMAL or HARD),
## the stage being played counted from 1; {} when there is none (no journal, nothing
## started, or every stage done).
static func waiting(chapter_key: String, mode: String) -> Dictionary:
	var path := HardMode.journal_path(chapter_key) if mode == HARD else str(Registry.descriptor(chapter_key).get("local_path", ""))
	return in_journal(path, int(Registry.descriptor(chapter_key).get("stage_count", 0)), mode)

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
