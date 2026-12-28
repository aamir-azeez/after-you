extends RefCounted
## The space levels: one slot each, level_01.gd to level_12.gd in this folder. A slot's level is there once its file is,
## and gone once it is deleted; nothing else names it. Its key is space-<slot>@1, its scene level_<slot>.tscn.
##
## A level file gives (content/space/level_01.gd is the pattern):
##   const TITLE, SUMMARY, COMPLETION   its words
##   const STAGES := {stage id: {"title", "hint_a", "hint_b"}}
##   const PIECES := {piece id: style}  (optional, content/dressing/prop_styles.gd)
##   static func source() -> Dictionary the level in puzzle blocks (core/blocks/stage_blocks.gd); "gravity" is "low" unless it says otherwise
##   static var DATA := Kit.dressing({...})  its scenery (content/space/kit.gd)
##   const ROUTE := {stage id: {"turns": [steps, ...]}}  a way to finish it (tests/space/play.gd)
##   const ALSO := {stage id: [{"name", "turns"}]}  (optional) other ways through, checked like ROUTE
##   const BOOSTS := {floor id: why}    (optional) floors a pip is meant to reach off its friend's head
##                                      (184 cm up); a reason that starts "Skill: " is only for off a friend in the air (284 cm), a short
##                                      cut for good timing (core/physical/low_gravity.gd), never the only way
##   const CLIMBS := {floor id: why}    (optional) floors one pip is meant to get up to with no help
##   const STUCK := {stage id: {"out", "turns"} and "from" or "at", "on"}  (optional) a corner two pips can get into, and the way out,
##                                      played: "from" {"players", "items": {id: [x, z, floor]}} puts them in it, else they play into it by turn "at"
##   const RESTS := [throw ids]        (optional) throws that wait where they land, so nobody has to catch them
##   const ENDING                       (optional) its last scene (services/ending_scene.gd): the data itself, or the name of
##                                      a file under content/endings
##   const WORLD, THUMBNAIL             (optional) its own world or picture
##
## They are offered only when content/chapters/space.gd is released, as the test build makes it. The editor (tests and
## tools) opens them by key all the same; a player's build never loads one.
const SWITCH = preload("res://content/chapters/space.gd")
const Kit = preload("res://content/space/kit.gd")
const Sets = preload("res://content/space/sets.gd")
const Adrift = preload("res://content/space/adrift.gd")
const StageFloors = preload("res://core/stage_floors.gd")
const Solid = preload("res://core/solid_footprint.gd")
const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SLOTS := 12
const PREFIX := "space-"
const FILE := "res://content/space/level_%02d.gd"
const TURN_CAP := 10

static var _lock := Mutex.new()
static var _definitions: Dictionary = {}
static var _files_lock := Mutex.new()
static var _files: Dictionary = {}

static func released() -> bool: return bool(SWITCH.DATA.released)

## Every slot with a level in it; none in a player's build.
static func keys() -> Array[String]:
	var found: Array[String] = []
	if not released() and not OS.has_feature("editor"): return found
	for slot in range(1, SLOTS + 1):
		if ResourceLoader.exists(FILE % slot): found.append("%s%02d@1" % [PREFIX, slot])
	return found

## The ones the chapter lists show.
static func offered() -> Array[String]:
	return keys() if released() else ([] as Array[String])

static func has(key: String) -> bool:
	return key.begins_with(PREFIX) and key in keys()

## `key`'s own file, kept once loaded. Asked for before any lock here is taken: another thread's load can wait for the main one.
static func file(key: String) -> Script:
	_files_lock.lock()
	var held: Script = _files.get(key)
	_files_lock.unlock()
	if held != null: return held
	held = LazyScripts.fetch(FILE % int(key.get_slice("@", 0).trim_prefix(PREFIX)))
	_files_lock.lock()
	_files[key] = held
	_files_lock.unlock()
	return held

static func _own(key: String, name: String, otherwise: Variant) -> Variant:
	return file(key).get_script_constant_map().get(name, otherwise)

## The descriptor's "ending": the level's ENDING names a file under content/endings, or is the scene's data in the level file.
static func _ending(key: String) -> String:
	var ending: Variant = _own(key, "ENDING", null)
	if ending is String: return ending
	return FILE % int(key.get_slice("@", 0).trim_prefix(PREFIX)) if ending != null else ""

## The chapter descriptor (content/chapters/index.gd) of `key`, its optional fields for the index to fill.
static func descriptor(key: String) -> Dictionary:
	var slot := int(key.get_slice("@", 0).trim_prefix(PREFIX))
	return {
		"key": key, "family": "journey", "released": released(),
		"definition": ["res://content/space/levels.gd", "definition", key], "block_source": ["res://content/space/levels.gd", "source", key],
		"world": _own(key, "WORLD", "res://presentation/space_world.gd"), "scene": "res://content/space/level_%02d.tscn" % slot,
		"local_path": "user://space-%02d-v1.json" % slot,
		"copy": {"title": _own(key, "TITLE", ""), "summary": _own(key, "SUMMARY", ""), "completion": _own(key, "COMPLETION", "")},
		"stage_copy": _own(key, "STAGES", {}), "piece_styles": _own(key, "PIECES", {}).duplicate(),
		"thumbnail": _own(key, "THUMBNAIL", "res://assets/chapter_thumbnails/space.png"),
		"dressing": FILE % slot, "ending": _ending(key), "server": {"flag": "", "max_branches": 7},
		"letter": {"stamp": "daisy", "address": [_own(key, "TITLE", ""), "Space"], "postmark": "Space", "signoff": PlayerCopy.LETTER_SEE_YOU_SOON},
	}

