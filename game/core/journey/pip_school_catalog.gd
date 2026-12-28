extends RefCounted
## Pip School: the tutorial, four short stages with one idea each, played solo
## only (the descriptor's "solo_only"). On the new pieces (rules 20,
## core/physical/pieces_rules.gd), written with the stage blocks
## (core/blocks/stage_blocks.gd). One flat walk along a pond in cm, from the
## meadow to the school yard; each stage starts with both pips at the goal
## before it.
##   1 first-walk: walk to the lit ring. No controls: the second turn shows
##     that the pip beside you is your own first walk.
##   2 hold-the-plank: the plank to the lunch yard is tight while anyone stands
##     on a plate, one on either side, each well away from the plank, so the
##     pip on a plate never crosses. You hold it for yourself, then the pip
##     across holds it for you.
##   3 hands-full: the basket waits on a stump. The stepping
##     stones need both hands, so it goes over by a throw from the mark to the
##     landing ring, where the other pip catches it or picks it up, and rests on
##     the dotted pedestal by the goal.
##   4 the-school-bell: a plank with two plates and the basket together. The
##     basket goes over carried or thrown and rests on the bench.
## Stages 1 and 3 can be played through by one pip while the other only walks:
## nobody waits for a friend in a solo level (tests/test_level_checker.gd KNOWN).
## No player words here: the title and hints are the descriptor's copy and
## stage_copy, so changing them never changes the definition hash.
## Every turn has 8 minutes, the longest at which a solo run of every stage at
## its cap stays under half the save's cap (tests/test_open_turns.gd), and no
## clock shows (the descriptor's "turn_clock").

const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
## Turns a stage may take: the fewest that finish it, twice over.
const CAPS := {"first-walk": 4, "hold-the-plank": 8, "hands-full": 6, "the-school-bell": 8}
const RING := [120, 40]
const YARD := [1100, 60]
const FAR := [2500, -60]
const BELL := [4080, 10]

static func definition() -> Dictionary:
	return PiecesRules.pin(StageBlocks.expand(source()), CAPS)

static func source() -> Dictionary:
	return {"schema_version": 7, "simulation_version": 9, "id": "pip-school", "version": 1, "premium": false, "closing_ticks": 30,
		"turn_limits": {"a_ticks": 14400, "b_ticks": 14400},
		"starts": {"p0": {"position_cm": [-520, 80], "height_cm": 0, "surface_id": "meadow"}, "p1": {"position_cm": [-520, -80], "height_cm": 0, "surface_id": "meadow"}},
		"props": [], "drops": [], "stairs": [],
		# In no stage until the third, which puts it on the stump.
		"items": [{"id": "basket", "at": "away"}],
		"item_spots": [
			{"id": "stump", "surface_id": "yard", "position_cm": [1330, -170], "height_cm": 0, "radius_cm": 36, "solid": {"radius_cm": 28, "reach_cm": 20}},
			{"id": "far-landing", "surface_id": "far", "position_cm": [2200, 130], "height_cm": 0, "radius_cm": 66},
			{"id": "school-landing", "surface_id": "school", "position_cm": [3460, 150], "height_cm": 0, "radius_cm": 66},
			{"id": "bench", "surface_id": "school", "position_cm": [3800, 130], "height_cm": 0, "radius_cm": 40, "solid": {"radius_cm": 32, "reach_cm": 24}}],
		"islands": [{"id": "meadow", "rect_cm": [-720, -280, 440, 280], "height_cm": 0},
			{"id": "yard", "rect_cm": [660, -280, 1560, 280], "height_cm": 0},
			{"id": "far", "rect_cm": [2060, -280, 2960, 280], "height_cm": 0},
			{"id": "school", "rect_cm": [3180, -300, 4340, 300], "height_cm": 0}],
		"bridges": [{"id": "plank", "rect_cm": [440, -25, 660, 105], "from_surface": "meadow", "to_surface": "yard", "height_cm": 0},
			{"id": "stones", "rect_cm": [1560, -170, 2060, -50], "from_surface": "yard", "to_surface": "far", "height_cm": 0, "hop": "stone"},
			{"id": "school-plank", "rect_cm": [2960, -65, 3180, 65], "from_surface": "far", "to_surface": "school", "height_cm": 0}],
		"stages": [_walk(), _plank(), _hands(), _bell()]}

