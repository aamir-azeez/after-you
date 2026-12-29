extends Node
const Typed = preload("res://services/typed_values.gd")
signal frame_applied
## Presentation-only pan/zoom, and the shake an impact gives the view
## (kick(), kit/impacts.gd). Owners provide the authored frame and UI policy.
const BigChange = preload("res://presentation/kit/big_change.gd")
const RETURN_DELAY := 5.0
const RETURN_DURATION := 0.7
const SYNTHETIC_MOUSE := -1
var camera: Camera3D
var active: Callable
var allowed: Callable
var reduced_motion: Callable
## () -> bool: the world still runs though the view is not explored (a turn watched, a pip
## going under), so impacts sway it all the same.
var running: Callable
var manual := false
var auto_return := true
var minimum_zoom := 0.52
var maximum_zoom := 1.18
var maximum_pan := Vector2(0.38, 0.30)
var zoom_ratio := 1.0
var pan := Vector2.ZERO
var touches: Dictionary = {}
var pinch_span := 0.0
var _centroid := Vector2.ZERO
var _mouse_button := 0
var _mouse_position := Vector2.ZERO
var _idle := 0.0
var _return_age := 0.0
var _return_zoom := 1.0
var _return_pan := Vector2.ZERO
var _returning := false
var _foreground := true
var _frame: Dictionary = {}
## The kicks held (kit/big_change.gd SLOTS, filled in turn, never
## allocated per frame): when each starts on the shake clock, its length and
## strength, and its seed. A spent or empty slot has no length.
var _shake_clock := 0.0
var _kick_start := PackedFloat32Array()
var _kick_seconds := PackedFloat32Array()
var _kick_gain := PackedFloat32Array()
var _kick_seed := PackedInt32Array()
var _kick_next := 0
## What the shake has the camera off by now.
var _swayed := Vector3.ZERO

func _init() -> void:
	_kick_start.resize(BigChange.SLOTS)
	_kick_seconds.resize(BigChange.SLOTS)
	_kick_gain.resize(BigChange.SLOTS)
	_kick_seed.resize(BigChange.SLOTS)

func _ready() -> void:
	# Worlds finish their authored framing before this child composes offsets.
	process_priority = 100

func is_active() -> bool:
	return _foreground and active.is_valid() and Typed.equal(active.call(), true)

func _input(event: InputEvent) -> void:
	if manual: return
	if not is_active():
		cancel_gesture()
		return
	if handle_event(event): get_viewport().set_input_as_handled()

