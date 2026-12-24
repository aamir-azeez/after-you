extends Node
## Music files that are not in the app: fetched from the game's server, checked by size
## and SHA-256, and kept on the phone. Its users name each file (register); the records
## are one (services/record_downloads.gd). One download at a time, never while a turn or
## a level is on screen, never blocking. A file that is missing or wrong on the server is
## not asked for again by itself until the next start; an unreached server or a failed
## write is tried again later, and at once when back online. A tap tries again either way.
const Connectivity = preload("res://services/connectivity.gd")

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

signal arrived(id: String)
## A download ended without the file (never for one a turn stopped).
signal failed(id: String)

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

## id -> {route, bytes, sha256, path, source}.
var _files: Dictionary = {}
var _queue: Array[String] = []
var _active := ""
var _request: HTTPRequest
## By the file's path, for the whole launch: Main, and this with it, is made again after every level.
static var _tries: Dictionary = {}
static var _given_up: Dictionary = {}
var _retry_in := 0.0
var _scan_in := 0.0

## Names a file: `route` on the server ("/records/x.ogg"), where it lands, and a file on this
## disk that stands in for the server ("" for the server; the editor's and the test build's).
func register(id: String, route: String, bytes: int, sha256: String, path: String, source: String = "") -> void:
	_files[id] = {"route": route, "bytes": bytes, "sha256": sha256, "path": path, "source": source}

## On the phone, whole (its hash was checked as it landed).
func has_file(id: String) -> bool:
	var file := FileAccess.open(str(_files[id].path), FileAccess.READ) if _files.has(id) else null
	return file != null and file.get_length() == int(_files[id].bytes)

## Whether `id` is downloading or waiting its turn.
func coming(id: String) -> bool:
	return id == _active or id in _queue

## 0 to 1: how much of `id` is here.
func progress(id: String) -> float:
	if has_file(id): return 1.0
	if id != _active or _request == null: return 0.0
	return clampf(float(_request.get_downloaded_bytes()) / float(_files[id].bytes), 0.0, 1.0)

func _enter_tree() -> void:
	current = self

func _exit_tree() -> void:
	if current == self: current = null

func _ready() -> void:
	Connectivity.shared().changed.connect(_connectivity_changed)

## Asks for a registered file (just tapped) ahead of the others, and says where it stands.
func ask(id: String) -> State:
	if has_file(id): return State.READY
	var path := str(_files[id].path)
	_given_up.erase(path)
	_tries.erase(path)
	if _needs_server(id) and not Connectivity.shared().online():
		Connectivity.shared().check_now()
		want(id, true)
		return State.OFFLINE
	_retry_in = 0.0
	want(id, true)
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
	if _needs_server(_queue.front()) and (base_url.is_empty() or not Connectivity.shared().online()): return
	_fetch(_queue.pop_front())

func _fetch(id: String) -> void:
	_active = id
	var target := str(_files[id].path)
	var part := target + PART
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	DirAccess.remove_absolute(part)
	var result: Result = await transport.call(id, part)
	_active = ""
	if result == Result.OK and _checks_out(id, part) and DirAccess.rename_absolute(part, target) == OK:
		arrived.emit(id)
		return
	var length := FileAccess.get_file_as_bytes(part).size()
	# The right size and the wrong bytes: the server's file is wrong.
	var wrong := length == int(_files[id].bytes) and not _checks_out(id, part)
	DirAccess.remove_absolute(part)
	if _is_busy():
		want(id, true)
		return
	failed.emit(id)
	if result == Result.BAD or (result == Result.OK and wrong):
		_given_up[target] = true
		return
	# Bytes that came and could not be kept cost data each time: only a few tries.
	if result == Result.OK or length > 0:
		_tries[target] = int(_tries.get(target, 0)) + 1
		if int(_tries[target]) >= MAX_TRIES:
			_given_up[target] = true
			return
	_retry_in = RETRY_SECONDS
	want(id)

func _checks_out(id: String, part: String) -> bool:
	var file := FileAccess.open(part, FileAccess.READ)
	if file == null or file.get_length() != int(_files[id].bytes): return false
	file.close()
	return FileAccess.get_sha256(part) == str(_files[id].sha256)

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
