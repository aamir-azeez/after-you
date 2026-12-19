extends Control
## The queue's level pick, drawn by the world picker in its QUEUE mode (world_picker_config.gd),
## so presentation/world_picker.gd stays the only chapter picker (guard r). Every level the
## screen hands over is a tile: picked ones start picked, a tap drops or takes one, a locked one
## is grey with the game's lock and cannot be picked. Pick all and Clear sit at the top; the big
## Queue button at the bottom wears the sprout cost chip (kit/energy_chip.gd, charged by the
## server when a match is made, never here) and is greyed with nothing picked.
## As a sheet (Start a duel) it floats over the screen with a dim behind it, a tap on the dim or
## Back closes it; inline (Play with a friend's Public side) it is the panel's own content.
## Volumes: with one (Earth) the grid has no line and no name. With a second, each volume gets a
## thin line, its name and its own Pick all and Clear, and the top pair goes away.
## Taps run on the press, so a first tap registers; none of it redraws per frame.
const WorldPickerConfig = preload("res://presentation/world_picker_config.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const EnergyChip = preload("res://presentation/kit/energy_chip.gd")
const SettingsKit = preload("res://presentation/settings_kit.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const StepDots = preload("res://presentation/duels/duel_dots.gd")
const LOCK_ICON = preload("res://assets/ui/social/lock.svg")
const SHEET_FILL := Color("123532")
const SHEET_EDGE := Color("2d5a53")
const TILE_FILL := Color("1b4641")
const TILE_EDGE := Color("2d5a53")
const LOCKED_FILL := Color("143a36")
## Tiles per row: four while each tile keeps at least TILE_MIN wide, three when the panel is narrower (a 4:3 tablet's right panel).
const COLUMNS := 4
const NARROW_COLUMNS := 3
const TILE_MIN := 100.0
## An inline tile's height with a one-line name, and with a name that wraps; TILE_PAD is its column's side margins.
const TILE_HEIGHT_ONE_LINE := 88.0
const TILE_HEIGHT_TWO_LINES := 120.0
const TILE_PAD := 12.0

signal closed

var config: WorldPickerConfig
## key -> true for the levels picked now.
var picked: Dictionary = {}
var queue_button: Button
var tiles: Dictionary = {}
var _keys: Array[String] = []
var _locked: Dictionary = {}
var _count: Label
var _title_labels: Array[Label] = []
var _sheet: PanelContainer

func _init(setup: WorldPickerConfig) -> void:
	name = "QueuePick"
	config = setup
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for item: Dictionary in config.entries:
		var key := str(item.key)
		_keys.append(key)
		if item.get("locked", false): _locked[key] = true
	for key: String in config.picked:
		if _keys.has(key) and not _locked.has(key): picked[key] = true

func _ready() -> void:
	var holder: Control = self
	if not config.inline:
		var dim := ColorRect.new()
		dim.name = "QueueDim"
		dim.color = Color(0.02, 0.09, 0.08, 0.72)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		SafeArea.bleed(dim)
		_on_tap(dim, func() -> void: closed.emit())
		add_child(dim)
		var centre := CenterContainer.new()
		centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(centre)
		holder = centre
	_sheet = PanelContainer.new()
	_sheet.name = "QueueSheet"
	var view := get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	if not config.inline:
		_sheet.custom_minimum_size.x = clampf(view.x - 96.0, 480.0, 880.0)
		_sheet.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(SHEET_FILL, 22, SHEET_EDGE), 22.0, 18.0))
	else:
		# The sheet's parent is this plain Control, so it takes the panel's whole width by anchors.
		_sheet.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_sheet.grow_vertical = Control.GROW_DIRECTION_END
		_sheet.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	holder.add_child(_sheet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_sheet.add_child(column)
	_header(column)
	if config.strip != null:
		column.add_child(config.strip)
		var line := _strip_line()
		if line != null: line.add_child(_count_chip())
	var grid_holder := VBoxContainer.new()
	grid_holder.add_theme_constant_override("separation", 10)
	if config.inline:
		column.add_child(grid_holder)
	else:
		var scroll := ScrollContainer.new()
		scroll.name = "QueueScroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size.y = minf(300.0, maxf(150.0, view.y - 330.0))
		scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ThemeRules.touch_scroll(scroll)
		scroll.add_child(grid_holder)
		grid_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_child(scroll)
	_groups(grid_holder)
	_footer(column)
	_refresh()
	if config.inline:
		# Inside a screen's panel the picker has no size of its own: it asks for its content's height.
		_sheet.minimum_size_changed.connect(_fit_inline)
		_fit_inline.call_deferred()

func _fit_inline() -> void:
	var holder := get_parent() as Control
	if holder != null: holder.custom_minimum_size.y = _sheet.get_combined_minimum_size().y

## The levels picked now, in the screen's order.
func picked_keys() -> Array[String]:
	var result: Array[String] = []
	for key: String in _keys:
		if picked.has(key): result.append(key)
	return result

## Takes or drops a level; a locked or unknown one stays as it is.
func toggle(key: String) -> void:
	if not _keys.has(key) or _locked.has(key): return
	if picked.has(key): picked.erase(key)
	else: picked[key] = true
	_refresh()

## Picks every open level (of one volume, or of all).
func pick_all(volume: int = -1) -> void:
	for key: String in _volume_keys(volume):
		if not _locked.has(key): picked[key] = true
	_refresh()

func clear_all(volume: int = -1) -> void:
	for key: String in _volume_keys(volume): picked.erase(key)
	_refresh()

func _volume_keys(volume: int) -> Array[String]:
	if volume < 0 or volume >= config.volumes.size(): return _keys
	var keys: Array[String] = []
	for key: Variant in config.volumes[volume].get("keys", []): keys.append(str(key))
	return keys

## Whether the second volume's line and names show.
func volumes_shown() -> bool:
	return config.volumes.size() > 1

func _header(column: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	row.add_child(words)
	var title := _label(config.title, 32 if not config.inline else 26, UiTokens.CREAM, true)
	title.name = "QueueTitle"
	words.add_child(title)
	if config.inline:
		row.add_child(_count_chip())
		return
	if not volumes_shown():
		row.add_child(_small("PickAll", PlayerCopy.QUEUE_PICK_ALL, func() -> void: pick_all()))
		row.add_child(_small("PickNone", PlayerCopy.QUEUE_PICK_CLEAR, func() -> void: clear_all()))
	if _strip_line() == null: row.add_child(_count_chip())

## The row inside the party strip that takes the picked chip at its end, or null without a strip.
func _strip_line() -> Control:
	if config.strip == null: return null
	return config.strip if config.strip is HBoxContainer else config.strip.find_child("StripLine", true, false)

func _count_chip() -> Control:
	var chip := PanelContainer.new()
	chip.name = "PickedChip"
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(UiTokens.MINT, 10), 12.0, 3.0))
	_count = _label("", 16, UiTokens.INK, true)
	chip.add_child(_count)
	return chip

