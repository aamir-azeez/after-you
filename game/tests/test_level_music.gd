extends SceneTree
## The Full Journey levels' music outside the app (services/level_music.gd, the table
## content/level_music_files.gd, backend/public/level-music, presentation/level_music_notice.gd):
## the table matches the served files and no such track is left in the app; every way of
## getting Full Journey starts all of it; a level opened without it brings only its own;
## a missing track is silence and one notice; free levels never touch the downloader.
const LevelMusic = preload("res://services/level_music.gd")
const Files = preload("res://content/level_music_files.gd")
const Notice = preload("res://presentation/level_music_notice.gd")
const FileDownloads = preload("res://services/file_downloads.gd")
const RecordDownloads = preload("res://services/record_downloads.gd")
const Soundscape = preload("res://services/soundscape.gd")
const Connectivity = preload("res://services/connectivity.gd")
const Registry = preload("res://services/chapter_registry.gd")
const PlatformSupport = preload("res://services/platform_support.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const RoomPageFlow = preload("res://presentation/room_page_flow.gd")
const DownloadMusicButton = preload("res://presentation/kit/download_music_button.gd")
const ChapterControls = preload("res://presentation/chapter_controls.gd")

var checks := 0
var failures := 0
var served := ""
## What the fake server does for each track: "ok", "short", "wrong", "gone", "away" or "hold".
var says: Dictionary = {}
var asked: Array[String] = []
var owned := false

signal release

## A level lobby as far as its "Download music" button reads it.
class Lobby extends Node:
	var chapter_key := ""
	var settings := {}
	var controls: GDScript = ChapterControls
	var said: Array[String] = []
	func _toast(text: String) -> void: said.append(text)
	func _news(text: String) -> void: said.append(text)

## A level screen as far as the notice reads it.
class Screen extends Node:
	var running := false
	var chapter_key := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

func _run() -> void:
	served = ProjectSettings.globalize_path("res://").path_join("../backend/public/level-music").simplify_path()
	var suffix := Crypto.new().generate_random_bytes(6).hex_encode()
	LevelMusic.dir_override = "user://test-level-music-%s" % suffix
	RecordDownloads.dir_override = "user://test-level-records-%s" % suffix
	_table()
	await _ways_in()
	Connectivity.use_shared(Connectivity.new())
	await _all_of_it_then_offline()
	await _guest()
	await _missing_and_failing()
	await _tried_again()
	await _records_told()
	await _after_a_restart()
	await _back_online_and_damaged()
	await _connection_lost_halfway()
	await _during_play()
	await _offline_in_a_level()
	await _lobby_button()
	await _button_in_line()
	await _free_levels()
	Connectivity.use_shared(null)
	_clear()
	DirAccess.remove_absolute(LevelMusic.dir())
	print("AFTER YOU LEVEL MUSIC: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

## The served files, the table and the gate name the same tracks, and the app holds none.
func _table() -> void:
	var gated: Array[String] = LevelMusic.full_journey_tracks()
	var named: Array = Files.FILES.keys()
	named.sort()
	var sorted: Array = gated.duplicate()
	sorted.sort()
	_check(sorted == named and gated.size() == 10, "The table holds exactly the tracks of the levels that need Full Journey: %s" % [sorted])
	_check(Registry.descriptor("turn-of-the-tide@3").premium and "turn-of-the-tide" in gated, "Turn of the Tide is behind Full Journey")
	_check(not "fog-marsh" in gated and FileAccess.file_exists(Soundscape.MUSIC_DIR + "fog-marsh.ogg"), "Fog Marsh, bought with Fruits, keeps its music in the app")
	var total := 0
	for track: String in Files.FILES:
		var row: Dictionary = Files.FILES[track]
		var source := served.path_join(str(row.file))
		total += int(row.bytes)
		_check(FileAccess.file_exists(source) and FileAccess.get_sha256(source) == row.sha256 and FileAccess.get_file_as_bytes(source).size() == row.bytes and row.file == "%s.%s.ogg" % [track, str(row.sha256).left(12)], "%s: run scripts/update_records.py" % track)
		var stream := AudioStreamOggVorbis.load_from_file(source)
		_check(stream != null and not stream.loop and stream.get_length() > 30.0, "%s loads and does not loop" % track)
		var inside := Soundscape.MUSIC_DIR + track + ".ogg"
		_check(not FileAccess.file_exists(inside) and not FileAccess.file_exists(inside + ".import") and not ResourceLoader.exists(inside), "%s is not in the app" % track)
	var names: Array = Files.FILES.values().map(func(row: Dictionary) -> String: return row.file)
	_check(Array(DirAccess.get_files_at(served)).all(func(file: String) -> bool: return file in names or file.begins_with("sleeping-lighthouse")) and total > 15000000, "Nothing else is served there but the music of a level that is gone, for older apps")

func _serve(id: String, part: String) -> int:
	asked.append(id)
	var how: String = says.get(id, "ok")
	if how == "hold":
		await release
		how = says.get(id, "ok")
		if how == "hold": how = "ok"
	if how == "away": return FileDownloads.Result.UNREACHED
	if how == "gone": return FileDownloads.Result.BAD
	var bytes := FileAccess.get_file_as_bytes(served.path_join(str(Files.FILES[id].file)))
	if how == "short": bytes = bytes.slice(0, bytes.size() / 2)
	if how == "wrong": bytes[bytes.size() / 2] ^= 0xff
	var file := FileAccess.open(part, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	return FileDownloads.Result.OK

func _clear() -> void:
	says = {}
	asked = []
	owned = false
	FileDownloads._tries.clear()
	FileDownloads._given_up.clear()
	LevelMusic._streams.clear()
	DirAccess.make_dir_recursive_absolute(LevelMusic.dir())
	for file: String in DirAccess.get_files_at(LevelMusic.dir()): DirAccess.remove_absolute(LevelMusic.dir().path_join(file))

## `fresh` false is the next start of the app: the files on the phone stay.
func _node(fresh: bool = true) -> Node:
	if fresh: _clear()
	else:
		FileDownloads._tries.clear()
		FileDownloads._given_up.clear()
		LevelMusic._streams.clear()
	var node: Node = FileDownloads.new()
	root.add_child(node)
	node.base_url = "https://music.example.test"
	node.transport = _serve
	Notice.attach(node, null, func() -> bool: return owned, "")
	_no_wait()
	return node

## The loading bar comes a frame later here, not a second.
func _no_wait() -> void:
	Notice.current.pop_up.wait = func() -> void: await process_frame

## The line on the loading bar, "" when it is not up.
func _bar() -> String:
	var pop_up: Node = Notice.current.pop_up
	return pop_up.label.text if pop_up.showing() else ""

func _done(node: Node) -> void:
	for i in 4:
		release.emit()
		await process_frame
	node.queue_free()
	await process_frame

## Frames until `test` is true (a landed file is checked on a worker), never for ever.
func _until(test: Callable) -> bool:
	for i in 2000:
		if test.call(): return true
		await process_frame
	return test.call()

func _frames(count: int = 4) -> void:
	for i in count: await process_frame

func _soundscape(place: String) -> Node:
	var probe: Node = Soundscape.new()
	root.add_child(probe)
	probe.configure({})
	if not place.is_empty(): probe.begin_turn(place, "stage")
	return probe

func _toast() -> String:
	var notice: Node = Notice.current
	return notice._own.text if is_instance_valid(notice._own) and notice._own.showing() else ""

func _info(store: String, product: String, mode: String = "google_play") -> Dictionary:
	return {"schema_version": 1, "mode": mode, "entitlements": {"full_journey_play": {"active": true, "store": store, "product_id": product}}}

## Main's own gate: each way the store can say yes brings all of it, and a free player nothing.
func _ways_in() -> void:
	_clear()
	var app: Node = load("res://main.tscn").instantiate()
	root.add_child(app)
	var node: Node = FileDownloads.current
	node.transport = _serve
	await _frames()
	_no_wait()
	app.set_process(false)
	app.config.entitlement_id = "full_journey_play"
	var ways := [
		["a monthly subscription", "google_play", _info("PLAY_STORE", "after_you_full_journey_monthly:monthly")],
		["a yearly subscription", "google_play", _info("PLAY_STORE", "after_you_full_journey_yearly:yearly")],
		["the old one-time purchase restored on a new phone", "google_play", _info("PLAY_STORE", "after_you_full_journey")],
		["an App Store subscription", "app_store", _info("APP_STORE", "after_you_full_journey_monthly_ios", "app_store")],
		["a granted (reviewer) access", "google_play", _info("PROMOTIONAL", "rc_promo")],
	]
	for way: Array in ways:
		await _forget(app, node)
		PlatformSupport.override_platform = PlatformSupport.IOS if way[1] == "app_store" else PlatformSupport.ANDROID
		app.config.purchase_mode = way[1]
		app.purchases._configuration = {"purchase_mode": way[1], "entitlement_id": "full_journey_play"}
		says = {}
		for track: String in Files.FILES: says[track] = "hold"
		node.scan()
		await _frames(2)
		_check(asked.is_empty(), "%s: nothing before the store answers" % way[0])
		app.purchases.customer_info = way[2]
		if way[2].entitlements.full_journey_play.store == "PROMOTIONAL": app.purchases._review_payload = way[2].duplicate(true)
		app._customer_info_changed(way[2])
		await _frames()
		_check(app._full_journey_access() and LevelMusic.full_journey_tracks().all(func(track: String) -> bool: return node.coming(track)) and asked.size() == 1, "%s starts every level's music, one at a time" % way[0])
		_check(_bar() == PlayerCopy.LEVEL_MUSIC_ALL_DOWNLOADING and Notice.current.pop_up._ids.size() == 10, "%s: the player is told, with one bar over all of it" % way[0])
		var card: Rect2 = Notice.current.pop_up.card.get_global_rect()
		var island: Rect2 = app._home_island_area()
		_check(island.position.x >= 480.0 and island.encloses(card) and absf(card.get_center().x - island.get_center().x) <= 1.0, "%s: on Home the bar is centred over the island, clear of the menu: %s in %s" % [way[0], card, island])
	await _forget(app, node)
	PlatformSupport.override_platform = ""
	app.queue_free()
	await _frames(2)
	_check(is_instance_valid(node) and node.is_inside_tree() and node.busy.call(), "The download node outlives Main and counts that as a level on screen")
	node.queue_free()
	await _frames(2)

## Access gone and the queue empty, so the next way starts from nothing.
func _forget(app: Node, node: Node) -> void:
	app.purchases.customer_info = {}
	app.purchases._review_payload = {}
	node._queue.clear()
	for i in 3:
		release.emit()
		await process_frame
	await _until(func() -> bool: return node._active.is_empty())
	node._queue.clear()
	node.scan()
	await _frames(2)
	_clear()
	app.toast.dismiss()

func _all_of_it_then_offline() -> void:
	var node := _node()
	owned = true
	node.scan()
	var all := LevelMusic.full_journey_tracks()
	_check(await _until(func() -> bool: return LevelMusic.missing(all).is_empty()) and asked.size() == 10, "All ten tracks land, each asked once")
	Connectivity.shared().force(false)
	var probe := _soundscape("conservatory@2")
	_check(probe.music_path == Soundscape.MUSIC_DIR + "conservatory.ogg" and probe._music_voice.playing, "Offline, a downloaded track plays")
	_check(probe.music_loader.call(Soundscape.partner_of(probe.music_path)) != null, "Its second track is there for the next turn")
	# Kept when access ends.
	owned = false
	node.scan()
	await _frames()
	_check(LevelMusic.missing(all).is_empty(), "The files stay after Full Journey ends")
	probe.queue_free()
	Connectivity.shared().force(true)
	await _done(node)

func _guest() -> void:
	var node := _node()
	says = {"rolling-home": "hold", "rolling-home-2": "hold"}
	var probe := _soundscape("rolling-home@2")
	await _frames()
	_check(asked == ["rolling-home"] and node.coming("rolling-home-2") and not node.coming("conservatory"), "A friend's room or replay brings that level's two tracks only, the first first")
	_check(probe.music_path.is_empty() and probe.ambience.playing, "Until then the level is quiet of music, with its ambience")
	var pop_up: Node = Notice.current.pop_up
	_check(_bar() == PlayerCopy.LEVEL_MUSIC_DOWNLOADING and pop_up._ids == ["rolling-home", "rolling-home-2"] and pop_up.button.text == PlayerCopy.RECORD_DOWNLOAD_BACKGROUND, "The player is told this level's music is coming")
	says = {"rolling-home-2": "hold"}
	release.emit()
	_check(await _until(func() -> bool: return LevelMusic.ready("rolling-home") and node._active == "rolling-home-2") and pop_up.showing() and is_equal_approx(pop_up.progress(), 0.5), "The bar covers both tracks: half after one")
	pop_up.button.pressed.emit()
	_check(not pop_up.showing() and node.coming("rolling-home-2"), "Putting it away leaves the download going")
	release.emit()
	_check(await _until(func() -> bool: return LevelMusic.ready("rolling-home-2")), "And it lands")
	_check(await _until(func() -> bool: return not probe.music_path.is_empty()) and probe.music_path == Soundscape.MUSIC_DIR + "rolling-home.ogg", "It starts by itself when it lands")
	_check(probe._music_voice.volume_db < Soundscape.MUSIC_DB - 20.0 and probe._music_fade == Soundscape.MUSIC_FADE, "Fading in from silence")
	await _done(node)
	probe.queue_free()

	# The level being opened goes ahead of the rest of Full Journey.
	node = _node()
	for track: String in Files.FILES: says[track] = "hold"
	owned = true
	node.scan()
	await _frames()
	var opened := _soundscape("turn-of-the-tide@3")
	_check(node._queue.slice(0, 2) == ["turn-of-the-tide", "turn-of-the-tide-2"], "The opened level's tracks go first: %s" % [node._queue.slice(0, 3)])
	opened.queue_free()
	node._queue.clear()
	owned = false
	await _done(node)

func _missing_and_failing() -> void:
	for how: String in ["gone", "wrong", "short", "away"]:
		var node := _node()
		says = {"long-way-home": how, "long-way-home-2": how}
		var probe := _soundscape("long-way-home@3")
		_check(await _until(func() -> bool: return _toast() == PlayerCopy.LEVEL_MUSIC_FAILED), how + ": one notice says it did not download")
		_check(not LevelMusic.ready("long-way-home") and not FileAccess.file_exists(LevelMusic.path("long-way-home")) and probe.music_path.is_empty() and probe.music_voices.all(func(voice: AudioStreamPlayer) -> bool: return not voice.playing), how + ": refused, and the level stays silent")
		_check(_bar().is_empty(), how + ": the bar is gone")
		var toast: Node = Notice.current._own
		toast.dismiss()
		for i in 3:
			node._retry_in = 0.0
			await _frames()
		_check(_toast().is_empty() and toast.waiting_lines().is_empty(), how + ": it is not said again for the automatic tries")
		# The button on the notice tries again, and says so again if it fails again.
		var before := asked.size()
		Notice.current._failed("long-way-home")
		_check(not Notice.current._failure_pending, how + ": still told only once")
		# The last automatic try has its answer first: a worker may still be checking it.
		_check(await _until(func() -> bool: return node._active.is_empty()), how + ": the last try is over")
		says = {}
		Notice.current._retry()
		_check(await _until(func() -> bool: return LevelMusic.ready("long-way-home") and not probe.music_path.is_empty()) and asked.size() > before, how + ": one tap tries again and the music comes")
		probe.queue_free()
		await _done(node)

	# Offline: said at once, nothing asked, and coming back online brings it.
	var node := _node()
	Connectivity.shared().force(false)
	var probe := _soundscape("a-house-for-two@2")
	_check(await _until(func() -> bool: return _toast() == PlayerCopy.LEVEL_MUSIC_FAILED) and asked.is_empty(), "Offline, opening the level says it did not download")
	Connectivity.shared().force(true)
	_check(await _until(func() -> bool: return LevelMusic.ready("a-house-for-two") and LevelMusic.ready("a-house-for-two-2")), "Back online it comes down")
	probe.queue_free()
	await _done(node)

## A level screen that asks for its music and hears it did not come; its notice is left alone.
func _fail_to_get(place: String) -> void:
	var probe := _soundscape(place)
	_check(await _until(func() -> bool: return _toast() == PlayerCopy.LEVEL_MUSIC_FAILED), place + ": said it did not download")
	_check(probe.music_path.is_empty(), place + ": silent meanwhile")
	Notice.current._own.dismiss()
	probe.queue_free()
	await _frames()

func _tried_again() -> void:
	var node := _node()
	says = {"long-way-home": "gone", "long-way-home-2": "gone"}
	await _fail_to_get("long-way-home@3")
	var before := asked.size()
	await _fail_to_get("long-way-home@3")
	_check(asked.size() == before + 2, "Opening it again is one more try a track, and a second failure is said again: %s" % [asked])
	says = {}
	var probe := _soundscape("long-way-home@3")
	_check(await _until(func() -> bool: return probe.music_path == Soundscape.MUSIC_DIR + "long-way-home.ogg" and probe._music_voice.playing), "Ignored, left and reopened: it downloads and plays")
	_check(await _until(func() -> bool: return LevelMusic.remembered().is_empty()), "Nothing is left wanted")
	probe.queue_free()
	await _done(node)

## An owned record that fails with the Wardrobe closed is told like level music: once, with Try again.
func _records_told() -> void:
	var node := _node()
	var records: Array = RecordDownloads.RecordFiles.FILES.keys().slice(0, 2)
	RecordDownloads.attach(node, func() -> Array: return records, "")
	var here: Array[String] = [""]
	Notice.current.said = func(id: String) -> bool: return id == here[0]
	says = {records[0]: "away", records[1]: "away"}
	node.scan()
	_check(await _until(func() -> bool: return _toast() == PlayerCopy.LEVEL_MUSIC_FAILED), "A record that did not download is said with no page open")
	var toast: Node = Notice.current._own
	toast.dismiss()
	for i in 4:
		node._retry_in = 0.0
		await _frames()
	_check(asked.size() >= 4 and records.all(func(id: String) -> bool: return id in asked) and _toast().is_empty() and toast.waiting_lines().is_empty(), "Neither its later tries nor the next record's say it again: %s" % [asked])
	# Another file landing does not make an old failure new.
	node.arrived.emit("long-way-home")
	node.failed.emit(records[0])
	await _frames()
	_check(_toast().is_empty(), "A file that lands does not bring an old failure back")
	# The Wardrobe says it itself while the record is picked there: one line, not two; a new tap hears again.
	node._queue.clear()
	here[0] = records[0]
	node.ask(records[0])
	node.failed.emit(records[0])
	await _frames()
	_check(_toast().is_empty() and Notice.current._failure_told, "Said on the open page, it is not said twice")
	here[0] = ""
	node.ask(records[1])
	node.failed.emit(records[1])
	_check(await _until(func() -> bool: return _toast() == PlayerCopy.LEVEL_MUSIC_FAILED), "A new tap that fails is said again")
	# Try again asks for the records too.
	asked = []
	says = {records[0]: "gone", records[1]: "gone"}
	node._active = ""
	node._queue.clear()
	Notice.current._retry()
	_check(await _until(func() -> bool: return records.all(func(id: String) -> bool: return id in asked)), "Try again asks for every record that failed: %s" % [asked])
	Notice.current.said = Callable()
	if is_instance_valid(Notice.current._own): Notice.current._own.dismiss()
	await _done(node)

## A guest's level (no Full Journey) is wanted again at the next start.
func _after_a_restart() -> void:
	var node := _node()
	says = {"rolling-home": "gone", "rolling-home-2": "gone"}
	await _fail_to_get("rolling-home@2")
	await _done(node)
	says = {}
	asked = []
	node = _node(false)
	node.scan()
	_check(await _until(func() -> bool: return LevelMusic.ready("rolling-home") and LevelMusic.ready("rolling-home-2")), "The next start fetches it with no tap")
	var probe := _soundscape("rolling-home@2")
	_check(probe.music_path == Soundscape.MUSIC_DIR + "rolling-home.ogg" and asked == ["rolling-home", "rolling-home-2"], "And the level plays it, asked once: %s" % [asked])
	probe.queue_free()
	await _done(node)

func _back_online_and_damaged() -> void:
	# A file given up on is asked for again when the phone comes back.
	var node := _node()
	says = {"conservatory": "gone", "conservatory-2": "gone"}
	await _fail_to_get("conservatory@2")
	says = {}
	Connectivity.shared().force(false)
	Connectivity.shared().force(true)
	_check(await _until(func() -> bool: return LevelMusic.ready("conservatory") and LevelMusic.ready("conservatory-2")), "Back online it is tried again by itself")
	await _done(node)

	# In a solo level Main and its probe are gone: the download finds the server itself.
	node = _node()
	node.busy = func() -> bool: return true
	Connectivity.shared().force(false)
	says = {"conservatory": "away", "conservatory-2": "away"}
	var probe := _soundscape("conservatory@2")
	_check(await _until(func() -> bool: return _toast() == PlayerCopy.LEVEL_MUSIC_FAILED), "Offline in a level, it is said")
	says = {}
	node._retry_in = 0.0
	_check(await _until(func() -> bool: return not probe.music_path.is_empty()), "Back online mid-level it arrives and plays")
	probe.queue_free()
	await _done(node)
	Connectivity.shared().force(true)

	# The right size and damaged: removed and fetched again, and the level up now plays it.
	node = _node()
	var bytes := FileAccess.get_file_as_bytes(served.path_join(str(Files.FILES["conservatory"].file)))
	bytes[bytes.size() / 2] ^= 0xff
	DirAccess.make_dir_recursive_absolute(LevelMusic.dir())
	var file := FileAccess.open(LevelMusic.path("conservatory"), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	probe = _soundscape("conservatory@2")
	_check(await _until(func() -> bool: return probe.music_path == Soundscape.MUSIC_DIR + "conservatory.ogg") and "conservatory" in asked and FileAccess.get_sha256(LevelMusic.path("conservatory")) == Files.FILES["conservatory"].sha256, "A damaged file is fetched again and plays")
	probe.queue_free()
	await _done(node)

## The real transport against a server on this machine that drops the line halfway.
func _connection_lost_halfway() -> void:
	var server := TCPServer.new()
	var port := 0
	for candidate in range(18990, 19040):
		if server.listen(candidate, "127.0.0.1") == OK:
			port = candidate
			break
	var node := _node()
	node.transport = node._transport
	node.base_url = "http://127.0.0.1:%d" % port
	var id := "long-way-home"
	var bytes := FileAccess.get_file_as_bytes(served.path_join(str(Files.FILES[id].file)))
	for cut: bool in [true, false]:
		node._retry_in = 0.0
		if cut: node.ask(id)
		var peer: StreamPeerTCP = null
		var reply := PackedByteArray()
		var sent := 0
		var head := ""
		for i in 3000:
			if i > 2 and node._active.is_empty(): break
			if peer == null and server.is_connection_available(): peer = server.take_connection()
			if peer != null and reply.is_empty():
				peer.poll()
				if peer.get_available_bytes() > 0: head += peer.get_utf8_string(peer.get_available_bytes())
				if "\r\n\r\n" in head:
					reply = ("HTTP/1.1 200 OK\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % bytes.size()).to_utf8_buffer()
					reply.append_array(bytes.slice(0, bytes.size() / 2) if cut else bytes)
			if peer != null and not reply.is_empty() and sent < reply.size():
				var put: Array = peer.put_partial_data(reply.slice(sent, sent + 65536))
				sent += int(put[1])
				if put[0] != OK: sent = reply.size()
			elif cut and peer != null and sent > 0 and sent >= reply.size(): peer.disconnect_from_host()
			await process_frame
		if peer != null: peer.disconnect_from_host()
		_check(head.begins_with("GET /level-music/%s " % Files.FILES[id].file) and LevelMusic.ready(id) == not cut and not FileAccess.file_exists(LevelMusic.path(id) + FileDownloads.PART), "Lost halfway it keeps nothing; the next try finishes it" if cut else "Back again, it finishes")
		if cut: _check(node.coming(id) and node._retry_in > 0.0, "It waits to be tried again")
	server.stop()
	await _done(node)

## A level's music comes down while its level is up; a record still waits; no notice over a turn.
func _during_play() -> void:
	var node := _node()
	RecordDownloads.attach(node, Callable(), "")
	node.busy = func() -> bool: return true
	var screen := Screen.new()
	root.add_child(screen)
	node.want("low_tide")
	says = {"conservatory": "hold", "conservatory-2": "gone"}
	var probe := _soundscape("conservatory@2")
	_check(await _until(func() -> bool: return _bar() == PlayerCopy.LEVEL_MUSIC_DOWNLOADING), "Before the turn the bar is up")
	screen.running = true
	Notice.playing(screen)
	_check(_bar().is_empty() and node.coming("conservatory-2"), "A turn beginning puts it away and the download goes on")
	says.conservatory = "gone"
	release.emit()
	await _frames(8)
	_check(asked == ["conservatory", "conservatory-2"], "During a turn the level's music is fetched and the record waits: %s" % [asked])
	_check(_toast().is_empty() and _bar().is_empty(), "Nothing shows over a turn")
	screen.running = false
	_check(await _until(func() -> bool: return _toast() == PlayerCopy.LEVEL_MUSIC_FAILED), "It is said once the turn is over")
	says = {}
	screen.running = true
	node.ask("conservatory")
	_check(await _until(func() -> bool: return LevelMusic.ready("conservatory") and not probe.music_path.is_empty()), "Music that lands during a turn fades in there")
	probe.queue_free()
	screen.queue_free()
	node._queue.clear()
	await _done(node)

## Still reading offline in a level, the download finds the server itself: that try shows its
## bar, and only its end may say it failed.
func _offline_in_a_level() -> void:
	var node := _node()
	node.busy = func() -> bool: return true
	Connectivity.shared().force(false)
	says = {"conservatory": "hold"}
	var probe := _soundscape("conservatory@2")
	_check(await _until(func() -> bool: return _bar() == PlayerCopy.LEVEL_MUSIC_DOWNLOADING) and _toast().is_empty(), "Offline in a level, the try under way shows its bar and no failure")
	release.emit()
	_check(await _until(func() -> bool: return LevelMusic.ready("conservatory") and LevelMusic.ready("conservatory-2")) and _toast().is_empty() and not Notice.current._failure_pending, "It arrived, so nothing says it failed")
	Connectivity.shared().force(true)
	probe.queue_free()
	await _done(node)

## "Download music" on a level's lobby.
func _lobby_button() -> void:
	var node := _node()
	var lobby := Lobby.new()
	root.add_child(lobby)
	var page: RefCounted = RoomPageFlow.new(lobby)
	for key: String in Registry.keys():
		if Registry.descriptor(key).premium: continue
		lobby.chapter_key = key
		_check(page.music_button() == null, key + ": music in the app, no button")
	lobby.chapter_key = "conservatory@2"
	says = {"conservatory": "gone", "conservatory-2": "gone"}
	var button: Button = page.music_button()
	lobby.add_child(button)
	_check(button.missing() and not button.disabled and not button.downloading() and button.text == PlayerCopy.DOWNLOAD_MUSIC, "Missing: the button offers it")
	button.pressed.emit()
	_check(await _until(func() -> bool: return _toast() == PlayerCopy.LEVEL_MUSIC_FAILED and node._active.is_empty()) and not button.disabled and not button.downloading() and button.modulate.a == 1.0, "Failed: said, and the button is there again")
	Notice.current._own.dismiss()
	says = {"conservatory": "hold", "conservatory-2": "hold"}
	button.pressed.emit()
	_check(button.disabled and button.downloading() and asked.back() == "conservatory", "A tap starts it at once and the button shows it coming")
	await _frames()
	var size := button.size
	release.emit()
	_check(await _until(func() -> bool: return node._active == "conservatory-2") and button.downloading(), "Still coming for the second track")
	release.emit()
	var landed := await _until(func() -> bool: return LevelMusic.ready("conservatory-2") and not button.missing())
	await _frames()
	_check(landed and button.modulate.a == 0.0 and button.disabled and button.visible and button.size == size, "Landed: gone from sight, its place kept")
	_check(page.music_button() == null, "A lobby opened now has none")
	button.free()

	# Offline it says why, asks nothing and stays.
	node.queue_free()
	await process_frame
	node = _node()
	Connectivity.shared().force(false)
	button = page.music_button()
	lobby.add_child(button)
	button.pressed.emit()
	_check(lobby.said == [PlayerCopy.OFFLINE_NEEDS_CONNECTION] and asked.is_empty() and not button.disabled and _toast().is_empty(), "Offline: the offline reason, once")
	Connectivity.shared().force(true)
	button.free()

	# The lobby goes while the music comes: nothing left holds on to it.
	says = {"conservatory": "hold", "conservatory-2": "hold"}
	button = page.music_button()
	lobby.add_child(button)
	button.pressed.emit()
	_check(button.downloading(), "Coming as the lobby is left")
	lobby.free()
	_check(node.arrived.get_connections().all(func(row: Dictionary) -> bool: return is_instance_valid((row.callable as Callable).get_object())), "Freed with its button, it listens to nothing")
	says = {}
	release.emit()
	_check(await _until(func() -> bool: return LevelMusic.ready("conservatory") and LevelMusic.ready("conservatory-2")), "And the download carries on")
	await _done(node)

## Its file waits behind another whose try is lost: both sit out the pause, so the button comes back to be tapped.
func _button_in_line() -> void:
	var node := _node()
	says = {"conservatory": "hold"}
	node.ask("conservatory")
	var button: Button = DownloadMusicButton.new(48.0)
	root.add_child(button)
	button.follow(["conservatory-2"], node)
	button.pressed.emit()
	_check(button.downloading() and button.disabled and asked == ["conservatory"], "In line behind another download, the button shows it coming")
	says = {"conservatory": "away"}
	release.emit()
	_check(await _until(func() -> bool: return node._active.is_empty()) and not button.downloading() and not button.disabled, "The other one is lost: the button is back")
	button.pressed.emit()
	_check(await _until(func() -> bool: return LevelMusic.ready("conservatory-2")) and asked[1] == "conservatory-2", "And a tap brings its own file at once")
	button.free()
	await _done(node)

func _free_levels() -> void:
	var node := _node()
	owned = false
	for key: String in Registry.keys():
		if Registry.descriptor(key).premium: continue
		var probe := _soundscape(key)
		probe.begin_turn(key, "stage")
		_check(probe.music_path == Soundscape.MUSIC_DIR + key.get_slice("@", 0) + ".ogg", key + " plays from the app")
		probe.queue_free()
	await _frames()
	_check(asked.is_empty() and node._queue.is_empty() and _toast().is_empty(), "Free levels never touch the downloader")
	await _done(node)
