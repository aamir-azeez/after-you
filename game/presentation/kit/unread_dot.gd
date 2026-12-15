extends RefCounted
## The one unread dot (owner, 2026-12-15): the room hub's yellow dot, with a dark ring so it reads on cream
## and on the dark panels. Every dot in the game comes from here (test_shared_paths guards it): Home's rows,
## the Wardrobe's tabs, chips and cards, the picker, the Duels tabs, the Friends screen, the room hub.
##
## - show_on(host, shown, count): puts the dot on `host` (a child named NAME, made once) or hides it.
##   count 0 is a plain dot; 1 or more is a pill with the number centred in it (Home's Friends row).
##   A dot that comes up pops in (a short back-ease scale); none under Reduce motion (reduced_motion).
## - Placement is chosen once, by the first call: `corner` (default, the host's top-right), `after_text`
##   (a Button's label end, for Home's rows: the row's icons are busy or dark, the line's end never is) or
##   `inline` (a child of a row container, between its other children).
const ControlTheme = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")

const NAME := "UnreadDot"
const LAYER := "UnreadDotLayer"
const YELLOW := Color("f4d77b")
const RING := Color("163c36")
const RING_WIDTH := 2
## The dot's size with its ring, big enough to read on a row of 21 px words.
const SIDE := 16.0
const PILL_HEIGHT := 22.0
const PILL_FONT := 13
const POP_SECONDS := 0.18
const CORNER := "corner"
const AFTER_TEXT := "after_text"
const INLINE := "inline"
## Gap between a label's last letter and its dot.
const TEXT_GAP := 10.0

## Main sets it with the Reduce motion setting (_apply_settings).
static var reduced_motion := false

static func reduced() -> bool:
	return reduced_motion

## The dot (or pill) node, not yet placed. `count` 0: a dot.
static func make(count: int = 0) -> Control:
	var dot := Panel.new()
	dot.name = NAME
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.set_meta("count", -1)
	_look(dot, count)
	return dot

## The host's dot, shown or hidden. `place`: CORNER, AFTER_TEXT or INLINE, used when the dot is first made.
static func show_on(host: Control, shown: bool, count: int = 0, place: String = CORNER) -> Control:
	if not is_instance_valid(host): return null
	var dot := _dot_of(host)
	if dot == null:
		if not shown: return null
		dot = make(count)
		dot.set_meta("place", place)
		# A container lays its children out itself and would stretch the dot over it: the dot rides a full size
		# layer it fills instead, and sits in that by its anchors like on any other control.
		if host is Container and place != INLINE:
			var layer := Control.new()
			layer.name = LAYER
			layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			host.add_child(layer)
			layer.add_child(dot)
		else: host.add_child(dot)
		dot.visible = false
		_place(host, dot)
	elif int(dot.get_meta("count", -1)) != count:
		_look(dot, count)
		_place(host, dot)
	if shown and not dot.visible:
		dot.visible = true
		_pop(dot)
	elif not shown:
		dot.visible = false
	return dot

static func _place(host: Control, dot: Control) -> void:
	match str(dot.get_meta("place", CORNER)):
		AFTER_TEXT: _after_text(host as Button, dot)
		INLINE: dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_: _corner(dot)

## Whether `host` shows its dot now.
static func shown_on(host: Node) -> bool:
	var dot := _dot_of(host)
	return dot != null and dot.visible

## The number in the pill, or 0 for a plain dot or none.
static func count_on(host: Node) -> int:
	var dot := _dot_of(host)
	return int(dot.get_meta("count", 0)) if dot != null and dot.visible else 0

## Every unread dot under `root`, shown or not.
static func all_under(root: Node) -> Array[Control]:
	var found: Array[Control] = []
	for node: Node in root.find_children(NAME, "Control", true, false): found.append(node as Control)
	return found

## Puts the dot back after the label's end, again when the host's size or text changes.
static func refit(host: Button) -> void:
	var dot := _dot_of(host)
	if dot != null and dot.has_meta("after_text"): _fit_after_text(host, dot)

static func _dot_of(host: Node) -> Control:
	if host == null: return null
	var direct := host.get_node_or_null(NAME) as Control
	if direct != null: return direct
	var layer := host.get_node_or_null(LAYER)
	return layer.get_node_or_null(NAME) as Control if layer != null else null

static func _look(dot: Control, count: int) -> void:
	dot.set_meta("count", count)
	for child: Node in dot.get_children(): child.queue_free()
	var wide := count > 0
	var width := SIDE if not wide else maxf(PILL_HEIGHT, 12.0 + 8.0 * str(count).length())
	var height := SIDE if not wide else PILL_HEIGHT
	var style := ControlTheme.rounded(YELLOW, int(height * 0.5), RING)
	style.set_border_width_all(RING_WIDTH)
	dot.add_theme_stylebox_override("panel", style)
	dot.custom_minimum_size = Vector2(width, height)
	dot.size = Vector2(width, height)
	dot.pivot_offset = Vector2(width, height) * 0.5
	if wide:
		# The number fills the pill and centres on both axes, so it never sits off-centre.
		var number := Label.new()
		number.name = "Count"
		number.text = str(count)
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		number.add_theme_font_size_override("font_size", PILL_FONT)
		number.add_theme_color_override("font_color", UiTokens.INK)
		var bold := FontVariation.new()
		bold.base_font = preload("res://assets/fonts/nunito.ttf")
		bold.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800.0}
		number.add_theme_font_override("font", bold)
		dot.add_child(number)

static func _pop(dot: Control) -> void:
	if reduced() or not dot.is_inside_tree(): return
	dot.scale = Vector2.ONE * 0.4
	var tween := dot.create_tween()
	tween.tween_property(dot, "scale", Vector2.ONE, POP_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func _corner(dot: Control) -> void:
	dot.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	var size: Vector2 = dot.custom_minimum_size
	# Inside the host's top-right corner, so a card's edge or a tab's end never clips it.
	dot.offset_left = -size.x - 6.0
	dot.offset_right = dot.offset_left + size.x
	dot.offset_top = 6.0
	dot.offset_bottom = dot.offset_top + size.y

static func _after_text(host: Button, dot: Control) -> void:
	if host == null: return
	dot.set_meta("after_text", true)
	dot.anchor_left = 0.0
	dot.anchor_right = 0.0
	dot.anchor_top = 0.5
	dot.anchor_bottom = 0.5
	if not host.resized.is_connected(_refit_from.bind(host)): host.resized.connect(_refit_from.bind(host))
	_fit_after_text(host, dot)

static func _refit_from(host: Button) -> void:
	refit(host)

static func _fit_after_text(host: Button, dot: Control) -> void:
	var left := host.get_theme_stylebox("normal").content_margin_left
	if host.icon != null: left += float(mini(host.icon.get_width(), host.get_theme_constant("icon_max_width") if host.get_theme_constant("icon_max_width") > 0 else host.icon.get_width())) + float(host.get_theme_constant("h_separation"))
	var font := host.get_theme_font("font")
	var text_width := font.get_string_size(host.text, HORIZONTAL_ALIGNMENT_LEFT, -1, host.get_theme_font_size("font_size")).x
	var size: Vector2 = dot.custom_minimum_size
	dot.offset_left = left + text_width + TEXT_GAP
	dot.offset_right = dot.offset_left + size.x
	dot.offset_top = -size.y * 0.5
	dot.offset_bottom = size.y * 0.5
