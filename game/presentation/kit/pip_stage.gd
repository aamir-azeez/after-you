extends RefCounted
## The little studio a lone pip is drawn in, shared by the live preview
## (kit/spirit_preview.gd) and the still snapshots (kit/pip_snapshots.gd), so a
## still pip looks exactly like a live one at rest: a warm ambient light, one
## sun, a narrow camera on a three-quarter view, and the real SpiritVisual
## without its ground ring or shadow. An item reaching past the pip's outline (kit/wear_fit.gd reach)
## pulls the camera back a little so it stays in frame; a wide one ("wide")
## pulls it back further and moves it toward the side the item hangs on; a hat
## that raises the leaf pulls it back by how far it raises it.
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
const Outfit = preload("res://services/outfit.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")
const WearFit = preload("res://presentation/kit/wear_fit.gd")

const Look = preload("res://presentation/spirit_look.gd")
## The face every pip rests in, and the one a pip wears on a win (a result,
## a placing, a prize): every celebrating surface passes CELEBRATE, so the
## look is set here and nowhere else.
const REST_FACE := Look.NORMAL
const CELEBRATE := Look.PROUD

const CAMERA_AT := Vector3(0.0, 0.66, 2.45)
const LOOK_AT := Vector3(0.0, 0.53, 0.0)
const FOV := 24.0
## Home's small pips (the avatar, the Wardrobe row icon) look 12% wider than their base view, so a whole head and hat show (owner, 2026-12-15).
const ZOOM_OUT := 1.12
## The head view (a fixed_fov of exactly HEAD_FOV): the camera looks at the head and what sits on it, close, for the
## Wardrobe's Hat and Leaf tiles, so the item reads big. The pip keeps its size and a wide item may clip.
const HEAD_FOV := 17.0
const HEAD_AT := Vector3(0.0, 0.72, 0.0)
## With a tall item: how much farther the camera stands, and how much higher
## it looks.
## An item reaching more than this (metres) past the pip's outline pulls the views back.
const REACH_MIN := 0.01
const REACH_PULL := 1.15
const REACH_LIFT := 0.04
## With a wide item: how much farther the camera stands, and how far it moves
## toward the item's side (+x: the view turns the pip's right side away).
const WIDE_PULL := 1.25
const WIDE_PAN := 0.05
## With a low item (a foot ring): how much farther the camera stands, and how
## much lower it looks, so the ring round the feet stays in frame.
const LOW_PULL := 1.35
const LOW_DROP := 0.12
## With a hat that raises the leaf (kit/wear_fit.gd lift_for, metres): the camera
## stands this much farther per metre raised and looks up half of it, so the
## raised leaf's top stays in frame and the feet stay where they were.
const RISE_PULL := 1.05
const RISE_LIFT := 0.5
## With the record player beside the pip (kit/record_player.gd): how much farther
## the camera stands, and how far it moves toward the player's side.
const PLAYER_PULL := 1.22
const PLAYER_PAN := 0.17

## Lights `view` and adds `pip` and a camera framed for `outfit`; returns the
## camera.
static func build(view: SubViewport, pip: Node3D, outfit: Dictionary) -> Camera3D:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var world := WorldEnvironment.new()
	world.environment = environment
	view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffeedd")
	sun.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(28.0), 0.0)
	view.add_child(sun)
	light(view)
	view.add_child(pip)
	var camera := Camera3D.new()
	camera.fov = FOV
	view.add_child(camera)
	var place: Variant = pip.get("place")
	frame(camera, outfit, place if place is StringName else PipOutfit.STUDIO)
	camera.current = true
	return camera

## The studio's light in `view`: its warm sun, or `flat` with no shade at all (a sticker).
static func light(view: SubViewport, flat := false) -> void:
	for child: Node in view.get_children():
		if child is DirectionalLight3D: child.light_energy = 0.0 if flat else 0.8
		elif child is WorldEnvironment:
			child.environment.ambient_light_color = Color.WHITE if flat else Color("ffe6c8")
			child.environment.ambient_light_energy = 1.0 if flat else 0.42

## A pip for the studio, in `color`, wearing `outfit`, drawn for `place`
## (pip_outfit.gd PLACES: a picture of a pip unless a room, result or
## Wardrobe page says otherwise).
static func pip(color: Color, outfit: Dictionary, place: StringName = PipOutfit.STUDIO, face: StringName = REST_FACE) -> SpiritVisual:
	var made := SpiritVisual.new(color)
	made.use_fine_meshes()
	made.ground_ring.visible = false
	made.ground_shadow.visible = false
	made.set_expression_role("a")
	made.set_place(place)
	made.wear(outfit)
	if face != REST_FACE: made.set_expression(face, true)
	return made

## Points the camera at the pip, pulled back for an outfit reaching past the
## pip's outline or a wide one, or one
## with a low item drawn in `place` (as the
## pip wears it: cleaned, so an item it can't wear never moves the camera).
static func frame(camera: Camera3D, outfit: Dictionary, place: StringName = PipOutfit.STUDIO, record_player := false, fixed_fov := 0.0) -> void:
	# A fixed view (Home's small pips) ignores the outfit: the pip keeps its size and a worn item may clip.
	camera.fov = fixed_fov if fixed_fov > 0.0 else FOV
	if is_equal_approx(fixed_fov, HEAD_FOV):
		camera.look_at_from_position(HEAD_AT + (CAMERA_AT - LOOK_AT) * 1.3, HEAD_AT)
		return
	if fixed_fov > 0.0:
		camera.look_at_from_position(CAMERA_AT, LOOK_AT)
		return
	var worn := Outfit.from(outfit)
	var wide := Outfit.wide(worn)
	var reaching := false
	for id: String in Outfit.items(worn):
		if WearFit.reach(id) > REACH_MIN: reaching = true
	var low := Outfit.low(worn, place)
	var rise := WearFit.lift_for(str(worn.hat)) if worn.has("hat") else 0.0
	if not wide and not reaching and not low and rise <= 0.0 and not record_player:
		camera.look_at_from_position(CAMERA_AT, LOOK_AT)
		return
	var target := LOOK_AT + Vector3(WIDE_PAN if wide else 0.0, REACH_LIFT if wide or reaching else 0.0, 0)
	var pull := WIDE_PULL if wide else (REACH_PULL if reaching else 1.0)
	if record_player:
		target.x += PLAYER_PAN
		pull = maxf(pull, PLAYER_PULL)
	target.y += rise * RISE_LIFT
	pull += rise * RISE_PULL
	if low:
		target.y -= LOW_DROP
		pull = maxf(pull, LOW_PULL)
	camera.look_at_from_position(target + (CAMERA_AT - LOOK_AT) * pull, target)
