extends Node
## What the player is told while a level's music is a download (services/level_music.gd):
## that all of it is coming when Full Journey arrives, that a level's own is coming when
## it opens without it, and one line when it does not come, with a button that tries
## again. It lives under the download node, so it speaks on Home and inside a level.
## Nothing shows while a turn is being played.
const LevelMusic = preload("res://services/level_music.gd")
const FileDownloads = preload("res://services/file_downloads.gd")
const Connectivity = preload("res://services/connectivity.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Toast = preload("res://presentation/toast.gd")

static var current: Node = null

## Main's pop-up while Main is up; a level screen gets this node's own.
var toast: Toast
## () -> the player has Full Journey.
var access: Callable

var _own: Toast
var _screen: WeakRef
var _announced := false
var _failure_pending := false
var _failure_told := false
## The tracks last asked for, for the button.
var _last: Array[String] = []

static func attach(downloads: Node, host_toast: Toast, full_journey: Callable, source: String = LevelMusic.local_folder()) -> Node:
	var notice: Node = current if is_instance_valid(current) and current.get_parent() == downloads else null
	if notice == null:
		notice = LazyScripts.fetch("res://presentation/level_music_notice.gd").new()
		notice.name = "LevelMusicNotice"
		downloads.add_child(notice)
		downloads.failed.connect(notice._failed)
		downloads.arrived.connect(notice._arrived)
		current = notice
	notice.toast = host_toast
	notice.access = full_journey
	LevelMusic.attach(downloads, Callable(notice, "_full_journey"), source)
	return notice

## A screen with a level on it began or ended a turn (its `running`).
static func playing(screen: Node) -> void:
	if is_instance_valid(current): current._playing(screen)

## A level came on screen (services/soundscape.gd): its missing music goes first.
static func level_opened(place: String) -> void:
	if is_instance_valid(current): current._level_opened(place)

## Asked by the downloader's scan: Full Journey's tracks while the player has it, said once.
func _full_journey() -> bool:
	var owned: bool = access.is_valid() and bool(access.call())
	if not owned:
		_announced = false
	elif not _announced and not _in_turn():
		var tracks := LevelMusic.missing(LevelMusic.full_journey_tracks())
		_announced = true
		# Behind whatever is queued: a level on screen keeps its place in front.
		if not tracks.is_empty(): _coming.call_deferred(PlayerCopy.LEVEL_MUSIC_ALL_DOWNLOADING, tracks, false)
	return owned

func _level_opened(place: String) -> void:
	var tracks := LevelMusic.missing(LevelMusic.tracks(place))
	if tracks.is_empty(): return
	# Opening a level is a tap: a failure there is told again.
	_failure_told = false
	_failure_pending = false
	_coming(PlayerCopy.LEVEL_MUSIC_DOWNLOADING, tracks)

## Asks for `tracks`, the first one first, and says so or says they cannot come.
func _coming(line: String, tracks: Array[String], ahead: bool = true) -> void:
	_last = tracks
	if get_parent().ask_all(tracks, ahead) == FileDownloads.State.OFFLINE: _failed(tracks[0])
	elif not _in_turn(): _show_coming(line, tracks)

func _show_coming(line: String, _tracks: Array[String]) -> void:
	_popup().post(line, Toast.INFO_ICON)

func _failed(id: String) -> void:
	if not LevelMusic.Files.FILES.has(id) or _failure_told: return
	_failure_pending = true

func _arrived(id: String) -> void:
	if not LevelMusic.Files.FILES.has(id): return
	_failure_told = false
	_failure_pending = false

func _retry() -> void:
	_failure_told = false
	var owned: bool = access.is_valid() and bool(access.call())
	var tracks: Array[String] = []
	if owned: tracks = LevelMusic.full_journey_tracks()
	if is_instance_valid(_screen_node()) and "chapter_key" in _screen_node():
		var here := LevelMusic.tracks(str(_screen_node().chapter_key))
		tracks.assign(here + tracks.filter(func(track: String) -> bool: return not track in here))
	if tracks.is_empty(): tracks = _last
	tracks = LevelMusic.missing(tracks)
	if not tracks.is_empty(): _coming(PlayerCopy.LEVEL_MUSIC_ALL_DOWNLOADING if owned else PlayerCopy.LEVEL_MUSIC_DOWNLOADING, tracks)

func _process(_delta: float) -> void:
	if not _failure_pending or _in_turn(): return
	_failure_pending = false
	_failure_told = true
	_popup().post(PlayerCopy.LEVEL_MUSIC_FAILED, Toast.INFO_ICON, PlayerCopy.LEVEL_MUSIC_RETRY, _retry)

func _playing(screen: Node) -> void:
	_screen = weakref(screen)

func _screen_node() -> Node:
	return _screen.get_ref() if _screen != null else null

func _in_turn() -> bool:
	var screen := _screen_node()
	return is_instance_valid(screen) and screen.is_inside_tree() and bool(screen.get("running"))

func _popup() -> Toast:
	if is_instance_valid(toast): return toast
	if not is_instance_valid(_own):
		_own = Toast.new()
		var font := FontVariation.new()
		font.base_font = preload("res://assets/fonts/nunito.ttf")
		font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600.0}
		var theme := Theme.new()
		theme.default_font = font
		_own.theme = theme
		add_child(_own)
	return _own
