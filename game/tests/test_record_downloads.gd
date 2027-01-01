extends SceneTree
## The records' music outside the app (services/file_downloads.gd, record_downloads.gd, the table
## content/cosmetics/record_files.gd, backend/public/records): the table matches
## the served files, a download lands only whole and right, one at a time and never
## during a turn, and what a tap on a record that is not there hears.
const RecordDownloads = preload("res://services/record_downloads.gd")
const FileDownloads = preload("res://services/file_downloads.gd")
const DownloadToast = preload("res://presentation/download_toast.gd")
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
	await _asked_before_the_tree()
	await _bad_files()
	await _unreached_and_offline()
	await _turns_and_one_at_a_time()
	await _tried_again_by_itself()
	await _over_http()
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
	_check(Array(DirAccess.get_files_at(served)).all(func(file: String) -> bool: return file in names) and Array(DirAccess.get_directories_at(served.get_base_dir())) == ["level-music", "records"] and DirAccess.get_files_at(served.get_base_dir()).is_empty(), "The served folders hold only music, so no asset can shadow an API path")
	for id: String in RecordFiles.FILES:
		var stream := AudioStreamOggVorbis.load_from_file(served.path_join(str(RecordFiles.FILES[id].file)))
		_check(stream != null and not stream.loop and stream.get_length() > 30.0, "%s loads and does not loop" % id)

