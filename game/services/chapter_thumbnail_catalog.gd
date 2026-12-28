extends RefCounted
## Bundled static gameplay images for every selectable chapter.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const ChapterRegistry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")

const SLEEPING_LIGHTHOUSE := "sleeping-lighthouse"
## Images for entries that are not registered chapters. A registered chapter
## names its image in its descriptor ("thumbnail").
const OTHER_THUMBNAILS := {
	"sleeping-lighthouse": "res://assets/paid_levels/sleeping-lighthouse.png",
}

static func keys() -> Array[String]:
	var result: Array[String] = []
	result.append(ChapterRegistry.FIRST_STEPS)
	result.append(SLEEPING_LIGHTHOUSE)
	result.append(ChapterRegistry.RELAY)
	for key: String in ChapterRegistry.keys():
		if key not in result:
			result.append(key)
	return result

static func path(key: String) -> String:
	var chapter := Index.data(key)
	return str(chapter.thumbnail) if not chapter.is_empty() else str(OTHER_THUMBNAILS.get(key, ""))

## A stage's own small picture, kept by level and stage id so every version
## of a level shares them; a stage without one shows its level's small picture.
const STAGE_PICTURES := "res://assets/stage_pictures/%s.%s.webp"
static func stage_path(key: String, stage_id: String) -> String:
	var own := STAGE_PICTURES % [key.get_slice("@", 0), stage_id]
	return own if ResourceLoader.exists(own) else small_path(key)

## The stage's picture drawn large (the Replays page); without one, the level's big picture.
## A level's first is the largest: a run of one stage, which shows it alone across the card, is nearly always that one.
const LARGE_STAGE_PICTURES := "res://assets/stage_pictures/large/%s.%s.webp"
static func large_stage_path(key: String, stage_id: String) -> String:
	var own := LARGE_STAGE_PICTURES % [key.get_slice("@", 0), stage_id]
	return own if ResourceLoader.exists(own) else path(key)

## The small copy a replay's row draws, corners already round
## (scripts/chapter_small_pictures.py makes it beside the big one).
static func small_path(key: String) -> String:
	return _copy(key, "small", "png")

## The middle-sized copy a level's tile on the picker draws (the same script).
static func tile_path(key: String) -> String:
	return _copy(key, "tile", "webp")

static func _copy(key: String, folder: String, extension: String) -> String:
	var big := path(key)
	return "" if big.is_empty() else big.get_base_dir().path_join(folder).path_join(big.get_file().get_basename() + "." + extension)

## Whether key has a bundled picture, without loading it.
static func has_picture(key: String) -> bool:
	var resource_path := path(key)
	return not resource_path.is_empty() and ResourceLoader.exists(resource_path)

static func texture(key: String) -> Texture2D:
	if not has_picture(key):
		return null
	return LazyScripts.fetch(path(key)) as Texture2D

static func entry(key: String) -> Dictionary:
	var resource_path := path(key)
	if resource_path.is_empty():
		return {}
	return {"key": key, "texture": resource_path}
