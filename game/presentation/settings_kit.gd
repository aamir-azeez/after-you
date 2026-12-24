extends RefCounted
## The Settings page's look and its shared builders: on/off settings as tiles (two to
## a row in a grid), one row builder per other kind (choice, link, action,
## info), the category rail item, the header pieces and the cream panel. presentation/settings_flow.gd puts them
## together from the rows table (presentation/settings_rows.gd); nothing here
## reads saves or knows a setting by name.
##
## Every interactive control is named by its row id (a rail item by
## "category_<id>"), so code and tests find a row with find_child(id) whatever
## its wording. Row and tile text is drawn by labels inside the control, which
## ignore the mouse, so the whole row or tile is one touch target.
const TapReach = preload("res://presentation/kit/tap_reach.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const NUNITO := preload("res://assets/fonts/nunito.ttf")
const FREDOKA := preload("res://assets/fonts/fredoka.ttf")
const CHEVRON := preload("res://assets/ui/settings/chevron.svg")
const CHECK := preload("res://assets/ui/settings/check.svg")
const RESET := preload("res://assets/ui/settings/reset.svg")
const TRASH := preload("res://assets/ui/social/trash.svg")

## The page: dark teal behind, a cream panel, mint for on and selected.
const PAGE := Color("123a3d")
const PANEL := Color("f1efdb")
const INK := Color("173f40")
const INK_SOFT := Color("49675f")
const CREAM := Color("f1efdb")
const MUTED := Color("b4cec3")
const MINT := Color("a9dbc4")
const DIVIDER := Color("dfe2cc")
const PRESSED := Color("e6e5cd")
const SEGMENTS := Color("e4e5d0")
const FIELD := Color("e8e8d3")
const DISABLED_INK := Color("8e9c92")
## A toggle tile: a lighter cream card with a faint edge, a mint well for its icon.
const TILE := Color("fbf8ec")
const TILE_EDGE := Color("ddd6bf")
const TILE_HELD := Color("efeadb")
const ICON_WELL := Color("bfe6d5")
const TRACK_ON_EDGE := Color("7cc7a8")
const TRACK_OFF_TILE := Color("d8d3c0")
const TRACK_OFF_EDGE := Color("c4bea8")
const KNOB_OFF_TILE := Color("8a948c")
## Pollen board 1's featured row: pale gold with the store card's gold edge.
const FEATURE := Color("fbf3d6")
const FEATURE_HELD := Color("f5e9c2")
const FEATURE_EDGE := Color("ecd48e")
const TILE_GAP := 16
## Space inside a row; the panel's own padding plus this lines text up with the title.
const ROW_PAD := 12
const ROW_GAP := 2

static var _fonts: Dictionary = {}
static var _knobs: Dictionary = {}
static var _blank: Texture2D

static func font(weight: int, title: bool = false) -> FontVariation:
	var key := ("t" if title else "b") + str(weight)
	if not _fonts.has(key):
		var variation := FontVariation.new()
		variation.base_font = FREDOKA if title else NUNITO
		variation.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): float(weight)}
		_fonts[key] = variation
	return _fonts[key]

static func label(text: String, size: int, color: Color, weight: int = 500, title: bool = false) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_override("font", font(weight, title))
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

static func note(text: String, color: Color = INK_SOFT) -> Label:
	var result := label(text, 15, color)
	result.name = "Note"
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.visible = not text.is_empty()
	return result

static func icon(texture: Texture2D, side: float, tint: Color) -> TextureRect:
	var result := TextureRect.new()
	result.texture = texture
	result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	result.custom_minimum_size = Vector2(side, side)
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	result.modulate = tint
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

static func rounded(color: Color, radius: int, border: Color = Color.TRANSPARENT, border_width: int = 1) -> StyleBoxFlat:
	var style := ControlTheme.rounded(color, radius, border)
	if border.a > 0.0: style.set_border_width_all(border_width)
	return style

