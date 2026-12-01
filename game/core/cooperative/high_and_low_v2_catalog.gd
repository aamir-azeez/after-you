extends RefCounted
## high-and-low@2: high-and-low@1's definition as version 2, pinned to open
## controls and open turns (core/physical/open_turns.gd: 14), so it never
## shares a record with an earlier version, its controls carry no owner, and a
## stage passes back and forth until both pips end a turn at its bell, up to
## its cap. Its turns are the fallback until the owner plays it: twice the
## longest carry-over witness turn, at least 60 s (60 s every turn;
## scripts/chapter_turn_limits.py --suggested). Its in-play hints are @1's own (the
## cooperative family's stage_hud is authored).
##
## Both pips finish at the bell, so each stage's one way across needs a way
## back for the pip that held it open. Upper Path: the blue stair still opens
## for a pip on the shore switch with the shore lever on, and a lever at the
## top of the stair opens it from the loft too, so whoever climbs first lets
## the other one up. Down and Around: the red passage still opens for a pip on
## the ledge switch with the loft lever on, and a lever in the garden opens it
## from the far side, so whoever crosses first lets the other one through.
## Each pip works a lever only it can reach (the checker's "presses alone",
## tests/test_level_checker.gd).
const Shapes = preload("res://core/cooperative/shapes.gd")
const GoalPlate = preload("res://core/goal_plate.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
## No crossing is kept owned: a stage ends with both pips at its bell, so no
## pip finishes alone whatever it can reach.
const OWNED := []
## Turns a stage may take: ten each, as both stages teach one idea.
const CAPS := {"upper-path": 10, "down-and-around": 10}
const STAIR_LEVER := {"id": "stair-top-lever", "position_cm": [-16, -128], "surface_id": "loft", "radius_cm": 28}
const GARDEN_LEVER := {"id": "garden-lever", "position_cm": [800, -112], "surface_id": "garden", "radius_cm": 28}

static func definition() -> Dictionary:
	var level: Dictionary = _base()
	level.version = 2
	OpenTurns.pin(level, CAPS)
	level.turn_limits = {"a_ticks":1800,"b_ticks":1800}
	OpenControls.open_crossings(level, OWNED)
	var upper: Dictionary = level.stages[0]
	upper.levers.append(STAIR_LEVER.duplicate(true))
	upper.gates.append({"route_id": "blue-stair", "pad_id": "", "lever_id": STAIR_LEVER.id, "ball_pad_id": ""})
	var down: Dictionary = level.stages[1]
	down.levers.append(GARDEN_LEVER.duplicate(true))
	down.gates.append({"route_id": "red-passage", "pad_id": "", "lever_id": GARDEN_LEVER.id, "ball_pad_id": ""})
	return level

# The authored base this chapter is built from.
static func _base() -> Dictionary:
	return {"schema_version":6,"simulation_version":6,"id":"high-and-low","version":1,"title":"High and Low","premium":false,
		"starts":{"p0":[-528,-128],"p1":[-288,0]},"props":[],
		"islands":[Shapes.island("shore",[-640,-240,-240,240],0),Shapes.island("loft",[-80,-240,320,240],160),Shapes.island("lower-ledge",[128,-96,576,192],0),Shapes.island("garden",[736,-176,1088,176],0)],
		"stairs":[{"id":"blue-stair","rect_cm":[-240,-48,-80,48],"axis":"x","from_surface":"shore","to_surface":"loft","from_height_cm":0,"to_height_cm":160,"owner_slot":"p1"}],
		"bridges":[Shapes.bridge("lower-causeway",[-240,96,128,192],"shore","lower-ledge","p0"),Shapes.bridge("red-passage",[576,-48,736,48],"lower-ledge","garden","p0")],
		"drops":[{"id":"loft-hole","rect_cm":[216,24,264,72],"surface_id":"loft","destination_surface":"lower-ledge","height_cm":0,"requires_lever":"loft-lever"}],
		"stages":[{
			"id":"upper-path","version":1,"first_player_slot":"p0","kind":"hold_switch","levers":[Shapes.goal("shore-lever",[-544,112],"shore","p0")],"ball_pads":[],
			"pressure_pads":[Shapes.pad("lower-switch",[-448,-128],"shore","p0")],
			"gates":[{"route_id":"blue-stair","pad_id":"lower-switch","lever_id":"shore-lever","ball_pad_id":""}],
			"source_policy":{"kind":"hold_switch","pad_id":"lower-switch","lever_id":"shore-lever","minimum_hold_ticks":15},
			"goal_policy":{"kind":"ring"},"goal":GoalPlate.plated(Shapes.goal("loft-bell",[160,-128],"loft","p1")),
			"receiver_route_cm":[[-288,0],[160,0],[160,-128]],"receiver_action_ticks":1,
			"hint_a":"Help your partner reach the loft.",
			"hint_b":"Reach the bell above."
		},{
			"id":"down-and-around","version":1,"first_player_slot":"p1","kind":"hold_switch","ball_pads":[],
			"levers":[Shapes.goal("loft-lever",[240,-128],"loft","p1")],
			"pressure_pads":[Shapes.pad("lower-ledge-switch",[448,48],"lower-ledge","p1")],
			"gates":[{"route_id":"lower-causeway","pad_id":"lower-ledge-switch","lever_id":"loft-lever","ball_pad_id":""},{"route_id":"red-passage","pad_id":"lower-ledge-switch","lever_id":"loft-lever","ball_pad_id":""}],
			"source_policy":{"kind":"hold_switch","pad_id":"lower-ledge-switch","lever_id":"loft-lever","minimum_hold_ticks":15},
			"goal_policy":{"kind":"ring"},"goal":GoalPlate.plated(Shapes.goal("garden-bell",[912,0],"garden","p0")),
			"receiver_route_cm":[[-448,144],[448,144],[448,0],[912,0]],"receiver_action_ticks":1,
			"hint_a":"Open a way through the lower islands.",
			"hint_b":"Reach the garden bell."
		}]}
