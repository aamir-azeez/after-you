extends Control
## The Wardrobe page as Pollen board 5b draws it ("Wardrobe, always open"):
## - the header: the coral back square, "Wardrobe" over its note, and the
##   balance chip with the grain (kit/pollen_chip.gd): its balance opens the
##   Pollen page, and its +, only while bundles sell, the Pollen store;
## - on the left, the big pip wearing what is picked, with the "Your pip" /
##   "As your friend sees you" switch (the friend's room shows your pip in mint),
##   "Drag to turn your pip." and one main button: Buy for [grain] N, Wear,
##   or Take off;
## - on the right, the All items and Owned tabs with "Every item stays in the
##   shop", the "Featured this week" shelf in its own tinted panel, the slot
##   chips (Hat, Body, Leaf: only slots that have something to show), and the
##   item cards in their tier frames (kit/tier_frame.gd) with the tier mark and
##   word, and the price with its grain, or Yours and Wearing.
##   An earned item has the Earned frame and a "Not for sale" lock chip. All
##   items lists every earned item the server offers, owned or not: one not
##   owned has no price and no Buy, and picking it says how it is earned.
##   While the shop has anything the player does not own, every slot of Owned
##   ends with a "Get more" card, an item card's size: the empty Wardrobe's bare
##   hanger in a dashed card (presentation/empty_state_art.gd, drawn once, no
##   pip). It asks for All items on its slot (more_chosen).
## Every item stays in the shop: nothing here counts down, runs out or leaves.
##
## Without the shop (a build that sells nothing, as iOS, or a server with
## POLLEN_SHOP off) the same frame shows the Owned tab and what the player
## owns: no price, no Buy, no shelf, no + and no sale wording. All items shows
## too while an earned item the player does not own is offered (model
## all_items); its card keeps the Earned frame and word with their lock mark.
##
## A view only. presentation/wardrobe_flow.gd builds the model and answers the
## signals; render(model) redraws from it. The model:
##   balance (int, -1 while unknown), status, retry, shop (bool), all_items
##   (bool: the All items tab shows; the shop's value when left out), bundles (bool:
##   the chip's +), tab ("all" or "owned"), kind (the slot chip picked), kinds
##   (slots that have something in this tab), selected (id or ""), view ("you"
##   or "friend"), preview (the look the big pip wears), featured (ids), and
##   more (bool: Owned ends with Get more), buy_offline (bool: Buy greys with a
##   line saying it needs a connection), note (a line shown while no status is:
##   the offline note), items: Array of {id, name, tier,
##   slot, price, owned, worn, locked,
##   unlock_name, sold, earn (how an earned item is earned, else "")}, in shop order.
## The Orchard (Fruits board 4a): while Fruits show (model `orchard`) the slot
## chips end with the Orchard chip (the Fruit and "Orchard"), which asks for the
## "orchard" tab; on it the right panel is the plum Orchard
## (presentation/wardrobe_orchard.gd) in place of the cream shop, and a picked
## Orchard item's button is plum: "Buy for [Fruit] 100". Each item has its
## `currency`; in_tab() says which tab lists it (All items is Pollen only), and
## `sets` holds the Orchard's sets, picked like an item. `fruits_blocked`: the
## Fruit balance is below 0, so a Fruit Buy greys and says why.
## Abilities: while the server sells them (model `abilities_on`) the slot chips end
## with the Abilities chip, which asks for the "abilities" tab; on it the shop's list shows
## presentation/wardrobe_abilities.gd (drawn from `abilities_view`) under the same chip row.
## Faces (faces board 4): the Face chip lists the resting faces as item cards,
## Classic first; the Reactions chip shows presentation/wardrobe_reactions.gd
## (the slot row and every face) in the cards' place, from the model's
## `reactions` and `reaction_entries`, and the big pip makes the picked face
## (`preview_face`). A picked face's button is Buy, Put in a slot, or Cancel
## while the row waits for a place.
## Cards draw still pips (kit/pip_avatar.gd still mode), so a long list shares
## the one offscreen renderer; only the big pip is live, and it is made again
## only when the switch changes its colour.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const ButtonTicks = preload("res://presentation/button_ticks.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const PageMargin = preload("res://presentation/kit/page_margin.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const PageFrame = preload("res://presentation/kit/page_frame.gd")
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")
const PipStage = preload("res://presentation/kit/pip_stage.gd")
const PollenChip = preload("res://presentation/kit/pollen_chip.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const TierFrame = preload("res://presentation/kit/tier_frame.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const EmptyArt = preload("res://presentation/empty_state_art.gd")
const Outfit = preload("res://services/outfit.gd")
const OwnLook = preload("res://services/own_look.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const Orchard = preload("res://presentation/wardrobe_orchard.gd")
const Sheets = preload("res://presentation/wardrobe_sheets.gd")
const OrchardSurface = preload("res://presentation/kit/orchard_surface.gd")
const CurrencyMark = preload("res://presentation/kit/currency_mark.gd")
const Reactions = preload("res://presentation/wardrobe_reactions.gd")
const Abilities = preload("res://presentation/wardrobe_abilities.gd")
const Talk = preload("res://presentation/wardrobe_talk.gd")
const Feelings = preload("res://presentation/feelings.gd")
const RecordPill = preload("res://presentation/kit/record_pill.gd")
const Records = preload("res://services/records.gd")
const DownloadMusicButton = preload("res://presentation/kit/download_music_button.gd")
const UnreadDot = preload("res://presentation/kit/unread_dot.gd")
const UnreadMarks = preload("res://services/unread_marks.gd")
const UnreadSources = preload("res://services/unread_sources.gd")
const WardrobeStore = preload("res://services/wardrobe.gd")
const AbilityStore = preload("res://services/ability_state.gd")
## The category tabs' side padding and text size: small enough that all eight share one line (kit/even_row.gd).
const TAB_PAD := 8
const TAB_FONT := 14
const Tabs = preload("res://presentation/wardrobe_tabs.gd")
const EvenRow = preload("res://presentation/kit/even_row.gd")
const TileGrid = preload("res://presentation/kit/tile_grid.gd")

const CREAM := ShopKit.CREAM
const MUTED := ShopKit.MUTED
const INK := ShopKit.INK
const INK_SOFT := ShopKit.INK_SOFT
const PANEL := Color("173f39")
const SHOP := Color("f3efdf")
const SHELF := Color("e4eee0")
const PICTURE := Color("efe8d4")
const CHIP := Color("e6e0cc")
const MINT := Color("a6d9c4")
## The shop panel's colours: cream for Pollen, the Orchard's plum while the Orchard chip is picked
## (kit/orchard_surface.gd). The layout is one; only these values differ.
## panel (the plum paints itself), ink and soft (words), chip (a chip's fill), pill and pill_ink (the picked All items or Owned),
## pick and pick_ink (the picked chip's fill and words), shelf and shelf_edge (the Featured this week panel).
const LOOK_POLLEN := {"panel": SHOP, "ink": INK, "soft": INK_SOFT, "chip": CHIP, "pill": MINT, "pill_ink": INK, "pick": INK, "pick_ink": CREAM, "shelf": SHELF, "shelf_edge": Color("d3e2d0")}
const LOOK_ORCHARD := {"panel": Color.TRANSPARENT, "ink": OrchardSurface.TEXT, "soft": OrchardSurface.TEXT_SOFT, "chip": OrchardSurface.PLUM, "pill": OrchardSurface.PEACH, "pill_ink": OrchardSurface.PEACH_INK, "pick": OrchardSurface.PEACH, "pick_ink": OrchardSurface.PEACH_INK, "shelf": Color(0.078, 0.031, 0.086, 0.45), "shelf_edge": OrchardSurface.RIM}
static var CARD_SIZE: Vector2 = ShopKit.tile(Vector2(206, 158))
## An item card's inner margin and picture height.
const CARD_PAD := 10
static var CARD_PICTURE: float = ShopKit.tile(72.0)
## (MoreArt, an inner class, works it out the same way: inner classes see constants, not static vars.)
static var SHELF_CARD_SIZE: Vector2 = ShopKit.tile(Vector2(150, 150))
## The Hat, Leaf and Face lists: a narrower card, so more fit a row. Hat and Leaf cards frame the head close
## (kit/pip_stage.gd HEAD_FOV); the Body and every other list keep the whole pip.
const HEAD_KINDS: Array[String] = ["hat", "leaf", "rest_face"]
## Their picture is taller (HEAD_PICTURE times the usual), so the head fills it.
const HEAD_PICTURE := 1.35
static var CARD_HEAD_SIZE: Vector2 = ShopKit.tile(Vector2(148, 158 + 72.0 * (HEAD_PICTURE - 1.0)))
static var CARD_PIP: Vector2 = ShopKit.tile(Vector2(56, 70))
static var SHELF_PIP: Vector2 = ShopKit.tile(Vector2(50, 62))
## A trail's card shows its pip in a wider picture, so the still sample row
## of marks beside it (kit/trail_kit.gd SAMPLE) fits, as the trails board draws it.
const TRAIL_PIP_WIDTH := 2.6
const BIG_PIP := Vector2(230, 270)
## The big pip's view: as tall, and as wide as the panel, so a trail's still
## row of marks (kit/trail_kit.gd SAMPLE) shows beside the pip; the pip draws
## the same size.
const BIG_VIEW := Vector2(300, 270)

signal back_pressed
signal tab_chosen(tab: String)
signal kind_chosen(kind: String)
signal view_chosen(view: String)
signal item_chosen(id: String)
## The Owned tab's Get more card: All items on slot `kind` ("" for every slot).
signal more_chosen(kind: String)
signal action_pressed(id: String)
## A place in the reaction slot row (Reactions chip).
signal slot_chosen(index: int)
## The Abilities tab: buy, level up, or wear (or take off) ability `id`.
signal ability_buy(id: String)
signal ability_upgrade(id: String)
signal ability_wear(id: String)
## A tap on an ability's card: the big pip tries it on.
signal ability_pick(id: String)
signal retry_pressed
## A Home or Menus switch of the chosen record (services/records.gd HOME_KEY or MENUS_KEY, on).
signal record_switch_chosen(key: String, on: bool)
## The play or stop square beside a record's main button: play record `id`, or stop it while it plays.
signal record_play_pressed(id: String)
## The main button while the model names it (model.action), in an item's place.
signal main_pressed
## One of the Talk tab's four pips.
signal talk_picked(mood: String)
## A tap on Elder's plank once all of the line is up.
signal guide_tapped
## (id) -> FileDownloads.State: the flow's way of asking for a record's missing music.
var record_ask: Callable
signal plus_pressed
## The balance on the chip: the Pollen page.
signal pollen_pressed
## The chip's Fruit half: the Fruits page.
signal fruits_pressed

var back_button: Button
var action_button: Button
var preview: Control
## The balance chip (kit/pollen_chip.gd), made again only when what it shows changes.
var chip: Control
var _chip_box: HBoxContainer
var _chip_shown := []
var _status: Label
var _retry: Button
var _name: Label
var _hint: Label
var _note: Label
var _tabs := {}
var _tab_row: HBoxContainer
var _stays: Label
var _views := {}
## The slot chips flow onto more rows where the panel is narrow, so the page is
## never wider than the screen.
var _kinds: EvenRow
var _tabs_key := ""
var _shelf: PanelContainer
## The shelf's cards stay on one line, all of them, smaller as the line narrows
## (kit/tile_grid.gd); the item grid's cards widen to fill each row.
var _featured: TileGrid
var _grid: TileGrid
## The Reactions chip's slot row and faces, shown in the cards' place.
var _reactions: Reactions
## Records: the Home and Menus switches under the pip, by settings key.
var _record_row: Control
var _record_play: Button
## In the play square's place while an owned record's music is not on the phone.
var _record_download: DownloadMusicButton
## The main button's height; the record's play square is as tall and as wide.
const ACTION_HEIGHT := 58.0
const POSED := 0.9
var _record_switches := {}
var _soundscape: Node
## The scroll's list, and the empty list's drawing in it while there is one.
var _list: VBoxContainer
var _scroll: ScrollContainer
## The chip the list shows; another chip starts the list at its top.
var _shown_kind := ""
## The shop panel and the Orchard's cards, shown in the item grid's place on the Orchard tab.
var _shop: Control
var _orchard: Orchard
var _more: MoreFade
## The panel's colours now (LOOK_POLLEN or LOOK_ORCHARD).
var _look: Dictionary = LOOK_POLLEN
var _shelf_title: Label
## The Abilities tab (presentation/wardrobe_abilities.gd), the shop list's cards while picked.
var _abilities: Abilities
## Elder, in the shelf's place, and the Talk tab's four pips (presentation/wardrobe_talk.gd).
var guide: Talk.Guide
var _answers: Talk.Answers
## The pose the big pip is stood in (Feelings.temper()), {} for its own.
var _pose := {}
var _empty: Control
## The page's full-screen ground: Main freezes the world behind it (overlay_shade).
var shade: ColorRect
var _pip_box: MarginContainer
var _reduced := false
var _view := "you"
var _model: Dictionary = {}
## What the cards were last built from; a redraw that changes only the pick restyles them instead.
var _cards_key := ""
## The tab and slot chip the unread dots were last worked out for: leaving one marks what it showed as seen.
var _dots_for := ""

func _init(reduced: bool = false, soundscape: Node = null) -> void:
	_reduced = reduced
	_soundscape = soundscape
	name = "WardrobePage"
	# What the page showed is seen once it is left.
	tree_exiting.connect(func() -> void: UnreadMarks.shared().commit_glances())
	theme = ShopKit.page_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade = ColorRect.new()
	shade.color = Color(0.03, 0.12, 0.12, 0.97)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SafeArea.bleed(shade)
	add_child(shade)
	var margin := PageMargin.new(28, 20)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 16)
	margin.add_child(outer)
	outer.add_child(_header())
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(body)
	body.add_child(_pip_panel())
	_shop = _shop_panel()
	body.add_child(_shop)
	_set_look(LOOK_POLLEN)

func _header() -> Control:
	var header := HBoxContainer.new()
	header.name = "WardrobeHeader"
	header.add_theme_constant_override("separation", 18)
	back_button = PageFrame.back_square("WardrobeBack", PlayerCopy.WARDROBE_BACK, func() -> void: back_pressed.emit())
	header.add_child(back_button)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	titles.add_child(ShopKit.text(PlayerCopy.WARDROBE_TITLE, 40, CREAM, ShopKit.heading_font()))
	titles.add_child(ShopKit.text(PlayerCopy.WARDROBE_NOTE, 16, MUTED))
	header.add_child(titles)
	# Names the record playing, while one does (the one pill Home uses too).
	var pill := RecordPill.new(_soundscape, _reduced)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(pill)
	_chip_box = HBoxContainer.new()
	_chip_box.name = "WardrobeBalance"
	_chip_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_chip_box)
	return header

