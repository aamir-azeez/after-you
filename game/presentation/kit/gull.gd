extends Node3D
## The shore gull's life (kit/props.gd "gull"): little head turns and tilts, a
## breath, now and then a peck at the ground, a wing shuffle or a short flap.
## Decoration only. The pose is a function of the world's time and the gull's
## seed, so it never loops visibly and a test or a capture gets the same one.
## The world that dresses the gull calls pose_at (island_world._advance_alive);
## the feet stay with the prop and fold into the scenery.
const Models = preload("res://presentation/kit/models.gd")
const Motion = preload("res://presentation/kit/motion.gd")
const PATH := "res://assets/models/seaside_bits.glb"
## Time is cut into beats; each draws its own head pose and, sometimes, an act.
const BEAT := 2.3
const PECK_SECONDS := 1.5
const SHUFFLE_SECONDS := 0.6
const FLAP_SECONDS := 0.9
enum {REST, PECK, SHUFFLE, FLAP}

var seed_of := 0
var _hip: Node3D
var _head: Node3D
var _wings: Array[Node3D] = []
var _rests: Dictionary = {}

func build(colors: Dictionary, gull_seed: int) -> void:
	name = "GullRig"
	seed_of = gull_seed
	var pivot := Models.transform(PATH, "gull").origin
	_hip = Node3D.new()
	_hip.name = "Hip"
	_hip.position = pivot
	add_child(_hip)
	for part: String in ["gull", "gull_head", "gull_wing_l", "gull_wing_r"]:
		var mesh := Models.moving(PATH, part, colors, _hip)
		mesh.position -= pivot
		_rests[mesh] = mesh.position
		if part == "gull_head": _head = mesh
		elif part != "gull": _wings.append(mesh)

## Stands as built (Reduce motion).
func rest() -> void:
	_hip.rotation = Vector3.ZERO
	_hip.position = Models.transform(PATH, "gull").origin
	_head.rotation = Vector3.ZERO
	_head.position = _rests[_head]
	for wing: Node3D in _wings: wing.rotation = Vector3.ZERO

## What beat `index` does: the act, and when in the beat it starts.
func act(index: int) -> Dictionary:
	if index < 0: return {"kind": REST, "start": 0.0}
	var roll := _roll(index, 1)
	var kind := PECK if roll < 0.2 else SHUFFLE if roll < 0.32 else FLAP if roll < 0.42 else REST
	return {"kind": kind, "start": _roll(index, 2) * (BEAT - PECK_SECONDS)}

func pose_at(time: float) -> void:
	var t := maxf(time, 0.0)
	var index := int(t / BEAT)
	var age := t - float(index) * BEAT
	# The head glides from the last beat's look to this one's.
	var turn := Motion.ease("inout", (age - _roll(index, 3) * 1.2) / 0.28)
	var from := _look(index - 1)
	var head := from.lerp(_look(index), turn)
	var now := act(index)
	var u := age - float(now.start)
	var body_pitch := 0.0
	var lift := 0.0
	var wing := 0.0
	var breath := sin(t * 2.3 + float(seed_of % 7)) * 0.0022
	match int(now.kind):
		PECK:
			if u > 0.0 and u < PECK_SECONDS:
				# Down, a tap, half up, a second tap, and up again.
				var down := _ramp(u, 0.0, 0.3) - 0.45 * _ramp(u, 0.45, 0.62) + 0.45 * _ramp(u, 0.68, 0.84) - _ramp(u, 1.05, PECK_SECONDS)
				var level := 1.0 - _ramp(u, 0.0, 0.2) + _ramp(u, 1.2, PECK_SECONDS)
				head *= clampf(level, 0.0, 1.0)
				body_pitch = 0.6 * down
				head.x += 0.62 * down
		SHUFFLE:
			if u > 0.0 and u < SHUFFLE_SECONDS:
				wing = 0.38 * absf(sin(u / SHUFFLE_SECONDS * TAU))
				lift = 0.006 * Motion.kick(u, SHUFFLE_SECONDS)
		FLAP:
			if u > 0.0 and u < FLAP_SECONDS:
				var open := Motion.kick(u, FLAP_SECONDS)
				wing = open * (1.0 + 0.45 * sin(u / FLAP_SECONDS * TAU * 3.0))
				lift = 0.022 * open
				head.x -= 0.18 * open
	_hip.position = Models.transform(PATH, "gull").origin + Vector3(0, breath + lift, 0)
	_hip.rotation.x = body_pitch
	_head.rotation = head
	_head.position = (_rests[_head] as Vector3) + Vector3(0, breath * 0.6, 0)
	_wings[0].rotation = Vector3(0, 0, -wing)
	_wings[1].rotation = Vector3(0, 0, wing)

## The head's pose a beat settles on: pitch (down is positive), yaw and tilt.
func _look(index: int) -> Vector3:
	if index < 0: return Vector3.ZERO
	var yaw := (_roll(index, 4) - 0.5) * 1.5 if _roll(index, 5) < 0.75 else 0.0
	var tilt := (0.28 if _roll(index, 6) < 0.5 else -0.28) if _roll(index, 7) < 0.3 else 0.0
	return Vector3((_roll(index, 8) - 0.5) * 0.16, yaw, tilt)

static func _ramp(u: float, from: float, to: float) -> float:
	return Motion.ease("inout", (u - from) / (to - from))

## 0 to 1, the same for the same gull, beat and question.
func _roll(index: int, salt: int) -> float:
	var x := sin(float(seed_of % 9973) * 12.9898 + float(index) * 78.233 + float(salt) * 37.719) * 43758.5453
	return x - floorf(x)
