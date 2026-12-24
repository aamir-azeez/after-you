extends Node
## What the player is told while music is a download (services/level_music.gd, and the owned
## records' of services/record_downloads.gd, whose bar the Wardrobe shows): the loading-bar pop-up (presentation/download_toast.gd) over all of it when Full Journey
## arrives, or over a level's own when it opens without it, and one line when it does not
## come, with a button that tries again. It lives under the download node, so it speaks on
## Home and inside a level. Nothing shows while a turn is being played.
const LevelMusic = preload("res://services/level_music.gd")
const FileDownloads = preload("res://services/file_downloads.gd")
const Connectivity = preload("res://services/connectivity.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Toast = preload("res://presentation/toast.gd")
const DownloadToast = preload("res://presentation/download_toast.gd")

static var current: Node = null

## Main's pop-up while Main is up; a level screen gets this node's own.
var toast: Toast
## () -> the player has Full Journey. Main's, so its answer is kept while a level is up.
var access: Callable
## () -> Reduce motion is on; kept the same way.
var reduced: Callable
## () -> Rect2: where the loading bar belongs on the screen up now (Home's island side).
var area: Callable
## (id) -> bool: Main's Wardrobe said itself that record `id`, picked on its open page, did not come.
var said: Callable
## The loading bar, up before play and put away when a turn begins.
var pop_up: DownloadToast

var _own: Toast
var _screen: WeakRef
var _announced := false
var _owned := false
var _still := false
var _failure_pending := false
var _failure_told := false
## The files whose failure was told, or went with one that was: their later tries fail quietly.
var _told: Dictionary = {}
## Files that have failed so far.
var _failures := 0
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
		downloads.asked.connect(notice._asked)
		Connectivity.shared().changed.connect(notice._connectivity_changed)
		notice.pop_up = DownloadToast.new()
		notice.pop_up.theme = _font()
		notice.add_child(notice.pop_up)
		current = notice
	notice.toast = host_toast
	notice.access = full_journey
	LevelMusic.attach(downloads, Callable(notice, "_full_journey"), source)
	return notice

## The Main whose `host_toast` this is leaves, and the notice carries on under the root: it
## lets go of what Main lent it. A lambda can't be asked whether its freed owner is still there.
func main_left(host_toast: Toast) -> void:
	if toast != host_toast: return
	toast = null
	access = Callable()
	reduced = Callable()
	area = Callable()
	said = Callable()
	pop_up.keep_clear = Callable()
	pop_up.area = Callable()

## A screen with a level on it began or ended a turn (its `running`).
static func playing(screen: Node) -> void:
	if is_instance_valid(current): current._playing(screen)

## A level came on screen (services/soundscape.gd): its missing music goes first.
static func level_opened(place: String) -> void:
	if is_instance_valid(current): current._level_opened(place)

## The player's own tap on "Download music" (presentation/kit/download_music_button.gd): the
## same ask as opening the level, and a failure is told again. Offline, the button says why.
static func tapped(tracks: Array) -> FileDownloads.State:
	var list: Array[String] = []
	list.assign(tracks)
	if not is_instance_valid(current): return FileDownloads.current.ask_all(list)
	return current._tapped(list)

func _tapped(tracks: Array[String]) -> FileDownloads.State:
	LevelMusic.remember(tracks)
	_failure_told = false
	_failure_pending = false
	_last = tracks
	var before := _failures
	var state: FileDownloads.State = get_parent().ask_all(tracks)
	if state == FileDownloads.State.LOADING and _failures == before and not _in_turn(): _show_coming(PlayerCopy.LEVEL_MUSIC_DOWNLOADING, tracks)
	return state

## Asked by the downloader's scan: Full Journey's tracks while the player has it, said once.
func _full_journey() -> bool:
	if reduced.is_valid(): _still = bool(reduced.call())
	var owned := _has_full_journey()
	if not owned:
		_announced = false
	elif not _announced and not _in_turn():
		var tracks := LevelMusic.missing(LevelMusic.full_journey_tracks())
		_announced = true
		# Behind whatever is queued: a level on screen keeps its place in front.
		if not tracks.is_empty(): _coming.call_deferred(PlayerCopy.LEVEL_MUSIC_ALL_DOWNLOADING, tracks, false)
	return owned

func _has_full_journey() -> bool:
	if access.is_valid(): _owned = bool(access.call())
	return _owned

func _level_opened(place: String) -> void:
	var tracks := LevelMusic.missing(LevelMusic.tracks(place))
	if tracks.is_empty(): return
	LevelMusic.remember(tracks)
	_failure_pending = false
	_coming(PlayerCopy.LEVEL_MUSIC_DOWNLOADING, tracks)

## Asks for `tracks`, the first one first, and says so or says they cannot come.
func _coming(line: String, tracks: Array[String], ahead: bool = true) -> void:
	if LevelMusic.Files.FILES.has(tracks[0]): _last = tracks
	var before := _failures
	if get_parent().ask_all(tracks, ahead) == FileDownloads.State.OFFLINE: _failed(tracks[0])
	# A refusal can answer at once, before the bar is asked for.
	elif _failures == before and not _in_turn(): _show_coming(line, tracks)

func _show_coming(line: String, tracks: Array[String]) -> void:
	pop_up.reduced_motion = _still
	pop_up.keep_clear = toast.keep_clear if is_instance_valid(toast) else Callable()
	pop_up.area = area
	pop_up.follow_all(line, tracks, PlayerCopy.RECORD_DOWNLOAD_BACKGROUND, get_parent())

func _failed(id: String) -> void:
	_failures += 1
	if LevelMusic.Files.FILES.has(id): pop_up.close()
	if _told.has(id): return
	_told[id] = true
	if _failure_told: return
	if said.is_valid() and bool(said.call(id)): _failure_told = true
	else: _failure_pending = true

func _arrived(id: String) -> void:
	_told.erase(id)
	_failure_told = false
	if _told.is_empty(): _failure_pending = false

## The player asked for these (a tap; opening a level is one): a failure is told again.
func _asked(ids: Array) -> void:
	_failure_told = false
	for id: String in ids: _told.erase(id)

## Back online everything is tried again: one that still fails says so again.
func _connectivity_changed(online: bool) -> void:
	if not online: return
	_failure_told = false
	_told.clear()

func _retry() -> void:
	var records: Array[String] = []
	records.assign(_told.keys().filter(func(id: String) -> bool: return not LevelMusic.Files.FILES.has(id)))
	if not records.is_empty(): _coming(PlayerCopy.RECORDS_DOWNLOADING, records)
	var owned := _has_full_journey()
	var tracks: Array[String] = []
	if owned: tracks = LevelMusic.full_journey_tracks()
	for track: String in LevelMusic.remembered():
		if not track in tracks: tracks.append(track)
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
	if _in_turn(): pop_up.close()

func _screen_node() -> Node:
	return _screen.get_ref() if _screen != null else null

func _in_turn() -> bool:
	var screen := _screen_node()
	return is_instance_valid(screen) and screen.is_inside_tree() and bool(screen.get("running"))

func _popup() -> Toast:
	if is_instance_valid(toast): return toast
	if not is_instance_valid(_own):
		_own = Toast.new()
		_own.theme = _font()
		# On a level it sits in the header row, clear of the turn's buttons.
		_own.in_header = func() -> bool: return true
		# Main's answer, kept from while it was up.
		_own.reduced_motion = func() -> bool: return _still
		add_child(_own)
	return _own

static func _font() -> Theme:
	var font := FontVariation.new()
	font.base_font = preload("res://assets/fonts/nunito.ttf")
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600.0}
	var theme := Theme.new()
	theme.default_font = font
	return theme
