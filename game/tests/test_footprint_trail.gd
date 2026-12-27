extends SceneTree
## Footprints (presentation/kit/footprint_trail.gd): a pip's step prints on
## whatever it walks on (every floor style, a plank deck, a bridge, a stone),
## at the pip's own height and tilted to its slope, a pip wearing a trail
## leaves that instead, a print fades out on its own clock, and the pool is
## capped. Driven by hand, so no
## timing is real.
const FootprintTrail = preload("res://presentation/kit/footprint_trail.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Surfaces = preload("res://presentation/kit/surfaces.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const Outfit = preload("res://services/outfit.gd")
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var trail: Node3D = FootprintTrail.new()
	world.add_child(trail)
	trail.set_process(false)
	_check_surfaces(world, trail)
	_check_fade(trail)
	_check_pool(world, trail)
	_check_paint(world, trail)
	_check_pip(world, trail)
	_check_long_walk(trail)
	_check_sources()
	world.free()
	print("FOOTPRINT TRAIL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Every style prints (and is heard), and a step prints anywhere a pip walks.
func _check_surfaces(world: Node3D, trail: Node3D) -> void:
	for style: String in Surfaces.STYLES:
		var floor := Node3D.new()
		world.add_child(floor)
		Surfaces.build({"id": "test", "rect_cm": [0, 0, 400, 400]}, style, floor)
		var ground: Node3D = null
		for node: Node in get_nodes_in_group_of(floor): ground = node
		_check(ground != null, "%s lays a ground" % style)
		if ground == null:
			floor.free()
			continue
		_check(Surfaces.STEP_OF.has(style) and SoundCues.STEP_SURFACES.has(Surfaces.STEP_OF[style]), "%s has a step sound surface" % style)
		_check(Surfaces.step_at([ground], Vector3(2, 0, 2)) == Surfaces.STEP_OF.get(style, "?"), "%s is heard as %s underfoot" % [style, Surfaces.STEP_OF.get(style, "?")])
		_check(trail.stamp(Vector3(2, 0, 2), 0.0, 1), "%s prints" % style)
		floor.free()
	# Anywhere a pip walks: in the gap between floors (a bridge, a stone), at a floor's edge, at another height (a raised deck).
	var lawn := ContactShadows.ground(world, Rect2(0, 0, 4, 4), 0.0, true)
	_check(trail.stamp(Vector3(6, 0, 2), 0.0, 1), "A step in the gap between floors (a bridge, a stone) prints")
	_check(trail.stamp(Vector3(0.03, 0, 2), 0.0, 1), "A step at a floor's very edge prints")
	_check(trail.stamp(Vector3(2, 0.5, 2), 0.0, 1) and is_equal_approx(trail.last_spot.y, 0.5 + FootprintTrail.LIFT), "A step on a raised deck prints at the deck's height, a hair over it")
	var flat := FootprintTrail.foot_spot(Vector3(2, 0, 2), 0.0, 1, 0.2, 0.0)
	var uphill := FootprintTrail.foot_spot(Vector3(2, 0, 2), 0.0, 1, 0.2, 0.4)
	_check(is_equal_approx(flat.y, FootprintTrail.LIFT) and is_equal_approx(uphill.y - flat.y, 0.2 * tan(0.4)), "A foot ahead on a slope sits on the slope, not in or over it")
	lawn.free()

## Nodes in the ground group under `parent`.
func get_nodes_in_group_of(parent: Node) -> Array:
	return get_nodes_in_group(ContactShadows.GROUND_GROUP).filter(func(node: Node) -> bool: return parent.is_ancestor_of(node))

## A print is full at birth and gone after LIFE, the pool going quiet.
func _check_fade(trail: Node3D) -> void:
	var lawn := ContactShadows.ground(trail.get_parent(), Rect2(0, 0, 4, 4), 0.0, true)
	trail.set_quality("balanced")
	_check(trail.live() == 0, "A fresh trail shows nothing")
	trail.stamp(Vector3(2, 0, 2), 0.0, 1)
	_check(trail.live() == 1 and trail.age_of(0) == 0.0, "A print is full when stamped")
	trail.advance(FootprintTrail.LIFE * 0.5)
	_check(trail.live() == 1 and is_equal_approx(trail.age_of(0), 0.5), "It is half gone halfway")
	trail.advance(FootprintTrail.LIFE * 0.5 + 0.01)
	_check(trail.live() == 0 and not trail.is_processing(), "It is gone after its life and the trail sleeps")
	lawn.free()

## Never more prints than the pool; Low keeps fewer; the oldest is reused.
func _check_pool(world: Node3D, trail: Node3D) -> void:
	var lawn := ContactShadows.ground(world, Rect2(-20, -20, 40, 40), 0.0, true)
	for quality: String in ["balanced", "low"]:
		trail.set_quality(quality)
		var cap: int = FootprintTrail.POOL_LOW if quality == "low" else FootprintTrail.POOL
		for index in range(cap * 3): trail.stamp(Vector3(index * 0.1 - 10, 0, 0), 0.0, 1)
		_check(trail.live() == cap and trail.pool_size() == cap, "%s holds at most %d prints, has %d" % [quality, cap, trail.live()])
	_check(FootprintTrail.POOL >= 2.0 * 6.0 * FootprintTrail.LIFE, "The pool holds a whole life of two walking pips' steps before reusing a print")
	_check(FootprintTrail.POOL_LOW < FootprintTrail.POOL and FootprintTrail.POOL <= 72, "The pool is small and Low smaller")
	trail.set_quality("balanced")
	lawn.free()

## A pip that stepped in wet paint leaves PAINTED prints in its colour, then plain ones again.
func _check_paint(world: Node3D, trail: Node3D) -> void:
	trail.set_quality("balanced")
	trail.wet = [{"at": Vector3(2, 0, 2), "radius": 0.4, "color": Color.RED}]
	var pip := Node3D.new()
	world.add_child(pip)
	var step := func(at: Vector3) -> Color:
		pip.position = at
		trail.step(pip)
		return trail._paints[posmod(trail._next - 1, trail.pool_size())]
	_check(step.call(Vector3(1, 0, 2)) == Color.BLACK and step.call(Vector3(2, 1, 2)) == Color.BLACK, "Dry feet print plain, over the paint too")
	_check(step.call(Vector3(2.1, 0, 2)) == Color.RED, "A step in the paint prints in its colour")
	var red := 1
	while red < 99 and step.call(Vector3(3 + red * 0.1, 0, 2)) == Color.RED: red += 1
	_check(red == FootprintTrail.PAINTED, "The paint wears off after a few steps: %d" % red)
	trail.wet = []
	pip.free()

## A pip's step alternates feet and prints under it only where there is ground.
func _check_pip(world: Node3D, trail: Node3D) -> void:
	var lawn := ContactShadows.ground(world, Rect2(0, 0, 4, 4), 0.0, true)
	var pip: Node3D = SpiritVisual.new()
	world.add_child(pip)
	pip.position = Vector3(2, 0, 2)
	var before: int = trail.live()
	_check(trail.step(pip) and trail.step(pip) and trail.live() == before + 2, "A pip's steps print")
	# One print per foot, each under its own foot: the two sides are a foot spread either side of the pip.
	var xs: Array[float] = []
	for phase: float in [PI, 0.01]:
		pip.step_phase = phase
		var printed: bool = trail.step(pip)
		xs.append(trail.last_spot.x - 2.0 if printed else 99.0)
	_check(is_equal_approx(xs[0], -FootprintTrail.SIDE) and is_equal_approx(xs[1], FootprintTrail.SIDE), "Left and right feet print a foot's spread either side of the pip: %s" % [xs])
	# A pip wearing a trail leaves that and no prints, in every mood of motion; without one it prints.
	pip.set_place(PipOutfit.WORLD)
	Outfit.show_unreleased = true
	pip.wear(Outfit.of("leaves", true))
	Outfit.show_unreleased = false
	pip.advance_motion(Vector3.ZERO, 0.001, false)
	before = trail.live()
	_check(pip.trail_walk() != null and trail.step(pip) and trail.live() == before and pip.trail_walk().number == 1, "A pip wearing a trail drops a trail mark, not a footprint")
	pip.advance_motion(Vector3.ZERO, 0.001, true)
	_check(trail.step(pip) and trail.live() == before and pip.trail_walk().number == 2, "Under Reduce motion it still leaves its trail")
	pip.wear({})
	_check(pip.trail_walk() == null and trail.step(pip) and trail.live() == before + 1, "A pip with its trail taken off prints footprints")
	# Rising ground lifts the foot: a step up a slope lies higher than a step on the flat.
	pip.position = Vector3(2, 0, 2)
	trail.step(pip)
	pip.position = Vector3(2.4, 0.2, 2)
	trail.step(pip)
	_check(trail.last_spot.y >= 0.2 + FootprintTrail.LIFT - 0.0001, "A print up a slope lies at its height")
	pip.position = Vector3(2, 0, 2)
	pip.position = Vector3(6, 0, 2)
	_check(trail.step(pip), "A pip off any floor (a bridge) prints")
	pip.position = Vector3(2, 0, 2)
	pip.hide()
	_check(not trail.step(pip), "A hidden pip prints nothing")
	pip.free()
	lawn.free()

## The old bridge footprints are gone with their name.
## GL Compatibility keeps a print's birth at half precision (16-bit floats): an
## empty slot's birth stays finite there, three long turns of walking keep
## every birth small and exact (the clock goes back, the prints' ages with it,
## none lost and none brought back), and an emptied slot has no area, so a
## stale place from an earlier turn never draws (the black quads at the feet
## on phones, The Falls, 0.9.1).
func _check_long_walk(trail: Node3D) -> void:
	_check(absf(FootprintTrail.NEVER) <= 65504.0 and -FootprintTrail.NEVER / FootprintTrail.LIFE >= 100.0, "An empty slot's birth stays finite at half precision and long gone")
	trail.set_quality("balanced")
	var step := 1.0 / 6.0
	var steady := int(FootprintTrail.LIFE / step)
	var widest := 0.0
	var latest := 0.0
	var counts := Vector2i(1 << 30, 0)
	for index in range(int(3 * 600.0 / step)):
		trail.stamp(Vector3(fmod(index * 0.05, 100.0) - 50.0, 0, 0), 0.0, 1 if index % 2 == 0 else -1)
		trail.advance(step)
		latest = maxf(latest, float(trail.get("_clock")))
		for born: float in (trail.get("_births") as PackedFloat32Array):
			if born != FootprintTrail.NEVER: widest = maxf(widest, absf(born))
		if index >= steady:
			counts.x = mini(counts.x, trail.live())
			counts.y = maxi(counts.y, trail.live())
	_check(latest <= FootprintTrail.REBASE_AFTER + 1.0, "Thirty minutes of walking keep the clock under a minute: %.1f s" % latest)
	_check(widest <= FootprintTrail.REBASE_AFTER + 1.0, "Every birth stays small and exact at half precision: %.1f" % widest)
	_check(counts.x >= steady - 1 and counts.y <= steady + 1, "A steady walk keeps the same prints through every rebase, none lost or back: %s, wanted %d" % [counts, steady])
	var many: MultiMesh = (trail.get_node("Prints") as MultiMeshInstance3D).multimesh
	many.set_instance_transform(0, Transform3D(Basis.IDENTITY, Vector3.ONE))
	if many.get_instance_transform(0).origin == Vector3.ONE:
		trail.set_quality("balanced")
		var with_area := 0
		for index in range(many.instance_count):
			if many.get_instance_transform(index).basis.determinant() != 0.0: with_area += 1
		_check(with_area == 0, "An emptied pool draws nothing where earlier prints were: %d slots keep an area" % with_area)
	else:
		print("NOTE this renderer keeps no MultiMesh instance data; the emptied slots are checked by the footprint probe capture")
	trail.advance(FootprintTrail.LIFE + 1.0)
	trail.set_quality("balanced")

func _check_sources() -> void:
	var shader := FileAccess.get_file_as_string("res://presentation/kit/footprint.gdshader")
	_check(shader.find("VERTEX *= shown") != -1 and shader.find("!(age < 1.0)") != -1, "A dead or broken print has no area and never draws (footprint.gdshader)")
	var source := FileAccess.get_file_as_string("res://presentation/light_world.gd")
	_check(source.find("RememberedFootsteps") == -1 and source.find("var footprint") == -1 and source.find("a68c60") == -1, "The lighthouse bridge draws no footprints of its own")
