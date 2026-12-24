extends RefCounted
## World kit: the outdoor school's scenery (tools/blender/models/school_house.py and school_bits.py), built for kit/props.gd,
## which hands every kind named here on. The still parts fold with the scenery; what moves is one node a part, marked for
## kit/lively.gd.
##   school       the schoolhouse with its bell tower. Its bell, two pull ropes, two door leaves and weather vane are nodes of
##                their own (BELL, ROPES, DOORS, VANE), so an ending can ring it
##   far_hill     a hill on the far shore (tools/blender/models/far_hills.py), "style" "a", "b" or "c"; "haze" 0 to 1 pales
##                it towards the sky; "house" stands a small copy of the schoolhouse, that big, on hill a
##   chalkboard, coat_rail, lunch_table, book_pile, pinwheel, bunting, chick, butterfly
##   chalk        a drawing on the ground, "style": "sun", "flower" or "hopscotch"
##   sail         a little sailing boat far out on the water, "from" and "to" x (cm) and "period" (s)
const Models = preload("res://presentation/kit/models.gd")
const Lively = preload("res://presentation/kit/lively.gd")
const HOUSE := "res://assets/models/school_house.glb"
const BITS := "res://assets/models/school_bits.glb"
## Where hill a carries its house (m at size 1).
const FAR_HOUSE := Vector3(0.4, 0.98, 0.08)
const HILLS := "res://assets/models/far_hills.glb"
const HAZE := Color("cfe4dc")
const HILL_COLORS := {"shore": Color("d9cba4"), "grass": Color("93b87c"), "light": Color("a6c68b"), "path": Color("dccfa8"), "leaf": Color("7fae7a"), "leaf_dark": Color("6d9c70"), "trunk": Color("8f7d66"), "straw": Color("e2c98a")}
## Half width, half depth and height of each hill (m at size 1).
const HILL_SIZES := {"a": Vector3(3.42, 1.4, 1.6), "b": Vector3(2.4, 1.15, 1.35), "c": Vector3(1.6, 0.85, 1.0)}
const BOAT := "res://assets/models/sailboat.glb"
const TIMBER := Color("8a6b4e")
const TIMBER_LIGHT := Color("b08a62")
const CREAM := Color("fff4dc")
const CLAY := Color("c9664a")
const SUNNY := Color("f2c14e")
const SEA := Color("6fb0a8")
const PEACH := Color("f2a45c")
const MINT := Color("8fd3c1")
const HOUSE_COLORS := {"stone": Color("b7ad95"), "wall": Color("f3e6c8"), "wood": TIMBER, "roof": CLAY, "trim": CREAM, "sign": Color("5f8a5a"),
	"glass": {"color": Color("ffe0a0"), "glow": Color("f2c06a"), "energy": 0.55}}
const DOOR_COLORS := {"door": Color("4f8f86"), "trim": CREAM}
const BELL_COLORS := {"bell": Color("e3ad49"), "trim": TIMBER}
const ROPE_COLORS := {"rope": Color("d1b98c"), "trim": Color("c9664a")}
const VANE_COLORS := {"gold": Color("e3ad49")}
const BITS_COLORS := {"wood": TIMBER, "light": TIMBER_LIGHT, "trim": CREAM, "iron": Color("5b5f66"), "board": Color("41695f"), "chalk": Color("fbf8ee"), "orange": PEACH, "mint": MINT,
	"cloth": CLAY, "strap": TIMBER, "plate": CREAM, "fruit": Color("d9574a"), "a": Color("e07a5f"), "b": SUNNY, "c": SEA, "rope": Color("d1b98c"), "page": CREAM,
	"apple": Color("d9574a"), "leaf": Color("7fa36a"), "body": Color("f7d667"), "beak": Color("ee9a3f"), "eye": Color("3b3330"), "stone": Color("b7ad95"), "roof": CLAY}
const BASKET_COLORS := {"wicker": Color("c99a5f"), "dark": Color("9a6f40"), "cloth": Color("d9574a"), "check": CREAM}
## The bags on the coat rail, hook by hook (the third hook is free: somebody is late).
const BAGS := {0: Color("e07a5f"), 1: Color("6fb0a8"), 3: Color("f2c14e")}
const WINGS := [Color("f0a6c0"), Color("f7c96a"), Color("a9cbe8")]
## The school's own moving parts and where they stand (m at size 1).
const BELL := "SchoolBell"
const ROPES := ["SchoolRopeL", "SchoolRopeR"]
const DOORS := ["SchoolDoorL", "SchoolDoorR"]
const VANE := "SchoolVane"
## The front half of the lunch basket's lid, turned about its own x to open (-80 degrees is wide open).
const LID := "BasketLid"
const BELL_AT := Vector3(0, 3.76, 0.12)
const ROPE_AT := Vector3(0.33, 2.66, 0.84)
const DOOR_AT := Vector3(0.29, 0.19, 0.64)
const VANE_AT := Vector3(0, 4.68, 0.12)

