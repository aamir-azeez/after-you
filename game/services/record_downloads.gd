extends Node
## The records' music is not in the app: each file is fetched from the game's server
## (static assets, backend/public/records) once the player owns or tries the record,
## checked against the table in content/cosmetics/record_files.gd, and kept on the
## phone. One download at a time, never while a turn or a level is on screen, never
## blocking. A file that is missing or wrong on the server is not asked for again by itself
## until the next start; an unreached server or a failed write is tried again later. A tap
## on the record tries again at once either way.
const RecordFiles = preload("res://content/cosmetics/record_files.gd")
const Connectivity = preload("res://services/connectivity.gd")

const ROUTE := "/records/"
const PART := ".part"
## Seconds before a failed download is tried again, and between looks at what is owned.
const RETRY_SECONDS := 60.0
const SCAN_SECONDS := 5.0
## Tries in one launch for a file that keeps arriving short (a full disk, a cut connection).
const MAX_TRIES := 3
const TIMEOUT_SECONDS := 300.0

enum Result { OK, UNREACHED, BAD }
## What ask() answers for a record not on the phone.
enum State { READY, LOADING, OFFLINE }

signal arrived(id: String)
## A download ended without the file (never for one a turn stopped).
signal failed(id: String)

## Tests and captures keep the files elsewhere.
static var dir_override := ""
## The one Main runs, or null (tests of screens alone).
static var current: Node = null

## The server's base URL, "" before it is known.
var base_url := ""
## () -> Array: the ids of the records the player owns.
var owned: Callable
## () -> bool: a turn, level or replay is on screen.
var busy: Callable
## (id, part_path) -> Result, awaited. Tests replace it.
var transport: Callable = _transport

var _queue: Array[String] = []
var _active := ""
var _request: HTTPRequest
## A folder that stands in for the server, "" for the server itself.
var _local := ""
var _tries: Dictionary = {}
var _given_up: Dictionary = {}
var _retry_in := 0.0
var _scan_in := 0.0

# The files on the phone ------------------------------------------------------

## iOS backs up user://, so there the records live in its caches. Android's backup
## agent copies only the files its plan names, which never include these.
static func dir() -> String:
	if not dir_override.is_empty(): return dir_override
	return OS.get_cache_dir().path_join("records") if OS.has_feature("ios") else "user://records"

## The file of record `id` on the phone (there or not), "" for no record.
static func path(id: String) -> String:
	return dir().path_join(str(RecordFiles.FILES[id].file)) if RecordFiles.FILES.has(id) else ""

static func is_path(file: String) -> bool:
	return file.get_base_dir() == dir()

## Whether record `id` is on the phone, whole (its hash was checked as it landed).
static func ready(id: String) -> bool:
	var file := FileAccess.open(path(id), FileAccess.READ) if RecordFiles.FILES.has(id) else null
	return file != null and file.get_length() == int(RecordFiles.FILES[id].bytes)

static var _stream_path := ""
static var _stream: AudioStream

## The record's music from its file, or null while it is not there. The last one stays loaded.
static func stream(file: String) -> AudioStream:
	if file == _stream_path and _stream != null: return _stream
	if not FileAccess.file_exists(file): return null
	var loaded := AudioStreamOggVorbis.load_from_file(file)
	if loaded == null: return null
	_stream_path = file
	_stream = loaded
	return loaded

# Fetching --------------------------------------------------------------------

func _enter_tree() -> void:
	current = self

func _exit_tree() -> void:
	if current == self: current = null

func _ready() -> void:
	_local = _local_folder()
	_sweep()
	Connectivity.shared().changed.connect(_connectivity_changed)

## Asks for record `id` (tried or just chosen) ahead of the others, and says where it stands.
func ask(id: String) -> State:
	if ready(id): return State.READY
	_given_up.erase(id)
	_tries.erase(id)
	if _local.is_empty() and not Connectivity.shared().online():
		Connectivity.shared().check_now()
		_want(id, true)
		return State.OFFLINE
	_retry_in = 0.0
	_want(id, true)
	_pump()
	return State.LOADING

func _want(id: String, first: bool = false) -> void:
	if id == _active or ready(id) or _given_up.has(id) or not RecordFiles.FILES.has(id): return
	if first: _queue.erase(id)
	elif id in _queue: return
	if first: _queue.push_front(id)
	else: _queue.append(id)

