extends CanvasLayer
const ThemeRules = preload("res://presentation/control_theme.gd")
const BACK_ICON = preload("res://assets/ui/back.svg")
const SafeArea = preload("res://presentation/safe_area.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const RefreshClock = preload("res://services/refresh_schedule.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
signal closed
var client: RefCounted
var accepted := false
var allow_mutations := true
## Whether the friend's request can be played again here: not in a hard run (relay_preview.gd _open_redo).
var offer_play := true
var _owner: Dictionary = {}
var _content: VBoxContainer
var _margin: MarginContainer
var _alive := true
var _busy := false
var _foreground := true

func _ready() -> void:
	layer = 51
	_owner = client._context()
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = Theme.new()
	var body := FontVariation.new()
	body.base_font = preload("res://assets/fonts/nunito.ttf")
	body.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):600.0}
	root.theme.default_font = body
	root.theme.default_font_size = 20
	root.theme.set_color("font_color","Label",Color("eceddb"))
	ThemeRules.install_buttons(root.theme)
	add_child(root)
	var shade := ColorRect.new()
	shade.color = Color("123936")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	# Under a camera cutout too, like every full-screen dim (SafeArea.bleed).
	SafeArea.bleed(shade)
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation",12)
	_margin.add_child(layout)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation",12)
	scroll.add_child(_content)
	_button("Back",close,layout)
	SafeArea.watch(self,_layout)
	_layout()
	_render()
	await _refresh()

func _layout() -> void:
	var rect := get_viewport().get_visible_rect()
	var safe := SafeArea.rect(get_viewport())
	var side := maxi(20,int((safe.size.x-680)*0.5))
	SafeArea.pad(_margin,rect,safe,side,24,side,24)

func _current() -> bool: return _alive and is_inside_tree() and not _owner.is_empty() and client._context() == _owner
func _process(_delta: float) -> void:
	if not _current(): close()
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]: _foreground = false
	elif what in [NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_IN]: _foreground = true
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST: close()

func _label(text: String, size: int = 22) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",size)
	_content.add_child(label)
func _button(text: String, action: Callable, parent: Node = null) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 54
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.disabled = _busy and parent == null
	button.pressed.connect(action)
	if text == "Back" or text.begins_with("Back to "): ThemeRules.danger(button,BACK_ICON)
	(parent if parent != null else _content).add_child(button)

func _render() -> void:
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_label("Turn handoff",32)
	if not client.last_error.is_empty(): _label(client.last_error,20)
	if accepted:
		_label("Redo accepted")
		return
	if not client.pending().is_empty():
		_label("Redo accepted; finishing recovery" if client.has_method("settlement_pending") and client.settlement_pending() else "Request pending")
		_button("Retry request",func(): _act("retry"))
		# The way out: the saved request goes and the room is as the server holds it.
		_button(PlayerCopy.REDO_CANCEL_SAVED,func(): _act("abandon"))
		return
	if not allow_mutations:
		_button("Refresh",_refresh)
		return
	var view: Dictionary = client.view()
	var request: Variant = view.get("request")
	if request is Dictionary:
		var pending_line: String = PlayerCopy.REDO_ASKED_FOR % "Your friend" if client.can_accept() else PlayerCopy.REDO_ASKED % "your friend"
		var labels := {"pending":pending_line,"declined":"Request declined","cancelled":"Request cancelled","accepted":"Redo accepted"}
		_label(labels.get(request.status,"Request pending"))
	if client.can_accept():
		if offer_play: _button(PlayerCopy.REDO_PLAY_AGAIN,func(): _act("accept"))
		_button(PlayerCopy.REDO_KEEP,func(): _act("decline"))
	elif client.can_cancel(): _button("Cancel request",func(): _act("cancel"))
	elif client.can_request(): _button(client.request_label() if client.has_method("request_label") else PlayerCopy.REDO_ASK,func(): _act("request"))
	elif request == null and not _busy: _label("No redo request")
	_button("Refresh",_refresh)

var _refresh_gap := RefreshClock.ManualGap.new()

func _refresh() -> void:
	if not _current() or not _foreground or _busy: return
	if _refresh_gap.wait_ms(Time.get_ticks_msec()) > 0:
		OfflineHold.say_reason(PlayerCopy.REFUSED_REFRESH_WAIT)
		return
	_busy = true
	_render()
	await client.refresh()
	_refresh_gap.done(Time.get_ticks_msec())
	if not _current(): return
	_busy = false
	_render()

func _act(action: String) -> void:
	if not _current() or not _foreground or _busy: return
	if not allow_mutations and action not in ["retry", "abandon"]: return
	_busy = true
	_render()
	match action:
		"request": await client.request_redo()
		"accept": await client.accept()
		"decline": await client.decline()
		"cancel": await client.cancel()
		"retry": await client.retry(allow_mutations)
		"abandon": await client.abandon()
	if not _current(): return
	_busy = false
	accepted = client.accepted
	_render()

func close() -> void:
	if not _alive: return
	_alive = false
	closed.emit()
	queue_free()

func invalidate() -> void:
	_alive = false
	set_process(false)
	queue_free()
