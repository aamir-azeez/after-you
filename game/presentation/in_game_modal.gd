extends Control
## Shared in-game pop-up used across After You: a dimmed backdrop that blocks
## the page behind it, a teal panel with a heading and a quiet Close button,
## optional body text or fields, and a quiet teal Cancel beside a cream main action.
## An action that can't be undone swaps them (add_actions destructive): Cancel
## is the cream button and the action itself is coral; coral is for that alone.
## The frame values are UiTokens CARD_*; the card rises in and fades out
## (rise_in), at once under Reduce motion.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const BackLayers = preload("res://presentation/back_layers.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const TouchInput = preload("res://presentation/touch_input.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const KeyboardLift = preload("res://presentation/kit/keyboard_lift.gd")
const CloseX = preload("res://presentation/kit/close_x.gd")
const CheckCross = preload("res://presentation/kit/check_cross.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const CREAM := UiTokens.CREAM
const MUTED := Color("afc6be")

signal closed

## Whether Reduce motion is on; Main sets it. Unset (a test, a tool) means no motion.
static var reduced_motion: Callable

## True when cards move: a Reduce motion answer exists and says off.
static func motion_on() -> bool:
	return reduced_motion.is_valid() and not bool(reduced_motion.call())

## The one card entrance (every card, this one and the chapter cards): `holder`
## rises UiTokens.CARD_RISE while it fades in. Nothing under Reduce motion.
static func rise_in(holder: Control) -> void:
	if motion_on(): rise(holder)

## The rise itself, for a screen that has its own Reduce motion answer (a level scene, where Main's is not set).
## It moves only what is drawn (offset_transform): moving `position` before the first layout would
## keep the holder at the size it had while its text was still wrapping, and drop the card off screen.
static func rise(holder: Control) -> void:
	if not holder.is_inside_tree(): return
	holder.offset_transform_enabled = true
	holder.offset_transform_position.y = UiTokens.CARD_RISE
	holder.modulate.a = 0.0
	var tween := holder.create_tween().set_parallel(true)
	tween.tween_property(holder,"offset_transform_position:y",0.0,UiTokens.CARD_IN_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(holder,"modulate:a",1.0,UiTokens.CARD_IN_FADE)

var content: VBoxContainer
## The heading row (titles, then Close), its title, and its subtitle (null when
## opened without one). A card may add to the row or change the words.
var header: HBoxContainer
var title_label: Label
var subtitle_label: Label
## Asked first by Back (Android Back and Escape): true when the card took a step
## back inside itself and stays open. Close always closes.
var back_step: Callable
var heading_font: FontVariation
var _panel: PanelContainer
var _center: CenterContainer
var _close_button: Control
var _opener: Control
var _closing := false
var _lifted := 0.0

static func open(parent: Control, node_name: String, heading: String, subtitle: String = "", opener: Control = null) -> Control:
	var modal: Control = LazyScripts.fetch("res://presentation/in_game_modal.gd").new()
	modal.name = node_name
	modal._opener = opener
	parent.add_child(modal)
	modal._build(heading, subtitle)
	return modal

func _build(heading: String, subtitle: String) -> void:
	BackLayers.add(self, go_back)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Theme.new()
	var body := FontVariation.new()
	body.base_font = preload("res://assets/fonts/nunito.ttf")
	body.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):600.0}
	theme.default_font = body
	theme.default_font_size = 20
	theme.set_color("font_color","Label",CREAM)
	ThemeRules.install_buttons(theme)
	heading_font = FontVariation.new()
	heading_font.base_font = preload("res://assets/fonts/fredoka.ttf")
	heading_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):600.0}
	var shade := ColorRect.new()
	shade.color = UiTokens.CARD_DIM
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	# The dim reaches every screen edge, under a camera cutout too, even when the
	# modal sits in an inset content root; the panel stays in the parent's safe rect.
	SafeArea.bleed(shade)
	add_child(shade)
	_center = CenterContainer.new()
	_center.name = "ModalCenter"
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_center)
	_panel = PanelContainer.new()
	_panel.name = "ModalPanel"
	_panel.custom_minimum_size.x = clampf(get_viewport_rect().size.x - 48.0,280.0,500.0)
	_panel.add_theme_stylebox_override("panel",ThemeRules.card_surface())
	_center.add_child(_panel)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation",10)
	_panel.add_child(content)
	header = HBoxContainer.new()
	header.add_theme_constant_override("separation",12)
	content.add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation",2)
	header.add_child(titles)
	title_label = label(heading,UiTokens.CARD_TITLE_SIZE,titles)
	title_label.add_theme_font_override("font",heading_font)
	title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	if not subtitle.is_empty():
		subtitle_label = label(subtitle,17,titles)
		subtitle_label.add_theme_color_override("font_color",MUTED)
	_close_button = CloseX.make(func(): close())
	header.add_child(_close_button)
	rise_in(_center)

