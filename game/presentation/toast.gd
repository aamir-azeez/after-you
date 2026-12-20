extends CanvasLayer
const Typed = preload("res://services/typed_values.gd")
## The app's one pop-up: a cream card near the top of the screen that says a
## short line for SHOW_SEC and then goes.
##
## - It draws above every screen (Friends is layer 50, the room hub 60) and below
##   the version badge (100). Only its action button takes input, so the page
##   or chapter under it keeps every tap and drag.
## - post() shows a line at once when nothing is up. While one is up (or fading
##   out) a new line waits in a short queue and shows PAUSE_SEC after the one
##   before has gone, in the order it came. The same line twice waits once, and
##   at most QUEUE_MAX wait (the oldest extra is dropped). A line that is the one
##   showing only starts its time over. A waiting line keeps its View.
## - A line with an icon gets it in a disc at its left and a bar that drains
##   while it shows: friend news its picture, and a currency line (a Fruit goal)
##   its currency's own mark (kit/currency_mark.gd), the same mark the chips
##   wear. Other lines look as the pop-up always has, centred text.
## - An action may say when it can run (`ready`): a View tapped while it can't,
##   such as during play, is kept and runs on the first frame it can, so a View
##   never pulls the player out of a room, a replay or a chapter (when_free).
##   One is kept at a time; a newer one replaces it and drop_actions forgets it.
## - It sits inside the safe area. While `in_header` says so (Friends is up) it
##   sits in the page's header row, so the page under it never moves.
## - With Reduce motion it shows and goes at once and the bar stays hidden;
##   otherwise it fades in and out over FADE_SEC.
## Main owns the one instance (Main.toast) and sets `theme`, `reduced_motion`
## and `in_header`.
const SafeArea = preload("res://presentation/safe_area.gd")
const CurrencyMark = preload("res://presentation/kit/currency_mark.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const FRIENDS_ICON = preload("res://assets/ui/social/users.svg")
const CLOCK_ICON = preload("res://assets/ui/social/clock.svg")
const INFO_ICON = preload("res://assets/ui/social/info.svg")
const LAYER := 90
const CREAM := Color("eceddb")
const INK := Color("193d39")
## The draining bar: the mint of the app, a step darker so it reads on cream.
const BAR := Color("86c2ac")
const ICON_DISC := Color("d2e4da")
## The pair of icon buttons a line with a decline wears (match found, your turn): a check on the kit's cream
## primary button and a cross on its soft secondary one, square, thumb sized, with the glyph filling most of it.
const ICON_BUTTON := 68.0
const GLYPH := 56
const ICON_BUTTON_GAP := 10.0
## Chunky rounded strokes in the kit's line style (24 grid, round caps and joins), drawn in white and inked by the button.
const CHECK_SVG := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"><path d="M4.2 12.8 9.6 18.2 19.8 5.8"/></svg>'
const CROSS_SVG := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"><path d="M5.5 5.5 18.5 18.5M18.5 5.5 5.5 18.5"/></svg>'
const SHOW_SEC := 6.0
## The gap between one line going and the next one showing.
const PAUSE_SEC := 0.45
## Lines that may wait behind the one showing.
const QUEUE_MAX := 3
const FADE_SEC := 0.18
const FONT_SIZE := 18
## Width and distance from the top of the safe area, in the default spot and in a header row.
const WIDTH := 700.0
const TOP := 112.0
const HEADER_WIDTH := 520.0
const HEADER_TOP := 22.0
const HEIGHT := 60.0
const SIDE_GAP := 16.0
const ICON_SIZE := 36.0
## A currency's mark in the disc.
const MARK_SIZE := 24.0
## Between the icon, the line and the button.
const GAP := 14.0
const BAR_HEIGHT := 4.0
## The bar keeps this far from the card's sides, inside its rounded corners.
const BAR_INSET := 8.0

## The line showing now, or the last one shown ("" before the first).
var text := ""
## The fonts and colours of the screens; Main passes its own.
var theme: Theme:
	set(value):
		theme = value
		if is_instance_valid(_root): _root.theme = value
## Returns true while the player asked for less motion.
var reduced_motion: Callable
## Returns true while the screen up has a header row the pop-up sits in.
var in_header: Callable
## The card; exposed for layout checks.
var card: Panel
var label: Label
var _root: Control
var _icon_disc: Panel
var _icon: TextureRect
var _action: Button
var _yes: Button
var _no: Button
var _bar: ColorRect
## The currency mark in the disc, while a currency line shows.
var _mark: Control
## {text, icon, action_text, action, ready, left, total}; empty while nothing shows.
var _current: Dictionary = {}
## Entries waiting their turn, oldest first.
var _queue: Array[Dictionary] = []
## Seconds left of the pause before the next waiting line shows.
var _gap := 0.0
## {action, ready}: a View tapped while it could not run, kept until it can.
var _wanted: Dictionary = {}
var _header := false
## Fade direction: 1 while appearing, -1 while going, 0 at rest.
var _fade := 0

## Built at once, so a line posted before the pop-up enters the tree (a test's
## Main) is kept and shows when it does.
func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.name = "Toast"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = theme
	add_child(_root)
	card = Panel.new()
	card.name = "ToastCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = CREAM
	style.set_corner_radius_all(12)
	style.shadow_color = Color(0, 0, 0, 0.22)
	style.shadow_size = 10
	style.shadow_offset = Vector2(0, 3)
	card.add_theme_stylebox_override("panel", style)
	_root.add_child(card)
	_icon_disc = Panel.new()
	_icon_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_disc.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	var disc := StyleBoxFlat.new()
	disc.bg_color = ICON_DISC
	disc.set_corner_radius_all(int(ICON_SIZE / 2.0))
	_icon_disc.add_theme_stylebox_override("panel", disc)
	card.add_child(_icon_disc)
	_icon = TextureRect.new()
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.modulate = INK
	_icon.position = Vector2(8, 8)
	_icon.size = Vector2(ICON_SIZE - 16, ICON_SIZE - 16)
	_icon_disc.add_child(_icon)
	label = Label.new()
	label.name = "ToastText"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", INK)
	card.add_child(label)
	_action = Button.new()
	_action.name = "ToastAction"
	_action.custom_minimum_size = Vector2(84, 40)
	_action.focus_mode = Control.FOCUS_NONE
	_action.add_theme_font_size_override("font_size", FONT_SIZE)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var outline := StyleBoxFlat.new()
		outline.bg_color = Color(INK, 0.12 if state in ["pressed", "hover_pressed"] else 0.06 if state == "hover" else 0.0)
		outline.set_corner_radius_all(10)
		outline.set_border_width_all(2)
		outline.border_color = INK
		outline.content_margin_left = 16
		outline.content_margin_right = 16
		_action.add_theme_stylebox_override(state, outline)
		_action.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", INK)
	_action.pressed.connect(_act)
	card.add_child(_action)
	_yes = _icon_button("ToastYes", CHECK_SVG, true)
	_yes.pressed.connect(_act)
	card.add_child(_yes)
	_no = _icon_button("ToastNo", CROSS_SVG, false)
	_no.pressed.connect(_decline)
	card.add_child(_no)
	_bar = ColorRect.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.color = BAR
	card.add_child(_bar)

func _ready() -> void:
	SafeArea.watch(self, _place)
	_place()

## Shows `line` now. `icon` is a picture (friend news) or a currency's name
## (CurrencyMark.FRUITS, CurrencyMark.POLLEN) for its mark. `action_text` with
## `action` adds a button that closes the pop-up and runs `action` through
## when_free with `ready`.
func post(line: String, icon: Variant = null, action_text: String = "", action: Callable = Callable(), ready: Callable = Callable(), decline: Callable = Callable(), decline_text: String = "") -> void:
	if line.is_empty(): return
	var entry := {"text": line, "icon": icon, "action_text": action_text if action.is_valid() else "", "action": action, "ready": ready, "decline": decline if action.is_valid() else Callable(), "decline_text": decline_text, "left": SHOW_SEC, "total": SHOW_SEC}
	if not showing() and _queue.is_empty():
		_show(entry)
		return
	if _showing() and _current.text == line:
		_show(entry)
		return
	for waiting_entry: Dictionary in _queue:
		if waiting_entry.text == line: return
	_queue.append(entry)
	if _queue.size() > QUEUE_MAX: _queue.remove_at(0)

## Closes the pop-up at once and forgets every waiting line.
func dismiss() -> void:
	_queue.clear()
	_close()

## Hands over the plain line showing now and stops showing it; the next waiting
## line shows after the pause. "" when the line showing has an action or none shows.
func take_plain() -> String:
	if not _showing() or not _current.action_text.is_empty(): return ""
	var line: String = _current.text
	_close()
	return line

## Hides the line showing and starts the pause before the next waiting one.
func _close() -> void:
	_current = {}
	_fade = 0
	_root.modulate.a = 1.0
	visible = false
	_gap = PAUSE_SEC

## Runs `action` now when `ready` says it may (or says nothing), else keeps it
## and runs it on the first frame it may, in place of any kept before.
func when_free(action: Callable, ready: Callable = Callable()) -> void:
	if not action.is_valid(): return
	if ready.is_valid() and ready.call() != true:
		_wanted = {"action": action, "ready": ready}
		return
	_wanted = {}
	action.call()

## Whether a View waits to run.
func waiting() -> bool:
	return not _wanted.is_empty()

## Drops every line with an action (showing or waiting) and a kept View, as when
## the player who got them is no longer the one signed in. Plain lines stay.
func drop_actions() -> void:
	_wanted = {}
	_queue = _queue.filter(func(entry: Dictionary) -> bool: return entry.action_text.is_empty())
	if showing() and not _current.action_text.is_empty(): _close()

## True while a line shows (or fades out).
func showing() -> bool:
	return visible and not _current.is_empty()

func _showing() -> bool:
	return showing() and _current.left > 0.0

func _show(entry: Dictionary) -> void:
	var appearing := not _showing()
	var was_visible := visible
	_current = entry
	text = entry.text
	visible = true
	if appearing and not _reduced():
		# A line that arrives while the last one fades out fades back in from there.
		if not was_visible: _root.modulate.a = 0.0
		_fade = 1
	else:
		_root.modulate.a = 1.0
		_fade = 0
	var news: bool = entry.icon != null
	_icon_disc.visible = news
	_icon.texture = entry.icon if entry.icon is Texture2D else null
	if is_instance_valid(_mark): _mark.free()
	if entry.icon is String:
		_mark = CurrencyMark.make(entry.icon, MARK_SIZE)
		_mark.position = Vector2.ONE * roundf((ICON_SIZE - MARK_SIZE) * 0.5)
		_mark.size = Vector2.ONE * MARK_SIZE
		_icon_disc.add_child(_mark)
	label.text = entry.text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if news else HORIZONTAL_ALIGNMENT_CENTER
	var icons := _icons(entry)
	_action.visible = not entry.action_text.is_empty() and not icons
	_action.text = entry.action_text
	_action.accessibility_name = "%s: %s" % [entry.action_text, entry.text] if _action.visible else ""
	_yes.visible = icons
	_no.visible = icons
	if icons:
		_yes.accessibility_name = "%s: %s" % [entry.action_text, entry.text]
		_no.accessibility_name = "%s: %s" % [entry.decline_text, entry.text]
	_place()

func _act() -> void:
	if not _showing(): return
	var action: Callable = _current.action
	var ready: Callable = _current.ready
	_close()
	when_free(action, ready)

## Whether a line wears the check and cross: it has an action and a decline.
func _icons(entry: Dictionary) -> bool:
	return not entry.is_empty() and (entry.action as Callable).is_valid() and (entry.decline as Callable).is_valid()

## The cross: closes the line and runs its decline at once (no waiting for a screen to be free).
func _decline() -> void:
	if not _showing() or not (_current.decline as Callable).is_valid(): return
	var decline: Callable = _current.decline
	_close()
	decline.call()

## A square icon button of the kit: the cream primary (the theme's own Button look) or the soft secondary.
func _icon_button(node_name: String, svg: String, primary: bool) -> Button:
	var button := Button.new()
	button.name = node_name
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(ICON_BUTTON, ICON_BUTTON)
	button.icon = _glyph(svg)
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.visible = false
	if primary:
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			# The kit's positive mint (cream would vanish on the cream card), pressed a shade deeper.
			var fill: Color = UiTokens.MINT if state == "normal" else UiTokens.MINT.lightened(0.15) if state == "hover" else UiTokens.MINT.darkened(0.15)
			button.add_theme_stylebox_override(state, ControlTheme.padded(ControlTheme.rounded(fill)))
			button.add_theme_color_override("icon_%s_color" % state, INK)
		button.add_theme_color_override("icon_focus_color", INK)
	else:
		ControlTheme.secondary(button)
	ControlTheme.icon_square(button, GLYPH)
	return button

static var _glyphs := {}

static func _glyph(svg: String) -> Texture2D:
	if not _glyphs.has(svg):
		var image := Image.new()
		image.load_svg_from_string(svg, 4.0)
		_glyphs[svg] = ImageTexture.create_from_image(image)
	return _glyphs[svg]

func _run_wanted() -> void:
	if _wanted.is_empty(): return
	var ready: Callable = _wanted.ready
	if not ready.is_valid() or not (_wanted.action as Callable).is_valid():
		_wanted = {}
		return
	if ready.call() != true: return
	var action: Callable = _wanted.action
	_wanted = {}
	action.call()

func _reduced() -> bool:
	return reduced_motion.is_valid() and Typed.equal(reduced_motion.call(), true)

## Sizes the card for its line and sets it in the safe area.
func _place() -> void:
	if not is_inside_tree() or _current.is_empty(): return
	var safe := SafeArea.rect(get_viewport())
	_header = in_header.is_valid() and Typed.equal(in_header.call(), true)
	var width := minf(HEADER_WIDTH, safe.size.x * 0.42) if _header else minf(WIDTH, safe.size.x - SIDE_GAP * 2.0)
	var news := _icon_disc.visible
	var left := 12.0 if news else 20.0
	var icons := _yes.visible
	var right := 12.0 if _action.visible or icons else 20.0
	var text_width := width - left - right
	var button := Vector2(ICON_BUTTON * 2.0 + ICON_BUTTON_GAP, ICON_BUTTON) if icons else _action.get_combined_minimum_size()
	if news: text_width -= ICON_SIZE + GAP
	if _action.visible or icons: text_width -= button.x + GAP
	text_width = maxf(text_width, 40.0)
	var font := label.get_theme_font("font")
	var text_height := ceilf(font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, text_width, FONT_SIZE).y)
	var height := maxf(maxf(HEIGHT, text_height + 24.0), ICON_BUTTON + 16.0 if icons else 0.0)
	card.size = Vector2(width, height)
	card.position = Vector2(safe.position.x + roundf((safe.size.x - width) * 0.5), safe.position.y + (HEADER_TOP if _header else TOP))
	# Placed by hand, not by a container. A wrapping label keeps the height it
	# measured at its last width as its minimum, so it gets the new width and
	# measures again before its height is set.
	_icon_disc.position = Vector2(left, roundf((height - ICON_SIZE) * 0.5))
	label.position = Vector2(left + (ICON_SIZE + GAP if news else 0.0), roundf((height - text_height) * 0.5))
	label.size = Vector2(text_width, label.size.y)
	label.update_minimum_size()
	label.size = Vector2(text_width, text_height)
	_action.size = button
	_action.position = Vector2(width - right - button.x, roundf((height - button.y) * 0.5))
	if icons:
		_yes.size = Vector2(ICON_BUTTON, ICON_BUTTON)
		_no.size = Vector2(ICON_BUTTON, ICON_BUTTON)
		_yes.position = _action.position
		_no.position = _action.position + Vector2(ICON_BUTTON + ICON_BUTTON_GAP, 0.0)
	_draw_bar()

