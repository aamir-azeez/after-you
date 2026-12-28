extends RefCounted
## Small phones draw a 54 unit button well under a finger's size. This grows
## where a button takes a tap to TAP_POINTS square without changing how it
## looks, stopping half way to the next control so no tap lands on the wrong
## one. kit/tap_reach_install.gd gives it to every plain Button; a script for a
## button extends kit/tap_button.gd. Code that checks where a finger lifted or
## landed asks takes().
const PlatformSupport = preload("res://services/platform_support.gd")
const TAP_POINTS := 44.0
## Buttons, and the fields and sliders their reach stops short of.
const GROUP := &"tap_reach"
## Meta on a button that takes taps only where it is drawn (one lying over another button).
const AS_DRAWN := &"tap_as_drawn"

## Tests: device points to one canvas unit. 0 reads the phone's own screen.
static var _simulated := 0.0
## The phone's screen as last read, below 0 until something asks. Godot picks on
## every tap and drag motion, so it is read once and again only after a resize.
static var _screen := -1.0
## Tests: stands in for reading the phone's screen.
static var _reader := Callable()

static func simulate(points_per_unit: float) -> void:
	_simulated = points_per_unit

static func simulate_screen(reader: Callable) -> void:
	_reader = reader
	refresh()

static func refresh() -> void:
	_screen = -1.0

## 0 where taps need no help (a desktop mouse).
static func points_per_unit(control: Control) -> float:
	if _simulated > 0.0: return _simulated
	if _screen < 0.0: _screen = _reader.call() if _reader.is_valid() else _read(control)
	return _screen

static func _read(control: Control) -> float:
	if not PlatformSupport.is_phone(): return 0.0
	var pixels := absf(control.get_viewport().get_screen_transform().get_scale().x)
	# iOS names its own point scale; Android's dp is 160 to the inch.
	var density := DisplayServer.screen_get_scale() if OS.has_feature("ios") else DisplayServer.screen_get_dpi() / 160.0
	return pixels / density if density > 0.0 else 0.0

## For Control._has_point: `point` is in the button's own coordinates.
static func covers(button: Control, point: Vector2) -> bool:
	if Rect2(Vector2.ZERO, button.size).has_point(point): return true
	var want := _wanted(button)
	if not Rect2(-want, button.size + want * 2.0).has_point(point): return false
	return rect(button).has_point(point)

## Whether a finger at `point` (the button's own coordinates) is on the button:
## the one rule for a press or a release, its reach included.
static func takes(button: Control, point: Vector2) -> bool:
	if button.has_method("_has_point"): return button.call("_has_point", point)
	return Rect2(Vector2.ZERO, button.size).has_point(point)

## Where the button takes a tap, in its own coordinates.
static func rect(button: Control) -> Rect2:
	var want := _wanted(button)
	var plain := Rect2(Vector2.ZERO, button.size)
	if want == Vector2.ZERO or not button.is_inside_tree(): return plain
	var to_canvas := button.get_global_transform_with_canvas()
	var scale := to_canvas.get_scale().abs()
	if scale.x <= 0.0 or scale.y <= 0.0: return plain
	var mine := to_canvas * plain
	var left := want.x * scale.x
	var right := left
	var top := want.y * scale.y
	var bottom := top
	var grown := mine.grow_individual(left, top, right, bottom)
	for other: Node in button.get_tree().get_nodes_in_group(GROUP):
		var next := other as Control
		if next == button or next == null or not next.is_visible_in_tree() or next.mouse_filter == Control.MOUSE_FILTER_IGNORE or next.get_viewport() != button.get_viewport(): continue
		if button.is_ancestor_of(next) or next.is_ancestor_of(button): continue
		var theirs := next.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, next.size)
		# A neighbour out of this reach can still grow into it with its own.
		var reach := _wanted(next) * next.get_global_transform_with_canvas().get_scale().abs()
		if not grown.intersects(theirs.grow_individual(reach.x, reach.y, reach.x, reach.y)): continue
		var across := maxf(theirs.position.x - mine.end.x, mine.position.x - theirs.end.x)
		var down := maxf(theirs.position.y - mine.end.y, mine.position.y - theirs.end.y)
		# One lying on top of the other is another layer (a card over a page), not a neighbour.
		if across < -1.0 and down < -1.0: continue
		if across >= down:
			if theirs.get_center().x < mine.get_center().x: left = minf(left, maxf(across, 0.0) / 2.0)
			else: right = minf(right, maxf(across, 0.0) / 2.0)
		elif theirs.get_center().y < mine.get_center().y: top = minf(top, maxf(down, 0.0) / 2.0)
		else: bottom = minf(bottom, maxf(down, 0.0) / 2.0)
	return Rect2(-left / scale.x, -top / scale.y, button.size.x + (left + right) / scale.x, button.size.y + (top + bottom) / scale.y)

## How far each side would have to grow with nothing near.
static func _wanted(button: Control) -> Vector2:
	var points := points_per_unit(button)
	if points <= 0.0 or button.has_meta(AS_DRAWN): return Vector2.ZERO
	var least := TAP_POINTS / points
	return ((Vector2(least, least) - button.size) / 2.0).max(Vector2.ZERO)