func _pip_panel() -> Control:
	var panel := PanelContainer.new()
	panel.name = "WardrobePipPanel"
	panel.custom_minimum_size.x = 340
	panel.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(PANEL, 22, Color("21504a")), 18, 16))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	column.add_child(_view_switch())
	# Fills the panel's spare height: the floor and the big pip both stretch to it.
	_pip_box = MarginContainer.new()
	_pip_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# A container stands its children straight again each time it sorts them.
	_pip_box.sort_children.connect(_stand_preview)
	column.add_child(_pip_box)
	# The soft round floor the big pip stands on (board 5b), drawn once behind it.
	var floor := Floor.new()
	floor.custom_minimum_size = BIG_PIP
	_pip_box.add_child(floor)
	_make_preview(SpiritLook.PEACH)
	_name = ShopKit.text("", 26, CREAM, ShopKit.heading_font())
	_name.name = "WardrobeItemName"
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_name)
	_hint = ShopKit.text(PlayerCopy.WARDROBE_DRAG, 14, MUTED)
	_hint.name = "WardrobeDragHint"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_hint)
	_note = ShopKit.text("", 15, MUTED)
	_note.name = "WardrobeItemNote"
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 280
	column.add_child(_note)
	_record_row = _record_switch_row()
	column.add_child(_record_row)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	column.add_child(gap)
	var action_row := HBoxContainer.new()
	action_row.name = "WardrobeActionRow"
	action_row.add_theme_constant_override("separation", 8)
	action_row.custom_minimum_size.y = ACTION_HEIGHT
	column.add_child(action_row)
	action_button = ShopKit.content_button(Control.new(), ACTION_HEIGHT)
	action_button.name = "WardrobeAction"
	action_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_button.pressed.connect(func() -> void:
		if not (_model.get("action", {}) as Dictionary).is_empty(): main_pressed.emit()
		elif not str(_model.get("selected", "")).is_empty(): action_pressed.emit(str(_model.selected)))
	action_row.add_child(action_button)
	# A record's player: a small square button beside the main one, a stop square while it plays and a play triangle when it does not.
	_record_play = ShopKit.content_button(RecordGlyph.new(), ACTION_HEIGHT)
	_record_play.name = "WardrobeRecordPlay"
	_record_play.custom_minimum_size = Vector2(ACTION_HEIGHT, ACTION_HEIGHT)
	_record_play.visible = false
	_cream(_record_play)
	_record_play.pressed.connect(func() -> void: if not str(_model.get("selected", "")).is_empty(): record_play_pressed.emit(str(_model.selected)))
	action_row.add_child(_record_play)
	_record_download = DownloadMusicButton.new(ACTION_HEIGHT)
	_record_download.name = "WardrobeRecordDownload"
	_record_download.visible = false
	_record_download.ask = func(ids: Array) -> int: return record_ask.call(str(ids[0]))
	_record_download.landed.connect(_show_record_landed)
	action_row.add_child(_record_download)
	return panel

