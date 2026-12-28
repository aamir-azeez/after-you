extends Node3D
## What a soaking wet character stands in: a small puddle at its feet, and drops that swell under it and fall, one after another.
## A part like any other of kit/talker.gd (show_parts({"Wet": true})), which moves it on, so it stops with the world it is in.
## Reduce motion keeps the puddle alone.
const Primitives = preload("res://presentation/kit/primitives.gd")
const WATER := Color("a9d8e6")
const SHINE := 0.15
## Where the drops hang (metres, facing +z): under the elbows and under what is held in front.
const FROM: Array[Vector3] = [Vector3(-0.2, 0.2, 0.13), Vector3(0.04, 0.15, 0.31), Vector3(0.2, 0.2, 0.1)]
const DROP := 0.015
## A drop's round (seconds): it swells, falls, and is gone until its next; each starts a share of it after the one before.
const ROUND := 1.9
const SWELLS := 0.55
const GRAVITY := 9.8
## The puddle's patches: x and z of the middle, and how wide and deep it is (metres).
const PATCHES: Array[Vector4] = [Vector4(0.02, 0.05, 0.27, 0.2), Vector4(-0.27, 0.2, 0.05, 0.035), Vector4(0.24, 0.27, 0.035, 0.028)]
## Over the lines drawn on a floor (kit/pieces/deck.gd).
const FILM := 0.014

var _drops: Array[MeshInstance3D] = []
var _age := 0.0

func _init() -> void:
	name = "Wet"
	var look := Primitives.shared_material(WATER, SHINE)
	var puddle := Primitives.cached_built("wet_puddle", func() -> Mesh: return Primitives.cylinder_mesh(1.0, FILM, 1.0, 20))
	for patch: Vector4 in PATCHES:
		var spot := Primitives.mesh_node(puddle, look, Vector3(patch.x, FILM * 0.5, patch.y), self)
		spot.scale = Vector3(patch.z, 1.0, patch.w)
	var bead := Primitives.cached_built("wet_drop", _bead)
	for at: Vector3 in FROM:
		var drop := Primitives.mesh_node(bead, look, at, self)
		drop.hide()
		_drops.append(drop)

static func _bead() -> Mesh:
	var bead := Primitives.sphere_mesh(DROP)
	bead.radial_segments = 6
	bead.rings = 3
	return bead

func advance(delta: float, reduced: bool) -> void:
	_age += delta
	for index in _drops.size():
		var at := fposmod(_age - ROUND * index / _drops.size(), ROUND)
		var fell := 0.5 * GRAVITY * pow(maxf(at - SWELLS, 0.0), 2.0)
		var drop := _drops[index]
		drop.visible = not reduced and fell < FROM[index].y
		if not drop.visible: continue
		var grown := smoothstep(0.0, SWELLS, at)
		drop.position = FROM[index] - Vector3(0.0, fell, 0.0)
		# Longer than it is wide, more so as it falls.
		drop.scale = Vector3(grown, grown * (1.35 if fell == 0.0 else 1.8), grown)
