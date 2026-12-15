extends SceneTree
## Footprints (presentation/kit/footprint_trail.gd): a pip's step prints on a
## ground that keeps prints (sand, grass, tile, indoor floors), never on a
## plank deck, a gap (bridge, water, stepping stone: no ground) or the edge,
## fades out on its own clock, and the pool is capped. Driven by hand, so no
## timing is real.
const FootprintTrail = preload("res://presentation/kit/footprint_trail.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Surfaces = preload("res://presentation/kit/surfaces.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const SpiritVisual = preload("res://presentation/spirit_visual.gd")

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
	_check_pip(world, trail)
	_check_sources()
	world.free()
	print("FOOTPRINT TRAIL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Each style by what the surface info says; the gap between floors prints nothing.
func _check_surfaces(world: Node3D, trail: Node3D) -> void:
	var kept: Array[String] = []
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
		var wants: bool = bool(Surfaces.STYLES[style].get("prints", true))
		var printed: bool = trail.stamp(Vector3(2, 0, 2), 0.0, 1)
		_check(printed == wants, "%s prints: %s" % [style, printed])
		if printed: kept.append(style)
		floor.free()
	for style: String in ["grass", "sand", "tile", "sandstone", "reed_bank"]: _check(style in kept, "%s keeps prints" % style)
	for style: String in ["deck", "timber", "boardwalk"]: _check(style not in kept, "%s keeps none" % style)
	# Two floors with a gap (a bridge, water or stepping stones lie there, no ground).
	var lawn := ContactShadows.ground(world, Rect2(0, 0, 4, 4), 0.0, true)
	var far := ContactShadows.ground(world, Rect2(8, 0, 4, 4), 0.0, true)
	_check(trail.stamp(Vector3(2, 0, 2), 0.0, 1), "A step well inside a floor prints")
	_check(not trail.stamp(Vector3(6, 0, 2), 0.0, 1), "A step in the gap between floors prints nothing")
	_check(not trail.stamp(Vector3(0.03, 0, 2), 0.0, 1), "A step at a floor's very edge prints nothing")
	_check(not trail.stamp(Vector3(2, 0.5, 2), 0.0, 1), "A pip standing at another height (a raised crossing) prints nothing")
	_check(trail.stamp(Vector3(10, 0.03, 2), 0.0, -1), "A step a little off the top still prints")
	lawn.free()
	far.free()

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
	pip.position = Vector3(6, 0, 2)
	_check(not trail.step(pip), "A pip off the floor prints nothing")
	pip.position = Vector3(2, 0, 2)
	pip.hide()
	_check(not trail.step(pip), "A hidden pip prints nothing")
	pip.free()
	lawn.free()

## The old bridge footprints are gone with their name.
func _check_sources() -> void:
	var source := FileAccess.get_file_as_string("res://presentation/light_world.gd")
	_check(source.find("RememberedFootsteps") == -1 and source.find("var footprint") == -1 and source.find("a68c60") == -1, "The lighthouse bridge draws no footprints of its own")