## The Records chip's two switches under the pip: Home and Menus, each a toggle.
func _record_switch_row() -> Control:
	var row := VBoxContainer.new()
	row.name = "WardrobeRecordSwitches"
	row.add_theme_constant_override("separation", 6)
	row.visible = false
	for entry: Array in [[Records.HOME_KEY, PlayerCopy.RECORD_SWITCH_HOME], [Records.MENUS_KEY, PlayerCopy.RECORD_SWITCH_MENUS]]:
		var toggle := CheckButton.new()
		toggle.name = "WardrobeRecordSwitch_" + str(entry[0])
		toggle.text = str(entry[1])
		toggle.add_theme_font_size_override("font_size", 18)
		toggle.custom_minimum_size = Vector2(0, 44)
		toggle.toggled.connect(func(on: bool) -> void: record_switch_chosen.emit(str(entry[0]), on))
		row.add_child(toggle)
		_record_switches[entry[0]] = toggle
	return row

## "Your pip" / "As your friend sees you": a small two-part switch.
func _view_switch() -> Control:
	var holder := PanelContainer.new()
	holder.name = "WardrobeViewSwitch"
	holder.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	holder.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(Color("0f302c"), 14, Color("2c5a52")), 4, 4))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	holder.add_child(row)
	for view: Array in [["you", PlayerCopy.WARDROBE_YOUR_PIP], ["friend", PlayerCopy.WARDROBE_FRIEND_VIEW]]:
		var button := Button.new()
		button.name = "WardrobeView_" + view[0]
		button.text = view[1]
		button.custom_minimum_size = Vector2(0, 40)
		button.add_theme_font_size_override("font_size", 14)
		button.pressed.connect(func() -> void: view_chosen.emit(view[0]))
		row.add_child(button)
		_views[view[0]] = button
	return holder

func _make_preview(color: Color) -> void:
	if is_instance_valid(preview):
		_pip_box.remove_child(preview)
		preview.queue_free()
	preview = PipAvatar.new(_reduced, color, BIG_VIEW)
	preview.place = PipOutfit.WARDROBE
	preview.smooth = true
	preview.name = "WardrobePip"
	_pip_box.add_child(preview)

func _shop_panel() -> Control:
	var panel := PanelContainer.new()
	panel.name = "WardrobeShopPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.draw.connect(func() -> void: if _look == LOOK_ORCHARD: OrchardSurface.paint(panel, 22, false))
	panel.resized.connect(panel.queue_redraw)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	column.add_child(top)
	_tab_row = HBoxContainer.new()
	_tab_row.name = "WardrobeTabs"
	_tab_row.add_theme_constant_override("separation", 6)
	_tab_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_tab_row)
	for tab: Array in [["all", PlayerCopy.WARDROBE_ALL], ["owned", PlayerCopy.WARDROBE_OWNED]]:
		var button := Button.new()
		button.name = "WardrobeTab_" + tab[0]
		button.text = tab[1]
		button.custom_minimum_size = Vector2(0, 44)
		button.add_theme_font_size_override("font_size", 17)
		button.pressed.connect(func() -> void: tab_chosen.emit(tab[0]))
		_tab_row.add_child(button)
		_tabs[tab[0]] = button
	_stays = ShopKit.text(PlayerCopy.WARDROBE_STAYS, 14, INK_SOFT)
	_stays.name = "WardrobeStays"
	_stays.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_stays)
	_status = ShopKit.text("", 18, INK)
	_status.name = "WardrobeStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	_retry = Button.new()
	_retry.name = "WardrobeRetry"
	_retry.text = PlayerCopy.WARDROBE_TRY_AGAIN
	_retry.custom_minimum_size = Vector2(0, 48)
	_retry.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_retry.pressed.connect(func() -> void: retry_pressed.emit())
	column.add_child(_retry)
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.name = "WardrobeScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# No bar, as the Orchard's row and the other scroll pages: a drag or the wheel scrolls, and no bar's room
	# is taken, so a list that grows past the view never changes the grid's width under it.
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	ThemeRules.touch_scroll(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 12)
	# The picked Orchard card's ring sits outside its card: the scroll reaches past the list so it is never cut.
	var reach := ThemeRules.with_room(scroll, _list, Orchard.RING_ROOM)
	column.add_child(reach)
	# The Orchard's plinths take the height this scroll has; where even the least ones overflow, the one vertical scroll
	# is cued by a fade and chevron under the last visible row (never a half-hidden row with no sign).
	_more = MoreFade.new(scroll)
	_more.name = "WardrobeMore"
	reach.add_child(_more)
	scroll.resized.connect(_fit_orchard)
	guide = Talk.Guide.new()
	guide.visible = false
	guide.reduced = _reduced
	guide.soundscape = _soundscape
	guide.tapped.connect(func() -> void: guide_tapped.emit())
	_list.add_child(guide)
	_list.add_child(_shelf_panel())
	_kinds = EvenRow.new()
	_kinds.name = "WardrobeKinds"
	_kinds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(_kinds)
	_grid = TileGrid.new()
	_grid.name = "WardrobeItems"
	_grid.tile = CARD_SIZE
	_grid.separation = 12
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_child(_grid)
	_orchard = Orchard.new()
	_orchard.reduced = _reduced
	_orchard.visible = false
	_orchard.item_chosen.connect(func(id: String) -> void: item_chosen.emit(id))
	_list.add_child(_orchard)
	_reactions = Reactions.new()
	_reactions.visible = false
	_reactions.face_chosen.connect(func(id: String) -> void: item_chosen.emit(id))
	_reactions.slot_chosen.connect(func(index: int) -> void: slot_chosen.emit(index))
	_list.add_child(_reactions)
	_abilities = Abilities.new()
	_abilities.visible = false
	_abilities.buy_pressed.connect(func(id: String) -> void: ability_buy.emit(id))
	_abilities.upgrade_pressed.connect(func(id: String) -> void: ability_upgrade.emit(id))
	_abilities.wear_pressed.connect(func(id: String) -> void: ability_wear.emit(id))
	_abilities.pick_pressed.connect(func(id: String) -> void: ability_pick.emit(id))
	_list.add_child(_abilities)
	_answers = Talk.Answers.new()
	_answers.visible = false
	_answers.picked.connect(func(mood: String) -> void: talk_picked.emit(mood))
	_list.add_child(_answers)
	return panel