static func _hbox(separation: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box

static func _vbox(separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box

static func pad(child: Control, horizontal: int, vertical: int) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, horizontal)
	for side: String in ["top", "bottom"]: margin.add_theme_constant_override("margin_" + side, vertical)
	margin.add_child(child)
	return margin

static func _blank_icon() -> Texture2D:
	if _blank == null:
		var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		image.fill(Color.TRANSPARENT)
		_blank = ImageTexture.create_from_image(image)
	return _blank

## A row's tap surface: the cream of the panel at rest, a shade darker while
## pressed or hovered, and a mint ring for keyboard focus. A switch that is on
## keeps the panel's cream: its switch shows it.
static func _row_surface(button: BaseButton) -> void:
	var toggles := button.toggle_mode
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var fill := PRESSED if state in ["hover", "hover_pressed"] or (state == "pressed" and not toggles) else PANEL
		button.add_theme_stylebox_override(state, rounded(fill, 14))
	button.add_theme_stylebox_override("focus", rounded(Color.TRANSPARENT, 14, MINT, 2))
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

## A featured row (pollen board 1's Pollen row): the same tap row on a pale gold
## surface with a gold edge, a little deeper while held or hovered.
static func featured_surface(button: BaseButton) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var fill := FEATURE_HELD if state in ["hover", "hover_pressed", "pressed"] else FEATURE
		button.add_theme_stylebox_override(state, rounded(fill, 14, FEATURE_EDGE, 2))
	button.add_theme_stylebox_override("focus", rounded(Color.TRANSPARENT, 14, INK, 2))

## The label and note of a row, stacked.
static func _texts(row: Dictionary, label_color: Color = INK) -> VBoxContainer:
	var texts := _vbox(ROW_GAP)
	texts.name = "Texts"
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := label(str(row.label), 20, label_color, 600)
	title.name = "Label"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(title)
	texts.add_child(note(str(row.get("note", ""))))
	return texts

## A tappable row: the button under, its content over it. The holder sizes to
## the content, and the button fills the holder.
static func _tap_row(row: Dictionary, button: BaseButton, trailing: Control) -> Control:
	var holder := MarginContainer.new()
	holder.name = str(row.id) + "Row"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.name = str(row.id)
	button.accessibility_name = str(row.label)
	_row_surface(button)
	holder.add_child(button)
	var line := _hbox(16)
	line.add_child(_texts(row))
	if trailing != null: line.add_child(trailing)
	holder.add_child(pad(line, ROW_PAD, 20))
	return holder

## An on/off setting as a tile: its icon in a mint well and a big switch on
## top, its name and note below. The whole tile is the CheckButton, so a tap
## anywhere flips it; the switch only shows the state. While a finger is down
## the tile darkens a little.
static func toggle_tile(row: Dictionary, pressed: bool, icon_texture: Texture2D, compact: bool = false) -> Control:
	var holder := MarginContainer.new()
	holder.name = str(row.id) + "Row"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var button := CheckButton.new()
	button.name = str(row.id)
	button.accessibility_name = str(row.label)
	button.accessibility_description = str(row.get("note", ""))
	for icon_name: String in ["checked", "unchecked", "checked_disabled", "unchecked_disabled", "checked_mirrored", "unchecked_mirrored", "checked_disabled_mirrored", "unchecked_disabled_mirrored"]:
		button.add_theme_icon_override(icon_name, _blank_icon())
	button.button_pressed = pressed
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tile_surface(button, false)
	button.button_down.connect(func(): _tile_surface(button, true))
	button.button_up.connect(func(): _tile_surface(button, false))
	holder.add_child(button)
	var stack := _vbox(2 if compact else 4)
	var top := _hbox(12)
	var well := PanelContainer.new()
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.custom_minimum_size = Vector2(46, 46)
	well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	well.add_theme_stylebox_override("panel", rounded(ICON_WELL, 23))
	var glyph := icon(icon_texture, 24, INK)
	glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	well.add_child(glyph)
	top.add_child(well)
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	var mark := Switch.new()
	mark.button = button
	button.toggled.connect(func(_on: bool): mark.refresh())
	top.add_child(mark)
	stack.add_child(top)
	var space := Control.new()
	space.custom_minimum_size.y = 0 if compact else 8
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(space)
	var title := label(str(row.label), 19, INK, 700)
	title.name = "Label"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(title)
	stack.add_child(note(str(row.get("note", ""))))
	holder.add_child(pad(stack, 22, 10 if compact else 18))
	return holder

## The tile's card: cream with a faint edge, a shade darker while held, and an
## ink ring for keyboard focus. Being on never changes the card; the switch says it.
static func _tile_surface(button: BaseButton, held: bool) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var fill := TILE_HELD if held else TILE
		var edge := Color(INK, 0.3) if state in ["hover", "hover_pressed"] and not held else TILE_EDGE
		button.add_theme_stylebox_override(state, rounded(fill, 18, edge, 2))
	button.add_theme_stylebox_override("focus", rounded(Color.TRANSPARENT, 18, INK, 2))

## Tiles two to a row (`columns`). An odd last tile keeps its column's width.
static func tile_grid(columns: int = 2) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = "Tiles"
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", TILE_GAP)
	grid.add_theme_constant_override("v_separation", TILE_GAP)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return grid

## A soft cream fade over the panel's bottom edge while more rows lie below.
static func bottom_fade() -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(PANEL, 0.0))
	gradient.set_color(1, PANEL)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	texture.width = 4
	texture.height = 64
	var fade := TextureRect.new()
	fade.name = "MoreBelow"
	fade.texture = texture
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	fade.offset_top = -40
	return fade

## A row that opens something: a chevron, or a live value before it.
static func link_row(row: Dictionary, value: String = "") -> Control:
	var trailing := _hbox(10)
	var shown := label(value, 17, INK_SOFT, 600)
	shown.name = "Value"
	shown.visible = not value.is_empty()
	shown.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	trailing.add_child(shown)
	trailing.add_child(icon(CHEVRON, 20, INK_SOFT))
	return _tap_row(row, Button.new(), trailing)

