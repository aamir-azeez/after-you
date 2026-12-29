extends RefCounted
## The two Wardrobe pages a brand new player starts on (presentation/first_wardrobe.gd) and the Wardrobe's Talk tab,
## which asks the same question again later. Pure: what the main save keeps under SAVE_KEY, and the words, read from the
## story's talk file for the Wardrobe (content/talk/wardrobe.json, written into a build beside the levels' own). Without the
## story (content/chapters/index.gd story_on()) or without the words there is neither the pages nor the tab.
##   no value   the question's page comes next
##   BACK       the question is answered: the page with the thing for the pip's back
##   DONE       left, by Done or by Back from the first page
const SAVE_KEY := "first_wardrobe"
const BACK := "back"
const DONE := "done"
const KEY := "wardrobe"
const ChapterIndex = preload("res://content/chapters/index.gd")
const TalkScript = preload("res://services/talk_script.gd")
const TalkActions = preload("res://services/talk_actions.gd")
const Personality = preload("res://services/personality.gd")
const ASK := "wardrobe_open"
const BACK_ASK := "wardrobe_back"
const WORN := "wardrobe_first_item_tried"
static var _read := {}
static var _from := ""

## Whether a player the first opening is running for still has the pages to see (`data`: the main save's).
static func due(data: Dictionary) -> bool:
	return str(data.get(SAVE_KEY, "")) != DONE and offered()

## Whether this build has the pages and the tab.
static func offered() -> bool:
	return ChapterIndex.story_on() and not words().is_empty()

## {"hello": [line], "ask": line, "answers": [four, in Personality.LIST's order], "back": line, "worn": line, "sounds"},
## a line being {"text", "mood"} with its action tags taken out; {} when the file is missing or short of any of them.
static func words() -> Dictionary:
	var path := TalkScript.path(KEY)
	if path == _from and not _read.is_empty(): return _read
	_from = path
	_read = parse(TalkScript.read(path))
	return _read

static func parse(level: Dictionary) -> Dictionary:
	var scenes := {}
	for scene: Dictionary in level.get("scenes", []): scenes[str(scene.get("trigger", ""))] = scene.get("lines", [])
	var said: Array = []
	var answers: Array = []
	for line: Dictionary in scenes.get(ASK, []):
		if line.has("choice"):
			for option: Dictionary in line.get("options", []): answers.append(str(option.get("text", "")))
			break
		said.append_array(_pages(line))
	var back := _pages((scenes.get(BACK_ASK, [{}]) as Array).front())
	var worn := _pages((scenes.get(WORN, [{}]) as Array).front())
	if said.is_empty() or answers.size() != Personality.LIST.size() or back.is_empty() or worn.is_empty(): return {}
	return {"hello": said.slice(0, -1), "ask": said.back(), "answers": answers, "back": back[0], "worn": worn[0], "sounds": level.get("sounds", {})}

static func _pages(line: Dictionary) -> Array:
	var text: Variant = line.get("text", [])
	var result: Array = []
	for page: Variant in (text if text is Array else [text]):
		var plain: String = TalkActions.take(str(page)).text
		if not plain.is_empty(): result.append({"text": plain, "mood": str(line.get("mood", "normal"))})
	return result