## The grid: one group, or one per volume with its line and name between.
func _groups(into: VBoxContainer) -> void:
	if not volumes_shown():
		into.add_child(_grid(_keys))
		return
	for index in range(config.volumes.size()):
		var volume: Dictionary = config.volumes[index]
		if index > 0:
			var line := ColorRect.new()
			line.name = "VolumeLine"
			line.color = SHEET_EDGE
			line.custom_minimum_size.y = 2
			into.add_child(line)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		into.add_child(head)
		var name_label := _label(str(volume.get("title", "")).to_upper(), 15, UiTokens.MUTED, true)
		name_label.name = "VolumeName%d" % index
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name_label)
		head.add_child(_small("PickAll%d" % index, PlayerCopy.QUEUE_PICK_ALL, func() -> void: pick_all(index)))
		head.add_child(_small("PickNone%d" % index, PlayerCopy.QUEUE_PICK_CLEAR, func() -> void: clear_all(index)))
		var keys: Array[String] = []
		for key: Variant in volume.get("keys", []): keys.append(str(key))
		into.add_child(_grid(keys))

func _grid(keys: Array[String]) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.resized.connect(func() -> void: _fit_columns.call_deferred(grid))
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for key: String in keys:
		for item: Dictionary in config.entries:
			if str(item.key) == key: grid.add_child(_tile(item))
	return grid

