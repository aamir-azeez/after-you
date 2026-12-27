extends RefCounted
## The best solo times, kept on this phone only: never sent, never on a
## leaderboard or profile, and in no cloud save or backup list (services/backup_plan.gd).
## Only presentation/finish_time_line.gd reads or writes them, Play Solo's page's included
## (tests/test_shared_paths.gd holds that).
##
## One entry per chapter version (its board key), stage or whole chapter, and
## difficulty: {ticks, run, before}. `run` names the turns that set the best and
## `before` is the best they beat (0 for none), so their card reads the same when
## it is drawn again. Room runs are kept apart (services/leaderboard_runs.gd).
## A file or entry that cannot be read reads as no best.
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")
const PATH := "user://solo-bests.json"
const VERSION := 1

static var _path := PATH

## Tests use their own file.
static func use_path(path: String) -> void:
	_path = path

static func slot(board: String, stage: int, hard: bool) -> String:
	return "%s|%s|%s" % [board, "all" if stage < 0 else str(stage), "hard" if hard else "normal"]

## Counts a finished run of `ticks` played as `run` in `key` (slot()), and
## returns the best it is compared with, in ticks, or 0 for none.
static func note(key: String, run: String, ticks: int) -> int:
	if ticks <= 0 or run.is_empty(): return 0
	var bests := _load()
	var held: Dictionary = bests.get(key, {})
	if held.get("run", "") == run: return int(held.before)
	var earlier := int(held.get("ticks", 0))
	if earlier == 0 or ticks < earlier:
		bests[key] = {"ticks": ticks, "run": run, "before": earlier}
		AtomicFile.write_text(_path, JSON.stringify({"schema_version": VERSION, "bests": bests}))
	return earlier

## Every best held, {slot(): {ticks, run, before}}, read once for a page of them.
static func all() -> Dictionary:
	return _load()

## Read on every call: finish cards and Play Solo's page are the readers.
static func _load() -> Dictionary:
	var parsed: Variant = AtomicFile.read_json(_path, func(value: Variant) -> bool:
		return value is Dictionary and Typed.equal(value.get("schema_version"), VERSION) and value.get("bests") is Dictionary)
	var bests: Dictionary = {}
	if not parsed is Dictionary: return bests
	for key: Variant in parsed.bests:
		var entry: Variant = parsed.bests[key]
		if not key is String or not entry is Dictionary or not entry.get("run") is String: continue
		if not Typed.whole_number(entry.get("ticks")) or not Typed.whole_number(entry.get("before")): continue
		var ticks := int(entry.ticks)
		var before := int(entry.before)
		if ticks <= 0 or before < 0 or (before > 0 and before <= ticks): continue
		bests[key] = {"ticks": ticks, "run": entry.run, "before": before}
	return bests
