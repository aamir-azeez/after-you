extends "res://tests/test_relay_online.gd"
## A replay of an online room plays only while the room it was captured from is
## still the one on screen. Any change to the identity, the room coordinator or
## its members retires it before another tick, and replay never sends, writes
## or hides a pending turn.
const OpenTurns = preload("res://core/physical/open_turns.gd")

func _run() -> void:
	for name: String in FakeApi.TURNS[0] + FakeApi.TURNS[1]:
		fixtures[name] = FakeApi.fixture(name)
	await _authority_changes()
	await _pending_turn()
	await _finished_room()
	await _finished_scene()
	OpenTurnStore.erase_owner(HOST)
	await create_timer(0.5).timeout
	print("Online replay authority: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

## The host's room at the start of stage `index`: one finished pair to replay from the second stage on.
func _room_case(index: int) -> Dictionary:
	var api := _api()
	api.exists = true
	api.joined = true
	api.play_to(index, 0)
	# The phone played the stages before, so it holds their turns.
	OpenTurnStore.erase_owner(HOST)
	var held := OpenTurnStore.new(HOST, ROOM)
	for done: int in range(index):
		for name: String in FakeApi.TURNS[done]: _check(held.keep_turn(done, fixtures[name]), "The phone keeps its copy of "+name)
	var identity := Identity.new()
	var store := MemoryStore.new()
	var session := Session.new(api,identity.get_value,store)
	_check(await session.load_lobby() and await session.open_room(ROOM),"The room opens")
	var preview := Preview.new()
	preview.online_session = session
	preview.settings = {"haptics":false,"reduced_motion":true}
	root.add_child(preview)
	preview.set_process(false)
	preview.set_physics_process(false)
	return {"api":api,"identity":identity,"store":store,"session":session,"preview":preview}

func _dispose(c: Dictionary) -> void:
	c.preview.queue_free()
	c.api.queue_free()
	await process_frame

func _authority_changes() -> void:
	for change: String in ["identity","coordinator","coordinator_generation","members"]:
		var c := await _room_case(1)
		var preview: Node = c.preview
		var coordinator: RefCounted = c.session.coordinator
		_check(preview._pairs().size() == 1,"The finished first stage can be replayed")
		preview.replay_pair_index = 0
		preview._play_collection_pair()
		for _frame in range(8): preview._physics_process(1.0/30.0)
		preview._pause()
		var cursor: int = preview.replay_cursor
		var native: String = preview.sim.state_hash()
		var writes: int = c.store.writes
		var calls: int = c.api.calls.size()
		match change:
			"identity": c.identity.epoch += 1
			"coordinator": c.session.coordinator = null
			"coordinator_generation": _check(coordinator.bind_room(ROOM),"Binding the same room again starts a new coordinator generation")
			"members": coordinator._state.snapshot.guest_id = null
		preview._resume_replay()
		preview._physics_process(1.0/30.0)
		_check(preview.replay_cursor == cursor and preview.sim.state_hash() == native and not preview.running,"The paused replay plays no further frame after a "+change+" change")
		_check(c.api.calls.size() == calls and c.store.writes == writes,"Noticing a "+change+" change sends and writes nothing")
		_check(preview._room_context_lost and preview._replay_context.is_empty(),"A "+change+" change retires the replay before another tick")
		await _dispose(c)

## A finished room the server no longer answers for keeps its replays; Watch replay on a duel's result starts them by
## itself, and a duel ending under a room already played to its end leaves it where it is.
func _finished_room() -> void:
	var c := await _room_case(1)
	var preview: Node = c.preview
	var coordinator: RefCounted = c.session.coordinator
	var held := OpenTurnStore.new(HOST, ROOM)
	for name: String in FakeApi.TURNS[1]: _check(held.keep_turn(1, fixtures[name]), "The phone keeps its copy of "+name)
	c.api.play_to(2, 0)
	await coordinator.refresh()
	_check(coordinator.chapter_complete(),"The room is finished")
	c.api.room_failure = {"ok":false,"status":410,"code":"replay_transferred"}
	_check(not await coordinator.refresh() and coordinator.last_code == "replay_transferred","The server no longer serves it")
	preview._play_replays()
	_check(preview.mode == "replay" and not preview._room_context_lost,"Replays still plays it: %s" % preview.mode)
	preview._show_completed()
	preview.watch_replays(true)
	await process_frame
	await process_frame
	_check(preview.mode == "replay" and preview.replay_pair_index == 0,"Watch replay starts the replays by itself: %s" % preview.mode)
	# Away, nobody tapped: the replay waits for the app to be in front again.
	preview._show_completed()
	preview.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	preview.watch_replays(true)
	await process_frame
	await process_frame
	_check(preview.backgrounded and preview.mode == "complete","Away it neither starts nor counts as in front: %s" % preview.mode)
	preview.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await process_frame
	await process_frame
	_check(preview.mode == "replay" and preview.replay_pair_index == 0,"Back in front it starts: %s" % preview.mode)
	preview.duel_ended(preview._room_id())
	_check(not preview._duel_over and not preview._leaving,"A finished room is not closed by its duel ending")
	await _dispose(c)

## Opening a finished room sets its last turn up on a worker behind the wait card, and the phone that just closed it
## shows the turn it played. Either way no stage is replayed in one frame, though the room's checkpoint holds its turns
## only by hash.
func _finished_scene() -> void:
	var c := await _room_case(1)
	var preview: Node = c.preview
	var coordinator: RefCounted = c.session.coordinator
	var held := OpenTurnStore.new(HOST, ROOM)
	for name: String in FakeApi.TURNS[1]: _check(held.keep_turn(1, fixtures[name]), "The phone keeps its copy of "+name)
	var started: Dictionary = coordinator.checkpoint()
	c.api.play_to(2, 0)
	await coordinator.refresh()
	_check(coordinator.chapter_complete() and not coordinator.checkpoint().has("proof"),"The finished room's checkpoint is flat")
	preview.set_process(true)
	preview._show_completed()
	_check(preview._scene_thread != null and preview.mode == "turn_wait","Its last turn is set up on a worker behind the wait card: %s" % preview.mode)
	for _frame in range(3000):
		if preview.mode == "complete": break
		await process_frame
	var last: Dictionary = preview._pairs()[-1]
	_check(preview.mode == "complete" and preview._holds_final_turn(last, preview.sim),"The card follows on that turn: %s" % preview.mode)
	preview._show_ready()
	_check(preview._scene_thread == null and preview.mode == "complete","Drawn again, the card shows that scene at once: %s" % preview.mode)
	preview.prior = OpenTurns.closing_memory(last).prior.duplicate(true)
	preview.checkpoint = started.duplicate(true)
	_check(preview._started_final_turn(last),"The phone that played the last turn shows it at once")
	preview.checkpoint = Registry.initial_checkpoint(preview.chapter_key)
	_check(not preview._started_final_turn(last),"A turn from another checkpoint is not taken for it")
	await _dispose(c)

func _pending_turn() -> void:
	var c := await _room_case(0)
	var preview: Node = c.preview
	c.api.drop_next = true
	_check(c.session.coordinator.save_draft(fixtures["relay-a"]) and not await c.session.coordinator.commit(fixtures["relay-a"]) and not c.session.coordinator.pending().is_empty(),"The room holds a turn whose reply was lost")
	var pending: Dictionary = c.session.coordinator.pending()
	var saved := Canonical.digest(c.store.values)
	var calls: int = c.api.calls.size()
	preview._start_replay(fixtures["relay-a"],FakeApi.fixture("initial-checkpoint"),{})
	for _frame in range(8): preview._physics_process(1.0/30.0)
	_check(c.api.calls.size() == calls and Canonical.digest(c.store.values) == saved,"Replay sends nothing and writes nothing")
	_check(Canonical.same(c.session.coordinator.pending(),pending),"Replay never retries, rewrites or clears the pending turn")
	await _dispose(c)
