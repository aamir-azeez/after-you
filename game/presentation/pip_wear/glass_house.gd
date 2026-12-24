extends RefCounted
## Glass house (hat): a small greenhouse on the head's top beside the leaf, as
## the hats board draws it: opaque matte mint panels (no glass shader, nothing
## see-through) in a cream frame with a gable roof, and two flowers growing
## inside, one red and one blue, drawn on its front panel. It leans away from
## the leaf and sits clear of it ("pokes_through"). One baked mesh, one draw call.
const Kit = preload("res://presentation/kit/pip_wear_kit.gd")

const FRAME := Color("eee9d4")
const PANEL := Color("9fd8c4")
const STEM := Color("5f9a4a")
const HEART := Color("f2b54e")
## Where the house's floor sits on the head and its turn (head space).
const AT := Vector3(0.17, 0.24, -0.03)
const TURN := Vector3(0.0, 0.42, -0.16)
## Its own space (x across, y up, z front): the walls' half sizes, the roof's
## ridge height over the walls, the panels' inset behind the frame, the
## bars' radius and the floor's thickness.
const WALLS := Vector3(0.15, 0.1, 0.115)
const RIDGE := 0.085
const INSET := 0.006
const BAR := 0.009
const BASE := 0.022
## The flowers on the front: each [x across the panel, height of the head,
## petal colour, lean (radians)]. Each grows from the floor on a stem with two
## leaves, its head five flat round petals round a gold heart.
const FLOWERS := [[-0.075, 0.165, Color("d9382f"), 0.12], [0.07, 0.15, Color("3f6fd4"), -0.1]]
const PETALS := 5
const PETAL_AT := 0.026
const PETAL_SIZE := Vector2(0.024, 0.021)
const HEART_SIZE := Vector2(0.02, 0.02)
const LEAF_SIZE := Vector2(0.03, 0.011)
const STEM_RADIUS := 0.0055
## Points round a flat shape's edge.
const EDGE := 6
## How far the drawing stands off the front panel.
const FACE := 0.004

## Metres a carried seed or lens sits higher while it is worn, just clear of
## the hat itself (a leaf may touch it; pip_outfit.gd lift_seed).
const SEED_LIFT := 0.225

static func wear(look: RefCounted) -> void:
	look.mesh(look.head(), Kit.cached_mesh("glass_house", _build), Kit.vertex_material())
	look.lift_seed(SEED_LIFT)

