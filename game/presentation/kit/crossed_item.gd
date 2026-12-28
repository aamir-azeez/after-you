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
## under the tree root, beside the world and never in it (a picture's item sits at
## the origin of its own world; level scans must not see it), and go when the node
## the first request names (the terrain) leaves the tree. A style the item kit does not draw, or none at all, shows FALLBACK
## (a parcel), so a sign is never blank.
##
## Everything sits inside the bubble's content square (the icon pill,
## kit/label_bubble.gd PILL_HEIGHT), never its rounded outer body: the ring and
## its slash end at RING_OUTER of the half width, the item fills at most
## CONTENT of it, so the corners' radius never clips the strike.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const CarriedItemKit = preload("res://presentation/kit/pieces/carried_item.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
## Texture size (px) and how much of it the ring's outer edge reaches (of the half width).
const SIZE := 256
const RING_OUTER := 0.86
const RING_WIDTH := 0.075
## The longest side of the item, of the ring's inner diameter.
const CONTENT := 0.86
const STRIKE := Color("b9473d")
const HALO := Color("fff6e2")
## The goal tokens' own angle is kept when its silhouette is at least this wide (of its length);
## a thinner one is looked at from the best of these tilts (degrees) and yaw steps (saved in TURNS),
## and one thinner than ROLL_BELOW is turned so its long side lies across the picture.
const USUAL_FILL := 0.55
const ROLL_BELOW := 0.45
const TILTS := [20.0, 45.0, 70.0, 90.0]
const YAW_STEP := 15
const FALLBACK := "parcel"
## The best turn {tilt, yaw} of each style whose usual angle is too thin, worked out ahead: the search
## is 96 looks at every point of the model. test_hands_full.gd names what to write here for a new one.
const TURNS := {"raft": {"tilt": 45.0, "yaw": 90.0}, "winch_handle": {"tilt": 20.0, "yaw": 60.0}, "lens": {"tilt": 20.0, "yaw": 0.0}}
## Redraws after the first, and the frames between them.
const REDRAWS := 3
const REDRAW_GAP := 4
## The icon is a full colour picture: the pill's material must not tint it.
const TINT := Color.WHITE

## Style -> its ViewportTexture.
var _textures: Dictionary = {}
## Style -> its _framed view, kept for the session: a model is measured once, not once a stage.
static var _views: Dictionary = {}

## The crossed picture of `style` (an item style of kit/pieces/carried_item.gd), made
## on first ask under `host`, the same texture after.
func texture(host: Node3D, style: String) -> Texture2D:
	var key := style if style in CarriedItemKit.STYLES else FALLBACK
	var found: Texture2D = _textures.get(key)
	if found != null: return found
	var view := _view(key)
	# Beside the world, never in it: a picture's item sits at the origin of its own
	# world and would otherwise be a node of the level (clipping and fingerprints scan it).
	var tree := Engine.get_main_loop() as SceneTree
	LazyScripts.add_later(tree.root, view)
	host.tree_exited.connect(view.queue_free, CONNECT_ONE_SHOT)
	_redraw(view)
	_textures[key] = view.get_texture()
	return _textures[key]

## How many pictures are composed (tests).
func count() -> int:
	return _textures.size()

## The first draw can land before the item's materials are ready (shaders
## compile on first use), leaving only the strike: draw again a few frames on,
## three times, once per style, then never. Static: the builder's level may go mid-wait.
static func _redraw(view: SubViewport) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for _round in range(REDRAWS):
		for _frame in range(REDRAW_GAP): await tree.process_frame
		if not is_instance_valid(view) or not view.is_inside_tree(): return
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
	camera.size = float(seen.span) / (CONTENT * (RING_OUTER - RING_WIDTH * 2.0))
	camera.position = Vector3(seen.centre.x, seen.centre.y, 3.0)
	view.add_child(camera)
	camera.current = true
	view.add_child(Strike.new())
	return view