## Tells the Orchard how much of the scroll's height is its own: the scroll's, less the room for its ring and whatever
## else the list shows above it (the Featured shelf and the tab row, which sit exactly where they do on every tab).
func _fit_orchard() -> void:
	if not _orchard.visible: return
	var sep := float(_list.get_theme_constant("separation"))
	var room := _scroll.size.y - 2.0 * Orchard.RING_ROOM
	for child: Node in _list.get_children():
		if child != _orchard and child is Control and (child as Control).visible: room -= (child as Control).get_combined_minimum_size().y + sep
	_orchard.fit_height(room)

## Dresses the shop panel in `look` (LOOK_POLLEN or LOOK_ORCHARD); its chips are made again by the next render.
func _set_look(look: Dictionary) -> void:
	_look = look
	_tabs_key = ""
	_cards_key = ""
	_shop.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(look.panel, 22), 18, 14))
	_shop.queue_redraw()
	_stays.add_theme_color_override("font_color", look.soft)
	_status.add_theme_color_override("font_color", look.ink)
	_shelf_title.add_theme_color_override("font_color", look.ink)
	_shelf.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(look.shelf, 16, look.shelf_edge), 12, 10))

## "Featured this week" in its own tinted panel: the title, then one line of cards.
func _shelf_panel() -> Control:
	_shelf = PanelContainer.new()
	_shelf.name = "WardrobeShelf"
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_shelf.add_child(column)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 8)
	var spark := Sparkle.new()
	spark.custom_minimum_size = Vector2(16, 16)
	spark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_child(spark)
	_shelf_title = ShopKit.text(PlayerCopy.WARDROBE_FEATURED, 17, INK, ShopKit.bold_font())
	title.add_child(_shelf_title)
	column.add_child(title)
	_featured = TileGrid.new()
	_featured.name = "WardrobeFeatured"
	_featured.single_row = true
	_featured.tile = SHELF_CARD_SIZE
	column.add_child(_featured)
	return _shelf

## Redraws the page from the flow's model.
func render(model: Dictionary) -> void:
	_model = model.duplicate(true)
	_show_chip(int(model.get("balance", -1)), bool(model.get("balance_known", int(model.get("balance", -1)) >= 0)), bool(model.get("bundles", false)), model.get("fruits", []))
	var status := str(model.get("status", ""))
	var line := status if not status.is_empty() else str(model.get("note", ""))
	_status.text = line
	_status.visible = not line.is_empty()
	_retry.visible = bool(model.get("retry", false))
	var shop := bool(model.get("shop", PollenSurfaces.shared().shop_visible()))
	var tab := str(model.get("tab", "all"))
	# The All items / Owned toggle's side: the tab itself, or on Orchard and Abilities the one remembered for them.
	var ownership := str(model.get("ownership", tab))
	_tabs.all.visible = bool(model.get("all_items", shop))
	_stays.visible = shop
	var orchard := tab == "orchard"
	if (LOOK_ORCHARD if orchard else LOOK_POLLEN) != _look: _set_look(LOOK_ORCHARD if orchard else LOOK_POLLEN)
	for key: String in _tabs:
		if key == ownership: _pill(_tabs[key], true)
		else: _pill(_tabs[key], false)
	var view := str(model.get("view", "you"))
	if view != _view:
		_view = view
		_make_preview(SpiritLook.MINT if view == "friend" else SpiritLook.PEACH)
	for key: String in _views: _switch_style(_views[key], key == view)
	var by_id := {}
	for entry: Dictionary in model.get("items", []) + model.get("sets", []) + model.get("reaction_entries", []): by_id[entry.id] = entry
	var ability_tab := tab == "abilities"
	var talk_tab := tab == "talk"
	var talk_on := bool(model.get("talk_on", false))
	var asked: Dictionary = model.get("guide", {})
	guide.visible = not asked.is_empty()
	if guide.visible: guide.say(str(asked.text), str(asked.mood), asked.get("sounds", {}), bool(asked.get("waits", false)))
	var talk: Dictionary = model.get("talk", {})
	_answers.visible = not talk.is_empty()
	if _answers.visible: _answers.show_answers(talk.answers, str(talk.picked), model.get("preview", {}))
	_orchard.visible = orchard
	_more.active = orchard
	if orchard: _fit_orchard.call_deferred()
	_abilities.visible = ability_tab
	if orchard: _orchard.render(_model)
	if ability_tab: _abilities.render(model.get("abilities_view", {}))
	var featured: Array = (model.get("featured", []) as Array).filter(func(id: String) -> bool: return by_id.has(id)).map(func(id: String) -> Dictionary: return by_id[id])
	var kind := str(model.get("kind", ""))
	var reacting := kind == "reactions" and not orchard
	var shown: Array = (model.get("items", []) as Array).filter(func(entry: Dictionary) -> bool: return in_tab(entry, tab) and (kind.is_empty() or Catalog.chip(entry.slot) == kind))
	# An empty list shows the drawing (empty_state.gd) with its case's line:
	# nothing owned, nothing in the shop, or no shop. Never while the status
	# line says loading or offline.
	var empty := ""
	if shown.is_empty() and status.is_empty() and not reacting:
		empty = PlayerCopy.WARDROBE_NOTHING_EARNED if not shop else (PlayerCopy.WARDROBE_NOTHING_IN_SHOP if tab == "all" else PlayerCopy.WARDROBE_NOTHING_OWNED)
	# Owned ends with Get more when the flow says so (model.more), after at least one owned card.
	var more := bool(model.get("more", false)) and not shown.is_empty()
	var key := var_to_str([featured, shown, model.get("kinds", []), kind, shop, empty, more, model.get("orchard", false), model.get("abilities_on", false), talk_on, view])
	if kind != _shown_kind:
		_shown_kind = kind
		_scroll.scroll_vertical = 0
	if ability_tab or orchard or talk_tab:
		# The shop's own list under the shared tab row: only the shelf, the chips and this tab's cards show.
		_cards_key = ""
		var tabs_key := var_to_str([model.get("kinds", []), bool(model.get("orchard", false)), bool(model.get("abilities_on", false)), talk_on, tab, featured])
		if tabs_key != _tabs_key:
			_tabs_key = tabs_key
			_fill(_featured, featured, true)
			_fill_kinds(model.get("kinds", []), "", bool(model.get("orchard", false)), bool(model.get("abilities_on", false)) or ability_tab, ability_tab, orchard, talk_on, talk_tab)
		else: _restyle(_featured)
		_grid.visible = false
		if is_instance_valid(_empty): _empty.visible = false
	elif key != _cards_key and not orchard:
		_tabs_key = ""
		_cards_key = key
		_fill(_featured, featured, true)
		_fill_kinds(model.get("kinds", []), kind, bool(model.get("orchard", false)), bool(model.get("abilities_on", false)), false, false, talk_on)
		_grid.tile = CARD_HEAD_SIZE if kind in HEAD_KINDS else CARD_SIZE
		_fill(_grid, shown, false)
		if more: _grid.add_child(_more_card(kind))
		_show_empty(empty)
	else:
		_restyle(_featured)
		_restyle(_grid)
	_reactions.visible = reacting
	if reacting:
		_grid.visible = false
		_reactions.render(model.get("reactions", {}))
	# This week's featured list shows on every shop tab (not Owned) whatever the chip, and hides only when it is empty.
	_shelf.visible = shop and ownership != "owned" and not featured.is_empty() and not guide.visible
	_show_selected(by_id.get(str(model.get("selected", "")), {}), shop, bool(model.get("buy_offline", false)), bool(model.get("fruits_blocked", false)))
	if ability_tab or talk_tab:
		action_button.visible = false
		_record_play.visible = false
		_record_download.visible = false
	_show_action(model.get("action", {}))
	if model.has("pip_name"): _name.text = str(model.pip_name)
	_pose = model.get("pip_pose", {})
	preview.rest_yaw = deg_to_rad(float(_pose.yaw)) if not _pose.is_empty() else preview.REST_YAW
	_stand_preview()
	if preview.has_method("wear"): preview.wear(model.get("preview", {}))
	if preview.has_method("show_face"): preview.show_face(_pose.face if model.get("pip_pose", {}).has("face") else model.get("preview_face", SpiritLook.NORMAL))
	# Records: the player stands beside the pip while one plays; the two switches show on the chip once one is owned.
	var records: Dictionary = model.get("records", {})
	var playing := not str(records.get("playing", "")).is_empty()
	if preview.has_method("show_record_player"): preview.show_record_player(playing, playing)
	# The switches follow the picked item (a record), never the open tab: a skin picked from Featured on Records has none.
	_record_row.visible = bool(records.get("switches", false)) and by_id.get(str(model.get("selected", "")), {}).get("slot", "") == Records.SLOT and not orchard
	for switch_key: String in _record_switches:
		var toggle: CheckButton = _record_switches[switch_key]
		var on := bool(records.get("home" if switch_key == Records.HOME_KEY else "menus", true))
		if toggle.button_pressed != on: toggle.set_pressed_no_signal(on)
	_update_dots(model, shop, tab, kind, featured, shown)

