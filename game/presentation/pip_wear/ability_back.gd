extends RefCounted
## The back item a pip wears for its ability (services/outfit.gd BACK, models
## made with the Blender kit: assets/models/ability_<id>_<level>.glb, the path
## from services/ability_catalog.gd). Every surface that shows a pip gets it
## through pip_outfit.gd dress(), so play, Home, the shop and the cards agree.
##
## The model is drawn in the pip's back frame: its origin is the middle of the
## torso's back (ANCHOR, in the upper body's space), x right, y up, -z away from
## the pip. Each level's file holds the pieces of that level and the ones before
## it, so a level 3 pip carries all three. Sleep's eye mask and earplugs are the
## file's "head" part, drawn in the upper body's space so they sit on the head.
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
}

## While an item is in use, the part of its pack named TOOL (the slingshot, the water gun, the yo-yo, the rod and its
## bobber) leaves the back and floats just in front of the pip towards what it is used on, so there are never two of it;
## the rest (basket, pail, tank) stays on. One rule for every back item: a model only has to name that part.
const TOOL := "tool"
## Where it floats, from the pip's feet: how far out its near side is, just off the body, and how high its middle (m).
const USE_REACH := 0.34
const USE_HEIGHT := 0.36

## Puts `pip`'s tool out towards `toward` (the pip's own space; straight ahead when flat zero), or back on the pack.
static func use(pip: Node3D, on: bool, toward := Vector3.ZERO) -> void:
	var body := pip.get("upper_body") as Node3D
	var tool := body.get_node_or_null(NODE_NAME + "/" + TOOL) as Node3D if body != null else null
	if tool == null: return
	if not on:
		if tool.has_meta("rest"):
			tool.transform = tool.get_meta("rest")
			tool.remove_meta("rest")
		return
	if not tool.has_meta("rest"): tool.set_meta("rest", tool.transform)
	var flat := Vector3(toward.x, 0.0, toward.z)
	if flat.is_zero_approx(): flat = (pip.get("facing") as Node3D).basis.z
	flat = flat.normalized()
	# The back of the model faces out from the pip on its back, so it faces what it is used on out here.
	var turned := Basis(Vector3.UP, atan2(flat.x, flat.z) + PI) * Basis.from_scale(Vector3.ONE * SCALE)
	var box := Primitives.bounds(tool)
	var out := USE_REACH + box.size.z * SCALE * 0.5
	var there := Transform3D(turned, flat * out + Vector3.UP * USE_HEIGHT - turned * box.get_center())
	var body_in_pip := pip.global_transform.affine_inverse() * body.global_transform
	tool.transform = (body_in_pip * (tool.get_parent() as Node3D).transform).affine_inverse() * there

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
	var palette: Dictionary = (COLORS[AbilityCatalog.look_of(id)] as Dictionary)[level]
	for part: String in Models.parts(path):
		parts[part] = Models.still(path, part, palette, holder)
	for head: String in HEAD_PARTS:
		if not parts.has(head): continue
		var node: Node3D = parts[head]
		node.transform = Transform3D(Basis.from_scale(Vector3.ONE / SCALE), -ANCHOR / SCALE)
		node.visible = false
	return {"holder": holder, "parts": parts}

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
