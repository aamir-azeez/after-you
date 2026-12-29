extends TextureRect
## A live pip on its own: the real SpiritVisual in a small world of its own
## (kit/pip_stage.gd), wearing `outfit`, resting with its idle (breath, leaf
## sway, a glance now and then; presentation/spirit_idle.gd). Screens use it
## through kit/pip_avatar.gd, which also draws still pips.
##
## Like the ready and waiting cards (island_world.advance_idle) its pose is
## written IDLE_HZ times a second and the little view is drawn only then, so a
## calm screen draws that often and no more. Under Reduce motion one step
## settles it and nothing more is drawn. It runs only while it is in the tree,
## and the screen frees it with everything else; while it is hidden or off
## screen (scrolled out of a clipping list) its idle steps wait.
##
## A sideways drag on it turns it (presentation/kit/drag_turn.gd). While a
## finger turns it, or it coasts or eases back, it is drawn every frame; once
## it rests the idle rate above holds again. `turn.grabbed` fires when a drag
## starts, for a light haptic tick. While a finger holds it, it squeezes its
## eyes shut (spirit_look.gd SQUEEZE), and every frame of the eyes' swap is
## drawn so the change reads.
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
const Stage = preload("res://presentation/kit/pip_stage.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")
const IslandWorld = preload("res://presentation/island_world.gd")
const DragTurn = preload("res://presentation/kit/drag_turn.gd")
const Look = preload("res://presentation/spirit_look.gd")
const RecordPlayer = preload("res://presentation/kit/record_player.gd")
const RecordNotes = preload("res://presentation/kit/record_notes.gd")
## The owner's rate for a resting spirit on a card.
const IDLE_HZ := IslandWorld.IDLE_CARD_HZ
const PEACH := Color("f4c38d")
## The view renders at twice the control's size, so it stays sharp on a phone.
const RENDER_SCALE := 2.0
## A three-quarter view: the facing a turn starts from and returns to.
const REST_YAW := deg_to_rad(28.0)
## Where the record player stands in the pip's own frame (metres, +x its right,
## +z its front), so it turns with the pip, and the turn that shows it to the camera.
const RECORD_AT := Vector3(0.40, 0.0, 0.30)
const RECORD_YAW := deg_to_rad(-24.0)
## The usual size: at least 54x75 takes the drag, past the 48 px target. A
## small preview beside a label (the Friends name chip) may ask for less.
const MIN_SIZE := Vector2(72, 100)

var turn := DragTurn.new()
## How many times the little view has been drawn.
var drawn := 0
## The facing it rests in (radians); a preview may face another way.
var rest_yaw := REST_YAW
## What the pip wears (services/outfit.gd); set before it enters the tree, or
## change it with wear().
var outfit: Dictionary = {}
## Where it is drawn (pip_outfit.gd PLACES): a picture of a pip, a room or
## result page's pip (STAGE) or the Wardrobe's; set before it enters the tree.
var place: StringName = PipOutfit.STUDIO
## Above 0: the camera ignores the outfit and looks with this field of view (Stage.frame fixed_fov), so a worn
## item never shrinks the pip; set before it enters the tree.
var fixed_fov := 0.0
## A big preview (the Wardrobe's pip, the player overview, the naming dialog): drawn every frame, at the
## game's capped rate, whenever it is on screen, so blinks and head turns run smooth. Small previews and
## cards keep the idle rate. Set before it enters the tree. Reduce motion still settles it.
var smooth := false
var _view: SubViewport
var _spirit: SpiritVisual
var _camera: Camera3D
var _color := PEACH
var _clock := 0.0
var _reduced := false
var _settled := false
var _held := false
## A face change still to draw (under Reduce motion it swaps at once).
var _face_due := false
## The face it rests in while no finger holds it (show_face).
var _rest_face: StringName = Look.NORMAL
## The record player beside the pip (show_record_player), its floating notes, and
## whether it still moves (the disc turns, the arm swings): then every frame is drawn.
var _record_player: Node3D
var _record_notes: Control
var _record_wanted := false
var _record_playing := false
var _record_busy := false