## A row that acts in place. Its result shows in the Detail box under it.
static func action_row(row: Dictionary) -> Control:
	var block := _vbox(0)
	block.name = str(row.id) + "Block"
	block.add_child(_tap_row(row, Button.new(), null))
	var detail := _vbox(10)
	detail.name = "Detail"
	detail.mouse_filter = Control.MOUSE_FILTER_PASS
	detail.visible = false
	block.add_child(pad(detail, ROW_PAD, 0))
	block.get_child(1).name = "DetailPad"
	return block

## Something to read, not to tap.
static func info_row(row: Dictionary) -> Control:
	var texts := _texts(row, INK)
	var title: Label = texts.get_node("Label")
	if str(row.label).is_empty(): title.visible = false
	var holder := pad(texts, ROW_PAD, 16)
	holder.name = str(row.id)
	return holder

## A group heading over a run of rows: the title face (Fredoka, as the game's other section headings) a size up, with a mint bar beside it and room above. No surface, so it never reads as a row to tap.
static func heading_row(row: Dictionary) -> Control:
	var line := _hbox(10)
	var bar := ColorRect.new()
	bar.color = TRACK_ON_EDGE
	bar.custom_minimum_size = Vector2(5, 22)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(bar)
	var title := label(str(row.label), 24, INK, 600, true)
	title.name = "Label"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	var holder := pad(line, ROW_PAD, 8)
	holder.add_theme_constant_override("margin_top", 22)
	holder.name = str(row.id)
	return holder

## A destructive action: a coral button in its own block, apart from the rest.
static func danger_row(row: Dictionary) -> Control:
	var button := Button.new()
	button.name = str(row.id)
	button.text = str(row.label)
	button.custom_minimum_size.y = 54
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.add_theme_font_override("font", font(700))
	button.add_theme_font_size_override("font_size", 18)
	ControlTheme.danger(button, TRASH)
	var holder := pad(button, ROW_PAD, 18)
	holder.name = str(row.id) + "Row"
	return holder

## A choice: its label and note, then the options as one segmented control,
## beside the text when the panel is wide and under it when narrow.
static func choice_row(row: Dictionary, selected: String, stacked: bool) -> Control:
	var line := BoxContainer.new()
	line.vertical = stacked
	line.add_theme_constant_override("separation", 12 if stacked else 20)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(_texts(row))
	var track := PanelContainer.new()
	track.name = str(row.id)
	var style := rounded(SEGMENTS, 16)
	for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: style.set_content_margin(side, 4)
	track.add_theme_stylebox_override("panel", style)
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	track.mouse_filter = Control.MOUSE_FILTER_PASS
	var options := _hbox(4)
	options.name = "Options"
	track.add_child(options)
	var group := ButtonGroup.new()
	for option: Array in row.options:
		var button := Button.new()
		button.name = "Option_" + str(option[0])
		button.text = str(option[1])
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = str(option[0]) == selected
		button.set_meta("value", str(option[0]))
		button.custom_minimum_size = Vector2(112, 48)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_font_override("font", font(700))
		button.add_theme_font_size_override("font_size", 17)
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var fill := MINT if state in ["pressed", "hover_pressed"] else PRESSED if state == "hover" else Color(SEGMENTS, 0.0)
			button.add_theme_stylebox_override(state, ControlTheme.padded(rounded(fill, 12), 14.0, 6.0))
		button.add_theme_stylebox_override("focus", ControlTheme.padded(rounded(Color.TRANSPARENT, 12, INK, 2), 14.0, 6.0))
		for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(key, INK)
		button.add_theme_color_override("font_disabled_color", DISABLED_INK)
		options.add_child(button)
	line.add_child(track)
	var holder := pad(line, ROW_PAD, 20)
	holder.name = str(row.id) + "Row"
	return holder

## The Look row: its label and note, then one card per option in a grid
## (row.cards: [{value, title, note, icon, zoom, zoom_label}]). A card with a
## `zoom` shows that picture under its note, a real 3x crop of the game with its
## small label; the card of `suggested` wears the For this phone tag; the one
## selected is mint with an ink edge and a check. The cards are the row's
## "Options" (named Option_<value>, as a choice's), so refresh and tests read
## them like a choice. width: the panel's width, to size the close-ups.
static func look_row(row: Dictionary, selected: String, suggested: String, stacked: bool, width: float) -> Control:
	var texts := _texts(row)
	var columns: int = 2 if stacked else row.cards.size()
	var card_width: float = (width - LOOK_GAP * (columns - 1)) / columns
	var track := MarginContainer.new()
	track.name = str(row.id)
	track.mouse_filter = Control.MOUSE_FILTER_PASS
	var grid := GridContainer.new()
	grid.name = "Options"
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", LOOK_GAP)
	grid.add_theme_constant_override("v_separation", LOOK_GAP)
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	track.add_child(grid)
	var group := ButtonGroup.new()
	for card: Dictionary in row.cards:
		var button := _look_card(card, str(card.value) == suggested, card_width)
		button.button_group = group
		button.button_pressed = str(card.value) == selected
		grid.add_child(button)
		paint_look(button)
		button.toggled.connect(func(_on: bool): paint_look(button))
	_make_room_for_tag(grid)
	var column := _vbox(4)
	column.add_child(texts)
	column.add_child(track)
	var holder := pad(column, ROW_PAD, 4)
	holder.name = str(row.id) + "Row"
	return holder