func _serve(id: String, part: String) -> int:
	asked.append(id)
	var how: String = says.get(id, "ok")
	if how == "hold":
		await release
		how = "ok"
	if how == "away": return FileDownloads.Result.UNREACHED
	if how == "gone": return FileDownloads.Result.BAD
	var bytes := FileAccess.get_file_as_bytes(served.path_join(str(RecordFiles.FILES[id].file)))
	if how == "short": bytes = bytes.slice(0, bytes.size() / 2)
	if how == "wrong": bytes[bytes.size() / 2] ^= 0xff
	var file := FileAccess.open(part, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	return FileDownloads.Result.OK

func _downloads() -> Node:
	says = {}
	asked = []
	FileDownloads._tries.clear()
	FileDownloads._given_up.clear()
	var node: Node = FileDownloads.new()
	RecordDownloads.attach(node, Callable(), "")
	root.add_child(node)
	node.base_url = "https://records.example.test"
	node.transport = _serve
	return node

func _done(node: Node) -> void:
	node.queue_free()
	await process_frame

func _part(id: String) -> String:
	return RecordDownloads.path(id) + FileDownloads.PART

func _lands_whole() -> void:
	var node := _downloads()
	var arrived: Array = []
	node.arrived.connect(func(id: String) -> void: arrived.append(id))
	# A half download left by a killed app is written over.
	DirAccess.make_dir_recursive_absolute(RecordDownloads.dir())
	var half := FileAccess.open(_part("low_tide"), FileAccess.WRITE)
	half.store_string("half")
	half.close()
	node.wanted.append(func() -> Array: return ["low_tide"])
	node.scan()
	await process_frame
	await process_frame
	_check(node.has_file("low_tide") and node.progress("low_tide") == 1.0 and node.progress("night_porch") == 0.0, "Its progress is told")
	# Drawn every frame: once landed, or while it waits, no file is opened again.
	DirAccess.rename_absolute(RecordDownloads.path("low_tide"), _part("low_tide"))
	_check(not node.has_file("low_tide") and node.progress("low_tide") == 1.0, "A landed file is looked for once, not every frame")
	DirAccess.rename_absolute(_part("low_tide"), RecordDownloads.path("low_tide"))
	_check(RecordDownloads.ready("low_tide") and arrived == ["low_tide"] and not FileAccess.file_exists(_part("low_tide")), "An owned record lands whole")
	_check(RecordDownloads.stream(RecordDownloads.path("low_tide")) != null and node.ask("low_tide") == FileDownloads.State.READY, "It plays from the phone")
	node.scan()
	await process_frame
	_check(asked == ["low_tide"], "A record on the phone is not fetched again")
	await _done(node)

func _bad_files() -> void:
	for how: String in ["gone", "wrong"]:
		var node := _downloads()
		says["night_porch"] = how
		_check(node.ask("night_porch") == FileDownloads.State.LOADING, how + ": a tap online asks for it")
		for i in 4: await process_frame
		node._retry_in = 0.0
		node.scan()
		for i in 4: await process_frame
		_check(asked == ["night_porch"] and not RecordDownloads.ready("night_porch") and not FileAccess.file_exists(_part("night_porch")), how + ": a wrong or missing file is not asked for again by itself")
		var heard: Array = []
		node.failed.connect(func(id: String) -> void: heard.append(id))
		_check(node.ask("night_porch") == FileDownloads.State.LOADING, how + ": a tap tries again")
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
	_check(asked.size() == FileDownloads.MAX_TRIES and not RecordDownloads.ready("night_porch") and not FileAccess.file_exists(_part("night_porch")), "Then it stops trying by itself")
	await _done(node)

func _unreached_and_offline() -> void:
	var node := _downloads()
	says["snow_day"] = "away"
	node.ask("snow_day")
	for i in 3: await process_frame
	_check(asked.size() == 1 and node._retry_in > 0.0 and not RecordDownloads.ready("snow_day"), "No answer: it waits and keeps it queued")
	var state: RefCounted = Connectivity.shared()
	state.force(false)
	_check(node.ask("snow_day") == FileDownloads.State.OFFLINE, "Offline, a tap says so")
	node._retry_in = 0.0
	for i in 3: await process_frame
	_check(asked.size() == 1, "Nothing is asked while offline")
	says["snow_day"] = "ok"
	state.force(true)
	for i in 3: await process_frame
	_check(RecordDownloads.ready("snow_day"), "Back online it comes down")
	await _done(node)

## At boot the node is added a frame after it is made: an ask before that waits for the tree.
func _asked_before_the_tree() -> void:
	var node := _downloads()
	root.remove_child(node)
	node.ask("night_porch")
	# Its bar is asked for then too.
	var bar := DownloadToast.new()
	bar.follow("Downloading", "night_porch", "OK", node)
	_check(asked.is_empty(), "No request starts outside the tree")
	root.add_child(node)
	for i in 30:
		if RecordDownloads.ready("night_porch"): break
		await process_frame
	_check(asked == ["night_porch"] and RecordDownloads.ready("night_porch"), "It starts once in the tree")
	bar.free()
	# The later cases start without it.
	DirAccess.remove_absolute(RecordDownloads.path("night_porch"))
	await _done(node)

func _turns_and_one_at_a_time() -> void:
	var node := _downloads()
	var turn := [true]
	node.busy = func() -> bool: return turn[0]
	node.wanted.append(func() -> Array: return ["stargazing", "little_boat"])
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

## A failure nobody answered: the next start and coming back online try again, and a
## damaged file is replaced.
func _tried_again_by_itself() -> void:
	var owned := func() -> Array: return ["night_porch"]
	DirAccess.remove_absolute(RecordDownloads.path("night_porch"))
	var node := _downloads()
	node.wanted.append(owned)
	says["night_porch"] = "gone"
	node.scan()
	for i in 4: await process_frame
	Connectivity.shared().force(false)
	says = {}
	Connectivity.shared().force(true)
	for i in 4: await process_frame
	_check(asked.size() == 2 and RecordDownloads.ready("night_porch"), "Back online a file given up on is tried again")
	await _done(node)
	DirAccess.remove_absolute(RecordDownloads.path("night_porch"))
	node = _downloads()
	node.wanted.append(owned)
	node.scan()
	for i in 4: await process_frame
	_check(RecordDownloads.ready("night_porch"), "The next start fetches an owned record by itself")
	await _done(node)
	var bytes := FileAccess.get_file_as_bytes(RecordDownloads.path("night_porch"))
	bytes[bytes.size() / 2] ^= 0xff
	var file := FileAccess.open(RecordDownloads.path("night_porch"), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	RecordDownloads._stream_path = ""
	node = _downloads()
	node.wanted.append(owned)
	_check(RecordDownloads.stream(RecordDownloads.path("night_porch")) == null and not RecordDownloads.ready("night_porch"), "A damaged record is removed")
	node.scan()
	for i in 4: await process_frame
	_check(RecordDownloads.stream(RecordDownloads.path("night_porch")) != null, "And fetched again")
	await _done(node)

## The real transport against a server on this machine.
func _over_http() -> void:
	var server := TCPServer.new()
	# Any free port: other checkouts run this suite at the same time.
	_check(server.listen(0, "127.0.0.1") == OK and server.get_local_port() > 0, "A local port")
	var port := server.get_local_port()
	var node := _downloads()
	node.transport = node._transport
	node.base_url = "http://127.0.0.1:%d" % port
	var id := "lantern_walk"
	var bytes := FileAccess.get_file_as_bytes(served.path_join(str(RecordFiles.FILES[id].file)))
	for how: String in ["404 Not Found", "401 Unauthorized", "long", "cut", "turn", "200 OK"]:
		DirAccess.remove_absolute(RecordDownloads.path(id))
		var turn := [false]
		node.busy = func() -> bool: return turn[0]
		var heard: Array = []
		var listen := func(failed_id: String) -> void: heard.append(failed_id)
		node.failed.connect(listen)
		FileDownloads._tries.clear()
		node.ask(id)
		var peer: StreamPeerTCP = null
		var reply := PackedByteArray()
		var sent := 0
		var head := ""
		for i in 1200:
			if node._active.is_empty(): break
			if peer == null and server.is_connection_available(): peer = server.take_connection()
			if peer != null and reply.is_empty():
				peer.poll()
				if peer.get_available_bytes() > 0:
					head += peer.get_utf8_string(peer.get_available_bytes())
				if "\r\n\r\n" in head:
					var status := how if how[0].is_valid_int() else "200 OK"
					var body := bytes
					if status != "200 OK": body = "no".to_utf8_buffer()
					if how == "long": body = bytes + PackedByteArray([1, 2, 3])
					reply = ("HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [status, body.size()]).to_utf8_buffer()
					reply.append_array(body.slice(0, body.size() / 2) if how in ["cut", "turn"] else body)
			if peer != null and not reply.is_empty() and sent < reply.size():
				var put: Array = peer.put_partial_data(reply.slice(sent, sent + 65536))
				sent += int(put[1])
				if put[0] != OK: sent = reply.size()
			elif how == "cut" and peer != null and sent >= reply.size() and sent > 0:
				peer.disconnect_from_host()
			elif how == "turn" and sent >= reply.size() and sent > 0:
				turn[0] = true
			await process_frame
		node.failed.disconnect(listen)
		_check(node._active.is_empty() and head.begins_with("GET /records/%s " % RecordFiles.FILES[id].file) and not FileAccess.file_exists(_part(id)), how + ": the request ends and leaves no half file")
		_check(RecordDownloads.ready(id) == (how == "200 OK"), how + ": only the whole file lands")
		_check(heard == ([] if how in ["200 OK", "turn"] else [id]), how + ": a failure is told, a turn's stop is not")
		if how == "turn": _check(node._queue == [id], "A download a turn stopped waits its place")
		if peer != null: peer.disconnect_from_host()
		node._queue.clear()
		FileDownloads._given_up.clear()
		node._retry_in = 0.0
	server.stop()
	await _done(node)
