extends "res://presentation/kit/pieces/piece.gd"
## World kit: the water in a dip of a cart's track (kit/cart_track.gd dips()). The hollow is the track's own; this is the levels'
## water lying in it (kit/open_water.gd), coming up over the wet mud and draining away again. Its edge is wherever the ground round it comes up, never
## its own.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Track = preload("res://presentation/kit/cart_track.gd")
## Where the water stands when the dip is full, and when it is dry: under the mud.
const FULL := Track.BED - 0.04
const DRY := Track.BED - Track.MUD_UNDER - Track.DEEP - 0.06
## Seconds from dry to full.
const FILL := 0.9

## Its water has come up or gone down.
signal posed

var _water: MeshInstance3D
var _full := false
var _rect := Rect2()
var _level := 0.0

## Water for the dip over `rect` (m, on the plan) under `parent`. Dry to begin with.
static func build(rect: Rect2, parent: Node3D) -> RefCounted:
	var piece: RefCounted = new()
	piece.style = "dip"
	piece._rect = rect
	# Its edges lie in the slopes round the hollow.
	var sheet := rect.grow_individual(0.12, 0, 0.12, 0.2)
	piece._root("Dip", Vector3(sheet.get_center().x, 0, sheet.get_center().y), parent, false)
	piece._water = LazyScripts.fetch("res://presentation/kit/open_water.gd").new()
	piece._water.name = "DipWater"
	piece._water.build(sheet.size, sheet.get_center(), [], [])
	piece.root.add_child(piece._water)
	piece._pose()
	return piece

func set_held(wet: bool, immediate: bool = false) -> void:
	_full = wet
	if immediate:
		_level = 1.0 if wet else 0.0
		_pose()

## Whether its water stands over `at` (parent space).
func holds(at: Vector3) -> bool:
	return _level > 0.5 and _rect.has_point(Vector2(at.x, at.z))

## How high its water stands over `at` (parent space) as it is drawn now, -INF where there is none.
func surface(at: Vector3) -> float:
	return _water.position.y if _level > 0.0 and _rect.grow(0.12).has_point(Vector2(at.x, at.z)) else -INF

func moving() -> bool:
	return _level != (1.0 if _full else 0.0)

func advance(delta: float) -> void:
	_level = move_toward(_level, 1.0 if _full else 0.0, maxf(delta, 0.0) / FILL)
	_pose()

func moving_parts() -> Array[Node3D]:
	return [root]

func _pose() -> void:
	_water.visible = _level > 0.0
	_water.position.y = lerpf(DRY, FULL, smoothstep(0.0, 1.0, _level))
	posed.emit()