## Where the For this phone tag takes a line of its own, every picture gives
## that line back, so the row stays as tall as before.
static func _make_room_for_tag(grid: GridContainer) -> void:
	var tag := grid.find_child("Suggested", true, false) as Control
	if tag == null: return
	var flow := tag.get_parent() as HFlowContainer
	var pictures := grid.find_children("Closeup", "", true, false)
	flow.sort_children.connect(func() -> void:
		var taken := tag.size.y + flow.get_theme_constant("v_separation") if flow.get_line_count() > 1 else 0.0
		for picture: Control in pictures:
			picture.custom_minimum_size.y = float(picture.get_meta("height")) - taken)

const LOOK_GAP := 12
## The close-up share of its full card width: the Look row fits the Graphics page without scrolling.
const LOOK_ZOOM_SHARE := 0.78
const GOLD := Color("f0cd7a")
const LOOK_FILL := Color("f8f6e6")
const LOOK_FILL_ON := Color("e2f3ea")

static func _look_card(card: Dictionary, suggested: bool, card_width: float) -> Button:
	var button := LookCard.new()
	button.name = "Option_" + str(card.value)
	button.toggle_mode = true
	button.set_meta("value", str(card.value))
	button.accessibility_name = "%s. %s" % [card.title, card.note]
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_stretch_ratio = float(card.get("ratio", 1.0))
	for state: String in ["normal", "hover", "disabled"]:
		button.add_theme_stylebox_override(state, rounded(PRESSED if state == "hover" else LOOK_FILL, 18, TILE_EDGE, 2))
	for state: String in ["pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, rounded(LOOK_FILL_ON, 18, INK, 4))
	button.add_theme_stylebox_override("focus", rounded(Color.TRANSPARENT, 18, INK, 2))
	var stack := _vbox(5)
	# The For this phone tag drops under the title on a card too narrow for both.
	var flow := HFlowContainer.new()
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 2)
	var head := _hbox(10)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_child(head)
	if card.get("icon") is Texture2D:
		var well := PanelContainer.new()
		well.mouse_filter = Control.MOUSE_FILTER_IGNORE
		well.custom_minimum_size = Vector2(34, 34)
		well.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		well.add_theme_stylebox_override("panel", rounded(ICON_WELL, 19))
		var glyph := icon(card.icon, 22, INK)
		glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		well.add_child(glyph)
		head.add_child(well)
	var title := label(str(card.title), 20, INK, 700)
	title.name = "Label"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	if suggested:
		var tag := PanelContainer.new()
		tag.name = "Suggested"
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var style := rounded(GOLD, 11)
		style.content_margin_left = 8
		style.content_margin_right = 8
		style.content_margin_top = 1
		style.content_margin_bottom = 1
		tag.add_theme_stylebox_override("panel", style)
		tag.add_child(label(PlayerCopy.SETTINGS_LOOK_FOR_PHONE, 11, INK, 800))
		flow.add_child(tag)
	stack.add_child(flow)
	var note_label := note(str(card.note))
	note_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(note_label)
	if card.get("zoom") is Texture2D:
		var zoom := Closeup.new()
		zoom.name = "Closeup"
		zoom.texture = card.zoom
		var chip := PanelContainer.new()
		chip.name = "Chip"
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var chip_style := rounded(CREAM, 10, INK, 1)
		chip_style.content_margin_left = 7
		chip_style.content_margin_right = 7
		chip_style.content_margin_top = 1
		chip_style.content_margin_bottom = 1
		chip.add_theme_stylebox_override("panel", chip_style)
		var caption := label("%s · %s" % [card.zoom_label, PlayerCopy.SETTINGS_LOOK_ZOOM_SUFFIX], 10, INK, 700)
		caption.name = "Caption"
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.set_meta("full", caption.text)
		chip.add_child(caption)
		zoom.add_child(chip)
		chip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		chip.offset_left = 7
		chip.offset_top = -27
		chip.offset_bottom = -7
		zoom.chip = chip
		zoom.custom_minimum_size.y = roundf(LOOK_ZOOM_SHARE * (card_width - 24.0) * float(card.zoom.get_height()) / float(card.zoom.get_width()))
		zoom.set_meta("height", zoom.custom_minimum_size.y)
		stack.add_child(zoom)
	var inner := pad(stack, 12, 6)
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(inner)
	button.follow(inner)
	var check := CheckBadge.new()
	check.name = "Check"
	check.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	check.offset_left = -42
	check.offset_top = -42
	check.offset_right = -14
	check.offset_bottom = -14
	check.visible = false
	button.add_child(check)
	return button