func _init(reduced: bool = false, color: Color = PEACH, size_at_least: Vector2 = MIN_SIZE) -> void:
	name = "SpiritPreview"
	_reduced = reduced
	_color = color
	turn.reduced = reduced
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# The whole rect takes the drag.
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = size_at_least

func _ready() -> void:
	_view = SubViewport.new()
	_view.name = "SpiritView"
	_view.size = view_size()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_view)
	_spirit = Stage.pip(_color, outfit, place)
	if _rest_face != Look.NORMAL: _spirit.set_expression(_rest_face, true)
	_face()
	_camera = Stage.build(_view, _spirit, outfit)
	if fixed_fov > 0.0: Stage.frame(_camera, outfit, place, false, fixed_fov)
	texture = _view.get_texture()
	_apply_record_player(true)
	resized.connect(_fit_view)
	_step(0.0)

## The pixels the view draws at: the control's real size (at least its minimum) times
## RENDER_SCALE, so a pip stretched big is drawn big, not upscaled.
func view_size() -> Vector2i:
	return Vector2i((size.max(custom_minimum_size) * RENDER_SCALE).ceil()).maxi(1)

## Follows the control's size: resizes the view and draws it once more.
func _fit_view() -> void:
	if _view == null or view_size() == _view.size: return
	_view.size = view_size()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE

## Dresses the pip in `worn` and draws it once.
func wear(worn: Dictionary) -> void:
	outfit = worn.duplicate()
	if _spirit == null: return
	_spirit.wear(outfit)
	Stage.frame(_camera, outfit, place, _record_player != null, fixed_fov)
	_step(0.0)

## Whether any of the pip or what it wears is drawn inside `area` (global), at the facing it has now.
func reaches(area: Rect2) -> bool:
	if _spirit == null or _camera == null or size.x <= 0.0 or size.y <= 0.0: return false
	# The view is drawn whole and centred in the control (STRETCH_KEEP_ASPECT_CENTERED).
	var drawn_at := minf(size.x / _view.size.x, size.y / _view.size.y)
	var corner := (size - Vector2(_view.size) * drawn_at) * 0.5
	var local := get_global_transform().affine_inverse() * area
	var seen := Rect2((local.position - corner) / drawn_at, local.size / drawn_at)
	for part: MeshInstance3D in _spirit.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.is_visible_in_tree(): continue
		for point: Vector3 in part.mesh.get_faces():
			if seen.has_point(_camera.unproject_position(part.global_transform * point)): return true
	return false

## Stands the little record player beside the pip (`on`), its disc turning and arm on
## the record while `playing`, with notes floating up; off removes it. It turns with the pip.
func show_record_player(on: bool, playing: bool = false) -> void:
	if on == _record_wanted and playing == _record_playing: return
	var was := _record_wanted
	_record_wanted = on
	_record_playing = on and playing
	if _spirit == null: return
	_apply_record_player(on != was)
	set_process(true)

## Whether the record player stands beside the pip, and whether its record plays.
func record_player_shown() -> bool:
	return _record_player != null

func record_player_playing() -> bool:
	return _record_player != null and _record_playing

