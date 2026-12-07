extends PanelContainer
## The Wardrobe's Abilities tab, the right panel while the tab is picked
## (presentation/wardrobe_page.gd shows it in place of the cream shop): one card
## per ability the server sells, in its rarity's frame (kit/tier_frame.gd), with
## its name and rarity word, its level, and then
## - not owned: Buy for [price];
## - owned: Wear or Take off, an XP bar towards the next level, and Level up for
##   [price] once the XP is reached (else the XP still missing, greyed);
## - at the top level: "Top level" and no price.
## Prices come in the model in each step's own currency (Pollen or Fruits).
##
## A view only: render(model) redraws from the Wardrobe's model
## (presentation/wardrobe_flow.gd abilities_model); a tap asks through the
## signals. Cards are made again only when what they show changes. The model:
##   status (a line, "" for none), entries: Array of {id, name, rarity, level,
##   max_level, worn, picked (the card the big pip wears, tapped or the worn one), step: {level, currency, price, xp_needed, xp, ready} or {}}.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const TierFrame = preload("res://presentation/kit/tier_frame.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const Sheets = preload("res://presentation/wardrobe_sheets.gd")
const OrchardSurface = preload("res://presentation/kit/orchard_surface.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const TileGrid = preload("res://presentation/kit/tile_grid.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const Lines = preload("res://presentation/ability_lines.gd")

const INK := ShopKit.INK
const INK_SOFT := ShopKit.INK_SOFT
const CREAM := ShopKit.CREAM
const BAR_BACK := Color("d9d3bd")
const BAR_FILL := Color("3f8f68")
static var CARD_SIZE: Vector2 = ShopKit.tile(Vector2(250, 250))
## Each ability's picture, <id>.png, 2:1 (baked by the art branch).
const ART_DIR := "res://assets/ui/abilities/"
const ART_HEIGHT := 110.0

## The player asks to buy, level up or wear (or take off, the worn one) ability `id`.
signal buy_pressed(id: String)
signal upgrade_pressed(id: String)
signal wear_pressed(id: String)
## A tap on the card itself: the big pip tries the ability on.
signal pick_pressed(id: String)
## Back to the shop's own tabs.
signal back_pressed

var _status: Label
var _cards: TileGrid
var _key := ""

func _init() -> void:
	name = "WardrobeAbilities"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(ShopKit.CREAM.lerp(Color("f3efdf"), 1.0), 22), 18, 14))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	column.add_child(head)
	var title := ShopKit.text(PlayerCopy.ABILITIES_TAB, 28, INK, ShopKit.heading_font())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var back := Button.new()
	back.name = "AbilitiesBack"
	back.text = PlayerCopy.ABILITIES_BACK
	back.custom_minimum_size = Vector2(0, 42)
	back.add_theme_font_size_override("font_size", 16)
	_style(back, Color("e6e0cc"))
	back.add_theme_color_override("font_color", INK)
	back.pressed.connect(func() -> void: back_pressed.emit())
	head.add_child(back)
	var note := ShopKit.text(PlayerCopy.ABILITIES_NOTE, 16, INK_SOFT)
	note.name = "AbilitiesNote"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(note)
	_status = ShopKit.text("", 17, INK)
	_status.name = "AbilitiesStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	ThemeRules.touch_scroll(scroll)
	column.add_child(scroll)
	# The shop's one tile layout (kit/tile_grid.gd): as many columns as fit, the cards widening to fill the row.
	_cards = TileGrid.new()
	_cards.name = "AbilityCards"
	_cards.tile = card_size()
	_cards.separation = 14
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_cards)

## Redraws from the model; the cards only when their content changed.
func render(model: Dictionary) -> void:
	var line := str(model.get("status", ""))
	_status.text = line
	_status.visible = not line.is_empty()
	var entries: Array = model.get("entries", [])
	var key := var_to_str(entries)
	if key == _key: return
	_key = key
	for child: Node in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	for entry: Dictionary in entries: _cards.add_child(_card(entry))

## The XP bar's fill, 0 to 1.
static func fraction(have: int, need: int) -> float:
	return 1.0 if need <= 0 else clampf(float(have) / float(need), 0.0, 1.0)

func _card(entry: Dictionary) -> Control:
	var rarity := str(entry.rarity)
	var card := PanelContainer.new()
	card.name = "AbilityCard_" + str(entry.id)
	card.custom_minimum_size = _cards.tile
	card.add_theme_stylebox_override("panel", ThemeRules.padded(TierFrame.style(rarity, 16, bool(entry.get("picked", entry.worn))), 14, 12))
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: pick_pressed.emit(str(entry.id)))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	var title := HBoxContainer.new()
	var named := ShopKit.text(str(entry.name), ShopKit.tile_text(22), INK, ShopKit.bold_font())
	named.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(named)
	title.add_child(TierFrame.label(rarity, ShopKit.tile_text(12), ShopKit.bold_font()))
	column.add_child(title)
	var art := _art(str(entry.id))
	if art != null: column.add_child(art)
	var level := int(entry.level)
	var step: Dictionary = entry.step
	if level > 0:
		var shown := ShopKit.text(PlayerCopy.ABILITY_LEVEL % level + ("  ·  " + PlayerCopy.WARDROBE_WEARING if bool(entry.worn) else ""), 17, INK_SOFT, ShopKit.bold_font())
		shown.name = "AbilityLevel"
		column.add_child(shown)
		column.add_child(_gives(Lines.level_line(str(entry.id), level), "AbilityGives"))
		column.add_child(_wear_button(entry))
		if step.is_empty():
			var top := ShopKit.text(PlayerCopy.ABILITY_TOP, 16, INK_SOFT)
			top.name = "AbilityTop"
			column.add_child(top)
		else:
			column.add_child(_xp_bar(int(step.xp), int(step.xp_needed)))
			column.add_child(_gives(Lines.level_text(str(entry.id), int(step.level)), "AbilityNextGives"))
			column.add_child(_step_button(entry, PlayerCopy.ABILITY_LEVEL_UP_FOR, "AbilityUpgrade", upgrade_pressed))
	elif not step.is_empty():
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(spacer)
		column.add_child(_gives(Lines.level_text(str(entry.id), int(step.level)), "AbilityNextGives"))
		column.add_child(_step_button(entry, PlayerCopy.WARDROBE_BUY_FOR, "AbilityBuy", buy_pressed))
	return card