## The item built under `holder`, turned to the view that shows its widest
## silhouette (see _best_view); {centre: Vector2, span: float}, the middle and
## the longest reach of what the camera sees (m). Every item is framed by that
## reach, so each one's longest side fills the ring's inner area alike.
func _place_item(style: String, holder: Node3D) -> Dictionary:
	if style == "seed":
		Parts.sphere(0.035, Parts.GOLD, Vector3(0, 0.035, 0), holder)
		return {"centre": Vector2(0, 0.035), "span": 0.07}
	var item: RefCounted = CarriedItemKit.build(style, Vector3.ZERO, holder, {"id": "crossed-" + style})
	# A picture is no thing standing in the world: out of the contact shadow pass, which would bake it away.
	item.root.remove_from_group(ContactShadows.GROUP)
	if not _views.has(style): _views[style] = _framed(_points(item.root), style)
	var view: Dictionary = _views[style]
	item.root.basis = view.basis
	return {"centre": view.centre, "span": view.span}

## Every vertex of the item's meshes, in the root's space with the root unturned.
static func _points(root: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for mesh: Node in root.find_children("*", "MeshInstance3D", true, false):
		var shape: Mesh = (mesh as MeshInstance3D).mesh
		if shape == null: continue
		var chain := Transform3D.IDENTITY
		var walk: Node = mesh
		while walk != root:
			chain = (walk as Node3D).transform * chain
			walk = walk.get_parent()
		for point: Vector3 in shape.get_faces(): points.append(chain * point)
	if points.is_empty(): points = PackedVector3Array([Vector3(-0.1, -0.1, 0), Vector3(0.1, 0.1, 0)])
	return points

## How `style` is seen: the icon angle the goal tokens use when it already reads
## well, else its angle in TURNS; a thin one is then rolled so its long side lies
## across the picture. {basis, centre, span}: span is the longest reach on screen.
static func _framed(points: PackedVector3Array, style: String) -> Dictionary:
	var turn := CarriedItemKit.icon_basis(style)
	if TURNS.has(style): turn = _turned(float(TURNS[style].tilt), float(TURNS[style].yaw))
	return _rolled(points, turn, _measure(points, turn))

static func _turned(tilt: float, yaw: float) -> Basis:
	return Basis(Vector3.RIGHT, -deg_to_rad(tilt)) * Basis(Vector3.UP, deg_to_rad(yaw))

## The search behind TURNS: {} when the usual angle of `points` already reads well,
## else the {tilt, yaw} with the widest silhouette. For the test; nothing in the game runs it.
static func best_turn(points: PackedVector3Array, usual: Basis) -> Dictionary:
	var best := float(_measure(points, usual).fill)
	if best >= USUAL_FILL: return {}
	var found := {}
	for tilt: float in TILTS:
		for yaw in range(0, 360, YAW_STEP):
			var fill := float(_measure(points, _turned(tilt, float(yaw))).fill)
			if fill > best + 0.02:
				best = fill
				found = {"tilt": tilt, "yaw": float(yaw)}
	return found

static func _rolled(points: PackedVector3Array, turn: Basis, measured: Dictionary) -> Dictionary:
	if float(measured.fill) < ROLL_BELOW:
		turn = Basis(Vector3.BACK, float(measured.angle)) * turn
		measured = _measure(points, turn)
	return {"basis": turn, "centre": measured.centre, "span": measured.span}

## On screen under `turn`: the longest reach `span` along `angle`, the width
## across it as a share of the reach (`fill`), and the middle of it all.
static func _measure(points: PackedVector3Array, turn: Basis) -> Dictionary:
	var flat := PackedVector2Array()
	for point: Vector3 in points:
		var seen := turn * point
		flat.append(Vector2(seen.x, seen.y))
	var span := 0.0
	var angle := 0.0
	for step in range(0, 180, 6):
		var along := Vector2.from_angle(deg_to_rad(float(step)))
		var reach := _reach(flat, along)
		if reach > span:
			span = reach
			angle = -deg_to_rad(float(step))
	var across := _reach(flat, Vector2.from_angle(deg_to_rad(-rad_to_deg(angle) + 90.0)))
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for point: Vector2 in flat:
		low = low.min(point)
		high = high.max(point)
	return {"span": maxf(span, 0.001), "angle": angle, "fill": across / maxf(span, 0.001), "centre": (low + high) * 0.5}

static func _reach(flat: PackedVector2Array, along: Vector2) -> float:
	var low := INF
	var high := -INF
	for point: Vector2 in flat:
		var at := point.dot(along)
		low = minf(low, at)
		high = maxf(high, at)
	return high - low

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