func _apply_record_player(reframe: bool) -> void:
	if _record_wanted and _record_player == null:
		_record_player = RecordPlayer.new()
		_record_player.position = RECORD_AT
		_record_player.rotation.y = RECORD_YAW
		_spirit.facing.add_child(_record_player)
		_record_notes = RecordNotes.new()
		_record_notes.reduced = _reduced
		add_child(_record_notes)
		# Over the player's side of the picture: notes rise from its lower edge.
		_record_notes.anchor_left = 0.6
		_record_notes.anchor_right = 0.98
		_record_notes.anchor_top = 0.12
		_record_notes.anchor_bottom = 0.66
	elif not _record_wanted and _record_player != null:
		_spirit.facing.remove_child(_record_player)
		_record_player.free()
		_record_player = null
		_record_notes.queue_free()
		_record_notes = null
	if _record_player != null:
		_record_player.set_playing(_record_playing, _reduced or reframe)
		_record_notes.active = _record_playing
		_record_notes.reduced = _reduced
	if reframe and _camera != null: Stage.frame(_camera, outfit, place, _record_player != null, fixed_fov)
	_record_busy = _record_player != null

func set_reduced(reduced: bool) -> void:
	if reduced == _reduced: return
	_reduced = reduced
	turn.reduced = reduced
	_settled = false
	set_process(true)

## Rests the pip in `expression` (spirit_look.gd), such as a reaction face the
## Wardrobe previews (services/face_packs.gd); NORMAL by default. A drag still
## squeezes its eyes shut and lets go back to this face.
func show_face(expression: StringName) -> void:
	if not Look.has(expression) or expression == _rest_face: return
	_rest_face = expression
	if _spirit == null or _held: return
	_spirit.set_expression(_rest_face, _reduced)
	_face_due = true
	set_process(true)

## Whether a finger holds it now.
func held() -> bool:
	return _held

func _gui_input(event: InputEvent) -> void:
	if not turn.handle_event(event, size.x): return
	accept_event()
	_hold_face()
	if turn.busy(): set_process(true)

func _notification(what: int) -> void:
	# A finger lost with the screen or the app's focus lets the spirit go.
	match what:
		NOTIFICATION_EXIT_TREE, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_let_go()
		NOTIFICATION_VISIBILITY_CHANGED:
			if not is_visible_in_tree(): _let_go()

func _let_go() -> void:
	if not turn.dragging(): return
	turn.release()
	_hold_face()
	set_process(true)

func _process(delta: float) -> void:
	var turned := turn.advance(delta)
	# The record player moving draws every frame, as a finger turning the pip does.
	turned = turned or _record_busy
	var smooth_now := smooth and not _reduced
	if smooth_now and not turned: turned = on_screen()
	if _settled and not turned and not _face_due:
		if not turn.busy() and not smooth_now: set_process(false)
		return
	_clock += maxf(delta, 0.0)
	var face_moving := _face_due or _spirit.face_art.swapping()
	if not turned and not face_moving and _clock < 1.0 / IDLE_HZ: return
	if not turned and not face_moving and not on_screen():
		_clock = 0.0
		return
	_step(_clock)
	_clock = 0.0

## Whether any of it shows: visible, inside the window and inside every
## clipping parent (a scrolled list).
func on_screen() -> bool:
	if not is_visible_in_tree(): return false
	var rect := get_global_rect()
	if not rect.intersects(get_viewport_rect()): return false
	var parent := get_parent()
	while parent != null:
		if parent is Control and (parent as Control).clip_contents and not rect.intersects((parent as Control).get_global_rect()): return false
		parent = parent.get_parent()
	return true

func _hold_face() -> void:
	var holding := turn.dragging()
	if holding == _held: return
	_held = holding
	_spirit.set_expression(Look.SQUEEZE if holding else _rest_face)
	_face_due = true
	set_process(true)

func _face() -> void:
	# advance_motion eases the facing toward its target, so both are written.
	var yaw := wrapf(rest_yaw + turn.offset, -PI, PI)
	_spirit.facing_target = yaw
	_spirit.facing.rotation.y = yaw

func _step(delta: float) -> void:
	_face()
	# advance_motion ignores a zero step; the first frame poses it at rest.
	_spirit.advance_motion(Vector3.ZERO, maxf(delta, 0.001), _reduced)
	if _record_player != null: _record_busy = _record_player.advance(delta, _reduced)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	drawn += 1
	_settled = _reduced
	_face_due = false
