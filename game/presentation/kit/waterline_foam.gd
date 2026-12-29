extends RefCounted
## World kit: the one waterline foam. Wherever a piece meets the water (a rope deck's planks and ropes, a stepping
## stone, a raft or any float's hull, a sluice plank) a thin broken soft foam line hugs the cut, drawn by
## kit/waterline_foam.gdshader as one multimesh a piece. A piece fills the cuts and commits; this draws them. Two
## shapes of cut:
##   line(): a straight cut across a part (a plank band, a rope, a gate plank): its position, its width along the cut.
##   ring(): the whole outline of something standing in the water (a hull, a stone): its footprint and how round.
##   hull(): the same, but along the thing's real outline at the water line (kit/hull_outline.gd), cut from its meshes.
## Both lie FOAM_LIFT over the surface, in the space of the piece's node, and take `shown` (0 to 1: how much of the
## foam shows, so it fades in as something sinks to the surface).
##
## Cheap by build: nothing is made until a cut first shows; the buffers (typed arrays) and the multimesh grow only
## the first time a piece needs that many cuts, and every re-place after writes into them, so a frame allocates
## nothing. A piece at rest never calls it, and draws nothing new. The shader reads the world's clock (set_clock),
## never TIME, so a held frame is the same frame; a NAN clock draws it still (Reduce motion).
##
## The one switch point for the graphics Effects setting: set_enabled(false) hides every foam at once (and any a piece
## builds later), set_enabled(true) shows them again. Nothing else decides whether foam is drawn.
##
## Helpers for the things that float and the things that sink, so no piece works them out itself:
##   afloat(): a float's one ring at its hull; ride() keeps it on the surface as the float bobs or sinks, and takes it
##     away as the hull's top goes under or its foot comes clear. Foam is all a float draws on the water: no rings.
##   broke(): how much of a sinking part's foam shows, by how far it breaks the surface.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const FoamShader := preload("res://presentation/kit/waterline_foam.gdshader")
const HullOutline := preload("res://presentation/kit/hull_outline.gd")
const Floats := preload("res://presentation/kit/floats.gd")
## The ways a limb's far points are looked for (the corners, edges and faces of a cube): whatever way it is turned, its
## lowest point is one of those, or within a hair of one.
const REACHES := [-1.0, 0.0, 1.0]
const GROUP := &"waterline_foam"
## The meta a deck keeps its row of stones' foam under (stones()), for the world that sinks them.
const META := &"waterline_foam_stones"
## A cut lies this far (m) over the surface, a line's quad reaches this far (m) to each side of it and
## LINE_PAD (m) past the cut's ends, and a ring's quad reaches REACH to every side of its outline.
const FOAM_LIFT := 0.004
const FOAM_REACH := 0.26
const LINE_PAD := 0.2
## How far (m) a sinking part's top may be under the surface before its foam is gone, and how far (m) its foot may be
## over the surface before the foam has begun to show.
const SUBMERGE := 0.03
## A float's foam fades over this much (m) of its top still out of the water: gone once it is under.
const FLOAT_FADE := 0.012
## The shader's colour alpha for a line (>= 0.5) and a ring (< 0.5).
## A lift smaller than this (m) is not drawn: a bobbing hull moves its ring a few times a second, not every frame.
const LIFT_STEP := 0.001
## A model stone's foam hugs this share of its plan (the stone narrows toward its foot), round this much (0 a box, 1 a stadium).
const STONE_SHARE := 1.08
const STONE_ROUND := 0.9
## Where (m, in a stone model's own space, its top at 0) the water meets it for the outline its foam hugs.
const STONE_SLICE := -0.04
const LINE := 1.0
const RING := 0.0
## A ring's shape value from here up is an outline's row (HullOutline) added to it: the ring hugs that real cut.
const HULL := 2.0

## Whether foam is drawn at all (the Effects setting's one switch).
static var enabled := true

