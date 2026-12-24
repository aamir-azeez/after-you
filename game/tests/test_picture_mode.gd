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
	await _level(viewport)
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
	button.pressed.emit()
	var picture: Node = app.picture
	_check(is_instance_valid(picture) and picture.is_open(), "The camera opens picture mode")
	_check(not app.controls.visible, "Every control is away")
	_check(app.world.camera_exploration.manual, "The level's own pinch stands aside")
	_frame_limits(app.world, picture, view)
	await _poses(app.world, picture)
	await _sharing(picture)
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(not is_instance_valid(picture) and app.mode == "paused" and app.controls.visible and app.overlay.find_child("CardPicture", true, false) != null, "Android Back returns to the pause card")
	_check(_view(app.world) == view, "The view is exactly as it was")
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

func _done(picture: Node) -> void:
	for _frame in 600:
		if not picture.shutter.disabled: return
		await process_frame
	_check(false, "The shutter came back")

func _sharing(picture: Node) -> void:
	var usual := OfflineHold.say_default
	OfflineHold.say_default = func(line: String) -> void: said.append(line)
	var answer := [true]
	picture.cooldown = 0.0
	picture.grab = func() -> Image:
		_check(not picture.visible, "Picture mode's own buttons are not in the picture")
		return Image.create(64, 32, false, Image.FORMAT_RGBA8)
	picture.share = func(bytes: PackedByteArray, file_name: String, mime: String) -> bool:
		shared.append([bytes.slice(1, 4).get_string_from_ascii(), file_name, mime])
		return answer[0]
	shared.clear()
	said.clear()
	picture.shutter.pressed.emit()
	picture.shutter.pressed.emit()
	await _done(picture)
	_check(shared == [["PNG", PictureMode.FILE_NAME, "image/png"]] and said.is_empty() and picture.visible, "Two taps share one PNG: %s %s" % [shared, said])
	answer[0] = false
	picture.shutter.pressed.emit()
	await _done(picture)
	_check(said == [PlayerCopy.PICTURE_SHARE_FAILED], "No share sheet is said: %s" % [said])
	said.clear()
	picture.grab = func() -> Image: return null
	picture.shutter.pressed.emit()
	await _done(picture)
	_check(said == [PlayerCopy.PICTURE_FAILED] and shared.size() == 2, "A screen that cannot be grabbed is said and nothing is shared")
	OfflineHold.say_default = usual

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
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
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
