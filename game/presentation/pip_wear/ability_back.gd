extends RefCounted
## The back item a pip wears for its ability (services/outfit.gd BACK, models
## made with the Blender kit: assets/models/ability_<id>_<level>.glb, the path
## from services/ability_catalog.gd). Every surface that shows a pip gets it
## through pip_outfit.gd dress(), so play, Home, the shop and the cards agree.
##
## The model is drawn in the pip's back frame: its origin is the middle of the
## torso's back (ANCHOR, in the upper body's space), x right, y up, -z away from
## the pip. Each level of the first four holds the pieces of that level and the ones
## before it; each level of the Squirter, the Fishing rod and the Yo-yo is an item of its
## own, with its straps. Sleep's eye mask and earplugs are the file's "head" part, drawn
## in the upper body's space so they sit on the head.
const Models = preload("res://presentation/kit/models.gd")
const Outfit = preload("res://services/outfit.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")

## Where the pack sits, in the upper body's space: high on the back like a little
## backpack, just behind the torso's top and the head's lower back, and SCALE times
## the model's size so it reads from the play camera (the models are drawn small,
## in the back frame: origin the pack's middle, -z away from the pip).
const ANCHOR := Vector3(0.0, 0.31, -0.25)
const SCALE := 1.4
const NODE_NAME := "AbilityBack"

## One palette per ability and level (each level's file paints its own richer colours), keyed with
## the model's own slot names.
const COLORS := {
	"sleep": {
		1: {"pillow": Color("a9cdee"), "stripe": Color("fff1d6"), "button": Color("e0a96a"), "foam": Color("ffb02e")},
		2: {"pillow": Color("8fbdea"), "stripe": Color("fff1d6"), "button": Color("eab04c"), "mask": Color("7b5aa6")},
		3: {"pillow": Color("6fa8e6"), "stripe": Color("fff6e0"), "button": Color("f6bb2f"), "mask": Color("6a4296"), "plug": Color("ff5fa2")},
	},
	"swap": {
		1: {"coral": Color("ee7b6c"), "mint": Color("7fcdb8")},
		2: {"coral": Color("ec7261"), "mint": Color("72c8b0"), "cream": Color("fff1d6"), "gold": Color("eeae2a")},
		3: {"coral": Color("e5604d"), "mint": Color("58bba0"), "cream": Color("fff6e0"), "gold": Color("f6bb2f")},
	},
	"throw": {
		1: {"wood": Color("d9a066"), "ball_red": Color("ee5a4f"), "elastic": Color("ff5d73"), "strap": Color("f2b632")},
		2: {"wood": Color("d49a5c"), "ball_red": Color("ea5248"), "cloth": Color("4fb3a2"), "strap": Color("eeae2a")},
		3: {"wood": Color("b9783a"), "ball_red": Color("e5463c"), "cloth": Color("36a893"), "strap": Color("f6bb2f")},
	},
	"lifesaver": {
		1: {"ring_red": Color("e5584a"), "ring_cream": Color("fff3e2")},
		2: {"ring_red": Color("e0503f"), "ring_cream": Color("fff3e2"), "duck": Color("ffd24a")},
		3: {"ring_red": Color("d9443a"), "ring_cream": Color("fff6e8"), "duck": Color("ffd24a"), "flag": Color("4db3f2")},
	},
	"squirter": {
		1: {"strap": Color("4fb4ea"), "pouch": Color("c9a066"), "rim": Color("8a5a34"), "blue": Color("4fb4ea"), "pink": Color("f0708f"), "yellow": Color("f6c63a")},
		2: {"strap": Color("4fb4ea"), "pouch": Color("c9a066"), "rim": Color("8a5a34"), "blue": Color("4fb4ea"), "pink": Color("f0708f"), "yellow": Color("f6c63a"), "wood": Color("9a6236"), "band": Color("e8504a")},
		3: {"strap": Color("f59a3c"), "tank": Color("3fa9e8"), "cap": Color("f59a3c"), "body": Color("58b83e"), "trim": Color("f6bb2f")},
	},
	"fishingrod": {
		1: {"strap": Color("5f8f7a"), "stick": Color("7d4f2c"), "line": Color("fff6e0"), "cork": Color("d9a066"), "red": Color("e5584a"), "leaf": Color("4f8f34")},
		2: {"strap": Color("5f8f7a"), "rod": Color("8a5730"), "reel": Color("f2b632"), "line": Color("fff6e0"), "red": Color("e5584a"), "white": Color("fff3e2"), "pail": Color("8fb8c8"), "rim": Color("5f7f8f")},
		3: {"strap": Color("2f8f86"), "rod": Color("c8443e"), "grip": Color("7d4f2c"), "line": Color("fff6e0"), "red": Color("e5584a"), "white": Color("fff3e2"), "creel": Color("c9914e"), "weave": Color("8a5a2c"), "hoop": Color("2f8f86"), "net": Color("e6d6ad"), "knot": Color("f2e6c4"), "skin": Color("3fa9e8"), "fin": Color("f6bb2f"), "eye": Color("2c2420")},
	},
	"yoyo": {
		1: {"strap": Color("5f8f7a"), "wood": Color("7a4724"), "dark": Color("4a2812"), "cord": Color("e5584a"), "rim": Color("f3d79c")},
		2: {"strap": Color("4a7fe0"), "shell": Color("e8504a"), "rim": Color("fff1d6"), "axle": Color("f2b632"), "cord": Color("fff6e0")},
		3: {"strap": Color("f6bb2f"), "shell": Color("4a7fe0"), "rim": Color("f6bb2f"), "star": Color("fff1d6"), "axle": Color("f6bb2f"), "cord": Color("ff7fb0")},
	},
}

