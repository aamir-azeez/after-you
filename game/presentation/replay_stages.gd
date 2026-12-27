extends ScrollContainer
## A run's stages side by side, each its picture over its name, and a tap picks one.
## The replay's bar (presentation/replay_deck.gd) and the Replays page's preview both
## show this one. Only whole tiles show, sized to the width there is; more stages than fit
## scroll sideways a tile at a time, the picked one kept in view.
signal chosen(stage: int)

const ControlTheme = preload("res://presentation/control_theme.gd")
const Pictures = preload("res://services/chapter_thumbnail_catalog.gd")
const ReplayRun = preload("res://services/replay_run.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const RoundedPicture = preload("res://presentation/rounded_picture.gdshader")
## A tile's widest, and the narrowest that still holds its longest name in NAME_LINES.
const TILE_WIDTH := 176.0
const MIN_TILE_WIDTH := 128.0
const PICTURE := Vector2(164, 92)
const PAD := 6
const GAP := 6
const RADIUS := 10
const NAME_SIZE := 18
## On a tile whose picture is narrower than NARROW_PICTURE, so no name needs a fourth line.
const SMALL_NAME_SIZE := 15
const NARROW_PICTURE := 140.0
const NAME_LINES := 3
## A wrapped name's lines sit close, so the bar stays low over the level.
const NAME_LINE_SPACING := -6
## A stage that is not on this phone yet is drawn faded.
const MISSING_FADE := 0.45

## Keyboard focus: off over a playing level, where the arrow keys are not for menus.
var focusable := true
var _row := HBoxContainer.new()
var _tiles := {}
var _marked := -1
var _picture_look: ShaderMaterial
## The width the tiles are laid at now, and how many show at once.
var _wide := TILE_WIDTH
var _slots := 1

func _init() -> void:
	name = "ReplayStages"
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	follow_focus = true
	_row.add_theme_constant_override("separation", GAP)
	_row.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_row)
	ControlTheme.touch_scroll(self)
	resized.connect(_fit)
	gui_input.connect(_wheel)

## Draws the level's `stages` (their numbers from 0). `missing` ones are faded.
func show_stages(chapter_key: String, stages: Array, missing: Array = []) -> void:
	for tile: Button in _tiles.values():
		_row.remove_child(tile)
		tile.queue_free()
	_tiles = {}
	_marked = -1
	for stage: int in stages:
		var tile := _tile(chapter_key, stage, stage in missing)
		_tiles[stage] = tile
		_row.add_child(tile)
	_wide = 0.0
	_fit()

func stages() -> Array:
	return _tiles.keys()

func tile(stage: int) -> Button:
	return _tiles.get(stage)

func marked() -> int:
	return _marked

## Picks `stage` out as the one playing (or to be played) and scrolls to it.
func mark(stage: int) -> void:
	if stage == _marked or not _tiles.has(stage): return
	_marked = stage
	for index: int in _tiles: _dress(_tiles[index], index == stage)
	_bring.call_deferred(stage)

## The width that shows every tile.
func full_width() -> float:
	return _tiles.size() * TILE_WIDTH + maxi(0, _tiles.size() - 1) * GAP

func _bring(stage: int) -> void:
	if not _tiles.has(stage): return
	# In the middle where there is room, so the stages either side show it scrolls.
	scroll_horizontal = int(clampi(_tiles.keys().find(stage) - _slots / 2, 0, _tiles.size() - _slots) * (_wide + GAP))

## Sizes the tiles so a whole number of them fills the width, none cut at a side.
func _fit() -> void:
	if _tiles.is_empty(): return
	var room := size.x if size.x > 0.0 else full_width()
	_slots = clampi(floori((room + GAP) / (MIN_TILE_WIDTH + GAP)), 1, _tiles.size())
	var wide := minf(TILE_WIDTH, floorf((room - (_slots - 1) * GAP) / _slots))
	if wide == _wide: return
	_wide = wide
	var picture := Vector2(wide - PAD * 2, roundf((wide - PAD * 2) * PICTURE.y / PICTURE.x))
	if _picture_look != null: _picture_look.set_shader_parameter("size", picture)
	for tile: Button in _tiles.values():
		tile.custom_minimum_size.x = wide
		tile.get_node("Column/Picture").custom_minimum_size = picture
		var words: Label = tile.get_node("Column/Name")
		words.custom_minimum_size.x = picture.x
		words.add_theme_font_size_override("font_size", SMALL_NAME_SIZE if picture.x < NARROW_PICTURE else NAME_SIZE)
	# Every way of scrolling then stops on a tile's edge.
	get_h_scroll_bar().step = wide + GAP
	_bring.call_deferred(_marked)

