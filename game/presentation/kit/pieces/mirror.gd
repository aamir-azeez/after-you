extends RefCounted
## What holds a Lighthouse mirror up, by style (content/dressing/prop_styles.gd
## "mirror"). The glass always sits on the ray, `AXIS` over its floor, and turns
## about y on its holder: the world turns the pivot node `build()` returns.
##   post: the original grey post and framed glass (light_world.gd draws it).
##   glass_fork: the Conservatory's greenhouse mirror, an arched glass in a fork on a painted
##       stand (models/light_posts.py), its shaft stretched to any ray height.
##   keep_stand: a slim timber post on a small stone footing, the round brass mirror in a fork
##       on its collar and a brass hand wheel on the post's front (models/lighthouse_stands.py:
##       a stand that never turns and a mirror part that does); every slot takes its colour from COLORS here.
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Models = preload("res://presentation/kit/models.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const LightPosts = preload("res://presentation/kit/pieces/light_posts.gd")
const MODEL := "res://assets/models/lighthouse_stands.glb"
## The ray height (m) the models are built for (a level's dressing "beam_height", journey_world.gd _beam_height).
const AXIS := 1.2
const STYLES := ["post", "keep_stand", "glass_fork"]
## style -> [stand part, turning part].
const PARTS := {"keep_stand": ["mirror_stand", "mirror_face"], "glass_fork": ["glass_foot", "glass_face"]}
## How far under the glass's middle a stretching stand's shaft ends, inside its collar (m).
const COLLAR_DROP := 0.43
const FORK_COLORS := {"frame": Color("6f9a8e"), "brass": Parts.BRASS, "shine": Color("f4fbff"), "mirror": {"color": GLASS, "glow": Color("7eadc3"), "energy": 0.25}}
## The hand wheel part of a style that has its own (it turns about z with the mirror: journey_world.gd).
const HAND := {"keep_stand": "mirror_hand"}
## Where the hand wheel's hub sits over the spot (m): in front of the post, at hand height.
const HAND_AT := Vector3(0, 0.44, 0.10)
const GLASS := Color("acd6e7")
const COLORS := {
	"stone": Color("b3b9b0"), "stone_dark": Color("8f968f"), "wood": Parts.TIMBER, "frame": Parts.TIMBER_LIGHT,
	"iron": Parts.IRON, "iron_light": Parts.IRON_LIGHT, "brass": Parts.BRASS, "grip": Parts.CREAM,
	"glass": {"color": GLASS, "glow": Color("7eadc3"), "energy": 0.25},
}

## Whether `style` is a modelled holder (not the original post).
static func modelled(style: String) -> bool:
	return PARTS.has(style)

## Whether `style`'s stand fits any ray height.
static func stretches(style: String) -> bool:
	return style == "glass_fork"

## Whether a mirror of `style` is drawn as its model (or, with `hand`, with the model's own hand wheel) on a ray at
## `beam_height`: a stand that does not stretch is built for AXIS. The one place that check lives (light_world.gd, journey_world.gd).
static func held(style: String, beam_height: float, hand := false) -> bool:
	if hand: return has_hand(style) and is_equal_approx(beam_height, AXIS)
	return modelled(style) and (stretches(style) or is_equal_approx(beam_height, AXIS))

## The holder of `style` at `at` (its floor point) under `parent`, the glass on a
## pivot node at the ray height `beam` over the floor `base` m up. Returns the pivot.
## `tint` colours a stretching stand's slots (a remembered mirror fades).
static func build(style: String, at: Vector3, base: float, parent: Node3D, beam: float, tint: Callable) -> Node3D:
	var parts: Array = PARTS[style]
	var pivot := Node3D.new()
	pivot.name = "MirrorOrientation"
	pivot.position = at + Vector3(0, beam, 0)
	if not stretches(style):
		var stand := Node3D.new()
		stand.name = "MirrorStand"
		stand.position = at + Vector3(0, base, 0)
		parent.add_child(stand)
		Models.still(MODEL, parts[0], COLORS, stand)
		ContactShadows.mark(stand)
		parent.add_child(pivot)
		Models.still(MODEL, parts[1], COLORS, pivot, false)
		ContactShadows.raised(pivot)
		return pivot
	var colors := {}
	for slot: String in FORK_COLORS:
		var value: Variant = FORK_COLORS[slot]
		if value is Color: colors[slot] = tint.call(value)
		elif tint.call(value.color) == value.color: colors[slot] = value
		else: colors[slot] = tint.call(value.color)
	var foot := at + Vector3(0, base, 0)
	var stand := Models.still(LightPosts.MODEL, parts[0], colors, parent, false)
	stand.position = foot
	stand.add_to_group(LightPosts.STANDS)
	Models.still(LightPosts.MODEL, "glass_boss", colors, parent, false).position = foot + Vector3(0, HAND_AT.y, 0)
	LightPosts.shaft(at, base + 0.12, beam - COLLAR_DROP, {"post": colors.frame}, parent)
	ContactShadows.post(parent, foot, LightPosts.SHADOW_RADIUS, beam - base)
	Models.still(LightPosts.MODEL, "glass_collar", colors, parent, false).position = at + Vector3(0, beam, 0)
	parent.add_child(pivot)
	Models.still(LightPosts.MODEL, parts[1], colors, pivot, false)
	# A remembered (tinted) mirror's glass casts nothing.
	if tint.call(Color.WHITE) == Color.WHITE: ContactShadows.raised(pivot)
	return pivot

## Whether `style` has its own hand wheel.
static func has_hand(style: String) -> bool:
	return HAND.has(style)

## The hand wheel of `style` under `hand` (the node journey_world turns), in `grip` colour.
static func build_hand(style: String, grip: Color, hand: Node3D) -> void:
	var colors := COLORS.duplicate()
	colors["grip"] = grip
	Models.moving(MODEL, HAND[style], colors, hand, false)