## The multimesh a piece's cuts are drawn by (null until one first shows), and how many cuts are placed now.
var node: MultiMeshInstance3D
var count := 0
## A float's highest and lowest point (its own space, from its meshes; afloat() measures them), for ride(). A piece
## whose hull is lower than what stands on it (a raft's mast) sets `top` itself.
var top := INF
var foot := -INF
## A float's limbs (afloat()), each with a ring of its own that goes where the limb goes: [cut, parent, names, rest middle, rest place, each mesh's points].
var _limbs: Array = []
## The placed cuts, index 0..count-1: where (the piece's space), its size (a line's width, x; a ring's footprint),
## how shown it is, the sway lag of its run (radians), its shape (RING roundness 0..1, or -1 a line) and its turn
## about y (radians).
var at := PackedVector3Array()
var size := PackedVector2Array()
var shown := PackedFloat32Array()
var lag := PackedFloat32Array()
var shape := PackedFloat32Array()
var turn := PackedFloat32Array()
var _bases: Array[Basis] = []
var _parent: Node3D
var _name := "Waterline"
var _sway := 7.0
var _material: ShaderMaterial
var _surface_seen := Vector2(NAN, NAN)
var _clock_seen := -1.0

## A foam for the cuts of a piece, drawn under `parent` as a node called `node_name`; its sway lag turns over
## `sway_seconds`.
static func build(parent: Node3D, node_name: String = "Waterline", sway_seconds: float = 7.0) -> RefCounted:
	var foam: RefCounted = LazyScripts.fetch("res://presentation/kit/waterline_foam.gd").new()
	foam._parent = parent
	foam._name = node_name
	foam._sway = sway_seconds
	return foam

## Shows or hides every foam in the game: the graphics Effects setting calls this and nothing else.
static func set_enabled(on: bool) -> void:
	enabled = on
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null: tree.call_group(GROUP, &"set_visible", on)

# --- Filling the cuts ---

## Starts a new set of cuts (the buffers keep their room).
func clear() -> void:
	count = 0

## Adds a straight cut at `place`: `width` m along it, `along` radians of turn about y (0: along x).
## Returns its index.
func line(place: Vector3, width: float, how_shown: float, sway_lag: float = 0.0, along: float = 0.0) -> int:
	return _add(place, Vector2(width, 0.0), how_shown, sway_lag, -1.0, along)

## Adds the outline of something `footprint` (x, z m, in its own turned frame) standing in the water at `place`:
## `roundness` 0 a box to 1 a stadium. Returns its index.
func ring(place: Vector3, footprint: Vector2, roundness: float, how_shown: float, around: float = 0.0) -> int:
	return _add(place, footprint, how_shown, 0.0, clampf(roundness, 0.0, 1.0), around)

## Adds the ring of something whose mesh outline is `outline` (HullOutline.of: its row, box middle and box size, in the
## space of the thing's node), the node standing at `origin` (this foam's space) turned `yaw` about y and stretched
## `stretch` (x, z). Returns its index.
func hull(origin: Vector3, outline: Dictionary, stretch: Vector2, yaw: float, how_shown: float) -> int:
	var centre: Vector2 = (outline.centre as Vector2) * stretch
	var moved := Vector3(cos(yaw) * centre.x + sin(yaw) * centre.y, 0.0, -sin(yaw) * centre.x + cos(yaw) * centre.y)
	return _add(origin + moved, (outline.size as Vector2) * stretch, how_shown, 0.0, HULL + float(outline.row), yaw)

## Puts cut `index` round a new outline (as hull() takes it) and draws it: a
## hull that moves through the water is cut afresh.
func rehull(index: int, origin: Vector3, outline: Dictionary) -> void:
	var centre: Vector2 = outline.centre
	at[index] = origin + Vector3(centre.x, 0.0, centre.y)
	size[index] = outline.size
	shape[index] = HULL + float(outline.row)
	shown[index] = 1.0
	_lie(index)
	if node != null: node.multimesh.set_instance_color(index, _colour(index))
	place(index)

func _add(place: Vector3, wide: Vector2, how_shown: float, sway_lag: float, form: float, turned: float) -> int:
	var index := count
	if index >= at.size(): _grow(index + 1)
	at[index] = place
	size[index] = wide
	shown[index] = how_shown
	lag[index] = sway_lag
	shape[index] = form
	turn[index] = turned
	_lie(index)
	count += 1
	return index