func _draw_bar() -> void:
	var drains: bool = not _current.is_empty() and _current.icon != null and not _reduced()
	_bar.visible = drains
	if not drains: return
	var fraction := clampf(_current.left / maxf(_current.total, 0.001), 0.0, 1.0)
	_bar.position = Vector2(BAR_INSET, card.size.y - BAR_HEIGHT)
	_bar.size = Vector2(roundf((card.size.x - BAR_INSET * 2.0) * fraction), BAR_HEIGHT)

func _process(delta: float) -> void:
	_run_wanted()
	if _current.is_empty():
		if not _queue.is_empty():
			_gap -= delta
			if _gap <= 0.0: _show(_queue.pop_front())
		return
	if not visible: return
	if _fade != 0:
		if _reduced():
			_root.modulate.a = 1.0 if _fade > 0 else 0.0
		else:
			_root.modulate.a = clampf(_root.modulate.a + float(_fade) * delta / FADE_SEC, 0.0, 1.0)
		if _fade > 0 and _root.modulate.a >= 1.0: _fade = 0
		elif _fade < 0 and _root.modulate.a <= 0.0:
			_close()
			return
	if _fade < 0: return
	_current.left -= delta
	if _header != (in_header.is_valid() and Typed.equal(in_header.call(), true)): _place()
	_draw_bar()
	if _current.left > 0.0: return
	if _reduced():
		_close()
	else:
		_fade = -1
