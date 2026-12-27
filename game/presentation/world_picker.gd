extends Control
## The chapter browser: World > Chapter > Stage, drawn as a book in two volumes.
## Worlds: volume one Flora and Fauna (a paper cover with chapter pictures) and
## volume two Space (a night cover marked Coming, its pages shut), of equal size.
## Flora and Fauna opened: a table of contents, number, name, dotted leader and
## one dot per stage, part one Free to play, part two Full Journey, chips on top
## keeping Space one tap away. A chosen chapter opens in place: its picture,
## its stage count and a wide Play, which opens it as the Chapters page does;
## every other line keeps its place. Chapter names, stage counts and access come
## from the chapter registry through the picker's entries.
## The one chapter picker of every flow (Play Solo, hosting a room, a duel):
## the screen hands it a WorldPickerConfig for its mode, chapters, progress, Play
## and Hard. Locked chapters carry a lock and say why; a done chapter shows a
## tick; Hard has its chip and marks. Reduce motion: no fades or wobble.
## A screen turns on the other parts (world_picker_config.gd): a small picture on
## each line, this phone's best times and the Continue card (world_picker_continue.gd).
const SoftEdges = preload("res://presentation/kit/soft_edges.gd")
const BackLayers = preload("res://presentation/back_layers.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const ChapterIndex = preload("res://content/chapters/index.gd")
const UnreadDot = preload("res://presentation/kit/unread_dot.gd")
const UnreadMarks = preload("res://services/unread_marks.gd")
const UnreadSources = preload("res://services/unread_sources.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const WorldPickerConfig = preload("res://presentation/world_picker_config.gd")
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
const CHECK_ICON = preload("res://assets/ui/check.svg")
const BACK_ICON = preload("res://assets/ui/social/arrow-left.svg")
const ThemeRules = preload("res://presentation/control_theme.gd")
const LetterView = preload("res://presentation/letter/letter_view.gd")
const CoverArt = preload("res://presentation/kit/world_cover_art.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const WorldPickerMulti = preload("res://presentation/world_picker_multi.gd")
const ContinueCard = preload("res://presentation/world_picker_continue.gd")

const FLORA := "flora"
const SPACE := "space"
## The one place a world's display name lives: the cover, the chips and the page title read it.
const TITLES := {"flora": "Earth", "space": "Space"}
const PAGE := Color("0b2224")
const RULE := Color("1f4744")
const MINT := Color("a6d9c4")
const GOLD := Color("f1c48a")
const PAPER := UiTokens.CREAM
const PAPER_INK := Color("2c3b36")
const PAPER_MUTED := Color("5d6e66")
const NIGHT := Color("121c3c")
const NIGHT_EDGE := Color("3e508c")
const NIGHT_INK := Color("b0bee2")
const SELECTED_ROW := Color("1b443e")
## Hard on (hard_mode_view.gd lit colours): the header's tint and its lit line.
const HARD_TINT := Color("1b4541")
const HARD_TITLE := Color("8fb7a9")
const RUN_STRIP := Color(0.04, 0.13, 0.13, 0.84)
const MARGIN := 22
const ROW_HEIGHT := 74.0
## The small picture on a line, 16:9 like the pictures.
const ROW_PICTURE := Vector2(104, 58)
## Icons on a button never draw larger than this, whatever size their texture is.
const ICON_SIZE := 22

var config: WorldPickerConfig
## The chapters shown, one line each, in the picker's order.
var entries: Array[Dictionary] = []
var marks: Dictionary = {}
var reduced_motion := false
## The line under the last chapter saying more are coming.
var coming_soon: Label
## "worlds", "flora" (the contents) or "space".
var state := "worlds"
## The chapter opened in place, -1 for none.
var selected := -1
## The contents' rows (one per chapter), and the two covers on the worlds page.
var rows: Array[PanelContainer] = []
var covers: Dictionary = {}
var _body: Control
var _heading: Label
var _scroll: ScrollContainer
var _hard_chip: Button
## Hard on: the header's tint behind the title and chips rows (built once, sized after a layout).
var _tint: ColorRect
var _tint_rule: Control
var _wide := false
var _details: Dictionary = {}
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
	return one_per_chapter(ChapterArt.shown_order(result))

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
	entries = _arranged(config.entries)
	marks = config.marks
	reduced_motion = config.reduced_motion
	state = config.start
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The lines shown are seen once the picker is left (or a chapter started): their dots stay while it is up.
	tree_exiting.connect(func() -> void: UnreadMarks.shared().commit_glances(UnreadSources.CHAPTERS))

## Every flow shows the same order and one line per chapter.
static func _arranged(items: Array[Dictionary]) -> Array[Dictionary]:
	return one_per_chapter(ChapterArt.shown_order(items))

## Draws `items` (a changed chapter list) on the page shown, keeping the open line.
func set_entries(items: Array[Dictionary]) -> void:
	var open_key := str(entries[selected].key) if selected >= 0 and selected < entries.size() else ""
	config.entries = items
	entries = _arranged(items)
	if not is_node_ready() or config.mode == WorldPickerConfig.QUEUE: return
	_show(state)
	if state == FLORA and _index_of(open_key) >= 0: select_chapter(_index_of(open_key))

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
		var style := _flat(fill.lightened(0.12) if state_name == "hover" else fill, Color.TRANSPARENT, 16)
		style.content_margin_left = 16
		style.content_margin_right = 18
		style.content_margin_top = 6
		style.content_margin_bottom = 6
		button.add_theme_stylebox_override(state_name, style)
	for color: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		button.add_theme_color_override(color, ink)
	return button

func _swap(next: String) -> void:
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	rows.clear()
	covers.clear()
	_details.clear()
	selected = -1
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

func _build_contents() -> void:
	_chips(FLORA)
	_scroll = ScrollContainer.new()
	_scroll.name = "WorldContents"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = false
	_body.add_child(_scroll)
	ThemeRules.touch_scroll(_scroll)
	var gutter := MarginContainer.new()
	gutter.mouse_filter = Control.MOUSE_FILTER_PASS
	gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gutter.add_theme_constant_override("margin_right", 10)
	gutter.add_theme_constant_override("margin_bottom", 16)
	_scroll.add_child(gutter)
	var list := VBoxContainer.new()
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	list.add_theme_constant_override("separation", 0)
	gutter.add_child(list)
	var done := finished(entries, marks, config.variant())
	var card := ContinueCard.build(self)
	if card != null: list.add_child(card)
	var part := ""
	for i in range(entries.size()):
		var paid := bool(entries[i].get("premium", false))
		var wanted := "paid" if paid else "free"
		# A list in story order mixes free and paid, so it has no parts to head.
		if wanted != part and not entries[i].get("story_order", false):
			part = wanted
			list.add_child(_part_header(paid, i > 0))
		var row := _row(i, bool(done.get(str(entries[i].key), false)))
		rows.append(row)
		list.add_child(row)
	# One quiet closing line that scrolls with the chapters.
	coming_soon = _text(PlayerCopy.CHAPTERS_COMING_SOON, 18, Color("9dbeb4"))
	coming_soon.name = "ChaptersComingSoon"
	coming_soon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coming_soon.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coming_soon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	coming_soon.visible = not entries.is_empty()
	var closing := MarginContainer.new()
	closing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	closing.add_theme_constant_override("margin_top", 22)
	closing.add_child(coming_soon)
	list.add_child(closing)

func _part_header(paid: bool, gap: bool) -> Control:
	var holder := MarginContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_theme_constant_override("margin_top", 22 if gap else 6)
	holder.add_theme_constant_override("margin_bottom", 4)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 10)
	holder.add_child(line)
	var color := GOLD if paid else MINT
	line.add_child(_spaced("Part two  ·  Full Journey" if paid else "Part one  ·  Free to play", 14, color))
	var rule := ColorRect.new()
	rule.color = Color(color, 0.45)
	rule.custom_minimum_size.y = 2
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(rule)
	return holder

func _row(index: int, done: bool) -> PanelContainer:
	var item := entries[index]
	var paid := bool(item.get("premium", false))
	var locked := bool(item.get("locked", false))
	var row := PanelContainer.new()
	row.name = "Chapter_" + str(item.key).get_slice("@", 0)
	row.set_meta("chapter_key", str(item.key))
	row.set_meta("full_journey_locked", locked)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_stylebox_override("panel", _row_style(false))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	var head := Button.new()
	head.name = "ChapterLine"
	head.flat = true
	head.focus_mode = Control.FOCUS_ALL
	head.custom_minimum_size.y = ROW_HEIGHT
	head.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state_name: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		head.add_theme_stylebox_override(state_name, _flat(Color(1, 1, 1, 0.05) if state_name in ["hover", "pressed", "hover_pressed"] else Color.TRANSPARENT))
	head.pressed.connect(select_chapter.bind(index))
	column.add_child(head)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.add_theme_constant_override("separation", 10)
	line.offset_left = 4
	line.offset_right = -4
	head.add_child(line)
	var number := _text(str(index + 1), 40, Color("7fa89c"), HEADING)
	number.name = "Number"
	number.custom_minimum_size.x = 46
	number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(number)
	if config.row_pictures: line.add_child(_row_picture(str(item.key), locked))
	var title := _text(str(item.get("title", item.key)), 24, PAPER, HEADING)
	title.name = "Title"
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(title)
	var chain_key := ChapterUnlocks.chain_key(str(item.key))
	if not chain_key.is_empty() and (chain_key in config.news or bool(item.get("news", false))):
		var news := UnreadDot.make()
		news.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(news)
		UnreadMarks.shared().glance(UnreadSources.CHAPTERS, [chain_key])
	# A locked chapter keeps its lock beside the name; the opened line says why.
	if locked:
		var lock := TextureRect.new()
		lock.name = "RowLock"
		lock.texture = LOCK_ICON
		lock.custom_minimum_size = Vector2(20, 20)
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lock.self_modulate = GOLD
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(lock)
	# The done tick, then the Hard mark (_hard_mark): both follow the name.
	var tick := TextureRect.new()
	tick.name = "ChapterDone"
	tick.texture = CHECK_ICON
	tick.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tick.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tick.custom_minimum_size = Vector2(24, 24)
	tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tick.self_modulate = MINT
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tick.visible = done
	line.add_child(tick)
	var leader := DottedLeader.new()
	leader.name = "Leader"
	leader.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(leader)
	var best := str(config.bests.get(str(item.key), "")) if config.show_bests else ""
	if not config.show_bests:
		var dots := StageDots.new()
		dots.name = "Dots"
		dots.count = maxi(int(item.get("stage_count", 1)), 1)
		dots.filled = dots.count if done else 0
		dots.color = GOLD if paid else MINT
		dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dots.custom_minimum_size = Vector2(dots.count * 15.0, 16)
		dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(dots)
	elif not best.is_empty():
		var time := _text(best, 24, MINT, HEADING)
		time.name = "BestTime"
		time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(time)
	line.resized.connect(_fit_title.bind(line))
	if locked: line.modulate.a = 0.6
	var detail := VBoxContainer.new()
	detail.name = "Detail"
	detail.visible = false
	detail.mouse_filter = Control.MOUSE_FILTER_PASS
	detail.add_theme_constant_override("separation", 8)
	column.add_child(detail)
	_details[index] = detail
	_hard_mark(row, str(item.key))
	_name_line(row, index, done)
	return row

## A line's small picture, loaded by the thumbnail shelf. Its corners are baked
## into the file, so a scrolling list clips nothing; a locked chapter's is greyed.
func _row_picture(key: String, locked: bool) -> Control:
	var frame := Panel.new()
	frame.name = "RowPictureFrame"
	frame.custom_minimum_size = ROW_PICTURE
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Seen only until the picture arrives.
	frame.add_theme_stylebox_override("panel", _flat(Color("142e2d"), Color.TRANSPARENT, 8))
	var art := TextureRect.new()
	art.name = "RowPicture"
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ThumbnailShelf.fill(art, Thumbnails.small_path(key), not reduced_motion)
	if locked:
		art.self_modulate = ChapterArt.LOCKED_PICTURE_TINT
		art.material = ChapterArt.locked_picture_material()
	frame.add_child(art)
	return frame

## A long name takes a second line where the screen is too narrow for it.
func _fit_title(line: HBoxContainer) -> void:
	var title := line.get_node("Title") as Label
	var taken := 0.0
	var shown := 0
	for child: Control in line.get_children():
		if not child.visible: continue
		shown += 1
		if child != title: taken += child.get_combined_minimum_size().x
	var natural := title.get_theme_font("font").get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title.get_theme_font_size("font_size")).x
	var room := line.size.x - taken - line.get_theme_constant("separation") * (shown - 1)
	title.custom_minimum_size.x = clampf(ceilf(natural) + 1.0, 0.0, maxf(room, 120.0))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

## What a screen reader says for a line, whose labels sit on one bare button.
func _name_line(row: PanelContainer, index: int, done: bool) -> void:
	var item := entries[index]
	var words: Array[String] = [str(item.get("title", item.key))]
	if bool(item.get("locked", false)): words.append(_access(item))
	if done: words.append("done")
	var time := row.find_child("BestTime", true, false) as Label
	if time != null: words.append("%s %s" % [PlayerCopy.LEADERBOARD_YOUR_BEST, time.text])
	(row.find_child("ChapterLine", true, false) as Button).accessibility_name = " · ".join(words)

func _row_style(open: bool) -> StyleBoxFlat:
	var style := _flat(SELECTED_ROW if open else Color.TRANSPARENT)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_bottom = 16 if open else 0
	style.border_width_bottom = 0 if open else 1
	style.border_color = Color("1d3f3c")
	return style

## Opens chapter `index` in place (its picture, stage count and Play) and
## closes the one open before; -1 closes it. Every other line keeps its place.
func select_chapter(index: int) -> void:
	if state != "flora" or index < -1 or index >= entries.size(): return
	if index == selected: index = -1
	if selected >= 0: _set_open(selected, false)
	selected = index
	if index >= 0:
		_set_open(index, true)
		_reveal_row.call_deferred(rows[index])

## The line of `key`, if shown.
func row_for(key: String) -> PanelContainer:
	for row: PanelContainer in rows:
		if str(row.get_meta("chapter_key", "")) == key: return row
	return null

## Opens `key`'s line, scrolls it into view and gives its head focus, so the
## current choice is where the list opens and a keyboard can reach it at once.
func open_chapter(key: String) -> void:
	if state != FLORA: return
	var index := _index_of(key)
	if index < 0: return
	if selected != index: select_chapter(index)
	await get_tree().process_frame
	if not is_instance_valid(self) or index >= rows.size() or not is_visible_in_tree(): return
	await _reveal_row(rows[index])
	if index >= rows.size(): return
	var head := rows[index].find_child("ChapterLine", true, false) as Control
	if head != null: head.grab_focus()

func _index_of(key: String) -> int:
	for i in range(entries.size()):
		if str(entries[i].key) == key: return i
	return -1

## Brings an opened line into view with the whole line above it still showing,
## so the list never starts on a cut-off line. When both cannot fit, the opened
## line wins its top.
func _reveal_row(row: Control) -> void:
	if not is_instance_valid(row) or not is_instance_valid(_scroll) or not row.is_inside_tree(): return
	await get_tree().process_frame
	if not is_instance_valid(row) or not is_instance_valid(_scroll): return
	var top := row.global_position.y - _scroll.global_position.y + float(_scroll.scroll_vertical)
	var bottom := top + row.size.y
	var page := _scroll.size.y
	# The line above starts at the previous chapter's top (a part header may sit between).
	var at := rows.find(row)
	var above := top - ROW_HEIGHT
	if at > 0: above = rows[at - 1].global_position.y - _scroll.global_position.y + float(_scroll.scroll_vertical)
	var view := float(_scroll.scroll_vertical)
	if above < view: _scroll.scroll_vertical = maxi(0, int(above))
	elif bottom > view + page: _scroll.scroll_vertical = maxi(0, int(minf(bottom - page, above)))

## The button that starts `key`'s chapter: its Play once the line is open, else
## the line's head (a confirm card returns focus to it).
func opener_for(key: String) -> Control:
	var row := row_for(key)
	if row == null: return null
	var play := row.find_child("WorldPlay", true, false) as Control
	return play if play != null and play.is_visible_in_tree() else row.find_child("ChapterLine", true, false) as Control

## Completion ticks and dots from ChapterCompletion.chapters(), restyled in
## place: nothing is rebuilt, since Play Solo refreshes on a timer.
func refresh_marks(chapter_marks: Dictionary) -> void:
	marks = chapter_marks
	var done := finished(entries, marks, config.variant())
	for index in range(rows.size()):
		var item := entries[index]
		var complete := bool(done.get(str(item.key), false))
		var row := rows[index]
		(row.find_child("ChapterDone", true, false) as Control).visible = complete
		var dots := row.find_child("Dots", true, false) as StageDots
		if dots != null:
			dots.filled = dots.count if complete else 0
			dots.queue_redraw()
		_name_line(row, index, complete)
		var caption := row.find_child("Caption", true, false) as Label
		if caption != null: caption.text = _caption(item, complete)
		var play := row.find_child("WorldPlay", true, false) as Button
		if play != null: play.set_meta("chapter_complete", complete)

## A changed Continue card takes the old one's place; the lines are kept.
func refresh_resume(resume: Dictionary) -> void:
	if resume == config.resume: return
	config.resume = resume
	if state != FLORA or not is_instance_valid(_scroll): return
	var list := _scroll.get_child(0).get_child(0) as VBoxContainer
	var old := list.get_node_or_null("ContinueCard")
	if old != null:
		list.remove_child(old)
		old.queue_free()
	var card := ContinueCard.build(self)
	if card == null: return
	list.add_child(card)
	list.move_child(card, 0)

## Hard marks from HardMode.states(), restyled in place.
func refresh_hard(states: Dictionary) -> void:
	config.hard_states = states.duplicate(true)
	for row: PanelContainer in rows: _hard_mark(row, str(row.get_meta("chapter_key")))

## The Hard mark beside a line's tick: shown once that hard play is open or
## done, gone while it is locked (or where the flow has no Hard).
func _hard_mark(row: PanelContainer, key: String) -> void:
	var line := row.find_child("ChapterLine", true, false).get_child(0) as HBoxContainer
	var mark := line.get_node_or_null("HardMark") as HardModeView.Mark
	var shown := ""
	if config.has_hard() and config.hard_states.get(key) is Dictionary:
		shown = str(config.hard_states[key].get(config.hard, HardMode.LOCKED))
	if shown.is_empty() or shown == HardMode.LOCKED:
		if mark != null:
			line.remove_child(mark)
			mark.queue_free()
		return
	if mark == null:
		mark = HardModeView.mark(config.hard, shown, 24.0)
		mark.name = "HardMark"
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(mark)
		line.move_child(mark, line.get_node("ChapterDone").get_index() + 1)
	else:
		mark.set_look(shown)

func _hard_toggled(on: bool) -> void:
	config.hard_on = on
	if config.on_hard.is_valid(): config.on_hard.call(on)

func _set_open(index: int, open: bool) -> void:
	var row := rows[index]
	var detail: VBoxContainer = _details[index]
	row.add_theme_stylebox_override("panel", _row_style(open))
	var head := row.get_child(0).get_child(0) as Button
	var line := head.get_child(0) as HBoxContainer
	(line.get_node("Number") as Label).add_theme_color_override("font_color", GOLD if open else Color("7fa89c"))
	(line.get_node("Title") as Label).add_theme_font_size_override("font_size", 30 if open else 24)
	var dots := line.get_node_or_null("Dots") as Control
	if dots != null: dots.visible = not open
	# A best time stays at the line's end, so its leader stays with it.
	(line.get_node("Leader") as Control).visible = not open or line.has_node("BestTime")
	_fit_title(line)
	if open and detail.get_child_count() == 0: _fill_detail(index, detail)
	detail.visible = open
	if open and not reduced_motion:
		detail.modulate.a = 0.0
		create_tween().tween_property(detail, "modulate:a", 1.0, 0.2)

func _fill_detail(index: int, detail: VBoxContainer) -> void:
	var item := entries[index]
	var locked := bool(item.get("locked", false))
	var done := bool(finished(entries, marks, config.variant()).get(str(item.key), false))
	var frame := ChapterArt.picture_frame(Vector2(0, clampf(size.y * 0.4, 150.0, 340.0)), 12)
	frame.name = "Picture"
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", _flat(Color("142e2d"), Color("2a5552"), 12, 2))
	var art := frame.get_child(0) as TextureRect
	art.name = "LevelPicture"
	ThumbnailShelf.fill(art, Thumbnails.path(str(item.key)))
	ChapterArt.focus_picture(frame, float(ChapterIndex.data(str(item.key)).get("thumbnail_focus", 0.5)))
	# A locked chapter's picture is dimmed and mostly grey, never brighter than owned art.
	if locked:
		art.self_modulate = ChapterArt.LOCKED_PICTURE_TINT
		art.material = ChapterArt.locked_picture_material()
	var waiting := _run_waiting(str(item.key))
	if not waiting.is_empty(): frame.add_child(_run_strip(str(item.key), waiting))
	detail.add_child(frame)
	var caption := _text(_caption(item, done), 18, GOLD if locked else MINT)
	caption.name = "Caption"
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 12)
	line.add_child(caption)
	if not Registry.letter(str(item.key)).is_empty(): line.add_child(_letter_button(index, bool(item.get("letter_readable", false))))
	detail.add_child(line)
	var go := _pill(config.button_text(), Color("c9cbb0") if locked else PAPER, UiTokens.INK, 26)
	go.name = "WorldPlay"
	go.icon = LOCK_ICON if locked else preload("res://assets/ui/play-circle.svg")
	go.add_theme_constant_override("icon_max_width", 30)
	go.add_theme_constant_override("h_separation", 10)
	go.custom_minimum_size = Vector2(0, 68)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.accessibility_name = str(item.get("title", item.key)) + " · " + (_access(item) if locked else config.action_text())
	go.set_meta("completion_chapter", str(item.get("mark", item.key)))
	go.set_meta("completion_variant", config.variant())
	go.set_meta("chapter_complete", done)
	# Acts on release, so a drag that starts on it scrolls the list instead.
	go.pressed.connect(_play_selected)
	detail.add_child(go)