func _fit_columns(grid: GridContainer) -> void:
	if not is_instance_valid(grid): return
	var gap := float(grid.get_theme_constant("h_separation"))
	var wanted := COLUMNS if (grid.size.x - gap * (COLUMNS - 1)) / COLUMNS >= TILE_MIN else NARROW_COLUMNS
	if grid.columns != wanted: grid.columns = wanted
	if not config.inline: return
	# Inline tiles shrink to a one-line name when every level name fits the tile's width, so the panel gets shorter.
	var tile_width := (grid.size.x - gap * (wanted - 1)) / wanted - TILE_PAD
	var one_line := true
	for label: Label in _title_labels:
		if is_instance_valid(label) and label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x > tile_width:
			one_line = false
			break
	for key: String in tiles:
		var tile: Button = tiles[key]
		if is_instance_valid(tile): tile.custom_minimum_size.y = TILE_HEIGHT_ONE_LINE if one_line else TILE_HEIGHT_TWO_LINES
	for label: Label in _title_labels:
		if is_instance_valid(label): label.custom_minimum_size.y = 20.0 if one_line else 40.0

func _tile(item: Dictionary) -> Button:
	var key := str(item.key)
	var locked := _locked.has(key)
	var tile := Button.new()
	tile.name = "Level_" + key
	tile.focus_mode = Control.FOCUS_ALL
	tile.disabled = locked and not config.locked_tap.is_valid()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(0, 140 if not config.inline else 120)
	tile.accessibility_name = str(item.get("title", key))
	tile.mouse_default_cursor_shape = Control.CURSOR_ARROW if locked and not config.locked_tap.is_valid() else Control.CURSOR_POINTING_HAND
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 6
	column.offset_top = 6
	column.offset_right = -6
	column.offset_bottom = -6
	column.add_theme_constant_override("separation", 3)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(column)
	var picture := ChapterArt.thumbnail(key, Vector2(0, 62 if not config.inline else 54), 8)
	picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(picture)
	if locked:
		(picture.get_child(0) as TextureRect).material = ChapterArt.locked_picture_material()
		picture.modulate = Color(ChapterArt.LOCKED_PICTURE_TINT, 1.0)
	# Both overlays are children of the picture frame, which stretches them over the picture
	# (clipped to its rounded corners): a dark veil on picked levels so the picture still shows,
	# and the badge, drawn as vectors so it is crisp at any size.
	var dim := ColorRect.new()
	dim.name = "PickedDim"
	dim.color = Color(0.02, 0.09, 0.08, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.visible = false
	picture.add_child(dim)
	var badge := Control.new()
	badge.name = "Badge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.draw.connect(_draw_badge.bind(badge, locked))
	badge.resized.connect(badge.queue_redraw)
	picture.add_child(badge)
	var title := _label(str(item.get("title", key)), 16 if not config.inline else 14, UiTokens.MUTED if locked else UiTokens.CREAM, not locked)
	# The full level name, wrapping to a second line, never cut.
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.custom_minimum_size.y = 40
	column.add_child(title)
	_title_labels.append(title)
	if not locked: _on_tap(tile, func() -> void: toggle(key))
	elif config.locked_tap.is_valid(): _on_tap(tile, func() -> void: config.locked_tap.call(key))
	tiles[key] = tile
	return tile

func _footer(column: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	var left := VBoxContainer.new()
	left.name = "QueueFooterNote"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 2)
	if config.queues_held >= 0 and not config.inline:
		var count := _label(PlayerCopy.QUEUE_COUNT % [config.queues_held, config.queues_limit], 16, UiTokens.CREAM, true)
		count.name = "QueueCount"
		left.add_child(count)
		var pips := dots(config.queues_held, config.queues_limit)
		# Under the count, left-aligned with its text (the dots' default is centred).
		pips.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		left.add_child(pips)
	if not config.footer_note.is_empty() and not config.inline: left.add_child(_label(config.footer_note, 15, UiTokens.SOFT, false, true))
	if left.get_child_count() > 0 and not config.inline: row.add_child(left)
	queue_button = Button.new()
	queue_button.name = "QueueGo"
	queue_button.custom_minimum_size = Vector2(0, 58)
	queue_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	queue_button.focus_mode = Control.FOCUS_ALL
	queue_button.add_theme_font_override("font", SettingsKit.font(600, true))
	queue_button.add_theme_font_size_override("font_size", 24)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var fill: Color = UiTokens.CREAM_HOVER if state.begins_with("hover") else UiTokens.DISABLED_FILL if state == "disabled" else UiTokens.CREAM
		queue_button.add_theme_stylebox_override(state, ThemeRules.padded(ThemeRules.rounded(fill, 16), 20.0, 8.0))
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		queue_button.add_theme_color_override(colour, UiTokens.INK)
	queue_button.add_theme_color_override("font_disabled_color", UiTokens.DISABLED_TEXT)
	if config.energy_cost: EnergyChip.on_button(queue_button, 22)
	OfflineHold.hold_online(queue_button)
	_on_tap(queue_button, _queue)
	row.add_child(queue_button)

## Dots: `held` filled of `limit`, as the Your duels chip draws them too.
## The queue dots, drawn smooth by the duels' step dots (one dot per queue, filled for each held).
static func dots(held: int, limit: int, dot: float = 9.0) -> Control:
	var line: Control = StepDots.new()
	line.name = "QueueDots"
	# Round dots: never stretch to the row's height.
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.setup(held, limit, dot)
	return line

func _queue() -> void:
	var keys := picked_keys()
	if keys.is_empty() or OfflineHold.held(queue_button) or queue_button.disabled or not config.queue.is_valid(): return
	config.queue.call(keys)

func _refresh() -> void:
	var held := picked_keys().size()
	var open := _keys.size() - _locked.size()
	if _count != null: _count.text = PlayerCopy.QUEUE_PICKED % [held, open]
	for key: String in tiles:
		_style(tiles[key], picked.has(key), _locked.has(key))
		var badge := (tiles[key] as Button).find_child("Badge", true, false) as Control
		if badge != null: badge.visible = _locked.has(key) or picked.has(key)
		var dim := (tiles[key] as Button).find_child("PickedDim", true, false) as Control
		if dim != null: dim.visible = picked.has(key) and not _locked.has(key)
	if queue_button != null:
		OfflineHold.set_enabled(queue_button, held > 0)
		queue_button.text = config.button_text_override if not config.button_text_override.is_empty() else PlayerCopy.QUEUE_BUTTON if config.inline else PlayerCopy.QUEUE_BUTTON_ONE if held == 1 else PlayerCopy.QUEUE_BUTTON_LEVELS % held
		EnergyChip.fade(queue_button, queue_button.disabled)

## The tile's badge: a lock on an ink disc for a locked level, else a mint disc with a crisp
## ink tick and a soft shadow, so it reads on any picture. Pure vector draw calls.
func _draw_badge(badge: Control, locked: bool) -> void:
	var center := badge.size * 0.5
	var radius := clampf(minf(badge.size.x, badge.size.y) * 0.3, 9.0, 17.0)
	if locked:
		var at := Vector2(badge.size.x - radius - 6.0, radius + 6.0)
		badge.draw_circle(at, radius, UiTokens.INK)
		badge.draw_arc(at, radius - 0.5, 0.0, TAU, 32, UiTokens.CREAM, 1.5, true)
		var spot := at - Vector2.ONE * radius * 0.6
		badge.draw_texture_rect(LOCK_ICON, Rect2(spot, Vector2.ONE * radius * 1.2), false, UiTokens.CREAM)
		return
	badge.draw_circle(center + Vector2(0, 1.5), radius + 1.5, Color(0, 0, 0, 0.35))
	badge.draw_circle(center, radius, UiTokens.MINT)
	var u := radius / 12.0
	var tick := PackedVector2Array([center + Vector2(-5.5, 0.5) * u, center + Vector2(-1.5, 4.5) * u, center + Vector2(6, -4.5) * u])
	badge.draw_polyline(tick, UiTokens.INK, maxf(2.0, 2.6 * u), true)

func _style(tile: Button, on: bool, locked: bool) -> void:
	var fill := LOCKED_FILL if locked else TILE_FILL
	var edge := UiTokens.MINT if on else Color("2a4b46") if locked else TILE_EDGE
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var style := ThemeRules.rounded(fill.lightened(0.05) if state.begins_with("hover") and not locked else fill, 12, edge)
		style.set_border_width_all(2 if on else 1)
		tile.add_theme_stylebox_override(state, style)

func _small(node_name: String, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(0, 40)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 17)
	ThemeRules.secondary(button)
	_on_tap(button, action)
	return button

func _label(text: String, size: int, ink: Color, heading: bool = false, wrap: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", SettingsKit.font(600, heading))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", ink)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

## Runs `action` on the press, so a first tap registers, and on a pressed signal nothing pressed
## (a key, Back), never twice for one tap (as the world picker's own taps).
func _on_tap(control: Control, action: Callable) -> void:
	if control is BaseButton:
		var button := control as BaseButton
		var down := [false]
		button.button_down.connect(func() -> void:
			down[0] = true
			action.call())
		button.pressed.connect(func() -> void:
			if down[0]: down[0] = false
			else: action.call())
	else:
		control.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: action.call())