## Room for `cuts` cuts, once (a re-place allocates nothing).
func _grow(cuts: int) -> void:
	at.resize(cuts)
	size.resize(cuts)
	shown.resize(cuts)
	lag.resize(cuts)
	shape.resize(cuts)
	turn.resize(cuts)
	_bases.resize(cuts)

## Draws the placed cuts (colour and place of every one; `placed` false leaves each cut's place to the caller's
## place(index, shift), for a piece that slides its cuts). Call after the cuts are filled; an empty set hides the foam.
func commit(placed: bool = true) -> void:
	if count == 0 and node == null: return
	_make()
	var instances := node.multimesh
	if instances.instance_count < count: instances.instance_count = count
	instances.visible_instance_count = count
	for index in range(count):
		instances.set_instance_color(index, _colour(index))
		if placed: place(index)

func _colour(index: int) -> Color:
	var roundness := shape[index]
	if roundness < 0.0: return Color(shown[index], size[index].x, lag[index], LINE)
	return Color(shown[index], roundness, lag[index], RING)

## Puts cut `index` where it is drawn, moved `shift` from where it was placed (a slid run).
func place(index: int, shift: Vector3 = Vector3.ZERO) -> void:
	if node == null: return
	node.multimesh.set_instance_transform(index, Transform3D(_bases[index], at[index] + shift))

## How the `index`th cut is turned and stretched, worked out as it is filled in: a swaying deck places its cuts every frame.
func _lie(index: int) -> void:
	var angle := turn[index]
	var along := Vector3(cos(angle), 0.0, -sin(angle))
	var over := Vector3(sin(angle), 0.0, cos(angle))
	var wide := size[index]
	var basis: Basis
	if shape[index] < 0.0: basis = Basis(along * (wide.x + LINE_PAD * 2.0), Vector3.UP, over * FOAM_REACH * 2.0)
	else: basis = Basis(along * (wide.x + FOAM_REACH * 2.0), Vector3.UP, over * (wide.y + FOAM_REACH * 2.0))
	_bases[index] = basis

## Moves cut `index` to height `y` (the piece's space) and draws it: a float's ring follows the surface as the hull bobs.
func lift_to(index: int, y: float) -> void:
	if index >= count or absf(at[index].y - y) < LIFT_STEP: return
	at[index].y = y
	place(index)

## Changes how shown cut `index` is (0 to 1) and draws it, if it changed.
func show_cut(index: int, how_shown: float) -> void:
	if index >= count or is_equal_approx(shown[index], how_shown): return
	shown[index] = how_shown
	if node != null: node.multimesh.set_instance_color(index, _colour(index))

# --- The shared look ---

## The world's clock to draw the foam at, in seconds (NAN: the foam is drawn still, Reduce motion).
func set_clock(seconds: float) -> void:
	if _material == null or (is_nan(seconds) and is_nan(_clock_seen)) or seconds == _clock_seen: return
	_clock_seen = seconds
	_material.set_shader_parameter("moving", 0.0 if is_nan(seconds) else 1.0)
	if not is_nan(seconds): _material.set_shader_parameter("clock", seconds)

## Fades the whole foam with the piece it belongs to (1 whole, 0 gone).
func set_fade(strength: float) -> void:
	if _material != null: _material.set_shader_parameter("fade", strength)

func _make() -> void:
	if node != null: return
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	_material = ShaderMaterial.new()
	_material.shader = FoamShader
	_material.render_priority = 2
	_material.set_shader_parameter("sway_seconds", _sway)
	_material.set_shader_parameter("rim", FOAM_REACH)
	_material.set_shader_parameter("hull_rows", HullOutline.texture())
	plane.material = _material
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = true
	instances.mesh = plane
	instances.instance_count = maxi(at.size(), 2)
	instances.visible_instance_count = 0
	node = MultiMeshInstance3D.new()
	node.name = _name
	node.multimesh = instances
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = enabled
	node.add_to_group(GROUP)
	_parent.add_child(node)

# --- Things that float ---

