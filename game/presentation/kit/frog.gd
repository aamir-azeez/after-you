extends RefCounted
## The one frog's hop (assets/models/frog.glb, claude-20261010/tools/blender/models/frog.py): builds the frog with its
## legs apart and poses it by a hop amount from 0 (sitting) to 1 (landed and settled): a crouch, a push with the back
## legs kicked out behind and the nose up, an arc with the front legs tucked, nose down onto the front feet, a squash.
## Where the frog is comes from travel(), each part's pose from pose(); whatever plays the hop calls both with the
## same amount. It faces +z and nothing runs while it sits.
const Models = preload("res://presentation/kit/models.gd")
const MODEL := "res://assets/models/frog.glb"
const PARTS: Array[StringName] = [&"frog_body", &"frog_back_l", &"frog_back_r", &"frog_front_l", &"frog_front_r"]
## When the feet leave the ground and the front feet come down.
const LEAVE := 0.24
const LAND := 0.74
## [amount, value] keys, eased between. CROUCH 1 is sunk; PITCH in radians, above 0 nose down; KICK 1 is the back
## legs straight out; TUCK in radians, above 0 the front feet drawn back, below 0 reaching.
const CROUCH: PackedVector2Array = [Vector2(0, 0), Vector2(0.2, 1), Vector2(0.3, -0.3), Vector2(0.45, 0), Vector2(0.72, 0), Vector2(0.81, 0.9), Vector2(0.91, -0.2), Vector2(1, 0)]
const PITCH: PackedVector2Array = [Vector2(0, 0), Vector2(0.2, 0.06), Vector2(0.3, -0.42), Vector2(0.42, -0.32), Vector2(0.54, 0), Vector2(0.68, 0.36), Vector2(0.76, 0.26), Vector2(0.86, 0), Vector2(1, 0)]
const KICK: PackedVector2Array = [Vector2(0, 0), Vector2(0.21, 0), Vector2(0.32, 1), Vector2(0.5, 0.95), Vector2(0.66, 0.4), Vector2(0.76, 0), Vector2(1, 0)]
const TUCK: PackedVector2Array = [Vector2(0, 0), Vector2(0.22, 0), Vector2(0.36, 0.9), Vector2(0.52, 0.7), Vector2(0.68, -0.6), Vector2(0.78, -0.25), Vector2(0.9, 0), Vector2(1, 0)]
## A kicked back leg swings this far back about its hip and stretches this much along itself (hip to foot).
const KICK_TURN := 1.9
const KICK_STRETCH := 0.7
const LEG_WAY := Vector3(0, -0.83, 0.55)
## The frog tips about its middle, and rises this much a radian so the low end stays off the ground.
const MIDDLE := Vector3(0, 0.06, 0)
const TIP_LIFT := 0.09

## The frog with its parts apart under one "Hopper" node, its feet at the node's origin.
static func build(parent: Node3D, colors: Dictionary) -> Node3D:
	var frog := Node3D.new()
	frog.name = "Hopper"
	parent.add_child(frog)
	for part: StringName in PARTS: Models.moving(MODEL, part, colors, frog)
	return frog

## Where a frog hopping `from` to `to`, `height` high over the straight line, is at `u`; `size` is its scale.
static func travel(u: float, from: Vector3, to: Vector3, height: float, size: float = 1.0) -> Vector3:
	var air := clampf((u - LEAVE) / (LAND - LEAVE), 0.0, 1.0)
	return from.lerp(to, air) + Vector3(0, sin(air * PI) * height + absf(_at(PITCH, u)) * TIP_LIFT * size, 0)

## The transform of `part` (a child of build()'s node) at `u`.
static func pose(u: float, part: StringName) -> Transform3D:
	var hip := Models.transform(MODEL, part).origin
	var limb := Basis.IDENTITY
	if part == &"frog_back_l" or part == &"frog_back_r":
		var kick := _at(KICK, u)
		var more := KICK_STRETCH * kick
		var stretch := Basis(Vector3.RIGHT + LEG_WAY * LEG_WAY.x * more, Vector3.UP + LEG_WAY * LEG_WAY.y * more, Vector3.BACK + LEG_WAY * LEG_WAY.z * more)
		limb = Basis(Vector3.RIGHT, KICK_TURN * kick) * stretch
	elif part != &"frog_body":
		limb = Basis(Vector3.RIGHT, _at(TUCK, u))
	var sunk := _at(CROUCH, u)
	var squash := Basis.from_scale(Vector3(1.0 + 0.08 * sunk, 1.0 - 0.18 * sunk, 1.0 + 0.06 * sunk))
	var tip := Basis(Vector3.RIGHT, _at(PITCH, u))
	return Transform3D(tip, MIDDLE - tip * MIDDLE) * Transform3D(squash, Vector3.ZERO) * Transform3D(limb, hip)

static func _at(keys: PackedVector2Array, u: float) -> float:
	for index in range(1, keys.size()):
		if u <= keys[index].x:
			var from := keys[index - 1]
			return lerpf(from.y, keys[index].y, smoothstep(from.x, keys[index].x, u))
	return keys[keys.size() - 1].y
