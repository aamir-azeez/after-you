extends RefCounted
## Words for the levels' talks where this copy of the game has none (they are private): one or two lines for each talk a level's
## story has a place or a picture for, the marks it goes by, with whatever its place counts on: an answer that leaves, the lines a hook brings.
const TalkScript = preload("res://services/talk_script.gd")
const Dressing = preload("res://content/dressing/catalog.gd")
const LINE := {"speaker": "elder", "mood": "normal", "text": ["Hello."]}

## Writes `key`'s into `folder` (ends in "/") and has the game read its words there. `lines` {talk's id: its lines} stand in place
## of the made ones.
static func write(key: String, folder: String, lines: Dictionary = {}) -> void:
	TalkScript.folder = folder
	var story: Dictionary = Dressing.STORIES[key]
	var scenes: Array = _ids(story).map(func(id: String) -> Dictionary: return {"trigger": id, "lines": lines.get(id, _lines(id, story))})
	var file := FileAccess.open(TalkScript.path(key), FileAccess.WRITE)
	file.store_string(JSON.stringify({"scenes": scenes}))
	file.close()

## Every talk the story knows of, those that are a part of the opening or closing one right behind it.
static func _ids(story: Dictionary) -> Array:
	var ids: Array = ["open", "done"]
	for id: String in story.get("places", {}).keys() + story.get("pictures", {}).keys():
		if id not in ids: ids.append(id)
	var part_of := func(talk: String) -> Array: return ids.filter(func(id: String) -> bool: return id != talk and _cue(id, story).get("talk", id) == talk)
	var first: Array = ["open"] + part_of.call("open")
	var last: Array = ["done"] + part_of.call("done")
	return first + ids.filter(func(id: String) -> bool: return id not in first and id not in last) + last

static func _cue(id: String, story: Dictionary) -> Dictionary:
	return TalkScript.cue(id).merged(story.get("places", {}).get(id, {}), true)

static func _lines(id: String, story: Dictionary) -> Array:
	var cue := _cue(id, story)
	var line := LINE.merged({"place": "panel" if story.get("pictures", {}).has(id) or str(cue.on) in TalkScript.HELD else "bubble"})
	var made: Array = []
	for _line in maxi(1, int(cue.get("hook_to", 0))): made.append(line)
	# What the story goes by a mark for: that picture, or a line for what comes at one.
	for look: Dictionary in story.get("pictures", {}).get(id, []):
		if look.has("mark"): made.append({"picture": "", "mark": look.mark})
		elif look.get("at") is String: made.append(line.merged({"mark": look.at}))
	if cue.has("leaves"): made.append({"choice": "orange", "options": range(int(cue.leaves) + 1).map(func(at: int) -> Dictionary: return {"text": "Answer %d." % at})})
	return made
