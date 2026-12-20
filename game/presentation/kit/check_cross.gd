extends RefCounted
## The one pair of big yes / no icon buttons every simple two-choice prompt wears: a mint check and a soft
## dark cross, square, thumb sized, the glyph filling most of the button. The toast (match found, your turn),
## InGameModal.add_actions(icons) and the friend request and duel invite rows all build them here, so size,
## colours, press feel and accessibility names never drift. Each can carry a short word beside its icon ("Play",
## "Not now") and drops it for the bare icon when it is too narrow. Prompts that are not a plain yes/no about the
## thing shown (delete, leave, give up, report, block, a purchase, a choice between two outcomes) keep word buttons.
const ControlTheme = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const INK := Color("193d39")
const SIZE := 68.0
const GLYPH := 56
const GAP := 10.0
## A button's word: its size, the icon beside it, and the room around them.
const WORDS_SIZE := 22
const ICON_WITH_WORDS := 32.0
const ICON_GAP := 10.0
const WORDS_PAD := 16.0
## A list row's buttons (no width of their own) show their words from this screen width.
const ROW_WORDS_SCREEN := 760.0
## Chunky rounded strokes in the kit's line style (24 grid, round caps and joins), drawn in white and inked by the button.
const CHECK_SVG := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"><path d="M4.2 12.8 9.6 18.2 19.8 5.8"/></svg>'
const CROSS_SVG := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"><path d="M5.5 5.5 18.5 18.5M18.5 5.5 5.5 18.5"/></svg>'
## The node group every check and cross joins; the shared-paths test counts on it.
const GROUP := "check_cross_button"

static var _glyphs := {}

## The check: the yes. `accessible` is what a screen reader says ("Accept: Match found"). `words` is the short word beside
## the icon ("Play"); without it, or where the button is too narrow for it, the button is the icon alone.
static func check(node_name: String, accessible: String, on_press: Callable = Callable(), words: String = "") -> Button:
	return _make(node_name, CHECK_SVG, true, accessible, on_press, words)

## The cross: the no.
static func cross(node_name: String, accessible: String, on_press: Callable = Callable(), words: String = "") -> Button:
	return _make(node_name, CROSS_SVG, false, accessible, on_press, words)

## A row holding the check then the cross, filling its card: two equal halves with the normal gap, each wearing its
## word when the half is wide enough and the icon alone when it is not.
static func pair(yes_name: String, yes_accessible: String, on_yes: Callable, no_name: String, no_accessible: String, on_no: Callable, yes_words: String = "", no_words: String = "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", int(GAP))
	var yes := check(yes_name, yes_accessible, on_yes, yes_words)
	var no := cross(no_name, no_accessible, on_no, no_words)
	for button: Button in [yes, no]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.set_meta("fill", true)
	yes.set_meta("twin", no)
	no.set_meta("twin", yes)
	row.add_child(yes)
	row.add_child(no)
	return row

## "Accept: Match found": the answer's words, then what it answers.
static func spoken(answer: String, about: String) -> String:
	return answer if about.is_empty() else "%s: %s" % [answer, about]

## Makes `button` a square of `side` with its glyph filling most of it (the toast wears them bigger).
static func square(button: Button, side: float) -> void:
	button.custom_minimum_size = Vector2(side, side)
	button.set_meta("side", side)
	ControlTheme.icon_square(button, roundf(side * GLYPH / SIZE))

## Whether `button` shows its word now (an icon-only button never does).
static func wordy(button: Button) -> bool:
	return not button.text.is_empty()

## The width a button needs to show its word beside the icon, or its twin's if that is wider (the pair flips together).
static func words_width(button: Button) -> float:
	var need := _own_width(button)
	var twin: Variant = button.get_meta("twin", null)
	if twin is Button and is_instance_valid(twin): need = maxf(need, _own_width(twin as Button))
	return need

static func _own_width(button: Button) -> float:
	var words := str(button.get_meta("words", ""))
	if words.is_empty(): return SIZE
	var font := button.get_theme_font("font")
	return ICON_WITH_WORDS + ICON_GAP + font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, WORDS_SIZE).x + WORDS_PAD * 2.0

