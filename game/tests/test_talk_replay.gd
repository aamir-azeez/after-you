extends "res://tests/test_relay_online.gd"
## The lines of the friend's turn come with its replay, before the live turn and beside it, heard before or not
## (presentation/level_talk.gd): on two phones in a friend's room and in a duel's, and solo, with and without a note of
## that turn. The words are the test's own.
const Journey = preload("res://services/relay_journey.gd")
const TalkScript = preload("res://services/talk_script.gd")
const STILL := {"move_x": 0.0, "move_z": 0.0, "interact": false}
const TALKS := ["turn:relay", "walked", "pointed", "there"]

## A room that says it is a duel's, when asked to.
class Room extends FakeApi:
	var duel := false

var directory := "user://talk-replay-%s" % Crypto.new().generate_random_bytes(8).hex_encode()
## Where the second turn's pip is, well after the third turn has taken over.
var _there := Vector2i.ZERO
var _hashes := {}
var _files := 0

func _run() -> void:
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	for name: String in FakeApi.TURNS[0] + FakeApi.TURNS[1]: fixtures[name] = FakeApi.fixture(name)
	DirAccess.make_dir_recursive_absolute(directory)
	_there = await _spot_of_second_turn()
	_words()
	TalkScript.folder = directory + "/"
	await _solo()
	for duel: bool in [false, true]: await _rooms(duel)
	TalkScript.folder = TalkScript.FOLDER
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	for filename: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	await create_timer(2.0).timeout
	print("TALK REPLAY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _words() -> void:
	var line := func(speaker: String) -> Array: return [{"speaker": speaker, "place": "bubble", "text": "Placeholder."}]
	var file := FileAccess.open(directory.path_join("relay_isles.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"id": "relay-isles", "scenes": TALKS.map(func(id: String) -> Dictionary: return {"trigger": id, "lines": line.call("pip")}),
		"cues": {"pointed": {"on": "walked", "points": "stick"}, "there": {"on": "spot", "at": [_there.x, _there.y], "near": 40, "stage": "relay"}}}))

func _spot_of_second_turn() -> Vector2i:
	var screen := await _solo_screen(2)
	screen._begin()
	for _tick in 4000:
		if screen.mode != "watch": break
		screen.advance_input(STILL)
	for _tick in 200: screen.advance_input(STILL)
	var friend: Dictionary = screen.sim.snapshot().players["p1"]
	await _close(screen)
	return Vector2i(int(friend.x), int(friend.z))

