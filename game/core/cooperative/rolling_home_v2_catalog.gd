extends RefCounted
## rolling-home@2: Rolling Home on open turns with the shared ball
## (core/physical/open_turns.gd pins a level with a ball to 17, runtime.gd
## _shared_ball). Its controls carry no owner, either pip pushes the ball in any
## turn, live or as a memory, and a stage passes back and forth until it ends:
## both pips at the far bell, then the ball in its cradle with both pips home.
## Its turns are the fallback until the owner plays it: twice the longest
## carry-over witness turn, at least 60 s (60 s every turn;
## scripts/chapter_turn_limits.py --suggested). Its in-play hints are the
## cooperative family's own (its stage_hud is authored).
##
## The ball is still the idea; only what open play needs changed. Weight of a
## Friend: the shore bridge lowers for a pip on the shore step, away from it,
## so one holds it while the other rolls the ball over onto the heavy pad,
## which now sits across on the middle island and holds the bridge for the
## one left behind (and with the lever, the far bridge, as before). Bring It
## Home: the home bridge lowers for a pip on the far step, away from it, so one
## holds it while the other rolls the ball over onto the home pad, which holds
## it for the one left behind; then the ball goes in its cradle. The two
## levers that opened the home bridge are gone (either pip could pull both),
## and so are the far bank's two pip lanes (hidden per-pip ownership) and the
## hand-off mark (no offer or claim on the shared ball).
##
## Every crossing is open only while its step or its ball holds it: let go, it
## warns and shuts, and a pip left behind is the players' to free in later turns
## (owner, 2026-12-20: no generous carry-over). Bring It Home starts with the one
## bridge it cannot do without (CARRIED). It ends with the ball in its cradle and both pips on
## the plate of the bell beside it (the stage's "bell").
const Shapes = preload("res://core/cooperative/shapes.gd")
const GoalPlate = preload("res://core/goal_plate.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
## No crossing is kept owned: no stage can be finished by one pip whatever it reaches.
const OWNED := []
## Turns a stage may take: ten each, as each stage teaches one idea.
const CAPS := {"weight-of-a-friend": 10, "bring-it-home": 10}
const SHORE_STEP := {"id": "shore-step", "position_cm": [-362, -20], "surface_id": "shore", "radius_cm": 32}
## "snap": every ball pad now holds the ball (runtime.gd _ball_holders); the key stays only so the definition hash and the server copy do not move.
const HEAVY_PAD := {"snap": true, "id": "heavy-pad", "position_cm": [-24, 0], "surface_id": "middle", "radius_cm": 36, "prop_id": "round-ball"}
const FAR_STEP := {"id": "far-step", "position_cm": [902, -30], "surface_id": "far-bank", "radius_cm": 32}
## Where the final island's bell stands: clear of the cradle's bed, the pad and the island's edge.
const HOME_BELL_CM := [1296, 148]
## Bring It Home starts with the ball on the middle island, off which only the far
## bridge leads, and has nothing there to hold it open (stage_catalog.gd carried_crossings).
const CARRIED := {"weight-of-a-friend": {"middle-far": ["middle", "middle-far"]}}
## Unused; the "ball_held" key stays only so the definition hash and the server copy do not move.
const BALL_HELD := ["shore-middle", "middle-far", "far-home"]
const HOME_PAD := {"snap": true, "id": "home-pad", "position_cm": [1176, 0], "surface_id": "home", "radius_cm": 36, "prop_id": "round-ball"}

static func definition() -> Dictionary:
	var level: Dictionary = _base()
	level.version = 2
	OpenTurns.pin(level, CAPS)
	level.turn_limits = {"a_ticks":1800,"b_ticks":1800}
	OpenControls.open_crossings(level, OWNED)
	level.access_zones = []
	for route: Dictionary in level.bridges:
		if route.id in BALL_HELD: route["ball_held"] = true
	var friend: Dictionary = level.stages[0]
	for lever: Dictionary in friend.levers:
		if lever.id == "middle-lever": lever.position_cm = [10, -84]
	friend.receiver_route_cm = [[-400, 0], [-24, 0], [-24, -64], [10, -84], [20, -36], [100, -36], [608, -36], [608, 128], [896, 128], [896, 96]]
	friend.pressure_pads = [SHORE_STEP.duplicate(true)]
	friend.ball_pads = [HEAVY_PAD.duplicate(true)]
	friend.gates.append(_gate("shore-middle", SHORE_STEP.id))
	friend.source_policy = {"kind": "hold_switch", "pad_id": SHORE_STEP.id, "prop_id": "round-ball", "minimum_hold_ticks": 15}
	var home: Dictionary = level.stages[1]
	home.erase("handoff")
	home.levers = []
	home.pressure_pads = [FAR_STEP.duplicate(true)]
	home.ball_pads = [HOME_PAD.duplicate(true)]
	home.gates = [_gate("far-home", FAR_STEP.id), _gate("far-home", "", HOME_PAD.id)]
	home.source_policy = {"kind": "hold_switch", "pad_id": FAR_STEP.id, "prop_id": "round-ball", "minimum_hold_ticks": 15}
	# The stage ends with the ball in its cradle and both pips on the bell's plate, beside the cradle on the garden's south side.
	home.bell = GoalPlate.plated(Shapes.goal("home-bell", HOME_BELL_CM, "home", "p0"))
	return level

static func _gate(route: String, pad: String, ball_pad: String = "") -> Dictionary:
	return {"route_id": route, "pad_id": pad, "lever_id": "", "ball_pad_id": ball_pad}

# The authored base this chapter is built from.
static func _base() -> Dictionary:
	return {"schema_version":6,"simulation_version":6,"id":"rolling-home","version":1,"title":"Rolling Home","premium":true,
		"starts":{"p0":[-528,0],"p1":[-528,144]},"stairs":[],"drops":[],
		"obstacles":[{"id":"garden-bed","rect_cm":[656,-64,816,64],"surface_id":"far-bank"}],
		"access_zones":[{"id":"upper-lane","rect_cm":[656,64,816,208],"surface_id":"far-bank","owner_slot":"p1"},{"id":"lower-lane","rect_cm":[656,-208,816,-64],"surface_id":"far-bank","owner_slot":"p0"}],
		"islands":[Shapes.island("shore",[-640,-208,-240,208],0),Shapes.island("middle",[-80,-208,32,208],0),Shapes.island("far-bank",[560,-208,960,208],0),Shapes.island("home",[1120,-208,1520,208],0)],
		"bridges":[Shapes.bridge("shore-middle",[-240,-56,-80,56],"shore","middle"),Shapes.bridge("middle-far",[32,-56,560,56],"middle","far-bank"),Shapes.bridge("far-home",[960,-56,1120,56],"far-bank","home")],
		"props":[{"id":"round-ball","kind":"ball","position_cm":[-464,0],"surface_id":"shore","radius_cm":20}],
		"stages":[{
			"id":"weight-of-a-friend","version":1,"first_player_slot":"p0","kind":"weight_switch","levers":[Shapes.goal("middle-lever",[192,112],"middle","p1")],"pressure_pads":[],
			"ball_pads":[{"id":"heavy-pad","position_cm":[-304,96],"surface_id":"shore","radius_cm":36,"prop_id":"round-ball"}],
			"gates":[{"route_id":"shore-middle","pad_id":"","lever_id":"","ball_pad_id":"heavy-pad"},{"route_id":"middle-far","pad_id":"","lever_id":"middle-lever","ball_pad_id":"heavy-pad"}],
			"source_policy":{"kind":"weight_switch","ball_pad_id":"heavy-pad","prop_id":"round-ball","minimum_hold_ticks":15},
			"goal_policy":{"kind":"ring"},"goal":GoalPlate.plated(Shapes.goal("far-bell",[896,96],"far-bank","p1")),
			"receiver_route_cm":[[-400,0],[192,0],[192,112],[192,0],[608,0],[608,128],[896,128],[896,96]],"receiver_action_ticks":2,
			"hint_a":"Help your partner cross with the ball's weight.",
			"hint_b":"Find what keeps both crossings open."
		},{
			"id":"bring-it-home","version":1,"first_player_slot":"p1","kind":"offer_ball","pressure_pads":[],"ball_pads":[],
			"levers":[Shapes.goal("home-lever",[896,96],"far-bank","p1"),Shapes.goal("route-lever",[240,128],"middle","p0")],
			"gates":[{"route_id":"far-home","pad_id":"","lever_id":"home-lever","second_lever_id":"route-lever","ball_pad_id":""}],
			"source_policy":{"kind":"offer_ball","prop_id":"round-ball","lever_id":"home-lever","release_socket_id":"handoff-mark"},
			"handoff":{"id":"handoff-mark","position_cm":[240,0],"surface_id":"middle","radius_cm":36,"owner_slot":"p1"},
			"goal_policy":{"kind":"ball_home","prop_id":"round-ball","socket_id":"home-cradle"},
			"goal":{"id":"home-cradle","position_cm":[1376,0],"surface_id":"home","radius_cm":36,"owner_slot":"p0"},
			"receiver_route_cm":[[208,0],[208,128],[240,128],[208,128],[208,0],[608,0],[608,-128],[864,-128],[864,0],[1376,0]],"receiver_action_ticks":2,
			"hint_a":"Bring the ball back for your partner.",
			"hint_b":"Roll the ball home."
		}]}
