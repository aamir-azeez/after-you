extends Node
## Music files that are not in the app: fetched from the game's server, checked by size
## and SHA-256, and kept on the phone. Its users name each file (register); the records
## are one (services/record_downloads.gd), the Full Journey levels' music another
## (services/level_music.gd). One download at a time, never blocking, and never while a turn
## or a level is on screen, except a file registered `during_play`: it is checked and opened
## on a worker thread, so none of that lands on a frame. The app's node sits under the root
## and outlives Main, so a download carries on into a level (shared()). A file that is missing or wrong on the server is
## not asked for again by itself until the next start; an unreached server or a failed
## write is tried again later. Everything is tried again at once when back online. A tap
## (opening a level is one) tries again either way.
const Connectivity = preload("res://services/connectivity.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")

const PART := ".part"
## Seconds before a failed download is tried again, and between looks at what is wanted.
const RETRY_SECONDS := 60.0
const SCAN_SECONDS := 5.0
## Tries in one launch for a file that keeps arriving broken (a full disk, a cut connection).
const MAX_TRIES := 3
const TIMEOUT_SECONDS := 300.0

enum Result { OK, UNREACHED, BAD }
## What ask() answers.
enum State { READY, LOADING, OFFLINE }

## A fetch began, the first or a later try.
signal started(id: String)
signal arrived(id: String)
## A download ended without the file (never for one a turn stopped).
signal failed(id: String)
## A tap asks for these: a failure of theirs is worth telling again.
signal asked(ids: Array)

## The one Main runs, or null (tests of screens alone).
static var current: Node = null

## The server's base URL, "" before it is known.
var base_url := ""
## () -> bool: a turn, level or replay is on screen.
var busy: Callable
## Each () -> Array answers the ids to have on the phone now.
var wanted: Array[Callable] = []
## (id, part_path) -> Result, awaited. Tests replace it.
var transport: Callable = _transport

## id -> {route, bytes, sha256, path, source, during_play, warm}.
var _files: Dictionary = {}
## The ids progress() found on the phone.
var _here: Dictionary = {}
var _queue: Array[String] = []
var _active := ""
var _task := -1
var _request: HTTPRequest
## By the file's path, for the whole launch: Main, and this with it, is made again after every level.
static var _tries: Dictionary = {}
static var _given_up: Dictionary = {}
var _retry_in := 0.0
var _scan_in := 0.0

## `busy` once Main has given way to a level screen.
static func in_level() -> bool:
	return true

## The one the app keeps, under the root (made on first use).
static func shared(tree: SceneTree) -> Node:
	if is_instance_valid(current) and current.get_parent() in [null, tree.root]: return current
	var made: Node = LazyScripts.fetch("res://services/file_downloads.gd").new()
	made.name = "FileDownloads"
	current = made
	LazyScripts.add_later(tree.root, made)
	return made

## Where a kind of downloaded file is kept. iOS backs up user://, so there it is the app's
## caches. Android's backup agent copies only the files its plan names, never these.
static func keep_dir(folder: String) -> String:
	return OS.get_cache_dir().path_join(folder) if OS.has_feature("ios") else "user://".path_join(folder)

## The editor (tests, the Windows test build) takes the files from disk: a "<beside>"
## folder beside the executable, or the repo's own backend/public/<folder>.
static func local_folder(folder: String, beside: String) -> String:
	if not OS.has_feature("editor"): return ""
	for path: String in [OS.get_executable_path().get_base_dir().path_join(beside), ProjectSettings.globalize_path("res://").path_join("../backend/public").path_join(folder).simplify_path()]:
		if DirAccess.dir_exists_absolute(path): return path
	return ""

## The music in a downloaded file, or null. One whose bytes are no longer the ones that
## landed is removed, so it counts as missing and is asked for again.
static func open_music(file: String, sha256: String) -> AudioStream:
	if not FileAccess.file_exists(file): return null
	if FileAccess.get_sha256(file) == sha256: return AudioStreamOggVorbis.load_from_file(file)
	DirAccess.remove_absolute(file)
	return null

