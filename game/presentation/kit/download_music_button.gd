extends "res://presentation/kit/tap_button.gd"
## "Download music", for registered files of services/file_downloads.gd that are not on the
## phone: the level lobby's (presentation/room_page_flow.gd) and a Wardrobe record's
## (presentation/wardrobe_page.gd). While they come it is disabled with a loading bar along its
## foot; a failure gives it back. Once they land it can no longer be seen or tapped but keeps
## its place, so nothing beside it moves. It listens to the downloader with its own methods, so
## freeing it lets go.
const FileDownloads = preload("res://services/file_downloads.gd")
const LoadingBar = preload("res://presentation/replay_loading_bar.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

## The last of its files landed.
signal landed

## (ids) -> FileDownloads.State: the screen's own way of asking; unset, the downloader is asked.
var ask: Callable
## (text) -> void: where the offline reason goes; unset when `ask` says it itself.
var say: Callable
var reduced_motion := false
var _downloads: Node
## The followed files still to land, and how many were followed.
var _lacking: Array = []
var _total := 0
var _bar: LoadingBar

func _init(height: float) -> void:
	name = "DownloadMusic"
	text = PlayerCopy.DOWNLOAD_MUSIC
	accessibility_name = PlayerCopy.DOWNLOAD_MUSIC
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size.y = height
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_theme_font_size_override("font_size", 18)
	ControlTheme.secondary(self)
	pressed.connect(_tapped)
	set_process(false)

## Follows the files `ids` of `downloads`; those on the phone already, or never registered, are left out.
func follow(ids: Array, downloads: Node = FileDownloads.current) -> void:
	if is_instance_valid(downloads) and downloads != _downloads:
		_downloads = downloads
		downloads.started.connect(_started)
		downloads.arrived.connect(_arrived)
		downloads.failed.connect(_failed)
	_lacking = ids.filter(func(id: String) -> bool: return is_instance_valid(_downloads) and _downloads.knows(id) and not _downloads.has_file(id))
	_total = _lacking.size()
	_show_there(missing())
	_show_downloading(missing() and _downloads.downloading(_lacking))

## Whether a followed file is still not on the phone.
func missing() -> bool:
	return not _lacking.is_empty()

func downloading() -> bool:
	return is_instance_valid(_bar)

func _show_there(there: bool) -> void:
	modulate.a = 1.0 if there else 0.0
	mouse_filter = Control.MOUSE_FILTER_PASS if there else Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_ALL if there else Control.FOCUS_NONE

func _show_downloading(on: bool) -> void:
	disabled = on or not missing()
	set_process(on)
	if on == downloading(): return
	if not on:
		_bar.queue_free()
		remove_child(_bar)
		_bar = null
		return
	_bar = LoadingBar.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.reduced_motion = reduced_motion
	add_child(_bar)
	_bar.status.visible = false
	_bar.bar.custom_minimum_size.y = 8
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_left = 12
	_bar.offset_right = -12
	_bar.offset_top = -18
	_bar.offset_bottom = -2
	_bar.add_theme_constant_override("separation", 0)
	_follow_bar()

func _follow_bar() -> void:
	var here := float(_total - _lacking.size())
	for id: String in _lacking: here += _downloads.received(id)
	_bar.follow(here / _total)
	_bar.status.visible = false

func _process(_delta: float) -> void:
	# Godot can switch _process on as the button enters the tree, before any bar exists (the set_process(false) in _init does not hold).
	if not downloading():
		set_process(false)
		return
	_follow_bar()

func _tapped() -> void:
	if not missing() or not is_instance_valid(_downloads): return
	# Before the ask: a failure can answer at once.
	_show_downloading(true)
	var state: int = ask.call(_lacking.duplicate()) if ask.is_valid() else _downloads.ask_all(_lacking)
	if state != FileDownloads.State.OFFLINE: return
	_show_downloading(false)
	if say.is_valid(): say.call(PlayerCopy.OFFLINE_NEEDS_CONNECTION)

func _started(id: String) -> void:
	if id in _lacking: _show_downloading(true)

## Any file's failure: one queued behind it may now be sitting out the same pause.
func _failed(_id: String) -> void:
	if missing(): _show_downloading(_downloads.downloading(_lacking))

func _arrived(id: String) -> void:
	if not id in _lacking: return
	_lacking.erase(id)
	if missing(): return
	_show_downloading(false)
	_show_there(false)
	landed.emit()
