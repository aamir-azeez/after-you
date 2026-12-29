extends Control
## The chapter browser: World > Chapter > Stage, drawn as a book in two volumes.
## Worlds: volume one Flora and Fauna (a paper cover with chapter pictures) and
## volume two Space (a night cover marked Coming, its pages shut), of equal size.
## Flora and Fauna opened: a grid of level pictures, four across
## (world_picker_tile.gd), chips on top keeping Space one tap away. A tap on a
## picture is that level's Play, as the Chapters page does it. All twelve fit
## without scrolling; more scroll. Chapter names, stage counts and access come
## from the chapter registry through the picker's entries.
## The one chapter picker of every flow (Play Solo, hosting a room, a duel):
## the screen hands it a WorldPickerConfig for its mode, chapters, progress, Play
## and Hard. Locked chapters carry a lock and say why; a done chapter shows a
## tick; Hard has its chip and marks. Reduce motion: no fades or wobble.
## A screen hands in the other parts (world_picker_config.gd): this phone's best
## times, the current level, and the runs under way.
const TouchInput = preload("res://presentation/touch_input.gd")
const SoftEdges = preload("res://presentation/kit/soft_edges.gd")
const BackLayers = preload("res://presentation/back_layers.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const UnreadMarks = preload("res://services/unread_marks.gd")
const UnreadSources = preload("res://services/unread_sources.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const WorldPickerConfig = preload("res://presentation/world_picker_config.gd")
const Tile = preload("res://presentation/world_picker_tile.gd")
const ThumbnailShelf = preload("res://presentation/chapter_thumbnail_shelf.gd")
const HardMode = preload("res://services/hard_mode.gd")
const HardModeView = preload("res://presentation/hard_mode_view.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Thumbnails = preload("res://services/chapter_thumbnail_catalog.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
## The game's weights (Main builds the same two): Fredoka and Nunito at 600.
static var HEADING: Font = _weighted(preload("res://assets/fonts/fredoka.ttf"))
static var BODY: Font = _weighted(preload("res://assets/fonts/nunito.ttf"))
const LOCK_ICON = preload("res://assets/ui/social/lock.svg")
const BACK_ICON = preload("res://assets/ui/social/arrow-left.svg")
const ThemeRules = preload("res://presentation/control_theme.gd")
const LetterView = preload("res://presentation/letter/letter_view.gd")
const CoverArt = preload("res://presentation/kit/world_cover_art.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const CastNames = preload("res://services/cast_names.gd")
const DisplayNames = preload("res://services/display_names.gd")
const WorldPickerMulti = preload("res://presentation/world_picker_multi.gd")

const FLORA := "flora"
const SPACE := "space"
## The one place a world's display name lives: the cover, the chips and the page title read it.
const TITLES := {"flora": "Earth", "space": "Space"}
const PAGE := Color("0b2224")
const RULE := Color("1f4744")
const MINT := Color("a6d9c4")
const ASIDE_FILL := Color("1b2f33")
const GOLD := Color("f1c48a")
const PAPER := UiTokens.CREAM
const PAPER_INK := Color("2c3b36")
const PAPER_MUTED := Color("5d6e66")
const NIGHT := Color("121c3c")
const NIGHT_EDGE := Color("3e508c")
const NIGHT_INK := Color("b0bee2")
## Hard on (hard_mode_view.gd lit colours): the header's tint and its lit line.
const HARD_TINT := Color("1b4541")
const HARD_TITLE := Color("8fb7a9")
const MARGIN := 22
## The grid: four across, its gaps, and a tile's least and most height (of its width).
const COLUMNS := 4
const GAP := Vector2i(15, 12)
## Under the last row, the room a waiting run's strip reaches into.
const FOOT := 12
const LEAST_HEIGHT := 150.0
const MOST_SHAPE := 0.7
const SAME_TAP_MSEC := TouchInput.SAME_TAP_MSEC
## Icons on a button never draw larger than this, whatever size their texture is.
const ICON_SIZE := 22

var config: WorldPickerConfig
## The chapters shown, one tile each, in the picker's order.
var entries: Array[Dictionary] = []
## The solo only levels (Pip School), a small button each beside the grid: no tile and no number, so the other levels'
## numbers agree in every picker.
var asides: Array[Dictionary] = []
var aside_buttons: Array[Button] = []
var marks: Dictionary = {}
var reduced_motion := false
## The line under the last chapter saying more are coming.
var coming_soon: Label
## "worlds", "flora" (the contents) or "space".
var state := "worlds"
## The grid's tiles (one per chapter), and the two covers on the worlds page.
var tiles: Array[Tile] = []
var covers: Dictionary = {}
var _body: Control
var _heading: Label
var _scroll: ScrollContainer
var _hard_chip: Button
## Hard on: the header's tint behind the title and chips rows (built once, sized after a layout).
var _tint: ColorRect
var _tint_rule: Control
var _wide := false
var _grid: GridContainer
var _closing: MarginContainer
var _launched := ""
var _launched_at := 0
var _tween: Tween
var _letter: Control

static func _weighted(base: Font) -> Font:
	var font := FontVariation.new()
	font.base_font = base
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600.0}
	return font

## The worlds, in order, each with the chapter keys it holds: Flora and Fauna has
## every chapter in `chapter_entries` (the picker's card order), Space none.
static func worlds(chapter_entries: Array[Dictionary]) -> Array[Dictionary]:
	var keys: Array[String] = []
	for item: Dictionary in chapter_entries: keys.append(str(item.key))
	return [
		{"id": FLORA, "title": TITLES[FLORA], "chapters": keys, "open": true},
		{"id": SPACE, "title": TITLES[SPACE], "chapters": [] as Array[String], "open": false},
	]

## The cards of every chapter with a solo screen in the picker's order, from the registry alone.
static func registry_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for key: String in Registry.offered_keys():
		if not Registry.solo_scene(key).is_empty(): result.append(ChapterArt.entry(key))
	return one_per_chapter(result)

## One line per chapter, as a player counts them: of a chapter's versions the
## newest offered one, standing where the family first appears.
static func one_per_chapter(chapter_entries: Array[Dictionary]) -> Array[Dictionary]:
	var newest := {}
	for item: Dictionary in chapter_entries: newest[str(item.get("level_key", str(item.key).get_slice("@", 0)))] = item
	var result: Array[Dictionary] = []
	var placed := {}
	for item: Dictionary in chapter_entries:
		var family := str(item.get("level_key", str(item.key).get_slice("@", 0)))
		if placed.has(family): continue
		placed[family] = true
		result.append(newest[family])
	return result

## The chapters finished in `variant` ("solo" or "friend"), by key.
static func finished(chapter_entries: Array[Dictionary], chapter_marks: Dictionary, variant: String = "solo") -> Dictionary:
	var done := {}
	for item: Dictionary in chapter_entries:
		done[str(item.key)] = bool(chapter_marks.get(str(item.get("mark", item.key)), {}).get(variant, false))
	return done

func _init(setup: WorldPickerConfig = null) -> void:
	name = "WorldPicker"
	config = setup if setup != null else WorldPickerConfig.new()
	_split(config.entries)
	marks = config.marks
	reduced_motion = config.reduced_motion
	state = config.start
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The tiles shown are seen once the picker is left (or a chapter started): their dots stay while it is up.
	tree_exiting.connect(func() -> void: UnreadMarks.shared().commit_glances(UnreadSources.CHAPTERS))

func _split(items: Array[Dictionary]) -> void:
	var lines := _arranged(items)
	var aside := func(item: Dictionary) -> bool: return Registry.solo_only(str(item.key))
	asides = lines.filter(aside)
	entries = lines.filter(func(item: Dictionary) -> bool: return not aside.call(item))

## Every flow shows the same order and one line per chapter.
static func _arranged(items: Array[Dictionary]) -> Array[Dictionary]:
	return one_per_chapter(items)

## Draws `items` (a changed chapter list) on the page shown.
func set_entries(items: Array[Dictionary]) -> void:
	config.entries = items
	_split(items)
	if not is_node_ready() or config.mode == WorldPickerConfig.QUEUE: return
	config.scroll = scrolled()
	_show(state)

## The page's full-screen ground: Main freezes the world behind it (overlay_shade).
var ground: ColorRect

func _ready() -> void:
	if config.android_back: BackLayers.add(self, _go_back)
	if config.mode == WorldPickerConfig.QUEUE:
		_build_queue()
		return
	ground = ColorRect.new()
	ground.color = PAGE
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SafeArea.bleed(ground)
	add_child(ground)
	if _hard_page(): _build_tint()
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top", "right", "bottom"]: margin.add_theme_constant_override("margin_" + side, 0 if config.embedded else MARGIN)
	add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 14)
	column.add_child(header)
	var back_button := Button.new()
	back_button.name = "WorldBack"
	back_button.text = PlayerCopy.LEADERBOARD_BACK
	back_button.custom_minimum_size = Vector2(120, 48)
	back_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back_button.add_theme_font_size_override("font_size", 20)
	ThemeRules.danger(back_button, BACK_ICON)
	_on_tap(back_button, _go_back)
	header.add_child(back_button)
	_heading = _text("", 36, PAPER, HEADING)
	_heading.name = "WorldHeading"
	_heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_heading)
	if _hard_page():
		_heading.add_theme_color_override("font_color", HARD_TITLE)
		header.add_child(_hard_pill())
	var line := ColorRect.new()
	line.color = HardModeView.SOLO_LIT if _hard_page() else RULE
	_tint_rule = line
	line.custom_minimum_size.y = 2
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(line)
	_body = VBoxContainer.new()
	_body.name = "WorldBody"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	column.add_child(_body)
	_wide = _is_wide()
	_show(state)
	if not config.open_key.is_empty(): open_chapter(config.open_key)

## Hard is on (Play Solo's chip): the page wears it, in the Hard colours.
func _hard_page() -> bool:
	return config.hard_chip and config.hard_on and config.has_hard()

## A full-width band behind the title and the chips row, sized by _place_tint.
func _build_tint() -> void:
	var holder := Control.new()
	holder.name = "HardTintHolder"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	SafeArea.bleed(holder)
	_tint = ColorRect.new()
	_tint.name = "HardTint"
	_tint.color = HARD_TINT
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.set_anchors_preset(Control.PRESET_TOP_WIDE)
	holder.add_child(_tint)

## The band runs from the top to under the chips row (or under the line, where a page has none).
func _place_tint() -> void:
	if not is_instance_valid(_tint) or not is_inside_tree(): return
	await get_tree().process_frame
	if not is_instance_valid(_tint) or not is_instance_valid(_tint_rule) or not is_inside_tree(): return
	var chips := _body.get_node_or_null("WorldChips") as Control
	var bottom := _tint_rule.global_position.y + _tint_rule.size.y + 4.0
	if chips != null: bottom = chips.global_position.y + chips.size.y + 6.0
	_tint.offset_bottom = bottom - _tint.get_parent().global_position.y

## "Hard · no retries" by the page title: the peak and the words in the lit colour.
func _hard_pill() -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = "HardPagePill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := _flat(Color.TRANSPARENT, HardModeView.SOLO_LIT, 18, 2)
	style.content_margin_left = 10
	style.content_margin_right = 14
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	pill.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	pill.add_child(row)
	var peak := HardModeView.mark(HardMode.SOLO, HardMode.OPEN, 22.0)
	peak.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(peak)
	var words := _text(PlayerCopy.HARD_PAGE_PILL, 20, HardModeView.SOLO_LIT)
	words.name = "HardPageWords"
	row.add_child(words)
	return pill

## The Hard chip while on, as the board draws it: the selected pill with a lit edge and the peak.
func _light_hard_chip(chip: Button) -> void:
	for state_name: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var lit := chip.get_theme_stylebox(state_name).duplicate() as StyleBoxFlat
		lit.border_color = HardModeView.SOLO_LIT
		lit.set_border_width_all(2)
		lit.content_margin_left = 40
		chip.add_theme_stylebox_override(state_name, lit)
	var peak := HardModeView.mark(HardMode.SOLO, HardMode.OPEN, 22.0)
	peak.name = "HardChipPeak"
	peak.position = Vector2(14, 13)
	chip.add_child(peak)

## The queue's level pick (world_picker_multi.gd): the levels as tiles, many picked at once.
## Back, the dim and Android Back all leave through config.back.
var multi: Control

func _build_queue() -> void:
	# The same order and one line per level as every flow.
	config.entries = entries
	multi = WorldPickerMulti.new(config)
	multi.closed.connect(_go_back)
	add_child(multi)

## The levels picked in the QUEUE mode, or [].
func picked_keys() -> Array[String]:
	return multi.picked_keys() if is_instance_valid(multi) else ([] as Array[String])

## Runs `action` on the press, so a first tap registers, and on a pressed signal
## nothing pressed (Main's Android Back emits it), never twice for one tap.
func _on_tap(button: Button, action: Callable) -> void:
	var down := [false]
	button.button_down.connect(func() -> void:
		down[0] = true
		action.call())
	button.pressed.connect(func() -> void:
		if down[0]: down[0] = false
		else: action.call())

func _is_wide() -> bool:
	return size.x > size.y * 1.15

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready() and config.mode != WorldPickerConfig.QUEUE and state == "worlds" and _is_wide() != _wide:
		_wide = _is_wide()
		_show.call_deferred(state)

# --- Pieces ---

func _text(text: String, size: int, color: Color, font: Font = BODY) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

## Small capitals with the book's letter spacing.
func _spaced(text: String, size: int, color: Color) -> Label:
	var font := FontVariation.new()
	font.base_font = BODY
	font.variation_embolden = 0.6
	font.spacing_glyph = 3
	return _text(text.to_upper(), size, color, font)

func _flat(color: Color, border: Color = Color.TRANSPARENT, radius: int = 0, width: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	return style

func _pill(text: String, fill: Color, ink: Color, size: int) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(0, 46)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.add_theme_font_override("font", HEADING)
	button.add_theme_font_size_override("font_size", size)
	button.add_theme_constant_override("icon_max_width", ICON_SIZE)
	for state_name: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var style := _flat(fill, Color.TRANSPARENT, 16)
		style.content_margin_left = 16
		style.content_margin_right = 18
		style.content_margin_top = 6
		style.content_margin_bottom = 6
		button.add_theme_stylebox_override(state_name, style)
	_fill_pill(button, fill, ink)
	return button

## A pill's fill and ink, changed in place so its rim stays.
func _fill_pill(button: Button, fill: Color, ink: Color) -> void:
	for state_name: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		(button.get_theme_stylebox(state_name) as StyleBoxFlat).bg_color = fill.lightened(0.12) if state_name == "hover" else fill
	for color: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		button.add_theme_color_override(color, ink)

func _swap(next: String) -> void:
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	tiles.clear()
	aside_buttons.clear()
	covers.clear()
	state = next
	_heading.text = "Worlds" if next == "worlds" else str(TITLES[next])

func _show(next: String) -> void:
	_swap(next)
	match next:
		"worlds": _build_worlds()
		"flora": _build_contents()
		_: _build_space()
	if is_instance_valid(_tween): _tween.kill()
	if not reduced_motion:
		_body.modulate.a = 0.0
		_tween = create_tween()
		_tween.tween_property(_body, "modulate:a", 1.0, 0.22)
	else:
		_body.modulate.a = 1.0
	_place_tint()

# --- Worlds ---

func _build_worlds() -> void:
	var box: BoxContainer = HBoxContainer.new() if _wide else VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 18)
	_body.add_child(box)
	var flora := _cover(false)
	flora.button_down.connect(open_world.bind(FLORA))
	covers[FLORA] = flora
	box.add_child(flora)
	var space := _cover(true)
	space.button_down.connect(open_world.bind(SPACE))
	covers[SPACE] = space
	box.add_child(space)

## A volume's cover: a book with its spine on the left. The paper one holds
## the first chapters' pictures, the night one a planet, a rocket and Coming.
func _cover(night: bool, pressable: bool = true) -> Button:
	var cover := Button.new()
	cover.name = "Cover_" + (SPACE if night else FLORA)
	cover.focus_mode = Control.FOCUS_ALL
	cover.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cover.custom_minimum_size = Vector2(0, 190)
	cover.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cover.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cover.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	if not pressable: cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := _flat(NIGHT if night else PAPER, NIGHT_EDGE if night else Color("c9cbb0"), 20, 2)
	style.corner_radius_top_left = 8
	style.corner_radius_bottom_left = 8
	for state_name: String in ["normal", "hover", "pressed", "focus", "hover_pressed", "disabled"]:
		var shown := style.duplicate() as StyleBoxFlat
		if state_name == "hover": shown.bg_color = shown.bg_color.lightened(0.04)
		if state_name in ["pressed", "hover_pressed"]: shown.bg_color = shown.bg_color.darkened(0.05)
		cover.add_theme_stylebox_override(state_name, shown)
	var spine := ColorRect.new()
	spine.color = Color("0c1430") if night else Color("c9cbb0")
	spine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spine.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	spine.offset_right = 26
	cover.add_child(spine)
	var edge := ColorRect.new()
	edge.color = NIGHT_EDGE if night else Color("b3b69a")
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	edge.offset_left = 26
	edge.offset_right = 28
	cover.add_child(edge)
	var art := CoverArt.new()
	art.night = night
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(art)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation", 2)
	words.set_anchors_preset(Control.PRESET_TOP_WIDE)
	words.offset_left = 52
	words.offset_top = 26
	words.offset_right = -20
	cover.add_child(words)
	words.add_child(_spaced("Volume two" if night else "Volume one", 14, NIGHT_INK if night else PAPER_MUTED))
	var title := _text(str(TITLES[SPACE if night else FLORA]), 46, PAPER if night else PAPER_INK, HEADING)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_constant_override("line_spacing", -6)
	words.add_child(title)
	if night:
		var coming := HBoxContainer.new()
		coming.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coming.add_theme_constant_override("separation", 6)
		var lock := TextureRect.new()
		lock.texture = LOCK_ICON
		lock.custom_minimum_size = Vector2(16, 16)
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.modulate = NIGHT_INK
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coming.add_child(lock)
		coming.add_child(_text("Coming", 18, NIGHT_INK))
		words.add_child(coming)
	else:
		words.add_child(_text("%d chapters" % entries.size(), 18, PAPER_MUTED))
		var pictures := HBoxContainer.new()
		pictures.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pictures.add_theme_constant_override("separation", 10)
		pictures.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		pictures.offset_left = 52
		pictures.offset_right = -22
		pictures.offset_top = -150
		pictures.offset_bottom = -26
		cover.add_child(pictures)
		var tilts := [-2.0, 1.5, -1.0]
		var shown := _cover_chapters()
		for i in range(shown.size()):
			var frame := ChapterArt.picture_frame(Vector2(0, 110), 0)
			frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			frame.add_theme_stylebox_override("panel", SoftEdges.box(_flat(Color("142e2d"), Color.WHITE, 0, 3)))
			ThumbnailShelf.fill(frame.get_child(0) as TextureRect, Thumbnails.path(shown[i]))
			frame.resized.connect(func() -> void:
				frame.pivot_offset = frame.size * 0.5
				frame.rotation_degrees = tilts[i])
			pictures.add_child(frame)
	return cover

## Three different chapters for the paper cover's pictures, spread through the book.
func _cover_chapters() -> Array[String]:
	var seen := {}
	var distinct: Array[String] = []
	for item: Dictionary in entries:
		var key := str(item.key)
		var picture := Thumbnails.path(key)
		if picture.is_empty() or seen.has(picture): continue
		seen[picture] = true
		distinct.append(key)
	var result: Array[String] = []
	if distinct.size() <= 3:
		result.assign(distinct)
		return result
	for step in range(3): result.append(distinct[int(round(step * (distinct.size() - 1) / 2.0))])
	return result

# --- Contents ---

func _chips(active: String) -> void:
	var chips := HBoxContainer.new()
	chips.name = "WorldChips"
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chips.add_theme_constant_override("separation", 8)
	var lit := PAPER if not _hard_page() else HARD_TITLE
	var flora := _pill(str(TITLES[FLORA]), lit if active == FLORA else Color("1b2f33"), Color("1d3f3a") if active == FLORA else PAPER, 18)
	flora.name = "ChipFlora"
	flora.custom_minimum_size.y = 42
	flora.button_down.connect(open_world.bind(FLORA))
	chips.add_child(flora)
	var space := _pill(str(TITLES[SPACE]), NIGHT if active != SPACE else Color("1a2650"), NIGHT_INK, 18)
	space.name = "ChipSpace"
	space.custom_minimum_size.y = 42
	space.icon = LOCK_ICON
	# Its lock takes room from the word, so it keeps the same padding on both sides.
	for state_name: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var tab := space.get_theme_stylebox(state_name) as StyleBoxFlat
		tab.content_margin_right = tab.content_margin_left
	var rim := space.get_theme_stylebox("normal") as StyleBoxFlat
	rim.border_color = NIGHT_EDGE
	rim.set_border_width_all(2)
	space.button_down.connect(open_world.bind(SPACE))
	chips.add_child(space)
	if active == FLORA:
		for item: Dictionary in asides: chips.add_child(_aside(item))
	if config.hard_chip and config.has_hard() and active == FLORA:
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chips.add_child(spacer)
		_hard_chip = HardModeView.chip(config.hard_on)
		_hard_chip.toggled.connect(_hard_toggled)
		if config.hard_on: _light_hard_chip(_hard_chip)
		chips.add_child(_hard_chip)
	_body.add_child(chips)

## The button of a level beside the grid: its name, what _word_aside adds to it and the current level's gold rim.
func _aside(item: Dictionary) -> Button:
	var key := str(item.key)
	var button := _pill(str(item.title), ASIDE_FILL, PAPER, 18)
	button.name = "Aside"
	button.set_meta("chapter_key", key)
	button.custom_minimum_size.y = 42
	button.pressed.connect(_once.bind("play " + key, _play.bind(key)))
	_word_aside(button, item, bool(finished(asides, marks, config.variant()).get(key, false)))
	_rim(button, key == (config.current if not config.current.is_empty() else config.open_key))
	aside_buttons.append(button)
	return button

## As on a tile: a run under way says its stage, else "Start here" (on mint) for a new player until the level is done;
## a tick once it is.
func _word_aside(button: Button, item: Dictionary, done: bool) -> void:
	var shown := Tile._stage_text(_run(config.playing, str(item.key)))
	var starts := shown.is_empty() and bool(item.get("start_here", false)) and not done
	if starts: shown = PlayerCopy.START_HERE
	button.text = str(item.title) if shown.is_empty() else "%s · %s" % [str(item.title), shown]
	_fill_pill(button, MINT if starts else ASIDE_FILL, Color("1d3f3a") if starts else PAPER)
	if done: button.icon = Tile.CHECK_ICON

func _rim(button: Button, current: bool) -> void:
	for state_name: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var style := button.get_theme_stylebox(state_name) as StyleBoxFlat
		style.border_color = GOLD
		style.set_border_width_all(3 if current else 0)

func _build_contents() -> void:
	_chips(FLORA)
	_scroll = ScrollContainer.new()
	_scroll.name = "WorldContents"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = false
	_body.add_child(_scroll)
	ThemeRules.touch_scroll(_scroll)
	var list := VBoxContainer.new()
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 0)
	_scroll.add_child(list)
	# Room round the grid for the current tile's ring, and under it for a strip's reach.
	var gutter := MarginContainer.new()
	gutter.mouse_filter = Control.MOUSE_FILTER_PASS
	gutter.add_theme_constant_override("margin_left", 3)
	gutter.add_theme_constant_override("margin_top", 3)
	gutter.add_theme_constant_override("margin_right", 3)
	gutter.add_theme_constant_override("margin_bottom", FOOT)
	list.add_child(gutter)
	_grid = GridContainer.new()
	_grid.name = "WorldGrid"
	_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", GAP.x)
	_grid.add_theme_constant_override("v_separation", GAP.y)
	gutter.add_child(_grid)
	var done := finished(entries, marks, config.variant())
	var current := config.current if not config.current.is_empty() else config.open_key
	for i in range(entries.size()):
		var tile := _tile(i, bool(done.get(str(entries[i].key), false)), current)
		tiles.append(tile)
		_grid.add_child(tile)
	# One quiet closing line under the grid.
	coming_soon = _text(PlayerCopy.CHAPTERS_COMING_SOON, 18, Color("9dbeb4"))
	coming_soon.name = "ChaptersComingSoon"
	coming_soon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coming_soon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_closing = MarginContainer.new()
	_closing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_closing.add_theme_constant_override("margin_top", 2)
	_closing.add_child(coming_soon)
	_closing.visible = not entries.is_empty()
	coming_soon.visible = _closing.visible
	list.add_child(_closing)
	_scroll.resized.connect(_size_tiles)
	_size_tiles()
	_open_at.call_deferred(_scroll, config.scroll)

