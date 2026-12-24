extends RefCounted
## a-house-for-two@2: A House for Two on open turns with the shared ball
## (core/physical/open_turns.gd pins a level with a ball to 21, runtime.gd
## _shared_ball). Its controls carry no owner, either pip pushes the ball in
## any turn, live or as a memory, and a stage passes back and forth until both
## pips end a turn at its bell, up to its cap. Its turns are the fallback
## until the owner plays it: twice the longest carry-over witness turn, at
## least 60 s (60 s every turn; scripts/chapter_turn_limits.py --suggested). Its
## in-play hints are the cooperative family's own (its stage_hud is authored).
##
## The ball is still the idea; only what open play needs changed. Open the
## House: the ball still opens the way into the workshop and, on the stair
## weight, the loft stairs, but the stairs now need a pip on the workshop step
## (away from them) where they needed the workshop lever, so one holds them
## while the other climbs, and a lever at the top of the stairs lets the
## holder up. The Room Below: the passage to the lower hall now opens for a
## pip on the hall step (away from it) where it opened with the loft lever,
## which still opens the hatch, so one drops into the hall and holds the
## passage while the other rolls the ball through to the sunroom weight. The
## hand-off mark is gone (no offer or claim on the shared ball).
##
## Every crossing is open only while its step, lever or ball holds it: let go, it
## warns and shuts, and a pip shut in is the players' to free in later turns.
const OpenControls = preload("res://core/physical/open_controls.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
## No crossing is kept owned: no stage can be finished by one pip whatever it reaches.
const OWNED := []
## Turns a stage may take: ten each, as each stage teaches one idea.
const CAPS := {"open-the-house": 10, "the-room-below": 10}
## The Room Below starts with every crossing shut: the hatch is its own way down from
## the loft. Only if the pips left the ball back in the foyer does the entry bridge
## stay, as that stage has nothing to open it with (stage_catalog.gd carried_crossings).
const CARRIED := {"open-the-house": {"workshop-entry": ["foyer", "workshop-entry"]}}
const WORKSHOP_STEP := {"id": "workshop-step", "position_cm": [140, -50], "surface_id": "workshop", "radius_cm": 32}
const STAIR_LEVER := {"id": "stair-top-lever", "position_cm": [416, -118], "surface_id": "loft", "radius_cm": 28}
const HALL_STEP := {"id": "hall-step", "position_cm": [442, 50], "surface_id": "lower-hall", "radius_cm": 32}

static func definition() -> Dictionary:
	var level: Dictionary = _base_definition().duplicate(true)
	level.version = 2
	OpenTurns.pin(level, CAPS)
	level.turn_limits = {"a_ticks":2700,"b_ticks":2700}
	OpenControls.open_crossings(level, OWNED)
	var house: Dictionary = level.stages[0]
	house.pressure_pads = [WORKSHOP_STEP.duplicate(true)]
	house.levers.append(STAIR_LEVER.duplicate(true))
	for gate: Dictionary in house.gates:
		if gate.route_id == "loft-stairs":
			gate.lever_id = ""
			gate.pad_id = WORKSHOP_STEP.id
	house.gates.append({"route_id": "loft-stairs", "pad_id": "", "ball_pad_id": "", "lever_id": STAIR_LEVER.id})
	house.source_policy = {"kind": "hold_switch", "pad_id": WORKSHOP_STEP.id, "prop_id": "house-ball", "minimum_hold_ticks": 15}
	var below: Dictionary = level.stages[1]
	below.erase("handoff")
	below.pressure_pads = [HALL_STEP.duplicate(true)]
	for gate: Dictionary in below.gates:
		if gate.route_id == "lower-hall-passage":
			gate.lever_id = ""
			gate.pad_id = HALL_STEP.id
	below.source_policy = {"kind": "hold_switch", "pad_id": HALL_STEP.id, "prop_id": "house-ball", "minimum_hold_ticks": 15}
	_spread(level)
	return level

# The authored base this chapter is built from.
const GoalPlate = preload("res://core/goal_plate.gd")

static func _base_definition() -> Dictionary:
	return {
		"schema_version": 6, "simulation_version": 6, "id": "a-house-for-two", "version": 1,
		"title": "A House for Two", "premium": true,
		"starts": {"p0": [-528,112], "p1": [-528,-112]},
		"islands": [
			_base_island("foyer", [-640,-256,-192,256], 0),
			_base_island("workshop", [-128,-256,192,256], 0),
			_base_island("loft", [384,-256,632,0], 160),
			_base_island("lower-hall", [384,-256,704,256], 0),
			_base_island("sunroom", [768,-256,1152,256], 0)],
		"bridges": [
			_base_bridge("workshop-entry", [-192,64,-128,160], "foyer", "workshop", "p0"),
			_base_bridge("workshop-return", [-192,-160,-128,-64], "foyer", "workshop"),
			_base_bridge("lower-hall-passage", [192,-48,384,48], "workshop", "lower-hall"),
			_base_bridge("sunroom-entry", [704,-48,768,48], "lower-hall", "sunroom")],
		"stairs": [{"id": "loft-stairs", "rect_cm": [192,-160,384,-64], "axis": "x",
			"from_surface": "workshop", "to_surface": "loft", "from_height_cm": 0, "to_height_cm": 160, "owner_slot": "p1"}],
		"drops": [{"id": "loft-hatch", "rect_cm": [448,-72,512,-8], "surface_id": "loft",
			"destination_surface": "lower-hall", "height_cm": 0, "requires_lever": "loft-lever"}],
		"props": [{"id": "house-ball", "kind": "ball", "position_cm": [-448,112], "surface_id": "foyer", "radius_cm": 20}],
		"obstacles": [{"id": "workshop-bench", "rect_cm": [-40,-16,32,80], "surface_id": "workshop"}],
		"stages": [_base_open_house(), _base_room_below()]}

static func _base_open_house() -> Dictionary:
	return {
		"id": "open-the-house", "version": 1, "title": "Open the House", "first_player_slot": "p0", "kind": "weight_switch",
		"pressure_pads": [],
		"ball_pads": [_base_ball_pad("entry-weight", [-246,112], "foyer"), _base_ball_pad("stair-weight", [142,-165], "workshop")],
		"levers": [_base_goal("workshop-lever", [-112,0], "workshop", "p0")],
		"gates": [
			_base_gate("workshop-entry", "entry-weight"),
			_base_gate("workshop-entry", "", "workshop-lever"),
			_base_gate("workshop-return", "", "workshop-lever"),
			_base_gate("loft-stairs", "stair-weight", "workshop-lever")],
		"source_policy": {"kind": "weight_switch", "ball_pad_id": "stair-weight", "prop_id": "house-ball",
			"lever_id": "workshop-lever", "minimum_hold_ticks": 15},
		"goal_policy": {"kind": "ring"}, "goal": GoalPlate.plated(_base_goal("loft-bell", [576,-128], "loft", "p1")),
		"receiver_route_cm": [[-528,-112],[-528,-192],[-240,-192],[-240,-112],[128,-112],[576,-112],[576,-128]],
		"receiver_action_ticks": 1,
		"hint_a": "There's more than one way through the workshop.",
		"hint_b": "Go to the bell in the loft."}

static func _base_room_below() -> Dictionary:
	return {
		"id": "the-room-below", "version": 1, "title": "The Room Below", "first_player_slot": "p1", "kind": "offer_ball",
		"pressure_pads": [], "ball_pads": [_base_ball_pad("sunroom-weight", [664,30], "lower-hall")],
		"levers": [_base_goal("loft-lever", [560,-36], "loft", "p1")],
		"gates": [_base_gate("lower-hall-passage", "", "loft-lever"), _base_gate("sunroom-entry", "sunroom-weight")],
		"source_policy": {"kind": "offer_ball", "prop_id": "house-ball", "lever_id": "loft-lever", "release_socket_id": "lower-hall-handoff"},
		"handoff": {"id": "lower-hall-handoff", "position_cm": [464,0], "surface_id": "lower-hall", "radius_cm": 36, "owner_slot": "p1"},
		"goal_policy": {"kind": "ring"}, "goal": GoalPlate.plated(_base_goal("sunroom-bell", [960,112], "sunroom", "p0")),
		"receiver_route_cm": [[416,0],[560,0],[560,96],[656,96],[656,0],[960,0],[960,112]],
		"receiver_action_ticks": 2,
		"hint_a": "Look for a way down and retrieve the ball.",
		"hint_b": "Open the sunroom."}

static func _base_island(id: String, rect: Array, height: int) -> Dictionary:
	return {"id": id, "rect_cm": rect, "height_cm": height}

static func _base_bridge(id: String, rect: Array, from: String, to: String, owner: String = "") -> Dictionary:
	return {"id": id, "rect_cm": rect, "from_surface": from, "to_surface": to, "height_cm": 0, "owner_slot": owner}

static func _base_ball_pad(id: String, at: Array, surface: String) -> Dictionary:
	return {"id": id, "position_cm": at, "surface_id": surface, "radius_cm": 36, "prop_id": "house-ball"}

static func _base_goal(id: String, at: Array, surface: String, owner: String) -> Dictionary:
	return {"id": id, "position_cm": at, "surface_id": surface, "radius_cm": 28, "owner_slot": owner}

static func _base_gate(route: String, pad: String = "", lever: String = "") -> Dictionary:
	return {"route_id": route, "pad_id": "", "ball_pad_id": pad, "lever_id": lever}
## The rooms spread out (2026-11-29): a plank bridge that a pad, lever or ball
## holds shut hangs slack, and the old 64 cm gaps (foyer to workshop, hall to
## sunroom) read as a hop, so every crossing spans 192 cm
## (tests/test_level_checker.gd MIN_SPAN_CM asks 160). The workshop, the loft
## and the hall move 128 cm east and the sunroom 256; every crossing, stair,
## hatch, bench, control and goal moves with its room.
const SHIFT := {"workshop": 128, "loft": 128, "lower-hall": 128, "sunroom": 256}
const CROSSINGS := {
	"workshop-entry": [-192, 64, 0, 160], "workshop-return": [-192, -160, 0, -64],
	"lower-hall-passage": [320, -48, 512, 48], "sunroom-entry": [832, -48, 1024, 48], "loft-stairs": [320, -160, 512, -64],
}

static func _spread(level: Dictionary) -> void:
	for island: Dictionary in level.islands: island.rect_cm = _moved(island.rect_cm, island.id)
	for route: Dictionary in level.bridges + level.stairs: route.rect_cm = CROSSINGS[route.id].duplicate()
	for field: String in ["drops", "obstacles"]:
		for thing: Dictionary in level.get(field, []): thing.rect_cm = _moved(thing.rect_cm, thing.surface_id)
	for stage: Dictionary in level.stages:
		for field: String in ["levers", "pressure_pads", "ball_pads"]:
			for spot: Dictionary in stage.get(field, []): _shift(spot)
		_shift(stage.goal)
		for point: Array in stage.receiver_route_cm:
			point[0] = int(point[0]) + (0 if int(point[0]) <= -160 else (128 if int(point[0]) <= 736 else 256))

static func _moved(rect: Array, surface: String) -> Array:
	var by: int = SHIFT.get(surface, 0)
	return [int(rect[0]) + by, int(rect[1]), int(rect[2]) + by, int(rect[3])]

static func _shift(spot: Dictionary) -> void:
	spot.position_cm = [int(spot.position_cm[0]) + int(SHIFT.get(spot.surface_id, 0)), int(spot.position_cm[1])]
