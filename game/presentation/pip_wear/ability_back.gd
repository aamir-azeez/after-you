extends RefCounted
## The back item a pip wears for its ability (services/outfit.gd BACK, models
## made with the Blender kit: assets/models/ability_<id>_<level>.glb, the path
## from services/ability_catalog.gd). Every surface that shows a pip gets it
## through pip_outfit.gd dress(), so play, Home, the shop and the cards agree.
##
## The model is drawn in the pip's back frame: its origin is the middle of the
## torso's back (ANCHOR, in the upper body's space), x right, y up, -z away from
## the pip. Each level's file holds the pieces of that level and the ones before
## it, so a level 3 pip carries all three. The slot colours are one palette per
## ability, kept here with the model's own slot names.
## Sleep anywhere: while the pip dozes the eye mask goes on its face, the
## earplugs into its ears and the pillow comes up behind its head. Presentation
## only, at the idle card rate like every item's moving parts.
const Models = preload("res://presentation/kit/models.gd")
const Outfit = preload("res://services/outfit.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const Motion = preload("res://presentation/kit/motion.gd")

## The middle of the torso's back in the upper body's space (look.gd TORSO_CENTER
## 0.25 up, the back 0.20 behind it: a little inside the shell, so a piece
## resting on the back touches it).
const ANCHOR := Vector3(0.0, 0.25, -0.2)
const NODE_NAME := "AbilityBack"

const COLORS := {
	"sleep": {"pillow": Color("a9cdee"), "stripe": Color("fff1d6"), "button": Color("e0a96a"), "band": Color("6f74b8"),
		"mask": Color("4c5093"), "foam": Color("ff9f6b"), "cord": Color("e8d6b0")},
	"swap": {"felt": Color("f7ecd6"), "coral": Color("ee7b6c"), "mint": Color("7fcdb8"), "peach": Color("f4c38d"),
		"leaf": Color("5e9e45"), "cord": Color("c9a97a"), "ribbon": Color("c987d6")},
	"throw": {"cloth": Color("5fb3a5"), "ball_red": Color("e5584a"), "ball_cream": Color("fff1d6"), "wood": Color("b4875a"),
		"elastic": Color("e5584a"), "strap": Color("a86a3c")},
	"lifesaver": {"ring_red": Color("e5584a"), "ring_cream": Color("fff3e2"), "duck": Color("ffd24a"), "beak": Color("ff9a3d"),
		"pole": Color("b4875a"), "flag": Color("3fa7d6")},
}

## Where a dozing pip's pieces go (the same space as ANCHOR's): the mask over the
## eyes, a plug into each ear, the pillow up behind the head. The mask and plugs
## fly round the head's side (ARC) rather than through it.
const FACE := Vector3(0.0, 0.35, 0.55)
const MASK_SCALE := Vector3(2.3, 1.9, 1.0)
const EAR := 0.37
const EAR_AT := Vector3(EAR, 0.33, 0.02)
const PILLOW_AT := Vector3(0.0, 0.32, -0.16)
const ARC_MASK := 0.3
const ARC_PLUG := 0.2

static func wear(look: RefCounted) -> void:
	var back := str(look.outfit.get(Outfit.BACK, ""))
	var id := Outfit.back_ability(back)
	var path := AbilityCatalog.model_path(id, Outfit.back_level(back))
	if id.is_empty() or path.is_empty() or not ResourceLoader.exists(path): return
	var holder := Node3D.new()
	holder.name = NODE_NAME
	holder.position = ANCHOR
	look.attach(look.upper_body(), holder)
	var parts: Dictionary = {}
	for part: String in Models.parts(path):
		parts[part] = Models.still(path, part, COLORS[id], holder)
	if id == AbilityCatalog.SLEEP and parts.has("pillow"):
		var rest: Dictionary = {}
		for part: String in parts: rest[part] = (parts[part] as Node3D).transform
		look.animate(_sleep.bind(parts, rest))

## How far into its sleeping place each piece is, as the pip dozes: one step at
## the idle card rate.
static func _sleep(look: RefCounted, _seconds: float, parts: Dictionary, rest: Dictionary) -> void:
	var weight := 0.0
	if look.spirit.has_method("doze_weight"): weight = look.spirit.call("doze_weight")
	var u := Motion.ease("inout", clampf(weight, 0.0, 1.0))
	_place(parts, rest, "pillow", PILLOW_AT, 0.0, Vector3.ONE, u, 0.0)
	_place(parts, rest, "eye_mask", FACE, 0.0, MASK_SCALE, u, ARC_MASK)
	_place(parts, rest, "earplug_left", Vector3(-EAR, EAR_AT.y, EAR_AT.z), -90.0, Vector3.ONE, u, ARC_PLUG)
	_place(parts, rest, "earplug_right", EAR_AT, 90.0, Vector3.ONE, u, ARC_PLUG)

## One piece `u` of the way from where it hangs to `target` (turned `turn`
## degrees about z there, scaled), arcing `arc` metres out beside the head on the way.
static func _place(parts: Dictionary, rest: Dictionary, part: String, target: Vector3, turn: float, scale: Vector3, u: float, arc: float) -> void:
	if not parts.has(part): return
	var node: Node3D = parts[part]
	var from: Transform3D = rest[part]
	var bulge := sin(PI * u)
	var side := signf(from.origin.x) if absf(from.origin.x) > 0.001 else 1.0
	var at := from.origin.lerp(target, u) + Vector3(side * arc * bulge, arc * 0.4 * bulge, -arc * bulge * (1.0 if part.begins_with("earplug") else 0.0))
	node.transform = Transform3D(from.basis * Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(turn) * u)) * Basis.from_scale(Vector3.ONE.lerp(scale, u)), at)
