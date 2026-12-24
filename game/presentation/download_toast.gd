extends CanvasLayer
## The pop-up for a file still on its way (services/file_downloads.gd): a line, a bar with
## the downloader's real progress and a button that puts it away while the download goes on.
## The records use it (presentation/wardrobe_flow.gd) and the levels' music
## (presentation/level_music_notice.gd); any registered file, or a set of them, can.
##
## follow() shows it only if the file is still missing about a second later, at once while
## it is already up. It closes by itself when the file lands or fails, so its user says what
## comes next. It wears the pop-up's card (presentation/toast.gd) and sits in the header row,
## between a page's title and its balances, so it covers nothing on the page and only its
## button takes input. While nothing is known about the size, a light sweeps the bar; with
## Reduce motion the bar waits for the first real progress.
const Toast = preload("res://presentation/toast.gd")
const LoadingBar = preload("res://presentation/replay_loading_bar.gd")
const SafeArea = preload("res://presentation/safe_area.gd")

## A file that lands this soon just arrives, with no pop-up.
const SHOW_AFTER_SECONDS := 1.0
const TOP := 14.0
const MIN_WIDTH := 420.0
const MAX_WIDTH := 720.0
## Room left at the two sides of the header row for the page's title and balances.
const SIDE_ROOM := 640.0
## Room left at the two sides inside an area.
const AREA_ROOM := 48.0
const BUTTON_HEIGHT := 56.0

## The player put the pop-up away; the download goes on.
signal dismissed(id: String)

## () -> void, awaited: the wait before it shows. Tests end it when they like.
var wait: Callable = func() -> void: await get_tree().create_timer(SHOW_AFTER_SECONDS).timeout
## (id) -> float, 0 to 1; "" uses the downloader's own. Captures set it.
var progress_of: Callable
var theme: Theme
## As the pop-up's own (presentation/toast.gd keep_clear): the card sits just below this rect.
var keep_clear: Callable
## () -> Rect2: the part of the screen it centres in and sits at the top of, when not the
## whole safe width (Home: the island beside the menu). An empty rect means the whole.
var area: Callable
var reduced_motion := false
## Built while up.
var card: PanelContainer
var button: Button
var bar: VBoxContainer
var label: Label
var _ids: Array[String] = []
var _downloads: Node
var _turn := 0

func _init() -> void:
	layer = Toast.LAYER - 1

func _ready() -> void:
	SafeArea.watch(self, _place)

## The file it is up or waiting for, "" for none.
func following() -> String:
	return "" if _ids.is_empty() else _ids[0]

## 0 to 1: how much of everything it follows is here, each file counting the same.
func progress() -> float:
	var total := 0.0
	for id: String in _ids:
		if progress_of.is_valid(): total += float(progress_of.call(id))
		elif is_instance_valid(_downloads): total += float(_downloads.progress(id))
	return total / maxi(1, _ids.size())

func _coming() -> bool:
	return is_instance_valid(_downloads) and _ids.any(func(id: String) -> bool: return _downloads.coming(id))

func _all_here() -> bool:
	return is_instance_valid(_downloads) and _ids.all(func(id: String) -> bool: return _downloads.has_file(id))

func showing() -> bool:
	return is_instance_valid(card)

## Follows registered file `id` of `downloads`, which is on its way.
func follow(line: String, id: String, button_text: String, downloads: Node) -> void:
	follow_all(line, [id], button_text, downloads)

## The same for several files: one bar over all of them, up until the last one lands.
func follow_all(line: String, ids: Array, button_text: String, downloads: Node) -> void:
	_turn += 1
	_watch(downloads)
	_ids.assign(ids)
	# It may be over already (a file from this disk answers at once).
	if not _coming():
		close()
		return
	if showing():
		_build(line, button_text)
		return
	var turn := _turn
	await wait.call()
	if turn != _turn or not _coming() or _all_here(): return
	_build(line, button_text)

## Takes it down (or calls off the wait). The download is not touched.
func close() -> void:
	_turn += 1
	_ids.clear()
	if is_instance_valid(card):
		remove_child(card.get_parent())
		card.get_parent().queue_free()
	card = null

func _watch(downloads: Node) -> void:
	if downloads == _downloads: return
	_downloads = downloads
	downloads.arrived.connect(_landed)
	downloads.failed.connect(_failed)

func _landed(id: String) -> void:
	if id in _ids and (_all_here() or not _coming()): close()

## One that does not come ends it: the user says so.
func _failed(id: String) -> void:
	if id in _ids: close()

func _build(line: String, button_text: String) -> void:
	if is_instance_valid(card):
		remove_child(card.get_parent())
		card.get_parent().queue_free()
	var root := Control.new()
	root.name = "DownloadToast"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme
	add_child(root)
	card = PanelContainer.new()
	card.name = "DownloadCard"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := Toast.card_style()
	style.content_margin_left = 20
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", style)
	root.add_child(card)
	# A wrapping line asks for a tall card until it has its width.
	card.minimum_size_changed.connect(_place)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	label = Label.new()
	label.name = "DownloadText"
	label.text = line
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", Toast.FONT_SIZE)
	label.add_theme_color_override("font_color", Toast.INK)
	words.add_child(label)
	bar = LoadingBar.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.reduced_motion = reduced_motion
	words.add_child(bar)
	bar.status.visible = false
	button = Button.new()
	button.name = "DownloadBackground"
	button.text = button_text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(84, BUTTON_HEIGHT)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Toast.outline_button(button)
	button.pressed.connect(_put_away)
	row.add_child(button)
	_update_bar()
	_place()

func _put_away() -> void:
	var id := following()
	close()
	dismissed.emit(id)

func _place() -> void:
	if not is_inside_tree() or not is_instance_valid(card): return
	var safe := SafeArea.rect(get_viewport())
	var side_room := SIDE_ROOM
	var room: Variant = area.call() if area.is_valid() else null
	if room is Rect2 and room.has_area():
		safe = safe.intersection(room)
		side_room = AREA_ROOM
	var width := clampf(safe.size.x - side_room, minf(MIN_WIDTH, safe.size.x), MAX_WIDTH)
	card.size = Vector2(width, 0.0)
	card.position = Vector2(safe.position.x + roundf((safe.size.x - width) * 0.5), safe.position.y + TOP)
	var clear: Variant = keep_clear.call() if keep_clear.is_valid() else null
	if clear is Rect2 and clear.has_area() and card.get_rect().intersects(clear): card.position.y = clear.end.y + Toast.CLEAR_GAP

func _update_bar() -> void:
	if not is_instance_valid(bar): return
	var fraction := progress()
	bar.visible = fraction > 0.0 or not reduced_motion
	bar.follow(fraction)
	bar.status.visible = false

func _process(_delta: float) -> void:
	_update_bar()
	if keep_clear.is_valid() or area.is_valid(): _place()
