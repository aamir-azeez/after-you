extends SceneTree
## A level with an ending scene (services/ending_scene.gd) plays it once when
## its last stage is finished through the real chapter screen (relay_preview.gd)
## under carry-over turns, then shows its finished card and leaves normally.
## The screen read the ending from Registry.descriptor(), which never carried
## the index's "ending", so no level's ending ever played after its last turn.
## - Every level whose index names an ending has it in its descriptor, and
##   the screen's ending flow finds a scene for it.
## - Solo, Fog Marsh's last stage played turn by turn on the screen: the
##   closing turn's first try watches the friend's turn up to the hand-off,
##   then finishes three ways: the live pip arrives last (the friend's replay
##   already at the lit goal); the friend's replay arrives last while the live
##   pip dozes at the goal; and the friend's replay arrives inside Skip to end
##   while the live pip dozes. Each blooms, reaches its review, is saved and
##   plays the ending exactly once, then the finished card; the card's Watch
##   the ending plays it again, and the screen leaves normally.
## - Solo, The Falls' last stage from its witness, the same.
## - A room (the real online session and coordinator against the carry-over
##   server double, tests/open_turns_server.gd): the phone that plays the
##   closing turn plays the ending once after Save turn; the friend's phone,
##   waiting in the room, has the closing turn played back, then the same
##   ending once, then the same card. Opening the finished room again, or
##   watching its replays, never starts the ending by itself.
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const Journey = preload("res://services/relay_journey.gd")
const Witness = preload("res://tests/chapter_witness.gd")
const Preview = preload("res://cooperative_preview.gd")
const EndingFlow = preload("res://presentation/ending_flow.gd")
const EndingSeen = preload("res://services/ending_seen.gd")
const TurnTries = preload("res://services/turn_tries.gd")
const MemoryWait = preload("res://presentation/memory_wait.gd")
const Server = preload("res://tests/open_turns_server.gd")
const Session = preload("res://services/relay_online_session.gd")
const Online = preload("res://tests/test_relay_online.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const TalkScript = preload("res://services/talk_script.gd")
const StampBook = preload("res://services/stamp_book.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const FOG := "fog-marsh@1"
const FALLS := "the-falls@1"
## A level with talks and no ending scene.
const PLAIN := "first-steps@2"
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
## Fog Marsh's last stage with waits put into its witness turns ([turn,
## step, ticks]: before that step) to set who reaches the goal last, and how
## the closing turn ends once its live pip stands at the goal: "play" (its
## recorded inputs), "doze" (the screen's own still ticks) or "skip" (Skip to end).
const CASES := [
	{"label": "the live pip arrives last", "chapter": FOG, "waits": [[3, 11, 360]], "last": "live", "end": "play"},
	{"label": "the friend's replay arrives last", "chapter": FOG, "waits": [], "last": "friend", "end": "doze"},
	{"label": "the friend's replay arrives inside Skip to end", "chapter": FOG, "waits": [[2, 15, 900]], "last": "friend", "end": "skip"},
	{"label": "the witness", "chapter": FALLS, "waits": [], "last": "", "end": "play"},
]
const FRAME := 1.0 / 30.0
const GUARD := 20000

## Which of CASES a wrapper suite (test_ending_play_<n>.gd) plays, whether it
## plays the room, and which part of it: the closing turn on both phones, or
## (room_again) the finished room opened again.
var solo_cases: Array = []
var with_room := false
var room_again := false
var with_lost := false
var lost_turn := false
var lost_closing := false
## The closing turn's reply lost and asked for again on the screen that played it.
var with_late := false
var late := false
## The closer of a stage leaves the level in the middle of the talk about it.
var with_talk := false
var talk := false
var checks := 0
var failures := 0
var directory := ""
var _identities: Array = []

## The screen's ending flow, counting the scenes it starts.
class CountingFlow extends EndingFlow:
	var plays := 0
	func _init(screen: Node) -> void: super(screen)
	func play(then: Callable) -> bool:
		var started := super.play(then)
		if started: plays += 1
		return started

## A phone's API: the room's paths go to the server double as this player.
class RoomApi extends Node:
	var player_id := ""
	var device_token := "synthetic-device-token"
	var base_url := "https://synthetic.invalid"
	var busy := false
	var server: RefCounted
	func configured() -> bool: return true
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		return _answer(method, path, body, PackedStringArray())
	func request_json_with_headers(method: int, path: String, body: Dictionary, headers: PackedStringArray, _still: Callable = Callable()) -> Dictionary:
		return _answer(method, path, body, headers)
	func _answer(method: int, path: String, body: Dictionary, headers: PackedStringArray) -> Dictionary:
		var key: String = server.chapter
		var d := Registry.descriptor(key)
		if path == "/v2/capabilities":
			return {"ok": true, "status": 200, "data": {"api_version": 2, "recording_version": 2, "simulation_version": 2, "mutations_enabled": true, "validation": "structural_client_replay_required",
				"chapters": [{"level_id": d.level_id, "level_version": d.level_version, "definition_hash": d.definition_hash, "premium": d.premium, "simulation_version": d.simulation_version, "recording_version": d.recording_version}]}}
		if path == "/v2/rooms" and method == HTTPClient.METHOD_GET:
			return {"ok": true, "status": 200, "data": {"rooms": [server.view(player_id)]}}
		if path.begins_with("/v2/rooms/" + server.room_id):
			return server.transport({"method": method, "path": path, "body": body, "headers": headers, "owner_player_id": player_id})
		return {"ok": false, "status": 404, "code": "not_found", "error": "Synthetic missing feature."}

func _run() -> void:
	directory = "user://ending-play-" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(directory)
	_descriptors()
	for index: int in solo_cases: await _solo(CASES[index], index)
	if with_room: await _room()
	if with_lost:
		for closing: bool in [false, true]:
			lost_closing = closing
			lost_turn = not closing
			await _room()
	if with_late:
		late = true
		lost_closing = false
		lost_turn = false
		await _room()
	if with_talk:
		for confirmed_late: bool in [false, true]: await _room_stage_talk(confirmed_late)
		await _room_last_talks()
	print("ENDING PLAY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Every level the index gives an ending carries it to the screen.
func _descriptors() -> void:
	var named: Array = []
	for key: String in Registry.keys():
		var ending := str(Index.data(key).get("ending", ""))
		if ending.is_empty(): continue
		named.append(key)
		var host := _Host.new(key)
		var flow := EndingFlow.new(host)
		_check(str(Registry.descriptor(key).get("ending", "")) == ending and not flow.scene().is_empty(), "%s: its descriptor names its ending %s and the screen finds the scene" % [key, ending])
		host.free()
	_check(FOG in named and FALLS in named, "Fog Marsh and The Falls have endings (%s)" % str(named))

class _Host extends Node:
	var chapter: Dictionary
	var chapter_key := ""
	func _init(key: String) -> void:
		chapter_key = key
		chapter = Registry.descriptor(key)
	func _hard_on() -> bool: return false

# Solo ------------------------------------------------------------------------

## The case's turns, stage by stage: the witness's, with its waits put into the last stage.
static func _routes(spec: Dictionary) -> Dictionary:
	var chapter := str(spec.chapter)
	var routes: Dictionary = Witness.routes(chapter).duplicate(true)
	var last: String = Registry.definition(chapter).stages[-1].id
	var turns: Array = Witness._turn_steps(routes[last]).duplicate(true)
	for wait: Array in spec.waits: turns[wait[0]].insert(wait[1], ["wait", wait[2]])
	routes[last] = {"turns": turns}
	return routes

func _solo(spec: Dictionary, index: int) -> void:
	var chapter := str(spec.chapter)
	var label := "%s solo, %s" % [chapter, spec.label]
	var played := Witness.play(chapter, _routes(spec))
	if not _check(str(played.error).is_empty(), "%s: the level plays through (%s)" % [label, played.error]): return
	var stages: Array = played.pairs.map(func(pair: Dictionary) -> Array: return pair.turns)
	var path := directory.path_join("solo-%d.json" % index)
	var journey := Journey.new(path, null, chapter)
	journey.load_data()
	for stage in range(stages.size()):
		for turn in range(stages[stage].size()):
			if stage == stages.size() - 1 and turn == stages[stage].size() - 1: continue
			if not _check(journey.accept_recording(stages[stage][turn]), "%s: Solo saves stage %d turn %d (%s)" % [label, stage + 1, turn + 1, journey.last_error]): return
	var screen := await _open_screen(chapter, Journey.new(path, null, chapter), null, "solo-%d" % index)
	_check(screen.mode == "ready" and not screen.journey.chapter_complete(), "%s: the screen opens on the closing turn's ready card (%s)" % [label, screen.mode])
	await _play_closing(screen, stages[-1][-1], spec, label)
	if not _check(screen.mode == "review", "%s: the closing turn reaches its review (%s)" % [label, screen.mode]):
		await _close(screen)
		return
	screen._accept()
	await _to_card(screen, label)
	_check(screen.journey.chapter_complete(), "%s: the level is finished" % label)
	await _watch_again_and_leave(screen, label)

## The closing turn's first try on `screen`: it watches the friend's turn up to
## the hand-off, then plays `closing`'s inputs, and its live pip waits at the
## goal as `spec.end` says. Leaves the screen on its review.
func _play_closing(screen: Node, closing: Dictionary, spec: Dictionary, label: String) -> void:
	screen._begin()
	_check(screen.mode == "watch", "%s: the turn first watches the friend's turn (%s)" % [label, screen.mode])
	var guard := 0
	while screen.mode == "watch" and guard < GUARD:
		screen._physics_process(FRAME)
		guard += 1
	if screen._glancing: screen._end_glance()
	if not _check(screen.mode == "play" and screen.running, "%s: the hand-off gives the live pip its controls (%s)" % [label, screen.mode]): return
	var sim: RefCounted = screen.sim
	var frames: Array = sim.get_script().expand_recording_inputs(closing)
	var live_at := -1
	var friend_at := -1
	var skipped := false
	guard = 0
	while screen.mode == "play" and screen.running and guard < GUARD:
		guard += 1
		if live_at < 0 and sim._at_goal(sim.active_slot): live_at = int(sim.tick)
		if friend_at < 0 and sim._at_goal(sim.memory_slot): friend_at = int(sim.tick)
		var dozing: bool = screen.memory_wait.waiting()
		if dozing and spec.end == "doze":
			screen._physics_process(FRAME)
		elif dozing and spec.end == "skip":
			if not screen.memory_wait.skipping:
				screen._skip_memory_wait()
				skipped = screen.memory_wait.skipping
			screen._physics_process(FRAME)
		else:
			var tick := int(sim.tick)
			screen.advance_input(frames[tick] if tick < frames.size() else MemoryWait.STILL_INPUT)
	if live_at < 0 and sim._at_goal(sim.active_slot): live_at = int(sim.tick)
	if friend_at < 0 and sim._at_goal(sim.memory_slot): friend_at = int(sim.tick)
	_check(sim.complete and screen._completion_live, "%s: the stage is complete the moment both pips are at the lit goal (tick %d)" % [label, int(sim.tick)])
	match str(spec.last):
		"live": _check(friend_at >= 0 and friend_at < live_at, "%s: the friend's replay stands at the goal first (friend %d, live %d)" % [label, friend_at, live_at])
		"friend": _check(live_at >= 0 and live_at < friend_at and screen.memory_wait.waited, "%s: the live pip dozes at the goal first (live %d, friend %d)" % [label, live_at, friend_at])
	if spec.end == "skip": _check(skipped, "%s: Skip to end was pressed while the live pip dozed" % label)
	_check(screen.mode == "bloom" and screen.ending_flow.plays == 0, "%s: the finish blooms, no ending yet (%s)" % [label, screen.mode])
	guard = 0
	while screen.mode not in ["review", "error"] and guard < 400:
		screen._process(0.1)
		await process_frame
		guard += 1

## Runs the screen's frames until its finished card, playing any ending to its end.
func _to_card(screen: Node, label: String) -> void:
	var guard := 0
	while screen.mode != "complete" and guard < 2000:
		guard += 1
		if screen.mode == "watch":
			screen._physics_process(FRAME)
			continue
		if screen.ending_flow.playing():
			_check(screen.mode == EndingFlow.MODE, "%s: the ending plays in the world" % label)
			if screen.ending_flow._player.holding(): screen.ending_flow._player.answer()
			screen.ending_flow._player.advance(0.25)
			continue
		screen._process(0.1)
		await process_frame
	_check(screen.mode == "complete" and screen.ending_flow.plays == 1, "%s: the ending played exactly once, then the finished card (%s, %d)" % [label, screen.mode, screen.ending_flow.plays])
	# With the story on, an item the scene lost does not lie there again; off, all is as it always was.
	if str(screen.chapter_key) == FALLS: _check(screen.world.item_node("pipsport").visible != Index.story_on(), "%s: what floated off stays gone only in the story" % label)

## The pause card's Back over a closing turn being watched: a still card, the finale owed.
func _back_to_lobby(screen: Node, label: String) -> void:
	for _tick in 10: screen._physics_process(FRAME)
	screen._pause()
	screen._back_out()
	_check(screen.mode == "complete" and screen.ending_flow.owed() and not screen.ending_flow.playing() and screen.ending_flow.plays == 0, "%s: Back reaches a still card with the ending owed (%s)" % [label, screen.mode])

## The card offers the ending again and plays it; drawn again, the card starts
## nothing by itself; Back leaves the screen.
func _watch_again_and_leave(screen: Node, label: String) -> void:
	_check(screen.room_page.room_fact("ending", "", {}), "%s: the finished card offers Watch the ending" % label)
	screen._show_ready()
	await _settle(screen)
	_check(screen.mode == "complete" and screen.ending_flow.plays == 1, "%s: the card drawn again starts no ending (%s, %d)" % [label, screen.mode, screen.ending_flow.plays])
	screen._watch_ending()
	_check(screen.ending_flow.playing() and screen.ending_flow.plays == 2, "%s: Watch the ending plays it again" % label)
	while screen.ending_flow.playing():
		if screen.ending_flow._player.holding(): screen.ending_flow._player.answer()
		screen.ending_flow._player.advance(0.25)
	_check(screen.mode == "complete", "%s: then the card again" % label)
	var buttons: Array = screen.find_children("*", "Button", true, false).filter(func(button: Button) -> bool: return button.is_visible_in_tree() and (button.name == "CardHome" or str(button.get_meta("action_id", "")) == "back"))
	_check(not buttons.is_empty(), "%s: the card shows, with its way Home" % label)
	if screen.online_session != null:
		# A room's screen hands back to Main (Solo's goes Home, which this test has none of).
		var left := [false]
		screen.closed.connect(func() -> void: left[0] = true)
		screen._leave()
		_check(left[0] and screen.mode == "leaving", "%s: the finished room leaves normally" % label)
	await _close(screen)

func _settle(screen: Node) -> void:
	var guard := 0
	while screen.mode == "turn_wait" and guard < 400:
		screen._process(0.1)
		await process_frame
		guard += 1

# A room ----------------------------------------------------------------------

func _room() -> void:
	var started := Time.get_ticks_msec()
	var played := Witness.play(FOG, Witness.routes(FOG))
	var witnessed := Time.get_ticks_msec() - started
	if not _check(str(played.error).is_empty(), "room: the level plays through (%s)" % played.error): return
	var stages: Array = played.pairs.map(func(pair: Dictionary) -> Array: return pair.turns)
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	var server := Server.new(FOG, ROOM, HOST, GUEST)
	var sessions := {}
	for player: String in [HOST, GUEST]:
		sessions[player] = await _session(server, player)
		if sessions[player] == null: return
	var closing: Dictionary = stages[-1][-1]
	# The turns left for the screens (room_lost leaves one more, sent by hand).
	var left := 2 if lost_turn else 1
	for stage in range(stages.size()):
		for turn in range(stages[stage].size()):
			if stage == stages.size() - 1 and turn >= stages[stage].size() - left: continue
			var recorded: Dictionary = stages[stage][turn]
			var mover: RefCounted = sessions[HOST if recorded.player_slot == "p0" else GUEST].coordinator
			if not _check(await mover.refresh() and mover.my_turn() and await mover.commit(recorded), "room: stage %d turn %d is taken (%s)" % [stage + 1, turn + 1, mover.last_code]): return
	var closer: String = HOST if closing.player_slot == "p0" else GUEST
	var friend: String = GUEST if closer == HOST else HOST
	if lost_turn or lost_closing:
		await _room_lost(server, sessions, closer, friend, stages[-1])
	elif late:
		await _room_late(server, sessions[closer], closing)
	elif room_again:
		var mover: RefCounted = sessions[closer].coordinator
		if not _check(await mover.refresh() and mover.my_turn() and await mover.commit(closing), "room: the closing turn is taken (%s)" % mover.last_code): return
		await sessions[friend].coordinator.refresh()
		await _room_again(sessions[friend])
	else: await _room_closing(sessions[closer], sessions[friend], closing)
	# The witness is most of a room's time (Fog Marsh's three stages, played turn by turn).
	print("room: %d ms (witness %d ms)" % [Time.get_ticks_msec() - started, witnessed])
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)

## A stage's closer leaves the level over the talk about it, and opens it again once the friend has played the next stage's
## first turn: Play still brings that talk, in its own stage, then the friend's turn.
func _room_stage_talk(confirmed_late: bool) -> void:
	var label := "room-talk-late" if confirmed_late else "room-talk"
	var played := Witness.play(FOG, Witness.routes(FOG))
	if not _check(str(played.error).is_empty(), "room talk: the level plays through (%s)" % played.error): return
	var stages: Array = played.pairs.map(func(pair: Dictionary) -> Array: return pair.turns)
	var done := str(stages[0][-1].stage_id)
	var file := FileAccess.open(directory.path_join("fog_marsh.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"id": "fog-marsh", "scenes": [{"trigger": "stage_done:" + done, "status": "keep", "when": "The stage is done.", "lines": [{"speaker": "orange", "mood": "joy", "place": "panel", "text": ["Placeholder."]}]}]}))
	file.close()
	TalkScript.folder = directory + "/"
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	var server := Server.new(FOG, ROOM, HOST, GUEST)
	var sessions := {}
	for player: String in [HOST, GUEST]:
		sessions[player] = await _session(server, player)
		if sessions[player] == null: return
	var closing: Dictionary = stages[0][-1]
	for recorded: Dictionary in stages[0].slice(0, -1):
		var mover: RefCounted = sessions[HOST if recorded.player_slot == "p0" else GUEST].coordinator
		if not _check(await mover.refresh() and mover.my_turn() and await mover.commit(recorded), "room talk: a turn is taken (%s)" % mover.last_code): return
	var closer: String = HOST if closing.player_slot == "p0" else GUEST
	var friend: String = GUEST if closer == HOST else HOST
	await sessions[closer].coordinator.refresh()
	var screen := await _open_screen(FOG, null, sessions[closer], label)
	screen._begin()
	for _tick in GUARD:
		if screen.mode != "watch": break
		screen._physics_process(FRAME)
	if screen._glancing: screen._end_glance()
	for frame: Dictionary in screen.sim.get_script().expand_recording_inputs(closing):
		if screen.mode == "play": screen.advance_input(frame)
	for _frame in 400:
		if screen.mode == "review": break
		screen._process(0.1)
		await process_frame
	if not _check(screen.mode == "review", "room talk: the stage's last turn reaches its review (%s)" % screen.mode): return
	server.lose_reply = confirmed_late
	await screen._accept()
	if confirmed_late:
		_check(await screen.journey.reconcile(), "room talk: Check again confirms the turn")
		screen._show_ready()
		_check(screen.mode == "online_waiting" and not screen.level_talk.talking(), "room talk: confirmed late, the friend's turn is waited for (%s)" % screen.mode)
	else:
		_check(screen.level_talk.talking(), "room talk: the stage over, it is talked about (%s)" % screen.mode)
		screen._pause()
		screen._back_out()
	await _close(screen)
	var other: RefCounted = sessions[friend].coordinator
	if not _check(await other.refresh() and other.my_turn() and await other.commit(stages[1][0]), "room talk: the friend starts the next stage (%s)" % other.last_code): return
	await sessions[closer].coordinator.refresh()
	screen = await _open_screen(FOG, null, sessions[closer], label)
	_check(screen.mode == "ready" and not screen.level_talk.talking(), "room talk: opened again, it waits in the lobby (%s)" % screen.mode)
	# Once as on a phone, where the turn is replayed on the worker behind the wait card.
	screen.set_process(confirmed_late)
	screen._begin()
	if confirmed_late:
		_check(screen.mode == "turn_wait" and not screen.level_talk.talking(), "room talk: Play waits behind the card for the replay (%s)" % screen.mode)
		var from := Time.get_ticks_msec()
		while screen.mode == "turn_wait" and Time.get_ticks_msec() - from < 120000: await process_frame
		screen.set_process(false)
	if _check(screen.level_talk.talking() and str(screen.sim.snapshot().stage_id) == done, "room talk: Play brings the talk in its own stage (%s)" % screen.mode):
		await _hear(screen)
		_check(screen.mode == "play" and str(screen.sim.snapshot().stage_id) != done and int(screen.sim.tick) == 0, "room talk: then the next stage starts (%s)" % screen.mode)
		_check(_stage_marks(screen).is_empty(), "room talk: had, nothing of it is kept (%s)" % str(_stage_marks(screen)))
		# One a turn that is no longer where the room stands owed goes too.
		screen.level_talk.run.seen.forget("fog-marsh:stage_done:" + done)
		screen.level_talk.owe_stage_talk(done, "gone")
		screen.journey._replace = {"origin": screen.journey._state.snapshot, "room": screen.journey._state.snapshot}
		_check(screen._owed_stage().is_empty() and _stage_marks(screen).size() == 1, "room talk: a turn being played again keeps what is owed (%s)" % str(_stage_marks(screen)))
		screen.journey._replace = {}
		_check(_stage_marks(screen).size() == 1 and screen._owed_stage().is_empty() and _stage_marks(screen).is_empty(), "room talk: a turn taken back owes nothing (%s)" % str(_stage_marks(screen)))
	await _close(screen)
	TalkScript.folder = TalkScript.FOLDER
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)

## A room of a level with no ending scene, finished by the friend while this phone was away: its last talks play, held for the
## lobby and for leaving like any finale, and only once. A finished room this phone never saw unfinished (it was over before
## the level had talks) opens on its card, though the level's opening was heard since.
func _room_last_talks() -> void:
	var played := Witness.play(PLAIN, Witness.routes(PLAIN))
	if not _check(str(played.error).is_empty(), "last talks: the level plays through (%s)" % played.error): return
	var turns: Array = []
	for pair: Dictionary in played.pairs: turns.append_array(pair.turns)
	var closing: Dictionary = turns.pop_back()
	var scenes := ["open", "stage_done:" + str(closing.stage_id), "done"].map(func(moment: String) -> Dictionary:
		return {"trigger": moment, "status": "keep", "when": "A moment.", "lines": [{"speaker": "orange", "mood": "joy", "place": "panel", "text": ["Placeholder."]}]})
	var file := FileAccess.open(directory.path_join("first_steps.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"id": "first-steps", "scenes": scenes}))
	file.close()
	TalkScript.folder = directory + "/"
	var story := OS.get_environment(Index.STORY_ENV)
	OS.set_environment(Index.STORY_ENV, "1")
	StampBook.use_path(directory.path_join("stamps.json"))
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	var server := Server.new(PLAIN, ROOM, HOST, GUEST)
	var sessions := {}
	for player: String in [HOST, GUEST]:
		sessions[player] = await _session(server, player)
		if sessions[player] == null: return
	for recorded: Dictionary in turns: await _commit(sessions, recorded)
	var friend: RefCounted = sessions[GUEST if closing.player_slot == "p0" else HOST]
	await friend.coordinator.refresh()
	await _close(await _open_screen(PLAIN, null, friend, "last-talks"))
	await _commit(sessions, closing)
	await friend.coordinator.refresh()
	for time in ["at first", "after leaving"]:
		var screen := await _open_screen(PLAIN, null, friend, "last-talks")
		await _settle(screen)
		if not _check(screen.level_talk.talking() and screen.level_talk.run.on() == "first-steps:stage_done:" + str(closing.stage_id), "last talks: the room opened %s, the last stage's talk plays (%s)" % [time, screen.mode]): break
		screen._pause()
		screen._back_out()
		_check(screen.mode == "complete" and not screen.level_talk.talking() and screen.ending_flow.owed(), "last talks: Back reaches a still card with it owed (%s)" % screen.mode)
		if time == "after leaving":
			screen._go_on_to_finale()
			await _settle(screen)
			await _hear(screen)
			_check(screen.level_talk.talking() and screen.level_talk.run.on() == "first-steps:done", "last talks: then the closing talk (%s)" % screen.level_talk.run.on())
			await _hear(screen)
			_check(screen.mode == "complete" and not screen.ending_flow.owed(), "last talks: heard, the card comes (%s)" % screen.mode)
		await _close(screen)
	await _opens_on_card(friend, "last-talks", "heard once, it is not said again")
	StampBook.use_path(directory.path_join("no-stamps.json"))
	var seen := EndingSeen.new(directory.path_join("talks-last-talks-old.json"))
	seen.mark("first-steps:open")
	await _opens_on_card(friend, "last-talks-old", "a room over before the talks opens on its card")
	OS.set_environment(Index.STORY_ENV, story)
	StampBook.use_path(StampBook.PATH)
	TalkScript.folder = TalkScript.FOLDER
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)

func _commit(sessions: Dictionary, recorded: Dictionary) -> void:
	var mover: RefCounted = sessions[HOST if recorded.player_slot == "p0" else GUEST].coordinator
	_check(await mover.refresh() and mover.my_turn() and await mover.commit(recorded), "last talks: a turn is taken (%s)" % mover.last_code)

func _opens_on_card(session: RefCounted, label: String, message: String) -> void:
	var screen := await _open_screen(PLAIN, null, session, label)
	await _settle(screen)
	_check(screen.mode == "complete" and not screen.level_talk.talking() and not screen.ending_flow.owed(), "last talks: %s (%s)" % [message, screen.mode])
	await _close(screen)

## The talk on screen, skipped and seen out.
func _hear(screen: Node) -> void:
	var heard: String = screen.level_talk.run.on()
	screen.level_talk.run.skip()
	for _step in 400:
		if screen.mode != "talk" or screen.level_talk.run.on() not in ["", heard]: return
		screen._process(0.1)
		if is_instance_valid(screen.level_talk.shot): screen.level_talk.shot._process(0.1)
		await process_frame

## The marks of stage talks still to be given.
func _stage_marks(screen: Node) -> Array:
	return screen.level_talk.run.seen.levels().filter(func(id: String) -> bool: return ":after:" in id)

## The closer's phone plays the closing turn and its ending; the friend's phone,
## waiting in the room, plays it back, then the same ending and card.
func _room_closing(closer: RefCounted, friend: RefCounted, closing: Dictionary) -> void:
	for session: RefCounted in [closer, friend]: await session.coordinator.refresh()
	var playing := await _open_screen(FOG, null, closer, "room-closer")
	var waiting := await _open_screen(FOG, null, friend, "room-friend")
	_check(playing.mode == "ready" and waiting.mode == "online_waiting", "room: the closer is on its ready card, the friend waits (%s, %s)" % [playing.mode, waiting.mode])
	await _play_closing(playing, closing, {"end": "play", "last": ""}, "room closer")
	if not _check(playing.mode == "review", "room closer: the closing turn reaches its review (%s)" % playing.mode): return
	await playing._accept()
	await _to_card(playing, "room closer")
	_check(playing.journey.chapter_complete(), "room closer: the room is finished")
	# The friend's poll finds the finished room: the closing turn plays back, then the ending.
	_check(await waiting.journey.refresh() and waiting.journey.chapter_complete(), "room friend: the poll reads the finished room")
	waiting._show_ready()
	_check(waiting.mode == "watch" and waiting.ending_flow.plays == 0, "room friend: the friend's closing turn plays back first (%s)" % waiting.mode)
	# Back to the lobby over that turn, then Continue: it plays again from there.
	_back_to_lobby(waiting, "room friend")
	var buttons: Array = waiting.find_children("*", "Button", true, false).filter(func(button: Button) -> bool: return button.is_visible_in_tree() and not button.is_queued_for_deletion() and button.text == "Continue")
	if not _check(buttons.size() == 1, "room friend: the card offers Continue"): return
	buttons[0].pressed.emit()
	_check(waiting.mode == "watch", "room friend: Continue plays the closing turn again (%s)" % waiting.mode)
	# Left from the lobby instead: opening the finished room again still plays that turn, then the ending, once.
	_back_to_lobby(waiting, "room friend again")
	waiting._leave()
	await _close(waiting)
	waiting = await _open_screen(FOG, null, friend, "room-friend")
	await _settle(waiting)
	_check(waiting.mode == "watch" and waiting.ending_flow.unwatched(), "room friend: opening it again plays the closing turn first (%s)" % waiting.mode)
	_check(waiting.world.slot_looks.has("p0") and waiting.world.slot_looks.has("p1"), "room friend: both pips are dressed for that turn (%s)" % str(waiting.world.slot_looks.keys()))
	await _to_card(waiting, "room friend")
	_check(not waiting.ending_flow.unwatched(), "room friend: seen to its end, it is owed no more")
	_check(Canonical.same(waiting.sim.snapshot().get("players", {}), playing.sim.snapshot().get("players", {})), "room: both phones end on the same world")
	await _watch_again_and_leave(waiting, "room friend")
	await _watch_again_and_leave(playing, "room closer")

## The closing turn saved with its reply lost, then Check again on the same
## screen: the ending is owed, so Back over it reaches the lobby and Continue
## plays it.
func _room_late(server: RefCounted, closer: RefCounted, closing: Dictionary) -> void:
	await closer.coordinator.refresh()
	var screen := await _open_screen(FOG, null, closer, "room-late")
	await _play_closing(screen, closing, {"end": "play", "last": ""}, "room late")
	if not _check(screen.mode == "review", "room late: the closing turn reaches its review (%s)" % screen.mode): return
	server.lose_reply = true
	await screen._accept()
	_check(await screen.journey.reconcile() and screen.journey.chapter_complete(), "room late: Check again reads the finished room")
	screen._show_ready()
	_check(screen.ending_flow.playing() and screen.ending_flow.owed(), "room late: the ending plays, and is owed (%s)" % screen.mode)
	screen._pause()
	screen._back_out()
	_check(screen.mode == "complete" and screen.ending_flow.owed() and not screen.ending_flow.playing(), "room late: Back reaches a still card with the ending owed (%s)" % screen.mode)
	screen.ending_flow.plays = 0
	screen._go_on_to_finale()
	await _to_card(screen, "room late")
	await _close(screen)

## A turn whose reply was lost, the room opened again and Check again tapped
## once the room is finished. lost_turn: the turn before the closing one, which
## the friend then played, so it plays back first. lost_closing: the closing
## turn itself, this player's own finish, with nothing to play back.
func _room_lost(server: RefCounted, sessions: Dictionary, closer: String, friend: String, turns: Array) -> void:
	var sender: String = closer if lost_closing else friend
	var mover: RefCounted = sessions[sender].coordinator
	if not _check(await mover.refresh() and mover.my_turn(), "lost reply: the sender's turn (%s)" % mover.last_code): return
	server.lose_reply = true
	await mover.commit(turns[-1] if lost_closing else turns[-2])
	if not _check(not mover.pending().is_empty(), "lost reply: the turn is kept as still sending"): return
	var screen := await _open_screen(FOG, null, sessions[sender], "room-lost-closing" if lost_closing else "room-lost")
	_check(screen.mode == "online_waiting", "lost reply: the room opens on its waiting card (%s)" % screen.mode)
	if not lost_closing:
		var other: RefCounted = sessions[closer].coordinator
		if not _check(await other.refresh() and other.my_turn() and await other.commit(turns[-1]), "lost reply: the friend closes the room (%s)" % other.last_code): return
	_check(await screen.journey.reconcile() and screen.journey.chapter_complete(), "lost reply: Check again reads the finished room (%s)" % mover.last_code)
	screen._show_ready()
	if lost_closing: _check(screen.mode != "watch" and screen._ending_due and screen.ending_flow.owed() and not screen.ending_flow.unwatched(), "lost reply: the closing turn is the sender's own finish, not played back, its ending owed (%s)" % screen.mode)
	else: _check(screen.mode == "watch", "lost reply: the friend's closing turn plays back first (%s)" % screen.mode)
	await _close(screen)

## The finished room opened again later, and its replays watched: the ending
## waits for its button.
func _room_again(session: RefCounted) -> void:
	var again := await _open_screen(FOG, null, session, "room-again")
	await _settle(again)
	_check(again.mode == "complete" and again.ending_flow.plays == 0, "room: the finished room opened again shows its card with no ending (%s)" % again.mode)
	again.replay_pair_index = again._pairs().size() - 1
	again._play_collection_pair()
	var guard := 0
	while again.mode in ["replay", "bloom", "turn_wait"] and guard < GUARD:
		again._physics_process(FRAME)
		again._process(FRAME)
		if guard % 30 == 0: await process_frame
		guard += 1
	await _settle(again)
	_check(again.mode == "complete" and again.ending_flow.plays == 0, "room: its last stage replayed ends on the card, no ending by itself (%s, %d)" % [again.mode, again.ending_flow.plays])
	await _close(again)


func _session(server: RefCounted, player: String) -> RefCounted:
	var api := RoomApi.new()
	api.player_id = player
	api.server = server
	root.add_child(api)
	var identity := Online.Identity.new()
	identity.player = player
	_identities.append(identity)
	var session := Session.new(api, identity.get_value, Online.MemoryStore.new())
	var opened: bool = await session.load_lobby() and await session.open_room(ROOM)
	if not _check(opened, "room: %s opens the room (%s)" % [player.left(1), session.last_error]): return null
	return session

# Screens ---------------------------------------------------------------------

func _open_screen(chapter: String, journey: RefCounted, session: RefCounted, label: String) -> Node:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 360)
	root.add_child(viewport)
	var screen := Preview.new()
	screen.chapter_key = chapter
	if session != null:
		screen.online_session = session
		screen.reaction_photos_enabled = false
	else:
		screen.journey = journey
		journey.load_data()
	screen.turn_tries = TurnTries.new(directory.path_join("tries-%s.json" % label))
	screen.settings = {"haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false, "skip_waits": false}
	var flow := CountingFlow.new(screen)
	flow.seen = EndingSeen.new(directory.path_join("seen-%s.json" % label))
	screen.ending_flow = flow
	screen.level_talk.run.seen.path = directory.path_join("talks-%s.json" % label)
	screen.level_talk.notes.path = directory.path_join("notes-%s.json" % label)
	viewport.add_child(screen)
	screen.set_physics_process(false)
	for frame in range(3): await process_frame
	var frames := 0
	while screen._journal_loader != null and frames < 1200:
		await process_frame
		frames += 1
	screen.set_process(false)
	screen.memory_wait.skip_budget_usec = 1 << 40
	return screen

func _close(screen: Node) -> void:
	if not is_instance_valid(screen): return
	screen.get_parent().queue_free()
	for frame in range(2): await process_frame

func _check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)
	return condition
