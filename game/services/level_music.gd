extends RefCounted
## The music of the Full Journey levels is not in the app: the second user of
## services/file_downloads.gd. Which levels those are is the gate every screen reads
## (the chapter registry descriptor's "premium"); which tracks the server has is
## content/level_music_files.gd (backend/public/level-music). All of them come down once
## the player has Full Journey; one level's comes down when that level is on screen
## without it (a friend's room, a replay), and is remembered until it has. They are kept
## from then on, access or not.
## A track keeps its name everywhere; only its loading differs (services/soundscape.gd
## downloaded_track), and while it is not here that level plays no music.
const Files = preload("res://content/level_music_files.gd")
const FileDownloads = preload("res://services/file_downloads.gd")
const Registry = preload("res://services/chapter_registry.gd")
const AtomicFile = preload("res://services/atomic_file.gd")

const ROUTE := "/level-music/"
## Beside a track's file: a level asked for it and it has not landed.
const WANTED := ".want"
## Tests and captures keep the files elsewhere.
static var dir_override := ""
## The last few opened tracks, track -> stream. The download's worker adds to it too.
static var _streams: Dictionary = {}
static var _lock := Mutex.new()
const OPEN_TRACKS := 4

static func dir() -> String:
	return dir_override if not dir_override.is_empty() else FileDownloads.keep_dir("level-music")

static func path(track: String) -> String:
	return dir().path_join(str(Files.FILES[track].file))

## The tracks of a place ("conservatory@2" or its level id) that are downloads, first first.
static func tracks(place: String) -> Array[String]:
	var level := place.get_slice("@", 0)
	var result: Array[String] = []
	for track: String in [level, level + "-2"]:
		if Files.FILES.has(track): result.append(track)
	return result

## Every track Full Journey brings: the levels the gate calls premium.
static func full_journey_tracks() -> Array[String]:
	var result: Array[String] = []
	for key: String in Registry.keys():
		if not bool(Registry.descriptor(key).get("premium", false)): continue
		for track: String in tracks(key):
			if not track in result: result.append(track)
	return result

static func ready(track: String) -> bool:
	var file := FileAccess.open(path(track), FileAccess.READ) if Files.FILES.has(track) else null
	return file != null and file.get_length() == int(Files.FILES[track].bytes)

static func missing(list: Array[String]) -> Array[String]:
	var result: Array[String] = []
	result.assign(list.filter(func(track: String) -> bool: return not ready(track)))
	return result

## The track's music from its file, or null while it is not there.
static func stream(track: String) -> AudioStream:
	if not ready(track): return null
	_lock.lock()
	var known: AudioStream = _streams.get(track)
	_lock.unlock()
	return known if known != null else _open(path(track))

static func _open(file: String) -> AudioStream:
	var track := file.get_file().get_slice(".", 0)
	var loaded := FileDownloads.open_music(file, str(Files.FILES[track].sha256))
	if loaded == null: return null
	_lock.lock()
	_streams[track] = loaded
	while _streams.size() > OPEN_TRACKS: _streams.erase(_streams.keys()[0])
	_lock.unlock()
	return loaded

## A level on screen wanted these: they stay wanted over a restart, until they land.
static func remember(list: Array[String]) -> void:
	DirAccess.make_dir_recursive_absolute(dir())
	for track: String in list: AtomicFile.write_text(path(track) + WANTED, track)

static func remembered() -> Array[String]:
	var result: Array[String] = []
	for track: String in Files.FILES:
		if not FileAccess.file_exists(path(track) + WANTED): continue
		if ready(track): DirAccess.remove_absolute(path(track) + WANTED)
		else: result.append(track)
	return result

## Names every track to `downloads` and keeps all of Full Journey's coming while `access`
## answers true. `source` is a folder that stands in for the server.
static func attach(downloads: Node, access: Callable, source: String = local_folder()) -> void:
	var first: bool = not Files.FILES.keys().any(func(track: String) -> bool: return downloads.knows(track))
	for track: String in Files.FILES:
		var row: Dictionary = Files.FILES[track]
		var name := str(row.file)
		downloads.register(track, ROUTE + name, int(row.bytes), str(row.sha256), path(track), source.path_join(name) if not source.is_empty() else "", true, _open)
	downloads.wanted.append(func() -> Array: return full_journey_tracks() if access.is_valid() and bool(access.call()) else [])
	downloads.wanted.append(remembered)
	if first: _sweep()

static func local_folder() -> String:
	return FileDownloads.local_folder("level-music", "level-music-source")

## Drops half downloads and files an older table named.
static func _sweep() -> void:
	if not dir_override.is_empty() or not DirAccess.dir_exists_absolute(dir()): return
	var named: Array = Files.FILES.values().map(func(row: Dictionary) -> String: return str(row.file))
	for file: String in DirAccess.get_files_at(dir()):
		if not file.trim_suffix(WANTED) in named: DirAccess.remove_absolute(dir().path_join(file))