## While an item is in use, the part of its pack named TOOL (the slingshot, the water gun, the yo-yo, the rod) leaves the
## back and floats just in front of the pip towards what it is used on, so there are never two of it; the rest (basket,
## pail, straps) stays on. OUT are the parts that leave the pack for the water (a rod's line and its float,
## kit/fishing_cast.gd). One rule for every back item: a model only has to name its parts.
const TOOL := "tool"
const FLOAT := "float"
const OUT: Array[String] = ["line", FLOAT]
## How a tool is held, by back ("<ability>:<level>") or ability: the model's own way that points at what it is used on
## ("along"), its way up ("top"), and how steeply it points up ("rise", degrees). Any other shows its outer face, upright.
## What it lets go of leaves from its far end along "along", or along "end" (a slingshot's fork), "deep" m of it.
const HOLDS := {
	# Square to the throw, the band on the pip's side.
	"squirter:2": {"along": Vector3.BACK, "top": Vector3(-0.5, 0.87, 0.0), "end": Vector3(-0.5, 0.87, 0.0), "deep": 0.05},
	"squirter:3": {"along": Vector3(-0.99, 0.14, 0.0), "rise": 50.0},
	# The bend it has round the back points up, so the tip nods to the water.
	"fishingrod": {"along": Vector3(-0.59, 0.81, 0.0), "top": Vector3.FORWARD, "rise": 48.0},
}
## Where it floats, from the pip's feet: how far out its near side is, just off the body, and how high its middle (m).
const USE_REACH := 0.37
const USE_HEIGHT := 0.36
## How near (m) to its far end a tool's corners count as its tip.
const TIP_DEEP := 0.012
## Where something used without a tool floats (a water balloon): this far out and high from the pip's feet (m).
const BARE_OUT := 0.5
const BARE_HIGH := 0.45