## A solo run waiting in the mode the chip is not on, from the screen: {mode, stage, stages} or {}.
func _run_waiting(key: String) -> Dictionary:
	if not config.waiting.is_valid(): return {}
	var run: Variant = config.waiting.call(key)
	if not run is Dictionary or str(run.get("mode", "")) not in ["hard", "normal"]: return {}
	return run

## The strip along the picture's bottom: "Hard run · stage 2 of 2" and Continue Hard (or the Normal pair).
func _run_strip(key: String, run: Dictionary) -> PanelContainer:
	var hard: bool = str(run.mode) == "hard"
	var tone := HardModeView.SOLO_LIT if hard else MINT
	var strip := PanelContainer.new()
	strip.name = "RunStrip"
	strip.set_meta("run_mode", str(run.mode))
	strip.size_flags_vertical = Control.SIZE_SHRINK_END
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := _flat(RUN_STRIP)
	back.content_margin_left = 12
	back.content_margin_right = 12
	back.content_margin_top = 8
	back.content_margin_bottom = 8
	strip.add_theme_stylebox_override("panel", back)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	strip.add_child(row)
	var pill := PanelContainer.new()
	pill.name = "RunStripPill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var edge := _flat(Color.TRANSPARENT, tone, 16, 2)
	edge.content_margin_left = 10
	edge.content_margin_right = 12
	edge.content_margin_top = 4
	edge.content_margin_bottom = 4
	pill.add_theme_stylebox_override("panel", edge)
	var inside := HBoxContainer.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 6)
	pill.add_child(inside)
	if hard: inside.add_child(HardModeView.mark(HardMode.SOLO, HardMode.OPEN, 20.0))
	var words := _text((PlayerCopy.HARD_RUN_WAITING if hard else PlayerCopy.NORMAL_RUN_WAITING) % [int(run.stage), int(run.stages)], 18, tone if hard else PAPER)
	words.name = "RunStripWords"
	inside.add_child(words)
	row.add_child(pill)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var go := _pill(PlayerCopy.HARD_CONTINUE if hard else PlayerCopy.NORMAL_CONTINUE, Color.TRANSPARENT, tone if hard else PAPER, 20)
	go.name = "RunContinue"
	go.custom_minimum_size = Vector2(200, 48)
	go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state_name: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var outlined := go.get_theme_stylebox(state_name).duplicate() as StyleBoxFlat
		outlined.bg_color = Color(tone, 0.16) if state_name in ["hover", "pressed", "hover_pressed"] else Color.TRANSPARENT
		outlined.border_color = tone
		outlined.set_border_width_all(2)
		go.add_theme_stylebox_override(state_name, outlined)
	go.accessibility_name = go.text
	# Acts on release, so a drag that starts on it scrolls the list instead.
	go.pressed.connect(_continue_run.bind(key))
	row.add_child(go)
	return strip

