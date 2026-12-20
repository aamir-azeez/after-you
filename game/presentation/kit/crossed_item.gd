extends RefCounted
## World kit: the crossed-out held item. The one picture that says "you can't
## take this item there": the item a pip carries, drawn as its own sign icon
## (carried_item.gd icon_basis, the angle goal tokens show it at), inside a
## red ring with a slash through it. Every spot that used to show the two hands
## (kit/hands_signs.gd) asks here; nothing else draws a crossed item.
##
##   var icons := CrossedItem.new()
##   bubble.build_icon(terrain, foot, icons.texture(terrain, "pipsport"), 0.0, CrossedItem.TINT)
##
## One offscreen view per item style, drawn once (UPDATE_ONCE) into a texture
## kept by this builder, so a style is composed a single time however many
## signs show it; nothing is redrawn or allocated per frame. The views hang
## under the node the first request names (the terrain), so they go with the
## world. A style the item kit does not draw, or none at all, shows FALLBACK
## (a parcel), so a sign is never blank.
##
## Everything sits inside the bubble's content square (the icon pill,
## kit/label_bubble.gd PILL_HEIGHT), never its rounded outer body: the ring and
## its slash end at RING_OUTER of the half width, the item fills at most
## CONTENT of it, so the corners' radius never clips the strike.
const CarriedItemKit = preload("res://presentation/kit/pieces/carried_item.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
## Texture size (px) and how much of it the ring's outer edge reaches (of the half width).
const SIZE := 256
const RING_OUTER := 0.86
const RING_WIDTH := 0.075
## The longest side of the item, of the ring's inner diameter.
const CONTENT := 0.95
const STRIKE := Color("b9473d")
const HALO := Color("fff6e2")
const FALLBACK := "parcel"
## Redraws after the first, and the frames between them.
const REDRAWS := 3
const REDRAW_GAP := 4
## The icon is a full colour picture: the pill's material must not tint it.
const TINT := Color.WHITE

## Style -> its ViewportTexture.
var _textures: Dictionary = {}

## The crossed picture of `style` (an item style of kit/pieces/carried_item.gd), made
## on first ask under `host`, the same texture after.
func texture(host: Node3D, style: String) -> Texture2D:
	var key := style if style in CarriedItemKit.STYLES else FALLBACK
	var found: Texture2D = _textures.get(key)
	if found != null: return found
	var view := _view(key)
	host.add_child(view)
	_redraw(view)
	_textures[key] = view.get_texture()
	return _textures[key]

## How many pictures are composed (tests).
func count() -> int:
	return _textures.size()

## The first draw can land before the item's materials are ready (shaders
## compile on first use), leaving only the strike: draw again a few frames on,
## three times, once per style, then never.
func _redraw(view: SubViewport) -> void:
	if not view.is_inside_tree(): return
	var tree := view.get_tree()
	for _round in range(REDRAWS):
		for _frame in range(REDRAW_GAP): await tree.process_frame
		if not is_instance_valid(view): return
		view.render_target_update_mode = SubViewport.UPDATE_ONCE

func _view(style: String) -> SubViewport:
	var view := Picture.new()
	view.name = "CrossedItem_" + style
	view.size = Vector2i(SIZE, SIZE)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 0.97, 0.9)
	env.ambient_light_energy = 0.8
	var world := WorldEnvironment.new()
	world.environment = env
	view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -28, 0)
	sun.light_energy = 0.8
	view.add_child(sun)
	var holder := Node3D.new()
	view.add_child(holder)
	var seen := _place_item(style, holder)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = maxf(seen.size.x, seen.size.y) / (CONTENT * (RING_OUTER - RING_WIDTH * 2.0))
	camera.position = Vector3(seen.get_center().x, seen.get_center().y, 3.0)
	view.add_child(camera)
	camera.current = true
	view.add_child(Strike.new())
	return view

## The item built under `holder`, turned to its icon angle; its seen box (m).
func _place_item(style: String, holder: Node3D) -> AABB:
	if style == "seed":
		Parts.sphere(0.035, Parts.GOLD, Vector3(0, 0.035, 0), holder)
		return AABB(Vector3(-0.035, 0, -0.035), Vector3.ONE * 0.07)
	var item: RefCounted = CarriedItemKit.build(style, Vector3.ZERO, holder, {"id": "crossed-" + style})
	# A picture is no thing standing in the world: out of the contact shadow pass, which would bake it away.
	item.root.remove_from_group(ContactShadows.GROUP)
	item.root.basis = CarriedItemKit.icon_basis(style)
	var union := AABB()
	var first := true
	for mesh: Node in item.root.find_children("*", "MeshInstance3D", true, false):
		var shape: Mesh = (mesh as MeshInstance3D).mesh
		if shape == null: continue
		var placed: Transform3D = item.root.transform
		var walk: Node = mesh
		var chain := Transform3D.IDENTITY
		while walk != item.root:
			chain = (walk as Node3D).transform * chain
			walk = walk.get_parent()
		var box: AABB = (placed * chain) * shape.get_aabb()
		union = box if first else union.merge(box)
		first = false
	return union if not first else AABB(Vector3(-0.1, -0.1, -0.1), Vector3.ONE * 0.2)

## The offscreen view. Its script keeps what is under it out of a world's static batch
## (kit/static_batch.gd folds only unscripted leaves), which would take the item's boxes.
class Picture extends SubViewport:
	pass

## The red ring and its slash, drawn over the item inside the same view.
class Strike extends Control:
	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var half := float(SIZE) * 0.5
		var width := float(SIZE) * RING_WIDTH
		var radius := half * RING_OUTER - width * 0.5
		var centre := Vector2(half, half)
		var reach := radius * 0.7071
		# The slash has a cream halo, so it reads over the item; the ring needs none.
		var from := centre + Vector2(-reach, -reach)
		var to := centre + Vector2(reach, reach)
		draw_line(from, to, HALO, width * 1.45, true)
		draw_arc(centre, radius, 0.0, TAU, 96, STRIKE, width, true)
		draw_line(from, to, STRIKE, width, true)