## A wheel notch moves one tile.
func _wheel(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or _slots >= _tiles.size(): return
	var back := click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT]
	if not back and not click.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT]: return
	scroll_horizontal += int((-1.0 if back else 1.0) * (_wide + GAP))
	accept_event()

func _tile(chapter_key: String, stage: int, missing: bool) -> Button:
	var stage_name := ReplayRun.stage_title(chapter_key, stage)
	var button := Button.new()
	button.name = "Stage%d" % (stage + 1)
	button.accessibility_name = stage_name
	button.custom_minimum_size.x = TILE_WIDTH
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.focus_mode = Control.FOCUS_ALL if focusable else Control.FOCUS_NONE
	button.pressed.connect(func() -> void: chosen.emit(stage))
	var column := VBoxContainer.new()
	column.name = "Column"
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, PAD)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	button.add_child(column)
	column.add_child(_picture(chapter_key, stage))
	var words := Label.new()
	words.name = "Name"
	words.text = stage_name
	words.custom_minimum_size.x = PICTURE.x
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.max_lines_visible = NAME_LINES
	words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_theme_font_size_override("font_size", NAME_SIZE)
	words.add_theme_constant_override("line_spacing", NAME_LINE_SPACING)
	words.add_theme_color_override("font_color", UiTokens.CREAM)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(words)
	# With lines set close, a label asks for one spacing less than it needs to draw its last line.
	words.minimum_size_changed.connect(func() -> void: words.custom_minimum_size.y = words.get_minimum_size().y - NAME_LINE_SPACING)
	# A button takes no height from what is drawn on it, and a wrapped name's height is known only once it is laid out.
	column.minimum_size_changed.connect(func() -> void: button.custom_minimum_size.y = column.get_combined_minimum_size().y + PAD * 2)
	button.custom_minimum_size.y = PICTURE.y + PAD * 2
	if missing: column.modulate.a = MISSING_FADE
	_dress(button, false)
	return button

func _picture(chapter_key: String, stage: int) -> Control:
	var frame := Control.new()
	frame.name = "Picture"
	frame.custom_minimum_size = PICTURE
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var under := Panel.new()
	under.add_theme_stylebox_override("panel", ControlTheme.rounded(UiTokens.PAGE, RADIUS))
	var picture := TextureRect.new()
	picture.name = "Art"
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if _picture_look == null:
		_picture_look = ShaderMaterial.new()
		_picture_look.shader = RoundedPicture
		_picture_look.set_shader_parameter("size", PICTURE)
		_picture_look.set_shader_parameter("radius", float(RADIUS))
	picture.material = _picture_look
	var ring := Panel.new()
	ring.name = "Ring"
	var edge := ControlTheme.rounded(Color.TRANSPARENT, RADIUS + 2, UiTokens.CREAM)
	edge.draw_center = false
	edge.set_border_width_all(3)
	edge.set_expand_margin_all(2)
	ring.add_theme_stylebox_override("panel", edge)
	for part: Control in [under, picture, ring]:
		part.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(part)
	# Loaded here, not on the picture shelf: the shelf loads nothing while a replay plays
	# over Main, and a stage picture is a few kilobytes.
	picture.texture = LazyScripts.fetch(Pictures.stage_path(chapter_key, ReplayRun.stage_id(chapter_key, stage))) as Texture2D
	return frame

static func _dress(button: Button, picked: bool) -> void:
	button.get_node("Column/Picture/Ring").visible = picked
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var fill := UiTokens.SELECTED if picked or state in ["pressed", "hover_pressed"] else Color(UiTokens.SELECTED, 0.45) if state == "hover" else Color.TRANSPARENT
		button.add_theme_stylebox_override(state, ControlTheme.rounded(fill, 14))