func _tile(index: int, done: bool, current: String) -> Tile:
	var item := entries[index]
	var key := str(item.key)
	var chain_key := ChapterUnlocks.chain_key(key)
	var news := not chain_key.is_empty() and (chain_key in config.news or bool(item.get("news", false)))
	if news: UnreadMarks.shared().glance(UnreadSources.CHAPTERS, [chain_key])
	var tile := Tile.new(item, {"number": index + 1, "done": done, "current": key == current,
		"play_mark": config.mode == WorldPickerConfig.SOLO, "best": str(config.bests.get(key, "")),
		"hard_mode": config.hard, "hard_look": _hard_look(key), "news": news,
		"playing": _run(config.playing, key), "waiting": _run(config.waiting, key),
		"action": config.action_text(), "reduced_motion": reduced_motion, "heading": HEADING, "body": BODY})
	# Acts on release, so a drag that starts on a tile scrolls the grid instead.
	tile.open_button.pressed.connect(_once.bind("play " + key, _play.bind(key)))
	if tile.run_button != null: tile.run_button.pressed.connect(_once.bind("run " + key, _continue_run.bind(key)))
	if tile.letter_button != null: tile.letter_button.pressed.connect(open_letter.bind(index))
	for button: Button in [tile.open_button, tile.run_button, tile.letter_button]:
		if button != null: button.focus_entered.connect(_keep_in_view.bind(tile))
	return tile