## Picks icon or icon plus word from the width the button has. A pair half or a toast gives it a width and the word shows
## when that width holds it; a button in a list row has no width of its own, so it shows its word when the screen is wide
## enough for a whole row of them (ROW_WORDS_SCREEN) and takes the room it needs, otherwise it stays the square.
static func fit(button: Button) -> void:
	var words := str(button.get_meta("words", ""))
	if words.is_empty(): return
	var show := false
	if bool(button.get_meta("fill", false)):
		show = button.size.x >= words_width(button)
	elif button.is_inside_tree():
		show = SafeArea.rect(button.get_viewport()).size.x >= ROW_WORDS_SCREEN
	_apply(button, show)

static func _apply(button: Button, show: bool) -> void:
	if wordy(button) == show and button.has_meta("fitted"): return
	button.set_meta("fitted", true)
	button.text = str(button.get_meta("words")) if show else ""
	var side := float(button.get_meta("side", SIZE))
	var glyph_side := ICON_WITH_WORDS if show else roundf(side * GLYPH / SIZE)
	var pad := WORDS_PAD if show else maxf(0.0, (side - glyph_side) / 2.0)
	button.add_theme_constant_override("icon_max_width", int(glyph_side))
	# With a word the icon sits at the left edge (its own Mark node) and the word centres; alone the icon is the button's.
	button.icon = null if show else glyph(str(button.get_meta("svg")))
	var mark := button.get_node_or_null("Mark") as TextureRect
	if mark == null:
		mark = TextureRect.new()
		mark.name = "Mark"
		mark.texture = glyph(str(button.get_meta("svg")))
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mark.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
		button.add_child(mark)
		button.draw.connect(_tint_mark.bind(button, mark))
	mark.visible = show
	mark.size = Vector2.ONE * glyph_side
	mark.position = Vector2(pad, (side - glyph_side) / 2.0)
	button.add_theme_constant_override("h_separation", int(ICON_GAP))
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var style := button.get_theme_stylebox(state).duplicate()
		ControlTheme.padded(style, pad, pad if not show else (side - glyph_side) / 2.0)
		# The word centres in what the icon leaves.
		if show: style.content_margin_left = pad + glyph_side + ICON_GAP
		button.add_theme_stylebox_override(state, style)
	if not bool(button.get_meta("fill", false)):
		button.custom_minimum_size.x = _own_width(button) if show else side

## The mark wears the word's own colour in every state (ink, or cream on the cross until hover or press turns its fill light).
static func _tint_mark(button: Button, mark: TextureRect) -> void:
	var resting: bool = button.get_draw_mode() == BaseButton.DRAW_NORMAL
	mark.modulate = button.get_theme_color("font_color" if resting else "font_hover_color") if not button.disabled else Color(1, 1, 1, 0.5)

static func _make(node_name: String, svg: String, primary: bool, accessible: String, on_press: Callable, words: String = "") -> Button:
	var button := Button.new()
	button.name = node_name
	button.add_to_group(GROUP)
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.icon = glyph(svg)
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.accessibility_name = accessible
	button.tooltip_text = accessible
	button.set_meta("words", words)
	button.set_meta("svg", svg)
	button.add_theme_font_size_override("font_size", WORDS_SIZE)
	if primary:
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			# The kit's positive mint (cream would vanish on a cream card), pressed a shade deeper.
			var fill: Color = UiTokens.MINT if state == "normal" else UiTokens.MINT.lightened(0.15) if state == "hover" else UiTokens.MINT.darkened(0.15)
			button.add_theme_stylebox_override(state, ControlTheme.padded(ControlTheme.rounded(fill)))
			button.add_theme_color_override("font_%scolor" % ("" if state == "normal" else state + "_"), INK)
			button.add_theme_color_override("icon_%s_color" % state, INK)
		button.add_theme_color_override("font_focus_color", INK)
		button.add_theme_color_override("icon_focus_color", INK)
	else:
		ControlTheme.secondary(button)
	square(button, SIZE)
	if not words.is_empty():
		button.tree_entered.connect(fit.bind(button))
		button.resized.connect(fit.bind(button))
	if on_press.is_valid(): button.pressed.connect(on_press)
	return button

static func glyph(svg: String) -> Texture2D:
	if not _glyphs.has(svg):
		var image := Image.new()
		image.load_svg_from_string(svg, 4.0)
		_glyphs[svg] = ImageTexture.create_from_image(image)
	return _glyphs[svg]
