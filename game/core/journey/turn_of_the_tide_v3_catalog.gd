extends RefCounted
## turn-of-the-tide@3: Turn of the Tide, pinned to open controls and open turns
## after the tide rules (core/physical/open_turns.gd: 15). Its controls carry
## no owner, and a stage passes back and forth until both pips end a turn at its goal,
## up to its cap. Its words are the descriptor's copy and stage_copy, never the
## definition's. Its turns are the fallback until the owner plays it: twice the longest carry-over witness turn, at least 60 s
## (60 s every turn; scripts/chapter_turn_limits.py --suggested).
const OpenControls = preload("res://core/physical/open_controls.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const WORDS := ["title", "subtitle", "hint_a", "hint_b"]
## No crossing is kept owned: a stage ends with both pips at its goal, so no
## pip finishes alone whatever it can reach (tests/test_level_checker.gd).
const OWNED := []
## Turns a stage may take: Set the Tide, ten; Slack Water, the ending, with
## its closing crossings and three ways over, twenty.
const CAPS := {"set-the-tide": 10, "slack-water": 20}
## Both pips work a control on every stage (the owner, 2026-11-16; the
## checker's "presses alone" probe, tests/test_level_checker.gd): the first
## one over is let across by the other, then lets the other across from the
## far side. Set the Tide: the slipway holds only while someone stands on the
## wheel step, as the gangway does for the bollard, and the last stepping
## stones are barred from the rock side (the stone bar, a bolt on the rock
## terrace beside them). Slack Water: the boom and the punt hold only while
## someone stands on their posts, and the sea key hangs on the mole, beside
## the gate it unlocks, so the first one over opens the sea gate for the other.
## The stone bar stands at the terrace's west lip, so neither its knob nor its
## lamp draws over the harbour bell's frame (tests/test_level_checker.gd).
const STONE_BAR := {"id": "stone-bar", "position_cm": [1370, 96], "radius_cm": 28, "surface_id": "r-terrace", "height_cm": 48}
const HELD := {"set-the-tide": {"slipway": "wheel-step-pad"}, "slack-water": {"boom-jetty": "boom-post-pad", "punt-ferry": "punt-post-pad"}}
const SEA_KEY := {"position_cm": [-768, 80], "surface_id": "mole-terrace", "height_cm": 48}
## The bollard line stands two flags west of the old spot, so the gangway lever
## and its lamp in front no longer draw over the line's housing on screen
## (tests/test_level_checker.gd, controls drawn into each other).
const LINE := {"position_cm": [1024, -448]}
## The basin valve stands 80 cm east of the old spot, so its dial no longer
## stands over the gate bar and its lamp on the catwalk behind it.
const BASIN := {"position_cm": [-232, -64]}
## The goals stand 50 cm and 48 cm farther from the levers beside them than the old
## spots, so the stone bar and the sea key no longer draw into the plate goals'
## frames on screen (tests/test_level_checker.gd, controls drawn into each other).
const GOALS := {"set-the-tide": [1490, 0], "slack-water": [-880, 0]}
## A closing crossing keeps its floor for the one grace every open turns level
## plays (core/physical/runtime.gd CLOSING_GRACE_TICKS, which the engine reads),
## not the longer 45 ticks.
const CLOSING_TICKS := 25

static func definition() -> Dictionary:
	var level: Dictionary = _base_definition().duplicate(true)
	level.version = 3
	level.closing_ticks = CLOSING_TICKS
	OpenTurns.pin(level, CAPS)
	level.turn_limits = {"a_ticks":1800,"b_ticks":1800}
	OpenControls.open_crossings(level, OWNED)
	for field: String in WORDS:
		level.erase(field)
		for stage: Dictionary in level.stages: stage.erase(field)
	for stage: Dictionary in level.stages:
		var held: Dictionary = HELD[stage.id]
		for gate: Dictionary in stage.gates:
			if held.has(gate.route_id): gate.when.all.append({"pad_id": held[gate.route_id]})
	var first: Dictionary = level.stages[0]
	first.levers.append(STONE_BAR.duplicate(true))
	for gate: Dictionary in first.gates:
		if gate.route_id == "stones-3": gate.when.all.append({"lever_id": STONE_BAR.id})
	for lever: Dictionary in first.levers:
		if lever.id == "line": lever.merge(LINE, true)
	for lever: Dictionary in level.stages[1].levers:
		if lever.id == "sea-key": lever.merge(SEA_KEY, true)
	for stage: Dictionary in level.stages: stage.goal.position_cm = GOALS[stage.id].duplicate()
	for control: Dictionary in level.stages[1].controls:
		if control.id == "basin": control.merge(BASIN, true)
	_spread(level)
	_place(level)
	return level

## Controls stand at what they move (2026-12-04): the winch wheel on the slipway
## drum's own frame at its hinge, on the beach, and the line lever on the mill quay
## at the foot of the bollard step it lets down, just east of its mouth, well apart from
## the tide wheel; the gangway winch on the east quay at the jetty's foot, beside its
## mouth's north corner, chained to the jetty's deck (2026-12-05). Final spots, after the spread.
const PLACED := {
	"set-the-tide": {
		"winch": {"position_cm": [1402, 284], "surface_id": "e-beach", "height_cm": 0},
		"line": {"position_cm": [444, -432], "surface_id": "m-quay", "height_cm": 96},
		"gangway": {"position_cm": [1384, -452], "surface_id": "e-quay", "height_cm": 96},
	},
}

static func _place(level: Dictionary) -> void:
	for stage: Dictionary in level.stages:
		var moved: Dictionary = PLACED.get(stage.id, {})
		for field: String in ["controls", "levers"]:
			for spot: Dictionary in stage.get(field, []):
				if moved.has(spot.id): spot.merge(moved[spot.id], true)

## The floors spread out (2026-11-28): a plank or rope crossing that a gate
## holds shut hangs slack, and the old 64 and 128 cm gaps (the lock and sea
## gates, the first three crossings) left it too short to read, so every gated
## crossing spans at least 160 cm. The mole stands 192 cm further west and the
## sea chamber 96, so each sea gate spans 160 (the ferry and the boom jetty 384);
## the mill column and the aqueduct 64 east (192 to the first crossings), the
## east terrace's lock chamber 160 and its east terrace 256, with the east
## beach and quay stretched to meet it, and the rock 256 (every crossing there
## keeps 192). Everything placed on a moved floor moved with it; the water
## (content/water/turn_of_the_tide_v3.gd), the dressing and the world's
## hand-placed pieces follow the floors.
const SPREAD_ISLANDS := {
	"e-beach": [640, 224, 1408, 480], "e-quay": [640, -480, 1408, -224], "e-terrace-west": [640, -128, 832, 128],
	"lock-chamber": [992, -96, 1088, 96], "e-terrace-east": [1248, -128, 1408, 128],
}
const SPREAD_CROSSINGS := {
	"sand-1": [-128, 288, 64, 416], "stones-1": [-128, -64, 64, 64], "jetty-1": [-128, -416, 64, -288],
	"stones-2": [448, -64, 640, 64], "jetty-2": [448, -416, 640, -288],
	"lock-west": [832, -64, 992, 64], "lock-east": [1088, -64, 1248, 64],
	"slipway": [1408, 288, 1600, 416], "stones-3": [1408, -64, 1600, 64], "jetty-3": [1408, -416, 1600, -288],
	"towpath": [256, 368, 640, 448], "boom-jetty": [-896, -416, -512, -288],
	"sea-gate-in": [-672, -64, -512, 64], "sea-gate-out": [-896, -64, -736, 64], "punt-ferry": [-896, 288, -512, 416],
}
const SPREAD_STRETCHED := ["e-beach", "e-quay"]

## How far a point on `surface` at x (cm, before the spread) moves east.
static func _dx(surface: String, x: int) -> int:
	if surface.begins_with("mole-"): return -192
	if surface == "sea-chamber": return -96
	if surface == "lock-chamber": return 160
	if surface == "e-terrace-east" or surface.begins_with("r-"): return 256
	if surface in SPREAD_STRETCHED: return 64 if x < 960 else 256
	if surface.begins_with("m-") or surface.begins_with("aq-") or surface == "e-terrace-west": return 64
	if surface in ["race-stage", "quay-step", "wheel-step", "bollard-step"]: return 64
	return 0

## The same for a walk point (no surface): by the column it stands in.
static func _dx_point(x: int) -> int:
	if x <= -690: return -192
	if x < -560: return -96
	if x <= -120: return 0
	if x <= 770: return 64
	if x <= 930: return 160
	return 256

static func _spread(level: Dictionary) -> void:
	for island: Dictionary in level.islands:
		var r: Array = island.rect_cm
		if SPREAD_ISLANDS.has(island.id): island.rect_cm = SPREAD_ISLANDS[island.id].duplicate()
		else:
			var along := _dx(str(island.id), int(r[0]))
			island.rect_cm = [r[0] + along, r[1], r[2] + along, r[3]]
	for route: Dictionary in level.bridges + level.stairs:
		var r: Array = route.rect_cm
		if SPREAD_CROSSINGS.has(route.id): route.rect_cm = SPREAD_CROSSINGS[route.id].duplicate()
		else:
			var along := _dx(str(route.from_surface), int(r[0]))
			route.rect_cm = [r[0] + along, r[1], r[2] + along, r[3]]
	for field: String in ["drops", "access_zones"]:
		for zone: Dictionary in level.get(field, []):
			var r: Array = zone.rect_cm
			var along := _dx(str(zone.surface_id), int(r[0]))
			zone.rect_cm = [r[0] + along, r[1], r[2] + along, r[3]]
	for stage: Dictionary in level.stages:
		for field: String in ["controls", "levers", "pressure_pads", "ball_pads"]:
			for spot: Dictionary in stage.get(field, []): _shift(spot)
		_shift(stage.goal)
		_walk(stage.receiver_route_cm)
		for branch: Dictionary in stage.source_policy.get("branches", []): _walk(branch.receiver_route_cm)

static func _shift(spot: Dictionary) -> void:
	var at: Array = spot.position_cm
	spot.position_cm = [int(at[0]) + _dx(str(spot.surface_id), int(at[0])), at[1]]

static func _walk(route: Array) -> void:
	for point: Array in route:
		point[0] = int(point[0]) + _dx_point(int(point[0]))

# The authored base this chapter is built from.
const BASE_CLOSING_TICKS := 45
## Slack Water's posts: route id -> its new rectangle, and its pad -> its new spot.
const ROW_ROUTES := {"gate-post": [-440, 128, -384, 192], "boom-post": [-368, 128, -312, 192], "punt-post": [-296, 128, -240, 192]}
const ROW_PADS := {"gate-post-pad": [-412, 160], "boom-post-pad": [-340, 160], "punt-post-pad": [-268, 160]}
const SLACK_HINT_B := "Wait until your friend has crossed the harbour before you turn the tide. Then fetch the pin, key or line at the mill, each at its own tide, and light the lantern."

static func _base_definition() -> Dictionary:
	var level: Dictionary = _root_definition()
	level.version = 2
	level.simulation_version = 10
	level["closing_ticks"] = BASE_CLOSING_TICKS
	for stage: Dictionary in level.stages:
		stage.entry_latch_routes = []
	var slack: Dictionary = level.stages[1]
	slack.hint_b = SLACK_HINT_B
	var gates: Array = slack.gates
	_base_move_lever(slack, "boom-pin", [64, -512], "quay-step")
	_base_move_lever(slack, "sea-key", [320, -512], "bollard-step")
	for route: Dictionary in level.bridges:
		if ROW_ROUTES.has(route.id): route.rect_cm = ROW_ROUTES[route.id].duplicate()
	for pad: Dictionary in slack.pressure_pads:
		if ROW_PADS.has(pad.id): pad.position_cm = ROW_PADS[pad.id].duplicate()
	# The partner's budget starts where each way's first fetch now hangs.
	for branch: Dictionary in slack.source_policy.branches:
		match str(branch.id):
			"boom": branch.receiver_route_cm[0] = [64, -512]
			"sea-lock": branch.receiver_route_cm[0] = [320, -512]
		if branch.id == "sea-lock": slack.receiver_route_cm = branch.receiver_route_cm.duplicate(true)
	_base_replace(gates, "mole-steps", {"any": [{"all": [{"lever_id": "boom-pin"}, {"control_id": "basin", "value": "half"}]}]})
	_base_replace(gates, "sea-gate-out", {"all": [{"lever_id": "gate-bar"}, {"lever_id": "sea-bar"}, {"lever_id": "sea-key"}, _base_level_with_sea("chamber")]})
	_base_replace(gates, "gate-catwalk", {"any": [{"control_id": "basin", "value": "low"}, {"control_id": "basin", "value": "half"}, {"control_id": "basin", "value": "high"}]})
	_base_replace(gates, "lock-west", {})
	_base_replace(gates, "lock-east", {})
	# The first stage's crossings and steps, read against what it left.
	gates.append_array([
		{"route_id": "slipway", "when": {"all": [{"control_id": "tide", "value": "low"}, {"control_id": "winch", "value": "slip"}]}},
		{"route_id": "stones-3", "when": {"all": [{"control_id": "tide", "value": "half"}, {"lever_id": "sluice"}]}},
		{"route_id": "jetty-3", "when": {"control_id": "tide", "value": "high"}},
		{"route_id": "wheel-step", "when": {"all": [{"control_id": "tide", "value": "low"}, {"control_id": "winch", "value": "slip"}, {"lever_id": "sluice"}]}},
		{"route_id": "quay-step", "when": {"all": [{"control_id": "tide", "value": "half"}, {"lever_id": "sluice"}]}},
		{"route_id": "bollard-step", "when": {"all": [{"control_id": "tide", "value": "high"}, {"lever_id": "line"}]}}])
	return level

static func _base_move_lever(stage: Dictionary, id: String, at: Array, surface: String) -> void:
	for lever: Dictionary in stage.levers:
		if lever.id == id:
			lever.position_cm = at
			lever.surface_id = surface
			return
	assert(false, "No lever " + id)

## The gate for route_id now holds on `when`; {} leaves it always open.
static func _base_replace(gates: Array, route_id: String, when: Dictionary) -> void:
	for gate: Dictionary in gates:
		if gate.route_id == route_id:
			if when.is_empty(): gate.erase("when")
			else: gate.when = when
			return
	assert(false, "No gate for " + route_id)

## The control stands at the same water as the outer sea.
static func _base_level_with_sea(control: String) -> Dictionary:
	var matches: Array = []
	for water: String in ["low", "half", "high"]:
		matches.append({"all": [{"control_id": control, "value": water}, {"control_id": "basin", "value": water}]})
	return {"any": matches}

# The authored base this chapter is built from.
const GoalPlate = preload("res://core/goal_plate.gd")

const LOW_TIDE := {"control_id": "tide", "value": "low"}
const TALL_STONES := {"stones-1": LOW_TIDE, "stones-2": LOW_TIDE, "stones-3": LOW_TIDE}

static func _root_definition() -> Dictionary:
	return {"schema_version":7,"simulation_version":9,"id":"turn-of-the-tide","version":1,"title":"Turn of the Tide","premium":false,"turn_limits":{"a_ticks":2700,"b_ticks":3000},
		"starts":{"p0":{"position_cm":[-320,288],"height_cm":0,"surface_id":"w-beach"},"p1":{"position_cm":[-320,416],"height_cm":0,"surface_id":"w-beach"}},"props":[],
		"islands":[_root_island("mole-beach",[-960,224,-704,480],0),_root_island("mole-terrace",[-960,-128,-704,128],48),_root_island("mole-quay",[-960,-480,-704,-224],96),
			_root_island("sea-chamber",[-640,-96,-576,96],48),
			_root_island("w-beach",[-512,224,-128,480],0),_root_island("w-terrace",[-512,-128,-128,128],48),_root_island("w-quay",[-512,-480,-128,-224],96),
			_root_island("m-beach",[0,224,192,480],0),_root_island("m-terrace",[0,-128,384,128],48),_root_island("m-quay",[0,-480,384,-224],96),
			_root_island("aq-feeder",[288,128,352,320],48),_root_island("aq-span",[288,256,672,320],48),
			_root_island("e-beach",[576,224,1152,480],0),_root_island("e-terrace-west",[576,-128,768,128],48),_root_island("lock-chamber",[832,-96,928,96],48),
			_root_island("e-terrace-east",[992,-128,1152,128],48),_root_island("e-quay",[576,-480,1152,-224],96),
			_root_island("r-beach",[1344,224,1728,480],0),_root_island("r-terrace",[1344,-128,1728,128],48),_root_island("r-quay",[1344,-480,1728,-224],96)],
		"stairs":[_root_stair("w-steps-low",[-224,128,-128,224],"w-terrace","w-beach",48,0),
			_root_stair("w-steps-high",[-224,-224,-128,-128],"w-quay","w-terrace",96,48),
			_root_stair("mill-steps",[48,128,144,224],"m-terrace","m-beach",48,0),
			_root_stair("mill-ladder",[48,-224,144,-128],"m-quay","m-terrace",96,48,"p0"),
			_root_stair("east-steps",[672,-224,768,-128],"e-quay","e-terrace-west",96,48),
			_root_stair("boathouse-steps",[640,128,736,224],"e-terrace-west","e-beach",48,0,"p1"),
			_root_stair("rock-steps-low",[1392,128,1488,224],"r-terrace","r-beach",48,0),
			_root_stair("rock-steps-high",[1392,-224,1488,-128],"r-quay","r-terrace",96,48),
			_root_stair("mole-steps",[-912,-224,-816,-128],"mole-quay","mole-terrace",96,48),
			_root_stair("mole-slip",[-912,128,-816,224],"mole-terrace","mole-beach",48,0)],
		"bridges":[_root_bridge("sand-1",[-128,288,0,416],"w-beach","m-beach",0),
			_root_bridge("stones-1",[-128,-64,0,64],"w-terrace","m-terrace",48),
			_root_bridge("jetty-1",[-128,-416,0,-288],"w-quay","m-quay",96),
			_root_bridge("stones-2",[384,-64,576,64],"m-terrace","e-terrace-west",48),
			_root_bridge("jetty-2",[384,-416,576,-288],"m-quay","e-quay",96),
			_root_bridge("lock-west",[768,-64,832,64],"e-terrace-west","lock-chamber",48),
			_root_bridge("lock-east",[928,-64,992,64],"lock-chamber","e-terrace-east",48),
			_root_bridge("slipway",[1152,288,1344,416],"e-beach","r-beach",0),
			_root_bridge("stones-3",[1152,-64,1344,64],"e-terrace-east","r-terrace",48),
			_root_bridge("jetty-3",[1152,-416,1344,-288],"e-quay","r-quay",96),
			_root_bridge("quay-step",[32,-544,96,-480],"m-quay","quay-step",96,"p0"),
			_root_bridge("wheel-step",[160,-544,224,-480],"m-quay","wheel-step",96,"p0"),
			_root_bridge("bollard-step",[288,-544,352,-480],"m-quay","bollard-step",96,"p0"),
			_root_bridge("towpath",[192,368,576,448],"m-beach","e-beach",0),
			_root_bridge("boom-jetty",[-704,-416,-512,-288],"w-quay","mole-quay",96,"p0"),
			_root_bridge("sea-gate-in",[-576,-64,-512,64],"w-terrace","sea-chamber",48,"p0"),
			_root_bridge("sea-gate-out",[-704,-64,-640,64],"sea-chamber","mole-terrace",48,"p0"),
			_root_bridge("punt-ferry",[-704,288,-512,416],"w-beach","mole-beach",0,"p0"),
			_root_bridge("race-stage",[192,-192,256,-128],"m-terrace","race-stage",48,"p0"),
			_root_bridge("bar-catwalk",[-512,-192,-456,-128],"w-terrace","bar-catwalk",48,"p1"),
			_root_bridge("punt-post",[-440,-192,-384,-128],"w-terrace","punt-post",48,"p1"),
			_root_bridge("gate-catwalk",[-368,-192,-312,-128],"w-terrace","gate-catwalk",48,"p1"),
			_root_bridge("gate-post",[-296,-192,-240,-128],"w-terrace","gate-post",48,"p1"),
			_root_bridge("boom-post",[-296,128,-240,192],"w-terrace","boom-post",48,"p1"),
			_root_bridge("beach-catwalk",[-200,480,-144,544],"w-beach","beach-catwalk",0,"p1"),
			_root_bridge("quay-catwalk",[-200,-544,-144,-480],"w-quay","quay-catwalk",96,"p1")],
		"drops":[{"id":"spout","rect_cm":[600,268,648,308],"surface_id":"aq-span","destination_surface":"e-beach","height_cm":0,"requires_lever":"sluice"}],
		"access_zones":[{"id":"spout-lip","rect_cm":[552,256,672,320],"surface_id":"aq-span","owner_slot":"p1"}],
		"stages":[_root_set_the_tide(),_root_slack_water()]}

## One identical entry, used by both stages (initial_checkpoint merges by id).
static func _root_tide() -> Dictionary:
	return _root_selector("tide",[192,-352],"m-quay",96,"p0",["low","half","high"],"low")

## One identical entry, used by both stages.
static func _root_lock() -> Dictionary:
	return _root_selector("lock",[880,48],"lock-chamber",48,"p1",["west","east"],"west")

static func _root_set_the_tide() -> Dictionary:
	var low: Dictionary={"id":"low","pad_id":"wheel-step-pad","receiver_route_cm":[[320,128],[1344,352],[1444,0]],"receiver_action_ticks":2}
	var half: Dictionary={"id":"half","pad_id":"quay-step-pad","receiver_route_cm":[[832,0],[880,48],[1444,0]],"receiver_action_ticks":4}
	var high: Dictionary={"id":"high","pad_id":"bollard-pad","receiver_route_cm":[[1344,-352],[1444,0]],"receiver_action_ticks":4}
	return {"id":"set-the-tide","version":1,"title":"Set the Tide","first_player_slot":"p0","kind":"choice_pad","ball_pads":[],
		"controls":[_root_tide(),_root_selector("winch",[624,-448],"e-quay",96,"p0",["stowed","slip"],"stowed"),_root_lock()],
		"levers":[_root_point("sluice",[704,96],"e-terrace-west",48,"p0",28),_root_point("line",[1088,-448],"e-quay",96,"p0",28),_root_point("gangway",[1104,-352],"e-quay",96,"p1",28)],
		"pressure_pads":[_root_point("wheel-step-pad",[192,-512],"wheel-step",96,"p0",20),_root_point("quay-step-pad",[64,-512],"quay-step",96,"p0",20),_root_point("bollard-pad",[320,-512],"bollard-step",96,"p0",20)],
		"gates":[{"route_id":"w-steps-low"},{"route_id":"w-steps-high"},{"route_id":"mill-steps"},{"route_id":"mill-ladder"},
			{"route_id":"east-steps"},{"route_id":"boathouse-steps"},{"route_id":"rock-steps-low"},{"route_id":"rock-steps-high"},
			{"route_id":"sand-1","when":{"control_id":"tide","value":"low"}},
			{"route_id":"stones-1","when":{"control_id":"tide","value":"half"}},
			{"route_id":"jetty-1","when":{"control_id":"tide","value":"high"}},
			{"route_id":"stones-2","when":{"control_id":"tide","value":"half"}},
			{"route_id":"jetty-2","when":{"control_id":"tide","value":"high"}},
			{"route_id":"slipway","when":{"all":[{"control_id":"tide","value":"low"},{"control_id":"winch","value":"slip"}]}},
			{"route_id":"stones-3","when":{"all":[{"control_id":"tide","value":"half"},{"lever_id":"sluice"}]}},
			{"route_id":"jetty-3","when":{"all":[{"control_id":"tide","value":"high"},{"pad_id":"bollard-pad"},{"lever_id":"gangway"}]}},
			{"route_id":"lock-west","when":{"control_id":"lock","value":"west"}},
			{"route_id":"lock-east","when":{"control_id":"lock","value":"east"}},
			{"route_id":"wheel-step","when":{"all":[{"control_id":"tide","value":"low"},{"control_id":"winch","value":"slip"},{"lever_id":"sluice"}]}},
			{"route_id":"quay-step","when":{"all":[{"control_id":"tide","value":"half"},{"lever_id":"sluice"}]}},
			{"route_id":"bollard-step","when":{"all":[{"control_id":"tide","value":"high"},{"lever_id":"line"}]}}],
		"entry_latch_routes":["sand-1","stones-1","jetty-1","stones-2","jetty-2","slipway","stones-3","jetty-3"],
		"source_policy":{"kind":"choice_pad","branches":[low,half,high]},
		"goal_policy":{"kind":"ring"},"goal":GoalPlate.plated(_root_point("harbour-bell",[1440,0],"r-terrace",48,"p1",28)),
		"receiver_route_cm":high.receiver_route_cm,"receiver_action_ticks":4,
		"hint_a":"Turn the tide to open a way for your partner, then wait on a step by the wheel.",
		"hint_b":"Cross when the tide is right and ring the harbour bell."}

static func _root_slack_water() -> Dictionary:
	var boom: Dictionary={"id":"boom","pad_id":"boom-post-pad","receiver_route_cm":[[320,-512],[192,-352],[-512,-352],[192,-352],[-864,-128],[-836,0]],"receiver_action_ticks":26}
	var sea_lock: Dictionary={"id":"sea-lock","pad_id":"gate-post-pad","receiver_route_cm":[[64,-512],[192,-352],[-512,0],[192,-352],[-608,-48],[-836,0]],"receiver_action_ticks":14}
	var punt: Dictionary={"id":"punt","pad_id":"punt-post-pad","receiver_route_cm":[[192,-352],[120,-128],[208,-144],[120,-128],[192,-352],[-704,352],[-864,128],[-836,0]],"receiver_action_ticks":10}
	return {"id":"slack-water","version":1,"title":"Slack Water","first_player_slot":"p1","kind":"choice_pad","ball_pads":[],
		"controls":[_root_tide(),_root_lock(),_root_selector("chamber",[-608,-48],"sea-chamber",48,"p0",["low","half","high"],"half"),
			_root_selector("basin",[-312,-64],"w-terrace",48,"p1",["shut","low","half","high"],"shut")],
		"levers":[_root_point("boom-chain",[-172,512],"beach-catwalk",0,"p1",28),_root_point("punt-chain",[-172,-512],"quay-catwalk",96,"p1",28),
			_root_point("gate-bar",[-340,-160],"gate-catwalk",48,"p1",28),_root_point("sea-bar",[-484,-160],"bar-catwalk",48,"p1",28),
			_root_point("punt-line",[224,-160],"race-stage",48,"p0",28),_root_point("boom-pin",[320,-512],"bollard-step",96,"p0",28),
			_root_point("sea-key",[64,-512],"quay-step",96,"p0",28)],
		"pressure_pads":[_root_point("boom-post-pad",[-268,160],"boom-post",48,"p1",16),_root_point("gate-post-pad",[-268,-160],"gate-post",48,"p1",16),
			_root_point("punt-post-pad",[-412,-160],"punt-post",48,"p1",16)],
		"gates":[{"route_id":"w-steps-low"},{"route_id":"w-steps-high"},{"route_id":"mill-steps"},{"route_id":"mill-ladder"},
			{"route_id":"east-steps"},{"route_id":"boathouse-steps"},{"route_id":"rock-steps-low"},{"route_id":"rock-steps-high"},
			{"route_id":"mole-slip"},{"route_id":"towpath"},
			{"route_id":"sand-1","when":{"control_id":"tide","value":"low"}},
			{"route_id":"stones-1","when":{"control_id":"tide","value":"half"}},
			{"route_id":"jetty-1","when":{"control_id":"tide","value":"high"}},
			{"route_id":"stones-2","when":{"control_id":"tide","value":"half"}},
			{"route_id":"jetty-2","when":{"control_id":"tide","value":"high"}},
			{"route_id":"lock-west","when":{"control_id":"lock","value":"west"}},
			{"route_id":"lock-east","when":{"control_id":"lock","value":"east"}},
			{"route_id":"boom-jetty","when":{"all":[{"lever_id":"boom-chain"},{"lever_id":"gate-bar"},{"control_id":"basin","value":"half"},{"control_id":"tide","value":"high"}]}},
			{"route_id":"mole-steps","when":{"all":[{"control_id":"tide","value":"low"},{"lever_id":"boom-pin"}]}},
			{"route_id":"sea-gate-in","when":{"all":[{"lever_id":"gate-bar"},{"lever_id":"sea-bar"},_root_level_with_tide("chamber")]}},
			{"route_id":"sea-gate-out","when":{"all":[{"lever_id":"gate-bar"},{"lever_id":"sea-bar"},{"control_id":"basin","value":"low"},{"control_id":"chamber","value":"low"},{"control_id":"tide","value":"high"},{"lever_id":"sea-key"}]}},
			{"route_id":"race-stage","when":{"control_id":"tide","value":"low"}},
			{"route_id":"punt-ferry","when":{"all":[{"lever_id":"punt-chain"},{"lever_id":"sea-bar"},{"lever_id":"punt-line"},{"control_id":"basin","value":"high"},{"control_id":"tide","value":"half"}]}},
			{"route_id":"bollard-step","when":{"control_id":"tide","value":"half"}},
			{"route_id":"quay-step","when":{"control_id":"tide","value":"low"}},
			{"route_id":"gate-catwalk","when":_root_level_with_tide("basin")},
			{"route_id":"bar-catwalk","when":{"control_id":"basin","value":"shut"}},
			{"route_id":"beach-catwalk","when":{"control_id":"basin","value":"shut"}},
			{"route_id":"quay-catwalk","when":{"any":[{"control_id":"basin","value":"shut"},{"control_id":"basin","value":"low"},{"control_id":"basin","value":"half"}]}},
			{"route_id":"boom-post","when":{"all":[{"lever_id":"boom-chain"},{"lever_id":"gate-bar"},{"control_id":"basin","value":"half"}]}},
			{"route_id":"gate-post","when":{"all":[{"lever_id":"gate-bar"},{"lever_id":"sea-bar"},{"control_id":"basin","value":"low"}]}},
			{"route_id":"punt-post","when":{"all":[{"lever_id":"punt-chain"},{"lever_id":"sea-bar"},{"control_id":"basin","value":"high"}]}}],
		"entry_latch_routes":["sand-1","stones-1","jetty-1","stones-2","jetty-2","lock-west","lock-east","towpath","boom-jetty","mole-steps","sea-gate-in","sea-gate-out","race-stage","punt-ferry"],
		"source_policy":{"kind":"choice_pad","branches":[boom,sea_lock,punt]},
		"goal_policy":{"kind":"ring"},"goal":GoalPlate.plated(_root_point("harbour-lantern",[-832,0],"mole-terrace",48,"p0",28)),
		"receiver_route_cm":sea_lock.receiver_route_cm,"receiver_action_ticks":14,
		"hint_a":"Some moorings only catch while the sea is shut, so do those first. Then turn the sea, moor the rest, set your post's mark and wait there.",
		"hint_b":"Fetch the pin, key or line at the mill. Any crossing stays open once you step onto it, so take the tides in the right order, then light the lantern."}

## SLACK (control "basin") and CHAMBER_MATCH (control "chamber"): the control
## stands at the same water as the harbour tide. A fresh copy for each use.
static func _root_level_with_tide(control: String) -> Dictionary:
	var matches: Array = []
	for water: String in ["low","half","high"]:
		matches.append({"all":[{"control_id":control,"value":water},{"control_id":"tide","value":water}]})
	return {"any":matches}

static func _root_island(id: String, rect: Array, height: int) -> Dictionary:
	return {"id":id,"rect_cm":rect,"height_cm":height}

static func _root_bridge(id: String, rect: Array, from: String, to: String, height: int, owner: String = "") -> Dictionary:
	return {"id":id,"rect_cm":rect,"from_surface":from,"to_surface":to,"height_cm":height,"owner_slot":owner}

## `low` is the height at the stair's smaller z and `high` at its larger z.
static func _root_stair(id: String, rect: Array, from: String, to: String, low: int, high: int, owner: String = "") -> Dictionary:
	return {"id":id,"rect_cm":rect,"axis":"z","from_surface":from,"to_surface":to,"from_height_cm":low,"to_height_cm":high,"owner_slot":owner}

static func _root_point(id: String, position: Array, surface: String, height: int, owner: String, radius: int) -> Dictionary:
	return {"id":id,"position_cm":position,"surface_id":surface,"height_cm":height,"owner_slot":owner,"radius_cm":radius}

static func _root_selector(id: String, position: Array, surface: String, height: int, owner: String, values: Array, initial: String) -> Dictionary:
	var result:=_root_point(id,position,surface,height,owner,28)
	result.merge({"kind":"selector","values":values,"initial":initial})
	return result
