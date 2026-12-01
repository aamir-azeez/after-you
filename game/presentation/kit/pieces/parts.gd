extends RefCounted
## World kit: what every piece kit (lever.gd, selector.gd, pad.gd, goal.gd)
## shares: the palette, the shapes, and lighting a mesh. Every shape and colour
## comes from the kit caches (Primitives, released through SessionRelease);
## nothing here keeps a static of its own.
const Primitives = preload("res://presentation/kit/primitives.gd")
const OwnerMark = preload("res://presentation/kit/owner_mark.gd")

## The worlds' own palette (island_world, light_world read it from here).
const CREAM := Color("e9edd6")
const GOLD := OwnerMark.GOLD
const TEAL := OwnerMark.TEAL
## A lit goal's and a held pad's glow.
const LIGHT := Color("ffe4a5")
## What a goal still waits for while a pip stands on it (kit/pieces/goal.gd
## present_missing).
const MISSING := Color("e5484d")
## Timber, iron and brass of the machines (winch, bolt, valve) and the harbour.
const TIMBER := Color("7a5d45")
const TIMBER_DARK := Color("5f4a38")
const TIMBER_LIGHT := Color("9b7653")
const IRON := Color("4f5458")
const IRON_LIGHT := Color("7b8287")
const BRASS := Color("b8914f")
const STONE := Color("a8947a")
## A machine's painted marks (a valve's dial ticks, its arrow).
const MARK := Color("f3e6c8")
## A house's timber floor, frame, plaster, window glass and painted shutter
## boards, and the dark timber of its garden posts.
const HOME_TIMBER := Color("ad8c67")
const HOME_FRAME := Color("80664e")
const HOME_PLASTER := Color("e2d6b6")
const GLASS := Color("729b95")
const BOARD := Color("628c7a")
const POST := Color("7a5c40")

## The colour of an owner slot ("p0" gold, else teal).
## A control's colour: its owner's, or cream for one either pip works (open
## controls, core/physical/runtime.gd OPEN_RULES_VERSION).
static func owner_color(slot: String) -> Color:
	if slot.is_empty(): return CREAM
	return GOLD if slot == "p0" else TEAL

static func box(size: Vector3, color: Color, at: Vector3, parent: Node3D) -> MeshInstance3D:
	return Primitives.mesh_node(Primitives.cached_box(size), Primitives.shared_material(color), at, parent)

## A sluice gate `width` across (x) standing at `at`: two timber posts and a
## lintel, the blue plank in them. Returns the plank, which sits at SLUICE_SHUT
## (its middle's height) when the gate is shut; slide it up to open it.
const SLUICE_SHUT := 0.17
static func sluice_gate(width: float, at: Vector3, parent: Node3D) -> Node3D:
	var post := width * 0.5 - 0.03
	for x: float in [-post, post]: box(Vector3(0.06, 0.62, 0.06), TIMBER_DARK, at + Vector3(x, 0.31, 0), parent)
	box(Vector3(width, 0.05, 0.07), TIMBER_DARK, at + Vector3(0, 0.64, 0), parent)
	var plank := Node3D.new()
	plank.position = at + Vector3(0, SLUICE_SHUT, 0)
	parent.add_child(plank)
	box(Vector3(width - 0.12, 0.3, 0.03), Color("6f9fb0"), Vector3.ZERO, plank)
	# The cream lip stops 1.5 cm short of each end of the blue plank, so no end face is level with it.
	box(Vector3(width - 0.15, 0.03, 0.04), Color("d7e8ea"), Vector3(0, 0.06, 0), plank)
	return plank

static func sphere(radius: float, color: Color, at: Vector3, parent: Node3D) -> MeshInstance3D:
	return Primitives.mesh_node(Primitives.cached_shape(Primitives.sphere_mesh(radius)), Primitives.shared_material(color), at, parent)

static func cylinder(radius: float, height: float, color: Color, at: Vector3, parent: Node3D) -> MeshInstance3D:
	return Primitives.mesh_node(Primitives.cached_shape(Primitives.cylinder_mesh(radius, height)), Primitives.shared_material(color), at, parent)

## A flat ring lying on the floor, `radius` to its tube's middle.
static func ring(radius: float, color: Color, at: Vector3, parent: Node3D) -> MeshInstance3D:
	return Primitives.mesh_node(Primitives.cached_shape(Primitives.ring_mesh(radius)), Primitives.shared_material(color), at, parent)

## A small machine sphere (fewer faces than sphere()).
static func ball(radius: float, color: Color, at: Vector3, parent: Node3D) -> MeshInstance3D:
	return Primitives.mesh_node(Primitives.shared_mesh("sphere", radius), Primitives.shared_material(color), at, parent)

## A cylinder lying along x.
static func rod(radius: float, length: float, color: Color, at: Vector3, parent: Node3D) -> MeshInstance3D:
	var node := Primitives.mesh_node(Primitives.shared_mesh("cylinder", radius, length, radius), Primitives.shared_material(color), at, parent)
	node.rotation.z = PI / 2.0
	return node

## A cylinder standing up (top radius `top` when given), with `sides` faces.
static func disc(radius: float, height: float, color: Color, at: Vector3, parent: Node3D, top: float = -1.0, sides: int = 12) -> MeshInstance3D:
	return Primitives.mesh_node(Primitives.cached_shape(Primitives.cylinder_mesh(radius, height, top, sides)), Primitives.shared_material(color), at, parent)

## A torus of `radius` to its tube's middle and `tube` thick each side.
static func torus(radius: float, tube: float, color: Color, at: Vector3, parent: Node3D, rings: int = 18, sides: int = 6) -> MeshInstance3D:
	var shape := TorusMesh.new()
	shape.inner_radius = radius - tube
	shape.outer_radius = radius + tube
	shape.rings = rings
	shape.ring_segments = sides
	return Primitives.mesh_node(Primitives.cached_shape(shape), Primitives.shared_material(color), at, parent)

## A mesh's glow: `energy` of `color`, none at 0. An unlit kit look lights as
## the kit's glowing look of the same colour, which holds exactly the values a
## lit copy would, so meshes that glow alike share one material; anything else
## changes its own copy, never a look other meshes share.
static func glow(node: MeshInstance3D, color: Color, energy: float) -> void:
	var mat := node.material_override as StandardMaterial3D
	if energy <= 0.0 and not mat.emission_enabled: return
	if mat.emission_enabled == (energy > 0.0) and mat.emission == color and is_equal_approx(mat.emission_energy_multiplier, energy): return
	if energy > 0.0 and not mat.emission_enabled and Primitives.is_cached(mat):
		node.material_override = Primitives.shared_material(mat.albedo_color, mat.roughness, color, energy)
		return
	mat = Primitives.own_material(node)
	mat.emission_enabled = energy > 0.0
	mat.emission = color
	mat.emission_energy_multiplier = energy
