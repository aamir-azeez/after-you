extends CanvasLayer
## Picture mode: pose the pips and share a picture of the game's own screen.
## The shutter frames the shot (presentation/picture_border.gd) and shows it on a
## card with Share and Take another; Android Back goes card, posing, closed.
## Opened from Home and from a level's pause card, over a world that holds
## still. It hides every control and label, turns and zooms the view inside the
## frame the player had, and gives everything back when it closes (or leaves the
## tree). Presentation only: nothing in the world, a turn or a recording changes.
## It uses no camera and reads no files: the picture is the viewport's.
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
const SpiritIdle = preload("res://presentation/spirit_idle.gd")
const Look = preload("res://presentation/spirit_look.gd")
const LabelBubble = preload("res://presentation/kit/label_bubble.gd")
const Icons = preload("res://presentation/kit/icons.gd")
const CloseX = preload("res://presentation/kit/close_x.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Toast = preload("res://presentation/toast.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const FileShare = preload("res://services/file_share.gd")
const WorkerReaper = preload("res://services/worker_reaper.gd")
const PictureBorder = preload("res://presentation/picture_border.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const BackLayers = preload("res://presentation/back_layers.gd")

const LAYER := Toast.LAYER - 5
## Zoom is the camera's size as a share of the frame the player had: never past it.
const MIN_ZOOM := 0.45
const START_ZOOM := 0.8
const MAX_YAW := 0.38
## Radians a drag across the whole screen turns the view.
const YAW_PER_SCREEN := 1.4
## A finger that moved less than this tapped.
const TAP_SLOP := 14.0
## Height over a pip's feet that is turned about and tapped (metres).
const PIP_MIDDLE := 0.45
const PIP_REACH := 0.6
const PIP_REACH_LEAST := 44.0
## Sitting on the ground: the perch under the pip's own middle.
const HOP_SECONDS := 0.6
const SEAT_DROP := 0.09
const SEAT_RADIUS := 0.08
const SHUTTER_SIDE := 84.0
const EDGE := 24.0
const FILE_NAME := "after-you.png"
## A second share sheet cannot open this soon after the first.
const COOLDOWN := 0.8
const MOUSE_FINGER := -2
## Each tap on a pip takes the next of these, from the poses and faces it already has.
const POSES: Array[Dictionary] = [
	{"pose": SpiritIdle.REST, "face": Look.HAPPY},
	{"pose": SpiritIdle.REST, "face": Look.JOY, "hop": true},
	{"pose": SpiritIdle.REST, "face": Look.WINK},
	{"pose": SpiritIdle.SIT, "face": Look.SHY},
	{"pose": SpiritIdle.DOZE, "face": Look.NORMAL},
	{"pose": SpiritIdle.READY, "face": Look.STARRY},
	{"pose": SpiritIdle.SLUMP, "face": Look.SAD},
	{"pose": SpiritIdle.REST, "face": Look.WOW},
]

## Set before it enters the tree.
var world: Node3D
var reduced_motion := false
## (bytes, file name, mime type) -> bool: the phone's share sheet. Tests swap it.
var share: Callable = func(bytes: PackedByteArray, file_name: String, mime: String) -> bool: return FileShare.share_file(bytes, file_name, mime)
## () -> Image of the screen as it is drawn now; awaited. Tests swap it.
var grab: Callable = _grab_screen
## (Image) -> the same picture in its border; awaited. Tests swap it.
var compose: Callable = _frame_picture
var border: StringName = PictureBorder.PAPER
var cooldown := COOLDOWN

var yaw := 0.0
var zoom := START_ZOOM
var shutter: Button
var close_button: Button
var touch_layer: Control
## The posing controls, away while a picture is taken or shown.
var ui: Control
## The card showing the picture taken, and its Share button.
var preview: Control
var share_button: Button

var _camera: Camera3D
var _frame: Dictionary = {}
var _pivot := Vector3.ZERO
var _actors: Array[SpiritVisual] = []
var _looks: Array[Dictionary] = []
var _taken: Array[int] = []
var _hidden: Array[Node] = []
## World words and bubbles, kept away each frame (a world may show its own again).
var _words: Array[Node] = []
var _explored_by_hand := false
var _fingers: Dictionary = {}
var _press := Vector2.ZERO
var _moved := false
var _busy := false
var _sharing := false
## Coroutines still running: the node is freed only after them.
var _working := 0
## Counts the pictures shown, so work for one put away is dropped.
var _shot := 0
## The shown picture's PNG, written once.
var _bytes := PackedByteArray()
var _encoding := false
var _holder: Control
signal _encoded
var _away := false
var _closed := false

func _ready() -> void:
	layer = LAYER
	name = "PictureMode"
	BackLayers.add(self, close)
	_camera = world.camera
	for role: String in world.actors:
		var actor := world.actors[role] as SpiritVisual
		if actor == null or not actor.visible: continue
		_actors.append(actor)
		_looks.append(actor.look_state())
		_taken.append(-1)
	# The level's own pinch and pan stands aside, keeping the view it had.
	var exploration: Node = world.camera_exploration
	_explored_by_hand = exploration.manual
	exploration.manual = true
	exploration.cancel_gesture()
	_frame = {"transform": _camera.transform, "global": _camera.global_transform, "size": _camera.size, "h": _camera.h_offset, "v": _camera.v_offset}
	_pivot = _middle()
	_hide_screen()
	_build()
	_apply_view()
	for index in _actors.size():
		_turn_to_viewer(_actors[index])
	# A turned phone moves the cutout: lay out again, as every screen does.
	SafeArea.watch(self, _layout)

func _process(delta: float) -> void:
	if _closed: return
	world.pose_actors(delta)
	for node: Node in _words:
		if is_instance_valid(node): node.set("visible", false)
	# A held world draws no backdrop of its own; keep it in step with the turned camera.
	if not world.is_processing(): world.advance_backdrop(0.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_fingers.clear()
		if what == NOTIFICATION_APPLICATION_PAUSED: _away = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_away = false

func _exit_tree() -> void:
	_give_back()

## Open until it closes.
func is_open() -> bool:
	return not _closed

## Back to exactly where the player was. Safe to call more than once.
func close() -> void:
	if _closed: return
	_give_back()
	# A picture still being written ends first (_done frees this).
	if _working == 0: queue_free()

func _give_back() -> void:
	if _closed: return
	_closed = true
	visible = false
	_drop_preview()
	for node: Node in _hidden:
		if is_instance_valid(node): node.set("visible", true)
	_hidden.clear()
	for index in _actors.size():
		if is_instance_valid(_actors[index]): _actors[index].restore_look(_looks[index])
	if is_instance_valid(_camera):
		_camera.transform = _frame.transform
		_camera.size = _frame.size
		_camera.h_offset = _frame.h
		_camera.v_offset = _frame.v
	if is_instance_valid(world):
		if is_instance_valid(world.camera_exploration): world.camera_exploration.manual = _explored_by_hand
		# The far islands stand where the given-back view puts them.
		if world.is_inside_tree(): world.advance_backdrop(0.0)

## The point the view turns about: between the pips, else the ground mid-screen.
func _middle() -> Vector3:
	if not _actors.is_empty():
		var sum := Vector3.ZERO
		for actor in _actors: sum += actor.global_position
		return sum / _actors.size() + Vector3(0, PIP_MIDDLE, 0)
	var centre := get_viewport().get_visible_rect().get_center()
	var origin := _camera.project_ray_origin(centre)
	var direction := _camera.project_ray_normal(centre)
	return origin if is_zero_approx(direction.y) else origin - direction * (origin.y / direction.y)

## The view: turned about the pips, and zoomed to a part of the frame the
## player had (never outside it), as near the pips' middle as that allows.
func _apply_view() -> void:
	yaw = clampf(yaw, -MAX_YAW, MAX_YAW)
	zoom = clampf(zoom, MIN_ZOOM, 1.0)
	var authored: Transform3D = _frame.global
	var turn := Basis(Vector3.UP, yaw)
	_camera.global_transform = Transform3D(turn * authored.basis, _pivot + turn * (authored.origin - _pivot))
	var full: float = _frame.size
	_camera.size = full * zoom
	var screen := get_viewport().get_visible_rect().size
	var half := Vector2(full * screen.x / maxf(screen.y, 1.0), full) * 0.5
	var local := authored.affine_inverse() * _pivot
	var centre := Vector2(_frame.h, _frame.v)
	var slack := half * (1.0 - zoom)
	var shift := (Vector2(local.x, local.y) - centre).clamp(-slack, slack)
	_camera.h_offset = centre.x + shift.x
	_camera.v_offset = centre.y + shift.y

func _turn_to_viewer(actor: SpiritVisual) -> void:
	actor.facing_target = world.viewer_facing(actor, _actors)
	if reduced_motion: actor.facing.rotation.y = actor.facing_target

## The next pose for one pip.
func pose_next(index: int) -> void:
	_taken[index] = (_taken[index] + 1) % POSES.size()
	var pick: Dictionary = POSES[_taken[index]]
	var actor := _actors[index]
	var params := {}
	if pick.pose == SpiritIdle.SIT:
		params = {"seat": actor.global_position + Vector3(0, SpiritIdle.SIT_SINK - SEAT_DROP, 0), "seat_radius": SEAT_RADIUS}
	actor.end_greeting()
	actor.set_pose(pick.pose, params, reduced_motion)
	actor.set_expression(pick.face, reduced_motion)
	_turn_to_viewer(actor)
	if pick.get("hop", false) and not reduced_motion:
		actor.play_hop(HOP_SECONDS)
		actor.play_sparkles(false)

func pips() -> Array[SpiritVisual]:
	return _actors

## The pip drawn under `point` (viewport coordinates), or -1.
func pip_at(point: Vector2) -> int:
	var best := -1
	var reach := maxf(PIP_REACH_LEAST, PIP_REACH * get_viewport().get_visible_rect().size.y / _camera.size)
	for index in _actors.size():
		var distance := _camera.unproject_position(_actors[index].global_position + Vector3(0, PIP_MIDDLE, 0)).distance_to(point)
		if distance <= reach:
			best = index
			reach = distance
	return best

func _input_on_world(event: InputEvent) -> void:
	# The mouse events a touch makes are that touch again.
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION: return
	var origin := touch_layer.get_global_transform()
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled: _finger_down(event.index, origin * event.position)
		else: _finger_up(event.index, origin * event.position, event.canceled)
	elif event is InputEventScreenDrag:
		_finger_move(event.index, origin * event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed: _finger_down(MOUSE_FINGER, origin * event.position)
		else: _finger_up(MOUSE_FINGER, origin * event.position, false)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom *= 0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.9
		_apply_view()
	elif event is InputEventMouseMotion and _fingers.has(MOUSE_FINGER):
		_finger_move(MOUSE_FINGER, origin * event.position)
	elif event is InputEventMagnifyGesture and event.factor > 0.0:
		zoom /= event.factor
		_apply_view()

func _finger_down(index: int, point: Vector2) -> void:
	if _fingers.size() >= 2: return
	_fingers[index] = point
	if _fingers.size() == 1:
		_press = point
		_moved = false
	else: _moved = true

func _finger_move(index: int, point: Vector2) -> void:
	if not _fingers.has(index): return
	var last: Vector2 = _fingers[index]
	_fingers[index] = point
	if _fingers.size() == 2:
		var other := Vector2.ZERO
		for key: int in _fingers:
			if key != index: other = _fingers[key]
		var before := last.distance_to(other)
		var after := point.distance_to(other)
		if before > 12.0 and after > 12.0: zoom *= before / after
	else:
		if not _moved and point.distance_to(_press) <= TAP_SLOP: return
		_moved = true
		yaw -= (point.x - last.x) / maxf(get_viewport().get_visible_rect().size.x, 1.0) * YAW_PER_SCREEN
	_apply_view()

func _finger_up(index: int, point: Vector2, canceled: bool) -> void:
	if not _fingers.erase(index) or not _fingers.is_empty() or _moved or canceled: return
	var pip := pip_at(point)
	if pip >= 0: pose_next(pip)

## Takes the picture and shows it on its card, or says why not.
func take() -> void:
	if _busy or _closed or preview != null: return
	_busy = true
	_working += 1
	shutter.disabled = true
	ui.visible = false
	var toasts := _toast_layers()
	for node: CanvasLayer in toasts: node.visible = false
	var image: Image = await grab.call()
	for node: CanvasLayer in toasts:
		if is_instance_valid(node): node.visible = true
	if not _closed and image != null and not image.is_empty():
		if not reduced_motion: _flash()
		image = await compose.call(image)
	if not _closed:
		ui.visible = true
		if image == null or image.is_empty(): OfflineHold.say_reason(PlayerCopy.PICTURE_FAILED)
		else: _show_preview(image)
		_busy = false
		shutter.disabled = false
	_done()

func _done() -> void:
	_working -= 1
	if _closed and _working == 0: queue_free()

## The picture on the game's own pop-up card. Only this one is kept: its
## texture here and its PNG, both dropped with the card.
func _show_preview(image: Image) -> void:
	ui.visible = false
	preview = InGameModal.open(_holder, "PicturePreview", "")
	preview.hide_close()
	preview.header.add_child(CloseX.make(close))
	var shown := TextureRect.new()
	shown.name = "PictureShown"
	shown.texture = ImageTexture.create_from_image(image)
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var aspect := float(image.get_width()) / image.get_height()
	var room := _holder.size - Vector2(96, 210)
	var width := maxf(240.0, minf(room.x, room.y * aspect))
	shown.custom_minimum_size = Vector2(width, width / aspect)
	preview.widen(width + 48.0)
	preview.content.add_child(shown)
	share_button = preview.add_actions(PlayerCopy.PICTURE_SHARE, _share, PlayerCopy.PICTURE_AGAIN)
	share_button.disabled = _sharing
	preview.closed.connect(_posing_again)
	_encode(image)

## The PNG, written on a worker so no frame waits for it.
func _encode(image: Image) -> void:
	var shot := _shot
	_encoding = true
	_working += 1
	var bytes: PackedByteArray = await WorkerReaper.run(func() -> PackedByteArray:
		image.convert(Image.FORMAT_RGB8)
		return image.save_png_to_buffer(), true)
	if shot == _shot:
		_bytes = bytes
		_encoding = false
	_encoded.emit()
	_done()

## Hands the shown picture to the share sheet, or says why not.
func _share() -> void:
	if _sharing or _closed or preview == null: return
	_sharing = true
	_working += 1
	share_button.disabled = true
	var shot := _shot
	while _encoding and shot == _shot: await _encoded
	# A player who left the app meanwhile gets no sheet over another app.
	if shot == _shot and not _away:
		if _bytes.is_empty(): OfflineHold.say_reason(PlayerCopy.PICTURE_FAILED)
		elif share.call(_bytes, FILE_NAME, "image/png") != true: OfflineHold.say_reason(PlayerCopy.PICTURE_SHARE_FAILED)
		await get_tree().create_timer(cooldown).timeout
	_sharing = false
	if is_instance_valid(share_button): share_button.disabled = false
	_done()

func _posing_again() -> void:
	_drop_preview()
	if not _closed: ui.visible = true

func _drop_preview() -> void:
	_shot += 1
	_encoding = false
	_bytes = PackedByteArray()
	share_button = null
	if is_instance_valid(preview): preview.queue_free()
	preview = null

## Drawn once at the picture's own size by a viewport that is gone right after.
func _frame_picture(image: Image) -> Image:
	var port := SubViewport.new()
	port.size = PictureBorder.framed_size(image.get_size())
	port.disable_3d = true
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	var frame := PictureBorder.new()
	frame.setup(ImageTexture.create_from_image(image), border)
	port.add_child(frame)
	add_child(port)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var framed := port.get_texture().get_image()
	port.queue_free()
	return framed

func _grab_screen() -> Image:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()

func _flash() -> void:
	var white := ColorRect.new()
	white.color = Color(1, 1, 1, 0.7)
	white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	white.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(white)
	SafeArea.bleed(white)
	var fade := white.create_tween()
	fade.tween_property(white, "color:a", 0.0, 0.25)
	fade.tween_callback(white.queue_free)

func _toast_layers() -> Array[CanvasLayer]:
	var found: Array[CanvasLayer] = []
	for node: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if node.get_script() == Toast and (node as CanvasLayer).visible: found.append(node)
	return found

## Every control and label goes: the interface, the words over the world and the rings under the pips.
func _hide_screen() -> void:
	_hide_interface(get_viewport(), false)
	for node: Node in world.find_children("*", "Node3D", true, false):
		if (node is Label3D and not node.has_meta(SpiritVisual.POSE_PART)) or node.get_script() == LabelBubble:
			_hide(node)
			if _hidden.has(node): _words.append(node)
	for actor in _actors:
		_hide(actor.ground_ring)

## Toasts stay: a picture that cannot be shared says why through them.
func _hide_interface(node: Node, covered: bool) -> void:
	for child: Node in node.get_children():
		if child == self or child is Viewport or child.get_script() == Toast: continue
		var under := covered
		if child is CanvasLayer:
			_hide(child)
			under = true
		elif child is CanvasItem and not covered:
			_hide(child)
			under = true
		_hide_interface(child, under)

func _hide(node: Node) -> void:
	if not is_instance_valid(node) or node.get("visible") != true: return
	node.set("visible", false)
	_hidden.append(node)

func _build() -> void:
	ui = Control.new()
	ui.name = "PictureUi"
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ui)
	touch_layer = Control.new()
	touch_layer.name = "PictureTouch"
	touch_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch_layer.gui_input.connect(_input_on_world)
	ui.add_child(touch_layer)
	close_button = CloseX.make(close)
	ui.add_child(close_button)
	shutter = Button.new()
	shutter.name = "PictureShutter"
	shutter.tooltip_text = PlayerCopy.PICTURE_TAKE
	shutter.accessibility_name = PlayerCopy.PICTURE_TAKE
	shutter.size = Vector2(SHUTTER_SIDE, SHUTTER_SIDE)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var ring := ControlTheme.rounded(Color(0, 0, 0, 0.28), int(SHUTTER_SIDE / 2.0), UiTokens.CREAM)
		ring.set_border_width_all(5)
		if state == "disabled": ring.border_color.a = 0.4
		shutter.add_theme_stylebox_override(state, ring)
	var disc := Panel.new()
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 11)
	disc.add_theme_stylebox_override("panel", ControlTheme.rounded(UiTokens.CREAM, int(SHUTTER_SIDE / 2.0)))
	shutter.add_child(disc)
	shutter.button_down.connect(func() -> void: disc.self_modulate.a = 0.6)
	shutter.button_up.connect(func() -> void: disc.self_modulate.a = 1.0)
	shutter.pressed.connect(take)
	ui.add_child(shutter)
	_holder = Control.new()
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)
	_layout()

## Inside the safe area: the cross top right, the shutter at the right thumb.
func _layout() -> void:
	if _closed or close_button == null: return
	var safe := SafeArea.rect(get_viewport())
	close_button.position = Vector2(safe.end.x - EDGE - close_button.custom_minimum_size.x, safe.position.y + EDGE)
	shutter.position = Vector2(safe.end.x - EDGE - SHUTTER_SIDE, safe.get_center().y - SHUTTER_SIDE * 0.5)
	_holder.position = safe.position
	_holder.size = safe.size
	_apply_view()
