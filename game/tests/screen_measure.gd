extends RefCounted
## Measures a built screen from its UI tree (no pictures): what leaves the safe
## area, what lies on top of something else, what text is cut off and which tap
## targets are under 44 points. test_screen_sizes.gd walks the screens with it.
## "tap:" lines are buttons whose neighbours leave no room for 44 points (read,
## not failed); "reach:" lines are buttons that did not get the shared tap reach.

const TapReach = preload("res://presentation/kit/tap_reach.gd")
const ItemButton = preload("res://presentation/item_button.gd")
## Units two boxes may share before they count as lying on each other.
const TOUCH := 2.0

## The findings under `node`: one "<kind>: <what>" line each. `points` is how
## many device points one canvas unit is.
static func findings(node: Node, safe: Rect2, points: float) -> PackedStringArray:
	var found: Array[Control] = []
	_collect(node, found)
	var lines := PackedStringArray()
	var boxes: Array = []
	for control: Control in found:
		var rect := _rect(control)
		var shown := _clipped(control, rect)
		if not shown.has_area(): continue
		var what := describe(control)
		if not safe.grow(1.0).encloses(shown):
			lines.append("outside: %s %s" % [what, _short(shown)])
		var cut := _cut(control)
		if cut != "": lines.append("cut: %s %s" % [what, cut])
		if control is BaseButton and not (control as BaseButton).disabled:
			var offered := TapReach.rect(control)
			# Just inside the corner of the offered rect: does the button answer there?
			var takes: bool = control.has_method("_has_point") and control.call("_has_point", offered.position + Vector2(0.5, 0.5))
			var tap := _global(control, offered) if takes else rect
			var least := minf(tap.size.x, tap.size.y) * points
			if least < TapReach.TAP_POINTS - 0.5:
				lines.append("tap: %s %.0f pt" % [what, least])
			if not takes and offered.get_area() > control.size.x * control.size.y + 1.0:
				lines.append("reach: %s has no _has_point, so it takes only %.0f pt" % [what, minf(rect.size.x, rect.size.y) * points])
		boxes.append([control, _inked(control, shown), what])
	for first in range(boxes.size()):
		for second in range(first + 1, boxes.size()):
			var a: Control = boxes[first][0]
			var b: Control = boxes[second][0]
			if a.is_ancestor_of(b) or b.is_ancestor_of(a): continue
			# The cost and the count of an item button stand by their letters, closer than their label boxes.
			if a.get_parent() == b.get_parent() and a.get_parent() is ItemButton.Price: continue
			# A tile is a button with its words laid over it.
			if _lies_on(a, boxes[first][1], b, boxes[second][1]) or _lies_on(b, boxes[second][1], a, boxes[first][1]): continue
			var shared: Rect2 = (boxes[first][1] as Rect2).intersection(boxes[second][1])
			# Line boxes carry leading above and below the letters, and lines set
			# close (the wordmark over its subtitle) share that without colliding.
			var leading: float = 0.4 * minf(_line_height(a), _line_height(b)) if a is Label and b is Label else TOUCH
			if shared.size.x > TOUCH and shared.size.y > leading:
				lines.append("overlap: %s on %s by %s" % [boxes[first][2], boxes[second][2], shared.size.round()])
	return lines

static func _line_height(control: Control) -> float:
	return float((control as Label).get_line_height()) if control is Label else control.size.y

static func _lies_on(words: Control, inside: Rect2, button: Control, around: Rect2) -> bool:
	return words is Label and button is BaseButton and around.grow(TOUCH).encloses(inside)

static func describe(control: Control) -> String:
	var words := ""
	if control is Button: words = (control as Button).text
	elif control is Label: words = (control as Label).text
	words = words.replace("\n", " ").left(30)
	var name := str(control.name)
	if name.begins_with("@"): name = control.get_class()
	return "%s '%s'" % [name, words] if words != "" else name

## Every shown button, text and field.
static func _collect(node: Node, into: Array[Control]) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible: return
	if node is CanvasLayer and not (node as CanvasLayer).visible: return
	if node is Control and node.is_visible_in_tree() and (node as Control).modulate.a > 0.05:
		if node is BaseButton or node is LineEdit or node is Slider or (node is Label and (node as Label).text.strip_edges() != ""):
			into.append(node)
	for child: Node in node.get_children(true):
		_collect(child, into)

static func _rect(control: Control) -> Rect2:
	return _global(control, Rect2(Vector2.ZERO, control.size))

static func _global(control: Control, local: Rect2) -> Rect2:
	return control.get_global_transform_with_canvas() * local

## What of `rect` the clipping ancestors (lists) leave on screen.
static func _clipped(control: Control, rect: Rect2) -> Rect2:
	var ancestor := control.get_parent()
	var result := rect
	while ancestor != null:
		if ancestor is Control and (ancestor as Control).clip_contents:
			result = result.intersection(_rect(ancestor))
		ancestor = ancestor.get_parent()
	return result

## A label's box is often wider than its words: only the words can collide.
static func _inked(control: Control, shown: Rect2) -> Rect2:
	if not control is Label or (control as Label).autowrap_mode != TextServer.AUTOWRAP_OFF: return shown
	var label := control as Label
	var width := minf(_text_width(label, label.text), label.size.x)
	var left := 0.0
	if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER: left = (label.size.x - width) / 2.0
	elif label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT: left = label.size.x - width
	var height := minf(label.get_line_count() * label.get_line_height(), label.size.y)
	var top := 0.0
	if label.vertical_alignment == VERTICAL_ALIGNMENT_CENTER: top = (label.size.y - height) / 2.0
	elif label.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM: top = label.size.y - height
	return shown.intersection(_global(label, Rect2(left, top, width, height)))

static func _text_width(control: Control, text: String) -> float:
	var font := control.get_theme_font("font")
	var size := control.get_theme_font_size("font_size")
	var widest := 0.0
	for line: String in text.split("\n"):
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	return widest

static func _cut(control: Control) -> String:
	if control is Label:
		var label := control as Label
		if label.get_visible_line_count() < label.get_line_count(): return "shows %d of %d lines" % [label.get_visible_line_count(), label.get_line_count()]
		if (label.clip_text or label.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING) and label.autowrap_mode == TextServer.AUTOWRAP_OFF and _text_width(label, label.text) > label.size.x + 1.0:
			return "needs %.0f, has %.0f" % [_text_width(label, label.text), label.size.x]
	elif control is Button:
		var button := control as Button
		if (button.clip_text or button.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING) and button.autowrap_mode == TextServer.AUTOWRAP_OFF and _text_width(button, button.text) > button.size.x + 1.0:
			return "needs %.0f, has %.0f" % [_text_width(button, button.text), button.size.x]
	return ""

static func _short(rect: Rect2) -> String:
	return "[%.0f,%.0f %.0fx%.0f]" % [rect.position.x, rect.position.y, rect.size.x, rect.size.y]
