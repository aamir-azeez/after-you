extends RefCounted
## The Full Journey card's rows: every offered Full Journey chapter, keyed by level id, in the
## order every chapter list gives them. A new one shows up by itself.
const Chapters = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")

static func keys() -> Array[String]:
	var result: Array[String] = []
	for key: String in _chapter_keys(): result.append(key.get_slice("@", 0))
	return result

static func entry(level: String) -> Dictionary:
	for key: String in _chapter_keys():
		if key.get_slice("@", 0) != level: continue
		var known := Chapters.descriptor(key)
		var data := Index.data(key)
		return {"key": level, "title": known.title, "stages": known.stage_count, "together": Chapters.is_cooperative(key),
			"texture": data.store_picture if not data.store_picture.is_empty() else data.thumbnail}
	return {}

static func _chapter_keys() -> Array:
	return Chapters.offered_keys().filter(func(key: String) -> bool: return Chapters.descriptor(key).premium)
