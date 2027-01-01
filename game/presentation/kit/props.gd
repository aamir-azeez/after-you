extends RefCounted
## World kit: scenery props built from a chapter's dressing data
## (content/dressing). Props are visual only: no collision, no state, never
## read by a simulation. Every kind also reports its extent, which the
## dressing lint uses to keep props off routes and out of the camera's view of
## the spirits and controls.
##
## A spec is a Dictionary: "kind", "at" [x_cm, z_cm], optional "surface"
## (island id whose height it stands on), "y" (cm above that), "size" (scale),
## "rot" (degrees about Y), and kind-specific fields. Line kinds (fence, hedge,
## row) take "from" and "to" instead of "at".

const Parts = preload("res://presentation/kit/pieces/parts.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const SoftMist = preload("res://presentation/kit/soft_mist.gd")
const HoseRun = preload("res://presentation/kit/hose_run.gd")
const Gull = preload("res://presentation/kit/gull.gd")
const PipeOddity = preload("res://presentation/kit/pipe_oddity.gd")
const EndingSet = preload("res://presentation/kit/ending_set.gd")
const SchoolSet = preload("res://presentation/kit/school_set.gd")
const InkCircle = preload("res://presentation/kit/ink_circle.gd")
const SpaceSet = preload("res://presentation/kit/space_set.gd")
const Models = preload("res://presentation/kit/models.gd")
const Lively = preload("res://presentation/kit/lively.gd")
const SpiritIdle = preload("res://presentation/spirit_idle.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const ChapterIndex = preload("res://content/chapters/index.gd")
const MODEL_DIR := "res://assets/models/"

const TIMBER := Color("8a6b4e")
const TIMBER_LIGHT := Color("b08a62")
const TIMBER_DARK := Color("6b5038")
const TRUNK := Color("806f59")
const LEAF := Color("7fa36a")
const LEAF_DARK := Color("5f8a5a")
const LEAF_LIGHT := Color("9cbf7e")
const CROWN := Color("659d86")
const CROWN_LIGHT := Color("8daf83")
const FRUIT := Color("ebc28f")
const BLOSSOMS := [Color("f1c27d"), Color("e9a3a0"), Color("f4ecd0"), Color("d6b0e0")]
const LAMP := Color("ffd894")
const LAMP_GLOW := Color("f2a94e")
const STONE := Color("c9b79a")
const STONE_DARK := Color("a3906f")
const PLASTER := Color("efe2c4")
const ROOF := Color("b5654a")
const ROOF_DARK := Color("8f4b38")
const POT := Color("b97b5a")
const PICKET := Color("efe4c8")
const WINDOW_WARM := Color("ffe0a0")
const ROPE := Parts.ROPE_PALE
const SOIL := Color("6b5240")
## The little lighthouse's red bands and cap.
const STRIPE := Color("c4574a")

## A standard lamp's cloth shade.
const SHADE := Color("f1dfb6")

## The slot colours a "story_bit" of any other model than kit/story_bits.gd's starts from; its row's "colors" go over them.
const BIT_COLORS := {"stool": Color("5e3f2a"), "wood": TIMBER, "wood_light": TIMBER_LIGHT, "wood_dark": TIMBER_DARK, "leaf": LEAF, "leaf_dark": LEAF_DARK, "stone": STONE, "stone_dark": STONE_DARK, "plaster": PLASTER, "roof": ROOF, "pot": POT, "rope": ROPE,
	"frog": Color("7fa36a"), "frog_belly": Color("f4e8c4"), "eye": Color("3b3330"), "cheek": Color("e2a48a")}

## Kinds lower than this (metres) never hide a spirit or a control.
const LOW := 0.16
## The share of a kind's footprint (extent()) that rests on the ground: a
## tree stands on its trunk, a lamp on its foot. A kind not named rests on
## the whole of it.
const FOOT_SHARE := {"tree": 0.25, "pine": 0.3, "lantern": 0.6, "lamp_post": 0.45, "torch": 0.6, "standard_lamp": 0.8, "pile_lamp": 0.35, "signal_lamp": 0.6, "signpost": 0.35, "tower": 0.8, "lighthouse": 0.8, "bush": 0.8, "fern": 0.6,
	"moon_tree": 0.3, "moss_puff": 0.85, "shrooms": 0.6, "patch_rocket": 0.7, "whirligig": 0.4, "moon_cottage": 0.85, "parasol": 0.25, "sunflower": 0.4}
## Kinds hung on a wall or a quay face, resting on no floor.
const HUNG := ["ivy", "shelf", "frame", "basket"]
## Kinds that are only light lying on whatever is under them.
const GLOWS := ["light_pool"]
## Kinds in the air: nothing under them holds them up.
const FLIES := ["butterfly"]
## Kinds set into what the world builds (a falls pouring through the gorge
## wall, the wheel turning in the mill's race, the Lighthouse's keep built with its gallery deck, a jetty over the water): they stand where they are put.
const FIXTURES := ["waterfall", "mill_wheel", "hose_run", "pipe_oddity", "ending_set", "pier", "lighthouse", "stream", "sea", "stamp_print"]
## How far (metres at size 1) a kind's model reaches under its spot: it stands
## sunk in the ground or the water's bed (extent()'s base is that deep).
const BELOW := {"dock": 0.3, "rock": 0.07, "fishing_rod": 0.14, "reed_bed": 0.16, "dead_tree": 0.26, "stilt_hut": 0.42, "sunken_boat": 0.9, "windmill": 1.67, "pipe_oddity": 1.1, "far_hill": 0.4}
## Kinds that float on water rather than stand on its bed; a gull does while it sulks (kit/gull.gd).
const FLOATS := ["boat", "raft"]
static func floats(spec: Dictionary) -> bool: return str(spec.get("kind", "")) in FLOATS or str(spec.get("does", "")) == "sulk"

## Kinds on a pole that may stand in water with no ground under them: given
## "wade" (cm), the pole runs that far down under the base to the water's
## bed. Each is the pole's width at size 1 (metres): a mooring post and a
## post box on its post. A lamp by the water stands on ground (a footing if
## need be).
const WADERS := {"post": 0.11, "post_box": 0.07}
## Kinds that may stand out in open water on purpose, down to its bed (a
## boat floats on it, a pole wades): landmarks of a marsh or a shore. Any
## other kind rests on ground.
const IN_WATER := ["windmill", "stilt_hut", "sunken_boat", "dead_tree", "reed_bed", "reeds", "rock", "far_hill"]

## Whether a kind may stand out in open water (IN_WATER, FLOATS, WADERS).
static func stands_in_water(kind: String) -> bool:
	return kind in IN_WATER or kind in FLOATS or WADERS.has(kind)
## Flat kinds that cover a patch of floor (rugs, and paths of stones or
## boards): small markers on the floor keep off them (island_world.floor_covers).
const FLOOR_COVERS := ["rug", "path", "chalk"]
## A bank's top layer: this thick (metres), its top face half of it above the
## bank's height, so it never shares a depth with the bank's sides.
const BANK_LAYER := 0.03
## A cobble wall's full height and depth (metres), nudged stones included.
const STONE_WALL_HEIGHT := 0.34
const STONE_WALL_DEPTH := 0.32
## A cobble wall's rows, bottom up: [centre height, least radius, radius
## spread, offset along the wall in stones, how far its stones wander].
const COBBLE_ROWS := [[0.075, 0.09, 0.02, 0.5, 0.7], [0.165, 0.088, 0.02, 0.0, 0.7], [0.255, 0.078, 0.016, 0.5, 1.0]]
## Warm stones that sit with terracotta and dusk light.
const STONES := [Color("d6b68a"), Color("a67f57"), Color("e3cca5"), Color("8f6f50"), Color("c49a6c")]
## The dark core behind the stones: the gaps between them read as shadow.
const STONE_CORE := Color("4f4034")
## Shell colours: cream, coral and pink.
const SHELLS := [Color("fbf4e4"), Color("f6a88e"), Color("f9c9d4"), Color("fde6cf")]

## Footprint (metres, world xz), height above its base and the base offset.
## "flat" props may lie on walkable floor; every other prop must stay off it.
static func extent(spec: Dictionary) -> Dictionary:
	var s := float(spec.get("size", 1.0))
	var kind := str(spec.get("kind", ""))
	var radius := 0.2 * s
	var height := 0.3 * s
	var half := Vector2.ZERO
	match kind:
		"tree": radius = 0.5 * s; height = 1.55 * s
		"pine": radius = 0.42 * s; height = 1.7 * s
		"bush": radius = 0.35 * s; height = 0.45 * s
		"flowers": radius = 0.32 * s; height = 0.14 * s
		"tuft": radius = 0.08 * s; height = 0.012
		"bank":
			var r: Array = spec.rect
			return {"rect": Rect2(Vector2(float(r[0]), float(r[1])) / 100.0, Vector2(float(r[2] - r[0]), float(r[3] - r[1])) / 100.0), "height": (float(spec.get("height", 12)) + float(spec.get("deep", 30))) / 100.0, "base": (float(spec.get("y", 0)) - float(spec.get("deep", 30))) / 100.0, "flat": false}
		"rock": radius = 0.3 * s; height = 0.2 * s
		"lantern": radius = 0.2 * s; height = 0.9 * s
		"lamp_post": radius = 0.16 * s; height = 1.45 * s
		"pile_lamp": radius = 0.31 * s; height = 1.45 * s
		"signal_lamp": radius = 0.16 * s; height = 1.49 * s
		"torch": radius = 0.2 * s; height = 0.8 * s
		"standard_lamp": radius = 0.26 * s; height = 1.36 * s
		"bench": half = Vector2(0.42, 0.16) * s; height = 0.45 * s
		"pot": radius = 0.12 * s; height = 0.34 * s
		"fern": radius = 0.28 * s; height = 0.4 * s
		"crate": radius = 0.2 * s; height = 0.32 * s * (2.0 if spec.get("stack", false) else 1.0)
		"signpost": radius = 0.38 * s; height = 1.05 * s
		"cottage": half = Vector2(float(spec.get("width", 160)) * 1.225, float(spec.get("depth", 110)) * 1.42) / 200.0 * s; height = 2.0 * s
		"tower": radius = 0.75 * s; height = 3.3 * s
		"lighthouse":
			# the keep, its porch and the gallery rail on its west flank: not centred on its foot
			var keep := _point(spec.get("at", [0, 0]))
			return {"rect": Rect2(keep + Vector2(-3.96, -2.04) * s, Vector2(5.24, 3.6) * s), "height": 4.4 * s, "base": float(spec.get("y", 0)) / 100.0, "flat": false, "wall": false}
		"post": radius = 0.07 * s; height = float(spec.get("height", 100)) / 100.0
		"rug", "path": half = Vector2(float(spec.get("width", 100)), float(spec.get("depth", 60))) / 200.0; height = 0.018
		"sea": half = Vector2(float(spec.get("width", 100)), float(spec.get("depth", 60))) / 200.0; height = 0.01
		"stamp_print": half = Vector2.ONE * float(spec.get("width", 20)) / 200.0; height = 0.002
		"planter": half = Vector2(float(spec.get("width", 120)), float(spec.get("depth", 40))) / 200.0 + Vector2(0, 0.065 * s); height = 0.45 * s
		"basket": radius = 0.16 * s; height = 0.34 * s
		"ivy": radius = 0.07 * s; height = 0.0
		"boat": half = Vector2(0.62, 0.26) * s; height = 0.4 * s
		"raft": half = Vector2(0.62, 0.42) * s; height = 0.15 * s
		"bollard": radius = 0.09 * s; height = 0.15 * s
		"barrel": radius = 0.15 * s; height = 0.32 * s
		"lobster_pot": half = Vector2(0.20, 0.14) * s; height = 0.18 * s
		"shelf": half = Vector2(0.45, 0.1) * s; height = 0.5 * s
		"frame": half = Vector2(0.22, 0.03) * s; height = 0.3 * s
		"shells": radius = 0.15 * s; height = 0.02
		"dock": half = Vector2(1.13, 0.42) * s; height = 0.14 * s
		"buoy": radius = 0.15 * s; height = 0.27 * s
		"net_rack": half = Vector2(0.5, 0.06) * s; height = 0.7 * s
		"driftwood": half = Vector2(0.27, 0.12) * s; height = 0.2 * s
		"starfish": radius = 0.07 * s; height = 0.02
		"gull": half = Vector2(0.09, 0.19) * s; height = 0.3 * s
		"snail": half = Vector2(0.12, 0.05) * s; height = 0.23 * s
		"tide_pool": radius = 0.36 * s; height = 0.12 * s
		"beach_grass": radius = 0.15 * s; height = 0.45 * s
		"waterfall": return _falls_extent(spec, s)
		"hose_run": return HoseRun.extent(spec)
		"pipe_oddity": half = PipeOddity.half(spec); height = PipeOddity.height(spec)
		"ending_set": return EndingSet.extent(spec)
		"pier": half = Vector2(float(spec.get("length", PIER.x)), float(spec.get("width", PIER.y))) / 200.0 + Vector2.ONE * PIER_EDGE; height = float(spec.get("deep", PIER_DEEP)) / 100.0
		"mill_wheel": half = Vector2(MILL_WHEEL_RADIUS + 0.12, 0.25) * s; height = (MILL_WHEEL_RADIUS * 2.0 + 0.2) * s
		"windmill": radius = 2.0 * s; height = 5.45 * s
		"stilt_hut": half = Vector2(1.21, 1.46) * s; height = 3.65 * s
		"sunken_boat": half = Vector2(1.41, 1.21) * s; height = 0.62 * s
		"dead_tree": radius = 0.89 * s; height = 3.5 * s
		"reed_bed": radius = 0.75 * s; height = 1.47 * s
		"post_box": radius = 0.2 * s; height = 1.19 * s
		"reeds": radius = 0.21 * s; height = 0.78 * s
		"stamp_desk": half = Vector2(0.38, 0.24) * s; height = 0.87 * s
		"ink_circle": radius = InkCircle.radius_of(spec); height = 0.0
		"ink_steps":
			var path := InkCircle.points(spec)
			var walk := Rect2(path[0], Vector2.ZERO)
			for point: Vector2 in path: walk = walk.expand(point)
			return {"rect": walk.grow(0.09), "height": 0.0, "base": float(spec.get("y", 0)) / 100.0, "flat": true}
		"keeper_desk": half = Vector2(0.56, 0.42) if spec.get("loose", false) else Vector2(0.27, 0.42); height = 0.15
		"stream": return {"rect": LazyScripts.fetch("res://presentation/kit/story_stream.gd").plan(spec.site), "height": 0.6, "base": float(spec.get("y", 0)) / 100.0, "flat": false}
		"story_bit":
			var box := Models.bounds(_bit_path(spec), _bit_part(spec))
			half = Vector2(maxf(absf(box.position.x), absf(box.end.x)), maxf(absf(box.position.z), absf(box.end.z))) * s; height = box.end.y * s
		"washing_line": half = Vector2(0.76, 0.1) * s; height = 1.02 * s
		"fishing_rod": half = Vector2(0.14, 0.46) * s; height = 0.9 * s
		"rope_coil": radius = 0.17 * s; height = 0.08 * s
		"bell_frame": half = Vector2(0.55, 0.34); height = 1.8
		"hung_bell": radius = 0.25; height = 0.0
		"light_pool": radius = float(spec.get("radius", 80)) / 100.0 * s; height = 0.0
		"fence", "hedge", "wall", "stone_wall", "star_fence":
			var from := _point(spec.from)
			var to := _point(spec.to)
			var width := 0.1 if kind == "star_fence" else 0.06 if kind == "fence" else 0.36 * s if kind == "hedge" else STONE_WALL_DEPTH if kind == "stone_wall" else float(spec.get("thickness", 12)) / 100.0
			var rect := Rect2(from.min(to), Vector2.ZERO).expand(from.max(to)).grow(width * 0.5)
			var tall := 0.52 * s if kind == "star_fence" else 0.38 * s if kind == "fence" else 0.5 * s if kind == "hedge" else STONE_WALL_HEIGHT if kind == "stone_wall" else float(spec.get("height", 120)) / 100.0
			return {"rect": rect, "height": tall, "base": float(spec.get("y", 0)) / 100.0, "flat": false}
	if SchoolSet.has(kind):
		var school := SchoolSet.size(spec, s)
		half = Vector2(school.x, school.y)
		height = school.z
	if SpaceSet.has(kind):
		var space := SpaceSet.size(spec, s)
		half = Vector2(space.x, space.y)
		height = space.z
	if bool(spec.get("wall", false)): radius = minf(radius, 0.12)
	var at := _point(spec.get("at", [0, 0]))
	var footprint := Rect2(at - half, half * 2.0) if half != Vector2.ZERO else Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
	if half != Vector2.ZERO and absf(fmod(float(spec.get("rot", 0)), 180.0)) > 45.0 and absf(fmod(float(spec.get("rot", 0)), 180.0)) < 135.0:
		footprint = Rect2(at - Vector2(half.y, half.x), Vector2(half.y, half.x) * 2.0)
	# A pier's "y" is its walking top and its piles go "deep" under it, so it is as tall as that and stands that far down.
	var base := float(spec.get("y", 0)) / 100.0 - (height if kind == "pier" else float(BELOW.get(kind, SpaceSet.hangs(kind))) * s)
	if bool(spec.get("rail", false)): height += 0.38
	if kind == "ivy": base -= float(spec.get("length", 60)) / 100.0
	return {"rect": footprint, "height": height + float(BELOW.get(kind, SpaceSet.hangs(kind))) * s, "base": base, "flat": height <= 0.02 or kind in ["ivy"], "wall": bool(spec.get("wall", false))}

## Expands rows into single props; every other spec passes through.
static func expand(specs: Array) -> Array:
	var result: Array = []
	for spec: Dictionary in specs:
		if str(spec.get("kind", "")) != "row":
			result.append(spec)
			continue
		var count := int(spec.get("count", 2))
		var from := Vector2(float(spec.from[0]), float(spec.from[1]))
		var to := Vector2(float(spec.to[0]), float(spec.to[1]))
		for index in range(count):
			var item: Dictionary = spec.of.duplicate(true)
			var at := from.lerp(to, float(index) / float(maxi(count - 1, 1)))
			item["at"] = [at.x, at.y]
			for key: String in ["surface", "y"]:
				if spec.has(key) and not item.has(key): item[key] = spec[key]
			if bool(spec.get("vary", true)) and (count > 1 or spec.get("vary", false)):
				vary(item, index, at.x, (to - from) / float(maxi(count - 1, 1)), not bool(spec.get("vary", false)))
				_keep_within(item, from, to)
			result.append(item)
	return result

## The `index`th prop of a varied row at `x` cm: a little smaller or larger
## and turned, the same every build.
## With `step` (cm, the row's step from one prop to the next) it also slips
## up to a quarter step along the row and a few cm across it, so a row never
## reads as a grid.
## `gentle` is the default for every repeated row that does not ask for
## "vary": true: size within 8%, a turn within 12 degrees, a slip of a tenth
## of a step and 2 cm across, so a tidy row stays tidy. A row opts out with
## "vary": false.
static func vary(item: Dictionary, index: int, x: float, step: Vector2 = Vector2.ZERO, gentle: bool = false) -> void:
	var seed := absi(hash("%d,%d" % [index, roundi(x)]))
	if gentle:
		item["size"] = float(item.get("size", 1.0)) * (0.92 + 0.16 * _seeded(seed, 1))
		item["rot"] = float(item.get("rot", 0)) + roundf(24.0 * _seeded(seed, 2) - 12.0)
		if step == Vector2.ZERO or not item.has("at"): return
		var nudge := step * (_seeded(seed, 3) - 0.5) * 0.2 + step.orthogonal().normalized() * (_seeded(seed, 4) - 0.5) * GENTLE_ACROSS
		item["at"] = [roundi(float(item.at[0]) + nudge.x), roundi(float(item.at[1]) + nudge.y)]
		return
	item["size"] = float(item.get("size", 1.0)) * (0.8 + 0.2 * _seeded(seed, 1))
	item["rot"] = float(item.get("rot", 0)) + roundf(360.0 * _seeded(seed, 2))
	if step == Vector2.ZERO or not item.has("at"): return
	var slip := step * (_seeded(seed, 3) - 0.5) * 0.5 + step.orthogonal().normalized() * (_seeded(seed, 4) - 0.5) * VARY_ACROSS
	item["at"] = [roundi(float(item.at[0]) + slip.x), roundi(float(item.at[1]) + slip.y)]

## Slides a varied row's prop back along the row to between its ends `from`
## and `to` (cm), so a row never wanders past where it was set.
static func _keep_within(item: Dictionary, from: Vector2, to: Vector2) -> void:
	var span := from.distance_to(to)
	if span <= 0.0: return
	var along := (to - from) / span
	var placed := Vector2(float(item.at[0]), float(item.at[1]))
	var t := (placed - from).dot(along)
	if t >= 0.0 and t <= span: return
	var kept := placed + along * (clampf(t, 0.0, span) - t)
	item["at"] = [roundi(kept.x), roundi(kept.y)]

## How far (cm) a varied row's props wander across it, all told.
const VARY_ACROSS := 6.0
const GENTLE_ACROSS := 4.0

## The height (cm above its surface) a prop stands at on this bank: the top
## face of its top layer. Never the bank's own height, which is under it.
static func bank_top(spec: Dictionary) -> float:
	return float(spec.get("y", 0)) + float(spec.get("height", 12)) + BANK_LAYER * 50.0

static func _point(coords: Array) -> Vector2:
	return Vector2(float(coords[0]), float(coords[1])) / 100.0

## Builds one prop under parent at base height base_y (metres). lit: lanterns
## and windows glow. Returns the prop root, or null for an unknown kind.
static func build(spec: Dictionary, parent: Node3D, base_y: float, lit: bool) -> Node3D:
	var kind := str(spec.get("kind", ""))
	var root := Node3D.new()
	root.name = "Prop_" + kind
	root.set_meta("dressing_kind", kind)
	# The spec it stands for: the dressing lint measures where it rests.
	root.set_meta("dressing_spec", spec)
	parent.add_child(root)
	var s := float(spec.get("size", 1.0))
	if spec.has("at"):
		var at := _point(spec.at)
		root.position = Vector3(at.x, base_y + float(spec.get("y", 0)) / 100.0, at.y)
		root.rotation.y = deg_to_rad(float(spec.get("rot", 0)))
	else:
		root.position = Vector3(0, base_y + float(spec.get("y", 0)) / 100.0, 0)
	match kind:
		"tree": _tree(root, s, int(spec.get("variant", 0)))
		"pine": _pine(root, s)
		"bush": _bush(root, s, spec.get("flowers", true))
		"flowers": _flowers(root, s, spec)
		"tuft": _tuft(root, s)
		"rock": _rock(root, s, bool(spec.get("moss", false)))
		"lantern": _lantern(root, s, lit)
		"lamp_post": _lamp_post(root, s, lit)
		"torch": _torch(root, s, lit)
		"standard_lamp": _standard_lamp(root, s, lit)
		"pile_lamp": _pile_lamp(root, s, lit)
		"signal_lamp": _signal_lamp(root, s, lit)
		"bench": _bench(root, s)
		"pot": _pot(root, s, spec)
		"fern": _fern(root, s, bool(spec.get("pot", true)), spec)
		"crate": _crate(root, s, bool(spec.get("stack", false)))
		"signpost": _signpost(root, s)
		"cottage": _cottage(root, s, float(spec.get("width", 160)) / 100.0, float(spec.get("depth", 110)) / 100.0, lit, bool(spec.get("opens", false)))
		"tower": _tower(root, s, lit)
		"lighthouse":
			if spec.get("far", false): _far_keep(root, s, float(spec.get("tall", 1.0)))
			else: _lighthouse(root, s, lit)
		"post": _post(root, float(spec.get("height", 100)) / 100.0, s)
		"rug": _rug(root, float(spec.get("width", 100)) / 100.0, float(spec.get("depth", 60)) / 100.0, spec.get("color", "c98f6a"))
		"path": _path(root, float(spec.get("width", 100)) / 100.0, float(spec.get("depth", 60)) / 100.0)
		"planter": _planter(root, float(spec.get("width", 120)) / 100.0, float(spec.get("depth", 40)) / 100.0, s)
		"basket": _basket(root, s)
		"ivy": _ivy(root, float(spec.get("length", 60)) / 100.0, int(spec.get("variant", int(_point(spec.get("at", [0, 0])).x))))
		"boat": _boat(root, s, bool(spec.get("bob", false)), spec.has("pushed"))
		"bollard": _bollard(root, s)
		"barrel": _barrel(root, s)
		"lobster_pot": _lobster_pot(root, s)
		"shelf": _shelf(root, s)
		"frame": _frame(root, s, spec.get("color", "9cbf7e"))
		"fence": _fence(root, _point(spec.from), _point(spec.to), s)
		"hedge": _hedge(root, _point(spec.from), _point(spec.to), s)
		"bank": _bank(root, spec)
		"stone_wall": _stone_wall(root, _point(spec.from), _point(spec.to))
		"shells": _shells(root, s, int(absf(float(spec.at[0]) * 7.0 + float(spec.at[1]) * 3.0)))
		"dock": _seaside(root, "dock", SEASIDE_COLORS, s)
		"buoy": _seaside(root, "buoy", SEASIDE_COLORS, s)
		"net_rack": _seaside(root, "net_rack", SEASIDE_COLORS, s)
		"driftwood": _seaside(root, "driftwood", SEASIDE_COLORS, s)
		"starfish": _seaside(root, "starfish", SEASIDE_COLORS, s)
		"gull": _gull(root, s, spec)
		"snail": _snail(root, s)
		"tide_pool": _seaside(root, "tide_pool", SEASIDE_COLORS, s)
		"beach_grass": _seaside(root, "beach_grass", SEASIDE_COLORS, s)
		"waterfall": _waterfall(root, s, spec)
		"mill_wheel": _mill_wheel(root, s)
		"hose_run": HoseRun.build(root, spec)
		"pipe_oddity": PipeOddity.build(root, spec)
		"ending_set": EndingSet.build(root, spec)
		"pier":
			_pier(root, spec)
			# "rail": a plain railing across its -x end, scenery like the pier.
			if bool(spec.get("rail", false)):
				var half := Vector2(float(spec.get("length", PIER.x)), float(spec.get("width", PIER.y))) / 200.0
				_fence(root, Vector2(0.05 - half.x, 0.04 - half.y), Vector2(0.05 - half.x, half.y - 0.04), 1.0)
		"windmill": _windmill(root, s)
		"stilt_hut": Models.still(LANDMARKS + "stilt_hut.glb", "stilt_hut", LANDMARK_COLORS, root).scale = Vector3.ONE * s
		"sunken_boat": Models.still(LANDMARKS + "sunken_boat.glb", "sunken_boat", LANDMARK_COLORS, root).scale = Vector3.ONE * s
		"dead_tree": Models.still(LANDMARKS + "dead_tree.glb", "dead_tree_b" if int(spec.get("variant", 0)) % 2 else "dead_tree_a", LANDMARK_COLORS, root).scale = Vector3.ONE * s
		"reed_bed": Models.still(LANDMARKS + "reed_bed.glb", "reed_bed", LANDMARK_COLORS, root).scale = Vector3.ONE * s
		"post_box": _post_box(root, s)
		"reeds": _reeds(root, s, int(absf(float(spec.at[0]) * 3.0 + float(spec.at[1]) * 7.0)))
		"stamp_desk": _stamp_desk(root, s, spec.has("clerk"))
		"ink_circle": InkCircle.build(root, spec)
		"ink_steps": InkCircle.build_steps(root, spec)
		"keeper_desk": LazyScripts.fetch("res://presentation/kit/keeper_desk.gd").build(root, spec)
		"story_bit": _story_bit(root, spec, s)
		"stream": LazyScripts.fetch("res://presentation/kit/story_stream.gd").build(root, spec)
		"raft": _raft(root, s, spec.get("tied", []))
		"sea": _sea(root, spec)
		"stamp_print": _stamp_print(root, str(spec.get("stamp", "")), float(spec.get("width", 20)) / 100.0)
		"washing_line": _washing_line(root, s)
		"fishing_rod": _fishing_rod(root, s)
		"bell_frame": LazyScripts.fetch("res://presentation/kit/pieces/goal.gd").bell_frame(root)
		"hung_bell": LazyScripts.fetch("res://presentation/kit/pieces/goal.gd").hang_bell(root, Vector3.ZERO)
		"rope_coil": _rope_coil(root, s, bool(spec.get("lean", false)))
		"light_pool": _light_pool(root, s, float(spec.get("radius", 80)) / 100.0, int(spec.get("glow_order", SoftMist.GLOW_ORDER)))
		"wall": _wall(root, _point(spec.from), _point(spec.to), float(spec.get("height", 120)) / 100.0, float(spec.get("thickness", 12)) / 100.0, spec.get("color", "efe2c4"))
		_ when SpaceSet.has(kind): SpaceSet.build(root, spec, s, lit)
		_:
			if not SchoolSet.has(kind):
				root.free()
				return null
			SchoolSet.build(root, spec, s)
	# Standing in water: its pole runs on down to the bed.
	var wade := float(spec.get("wade", 0)) / 100.0
	if wade > 0.0 and WADERS.has(kind):
		var width := float(WADERS[kind]) * s
		_box(Vector3(width, wade + 0.02, width), TIMBER_DARK, Vector3(0, -wade * 0.5 + 0.01, 0), root).name = "WadePole"
	ContactShadows.prop(root, spec)
	# A prop that waits for its line of a talk (presentation/level_talk.gd); hidden, it folds into no batch.
	if spec.has("until"): root.visible = false
	return root

## Open water under a level and past it (kit/open_water.gd), its surface at the prop's height.
static func _sea(root: Node3D, spec: Dictionary) -> void:
	var water: MeshInstance3D = LazyScripts.fetch("res://presentation/kit/open_water.gd").new()
	water.name = "OpenWater"
	water.build(Vector2(float(spec.get("width", 100)), float(spec.get("depth", 60))) / 100.0, _point(spec.at), spec.get("shores", []), spec.get("rings", []))
	root.add_child(water)

## The stamp book's picture stamp of `stamp` (presentation/letter/stamp_art.gd) lying face up, `side` metres square: the ink
## alone, for whatever paper is under it.
static func _stamp_print(root: Node3D, stamp: String, side: float) -> void:
	var art: GDScript = LazyScripts.fetch("res://presentation/letter/stamp_art.gd")
	var look := Primitives.fresh_material(Color.WHITE)
	look.albedo_texture = art.print_texture(stamp, true, 448.0)
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	InkCircle.picture(root, look, side)

## The model and part a row that names none stands as.
const BIT_MODEL := "keeper_desk"
const BIT_PART := "stool"
## The shared set of small props, which brings its own colours (kit/story_bits.gd).
const BIT_SET := "story_bits"
const RAFT := "falls_raft"
const RAFT_COLORS := {"log_wood": Color("9b7653"), "log_dark": Color("7e5f44"), "log_end": Color("d8bd8e"), "log_ring": Color("b08e63"), "plank": Color("b8925f"), "beam": Color("6f533c"),
	"rope": Color("d1b98c"), "moss": Color("6f8f5a"), "moss_dark": Color("56734a")}
const RAFT_ROPE := 0.014

## A small story prop with no kind of its own: "model" (assets/models/<model>.glb),
## "part" (the model's name when not given), "colors" {slot: hex} over the set's own or BIT_COLORS, "lively" for one that moves.
## The part stands on the prop's spot.
static func _bit_path(spec: Dictionary) -> String:
	return MODEL_DIR + str(spec.get("model", BIT_MODEL)) + ".glb"

static func _bit_part(spec: Dictionary) -> String:
	return str(spec.get("part", spec.get("model", BIT_PART)))

static func _story_bit(root: Node3D, spec: Dictionary, s: float) -> void:
	var colors: Dictionary = (LazyScripts.fetch("res://presentation/kit/story_bits.gd").COLORS if str(spec.get("model", BIT_MODEL)) == BIT_SET else BIT_COLORS).duplicate()
	for slot: String in spec.get("colors", {}): colors[slot] = Color(str(spec.colors[slot]))
	var path := _bit_path(spec)
	var part := _bit_part(spec)
	# With a "name" it is made to move (kit/models.gd moving()), for a film to take by that name.
	var node: Node3D = Models.moving(path, part, colors, root, false) if spec.has("name") else Models.still(path, part, colors, root, false)
	if spec.has("name"): node.name = str(spec.name)
	var made: Transform3D = Models.transform(path, part)
	var seats: Dictionary = LazyScripts.fetch("res://presentation/kit/story_bits.gd").SEATS if str(spec.get("model", BIT_MODEL)) == BIT_SET else {}
	if seats.has(part): node.set_meta(SpiritIdle.SEAT, seats[part])
	# Only the story set's parts keep their place beside each other; a part borrowed from another model stands on the spot.
	node.transform = Transform3D(made.basis.scaled(Vector3.ONE * s), made.origin * s if str(spec.get("model", BIT_MODEL)) == BIT_SET else Vector3.ZERO)
	# "lively" is kit/lively.gd's own row: how it moves and notices a pip.
	if spec.has("lively"): Lively.mark(node, spec.lively)

## A log raft on the water, "tied" by a rope from it: [[x, y, z], ...] in metres from its spot, turned with it. Its spot is where
## it floats, its logs half under.
static func _raft(root: Node3D, s: float, tied: Array) -> void:
	_model(root, RAFT, RAFT, RAFT_COLORS, Vector3.ONE * s)
	# Its own foam rather than the water's printed edge, so nothing stays on the water when a scene puts it away.
	var draft: float = LazyScripts.fetch("res://presentation/kit/floats.gd").kind("raft").draft * s
	var foam: RefCounted = LazyScripts.fetch("res://presentation/kit/waterline_foam.gd").afloat(root, Vector2(1.2, 0.8) * s, 0.2, Vector2.ZERO, draft)
	foam.lift_to(0, draft + foam.FOAM_LIFT)
	foam.set_clock(NAN)
	if tied.is_empty(): return
	var line := PackedVector3Array()
	for at: Array in tied: line.append(Vector3(at[0], at[1], at[2]))
	Primitives.mesh_node(LazyScripts.fetch("res://presentation/kit/control_links.gd").rope_mesh(line, RAFT_ROPE), _m(ROPE), Vector3.ZERO, root).set_meta("airy", true)

## A Blender model's still part (kit/models.gd), scaled from its foot.
static func _model(root: Node3D, model: String, part: String, colors: Dictionary, scale: Vector3) -> Node3D:
	var node := Models.still(MODEL_DIR + model + ".glb", part, colors, root)
	node.scale = scale
	return node

static func _rod(radius: float, height: float, color: Color, at: Vector3, parent: Node3D) -> MeshInstance3D:
	return Primitives.mesh_node(Primitives.shared_mesh("cylinder", radius, height, radius), _m(color), at, parent)

## Built-in standoff (metres) between parts of one prop that would otherwise
## share a face: never scaled with the prop, so no size or turn brings two
## faces within the lint's z-fight gap (test_dressing_lint COPLANAR).
const STANDOFF := 0.006

## A still part's one leaf straight under the prop as `name`, for a lamp or a
## pane its world finds by name and lights.
static func _model_leaf(root: Node3D, model: String, part: String, colors: Dictionary, scale: Vector3, name: String) -> MeshInstance3D:
	var holder := _model(root, model, part, colors, scale)
	var leaf := holder.get_child(0) as MeshInstance3D
	holder.remove_child(leaf)
	leaf.transform = holder.transform * leaf.transform
	root.add_child(leaf)
	holder.free()
	leaf.name = name
	return leaf

static func _m(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	return Primitives.shared_material(color, 0.9, LAMP_GLOW if glow > 0.0 else Color(0, 0, 0, 0), glow)

static func _box(size: Vector3, color: Color, at: Vector3, parent: Node3D, glow: float = 0.0) -> MeshInstance3D:
	return Primitives.mesh_node(Primitives.shared_mesh("box", size.x, size.y, size.z), _m(color, glow), at, parent)

static func _ball(radius: float, color: Color, at: Vector3, parent: Node3D, squash: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var node := Primitives.mesh_node(Primitives.shared_mesh("sphere", radius), _m(color), at, parent)
	node.scale = squash
	return node
static func _tree(root: Node3D, s: float, variant: int) -> void:
	var tints := [CROWN, CROWN_LIGHT, LEAF] if variant % 2 == 0 else [LEAF_DARK, CROWN, LEAF_LIGHT]
	_model(root, "orchard_tree", "orchard_tree", {"trunk": TRUNK, "crown_a": tints[0], "crown_b": tints[1], "crown_c": tints[2]}, Vector3.ONE * s)
	if variant % 3 != 2: _model(root, "orchard_tree", "orchard_tree_fruit", {"fruit": FRUIT if variant % 3 == 0 else BLOSSOMS[1]}, Vector3.ONE * s)

static func _pine(root: Node3D, s: float) -> void:
	_model(root, "wild_bits", "pine", {"trunk": TRUNK, "needle_a": LEAF_DARK, "needle_b": CROWN}, Vector3.ONE * s)

static func _bush(root: Node3D, s: float, flowered: Variant) -> void:
	_model(root, "bush", "bush", {"leaf_a": LEAF, "leaf_b": LEAF.darkened(0.06), "leaf_c": LEAF.darkened(0.12)}, Vector3.ONE * s)
	if flowered: _model(root, "bush", "bush_blooms", {"bloom_a": BLOSSOMS[0], "bloom_b": BLOSSOMS[1], "bloom_c": BLOSSOMS[2]}, Vector3.ONE * s)

## A flower patch, each one its own by its spot, the same every build: one
## of FLOWER_PARTS' clump shapes, a mix of two or three of the BLOSSOMS, a
## slight lean and stretch, and now and then a small second clump beside it, all inside the
## patch's footprint and under its height (extent()).
static func _flowers(root: Node3D, s: float, spec: Dictionary) -> void:
	var at: Array = spec.get("at", [0, 0])
	var seed := absi(hash("%d,%d" % [roundi(float(at[0])), roundi(float(at[1]))]))
	_flower_clump(root, seed, BLOSSOMS, s, Vector3.ZERO)
	if _seeded(seed, 7) < 0.35:
		var angle := TAU * _seeded(seed, 8)
		_flower_clump(root, seed + 1, BLOSSOMS, s * 0.45, Vector3(cos(angle), 0, sin(angle)) * 0.13 * s)

## The clump shapes of a flower patch (assets/models/flower_patch.glb).
const FLOWER_PARTS := ["flower_patch", "flower_patch_tall", "flower_patch_spray"]

static func _flower_clump(root: Node3D, seed: int, palette: Array, s: float, at: Vector3) -> void:
	var count := palette.size()
	var main: Color = palette[seed % count]
	var second: Color = palette[(seed / count + 1 + seed % count) % count]
	var third: Color = palette[(seed / (count * count) + 2) % count]
	var mix := [main, second, main, third] if _seeded(seed, 2) < 0.5 else [main, second, second, main]
	var colors := {"leaf": LEAF.darkened(0.05 * _seeded(seed, 3)), "stem": LEAF_DARK, "bloom_a": mix[0], "bloom_b": mix[1], "bloom_c": mix[2], "bloom_d": mix[3]}
	var stretch := 0.9 + 0.2 * _seeded(seed, 4)
	var clump := _model(root, "flower_patch", FLOWER_PARTS[(seed / 7) % FLOWER_PARTS.size()], colors, Vector3(stretch, 0.85 + 0.15 * _seeded(seed, 5), 2.0 - stretch) * s * 0.92)
	clump.position = at
	clump.rotation = Vector3((_seeded(seed, 6) - 0.5) * 0.16, TAU * _seeded(seed, 9), (_seeded(seed, 10) - 0.5) * 0.16)

static func _tuft(root: Node3D, s: float) -> void:
	_model(root, "wild_bits", "tuft", {"grass": Color("6f9a64")}, Vector3.ONE * s)

## A rock and a pebble; a mossy one (moss) wears a green cushion on top
## (assets/models/wild_bits.glb).
static func _rock(root: Node3D, s: float, moss: bool = false) -> void:
	_model(root, "wild_bits", "rock", {"stone": STONE_DARK, "stone_light": STONE}, Vector3.ONE * s)
	if moss: _model(root, "wild_bits", "rock_moss", {"moss": MOSS, "moss_light": MOSS.lightened(0.12)}, Vector3.ONE * s)

static func _lantern(root: Node3D, s: float, lit: bool) -> void:
	_model(root, "post_lantern", "post_lantern", {"post": TIMBER_DARK, "cap": TIMBER_DARK}, Vector3.ONE * s)
	var glass := _model(root, "post_lantern", "post_lantern_glass", {"glass": {"color": LAMP, "glow": LAMP_GLOW, "energy": 0.8} if lit else LAMP}, Vector3.ONE * s)
	glass.name = "LanternGlass"

static func _lamp_post(root: Node3D, s: float, lit: bool) -> void:
	_model(root, "lamp_post", "lamp_post", {"base": TIMBER_DARK, "iron": Color("4f4a44")}, Vector3.ONE * s)
	# Tide finds and lights the glass by name.
	_model_leaf(root, "lamp_post", "lamp_post_glass", {"glass": {"color": LAMP, "glow": LAMP_GLOW, "energy": 1.1} if lit else LAMP}, Vector3.ONE * s, "LampGlass")

## The garden's lamp: a hand torch stood in a plant pot (assets/models/theme_lamps.glb).
const TORCH_COLORS := {"pot": POT, "soil": TIMBER_DARK, "body": Color("3f8f86"), "grip": Color("2f5f5a"), "rim": Color("c9cfd0"), "button": Color("e9b44c")}
## The pot is this much smaller than modelled, so it stands where a lantern stood.
const TORCH_SCALE := 0.82
static func _torch(root: Node3D, s: float, lit: bool) -> void:
	var size := Vector3.ONE * s * TORCH_SCALE
	_model(root, "theme_lamps", "torch_pot", TORCH_COLORS, size)
	var body := _model(root, "theme_lamps", "torch", TORCH_COLORS, size)
	body.position = Vector3(0.06, 0.2, 0.0) * s * TORCH_SCALE
	body.rotation.z = 0.24
	var face := _model(root, "theme_lamps", "torch_lens", {"lens": {"color": LAMP, "glow": LAMP_GLOW, "energy": 0.5} if lit else LAMP}, size)
	face.transform = body.transform

## The house's lamp: a standard lamp with a plain shade.
static func _standard_lamp(root: Node3D, s: float, lit: bool) -> void:
	_model(root, "theme_lamps", "standard_lamp", {"base": TIMBER_DARK, "pole": TIMBER_LIGHT}, Vector3.ONE * s)
	_model(root, "theme_lamps", "standard_lamp_shade", {"shade": {"color": SHADE, "glow": LAMP_GLOW, "energy": 0.35} if lit else SHADE}, Vector3.ONE * s)

## The harbour's lamp: a mechanic's inspection lamp hung on a mooring post.
static func _pile_lamp(root: Node3D, s: float, lit: bool) -> void:
	var colors := {"timber": TIMBER, "timber_end": TIMBER_LIGHT, "handle": Color("eda93a"), "wire": Color("8d99a0"), "cable": Color("e0702a")}
	# The post and the lamp are apart, so only the post's small box stands on the floor.
	for part: String in ["pile_lamp", "pile_lamp_hung"]: _model(root, "theme_lamps", part, colors, Vector3.ONE * s)
	# Tide finds and lights the glass by name.
	_model_leaf(root, "theme_lamps", "pile_lamp_glass", {"glass": {"color": LAMP, "glow": LAMP_GLOW, "energy": 1.1} if lit else LAMP}, Vector3.ONE * s, "LampGlass")

## Tide's puzzle signal (tide_world.gd), not dressing: one big bare bulb on a
## thin post, so lit and unlit read from the game camera.
static func _signal_lamp(root: Node3D, s: float, lit: bool) -> void:
	_model(root, "theme_lamps", "signal_lamp", {"timber": TIMBER_DARK, "wire": Color("3a4246")}, Vector3.ONE * s)
	_model_leaf(root, "theme_lamps", "signal_lamp_glass", {"glass": {"color": LAMP, "glow": LAMP_GLOW, "energy": 1.1} if lit else LAMP}, Vector3.ONE * s, "LampGlass")

static func _bench(root: Node3D, s: float) -> void:
	_model(root, "bench", "bench", {"seat": TIMBER_LIGHT, "frame": TIMBER}, Vector3.ONE * s)

## Pot tints a pot may take: the same clay, a little warmer, paler or cooler.
const POT_TINTS := [Color("b97b5a"), Color("c78b64"), Color("a96f52"), Color("c99a78"), Color("9d7a62")]

## One pot's seed from where it stands, the same every build.
static func _pot_seed(spec: Dictionary) -> int:
	var at: Array = spec.get("at", [0, 0])
	return absi(hash("pot%d,%d" % [roundi(float(at[0])), roundi(float(at[1]))]))

## The clay of the pot at `spec`: its own pick from POT_TINTS.
static func _pot_tint(spec: Dictionary) -> Color:
	return POT_TINTS[_pot_seed(spec) % POT_TINTS.size()]

## Potted plants (assets/models/garden_pots.glb). Each pot picks its own
## clay and bloom colour by its spot, and about one in eight has no bloom
## showing. (A fern would reach past a pot's footprint, so none stands in one.)
static func _pot(root: Node3D, s: float, spec: Dictionary = {}) -> void:
	var seed := _pot_seed(spec)
	var bloom: Color = BLOSSOMS[(seed / 5) % BLOSSOMS.size()] if _seeded(seed, 12) >= 0.125 else LEAF
	_model(root, "garden_pots", "potted_plant", {"pot": _pot_tint(spec), "soil": SOIL, "leaf": LEAF, "leaf_dark": LEAF_DARK, "bloom": bloom}, Vector3.ONE * s)

## A fern, in a pot or (pot false) growing straight out of the ground, its fronds that
## much lower.
static func _fern(root: Node3D, s: float, pot: bool = true, spec: Dictionary = {}) -> void:
	if pot: _model(root, "garden_pots", "fern", {"pot": _pot_tint(spec), "soil": SOIL}, Vector3.ONE * s)
	var fronds := _model(root, "garden_pots", "fern_fronds", {"leaf": LEAF, "leaf_dark": LEAF_DARK}, Vector3.ONE * s)
	if not pot: fronds.position.y -= 0.17 * s

## The crate and its stacked twin (assets/models/harbour_bits.glb).
static func _crate(root: Node3D, s: float, stack: bool) -> void:
	_model(root, "harbour_bits", "crate", {"board": TIMBER_LIGHT, "frame": TIMBER}, Vector3.ONE * s)
	if stack:
		var top := _model(root, "harbour_bits", "crate", {"board": TIMBER_LIGHT.lightened(0.08), "frame": TIMBER.lightened(0.08)}, Vector3.ONE * 0.75 * s)
		top.position = Vector3(0.02, 0.335, 0.01) * s
		top.rotation.y = 0.3

## A post with two arms (assets/models/signpost.glb, shared with the Crossroads
## keepsake): one on the front pointing right, one on the back pointing left.
static func _signpost(root: Node3D, s: float) -> void:
	_model(root, "signpost", "signpost_post", {"post": TIMBER, "cap": TIMBER_DARK}, Vector3.ONE * s)
	var one := _model(root, "signpost", "signpost_arm", {"board": TIMBER_LIGHT, "nail": TIMBER_DARK}, Vector3(0.46, 0.12 / 0.22, 0.7) * s)
	one.position = Vector3(-0.05, 0.86, 0.035) * s
	one.rotation.y = 0.15
	var two := _model(root, "signpost", "signpost_arm", {"board": TIMBER_LIGHT.lightened(0.06), "nail": TIMBER_DARK}, Vector3(0.4, 0.11 / 0.22, 0.7) * s)
	two.position = Vector3(0.05, 0.66, -0.035) * s
	two.rotation.y = PI - 0.2

static func _cottage(root: Node3D, s: float, width: float, depth: float, lit: bool, opens: bool) -> void:
	var scale := Vector3(width / 1.6, 1.0, depth / 1.1) * s
	var model := "cottage_open" if opens else "cottage"
	_model(root, model, "cottage", {"wall": PLASTER, "plinth": STONE_DARK, "roof": ROOF, "trim": ROOF_DARK, "door": TIMBER, "knob": Color("e3c27a"), "frame": TIMBER_DARK, "leaf": LEAF}, scale)
	if opens:
		# Hung at its hinge and made to move: a film may swing it open ("placed" node "CottageDoor").
		var hung := Node3D.new()
		hung.transform = Transform3D(Basis.from_scale(scale), Models.transform(MODEL_DIR + model + ".glb", "cottage_door").origin * scale)
		root.add_child(hung)
		Models.moving(MODEL_DIR + model + ".glb", "cottage_door", {"door": TIMBER, "knob": Color("e3c27a")}, hung, false).name = "CottageDoor"
	var pane := _model(root, model, "cottage_window", {"window": {"color": WINDOW_WARM, "glow": LAMP_GLOW, "energy": 0.9} if lit else Color("8fb3ad")}, scale)
	pane.name = "CottageWindow"

static func _tower(root: Node3D, s: float, lit: bool) -> void:
	# A small striped lighthouse: stone foot, banded body, gallery, lamp room and cap
	# (assets/models/harbour_more.glb). The Lighthouse finds and lights the lamp by name.
	_model(root, "harbour_more", "tower", {"stone": STONE_DARK, "plaster": PLASTER, "stripe": STRIPE, "rail": TIMBER_DARK, "roof": STRIPE, "door": TIMBER}, Vector3.ONE * s)
	_model_leaf(root, "harbour_more", "tower_lamp", {"glass": {"color": LAMP, "glow": LAMP_GLOW, "energy": 1.6} if lit else LAMP}, Vector3.ONE * s, "TowerLamp")

## The keep seen from far off, over its water: no rail, no lens, its glass dark, drawn "tall" times higher.
const FAR_WATER := Color("2c4f6e")
const FAR_GLINT := Color("6c97b4")
static func _far_keep(root: Node3D, s: float, tall: float) -> void:
	var colors := {"stone": STONE_DARK, "plaster": PLASTER, "stripe": STRIPE, "rail": TIMBER_DARK, "roof": STRIPE, "door": TIMBER, "brass": BRASS_KEEP, "glass": Color("2a3b4c")}
	var scale := Vector3(s, s * tall, s)
	var parts := ["keep", "lantern_glass"]
	# With the story it is the stripy one up close (_lighthouse), so from far off too.
	if ChapterIndex.story_on(): parts.append("story_bands")
	for part: String in parts: _model(root, "lighthouse_keep", part, colors, scale)
	# Uneven strips, so it reads as water and not as a slab.
	for strip: Array in [[0.0, 0.0, 12.0, 3.0], [-2.6, 2.0, 9.0, 1.4], [2.8, -1.9, 8.0, 1.2], [4.6, 1.3, 9.4, 0.8], [-5.0, -0.9, 7.0, 0.8], [1.0, 3.0, 5.0, 0.8]]:
		_box(Vector3(strip[2] * s, 0.04, strip[3] * s), FAR_WATER, Vector3(strip[0] * s, -0.02 - 0.001 * strip[1], strip[1] * s), root)
	for glint: Array in [[-4.6, 2.0, 2.2], [3.4, 2.3, 3.0], [5.6, 0.4, 1.6], [-5.8, -0.6, 1.4], [0.6, 2.5, 1.2]]:
		_box(Vector3(glint[2] * s, 0.012, 0.12 * s), FAR_GLINT, Vector3(glint[0] * s, 0.006, glint[1] * s), root)

## The Sleeping Lighthouse's keep (assets/models/lighthouse_keep.glb), centred on its foot: a striped
## round tower with a porch and door, a lantern room with its big lens and (gallery_rail) a rail for the gallery
## deck the journey draws on its east flank (island "gallery"). Its glass is named "TowerLamp" and
## its lens "KeepLens" for the world to light and turn; the inlet and bearing collars are where the
## bellows nozzle and the lens crank's rod plug in.
const KEEP_MODEL := "res://assets/models/lighthouse_keep.glb"
const BRASS_KEEP := Color("b8914f")
static func _lighthouse(root: Node3D, s: float, lit: bool) -> void:
	var colors := {"stone": STONE_DARK, "plaster": PLASTER, "stripe": STRIPE, "rail": TIMBER_DARK, "roof": STRIPE, "door": TIMBER, "brass": BRASS_KEEP, "glass": Color("c9dfe0")}
	var scale := Vector3.ONE * s
	var parts := ["keep", "gallery_rail", "door", "inlet_mark", "bearing_mark"]
	# With the story on, bands round the porch too, so two show from every side.
	if ChapterIndex.story_on(): parts.append("story_bands")
	for part: String in parts: _model(root, "lighthouse_keep", part, colors, scale)
	_model_leaf(root, "lighthouse_keep", "lantern_glass", {"glass": {"color": LAMP, "glow": LAMP_GLOW, "energy": 1.6} if lit else LAMP}, scale, "TowerLamp")
	var lens := Models.moving(KEEP_MODEL, "lens", {"brass": BRASS_KEEP, "glass": LAMP}, root)
	lens.name = "KeepLens"
	lens.scale = scale

static func _post(root: Node3D, height: float, s: float) -> void:
	# A support post standing from its base up to the floor it holds.
	_box(Vector3(0.11 * s, height, 0.11 * s), TIMBER, Vector3(0, height * 0.5, 0), root)
	_box(Vector3(0.18 * s, 0.05, 0.18 * s), STONE_DARK, Vector3(0, 0.025, 0), root)

## Two layers clear of floor seams (up to 1 cm) and of each other, so no
## face of the rug shares a depth with the floor's.
static func _rug(root: Node3D, width: float, depth: float, color: Variant) -> void:
	_box(Vector3(width, 0.010, depth), Color(str(color)), Vector3(0, 0.009, 0), root)
	_box(Vector3(width - 0.1, 0.010, depth - 0.1), Color(str(color)).lightened(0.22), Vector3(0, 0.0125, 0), root)

static func _path(root: Node3D, width: float, depth: float) -> void:
	var count := maxi(1, int(maxf(width, depth) / 0.36))
	var along_x := width >= depth
	for index in range(count):
		var t := (float(index) + 0.5) / float(count) - 0.5
		var at := Vector3(t * width, 0.005, 0.04 * sin(index * 2.0)) if along_x else Vector3(0.04 * sin(index * 2.0), 0.005, t * depth)
		var stone := _ball(0.13, STONE, at, root, Vector3(1.2, 0.05, 0.95))
		stone.rotation.y = index * 0.7

static func _planter(root: Node3D, width: float, depth: float, s: float) -> void:
	planter_box(root, Vector3.ZERO, width, depth, 0.22 * s)
	plant_bed(root, Vector3(0, 0.22 * s, 0), width - 0.12, depth - 0.12, s)

## The one raised bed every level uses (assets/models/planter_box.glb): plank
## sides on corner posts under a lip, soil just below the lip. It fills exactly
## `width` by `depth` from `foot`, the middle of its base, and its lip's top is
## `height` up. A narrow trough gets slimmer timber.
static func planter_box(root: Node3D, foot: Vector3, width: float, depth: float, height: float) -> void:
	var k := clampf(minf(width, depth) / 0.34, 0.45, 1.0)
	var colors := {"board": TIMBER, "lip": TIMBER_LIGHT, "post": TIMBER_DARK}
	var post := 0.09 * k
	var side := height - 0.045
	var courses := 2 if side >= 0.18 else 1
	var board := (side - 0.018 * float(courses - 1)) / float(courses)
	# Dark backing shows in the joint between two planks.
	_box(Vector3(width - post, height - 0.03, depth - post), TIMBER_DARK.darkened(0.25), foot + Vector3(0, (height - 0.03) * 0.5, 0), root)
	_box(Vector3(width - post - 0.01, 0.03, depth - post - 0.01), SOIL, foot + Vector3(0, height - 0.025, 0), root)
	for turn in range(4):
		var long := turn % 2 == 0
		var along := width if long else depth
		var out := (depth if long else width) * 0.5
		var facing := Basis(Vector3.UP, turn * PI * 0.5)
		for course in range(courses):
			var plank := _model(root, "planter_box", "board", colors, Vector3(along - post * 1.6, board, k))
			plank.position = foot + facing * Vector3(0, board * 0.5 + float(course) * (board + 0.018), out - 0.032 * k)
			plank.rotation.y = turn * PI * 0.5
		var rail := _model(root, "planter_box", "rail", colors, Vector3(along - post, 1.0, k))
		rail.position = foot + facing * Vector3(0, height, out - 0.0425 * k)
		rail.rotation.y = turn * PI * 0.5
		var corner := foot + facing * Vector3(along * 0.5 - post * 0.5, 0, out - post * 0.5)
		_model(root, "planter_box", "post", colors, Vector3(k, height + 0.012, k)).position = corner
		# The cap overhangs its post a little, so it sits in by that much.
		_model(root, "planter_box", "cap", colors, Vector3.ONE * k).position = corner + Vector3(0, height + 0.012, 0) - facing * Vector3(0.01 * k, 0, 0.01 * k)

## Leafy clumps with a few small flowers (assets/models/flower_bed.glb) filling
## a bed `width` by `depth` whose soil's top is at `centre`. The clumps stay
## inside it and stand at most 0.19 `s` over it.
static func plant_bed(root: Node3D, centre: Vector3, width: float, depth: float, s: float = 1.0) -> void:
	var columns := maxi(1, roundi(width / 0.27))
	var rows := maxi(1, roundi(depth / 0.27))
	var cell := Vector2(width / float(columns), depth / float(rows))
	var spread := minf(minf(cell.x, cell.y) / 0.22, 1.25)
	for column in range(columns):
		for row in range(rows):
			var index := column * rows + row
			var seed := int(roundf(width * 100.0)) * 4099 + index
			var key := "abc"[(column + 2 * row + int(_seeded(seed, 1) * 2.0)) % 3]
			var size := Vector3(spread, minf(spread, 0.95) * s, spread)
			var reach := Vector2(maxf(width * 0.5 - 0.16 * spread, 0.0), maxf(depth * 0.5 - 0.16 * spread, 0.0))
			var at := Vector2((float(column) + 0.3 + 0.4 * float(row % 2)) * cell.x - width * 0.5, (float(row) + 0.5) * cell.y - depth * 0.5)
			at += Vector2(_seeded(seed, 2) - 0.5, _seeded(seed, 3) - 0.5) * 0.06
			var turn := _seeded(seed, 4) * TAU
			var clump := _model(root, "flower_bed", "clump_" + key, {"leaf": [LEAF, LEAF_LIGHT, LEAF.darkened(0.08)][index % 3]}, size)
			clump.position = centre + Vector3(clampf(at.x, -reach.x, reach.x), 0, clampf(at.y, -reach.y, reach.y))
			clump.rotation.y = turn
			if _seeded(seed, 5) > 0.55: continue
			var blooms := _model(root, "flower_bed", "blooms_" + key, {"petal": BLOSSOMS[index % BLOSSOMS.size()], "heart": BLOSSOMS[(index + 2) % BLOSSOMS.size()]}, size)
			blooms.position = clump.position
			blooms.rotation.y = turn

static func _basket(root: Node3D, s: float) -> void:
	_model(root, "garden_pots", "hanging_basket", {"rope": ROPE, "basket": TIMBER_LIGHT, "leaf": LEAF, "leaf_dark": LEAF_DARK}, Vector3.ONE * s)

## Wall ivy (assets/models/wall_ivy.glb): stems hugging the wall, chunky leaves, hung from the
## origin down -y with its back on the wall. The spec's length picks among the shapes (its
## "variant", else where it stands, picks which) and scales the one it picks to that length.
const IVY_MODEL := "wall_ivy"
const IVY_SHAPES := [["ivy_short", 0.5], ["ivy_fork", 0.7], ["ivy_mid", 0.8], ["ivy_long", 1.05]]
static func _ivy(root: Node3D, length: float, variant: int) -> void:
	var pool: Array = [0, 1] if length < 0.65 else [1, 2] if length < 0.9 else [3, 2]
	var shape: Array = IVY_SHAPES[pool[absi(variant) % 2]]
	_model(root, IVY_MODEL, shape[0], {"stem": LEAF_DARK.darkened(0.25), "leaf": LEAF, "leaf_dark": LEAF_DARK, "leaf_light": LEAF_LIGHT}, Vector3.ONE * clampf(length / float(shape[1]), 0.8, 1.3))

## The rowboat (assets/models/rowboat.glb), in today's timber tones.
const ROWBOAT := "res://assets/models/rowboat.glb"
static func rowboat_colors() -> Dictionary:
	return {"hull": TIMBER, "strake": TIMBER.lightened(0.08), "inside": TIMBER_DARK, "rim": TIMBER_LIGHT, "seat": TIMBER_LIGHT, "oar": ROPE.lightened(0.1)}

## A boat given "bob" rides the water's swell (island_world heaves it by
## kit/floats.gd's rowboat), so it is one moving mesh, not folded scenery. So is one "pushed" in a talk (level_talk.gd _rock).
static func _boat(root: Node3D, s: float, bob: bool, pushed := false) -> void:
	if bob or pushed:
		if bob: root.set_meta("bob", true)
		Models.moving(ROWBOAT, "rowboat", rowboat_colors(), root).scale = Vector3.ONE * s
		return
	Models.still(ROWBOAT, "rowboat", rowboat_colors(), root).scale = Vector3.ONE * s

## The seaside bits every shore level shares (tools/blender/models/seaside_bits.py).
const SEASIDE := "seaside_bits"
const SEASIDE_COLORS := {
	"plank": TIMBER_LIGHT, "beam": TIMBER, "post": TIMBER_DARK, "rope": ROPE,
	"shell": Color("f1ebdc"), "band": STRIPE, "ring": Color("3f4448"),
	"pole": TIMBER, "net": Color("c9c1ad"), "cork": Color("d9a45b"),
	"wood_pale": Color("d6c8a8"), "starfish": Color("e58a6d"),
	"eye": Color("2a2a2a"),
	"feather": Color("f4f1e8"), "wing": Color("a9b2b6"), "beak": Color("e8b03c"), "leg": Color("d98a3a"),
	"stone": STONE_DARK, "stone_light": STONE, "water": Color("8ccdcb"),
	"grass": Color("8fae5f"), "grass_dry": Color("cdbd7c"),
}
static func _seaside(root: Node3D, part: String, colors: Dictionary, s: float) -> void:
	_model(root, SEASIDE, part, colors, Vector3.ONE * s)

## The gull: its feet fold with the scenery, the rest of it lives (kit/gull.gd).
## "alive" names the node the world poses each frame.
static func _gull(root: Node3D, s: float, spec: Dictionary) -> void:
	_seaside(root, "gull_feet", SEASIDE_COLORS, s)
	var bird := Gull.new()
	root.add_child(bird)
	bird.build(SEASIDE_COLORS, absi(hash(str(spec.get("at", [0, 0])))))
	bird.scale = Vector3.ONE * s
	bird.doing = str(spec.get("does", ""))
	root.set_meta("alive", bird)

static func _snail(root: Node3D, s: float) -> void:
	var snail: Node3D = LazyScripts.fetch("res://presentation/kit/snail.gd").new()
	root.add_child(snail)
	snail.build(LazyScripts.fetch("res://presentation/kit/story_bits.gd").COLORS)
	snail.scale = Vector3.ONE * s
	root.set_meta("alive", snail)

## A squat harbour bollard with a coil of rope at its foot (assets/models/harbour_bits.glb).
static func _bollard(root: Node3D, s: float) -> void:
	_model(root, "harbour_bits", "bollard", {"iron": Color("3f4448"), "rope": ROPE}, Vector3.ONE * s)
## Bulging staves, a sunk lid and two hoops (assets/models/harbour_bits.glb).
static func _barrel(root: Node3D, s: float) -> void:
	_model(root, "harbour_bits", "barrel", {"stave": TIMBER_LIGHT, "hoop": TIMBER_DARK, "lid": TIMBER}, Vector3.ONE * s)

## A creel: a base board under hoops and slats, a rope loop on top
## (assets/models/harbour_more.glb).
static func _lobster_pot(root: Node3D, s: float) -> void:
	_model(root, "harbour_more", "lobster_pot", {"base": TIMBER_DARK, "hoop": TIMBER, "slat": TIMBER_LIGHT, "rope": ROPE}, Vector3.ONE * s)

## A shelf on brackets with books and a potted plant (assets/models/wall_bits.glb).
static func _shelf(root: Node3D, s: float) -> void:
	_model(root, "wall_bits", "wall_shelf", {"board": TIMBER_LIGHT, "bracket": TIMBER, "book_a": BLOSSOMS[3].darkened(0.25), "book_b": BLOSSOMS[1].darkened(0.25), "book_c": BLOSSOMS[0].darkened(0.25), "pot": POT, "leaf": LEAF}, Vector3.ONE * s)

## A moulded frame round a picture of a hill in the spec's colour
## (assets/models/wall_bits.glb); its back is the only face against a wall.
static func _frame(root: Node3D, s: float, color: Variant) -> void:
	_model(root, "wall_bits", "wall_frame", {"frame": TIMBER_DARK, "picture": Color(str(color)), "hill": Color(str(color)).darkened(0.18)}, Vector3.ONE * s)

static func _fence(root: Node3D, from: Vector2, to: Vector2, s: float) -> void:
	var length := from.distance_to(to)
	var direction := (to - from).normalized()
	var start := Vector3(from.x, 0, from.y)
	var end := Vector3(to.x, 0, to.y)
	for y: float in [0.13, 0.27]:
		Primitives.bar_between(start + Vector3(0, y * s, 0), end + Vector3(0, y * s, 0), 0.035, _m(PICKET), root)
	var count := maxi(2, int(length / 0.42) + 1)
	for index in range(count):
		var at := from + direction * length * float(index) / float(count - 1)
		_box(Vector3(0.05, 0.36, 0.05) * Vector3(1, s, 1), PICKET, Vector3(at.x, 0.18 * s, at.y), root)

## The hedge's three leafy lengths (assets/models/hedge.glb), each longer than
## the step between them so a run of any length closes into one.
const HEDGE_PARTS := ["hedge_a", "hedge_b", "hedge_c"]
const HEDGE_COLORS := {"leaf_a": LEAF_DARK, "leaf_b": LEAF, "leaf_c": LEAF_LIGHT}

static func _hedge(root: Node3D, from: Vector2, to: Vector2, s: float) -> void:
	var length := from.distance_to(to)
	var direction := (to - from).normalized()
	var count := maxi(2, int(length / 0.3) + 1)
	var seed := int(absf(from.x * 310.0 + from.y * 170.0 + to.x * 70.0 + to.y * 30.0))
	var last := -1
	for index in range(count):
		var at := from + direction * length * float(index) / float(count - 1)
		var pick := int(_seeded(seed, index) * 3.0)
		if pick == last: pick = (pick + 1) % 3
		last = pick
		var turn := -direction.angle() + (PI if _seeded(seed, index + 101) < 0.5 else 0.0) + (_seeded(seed, index + 202) - 0.5) * 0.3
		var size := Vector3(1.0, 0.96 + 0.07 * _seeded(seed, index + 303), 1.0) * s
		var leaves := _model(root, "hedge", HEDGE_PARTS[pick], HEDGE_COLORS, size)
		leaves.position = Vector3(at.x, 0, at.y)
		leaves.rotation.y = turn
		if _seeded(seed, index + 404) > 0.24: continue
		var bloom := _model(root, "hedge", "hedge_bloom", {"bloom": BLOSSOMS[index % BLOSSOMS.size()]}, Vector3.ONE * s)
		bloom.position = Vector3(at.x, (size.y - s) * 0.5, at.y)
		bloom.rotation.y = turn

## A plank jetty on piles standing in water, its walking top at the prop's own height: "length" along its x, "width" and
## "deep", how far down its piles go (cm). The planks of the Falls ending's dock (kit/ending_set.gd).
const PIER := Vector2(200, 80)
const PIER_DEEP := 86.0
## How far its planks overhang its size, each side (metres).
const PIER_EDGE := 0.05
static func _pier(root: Node3D, spec: Dictionary) -> void:
	var size := Vector2(float(spec.get("length", PIER.x)), float(spec.get("width", PIER.y))) / 100.0
	EndingSet.pier(root, "Pier", size, Vector3.ZERO, 0.0, float(spec.get("deep", PIER_DEEP)) / 100.0)

## A low planted bank or trough just outside a floor's edge: never walkable,
## it gives edge props real ground to stand on. It reaches down past the floor.
static func _bank(root: Node3D, spec: Dictionary) -> void:
	var r: Array = spec.rect
	var width := float(r[2] - r[0]) / 100.0
	var depth := float(r[3] - r[1]) / 100.0
	var height := float(spec.get("height", 12)) / 100.0
	var center := Vector3(float(r[0] + r[2]) / 200.0, 0, float(r[1] + r[3]) / 200.0)
	var side := Color(str(spec.get("side", "8a6b4e")))
	var top := Color(str(spec.get("top", "7fa36a")))
	# "deep" (cm): how far its side goes on under its base, for a bank standing in water.
	var deep := float(spec.get("deep", 30)) / 100.0
	_box(Vector3(width, height + deep, depth), side, center + Vector3(0, (height - deep) * 0.5, 0), root)
	_box(Vector3(width - 0.02, BANK_LAYER, depth - 0.02), top, center + Vector3(0, height, 0), root)
	# "earth": dug soil, with its furrows and clods.
	if bool(spec.get("earth", false)): LazyScripts.fetch("res://presentation/kit/soil.gd").lay(root, Vector2(width, depth), center + Vector3(0, height + BANK_LAYER * 0.5, 0), top)
	# A bank is ground: what stands on it is baked into it (kit/contact_shadows.gd).
	ContactShadows.ground(root, Rect2(center.x - width / 2.0, center.z - depth / 2.0, width, depth), height, true).set_meta(ContactShadows.GROUND_STEP_META, "grass")

static func _wall(root: Node3D, from: Vector2, to: Vector2, height: float, thickness: float, color: Variant) -> void:
	var middle := (from + to) * 0.5
	var bar := _box(Vector3(from.distance_to(to), height, thickness), Color(str(color)), Vector3(middle.x, height * 0.5, middle.y), root)
	bar.rotation.y = -atan2(to.y - from.y, to.x - from.x)

## 0..1 from an index and a salt, the same every build.
## A number in [0, 1) from a big `seed` (a hash) and a `salt`, the same on
## every platform: integers only, where _jitter()'s sin of a big seed differs
## in its last bits between phones and desktops.
static func _seeded(seed: int, salt: int) -> float:
	var h := (seed * 374761393 + salt * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 15)) * 2246822519) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 3266489917) & 0x7fffffff
	return float((h ^ (h >> 16)) & 0xffffff) / 16777216.0

static func _jitter(index: int, salt: float) -> float:
	var value := sin(float(index) * 12.9898 + salt * 78.233) * 43758.5453
	return value - floor(value)

## A low eight-sided pebble of this radius and height, about a fifth of a kit
## sphere's triangles. Its mesh is cached by those two sizes and the node
## keeps an even scale, so the static fold batches it.
static func _pebble(radius: float, height: float, color: Color, at: Vector3, parent: Node3D) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = height
	shape.radial_segments = 8
	shape.rings = 4
	return Primitives.mesh_node(Primitives.cached_shape(shape), _m(color), at, parent)

## A cone or drum of few sides and no rings: shells are tiny, so a sixth of
## a kit cone's triangles reads the same.
static func _low_drum(radius: float, height: float, top: float, color: Color, at: Vector3, parent: Node3D) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.bottom_radius = radius
	shape.top_radius = top
	shape.height = height
	shape.radial_segments = 8
	shape.rings = 0
	return Primitives.mesh_node(Primitives.cached_shape(shape), _m(color), at, parent)

## A low cobble wall along from..to: three rows of rounded stones in mixed
## warm tones over a dark core, so every gap between them reads as shadow.
## Each row is staggered against the one below, and every stone gets its own
## fixed nudge along and across the wall and its own size, from a hash of its
## place, so the wall reads hand laid and builds the same every time. The
## chapter cameras look down on it, so the wandering top row carries the look.
static func _stone_wall(root: Node3D, from: Vector2, to: Vector2) -> void:
	var length := from.distance_to(to)
	var pivot := Node3D.new()
	pivot.name = "StoneWall"
	root.add_child(pivot)
	pivot.position = Vector3(from.x, 0, from.y)
	pivot.rotation.y = -atan2(to.y - from.y, to.x - from.x)
	var salt := from.x * 3.1 + from.y * 1.7
	_box(Vector3(maxf(length - 0.04, 0.02), 0.2, STONE_WALL_DEPTH - 0.12), STONE_CORE, Vector3(length * 0.5, 0.1, 0), pivot)
	var count := maxi(2, int(length / 0.2))
	var step := length / float(count)
	for row in range(COBBLE_ROWS.size()):
		var spec: Array = COBBLE_ROWS[row]
		for index in range(count):
			var key := index * 7 + row * 131
			var r: float = spec[1] + spec[2] * _jitter(key, salt)
			# Up to a fifth of a stone along the wall and a quarter across it.
			var along := (float(index) + float(spec[3])) * step + 0.4 * r * (_jitter(key + 1, salt) - 0.5)
			var across := 0.5 * r * (_jitter(key + 2, salt) - 0.5) * 2.0 * float(spec[4])
			var lift := 0.016 * (_jitter(key + 3, salt) - 0.5) * float(spec[4])
			var color: Color = STONES[int(_jitter(key + 4, salt) * STONES.size())]
			# One cached unit pebble for every stone, scaled evenly: sizes vary
			# without a mesh per stone, and the fold still batches them.
			var stone := _pebble(1.0, 1.6, color, Vector3(clampf(along, 0.08, maxf(length - 0.08, 0.08)), float(spec[0]) + lift, across), pivot)
			stone.scale = Vector3.ONE * r
			stone.rotation.y = TAU * _jitter(key + 5, salt)

## A loose cluster of small shells lying on the sand, all about 2 cm high: a
## scallop, a spiral whelk and three little clams (one fan only, so two never
## lie over each other at the same depth).
const SHELL_KINDS := ["scallop", "whelk", "clam", "clam", "clam"]

static func _shells(root: Node3D, s: float, salt: int) -> void:
	for index in range(SHELL_KINDS.size()):
		var angle := float(index) * 2.39996 + float(salt % 7)
		var reach := (0.03 + 0.08 * _jitter(index, float(salt))) * s
		var holder := Node3D.new()
		root.add_child(holder)
		holder.position = Vector3(sin(angle) * reach, 0.0, cos(angle) * reach)
		holder.rotation.y = angle * 1.7
		var color: Color = SHELLS[(index + salt) % SHELLS.size()]
		match str(SHELL_KINDS[index]):
			"scallop": _scallop(holder, s, color)
			"whelk": _whelk(holder, s, color)
			_: _clam(holder, s, color)

## Shell pieces grow with the cluster's size across the sand but never in
## height: every one stays about 2 cm high, and every node keeps scale 1 so
## the static fold batches it.

## A fan of five ribs from the hinge, every other one a shade darker.
static func _scallop(holder: Node3D, s: float, color: Color) -> void:
	for rib in range(5):
		var a := (float(rib) - 2.0) * 0.36
		var shade := color if rib % 2 == 0 else color.darkened(0.14)
		var piece := _box(Vector3(0.016 * s, 0.01, 0.046 * s), shade, Vector3(sin(a) * 0.02 * s, 0.008 + 0.004 * float(rib % 2), cos(a) * 0.02 * s), holder)
		piece.rotation.y = a
	_box(Vector3(0.024 * s, 0.008, 0.01 * s), color.darkened(0.2), Vector3(0, 0.0045, -0.004 * s), holder)

static func _whelk(holder: Node3D, s: float, color: Color) -> void:
	var spire := _low_drum(0.015, 0.06 * s, 0.0, color, Vector3(0, 0.005, 0), holder)
	spire.rotation.z = PI * 0.5
	for band in range(3):
		var radius := 0.0145 - band * 0.0035
		var ring := _low_drum(radius, 0.005 * s, radius, color.darkened(0.22), Vector3((0.01 - band * 0.012) * s, 0.005, 0), holder)
		ring.rotation.z = PI * 0.5
	_pebble(0.009 * s, 0.016, SHELLS[2].darkened(0.08), Vector3(0.03 * s, 0.005, 0), holder)

static func _clam(holder: Node3D, s: float, color: Color) -> void:
	_pebble(0.032 * s, 0.026, color, Vector3(0, 0.002, 0), holder)
	_box(Vector3(0.046 * s, 0.004, 0.006 * s), color.darkened(0.18), Vector3(0, 0.0135, 0.004 * s), holder)


# --- The Falls and Fog Marsh (rules 20's scenery) ---

const CLIFF := Color("7d8272")
const CLIFF_DARK := Color("666b5d")
const MOSS := Color("6f8f5a")
const SPRAY := Color(0.97, 0.99, 0.99, 0.9)

## A waterfall, its rock modelled in Blender (tools/blender/models/falls_cliff.py)
## a tier at a time: each tier a drop of FALLS_TIER m in the model, scaled to
## its share of the fall's height, standing a lip's depth behind the one below,
## so a tall fall steps back and up in tiers. The cliff parts are still and fold
## with the scenery; the water is one mesh in kit/falls_water.gdshader ("Flow",
## its clock moved by the world); the spray is one soft mist mesh.
const FALLS_MODEL := "res://assets/models/falls_cliff.glb"
const FALLS_COLORS := {"stone": CLIFF, "stone_light": Color("8d9180"), "stone_dark": CLIFF_DARK, "moss": MOSS, "moss_dark": Color("5d7a4c")}
const FALLS_WATER := preload("res://presentation/kit/falls_water.gdshader")
## The model's tier (m): a drop this tall, its lip this deep (the next tier's
## step back), its cheeks and banks reaching this far past the water's edges,
## the top's banks running this far back, the lip's top this high over the
## tier's foot, and the water's plane this far out in front of the lip.
const FALLS_TIER := 2.0
const FALLS_LIP := 0.9
const FALLS_CHEEK := 1.45
const FALLS_BANKS := 3.0
const FALLS_LIP_TOP := 2.03
const FALLS_SHEET := 0.14
## How far the foam, the pool's rocks and the spray reach out over the pool in
## front of the lowest lip (m at size 1); the cliff stands behind it.
const FALLS_FRONT := 1.0
## Each tier's share of the height, lowest first: the lowest is the tallest.
const FALLS_SHARES := [1.15, 1.0, 0.9, 0.85, 0.8]

static var _falls_look: ShaderMaterial
static var _stream_look: ShaderMaterial

## A waterfall's tiers at size 1, lowest first: {y, z (its lip's front), k
## (the model's scale), h (its drop)}. "height" (cm) is the whole drop and
## "tiers" how many steps it takes (default: one per 2.6 m).
static func falls_tiers(spec: Dictionary) -> Array:
	var height := float(spec.get("height", 260)) / 100.0
	var count := clampi(int(spec.get("tiers", ceili(height / 2.6))), 1, FALLS_SHARES.size())
	var total := 0.0
	for index in range(count): total += float(FALLS_SHARES[index])
	var tiers: Array = []
	var y := 0.0
	var z := 0.0
	for index in range(count):
		var h := height * float(FALLS_SHARES[index]) / total
		var k := h / FALLS_TIER
		tiers.append({"y": y, "z": z, "k": k, "h": h})
		y += h
		z -= FALLS_LIP * k
	return tiers

## The cliff's back part stretched `wide` times across while its height and depth
## scale by `k` (a shelf as long as a path: the model is 2 m across). Stretched
## whole, its moss drapes would turn into long flat blades, so the moss is left
## off the stretched rock and laid again at the model's own shape (scale k, never
## stretched), a drape about every MOSS_EVERY m along the lip, each hugging its
## edge and hanging a short way down. A part stretched less than STRETCH_MOST
## keeps its own moss. Returns the stretched rock.
const FALLS_LIP_WIDE := 2.32
const MOSS_EVERY := 3.2
const STRETCH_MOST := 1.5
static func falls_back_across(parent: Node3D, at: Vector3, wide: float, k: float) -> Node3D:
	var rock := Models.still(FALLS_MODEL, "falls_back", FALLS_COLORS, parent)
	rock.position = at
	rock.scale = Vector3(wide, k, k)
	var stretch := wide / k
	if stretch < 1.0 / STRETCH_MOST or stretch > STRETCH_MOST:
		_drop_slots(rock, true)
		var span := FALLS_LIP_WIDE * wide
		var count := maxi(1, roundi(span / MOSS_EVERY))
		for index in range(count):
			var moss := Models.still(FALLS_MODEL, "falls_back", FALLS_COLORS, parent)
			moss.name = "falls_back_moss"
			_drop_slots(moss, false)
			moss.position = at + Vector3(((float(index) + 0.5) / float(count) - 0.5) * span, 0, 0)
			moss.scale = Vector3.ONE * k
	return rock

## Frees a still part's moss leaves (`moss` true) or all its others.
static func _drop_slots(part: Node3D, moss: bool) -> void:
	for leaf: Node in part.get_children():
		if str(leaf.name).begins_with("moss") == moss: leaf.free()

## A waterfall's footprint before it turns (m at size 1, x across, y toward
## the camera, from its "at"), and its height.
static func _falls_box(spec: Dictionary) -> Array:
	var tiers := falls_tiers(spec)
	var water := float(spec.get("width", 120)) / 100.0
	var half := 0.0
	var back := 0.0
	var top: Dictionary = tiers.back()
	var cheek := float(spec.get("cheek", 1.0))
	for tier: Dictionary in tiers:
		half = maxf(half, water * 0.5 + FALLS_CHEEK * cheek * float(tier.k))
		back = maxf(back, -float(tier.z) + 1.6 * float(tier.k))
	back = maxf(back, -float(top.z) + (FALLS_LIP + FALLS_BANKS) * float(top.k))
	return [Rect2(-half, -back, half * 2.0, back + FALLS_FRONT), float(top.y) + (FALLS_LIP_TOP + 0.45) * float(top.k)]

## A waterfall's extent: its footprint turned by "rot" (quarter turns) round "at".
static func _falls_extent(spec: Dictionary, s: float) -> Dictionary:
	var box := _falls_box(spec)
	var rect: Rect2 = box[0]
	var turn := deg_to_rad(float(spec.get("rot", 0)))
	var turned := Rect2()
	for index in range(4):
		var corner := Vector2(rect.position.x if index % 2 == 0 else rect.end.x, rect.position.y if index < 2 else rect.end.y) * s
		var point := Vector2(corner.x * cos(turn) + corner.y * sin(turn), -corner.x * sin(turn) + corner.y * cos(turn))
		turned = Rect2(point, Vector2.ZERO) if index == 0 else turned.expand(point)
	var at := _point(spec.get("at", [0, 0]))
	return {"rect": Rect2(at + turned.position, turned.size), "height": float(box[1]) * s, "base": float(spec.get("y", 0)) / 100.0, "flat": false, "wall": false}

## A tall waterfall facing the camera (+z), its foot at the prop's place: the
## front of its lowest lip, middle, at the pool's low level. "width" (cm) is
## the water's; the cheeks reach out past it and the drop steps back in tiers.
## Where the water rises and falls, stand it at the low level and give "foot"
## (cm) up to the usual one: a second ring of foam lies there and the spray
## rises from it. "cheek" narrows the rock beside the water (1 is the model's).
static func _waterfall(root: Node3D, s: float, spec: Dictionary) -> void:
	var w := float(spec.get("width", 120)) / 100.0 * s
	var narrow := float(spec.get("cheek", 1.0))
	var foot := float(spec.get("foot", 0)) / 100.0
	var tiers := falls_tiers(spec)
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blots: Array = []
	for index in range(tiers.size()):
		var tier: Dictionary = tiers[index]
		var k := float(tier.k) * s
		var at := Vector3(0, float(tier.y) * s, float(tier.z) * s)
		var wall := Models.still(FALLS_MODEL, "falls_back", FALLS_COLORS, root)
		wall.position = at
		wall.scale = Vector3(w / FALLS_TIER, k, k)
		for side: String in ["left", "right"]:
			var cheek := Models.still(FALLS_MODEL, "falls_cheek_" + side, FALLS_COLORS, root)
			cheek.position = at + Vector3((-0.5 if side == "left" else 0.5) * w, 0, 0)
			cheek.scale = Vector3(k * narrow, k, k)
		# The water: flat over the lip from its back, then down to the foot.
		var lip := at.y + FALLS_LIP_TOP * k
		var flat_from := at.z - FALLS_LIP * k * 0.85
		if index == tiers.size() - 1: flat_from = at.z - (FALLS_LIP + FALLS_BANKS * 0.85) * k
		var plane := at.z + FALLS_SHEET * k
		var crest := _falls_crest(Vector3(0, lip + 0.02 * k, flat_from), lip + 0.025 * k, at.z + 0.02 * k, at.y, plane + 0.03 * k, 0.3 * k, 0.12 * k)
		_falls_strip(water, w + 0.12 * k, crest[0], crest[1])
		# Foam and a puff of spray where it lands on the lip below; the pool's
		# own foam and spray come after.
		if index > 0:
			_falls_foam(water, Vector3(0, at.y + 0.03 * k, plane + 0.12 * k), Vector2(w * 0.5 + 0.3 * k, 0.32 * k))
			_falls_spray(water, Vector3(0, at.y + 0.04 * k, plane + 0.12 * k), w, float(tier.h) * 0.5)
			for side: float in [-1.0, 1.0]:
				blots.append([Vector3(side * w * 0.22, at.y + 0.3 * k, plane + 0.25 * k), Vector2(w * 0.55 + 0.4 * k, 0.75 * k), "front"])
	# The stream's bed and banks above the top lip.
	var top: Dictionary = tiers.back()
	var kt := float(top.k) * s
	var crown := Vector3(0, float(top.y) * s + FALLS_LIP_TOP * kt, float(top.z) * s - FALLS_LIP * kt)
	var bed := Models.still(FALLS_MODEL, "falls_bed", FALLS_COLORS, root)
	bed.position = crown
	bed.scale = Vector3(w / FALLS_TIER, kt, kt)
	for side: String in ["left", "right"]:
		var bank := Models.still(FALLS_MODEL, "falls_bank_" + side, FALLS_COLORS, root)
		bank.position = crown + Vector3((-0.5 if side == "left" else 0.5) * w, 0, FALLS_LIP * kt)
		bank.scale = Vector3(kt * narrow, kt, kt)
	# Boulders in the pool at the foot, and the churning foam ring there (at
	# the low level and at the usual one).
	var k0 := float(tiers[0].k) * s
	for side: String in ["left", "right"]:
		var rocks := Models.still(FALLS_MODEL, "falls_rocks_" + side, FALLS_COLORS, root)
		rocks.position = Vector3((-0.5 if side == "left" else 0.5) * w, maxf(foot - 0.06, 0.0), 0)
		rocks.scale = Vector3(narrow, 1.0, 1.0) * minf(float(tiers[0].k), 1.0) * s
	var front := FALLS_FRONT * s
	var plane0 := FALLS_SHEET * k0
	for level: float in ([0.0, foot] if foot > 0.0 else [0.0]):
		_falls_foam(water, Vector3(0, level + 0.025 * s, plane0), Vector2(w * 0.5 + 0.55 * s, front - plane0 - 0.02 * s))
		_falls_spray(water, Vector3(0, level + 0.04 * s, plane0 + 0.1 * s), w, height_total(tiers))
	# Where the stream above the top lip begins: a spring bubbling up in the bed,
	# a ring of foam spreading from it and a few drops, so the water is seen to
	# start running rather than appear.
	var head := Vector3(0, crown.y + 0.05 * kt, crown.z - FALLS_BANKS * kt * 0.85 + 0.6 * kt)
	_falls_foam(water, head, Vector2(0.55, 0.55) * minf(kt, 1.0))
	_falls_spray(water, head + Vector3(0, 0.02, 0), 0.8 * minf(kt, 1.0), 0.0)
	var flow := MeshInstance3D.new()
	flow.name = "Flow"
	flow.mesh = water.commit()
	flow.material_override = _falls_material()
	flow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(flow)
	# Spray billowing up off the foot all along it, out over the cheeks too,
	# a few higher clouds over the middle, and mist lying out on the pool.
	var reach := w * 0.5 + maxf(FALLS_CHEEK * narrow * k0 - 0.56 * s, 0.0)
	var billows := maxi(4, roundi(reach * 2.0 / (0.5 * s)) + 1)
	for index in range(billows):
		var x := -reach + reach * 2.0 * float(index) / float(billows - 1)
		blots.append([Vector3(x, foot + (0.32 + 0.14 * float(index % 3)) * s, plane0 + (0.28 + 0.1 * float(index % 2)) * s), Vector2(1.1, 0.85 + 0.12 * float(index % 2)) * s, "front"])
	for index in range(3):
		var x := (float(index) - 1.0) * w * 0.3
		blots.append([Vector3(x, foot + (1.0 + 0.3 * float(index % 2)) * s, plane0 + 0.2 * s), Vector2(1.3, 1.05) * s, "front"])
		blots.append([Vector3(x, foot + 0.14 * s, plane0 + 0.42 * s), Vector2(w * 0.42 + 0.9 * s, 0.75 * s), "up"])
	SoftMist.build(blots, SPRAY, root)

## Running water down `points` (one row each, `w` across), `falling` (0 flat,
## 1 falling) per row: UV.x across, UV.y metres along, UV2 width and length.
## `across` turns each row (a unit vector per row; along x without it), so a
## tongue of water can twist as it falls. `sheet` 1 marks a sheet hanging free
## of rock: thicker water with soft ragged sides (falls_water.gdshader). `widths`
## gives each row's own width (a stream that fans out); `w` is every row's without.
## `fan` (the widest row, m) makes a widening stream's streaks radiate from its
## narrow end instead of running parallel: `fan` rides in the vertex colour's red
## (0.55 to 0.95 for 0.2 to 8 m, the same on every row so it never jitters; 1 is
## no fan), which the shader reads.
static func _falls_strip(surface: SurfaceTool, w: float, points: Array, falling: Array, across: Array = [], sheet: float = 0.0, widths: Array = [], fan: float = 0.0) -> void:
	var along: Array = [0.0]
	for index in range(1, points.size()): along.append(float(along.back()) + (points[index] as Vector3).distance_to(points[index - 1]))
	var length := float(along.back())
	for index in range(points.size() - 1):
		var corners := []
		for row: int in [index, index + 1]:
			var side: Vector3 = across[row] if row < across.size() else Vector3.RIGHT
			var row_w := float(widths[row]) if row < widths.size() else w
			for edge: float in [0.0, 1.0]:
				corners.append([(points[row] as Vector3) + side * ((edge - 0.5) * row_w), Vector2(edge, float(along[row])), float(falling[row]), row_w])
		for corner: int in [0, 1, 3, 0, 3, 2]:
			surface.set_color(Color(1.0 if fan <= 0.0 else 0.55 + 0.4 * clampf(fan / 8.0, 0.025, 1.0), corners[corner][2], sheet, 1))
			surface.set_uv(corners[corner][1])
			surface.set_uv2(Vector2(corners[corner][3], length))
			surface.set_normal(Vector3.BACK)
			surface.add_vertex(corners[corner][0])

## Foam lying flat round `centre`, `half` (m) across and out.
static func _falls_foam(surface: SurfaceTool, centre: Vector3, half: Vector2) -> void:
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for corner: int in [0, 1, 2, 0, 2, 3]:
		var spot: Vector2 = corners[corner]
		surface.set_color(Color(0, 0, 0, 1))
		surface.set_uv(spot)
		surface.set_uv2(half)
		surface.set_normal(Vector3.UP)
		surface.add_vertex(centre + Vector3(spot.x * half.x, 0, spot.y * half.y))

## The water's way over a lip: flat from `start`, rounding over the crest (its
## top at `top_y`, the lip's front at `lip_z`, `bulge` m out past it) and falling
## to the foot (`foot_y`, `foot_z`). Returns [points, falling]. The bend is a
## quarter round of `radius` m, not a corner, so the water is thick at the crest
## (falls_water.gdshader brightens it by `falling`) and then drops.
static func _falls_crest(start: Vector3, top_y: float, lip_z: float, foot_y: float, foot_z: float, bulge: float, radius: float) -> Array:
	var points: Array = [start, Vector3(0, top_y, lip_z - radius)]
	var falling: Array = [0.0, 0.0]
	for step in range(1, 5):
		var turn := float(step) / 4.0 * PI * 0.5
		points.append(Vector3(0, top_y - radius * (1.0 - cos(turn)), lip_z - radius + radius * sin(turn) + bulge * 0.4 * sin(turn)))
		falling.append(0.12 + 0.2 * float(step))
	# Then down, easing out to the foot: the sheet leans away from the rock as it
	# gathers speed.
	var drop := top_y - radius - foot_y
	for step in range(1, 4):
		var t := float(step) / 3.0
		points.append(Vector3(0, top_y - radius - drop * t * t * 0.6 - drop * t * 0.4, lerpf(lip_z + bulge * 0.4, foot_z, t)))
		falling.append(1.0)
	return [points, falling]

## The whole drop of a waterfall (m at size 1).
static func height_total(tiers: Array) -> float:
	var top: Dictionary = tiers.back()
	return float(top.y) + float(top.h)

## Splash and a little mist off a landing: droplets thrown up and falling back
## along `across` (m) at `centre`, and puffs of mist rising, all made in the
## shader's vertex stage from the world's clock (falls_water.gdshader). `power`
## is the drop (m) the water has fallen: a taller fall throws higher. A few
## quads per metre, in the fall's own mesh: no particle node and no extra draw.
static func _falls_spray(surface: SurfaceTool, centre: Vector3, across: float, power: float) -> void:
	var drops := clampi(roundi(across * 3.5), 5, 36)
	var puffs := clampi(roundi(across * 0.9), 2, 9)
	var strong := minf(power, 3.0)
	for index in range(drops):
		var phase := fposmod(float(index) * 0.618034 + centre.x * 0.37, 1.0)
		var x := (fposmod(float(index) * 0.754877 + 0.13, 1.0) - 0.5) * across
		_falls_quad(surface, centre + Vector3(x, 0, 0), phase, 0.6, 0.05 + 0.025 * fposmod(phase * 9.0, 1.0), Vector2(0.28 + 0.2 * strong, 0.25 + 0.2 * strong))
	for index in range(puffs):
		var phase := fposmod(float(index) * 0.381966 + 0.2 + centre.x * 0.21, 1.0)
		var x := ((float(index) + 0.5) / float(puffs) - 0.5) * across
		_falls_quad(surface, centre + Vector3(x, 0.05, 0), phase, 0.3, 0.4 + 0.1 * strong, Vector2(0.45 + 0.3 * strong, 0.3 + 0.2 * strong))

## One camera-facing quad of spray (a splash at kind alpha 0.6, mist at 0.3).
static func _falls_quad(surface: SurfaceTool, centre: Vector3, phase: float, kind: float, size: float, rise_reach: Vector2) -> void:
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for corner: int in [0, 1, 2, 0, 2, 3]:
		surface.set_color(Color(0, phase, size, kind))
		surface.set_uv(corners[corner])
		surface.set_uv2(rise_reach)
		surface.set_normal(Vector3.UP)
		surface.add_vertex(centre)

## Every waterfall's water shares one look; its clock is set by the world.
static func _falls_material() -> ShaderMaterial:
	if _falls_look != null: return _falls_look
	_falls_look = ShaderMaterial.new()
	_falls_look.shader = FALLS_WATER
	SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/kit/props.gd"), "release_falls"))
	return _falls_look

## The same water for a narrow stream (kit/gorge.gd's trickles): sides that stay
## put, so it keeps its width instead of pinching to a thread.
static func _stream_material() -> ShaderMaterial:
	if _stream_look != null: return _stream_look
	_stream_look = ShaderMaterial.new()
	_stream_look.shader = FALLS_WATER
	_stream_look.set_shader_parameter("edge_reach", 0.14)
	_stream_look.set_shader_parameter("edge_wave", 0.25)
	SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/kit/props.gd"), "release_falls"))
	return _stream_look

## Lets go of the falls' look (SessionRelease, at shutdown).
static func release_falls() -> void:
	_falls_look = null
	_stream_look = null

## A mill wheel's radius (m at size 1).
const MILL_WHEEL_RADIUS := 0.62

## Radians a second a turning mill wheel goes round: a slow, steady turn.
const MILL_WHEEL_SPIN := -0.45

## The mill wheel, modelled in Blender (tools/blender/models/mill_wheel.py):
## a timber wheel facing the camera (+z) with two rims, spokes, buckets and an
## iron axle, on an A-frame each side. The frame is still and folds with the
## scenery; the wheel is one node, "Spin", whose meta "spin" is its turn rate:
## the world turns it (presentation/water_world.gd).
const MILL_MODEL := "res://assets/models/mill_wheel.glb"
const MILL_COLORS := {"timber": TIMBER, "timber_light": TIMBER_LIGHT, "timber_dark": TIMBER_DARK, "iron": Parts.IRON, "stone": STONE_DARK}

static func _mill_wheel(root: Node3D, s: float) -> void:
	var frame := Models.still(MILL_MODEL, "mill_frame", MILL_COLORS, root)
	frame.scale = Vector3.ONE * s
	var wheel := Node3D.new()
	wheel.name = "Spin"
	wheel.position = Models.transform(MILL_MODEL, "mill_rim").origin * s
	wheel.set_meta("spin", MILL_WHEEL_SPIN)
	root.add_child(wheel)
	Models.moving(MILL_MODEL, "mill_rim", MILL_COLORS, wheel, false).scale = Vector3.ONE * s

## Landmarks out in the water, modelled in Blender (tools/blender/models/
## marsh_windmill.py, stilt_hut.py, sunken_boat.py, dead_tree.py, reed_bed.py):
## an old leaning windmill whose sails turn slowly (its "Spin" node, as the
## mill wheel's), a fisher's hut on stilts with a warm window, a rowboat half
## sunk, bare dead trees (variant 0 or 1) and clumps of tall reeds. Each stands
## with its origin on the water line, so tall ones stand up out of a fog cover.
const LANDMARKS := "res://assets/models/"
const LANDMARK_COLORS := {"wood": Color("6b5a48"), "wood_dark": Color("43362b"), "bark": Color("4a443b"), "roof": Color("5d4f43"), "stone": Color("7a7d72"),
	"reed": Color("8a8a56"), "reed_head": Color("5d4a33"), "sail": Color("c9c1ad"), "oar": Color("7d6650"),
	"window": {"color": Color("ffd27a"), "glow": Color("ffc46a"), "energy": 1.6}}
const WINDMILL_SPIN := 0.22

static func _windmill(root: Node3D, s: float) -> void:
	var path := LANDMARKS + "marsh_windmill.glb"
	Models.still(path, "marsh_windmill", LANDMARK_COLORS, root).scale = Vector3.ONE * s
	var sails := Node3D.new()
	sails.name = "Spin"
	sails.position = Models.transform(path, "marsh_windmill_sails").origin * s
	sails.set_meta("spin", WINDMILL_SPIN)
	root.add_child(sails)
	Models.moving(path, "marsh_windmill_sails", LANDMARK_COLORS, sails, false).scale = Vector3.ONE * s

## A rounded red post box on a timber post, its flag up (models/office_bits.py).
static func _post_box(root: Node3D, s: float) -> void:
	_model(root, "office_bits", "post_box", {"post": TIMBER_DARK, "box": Color("cf4f41"), "trim": Color("96382f"),
		"dark": Color("3c1e1a"), "flag": Color("f0c35a")}, Vector3.ONE * s)

const REED := Color("6f8a56")
const REED_DARK := Color("586f45")
const CATTAIL := Color("7a5a3c")

## A clump of reeds: thin stalks leaning a little apart, a brown cattail head
## on some, and two flat blades. `seed` varies the clump, the same every build.
static func _reeds(root: Node3D, s: float, seed: int) -> void:
	var count := 5 + seed % 3
	for index in range(count):
		var a := float(index) * 2.4 + float(seed % 7)
		var tall := (0.5 + 0.08 * float((index + seed) % 4)) * s
		var at := Vector3(cos(a), 0, sin(a)) * 0.07 * s * float(index % 3)
		var lean := Vector3(sin(a) * 0.12, 0, cos(a) * 0.12)
		var stalk := _box(Vector3(0.016 * s, tall, 0.016 * s), REED if index % 2 == 0 else REED_DARK, at + Vector3(0, tall * 0.5, 0), root)
		stalk.rotation = lean
		if (index + seed) % 2 == 0:
			# The head sits just above the stalk's end, so no face of it lies on one of the stalk's.
			var top := stalk.transform * Vector3(0, tall * 0.5 + 0.057 * s, 0)
			var head := _box(Vector3(0.034, 0.11, 0.034) * s, CATTAIL, top, root)
			head.rotation = lean
	for side: float in [-1.0, 1.0]:
		var blade := _box(Vector3(0.05, 0.36, 0.008) * s, REED_DARK, Vector3(side * 0.05 * s, 0.17 * s, 0.02 * s), root)
		blade.rotation = Vector3(0, side * 0.6, side * 0.35)

## A sturdy timber desk with the post office's red ink pad and a stack of
## forms (models/office_bits.py; the middle of its top stays clear, where the
## pipsport rests, socket.gd DESK_TOP). The stamp itself is Fog Marsh's
## ending's own, which comes down on it. "clerk": the one somebody works at from
## behind: its front, +z, plain with an envelope on it, the drawer, the violet ink
## pad and the small stamps on his side, a letter rack on one end.
static func _stamp_desk(root: Node3D, s: float, clerk: bool = false) -> void:
	_model(root, "clerk_desk" if clerk else "office_bits", "clerk_desk" if clerk else "stamp_desk", {"wood": TIMBER_LIGHT, "wood_dark": TIMBER_DARK, "drawer": TIMBER_LIGHT.lightened(0.12),
		"brass": Color("d3a64f"), "tin": Color("4d5a66"), "ink": InkCircle.INK if clerk else Color("b0473c"), "paper": PICKET}, Vector3.ONE * s)

# --- Lived-in touches: a washing line, a fishing rod, a coil of rope, and the
# warm pool a lantern throws on the boards ---

const CLOTHS := [Color("f4ecd8"), Color("a9c6d8"), Color("e6aaa0"), Color("b7c99a")]
const LAMP_POOL := Color(0.95, 0.6, 0.28, 0.26)

## Two posts, a sagging line and the washing pegged on it, along x
## (assets/models/washing_line.glb); each cloth hangs from the line.
static func _washing_line(root: Node3D, s: float) -> void:
	var line := Node3D.new()
	line.scale = Vector3.ONE * s
	root.add_child(line)
	var path := MODEL_DIR + "washing_line.glb"
	Models.still(path, "washing_line", {"post": TIMBER_DARK, "rope": ROPE, "peg": TIMBER_LIGHT}, line)
	for index in range(CLOTHS.size()):
		Models.still(path, "cloth_" + "abcd"[index], {"cloth": CLOTHS[index]}, line)

## A rod propped on a forked stick, leaning out along -z over the water, its
## line hanging from the tip to a red float, and a little bucket at its butt.
static func _fishing_rod(root: Node3D, s: float) -> void:
	for side: float in [-1.0, 1.0]:
		var stick := _box(Vector3(0.025, 0.32, 0.025) * s, TIMBER_DARK, Vector3(side * 0.035 * s, 0.15 * s, 0.05 * s), root)
		stick.rotation.z = side * 0.25
	var butt := Vector3(0, 0.06, 0.4) * s
	var tip := Vector3(0, 0.86, -0.44) * s
	var rod := _box(Vector3(0.022 * s, butt.distance_to(tip), 0.022 * s), TIMBER, (butt + tip) * 0.5, root)
	rod.rotation.x = atan2(tip.z - butt.z, tip.y - butt.y)
	_rod(0.004 * s, 0.96 * s, Color("e8e2d0"), Vector3(0, 0.38 * s, tip.z), root)
	_ball(0.035 * s, Color("c0483c"), Vector3(0, -0.1 * s, tip.z), root)
	Primitives.mesh_node(Primitives.shared_mesh("cylinder", 0.07 * s, 0.12 * s, 0.06 * s), _m(Color("7f8a8a")), Vector3(0.09 * s, 0.06 * s, 0.32 * s), root)

## Three loops of rope lying in a low heap.
## One loop of a lean rope coil: a thin four-sided torus (96 triangles, a quarter of ring_mesh's).
static func _lean_loop(radius: float) -> TorusMesh:
	var loop := TorusMesh.new()
	loop.inner_radius = radius - 0.025
	loop.outer_radius = radius + 0.025
	loop.rings = 12
	loop.ring_segments = 4
	return loop

## A coil of three loops; "lean" draws each loop with a quarter of the triangles (a level with many coils in view).
static func _rope_coil(root: Node3D, s: float, lean: bool) -> void:
	for loop in range(3):
		var coil := MeshInstance3D.new()
		var radius := (0.13 - 0.025 * float(loop)) * s
		coil.mesh = Primitives.cached_shape(_lean_loop(radius)) if lean else Primitives.ring_mesh(radius)
		coil.material_override = _m(ROPE if loop % 2 == 0 else ROPE.darkened(0.12))
		coil.position = Vector3(0.01 * float(loop) * s, (0.015 + 0.022 * float(loop)) * s, 0)
		root.add_child(coil)

## The warm light a lantern throws on the ground: a soft see-through glow,
## `radius` m (at size 1) round its foot, just over the floor and under a
## pip's shadow's reach (kit/soft_mist.gd), drawn in the world look's
## "glow_order" (under a fog cover there, so it never shows as a white patch).
static func _light_pool(root: Node3D, s: float, radius: float, order: int) -> void:
	var across := radius * 2.0 * s
	SoftMist.build([[Vector3(0, 0.035, 0), Vector2(across, across), "up"]], LAMP_POOL, root, true, order)