## A Look card shows its check while it is the selected one.
static func paint_look(card: Button) -> void:
	var check := card.get_node_or_null("Check") as Control
	if check != null: check.visible = card.button_pressed

## An on/off setting inside a panel of other rows (Custom's knobs): its label
## and note and a switch, the whole row one tap. Named by the row id, like a tile.
static func switch_row(row: Dictionary, pressed: bool) -> Control:
	var button := CheckButton.new()
	for icon_name: String in ["checked", "unchecked", "checked_disabled", "unchecked_disabled", "checked_mirrored", "unchecked_mirrored", "checked_disabled_mirrored", "unchecked_disabled_mirrored"]:
		button.add_theme_icon_override(icon_name, _blank_icon())
	button.toggle_mode = true
	button.button_pressed = pressed
	var mark := Switch.new()
	mark.button = button
	button.toggled.connect(func(_on: bool): mark.refresh())
	var holder := _tap_row(row, button, mark)
	return holder

## A level from 0 to 1: its label and note, then a slider in the choice's
## colours (a mint fill on the segment track, an ink knob in a cream ring) and
## its reading ("70%", "Off" at 0), beside the text when the panel is wide and
## under it when narrow. The slider is named by the row id. The whole row is
## the grab: a finger down anywhere on it moves the knob there at once and drags
## it, so a thumb needs no aim (the slider itself is 64 px tall, its knob 44).
## At 0 the fill goes, the knob greys and the reading says Off.
static func slider_row(row: Dictionary, value: float, stacked: bool) -> Control:
	var line := BoxContainer.new()
	line.vertical = stacked
	line.add_theme_constant_override("separation", 4 if stacked else 20)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(_texts(row))
	var slider := HSlider.new()
	slider.name = str(row.id)
	slider.accessibility_name = str(row.label)
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = SLIDER_STEP
	slider.custom_minimum_size = Vector2(0 if stacked else 300, SLIDER_HEIGHT)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_ALL
	var track := rounded(SEGMENTS, 9)
	track.content_margin_top = 8
	track.content_margin_bottom = 8
	slider.add_theme_stylebox_override("slider", track)
	var fill := rounded(MINT, 9, TRACK_ON_EDGE)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	slider.add_theme_stylebox_override("focus", rounded(Color.TRANSPARENT, 14, INK, 2))
	var reading := label("", 18, INK, 700)
	reading.name = "Reading"
	reading.custom_minimum_size = Vector2(52, 0)
	reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	reading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bar := _hbox(12)
	bar.add_child(slider)
	bar.add_child(reading)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL if stacked else Control.SIZE_SHRINK_END
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(bar)
	set_level(slider, value)
	slider.value_changed.connect(func(_level: float) -> void: _paint_level(slider))
	var holder := pad(line, ROW_PAD, 2)
	holder.name = str(row.id) + "Row"
	# The row beyond the slider takes the touch too, and hands it on as a drag of the slider.
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.set_meta(OWN_DRAG, true)
	holder.gui_input.connect(_row_touch.bind(holder, slider))
	return holder

const SLIDER_STEP := 0.05
const SLIDER_HEIGHT := 64
const KNOB_SIDE := 44
## Meta on a row that keeps a finger's drag for itself, so the page does not scroll under it
## (presentation/control_theme.gd).
const OWN_DRAG := &"keeps_own_drag"
## Set on a row's slider while a finger that began beside it drags it.
const ROW_DRAG := &"row_drag"

## Puts a slider at a level without a signal (a row refreshed from the save), and redraws it.
static func set_level(slider: HSlider, value: float) -> void:
	slider.set_value_no_signal(value)
	_paint_level(slider)

## The reading, and the muted look at 0 (no fill, a grey knob).
static func _paint_level(slider: HSlider) -> void:
	var off := slider.value <= 0.0
	var reading := slider.get_parent().get_node("Reading") as Label
	reading.text = PlayerCopy.SETTINGS_LEVEL_OFF if off else "%d%%" % roundi(slider.value * 100.0)
	reading.add_theme_color_override("font_color", DISABLED_INK if off else INK)
	var knob := _knob(DISABLED_INK if off else INK, KNOB_SIDE)
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_disabled", knob)
	slider.add_theme_icon_override("grabber_highlight", _knob(DISABLED_INK if off else INK, KNOB_SIDE + 4))