func _solo_screen(turns: int) -> Node:
	_files += 1
	var screen := Preview.new()
	screen.chapter_key = Registry.RELAY
	screen.journey = Journey.new(directory.path_join("journal-%d.json" % _files), null, Registry.RELAY)
	for name: String in FakeApi.TURNS[0].slice(0, turns): _journal(screen.journey, name)
	screen.turn_tries = load("res://services/turn_tries.gd").new(directory.path_join("tries-%d.json" % _files))
	screen.settings = {"haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
	_apart(screen)
	root.add_child(screen)
	screen.set_physics_process(false)
	screen.set_process(false)
	for _frame in 600:
		if screen.mode != "loading": break
		await process_frame
		screen._poll_journal_load()
	return screen

## The fixture's own inputs, played on this journal's rules.
func _journal(journey: RefCounted, name: String) -> void:
	journey.load_data()
	var live: RefCounted = journey.create_live_simulation()
	for frame: Dictionary in live.get_script().expand_recording_inputs(fixtures[name]):
		if not live.finished: live.step(frame)
	# As the screen's Finish: a later turn passes the stage on.
	if not live.finished and live.can_pass(): live.pass_turn()
	_check(journey.accept_recording(live.export_recording()), "%s is journalled: %s" % [name, journey.last_error])
	_hashes[name] = str(journey.prior_recording().get("recording_hash", ""))

func _apart(screen: Node) -> void:
	_files += 1
	screen.level_talk.run.seen.path = directory.path_join("seen-%d.json" % _files)
	screen.level_talk.notes.path = directory.path_join("notes-%d.json" % _files)

func _close(screen: Node) -> void:
	root.remove_child(screen)
	screen.free()
	await process_frame

func _hear_all(screen: Node) -> void:
	for id: String in TALKS: screen.level_talk.run.seen.mark("relay-isles:" + id)

## Plays the turn with no hand on the controls until the friend's replay has been said; [talk, mode, tick] of each line.
func _play_still(screen: Node, ticks := 300, fast := false) -> Array:
	var said: Array = []
	var hear := func(line: Dictionary) -> void: said.append([str(line.talk), screen.mode, int(screen.sim.tick)])
	screen.level_talk.line_due.connect(hear)
	screen._begin()
	var guard := 0
	while screen.mode in ["watch", "play", "bubble_tail"] and guard < 4000 and (screen.mode != "play" or int(screen.sim.tick) < ticks):
		guard += 1
		if screen._glancing: screen._end_glance()
		if screen.mode == "watch": screen._physics_process(1.0 / 30.0)
		elif screen.mode == "play": screen.advance_input(STILL)
		screen.level_talk.bubbles.advance(1.0 / 30.0)
	screen.level_talk.line_due.disconnect(hear)
	return said

func _ids(said: Array, mode := "") -> Array:
	var ids: Array = said.filter(func(entry: Array) -> bool: return mode.is_empty() or entry[1] == mode).map(func(entry: Array) -> String: return entry[0])
	ids.sort()
	return ids

## The second turn has only a replay beside it, the third watches up to its start and has the rest beside it.
func _check_replays(second: Array, third: Array, label: String) -> void:
	_same(_ids(second), ["turn:relay", "walked"], label + ": the second turn hears the first's lines beside it, each once")
	_same(_ids(third, "watch"), ["turn:relay", "walked"], label + ": the third turn hears the second's lines as it watches")
	_same(_ids(third, "play"), ["there"], label + ": and the rest of them beside its own, none twice")

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s (%s)" % [label, actual])

func _solo() -> void:
	var second := await _solo_screen(1)
	_hear_all(second)
	var beside := _play_still(second)
	var third := await _solo_screen(2)
	_hear_all(third)
	_check_replays(beside, _play_still(third), "Solo with no note")
	await _close(second)
	await _close(third)
	# With a note: what it says was said, on its ticks, and nothing else.
	var noted := await _solo_screen(2)
	_hear_all(noted)
	var handoff := int(fixtures["relay-c"].handoff_tick)
	noted.level_talk.notes.keep(_hashes["relay-b"], {"tempers": {"p0": "calm", "p1": "calm"}, "me": "p0", "said": [[20, "there"], [handoff + 60, "walked"]]})
	var said := _play_still(noted)
	_same(said.map(func(entry: Array) -> Array: return [entry[0], entry[1]]), [["there", "watch"], ["walked", "play"]], "Solo with a note: its lines before the hand-off and after it")
	_same(said.map(func(entry: Array) -> int: return entry[2]), [20, 60], "each on its tick")
	await _close(noted)
	# Skipped, the replay before the turn is quiet.
	var skipped := await _solo_screen(2)
	var heard: Array = []
	skipped.level_talk.line_due.connect(func(line: Dictionary) -> void: heard.append(str(line.talk)))
	_hear_all(skipped)
	skipped._begin()
	skipped._skip_memory_wait()
	for _tick in 4000:
		if skipped.mode != "watch": break
		skipped._physics_process(1.0 / 30.0)
	_same([skipped.mode, heard.filter(func(talk: String) -> bool: return talk != "turn:relay"), skipped.level_talk.bubbles.busy()], ["play", [], false], "A skipped replay says nothing")
	await _close(skipped)
	# A line still up as the live turn takes over stays up.
	var carried := await _solo_screen(2)
	_hear_all(carried)
	carried._begin()
	for _tick in 4000:
		if carried.mode != "watch": break
		carried._physics_process(1.0 / 30.0)
	_same([carried.mode, carried.level_talk.bubbles.busy()], ["play", true], "What the replay was saying is still said after the hand-off")
	var bubbles: RefCounted = carried.level_talk.bubbles
	bubbles.clear()
	bubbles.replayed = true
	for talk: String in ["a", "a", "b", "c"]: bubbles.add("p0", talk, "normal", talk)
	bubbles.drop_waiting()
	_same(bubbles._queue.map(func(entry: Dictionary) -> String: return entry.talk), [], "Held fast, waiting lines do not pile up")
	for talk: String in ["a", "a", "b"]: bubbles.add("p0", talk, "normal", talk)
	bubbles.show_next()
	bubbles.replayed = false
	bubbles.add("p1", "own", "normal", "own")
	_same(bubbles._queue.map(func(entry: Dictionary) -> String: return entry.talk), ["a", "own", "b"], "The player's own line waits only for the replayed talk that is up")
	await _close(carried)

## One phone: the app signed in as `player`, on the room screen.
func _phone(api: Room, player: String, own: Array = []) -> Array:
	var store := MemoryStore.new()
	_files += 1
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var app := Main.new()
	app.saves = Save.new(directory.path_join("save-%d.json" % _files))
	app.saves.data.settings.assistance = true
	app.saves.data[Save.SETTINGS_MIGRATION_KEY] = Save.SETTINGS_MIGRATION
	app.saves.flush()
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.api.queue_free()
	api.player_id = player
	api.responder = _server.bind(api)
	app.add_child(api)
	app.api = api
	app.identity_read_state = Main.IdentityReadState.LOADED
	app.identity_data = {"player_id": player, "device_token": "synthetic-device-token"}
	OpenTurnStore.erase_owner(player)
	# A phone holds its own turns.
	for name: String in own: _check(OpenTurnStore.new(player, ROOM).keep_turn(0, fixtures[name]), "This phone holds " + name)
	var preview := await _open_as(app, api, store, player)
	_apart(preview)
	preview.turn_tries = load("res://services/turn_tries.gd").new(directory.path_join("tries-%d.json" % _files))
	_hear_all(preview)
	return [preview, viewport]

func _put_away(phone: Array) -> void:
	phone[1].queue_free()
	await process_frame

func _room(duel: bool, turns: int, stage := 0) -> Room:
	var api := Room.new()
	api.duel = duel
	api.exists = true
	api.joined = true
	api.play_to(stage, turns)
	return api

func _rooms(duel: bool) -> void:
	var label := "A duel's room" if duel else "A friend's room"
	var heard: Array = []
	for turns: int in [1, 2]:
		# The phone about to play: the other one played the turn it now sees replayed.
		var phone := await _phone(_room(duel, turns), [GUEST, HOST][turns - 1], [[], ["relay-a"]][turns - 1])
		var preview: Node = phone[0]
		heard.append(_play_still(preview))
		_same([preview.journey.duel_room(), int(preview.sim.snapshot().turn_number)], [duel, turns + 1], label + " is the one meant")
		await _put_away(phone)
	_check_replays(heard[0], heard[1], label)
	# A stage's closing turn: its last words are read in its own world, and no turn time passes.
	var phone := await _phone(_room(duel, 0, 1), GUEST, ["relay-a", "relay-b"])
	var closing: Node = phone[0]
	_check(closing.journey.my_turn(), label + ": the next stage is this phone's to start")
	var tailed := false
	closing._begin()
	for _tick in 4000:
		if closing.mode == "watch": closing._physics_process(1.0 / 30.0)
		elif closing.mode == "bubble_tail":
			tailed = tailed or not closing.controls.wait_row.visible
			closing.level_talk.bubbles.advance(1.0 / 30.0)
		else: break
	_same([tailed, closing.mode, int(closing.sim.tick)], [true, "play", 0], label + ": the next stage waits for the last line")
	await _put_away(phone)

func _snapshot(api: FakeApi, owner: String) -> Dictionary:
	var value := super(api, owner)
	if (api as Room).duel: value.duel = true
	return value
