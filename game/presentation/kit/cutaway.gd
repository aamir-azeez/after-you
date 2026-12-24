extends RefCounted
## World kit: the cutaway that fades a raised floor while a spirit is under it.
## Raised floors are Node3D roots carrying a "bounds" rect_cm meta, positioned
## at their height. Fading never changes movement, only how the floor is drawn.

const Primitives = preload("res://presentation/kit/primitives.gd")
const FADED_ALPHA := 0.10
## A mesh a world marks with this meta stays solid while its floor fades,
## like the beams of the Conservatory's balcony on posts, so a faded deck
## keeps its timber and never reads as a box.
const KEEP := "cutaway_keep"
## A mesh a world marks with this meta hides while its floor fades instead
## (a floor's baked shade, kit/contact_shadows.gd), so it never hangs over a
## see-through floor.
const HIDE := "cutaway_hide"
## How see-through a faded mesh was before, when it was.
const CLEAR := "cutaway_clear"
## covers(): a pip's middle over its feet, how deep a floor is drawn (metres) and half a pip's width (cm).
const CHEST := 0.4
const SLAB := 0.5
const PIP_WIDE := 40.0

## Fades (or restores) every mesh under node. Shared scenery materials are
## copied first, so fading one floor never fades the same prop elsewhere.
static func set_faded(node: Node, faded: bool) -> void:
	if hides(node, faded): return
	if node is MeshInstance3D and node.material_override is StandardMaterial3D:
		if not fade_mesh(node, faded): return
	for child: Node in node.get_children(): set_faded(child, faded)

## Hides (or shows) node when it is marked HIDE; false for any other node.
static func hides(node: Node, faded: bool) -> bool:
	if not node is GeometryInstance3D or not node.has_meta(HIDE): return false
	(node as GeometryInstance3D).visible = not faded
	return true

## Fades one mesh. Returns false when it already shows that state, in which
## case its subtree is already in that state too.
static func fade_mesh(node: MeshInstance3D, faded: bool) -> bool:
	if node.get_meta(KEEP, false): return true
	if node.get_meta("cutaway", false) == faded: return false
	# Only a faded mesh carries the mark: a restored one is a plain leaf again,
	# which the scenery fold takes (kit/static_batch.gd refuses any metadata).
	if faded: node.set_meta("cutaway", true)
	else: node.remove_meta("cutaway")
	var mat := Primitives.own_material(node)
	# Glass and bubbles are see-through to begin with, and come back that way.
	if faded and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: node.set_meta(CLEAR, mat.albedo_color.a)
	var clear := float(node.get_meta(CLEAR, 1.0))
	if not faded and node.has_meta(CLEAR): node.remove_meta(CLEAR)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if faded or clear < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.albedo_color.a = minf(FADED_ALPHA, clear) if faded else clear
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if faded else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return true

## A player stands under this raised floor's span.
static func below_raised(raised: Node3D, player: Dictionary) -> bool:
	var bounds: Array = raised.get_meta("bounds")
	return float(player.height)/100.0 < raised.position.y-0.5 and int(player.x) >= int(bounds[0])-200 and int(player.x) <= int(bounds[2])+100

## The player is behind this raised floor as the camera sees it: under it, with the line from the pip towards the
## camera (`toward`, the floor's space) passing through the floor's slab, or close by its edge.
static func covers(raised: Node3D, player: Dictionary, toward: Vector3) -> bool:
	var bounds: Array = raised.get_meta("bounds")
	var chest := float(player.height) / 100.0 + CHEST
	var floor_rect := Rect2(float(bounds[0]), float(bounds[1]), float(bounds[2]) - float(bounds[0]), float(bounds[3]) - float(bounds[1])).grow(PIP_WIDE)
	if float(player.height) / 100.0 >= raised.position.y - 0.5 or toward.y <= 0.0: return false
	for level: float in [raised.position.y, raised.position.y - SLAB * 0.5, raised.position.y - SLAB]:
		var along := maxf(0.0, level - chest) / toward.y
		if floor_rect.has_point(Vector2(float(player.x) + toward.x * along * 100.0, float(player.z) + toward.z * along * 100.0)): return true
	return false

## During the shared celebration both spirits stay visible: fade the floor if
## either one is under it.
static func anyone_below(raised: Node3D, state: Dictionary) -> bool:
	for player: Dictionary in state.players.values():
		if below_raised(raised, player): return true
	return false
