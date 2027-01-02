extends RefCounted
const Typed = preload("res://services/typed_values.gd")
## Home's keepsakes: one per card on the Chapters page, and how far each has
## come. A view
## over records the game already keeps, never an award source: the keepsake
## ledger's per-stage solo and friend marks (services/home_keepsakes.gd) and the
## Hard marks (services/hard_mode.gd). Nothing here is saved, and nothing else
## decides a state. Pure and static.
##
## A chapter is joined to its marks by its level id (the part of its key before
## "@"), so marks under any version of a chapter meet in one keepsake; marks of a level that is gone count for the
## keepsake in its place (gone_marks()), and for nothing else of the new level. Per keepsake:
##   base      the chapter cleared solo or with a friend (every stage in one
##             mode, as the chapter picker's tick), or either Hard mark
##   together  cleared with a friend, or the together Hard mark
##   hard      the solo Hard mark
##   top       the together Hard mark (shown even while the server has
##             together Hard switched off; then not counted)
##   stages    [solo, friend] per stage, for the started outline's dots
##   look      "keepsake" (base earned), "started" (stage marks only), "next"
##             (the first chapter in the list's order with no marks at all that
##             the player can get to: a free one without Full Journey) or "none".
##             The level that opens the game is "next" only for a player with no
##             level finished (services/first_opening.gd)
const Index = preload("res://content/chapters/index.gd")
const Catalog = preload("res://services/home_keepsake_catalog.gd")
const Registry = preload("res://services/chapter_registry.gd")
const HardMode = preload("res://services/hard_mode.gd")
const FirstOpening = preload("res://services/first_opening.gd")
const ChapterCompletion = preload("res://presentation/chapter_completion.gd")
const LOOKS := ["keepsake", "started", "next", "none"]

static var _entries: Dictionary = {}

## The keepsakes Home stands, in Home order: the free chapters in chapter
## order, then the Full Journey chapters. `free_only` (a build that sells
## nothing) keeps the free ones.
## Each: {"id": level id, "key": the chapter key holding its home_keepsake,
## "keepsake": that field, "title": the chapter's title, "paid", "order": where
## the chapter is in the list (Home stands the paid ones apart), "places": its
## keepsake ledger place ids, "hard": it has Hard plays,
## "upgrades": it can be upgraded at all (a solo only chapter's never is)}.
## Worked out once per build kind; read-only.
static func entries(free_only: bool = false) -> Array:
	if _entries.has(free_only): return _entries[free_only]
	var free: Array = []
	var paid: Array = []
	var seen: Dictionary = {}
	for chapter: String in Catalog.CHAPTERS:
		var level := chapter.get_slice("@", 0)
		if seen.has(level): continue
		var key := keepsake_key(level)
		var places := _places(level)
		if key.is_empty() or places.is_empty(): continue
		seen[level] = true
		var is_paid := Catalog.paid(Catalog.by_id(places[0]))
		if free_only and is_paid: continue
		var keepsake: Dictionary = Index.data(key).home_keepsake
		(paid if is_paid else free).append({"id": level, "key": key, "keepsake": keepsake, "title": str(Registry.descriptor(key).get("title", "")),
			"paid": is_paid, "order": seen.size(), "places": places, "hard": HardMode.eligible(key), "upgrades": not Registry.solo_only(key)})
	var result: Array = free
	result.append_array(paid)
	for entry: Dictionary in result: entry.make_read_only()
	result.make_read_only()
	_entries[free_only] = result
	return result

## The registered chapter whose descriptor holds a level id's home_keepsake
## (its offered version), or "".
static func keepsake_key(level: String) -> String:
	return str(Index.home_keepsake(level).get("key", ""))

## What a level that is gone (a descriptor's "replaces") still gives: {"base", "together", "hard", "top"} as an entry of
## states() has them, from its own ledger places and Hard marks.
static func gone_marks(level: String, earned: Array, hard: Dictionary) -> Dictionary:
	var marks: Dictionary = {}
	for item: Variant in earned:
		if item is Dictionary: marks[str(item.get("id", ""))] = item
	return _gone_marks(level, marks, _hard_by_level(hard))

static func _gone_marks(level: String, marks: Dictionary, hard_by_level: Dictionary) -> Dictionary:
	var places := Catalog.gone_places(level)
	var had := func(mode: String) -> bool:
		return not places.is_empty() and places.all(func(id: String) -> bool: return Typed.equal(marks.get(id, {}).get(mode, false), true))
	var hard_mark: Dictionary = hard_by_level.get(level, {})
	var result := {"hard": hard_mark.get("solo", false), "top": hard_mark.get("together", false)}
	result.together = had.call("friend") or result.top
	result.base = had.call("solo") or result.together or result.hard
	return result

