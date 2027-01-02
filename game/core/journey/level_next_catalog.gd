extends RefCounted
## Level Next: five stages on the pieces rules (20, core/physical/pieces_rules.gd), each with a rolling deck
## (core/blocks/stage_blocks.gd rolling_deck). The places a deck stops at are spaced to suit its drawn wheels
## (presentation/kit/pieces/cart.gd): a roll that tips the deck turns them an odd number of half turns.
## All sizes in cm. No player words here: they are the descriptor's stage_copy.

const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const CAPS := {"next-one": 20, "next-two": 10, "next-three": 20, "next-four": 10, "next-five": 20}
const HIGH := 240
## The far side of the track (z) from the near edge the deck meets, and where what is worked at the edge stands.
const BACK := -475
const EDGE := -75
const AT_EDGE := -130
## How far left and right of its post a pull is taken.
const PULL_OUT := 60
const PARCEL := {"item_id": "parcel", "carried": true}

static func definition() -> Dictionary:
	return PiecesRules.pin(StageBlocks.expand(source()), CAPS)

static func source() -> Dictionary:
	var level := {"schema_version": 7, "simulation_version": 9, "id": "level-next", "version": 1, "premium": true, "closing_ticks": 30,
		"turn_limits": {"a_ticks":3600,"b_ticks":3600},
		"starts": {"p0": {"position_cm": [200, -280], "height_cm": 0, "surface_id": "low-1"}, "p1": {"position_cm": [320, -240], "height_cm": 0, "surface_id": "low-1"}},
		"props": [], "drops": [],
		"items": [{"id": "parcel", "at": "islet-rest"}],
		"item_spots": [{"id": "islet-rest", "surface_id": "islet", "position_cm": [6340, 320], "height_cm": 0}],
		"islands": [
			_bank("low-1", 0, 1390, 0), _bank("high-1", 1500, 2100, HIGH),
			_bank("low-2", 2520, 3390, 0), _bank("high-2", 3650, 4250, HIGH),
			_bank("low-3", 4670, 5540, 0), _bank("high-3", 5800, 6620, HIGH), {"id": "islet", "rect_cm": [5960, 75, 6460, 475], "height_cm": 0},
			_bank("edge-3", 6620, 7020, HIGH, -225), _bank("low-4", 7280, 7680, 0), _bank("high-4", 7940, 8540, HIGH),
			_bank("edge-4", 8540, 8940, HIGH, -225), _bank("low-5", 9200, 9780, 0), _bank("shore", 10470, 11250, 0)],
		"bridges": [],
		"stairs": [
			_stair("slope-1", 2100, 2520, "high-1", "low-2"), _stair("slope-2", 4250, 4670, "high-2", "low-3"),
			_stair("ladder-2", 3390, 3650, "low-2", "high-2", true), _stair("ladder-3", 5540, 5800, "low-3", "high-3", true),
			_stair("down-4", 7020, 7280, "edge-3", "low-4", true), _stair("ladder-4", 7680, 7940, "low-4", "high-4", true),
			_stair("down-5", 8940, 9200, "edge-4", "low-5", true)],
		"stages": []}
	_stage(level, "next-one", {"places": [300, 960, 1620], "start": "up-0", "held": {0: {"lever_id": "wedge"}}, "floors": ["low-1", "high-1"], "posts": {"low-1": 720, "high-1": 1960}}, [
		_lever("wedge", "low-1", [430, AT_EDGE], 0),
		_goal("one-goal", [1630, -330], "high-1", HIGH, {})])
	_stage(level, "next-two", {"places": [3000, 3660], "start": "up-0", "wet": {0: _wet("sluice-2")}, "floors": ["low-2", "high-2"], "posts": {"low-2": 2880, "high-2": 4070}}, [
		{"block": "open_route", "routes": ["slope-1"]},
		_sluice("sluice-2", "low-2", [3130, AT_EDGE], "IN"),
		_ladder("rolled-2", "high-2", [3710, -160], "ladder-2"),
		_goal("two-goal", [3880, -330], "high-2", HIGH, {})])
	_stage(level, "next-three", {"places": [5150, 5810], "start": "down-0", "wet": {0: _wet("sluice-3")}, "floors": ["low-3", "high-3"], "posts": {"low-3": 5030, "high-3": 6240}}, [
		{"block": "open_route", "routes": ["slope-2"]},
		_sluice("sluice-3", "low-3", [5280, AT_EDGE], "OUT"),
		_ladder("rolled-3", "high-3", [5860, -160], "ladder-3"),
		_goal("three-goal", [6030, -380], "high-3", HIGH, PARCEL)])
	_stage(level, "next-four", {"places": [6630, 7290, 7950], "start": "down-1", "floors": ["edge-3", "high-4"], "posts": {"high-3": 6240, "low-4": 7405, "high-4": 8380}}, [
		{"block": "open_route", "routes": ["down-4"]},
		_ladder("rolled-4", "high-4", [8000, -160], "ladder-4"),
		_goal("four-goal", [8170, -380], "high-4", HIGH, PARCEL)], [6790, -255, "edge-3"])
	_stage(level, "next-five", {"places": [8550, 9210, 10310], "start": "up-1", "wet": {1: _wet("sluice-5")}, "floors": ["edge-4", "shore"], "posts": {"high-4": 8380, "low-5": 9330, "shore": 11040}}, [
		{"block": "open_route", "routes": ["down-5"]},
		_sluice("sluice-5", "low-5", [9690, AT_EDGE], "OUT"),
		_goal("five-goal", [10800, -250], "shore", 0, PARCEL, [10800, -130])], [8710, -255, "edge-4"])
	return level