## Four across; three rows fill the page's height, so twelve levels fit without scrolling.
func _size_tiles() -> void:
	if not is_instance_valid(_grid) or not is_instance_valid(_scroll): return
	# The scroll bar's room is always kept: tiles that filled it would widen the scroller as the bar came, then again, for ever.
	var bar := maxf(_scroll.get_v_scroll_bar().get_combined_minimum_size().x, 7.0)
	var width := floorf((_scroll.size.x - 6.0 - bar - GAP.x * (COLUMNS - 1)) / COLUMNS)
	if width < 1.0: return
	# Three rows and the closing line under them fill the page.
	var closing := _closing.get_combined_minimum_size().y if _closing.visible else 0.0
	var height := floorf((_scroll.size.y - 3.0 - FOOT - GAP.y * 2 - closing) / 3.0)
	height = clampf(height, LEAST_HEIGHT, maxf(LEAST_HEIGHT, floorf(width * MOST_SHAPE)))
	for tile: Tile in tiles: tile.custom_minimum_size = Vector2(width, height)

## Once the grid is laid out: the scroll it had, then the current level in view, and the tiles settle.
func _open_at(scroll: ScrollContainer, at: int) -> void:
	if not is_inside_tree(): return
	for tile: Tile in tiles: tile.settle()
	# A signal, not an await: a picker freed before the next frame is simply dropped.
	get_tree().process_frame.connect(_reveal.bind(scroll.get_instance_id(), at), CONNECT_ONE_SHOT)

