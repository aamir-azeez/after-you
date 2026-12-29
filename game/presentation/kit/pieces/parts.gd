extends RefCounted
## World kit: what every piece kit (lever.gd, selector.gd, pad.gd, goal.gd)
## shares: the palette, the shapes, and lighting a mesh. Every shape and colour
## comes from the kit caches (Primitives, released through SessionRelease);
## nothing here keeps a static of its own.
const Primitives = preload("res://presentation/kit/primitives.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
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
## The two ropes: the tan one of decks, lifts, ladders and pads, and the pale one of
## pulleys, hoists and water machines. Two looks, never merged.
const ROPE_TAN := Color("c9b48a")
const ROPE_PALE := Color("d1b98c")
const BRASS := Color("b8914f")
const STONE := Color("a8947a")
## The painted grip of a crank to be found and fitted (the lost winch handle, the well's windlass): bright, so it shows from across a level.
const GRIP := Color("d9573f")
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

## A sluice gate `width` across (x) standing at `at`: two timber posts `tall` high and a
## lintel, the blue plank in them. Returns the plank, which sits at SLUICE_SHUT
## (its middle's height) when the gate is shut; slide it up to open it.
const SLUICE_SHUT := 0.17
## The blue plank's height (m), its middle at its origin.
const SLUICE_PLANK_HEIGHT := 0.3
static func sluice_gate(width: float, at: Vector3, parent: Node3D, tall: float = 0.62) -> Node3D:
	var post := width * 0.5 - 0.03
	for x: float in [-post, post]: box(Vector3(0.06, tall, 0.06), TIMBER_DARK, at + Vector3(x, tall * 0.5, 0), parent)
	box(Vector3(width, 0.05, 0.07), TIMBER_DARK, at + Vector3(0, tall + 0.02, 0), parent)
	var plank := Node3D.new()
	plank.position = at + Vector3(0, SLUICE_SHUT, 0)
	parent.add_child(plank)
	box(Vector3(width - 0.12, SLUICE_PLANK_HEIGHT, 0.03), Color("6f9fb0"), Vector3.ZERO, plank)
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

## A hand winch (the crank stand of the lift, kit/pieces/lift.gd, and of a
## "crank" pad, kit/pieces/pad.gd): a timber frame whose drum lies along x, the
## rope leaving it towards +z. Built at `at`, scaled WINCH_SIZE, facing `toward`
## (a flat direction); returns {frame, drum}, the drum turning on x.
const WINCH_SIZE := 1.35
## How far from a spot's centre it stands, towards what it pulls: beside the
## pip on the spot, never behind it.
const WINCH_OFFSET := 0.66
const WINCH_DRUM := 0.13
## Where the rope leaves the drum, over the floor (m).
const WINCH_TOP := (0.46 + WINCH_DRUM) * WINCH_SIZE
static func hand_winch(at: Vector3, toward: Vector3, parent: Node3D) -> Dictionary:
	var frame := Node3D.new()
	frame.name = "LiftWinch"
	frame.position = at
	frame.rotation.y = atan2(toward.x, toward.z)
	frame.scale = Vector3.ONE * WINCH_SIZE
	parent.add_child(frame)
	for side in [-1, 1]:
		box(Vector3(0.06, 0.62, 0.08), TIMBER, Vector3(side * 0.24, 0.31, 0), frame)
		box(Vector3(0.10, 0.06, 0.34), TIMBER_DARK, Vector3(side * 0.24, 0.03, 0), frame)
	var drum := Node3D.new()
	drum.name = "WinchDrum"
	drum.position = Vector3(0, 0.46, 0)
	frame.add_child(drum)
	var barrel := rod(WINCH_DRUM, 0.42, TIMBER_LIGHT, Vector3.ZERO, drum)
	barrel.name = "Barrel"
	rod(WINCH_DRUM + 0.012, 0.30, ROPE_TAN, Vector3.ZERO, drum)
	# The crank handle turns with the drum.
	box(Vector3(0.03, 0.22, 0.03), IRON, Vector3(0.29, 0.10, 0), drum)
	rod(0.025, 0.12, BRASS, Vector3(0.34, 0.2, 0), drum)
	# The drum and its handle turn over the floor: their own sun shadow.
	ContactShadows.raised(drum)
	return {"frame": frame, "drum": drum}