## The unread dots (kit/unread_dot.gd): the cards on show are glanced (seen once the tab or chip changes or the page
## closes, so their dots stay while the player looks), and the tabs and chips show a dot for what sits under them.
func _update_dots(model: Dictionary, shop: bool, tab: String, kind: String, featured: Array, shown: Array) -> void:
	var marks := UnreadMarks.shared()
	var here := tab + "|" + kind
	if here != _dots_for:
		marks.commit_glances()
		_dots_for = here
	var friend := str(model.get("view", "you")) == "friend"
	var view: Dictionary = WardrobeStore.shared().active_view()
	var worn := UnreadSources.wardrobe_ids(view)
	var unseen: Array = [] if friend else marks.unseen(UnreadSources.WARDROBE, worn.ids, worn.ready)
	var scope: String = WardrobeStore.shared().active_key()
	var steps: Dictionary = UnreadSources.ability_ids(AbilityStore.shared(), scope.get_slice("|", 0), scope.get_slice("|", 1)) if not scope.is_empty() else {"ids": [], "ready": false}
	var step_news: Array = [] if friend else marks.unseen(UnreadSources.ABILITIES, steps.ids, steps.ready)
	if tab == "abilities": marks.glance(UnreadSources.ABILITIES, step_news)
	elif tab != "orchard":
		for entry: Dictionary in featured + shown:
			if str(entry.id) in unseen: marks.glance(UnreadSources.WARDROBE, [str(entry.id)])
	var on_screen: Array = marks.glanced(UnreadSources.WARDROBE)
	var items: Array = model.get("items", [])
	var elsewhere := items.filter(func(entry: Dictionary) -> bool: return str(entry.id) in unseen and not str(entry.id) in on_screen)
	for grid: Container in [_featured, _grid]:
		for card: Node in grid.get_children():
			if card is Control and card.has_meta("item_id"): UnreadDot.show_on(card as Control, str(card.get_meta("item_id")) in unseen)
	for key: String in _tabs:
		var any := elsewhere.any(func(entry: Dictionary) -> bool: return in_tab(entry, key))
		UnreadDot.show_on(_tabs[key], any and key != str(model.get("ownership", tab)))
	for chip_button: Node in _kinds.get_children():
		var name_of_kind := str(chip_button.name).trim_prefix("WardrobeKind_")
		var has := false
		match name_of_kind:
			"orchard": has = elsewhere.any(func(entry: Dictionary) -> bool: return in_tab(entry, "orchard")) and tab != "orchard"
			"abilities": has = not step_news.is_empty() and tab != "abilities"
			Tabs.TALK: has = false
			_: has = elsewhere.any(func(entry: Dictionary) -> bool: return Catalog.chip(entry.slot) == name_of_kind) and (name_of_kind != kind or tab == "abilities" or tab == "orchard")
		UnreadDot.show_on(chip_button as Control, has)

## Whether `entry` lists in `tab`: the Orchard lists what is sold for Fruits
## (the records aside), Owned what is owned (either currency), All items the rest
## (Pollen, earned and the records).
static func in_tab(entry: Dictionary, tab: String) -> bool:
	var fruit: bool = entry.get("currency", "pollen") == "fruits"
	# A record sells for Fruits but lists on its own chip: All items and Owned, never in the Orchard.
	var record: bool = entry.get("slot", "") == Records.SLOT
	if tab == "orchard": return fruit and not record
	if tab == "owned": return bool(entry.get("owned", false))
	return not fruit or record

## The empty list's drawing with `line` under it, or none when `line` is empty.
func _show_empty(line: String) -> void:
	if is_instance_valid(_empty):
		_list.remove_child(_empty)
		_empty.queue_free()
	_empty = null
	_grid.visible = line.is_empty()
	if line.is_empty(): return
	_empty = ThemeRules.empty_state(_list, "wardrobe", "", line)

## The chip for `balance`, with its plus while bundles sell and its Fruit half
## while Fruits show (`fruits`, kit/pollen_chip.gd fruits_for); none until the server has said.
func _show_chip(balance: int, known: bool, plus: bool, fruits: Array = []) -> void:
	var wanted := [balance, known, plus, fruits]
	if wanted == _chip_shown: return
	_chip_shown = wanted
	if is_instance_valid(chip):
		_chip_box.remove_child(chip)
		chip.queue_free()
	chip = null
	if not known: return
	chip = PollenChip.make(balance, plus, fruits)
	chip.amount_pressed.connect(func() -> void: pollen_pressed.emit())
	chip.fruits_pressed.connect(func() -> void: fruits_pressed.emit())
	chip.plus_pressed.connect(func() -> void: plus_pressed.emit())
	_chip_box.add_child(chip)

