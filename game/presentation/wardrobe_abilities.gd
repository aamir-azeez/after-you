extends VBoxContainer
## The Wardrobe's Abilities tab: the shop's own list while the tab is picked
## (presentation/wardrobe_page.gd shows it under the shop's tab row, the one
## presentation/wardrobe_tabs.gd list): one card
## per ability the server sells, in its rarity's frame (kit/tier_frame.gd), with
## its name and rarity word, a row for each level (the one reached bold, the
## ones to come dimmed, the XP so far under the next; a worn one wears the wardrobe cards' Wearing tag) and then
## - not owned: Buy for [price];
## - owned: Wear or Take off, and Level up for [price] once the XP is reached
##   (else the XP still missing, greyed); at the top level a greyed Max level button in its place.
## Prices come in the model in each step's own currency (Pollen or Fruits).
##
## A view only: render(model) redraws from the Wardrobe's model
## (presentation/wardrobe_flow.gd abilities_model); a tap asks through the
## signals. Cards are made again only when what they show changes. The model:
##   status (a line, "" for none), entries: Array of {id, name, rarity, level,
##   max_level, worn, picked (the card the big pip wears, tapped or the worn one), step: {level, currency, price, xp_needed, xp, ready} or {},
##   lock (the player level its next step needs while not reached, else 0: the card stays in place, dimmed, price showing, with a
##   "Reach level N" chip on its art, the button greyed)}.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const TierFrame = preload("res://presentation/kit/tier_frame.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const Sheets = preload("res://presentation/wardrobe_sheets.gd")
const OrchardSurface = preload("res://presentation/kit/orchard_surface.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const TileGrid = preload("res://presentation/kit/tile_grid.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const CardAction = preload("res://presentation/wardrobe_card_action.gd")
const Lines = preload("res://presentation/ability_lines.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")

const INK := ShopKit.INK
const INK_SOFT := ShopKit.INK_SOFT
const CREAM := ShopKit.CREAM
const BAR_BACK := Color("d9d3bd")
const BAR_FILL := Color("3f8f68")
static var CARD_SIZE: Vector2 = ShopKit.tile(Vector2(250, 0))
## Each ability's picture, <id>.png, 2:1 (baked by the art branch).
const ART_DIR := "res://assets/ui/abilities/"
const ART_HEIGHT := 110.0
## A card that needs a level not yet reached stays in place, a little dimmed.
const LOCKED_ALPHA := 0.78

## The player asks to buy, level up or wear (or take off, the worn one) ability `id`.
signal buy_pressed(id: String)
signal upgrade_pressed(id: String)
signal wear_pressed(id: String)
## The Preview button on a card not owned: the big pip tries the ability on.
signal pick_pressed(id: String)

var _status: Label
var _cards: TileGrid
var _key := ""

func _init() -> void:
	name = "WardrobeAbilities"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	var note := ShopKit.text(PlayerCopy.ABILITIES_NOTE, 16, INK_SOFT)
	note.name = "AbilitiesNote"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(note)
	_status = ShopKit.text("", 17, INK)
	_status.name = "AbilitiesStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	# The shop's one tile layout (kit/tile_grid.gd): as many columns as fit, the cards widening to fill the row.
	_cards = TileGrid.new()
	_cards.name = "AbilityCards"
	_cards.tile = card_size()
	_cards.separation = 14
	_cards.fit_height = true
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_cards)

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
	card.custom_minimum_size = Vector2(_cards.tile.x, 0.0)
	card.add_theme_stylebox_override("panel", ThemeRules.padded(TierFrame.style(rarity, 16, bool(entry.get("picked", entry.worn))), 14, 12))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	var title := HBoxContainer.new()
	var named := ShopKit.text(str(entry.name), ShopKit.tile_text(22), INK, ShopKit.bold_font())
	named.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(named)
	title.add_child(TierFrame.label(rarity, ShopKit.tile_text(12), ShopKit.bold_font()))
	# Worn: the wardrobe cards' Wearing tag (ShopKit.tag), once; the Take off button says the rest.
	if bool(entry.worn): title.add_child(ShopKit.tag(PlayerCopy.WARDROBE_WEARING))
	column.add_child(title)
	var art := _art(str(entry.id))
	var lock := int(entry.get("lock", 0))
	if lock > 0:
		art = _locked_art(art, lock, int(entry.level) > 0)
		card.modulate = Color(1, 1, 1, LOCKED_ALPHA)
	if art != null: column.add_child(art)
	column.add_child(_levels(entry))
	var level := int(entry.level)
	var step: Dictionary = entry.step
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	if level > 0:
		column.add_child(_wear_button(entry))
		if not step.is_empty():
			column.add_child(_step_button(entry, PlayerCopy.ABILITY_LEVEL_UP_FOR, "AbilityUpgrade", upgrade_pressed))
		elif level >= int(entry.max_level): column.add_child(_max_button())
	else:
		# One not owned: Preview puts it on the big pip (wardrobe_card_action.gd); an owned one has Wear.
		var preview := CardAction.make({"id": entry.id, "name": entry.name, "owned": false}, false, func(id: String) -> void: pick_pressed.emit(id), Callable())
		column.add_child(preview)
		if not step.is_empty():
			column.add_child(_step_button(entry, PlayerCopy.WARDROBE_BUY_FOR, "AbilityBuy", buy_pressed))
	return card

