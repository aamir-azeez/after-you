extends RefCounted
## The one button on an item card of any Wardrobe category (the Hat, Body and other
## grids, the shelf, the Orchard): Preview for an item the player does not own (puts it
## on the big pip), Wear or Take off for one they do (Choose or Put away for a record).
## The card itself is not tappable, so every tap lands on a real button and registers
## the first time; the card is only a frame that the picked one is marked on.
## An owned set and a worn Classic face have no button (a set is worn piece by piece).
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const Records = preload("res://services/records.gd")

const NAME := "CardAction"
const FILL := Color("f4f1e2")
const FILL_PRESSED := Color("e4e0cd")

## The words on the card's button for `entry`: "" when it has none.
static func words(entry: Dictionary) -> String:
	if bool(entry.get("face", false)): return ""
	if not bool(entry.owned): return PlayerCopy.WARDROBE_PREVIEW
	if bool(entry.get("set", false)) or (bool(entry.get("classic", false)) and bool(entry.worn)): return ""
	if str(entry.get("slot", "")) == Records.SLOT: return PlayerCopy.RECORD_PUT_AWAY if bool(entry.worn) else PlayerCopy.RECORD_CHOOSE
	return PlayerCopy.WARDROBE_TAKE_OFF if bool(entry.worn) else PlayerCopy.WARDROBE_WEAR

## The button, or null for a card with none. `preview` and `act` get the entry's id.
static func make(entry: Dictionary, small: bool, preview: Callable, act: Callable) -> Button:
	var label := words(entry)
	if label.is_empty(): return null
	var id := str(entry.id)
	var button := Button.new()
	button.name = NAME
	button.text = label
	button.accessibility_name = "%s %s" % [label, str(entry.get("name", ""))]
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, ShopKit.tile(30.0 if small else 38.0))
	button.add_theme_font_size_override("font_size", ShopKit.tile_text(13 if small else 16))
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_stylebox_override(state, ThemeRules.padded(ThemeRules.rounded(FILL_PRESSED if state.contains("pressed") else FILL, 12), 10, 4))
		button.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, ShopKit.INK)
	var owned := bool(entry.owned)
	button.pressed.connect(func() -> void: (act if owned else preview).call(id))
	return button
