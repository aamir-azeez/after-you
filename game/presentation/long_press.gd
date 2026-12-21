extends RefCounted
## A press held in place on a control: `on_hold` runs once after SECONDS, `on_tap` (optional) runs on release when the
## press was short. A drag past SLOP cancels both, so a scroll that starts on the control stays a scroll. Events are never
## accepted, so the control's parents (a scroll list) still see them. Used by the typed chat bubble and the drawer rows.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SECONDS := 0.55
const SLOP := 16.0
var fired := false
var _down := false
var _from := Vector2.ZERO
var _turn := 0
var _control: Control
var _on_hold: Callable
var _on_tap: Callable

static func attach(control: Control, on_hold: Callable, on_tap: Callable = Callable()) -> RefCounted:
	var press: RefCounted = LazyScripts.fetch("res://presentation/long_press.gd").new()
	press._control = control
	press._on_hold = on_hold
	press._on_tap = on_tap
	control.gui_input.connect(press.handle)
	# A Callable does not keep its object alive: the control holds the press.
	control.set_meta("long_press", press)
	return press

func handle(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) or event is InputEventScreenTouch:
		if event.pressed: _begin(event.position)
		else: _end()
	elif (event is InputEventMouseMotion and bool(event.button_mask & MOUSE_BUTTON_MASK_LEFT)) or event is InputEventScreenDrag:
		if _down and event.position.distance_to(_from) > SLOP: _down = false

func _begin(at: Vector2) -> void:
	_down = true
	fired = false
	_from = at
	_turn += 1
	var mine := _turn
	if not _control.is_inside_tree(): return
	_control.get_tree().create_timer(SECONDS).timeout.connect(func() -> void: _fire(mine))

func _fire(turn: int) -> void:
	if turn != _turn or not _down or fired or not is_instance_valid(_control): return
	fired = true
	_down = false
	_on_hold.call()

func _end() -> void:
	var tapped := _down and not fired
	_down = false
	if tapped and _on_tap.is_valid(): _on_tap.call()
