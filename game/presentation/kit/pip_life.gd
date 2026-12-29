extends RefCounted
## World kit: everything show-only that happens to a pip, round it and to what notices it, in one list for every world:
## the levels' and Home's (island_world.gd holds one, `pip_life`). A new effect goes in here, in step(), advance() or
## ambient(), and is on Home and in the levels at once; test_shared_paths.gd (_pip_life) keeps it that way.
##
## The worlds differ only in who moves the pips. A level's follow the snapshot (island_world.gd _process) and what happens
## to them is the snapshot's events; Home moves its own (home_stage.gd) and asks for a bonk or a teeter as it walks. Both
## then call step() for each pip and advance() once a frame.
##   step()          one pip's frame: what it stands on, its body, feet (steps, dust, prints and their sounds come from
##                   the pip's own signals, island_world.gd _create_spirit), face, idle pose and everything it wears
##   advance()       bonk stars and the lean past each other (kit/pip_bonk.gd), impacts (kit/impacts.gd: kicks, dust,
##                   squash, buzz) and the butterflies (kit/butterflies.gd)
##   ambient()       what notices the pips: characters (kit/talker.gd), lively props (kit/lively.gd), living ones; also
##                   under an ending scene
##   teeter(), bump(), held_at_drop(), bonk    the moments
## Presentation only: nothing here feeds a simulation, a recording or a replay's hash.
const PipBonk = preload("res://presentation/kit/pip_bonk.gd")
const EdgeTeeter = preload("res://presentation/kit/edge_teeter.gd")
const Butterflies = preload("res://presentation/kit/butterflies.gd")
const Lively = preload("res://presentation/kit/lively.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const Soundscape = preload("res://services/soundscape.gd")
## The dressing's small animals, which the graphics setting puts away with the butterflies. One that stands in for
## somebody in a story ("stands_for") always stays.
const ANIMALS := ["butterfly", "chick", "gull", "moon_hen"]

var _world: Node3D
## Two pips bonking or squeezing past each other: the one every world shows.
var bonk: RefCounted
var butterflies: RefCounted
## A talk or a scene has the picture (island_world.gd set_ending_quiet): the small animals keep off.
var quiet := false
var _teeter := EdgeTeeter.new()
## The parts of props that move by themselves and notice a pip (kit/lively.gd).
var _lively: Array[Node3D] = []
## What lives by itself among all this world shows (a node's "alive" meta: kit/gull.gd, kit/snail.gd).
var _alive: Array = []
var _animals: Array[Node3D] = []
var _animals_shown := true

func _init(world: Node3D) -> void:
	_world = world
	bonk = PipBonk.new(world)
	butterflies = Butterflies.new(world)

# --- A frame --------------------------------------------------------------------

## Pip `role`, drawn `moved` on from the last frame. `walking`: whether its feet walk (null: read from `moved`). `eases`
## (0 to 1): how much of the way its ring goes to what it stands on now. `carried`: a ride moves it.
func step(role: String, moved: Vector3, delta: float, walking: Variant = null, eases := 1.0, carried := false) -> void:
	var actor: Node3D = _world.actors[role]
	var under: float = _world.footing_at(actor.global_position) - _world.low_hops.dip(role, _world.actors)
	actor.footing = under if eases >= 1.0 else lerpf(actor.footing, under, eases)
	if carried: actor.advance_carried(delta, _world.reduced_motion)
	else: actor.advance_motion(moved, delta, _world.reduced_motion, walking)

## Once a frame, after every pip's step().
func advance(delta: float) -> void:
	bonk.advance(delta)
	if _world.impacts.moving(): _world.impacts.advance(delta)
	butterflies.advance(delta, quiet)

## Everything that notices the pips, on the world's own clock; an ending scene, which moves the pips itself, runs this too.
func ambient(delta: float) -> void:
	var pips := PackedVector3Array()
	for actor: Node3D in _world.actors.values():
		if actor.visible: pips.append(actor.global_position)
	for talker: Node3D in _world.talkers.values():
		# Their words and their place's sound go on as ever, however fast the turn plays.
		talker.advance(delta / maxf(_world.pace.now(), 1.0), pips, _world.reduced_motion)
		talker.face_to(_world.get_viewport().get_camera_3d())
	if not _lively.is_empty():
		if _world.reduced_motion: Lively.still(_lively)
		else:
			for cue: String in Lively.advance(_lively, _world.time, pips): Soundscape.play_on(_world.get_parent(), cue)
	# Living props move only while on screen, and stand still under Reduce motion.
	for bird: Variant in _alive:
		if not is_instance_valid(bird) or not bird.is_visible_in_tree(): continue
		if _world.reduced_motion: bird.rest()
		elif not is_instance_valid(_world.camera) or _world.camera.is_position_in_frustum(bird.global_position): bird.pose_at(_world.time)

## An ending scene's frame: the pips are its own, and the butterflies fly off.
func scene_frame(delta: float) -> void:
	butterflies.advance(delta, true)

## Everything ends at once (Home is covered or gone).
func end() -> void:
	bonk.end()
	_world.impacts.clear()
	butterflies.end()

# --- The moments ------------------------------------------------------------------

## Pip `role` wobbles over the drop it was held at, `toward` it.
func teeter(role: String, toward: Vector2) -> void:
	_world.actors[role].play_teeter(toward, _world.reduced_motion)

## Something held pip `role` back.
func bump(role: String) -> void:
	_world.actors[role].play_bump(_world.reduced_motion)

## For a pip no simulation steps: it faces the way it is pushed (`asked`, the step it was to take) and teeters when it is
## held (`got`, the step it took) at a `drop`. A level's turn finds the same by the same rule (barrier_refusals.gd).
func held_at_drop(role: String, delta: float, asked: Vector2, got: Vector2, drop: bool) -> void:
	_world.actors[role].set_stick(asked.normalized(), EdgeTeeter.walks_on(asked, got))
	var toward := _teeter.check(role, delta, asked, got, drop)
	if toward == Vector2.ZERO: return
	teeter(role, toward)
	_world.teetered.emit(role)

# --- What is about ------------------------------------------------------------------

## A stage is built anew.
func forget() -> void:
	_lively.clear()
	_alive.clear()
	_animals.clear()
	butterflies.forget()

## Whatever lives in `prop` moves from now on, until it is gone or the stage is built again: a dressing prop, an item, a
## scene's prop.
func enliven(prop: Node3D) -> void:
	_lively.append_array(Lively.found(prop))
	_alive = _alive.filter(is_instance_valid)
	if prop.has_meta("alive"): _alive.append(prop.get_meta("alive"))

## A dressing prop stands: its flowers draw butterflies, and an animal follows the graphics setting.
func dressed(prop: Node3D) -> void:
	enliven(prop)
	var kind := str(prop.get_meta("dressing_kind", ""))
	butterflies.haunt(prop, kind)
	if kind in ANIMALS and not prop.get_meta("dressing_spec", {}).has("stands_for"):
		_animals.append(prop)
		prop.visible = _animals_shown

func set_quality(quality: String) -> void:
	butterflies.show(GraphicsPolicy.animals(quality))
	if _animals_shown == GraphicsPolicy.animals(quality): return
	_animals_shown = not _animals_shown
	for prop: Node3D in _animals:
		if not is_instance_valid(prop): continue
		prop.visible = _animals_shown
		ContactShadows.came_or_went(prop)
