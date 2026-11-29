extends RefCounted
## long-way-home@3: long-way-home@2's definition as version 3, pinned to open
## controls and open turns (core/physical/open_turns.gd: 14), so it never
## shares a record with an earlier version, its controls carry no owner, and a
## stage passes back and forth until both pips end a turn at its window, up to its cap.
## Its words are the descriptor's copy and stage_copy, never the
## definition's. Its turns are the fallback until the owner plays it: twice the longest carry-over witness turn, at least 60 s
## (60 s every turn; scripts/chapter_turn_limits.py --suggested).
const Earlier = preload("res://core/journey/long_way_home_catalog.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const WORDS := ["title", "subtitle", "hint_a", "hint_b"]
## No crossing is kept owned: a stage ends with both pips at its goal, so no
## pip finishes alone whatever it can reach (tests/test_level_checker.gd).
const OWNED := []
## Turns a stage may take: the first stage teaches the path, ten; the ending's
## two windows and the porch take more arguing, twenty.
const CAPS := {"the-path-you-leave": 10, "a-place-beside-you": 20}
## Both pips work a control on every stage (the owner, 2026-11-16; the
## checker's "presses alone" probe, tests/test_level_checker.gd). The Path
## You Leave: the friend's crossing has a gate at the bank end too, worked by
## a lever on the bank, so the first pip turns the path selector on the
## landing and the second opens its own gate. A second way off the bank, the
## bank steps across the water to the court, opens with the same bank gate and
## a gate lever on the court: more ways to meet, still one key from each side.
## A Place Beside You: the window
## lights only with the porch shutter down as well as the lamp and the gate
## matching, and the porch is reached only while someone stands at the near
## window inside, so one pip holds the window while the other lowers the
## shutter.
const BANK_GATE := {"id": "bank-gate", "position_cm": [-320, 336], "radius_cm": 28, "surface_id": "partner-bank", "height_cm": 0}
const BANK_STEPS := {"id": "bank-steps", "rect_cm": [-544, 160, -448, 224], "from_surface": "source-court", "to_surface": "partner-bank", "height_cm": 0}
const COURT_GATE := {"id": "court-gate", "position_cm": [-400, 112], "radius_cm": 28, "surface_id": "source-court", "height_cm": 0}
const MATCHED := {"any": [{"all": [{"control_id": "hall-lamp", "value": "rose"}, {"control_id": "walk-gate", "value": "rose"}]}, {"all": [{"control_id": "hall-lamp", "value": "moss"}, {"control_id": "walk-gate", "value": "moss"}]}]}

## The floors and crossings spread out (2026-11-28): a plank bridge that a gate
## holds shut hangs slack, and the 64 to 128 cm gaps of @2 left it too short to
## read, so every gated crossing spans at least 192 cm (tests/test_level_checker.gd
## MIN_SPAN_CM asks 160). New rects of what moved, then the shift of everything
## placed on a moved floor (points: the surface they stand on). The garden walk
## is also wider: 224 cm deep, 96 before.
const ISLANDS := {
	"partner-bank": [-640, 352, -256, 672], "selector-landing": [-64, -64, 192, 448], "near-porch": [960, 160, 1088, 288],
	"service-landing": [928, -128, 1088, 64], "home-room": [1280, -96, 1664, 320], "garden-walk": [704, 512, 1344, 736],
}
const CROSSINGS := {
	"friend-crossing": [-256, 352, -64, 448], "near-crossing": [768, 176, 960, 272], "porch-door": [1088, 176, 1280, 272],
	"garden-arch": [704, 320, 768, 512], "garden-door": [1280, 320, 1344, 512], "bank-steps": [-544, 160, -448, 352],
	"service-up": [768, -64, 928, 32], "service-down": [1088, -64, 1280, 32],
}
const SHIFT := {"partner-bank": [0, 128], "near-porch": [64, 0], "service-landing": [64, 0], "home-room": [160, 0], "garden-walk": [0, 176]}
## The partner's walk, one leg at a time through the new crossings.
const ROUTES := {
	"the-path-you-leave": [[-416, 432], [-16, 432], [128, 224], [128, 80], [512, 80], [640, 224]],
	"a-place-beside-you": [[736, 32], [736, 288], [736, 624], [800, 624], [1312, 624], [1312, 272], [1568, 272], [1568, 96]],
}

static func definition() -> Dictionary:
	var level: Dictionary = Earlier.definition_v2().duplicate(true)
	level.version = 3
	OpenTurns.pin(level, CAPS)
	level.turn_limits = {"a_ticks":1800,"b_ticks":1800}
	OpenControls.open_crossings(level, OWNED)
	for field: String in WORDS:
		level.erase(field)
		for stage: Dictionary in level.stages: stage.erase(field)
	level.bridges.append(BANK_STEPS.duplicate(true))
	var path: Dictionary = level.stages[0]
	path.levers.append(BANK_GATE.duplicate(true))
	path.levers.append(COURT_GATE.duplicate(true))
	path.gates.append({"route_id": BANK_STEPS.id, "when": {"all": [{"lever_id": COURT_GATE.id}, {"lever_id": BANK_GATE.id}]}})
	for gate: Dictionary in path.gates:
		if gate.route_id == "friend-crossing": gate.when.all.append({"lever_id": BANK_GATE.id})
	level.stages[1].goal_policy.when = {"all": [{"control_id": "porch-shutter", "value": "down"}, MATCHED.duplicate(true)]}
	_spread(level)
	return level

static func _spread(level: Dictionary) -> void:
	for island: Dictionary in level.islands:
		if ISLANDS.has(island.id): island.rect_cm = ISLANDS[island.id].duplicate()
	for route: Dictionary in level.bridges + level.stairs:
		if CROSSINGS.has(route.id): route.rect_cm = CROSSINGS[route.id].duplicate()
	for start: Dictionary in level.starts.values(): _shift(start)
	for stage: Dictionary in level.stages:
		for field: String in ["controls", "levers", "pressure_pads", "ball_pads"]:
			for spot: Dictionary in stage.get(field, []): _shift(spot)
		_shift(stage.goal)
		_shift(stage.source_policy.get("endpoint", {}))
		stage.receiver_route_cm = ROUTES[stage.id].duplicate(true)

static func _shift(spot: Dictionary) -> void:
	if not SHIFT.has(spot.get("surface_id", "")): return
	spot.position_cm = [int(spot.position_cm[0]) + int(SHIFT[spot.surface_id][0]), int(spot.position_cm[1]) + int(SHIFT[spot.surface_id][1])]
