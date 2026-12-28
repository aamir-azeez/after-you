extends RefCounted
## The hint card (presentation/ask_elder.gd): the steps heard so far, each in full, and under them the next one behind the item
## button. The list scrolls once it is longer than the screen and opens at the newest; the next one always shows.
const InGameModal = preload("res://presentation/in_game_modal.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const ItemButton = preload("res://presentation/item_button.gd")
const Items = preload("res://services/items.gd")
const CastNames = preload("res://services/cast_names.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const WIDE := 720.0
const BOX := Color("143a35")
const BOX_EDGE := Color("2f5f56")
## The room the heading, the next row and the card's own padding take.
const AROUND := 260.0

## `heard` of `steps` are readable; `have` whistles are left, and `ask` runs once the card has closed for the next one.
static func open(parent: Control, steps: PackedStringArray, heard: int, have: int, ask: Callable) -> Control:
	var card := InGameModal.open(parent, "HintCard", PlayerCopy.HINTS_TITLE) as InGameModal
	card.widen(WIDE)
	var scroll := ScrollContainer.new()
	scroll.name = "HintsHeard"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	card.content.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	for index in heard: list.add_child(_row(index + 1, _words(steps[index], ShopKit.CREAM)))
	# The rows know their height once they have their width.
	var fit := func() -> void:
		scroll.custom_minimum_size.y = minf(list.get_combined_minimum_size().y, maxf(120.0, parent.size.y - AROUND))
		scroll.set_deferred("scroll_vertical", int(list.get_combined_minimum_size().y))
	list.minimum_size_changed.connect(fit, CONNECT_DEFERRED)
	fit.call_deferred()
	if heard < steps.size():
		var next := _row(heard + 1, _words(PlayerCopy.HINT_NEXT, ShopKit.MUTED))
		next.name = "NextHint"
		var button := Button.new()
		button.name = "AskNext"
		button.custom_minimum_size.y = 54.0
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ItemButton.paint(button, {"action": CastNames.fill(PlayerCopy.ITEM_ASK_ELDER), "item": Items.WHISTLE, "have": have, "font_size": 18})
		button.pressed.connect(func() -> void:
			card.close(false)
			ask.call())
		next.get_child(0).add_child(button)
		card.content.add_child(next)
	card.refresh_focus_order()
	return card

static func _words(text: String, ink: Color) -> Label:
	var words := ShopKit.text(text, 20, ink, ShopKit.body_font())
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return words

static func _row(number: int, words: Label) -> PanelContainer:
	var box := PanelContainer.new()
	var look := ControlTheme.rounded(BOX, 14, BOX_EDGE)
	look.content_margin_left = 16
	look.content_margin_right = 12
	look.content_margin_top = 10
	look.content_margin_bottom = 10
	box.add_theme_stylebox_override("panel", look)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	box.add_child(line)
	var mark := ShopKit.text(str(number), 20, ShopKit.MUTED, ShopKit.bold_font())
	mark.custom_minimum_size.x = 18
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(mark)
	line.add_child(words)
	return box