## What a level gives, a small wrapped line (ability_lines.gd), nothing for an empty one.
func _gives(words: String, node_name: String) -> Label:
	var label := ShopKit.text(words, 14, INK_SOFT)
	label.name = node_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.visible = not words.is_empty()
	return label

## The ability's picture under the title, in a 2:1 frame (the item alone with its effect), or null while its
## file is not in the build yet: no placeholder box.
func _art(id: String) -> Control:
	var path := art_path(id)
	if not ResourceLoader.exists(path): return null
	var picture := TextureRect.new()
	picture.name = "AbilityArt"
	picture.texture = load(path) as Texture2D
	picture.custom_minimum_size = Vector2(0, ART_HEIGHT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture

static func art_path(id: String) -> String:
	return ART_DIR + id + ".png"

## The card's height: taller by the picture's frame once any ability has its file.
static func card_size() -> Vector2:
	var with_art := AbilityCatalog.ids().any(func(id: String) -> bool: return ResourceLoader.exists(art_path(id)))
	return CARD_SIZE + (Vector2(0.0, ART_HEIGHT + 6.0) if with_art else Vector2.ZERO)

## The XP bar and its words under it: "12 / 20 XP", or the XP still missing.
func _xp_bar(have: int, need: int) -> Control:
	var box := VBoxContainer.new()
	box.name = "AbilityXp"
	box.add_theme_constant_override("separation", 3)
	var bar := Bar.new()
	bar.fill = fraction(have, need)
	bar.custom_minimum_size = Vector2(0, 12)
	box.add_child(bar)
	var words := ShopKit.text(PlayerCopy.ABILITY_XP % [PollenMoney.grouped(mini(have, need)), PollenMoney.grouped(need)], 14, INK_SOFT)
	words.name = "AbilityXpWords"
	box.add_child(words)
	return box

func _wear_button(entry: Dictionary) -> Button:
	var words := PlayerCopy.WARDROBE_TAKE_OFF if bool(entry.worn) else PlayerCopy.WARDROBE_WEAR
	var button := ShopKit.content_button(ShopKit.text(words, 19, INK, ShopKit.bold_font()), 46)
	button.name = "AbilityWear"
	button.accessibility_name = words + " " + str(entry.name)
	_style(button, Color("f4f1e2"))
	button.pressed.connect(func() -> void: wear_pressed.emit(str(entry.id)))
	return button

## The buy or level-up button: its words and the price in the step's currency.
## A level up whose XP is not reached stays greyed and names the XP missing.
func _step_button(entry: Dictionary, words: String, button_name: String, pressed: Signal) -> Button:
	var step: Dictionary = entry.step
	var fruit: bool = str(step.currency) == "fruits"
	var ready: bool = bool(step.ready)
	var color: Color = OrchardSurface.TEXT if fruit else INK
	var button := ShopKit.content_button(Sheets.buy_words(int(step.price), 19, color, str(step.currency), words), 46)
	button.name = button_name
	button.accessibility_name = "%s %s" % [words, PollenMoney.grouped(int(step.price))]
	if fruit: OrchardSurface.plum_button(button)
	else: _style(button, Color("f4f1e2"))
	button.disabled = not ready
	if not ready:
		var need := int(step.xp_needed) - int(step.xp)
		button.tooltip_text = PlayerCopy.ABILITY_XP_MORE % PollenMoney.grouped(need)
	button.pressed.connect(func() -> void: pressed.emit(str(entry.id)))
	return button

static func _style(button: Button, fill: Color) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var color := fill
		if state == "hover": color = Color.WHITE
		if state in ["pressed", "hover_pressed"]: color = fill.darkened(0.08)
		if state == "disabled": color = Color("8f9f97")
		# The wardrobe's button padding (as its pills: wardrobe_page.gd), so a label never touches the edge.
		button.add_theme_stylebox_override(state, ThemeRules.padded(ThemeRules.rounded(color, 14, Color("d3cdb6")), 16, 6))

## The XP bar: a rounded track and its fill, drawn once per resize.
class Bar extends Control:
	var fill := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), BAR_BACK, true)
		if fill > 0.0: draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * fill, size.y)), BAR_FILL, true)