## The ring of a float whose hull is `footprint` (x, z m) at the origin of `parent`'s space, drawn under `parent` (the
## float's node: it moves with it). `slice` (the water's height in parent's space) lets the ring follow the real outline of
## parent's meshes there (the footprint, centre and roundness are then only the fallback when it has no mesh to cut). It stands on the surface: call lift_to(0, level - the float's height) as the float
## bobs (Floats.keel), the ring is always the first cut. `only` names the parts of parent that are its body: the outline
## is cut from those alone (a creature's shell and head, not its legs). A list among the names is a limb (a claw and its
## forearm): it has its own ring, shown while it is in the water.
static func afloat(parent: Node3D, footprint: Vector2, roundness: float = 0.3, centre: Vector2 = Vector2.ZERO, slice: float = NAN, only: Array = []) -> RefCounted:
	var foam := build(parent, "Waterline")
	var limbs := only.filter(func(part: Variant) -> bool: return part is Array)
	only = only.filter(func(part: Variant) -> bool: return not part is Array)
	var meshes := HullOutline.meshes_of(parent, only)
	if not meshes.is_empty():
		var box := _box_of(meshes)
		foam.top = box.end.y
		foam.foot = box.position.y
		# Never over the hull's middle: a thin thing riding low would be cut through what stands on it (a book's
		# crest), and its ring would hide under it.
		if not is_nan(slice): slice = minf(slice, (foam.top + foam.foot) * 0.5)
	var outline := {} if is_nan(slice) else HullOutline.of(parent, slice, only, true)
	if outline.is_empty(): foam.ring(Vector3(centre.x, FOAM_LIFT, centre.y), footprint, roundness, 1.0)
	else: foam.hull(Vector3(0.0, FOAM_LIFT, 0.0), outline, Vector2.ONE, 0.0, 1.0)
	for names: Array in limbs: foam._add_limb(parent, names)
	foam.commit()
	return foam

func _add_limb(parent: Node3D, names: Array) -> void:
	var box := _box_of(HullOutline.meshes_of(parent, names))
	if box.size == Vector3.ZERO: return
	var middle := box.get_center()
	# Cut low through the limb, where the water takes it: the water's own height may only graze it as it is posed now.
	var slice := box.position.y + box.size.y * 0.25
	var outline := HullOutline.of(parent, slice, names, true)
	if outline.is_empty(): return
	var index := hull(Vector3(0.0, FOAM_LIFT, 0.0), outline, Vector2.ONE, 0.0, 0.0)
	var points: Array = HullOutline.meshes_of(parent, names).map(func(entry: Array) -> PackedVector3Array: return _far_points((entry[0] as Mesh).get_faces()))
	_limbs.append([index, parent, names, middle, at[index], points])

## The few of `points` that reach farthest each of the ways (REACHES), for a limb's lowest point each frame.
static func _far_points(points: PackedVector3Array) -> PackedVector3Array:
	var found := PackedVector3Array()
	for x: float in REACHES:
		for y: float in REACHES:
			for z: float in REACHES:
				var way := Vector3(x, y, z).normalized()
				if way == Vector3.ZERO or points.is_empty(): continue
				var best := points[0]
				for point: Vector3 in points:
					if point.dot(way) > best.dot(way): best = point
				if not found.has(best): found.append(best)
	return found

static func _box_of(meshes: Array) -> AABB:
	var box := AABB()
	for entry: Array in meshes:
		var part: AABB = (entry[1] as Transform3D) * (entry[0] as Mesh).get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	return box

## The ring of a rowboat whose keel is at `boat`'s origin, on the water its kind floats it at (kit/floats.gd):
## call ride(level - boat.position.y) as it bobs.
static func rowboat(boat: Node3D) -> RefCounted:
	var draft := float(Floats.kind("rowboat").draft)
	var foam := afloat(boat, Vector2(1.0, 0.45), 0.9, Vector2.ZERO, draft)
	foam.ride(draft)
	foam.set_clock(NAN)
	return foam

