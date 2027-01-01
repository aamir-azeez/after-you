extends SceneTree
## The solo finish cards' time (presentation/finish_time_line.gd solo) and the
## phone-only best times behind it (services/solo_bests.gd): the kept turns are
## counted, a stage and the whole chapter and Hard are kept apart, a damaged
## file shows no best, the cards fit on small phones, and no best reaches a
## request body, the cloud save bundle or the backup list.
const RecordedRules = preload("res://tests/recorded_rules.gd")
const Preview = preload("res://relay_preview.gd")
const FinishTimeLine = preload("res://presentation/finish_time_line.gd")
const SoloBests = preload("res://services/solo_bests.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const Journey = preload("res://services/relay_journey.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LocalSave = preload("res://services/local_save.gd")
const HomeKeepsakes = preload("res://services/home_keepsakes.gd")
const Sources = preload("res://services/platform_games/cloud_save_sources.gd")
const State = preload("res://services/platform_games/platform_games_state.gd")
const BackupPlan = preload("res://services/backup_plan.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenClient = preload("res://services/pollen_client.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const PlayerLevel = preload("res://services/player_level.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const Reaper = preload("res://services/worker_reaper.gd")
const ScreenSizes = preload("res://tests/test_screen_sizes.gd")
const LevelAccount = preload("res://presentation/level_account.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const WardrobeClient = preload("res://services/wardrobe_client.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const StampBook = preload("res://services/stamp_book.gd")
const Index = preload("res://content/chapters/index.gd")
const SETTINGS := {"haptics": false, "reduced_motion": true, "assistance": false, "left_handed": false}
const STAGE_ONE := ["relay-a", "relay-b", "relay-c"]
const STAGE_TWO := ["garden-a", "garden-b", "garden-c"]
const SERVER := "https://solo-time.example.test"
const OWNER := "SSSSSSSSSSSSSSSSSSSSSS"

var checks := 0
var failures := 0
var folder := ""

## A journal as the time line reads it: its checkpoint alone.
class Kept extends RefCounted:
	var value: Dictionary
	func _init(checkpoint_value: Dictionary) -> void: value = checkpoint_value
	func checkpoint() -> Dictionary: return value.duplicate(true)

class FakeMain extends Node:
	var saves: RefCounted
	var home_keepsakes: RefCounted
	var mode := "home"
	func _apply_settings() -> void: pass

class Api extends Node:
	var base_url := SERVER

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	folder = "user://test-solo-time-" + Crypto.new().generate_random_bytes(8).hex_encode()
	DirAccess.make_dir_recursive_absolute(folder)
	SoloBests.use_path(folder.path_join("bests.json"))
	Runs.use_path(folder.path_join("runs.json"))
	_bests()
	_damaged()
	_lines()
	await _cards()
	await _stays_here()
	await _opened_as_home()
	SoloBests.use_path(SoloBests.PATH)
	Runs.use_path(Runs.PATH)
	for name: String in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	await process_frame
	await create_timer(0.15).timeout
	print("SOLO FINISH TIME: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _bests() -> void:
	var key := SoloBests.slot("relay-isles@3", 0, false)
	_check(SoloBests.note(key, "first", 900) == 0 and SoloBests.note(key, "first", 900) == 0, "A first finish has no best, however often it is drawn")
	_check(SoloBests.note(key, "faster", 600) == 900 and SoloBests.note(key, "faster", 600) == 900, "A faster run is compared with the best it beat, on a redraw too")
	_check(SoloBests.note(key, "slower", 700) == 600 and SoloBests.note(key, "next", 650) == 600, "A slower run shows the best and leaves it")
	_check(SoloBests.note(SoloBests.slot("relay-isles@3", 1, false), "a", 800) == 0 and SoloBests.note(SoloBests.slot("relay-isles@3", -1, false), "b", 800) == 0 and SoloBests.note(SoloBests.slot("relay-isles@3", 0, true), "c", 800) == 0 and SoloBests.note(SoloBests.slot("relay-isles@4", 0, false), "d", 800) == 0, "Each version, stage, the whole chapter and Hard have their own best")

func _damaged() -> void:
	var path := folder.path_join("bests.json")
	var key := SoloBests.slot("relay-isles@3", 0, false)
	for text: String in ["", "{damaged", "[]", "{\"schema_version\": 9, \"bests\": {}}", "{\"schema_version\": 1, \"bests\": []}",
			JSON.stringify({"schema_version": 1, "bests": {key: "fast"}}),
			JSON.stringify({"schema_version": 1, "bests": {key: {"ticks": -5, "run": "x", "before": 0}}}),
			JSON.stringify({"schema_version": 1, "bests": {key: {"ticks": "12", "run": "x", "before": 0}}}),
			JSON.stringify({"schema_version": 1, "bests": {key: {"ticks": 500, "run": "y", "before": 100}}}),
			JSON.stringify({"schema_version": 1, "bests": {key: {"ticks": 500, "run": "y"}}})]:
		FileAccess.open(path, FileAccess.WRITE).store_string(text)
		_check(SoloBests.note(key, "y", 800) == 0, "A damaged file shows no best: " + text)

## The line itself, on the checkpoint of a real solo journal.
func _lines() -> void:
	DirAccess.remove_absolute(folder.path_join("bests.json"))
	var journey := Journey.new(folder.path_join("line.json"), null, Registry.RELAY)
	journey.load_data()
	for name: String in STAGE_ONE: _check(journey.accept_recording(_fixture(name)), "Accepts " + name)
	var one: Dictionary = journey.checkpoint()
	var stage_ticks := int(Runs.stage_time(one).get("ticks", 0))
	_check(stage_ticks > 0 and FinishTimeLine.solo(journey, Registry.RELAY, false, true) == null, "A kept stage has a time, the unfinished chapter none")
	for name: String in STAGE_TWO: _check(journey.accept_recording(_fixture(name)), "Accepts " + name)
	var whole: Dictionary = journey.checkpoint()
	var ticks := int(Runs.run_time(Registry.RELAY, whole).get("ticks", 0))
	_check(ticks == stage_ticks + int(Runs.stage_time(whole).get("ticks", 0)), "The chapter's time is its kept stages', counted as a room's is")
	_check(_words(FinishTimeLine.solo(Kept.new(whole), Registry.RELAY, false, true)) == [Runs.time_text(ticks)], "A run with catch assistance shows its time alone")
	_check(not FileAccess.file_exists(folder.path_join("bests.json")), "and sets no best")
	var plain: Dictionary = _unassisted(whole)
	_check(_words(FinishTimeLine.solo(Kept.new(plain), Registry.RELAY, false, true)) == [Runs.time_text(ticks)], "A first finish shows the time alone")
	# A turn played again is another run: only the take that was kept counts.
	var faster := _replayed(plain, "faster", -90)
	_check(_words(FinishTimeLine.solo(Kept.new(faster), Registry.RELAY, false, true)) == [Runs.time_text(ticks - 90), PlayerCopy.FINISH_NEW_BEST], "A faster take is a new best")
	var slower := _replayed(plain, "slower", 300)
	_check(_words(FinishTimeLine.solo(Kept.new(slower), Registry.RELAY, false, true)) == [Runs.time_text(ticks + 300), "%s %s" % [PlayerCopy.LEADERBOARD_YOUR_BEST, Runs.time_text(ticks - 90)]], "A slower one shows the best")
	_check(_words(FinishTimeLine.solo(Kept.new(slower), Registry.RELAY, true, true)) == [Runs.time_text(ticks + 300)], "Hard keeps its own best")
	_check(Runs.runs_of(OWNER).is_empty() and not FileAccess.file_exists(folder.path_join("runs.json")), "No solo time joins the room runs")

## The real solo screen: the kept stage's card and the chapter's, on each screen size.
func _cards() -> void:
	DirAccess.remove_absolute(folder.path_join("bests.json"))
	PollenWallet.use_shared(PollenWallet.new(folder.path_join("wallet.json")))
	PollenSurfaces.set_shared_for_tests(true)
	PlayerLevel.shared().note_view(SERVER, OWNER, {"abilities": {"player_level": {"rules": {"max_level": 30.0, "cost": {"base": 100.0, "step": 50.0},
		"xp": {"new_stage": 20.0, "replay": 5.0, "first_of_day": 10.0, "duel": 40.0}, "gates": {}}, "xp": 320.0, "level": 2.0}}})
	PollenWallet.shared().set_enabled(SERVER, OWNER, true)
	var app: Node = load(Registry.solo_scene(Registry.RELAY)).instantiate()
	app.chapter_key = Registry.RELAY
	app.journey = Journey.new(_journal_path(), null, Registry.RELAY)
	app.settings = SETTINGS.duplicate()
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.pollen_scope = func() -> Dictionary: return {"server": SERVER, "owner": OWNER}
	app.solo_finished = func(_level: String, _finish: String, _catches: Variant) -> void: pass
	for name: String in STAGE_ONE: _check(app.journey.accept_recording(_fixture(name)), "Accepts " + name)
	app._show_ready()
	await _settle()
	var stage_text := Runs.time_text(int(Runs.stage_time(app.journey.checkpoint()).ticks))
	_check(_card_words(app) == [PlayerCopy.STAGE_LAST % stage_text], "The kept stage's card shows its time, named: %s" % [_card_words(app)])
	await _fits(app, "stage")
	for name: String in STAGE_TWO: _check(app.journey.accept_recording(_fixture(name)), "Accepts " + name)
	app._show_ready()
	await _settle()
	var ticks := int(Runs.run_time(Registry.RELAY, app.journey.checkpoint()).ticks)
	_check(app.mode == "complete" and _card_words(app) == [Runs.time_text(ticks)], "The chapter's card shows the whole time: %s" % [_card_words(app)])
	_check(app.overlay.find_children("*", "Button", true, false).all(func(button: Button) -> bool: return button.text != PlayerCopy.LEADERBOARDS), "A solo card has no Leaderboards button")
	# The longest words and every pay row: a long time beside a long best, and a first clear's Pollen and XP.
	app.journey._checkpoint = _unassisted(app.journey.checkpoint())
	var level_id := Registry.RELAY.get_slice("@", 0)
	var wallet := PollenWallet.shared()
	wallet.queue_clear(SERVER, OWNER, "level:" + level_id)
	wallet.settle_clear(SERVER, OWNER, "level:" + level_id, {"status": "credited", "level_id": level_id, "receipt": {"schema_version": 1.0, "earned": 300.0, "balance": 300.0, "clears": [], "xp": {"gain": 60.0, "total": 380.0, "level": 3.0}}})
	app._finish_id = ""
	for offset: int in [18000, -ticks + 30]:
		DirAccess.remove_absolute(folder.path_join("bests.json"))
		SoloBests.note(SoloBests.slot(Runs.board_key(Registry.RELAY), -1, false), "earlier", ticks + offset)
		app._show_completed()
		await _settle()
		_check(_card_words(app).size() == 2, "The card compares with the best: %s" % [_card_words(app)])
		await _fits(app, "chapter, best %d" % (ticks + offset))
	app.queue_free()
	await _settle()
	while Reaper.pending_count() > 0: await process_frame
	PollenWallet.use_shared(null)
	PollenSurfaces.set_shared_for_tests(null)

func _fits(app: Node, context: String) -> void:
	for size: Array in ScreenSizes.SIZES:
		root.size = size[1]
		var insets: Vector4 = size[2]
		SafeArea.simulate(Rect2(insets.x, insets.y, size[1].x - insets.x - insets.z, size[1].y - insets.y - insets.w))
		SafeArea.poll(self)
		await _settle()
		app._show_ready()
		for frame in range(4): await process_frame
		var scroll := app.overlay.find_child("RoomActionsScroll", true, false) as ScrollContainer
		var line := app.overlay.find_child("FinishTime", true, false) as Control
		_check(line != null and root.get_visible_rect().encloses(line.get_global_rect()), "The time is on screen at %s: %s" % [size[0], context])
		if scroll != null:
			var bar := scroll.get_v_scroll_bar()
			_check(bar.max_value - bar.page <= 1.0, "The card fits without scrolling at %s (%.0f of %.0f): %s" % [size[0], bar.max_value, bar.page, context])
	root.size = Vector2i(1280, 720)
	SafeArea.simulate(Rect2())
	SafeArea.poll(self)
	await _settle()

## With bests kept, what leaves the phone holds none of them.
func _stays_here() -> void:
	var path := folder.path_join("bests.json")
	DirAccess.remove_absolute(path)
	var journal := _journal_path()
	var kept := Journey.new(journal, null, Registry.RELAY)
	kept.load_data()
	FinishTimeLine.keep_solo(Kept.new(_unassisted(kept.checkpoint())), Registry.RELAY, false, true)
	var bests: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)).bests
	var run := str(bests[SoloBests.slot(Runs.board_key(Registry.RELAY), -1, false)].run)
	_check(run.length() == 64, "A best is kept to look for")
	var marks := [run, "bests.json", "solo-bests"]
	var host := FakeMain.new()
	root.add_child(host)
	host.saves = LocalSave.new(folder.path_join("journey.json"))
	host.saves.load_data()
	host.home_keepsakes = HomeKeepsakes.new(folder.path_join("keepsakes.json"))
	host.home_keepsakes.load_data()
	var sources: RefCounted = Sources.new(host, State.new(folder.path_join("state.json")))
	sources.journal_paths = {journal.get_file(): {"chapter": Registry.RELAY, "path": journal}}
	sources.hard_path = folder.path_join("hard.json")
	var bundle: Dictionary = await sources.collect()
	var saved := JSON.stringify(bundle)
	_check(bundle.get("journals", {}).has(journal.get_file()), "The bundle holds the solo journal")
	_check(marks.all(func(mark: String) -> bool: return not mark in saved), "No solo best is in the cloud save bundle")
	var api := Api.new()
	root.add_child(api)
	var wallet := PollenWallet.new(folder.path_join("sent-wallet.json"))
	wallet.set_enabled(SERVER, OWNER, true)
	var sent: Array = []
	var send := func(_method: int, route: String, body: Dictionary) -> Dictionary:
		sent.append([route, body.duplicate(true)])
		await process_frame
		return {"ok": false, "code": "connection_interrupted"}
	var client: RefCounted = PollenClient.new(api, func() -> Dictionary: return {"server": SERVER, "owner": OWNER}, send, wallet)
	client.note_solo_clear(Registry.RELAY.get_slice("@", 0), "0123456789abcdef")
	for frame in range(10): await process_frame
	var bodies := JSON.stringify(sent)
	_check(not sent.is_empty() and marks.all(func(mark: String) -> bool: return not mark in bodies), "No solo best is in the solo finish's request: " + bodies)
	_check(not BackupPlan.FIXED.has(SoloBests.PATH.get_file()), "and the backup list leaves the file out")
	host.queue_free()
	api.queue_free()
	await _settle()
	while Reaper.pending_count() > 0: await process_frame

## What Main is to a level it is opening: who plays, and the way to the server.
class Opener extends Node:
	var api := RoomsApi.new()
	var identity_data := {}
	var config := {}
	func _names_scope() -> Dictionary: return {"server": SERVER, "owner": OWNER}

## A talk that is still going: what was to follow it has not happened.
class Cleared extends RefCounted:
	func snapshot() -> Dictionary: return {"complete": true}

class HeldTalk extends LevelTalk:
	func stage_over(_stage: String, _then: Callable) -> void: pass

## The level opened the way Home opens it: Main hands over who plays and is gone, so nothing sets the screen's claim or scope.
func _opened_as_home() -> void:
	var path := folder.path_join("home-wallet.json")
	var wallet := PollenWallet.new(path)
	PollenWallet.use_shared(wallet)
	PollenSurfaces.set_shared_for_tests(true)
	wallet.set_enabled(SERVER, OWNER, true)
	wallet.set_solo_repeat(SERVER, OWNER, true)
	# The stamp book is part of the story.
	var story := OS.get_environment(Index.STORY_ENV)
	OS.set_environment(Index.STORY_ENV, "1")
	StampBook.use_path(folder.path_join("stamps.json"))
	StampBook.sync([StampBook.RULE.opens_after])
	var level_id := Registry.RELAY.get_slice("@", 0)
	var sent: Array = []
	var send := func(_method: int, route: String, body: Dictionary) -> Dictionary:
		sent.append([route, body.duplicate(true)])
		await process_frame
		return {"ok": false, "code": "connection_interrupted"}
	var keys: Array = []
	for repeat: bool in [false, true]:
		var home := Opener.new()
		home.api.base_url = SERVER
		home.api.player_id = OWNER
		LevelAccount.hand_over(home)
		home.api.free()
		home.free()
		var app: Node = load(Registry.solo_scene(Registry.RELAY)).instantiate()
		app.chapter_key = Registry.RELAY
		app.journey = Journey.new(folder.path_join("home-%s.json" % repeat), null, Registry.RELAY)
		app.settings = SETTINGS.duplicate()
		root.add_child(app)
		app.set_process(false)
		app.set_physics_process(false)
		# The level's own account, its requests answered here.
		var account: Node = app.player_account()
		account._client = WardrobeClient.new(null, account._names_scope, send, Wardrobe.new(folder.path_join("home-wardrobe.json")), wallet)
		for name: String in STAGE_ONE + STAGE_TWO: _check(app.journey.accept_recording(_fixture(name)), "Accepts " + name)
		if not repeat:
			# The last turn saved, the app killed during the talk that follows it.
			app.level_talk = HeldTalk.new(app)
			app.sim = Cleared.new()
			app._note_own_finish()
			app.review = _fixture(STAGE_TWO[-1])
			app._after_accept()
		else:
			app._begin_completion(false)
			app._show_completed()
		await _settle()
		var key := "solo:%s:%s" % [level_id, app._finish_id]
		keys.append(key)
		var on_disk: Array = PollenWallet.new(path).clear_claims(SERVER, OWNER).map(func(entry: Dictionary) -> String: return entry.key)
		_check(on_disk == keys, "Each finish is kept on the phone, once, under its own id: %s wants %s" % [on_disk, keys])
		if not repeat:
			_check(StampBook.stamp(level_id, true) == StampBook.PICTURE, "Its picture stamp is kept before the talk")
			wallet.mark_cleared(SERVER, OWNER, "level:" + level_id)
		else:
			var waits := app.overlay.find_child("SoloXpWaiting", true, false) as Label
			_check(waits != null and waits.text == "Saved. It counts when you are online.", "The finish card says a repeat waits, and promises no amount a day cap could refuse")
			wallet.settle_clear(SERVER, OWNER, key, {"status": "credited", "level_id": level_id, "finish": app._finish_id, "receipt": {"schema_version": 1.0, "earned": 10.0, "balance": 10.0, "clears": [], "xp": {"gain": 10.0, "total": 400.0, "level": 3.0, "note": "repeat"}}})
			await _settle()
			_check(app.overlay.find_child("XpNote", true, false) != null, "and the repeat's XP with its note")
			keys.erase(key)
		app.queue_free()
		await _settle()
	# Home later: what waits goes as it is, and no first clear is queued beside it.
	sent.clear()
	var api := Api.new()
	root.add_child(api)
	var later: RefCounted = PollenClient.new(api, func() -> Dictionary: return {"server": SERVER, "owner": OWNER}, send, PollenWallet.new(path))
	later.solo_levels = func() -> Array: return [level_id]
	later.flush()
	while later.sending(): await process_frame
	var claims: Array = sent.filter(func(request: Array) -> bool: return request[0] == PollenClient.CLEARS_PATH).map(func(request: Array) -> Array: return request[1].claims)
	_check(claims == [[{"level_id": level_id, "finish": str(keys[0]).get_slice(":", 2)}]], "Home sends the waiting finish and no second first clear: %s" % [claims])
	api.queue_free()
	StampBook.use_path(StampBook.PATH)
	OS.set_environment(Index.STORY_ENV, story)
	PollenWallet.use_shared(null)
	PollenSurfaces.set_shared_for_tests(null)
	await _settle()
	while Reaper.pending_count() > 0: await process_frame

## The relay journal under its own file name, as the cloud bundle knows it.
func _journal_path() -> String:
	return folder.path_join(str(Registry.descriptor(Registry.RELAY).local_path).get_file())

func _fixture(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/relay-isles-v3-" + name + ".json"))

## The checkpoint with catch assistance off on every turn.
func _unassisted(value: Variant) -> Variant:
	if value is Array: return value.map(_unassisted)
	if not value is Dictionary: return value
	var result := {}
	for key: Variant in value: result[key] = false if str(key) == "catch_assistance" else _unassisted(value[key])
	return result

## The same chapter with its last stage's last turn taken again, `ticks` longer.
func _replayed(checkpoint: Dictionary, name: String, ticks: int) -> Dictionary:
	var result := checkpoint.duplicate(true)
	var turns: Array = load("res://core/physical/open_turns.gd").proof_turns(result.proof)
	turns[-1].duration_ticks = int(turns[-1].duration_ticks) + ticks
	turns[-1].recording_hash = name
	return result

func _words(line: Control) -> Array:
	if line == null: return []
	var words := line.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	line.free()
	# The new best's margin under it is the duel result's own words.
	return words.slice(0, 2)

func _card_words(app: Node) -> Array:
	var line: Node = app.overlay.find_child("FinishTime", true, false)
	if line == null: return []
	return line.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text).slice(0, 2)

func _settle() -> void:
	await process_frame
	await process_frame

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)