## Names a file: `route` on the server ("/records/x.ogg"), where it lands, and a file on this
## disk that stands in for the server ("" for the server; the editor's and the test build's).
## `during_play` files also come down while a level is on screen; `warm` (path) then opens
## the landed file on the worker thread, before arrived.
func register(id: String, route: String, bytes: int, sha256: String, path: String, source: String = "", during_play: bool = false, warm: Callable = Callable()) -> void:
	_here.erase(id)
	_files[id] = {"route": route, "bytes": bytes, "sha256": sha256, "path": path, "source": source, "during_play": during_play, "warm": warm}

func knows(id: String) -> bool:
	return _files.has(id)

## On the phone, whole (its hash was checked as it landed).
func has_file(id: String) -> bool:
	var file := FileAccess.open(str(_files[id].path), FileAccess.READ) if _files.has(id) else null
	return file != null and file.get_length() == int(_files[id].bytes)

## Whether `id` is downloading or waiting its turn.
func coming(id: String) -> bool:
	return id == _active or id in _queue

## Whether one of `ids` is downloading or in line, and not sitting out the pause before a retry.
func downloading(ids: Array) -> bool:
	return ids.any(func(id: String) -> bool: return id == _active or (_retry_in <= 0.0 and id in _queue and (not _needs_server(id) or Connectivity.shared().online() or _asks_itself())))

## 0 to 1 of the fetch under way if it is `id`'s, else 0. Touches no file.
func received(id: String) -> float:
	if id != _active or _request == null: return 0.0
	return clampf(float(_request.get_downloaded_bytes()) / float(_files[id].bytes), 0.0, 1.0)

## 0 to 1: how much of `id` is here.
## Drawn every frame, so it never opens a file it knows about: one still coming, given up or landed.
func progress(id: String) -> float:
	if id == _active: return received(id)
	if coming(id) or not _files.has(id) or _given_up.has(str(_files[id].path)): return 0.0
	if not _here.has(id) and has_file(id): _here[id] = true
	return 1.0 if _here.has(id) else 0.0

func _enter_tree() -> void:
	current = self

func _exit_tree() -> void:
	if current == self: current = null
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1

func _ready() -> void:
	Connectivity.shared().changed.connect(_connectivity_changed)

## Asks for a registered file (just tapped) ahead of the others, and says where it stands:
## OFFLINE only when no try starts, so LOADING ends with arrived or failed.
func ask(id: String) -> State:
	return ask_all([id])

## The same for several, in their order, the first starting first. Without `ahead` they
## keep their place behind what is already queued.
func ask_all(ids: Array, ahead: bool = true) -> State:
	var lacking := ids.filter(func(id: String) -> bool: return not has_file(id))
	if lacking.is_empty(): return State.READY
	asked.emit(lacking)
	var offline := false
	for id: String in lacking:
		var path := str(_files[id].path)
		_given_up.erase(path)
		_tries.erase(path)
		if _needs_server(id) and not Connectivity.shared().online(): offline = true
	if ahead: lacking.reverse()
	for id: String in lacking: want(id, ahead)
	if offline: Connectivity.shared().check_now()
	if offline and not _asks_itself(): return State.OFFLINE
	_retry_in = 0.0
	_pump()
	return State.LOADING

## Queues a registered file that is not on the phone.
func want(id: String, first: bool = false) -> void:
	if not _files.has(id) or id == _active or has_file(id) or _given_up.has(str(_files[id].path)): return
	if first: _queue.erase(id)
	elif id in _queue: return
	if first: _queue.push_front(id)
	else: _queue.append(id)

func _needs_server(id: String) -> bool:
	return str(_files[id].source).is_empty()

func _process(delta: float) -> void:
	_retry_in -= delta
	_scan_in -= delta
	if _scan_in <= 0.0:
		_scan_in = SCAN_SECONDS
		scan()
	_pump()

## Queues everything its users want now.
func scan() -> void:
	for list: Callable in wanted:
		if list.is_valid():
			for id: Variant in list.call(): want(str(id))

func _connectivity_changed(online: bool) -> void:
	if not online: return
	_given_up.clear()
	_tries.clear()
	_retry_in = 0.0
	scan()

## A level has taken Main's place, and Main's probe with it: nothing else would notice the
## server is back, so while offline the download itself asks, at the retry pace.
func _asks_itself() -> bool:
	return _is_busy() and not Connectivity.shared().probe.is_valid()

