extends RefCounted
## The light puzzle's fixtures, modelled in Blender (tools/blender/models/light_posts.py):
## a lantern that gives light and a lens eye that receives it, each on the same turned
## post. A beam's height differs by level, so the post is a foot on the floor, a shaft
## stretched to fit and a head on the beam. The Conservatory's mirror stands on the same
## shaft (kit/pieces/mirror.gd).
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Models = preload("res://presentation/kit/models.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const MODEL := "res://assets/models/light_posts.glb"
## The shaft starts inside the foot and ends inside the head, this far under the beam (m).
const FOOT_TOP := 0.17
const HEAD_DROP := 0.24
## The round foot of the sun's shadow under a fixture's post (m).
const SHADOW_RADIUS := 0.08
const COLORS := {"base": Color("5f4a38"), "post": Color("8b6a4c"), "brass": Color("a8813f"),
	"shell": Color("6d8a96"), "glint": Color("f4fbff")}
## The feet of what stands about with nothing in the level's data to say so, and how far its post reaches round one (m) unless it
## says so itself (stands()): a walk in a scene goes round it (island_world.gd walk_blocks()).
const STANDS := &"stands_about"
const REACH := 0.06
const REACHES := &"stands_reach"
## A post of a gate too narrow to swerve in: the way to the gate's other post (its own space, m).
const GAP := &"stands_gap"
## Unlit: warm glass that will shine, and a dark lens that will catch.
const BULB := Color("efe3bd")
const LENS := Color("33506e")

## `foot` stands about from now on, `gap` from the other post of its narrow gate when it has one.
static func stands(foot: Node3D, reach := REACH, gap := Vector3.ZERO) -> void:
	foot.add_to_group(STANDS)
	foot.set_meta(REACHES, reach)
	if gap != Vector3.ZERO: foot.set_meta(GAP, gap)

## `shaft` 1 m part of MODEL stretched from `low` to `high` over `at`'s spot.
static func shaft(at: Vector3, low: float, high: float, colors: Dictionary, parent: Node3D) -> void:
	var node := Models.still(MODEL, "post_shaft", colors, parent, false)
	node.position = Vector3(at.x, low, at.z)
	node.scale.y = maxf(high - low, 0.01)

## A light at `at` on a floor `base` up, its beam `axis` up: returns the glass that
## lights. `tint` colours every slot (a remembered fixture fades).
static func source(at: Vector3, base: float, axis: float, parent: Node3D, tint: Callable) -> MeshInstance3D:
	var colors := _post(at, base, axis, parent, tint)
	var head := Vector3(at.x, axis, at.z)
	var lantern := Models.still(MODEL, "lantern", colors, parent, false)
	lantern.position = head
	lantern.name = "HarbourEmitter"
	return Models.leaf(MODEL, "lantern_lens", {"glass": tint.call(BULB)}, parent, head)

## A receiver, the same: returns the lens that lights.
static func receiver(at: Vector3, base: float, axis: float, parent: Node3D, tint: Callable) -> MeshInstance3D:
	var colors := _post(at, base, axis, parent, tint)
	var head := Vector3(at.x, axis, at.z)
	Models.still(MODEL, "eye", colors, parent, false).position = head
	var lens := Models.leaf(MODEL, "eye_lens", {"lens": tint.call(LENS)}, parent, head)
	lens.name = "BridgeReceiver"
	return lens

static func _post(at: Vector3, base: float, axis: float, parent: Node3D, tint: Callable) -> Dictionary:
	var colors := {}
	for slot: String in COLORS: colors[slot] = tint.call(COLORS[slot])
	var foot := Models.still(MODEL, "post_foot", colors, parent, false)
	foot.position = Vector3(at.x, base, at.z)
	stands(foot)
	shaft(at, base + FOOT_TOP, axis - HEAD_DROP, colors, parent)
	ContactShadows.post(parent, at + Vector3(0, base, 0), SHADOW_RADIUS, axis - base)
	return colors