func _continue_run(key: String) -> void:
	if config.on_continue.is_valid(): config.on_continue.call(key)

## The envelope beside the stage line: the chapter's letter, as About this chapter shows it.
## A letter the player cannot read yet (ChapterUnlocks.letter_open) is greyed and faded; a tap does nothing.
func _letter_button(index: int, readable: bool) -> Button:
	var button := Button.new()
	button.name = "ChapterLetterButton"
	button.tooltip_text = "About this chapter"
	button.accessibility_name = "About this chapter"
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(64, 46)
	for state_name: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		button.add_theme_stylebox_override(state_name, _flat(Color("f0e9d8").lightened(0.06) if state_name == "hover" else Color("f0e9d8"), Color.TRANSPARENT, 12))
	var mark := EnvelopeMark.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(mark)
	if readable: button.pressed.connect(open_letter.bind(index))
	else:
		button.disabled = true
		ChapterArt.fade_locked(button)
	return button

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
	letter.configure(str(entries[index].get("title", key)), Registry.letter(key), HEADING, reduced_motion, back_tag)
	back_tag.pressed.connect(close_letter)

func close_letter() -> void:
	if is_instance_valid(_letter): _letter.queue_free()
	_letter = null

## The words naming a chapter's access: the screen's own note, else Full Journey or Free to play.
func _access(item: Dictionary) -> String:
	var note := str(item.get("note", ""))
	return note if not note.is_empty() else "Full Journey" if bool(item.get("premium", false)) else "Free to play"