func handle_event(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			if touches.has(event.index):
				touches.erase(event.index)
				_rebase_touches()
				_activity()
		elif touches.size() < 2 and _allowed(event.position):
			touches[event.index] = event.position
			_rebase_touches()
			_activity()
		return false # A first finger never consumes a UI action.
	if event is InputEventScreenDrag and touches.has(event.index):
		touches[event.index] = event.position
		if touches.size() != 2: return false
		var points := touches.values()
		var next_center: Vector2 = (Vector2(points[0]) + Vector2(points[1])) * 0.5
		var next_span := Vector2(points[0]).distance_to(Vector2(points[1]))
		if next_span > 12.0 and pinch_span > 12.0:
			zoom(pinch_span / next_span)
		pan_pixels(next_center - _centroid)
		_centroid = next_center
		pinch_span = next_span
		_activity()
		return true
	if event is InputEventMouse and (event.device == SYNTHETIC_MOUSE or not touches.is_empty()):
		return false
	if event is InputEventMouseButton:
		if not event.pressed and event.button_index == _mouse_button:
			_mouse_button = 0
			_activity()
			return true
		if event.pressed and _allowed(event.position):
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				zoom(0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88)
				return true
			if event.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
				_mouse_button = event.button_index
				_mouse_position = event.position
				_activity()
				return true
	if event is InputEventMouseMotion and _mouse_button != 0:
		pan_pixels(event.position - _mouse_position)
		_mouse_position = event.position
		return true
	if event is InputEventMagnifyGesture and touches.size() < 2 and _allowed(event.position) and event.factor > 0.0:
		zoom(1.0 / event.factor)
		return true
	return false

func _allowed(point: Vector2) -> bool:
	return point.is_finite() and allowed.is_valid() and Typed.equal(allowed.call(point), true)

func _rebase_touches() -> void:
	pinch_span = 0.0
	if touches.size() == 2:
		var points := touches.values()
		pinch_span = Vector2(points[0]).distance_to(Vector2(points[1]))
		_centroid = (Vector2(points[0]) + Vector2(points[1])) * 0.5

func _activity() -> void:
	_idle = 0.0
	_returning = false

func zoom(factor: float) -> void:
	if not is_finite(factor) or factor <= 0.0: return
	zoom_ratio = clampf(zoom_ratio * factor, minimum_zoom, maximum_zoom)
	_activity()

func pan_pixels(displacement: Vector2) -> void:
	if not displacement.is_finite(): return
	var height := maxf(get_viewport().get_visible_rect().size.y, 1.0)
	# Normalized camera-plane offsets keep bounds stable across aspect ratios.
	pan += Vector2(-displacement.x, displacement.y) * zoom_ratio / height
	pan = pan.clamp(-maximum_pan, maximum_pan)
	_activity()

func cancel_gesture() -> void:
	touches.clear()
	pinch_span = 0.0
	_mouse_button = 0

func reset_view() -> void:
	restore_frame()
	cancel_gesture()
	zoom_ratio = 1.0
	pan = Vector2.ZERO
	_activity()

func advance(delta: float, reduce_motion: bool) -> void:
	if not auto_return or touches.size() == 2 or _mouse_button != 0: return
	var step := maxf(0.0, delta) if is_finite(delta) else 0.0
	_idle += step
	if _idle < RETURN_DELAY: return
	if not _returning:
		_returning = true
		_return_age = maxf(0.0, _idle - RETURN_DELAY)
		_return_zoom = zoom_ratio
		_return_pan = pan
	else:
		_return_age += step
	var fraction := 1.0 if reduce_motion else clampf(_return_age / RETURN_DURATION, 0.0, 1.0)
	var eased := smoothstep(0.0, 1.0, fraction)
	zoom_ratio = lerpf(_return_zoom, 1.0, eased)
	pan = _return_pan.lerp(Vector2.ZERO, eased)

func restore_frame() -> void:
	if is_instance_valid(camera) and not _frame.is_empty():
		camera.transform = _frame.transform
		camera.size = _frame.size
		camera.h_offset = _frame.h_offset
		camera.v_offset = _frame.v_offset
	_frame.clear()
	_swayed = Vector3.ZERO

func apply_frame() -> void:
	if not is_instance_valid(camera): return
	restore_frame()
	_frame = {"transform": camera.transform, "size": camera.size, "h_offset": camera.h_offset, "v_offset": camera.v_offset}
	var authored_size := camera.size
	camera.size = authored_size * zoom_ratio
	apply_pan(camera, authored_size)
	# Like the pan, on top of the authored frame, so restore_frame takes it off.
	_apply_sway(camera.size)
	frame_applied.emit()

## A share of the view as shown, so a kick looks the same at every zoom.
func _apply_sway(view_size: float) -> void:
	var sway := _sway() * view_size
	_swayed = camera.basis.x * sway.x + camera.basis.y * sway.y
	camera.position += _swayed

## Whether the view takes a kick now: explored, or the world running unexplored
## (`running`). An ending runs its own shake, and a card or a pause none.
func takes_kicks() -> bool:
	return is_active() or (_foreground and running.is_valid() and Typed.equal(running.call(), true))

## Kicks the view now, settling in `seconds`, `gain` strong (1 a full one,
## BigChange.SHAKE), leaning as `seed` says. kit/impacts.gd checks Haptics and
## Reduce motion before it asks.
func kick(gain: float, seed: int, seconds: float) -> void:
	if gain <= 0.0 or not takes_kicks(): return
	_kick_start[_kick_next] = _shake_clock
	_kick_seconds[_kick_next] = seconds
	_kick_gain[_kick_next] = gain
	_kick_seed[_kick_next] = seed
	_kick_next = (_kick_next + 1) % BigChange.SLOTS

## Whether a kick is running.
func shaking() -> bool:
	for slot in BigChange.SLOTS:
		if _shake_clock < _kick_start[slot] + _kick_seconds[slot]: return true
	return false

## The kicks' summed offset now (shares of the view's height), never past BigChange.SHAKE.most.
func _sway() -> Vector2:
	var sum := Vector2.ZERO
	for slot in BigChange.SLOTS:
		sum += BigChange.kick(_shake_clock - _kick_start[slot], _kick_seconds[slot], _kick_gain[slot], _kick_seed[slot])
	return sum.limit_length(float(BigChange.SHAKE.most))

## No shake any more, and the camera back where the view has it (a pause, a card, a jump in the turn).
func settle() -> void:
	_kick_start.fill(0.0)
	_kick_seconds.fill(0.0)
	_kick_gain.fill(0.0)
	if is_instance_valid(camera) and not _frame.is_empty(): camera.position -= _swayed
	_swayed = Vector3.ZERO

func apply_pan(target: Camera3D, authored_size: float) -> void:
	# Translation in the camera plane never changes walking orientation.
	target.position += target.basis.x * pan.x * authored_size + target.basis.y * pan.y * authored_size

func _process(delta: float) -> void:
	if manual: return
	if not is_active():
		cancel_gesture()
		if not takes_kicks(): settle()
		elif shaking() and is_instance_valid(camera):
			# Not explored: the world's own frame, swayed.
			restore_frame()
			_shake_clock += maxf(0.0, delta)
			_frame = {"transform": camera.transform, "size": camera.size, "h_offset": camera.h_offset, "v_offset": camera.v_offset}
			_apply_sway(camera.size)
		return
	advance(delta, reduced_motion.is_valid() and Typed.equal(reduced_motion.call(), true))
	_shake_clock += maxf(0.0, delta)
	apply_frame()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_foreground = false
		cancel_gesture()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		_foreground = true

func _exit_tree() -> void:
	restore_frame()
	cancel_gesture()

static func ui_blocks(node: Node, point: Vector2) -> bool:
	if not is_instance_valid(node): return false
	if node is CanvasLayer and not node.visible: return false
	if node is CanvasItem and not node.is_visible_in_tree(): return false
	if node is Control and node.get_global_rect().has_point(point):
		if node.mouse_filter != Control.MOUSE_FILTER_IGNORE or node.has_meta("player_slot"):
			return true
	for child: Node in node.get_children():
		if ui_blocks(child, point): return true
	return false
