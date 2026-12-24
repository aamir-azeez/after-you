extends Control
## The room page's chat drawer (boards 4b and 4c): closed by default, a small tab on the left edge carries an unread dot; the
## tab or a swipe from the left edge opens it, the tab (now an arrow) or a swipe back closes it. It floats over the page, so
## nothing else on the page moves. Inside: the room's typed messages (the friend's cream on the left, yours teal on the
## right) and the one typed field (typed_chat_field.gd). Sends go through typed_chat_flow.gd, the same as in a level.
const UiTokens = preload("res://presentation/ui_tokens.gd")
const BackLayers = preload("res://presentation/back_layers.gd")
const ChatBubble = preload("res://presentation/chat_bubble.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Rules = preload("res://presentation/typed_chat_rules.gd")
const Field = preload("res://presentation/typed_chat_field.gd")
const LongPress = preload("res://presentation/long_press.gd")
const Safety = preload("res://presentation/typed_chat_safety.gd")
const CHAT_ICON = preload("res://assets/ui/chat.svg")
const PANEL := Color("12302d")
const EDGE := Color("2c5a52")
const MINE := Color("2d6b5e")
const TAB_W := 68.0
const TAB_H := 132.0
const EDGE_STRIP := 28.0
const SWIPE := 36.0
const SLIDE_SECONDS := 0.2
const POLL_SECONDS := 1.5
signal opened
signal closed
var flow: RefCounted
var partner := ""
var reduced_motion := false
## Callable(): the screen's own block question for this room's friend (the sheet's Block).
var block: Callable
var field: Field
var _panel: PanelContainer
var _tab: Button
var _dot: Label
var _list: VBoxContainer
var _scroll: ScrollContainer
var _strip: Control
var _open := false
var _seen := 0
var _held_ids := ""
var _poll := 0.0
var _swipe_from := Vector2.ZERO
var _swiping := false
var _tween: Tween
var _sheet: CanvasLayer

func _init() -> void:
	name = "TypedChatDrawer"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## Builds the drawer for `typed_flow` (typed_chat_flow.gd); `partner_name` heads the field's hint. The flow keeps whether it
## was open, what it had shown and the words being typed, across a page redraw.
func build(typed_flow: RefCounted, partner_name: String) -> void:
	flow = typed_flow
	partner = partner_name
	_seen = flow.drawer_seen
	var start_open: bool = flow.drawer_open
	flow.status_changed.connect(apply_mode)
	flow.messages_changed.connect(_refresh_messages)
	_panel = PanelContainer.new()
	_panel.name = "DrawerPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var look := ControlTheme.rounded(PANEL, 28, EDGE)
	look.set_border_width_all(2)
	look.corner_radius_top_left = 0
	look.corner_radius_bottom_left = 0
	look.content_margin_left = 20
	look.content_margin_right = 20
	look.content_margin_top = 14
	look.content_margin_bottom = 14
	_panel.add_theme_stylebox_override("panel", look)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_panel.add_child(column)
	_scroll = ScrollContainer.new()
	_scroll.name = "DrawerScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	ControlTheme.touch_scroll(_scroll)
	column.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "DrawerMessages"
	_list.add_theme_constant_override("separation", 10)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.alignment = BoxContainer.ALIGNMENT_END
	_scroll.add_child(_list)
	field = Field.new(PlayerCopy.TYPED_WRITE_TO % (partner if not partner.is_empty() else "your friend"), 72.0, 26)
	column.add_child(field)
	field.narrow()
	field.input.resized.connect(func() -> void: field.set_placeholder(_hint()))
	_panel.clip_contents = true
	field.submitted.connect(_send)
	field.input.text = flow.draft
	field.input.caret_column = flow.draft_caret
	field.set_busy(flow.sending)
	field.input.text_changed.connect(func(text: String) -> void: flow.draft = text)
	field.input.tree_exiting.connect(_keep_typing)
	flow.send_ended.connect(_sent)
	field.shield_tapped.connect(func() -> void: if flow.toast.is_valid(): flow.toast.call(PlayerCopy.TYPED_STRANGER_RULES))
	field.paused_tapped.connect(func() -> void: if flow.toast.is_valid(): flow.toast.call(field.paused_note()))
	_strip = Control.new()
	_strip.name = "DrawerEdge"
	_strip.mouse_filter = Control.MOUSE_FILTER_STOP
	_strip.gui_input.connect(_edge_input)
	add_child(_strip)
	_tab = Button.new()
	_tab.name = "DrawerTab"
	_tab.focus_mode = Control.FOCUS_NONE
	_tab.custom_minimum_size = Vector2(TAB_W, TAB_H)
	var tab_look := ControlTheme.rounded(PANEL, 26, EDGE)
	tab_look.set_border_width_all(2)
	tab_look.corner_radius_top_left = 0
	tab_look.corner_radius_bottom_left = 0
	for state in ["normal", "hover", "pressed", "focus"]: _tab.add_theme_stylebox_override(state, tab_look)
	_tab.pressed.connect(toggle)
	_tab.gui_input.connect(_edge_input)
	var icon := TextureRect.new()
	icon.name = "TabIcon"
	icon.texture = CHAT_ICON
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 10
	icon.offset_right = -10
	icon.offset_top = 38
	icon.offset_bottom = -38
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab.add_child(icon)
	var arrow := Control.new()
	arrow.name = "TabArrow"
	arrow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.visible = false
	arrow.draw.connect(func() -> void:
		var c := arrow.size * 0.5
		arrow.draw_polyline(PackedVector2Array([c + Vector2(5, -14), c + Vector2(-5, 0), c + Vector2(5, 14)]), UiTokens.CREAM, 4.0, true))
	_tab.add_child(arrow)
	_dot = Label.new()
	_dot.name = "TabUnread"
	_dot.visible = false
	_dot.add_theme_font_size_override("font_size", 16)
	_dot.add_theme_color_override("font_color", Color("21403a"))
	_dot.add_theme_stylebox_override("normal", ControlTheme.rounded(Color("f2b64b"), 13))
	_dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dot.custom_minimum_size = Vector2(26, 26)
	_dot.position = Vector2(TAB_W - 22.0, -12.0)
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab.add_child(_dot)
	add_child(_tab)
	resized.connect(_layout)
	_refresh_messages()
	apply_mode()
	_layout()
	_open = start_open
	_slide_to(1.0 if _open else 0.0)
	if _open:
		BackLayers.add(self, close)
		_mark_seen()
		# The redraw that just took the field away gives the typing back.
		if flow.typing_cut_at == Engine.get_process_frames() and field.input.is_visible_in_tree(): field.input.grab_focus()
	set_process(true)

## The field goes (its page is redrawn, or left): where the caret was, and whether it was being typed in.
func _keep_typing() -> void:
	flow.draft_caret = field.input.caret_column
	flow.typing_cut_at = Engine.get_process_frames() if field.input.has_focus() else -1

## Whether a card of the drawer's own (Report or Block) is up: a page redraw waits for it.
func card_open() -> bool:
	return get_children().any(func(child: Node) -> bool: return child is CanvasLayer and not child.is_queued_for_deletion())

## "Write to <name>", or "Write here" when the name would be cut off in the narrow field.
func _hint() -> String:
	var line: String = PlayerCopy.TYPED_WRITE_TO % (partner if not partner.is_empty() else "your friend")
	var edit: LineEdit = field.input
	if edit.size.x <= 0.0: return line
	var wide := edit.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	# The edit also keeps room for its padding and the shield: a name that fits only barely is cut off.
	return line if wide + 72.0 <= edit.size.x else PlayerCopy.TYPED_WRITE_SHORT

func is_open() -> bool:
	return _open

func seen_id() -> int:
	return _seen

func panel_width() -> float:
	return clampf(size.x * 0.24, 300.0, 460.0)

func panel_height() -> float:
	return clampf(size.y * 0.5, 280.0, 560.0)

func _top() -> float:
	return clampf(size.y * 0.24, 150.0, 300.0)

## Where the panel sits at a slide of 0 (closed: only the tab shows) to 1 (open). Closed it is hidden: beside a camera cutout
## the page starts further in, and the panel's end would show in the strip. It shows from the moment it starts to open, since
## a hidden list has no height to scroll to its newest line.
func _slide_to(slide: float) -> void:
	var width := panel_width()
	_panel.visible = _open or slide > 0.0
	_panel.position = Vector2(-width * (1.0 - slide), _top())
	_tab.position = Vector2(_panel.position.x + width, _top() + 20.0)
	_tab.get_node("TabIcon").visible = slide < 0.5
	_tab.get_node("TabArrow").visible = slide >= 0.5
	_slide = slide

var _slide := 0.0
var _opened_at := -1000

func _layout() -> void:
	if _panel == null: return
	_panel.size = Vector2(panel_width(), panel_height())
	# Messages sit at the foot of the list, nearest the field.
	_list.custom_minimum_size.y = maxf(0.0, panel_height() - 28.0 - 72.0 - 12.0 - 8.0)
	_strip.position = Vector2(0, _top())
	_strip.size = Vector2(EDGE_STRIP, panel_height())
	_strip.visible = not _open
	_slide_to(_slide)

func toggle() -> void:
	# The release that ends a swipe which just opened it is not a tap.
	if Time.get_ticks_msec() - _opened_at < 350: return
	if _open: close()
	else: open()

func open() -> void:
	if _open: return
	_open = true
	BackLayers.add(self, close)
	_opened_at = Time.get_ticks_msec()
	flow.drawer_open = true
	_strip.visible = false
	_mark_seen()
	_move(1.0)
	opened.emit()
	_scroll_down.call_deferred()
	if flow != null: flow.ready()
	_tab.accessibility_name = PlayerCopy.QUICK_CHAT_CLOSE

func close() -> void:
	if not _open: return
	_open = false
	BackLayers.remove(self)
	flow.drawer_open = false
	_strip.visible = true
	field.input.release_focus()
	_move(0.0)
	closed.emit()
	_tab.accessibility_name = PlayerCopy.TYPED_CHAT_TAB

func _move(target: float) -> void:
	if _tween != null and _tween.is_valid(): _tween.kill()
	if reduced_motion or not is_inside_tree():
		_slide_to(target)
		return
	_slide_to(_slide)
	_tween = create_tween()
	_tween.tween_method(_slide_to, _slide, target, SLIDE_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## A drag from the left edge opens the drawer; a drag left on the open panel closes it.
func _edge_input(event: InputEvent) -> void:
	_drag_input(event, true)

func _drag_input(event: InputEvent, from_edge: bool) -> void:
	var pressed := false
	var released := false
	var at := Vector2.ZERO
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = event.pressed
		released = not event.pressed
		at = event.global_position
	elif event is InputEventScreenTouch:
		pressed = event.pressed
		released = not event.pressed
		at = event.position
	elif event is InputEventMouseMotion and _swiping:
		_check_swipe(event.global_position, from_edge)
		return
	elif event is InputEventScreenDrag and _swiping:
		_check_swipe(event.position, from_edge)
		return
	if pressed:
		_swipe_from = at
		_swiping = true
	elif released:
		_swiping = false

func _check_swipe(at: Vector2, from_edge: bool) -> void:
	var dx := at.x - _swipe_from.x
	if from_edge and dx >= SWIPE:
		_swiping = false
		open()

func _input(event: InputEvent) -> void:
	# A swipe back over the open panel (its own children take the touch first, so the panel watches here).
	if not _open or _panel == null: return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _panel.get_global_rect().has_point(event.global_position): _swipe_from = event.global_position; _swiping = true
		elif not event.pressed: _swiping = false
	elif event is InputEventMouseMotion and _swiping and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if event.global_position.x - _swipe_from.x <= -SWIPE * 2.0 and not field.input.has_focus():
			_swiping = false
			close()

func _process(delta: float) -> void:
	if flow == null: return
	_poll += delta
	if _poll < POLL_SECONDS: return
	_poll = 0.0
	if _open: flow.ready()
	_refresh_messages()

func apply_mode() -> void:
	var now: String = flow.mode()
	var restricted: Dictionary = flow.status.get("restricted", {}) if flow.status is Dictionary else {}
	field.set_mode(now, restricted)
	field.set_shield(Rules.shielded(flow.tier()))
	field.set_placeholder(_hint())

## By the friend's newest line: one of theirs may still arrive with a lower id than your own last one.
func _mark_seen() -> void:
	var messages: Array = flow.messages()
	_seen = maxi(_seen, int(Rules.last_from_friend(messages).get("id", 0)))
	flow.drawer_seen = _seen
	_update_dot(messages)

func _update_dot(messages: Array) -> void:
	var count := Rules.unread(messages, _seen) if not _open else 0
	_dot.visible = count > 0
	_dot.text = str(mini(count, 9))
	_tab.accessibility_name = PlayerCopy.TYPED_CHAT_TAB_UNREAD % count if count > 0 else PlayerCopy.TYPED_CHAT_TAB

func unread_count() -> int:
	return Rules.unread(flow.messages(), _seen) if not _open else 0

## Redraws the list when the room's messages changed.
func _refresh_messages() -> void:
	var messages: Array = flow.messages()
	var key := ",".join(messages.map(func(message: Dictionary) -> String: return str(message.id)))
	apply_mode()
	if _open: _mark_seen()
	else: _update_dot(messages)
	if key == _held_ids: return
	_held_ids = key
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for message: Dictionary in messages:
		_list.add_child(_message_row(message))
	_scroll_down.call_deferred()

func _message_row(message: Dictionary) -> Control:
	var mine := bool(message.get("mine", false))
	var row := HBoxContainer.new()
	row.name = "DrawerMessage%d" % int(message.get("id", 0))
	row.alignment = BoxContainer.ALIGNMENT_END if mine else BoxContainer.ALIGNMENT_BEGIN
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ControlTheme.rounded(MINE if mine else Color("fff6e2"), 28, Color("4c8a7b") if mine else ChatBubble.EDGE)
	look.set_border_width_all(2)
	look.content_margin_left = 16
	look.content_margin_right = 16
	look.content_margin_top = 8
	look.content_margin_bottom = 8
	pill.add_theme_stylebox_override("panel", look)
	var label := Label.new()
	label.name = "Text"
	label.text = ChatBubble.glue_numbers(str(message.text))
	label.add_theme_font_size_override("font_size", 24)
	# One line when it fits; a long line wraps at the room the panel leaves (a wrapping label in a shrinking pill has no width).
	var room := panel_width() - 40.0 - 32.0 - 10.0
	var wide := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	if wide > room:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = room
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	label.add_theme_color_override("font_color", UiTokens.CREAM if mine else ChatBubble.INK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(label)
	# A long press on the friend's line offers Report and Block (PASS: a drag over it still scrolls the list).
	if not mine:
		pill.mouse_filter = Control.MOUSE_FILTER_PASS
		LongPress.attach(pill, report_menu.bind(message))
	pill.custom_minimum_size.x = 0
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	row.add_child(pill)
	return row

## Report and Block for one of the friend's messages.
func report_menu(message: Dictionary) -> void:
	if is_instance_valid(_sheet): return
	_sheet = Safety.open(self, flow, message, partner, block)

## To the newest line, again once the list has its final height (a redraw lays out a frame later).
func _scroll_down() -> void:
	if not is_instance_valid(_scroll): return
	_scroll_to_end()
	if not is_inside_tree(): return
	if not get_tree().process_frame.is_connected(_scroll_to_end): get_tree().process_frame.connect(_scroll_to_end, CONNECT_ONE_SHOT)

## A method, not a lambda: a method connection drops itself when the drawer is freed before the frame ends.
func _scroll_to_end() -> void:
	if is_instance_valid(_scroll): _scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)

func _send(text: String) -> void:
	field.set_busy(true)
	flow.send(text, _tab)

func _sent(result: Dictionary) -> void:
	apply_mode()
	field.finish(result.ok, str(result.get("line", "")), flow.draft)
	if result.ok: _refresh_messages()