## A float's ring on water standing at `level` (its own space): on the surface, whole while the hull is in the water and
## its top is out, fading as the top goes under or the foot comes clear. `strength` fades it with the float.
func ride(level: float, strength: float = 1.0) -> void:
	lift_to(0, level + FOAM_LIFT)
	show_cut(0, strength * _riding(top, foot, level))
	for limb: Array in _limbs:
		var meshes := HullOutline.meshes_of(limb[1], limb[2])
		var box := _box_of(meshes)
		# Its true lowest point: a turned box reaches lower than the limb, and would ring the water under a limb held over it.
		var low := INF
		for entry: int in meshes.size():
			for point: Vector3 in (meshes[entry][1] as Transform3D) * (limb[5][entry] as PackedVector3Array): low = minf(low, point.y)
		var moved := box.get_center() - (limb[3] as Vector3)
		var index := int(limb[0])
		at[index] = (limb[4] as Vector3) + Vector3(moved.x, 0.0, moved.z)
		at[index].y = level + FOAM_LIFT
		place(index)
		show_cut(index, strength * _riding(box.end.y, low + SUBMERGE, level))

## How much of a float's ring shows (0 to 1): eased out as its top goes down to the water or its foot comes clear of it.
static func _riding(its_top: float, its_foot: float, level: float) -> float:
	return smoothstep(0.0, FLOAT_FADE, its_top - level) * smoothstep(-SUBMERGE, 0.0, level - its_foot)

# --- Things that sink ---

## Puts every cut of a sinking part on the surface `level` (the piece's space) and shows it by how far the part
## breaks it (broke(): `top` and `foot` are the part's, same space). Draws only when level or showing changed, so a
## part at rest costs one compare; the first showing builds the multimesh, a part that never breaks the surface never does.
func surface(level: float, top: float, foot: float) -> void:
	var how := broke(top, foot, level)
	var seen := Vector2(level, how)
	if seen.is_equal_approx(_surface_seen): return
	_surface_seen = seen
	if node == null:
		if how <= 0.0: return
		for index in range(count):
			at[index].y = level + FOAM_LIFT
			shown[index] = how
		commit()
		return
	for index in range(count):
		lift_to(index, level + FOAM_LIFT)
		show_cut(index, how)

## How much of a sinking part's foam shows (0 to 1) given where its top and its foot are against the surface `level`:
## whole while its top stands at or over the surface, fading out as the top goes SUBMERGE under it; and not yet
## begun while its foot is still over the surface. A part never touching the water (a foot over it, a top far under
## it) shows none.
static func broke(top: float, foot: float, level: float) -> float:
	var over := clampf((top - (level - SUBMERGE)) / SUBMERGE, 0.0, 1.0)
	var wet := clampf((level - foot) / SUBMERGE, 0.0, 1.0)
	return over * wet

## A row of stones' foam: one ring a stone, kept on the deck's meta (META) for the world that sinks them
## (water_world.gd _sink_stones, the one sinking path for every row, a deck style's and a world's own). Whoever
## lays stones calls stones() once and stone() for each.
static func stones(deck: Node3D) -> RefCounted:
	var foam := build(deck, "StoneFoam")
	deck.set_meta(META, foam)
	return foam

## Adds the ring of the stone at `at` (the deck's space, its top at y 0), `width` m along the row and `depth` across it;
## `share` of that size is what the foam hugs (a model stone: STONE_SHARE; one with square sides: 1) and `roundness` how
## round (0 a box).
## With `holder` (the stone's model node: its transform is the stone's own place, turn and stretch) the foam hugs the model's
## real outline, cut STONE_SLICE under its top; the box is only the fallback for a model with no mesh there.
static func stone(foam: RefCounted, at: Vector3, width: float, depth: float, across_x: bool, share: float = STONE_SHARE, roundness: float = STONE_ROUND, holder: Node3D = null) -> void:
	var outline := {} if holder == null else HullOutline.of(holder, STONE_SLICE)
	if not outline.is_empty():
		foam.hull(Vector3(at.x, FOAM_LIFT, at.z), outline, Vector2(holder.scale.x, holder.scale.z), holder.rotation.y, 0.0)
		return
	var footprint := Vector2(width, depth) * share
	foam.ring(Vector3(at.x, FOAM_LIFT, at.z), footprint if across_x else Vector2(footprint.y, footprint.x), roundness, 0.0)
