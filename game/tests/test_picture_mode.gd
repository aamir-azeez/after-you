extends SceneTree
## Picture mode (presentation/picture_mode.gd) from a level's pause card and
## from Home: it hides the screen, turns and zooms inside its limits, poses the
## pips, hands one PNG to the share sheet (or says why not) and gives back
## exactly what was there.
const Main = preload("res://main.gd")
const Preview = preload("res://relay_preview.gd")
const Journey = preload("res://services/relay_journey.gd")
const Storage = preload("res://services/local_save.gd")
const PictureMode = preload("res://presentation/picture_mode.gd")
const LandingMark = preload("res://presentation/kit/landing_mark.gd")
const PictureBorder = preload("res://presentation/picture_border.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")

var checks := 0
var failures := 0
var said: Array[String] = []
var shared: Array = []
var paths: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _path(label: String) -> String:
	var path := "user://picture-%s-%s.json" % [label, Crypto.new().generate_random_bytes(8).hex_encode()]
	paths.append(path)
	return path

func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1560, 720)
	root.add_child(viewport)
	_border()
	await _level(viewport)
	await _recording(viewport)
	await _home(viewport)
	viewport.queue_free()
	await process_frame
	for path: String in paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	print("Picture mode: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## The camera's view: everything a picture mode visit must give back.
func _view(world: Node3D) -> Array:
	var camera: Camera3D = world.camera
	return [camera.transform, camera.size, camera.h_offset, camera.v_offset, world.camera_exploration.manual]

func _pips(world: Node3D) -> Array:
	var out: Array = []
	for actor: Node3D in world.actors.values(): out.append([actor.position, actor.pose(), actor.expression_target(), actor.facing.rotation.y, actor.facing_target, actor.ground_ring.visible])
	return out

func _level(viewport: SubViewport) -> void:
	var app := Preview.new()
	app.journey = Journey.new(_path("level"))
	app.settings = {"haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
	viewport.add_child(app)
	app.set_physics_process(false)
	await process_frame
	app._start_play()
	app._physics_process(1.0 / 30.0)
	app._pause()
	await process_frame
	var tick: int = app.sim.tick
	var button := app.overlay.find_child("CardPicture", true, false) as Button
	_check(app.mode == "paused" and button != null, "The pause card has the camera")
	if button == null: return
	var card: Control = button.get_parent().get_parent()
	_check(absf(button.get_global_rect().end.x - card.get_global_rect().end.x) < 1.0, "The camera lines up with the card's right edge")
	var view := _view(app.world)
	var pips := _pips(app.world)
	# As when paused mid jump.
	var disc: MeshInstance3D = LandingMark.on(app.world, Color.WHITE).root
	disc.visible = true
	button.pressed.emit()
	var picture: Node = app.picture
	_check(is_instance_valid(picture) and picture.is_open(), "The camera opens picture mode")
	_check(not app.controls.visible, "Every control is away")
	_check(app.world.camera_exploration.manual, "The level's own pinch stands aside")
	_check(not disc.visible, "The disc under a pip in the air is away")
	_frame_limits(app.world, picture, view)
	await _poses(app.world, picture)
	await _sharing(app, picture)
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(not is_instance_valid(picture) and app.mode == "paused" and app.controls.visible and app.overlay.find_child("CardPicture", true, false) != null, "Android Back returns to the pause card")
	_check(_view(app.world) == view, "The view is exactly as it was")
	_check(disc.visible, "The disc is back")
	_check(_pips(app.world) == pips, "The pips are exactly as they were")
	_check(int(app.sim.tick) == tick and not app.running, "No turn time passed and nothing was played")
	# A card drawn over it (the room moved on) closes it too.
	app._open_picture()
	app._show_ready()
	_check(not app._picture_open() and app.controls.visible, "A new card closes picture mode")
	app._open_picture()
	_check(not app._picture_open(), "It opens from the pause card only")
	app.queue_free()
	await process_frame

## Turning and zooming stop at their limits, and straight on the view never leaves the frame the player had.
func _frame_limits(world: Node3D, picture: Node, view: Array) -> void:
	var camera: Camera3D = world.camera
	var full: float = view[1]
	var screen: Vector2 = camera.get_viewport().get_visible_rect().size
	for step: Array in [[0.0, 9.0], [0.0, 0.01], [9.0, 0.6], [-9.0, 0.6]]:
		picture.yaw = step[0]
		picture.zoom = step[1]
		picture._apply_view()
		_check(absf(picture.yaw) <= PictureMode.MAX_YAW and picture.zoom >= PictureMode.MIN_ZOOM and picture.zoom <= 1.0, "Turn and zoom stay in range")
		_check(camera.size <= full + 0.001, "It never zooms out past the frame the player had")
		if is_zero_approx(picture.yaw):
			var half := Vector2(screen.x / screen.y, 1.0) * 0.5
			var off := Vector2(camera.h_offset - view[2], camera.v_offset - view[3]).abs() + half * camera.size
			_check(off.x <= half.x * full + 0.001 and off.y <= half.y * full + 0.001, "The view stays inside that frame")
	picture.yaw = 0.0
	picture.zoom = PictureMode.START_ZOOM
	picture._apply_view()

func _touch(picture: Node, index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	picture._input_on_world(event)

func _drag(picture: Node, index: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	picture._input_on_world(event)

func _poses(world: Node3D, picture: Node) -> void:
	var pips: Array = picture.pips()
	_check(not pips.is_empty(), "There is a pip to pose")
	var at: Vector2 = world.camera.unproject_position(pips[0].global_position + Vector3(0, PictureMode.PIP_MIDDLE, 0))
	var index: int = picture.pip_at(at)
	_check(index >= 0, "A tap on a pip finds it")
	var seen: Dictionary = {}
	for turn in PictureMode.POSES.size():
		_touch(picture, 0, at, true)
		_touch(picture, 0, at, false)
		var pip: Node3D = pips[index]
		seen[[pip.pose(), pip.expression_target()]] = true
		await process_frame
	_check(seen.size() == PictureMode.POSES.size(), "Each tap gives another pose: %d" % seen.size())
	var turned: float = picture.yaw
	var pose: StringName = pips[index].pose()
	_touch(picture, 0, at, true)
	_drag(picture, 0, at + Vector2(200, 0))
	_touch(picture, 0, at + Vector2(200, 0), false)
	_check(picture.yaw < turned and pips[index].pose() == pose, "A drag turns the view and poses nothing")
	var zoomed: float = picture.zoom
	_touch(picture, 0, Vector2(400, 300), true)
	_touch(picture, 1, Vector2(600, 300), true)
	_drag(picture, 1, Vector2(800, 300))
	_touch(picture, 1, Vector2(800, 300), false)
	_touch(picture, 0, Vector2(400, 300), false)
	_check(picture.zoom < zoomed and pips[index].pose() == pose, "A pinch zooms in and poses nothing")

## The border grows the picture outward: all of the shot stays clear of it.
func _border() -> void:
	for shot: Vector2i in [Vector2i(2400, 1080), Vector2i(1280, 720)]:
		var inner := PictureBorder.picture_rect(shot)
		var framed := PictureBorder.framed_size(shot)
		_check(inner.size == shot and inner.position.x > 0 and inner.position.y > 0 and framed.x > inner.end.x and framed.y > inner.end.y, "The border sits wholly outside the picture: %s %s" % [inner, framed])

## Ready once the card is up (or the shutter is back without one).
func _shoot(picture: Node) -> void:
	picture.shutter.pressed.emit()
	picture.shutter.pressed.emit()
	for _frame in 600:
		if picture.preview != null or not picture.shutter.disabled: return
		await process_frame
	_check(false, "The shutter came back")

## Two taps on Share, then wait until it is ready again.
func _tap_share(picture: Node) -> void:
	var button: Button = picture.share_button
	button.pressed.emit()
	button.pressed.emit()
	for _frame in 600:
		if not button.disabled: return
		await process_frame
	_check(false, "Share came back")

func _back(app: Node) -> void:
	await process_frame
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame

func _stub(picture: Node, answer: Array) -> void:
	picture.cooldown = 0.0
	picture.grab = func() -> Image:
		_check(not picture.ui.visible, "Picture mode's own buttons are not in the picture")
		return Image.create(64, 32, false, Image.FORMAT_RGBA8)
	picture.compose = func(image: Image) -> Image: return image
	picture.share = func(bytes: PackedByteArray, file_name: String, mime: String) -> bool:
		shared.append([bytes.slice(1, 4).get_string_from_ascii(), file_name, mime])
		return answer[0]

func _sharing(app: Node, picture: Node) -> void:
	var usual := OfflineHold.say_default
	OfflineHold.say_default = func(line: String) -> void: said.append(line)
	var answer := [true]
	_stub(picture, answer)
	shared.clear()
	said.clear()
	await _shoot(picture)
	_check(picture.preview != null and picture.share_button.text == PlayerCopy.PICTURE_SHARE and shared.is_empty(), "The shutter shows the picture first and shares nothing")
	await _tap_share(picture)
	_check(shared == [["PNG", PictureMode.FILE_NAME, "image/png"]] and said.is_empty() and picture.preview != null, "Two taps share one PNG: %s %s" % [shared, said])
	# Away and back with the card up (the share sheet does this): it is still there and still works.
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	picture.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	picture.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await process_frame
	_check(is_instance_valid(picture) and picture.preview != null, "The card stays through a trip out of the app")
	answer[0] = false
	await _tap_share(picture)
	_check(said == [PlayerCopy.PICTURE_SHARE_FAILED] and shared.size() == 2, "No share sheet is said: %s" % [said])
	said.clear()
	await _back(app)
	_check(is_instance_valid(picture) and picture.is_open() and picture.preview == null and picture.ui.visible, "Android Back goes from the card to posing")
	picture.grab = func() -> Image: return null
	# One tap: this grab answers at once, so a second press is a second try.
	picture.shutter.pressed.emit()
	await process_frame
	_check(said == [PlayerCopy.PICTURE_FAILED] and picture.preview == null and shared.size() == 2, "A screen that cannot be grabbed is said and nothing is shown")
	OfflineHold.say_default = usual

## A turn with a visit to picture mode in its middle records byte for byte what a plain pause records.
func _recording(viewport: SubViewport) -> void:
	var plain: Array = await _turn(viewport, false)
	var posed: Array = await _turn(viewport, true)
	_check(plain[0] == posed[0] and str(plain[0]).length() > 2, "The recording is byte for byte the same")
	_check(plain[1] == posed[1], "The pips play on from their real pose")

func _turn(viewport: SubViewport, visit: bool) -> Array:
	var app := Preview.new()
	app.journey = Journey.new(_path("turn"))
	app.settings = {"haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
	viewport.add_child(app)
	app.set_physics_process(false)
	await process_frame
	app._start_play()
	app.stick.value = Vector2(1, 0)
	for _tick in 20: app._physics_process(1.0 / 30.0)
	app._pause()
	await process_frame
	if visit:
		app._open_picture()
		var picture: Node = app.picture
		for index in picture.pips().size(): picture.pose_next(index)
		picture.yaw = 0.3
		picture.zoom = 0.5
		picture._apply_view()
		var answer := [true]
		shared.clear()
		_stub(picture, answer)
		await _shoot(picture)
		await _tap_share(picture)
		_check(shared.size() == 1, "The picture was shared mid turn")
		picture.close()
		await process_frame
	var pips := _pips(app.world)
	app._start_play()
	app.stick.value = Vector2(0, 1)
	for _tick in 20: app._physics_process(1.0 / 30.0)
	var recording := JSON.stringify(app.sim.export_recording())
	app.queue_free()
	await process_frame
	return [recording, pips]

func _home(viewport: SubViewport) -> void:
	var app := Main.new()
	app.saves = Storage.new(_path("home"))
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	await process_frame
	app._show_home()
	await process_frame
	var menu: Control = app.home_menu_view
	var button: Button = menu.picture_button
	_check(button.is_visible_in_tree() and button.name == "HomePicture", "Home has the camera")
	var view := _view(app.world)
	var pips := _pips(app.world)
	button.pressed.emit()
	await process_frame
	await process_frame
	var picture: Node = app.picture
	_check(is_instance_valid(picture) and picture.is_open() and not menu.is_visible_in_tree(), "Picture mode covers nothing of Home with its menu")
	# The share sheet puts the app away: the card is still there on the way back.
	_stub(picture, [true])
	await _shoot(picture)
	for what: int in [Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_APPLICATION_RESUMED]:
		app.notification(what)
		if is_instance_valid(picture): picture.notification(what)
		await process_frame
	_check(app._picture_open() and picture.preview != null, "Home keeps the card through a trip out of the app")
	await _back(app)
	await _back(app)
	_check(app.mode == "home" and menu.is_visible_in_tree() and not app._picture_open(), "Android Back returns Home")
	_check(_view(app.world) == view and _pips(app.world) == pips, "Home's view and pips are as they were")
	await process_frame
	# Home redrawn under it (a resume, a link) takes it away and leaves the new menu showing.
	app._open_picture()
	app._show_home()
	await process_frame
	_check(not app._picture_open() and app.home_menu_view.is_visible_in_tree(), "A new screen closes picture mode")
	app.queue_free()
	await process_frame
