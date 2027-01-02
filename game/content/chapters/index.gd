extends RefCounted
## Every registered chapter, in order: one descriptor file per chapter in this
## folder. Order is behaviour (the pickers and Home's browsing read it, through
## shown_keys(), which a descriptor's "shown_after" moves). The
## family's shared facts are in services/chapter_families.gd.
##
## A descriptor declares `const DATA := {...}`. Pure data: scripts and scenes are
## resource path strings, and the only preload allowed is
## res://presentation/player_copy.gd, so copy is referenced, never repeated.
## Required fields:
##   "key":          "<level id>@<version>"
##   "family":       a row of services/chapter_families.gd
##   "definition":   [catalog script, static method, arguments...] giving the hashed definition
##   "world", "scene": the world script and the solo scene
##   "local_path":   the solo journey save; a published chapter keeps its path.
##   "copy":         title, summary, completion, checkpoint_title, checkpoint_text.
##                   No title = the definition's title; no checkpoint copy = the family's.
##   "thumbnail":    the picker image
##   "server":       {flag: the backend var gating creation, max_branches}; a "solo_only" chapter has none.
## The chapter's one keepsake on Home is its "home_keepsake"
## (below); services/home_keepsake_states.gd decides what it shows.
## Optional fields, with the value a descriptor gets when it leaves one out:
const OPTIONAL := {
	## false keeps a loadable chapter out of the pickers.
	"released": true,
	## true for a level that is part of the story: while that is off (story_on()) it is held back like one that is not released.
	"with_story": false,
	## The key of the version just before this one, both in the game: a new
	## version of a published chapter, whose rooms, replays and saves on the
	## old one still play. Every field left out here is the old version's. Once
	## this one is released it takes the old one's place wherever a chapter is
	## offered, with its Home keepsake (newest()). "" for a chapter's only
	## version.
	"version_of": "",
	## {"level": level id, "stages": [its stage ids], "journal": its solo save}: a level that is gone from the game, whose
	## place this one has. Its clears still count for what comes after it and keep the keepsake and hat (standing()); its
	## own saves, rooms, duels and replays are put aside like those of a version that is gone (ChapterRegistry.retired_key).
	## "released" is the one switch: nothing else tells the two apart.
	"replaces": {},
	## The Full Journey card's picture (services/paid_level_catalog.gd), where the
	## picker's "thumbnail" is framed differently. "": the thumbnail.
	"store_picture": "",
	## Where the Chapters page's wide, short frame centres the thumbnail, 0 its
	## top to 1 its bottom.
	"thumbnail_focus": 0.5,
	## The button that goes straight into this level on the page shown once Full Journey is bought, while the player has
	## reached it; one level has it, "" for the rest.
	"store_button": "",
	## {"fruits": n}: a free player opens the chapter once for n Fruits (Full
	## Journey plays it free), through the Fruits spend
	## (services/chapter_unlocks.gd, presentation/fruit_spend_flow.gd
	## unlock_level). The server's price table (backend/src/pollen/
	## level-unlocks.ts) is pinned to it through the chapter manifest. {} is free.
	"unlock": {},
	## true makes a chapter whose published definition is free a Full Journey
	## one. The definition, its hash, room pins and the server's advertised
	## "premium" keep the published flag; every gate reads the registry
	## descriptor's "premium", which this turns on, and the server's own gates
	## read its row's full_journey (backend/src/v2/chapters.ts paid()).
	"full_journey": false,
	## true keeps the chapter to solo play: a card in Solo and a keepsake on Home,
	## but no rooms, duels, Hard mode or leaderboards, and no place in the unlock
	## chain, so it neither opens a chapter nor waits for one
	## (services/chapter_registry.gd shared_keys()).
	"solo_only": false,
	## true for the level a brand new player is taken to before Home (services/first_opening.gd), marked "Start here" in
	## Play Solo until any level is finished. Every chapter list shows it first (shown_keys()).
	"opens_game": false,
	## A one-time gift of the item table (content/items.json "gifts") the level gives the player, "" for none: from a talk of its own
	## (presentation/level_talk.gd give_hint_items), or on Home once it is finished (main.gd _give_level_gifts).
	"gift": "",
	## false shows no turn clock: the turns are as long as the rules allow and the
	## player is never told to hurry.
	"turn_clock": true,
	## true saves the turn that finishes the level by itself, in solo play: no save card and no wait card between the last move and
	## the ending. A save that fails still shows its card.
	"saves_last_turn": false,
	## Journey stages' {stage_id: {title, hint_a, hint_b}}, and optionally
	## goal_a or goal_b: where that turn ends, shown on the goal card, and ask_a or ask_b: the line Ask Elder tells a turn's
	## hint from where it shows none for free.
	"stage_copy": {},
	## The text above a turn's hint, one per stage in stage order; a stage past
	## the list has none.
	"turn_intro": [],
	## The chapter's keepsake ledger places in order: {stage_id, title}.
	"keepsakes": [],
	## The letter About this chapter shows (presentation/letter/letter_view.gd):
	## {"stamp": a kind of presentation/letter/stamp_art.gd KINDS, "address":
	## [place, the line under it], "postmark": the post office's name,
	## "signoff"}, words as PlayerCopy constants. The letter itself is the
	## copy's summary.
	"letter": {},
	## The chapter's keepsake on Home (one per level id): {"builder": a presentation/keepsakes/ script, "island": the
	## island it stands on ("left" or "right", the Home islands, or a keepsake
	## isle of presentation/keepsakes/home_isles.gd; never worked out from the
	## price), "slot": [x, z] metres from that island's middle, optionally
	## "yaw" (radians; it faces the Home camera without one), "copy": {"name",
	## "action" (the Explore button's words), and the
	## names of its "together", "hard" and "top" pieces, none for a "solo_only" chapter, whose keepsake never
	## changes} as PlayerCopy constants,
	## "sounds": {beat ("base", "together", "hard", "top"): a cue name of
	## services/sound_cues.gd CUES}}. {} for none.
	"home_keepsake": {},
	## The scenery file under content/dressing/.
	"dressing": "",
	## The water file under content/water/: the bodies of water a world with
	## moving water builds through presentation/kit/water_bodies.gd.
	"water": "",
	## Fold the world's static scenery into a few batches.
	"fold_static": true,
	## Build the world once, unseen, while the player is idle at Home, so its
	## first open in a session finds its geometry and batches made
	## (services/world_prewarm.gd). Only for worlds whose build is heavy.
	"prewarm_world": false,
	## {event or snapshot moment: cue}: this chapter's cue over the family's, by
	## a cue name of services/sound_cues.gd CUES. "prop_fitted" is a prop fitted
	## into its socket, a moment only the snapshot shows.
	"sound_cues": {},
	## {selector control id: [its values, low to high]}: controls whose value is
	## a water level. Turning one plays the water rising or falling.
	"water_levels": {},
	## {piece kind: bool}: turns a big change kind (presentation/kit/
	## big_change.gd KINDS: its sound, the view's shake and the phone's buzz)
	## on or off for this chapter alone. A published version keeps a kind off
	## where its sound would change the version's pinned sounds.
	"big_change": {},
	## Background layers (services/sound_cues.gd LOOPS or CALLS) under the shared ambience
	## while this chapter's world is on screen.
	"beds": [],
	## The place's echo: a SoundCues.REVERBS name ("room", "well"), "" for none.
	## Subtle, on the cues and steps only (services/audio_mix.gd).
	"reverb": "",
	## The music track: a res:// path to an Ogg Vorbis file. "": the chapter's
	## own res://assets/audio/music/<key before the @>.ogg, and silence when
	## that file does not exist (Soundscape.music_track).
	"music": "",
	## {selector control id: {value: name}}: what a selector's bubble calls a
	## value, shown upper-cased, where it differs from the catalog's own value.
	## Names are PlayerCopy constants; the catalog value never changes.
	"selector_names": {},
	## {piece id: style}: pins one pad, lever, selector, goal or carried item to
	## a style (content/dressing/prop_styles.gd SLOTS "pad", "lever", "selector",
	## "goal", "carried_item"), over the dressing's and theme's pick for its slot
	## (content/dressing/piece_styles.gd). Visual only.
	"piece_styles": {},
	## {goal id: "right" or "left"}: the side of its plate a goal's noisy thing
	## stands on where there is no room behind it (content/dressing/goal_styles.gd).
	"goal_sides": {},
	## {lever id: the action button's words at that lever}, where they differ
	## from the simulation's own ("Pull lever"). PlayerCopy constants.
	"lever_actions": {},
	## {pressure pad id: a kit/props.gd spec without "at"}: a seat on the pad,
	## and whoever holds the pad sits on it while still.
	"seats": {},
	## false when the world draws every closed stair itself (folding, or under
	## water), so no stair gets the route barriers' chain and a push into a
	## closed stair never rattles (presentation/kit/route_barriers.gd). Owner
	## gates stay.
	"stair_gates": true,
	## A level id: every chapter list (the pickers, the unlock chain, Home)
	## shows this chapter's level right after that one
	## (shown_keys()). "" keeps it where its level is registered.
	"shown_after": "",
	## [catalog script, static method]: the definition written with puzzle
	## blocks (core/blocks/stage_blocks.gd) before it is expanded. Its blocks'
	## default stage copy, piece styles and water levels fill whichever of
	## those this descriptor leaves out (content/blocks/defaults.gd).
	"block_source": [],
	## The chapter's ending scene: a file name under content/endings/ (its
	## format is in services/ending_scene.gd), played in this world after its
	## last turn (presentation/ending_flow.gd). "" for none.
	"ending": "",
	## A short film the chapter opens with, once on a phone, before anyone talks: a file name there too, marked "film". "" for none.
	"opening": "",
	## What the story puts into the chapter: a file of content/story/ (its fields: content/story/layer.gd). "" for none, and for
	## every chapter while the story is off (story_on()). A newer version has the story of the one it is a "version_of".
	"story": "",
}
## The turn lengths a chapter has while it is built (scripts/new_chapter.py
## writes them into a new journey definition and every new version, all on
## open turns): one limit for every turn, 91 s, which the rules and the
## server accept for two open turns stages and more (packed turns lift the
## server's cap; scripts/chapter_tools/turn_limits.py cap_open). Play sets the
## real ones (scripts/chapter_turn_limits.py), and test_chapter_descriptors
## fails a released chapter still on these.
const DEVELOPMENT_TURN_LIMITS := {"a_ticks": 2730, "b_ticks": 2730}
## Fills in the characters' names.
const CastNames = preload("res://services/cast_names.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
## Fills a block-built chapter's default words, looks and water levels.
const BlockDefaults = preload("res://content/blocks/defaults.gd")
const REQUIRED := ["key", "family", "definition", "world", "scene", "local_path", "copy", "thumbnail", "server"]

const CHAPTERS := [
	preload("res://content/chapters/first_steps_v2.gd"),
	preload("res://content/chapters/relay_isles_v3.gd"),
	preload("res://content/chapters/high_and_low_v2.gd"),
	preload("res://content/chapters/rolling_home_v2.gd"),
	preload("res://content/chapters/a_house_for_two_v2.gd"),
	preload("res://content/chapters/conservatory_v2.gd"),
	preload("res://content/chapters/the_wishing_well_v2.gd"),
	preload("res://content/chapters/long_way_home_v3.gd"),
	preload("res://content/chapters/level_next.gd"),
	preload("res://content/chapters/turn_of_the_tide_v3.gd"),
	preload("res://content/chapters/the_falls.gd"),
	preload("res://content/chapters/fog_marsh.gd"),
	preload("res://content/chapters/high_and_low_v3.gd"),
	preload("res://content/chapters/conservatory_v3.gd"),
	preload("res://content/chapters/long_way_home_v4.gd"),
	preload("res://content/chapters/the_wishing_well_v3.gd"),
	preload("res://content/chapters/pip_school.gd"),
]

## The story of the levels, all of it on or off: what is said, who stands where, the small things about, the openings and the
## endings made for it. Off, every level is as if it had none.
const STORY := false
## "1" turns it on for a run from source (a suite, a level tool), and "shipped" starts one as a player's build with the story:
## that has it only with all its words (services/word_files.gd). A player's build never reads it.
const STORY_ENV := "AFTER_YOU_STORY"
const WordFiles = preload("res://services/word_files.gd")

## The space levels (content/space/levels.gd): in keys() once they are released; before that the editor opens one by its
## key alone, and a player's build has none.
const Space = preload("res://content/space/levels.gd")

static var _space: Dictionary = {}
static var _space_lock := Mutex.new()

## Worked out once when this file loads, then only read (workers read it too).
static var _told: bool = _tells()
static var _keys: Array[String] = _ordered_keys()
## Key -> the released version that took over from it (filled by _by_key).
static var _newer: Dictionary = {}
static var _data: Dictionary = _by_key()
## Level id that is gone -> {"by": the key in its place, "stages", "journal"} ("replaces").
static var _replaced: Dictionary = _replaced_levels()
static var _shown: Array[String] = _shown_order()

## STORY, for this run: a player's build that lost its words plays on without the story.
static func _tells() -> bool:
	var source := OS.has_feature("editor")
	if source and OS.get_environment(STORY_ENV) != "shipped": return STORY
	if not (STORY or source): return false
	var stories := CHAPTERS.map(func(file: Script) -> String: return str(file.DATA.get("story", ""))).filter(func(path: String) -> bool: return not path.is_empty())
	if WordFiles.whole(stories): return true
	push_warning("The story's words are missing or damaged, so it is off.")
	return false

static func story_on() -> bool:
	return _told or (OS.has_feature("editor") and OS.get_environment(STORY_ENV) == "1")

## A level held back (released: false) that a run from source offers as if it were released, by its level id: how a suite
## plays the game with the level in it before it is. Read once as the game starts, like STORY_ENV; a player's build never reads it.
const OFFER_ENV := "AFTER_YOU_OFFER"

static func _offered_here(key: String) -> bool:
	return OS.has_feature("editor") and OS.get_environment(OFFER_ENV) == key.get_slice("@", 0)

## Registered keys in order. A copy: callers may change it.
static func keys() -> Array[String]:
	return _keys.duplicate()

## Registered keys in the order every chapter list shows them: registry order,
## each level then moved right after its "shown_after" level. A copy.
static func shown_keys() -> Array[String]:
	return _shown.duplicate()

## The version offered in `key`'s place: the newest released version of its
## chapter once that has taken over from it ("version_of"), else `key`.
static func newest(key: String) -> String:
	while _newer.has(key): key = _newer[key]
	return key

## The levels that are gone, by level id: {"by": the key in its place, "stages", "journal"}. Read-only.
static func replaced() -> Dictionary:
	return _replaced

## The level id that has `level`'s place now: `level`, unless another one replaced it.
static func standing(level: String) -> String:
	return str(_replaced[level].by).get_slice("@", 0) if _replaced.has(level) else level

static func _replaced_levels() -> Dictionary:
	var result: Dictionary = {}
	for key: String in _data:
		var gone: Dictionary = _data[key].replaces
		if gone.is_empty(): continue
		result[gone.level] = {"by": key, "stages": gone.stages, "journal": gone.journal}
		result[gone.level].make_read_only()
	result.make_read_only()
	return result

## A chapter's keepsake on Home by its level id (the part of a key before
## "@"): {"key": the descriptor holding it, "keepsake": its home_keepsake}, or
## {} when the chapter has none.
static func home_keepsake(level: String) -> Dictionary:
	for key: String in _keys:
		if key.get_slice("@", 0) == level and not _data[key].home_keepsake.is_empty(): return {"key": key, "keepsake": _data[key].home_keepsake}
	return {}

## One chapter's descriptor with every optional field filled in, or {} if it is
## not registered. Read-only.
static func data(key: String) -> Dictionary:
	return _data.get(key, {}) if _data.has(key) or not Space.has(key) else _space_data(key)

## Registered keys and the space levels only the editor opens (every_key() is keys() in a player's build).
static func every_key() -> Array[String]:
	var result := keys()
	for key: String in Space.keys():
		if key not in result: result.append(key)
	return result

static func _space_data(key: String) -> Dictionary:
	Space.file(key)
	_space_lock.lock()
	if not _space.has(key):
		var data: Dictionary = OPTIONAL.duplicate(true)
		data.merge(Space.descriptor(key), true)
		BlockDefaults.fill(data)
		data.make_read_only()
		_space[key] = data
	var found: Dictionary = _space[key]
	_space_lock.unlock()
	return found

static func _ordered_keys() -> Array[String]:
	var result: Array[String] = []
	for file: Script in CHAPTERS: result.append(str(file.DATA.get("key", "")))
	result.append_array(Space.offered())
	result.make_read_only()
	return result

static func _shown_order() -> Array[String]:
	var levels: Array[String] = []
	var after: Dictionary = {}
	for key: String in _keys:
		var level := key.get_slice("@", 0)
		if not level in levels: levels.append(level)
		if not after.has(level) and not str(_data[key].shown_after).is_empty(): after[level] = str(_data[key].shown_after)
	# Placed once its anchor is, so one moved level may follow another.
	var placed: Array = levels.filter(func(level: String) -> bool: return not after.has(level))
	var waiting: Array = after.keys()
	while not waiting.is_empty():
		var moved: Array = waiting.filter(func(level: String) -> bool: return after[level] in placed)
		if moved.is_empty(): break
		for level: String in moved:
			placed.insert(placed.find(after[level]) + 1, level)
			waiting.erase(level)
	# An anchor that is not registered keeps the level at the end
	# (test_chapter_descriptors refuses one).
	placed.append_array(waiting)
	# The level that opens the game (opens_game) leads the list.
	for key: String in _keys:
		var level := key.get_slice("@", 0)
		if _data[key].opens_game:
			placed.erase(level)
			placed.push_front(level)
	var result: Array[String] = []
	for level: String in placed:
		for key: String in _keys:
			if key.get_slice("@", 0) == level: result.append(key)
	result.make_read_only()
	return result

## Gives a descriptor the scenes its story brings, or takes the story out of it while that is off, and a level of the story out of the lists.
static func _tell(data: Dictionary) -> void:
	if not story_on():
		data.story = ""
		if data.with_story: data.released = false
	if data.story.is_empty(): return
	var story: Dictionary = LazyScripts.fetch(data.story).DATA
	for scene: String in ["opening", "ending"]: data[scene] = story.get(scene, data[scene])

static func _by_key() -> Dictionary:
	var result: Dictionary = {}
	var written: Dictionary = {}
	for file: Script in CHAPTERS:
		var data: Dictionary = OPTIONAL.duplicate(true)
		var earlier := str(file.DATA.get("version_of", ""))
		if not earlier.is_empty(): data.merge(written[earlier].duplicate(true), true)
		data.merge(file.DATA, true)
		var key := str(data.get("key", ""))
		if not file.DATA.has("released") or _offered_here(key): data.released = true
		assert(not result.has(key), "Two chapter descriptors share the key %s" % key)
		written[key] = data.duplicate(true)
		_tell(data)
		BlockDefaults.fill(data)
		result[key] = data
		if not earlier.is_empty():
			# One of the two versions is offered and holds the Home keepsake.
			var held: Dictionary = result[earlier] if data.released else data
			held.home_keepsake = {}
			held.released = false
			if data.released: _newer[earlier] = key
	for key: String in Space.offered(): result[key] = _space_data(key).duplicate(true)
	for key: String in result:
		# The characters' names go into every word of a descriptor here ({elder}).
		result[key] = CastNames.fill_all(result[key])
		result[key].make_read_only()
	result.make_read_only()
	return result