## A finger or the mouse on the row outside the slider: the knob goes to it and follows the
## drag. The slider's own signals say when it starts and ends, as for a drag on the slider.
static func _row_touch(event: InputEvent, row: Control, slider: HSlider) -> void:
	if not slider.editable: return
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			slider.set_meta(ROW_DRAG, true)
			slider.drag_started.emit()
			_follow(slider, row, button.position)
		elif slider.has_meta(ROW_DRAG):
			slider.remove_meta(ROW_DRAG)
			slider.drag_ended.emit(true)
		row.accept_event()
	elif event is InputEventMouseMotion and slider.has_meta(ROW_DRAG):
		_follow(slider, row, (event as InputEventMouseMotion).position)
		row.accept_event()

## The slider's value for a point in the row (row coordinates), across the knob's travel.
static func _follow(slider: HSlider, row: Control, point: Vector2) -> void:
	var local: Vector2 = slider.get_global_transform().affine_inverse() * (row.get_global_transform() * point)
	slider.value = clampf((local.x - KNOB_SIDE * 0.5) / maxf(slider.size.x - KNOB_SIDE, 1.0), 0.0, 1.0)

## A round slider knob: a solid disc in a cream ring, soft at its edge.
static func _knob(color: Color, side: int) -> Texture2D:
	var key := "%s|%d" % [color.to_html(), side]
	if not _knobs.has(key):
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.64, 0.70, 0.88, 1.0])
		gradient.colors = PackedColorArray([color, color, CREAM, CREAM, Color(CREAM, 0.0)])
		var knob := GradientTexture2D.new()
		knob.gradient = gradient
		knob.fill = GradientTexture2D.FILL_RADIAL
		knob.fill_from = Vector2(0.5, 0.5)
		knob.fill_to = Vector2(1.0, 0.5)
		knob.width = side
		knob.height = side
		_knobs[key] = knob
		# GPU textures kept in a static: let them go before the renderer stops.
		SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/settings_kit.gd"), "release_cached"))
	return _knobs[key]

## Lets go of the kept knobs (SessionRelease calls this at shutdown).
static func release_cached() -> void:
	_knobs.clear()

## The option buttons of a choice row.
static func options(choice: Control) -> Array[Button]:
	var result: Array[Button] = []
	for child: Node in choice.get_node("Options").get_children(): result.append(child as Button)
	return result

static func divider() -> Control:
	var line := ColorRect.new()
	line.name = "Divider"
	line.color = DIVIDER
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var holder := pad(line, ROW_PAD, 0)
	holder.name = "DividerRow"
	return holder

## A gap with a hairline that sets the dangerous action apart.
static func separation() -> Control:
	var gap := Control.new()
	gap.name = "Separation"
	gap.custom_minimum_size.y = 18
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gap

## Small text and controls shown inline under an action row.
static func detail_text(text: String, strong: bool = false) -> Label:
	var result := label(text, 18 if strong else 16, INK if strong else INK_SOFT, 700 if strong else 500)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return result

