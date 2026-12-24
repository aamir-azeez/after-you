extends "res://tests/test_relay_online.gd"
## The lobby between turns (presentation/room_ready_panel.gd): its card has one
## width and one place in every state, solo and online, on every screen size,
## whatever it holds (a finished friend room on a wide screen takes the results
## width instead), and it shows the level's time so far.
const RecordedRules = preload("res://tests/recorded_rules.gd")
const ReadyPanel = preload("res://presentation/room_ready_panel.gd")
const Journey = preload("res://services/relay_journey.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const Reaper = preload("res://services/worker_reaper.gd")
const ScreenSizes = preload("res://tests/test_screen_sizes.gd")
const LONG_NAME := "Maximiliana Wwwwwwwwwwwwwwwwwwww"
const LONG_NOTE := "Something long happened on the way, and the whole sentence about it is here to wrap inside the card rather than push it wider."

## Each screen size's card left edge and width, from the first state drawn there.
var first_rects := {}

class Names extends RefCounted:
	func display_name(_server: String, _owner: String, _friend: String) -> String: return LONG_NAME

func _run() -> void:
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	for name: String in FakeApi.TURNS[0] + FakeApi.TURNS[1]:
		fixtures[name] = FakeApi.fixture(name)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	await _solo()
	await _room("invited, nobody yet", HOST, false, 0, 0, 0)
	await _room("saved, nobody yet", HOST, false, 0, 1, 1)
	await _room("waiting for the friend", HOST, true, 0, 1, 1)
	await _room("friend's first look", GUEST, true, 0, 1, 1)
	await _room("third turn", HOST, true, 0, 2, 2)
	await _room("stage closed, waiting", HOST, true, 1, 0, 3)
	await _room("stage closed, next starter", GUEST, true, 1, 0, 3)
	await _room("second stage under way", HOST, true, 1, 1, 1)
	await _room("finished", GUEST, true, 1, 3, 0)
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	while Reaper.pending_count() > 0: await process_frame
	print("AFTER YOU LOBBY CARD: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _solo() -> void:
	var path := "user://test-lobby-card-%s.json" % Crypto.new().generate_random_bytes(8).hex_encode()
	var app: Node = load(Registry.solo_scene(Registry.RELAY)).instantiate()
	app.chapter_key = Registry.RELAY
	app.journey = Journey.new(path, null, Registry.RELAY)
	app.settings = {"haptics": false, "reduced_motion": true, "assistance": false, "left_handed": false}
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	await _states(app, "solo first turn", "")
	_check(app.journey.accept_recording(fixtures["relay-a"]), "Solo keeps its first turn")
	await _states(app, "solo saved", _so_far(["relay-a"]))
	app._deferred_notes.append(LONG_NOTE)
	await _states(app, "solo with a long note", _so_far(["relay-a"]))
	app._deferred_notes.clear()
	for name: String in ["relay-b", "relay-c"]: _check(app.journey.accept_recording(fixtures[name]), "Solo keeps " + name)
	var last := PlayerCopy.STAGE_LAST % Runs.time_text(int(Runs.stage_time(app.journey.checkpoint()).ticks))
	await _states(app, "solo stage kept", last)
	_check(app.journey.accept_recording(fixtures["garden-a"]), "Solo keeps garden-a")
	await _states(app, "solo next stage saved", _so_far(["garden-a"], FakeApi.TURNS[0]))
	_check(app.journey.accept_recording(fixtures["garden-b"]), "Solo keeps garden-b")
	await _states(app, "solo two turns into the next stage", _so_far(["garden-a", "garden-b"], FakeApi.TURNS[0]))
	_check(app.journey.accept_recording(fixtures["garden-c"]), "Solo keeps garden-c")
	await _states(app, "solo finished", "")
	app.queue_free()
	await process_frame
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)

## One friend room as `owner` sees it, `turns` turns into stage `stage`; `counted`
## is how many of the fixtures' turns its time line adds up.
func _room(context: String, owner: String, joined: bool, stage: int, turns: int, counted: int) -> void:
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	var api := _api()
	api.exists = true
	api.joined = joined
	api.player_id = owner
	api.play_to(stage, turns)
	var held := OpenTurnStore.new(owner, ROOM)
	for done: int in range(stage):
		for name: String in FakeApi.TURNS[done]: held.keep_turn(done, fixtures[name])
	for index: int in range(turns): held.keep_turn(stage, fixtures[FakeApi.TURNS[stage][index]])
	var identity := Identity.new()
	identity.player = owner
	var session := Session.new(api, identity.get_value, MemoryStore.new())
	var opened: bool = await session.load_lobby() and await session.open_room(ROOM)
	_check(opened, "The room opens: " + context)
	if opened:
		var preview := Preview.new()
		preview.online_session = session
		preview.nickname_store = Names.new()
		preview.settings = {"haptics": false, "reduced_motion": true, "assistance": true}
		root.add_child(preview)
		preview.set_process(false)
		preview.set_physics_process(false)
		var words := ""
		if counted > 0:
			var names: Array = FakeApi.TURNS[0] if turns == 0 else FakeApi.TURNS[stage]
			words = _so_far(names.slice(0, counted), FakeApi.TURNS[0] if stage > 0 and turns > 0 else [])
			# A stage just closed shows its own time, named as the last stage's.
			if turns == 0: words = PlayerCopy.STAGE_LAST % words.trim_prefix(PlayerCopy.STAGE_SO_FAR % "")
		await _states(preview, context, words)
		preview.queue_free()
	api.queue_free()
	await process_frame

## The level's time so far: the stage's `names` on top of the closed stage's.
func _so_far(names: Array, closed: Array = []) -> String:
	var ticks := 0
	for stage: Array in [closed, names]:
		if not stage.is_empty(): ticks += int(Runs.turns_time(stage.map(func(name: String) -> Dictionary: return fixtures[name])).ticks)
	return PlayerCopy.STAGE_SO_FAR % Runs.time_text(ticks)

## The state the screen is in, drawn on every screen size.
func _states(app: Node, context: String, words: String) -> void:
	for size: Array in ScreenSizes.SIZES:
		root.size = size[1]
		var insets: Vector4 = size[2]
		SafeArea.simulate(Rect2(insets.x, insets.y, size[1].x - insets.x - insets.z, size[1].y - insets.y - insets.w))
		SafeArea.poll(self)
		for frame in range(3): await process_frame
		app._show_ready()
		for frame in range(6): await process_frame
		if app.online_session != null and is_instance_valid(app.online_sync_status): app.online_sync_status.text = LONG_NOTE
		for frame in range(3): await process_frame
		var at := "%s: %s" % [size[0], context]
		var panel: Control = app.overlay.find_child("RoomActionsPanel", true, false)
		_check(panel != null and panel.is_visible_in_tree(), "The card is drawn at " + at)
		if panel == null: continue
		var rect := panel.get_global_rect()
		var results: bool = app.online_session != null and context == "finished" and app.ui.size.x >= 1100.0
		var width: float = ReadyPanel.RESULTS_WIDTH if results else ReadyPanel.WIDTH
		_check(is_equal_approx(rect.size.x, width), "The card is %.0f wide, not %.0f, at %s" % [rect.size.x, width, at])
		var first: Rect2 = rect if results else first_rects.get_or_add(size[0], rect)
		_check(is_equal_approx(rect.position.x, first.position.x) and is_equal_approx(rect.position.y, first.position.y) and is_equal_approx(rect.size.x, first.size.x), "The card stays where it was (%s, was %s) at %s" % [rect, first, at])
		_check(root.get_visible_rect().encloses(rect), "The card is on screen at %s: %s" % [at, rect])
		if app.online_session == null and not context.ends_with("finished"):
			var told := panel.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.text == str(app.chapter.checkpoint_text))
			_check(not told, "A solo card says nothing about a friend carrying on at " + at)
		var line: Node = panel.find_child("StageTime", true, false)
		if line == null: line = panel.find_child("FinishTimeValue", true, false)
		if context.ends_with("finished"): continue
		var said := "" if line == null else str(line.text)
		_check(said == words, "The stage's time reads '%s', not '%s', at %s" % [words, said, at])
	root.size = Vector2i(1280, 720)
	SafeArea.simulate(Rect2())
	SafeArea.poll(self)
	await process_frame
