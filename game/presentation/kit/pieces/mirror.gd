extends RefCounted
## What holds a mirror up, by style (content/dressing/prop_styles.gd
## "mirror"). The glass always sits on the ray and turns
## about y on its holder: the world turns the pivot node `build()` returns.
##   post: the original grey post and framed glass (light_world.gd draws it).
##   glass_fork: the Conservatory's greenhouse mirror, an arched glass in a fork on a painted
##       stand (models/light_posts.py), its shaft stretched to any ray height.
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Models = preload("res://presentation/kit/models.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const LightPosts = preload("res://presentation/kit/pieces/light_posts.gd")
const STYLES := ["post", "glass_fork"]
## style -> [stand part, turning part].
const PARTS := {"glass_fork": ["glass_foot", "glass_face"]}
## How far under the glass's middle a stretching stand's shaft ends, inside its collar (m).
const COLLAR_DROP := 0.43
const FORK_COLORS := {"frame": Color("6f9a8e"), "brass": Parts.BRASS, "shine": Color("f4fbff"), "mirror": {"color": GLASS, "glow": Color("7eadc3"), "energy": 0.25}}
## Where the hand wheel's hub sits over the spot (m): in front of the post, at hand height.
const HAND_AT := Vector3(0, 0.44, 0.10)
const GLASS := Color("acd6e7")

## Whether `style` is a modelled holder (not the original post).
static func modelled(style: String) -> bool:
	return PARTS.has(style)

## The holder of `style` at `at` (its floor point) under `parent`, the glass on a
## pivot node at the ray height `beam` over the floor `base` m up. Returns the pivot.
## `tint` colours a stretching stand's slots (a remembered mirror fades).
static func build(style: String, at: Vector3, base: float, parent: Node3D, beam: float, tint: Callable) -> Node3D:
	var parts: Array = PARTS[style]
	var pivot := Node3D.new()
	pivot.name = "MirrorOrientation"
	pivot.position = at + Vector3(0, beam, 0)
	var colors := {}
	for slot: String in FORK_COLORS:
		var value: Variant = FORK_COLORS[slot]
		if value is Color: colors[slot] = tint.call(value)
		elif tint.call(value.color) == value.color: colors[slot] = value
		else: colors[slot] = tint.call(value.color)
	var foot := at + Vector3(0, base, 0)
	var stand := Models.still(LightPosts.MODEL, parts[0], colors, parent, false)
	stand.position = foot
	LightPosts.stands(stand)
	Models.still(LightPosts.MODEL, "glass_boss", colors, parent, false).position = foot + Vector3(0, HAND_AT.y, 0)
	LightPosts.shaft(at, base + 0.12, beam - COLLAR_DROP, {"post": colors.frame}, parent)
	ContactShadows.post(parent, foot, LightPosts.SHADOW_RADIUS, beam - base)
	Models.still(LightPosts.MODEL, "glass_collar", colors, parent, false).position = at + Vector3(0, beam, 0)
	parent.add_child(pivot)
	Models.still(LightPosts.MODEL, parts[1], colors, pivot, false)
	# A remembered (tinted) mirror's glass casts nothing.
	if tint.call(Color.WHITE) == Color.WHITE: ContactShadows.raised(pivot)
	return pivot
