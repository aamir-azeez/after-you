extends SceneTree
## A ramp the water spoils (presentation/kit/ramp_rules.gd hindrance): its selector stands where its gate
## wants it and the ramp lies down, yet the crossing is shut because the water is too high (flooded) or too
## low (the deck hangs above it). The world then draws the deck's dotted outline (kit/pieces/socket.gd
## rect_outline) and a push into the deck says why (island_world refusal_note, shown by relay_preview as a
## pop-up). Rules and lines are checked on a made-up chapter (the too-high case no shipped level has) and on
## Turn of the Tide's winch ramp; no level has code of its own for it.
const RampRules = preload("res://presentation/kit/ramp_rules.gd")
const RouteBarriers = preload("res://presentation/kit/route_barriers.gd")
const SocketKit = preload("res://presentation/kit/pieces/socket.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const World = preload("res://presentation/tide_world.gd")
const WaterData = preload("res://content/water/turn_of_the_tide_v3.gd")
const KEY := "turn-of-the-tide@3"
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_rules()
	_copy()
	_world()
	print("RAMP HINT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A made-up chapter: crank "crank" lowers ramp "r" (gate: level "half" and crank "down", no pad).
func _made_up() -> Dictionary:
	var stage := {"id": "s", "gates": [{"route_id": "r", "when": {"all": [{"control_id": "lvl", "value": "half"}, {"control_id": "crank", "value": "down"}]}}]}
	return {"stages": [stage], "bridges": [{"id": "r", "to_surface": "far", "height_cm": 50, "rect_cm": [100, 0, 300, 100]}], "stairs": []}

func _rules() -> void:
	var definition := _made_up()
	var water := {"bodies": [{"selector": "lvl", "rest": "low", "levels": {"low": -0.2, "half": 0.2, "high": 0.7}}]}
	var ramps := RampRules.ramps(definition, water)
	_check(ramps == {"r": ["crank", "down", "lvl"]}, "The made-up crank is a ramp's selector: %s" % [ramps])
	var stage: Dictionary = definition.stages[0]
	var seen := {}
	for crank: String in ["up", "down"]:
		for level: String in ["low", "half", "high"]:
			seen["%s %s" % [crank, level]] = RampRules.hindrance("r", ramps.r, definition, stage, water, {"crank": crank, "lvl": level}, {})
	_check(seen == {"up low": &"", "up half": &"", "up high": &"", "down low": RampRules.TOO_HIGH, "down half": &"", "down high": RampRules.FLOODED}, "Right crank: water too low leaves the deck too high, too high floods it, right is clear; wrong crank is the crank's own matter: %s" % [seen])
	_check(RampRules.hindrance("r", ramps.r, definition, stage, water, {"crank": "down", "lvl": "high"}, {}, {"r": true}) == &"", "A crossing held open is never spoiled")
	# A water value the body does not know, or a gate with no water term, says nothing.
	_check(RampRules.hindrance("r", ramps.r, definition, stage, water, {"crank": "down", "lvl": "?"}, {}) == &"", "A water value with no level says nothing")
	var bare := {"stages": [{"id": "s", "gates": [{"route_id": "r", "when": {"control_id": "crank", "value": "down"}}]}], "bridges": definition.bridges, "stairs": []}
	_check(RampRules.hindrance("r", ["crank", "down", "lvl"], bare, bare.stages[0], water, {"crank": "down", "lvl": "high"}, {}) == &"", "A gate that wants no water value is never spoiled by it")
	# Facing the deck: a push east from just west of its west end, not west, not north.
	var route: Dictionary = definition.bridges[0]
	var at := {"x": 90, "z": 50}
	_check(RampRules.faces(route, at, Vector2.RIGHT, 12, 8) and not RampRules.faces(route, at, Vector2.LEFT, 12, 8) and not RampRules.faces(route, at, Vector2.UP, 12, 8) and not RampRules.faces(route, at, Vector2.ZERO, 12, 8), "Only a push toward the deck faces it")

func _copy() -> void:
	_check(PlayerCopy.RAMP_FLOODED != PlayerCopy.RAMP_TOO_HIGH and not PlayerCopy.RAMP_FLOODED.is_empty() and not PlayerCopy.RAMP_TOO_HIGH.is_empty(), "The two lines differ")
	for line: String in [PlayerCopy.RAMP_FLOODED, PlayerCopy.RAMP_TOO_HIGH]:
		_check(line.length() <= 60 and not line.contains("—") and not line.contains(" - ") and not line.contains(" – "), "A short line without dashes: %s" % line)

## Turn of the Tide's slipway: the ghost shows for winch at slip over half and high water, never otherwise.
func _world() -> void:
	var level := Registry.definition(KEY)
	var start := Registry.initial_checkpoint(KEY)
	var world: Node3D = World.new()
	root.add_child(world)
	world.reduced_motion = true
	world.set_process(false)
	world.load_level(level)
	world.show_stage(level.stages[0])
	world.present_history(start)
	# A water level still says what every world says about the rest, as a pull that moves nothing.
	_check(world.refusal_note({}, {"slot": "p0", "kind": RouteBarriers.PULL, "why": "held"}) == PlayerCopy.PULL_REFUSED.held, "A refused pull has its note over water too")
	var ghost: Node3D = world._ramp_ghosts.get("slipway")
	_check(ghost != null and not ghost.visible, "The slipway has a dotted deck outline, hidden at the start")
	if ghost == null: return
	var route: Dictionary = RampRules.route_of(level, "slipway")
	var shown := {}
	var lines := {}
	var plate: Dictionary = level.stages[0].pressure_pads.filter(func(item: Dictionary) -> bool: return item.id == "slipway-pad")[0]
	for tide: String in ["low", "half", "high"]:
		for winch: String in ["stowed", "slip"]:
			for held: bool in [false, true]:
				var opening := start.duplicate(true)
				opening.mechanisms.controls.merge({"tide": tide, "winch": winch}, true)
				if held: opening.players.p0 = {"x": plate.position_cm[0], "z": plate.position_cm[1], "height": plate.height_cm, "surface_id": plate.surface_id}
				var sim := Simulation.new()
				sim.simulation_version = 19
				sim._reset_trusted(level, "set-the-tide", opening, {}, "a")
				var state: Dictionary = sim.snapshot()
				world.present(state, true)
				var key := "%s %s%s" % [tide, winch, " held" if held else ""]
				shown[key] = ghost.visible
				var push := Vector2.RIGHT
				var player := {"x": int(route.rect_cm[0]) - 14, "z": (int(route.rect_cm[1]) + int(route.rect_cm[3])) / 2}
				var fake := {"players": {"p0": player}}
				lines[key] = [world.refusal_note(fake, {"slot": "p0", "kind": RouteBarriers.EDGE, "push": push}), world.refusal_note(fake, {"slot": "p0", "kind": RouteBarriers.EDGE, "push": Vector2.LEFT}), world.refusal_note(fake, {"slot": "p0", "kind": RouteBarriers.OWNER, "push": push})]
	for key: String in shown:
		var flooded: bool = key.begins_with("half slip") or key.begins_with("high slip")
		_check(shown[key] == flooded, "%s: the outline is %s" % [key, "shown" if flooded else "hidden"])
		var said: Array = lines[key]
		_check(said == ([PlayerCopy.RAMP_FLOODED, "", ""] if flooded else ["", "", ""]), "%s: a push into the deck says %s: %s" % [key, "it is flooded" if flooded else "nothing", said])
	# Where it is drawn: flat on the deck's own floor plan, a little over it, in the shared dotted look.
	var outline: Node3D = ghost.get_meta("outline")
	_check(outline.get_parent() == ghost and outline.get_child_count() == 1 and int(outline.get_meta(SocketKit.OUTLINE_DASH_COUNT_META)) > 20, "It is the shared dotted ribbon round the deck")
	var material := outline.get_meta(SocketKit.OUTLINE_MATERIAL_META) as StandardMaterial3D
	_check(material.albedo_color.is_equal_approx(SocketKit.OUTLINE_CREAM) and material.render_priority >= SocketKit.OUTLINE_PRIORITY and material.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_DISABLED, "It is cream, drawn over the water, with no depth written")
	var middle: Vector3 = world.point([float(route.rect_cm[0] + route.rect_cm[2]) * 0.5, float(route.rect_cm[1] + route.rect_cm[3]) * 0.5])
	_check(is_equal_approx(ghost.position.y, float(route.height_cm) / 100.0) and absf(ghost.position.x - middle.x) < 0.01 and absf(ghost.position.z - middle.z) < 0.01 and ghost in world._static_keep(), "It lies flat at the deck's height over the deck, and the scenery fold leaves it free to show and hide")
	# It is showing now (the last state above was flooded). Reduce motion holds it steady; otherwise it pulses.
	_check(ghost.visible, "The last state shown was flooded")
	world.reduced_motion = false
	var alphas: Array = []
	for step in range(10):
		world.time = float(step) * 0.2
		world._swing_ramps(0.0)
		alphas.append(material.albedo_color.a)
	_check(alphas.max() - alphas.min() > 0.1, "While it shows, it pulses like the item outlines")
	world.queue_free()

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
