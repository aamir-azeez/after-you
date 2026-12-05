extends SceneTree
## A selector's handle leans to the screen side of the pill that names its
## value: the first value's pill stands on the left of its bubble, so at the
## first value the handle (a rope wheel's knob) leans left, and at the next
## value right. Every selector style goes through kit/pieces/selector.gd, so
## built here once on any frame turn and any camera view the shared piece is
## proved for every level; the sides are read from real node positions
## projected on the journey view plane, never from the values' order.
const Selector = preload("res://presentation/kit/pieces/selector.gd")
const Lever = preload("res://presentation/kit/pieces/lever.gd")
const LabelBubble = preload("res://presentation/kit/label_bubble.gd")
const Registry = preload("res://services/chapter_registry.gd")
const JourneySimulation = preload("res://core/journey/simulation.gd")
const AT := Vector3(1, 0.5, 2)
const STYLES := ["plain", "brass", "lamp_post", "gate_arch", "shutter", "rope_wheel"]
const VIEWS := [Vector3(3, 13, 10), Vector3(-3, 13, 10), Vector3(8, 12, 18), Vector3(10, 10, -4), Vector3(-9, 11, -7)]
const TURNS := [0.0, 0.7, PI, -PI / 2.0]
var checks := 0
var failures := 0
var _seen := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var script := GDScript.new()
	script.source_code = "extends Node3D\nvar view := Vector3(3, 13, 10)\nfunc camera_from() -> Vector3:\n\treturn view\n"
	script.reload()
	for view: Vector3 in VIEWS:
		for turn: float in TURNS:
			var world := Node3D.new()
			world.set_script(script)
			world.set("view", view)
			root.add_child(world)
			# The piece's own frame turns; the bubble stands in the unturned world.
			var frame := Node3D.new()
			frame.rotation.y = turn
			world.add_child(frame)
			for style: String in STYLES:
				var piece: RefCounted = Selector.build(style, AT, frame, {"values": ["bank", "garden"], "owner": "p0", "id": "s"})
				var bubble: Node3D = LabelBubble.create(world, AT + Vector3(0, 0.8, 0), ["bank", "garden"], "bank")
				var pills := [_x(bubble.labels[0].global_position, view), _x(bubble.labels[1].global_position, view)]
				for index in range(2):
					piece.set_value(index, true)
					var lean := _lean(piece, style, view)
					var pill_side: float = pills[index] - pills[1 - index]
					_check(lean * pill_side > 0.0, "%s, view %s, turn %.2f: value %d leans toward its pill (lean %.3f, pill %.3f)" % [style, view, turn, index, lean, pill_side])
			world.queue_free()
			await process_frame
	for key: String in Registry.keys():
		if Registry.is_journey(key): await _chapter(key)
	_check(_seen > 0, "At least one chapter has a selector (%d selectors checked)" % _seen)
	print("SELECTOR SIDE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Every selector of a chapter at its own camera, at each value it shows.
func _chapter(key: String) -> void:
	var level := Registry.definition(key)
	var checkpoint := Registry.initial_checkpoint(key)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var world: Node3D = Registry.world_script(key).new()
	viewport.add_child(world)
	world.reduced_motion = true
	world.load_level(level)
	var listed: Array[String] = []
	for stage: Dictionary in level.stages:
		world.show_stage(stage)
		world.present_history(checkpoint)
		var sim := JourneySimulation.new()
		var pinned := JourneySimulation.pinned_rules(level)
		if pinned > 0: sim.simulation_version = pinned
		sim._reset_trusted(level, str(stage.id), checkpoint, {}, "a")
		var state: Dictionary = sim.snapshot()
		for id: String in world._journey_switches:
			var switch: Dictionary = world._journey_switches[id]
			var piece: RefCounted = world._lever_pieces[id]
			var view: Vector3 = (switch.bubble as LabelBubble).view
			listed.append("%s/%s (%s)" % [stage.id, id, piece.style])
			for index in range(switch.values.size()):
				var turned: Dictionary = state.duplicate()
				turned.controls = state.get("controls", {}).duplicate()
				turned.controls[id] = switch.values[index]
				world.present(turned, true)
				await process_frame
				# A lever has two poses: with three values only the first and last
				# pill sit clearly to one side of it (a middle pill is no side).
				# A swing bridge's tiller has a grip each end, so it leans no one way.
				if piece.style == "swing_bridge": continue
				if switch.values.size() > 2 and piece.style not in ["valve", "rope_wheel"] and index not in [0, switch.values.size() - 1]: continue
				var lean := _lean(piece, piece.style, view)
				var here := _x(switch.bubble.labels[index].global_position, view)
				var mean := 0.0
				for label: Label3D in switch.bubble.labels: mean += _x(label.global_position, view) / float(switch.bubble.labels.size())
				if absf(here - mean) < 0.05: continue
				_seen += 1
				_check(lean * (here - mean) > 0.0, "%s %s: %s at %s leans toward its pill (lean %.3f, pill %.3f)" % [key, stage.id, id, switch.values[index], lean, here - mean])
	print("SELECTORS %s: %s" % [key, ", ".join(listed)])
	viewport.queue_free()
	await process_frame

## The handle's tip (a rope wheel's knob) over its pivot, on the view plane's x.
func _lean(piece: RefCounted, style: String, view: Vector3) -> float:
	if style == "rope_wheel":
		var wheel: Node3D = piece.moving_parts().back()
		return _x(wheel.global_transform * Vector3(Selector.WHEEL_R, 0, 0), view) - _x(wheel.global_position, view)
	if style == "valve":
		var pointer: Node3D = piece.wheel().find_child("WheelPointer", false, false)
		return _x(pointer.global_position, view) - _x(piece.wheel().global_position, view)
	var anchor: Node3D = piece.anchor
	return _x(anchor.global_transform * Vector3(0, Lever.KNOB_CENTRE, 0), view) - _x(anchor.global_position, view)

func _x(world: Vector3, view: Vector3) -> float:
	return LabelBubble.plane_point(world, view).x

func _check(ok: bool, what: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", what)
	return ok