## kind -> half width, half depth and height (m at size 1).
const SIZES := {"school": Vector3(1.9, 2.15, 5.25), "chalkboard": Vector3(0.6, 0.46, 1.3), "coat_rail": Vector3(0.76, 0.18, 1.08), "lunch_table": Vector3(0.66, 0.63, 0.55),
	"book_pile": Vector3(0.16, 0.13, 0.25), "pinwheel": Vector3(0.25, 0.1, 1.15), "bunting": Vector3(1.66, 0.06, 1.58),
	"chick": Vector3(0.1, 0.12, 0.27), "butterfly": Vector3(0.1, 0.1, 0.1), "sail": Vector3(0.5, 0.25, 1.2)}
## A chalk drawing's half sizes (m at size 1); it lies flat on the floor, off its middle by the hopscotch's own start.
const CHALK := {"sun": Vector2(0.44, 0.44), "flower": Vector2(0.24, 0.42), "hopscotch": Vector2(0.42, 1.05)}
const CHALK_BACK := {"flower": -0.18, "hopscotch": 0.8}

static func has(kind: String) -> bool:
	return SIZES.has(kind) or kind in ["chalk", "far_hill"]

## Half its footprint (x, z) and its height, at size `s`.
static func size(spec: Dictionary, s: float) -> Vector3:
	if str(spec.kind) == "chalk":
		var half: Vector2 = CHALK.get(str(spec.get("style", "sun")), CHALK.sun)
		return Vector3(half.x * s, half.y * s, 0.012)
	if str(spec.kind) == "far_hill": return (HILL_SIZES[str(spec.get("style", "a"))] as Vector3) * s
	return (SIZES[str(spec.kind)] as Vector3) * s

static func build(root: Node3D, spec: Dictionary, s: float) -> void:
	var kind := str(spec.kind)
	var salt := absf(float((spec.get("at", [0, 0]) as Array)[0]))
	match kind:
		"school": _school(root, s)
		"far_hill":
			var haze := float(spec.get("haze", 0.0))
			Models.still(HILLS, "far_hill_" + str(spec.get("style", "a")), _pale(HILL_COLORS, haze), root).scale = Vector3.ONE * s
			if spec.has("house"):
				var place := Node3D.new()
				place.position = FAR_HOUSE * s
				root.add_child(place)
				_school(place, float(spec.house), true, haze)
		"chalkboard", "lunch_table", "book_pile": _still(root, kind, s)
		"coat_rail":
			_still(root, "coat_rail", s)
			for hook: int in BAGS:
				var bag := _moving(root, BITS, "tiny_bag", BITS_COLORS.merged({"cloth": BAGS[hook]}, true), Vector3(-0.48 + 0.32 * hook, 0.905, 0.11), s)
				Lively.mark(bag, {"move": "sway", "axis": "z", "angle": 0.05, "rate": 1.6, "phase": float(hook) * 1.3, "near": 1.0, "again": 3.0})
		"pinwheel":
			_still(root, "pinwheel_stick", s)
			var sails := _moving(root, BITS, "pinwheel_sails", BITS_COLORS, Vector3(0, 0.9, 0.03), s)
			Lively.mark(sails, {"move": "spin", "rate": 1.1, "phase": fmod(salt, 5.0), "near": 1.1, "again": 5.0})
		"bunting":
			_still(root, "bunting_posts", s)
			var flags := _moving(root, BITS, "bunting_flags", BITS_COLORS, Vector3(0, 1.46, 0), s)
			Lively.mark(flags, {"move": "sway", "axis": "x", "angle": 0.1, "rate": 1.3, "phase": fmod(salt, 7.0)})
		"chick":
			var chick := _moving(root, BITS, "chick", BITS_COLORS, Vector3.ZERO, s)
			Lively.mark(chick, {"move": "hop", "reach": 0.45 * s, "phase": fmod(salt * 0.7, 4.6), "near": 1.0, "again": 4.0})
		"butterfly":
			var fly := Node3D.new()
			fly.name = "Butterfly"
			fly.position = Vector3(0, float(spec.get("lift", 60)) / 100.0, 0)
			fly.scale = Vector3.ONE * s
			root.add_child(fly)
			var wing: Color = WINGS[int(salt) % WINGS.size()]
			var right := Node3D.new()
			right.name = "WingR"
			fly.add_child(right)
			Models.moving(BITS, "butterfly_wing", {"wing": wing, "spot": CREAM}, right)
			var left := Node3D.new()
			left.name = "WingL"
			left.rotation.y = PI
			fly.add_child(left)
			Models.moving(BITS, "butterfly_wing", {"wing": wing, "spot": CREAM}, left)
			Lively.mark(fly, {"move": "flit", "reach": 0.32, "phase": fmod(salt, 9.0), "near": 0.9, "again": 5.0})
		"chalk":
			var style := str(spec.get("style", "sun"))
			var drawing := Models.still(BITS, "hopscotch" if style == "hopscotch" else "chalk_" + style, BITS_COLORS, root)
			drawing.position.z = float(CHALK_BACK.get(style, 0.0)) * s
			drawing.scale = Vector3(s, 1.0, s)
		"sail":
			var boat := Node3D.new()
			boat.name = "Sail"
			root.add_child(boat)
			for part: String in Models.parts(BOAT): Models.moving(BOAT, part, _boat_colors(part), boat).scale *= s
			Lively.mark(boat, {"move": "drift", "from": (float(spec.from_x) - salt) / 100.0, "to": (float(spec.to_x) - salt) / 100.0, "period": float(spec.get("period", 60)), "phase": float(spec.get("ahead", 0))})