func _reveal(scroll_id: int, at: int) -> void:
	if not is_instance_valid(_scroll) or _scroll.get_instance_id() != scroll_id or not _scroll.is_inside_tree(): return
	if at >= 0: _scroll.scroll_vertical = at
	for tile: Tile in tiles:
		if tile.is_current(): _scroll.ensure_control_visible(tile)

## Where the grid is scrolled to, -1 on a page without one.
func scrolled() -> int:
	return _scroll.scroll_vertical if state == FLORA and is_instance_valid(_scroll) else -1

## A keyboard's focus brings its tile into view; a finger's press moves nothing.
func _keep_in_view(tile: Control) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): _scroll.ensure_control_visible(tile)

## The tile of `key`, if shown.
func tile_for(key: String) -> Tile:
	for tile: Tile in tiles:
		if str(tile.get_meta("chapter_key", "")) == key: return tile
	return null

## Scrolls `key`'s tile into view and gives it focus, so the current choice is
## where the grid opens and a keyboard can reach it at once.
func open_chapter(key: String) -> void:
	if state != FLORA or tile_for(key) == null: return
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(self) or not is_visible_in_tree(): return
	var tile := tile_for(key)
	if tile == null: return
	_scroll.ensure_control_visible(tile)
	tile.open_button.grab_focus()

