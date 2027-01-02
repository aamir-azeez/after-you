extends RefCounted
## What a room on a level version that is no longer in the game (Registry.retired_key) still gives the player: the
## chapter it opened and, when finished, the clear that unlocks the next chapter. A retired room leaves every list and
## cache (0.9.1), so each place that drops one notes it here first, by level and never by version. The room hub's
## known_rooms() adds these back, so removing a room never takes an unlock away.
const AtomicFile = preload("res://services/atomic_file.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const PATH := "user://retired-room-marks.json"

static var _noted: Dictionary = {}

## Remembers that `owner` was in a room of `chapter_key`'s level, `finished` when it was cleared together.
static func note(owner: String, chapter_key: String, finished: bool) -> void:
	if owner.is_empty() or not chapter_key.contains("@"): return
	var level := chapter_key.get_slice("@", 0)
	var memo := "%s|%s|%s" % [owner, level, finished]
	if _noted.has(memo): return
	var all := _all()
	var mine: Dictionary = all.get(owner, {}) if all.get(owner) is Dictionary else {}
	var kept := {"chapters": _list(mine.get("chapters")), "finished": _list(mine.get("finished"))}
	var field := "finished" if finished else "chapters"
	if finished and level not in kept.chapters: kept.chapters.append(level)
	if level not in kept[field]: kept[field].append(level)
	all[owner] = kept
	if AtomicFile.write_text(PATH, JSON.stringify(all)): _noted[memo] = true

## {"chapters": chapter keys, "finished": chapter keys} for the room hub's known_rooms(), as registered keys.
static func marks(owner: String) -> Dictionary:
	var mine: Variant = _all().get(owner)
	var result := {"chapters": [], "finished": []}
	if not mine is Dictionary: return result
	for field: String in result:
		for level: Variant in _list(mine.get(field)):
			if Index.replaced().has(str(level)):
				# The unlocks know a level that is gone by its own id, whether or not the one in its place is out yet.
				result[field].append("%s@0" % level)
				continue
			for key: String in Registry.keys():
				if key.get_slice("@", 0) == str(level):
					result[field].append(key)
					break
	return result

static func _list(value: Variant) -> Array:
	var result: Array = []
	if value is Array:
		for item: Variant in value:
			if item is String and not item.is_empty() and item not in result: result.append(item)
	return result

static func _all() -> Dictionary:
	var parsed: Variant = AtomicFile.read_json(PATH, func(value: Variant) -> bool: return value is Dictionary)
	return parsed if parsed is Dictionary else {}
