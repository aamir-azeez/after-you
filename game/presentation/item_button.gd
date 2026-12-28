extends RefCounted
## The one item button (item board 3, style 1C, the owner's pick): the action, a thin divider, the item with its cost,
## and "have 3" small under the cost. paint() dresses any Button for one of its states, and again when the state
## changes:
## - "some": the player holds enough;
## - "free": nothing is spent now: the action and the item's picture alone;
## - "none": none left, the button offers to get one and its tap opens the buy card;
## - "busy": the request is out ("Saving..."), no taps;
## - "blocked": not allowed now; it greys, and its owner's tap says why in a toast.
## The press itself is the owner's: this only draws and names the button.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const Items = preload("res://services/items.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")

const ICON := 34.0
const FADED := 0.5
const STATE := &"item_button_state"

## The picture of `number` of an item (a pack of 1, 5 or 12 has its own), the one swap point for it
## (content/items.json "pictures").
static func art(id: String, side: float, number: int = 1) -> TextureRect:
	var picture := TextureRect.new()
	picture.name = "ItemArt"
	picture.texture = LazyScripts.fetch(str(Items.row(id).get("pictures", {}).get(str(number), "")))
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2(side, side)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return picture

## `spec`: action (words), item (id), have (how many are held), busy (words while out, "" for not busy), blocked,
## free, ink (the words' colour, the cream button's ink unless given), font_size.
static func paint(button: Button, spec: Dictionary) -> void:
	var id := str(spec.get("item", ""))
	var have := int(spec.get("have", 0))
	var action := str(spec.get("action", ""))
	var busy := str(spec.get("busy", ""))
	var size := int(spec.get("font_size", 20))
	var ink: Color = spec.get("ink", ShopKit.INK)
	var state := "busy" if not busy.is_empty() else "blocked" if bool(spec.get("blocked", false)) else "free" if bool(spec.get("free", false)) else "some" if have > 0 else "none"
	# Busy takes the button's own disabled look, so its words take that look's colour.
	if state == "busy": ink = button.get_theme_color("font_disabled_color")
	var row := HBoxContainer.new()
	row.name = "ItemButton"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	var spoken := ""
	if state == "busy":
		row.add_child(ShopKit.text(busy, size, ink, ShopKit.bold_font()))
		spoken = busy
	elif state == "free":
		row.add_child(ShopKit.text(action, size, ink, ShopKit.bold_font()))
		row.add_child(art(id, ICON))
		spoken = action
	elif state == "none":
		var words := PlayerCopy.ITEM_GET % str(Items.row(id).get("name", id))
		row.add_child(_with_plus(art(id, ICON)))
		row.add_child(ShopKit.text(words, size, ink, ShopKit.bold_font()))
		spoken = words
	else:
		var words := ShopKit.text(action, size, ink, ShopKit.bold_font())
		words.name = "ItemAction"
		words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(words)
		var divider := ColorRect.new()
		divider.name = "ItemDivider"
		divider.color = Color(ink, 0.3)
		divider.custom_minimum_size = Vector2(2, size + 8)
		divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(divider)
		row.add_child(art(id, ICON))
		var stack := VBoxContainer.new()
		stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		stack.add_theme_constant_override("separation", -4)
		var cost := ShopKit.text("1", size - 1, ink, ShopKit.bold_font())
		cost.name = "ItemCost"
		stack.add_child(cost)
		var held := ShopKit.text(PlayerCopy.ITEM_HAVE % PollenMoney.grouped(have), maxi(12, size - 7), Color(ink, 0.75))
		held.name = "ItemHave"
		stack.add_child(held)
		row.add_child(stack)
		spoken = "%s, 1 %s, %s" % [action, str(Items.row(id).get("name", id)), held.text]
	# Blocked greys the button and what it holds; it still takes the tap that says why.
	if state == "blocked": row.modulate.a = FADED
	button.self_modulate.a = FADED + 0.1 if state == "blocked" else 1.0
	var old := button.get_node_or_null("ButtonContent")
	if old != null:
		button.remove_child(old)
		old.queue_free()
	button.text = ""
	ShopKit.set_button_content(button, row)
	button.custom_minimum_size.x = maxf(button.custom_minimum_size.x, row.get_combined_minimum_size().x + 28.0)
	button.accessibility_name = spoken
	button.disabled = state == "busy"
	button.set_meta(STATE, state)

## The picture with a small "+" at its corner: none held, get one.
static func _with_plus(picture: TextureRect) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(ICON + 8.0, ICON)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.size = Vector2(ICON, ICON)
	holder.add_child(picture)
	var badge := PanelContainer.new()
	badge.name = "ItemPlus"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", ThemeRules.rounded(UiTokens.INK, 9))
	badge.position = Vector2(ICON - 10.0, ICON - 16.0)
	badge.custom_minimum_size = Vector2(18, 18)
	var plus := ShopKit.text("+", 15, ShopKit.CREAM, ShopKit.bold_font())
	plus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(plus)
	holder.add_child(badge)
	return holder
