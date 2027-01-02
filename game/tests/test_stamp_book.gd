extends SceneTree
## The stamp book: what each level shows (services/stamp_book.gd), its stamps, the open book at the screens it must fit,
## still once painted, its backups, the stamp landing by a finish card, Home's button, the book opened from the real Main
## and left again, a real finish's card solo, on Hard, in a friend (or queue) room and a duel's room, seen there or later,
## and the first talk over the page. A duel's result page is in test_duels_flow.gd.
const StampBook = preload("res://services/stamp_book.gd")
const StampArt = preload("res://presentation/letter/stamp_art.gd")
const StampPage = preload("res://presentation/stamp_book/stamp_page.gd")
const StampLanding = preload("res://presentation/stamp_book/stamp_landing.gd")
const StampScene = preload("res://presentation/stamp_book/stamp_scene.gd")
const CastNames = preload("res://services/cast_names.gd")
const HomeMenu = preload("res://presentation/home_menu.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const TalkScript = preload("res://services/talk_script.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const RecordedRules = preload("res://tests/recorded_rules.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const BackupPlan = preload("res://services/backup_plan.gd")
const Bundle = preload("res://services/platform_games/cloud_save_bundle.gd")
const Main = preload("res://main.gd")
const Storage = preload("res://services/local_save.gd")
const Journey = preload("res://services/relay_journey.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const Preview = preload("res://relay_preview.gd")
const Session = preload("res://services/relay_online_session.gd")
const Online = preload("res://tests/test_relay_online.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const HardMode = preload("res://services/hard_mode.gd")
const HardRun = preload("res://services/hard_run.gd")
const TURNS := ["relay-a", "relay-b", "relay-c", "garden-a", "garden-b", "garden-c"]
const SCREENS := {"phone": Vector2i(1600, 720), "wide": Vector2i(2160, 720), "16:9": Vector2i(1280, 720), "tablet": Vector2i(1280, 880)}

var checks := 0
var failures := 0
var _folder := ""
var _backs := 0

class App extends Main:
	func _tester_checks_enabled() -> bool: return false
	func _tester_active() -> bool: return false

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _run() -> void:
	_folder = "user://stamp-book-test-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(_folder)
	_off()
	OS.set_environment(Index.STORY_ENV, "1")
	_rule()
	_art()
	await _pages()
	_backups()
	await _landing()
	await _home_button()
	await _from_home()
	await _finish_card(false)
	await _finish_card(true)
	for duel: bool in [false, true]:
		for player: String in [Online.HOST, Online.GUEST]: await _room_finish(player, duel)
	await _first_talk()
	OS.set_environment(Index.STORY_ENV, "")
	StampBook.use_path(StampBook.PATH)
	DirAccess.remove_absolute(_folder.path_join("talk"))
	for file: String in DirAccess.get_files_at(_folder): DirAccess.remove_absolute(_folder.path_join(file))
	DirAccess.remove_absolute(_folder)
	print("AFTER YOU STAMP BOOK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _fresh(name: String) -> void:
	StampBook.use_path(_folder.path_join(name + ".json"))

func _off() -> void:
	OS.set_environment(Index.STORY_ENV, "")
	if Index.STORY: return
	_fresh("off")
	StampBook.sync([StampBook.RULE.opens_after])
	StampBook.finished("first-steps@2", true)
	StampBook.waiting("room", "first-steps@2")
	_check(not StampBook.is_open() and not FileAccess.file_exists(_folder.path_join("off.json")), "With the story off nothing shows and nothing is written")

func _rule() -> void:
	var opener: String = StampBook.RULE.opens_after
	_fresh("rule")
	StampBook.finished("first-steps@2", true)
	_check(not StampBook.is_open() and StampBook.stamp("first-steps", true) == StampBook.RING, "A finish before the book is there leaves a plain ring")
	_check(StampBook.stamp("relay-isles", false) == StampBook.EMPTY, "A level not cleared is empty")
	StampBook.finished(opener + "@1", true)
	_check(StampBook.is_open() and StampBook.stamp(opener, true) == StampBook.RING and not StampBook.due(opener + "@1"), "The opening level shows the book and holds a plain ring")
	_check(StampBook.offer() and not StampBook.offer(), "It opens by itself once")
	_check(StampBook.stamp("first-steps", true) == StampBook.RING, "What was cleared earlier keeps its ring")
	StampBook.finished("relay-isles@3", false)
	_check(StampBook.stamp("relay-isles", true) == StampBook.RING, "Only opening a finished level again changes nothing")
	StampBook.finished("first-steps@2", true)
	_check(StampBook.stamp("first-steps", true) == StampBook.PICTURE and StampBook.due("first-steps@2"), "Finishing an old level again gives its picture, still to land")
	for key: String in Registry.keys().filter(Registry.solo_only):
		StampBook.finished(key, true)
		_check(not StampBook.due(key) and key not in Registry.shared_keys(), "%s, played alone only, is not in the book and lands no stamp" % key)
	StampBook.landed("first-steps@2")
	_check(not StampBook.due("first-steps@2"), "It lands once")
	StampBook.finished("first-steps@2", true)
	_check(not StampBook.due("first-steps@2"), "Another finish lands nothing")
	StampBook.finished(opener + "@1", true)
	_check(StampBook.stamp(opener, true) == StampBook.RING, "The opening level never gets a picture")
	for level: String in StampBook.RULE.given:
		StampBook.finished(level + "@3", true)
		_check(StampBook.stamp(level, true) == StampBook.PICTURE and not StampBook.due(level + "@3"), "A stamp marked as given is in the book and lands on no card")
	StampBook.waiting("room-a", "high-and-low@2")
	StampBook.finished("high-and-low@2", false, "room-b")
	_check(StampBook.stamp("high-and-low", false) == StampBook.EMPTY, "Another room's card does not count")
	StampBook.finished("high-and-low@2", false, "room-a")
	_check(StampBook.due("high-and-low@2"), "A room seen unfinished counts when its finish is seen")
	_fresh("synced")
	StampBook.sync(["first-steps"])
	_check(not StampBook.is_open(), "Other clears do not show the book")
	StampBook.sync(["first-steps", opener])
	_check(StampBook.is_open() and StampBook.stamp("first-steps", true) == StampBook.RING, "An existing save opens the book with plain rings")
	var broken := FileAccess.open(_folder.path_join("broken.json"), FileAccess.WRITE)
	broken.store_string("{nonsense")
	broken.close()
	_fresh("broken")
	_check(not StampBook.is_open() and StampBook.stamp("first-steps", false) == StampBook.EMPTY, "A broken file reads as none")

func _art() -> void:
	var rings := {}
	for key: String in Registry.shared_keys():
		var level := key.get_slice("@", 0)
		if level not in StampBook.RULE.ring_always:
			_check(StampArt.has_picture(level), "Every level has its picture stamp: " + level)
			var picture := StampArt.print_texture(level, true, 112.0).get_image()
			_check(picture.get_size() == Vector2i(112, 112) and not picture.get_used_rect().size.x < 60, "The picture stamp draws: " + level)
		var ring := StampArt.print_texture(level, false, 112.0).get_image()
		_check(ring.get_used_rect().size.x >= 60, "The plain ring draws: " + level)
		_check(ring.get_data() == StampArt.print_texture(level, false, 112.0).get_image().get_data(), "A level's ring is the same every time: " + level)
		rings[ring.get_data()] = true
	_check(rings.size() == Registry.shared_keys().size(), "No two levels share a ring")
	var new_level := StampArt.print_texture("a-level-not-made-yet", true, 112.0).get_image()
	_check(new_level.get_used_rect().size.x >= 60, "A level without a picture file has the plain ring")

func _levels(count: int, cleared: int, long: bool = false) -> Array:
	var keys := Registry.shared_keys()
	var result: Array = []
	for index in range(count):
		var key: String = keys[index % keys.size()]
		var level := key.get_slice("@", 0) if index < keys.size() else "more-%d" % index
		result.append({"level": level, "title": "The Very Long Way Round the Sleeping Conservatory" if long else str(Registry.descriptor(key).title), "cleared": index < cleared})
	return result

func _frames(count: int = 3) -> void:
	for index in range(count): await process_frame

func _pages() -> void:
	_fresh("pages")
	StampBook.sync([StampBook.RULE.opens_after])
	for level: String in ["the-falls", "long-way-home"]: StampBook.finished(level + "@1", true)
	var total := Registry.shared_keys().size()
	for screen: String in SCREENS:
		root.size = SCREENS[screen]
		root.content_scale_size = SCREENS[screen]
		for case: Array in [[total, 1, false], [total, total, true], [9, 4, false], [18, 9, true]]:
			var page := StampPage.new(ThemeDB.fallback_font, _levels(case[0], case[1], case[2]), func() -> void: _backs += 1)
			root.add_child(page)
			await _frames()
			var bounds := page.get_global_rect()
			var book: Control = page.find_child("StampBookPages", true, false)
			var names := book.find_children("Name_*", "Label", false, false)
			var what := "%s, %d levels" % [screen, case[0]]
			_check(names.size() == case[0], "Every level is in the book: " + what)
			var title: Control = page.find_child("StampBookTitle", true, false)
			_check(book.global_position.y - title.get_global_rect().end.y < 30.0, "The book sits right under its title: " + what)
			for index in range(names.size()):
				var label: Label = names[index]
				_check(label.get_theme_font_size("font_size") >= StampPage.NAME_SIZE, "A name is large enough to read: " + what)
				_check(bounds.encloses(label.get_global_rect()) and book.get_global_rect().grow(1.0).encloses(label.get_global_rect()), "A name stays in the book: %s, %s" % [what, label.text])
				_check(not label.accessibility_name.is_empty(), "A screen reader has a name to read: " + what)
				for other in range(index + 1, names.size()):
					_check(not label.get_global_rect().grow(-1.0).intersects((names[other] as Label).get_global_rect().grow(-1.0)), "Names do not overlap: %s, %s and %s" % [what, label.text, names[other].text])
			var stamps := book.get_children().filter(func(node: Node) -> bool: return node is TextureRect)
			var expected := names.filter(func(node: Node) -> bool: return node.get_meta(&"stamp") != StampBook.EMPTY).size()
			_check(stamps.size() == expected, "A stamp for every level cleared and no more: " + what)
			var painted: int = page.painted
			await _frames(5)
			_check(page.painted == painted and painted > 0, "Nothing is painted again while nothing changes: " + what)
			var before := _backs
			page.back_button.pressed.emit()
			_check(_backs == before + 1 and page.back_button.accessibility_name == "Back", "The back button leaves: " + what)
			page.free()
	root.size = SCREENS.phone
	root.content_scale_size = SCREENS.phone

## The picture stamps are kept by both backups, and a copy from before they were restores as it did.
func _backups() -> void:
	_fresh("phone")
	StampBook.sync([StampBook.RULE.opens_after])
	StampBook.finished("first-steps@2", true)
	StampBook.finished("relay-isles@3", true)
	StampBook.landed("first-steps@2")
	var held := StampBook.marks()
	_check(held == {"first-steps": true, "relay-isles": false}, "The marks are the picture stamps: %s" % held)
	var root_folder := _folder.path_join("backup")
	DirAccess.make_dir_recursive_absolute(root_folder)
	DirAccess.copy_absolute(StampBook.path(), root_folder.path_join(StampBook.PATH.get_file()))
	_check(BackupPlan.entries(root_folder).any(func(entry: Dictionary) -> bool: return entry.path == StampBook.PATH.get_file()), "The phone's backup lists the stamp book")
	DirAccess.remove_absolute(root_folder.path_join(StampBook.PATH.get_file()))
	DirAccess.remove_absolute(root_folder)
	var cloud := Bundle.decode(Bundle.encode(Bundle.collect({}, 0, {}, {}, {}, null, held)))
	_check(Bundle.stamp_marks(cloud) == held, "The cloud copy carries them")
	var older := Bundle.decode(Bundle.encode(Bundle.collect({}, 0, {}, {})))
	_check(not older.is_empty() and Bundle.stamp_marks(older).is_empty(), "A copy without any reads as one with none")
	_check(Bundle.stamp_marks(Bundle.merge(older, cloud)) == held and Bundle.stamp_marks(Bundle.merge(cloud, older)) == held, "Joining an older copy loses none")
	var other := Bundle.collect({}, 0, {}, {}, {}, null, {"relay-isles": true})
	_check(Bundle.stamp_marks(Bundle.merge(other, cloud)).values() == [true, true], "Landed once on either phone is landed")
	_fresh("restored")
	_check(StampBook.adopt(Bundle.stamp_marks(older)) and StampBook.marks().is_empty(), "An older copy restores with none")
	_check(StampBook.adopt(Bundle.stamp_marks(cloud)) and StampBook.marks() == held, "A new phone takes them")
	StampBook.landed("relay-isles@3")
	_check(StampBook.adopt(Bundle.stamp_marks(cloud)) and StampBook.marks().values() == [true, true], "An old copy never lands one again")

func _landing() -> void:
	Engine.time_scale = 6.0
	# Room under the card, then a card that leaves none; landing, drawn again, and with Reduce motion.
	for case: Array in [[450.0, true, false], [640.0, true, false], [450.0, false, false], [450.0, true, true]]:
		var holder := Control.new()
		holder.size = Vector2(1600, 720)
		root.add_child(holder)
		var card := PanelContainer.new()
		card.position = Vector2(1040, 40)
		card.size = Vector2(540, case[0])
		holder.add_child(card)
		var fresh: bool = case[1]
		var landing := StampLanding.new("long-way-home", ThemeDB.fallback_font, fresh, case[2], null)
		var thumps := [0]
		landing.landed.connect(func() -> void: thumps[0] += 1)
		holder.add_child(landing)
		var what := "card %.0f, fresh %s, reduced %s" % [case[0], fresh, case[2]]
		var guard := 0
		while guard < 2000 and (not landing.down or landing.find_child("StampBurst", true, false) != null or landing.find_child("StampStrike", true, false) != null):
			await process_frame
			guard += 1
		var page: Control = landing.find_child("StampPage", true, false)
		_check(thumps[0] == int(fresh), "Only a fresh landing counts as landed: " + what)
		if _check(page != null and landing.down and page.accessibility_name == PlayerCopy.STAMP_NEW, "The stamp is down: " + what):
			_check(landing.find_child("StampBurst", true, false) == null and landing.find_child("StampStrike", true, false) == null, "The lines, flecks and stamp are gone: " + what)
			var rect := page.get_global_transform() * Rect2(Vector2.ZERO, page.size)
			_check(not rect.intersects(card.get_global_rect()) and holder.get_global_rect().encloses(rect), "It covers no card and stays on screen: %s, %s" % [what, rect])
			_check(landing.mouse_filter == Control.MOUSE_FILTER_IGNORE and page.mouse_filter == Control.MOUSE_FILTER_IGNORE, "It takes no tap")
		holder.free()
	Engine.time_scale = 1.0

func _home_button() -> void:
	var holder := Control.new()
	holder.size = Vector2(1280, 720)
	root.add_child(holder)
	var menu := HomeMenu.new()
	holder.add_child(menu)
	var nothing := func() -> void: pass
	var actions := {}
	for name: String in ["play", "solo", "friends", "replays", "invite", "whats_new", "leaderboard", "settings", "full_journey", "picture", "stamps"]: actions[name] = nothing
	menu.build(actions, ThemeDB.fallback_font)
	await _frames()
	_check(menu.stamps_button == null and holder.find_child("HomeStamps", true, false) == null, "Home makes no button until the book is there")
	_check(not menu.show_stamps(false) and menu.show_stamps(true) and not menu.show_stamps(true), "It shows once")
	await _frames()
	var button := menu.stamps_button.get_global_rect()
	_check(button.size.y >= HomeMenu.STAMPS_TALL and holder.get_global_rect().encloses(button) and not button.intersects(menu.picture_button.get_global_rect()), "The button sits left of the camera: %s" % button)
	_check(menu.stamps_button in menu.header_actions(), "The island keeps clear of it")
	holder.free()

## The real Main: Home's button opens the book, Back folds it away to Home, and a second tap meanwhile does nothing.
func _from_home() -> void:
	_fresh("home")
	var save := _folder.path_join("save.json")
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1560, 720)
	root.add_child(viewport)
	var app := App.new()
	app.saves = Storage.new(save)
	app.saves.data.settings.haptics = false
	app.saves.flush()
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	await _frames()
	app.home_keepsakes.cancel_backfill()
	_check(app.home_menu_view.stamps_button == null, "A new player has no book")
	StampBook.sync([StampBook.RULE.opens_after])
	app._show_home()
	await _frames()
	var button: Button = app.home_menu_view.stamps_button
	if _check(button != null and button.visible, "Home shows the book once it is there"):
		InGameModal.reduced_motion = func() -> bool: return false
		button.pressed.emit()
		await _frames()
		if _check(app.mode == Main.MODE_STAMPS and is_instance_valid(app.stamp_page), "The button opens the book"):
			var page: Control = app.stamp_page
			page.back_button.pressed.emit()
			page.back_button.pressed.emit()
			_check(app.mode == Main.MODE_STAMPS, "It folds away before leaving")
			var guard := 0
			while app.mode != "home" and guard < 600:
				await process_frame
				guard += 1
			await _frames()
			_check(app.mode == "home" and app.home_menu_view.stamps_button != null and viewport.find_children("StampBook", "Control", true, false).is_empty(), "Back returns to Home")
		InGameModal.reduced_motion = Callable()
	viewport.free()
	await process_frame
	DirAccess.remove_absolute(save)

## The stand-in server's reads of the room `api` holds, a duel's room when `duel`.
func _serve(request: Dictionary, api: Node, duel: bool) -> Dictionary:
	var d := Registry.descriptor(Registry.RELAY)
	var room: Dictionary = api.server.view(request.owner)
	# A room made without asking for other rules names none, as the server sends it.
	room.erase("simulation_version")
	if duel: room["duel"] = true
	if request.path == "/v2/capabilities":
		return {"ok": true, "status": 200, "data": {"api_version": 2, "recording_version": 2, "simulation_version": 2, "mutations_enabled": true, "validation": "structural_client_replay_required",
			"chapters": [{"level_id": d.level_id, "level_version": d.level_version, "definition_hash": d.definition_hash, "premium": d.premium, "simulation_version": d.simulation_version, "recording_version": d.recording_version}]}}
	if request.path == "/v2/rooms": return {"ok": true, "status": 200, "data": {"rooms": [room]}}
	if request.path == "/v2/rooms/" + Online.ROOM:
		api.server._read(request.owner, request.get("headers", PackedStringArray()))
		return {"ok": true, "status": 200, "data": room}
	# The turns a checkpoint is proved from.
	if request.path.begins_with("/v2/rooms/" + Online.ROOM + "/"):
		var answer: Dictionary = api.server.transport({"method": request.method, "path": request.path, "body": request.body, "headers": request.get("headers", PackedStringArray()), "owner_player_id": request.owner})
		if answer.get("ok", false) and answer.data is Dictionary and answer.data.has("room"): answer.data.room = room
		return answer
	return {"ok": false, "status": 404, "code": "not_found", "error": "Synthetic missing feature."}

## A room screen as Main adds it, for `player`, over the stand-in server `api`.
func _room_screen(api: Node, player: String) -> Node:
	var identity := Online.Identity.new()
	identity.player = player
	var session := Session.new(api, identity.get_value, Online.MemoryStore.new())
	if not _check(await session.load_lobby() and await session.open_room(Online.ROOM), "The room opens (%s)" % session.last_error): return null
	var screen := Preview.new()
	screen.online_session = session
	screen.settings = {"sound": false, "haptics": false, "reduced_motion": true, "assistance": true}
	screen.set_meta(&"identity", identity)
	root.add_child(screen)
	screen.set_process(false)
	screen.set_physics_process(false)
	screen.ending_flow._auto_played = true
	var guard := 0
	while (screen.building() or screen.mode == "loading") and guard < 1200:
		await process_frame
		guard += 1
	return screen

## A friend (or queue) room, or a duel's, seen unfinished by `player` and closed: the friend finishes it while they are
## away, and its stamp lands when they next see it.
func _room_finish(player: String, duel: bool) -> void:
	var how := "%s's %s room" % ["The host" if player == Online.HOST else "The guest", "duel" if duel else "friend"]
	_fresh("room")
	DirAccess.remove_absolute(_folder.path_join("room.json"))
	StampBook.sync([StampBook.RULE.opens_after])
	for name: String in [Online.HOST, Online.GUEST]: OpenTurnStore.erase_owner(name)
	var api := Online.FakeApi.new()
	api.exists = true
	api.joined = true
	api.player_id = player
	api.play_to(1, 2)
	# The phone played in this room, so it kept both stages' turns.
	var held := OpenTurnStore.new(player, Online.ROOM)
	for stage in range(Online.FakeApi.TURNS.size()):
		for name: String in Online.FakeApi.TURNS[stage]: held.keep_turn(stage, Online.FakeApi.fixture(name))
	api.responder = _serve.bind(api, duel)
	root.add_child(api)
	var level := Registry.RELAY.get_slice("@", 0)
	var screen := await _room_screen(api, player)
	if screen == null: return
	_check(screen.mode != "complete" and StampBook.stamp(level, false) == StampBook.EMPTY, how + " unfinished has no stamp (%s)" % screen.mode)
	screen.free()
	api.play_to(1, 3)
	screen = await _room_screen(api, player)
	if screen == null: return
	var guard := 0
	while guard < 3000 and (screen.mode != "complete" or screen.overlay.get_node_or_null("StampLanding") == null or not screen.overlay.get_node("StampLanding").down):
		if screen.mode == "watch": screen._physics_process(1.0 / 30.0)
		# The last turn is set up on a worker behind the wait card.
		elif screen.mode == "turn_wait": screen._process(0.0)
		await process_frame
		guard += 1
	_check(screen.mode == "complete" and screen.overlay.get_node_or_null("StampLanding") != null, how + " finished while away lands the stamp when seen (%s)" % screen.mode)
	_check(StampBook.stamp(level, true) == StampBook.PICTURE and not StampBook.due(Registry.RELAY), how + " is in the book")
	screen.free()
	api.queue_free()
	for name: String in [Online.HOST, Online.GUEST]: OpenTurnStore.erase_owner(name)
	await process_frame

## A real solo finish, Normal or a whole Hard run: the card gets the new stamp, a redraw keeps it, and the next game on
## the screen starts without it.
func _finish_card(hard: bool) -> void:
	var how := "Hard" if hard else "solo"
	_fresh("finish-" + how)
	StampBook.sync([StampBook.RULE.opens_after])
	PollenSurfaces.set_shared_for_tests(true)
	var app: Node = load(Registry.solo_scene(Registry.RELAY)).instantiate()
	app.chapter_key = Registry.RELAY
	if hard: app.hard = HardRun.solo(Registry.RELAY, _folder.path_join("hard-marks.json"))
	var journal := _folder.path_join("journey-%s.json" % how)
	app.journey = Journey.new(journal, null, Registry.RELAY)
	app.settings = {"sound": false, "haptics": false, "reduced_motion": true, "assistance": true, "photo_prompts": false, "left_handed": false}
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	var guard := 0
	while (app.building() or app.mode != "ready") and guard < 1200:
		await process_frame
		guard += 1
	for name: String in TURNS: _check(app.journey.accept_recording(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/relay-isles-v3-%s.json" % name))), "Accepts " + name)
	app.ending_flow._auto_played = true
	# What playing the last turn here notes (relay_preview.gd _begin_completion).
	app._note_own_finish()
	app._show_ready()
	guard = 0
	while guard < 1200 and (app.mode != "complete" or app.overlay.get_node_or_null("StampLanding") == null or not app.overlay.get_node("StampLanding").down):
		await process_frame
		guard += 1
	var level := Registry.RELAY.get_slice("@", 0)
	if _check(app.mode == "complete" and app.overlay.get_node_or_null("StampLanding") != null, "A %s finish lands the stamp on its card (mode %s)" % [how, app.mode]):
		_check(StampBook.stamp(level, true) == StampBook.PICTURE and not StampBook.due(Registry.RELAY), "and the book has it")
		app._show_ready()
		for frame in range(6): await process_frame
		_check(app.overlay.find_children("StampLanding", "Control", false, false).size() == 1, "The card drawn again keeps it")
		# Another game on the same screen, as New room does: its journey replaced, then shown.
		app.journey = Journey.new(_folder.path_join("journey-2-%s.json" % how), null, Registry.RELAY)
		app.journey.load_data()
		app._show_ready()
		for frame in range(6): await process_frame
		_check(app.mode == "ready" and app.overlay.get_node_or_null("StampLanding") == null and not app._stamp_here, "The next game on this screen starts without it (mode %s)" % app.mode)
	app.queue_free()
	await _frames(5)
	PollenSurfaces.set_shared_for_tests(null)

func _first_talk() -> void:
	var folder := _folder.path_join("talk") + "/"
	DirAccess.make_dir_recursive_absolute(folder)
	var level: String = StampBook.RULE.opens_after
	var file := FileAccess.open(folder + level.replace("-", "_") + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"scenes": [{"trigger": StampBook.RULE.scene, "lines": [{"speaker": "keeper", "mood": "normal", "place": "panel", "text": ["<stamp_check> One.", "Two, {orange_name}."]}, {"picture": "something drawn"}]}]}))
	file.close()
	TalkScript.folder = folder
	var page := Control.new()
	page.size = Vector2(1600, 720)
	root.add_child(page)
	var skip := func() -> Button: return Button.new()
	var first := StampScene.new()
	first.run.seen.path = _folder.path_join("seen.json")
	_check(first.open(page, null, true, skip), "The talk opens the first time")
	await _frames()
	_check(first.run.running and first.view != null, "It is up over the page")
	_check(first.run.line().get("text") == "One.", "A page at a time, without the action tag")
	first.run.go_on()
	_check(first.view.panel.words.text == "Two, %s." % CastNames.called().orange_name, "The next page follows, a pip's name in it: %s" % first.view.panel.words.text)
	first.run.skip()
	await _frames()
	_check(page.get_child_count() == 0, "Skip takes it away")
	var again := StampScene.new()
	again.run.seen.path = first.run.seen.path
	_check(not again.open(page, null, true, skip), "Once heard it stays away")
	TalkScript.folder = TalkScript.FOLDER
	DirAccess.remove_absolute(folder + level.replace("-", "_") + ".json")
	DirAccess.remove_absolute(folder)
	page.free()