func _index_of(key: String) -> int:
	for i in range(entries.size()):
		if str(entries[i].key) == key: return i
	return -1

## The button that starts `key`'s chapter (a confirm card returns focus to it).
func opener_for(key: String) -> Control:
	for button: Button in aside_buttons:
		if str(button.get_meta("chapter_key")) == key: return button
	var tile := tile_for(key)
	return null if tile == null else tile.open_button

## Completion ticks from ChapterCompletion.chapters(), restyled in place:
## nothing is rebuilt, since Play Solo refreshes on a timer.
func refresh_marks(chapter_marks: Dictionary) -> void:
	marks = chapter_marks
	var done := finished(entries, marks, config.variant())
	for tile: Tile in tiles: tile.set_done(bool(done.get(str(tile.get_meta("chapter_key")), false)))
	var beside := finished(asides, marks, config.variant())
	for item: Dictionary in asides:
		for button: Button in aside_buttons:
			if str(button.get_meta("chapter_key")) == str(item.key): _word_aside(button, item, bool(beside.get(str(item.key), false)))

## The ring moves to `key` ("" for none); the tiles are kept.
func refresh_current(key: String) -> void:
	if key == config.current: return
	config.current = key
	for tile: Tile in tiles: tile.set_current(str(tile.get_meta("chapter_key")) == key)
	for button: Button in aside_buttons: _rim(button, str(button.get_meta("chapter_key")) == key)

