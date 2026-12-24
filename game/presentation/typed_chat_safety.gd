extends RefCounted
## The sheet a long press on a friend's typed message opens (in a level and in the room drawer): Report and Block.
## Report is the one shared report pop-up (report_popup.gd) sending through typed_chat_flow.gd's report (the message hides
## at once, the toast says how it went, with the SafetyStore reasons); Block is the screen's own block question, `block`.
const Modal = preload("res://presentation/in_game_modal.gd")
const ReportPopup = preload("res://presentation/report_popup.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const MAX_QUOTE := 60

## Opens the sheet over `parent` for `message` ({id, text}) from `who`. `flow`: typed_chat_flow.gd. `block`: Callable().
## Returns the sheet's layer (go_back() closes it).
static func open(parent: Control, flow: RefCounted, message: Dictionary, who: String, block: Callable) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "TypedChatActions"
	layer.layer = 80
	var above: Node = parent
	while above != null and not above is CanvasLayer: above = above.get_parent()
	if above is CanvasLayer: layer.layer = maxi(layer.layer, (above as CanvasLayer).layer + 10)
	parent.add_child(layer)
	var root := Control.new()
	root.name = "TypedChatActionsRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var fit := func() -> void: SafeArea.inset(root, SafeArea.rect(layer.get_viewport()))
	SafeArea.watch(layer, fit)
	fit.call()
	var said := str(message.get("text", ""))
	if said.length() > MAX_QUOTE: said = said.substr(0, MAX_QUOTE - 1) + "\u2026"
	var modal := Modal.open(root, "TypedChatActionsCard", PlayerCopy.REPORT_OR_BLOCK)
	# In the card's body, not its subtitle: the subtitle's wrapping label has no width to wrap at and grows the card off the screen.
	modal.label("\u201c%s\u201d" % said)
	var block_button := Button.new()
	block_button.name = "TypedBlock"
	block_button.text = PlayerCopy.PUBLIC_BLOCK
	block_button.custom_minimum_size.y = 64
	ThemeRules.secondary(block_button)
	block_button.pressed.connect(func() -> void:
		modal.close(false)
		if block.is_valid(): block.call())
	modal.content.add_child(block_button)
	var report := func() -> void:
		modal.close(false)
		var target := {"name": who, "send": func(reason: String) -> bool: return await flow.report(message, reason)}
		ReportPopup.open(parent, target, flow.toast)
	var report_button: Button = modal.add_actions(PlayerCopy.PUBLIC_REPORT, report)
	report_button.name = "TypedReport"
	modal.closed.connect(layer.queue_free)
	return layer
