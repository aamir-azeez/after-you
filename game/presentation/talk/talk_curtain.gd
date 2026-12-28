extends ColorRect
## The black that a film inside a talk starts and ends behind (presentation/ending_flow.gd): over the whole screen from the
## talk's own view, up again on the film, and the same at its end, so the camera, the dark and the fog change unseen. It takes
## every touch until it lifts.
const SafeArea = preload("res://presentation/safe_area.gd")
const SHUT := 0.35
const LIFT := 0.5

var _to := 0.0
var _then: Callable

func _init() -> void:
	name = "TalkCurtain"
	color = Color(0, 0, 0, 0)
	set_process(false)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SafeArea.bleed(self)

## On its way down.
func falling() -> bool:
	return _to > 0.0 and color.a < 1.0

## Black, then `then`; at once when it is black already.
func shut(then: Callable) -> void:
	_go(1.0, then)

## Clear, then `then`.
func lift(then: Callable) -> void:
	_go(0.0, then)

func _go(to: float, then: Callable) -> void:
	_to = to
	_then = then
	mouse_filter = Control.MOUSE_FILTER_STOP if to > 0.0 else Control.MOUSE_FILTER_IGNORE
	set_process(true)
	if color.a == to: _arrive()

func advance(delta: float) -> void:
	color.a = move_toward(color.a, _to, delta / (SHUT if _to > 0.0 else LIFT))
	if color.a == _to: _arrive()

func _process(delta: float) -> void:
	advance(delta)

func _arrive() -> void:
	set_process(false)
	var then := _then
	_then = Callable()
	if then.is_valid(): then.call()
