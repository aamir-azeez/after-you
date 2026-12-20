extends RefCounted
## The one pair of big yes / no icon buttons every simple two-choice prompt wears: a mint check and a soft
## dark cross, square, thumb sized, the glyph filling most of the button. The toast (match found, your turn),
## InGameModal.add_actions(icons) and the friend request and duel invite rows all build them here, so size,
## colours, press feel and accessibility names never drift. Words stay on prompts that are not a plain yes/no
## about the thing shown (delete, leave, give up, report, block, a purchase, a choice between two outcomes).
const ControlTheme = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const INK := Color("193d39")
const SIZE := 68.0
const GLYPH := 56
const GAP := 10.0
## Chunky rounded strokes in the kit's line style (24 grid, round caps and joins), drawn in white and inked by the button.
const CHECK_SVG := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"><path d="M4.2 12.8 9.6 18.2 19.8 5.8"/></svg>'
const CROSS_SVG := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="3.6" stroke-linecap="round" stroke-linejoin="round"><path d="M5.5 5.5 18.5 18.5M18.5 5.5 5.5 18.5"/></svg>'
## The node group every check and cross joins; the shared-paths test counts on it.
const GROUP := "check_cross_button"

static var _glyphs := {}

## The check: the yes. `accessible` is what a screen reader says ("Accept: Match found").
static func check(node_name: String, accessible: String, on_press: Callable = Callable()) -> Button:
	return _make(node_name, CHECK_SVG, true, accessible, on_press)

## The cross: the no.
static func cross(node_name: String, accessible: String, on_press: Callable = Callable()) -> Button:
	return _make(node_name, CROSS_SVG, false, accessible, on_press)

## A row holding the check then the cross, for a card with no row of its own.
static func pair(yes_name: String, yes_accessible: String, on_yes: Callable, no_name: String, no_accessible: String, on_no: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(GAP))
	row.add_child(check(yes_name, yes_accessible, on_yes))
	row.add_child(cross(no_name, no_accessible, on_no))
	return row

## "Accept: Match found": the answer's words, then what it answers.
static func spoken(answer: String, about: String) -> String:
	return answer if about.is_empty() else "%s: %s" % [answer, about]

static func _make(node_name: String, svg: String, primary: bool, accessible: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.add_to_group(GROUP)
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(SIZE, SIZE)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.icon = glyph(svg)
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.accessibility_name = accessible
	button.tooltip_text = accessible
	if primary:
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			# The kit's positive mint (cream would vanish on a cream card), pressed a shade deeper.
			var fill: Color = UiTokens.MINT if state == "normal" else UiTokens.MINT.lightened(0.15) if state == "hover" else UiTokens.MINT.darkened(0.15)
			button.add_theme_stylebox_override(state, ControlTheme.padded(ControlTheme.rounded(fill)))
			button.add_theme_color_override("icon_%s_color" % state, INK)
		button.add_theme_color_override("icon_focus_color", INK)
	else:
		ControlTheme.secondary(button)
	ControlTheme.icon_square(button, GLYPH)
	if on_press.is_valid(): button.pressed.connect(on_press)
	return button

static func glyph(svg: String) -> Texture2D:
	if not _glyphs.has(svg):
		var image := Image.new()
		image.load_svg_from_string(svg, 4.0)
		_glyphs[svg] = ImageTexture.create_from_image(image)
	return _glyphs[svg]