## Adds stage `id` and its cart: `cart` is rolling_deck's spec with "posts" {floor: x of its pull post}. `mark`: where the
## item is thrown from onto the deck up at the first place, [x, z, floor].
static func _stage(level: Dictionary, id: String, cart: Dictionary, blocks: Array, mark: Array = []) -> void:
	var short := id.trim_prefix("next-")
	var pulls: Array = []
	for floor: String in cart.posts:
		for way: int in [-1, 1]:
			pulls.append({"id": "%s-%s-%s" % [short, floor, "on" if way == 1 else "back"], "at": [int(cart.posts[floor]) + way * PULL_OUT, AT_EDGE], "surface": floor, "height": _height(floor), "way": way})
	var made := StageBlocks.rolling_deck({"id": "cart-" + short, "places": cart.places, "z": 0, "size": [140, 150], "up": [160, HIGH], "down": [300, 0], "start": cart.start,
		"wet": cart.get("wet", {}), "held": cart.get("held", {}), "pulls": pulls, "from": cart.floors[0], "to": cart.floors[1], "pace": 200})
	level.bridges.append_array(made.bridges)
	var goal: Array = blocks.back().at
	var stage := {"id": id, "version": 1, "first_player_slot": "p0", "kind": "route_endpoint", "controls": [], "levers": [], "pressure_pads": [], "ball_pads": [],
		"gates": [], "entry_latch_routes": [], "source_policy": {"kind": "route_endpoint", "when": {}}, "receiver_route_cm": [goal.duplicate()], "receiver_action_ticks": 2,
		"blocks": made.blocks + blocks}
	if not mark.is_empty():
		var landing := "deck-" + short
		level.item_spots.append({"id": landing, "surface_id": "cart-%s-up-0" % short, "position_cm": [int(cart.places[0]) + 160, 0], "height_cm": HIGH})
		stage["throws"] = [{"id": "toss-" + short, "mark": {"surface_id": mark[2], "position_cm": [mark[0], mark[1]], "height_cm": HIGH, "radius_cm": 40}, "to": landing, "flight_ticks": 30, "catch_cm": 70}]
	level.stages.append(stage)

static func _height(floor: String) -> int:
	return HIGH if floor.begins_with("high") or floor.begins_with("edge") else 0

static func _wet(sluice: String) -> Dictionary:
	return {"control_id": sluice, "value": "IN"}

static func _sluice(id: String, floor: String, at: Array, initial: String) -> Dictionary:
	return {"block": "selector", "id": id, "at": at, "surface": floor, "owner": "p0", "values": ["OUT", "IN"], "initial": initial}

## A ladder rolled up until the lever at its head lets it down, for good.
static func _ladder(lever: String, floor: String, at: Array, stair: String) -> Dictionary:
	return {"block": "relay_lever", "lever": _lever(lever, floor, at, HIGH).merged({"once": true}), "routes": [stair]}

static func _lever(id: String, floor: String, at: Array, height: int) -> Dictionary:
	return {"block": "lever", "id": id, "at": at, "surface": floor, "owner": "p0", "height": height}

## `pedestal`: where the goal's item is set down, when not straight in front of it.
static func _goal(id: String, at: Array, floor: String, height: int, when: Dictionary, pedestal: Array = []) -> Dictionary:
	return {"block": "ring_bell", "id": id, "at": at, "surface": floor, "owner": "p1", "height": height, "radius": 60, "plate": true, "when": when}.merged({} if pedestal.is_empty() else {"pedestal": pedestal})

static func _bank(id: String, from: int, to: int, height: int, edge: int = EDGE) -> Dictionary:
	return {"id": id, "rect_cm": [from, BACK, to, edge], "height_cm": height}

## A stair along the track from the floor on its left to the one on its right; `hands`: a ladder.
static func _stair(id: String, from: int, to: int, left: String, right: String, hands: bool = false) -> Dictionary:
	var heights := [left, right].map(_height)
	var stair := {"id": id, "rect_cm": [from, -360, to, -226], "axis": "x", "from_surface": left, "to_surface": right, "from_height_cm": heights[0], "to_height_cm": heights[1]}
	if hands: stair["hands"] = true
	return stair