## Puts `pip`'s tool out towards `toward` (the pip's own space; the way it last pointed, or straight ahead, when flat
## zero), or back on the pack.
static func use(pip: Node3D, on: bool, toward := Vector3.ZERO) -> void:
	var tool := _tool(pip)
	if tool == null: return
	if not on:
		if tool.has_meta("rest"):
			tool.transform = tool.get_meta("rest")
			for key: String in ["rest", "toward"]: tool.remove_meta(key)
			_show_out(tool, true)
		return
	if not tool.has_meta("rest"):
		tool.set_meta("rest", tool.transform)
		_show_out(tool, false)
	var flat := Vector3(toward.x, 0.0, toward.z)
	if flat.is_zero_approx(): flat = tool.get_meta("toward", (pip.get("facing") as Node3D).basis.z)
	flat = flat.normalized()
	tool.set_meta("toward", flat)
	var held := _held(tool)
	var yaw := Basis(Vector3.UP, atan2(flat.x, flat.z))
	var there := Transform3D(yaw * (held.turn as Basis), yaw * (held.at as Vector3))
	tool.transform = ((tool.get_parent() as Node3D).global_transform.affine_inverse() * pip.global_transform) * there

## Where a use of `pip`'s item towards `toward` (its own space) leaves from (global): the far end of its tool (the rod's tip,
## the gun's nozzle), which use() has put there, or just in front of a pip whose item has none.
static func tip(pip: Node3D, toward: Vector3) -> Vector3:
	var tool := _tool(pip)
	if tool != null and tool.has_meta("rest"): return tool.global_transform * (_held(tool).tip as Vector3)
	return pip.global_transform * (Vector3(toward.x, 0.0, toward.z).normalized() * BARE_OUT + Vector3.UP * BARE_HIGH)

static func _tool(pip: Node3D) -> MeshInstance3D:
	var body := pip.get("upper_body") as Node3D
	return body.get_node_or_null(NODE_NAME + "/" + TOOL) as MeshInstance3D if body != null else null

static func _show_out(tool: Node3D, shown: bool) -> void:
	for part in OUT:
		var node := tool.get_parent().get_node_or_null(part) as Node3D
		if node != null: node.visible = shown

## How `tool` floats in use towards +z from the pip's feet: {"turn": its basis, "at": its place, "tip": its far end in the
## model's space}. Worked out once a pack, from its corners, and kept on it.
static func _held(tool: MeshInstance3D) -> Dictionary:
	if tool.has_meta("held"): return tool.get_meta("held")
	var back := str(tool.get_parent().get_meta("back", ""))
	var hold: Dictionary = HOLDS.get(back, HOLDS.get(back.get_slice(":", 0), {}))
	var along := (hold.get("along", Vector3.FORWARD) as Vector3).normalized()
	var rise := deg_to_rad(float(hold.get("rise", 0.0)))
	var model := _frame(along, hold.get("top", Vector3.UP))
	var turn := _frame(Vector3(0.0, sin(rise), cos(rise)), Vector3.UP) * model.transposed()
	var corners := tool.mesh.get_faces()
	var box := AABB(turn * corners[0], Vector3.ZERO)
	var ends := (hold.get("end", along) as Vector3).normalized()
	var far := -INF
	for corner in corners:
		box = box.expand(turn * corner)
		far = maxf(far, ends.dot(corner))
	var end := Vector3.ZERO
	var count := 0
	for corner in corners:
		if ends.dot(corner) < far - float(hold.get("deep", TIP_DEEP)): continue
		end += corner
		count += 1
	var middle := box.get_center() * SCALE
	var held := {"turn": turn * Basis.from_scale(Vector3.ONE * SCALE), "tip": end / count,
		"at": Vector3(-middle.x, USE_HEIGHT - middle.y, USE_REACH - box.position.z * SCALE)}
	tool.set_meta("held", held)
	return held

## The turned frame whose z is `along` and whose y is as near `top` as it can be.
static func _frame(along: Vector3, top: Vector3) -> Basis:
	var up := (top - along * top.dot(along)).normalized()
	return Basis(up.cross(along), up, along)