## Hard marks from HardMode.states(), restyled in place.
func refresh_hard(states: Dictionary) -> void:
	config.hard_states = states.duplicate(true)
	for tile: Tile in tiles: tile.set_hard(_hard_look(str(tile.get_meta("chapter_key"))))

## The Hard mark's state on a tile, "" where the flow has no Hard.
func _hard_look(key: String) -> String:
	if not config.has_hard() or not config.hard_states.get(key) is Dictionary: return ""
	return str(config.hard_states[key].get(config.hard, HardMode.LOCKED))

func _hard_toggled(on: bool) -> void:
	config.hard_on = on
	if config.on_hard.is_valid(): config.on_hard.call(on)

## A run under way, as the screen tells it: {mode, stage, stages} or {}.
func _run(source: Callable, key: String) -> Dictionary:
	if not source.is_valid(): return {}
	var run: Variant = source.call(key)
	if not run is Dictionary or str(run.get("mode", "")) not in ["hard", "normal"]: return {}
	return run

## Runs a tile's action once for a double tap; a first tap acts at once.
func _once(what: String, action: Callable) -> void:
	var now := Time.get_ticks_msec()
	if what == _launched and now - _launched_at < SAME_TAP_MSEC: return
	_launched = what
	_launched_at = now
	action.call()

