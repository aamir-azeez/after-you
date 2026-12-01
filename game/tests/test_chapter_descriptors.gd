extends SceneTree
## The chapter descriptors (content/chapters/<chapter>.gd, listed by index.gd)
## and family rows (services/chapter_families.gd) are well formed: required
## fields, known optional ones, resources that exist, a definition that is the
## key's own, stage copy and keepsakes for stages the chapter has, words of its
## own, and sounds that exist. What the registry, thumbnails and keepsake
## catalog give from them is pinned by tests/fixtures/golden/registry.json;
## dressing and folding by the world fingerprints; sounds by the sound_map and
## sound_trace goldens.
##
## A released chapter fails here when it is not in GOLDEN_KEYS, when it shows
## the placeholder thumbnail or "TODO copy" text that scripts/new_chapter.py
## writes, when it still has the development turn limits, and when an earlier
## version of it names no superseded_by.
##
## A chapter whose family shows stage_copy keeps its player words out of its
## hashed definition (HASHED_WORDS), unless HASHED_WORDS_KEPT names it.
##
## The menu, Home, look and sound tables also hold entries that are not
## registered chapters (the Sleeping Lighthouse @1 and Home). They are pinned
## below exactly, positions included.
const Index = preload("res://content/chapters/index.gd")
const Families = preload("res://services/chapter_families.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Emphasis = preload("res://presentation/emphasis.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const StampArt = preload("res://presentation/letter/stamp_art.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Golden = preload("res://tests/golden_support.gd")
const Thumbnails = preload("res://services/chapter_thumbnail_catalog.gd")
const Keepsakes = preload("res://services/home_keepsake_catalog.gd")
const Isles = preload("res://presentation/keepsakes/home_isles.gd")
const Dressing = preload("res://content/dressing/catalog.gd")
const Looks = preload("res://content/water/looks.gd")
const IslandWorld = preload("res://presentation/island_world.gd")
const LevelLayout = preload("res://services/level_layout.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const Props = preload("res://presentation/kit/props.gd")
const WaitHints = preload("res://presentation/wait_hints.gd")

const LEGACY_LIGHTHOUSE := "sleeping-lighthouse@1"
## The placeholder thumbnail scripts/new_chapter.py gives a new chapter
## (scripts/chapter_templates/placeholder-thumbnail.png) and its placeholder text.
const PLACEHOLDER_THUMBNAIL_SHA256 := "95cdc9db8d5a28b39303e4fc0533f6f97f9a05e1472c967577703b9b704adb67"
const PLACEHOLDER_COPY := "TODO copy"
## Player words a stage_copy family shows from the descriptor (copy, stage_copy)
## and so never needs in the hashed definition, at the definition's top level
## and on each stage. Words there are pinned by the definition hash: changing
## one re-pins every fixture and golden, or needs a new version.
const HASHED_WORDS := ["title", "subtitle", "hint_a", "hint_b"]
## Published chapters whose hashed definitions carried words before that rule.
## A published definition never changes, so they keep them. Only released
## chapters may be here, and only while their definitions still carry words.
const HASHED_WORDS_KEPT := {
	"conservatory@1": "published before the rule; its definition hash is pinned by saves, rooms and replays",
	"long-way-home@1": "published before the rule; its definition hash is pinned by saves, rooms and replays",
	"long-way-home@2": "published before the rule; its definition hash is pinned by saves, rooms and replays",
	"turn-of-the-tide@1": "published before the rule; its definition hash is pinned by saves, rooms and replays",
	"turn-of-the-tide@2": "published before the rule, with @1's words; its definition hash is pinned by saves, rooms and replays",
}
const LIGHTHOUSE_STAGES := ["borrowed-light", "missing-piece", "two-promises", "after-the-first-bell", "what-carried-you", "a-welcome-left-on"]
const OTHER_THUMBNAILS := ["sleeping-lighthouse"]

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _same(actual: Variant, expected: Variant, message: String) -> bool:
	return _check(actual == expected, "%s: got %s, descriptor says %s" % [message, JSON.stringify(actual), JSON.stringify(expected)])

func _run() -> void:
	var seen: Dictionary = {}
	for file: Script in Index.CHAPTERS:
		var key := str(file.DATA.get("key", ""))
		_check(not key.is_empty() and not seen.has(key), "Each descriptor has its own key: %s (%s)" % [key, file.resource_path])
		seen[key] = true
		_fields(key, file.DATA)
	_families()
	for key: String in HASHED_WORDS_KEPT:
		_check(key in Index.keys(), "HASHED_WORDS_KEPT names %s, which is not a registered chapter" % key)
	for key: String in Index.keys():
		_chapter(key, Index.data(key))
	_own_words()
	_offering()
	_home()
	_tables()
	print("CHAPTER DESCRIPTORS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A descriptor file names every required field and only known optional ones
## (index.gd lists both); an optional field it leaves out takes the default.
func _fields(key: String, raw: Dictionary) -> void:
	for field: String in Index.REQUIRED:
		_check(raw.has(field), "Descriptor %s names its required field %s" % [key, field])
	for field: Variant in raw:
		_check(field in Index.REQUIRED or Index.OPTIONAL.has(field), "Descriptor %s has an unknown field %s (a typo, or add it to content/chapters/index.gd)" % [key, field])
		if Index.OPTIONAL.has(field):
			_check(typeof(raw[field]) == typeof(Index.OPTIONAL[field]), "Descriptor %s field %s has the type of its default" % [key, field])

## Every family row names scripts that exist and values the registry knows.
func _families() -> void:
	for name: String in Families.ROWS:
		var family: Dictionary = Families.ROWS[name]
		for path: String in [family.simulation, family.initial[0], family.layout]:
			_check(ResourceLoader.exists(path), "Family %s names a script that exists: %s" % [name, path])
		_check(family.checkpoint_field in ["checkpoint", "previous_checkpoint"], "Family %s keeps a known previous checkpoint field" % name)
		_check(family.stage_hud in ["authored", "stage_copy", "native"], "Family %s has a known stage HUD source" % name)
		_check(family.get("catch_assistance") is bool, "Family %s says whether catch assistance applies" % name)
		if family.pinned_rules: _check(load(family.simulation).has_method("pinned_rules"), "Family %s's engine reads pinned rules" % name)
		for field: String in family.checkpoint_copy:
			_check(field in ["checkpoint_title", "checkpoint_text"], "Family %s's copy is checkpoint copy only" % name)
	_same(Families.ROWS["lighthouse-room"].rules, [load("res://core/lighthouse/room_catalog.gd").RULES], "The Lighthouse room family plays its catalog's rules")

## A water file (presentation/kit/water_bodies.gd) builds from data alone, so
## a typo here would fail deep in a build or leave water still: every field is
## present and well formed, each body's control is a selector of the chapter
## whose values the descriptor's "water_levels" lists in the same order (or
## none, for still water at one level), its rest value is one of its levels, the
## marks name the first body's levels, every pier is an island, and the look's
## switches (the block's "look" and a body's own, content/water/looks.gd SWITCHES)
## are known names set true or false.
func _water_block(key: String, data: Dictionary, block: Dictionary, level: Dictionary) -> void:
	for field: String in ["seabed", "rate", "wall_top", "inset", "bounds", "bodies", "marks", "stone", "coping", "pit_floor", "plinth", "fender", "piers"]:
		_check(block.has(field), "Water block of %s has %s" % [key, field])
	_check(block.get("bounds", []).size() == 4 and float(block.get("rate", 0.0)) > 0.0 and float(block.get("wall_top", 0.0)) > float(block.get("seabed", 0.0)), "Water block of %s has a window, a rate and walls above its seabed" % key)
	var selectors := {}
	for stage: Dictionary in level.get("stages", []):
		for control: Dictionary in stage.get("controls", []):
			if str(control.get("kind", "")) == "selector": selectors[str(control.id)] = control.get("values", [])
	var ids: Array = []
	for body: Dictionary in block.get("bodies", []):
		var id := str(body.get("id", ""))
		_check(not id.is_empty() and id not in ids and not str(body.get("node", "")).is_empty(), "Water body of %s has its own id and node name: %s" % [key, id])
		ids.append(id)
		var levels: Dictionary = body.get("levels", {})
		var selector := str(body.get("selector", ""))
		_check(not levels.is_empty() and levels.has(str(body.get("rest", ""))) and body.get("color") is Color and not body.get("rects", []).is_empty(), "Water body %s of %s has levels, a rest among them, a colour and rectangles" % [id, key])
		for rect: Variant in body.get("rects", []): _check(rect is Array and rect.size() == 4 and rect[0] < rect[2] and rect[1] < rect[3], "Water body %s of %s has whole rectangles" % [id, key])
		# A body with no selector is still water: it rests at its one level.
		if selector.is_empty():
			_check(levels.size() == 1, "Still water body %s of %s has one level" % [id, key])
			continue
		_check(selectors.has(selector), "Water body %s of %s follows a selector of the chapter: %s" % [id, key, selector])
		_same(data.water_levels.get(selector, []), levels.keys(), "%s's water_levels lists water body %s's values in its order" % [key, id])
		for field: String in Looks.SWITCHES:
			_check(not body.has(field) or body[field] is bool, "Water body %s of %s switches %s with true or false" % [id, key, field])
	var all: Array = block.get("bodies", [])
	_check(not all.is_empty(), "Water block of %s has at least one body" % key)
	var first: Dictionary = all[0] if not all.is_empty() else {}
	for value: String in block.get("marks", {}): _check(first.get("levels", {}).has(value), "Water marks of %s name the first body's levels: %s" % [key, value])
	var islands: Array = level.get("islands", []).map(func(island: Dictionary) -> String: return str(island.id))
	for pier: String in block.get("piers", []): _check(pier in islands, "Water piers of %s are islands: %s" % [key, pier])
	var asked: Variant = block.get("look", {})
	_check(asked is Dictionary, "Water look of %s is a dictionary of switches" % key)
	if asked is Dictionary:
		for field: Variant in asked: _check(Looks.SWITCHES.has(field) and asked[field] is bool, "Water look of %s switches a known add-on with true or false: %s" % [key, field])

func _chapter(key: String, data: Dictionary) -> void:
	var family := Families.row(str(data.get("family")))
	if not _check(not family.is_empty(), "Descriptor names a known family: " + key): return
	for path: String in [data.definition[0], data.world, data.scene, data.thumbnail] + ([data.dressing] if data.dressing != "" else []) + ([data.water] if data.water != "" else []):
		_check(ResourceLoader.exists(path), "%s names a resource that exists: %s" % [key, path])
	var level := Registry.definition(key)
	_same("%s@%d" % [level.get("id"), int(level.get("version", 0))], key, "The descriptor's definition call gives its own chapter")
	if data.water != "" and ResourceLoader.exists(data.water): _water_block(key, data, load(data.water).DATA, level)
	# Proofs check a definition with the family catalog's own known() and its
	# KEYS (core/<family>/stage_catalog.gd), not the descriptor: a chapter that
	# is not registered there too shows in the menus but fails every proof.
	var catalog: Script = load(family.initial[0])
	if catalog.has_method("known"):
		_check(catalog.known(level), "The family catalog %s knows %s's definition (add it to that catalog's definition() match)" % [family.initial[0], key])
	if catalog.get_script_constant_map().has("KEYS"):
		_check(key in catalog.KEYS, "The family catalog %s lists %s in KEYS" % [family.initial[0], key])
	var initial := Registry.initial_checkpoint(key)
	_same([initial.get("level_id"), initial.get("definition_hash")], [level.get("id"), Canonical.digest(level)], "The family's initial checkpoint starts this definition: " + key)
	_check(Registry.world_script(key) != null and Registry.simulation_script(key) != null, "The registry loaded the world and engine of " + key)
	_check(data.local_path.begins_with("user://") and data.local_path.ends_with(".json"), "Solo save path is a user:// JSON file: " + key)
	var stage_ids: Array = []
	for stage: Dictionary in level.stages: stage_ids.append(stage.id)
	_check(data.turn_intro.size() <= stage_ids.size() and data.turn_intro.all(func(text: Variant) -> bool: return text is String), "Turn intro is text for stages the chapter has: " + key)
	for stage_id: String in data.stage_copy:
		_check(stage_id in stage_ids and family.stage_hud == "stage_copy", "Stage copy names a stage its family shows: %s/%s" % [key, stage_id])
		var copy_keys: Array = data.stage_copy[stage_id].keys().filter(func(field: String) -> bool: return field not in ["goal_a", "goal_b"])
		_same(_sorted(copy_keys), ["hint_a", "hint_b", "title"], "Stage copy has a title and two hints (and may name a goal place): %s/%s" % [key, stage_id])
		for field: String in ["goal_a", "goal_b"]:
			if data.stage_copy[stage_id].has(field): _check(data.stage_copy[stage_id][field] is String and not str(data.stage_copy[stage_id][field]).is_empty(), "A goal place is text: %s/%s %s" % [key, stage_id, field])
	for field: String in data.copy:
		_check(field in ["title", "summary", "completion", "checkpoint_title", "checkpoint_text"], "Copy field %s of %s is known" % [field, key])
	for place: Dictionary in data.keepsakes:
		_same(_sorted(place.keys()), ["stage_id", "title"], "Keepsake place fields of " + key)
		_check(place.get("stage_id") in stage_ids, "Keepsake place names a stage of its chapter: %s/%s" % [key, place.get("stage_id")])
	_check(data.version_of == "" or data.keepsakes.is_empty(), "A version earns its earlier version's places, not its own: " + key)
	_sounds(key, data, level)
	_wait_hints(key, data, level)
	_hashed_words(key, data, family, level)

## A stage_copy chapter's words live in its descriptor: none in the hashed
## definition (HASHED_WORDS), unless it is a published chapter that kept them.
func _hashed_words(key: String, data: Dictionary, family: Dictionary, level: Dictionary) -> void:
	if family.stage_hud != "stage_copy":
		_check(not HASHED_WORDS_KEPT.has(key), "HASHED_WORDS_KEPT names %s, whose family does not show stage_copy" % key)
		return
	var found: Array[String] = []
	for field: String in HASHED_WORDS:
		if level.has(field): found.append(field)
		for stage: Dictionary in level.stages:
			if stage.has(field): found.append("%s.%s" % [stage.id, field])
	if HASHED_WORDS_KEPT.has(key):
		_check(key in Golden.GOLDEN_KEYS, "Only a released chapter keeps player words in its hashed definition; %s is not released (remove it from HASHED_WORDS_KEPT)" % key)
		_check(not found.is_empty(), "%s's hashed definition carries no player words; remove it from HASHED_WORDS_KEPT" % key)
		return
	_check(found.is_empty(), "%s's hashed definition carries player words (%s): a %s chapter's words go in its descriptor's copy and stage_copy" % [key, ", ".join(found), data.family])
	_check(str(data.copy.get("title", "")) != "", "%s names its title in its descriptor's copy, since its definition has none" % key)

## The chapter's own cues and beds are sounds of services/sound_cues.gd, and each
## water control is a selector of every stage that has it, with the levels as
## its values.
func _sounds(key: String, data: Dictionary, level: Dictionary) -> void:
	for moment: String in data.sound_cues:
		_check(SoundCues.CUES.has(data.sound_cues[moment]), "Sound cue %s of %s/%s is a cue in services/sound_cues.gd" % [data.sound_cues[moment], key, moment])
	var bed_problems := SoundCues.bed_problems(data.beds)
	_check(bed_problems.is_empty(), "Beds of %s are loops or one set of calls in services/sound_cues.gd: %s" % [key, bed_problems])
	for id: String in data.water_levels:
		var levels: Variant = data.water_levels[id]
		var found := 0
		for stage: Dictionary in level.stages:
			for control: Dictionary in stage.get("controls", []):
				if control.get("id") != id: continue
				found += 1
				_check(control.get("kind") == "selector", "Water control %s of %s/%s is a selector" % [id, key, stage.id])
				_same(_sorted(control.get("values", [])), _sorted(levels) if levels is Array else levels, "Selector values of %s/%s/%s are its water levels" % [key, stage.id, id])
		_check(found > 0, "Water control %s of %s is a control in its definition" % [id, key])

## Wait hints and seats name what the chapter has: each reason a control,
## lever or pad of a stage (a water reason by side: a water control), each crossing a
## route, each seat a pad, as a prop the kit builds.
func _wait_hints(key: String, data: Dictionary, level: Dictionary) -> void:
	var mechanisms: Dictionary = {}
	var pads: Dictionary = {}
	for stage: Dictionary in level.stages:
		for field: String in ["controls", "levers", "pressure_pads"]:
			for item: Dictionary in stage.get(field, []): mechanisms[str(item.id)] = true
		for pad: Dictionary in stage.get("pressure_pads", []): pads[str(pad.id)] = true
	var hints: Dictionary = data.wait_hints
	if not hints.is_empty():
		_check(hints.get("fallback") is String and hints.get("never") is String and hints.get("reasons") is Dictionary, "Wait hints of %s have reasons, a fallback and a never phrase" % key)
	for id: String in hints.get("reasons", {}):
		var phrase: Variant = hints.reasons[id]
		_check(mechanisms.has(id), "Wait hint reason %s of %s is a control, lever or pad" % [id, key])
		if phrase is Dictionary:
			_check(not phrase.is_empty() and phrase.keys().all(func(side: Variant) -> bool: return side in ["too_low", "too_high"]), "A water reason says too low, too high or both: %s/%s" % [key, id])
			_check(data.water_levels.has(id), "A two-sided reason is a water control: %s/%s" % [key, id])
		else: _check(phrase is String, "A reason is a phrase: %s/%s" % [key, id])
	# Everything listed can be said: a reason is a memory's term of a crossing
	# that can give a hint (a water control's side, one it can be on), and a
	# named crossing is one of those crossings.
	var reasons: Dictionary = {}
	var crossings: Array = []
	for stage: Dictionary in level.stages:
		var detector := WaitHints.new()
		detector.setup(stage, data, "")
		var reach := detector.reachable()
		crossings.append_array(reach.crossings)
		for id: String in reach.reasons:
			var sides: Array = reasons.get(id, [])
			sides.append_array(reach.reasons[id])
			reasons[id] = sides
	for id: String in hints.get("reasons", {}):
		var phrase: Variant = hints.reasons[id]
		var sides: Array = phrase.keys() if phrase is Dictionary else []
		_check(reasons.has(id) and sides.all(func(side: String) -> bool: return side in reasons[id]), "Wait hint reason %s of %s can be said (%s)" % [id, key, str(reasons.get(id, "never"))])
	for id: String in hints.get("crossings", {}):
		_check(id in crossings, "Wait hint crossing %s of %s can be hinted about" % [id, key])
	for id: String in data.selector_names:
		var values: Dictionary = {}
		for stage: Dictionary in level.stages:
			for control: Dictionary in stage.get("controls", []):
				if control.get("id") == id and control.get("kind") == "selector":
					for value: Variant in control.get("values", []): values[str(value)] = true
		_check(not values.is_empty(), "Selector names %s of %s name a selector of its definition" % [id, key])
		for value: Variant in data.selector_names[id]:
			_check(values.has(str(value)) and data.selector_names[id][value] is String and not str(data.selector_names[id][value]).is_empty(), "Selector name %s/%s of %s names one of its values" % [id, value, key])
	var levers: Dictionary = {}
	var selectors: Dictionary = {}
	for stage: Dictionary in level.stages:
		for lever: Dictionary in stage.get("levers", []): levers[str(lever.id)] = true
		for control: Dictionary in stage.get("controls", []):
			if control.get("kind") == "selector": selectors[str(control.id)] = true
	# Each stage's goal as its family lays it out (an older family's bell or socket).
	var goals: Dictionary = {}
	for stage: Dictionary in level.stages:
		if stage.get("goal") is Dictionary: goals[str(stage.goal.get("id", ""))] = true
		var planned: Variant = LevelLayout.for_key(key, str(stage.id), level).get("goal")
		if planned is Dictionary: goals[str(planned.get("id", ""))] = true
	# Rules 20's crossings take a deck style, and its one way stairs a ladder.
	var bridges: Dictionary = {}
	for route: Dictionary in level.get("bridges", []): bridges[str(route.id)] = true
	var stairs: Dictionary = {}
	for route: Dictionary in level.get("stairs", []): stairs[str(route.id)] = true
	# A moving platform drawn as a lift takes a "lift" style (the wheel ride's wheel).
	var platforms: Dictionary = {}
	for stage: Dictionary in level.stages:
		for platform: Dictionary in stage.get("platforms", []): platforms[str(platform.id)] = true
	# Rules 20's carried items take a "carried_item" style (kit/pieces/carried_item.gd),
	# their spots an "item_spot" style (kit/pieces/socket.gd item_spot).
	var items: Dictionary = {}
	for item: Dictionary in level.get("items", []): items[str(item.id)] = true
	var spots: Dictionary = {}
	for spot: Dictionary in level.get("item_spots", []): spots[str(spot.id)] = true
	# Rules 20's swings take a "swing" style (kit/pieces/swing.gd).
	var swings: Dictionary = {}
	for stage: Dictionary in level.stages:
		for swing: Dictionary in stage.get("swings", []): swings[str(swing.id)] = true
	# A current leg's start spot takes a "current" style (the bucket hoist).
	var currents: Dictionary = {}
	for stage: Dictionary in level.stages:
		for leg: Dictionary in stage.get("current_legs", []): currents[str(leg.get("from", ""))] = true
	var styles := preload("res://content/dressing/prop_styles.gd")
	for id: String in data.piece_styles:
		var style := str(data.piece_styles[id])
		var suits := (levers.has(id) and styles.has_style("lever", style)) or (selectors.has(id) and styles.has_style("selector", style)) or (pads.has(id) and styles.has_style("pad", style)) or (goals.has(id) and styles.has_style("goal", style)) or (items.has(id) and styles.has_style("carried_item", style)) or (spots.has(id) and styles.has_style("item_spot", style))
		suits = suits or (bridges.has(id) and styles.has_style("deck", style)) or (stairs.has(id) and styles.has_style("ladder", style)) or (swings.has(id) and styles.has_style("swing", style)) or (currents.has(id) and styles.has_style("current", style)) or (platforms.has(id) and styles.has_style("lift", style))
		_check(suits, "Piece style %s of %s suits its piece: %s" % [id, key, style])
	# Turn of the Tide's water wheels are valves: no three- or four-way
	# selector there is left with a plain lever.
	if str(data.world).ends_with("tide_world.gd"):
		for stage: Dictionary in level.stages:
			for control: Dictionary in stage.get("controls", []):
				if control.get("kind") == "selector" and control.get("values", []).size() >= 3:
					_check(str(data.piece_styles.get(control.id, "")) == "valve", "The %s wheel of %s is a valve" % [control.id, key])
	for id: String in data.lever_actions:
		_check(levers.has(id) and data.lever_actions[id] is String and not str(data.lever_actions[id]).is_empty(), "Lever action %s of %s names a lever with words" % [id, key])
	for id: String in data.seats:
		_check(pads.has(id), "Seat %s of %s is a pressure pad" % [id, key])
		_check(Props.extent(data.seats[id]).height > 0.05 and not data.seats[id].has("at"), "Seat %s of %s is a prop the kit builds, placed by its pad" % [id, key])

## Read from the registry alone: every chapter shows its own summary. Versions of
## one chapter id may share theirs. A chapter must never quietly show another
## chapter's words.
func _own_words() -> void:
	var seen: Dictionary = {}
	for key: String in Registry.keys():
		var summary := str(Registry.descriptor(key).get("summary", ""))
		_check(not summary.is_empty(), "Chapter has its own summary: " + key)
		var letter := Registry.letter(key)
		_check(not summary.contains("*") and Emphasis.plain(str(letter.body)) == summary, "The summary is the letter without its emphasis marks: " + key)
		_check(StampArt.KINDS.has(letter.stamp), "The letter has a stamp the art draws: %s %s" % [key, letter.stamp])
		_check(letter.address.size() == 2 and letter.address.all(func(line: Variant) -> bool: return line is String and not line.is_empty()), "The envelope has a place and a line under it: " + key)
		_check(not str(letter.postmark).is_empty(), "The envelope has a postmark: " + key)
		_check(letter.signoff in [PlayerCopy.LETTER_SEE_YOU_SOON, PlayerCopy.LETTER_BACK_IN_A_BIT, PlayerCopy.LETTER_WRITE_BACK_SOON], "The letter signs off one of the three ways: " + key)
		var own: Dictionary = Index.data(key).letter
		_check(own.is_empty() or _sorted(own.keys()) == ["address", "postmark", "signoff", "stamp"], "A descriptor's letter names its stamp, address, postmark and sign-off: " + key)
		var other: String = seen.get(summary, key)
		_check(other.get_slice("@", 0) == key.get_slice("@", 0), "Chapters %s and %s show the same summary" % [other, key])
		seen[summary] = key

func _offering() -> void:
	for key: String in Index.keys():
		var data := Index.data(key)
		_same(key in Golden.GOLDEN_KEYS, data.released, "A released chapter is pinned by the goldens, an unreleased one is not: " + key)
		var version := int(key.get_slice("@", 1))
		if data.version_of != "":
			_check(data.version_of.get_slice("@", 0) == key.get_slice("@", 0) and int(data.version_of.get_slice("@", 1)) < version, "A version is of an earlier version of the same chapter: " + key)
			_same(bool(data.full_journey), bool(Index.data(data.version_of).get("full_journey", false)), "Every version of a chapter sold as Full Journey says so (full_journey): " + key)
		if data.shown_after != "":
			_check(data.shown_after != key.get_slice("@", 0) and Index.keys().any(func(other: String) -> bool: return other.get_slice("@", 0) == data.shown_after), "shown_after names another registered level: " + key)
		if data.superseded_by != "":
			_check(data.superseded_by in Index.keys() and data.superseded_by.get_slice("@", 0) == key.get_slice("@", 0) and int(data.superseded_by.get_slice("@", 1)) > version, "A chapter is superseded by a later registered version of itself: " + key)
		if data.released: _finished(key, data)
	# home_keepsake_catalog reads UNRELEASED through load(), not a preload.
	_check(load("res://services/chapter_registry.gd").UNRELEASED is Array, "The registry's UNRELEASED is readable through load()")

## Fails a released chapter that shows the placeholder thumbnail, has "TODO
## copy" anywhere in its descriptor or hashed definition, still has the
## development turn limits, or has an earlier version still offered (no
## superseded_by).
func _finished(key: String, data: Dictionary) -> void:
	_check(FileAccess.get_sha256(data.thumbnail) != PLACEHOLDER_THUMBNAIL_SHA256, "Released chapter %s still shows the placeholder thumbnail %s" % [key, data.thumbnail])
	var words := JSON.stringify(data) + JSON.stringify(Registry.definition(key))
	_check(PLACEHOLDER_COPY not in words, "Released chapter %s still has \"%s\" placeholder text" % [key, PLACEHOLDER_COPY])
	_check(Registry.definition(key).get("turn_limits") != Index.DEVELOPMENT_TURN_LIMITS, "Released chapter %s still has the development turn limits %s: set its turns from play (scripts/chapter_turn_limits.py)" % [key, JSON.stringify(Index.DEVELOPMENT_TURN_LIMITS)])
	for earlier: String in Index.keys():
		if earlier.get_slice("@", 0) == key.get_slice("@", 0) and int(earlier.get_slice("@", 1)) < int(key.get_slice("@", 1)):
			_check(Index.data(earlier).superseded_by != "", "Released chapter %s is offered in place of %s, which names no superseded_by" % [key, earlier])

## Home's entries that are not registered chapters, exactly as before.
func _home() -> void:
	_same(Keepsakes.CHAPTERS.find(LEGACY_LIGHTHOUSE), 2, "Home browses the Sleeping Lighthouse @1 third")
	_check("sleeping-lighthouse@2" not in Keepsakes.CHAPTERS and Keepsakes.ALIASES.get("sleeping-lighthouse@2") == LEGACY_LIGHTHOUSE, "Home browses the Lighthouse @2 under @1")
	_same(Keepsakes.local_path(LEGACY_LIGHTHOUSE), "user://lighthouse-journey-v3.json", "Keepsake save path of the Lighthouse @1")
	_same(Keepsakes.local_path("sleeping-lighthouse@2"), "", "The Lighthouse @2 keeps no Home save path of its own")
	var lighthouse: Array = []
	for row: Array in Keepsakes.ROWS:
		if row[0] == LEGACY_LIGHTHOUSE: lighthouse.append(row[1])
	_check(not Keepsakes.ROWS.any(func(row: Array) -> bool: return row[0] == "earlier"), "Home has no places for the earlier islands")
	_same(lighthouse, LIGHTHOUSE_STAGES, "The Lighthouse @1's places")
	for key: String in Keepsakes.CHAPTERS:
		if key != LEGACY_LIGHTHOUSE: _same(Keepsakes.local_path(key), Index.data(key).local_path, "A browsed chapter's Home save is its solo save: " + key)
	_home_keepsakes()

## Each level id has exactly one home_keepsake, on the version nothing
## supersedes (the offered one, or a new chapter not released yet), with a
## builder that loads and builds, a Home island or keepsake isle, an optional
## yaw, copy and known sounds.
func _home_keepsakes() -> void:
	var levels: Dictionary = {}
	for key: String in Index.keys():
		var level := key.get_slice("@", 0)
		var keepsake: Dictionary = Index.data(key).home_keepsake
		if not levels.has(level): levels[level] = []
		if keepsake.is_empty(): continue
		levels[level].append(key)
		_check(not Registry.SUPERSEDED.has(key), "A keepsake lives on the version nothing supersedes: move %s's home_keepsake to %s" % [key, Registry.SUPERSEDED.get(key, "")])
		var fields := _sorted(keepsake.keys())
		fields.erase("yaw")
		_same(fields, ["builder", "copy", "island", "slot", "sounds"], "home_keepsake fields of " + key)
		_check(not keepsake.has("yaw") or keepsake.yaw is float or keepsake.yaw is int, "The keepsake yaw of %s is a number" % key)
		_check(ResourceLoader.exists(str(keepsake.get("builder"))) and load(str(keepsake.builder)).new().has_method("build"), "The keepsake builder of %s loads: %s" % [key, keepsake.get("builder")])
		_check(keepsake.get("island") in ["left", "right"] or Isles.is_isle(str(keepsake.get("island"))), "The keepsake of %s names a Home island or keepsake isle" % key)
		var slot: Variant = keepsake.get("slot")
		_check(slot is Array and slot.size() == 2 and slot.all(func(value: Variant) -> bool: return value is float or value is int), "The keepsake slot of %s is [x, z]" % key)
		var words := _sorted(keepsake.get("copy", {}).keys())
		words.erase("held_action")
		_same(words, ["action", "hard", "name", "together", "top"], "Keepsake copy of " + key)
		if keepsake.get("copy", {}).has("held_action"): _check(str(keepsake.copy.held_action) != "" and load(str(keepsake.builder)).new().press_again() == "switch", "Only a keepsake switched off by the next press has words for while it is on: " + key)
		for word: Variant in keepsake.get("copy", {}).values(): _check(word is String and not str(word).is_empty() and not str(word).contains("-"), "Keepsake copy of %s is plain text without dashes: %s" % [key, word])
		for beat: Variant in keepsake.get("sounds", {}):
			_check(beat in ["base", "together", "hard", "top"] and SoundCues.CUES.has(keepsake.sounds[beat]), "Keepsake sound %s of %s is a known beat and cue" % [beat, key])
	for level: String in levels:
		_same(levels[level].size(), 1, "Exactly one home_keepsake for the chapter " + level)

## The other tables' entries that are not registered chapters.
func _tables() -> void:
	_same(_sorted(Thumbnails.OTHER_THUMBNAILS.keys()), _sorted(OTHER_THUMBNAILS), "Thumbnails that are not registered chapters")
	_same(Dressing.OTHER_FILES.keys(), [LEGACY_LIGHTHOUSE], "Dressing that is not a registered chapter's")
	_same(Dressing.FILES[LEGACY_LIGHTHOUSE].resource_path, "res://content/dressing/sleeping_lighthouse.gd", "Dressing of the Lighthouse @1")
	_same(IslandWorld.OTHER_STATIC_FOLD_CHAPTERS, [LEGACY_LIGHTHOUSE], "Folded keys that are not registered chapters")
	_same(SoundCues.BEDS, {LEGACY_LIGHTHOUSE: ["water_far", "shore"], "home": ["birds"]}, "Beds that are not a registered chapter's")
	for key: String in Index.keys():
		var data := Index.data(key)
		_same(Thumbnails.path(key), data.thumbnail, "Thumbnail of " + key)
		_same(Dressing.FILES[key].resource_path if Dressing.FILES.has(key) else "", data.dressing, "Dressing of " + key)
		_same(key in IslandWorld.STATIC_FOLD_CHAPTERS, data.fold_static, "Static fold of " + key)

func _sorted(values: Array) -> Array:
	var result := values.duplicate()
	result.sort()
	return result