## One row per level: what it gives (ability_lines.gd). The level reached is bold (and says Wearing while worn),
## the levels before it are plain, the ones to come are dimmed, and the XP so far sits under the next one.
func _levels(entry: Dictionary) -> Control:
	var id := str(entry.id)
	var level := int(entry.level)
	var step: Dictionary = entry.step
	var box := VBoxContainer.new()
	box.name = "AbilityLevels"
	box.add_theme_constant_override("separation", 4)
	for number: int in range(1, int(entry.max_level) + 1):
		var words := Lines.level_text(id, number)
		if words.is_empty(): words = PlayerCopy.ABILITY_LEVEL % number
		var current := number == level
		var row := ShopKit.text(words, 14, INK if current else INK_SOFT, ShopKit.bold_font() if current else null)
		row.name = "AbilityLevel_%d" % number
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if number > level: row.modulate.a = 0.55
		box.add_child(row)
		if level > 0 and not step.is_empty() and number == int(step.level): box.add_child(_xp_bar(int(step.xp), int(step.xp_needed)))
	return box

## The ability's picture under the title, in a 2:1 frame (the item alone with its effect), or null while its
## file is not in the build yet: no placeholder box.
func _art(id: String) -> Control:
	var path := art_path(id)
	if not ResourceLoader.exists(path): return null
	var picture := TextureRect.new()
	picture.name = "AbilityArt"
	picture.texture = LazyScripts.fetch(path) as Texture2D
	picture.custom_minimum_size = Vector2(0, ART_HEIGHT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture

## The art with the "Reach level N" chip ("Upgrade: Reach level N" on an ability already owned) over its top left corner; the chip alone in the art's place while the file is not there.
static func _locked_art(art: Control, need: int, upgrade: bool) -> Control:
	var chip := ShopKit.lock_chip((PlayerCopy.LEVEL_UPGRADE_REACH if upgrade else PlayerCopy.LEVEL_REACH) % need)
	if art == null: return chip
	var holder := Control.new()
	holder.name = "AbilityArtLocked"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.custom_minimum_size = art.custom_minimum_size
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(art)
	chip.position = Vector2(4, 4)
	holder.add_child(chip)
	return holder

static func art_path(id: String) -> String:
	return ART_DIR + id + ".png"

## The card's least size: its width; the height comes from what the card holds (TileGrid fit_height).
static func card_size() -> Vector2:
	return CARD_SIZE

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
	var locked := int(entry.get("lock", 0)) > 0
	button.disabled = not ready or locked
	var reason := ""
	if locked: reason = PlayerCopy.LEVEL_NEEDS % int(entry.lock)
	elif not ready: reason = PlayerCopy.ABILITY_XP_MORE % PollenMoney.grouped(int(step.xp_needed) - int(step.xp))
	button.tooltip_text = reason
	OfflineHold.explain(button, reason)
	button.pressed.connect(func() -> void: pressed.emit(str(entry.id)))
	return button

## At the top level the level-up button stays where it was, greyed and saying so (the same size as the level-up one).
func _max_button() -> Button:
	var button := ShopKit.content_button(ShopKit.text(PlayerCopy.ABILITY_MAX_LEVEL, 19, INK, ShopKit.bold_font()), 46)
	button.name = "AbilityUpgrade"
	button.accessibility_name = PlayerCopy.ABILITY_MAX_LEVEL
	_style(button, Color("f4f1e2"))
	button.disabled = true
	OfflineHold.explain(button, PlayerCopy.ABILITY_MAX_LEVEL)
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
	## The fill's colour; the XP bar keeps its green.
	var fill_color := BAR_FILL

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## A track and its fill with softly rounded corners (smooth edges); the fill never leaves the track.
	func _draw() -> void:
		var radius := int(minf(size.y * 0.4, 5.0))
		draw_style_box(ThemeRules.rounded(BAR_BACK, radius), Rect2(Vector2.ZERO, size))
		var filled := clampf(fill, 0.0, 1.0) * size.x
		if filled > 0.0: draw_style_box(ThemeRules.rounded(fill_color, mini(radius, int(filled / 2.0))), Rect2(Vector2.ZERO, Vector2(filled, size.y)))