func _show_selected(entry: Dictionary, shop: bool, buy_offline: bool = false, fruits_blocked: bool = false) -> void:
	action_button.visible = not entry.is_empty()
	_show_record_play(entry)
	_name.text = str(entry.get("name", ""))
	_hint.visible = true
	var fruit: bool = entry.get("currency", "") == "fruits"
	var record: bool = entry.get("slot", "") == Records.SLOT
	var word := Orchard.tier_word(str(entry.get("tier", ""))) if fruit and not record else ""
	_hint.text = PlayerCopy.ORCHARD_HINT % word.to_lower() if not word.is_empty() else PlayerCopy.WARDROBE_DRAG
	_note.text = ""
	_note.visible = false
	if entry.is_empty(): return
	action_button.disabled = false
	# Wear and Take off sound their own chime; a press toward Buy ticks.
	ButtonTicks.quiet(action_button, bool(entry.owned))
	var label := ""
	if bool(entry.get("face", false)) and bool(entry.owned):
		# A face: Put in a slot (a slotted one moves to another place), Cancel while the row waits.
		var swapping := bool((_model.get("reactions", {}) as Dictionary).get("swapping", false))
		var words := PlayerCopy.WARDROBE_CANCEL_SLOT if swapping else PlayerCopy.WARDROBE_PUT_IN_SLOT
		ShopKit.set_button_content(action_button, ShopKit.text(words, 22, CREAM if swapping else INK, ShopKit.bold_font()))
		action_button.accessibility_name = words
		if swapping: _outlined(action_button)
		else: _cream(action_button)
		return
	if bool(entry.get("classic", false)) and bool(entry.worn):
		# Classic is taken off by wearing another resting face.
		action_button.visible = false
		return
	if bool(entry.owned) and bool(entry.get("set", false)):
		# A set is worn piece by piece.
		action_button.visible = false
		return
	if bool(entry.owned):
		label = PlayerCopy.WARDROBE_TAKE_OFF if bool(entry.worn) else PlayerCopy.WARDROBE_WEAR
		if record: label = PlayerCopy.RECORD_PUT_AWAY if bool(entry.worn) else PlayerCopy.RECORD_CHOOSE
	elif not bool(entry.sold) or not shop:
		action_button.visible = false
		if entry.tier == "earned" and not str(entry.get("earn", "")).is_empty(): _set_note(str(entry.earn))
	elif bool(entry.locked):
		action_button.disabled = true
		_set_note(PlayerCopy.WARDROBE_LOCKED % str(entry.unlock_name))
	elif buy_offline:
		# Buying needs the server: the button keeps its price, greyed, and says why.
		action_button.disabled = true
		_set_note(PlayerCopy.WARDROBE_CONNECT_TO_BUY)
	elif fruit and fruits_blocked:
		# Spending Fruits waits while a refund left them below zero.
		action_button.disabled = true
		_set_note(PlayerCopy.ORCHARD_ERRORS.fruits_blocked)
	action_button.text = ""
	action_button.tooltip_text = ""
	if not label.is_empty():
		ShopKit.set_button_content(action_button, ShopKit.text(label, 22, INK, ShopKit.bold_font()))
		action_button.accessibility_name = label
		_cream(action_button)
		return
	if not action_button.visible: return
	# Buy for [grain] 20,000 (or [Fruit] 100 on plum), all inside the one button.
	var price := int(entry.price)
	ShopKit.set_button_content(action_button, Sheets.buy_words(price, 22, OrchardSurface.TEXT if fruit else INK, str(entry.get("currency", ""))))
	action_button.accessibility_name = PlayerCopy.WARDROBE_BUY % PollenMoney.grouped(price)
	if fruit: OrchardSurface.plum_button(action_button)
	else: _cream(action_button)

## The record's play square: shown for a picked record, a stop square while it plays, else a play triangle.
## The main button as the model names it ({"label", "lit"}), outlined while it is lit.
func _show_action(action: Dictionary) -> void:
	if action.is_empty(): return
	action_button.visible = true
	# Hidden keeps its place, so nothing moves when it comes.
	var hidden := bool(action.get("hidden", false))
	action_button.disabled = hidden
	action_button.modulate.a = 0.0 if hidden else 1.0
	action_button.text = ""
	ButtonTicks.quiet(action_button, false)
	var lit := bool(action.get("lit", false))
	ShopKit.set_button_content(action_button, ShopKit.text(str(action.label), 22, CREAM if lit else INK, ShopKit.bold_font()))
	action_button.accessibility_name = str(action.label)
	if lit: _outlined(action_button, Talk.PICKED)
	else: _cream(action_button)

func _stand_preview() -> void:
	if not is_instance_valid(preview): return
	Feelings.stand(preview, _pose)
	# A pip leaning to one side needs a little room to stay inside its panel.
	if not _pose.is_empty(): preview.scale *= POSED

func _show_record_play(entry: Dictionary) -> void:
	var record: bool = entry.get("slot", "") == Records.SLOT
	_record_download.reduced_motion = _reduced
	_record_download.follow([str(entry.id)] if record and bool(entry.owned) else [])
	_record_download.visible = _record_download.missing()
	_record_play.visible = record and not _record_download.missing()
	if not record: return
	var playing := bool(entry.get("playing", false))
	((_record_play.get_node("ButtonContent") as Node).get_child(0) as RecordGlyph).set_playing(playing)
	_record_play.accessibility_name = PlayerCopy.RECORD_STOP if playing else PlayerCopy.RECORD_PLAY

func _show_record_landed() -> void:
	_record_download.visible = false
	_record_play.visible = true

func _set_note(text: String) -> void:
	_note.text = text
	_note.visible = true

func _fill(box: Container, entries: Array, small: bool) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var shop := bool(_model.get("shop", false))
	for entry: Dictionary in entries: box.add_child(_card(entry, small, shop))

## Marks the picked card in `box` without making the cards again.
func _restyle(box: Container) -> void:
	var picked := str(_model.get("selected", ""))
	for card: Node in box.get_children():
		if not card is Button or not card.has_meta("item_id"): continue
		var id := str(card.get_meta("item_id", ""))
		var tier := str(card.get_meta("tier", "common"))
		var on := id == picked
		(card as Button).set_pressed_no_signal(on)
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			card.add_theme_stylebox_override(state, TierFrame.style(tier, 16, on or state in ["pressed", "hover_pressed"]))

func _fill_kinds(kinds: Array, picked: String, orchard: bool = false, abilities: bool = false, abilities_picked: bool = false, orchard_picked: bool = false, talk: bool = false, talk_picked_: bool = false) -> void:
	for child: Node in _kinds.get_children():
		_kinds.remove_child(child)
		child.queue_free()
	# One list for every view's row (wardrobe_tabs.gd).
	var tabs := Tabs.list(kinds, orchard, abilities, talk)
	_kinds.visible = tabs.size() > 1
	for tab: String in tabs:
		match tab:
			Tabs.ORCHARD: _kinds.add_child(_orchard_chip(orchard_picked))
			Tabs.ABILITIES: _kinds.add_child(_abilities_chip(abilities_picked))
			Tabs.TALK: _kinds.add_child(_talk_chip(talk_picked_))
			_: _kinds.add_child(_kind_button(tab, picked))

func _kind_button(kind: Variant, picked: String) -> Button:
	var button := Button.new()
	button.name = "WardrobeKind_" + str(kind)
	button.text = str(PlayerCopy.WARDROBE_SLOTS.get(kind, kind))
	button.custom_minimum_size = Vector2(0, 40)
	button.add_theme_font_size_override("font_size", TAB_FONT)
	var chosen: bool = kind == picked
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var fill: Color = _look.pick if chosen else (_look.chip if state in ["normal", "focus"] else Color(_look.chip).darkened(0.06))
		button.add_theme_stylebox_override(state, ThemeRules.padded(ThemeRules.rounded(fill, 12), TAB_PAD, 6))
		button.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, _look.pick_ink if chosen else _look.ink)
	button.pressed.connect(func() -> void: kind_chosen.emit(str(kind)))
	return button

## The slot chips' last one while Fruits show: the Fruit and "Orchard", opening the Orchard.
func _orchard_chip(chosen: bool = false) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.add_child(CurrencyMark.beside("fruits", TAB_FONT))
	row.add_child(ShopKit.text(PlayerCopy.ORCHARD_TAB, TAB_FONT, _look.pick_ink if chosen else _look.ink))
	var button := ShopKit.content_button(row, 40)
	# As narrow as the other chips: the Fruit and the word plus the chips' padding, measured in the tree
	# (content_button's own width is measured before the theme applies, too wide for one line of eight).
	var fit := func() -> void: button.custom_minimum_size.x = row.get_combined_minimum_size().x + TAB_PAD * 2
	fit.call()
	row.minimum_size_changed.connect(fit)
	button.name = "WardrobeKind_orchard"
	button.accessibility_name = PlayerCopy.ORCHARD_TAB
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var fill: Color = _look.pick if chosen else (_look.chip if state in ["normal", "focus"] else Color(_look.chip).darkened(0.06))
		button.add_theme_stylebox_override(state, ThemeRules.padded(ThemeRules.rounded(fill, 12), TAB_PAD, 6))
	button.pressed.connect(func() -> void: tab_chosen.emit("orchard"))
	return button

