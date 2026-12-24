extends RefCounted
## World kit: the Throw's ground cue under a pip. While it charges, a soft ring
## fills round its feet (a faint full ring, and a ring of the same width growing
## out to it); while it aims, the ring turns into a small flat arrow on the ground
## pointing where the item will go; on release or cancel it fades out. Drawn like
## the pip's own ground ring (spirit_visual.gd: a thin torus in the pip's colour, matt)
## so it reads from any camera angle. Driven only by a wind-up dictionary
## (Abilities.wind_at, or the live aim's wind()), so live, replay and the friend's
## pip beside you show the same ring at the same ticks. Visual only.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")

## The ring's radius and half width (m); the pip's own ground ring is 0.34 across and as wide.
const RADIUS := 0.62
const HALF_WIDTH := 0.025
## How high over the pip's feet the ring and arrow lie (the pip's own ring is at 0.035).
const RING_LIFT := 0.04
const ARROW_LIFT := 0.05
## The growing ring starts at this share of the full ring.
const FILL_FROM := 0.45
const TRACK_ALPHA := 0.25
const FILL_ALPHA := 0.6
const ARROW_ALPHA := 0.8
## Seconds a cue takes to fade in or out (Reduce motion swaps at once).
const FADE := 0.15
## The arrow lies along +x from this far out to this far, its head this long and wide (m).
const ARROW_FROM := 0.5
const ARROW_TO := 1.0
const HEAD_LENGTH := 0.26
const HEAD_HALF := 0.15
const SHAFT_HALF := 0.05

static var _arrow_mesh: ArrayMesh

var root: Node3D
var _track: MeshInstance3D
var _fill: MeshInstance3D
var _arrow: MeshInstance3D
var _reduced := false
var _alpha := {"track": 0.0, "fill": 0.0, "arrow": 0.0}
var _goal := {"track": 0.0, "fill": 0.0, "arrow": 0.0}

## A throw cue under `spirit` (a pip node), in the colour of its ground ring.
static func start(spirit: Node3D, reduced: bool) -> RefCounted:
	var cue := new()
	cue._build(spirit, reduced)
	return cue

## Lets go of the cached arrow (SessionRelease calls this).
static func release_cached() -> void:
	_arrow_mesh = null

## Shows `wind` (Abilities.wind_at's shape; {} fades everything out), with
## `to_local` taking a direction in the simulation's world to this pip's space.
func set_wind(wind: Dictionary, to_local: Basis) -> void:
	var phase := str(wind.get("phase", ""))
	_goal.track = TRACK_ALPHA if phase == "charge" else 0.0
	_goal.fill = FILL_ALPHA if phase == "charge" else 0.0
	_goal.arrow = ARROW_ALPHA if phase == "aim" else 0.0
	if phase == "charge":
		var share := lerpf(FILL_FROM, 1.0, clampf(float(wind.get("fill", 0.0)), 0.0, 1.0))
		_fill.scale = Vector3(share, 1.0, share)
	elif phase == "aim":
		var degrees := deg_to_rad(float(wind.get("dir", 0)))
		var local := to_local * Vector3(cos(degrees), 0.0, sin(degrees))
		_arrow.rotation.y = atan2(-local.z, local.x)
	if _reduced: _alpha = _goal.duplicate()
	_apply()

## One frame of `delta` seconds. True while anything shows or is still due to.
func advance(delta: float) -> bool:
	if not is_instance_valid(root): return false
	for key: String in _alpha:
		_alpha[key] = move_toward(float(_alpha[key]), float(_goal[key]), float(_goal_peak(key)) * maxf(delta, 0.0) / FADE)
	_apply()
	for key: String in _alpha:
		if float(_alpha[key]) > 0.0 or float(_goal[key]) > 0.0: return true
	return false

## Removes the cue.
func release() -> void:
	if is_instance_valid(root): root.queue_free()

## What shows now: {"ring": bool, "arrow": bool} (for the checks).
func shown() -> Dictionary:
	return {"ring": _track.visible or _fill.visible, "arrow": _arrow.visible}

## The arrow's heading about the pip's up axis (radians, in the pip's space).
func arrow_heading() -> float:
	return _arrow.rotation.y

## The growing ring's share of the full ring now.
func fill_share() -> float:
	return _fill.scale.x

func _goal_peak(key: String) -> float:
	return {"track": TRACK_ALPHA, "fill": FILL_ALPHA, "arrow": ARROW_ALPHA}[key]

func _apply() -> void:
	for pair: Array in [[_track, "track"], [_fill, "fill"], [_arrow, "arrow"]]:
		var node: MeshInstance3D = pair[0]
		var alpha := float(_alpha[pair[1]])
		node.visible = alpha > 0.0
		(node.material_override as StandardMaterial3D).albedo_color.a = alpha

func _build(spirit: Node3D, reduced: bool) -> void:
	_reduced = reduced
	root = Node3D.new()
	root.name = "ThrowRing"
	spirit.add_child(root)
	var color := Color("dce8cb")
	var pips_ring: Variant = spirit.get("ground_ring")
	if pips_ring is MeshInstance3D and pips_ring.material_override is StandardMaterial3D: color = (pips_ring.material_override as StandardMaterial3D).albedo_color
	var shape := TorusMesh.new()
	shape.inner_radius = RADIUS - HALF_WIDTH
	shape.outer_radius = RADIUS + HALF_WIDTH
	shape.rings = 24
	shape.ring_segments = 8
	_track = _part("ThrowRingTrack", shape, color, RING_LIFT, false)
	_fill = _part("ThrowRingFill", shape, color, RING_LIFT, false)
	_arrow = _part("ThrowArrow", _arrow_shape(), color, ARROW_LIFT, true)

func _part(label: String, shape: Mesh, color: Color, lift: float, flat: bool) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = shape
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color, 0.0)
	material.roughness = 0.9
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if flat: material.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = Vector3(0.0, lift, 0.0)
	node.visible = false
	root.add_child(node)
	return node

## One flat arrow lying along +x (a shaft and a head), shared by every cue.
static func _arrow_shape() -> ArrayMesh:
	if _arrow_mesh != null: return _arrow_mesh
	var neck := ARROW_TO - HEAD_LENGTH
	var points := [
		Vector3(ARROW_FROM, 0, -SHAFT_HALF), Vector3(neck, 0, -SHAFT_HALF), Vector3(neck, 0, -HEAD_HALF), Vector3(ARROW_TO, 0, 0),
		Vector3(neck, 0, HEAD_HALF), Vector3(neck, 0, SHAFT_HALF), Vector3(ARROW_FROM, 0, SHAFT_HALF)]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for corner: Array in [[0, 1, 5], [0, 5, 6], [2, 3, 4]]:
		for index: int in [corner[0], corner[2], corner[1]]: tool.add_vertex(points[index])
	_arrow_mesh = tool.commit()
	SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/kit/throw_ring.gd"), "release_cached"))
	return _arrow_mesh