func _process(delta: float) -> void:
	_retry_in -= delta
	_scan_in -= delta
	if _scan_in <= 0.0:
		_scan_in = SCAN_SECONDS
		scan()
	_pump()

## Queues every owned record that is not on the phone.
func scan() -> void:
	if not owned.is_valid(): return
	for id: Variant in owned.call(): _want(str(id))

func _connectivity_changed(online: bool) -> void:
	if online: _retry_in = 0.0

func _is_busy() -> bool:
	return busy.is_valid() and bool(busy.call())

func _pump() -> void:
	if _is_busy():
		# A turn started: the download stops and waits its place.
		if _request != null:
			_request.cancel_request()
			_request.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED, 0, PackedStringArray(), PackedByteArray())
		return
	if not _active.is_empty() or _queue.is_empty() or _retry_in > 0.0: return
	if _local.is_empty() and (base_url.is_empty() or not Connectivity.shared().online()): return
	_fetch(_queue.pop_front())

func _fetch(id: String) -> void:
	_active = id
	var target := path(id)
	var part := target + PART
	DirAccess.make_dir_recursive_absolute(dir())
	DirAccess.remove_absolute(part)
	var result: Result = await transport.call(id, part)
	_active = ""
	if result == Result.OK and _checks_out(id, part) and DirAccess.rename_absolute(part, target) == OK:
		arrived.emit(id)
		return
	# The right size and the wrong bytes: the server's file is wrong.
	var wrong := FileAccess.get_file_as_bytes(part).size() == int(RecordFiles.FILES[id].bytes) and not _checks_out(id, part)
	DirAccess.remove_absolute(part)
	if _is_busy():
		_want(id, true)
		return
	failed.emit(id)
	if result == Result.BAD or (result == Result.OK and wrong):
		_given_up[id] = true
		return
	if result == Result.OK:
		_tries[id] = int(_tries.get(id, 0)) + 1
		if int(_tries[id]) >= MAX_TRIES:
			_given_up[id] = true
			return
	_retry_in = RETRY_SECONDS
	_want(id)

func _checks_out(id: String, part: String) -> bool:
	var file := FileAccess.open(part, FileAccess.READ)
	if file == null or file.get_length() != int(RecordFiles.FILES[id].bytes): return false
	file.close()
	return FileAccess.get_sha256(part) == str(RecordFiles.FILES[id].sha256)

func _transport(id: String, part: String) -> Result:
	var name := str(RecordFiles.FILES[id].file)
	if not _local.is_empty():
		var source := _local.path_join(name)
		if not FileAccess.file_exists(source): return Result.BAD
		return Result.OK if DirAccess.copy_absolute(source, part) == OK else Result.UNREACHED
	var request := HTTPRequest.new()
	request.download_file = part
	request.body_size_limit = int(RecordFiles.FILES[id].bytes)
	request.timeout = TIMEOUT_SECONDS
	request.use_threads = true
	add_child(request)
	var response: Array = []
	if request.request(base_url + ROUTE + name) == OK:
		_request = request
		response = await request.request_completed
	_request = null
	request.queue_free()
	if response.is_empty(): return Result.UNREACHED
	if int(response[0]) == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED: return Result.BAD
	if int(response[0]) != HTTPRequest.RESULT_SUCCESS: return Result.UNREACHED
	var status := int(response[1])
	if status == 200: return Result.OK
	return Result.UNREACHED if status == 429 or status >= 500 else Result.BAD

## The editor (tests, the Windows test build) takes the files from disk: the repo's
## own, or a "records-source" folder beside the executable.
static func _local_folder() -> String:
	if not OS.has_feature("editor"): return ""
	for folder: String in [OS.get_executable_path().get_base_dir().path_join("records-source"), ProjectSettings.globalize_path("res://").path_join("../backend/public/records").simplify_path()]:
		if DirAccess.dir_exists_absolute(folder): return folder
	return ""

## Drops half downloads and files an older table named.
func _sweep() -> void:
	if not DirAccess.dir_exists_absolute(dir()) or not dir_override.is_empty(): return
	var named: Array = RecordFiles.FILES.values().map(func(row: Dictionary) -> String: return str(row.file))
	for file: String in DirAccess.get_files_at(dir()):
		if not file in named: DirAccess.remove_absolute(dir().path_join(file))