## The one button for Settings' cream panel. `_primary` matches Main's
## _button signature so another flow can build with it (StoreFlow's
## add_store_elsewhere); on cream every button is the quiet kind.
static func detail_button(text: String, callback: Callable, _primary: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 52
	button.pressed.connect(callback)
	quiet_button(button)
	return button

## A secondary button that reads on cream: a soft fill and an ink edge.
static func quiet_button(button: Button) -> void:
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_override("font", font(700))
	button.add_theme_font_size_override("font_size", 17)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var fill := SEGMENTS if state == "normal" else MINT if state in ["pressed", "hover_pressed"] else PRESSED if state == "hover" else PANEL
		var edge := Color(INK, 0.35) if state != "disabled" else Color(INK, 0.15)
		button.add_theme_stylebox_override(state, ControlTheme.padded(rounded(fill, 14, edge), 18.0, 8.0))
	button.add_theme_stylebox_override("focus", ControlTheme.padded(rounded(Color.TRANSPARENT, 14, INK, 2), 18.0, 8.0))
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(key, INK)
	button.add_theme_color_override("font_disabled_color", DISABLED_INK)
	button.add_theme_color_override("icon_disabled_color", DISABLED_INK)

## A read-only field on cream (recovery details).
static func detail_field(text: String) -> LineEdit:
	var field := LineEdit.new()
	field.text = text
	field.editable = false
	field.custom_minimum_size.y = 48
	field.add_theme_font_override("font", font(600))
	field.add_theme_font_size_override("font_size", 17)
	field.add_theme_stylebox_override("normal", ControlTheme.padded(rounded(FIELD, 12, Color(INK, 0.25)), 14.0, 8.0))
	field.add_theme_stylebox_override("read_only", ControlTheme.padded(rounded(FIELD, 12, Color(INK, 0.25)), 14.0, 8.0))
	field.add_theme_stylebox_override("focus", ControlTheme.padded(rounded(Color.TRANSPARENT, 12, INK, 2), 14.0, 8.0))
	for key: String in ["font_color", "font_uneditable_color", "font_selected_color"]:
		field.add_theme_color_override(key, INK)
	field.add_theme_color_override("selection_color", Color(MINT, 0.8))
	return field

## A labelled reset in a panel's title row. Greyed while there is nothing to reset.
static func reset_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.icon = RESET
	button.expand_icon = false
	button.add_theme_constant_override("icon_max_width", 18)
	button.add_theme_constant_override("h_separation", 8)
	button.custom_minimum_size = Vector2(0, 48)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	quiet_button(button)
	return button

## One category in the rail: its icon, name and live summary. Selected, it is a mint pill.
static func rail_item(category: Dictionary, summary: String) -> Button:
	var button := Button.new()
	button.name = "category_" + str(category.id)
	button.accessibility_name = str(category.title)
	button.custom_minimum_size = Vector2(0, 70)
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var line := _hbox(17)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 19
	line.offset_right = -4
	line.add_child(icon(category.icon, 22, CREAM))
	var texts := _vbox(1)
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name := label(str(category.title), 18, CREAM, 700)
	name.name = "Name"
	name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name.clip_text = true
	texts.add_child(name)
	var line_two := label(summary, 14, MUTED, 500)
	line_two.name = "Summary"
	line_two.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line_two.clip_text = true
	texts.add_child(line_two)
	line.add_child(texts)
	button.add_child(line)
	return button

static func select_rail_item(button: Button, selected: bool) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var fill := MINT if selected else Color(1, 1, 1, 0.07) if state in ["hover", "pressed", "hover_pressed"] else Color(PAGE, 0.0)
		button.add_theme_stylebox_override(state, rounded(fill, 16))
	button.add_theme_stylebox_override("focus", rounded(Color.TRANSPARENT, 16, MINT if not selected else CREAM, 2))
	var line := button.get_child(0)
	(line.get_child(0) as TextureRect).modulate = INK if selected else CREAM
	var texts := line.get_child(1)
	(texts.get_node("Name") as Label).add_theme_color_override("font_color", INK if selected else CREAM)
	(texts.get_node("Summary") as Label).add_theme_color_override("font_color", INK_SOFT if selected else MUTED)
	button.set_meta("selected", selected)

static func set_rail_summary(button: Button, summary: String) -> void:
	var text := button.get_child(0).get_child(1).get_node("Summary") as Label
	if text.text != summary: text.text = summary

## Done: cream, with a check, the page's one way back.
static func style_done(button: Button) -> void:
	button.icon = CHECK
	button.add_theme_constant_override("icon_max_width", 18)
	button.add_theme_constant_override("h_separation", 12)
	button.add_theme_font_override("font", font(700))
	button.add_theme_font_size_override("font_size", 19)
	button.custom_minimum_size = Vector2(124, 52)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var fill := CREAM if state == "normal" else Color("ffffff") if state == "hover" else MINT
		button.add_theme_stylebox_override(state, ControlTheme.padded(rounded(fill, 14), 22.0, 8.0))
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		button.add_theme_color_override(key, INK)
	ControlTheme.center_icon_label(button, 22.0)

## The cream panel's own scroll bar: thin and soft, never a default grey.
static func style_scroll(scroll: ScrollContainer, on_cream: bool) -> void:
	var bar := scroll.get_v_scroll_bar()
	var grab := Color(INK, 0.32) if on_cream else Color(CREAM, 0.3)
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 6
	bar.add_theme_stylebox_override("scroll", empty)
	bar.add_theme_stylebox_override("scroll_focus", empty)
	for state: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var style := rounded(grab if state == "grabber" else Color(grab, minf(1.0, grab.a + 0.2)), 3)
		style.content_margin_left = 6
		bar.add_theme_stylebox_override(state, style)

## The big switch on a toggle tile: a mint track with a dark knob on the
## right and a small check on the left when on; a pale track with a grey knob
## on the left when off; faded while disabled. The knob slides over a moment,
## or snaps under Reduce motion. Drawn, so it stays crisp at any scale.
class Switch extends Control:
	const SLIDE := 0.16
	var button: BaseButton
	## Reduce motion: the knob snaps.
	var reduced := false
	## 0 off, 1 on; between while sliding.
	var _at := -1.0
	var _tween: Tween

	func _init() -> void:
		name = "Switch"
		custom_minimum_size = Vector2(88, 48)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		_at = 1.0 if _on() else 0.0

	func _on() -> bool:
		return is_instance_valid(button) and button.button_pressed

	func _set_at(value: float) -> void:
		_at = value
		queue_redraw()

	func _draw() -> void:
		var at := clampf(_at if _at >= 0.0 else (1.0 if _on() else 0.0), 0.0, 1.0)
		var rect := Rect2(Vector2(0, (size.y - custom_minimum_size.y) * 0.5), custom_minimum_size)
		var radius := rect.size.y * 0.5
		var track := StyleBoxFlat.new()
		track.set_corner_radius_all(int(radius))
		track.anti_aliasing = true
		track.bg_color = TRACK_OFF_TILE.lerp(MINT, at)
		track.border_color = TRACK_OFF_EDGE.lerp(TRACK_ON_EDGE, at)
		track.set_border_width_all(2)
		draw_style_box(track, rect)
		var knob := radius - 5.0
		var center := Vector2(lerpf(rect.position.x + radius, rect.end.x - radius, at), rect.position.y + radius)
		draw_circle(center, knob, KNOB_OFF_TILE.lerp(INK, at), true, -1.0, true)
		if at > 0.5:
			var tick := Vector2(rect.position.x + 24.0, rect.position.y + radius)
			var ink := Color(INK, (at - 0.5) * 2.0)
			draw_polyline(PackedVector2Array([tick + Vector2(-7.0, 0.5), tick + Vector2(-2.0, 5.0), tick + Vector2(7.0, -5.0)]), ink, 2.4, true)

	## After the state changed: slide (or snap) to it, and fade while disabled.
	func refresh() -> void:
		modulate.a = 0.45 if is_instance_valid(button) and button.disabled else 1.0
		var target := 1.0 if _on() else 0.0
		if is_instance_valid(_tween): _tween.kill()
		if reduced or not is_inside_tree() or _at < 0.0:
			_set_at(target)
		elif not is_equal_approx(_at, target):
			_tween = create_tween()
			_tween.tween_method(_set_at, _at, target, SLIDE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			queue_redraw()

## A Look card: a button as tall as the content laid out inside it (a button
## does not size itself from children, so the height follows the content).
class LookCard extends Button:
	func _has_point(point: Vector2) -> bool:
		return TapReach.covers(self, point)

	var inner: Control

	func follow(content: Control) -> void:
		inner = content
		inner.minimum_size_changed.connect(_fit)
		_fit.call_deferred()

	func _fit() -> void:
		if is_instance_valid(inner): custom_minimum_size.y = inner.get_combined_minimum_size().y

## A close-up picture of the game with a rounded edge and a small caption chip
## bottom left, drawn so it keeps its corners at any size. The texture fills the
## rectangle by covering it (no stretch).
class Closeup extends Control:
	const RADIUS := 12.0
	var texture: Texture2D
	## The caption chip, a child set up by look_row.
	var chip: PanelContainer

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		resized.connect(_fit_chip)

	## The chip leaves the corner the check sits in.
	func _fit_chip() -> void:
		var caption := chip.get_node("Caption") as Label
		var room := size.x - 40.0 - chip.offset_left
		# On a narrow card its two halves stack.
		var words: String = caption.get_meta("full")
		if _wide(caption, words) > room: words = words.replace(" · ", "\n")
		caption.text = words
		chip.offset_top = -27.0 - 13.0 * words.count("\n")
		chip.offset_right = chip.offset_left + minf(_wide(caption, words), room)

	func _wide(caption: Label, words: String) -> float:
		var widest := 0.0
		for line: String in words.split("\n"):
			widest = maxf(widest, caption.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x)
		return widest + 18.0

	func _outline() -> PackedVector2Array:
		var points := PackedVector2Array()
		var corners := [[Vector2(size.x - RADIUS, RADIUS), -PI / 2.0], [Vector2(size.x - RADIUS, size.y - RADIUS), 0.0], [Vector2(RADIUS, size.y - RADIUS), PI / 2.0], [Vector2(RADIUS, RADIUS), PI]]
		for corner: Array in corners:
			for step: int in range(7):
				var angle: float = corner[1] + float(step) / 6.0 * PI / 2.0
				points.append(corner[0] + Vector2(cos(angle), sin(angle)) * RADIUS)
		return points

	func _draw() -> void:
		if texture == null or size.x < 2.0 or size.y < 2.0: return
		var outline := _outline()
		var texel := Vector2(texture.get_size())
		var cover := maxf(size.x / texel.x, size.y / texel.y)
		var shown := size / (texel * cover)
		var uvs := PackedVector2Array()
		for point: Vector2 in outline:
			uvs.append((Vector2.ONE - shown) * 0.5 + point / size * shown)
		draw_polygon(outline, PackedColorArray([Color.WHITE]), uvs, texture)
		var closed := outline.duplicate()
		closed.append(outline[0])
		draw_polyline(closed, INK, 3.0, true)

## The check on the selected Look card: a dark disc with a cream tick.
class CheckBadge extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var middle := size * 0.5
		draw_circle(middle, minf(size.x, size.y) * 0.5, CREAM, true, -1.0, true)
		draw_circle(middle, minf(size.x, size.y) * 0.5 - 2.0, INK, true, -1.0, true)
		draw_polyline(PackedVector2Array([middle + Vector2(-6, 0), middle + Vector2(-2, 4.5), middle + Vector2(6, -5)]), CREAM, 2.6, true)