## Both start at the west end of the meadow; the ring is in plain sight.
static func _walk() -> Dictionary:
	var stage := _stage("first-walk", "p0", RING)
	stage.blocks = [_goal("walk-ring", RING, "meadow", {})]
	return stage

static func _plank() -> Dictionary:
	var stage := _stage("hold-the-plank", "p1", YARD)
	stage.starts = _apart(RING, "meadow")
	stage.blocks = [
		{"block": "hold_door", "pad": _plate("near-plate", [290, -170], "meadow"), "routes": ["plank"]},
		{"block": "hold_door", "pad": _plate("far-plate", [810, -170], "yard"), "routes": ["plank"]},
		_goal("yard-ring", YARD, "yard", {})]
	return stage

static func _hands() -> Dictionary:
	var stage := _stage("hands-full", "p0", FAR)
	stage.starts = _apart(YARD, "yard")
	stage.item_starts = {"basket": "stump"}
	stage.throws = [_throw("yard-throw", [1450, 130], "yard", "far-landing", 120)]
	stage.blocks = [
		{"block": "open_route", "routes": ["stones"]},
		_goal("far-ring", FAR, "far", {"item_id": "basket", "carried": true})]
	return stage

static func _bell() -> Dictionary:
	var stage := _stage("the-school-bell", "p1", BELL)
	stage.starts = _apart([FAR[0], FAR[1] - 50], "far")
	stage.throws = [_throw("far-throw", [2850, 190], "far", "school-landing", 105)]
	stage.blocks = [
		{"block": "hold_door", "pad": _plate("path-plate", [2800, -180], "far"), "routes": ["school-plank"]},
		{"block": "hold_door", "pad": _plate("school-plate", [3340, -180], "school"), "routes": ["school-plank"]},
		_goal("school-ring", BELL, "school", {"item_id": "basket", "spot_id": "bench"})]
	return stage

## A later stage's start spots: a step either side of the ring `goal` the pips finished on, never inside each other.
static func _apart(goal: Array, surface: String) -> Dictionary:
	return {"p0": {"position_cm": [goal[0] - 55, goal[1] + 25], "height_cm": 0, "surface_id": surface}, "p1": {"position_cm": [goal[0] + 55, goal[1] - 25], "height_cm": 0, "surface_id": surface}}

static func _goal(id: String, at: Array, surface: String, when: Dictionary) -> Dictionary:
	return {"block": "ring_bell", "id": id, "at": at, "surface": surface, "owner": "p1", "height": 0, "radius": 60, "plate": true, "when": when}

static func _plate(id: String, at: Array, surface: String) -> Dictionary:
	return {"id": id, "at": at, "surface": surface, "owner": "p0", "height": 0, "radius": 32}

static func _throw(id: String, at: Array, surface: String, to: String, flight: int) -> Dictionary:
	return {"id": id, "mark": {"position_cm": at, "surface_id": surface, "height_cm": 0, "radius_cm": 30}, "to": to, "flight_ticks": flight, "catch_cm": 100}

static func _stage(id: String, first: String, goal: Array) -> Dictionary:
	return {"id": id, "version": 1, "first_player_slot": first, "kind": "route_endpoint", "controls": [], "levers": [], "pressure_pads": [], "ball_pads": [],
		"gates": [], "entry_latch_routes": [], "source_policy": {"kind": "route_endpoint", "when": {}}, "receiver_route_cm": [goal.duplicate()], "receiver_action_ticks": 2}