## The level as its file writes it, with what every space level shares.
static func source(key: String) -> Dictionary:
	var level: Dictionary = file(key).source()
	level.merge({"schema_version": 7, "simulation_version": 9, "id": key.get_slice("@", 0), "version": 1, "premium": false, "closing_ticks": 30,
		"turn_limits": {"a_ticks": 2730, "b_ticks": 2730}, "props": [], "drops": [], "items": [], "item_spots": [], "bridges": [], "stairs": [], "obstacles": []})
	for index in range(level.stages.size()):
		for block: Dictionary in level.stages[index].get("blocks", []):
			if block.block == "ring_bell": level.stages[index].merge({"receiver_route_cm": [block.at.duplicate()]})
		level.stages[index].merge({"version": 1, "first_player_slot": "p0" if index % 2 == 0 else "p1", "kind": "route_endpoint", "controls": [], "levers": [], "pressure_pads": [],
			"ball_pads": [], "gates": [], "entry_latch_routes": [], "source_policy": {"kind": "route_endpoint", "when": {}}, "receiver_action_ticks": 2, "throws": []})
	return level

static func definition(key: String) -> Dictionary:
	if not has(key): return {}
	file(key)
	_lock.lock()
	if not _definitions.has(key): _definitions[key] = _definition(key)
	var made: Dictionary = _definitions[key].duplicate(true)
	_lock.unlock()
	return made

static func _definition(key: String) -> Dictionary:
	var made := source(key)
	var gravity: Variant = made.get("gravity", "low")
	made.erase("gravity")
	var caps: Dictionary = {}
	for stage: Dictionary in made.stages: caps[str(stage.id)] = TURN_CAP
	var level := PiecesRules.pin(StageBlocks.expand(made), caps)
	level["gravity"] = gravity
	var data: Dictionary = file(key).DATA
	for stage: Dictionary in level.stages:
		stage["scenery"] = Solid.scenery(Kit.standing(data, str(stage.id)) + _rock_posts(level, stage, _own(key, "PIECES", {})) + _signals(stage, _own(key, "PIECES", {})))
		# What floats beside it, laid out once everything else stands.
		var here := StageFloors.of(level, stage)
		stage["adrift"] = Adrift.lay(here, stage, data)
		stage.scenery.append_array(Solid.scenery(Adrift.shapes(stage.adrift, data, here.islands)))
	return level

## What stands beside a board or a lever drawn by the level's set (content/space/sets.gd "pad", "lever").
static func _signals(stage: Dictionary, pieces: Dictionary) -> Array:
	var found: Array = []
	for slot: Array in [["pad", stage.get("pressure_pads", [])], ["lever", stage.get("levers", [])]]:
		for piece: Dictionary in slot[1]:
			var kind := str(pieces.get(str(piece.id), ""))
			if not Sets.row(kind).get(slot[0], {}).has("beside"): continue
			var beside: Array = Sets.row(kind)[slot[0]].beside
			var spec := {"kind": kind, "surface": str(piece.surface_id), "at": [int(piece.position_cm[0]) + roundi(float(beside[0]) * 100.0), int(piece.position_cm[1]) + roundi(float(beside[1]) * 100.0)]}
			spec["solid"] = Kit.solid(spec)
			if not spec.solid.is_empty(): found.append(spec)
	return found

static func _rock_posts(level: Dictionary, stage: Dictionary, pieces: Dictionary) -> Array:
	var found: Array = []
	for platform: Dictionary in stage.get("platforms", []):
		if str(pieces.get(str(platform.id), "")) != "rock": continue
		var high: Dictionary = {}
		for bridge: Dictionary in level.bridges:
			if str(bridge.id) in platform.stops and (high.is_empty() or int(bridge.height_cm) > int(high.height_cm)): high = bridge
		var rect: Array = high.rect_cm
		var floor_id := ""
		var toward := -1
		for island: Dictionary in level.islands:
			if str(island.id) not in [str(high.from_surface), str(high.to_surface)] or int(island.height_cm) != int(high.height_cm): continue
			floor_id = str(island.id)
			toward = -1 if int(island.rect_cm[3]) <= int(rect[1]) else 1
		var side := -1
		for pad: Dictionary in stage.pressure_pads:
			for gate: Dictionary in stage.gates:
				if str(gate.route_id) == str(high.id) and str(pad.id) in JSON.stringify(gate.get("when", {})) and int(pad.position_cm[0]) * 2 > int(rect[0]) + int(rect[2]): side = 1
		if not floor_id.is_empty(): found.append(Kit.rock_post(rect, floor_id, side, toward))
	return found

## Each stage's steps, played by the rules a new run takes (pips bonk).
static func route(key: String) -> Dictionary:
	var stages: Dictionary = _own(key, "ROUTE", {}).duplicate()
	for id: String in stages: stages[id] = stages[id].merged(_newest())
	return stages

static func also(key: String) -> Dictionary:
	var stages: Dictionary = _own(key, "ALSO", {}).duplicate()
	for id: String in stages: stages[id] = stages[id].map(func(way: Dictionary) -> Dictionary: return way.merged(_newest()))
	return stages

static func _newest() -> Dictionary: return {"rules": OpenControls.played(OpenControls.PIECES_RULES_VERSION).back()}

## BOOSTS or CLIMBS (`list`): {floor id: why}.
static func allowed(key: String, list: String) -> Dictionary:
	var own: Variant = _own(key, list, {})
	# A bare list gives no reasons, which the check fails (tests/test_space_levels.gd).
	return own if own is Dictionary else own.reduce(func(made: Dictionary, id: String) -> Dictionary: return made.merged({id: ""}), {})