## The slot chips' last one while abilities show: "Abilities", opening that tab.
func _abilities_chip(chosen: bool = false) -> Button:
	var button := Button.new()
	button.name = "WardrobeKind_abilities"
	button.text = PlayerCopy.ABILITIES_TAB
	button.custom_minimum_size = Vector2(0, 40)
	button.add_theme_font_size_override("font_size", TAB_FONT)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var fill: Color = _look.pick if chosen else (_look.chip if state in ["normal", "focus"] else Color(_look.chip).darkened(0.06))
		button.add_theme_stylebox_override(state, ThemeRules.padded(ThemeRules.rounded(fill, 12), TAB_PAD, 6))
		button.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, _look.pick_ink if chosen else _look.ink)
	button.pressed.connect(func() -> void: tab_chosen.emit("abilities"))
	return button

## The last chip while the story is on: "Talk", opening that tab.
func _talk_chip(chosen: bool) -> Button:
	var button := _abilities_chip(chosen)
	button.name = "WardrobeKind_talk"
	button.text = PlayerCopy.TALK_TAB
	for connection: Dictionary in button.pressed.get_connections(): button.pressed.disconnect(connection.callable)
	button.pressed.connect(func() -> void: tab_chosen.emit("talk"))
	return button

## One item card in its tier frame. `small` is a shelf card.
func _card(entry: Dictionary, small: bool, shop: bool) -> Control:
	var picked := str(_model.get("selected", "")) == str(entry.id)
	var head_card: bool = not small and str(_model.get("kind", "")) in HEAD_KINDS
	return card_for(entry, small, shop, _reduced, _view == "friend", picked, func(id: String) -> void: item_chosen.emit(id), "", 1.0, 0.0, head_card)

## The same card for any page (the Wardrobe's, and a player's profile outfit grid,
## presentation/profile_page.gd). `chip` ("" for the Wardrobe's own tag, price and button):
## a slot word in a small pill where they go, with no button. `head_card` is the narrower Hat, Leaf and Face card. `art_scale` grows the picture (the profile fills its tile); `card_width` (0: the Wardrobe's) is the width a narrower card has.
static func card_for(entry: Dictionary, small: bool, shop: bool, reduced: bool, friend: bool, picked: bool, chosen: Callable, chip: String = "", art_scale: float = 1.0, card_width: float = 0.0, head_card: bool = false) -> Control:
	var card := Button.new()
	# A Hat, Leaf or Face card draws a taller picture (a head, not a whole pip).
	var art := art_scale * (HEAD_PICTURE if head_card else 1.0)
	card.name = ("WardrobeShelfCard_" if small else "WardrobeCard_") + str(entry.id)
	card.custom_minimum_size = SHELF_CARD_SIZE if small else CARD_HEAD_SIZE if head_card else CARD_SIZE + Vector2(0.0, CARD_PICTURE * (art_scale - 1.0))
	card.toggle_mode = true
	card.set_pressed_no_signal(picked)
	card.accessibility_name = str(entry.name)
	var tier := str(entry.tier)
	card.set_meta("item_id", str(entry.id))
	card.set_meta("tier", tier)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		card.add_theme_stylebox_override(state, TierFrame.style(tier, 16, picked or state in ["pressed", "hover_pressed"]))
	card.pressed.connect(func() -> void: if chosen.is_valid(): chosen.call(str(entry.id)))
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 8 if small else CARD_PAD)
	card.add_child(margin)
	if small:
		# A shelf card's face keeps the full card size and shrinks with the card (kit/tile_grid.gd FACE).
		margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		margin.size = SHELF_CARD_SIZE
		card.set_meta(TileGrid.FACE, margin)
	else:
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	margin.add_child(column)
	var picture := PanelContainer.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.add_theme_stylebox_override("panel", ThemeRules.rounded(PICTURE, 12))
	picture.custom_minimum_size.y = ShopKit.tile(64.0) if small else CARD_PICTURE * art
	column.add_child(picture)
	var record: bool = entry.slot == Records.SLOT
	if record:
		# A record: its sleeve, whole, on the card (content/cosmetics/records.gd).
		var sleeve := TextureRect.new()
		sleeve.name = "RecordSleeve"
		sleeve.texture = LazyScripts.fetch(Catalog.sleeve(str(entry.id))) as Texture2D if ResourceLoader.exists(Catalog.sleeve(str(entry.id))) else null
		sleeve.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sleeve.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sleeve.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sleeve.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sleeve.size_flags_vertical = Control.SIZE_EXPAND_FILL
		picture.add_child(sleeve)
	elif entry.slot == "rest_face":
		# A resting face: the head front on, as faces board 4 crops it, so Button, Bean and Round read apart.
		# Drawn flat on a shelf card too: no still pip to wait for, so it never sits blank.
		var head := RestFace.new()
		head.color = "mint" if friend else "peach"
		head.expression = "normal" if bool(entry.get("classic", false)) else str(entry.id)
		head.custom_minimum_size = Vector2.ONE * (ShopKit.tile(64.0) if small else CARD_PICTURE * art)
		head.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		picture.add_child(head)
	else:
		var pip_size: Vector2 = SHELF_PIP if small else CARD_PIP * art_scale
		if str(entry.slot) == "trail":
			pip_size.x = (SHELF_PIP if small else CARD_PIP).x * TRAIL_PIP_WIDTH
			# A card narrower than the Wardrobe's (the profile's grid) keeps the trail inside its picture.
			if card_width > 0.0: pip_size.x = minf(pip_size.x, card_width - 2.0 * CARD_PAD - 12.0)
		var head_view: bool = head_card and str(entry.slot) in ["hat", "leaf"]
		if head_view: pip_size = Vector2.ONE * (CARD_PICTURE * art - 4.0)
		var pip := PipAvatar.new(reduced, SpiritLook.PEACH, pip_size, true)
		pip.place = PipOutfit.WARDROBE
		if head_view: pip.fixed_fov = PipStage.HEAD_FOV
		pip.item_card = true
		# An entry may bring its own look (another player's pack item); an item card shows only that item, never the worn ability pack.
		pip.outfit = (entry.look as Dictionary).duplicate() if entry.get("look") is Dictionary else Outfit.of(str(entry.id))
		pip.animate_moving = true
		pip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		picture.add_child(pip)
	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title_row)
	# A narrow card (the profile's grid) gives the name the whole row, wrapping to a second line rather than
	# cutting it, and the tier word moves to the bottom row.
	var narrow := card_width > 0.0 and not small
	var title := ShopKit.text(str(entry.name), ShopKit.tile_text(13 if small else 15), INK, ShopKit.bold_font())
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if narrow:
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_row.add_child(title)
	# An Orchard item (in Owned) has its Orchard word; the Pollen tiers their mark and word.
	var tier_mark: Control = null
	if record: pass
	elif not small and entry.get("currency", "") == "fruits": tier_mark = ShopKit.text(Orchard.tier_word(tier).to_upper(), ShopKit.tile_text(11), INK_SOFT, ShopKit.bold_font())
	elif not small: tier_mark = TierFrame.label(tier, ShopKit.tile_text(11), ShopKit.bold_font())
	# A Hat, Leaf or Face card is narrow too: its name gets the whole line and the tier sits under it.
	if tier_mark != null and head_card: column.add_child(tier_mark)
	elif tier_mark != null and not narrow: title_row.add_child(tier_mark)
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("separation", 6)
	column.add_child(bottom)
	if not chip.is_empty():
		bottom.add_child(_tag(chip))
		if narrow and tier_mark != null:
			var gap := Control.new()
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bottom.add_child(gap)
			bottom.add_child(tier_mark)
		return card
	if tier == "earned" and shop and not small: bottom.add_child(_lock_chip())
	if bool(entry.worn) or bool(entry.owned):
		var spacer := Control.new()
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if tier == "earned" and shop and not small: bottom.add_child(spacer)
		var tag := PlayerCopy.WARDROBE_WEARING if bool(entry.worn) else PlayerCopy.WARDROBE_OWNED_TAG
		if record and bool(entry.worn): tag = PlayerCopy.RECORD_ON
		if record and bool(entry.get("playing", false)): tag = PlayerCopy.RECORD_PLAYING
		bottom.add_child(_tag(tag))
	elif record and bool(entry.get("playing", false)):
		bottom.add_child(_tag(PlayerCopy.RECORD_PLAYING))
	elif bool(entry.sold) and shop:
		bottom.add_child(ShopKit.amount(int(entry.price), ShopKit.tile_text(13 if small else 15), INK, "", "", str(entry.get("currency", ""))))
	return card