## Sleep: the eye mask ("mask") and earplugs ("plugs") ride on the pack; while the pip dozes they go
## to its face and ears: the file's "face" and "ears" parts, drawn in the upper body's space. make()
## puts those in the same holder, counter-scaled and hidden, so everything dresses, comes off and
## pops with the pack. _sleep() swaps them by the doze weight, with a short pop (no animation of its own).
const HEAD_PARTS := {"face": "mask", "ears": "plugs"}
const POP := 0.2
## What each head part pops about, in the upper body's space: the face's middle, the head's middle.
const POP_ABOUT := {"face": Vector3(0.0, 0.575, 0.28), "ears": Vector3(0.0, 0.57, 0.0)}

static func wear(look: RefCounted) -> void:
	var back := str(look.outfit.get(Outfit.BACK, ""))
	var made := make(Outfit.back_ability(back), Outfit.back_level(back))
	if made.is_empty(): return
	look.attach(look.upper_body(), made.holder)
	var parts: Dictionary = made.parts
	if parts.has("face"): look.animate(_sleep.bind(parts, (parts["face"] as Node3D).transform, (parts["ears"] as Node3D).transform if parts.has("ears") else Transform3D.IDENTITY))

## The pack for `id` at `level`: {holder, parts}, not yet in the tree, or {} when its model file is not there.
## wear() and the level-up moment (presentation/kit/ability_levelup.gd, which shows the old level's pack) build it.
static func make(id: String, level: int) -> Dictionary:
	var path := AbilityCatalog.model_path(id, level)
	if id.is_empty() or path.is_empty() or not ResourceLoader.exists(path): return {}
	var holder := Node3D.new()
	holder.name = NODE_NAME
	holder.position = ANCHOR
	holder.scale = Vector3.ONE * SCALE
	var parts: Dictionary = {}
	holder.set_meta("back", Outfit.back_of(id, level))
	var palette: Dictionary = (COLORS[id] as Dictionary)[level]
	for part: String in Models.parts(path):
		parts[part] = Models.moving(path, part, palette, holder)
	for head: String in HEAD_PARTS:
		if not parts.has(head): continue
		var node: Node3D = parts[head]
		node.transform = Transform3D(Basis.from_scale(Vector3.ONE / SCALE), -ANCHOR / SCALE)
		node.visible = false
	return {"holder": holder, "parts": parts}

## Part `named` of the pack for `id` at `level` by itself under `parent`, at the size it is worn: a rod's float on the water.
static func part(id: String, level: int, named: String, parent: Node3D) -> MeshInstance3D:
	var node := Models.moving(AbilityCatalog.model_path(id, level), named, COLORS[id][level], parent, false)
	node.scale = Vector3.ONE * SCALE
	return node

## The sleeper's mask and plugs, one step at the idle card rate: awake they hang on the pack; once the doze is
## half in they are on the face and in the ears (popping in), and back on the pack on waking.
static func _sleep(look: RefCounted, _seconds: float, parts: Dictionary, face_rest: Transform3D, ears_rest: Transform3D) -> void:
	var weight := 0.0
	if look.spirit.has_method("doze_weight"): weight = look.spirit.call("doze_weight")
	var on_head := weight >= 0.5
	var t := clampf((weight - 0.5) * 2.0, 0.0, 1.0)
	var pop := (1.0 + POP * sin(PI * t)) * minf(t * 4.0 + 0.4, 1.0)
	for pack: String in HEAD_PARTS.values():
		if parts.has(pack): (parts[pack] as Node3D).visible = not on_head
	for head: String in HEAD_PARTS:
		if not parts.has(head): continue
		var node := parts[head] as Node3D
		node.visible = on_head
		var rest := face_rest if head == "face" else ears_rest
		var about: Vector3 = POP_ABOUT[head]
		var grown := Transform3D(Basis.from_scale(Vector3.ONE * pop), about * (1.0 - pop))
		node.transform = rest * grown
