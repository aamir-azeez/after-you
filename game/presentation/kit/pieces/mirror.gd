extends RefCounted
## What holds a Lighthouse mirror up, by style (content/dressing/prop_styles.gd
## "mirror"). The glass always sits on the ray, `AXIS` over its floor, and turns
## about y on its holder: the world turns the pivot node `build()` returns.
##   post: the original grey post and framed glass (lighthouse_world.gd draws it).
##   wood_frame: two posts on a stone footing, the frame hung between two bars.
##   stone_pillar: a round pillar behind the spot, a brass arm curling to the
##       spindle under a round brass mirror.
##   tripod: three wooden legs to a brass head, a round mirror on its swivel.
## Models from models/lighthouse_holders.py (a stand that never turns and a
## mirror part that does); every slot takes its colour from COLORS here.
const Models = preload("res://presentation/kit/models.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const MODEL := "res://assets/models/lighthouse_holders.glb"
## The ray height (m) the models are built for (journey_world.gd _beam_height).
const AXIS := 2.4
const STYLES := ["post", "wood_frame", "stone_pillar", "tripod"]
## style -> [stand part, turning part].
const PARTS := {"wood_frame": ["a_stand", "a_mirror"], "stone_pillar": ["b_pillar", "b_mirror"], "tripod": ["c_tripod", "c_mirror"]}
const GLASS := Color("acd6e7")
const COLORS := {
	"stone": Color("b3b9b0"), "stone_dark": Color("8f968f"), "wood": Parts.TIMBER, "frame": Parts.TIMBER_LIGHT,
	"iron": Parts.IRON, "iron_light": Parts.IRON_LIGHT, "brass": Parts.BRASS,
	"glass": {"color": GLASS, "glow": Color("7eadc3"), "energy": 0.25},
}
## How far a holder reaches from its spot on the floor (m), for the props check.
const REACH := {"wood_frame": 0.8, "stone_pillar": 0.62, "tripod": 1.0}

## Whether `style` is a modelled holder (not the original post).
static func modelled(style: String) -> bool:
	return PARTS.has(style)

## The holder of `style` at `at` (its floor point) under `parent`, the glass on a
## pivot node at the ray height over the floor `base` m up. Returns the pivot.
static func build(style: String, at: Vector3, base: float, parent: Node3D) -> Node3D:
	var parts: Array = PARTS[style]
	Models.still(MODEL, parts[0], COLORS, parent).position = at + Vector3(0, base, 0)
	var pivot := Node3D.new()
	pivot.name = "MirrorOrientation"
	pivot.position = at + Vector3(0, AXIS, 0)
	parent.add_child(pivot)
	Models.still(MODEL, parts[1], COLORS, pivot, false)
	return pivot
