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

## Where the pack sits, in the upper body's space: high on the back like a little
## backpack, just behind the torso's top and the head's lower back, and SCALE times
## the model's size so it reads from the play camera (the models are drawn small,
## in the back frame: origin the pack's middle, -z away from the pip).
const ANCHOR := Vector3(0.0, 0.31, -0.25)
const SCALE := 1.4
const NODE_NAME := "AbilityBack"

const COLORS := {
	"sleep": {"pillow": Color("a9cdee"), "stripe": Color("fff1d6"), "button": Color("e0a96a"), "band": Color("3a3a44"),
		"mask": Color("24242c"), "foam": Color("ffb02e"), "cord": Color("fff0c4")},
	"swap": {"felt": Color("f7ecd6"), "coral": Color("ee7b6c"), "mint": Color("7fcdb8"), "peach": Color("f4c38d"),
		"leaf": Color("5e9e45"), "cord": Color("c9a97a")},
	"throw": {"cloth": Color("5fb3a5"), "ball_red": Color("ee5a4f"), "ball_cream": Color("fff1d6"), "ball_blue": Color("5aa9e6"),
		"wood": Color("d9a066"), "elastic": Color("ff5d73"), "strap": Color("f2b632")},
	"lifesaver": {"ring_red": Color("e5584a"), "ring_cream": Color("fff3e2"), "duck": Color("ffd24a"), "beak": Color("ff9a3d"),
		"pole": Color("b4875a"), "flag": Color("2f9ee8")},
}

## Where a dozing pip's pieces go, in the upper body's space (to_holder turns them into the
## pack's): the mask over the eyes on the face side, a plug into each ear, the pillow under the
## head's lower back, as the head rests on it. The mask and plugs fly round the head's side
## (ARC metres out) rather than through it.
const FACE := Vector3(0.0, 0.54, 0.315)
const MASK_SCALE := Vector3(2.2, 1.8, 0.9)
const EAR := 0.375
const EAR_AT := Vector3(EAR, 0.58, 0.0)
const PILLOW_AT := Vector3(0.0, 0.34, -0.27)
## The pillow is worn small (a charm); asleep it grows to PILLOW_SCALE times that, with a soft
## overshoot (POP, a fraction of the size) on the way, and shrinks back onto the back on waking.
const PILLOW_SCALE := 1.7
const POP := 0.2
const ARC_MASK := 0.3
const ARC_PLUG := 0.25

## A point in the upper body's space as the pack's own space.
static func to_holder(point: Vector3) -> Vector3:
	return (point - ANCHOR) / SCALE

static func wear(look: RefCounted) -> void:
	var back := str(look.outfit.get(Outfit.BACK, ""))
	var id := Outfit.back_ability(back)
	var made := make(id, Outfit.back_level(back))
	if made.is_empty(): return
	var holder: Node3D = made.holder
	look.attach(look.upper_body(), holder)
	var parts: Dictionary = made.parts
	if id == AbilityCatalog.SLEEP and parts.has("pillow"):
		var rest: Dictionary = {}
		for part: String in parts: rest[part] = (parts[part] as Node3D).transform
		look.animate(_sleep.bind(parts, rest))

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
	for part: String in Models.parts(path):
		parts[part] = Models.still(path, part, COLORS[id], holder)
	return {"holder": holder, "parts": parts}

## How far into its sleeping place each piece is, as the pip dozes: one step at
## the idle card rate.
static func _sleep(look: RefCounted, _seconds: float, parts: Dictionary, rest: Dictionary) -> void:
	var weight := 0.0
	if look.spirit.has_method("doze_weight"): weight = look.spirit.call("doze_weight")
	var u := Motion.ease("inout", clampf(weight, 0.0, 1.0))
	_place(parts, rest, "pillow", to_holder(PILLOW_AT), 0.0, Vector3.ONE * PILLOW_SCALE, u, 0.0, POP)
	_place(parts, rest, "eye_mask", to_holder(FACE), 0.0, MASK_SCALE, u, ARC_MASK / SCALE)
	_place_band(parts, rest, u)
	_place(parts, rest, "earplug_left", to_holder(Vector3(-EAR, EAR_AT.y, EAR_AT.z)), -90.0, Vector3.ONE, u, ARC_PLUG / SCALE)
	_place(parts, rest, "earplug_right", to_holder(EAR_AT), 90.0, Vector3.ONE, u, ARC_PLUG / SCALE)

## The mask's strap round the head follows the mask and is drawn only once it is on the face
## (it grows with u from nothing), so nothing head-sized hangs on the back while awake.
static func _place_band(parts: Dictionary, rest: Dictionary, u: float) -> void:
	if not parts.has("mask_band") or not parts.has("eye_mask"): return
	var band: Node3D = parts["mask_band"]
	band.visible = u > 0.05
	var mask: Transform3D = (parts["eye_mask"] as Node3D).transform
	band.transform = Transform3D(mask.basis * Basis.from_scale(Vector3.ONE * u), mask.origin)

## One piece `u` of the way from where it hangs to `target` (turned `turn`
## degrees about z there, scaled), arcing `arc` metres out beside the head on the way.
static func _place(parts: Dictionary, rest: Dictionary, part: String, target: Vector3, turn: float, scale: Vector3, u: float, arc: float, pop := 0.0) -> void:
	if not parts.has(part): return
	var node: Node3D = parts[part]
	var from: Transform3D = rest[part]
	var bulge := sin(PI * u)
	var side := signf(from.origin.x) if absf(from.origin.x) > 0.001 else 1.0
	var at := from.origin.lerp(target, u) + Vector3(side * arc * bulge, arc * 0.4 * bulge, -arc * bulge * (1.0 if part.begins_with("earplug") else 0.0))
	node.transform = Transform3D(from.basis * Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(turn) * u)) * Basis.from_scale(Vector3.ONE.lerp(scale, u) * (1.0 + pop * bulge)), at)
