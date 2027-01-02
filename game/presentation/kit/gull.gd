extends Node3D
## The shore gull's life (kit/props.gd "gull"): little head turns and tilts, a
## breath, now and then a peck at the ground, a wing shuffle or a short flap.
## Decoration only. The pose is a function of the world's time and the gull's
## seed, so it never loops visibly and a test or a capture gets the same one.
## The world that dresses the gull calls pose_at (island_world._advance_alive);
## the feet stay with the prop and fold into the scenery.
const Models = preload("res://presentation/kit/models.gd")
const Motion = preload("res://presentation/kit/motion.gd")
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const PATH := "res://assets/models/seaside_bits.glb"
## Time is cut into beats; each draws its own head pose and, sometimes, an act.
const BEAT := 2.3
const PECK_SECONDS := 1.5
const SHUFFLE_SECONDS := 0.6
const FLAP_SECONDS := 0.9
enum {REST, PECK, SHUFFLE, FLAP}
## What it can be given to do instead of its own beats ("doing"; a dressing row's "does", a scene's "act"): how fast its wings beat
## (times a second), how far they reach (times their folded length), its body's lean back and how far its head shakes; "sulk" sits on
## the water with a frown, "sleep" on whatever it is put on, its head turned back on its shoulders.
const DOINGS := {
	"fly": {"beat": 4.0, "reach": 1.5, "lean": 0.12, "shake": 0.0},
	"panic": {"beat": 8.0, "reach": 1.5, "lean": 0.42, "shake": 0.5},
	"sulk": {},
	"sleep": {},
}
## Where the water stands on a gull that sits on it (its own height, m).
const WATERLINE := 0.074

var doing := "":
	set(value):
		if doing == value: return
		doing = value
		_wear()
var seed_of := 0
var _frown: Node3D
var _colors: Dictionary
var _foam: RefCounted
var _hip: Node3D
var _head: Node3D
var _wings: Array[Node3D] = []
var _rests: Dictionary = {}
## The body's rest point in the model, read once in build (every pose would look it up again).
var _pivot := Vector3.ZERO

func build(colors: Dictionary, gull_seed: int) -> void:
	name = "GullRig"
	seed_of = gull_seed
	_pivot = Models.transform(PATH, "gull").origin
	_hip = Node3D.new()
	_hip.name = "Hip"
	_hip.position = _pivot
	add_child(_hip)
	for part: String in ["gull", "gull_head", "gull_wing_l", "gull_wing_r"]:
		var mesh := Models.moving(PATH, part, colors, _hip)
		mesh.position -= _pivot
		_rests[mesh] = mesh.position
		if part == "gull_head": _head = mesh
		elif part != "gull": _wings.append(mesh)
	_colors = colors
	_wear()

## The frown it sulks with, and the water's ring round it.
func _wear() -> void:
	if _head == null: return
	rest()
	if doing == "sulk" and _frown == null:
		_frown = Models.moving(PATH, "gull_frown", _colors, _head)
		_frown.position = Vector3.ZERO
		_foam = WaterlineFoam.afloat(self, Vector2(0.13, 0.2), 1.0, Vector2.ZERO, WATERLINE, ["gull"])
	if _frown == null: return
	_frown.visible = doing == "sulk"
	_foam.ride(WATERLINE, 1.0 if doing == "sulk" else 0.0)

## Stands as built (Reduce motion).
func rest() -> void:
	_hip.rotation = Vector3.ZERO
	_hip.position = _pivot
	_head.rotation = Vector3.ZERO
	_head.position = _rests[_head]
	for wing: Node3D in _wings: wing.basis = Basis.IDENTITY

## What beat `index` does: the act, and when in the beat it starts.
func act(index: int) -> Dictionary:
	if index < 0: return {"kind": REST, "start": 0.0}
	var roll := _roll(index, 1)
	var kind := PECK if roll < 0.2 else SHUFFLE if roll < 0.32 else FLAP if roll < 0.42 else REST
	return {"kind": kind, "start": _roll(index, 2) * (BEAT - PECK_SECONDS)}

func pose_at(time: float) -> void:
	if doing == "sulk": _sulk(time)
	elif doing == "sleep": _sleep(time)
	elif DOINGS.has(doing): _fly(time, DOINGS[doing])
	else: _stand(time)

## Both wings out and beating, the body bobbing against them.
func _fly(time: float, how: Dictionary) -> void:
	var beat := time * TAU * float(how.beat)
	_pose(Vector3(0, -0.012 * sin(beat), 0), Vector3(-float(how.lean), 0, 0),
		Vector3(float(how.lean) * 0.6, float(how.shake) * sin(time * 23.0), float(how.shake) * 0.4 * sin(time * 17.0)))
	_open(1.55 + 0.75 * sin(beat), float(how.reach))

## Low on the water, rocking with it, its head turned away and back again.
func _sulk(time: float) -> void:
	var away := 0.55 * Motion.ease("inout", 0.5 + 1.4 * sin(time * 0.9 + float(seed_of % 7)))
	_pose(Vector3(0, 0.007 * sin(time * 2.1), 0), Vector3(0.05 * sin(time * 1.7), 0, 0.06 * sin(time * 1.3)), Vector3(0.1, away, 0))
	_open(0.0)

## Down on its feet, its head round on its back, breathing slowly.
func _sleep(time: float) -> void:
	_pose(Vector3(0, -0.045 + 0.005 * sin(time * 1.5), 0), Vector3(0.016 * sin(time * 1.5), 0, 0), Vector3(0.12, 2.5, 0))
	_head.position.y -= 0.03
	_open(0.0)

func _pose(off: Vector3, body: Vector3, head: Vector3) -> void:
	_hip.position = _pivot + off
	_hip.rotation = body
	_head.rotation = head
	_head.position = _rests[_head]

## Turns both wings out by `angle`, stretched to `reach` times their folded length.
func _open(angle: float, reach: float = 1.0) -> void:
	for index: int in _wings.size():
		_wings[index].basis = Basis(Vector3.BACK, -angle if index == 0 else angle) * Basis.from_scale(Vector3(1.0, reach, 1.0))

func _stand(time: float) -> void:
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
	_pose(Vector3(0, breath + lift, 0), Vector3(body_pitch, 0, 0), head)
	_head.position.y += breath * 0.6
	_open(wing)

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
