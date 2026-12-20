extends RefCounted
## The quick chat picker: an InGameModal card (the pop-up cards' one look) with a
## Hello tab and a Plans tab, each a fixed 4 x 2 grid so the card never changes
## size. One tap on a phrase sends it and closes the card; "Wait a bit" opens
## the number chips (5, 10, 20, 30, 60 sec), and a tap on one sends it. No hint
## text: a refusal (the cooldown, a full turn) is the screen's toast. The phrase
## table is core/physical/chat_lines.gd.
##   open(parent, on_pick, opener): on_pick is Callable(args: Array), args as a
##   recorded line ([id] or [WAIT_ID, step]); returns the card.
const InGameModal = preload("res://presentation/in_game_modal.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const ChatLines = preload("res://core/physical/chat_lines.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const COLUMNS := 4
const CELLS := 8
const CELL := Vector2(150, 54)
## The tab the card opens on: where the player left it.
static var _last_tab := ChatLines.TAB_HELLO

static func open(parent: Control, on_pick: Callable, opener: Control = null, tab: String = "") -> Control:
	var modal: Control = InGameModal.open(parent, "QuickChatPicker", PlayerCopy.QUICK_CHAT_TITLE, "", opener)
	modal.widen(720)
	var body := VBoxContainer.new()
	body.name = "QuickChatBody"
	body.add_theme_constant_override("separation", 12)
	modal.content.add_child(body)
	modal.back_step = func() -> bool:
		if modal.title_label.text == PlayerCopy.QUICK_CHAT_TITLE: return false
		_phrases(modal, body, _last_tab, on_pick)
		return true
	_phrases(modal, body, tab if ChatLines.TABS.has(tab) else _last_tab, on_pick)
	return modal

## The picker on a layer of its own, one above `opener`'s, held by `holder` (a node of the screen it opens over); it frees the layer when it closes.
static func open_over(holder: Node, on_pick: Callable, opener: Control, tab: String = "") -> Control:
	var layer := CanvasLayer.new()
	layer.name = "QuickChatLayer"
	var host := opener.get_canvas_layer_node()
	layer.layer = (host.layer if host != null else 0) + 1
	var area := Control.new()
	area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(area)
	holder.add_child(layer, false, Node.INTERNAL_MODE_BACK)
	var modal := open(area, on_pick, opener, tab)
	modal.closed.connect(layer.queue_free)
	return modal

static func _clear(body: Control) -> void:
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()

static func _phrases(modal: Control, body: Control, tab: String, on_pick: Callable) -> void:
	_last_tab = tab
	_clear(body)
	modal.title_label.text = PlayerCopy.QUICK_CHAT_TITLE
	var tabs := HBoxContainer.new()
	tabs.name = "QuickChatTabs"
	tabs.add_theme_constant_override("separation", 10)
	body.add_child(tabs)
	for name: String in ChatLines.TABS:
		var button := Button.new()
		button.name = "Tab_" + name
		button.text = ChatLines.TAB_NAMES[name]
		button.custom_minimum_size = Vector2(120, 50)
		button.toggle_mode = false
		if name == tab: ThemeRules.selected_tab(button)
		else: ThemeRules.outlined_tab(button)
		button.pressed.connect(func() -> void: _phrases(modal, body, name, on_pick))
		tabs.add_child(button)
	var grid := GridContainer.new()
	grid.name = "QuickChatGrid"
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	body.add_child(grid)
	var entries := ChatLines.phrases_on(tab)
	for index in range(CELLS):
		if index >= entries.size():
			var gap := Control.new()
			gap.custom_minimum_size = CELL
			gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(gap)
			continue
		var entry: Dictionary = entries[index]
		var id := int(entry.id)
		var cell := Button.new()
		cell.name = "Phrase_%d" % id
		cell.text = str(entry.text) + (" ›" if id == ChatLines.WAIT_ID else "")
		cell.custom_minimum_size = CELL
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ThemeRules.secondary(cell)
		cell.pressed.connect(func() -> void:
			if id == ChatLines.WAIT_ID: _steps(modal, body, on_pick)
			else: _send(modal, on_pick, [id]))
		grid.add_child(cell)
	modal.refresh_focus_order()

static func _steps(modal: Control, body: Control, on_pick: Callable) -> void:
	_clear(body)
	modal.title_label.text = PlayerCopy.QUICK_CHAT_WAIT_TITLE
	var row := HBoxContainer.new()
	row.name = "QuickChatSeconds"
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	for step in range(ChatLines.SECONDS.size()):
		var chip := Button.new()
		chip.name = "Seconds_%d" % int(ChatLines.SECONDS[step])
		chip.text = "%d sec" % int(ChatLines.SECONDS[step])
		chip.custom_minimum_size = Vector2(96, 54)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ThemeRules.secondary(chip)
		chip.pressed.connect(func() -> void: _send(modal, on_pick, [ChatLines.WAIT_ID, step]))
		row.add_child(chip)
	modal.refresh_focus_order()

static func _send(modal: Control, on_pick: Callable, args: Array) -> void:
	modal.close(false)
	if on_pick.is_valid(): on_pick.call(args)
