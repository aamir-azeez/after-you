extends RefCounted
## turn-of-the-tide@3: turn-of-the-tide@2's definition as version 3, pinned to open
## controls and open turns after the tide rules (core/physical/open_turns.gd:
## 15), so it never shares a record with an earlier version, its controls carry
## no owner, and a stage passes back and forth until both pips end a turn at its goal,
## up to its cap. Its words are the descriptor's copy and stage_copy, never the
## definition's. Its turns are the fallback until the owner plays it: twice the longest carry-over witness turn, at least 60 s
## (60 s every turn; scripts/chapter_turn_limits.py --suggested).
const Earlier = preload("res://core/journey/turn_of_the_tide_v2_catalog.gd")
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
## The bollard line stands two flags west of @2's spot, so the gangway lever
## and its lamp in front no longer draw over the line's housing on screen
## (tests/test_level_checker.gd, controls drawn into each other).
const LINE := {"position_cm": [1024, -448]}
## The basin valve stands 80 cm east of @2's spot, so its dial no longer
## stands over the gate bar and its lamp on the catwalk behind it.
const BASIN := {"position_cm": [-232, -64]}
## The goals stand 50 cm and 48 cm farther from the levers beside them than @2's
## spots, so the stone bar and the sea key no longer draw into the plate goals'
## frames on screen (tests/test_level_checker.gd, controls drawn into each other).
const GOALS := {"set-the-tide": [1490, 0], "slack-water": [-880, 0]}
## A closing crossing keeps its floor for the one grace every open turns level
## plays (core/physical/runtime.gd CLOSING_GRACE_TICKS, which the engine reads),
## not @2's longer 45 ticks.
const CLOSING_TICKS := 25

static func definition() -> Dictionary:
	var level: Dictionary = Earlier.definition().duplicate(true)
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
	return level

## The floors spread out (2026-11-28): a plank or rope crossing that a gate
## holds shut hangs slack, and the 64 and 128 cm gaps of @2 (the lock and sea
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