func _play(key: String) -> void:
	if config.play.is_valid(): config.play.call(key)

func _continue_run(key: String) -> void:
	if config.on_continue.is_valid(): config.on_continue.call(key)

## Lays chapter `index`'s letter over the picker; its Back tag takes it away again.
func open_letter(index: int) -> void:
	if index < 0 or index >= entries.size() or is_instance_valid(_letter): return
	if not bool(entries[index].get("letter_readable", false)): return
	var key := str(entries[index].key)
	var back_tag := Button.new()
	back_tag.text = PlayerCopy.LEADERBOARD_BACK
	ThemeRules.danger(back_tag, BACK_ICON)
	var letter := LetterView.new()
	letter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(letter)
	_letter = letter
	var called := CastNames.called({"orange_name": DisplayNames.shared().own_checked()})
	letter.configure(str(entries[index].get("title", key)), CastNames.fill_all(Registry.letter(key), called), HEADING, reduced_motion, back_tag)
	back_tag.pressed.connect(close_letter)

func close_letter() -> void:
	if is_instance_valid(_letter): _letter.queue_free()
	_letter = null

# --- Flow ---

func open_world(id: String) -> void:
	if id == FLORA and state != "flora": _show(FLORA)
	elif id == SPACE:
		if state == "worlds": _shut(covers.get(SPACE) as Control)
		else: _show(SPACE)

## Space's pages stay shut from the worlds page: the cover only gives a little shake,
## or with Reduce motion dims for a moment, so the tap is never silent.
func _shut(cover: Control) -> void:
	if cover == null: return
	cover.pivot_offset = cover.size * 0.5
	var shake := create_tween()
	if reduced_motion:
		cover.modulate = Color(0.72, 0.72, 0.72)
		shake.tween_property(cover, "modulate", Color.WHITE, 0.35)
		return
	for step: float in [0.012, -0.01, 0.006, 0.0]: shake.tween_property(cover, "rotation", step, 0.07)

func _build_space() -> void:
	_chips(SPACE)
	var cover := _cover(true, false)
	cover.custom_minimum_size.y = 260
	_body.add_child(cover)
	covers[SPACE] = cover

func _go_back() -> void:
	if is_instance_valid(_letter):
		close_letter()
		return
	match state:
		"space": _show(FLORA if config.direct else "worlds")
		"flora":
			if config.direct: _leave()
			else: _show("worlds")
		_: _leave()

## Leaves the picker: the screen it came from puts itself back.
func _leave() -> void:
	if config.back.is_valid(): config.back.call()

## Escape, taken before Main's own Escape handling, which would otherwise go Home.
func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and not config.inline and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()