## The heading as one line: `icon` before the title and `line` after it, in
## place of the subtitle under it (a sheet whose rows need the height). Returns the line's label.
func heading_line(icon: Texture2D, line: String) -> Label:
	var row := HBoxContainer.new()
	row.name = "ModalHeadingLine"
	row.add_theme_constant_override("separation",14)
	var titles := title_label.get_parent()
	titles.add_child(row)
	titles.move_child(row,0)
	var mark := TextureRect.new()
	mark.name = "ModalHeadingIcon"
	mark.texture = icon
	mark.modulate = CREAM
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(28,28)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(mark)
	title_label.reparent(row)
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if is_instance_valid(subtitle_label): subtitle_label.queue_free()
	subtitle_label = label(line,17,row)
	subtitle_label.name = "ModalHeadingText"
	subtitle_label.add_theme_color_override("font_color",MUTED)
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	subtitle_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtitle_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return subtitle_label

## Hides the boxed X, for a card whose own cross already does the same.
func hide_close() -> void:
	if is_instance_valid(_close_button): _close_button.visible = false
	refresh_focus_order()

## A wider panel for content laid out in rows, still inside the screen edges.
func widen(width: float) -> void:
	_panel.custom_minimum_size.x = clampf(get_viewport_rect().size.x - 48.0, 280.0, width)

func label(text: String, size: int = 19, parent: Node = null) -> Label:
	var value := Label.new()
	value.text = text
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value.add_theme_font_size_override("font_size",size)
	(parent if parent != null else content).add_child(value)
	return value

## An empty cancel_label makes a one-button card: no Cancel button, the primary fills the row.
## `icons` is for a plain yes/no about what the card shows: the kit's check (the primary) and cross (the cancel)
## fill the card's width as two halves, each with its word beside the icon (the icon alone where the half is too narrow). Never with a destructive action.
func add_actions(primary_label: String, primary: Callable, cancel_label: String = "Cancel", destructive: bool = false, icons: bool = false) -> Button:
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	content.add_child(gap)
	if icons and not cancel_label.is_empty() and not destructive:
		var about: String = title_label.text if title_label != null else ""
		var pair := CheckCross.pair("ModalConfirm", CheckCross.spoken(primary_label, about), primary, "ModalCancel", CheckCross.spoken(cancel_label, about), func(): close(), primary_label, cancel_label)
		content.add_child(pair)
		# The cross closes the card exactly as the X does, so the X is dropped (back and the dim still close it).
		hide_close()
		return pair.get_child(0)
	var footer := BoxContainer.new()
	footer.vertical = _panel.custom_minimum_size.x < 360.0
	footer.add_theme_constant_override("separation",14)
	content.add_child(footer)
	if not cancel_label.is_empty():
		var cancel := Button.new()
		cancel.name = "ModalCancel"
		cancel.text = cancel_label
		cancel.custom_minimum_size.y = UiTokens.CARD_BUTTON_HEIGHT
		cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cancel.pressed.connect(func(): close())
		# Quiet teal when nothing is lost; a destructive card keeps Cancel cream beside its coral action.
		if not destructive: ThemeRules.secondary(cancel)
		footer.add_child(cancel)
	var confirm := Button.new()
	confirm.name = "ModalConfirm"
	confirm.text = primary_label
	confirm.custom_minimum_size.y = UiTokens.CARD_BUTTON_HEIGHT
	confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm.pressed.connect(primary)
	if destructive: ThemeRules.danger(confirm)
	footer.add_child(confirm)
	refresh_focus_order()
	return confirm

## Back: a step inside the card when it has one, otherwise close.
func go_back() -> void:
	if _closing: return
	if back_step.is_valid() and back_step.call(): return
	close()

## Keeps keyboard focus inside the modal, on the controls that show. A card that
## adds, shows or hides buttons calls it again.
func refresh_focus_order() -> void:
	var order: Array[Control] = []
	for control: Control in find_children("*","Control",true,false):
		if (control is LineEdit or control is Button) and _shown_in_card(control): order.append(control)
	for index in range(order.size()):
		order[index].focus_next = order[index].get_path_to(order[(index + 1) % order.size()])
		order[index].focus_previous = order[index].get_path_to(order[(index - 1 + order.size()) % order.size()])

## Visible within this card, whatever the screen behind it shows.
func _shown_in_card(control: Control) -> bool:
	var node: Node = control
	while node != null and node != self:
		if node is CanvasItem and not (node as CanvasItem).visible: return false
		node = node.get_parent()
	return true

func close(restore_focus: bool = true) -> void:
	if _closing: return
	_closing = true
	var opener := _opener
	_opener = null
	queue_free()
	closed.emit()
	if restore_focus and is_instance_valid(opener) and opener.is_inside_tree(): opener.grab_focus()

func _input(event: InputEvent) -> void:
	if not _closing and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		go_back()

func _process(_delta: float) -> void:
	# Android's on-screen keyboard covers the bottom of the window; lift the
	# panel so a field and its buttons stay visible while typing.
	var lift := -KeyboardLift.cover(get_viewport())
	# Tapping Save takes focus from the field and closes the keyboard; the
	# panel holds still until the finger lifts, or the release would miss.
	if lift != _lifted and not TouchInput.press_held(self):
		_lifted = lift
		_center.offset_bottom = lift