static func _build() -> Mesh:
	var parts := Kit.Parts.new()
	parts.push(Kit.Parts.place(AT, TURN))
	var w := WALLS
	var low := BASE
	var high := BASE + w.y * 2.0
	var top := high + RIDGE
	var centre := Vector3(0.0, (low + high) * 0.5, 0.0)
	# The floor: a cream slab the house stands on.
	_box(parts, FRAME, Vector3(0.0, BASE * 0.5 - 0.01, 0.0), Vector3(w.x + BAR, BASE * 0.5 + 0.01, w.z + BAR))
	# The mint panels: four walls and the roof's two slopes and two gables.
	var i := Vector3(w.x - INSET, 0.0, w.z - INSET)
	var corners := [Vector3(-i.x, low, i.z), Vector3(i.x, low, i.z), Vector3(i.x, low, -i.z), Vector3(-i.x, low, -i.z)]
	var walls := PackedVector3Array()
	for index in range(4):
		var a: Vector3 = corners[index]
		var b: Vector3 = corners[(index + 1) % 4]
		walls.append_array(PackedVector3Array([a, b, b + Vector3.UP * (high - low), a, b + Vector3.UP * (high - low), a + Vector3.UP * (high - low)]))
	parts.facets(PANEL, walls, centre)
	var ridge := [Vector3(-i.x, top - INSET, 0.0), Vector3(i.x, top - INSET, 0.0)]
	var eaves := [Vector3(-i.x, high, i.z), Vector3(i.x, high, i.z), Vector3(i.x, high, -i.z), Vector3(-i.x, high, -i.z)]
	var roof_inside := Vector3(0.0, high, 0.0)
	parts.facets(PANEL, PackedVector3Array([eaves[0], eaves[1], ridge[1], eaves[0], ridge[1], ridge[0], eaves[3], ridge[0], ridge[1], eaves[3], ridge[1], eaves[2], eaves[0], ridge[0], eaves[3], eaves[1], eaves[2], ridge[1]]), roof_inside)
	# The cream frame: posts, the wall tops, the gables, the ridge and the front's cross bars.
	var outer := [Vector3(-w.x, low, w.z), Vector3(w.x, low, w.z), Vector3(w.x, low, -w.z), Vector3(-w.x, low, -w.z)]
	for index in range(4):
		var a: Vector3 = outer[index]
		var b: Vector3 = outer[(index + 1) % 4]
		parts.rod(FRAME, a, a + Vector3.UP * (high - low), BAR, 4)
		parts.rod(FRAME, a + Vector3.UP * (high - low), b + Vector3.UP * (high - low), BAR, 4)
	var peak := [Vector3(-w.x, top, 0.0), Vector3(w.x, top, 0.0)]
	parts.rod(FRAME, peak[0], peak[1], BAR, 4)
	for side: float in [-1.0, 1.0]:
		for front: float in [-1.0, 1.0]:
			parts.rod(FRAME, Vector3(w.x * side, high, w.z * front), Vector3(w.x * side, top, 0.0), BAR, 4)
	parts.rod(FRAME, Vector3(0.0, low, w.z), Vector3(0.0, top - RIDGE * 0.02, w.z * 0.02), BAR * 0.85, 4)
	parts.rod(FRAME, Vector3(-w.x, (low + high) * 0.5, w.z), Vector3(w.x, (low + high) * 0.5, w.z), BAR * 0.85, 4)
	# The two flowers, lying on the front panel.
	for flower: Array in FLOWERS:
		_flower(parts, w.z + FACE, flower[0], flower[1], flower[2], flower[3])
	parts.pop()
	return parts.commit()

## A box of half sizes `half` about `at`, flat faced.
static func _box(parts: RefCounted, colour: Color, at: Vector3, half: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = half * 2.0
	parts.add(box, colour, Transform3D(Basis(), at))

## One flower: a stem up from the floor (leaning `lean`), two leaves, and a head of petals round a heart, flat on the panel.
static func _flower(parts: RefCounted, z: float, x: float, top: float, colour: Color, lean: float) -> void:
	var foot := Vector3(x - sin(lean) * (top - BASE), BASE, z)
	var head := Vector3(x, top, z)
	parts.rod(STEM, foot, head, STEM_RADIUS, 4)
	for side: float in [-1.0, 1.0]:
		var at := foot.lerp(head, 0.38 if side < 0.0 else 0.55) + Vector3(0.026 * side, 0.01, 0.0)
		parts.facets(STEM, _disc(at, LEAF_SIZE, side * 0.6), at - Vector3(0.0, 0.0, 0.05))
	for petal in range(PETALS):
		var angle := TAU * float(petal) / float(PETALS)
		var at := head + Vector3(sin(angle), cos(angle), 0.0) * PETAL_AT
		parts.facets(colour, _disc(at, PETAL_SIZE, -angle), at - Vector3(0.0, 0.0, 0.05))
	var heart := head + Vector3(0.0, 0.0, 0.002)
	parts.facets(HEART, _disc(heart, HEART_SIZE, 0.0), heart - Vector3(0.0, 0.0, 0.05))

## A flat ellipse of half sizes `half` turned by `roll` about +z, as a fan of triangles.
static func _disc(at: Vector3, half: Vector2, roll: float) -> PackedVector3Array:
	var fan := PackedVector3Array()
	for corner in range(EDGE):
		fan.append(at)
		for angle: float in [TAU * float(corner) / float(EDGE), TAU * float(corner + 1) / float(EDGE)]:
			var point := Vector2(sin(angle) * half.x, cos(angle) * half.y).rotated(roll)
			fan.append(at + Vector3(point.x, point.y, 0.0))
	return fan
