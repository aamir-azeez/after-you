extends RefCounted
## What holds a Lighthouse mirror up, by style (content/dressing/prop_styles.gd
## "mirror"). The glass always sits on the ray, `AXIS` over its floor, and turns
## about y on its holder: the world turns the pivot node `build()` returns.
##   post: the original grey post and framed glass (lighthouse_world.gd draws it).
##   wood_frame: two posts on a stone footing, the frame hung between two bars.
##   stone_pillar: a round pillar behind the spot, a brass arm curling to the
##       spindle under a round brass mirror.
##   tripod: three wooden legs to a brass head, a round mirror on its swivel.
##   keep_stand: a slim timber post on a stone footing, the round brass mirror in a fork
##       on its collar and a hand wheel on the post's front (models/lighthouse_stands.py).
## Models from models/lighthouse_holders.py (a stand that never turns and a
## mirror part that does); every slot takes its colour from COLORS here.
const Models = preload("res://presentation/kit/models.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const MODEL := "res://assets/models/lighthouse_holders.glb"
## The ray height (m) the models are built for (a level's dressing "beam_height", journey_world.gd _beam_height).
const AXIS := 1.2
const STYLES := ["post", "wood_frame", "stone_pillar", "tripod", "keep_stand"]
const STANDS := "res://assets/models/lighthouse_stands.glb"
## style -> [stand part, turning part].
const PARTS := {"wood_frame": ["a_stand", "a_mirror"], "stone_pillar": ["b_pillar", "b_mirror"], "tripod": ["c_tripod", "c_mirror"], "keep_stand": ["mirror_stand", "mirror_face"]}
## The model a style's parts come from.
const MODELS := {"keep_stand": STANDS}
## The hand wheel part of a style that has its own (it turns about z with the mirror: journey_world.gd).
const HAND := {"keep_stand": "mirror_hand"}
## Where the hand wheel's hub sits over the spot (m): in front of the post, at hand height.
const HAND_AT := Vector3(0, 0.54, 0.10)
const GLASS := Color("acd6e7")
const COLORS := {
	"stone": Color("b3b9b0"), "stone_dark": Color("8f968f"), "wood": Parts.TIMBER, "frame": Parts.TIMBER_LIGHT,
	"iron": Parts.IRON, "iron_light": Parts.IRON_LIGHT, "brass": Parts.BRASS, "grip": Parts.CREAM,
	"glass": {"color": GLASS, "glow": Color("7eadc3"), "energy": 0.25},
}

## Whether `style` is a modelled holder (not the original post).
static func modelled(style: String) -> bool:
	return PARTS.has(style)

## The holder of `style` at `at` (its floor point) under `parent`, the glass on a
## pivot node at the ray height over the floor `base` m up. Returns the pivot.
static func build(style: String, at: Vector3, base: float, parent: Node3D) -> Node3D:
	var parts: Array = PARTS[style]
	var model: String = MODELS.get(style, MODEL)
	Models.still(model, parts[0], COLORS, parent).position = at + Vector3(0, base, 0)
	var pivot := Node3D.new()
	pivot.name = "MirrorOrientation"
	pivot.position = at + Vector3(0, AXIS, 0)
	parent.add_child(pivot)
	Models.still(model, parts[1], COLORS, pivot, false)
	return pivot

## Whether `style` has its own hand wheel.
static func has_hand(style: String) -> bool:
	return HAND.has(style)

## The hand wheel of `style` under `hand` (the node journey_world turns), in `grip` colour.
static func build_hand(style: String, grip: Color, hand: Node3D) -> void:
	var colors := COLORS.duplicate()
	colors["grip"] = grip
	Models.moving(MODELS[style], HAND[style], colors, hand, false)