## The Owned tab's Get more card for slot `kind`: an item card's size, the
## bare hanger where the pip would be, and the words under it.
func _more_card(kind: String) -> Button:
	var card := Button.new()
	card.name = "WardrobeGetMore"
	card.custom_minimum_size = CARD_HEAD_SIZE if kind in HEAD_KINDS else CARD_SIZE
	card.accessibility_name = PlayerCopy.WARDROBE_GET_MORE
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		card.add_theme_stylebox_override(state, ThemeRules.rounded(Color.TRANSPARENT if state in ["normal", "focus"] else Color(CHIP, 0.6), 16))
	card.pressed.connect(func() -> void: more_chosen.emit(kind))
	var art := MoreArt.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_child(art)
	var words := ShopKit.text(PlayerCopy.WARDROBE_GET_MORE, 15, INK_SOFT, ShopKit.bold_font())
	words.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	words.offset_top = CARD_PAD + CARD_PICTURE
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(words)
	return card

## Yours or Wearing, in a small mint pill.
static func _tag(text: String) -> Control:
	return ShopKit.tag(text)

## The Earned items' "Not for sale" chip with its lock.
static func _lock_chip() -> Control:
	var pill := PanelContainer.new()
	pill.name = "WardrobeNotForSale"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(Color("e3ebe7"), 10, TierFrame.frame("earned")), 8, 2))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	row.add_child(TierFrame.mark("earned", 12.0))
	row.add_child(ShopKit.text(PlayerCopy.WARDROBE_NOT_FOR_SALE, 12, TierFrame.ink("earned"), ShopKit.bold_font()))
	pill.add_child(row)
	return pill

## A tab: the picked one is a mint pill, the others plain words.
func _pill(button: Button, picked: bool) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var fill: Color = _look.pill if picked else (Color.TRANSPARENT if state in ["normal", "focus"] else _look.chip)
		button.add_theme_stylebox_override(state, ThemeRules.padded(ThemeRules.rounded(fill, 14), 16, 6))
		button.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, _look.pill_ink if picked else _look.soft)

## A part of the pip switch: picked is mint on the dark panel.
func _switch_style(button: Button, picked: bool) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var fill := MINT if picked else (Color.TRANSPARENT if state in ["normal", "focus"] else Color("1d4a44"))
		button.add_theme_stylebox_override(state, ThemeRules.padded(ThemeRules.rounded(fill, 11), 12, 4))
		button.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, INK if picked else CREAM)

## The main button in cream, as the board draws it.
func _cream(button: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var fill := Color("f4f1e2")
		if state == "hover": fill = Color("ffffff")
		if state in ["pressed", "hover_pressed"]: fill = Color("e4e0cd")
		if state == "disabled": fill = Color("8f9f97")
		button.add_theme_stylebox_override(state, ThemeRules.rounded(fill, 16))

## The play triangle or the stop square of a record's player button, drawn in the kit's ink.
class RecordGlyph extends Control:
	const SIDE := 22.0
	var _playing := false

	func _init() -> void:
		custom_minimum_size = Vector2(SIDE, SIDE)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_playing(on: bool) -> void:
		if on == _playing: return
		_playing = on
		queue_redraw()

	func is_playing() -> bool:
		return _playing

	func _draw() -> void:
		var ink := ShopKit.INK
		if _playing:
			draw_rect(Rect2(Vector2(3, 3), Vector2(SIDE - 6, SIDE - 6)), ink, true)
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(5, 2), Vector2(SIDE - 2, SIDE * 0.5), Vector2(5, SIDE - 2)]), ink)

## The main button outlined in cream on the dark panel (Cancel while a face waits for a slot).
func _outlined(button: Button, fill := Color.TRANSPARENT) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var box := ThemeRules.rounded(fill.blend(Color(1, 1, 1, 0.08)) if state in ["hover", "pressed", "hover_pressed"] else fill, 16, CREAM)
		box.set_border_width_all(2)
		button.add_theme_stylebox_override(state, box)

## A resting face on a card: the pip's head drawn flat with the game's own
## shapes (empty_state_art.gd spirit, SpiritLook.eye_contours), once.
class RestFace extends Control:
	var expression := "normal"
	## "peach", or "mint" while the page shows your pip as your friend sees it.
	var color := "peach"
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var scale := minf(size.x, size.y) * 0.5 / (EmptyArt.Look.HEAD_HALF.x * EmptyArt.UNIT * 1.05)
		EmptyArt.spirit(self, Transform2D(0.0, Vector2(scale, scale), 0.0, size * 0.5 + Vector2(0, size.y * 0.06)), {"color": color, "eyes": expression}, true)

## The flat oval under the big pip's feet.
class Floor extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var centre := Vector2(size.x * 0.5, size.y * 0.9)
		draw_set_transform(centre, 0.0, Vector2(1.0, 0.24))
		draw_circle(Vector2.ZERO, size.x * 0.48, Color("24524b"), true, -1.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## The Get more card's drawing: a dashed card and picture with the empty
## Wardrobe's bare hanger in it (empty_state_art.gd "wardrobe"). It draws in
## _draw only, so it costs nothing on idle frames.
class MoreArt extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var spec: Dictionary = EmptyArt.CARDS.wardrobe
		var picture := Rect2(CARD_PAD, CARD_PAD, size.x - CARD_PAD * 2, ShopKit.tile(72.0))
		EmptyArt.ghost_outline(self, Rect2(Vector2.ONE, size - Vector2(2, 2)), spec.radius, picture, spec.slot_radius, spec.ink)
		EmptyArt.scene(self, "wardrobe", picture)

## The small four-point sparkle beside "Featured this week".
class Sparkle extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		var points := PackedVector2Array()
		for index in range(8):
			var reach := r if index % 2 == 0 else r * 0.3
			var angle := -PI * 0.5 + TAU * index / 8.0
			points.append(c + Vector2(cos(angle), sin(angle)) * reach)
		draw_colored_polygon(points, Color("3f8f68"))

## The Orchard's scroll cue: a fade into the panel's plum and a small chevron at the bottom of the scroll while more lies
## below, nothing once the end shows. It never takes a tap.
class MoreFade extends Control:
	const HEIGHT := 44.0
	var _scroll: ScrollContainer
	## On while the Orchard shows (the plum fade would be wrong on the cream shop).
	var active := false:
		set(value):
			active = value
			queue_redraw()

	func _init(scroll: ScrollContainer) -> void:
		_scroll = scroll
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bar := scroll.get_v_scroll_bar()
		bar.value_changed.connect(func(_value: float) -> void: queue_redraw())
		bar.changed.connect(queue_redraw)
		scroll.resized.connect(queue_redraw)

	func more() -> bool:
		var bar := _scroll.get_v_scroll_bar()
		return active and _scroll.is_visible_in_tree() and bar.max_value - bar.page > _scroll.scroll_vertical + 1.0

	func _draw() -> void:
		if not more(): return
		var deep := OrchardSurface.DEEP
		var base := size.y - Orchard.RING_ROOM
		for step in range(int(HEIGHT)):
			var alpha := float(step + 1) / HEIGHT
			draw_line(Vector2(Orchard.RING_ROOM, base - HEIGHT + step), Vector2(size.x - Orchard.RING_ROOM, base - HEIGHT + step), Color(deep, alpha * 0.9))
		var mid := Vector2(size.x * 0.5, base - 14.0)
		draw_polyline(PackedVector2Array([mid + Vector2(-10, -4), mid + Vector2(0, 5), mid + Vector2(10, -4)]), OrchardSurface.PEACH, 3.0, true)