## Elder's lunch basket with its lid.
static func basket(root: Node3D) -> void:
	Models.moving(BITS, "lunch_basket", BASKET_COLORS, root)
	var lid := Models.moving(BITS, "lunch_basket_lid", BASKET_COLORS, root)
	lid.name = LID
	lid.set_meta("lid", true)   # it turns: never folded into the scenery (kit/static_batch.gd)


static func _boat_colors(part: String) -> Dictionary:
	var colors := {}
	for slot: String in Models.slots(BOAT, part): colors[slot] = CREAM if "sail" in slot else CLAY if "hull" in slot or "flag" in slot else TIMBER_LIGHT
	return colors

## `colors` paled towards the sky by `haze` (a thing far off).
static func _pale(colors: Dictionary, haze: float) -> Dictionary:
	if haze <= 0.0: return colors
	var result := {}
	for slot: String in colors: result[slot] = (colors[slot] as Color).lerp(HAZE, haze) if colors[slot] is Color else (colors[slot].color as Color).lerp(HAZE, haze * 0.4)
	return result

static func _school(root: Node3D, s: float, far: bool = false, haze: float = 0.0) -> void:
	Models.still(HOUSE, "school_house", _pale(HOUSE_COLORS, haze), root).scale = Vector3.ONE * s
	# Far off nothing of it moves, so it all folds with the scenery.
	var part := func(name: String, colors: Dictionary, at: Vector3, node: String) -> Node3D:
		if not far: return _moving(root, HOUSE, name, colors, at, s, node)
		var folded := Models.still(HOUSE, name, _pale(colors, haze), root)
		folded.transform = Transform3D(Basis.from_scale(Vector3.ONE * s), at * s)
		return folded
	part.call("school_bell", BELL_COLORS, BELL_AT, BELL)
	for side in range(2):
		var leaf: Node3D = part.call("school_door", DOOR_COLORS, Vector3(-DOOR_AT.x if side == 0 else DOOR_AT.x, DOOR_AT.y, DOOR_AT.z), DOORS[side])
		if side == 1: leaf.basis = Basis(Vector3.UP, PI).scaled(Vector3.ONE * s)
	if far: return
	for side in range(2):
		var rope := _moving(root, HOUSE, "school_rope", ROPE_COLORS, Vector3(-ROPE_AT.x if side == 0 else ROPE_AT.x, ROPE_AT.y, ROPE_AT.z), s, ROPES[side])
		Lively.mark(rope, {"move": "sway", "axis": "z", "angle": 0.02, "rate": 1.2, "phase": float(side) * 1.1})
	var vane := _moving(root, HOUSE, "school_vane", VANE_COLORS, VANE_AT, s, VANE)
	Lively.mark(vane, {"move": "sway", "axis": "y", "angle": 0.5, "rate": 0.35})

static func _still(root: Node3D, part: String, s: float) -> Node3D:
	var node := Models.still(BITS, part, BITS_COLORS, root)
	node.scale = Vector3.ONE * s
	return node

static func _moving(root: Node3D, model: String, part: String, colors: Dictionary, at: Vector3, s: float, name: String = "") -> MeshInstance3D:
	var node := Models.moving(model, part, colors, root)
	if not name.is_empty(): node.name = name
	node.position = at * s
	node.scale = Vector3.ONE * s
	return node