## The opened line's caption: access, stage count and done.
func _caption(item: Dictionary, done: bool) -> String:
	var stages := maxi(int(item.get("stage_count", 1)), 1)
	return "%s%s  ·  %s%s" % [_access(item), str(item.get("tag", "")), PlayerCopy.stage_count(stages), "  ·  done" if done else ""]

func _play_selected() -> void:
	if selected >= 0 and config.play.is_valid(): config.play.call(str(entries[selected].key))

## A small envelope, the stand-in for About this chapter.
class EnvelopeMark extends Control:
	func _draw() -> void:
		var box := Rect2(size * Vector2(0.28, 0.26), size * Vector2(0.44, 0.48))
		var ink := Color("6e746c")
		draw_rect(box, ink, false, 2.0)
		draw_polyline(PackedVector2Array([box.position, box.position + Vector2(box.size.x * 0.5, box.size.y * 0.58), box.position + Vector2(box.size.x, 0)]), ink, 2.0, true)

## A row of dots, one per stage, filled for the stages done.
class StageDots extends Control:
	var count := 1
	var filled := 0
	var color := Color("a6d9c4")
	func _draw() -> void:
		for i in range(count):
			var at := Vector2(7.5 + i * 15.0, size.y * 0.5)
			if i < filled: draw_circle(at, 4.5, color)
			else: draw_arc(at, 3.6, 0.0, TAU, 20, Color(color, 0.7), 2.0, true)

## The dotted line between a name and its dots.
class DottedLeader extends Control:
	func _draw() -> void:
		var y := size.y * 0.5 + 6.0
		var x := 0.0
		while x < size.x:
			draw_circle(Vector2(x + 1.0, y), 1.1, Color("3a6a62"))
			x += 5.0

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
