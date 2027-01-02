extends RefCounted
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Typed = preload("res://services/typed_values.gd")
## Public, authored keepsake identities. No room, player or friend information.
## A registered chapter lists its places in its descriptor ("keepsakes", in
## content/chapters/); this file works out the browse order.
const Index = preload("res://content/chapters/index.gd")
## Browse order (Index.shown_keys()). An unreleased chapter (released: false) is not on Home: it has no places there yet.
static var CHAPTERS: Array = _chapters()
## Every version whose saves earn those places: CHAPTERS and each earlier version one of them took over from.
static var SOURCES: Array = _sources()
## Places of the earlier islands, which are no longer in the game: a ledger
## that earned them keeps them as saved, and they are never shown or counted.
const RETIRED_PREFIX := "earlier/"
const RETIRED_PLACES := 8
## [chapter key, stage id, title] per place, in browse order.
static var ROWS: Array = _rows()

static func _chapters() -> Array:
	var result: Array = []
	for key: String in Index.shown_keys():
		if not Index.data(key).released: continue
		result.append(key)
	result.make_read_only()
	return result

static func _sources() -> Array:
	var result: Array = Index.shown_keys().filter(func(key: String) -> bool: return Index.newest(key) in CHAPTERS)
	result.make_read_only()
	return result

static func _rows() -> Array:
	var result: Array = []
	for key: String in CHAPTERS:
		for place: Dictionary in Index.data(key).keepsakes: result.append([key, place.stage_id, place.title])
	for row: Array in result: row.make_read_only()
	result.make_read_only()
	return result

static func all() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for row: Array in ROWS:
		var family := str(row[0]).get_slice("@", 0)
		result.append({"id": family + "/" + str(row[1]), "title": row[2], "family": family,
			"chapter_key": row[0], "stage_id": row[1]})
	return result

## Collectable variants: every place solo and together.
## `free_only` (a build that sells nothing) counts the free places alone.
static func variant_total(free_only: bool = false) -> int:
	var total := 0
	for item: Dictionary in all():
		if free_only and paid(item): continue
		total += 2
	return total

## Earned variants in descriptors carrying solo/friend marks; `free_only` as above.
static func variant_count(earned: Array, free_only: bool = false) -> int:
	var count := 0
	for item: Variant in earned:
		if not item is Dictionary: continue
		var place := by_id(str(item.get("id", "")))
		if place.is_empty() or (free_only and paid(place)): continue
		if Typed.equal(item.get("solo", false), true): count += 1
		if Typed.equal(item.get("friend", false), true): count += 1
	return count

## Whether a place is paid content: a place of a premium chapter (its registry descriptor).
static func paid(item: Dictionary) -> bool:
	return item.chapter_key in _paid_chapters()

## Premium chapter keys of CHAPTERS, worked out on first ask and kept: descriptors
## digest whole definitions. The registry is loaded, not preloaded: its worlds preload this file.
static var _paid_keys: Array = []
static var _paid_known := false

static func _paid_chapters() -> Array:
	if _paid_known: return _paid_keys
	var registry: GDScript = LazyScripts.fetch("res://services/chapter_registry.gd")
	var result: Array = []
	for key: String in CHAPTERS:
		if bool(registry.descriptor(key).get("premium", false)): result.append(key)
	_paid_keys = result
	_paid_known = true
	return _paid_keys

## The ledger's places of a level that is gone (a descriptor's "replaces"), in stage order: kept as saved and never
## shown as places, but the keepsake in its place still counts them (home_keepsake_states.gd gone_marks()).
static func gone_places(level: String) -> Array[String]:
	var result: Array[String] = []
	for stage: String in Index.replaced().get(level, {}).get("stages", []): result.append(level + "/" + stage)
	return result

## Every place a ledger may hold that is not shown, {place id: level id}.
static var GONE: Dictionary = _gone()

static func _gone() -> Dictionary:
	var result: Dictionary = {}
	for level: String in Index.replaced():
		for id: String in gone_places(level): result[id] = level
	result.make_read_only()
	return result

## Whether a saved mark is one this build keeps: a place, or one of a level that is gone.
static func known(id: String) -> bool:
	return GONE.has(id) or not by_id(id).is_empty()

## The most marks a ledger can hold.
static func most_marks() -> int:
	return ROWS.size() + GONE.size() + RETIRED_PLACES

static func by_id(id: String) -> Dictionary:
	for item: Dictionary in all():
		if item.id == id: return item
	return {}

## A place is the level's, so an earlier version's stage earns the offered version's.
static func chapter_place(chapter_key: String, stage_id: String) -> String:
	var offered := Index.newest(chapter_key)
	for item: Dictionary in all():
		if item.chapter_key == offered and item.stage_id == stage_id: return item.id
	return ""

static func chapter_places(chapter_key: String) -> Array[String]:
	var offered := Index.newest(chapter_key)
	var result: Array[String] = []
	for item: Dictionary in all():
		if item.chapter_key == offered: result.append(item.id)
	return result

static func local_path(chapter_key: String) -> String:
	return str(Index.data(chapter_key).local_path) if chapter_key in SOURCES else ""