## {level id: {"solo", "together"}} of HardMode.marks(), every version of a level joined.
static func _hard_by_level(hard: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key: Variant in hard:
		var mark: Variant = hard[key]
		if not key is String or not mark is Dictionary: continue
		var level := str(key).get_slice("@", 0)
		var had: Dictionary = result.get(level, {"solo": false, "together": false})
		result[level] = {"solo": had.solo or Typed.equal(mark.get("solo"), true), "together": had.together or Typed.equal(mark.get("together"), true)}
	return result

## The ledger's places of a level id, in stage order.
static func _places(level: String) -> Array:
	var result: Array = []
	for item: Dictionary in Catalog.all():
		if item.family == level: result.append(item.id)
	return result

## The state of every entry and the counts. `earned` holds the ledger's marks
## ({"id", "solo", "friend"} per place, HomeKeepsakes.earned_descriptors());
## `hard` is HardMode.marks(); `together_hard` is whether the server hosts
## together Hard rooms; `full_journey` whether the player has it. Returns {"items": [per entry, in entries' order: {"id",
## "base", "together", "hard", "top", "stages", "look"}], "keepsakes":
## [earned, total], "upgrades": [earned, total], "hard": [earned, total],
## "hard_open": whether any Hard play is open}.
static func states(entries_list: Array, earned: Array, hard: Dictionary, together_hard: bool, full_journey: bool = false) -> Dictionary:
	var marks: Dictionary = {}
	for item: Variant in earned:
		if item is Dictionary: marks[str(item.get("id", ""))] = item
	var hard_by_level := _hard_by_level(hard)
	var items: Array = []
	var counts := {"keepsakes": [0, 0], "upgrades": [0, 0], "hard": [0, 0]}
	var hard_open := false
	var next: Dictionary = {}
	var next_order := 0
	var places: Array[Dictionary] = []
	places.assign(earned.filter(func(item: Variant) -> bool: return item is Dictionary))
	# Behind a player with any level finished, the level that opens the game is never what comes next.
	var passed := Registry.opening_key() if FirstOpening.finished_any(ChapterCompletion.chapters(places)) else ""
	for entry: Dictionary in entries_list:
		var stages: Array = []
		var any_stage := false
		var all_solo: bool = not entry.places.is_empty()
		var all_friend: bool = not entry.places.is_empty()
		for index in range(entry.places.size()):
			var id: String = entry.places[index]
			var mark: Dictionary = marks.get(id, {})
			var solo: bool = Typed.equal(mark.get("solo", false), true)
			var friend: bool = Typed.equal(mark.get("friend", false), true)
			stages.append([solo, friend])
			any_stage = any_stage or solo or friend
			all_solo = all_solo and solo
			all_friend = all_friend and friend
		var item := {"id": entry.id, "base": false, "together": false, "hard": false, "top": false, "stages": stages, "look": "none"}
		var hard_mark: Dictionary = hard_by_level.get(entry.id, {}) if entry.hard else {}
		item.hard = hard_mark.get("solo", false)
		item.top = hard_mark.get("together", false)
		item.base = all_solo or all_friend or item.hard or item.top
		item.together = entry.get("upgrades", true) and (all_friend or item.top)
		for gone: String in Index.replaced():
			# The keepsake of a level that took another's place keeps what was earned on that one.
			if Index.standing(gone) != entry.id: continue
			var held := _gone_marks(gone, marks, hard_by_level)
			for part: String in held: item[part] = item[part] or held[part]
		if item.base: item.look = "keepsake"
		elif any_stage: item.look = "started"
		elif str(entry.get("key", "-")) != passed and (full_journey or not entry.paid) and (next.is_empty() or entry.order < next_order):
			next = item
			next_order = entry.order
		items.append(item)
		counts.keepsakes[1] += 1
		counts.keepsakes[0] += int(item.base)
		var top_counts: bool = entry.hard and together_hard
		counts.upgrades[1] += int(entry.get("upgrades", true)) + int(entry.hard) + int(top_counts)
		counts.upgrades[0] += int(item.together) + int(item.hard) + int(item.top and top_counts)
		if entry.hard:
			counts.hard[1] += 1
			counts.hard[0] += int(item.hard)
			hard_open = hard_open or item.base
	if not next.is_empty(): next.look = "next"
	counts.upgrades[0] = mini(counts.upgrades[0], counts.upgrades[1])
	return {"items": items, "keepsakes": counts.keepsakes, "upgrades": counts.upgrades, "hard": counts.hard, "hard_open": hard_open}
