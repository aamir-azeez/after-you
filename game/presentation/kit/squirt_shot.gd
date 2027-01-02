extends Node3D
## The Squirter's water in the air, standing where the rules have it (runtime.gd _shot_at). Levels 1 and 2 throw a water
## balloon that drips behind itself, level 3 a jet from the water gun's nozzle that bends along the way it flew. Made of plain
## solid looks; a live squirt, a friend's replay and the memory draw the same.
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const AbilityBack = preload("res://presentation/pip_wear/ability_back.gd")

const BALLOON := "res://assets/models/water_balloon.glb"
const JET_LEVEL := 3
const WATER := Color("4fb4ea")
## The balloon's size against the model, and the lean of its knot behind it.
const SIZE := 1.3
## Drips behind a balloon: how many, how far apart along the way it came (m), the first one's half width.
const DRIPS := 5
const DRIP_GAP := 0.13
const DRIP_SIZE := 0.03
## The jet: how many straight pieces it bends in, and how thick it is at the nozzle and where the water is (m).
const JET_PIECES := 16
const JET_THIN := 0.035
const JET_WIDE := 0.085
## How far along (m) the jet runs before it is on the way the water flew: it leaves the nozzle and bends into it.
const JET_JOIN := 1.2

var _jet := false
var _balloon: MeshInstance3D
var _bits: Array[MeshInstance3D] = []
## Where the water has been (the parent's space), the newest last.
var _way := PackedVector3Array()

func _init(level: int) -> void:
	_jet = level >= JET_LEVEL
	var look := Primitives.shared_material(WATER)
	var shape: Mesh = Primitives.shared_mesh("cylinder", 0.5, 1.0, 0.5) if _jet else Primitives.sphere_mesh(DRIP_SIZE)
	for _index in range(JET_PIECES if _jet else DRIPS):
		var bit := Primitives.mesh_node(shape, look, Vector3.ZERO, self)
		bit.visible = false
		_bits.append(bit)
	if _jet: return
	_balloon = Models.moving(BALLOON, "balloon", AbilityBack.COLORS.squirter[1], self)
	_balloon.scale = Vector3.ONE * SIZE

## The balloon waiting at `spot` (the parent's space) while its throw is aimed.
func wait_at(spot: Vector3) -> void:
	position = spot

## The water now at `spot` (the parent's space).
func show_at(spot: Vector3) -> void:
	position = spot
	if _way.is_empty() or not _way[-1].is_equal_approx(spot): _way.append(spot)
	if _jet: return
	if _way.size() > 1:
		var along := (_way[-1] - _way[-2]).normalized()
		# The knot trails behind the balloon.
		_balloon.basis = Basis(Quaternion(Vector3.UP, -along) if along.y < 0.999 else Basis.from_euler(Vector3(PI, 0.0, 0.0)).get_rotation_quaternion()) * Basis.from_scale(Vector3.ONE * SIZE)
	for index in range(_bits.size()):
		var at: Variant = _behind(DRIP_GAP * float(index + 1))
		_bits[index].visible = at is Vector3
		if at is Vector3:
			_bits[index].position = (at as Vector3) - spot + Vector3.DOWN * 0.02 * float(index)
			_bits[index].scale = Vector3.ONE * lerpf(1.0, 0.45, float(index) / float(_bits.size() - 1))

## Draws the jet from the gun's `nozzle` (global) along the way the water flew.
func tie(nozzle: Vector3) -> void:
	if not _jet: return
	if _way.is_empty(): return
	var off := to_local(nozzle) + position - _way[0]
	var flown := 0.0
	for index in range(1, _way.size()): flown += _way[index].distance_to(_way[index - 1])
	var join := clampf(flown, 0.01, JET_JOIN)
	var last := Vector3.ZERO
	for index in range(_bits.size()):
		var share := float(index + 1) / float(_bits.size())
		var at: Variant = _behind(flown * share) if index < _bits.size() - 1 else _way[0]
		var next := (at as Vector3 if at is Vector3 else _way[0]) - position + off * pow(maxf(0.0, 1.0 - flown * (1.0 - share) / join), 2.0)
		_bits[index].visible = flown > 0.05
		var wide := lerpf(JET_WIDE, JET_THIN, share)
		Primitives.stretch(_bits[index], last, next)
		_bits[index].basis = _bits[index].basis * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(wide, 1.06, wide))
		last = next

## The point `far` metres back along the way the water came, or null before its start.
func _behind(far: float) -> Variant:
	for index in range(_way.size() - 1, 0, -1):
		var step := _way[index].distance_to(_way[index - 1])
		if far <= step: return _way[index].lerp(_way[index - 1], far / maxf(step, 0.0001))
		far -= step
	return _way[0] if far < 0.001 and not _way.is_empty() else null
