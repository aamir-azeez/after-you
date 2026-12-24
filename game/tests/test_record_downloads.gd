extends SceneTree
## The records' music outside the app (services/record_downloads.gd, the table
## content/cosmetics/record_files.gd, backend/public/records): the table matches
## the served files, a download lands only whole and right, one at a time and never
## during a turn, and what a tap on a record that is not there hears.
const RecordDownloads = preload("res://services/record_downloads.gd")
const RecordFiles = preload("res://content/cosmetics/record_files.gd")
const Connectivity = preload("res://services/connectivity.gd")
const Records = preload("res://services/records.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")

var checks := 0
var failures := 0
var served := ""
## What the fake server does for each id: "ok", "short", "wrong", "gone", "away" or "hold".
var says: Dictionary = {}
var asked: Array[String] = []
var held: Array[Signal] = []

signal release

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

func _run() -> void:
	served = ProjectSettings.globalize_path("res://").path_join("../backend/public/records").simplify_path()
	_table()
	RecordDownloads.dir_override = "user://test-records-%s" % Crypto.new().generate_random_bytes(6).hex_encode()
	Connectivity.use_shared(Connectivity.new())
	await _lands_whole()
	await _bad_files()
	await _unreached_and_offline()
	await _turns_and_one_at_a_time()
	Connectivity.use_shared(null)
	for file: String in DirAccess.get_files_at(RecordDownloads.dir()): DirAccess.remove_absolute(RecordDownloads.dir().path_join(file))
	DirAccess.remove_absolute(RecordDownloads.dir())
	print("AFTER YOU RECORD DOWNLOADS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

## Every record has one served file named by its hash, and nothing else is served.
func _table() -> void:
	var ids: Array = Array(Catalog.ids()).filter(Records.is_record)
	_check(ids.size() == RecordFiles.FILES.size() and ids.all(func(id: String) -> bool: return RecordFiles.FILES.has(id)), "Every record has a file in the table")
	for id: String in RecordFiles.FILES:
		var row: Dictionary = RecordFiles.FILES[id]
		var source := served.path_join(str(row.file))
		_check(FileAccess.file_exists(source) and FileAccess.get_sha256(source) == row.sha256 and FileAccess.get_file_as_bytes(source).size() == row.bytes and row.file == "%s.%s.ogg" % [id, str(row.sha256).left(12)], "%s: run scripts/update_records.py" % id)
	var names: Array = RecordFiles.FILES.values().map(func(row: Dictionary) -> String: return row.file)
	_check(Array(DirAccess.get_files_at(served)).all(func(file: String) -> bool: return file in names) and Array(DirAccess.get_directories_at(served.get_base_dir())) == ["records"] and DirAccess.get_files_at(served.get_base_dir()).is_empty(), "The served folder holds only the records, so no asset can shadow an API path")
	for id: String in RecordFiles.FILES:
		var stream := AudioStreamOggVorbis.load_from_file(served.path_join(str(RecordFiles.FILES[id].file)))
		_check(stream != null and not stream.loop and stream.get_length() > 30.0, "%s loads and does not loop" % id)

func _serve(id: String, part: String) -> int:
	asked.append(id)
	var how: String = says.get(id, "ok")
	if how == "hold":
		await release
		how = "ok"
	if how == "away": return RecordDownloads.Result.UNREACHED
	if how == "gone": return RecordDownloads.Result.BAD
	var bytes := FileAccess.get_file_as_bytes(served.path_join(str(RecordFiles.FILES[id].file)))
	if how == "short": bytes = bytes.slice(0, bytes.size() / 2)
	if how == "wrong": bytes[bytes.size() / 2] ^= 0xff
	var file := FileAccess.open(part, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	return RecordDownloads.Result.OK

func _downloads() -> Node:
	says = {}
	asked = []
	var node: Node = RecordDownloads.new()
	root.add_child(node)
	node._local = ""
	node.base_url = "https://records.example.test"
	node.transport = _serve
	return node

func _done(node: Node) -> void:
	node.queue_free()
	await process_frame

func _part(id: String) -> String:
	return RecordDownloads.path(id) + RecordDownloads.PART

func _lands_whole() -> void:
	var node := _downloads()
	var arrived: Array = []
	node.arrived.connect(func(id: String) -> void: arrived.append(id))
	# A half download left by a killed app is written over.
	DirAccess.make_dir_recursive_absolute(RecordDownloads.dir())
	var half := FileAccess.open(_part("low_tide"), FileAccess.WRITE)
	half.store_string("half")
	half.close()
	node.owned = func() -> Array: return ["low_tide"]
	node.scan()
	await process_frame
	await process_frame
	_check(RecordDownloads.ready("low_tide") and arrived == ["low_tide"] and not FileAccess.file_exists(_part("low_tide")), "An owned record lands whole")
	_check(RecordDownloads.stream(RecordDownloads.path("low_tide")) != null and node.ask("low_tide") == RecordDownloads.State.READY, "It plays from the phone")
	node.scan()
	await process_frame
	_check(asked == ["low_tide"], "A record on the phone is not fetched again")
	await _done(node)

func _bad_files() -> void:
	for how: String in ["gone", "wrong"]:
		var node := _downloads()
		says["night_porch"] = how
		_check(node.ask("night_porch") == RecordDownloads.State.LOADING, how + ": a tap online asks for it")
		for i in 4: await process_frame
		node._retry_in = 0.0
		node.scan()
		for i in 4: await process_frame
		_check(asked == ["night_porch"] and not RecordDownloads.ready("night_porch") and not FileAccess.file_exists(_part("night_porch")), how + ": a wrong or missing file is not asked for again by itself")
		var heard: Array = []
		node.failed.connect(func(id: String) -> void: heard.append(id))
		_check(node.ask("night_porch") == RecordDownloads.State.LOADING, how + ": a tap tries again")
		for i in 4: await process_frame
		_check(asked.size() == 2 and heard == ["night_porch"], how + ": at once, once, and the failure is told")
		await _done(node)
	# A file that keeps arriving short (a full disk) is tried a few times, waiting between.
	var node := _downloads()
	says["night_porch"] = "short"
	node.ask("night_porch")
	await process_frame
	await process_frame
	_check(asked.size() == 1 and node._retry_in > 0.0, "A short file waits before another try")
	for i in 6:
		node._retry_in = 0.0
		await process_frame
		await process_frame
	_check(asked.size() == RecordDownloads.MAX_TRIES and not RecordDownloads.ready("night_porch") and not FileAccess.file_exists(_part("night_porch")), "Then it stops trying by itself")
	await _done(node)

func _unreached_and_offline() -> void:
	var node := _downloads()
	says["snow_day"] = "away"
	node.ask("snow_day")
	for i in 3: await process_frame
	_check(asked.size() == 1 and node._retry_in > 0.0 and not RecordDownloads.ready("snow_day"), "No answer: it waits and keeps it queued")
	var state: RefCounted = Connectivity.shared()
	state.force(false)
	_check(node.ask("snow_day") == RecordDownloads.State.OFFLINE, "Offline, a tap says so")
	node._retry_in = 0.0
	for i in 3: await process_frame
	_check(asked.size() == 1, "Nothing is asked while offline")
	says["snow_day"] = "ok"
	state.force(true)
	for i in 3: await process_frame
	_check(RecordDownloads.ready("snow_day"), "Back online it comes down")
	await _done(node)

func _turns_and_one_at_a_time() -> void:
	var node := _downloads()
	var turn := [true]
	node.busy = func() -> bool: return turn[0]
	node.owned = func() -> Array: return ["stargazing", "little_boat"]
	node.scan()
	for i in 3: await process_frame
	_check(asked.is_empty(), "Nothing downloads during a turn")
	says = {"stargazing": "hold", "little_boat": "hold"}
	turn[0] = false
	for i in 3: await process_frame
	_check(asked == ["stargazing"], "Two records come one at a time")
	release.emit()
	for i in 3: await process_frame
	_check(asked == ["stargazing", "little_boat"] and RecordDownloads.ready("stargazing"), "The second follows the first")
	release.emit()
	for i in 3: await process_frame
	_check(RecordDownloads.ready("little_boat"), "Both land")
	await _done(node)