func _is_busy() -> bool:
	return busy.is_valid() and bool(busy.call())

## A level is on screen and `id` waits for it to go.
func _blocked(id: String) -> bool:
	return _is_busy() and not bool(_files[id].during_play)

func _pump() -> void:
	# A turn started: the download stops and waits its place.
	if _request != null and _blocked(_active):
		_request.cancel_request()
		_request.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED, 0, PackedStringArray(), PackedByteArray())
		return
	# Made during boot and added a frame later (shared): a request can only run in the tree,
	# and _process starts it there.
	if not is_inside_tree() or not _active.is_empty() or _queue.is_empty() or _retry_in > 0.0: return
	for id: String in _queue:
		if _blocked(id): continue
		if _needs_server(id) and (base_url.is_empty() or not (Connectivity.shared().online() or _asks_itself())): return
		_queue.erase(id)
		_fetch(id)
		return

func _fetch(id: String) -> void:
	_active = id
	var target := str(_files[id].path)
	var part := target + PART
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	DirAccess.remove_absolute(part)
	started.emit(id)
	var result: Result = await transport.call(id, part)
	var landed := false
	if result == Result.OK: landed = await _land(id, part, target)
	_active = ""
	if landed:
		arrived.emit(id)
		return
	var length := FileAccess.get_file_as_bytes(part).size()
	# The right size and the wrong bytes: the server's file is wrong.
	var wrong := length == int(_files[id].bytes) and not _checks_out(_files[id], part)
	DirAccess.remove_absolute(part)
	if _blocked(id):
		want(id, true)
		return
	if result == Result.BAD or (result == Result.OK and wrong):
		_given_up[target] = true
	# Bytes that came and could not be kept cost data each time: only a few tries.
	elif result == Result.OK or length > 0:
		_tries[target] = int(_tries.get(target, 0)) + 1
		if int(_tries[target]) >= MAX_TRIES: _given_up[target] = true
	if not _given_up.has(target):
		_retry_in = RETRY_SECONDS
		want(id)
	failed.emit(id)

## Checks the part and puts it in place; a during_play file does both, and opens it, off the frame.
func _land(id: String, part: String, target: String) -> bool:
	# The worker gets the row itself: register() writes _files while it runs.
	var row: Dictionary = _files[id]
	if not bool(row.during_play): return _checks_out(row, part) and DirAccess.rename_absolute(part, target) == OK
	var done: Array = [false]
	var warm: Callable = row.warm
	_task = WorkerThreadPool.add_task(func() -> void:
		done[0] = _checks_out(row, part) and DirAccess.rename_absolute(part, target) == OK
		if done[0] and warm.is_valid(): warm.call(target))
	while _task >= 0 and not WorkerThreadPool.is_task_completed(_task):
		await get_tree().process_frame
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	return done[0]

func _checks_out(row: Dictionary, part: String) -> bool:
	var file := FileAccess.open(part, FileAccess.READ)
	if file == null or file.get_length() != int(row.bytes): return false
	file.close()
	return FileAccess.get_sha256(part) == str(row.sha256)

func _transport(id: String, part: String) -> Result:
	var row: Dictionary = _files[id]
	if not _needs_server(id):
		if not FileAccess.file_exists(str(row.source)): return Result.BAD
		return Result.OK if DirAccess.copy_absolute(str(row.source), part) == OK else Result.UNREACHED
	var request := HTTPRequest.new()
	request.download_file = part
	request.body_size_limit = int(row.bytes)
	request.timeout = TIMEOUT_SECONDS
	# No thread: a threaded request blocks in its read, and stopping it (a turn, the
	# screen going) would freeze the game until the server sent more.
	request.use_threads = false
	add_child(request)
	var response: Array = []
	if request.request(base_url + str(row.route)) == OK:
		_request = request
		response = await request.request_completed
	_request = null
	request.queue_free()
	if response.is_empty(): return Result.UNREACHED
	Connectivity.shared().note_response(response)
	if int(response[0]) == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED: return Result.BAD
	if int(response[0]) != HTTPRequest.RESULT_SUCCESS: return Result.UNREACHED
	var status := int(response[1])
	if status == 200: return Result.OK
	return Result.UNREACHED if status == 429 or status >= 500 else Result.BAD
