extends "res://tests/ability_witness.gd"
## This phone's own copy of typed chat (services/typed_chat_keep.gd) and the lines it puts over a replay
## (presentation/replay_chat.gd in shared_replay_view.gd): what is kept and what never is, a report, a block and a
## deletion removing it, and the text staying out of recordings and the leaderboard submit.
const TypedChat = preload("res://services/typed_chat.gd")
const Keep = preload("res://services/typed_chat_keep.gd")
const ReplayChat = preload("res://presentation/replay_chat.gd")
const View = preload("res://presentation/shared_replay_view.gd")
const Collection = preload("res://services/shared_replay_collection.gd")
const CheckpointPairs = preload("res://services/checkpoint_pairs.gd")
const Leaderboards = preload("res://services/leaderboard_client.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const ChatLines = preload("res://core/physical/chat_lines.gd")
const HOST := "HHHHHHHHHHHHHHHHHHHHHH"
const GUEST := "GGGGGGGGGGGGGGGGGGGGGG"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
const BOARD_ROOM := "BBBBBBBBBBBBBBBBBBBBBB"
## Words no file, request or recording but the kept copy may hold.
const SECRET := "zebra-umbrella"
const FINAL := "first-steps-v2-final-checkpoint"

class Api extends Node:
	var player_id := HOST
	var device_token := "synthetic-token"
	var base_url := "https://example.invalid"
	var replies: Array = []
	var sent: Array = []
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		sent.append({"method": method, "path": path, "body": body.duplicate(true)})
		return replies.pop_front() if not replies.is_empty() else {"ok": false, "status": 0, "code": "no_reply"}

class Owner extends RefCounted:
	func identity() -> Dictionary: return {"ready": true, "player_id": HOST, "epoch": 1}

func _suite() -> String:
	return "typed_replay"

func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(message)

## A Callable holds no reference to it, so the suite does.
var _owner := Owner.new()

func _run() -> void:
	level = Level.definition()
	Keep.root = "user://room-chat-test-%d" % Time.get_ticks_usec()
	TypedChat.clear()
	await _keeping()
	_turns_and_removal()
	_leaks_nowhere()
	await _in_the_replay()
	await _leaderboard_submit()
	for owner: String in [HOST, GUEST]: Keep.erase_owner(owner)
	DirAccess.remove_absolute(Keep.root)
	TypedChat.clear()
	print("AFTER YOU TYPED CHAT REPLAY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _message(id: int, text: String, revision: int = -1, tick: int = -1, mine := false) -> Dictionary:
	var message := {"id": id, "mine": mine, "text": text, "at": 1700000000000 + id}
	if revision >= 0: message["place"] = {"revision": revision} if tick < 0 else {"revision": revision, "tick": tick}
	return message

func _view(messages: Array) -> Dictionary:
	return {"schema_version": 1, "tier": "friends", "seat_ready": true, "messages": messages}

func _texts(owner: String = HOST, room: String = ROOM) -> Array:
	return Keep.read(owner, room).messages.map(func(message: Dictionary) -> String: return message.text)

func _keeping() -> void:
	TypedChat.absorb(ROOM, _view([_message(1, "placed", 0, 5), _message(2, "lobby")]), HOST)
	_check(_texts() == ["placed"], "Only a line with a place is kept: a room page message is in no replay")
	for first: int in [3, 43]:
		var batch: Array = []
		for id in range(first, first + 40): batch.append(_message(id, "m%d" % id, 1, id))
		TypedChat.absorb(ROOM, _view(batch), HOST)
	_check(_texts().size() == 81 and TypedChat.messages(ROOM).size() == 40, "The phone's copy outlasts the server's last 40")
	TypedChat.absorb(ROOM, _view([_message(3, "m3", 1, 3)]), HOST)
	_check(_texts().size() == 81, "A line served again is not kept twice")
	_check(_texts(GUEST).is_empty(), "Only the player it was served to has it")
	# Sent: kept once the server took it, never when the filter refused it.
	var api := Api.new()
	var typed := TypedChat.new(api)
	api.replies.append({"ok": false, "status": 422, "code": "chat_filtered"})
	var refused: Dictionary = await typed.send(ROOM, "rude words", "", {"revision": 2, "tick": 1})
	_check(not refused.ok and not "rude words" in _texts(), "A refused message is not saved")
	api.replies.append({"ok": true, "data": {"message": _message(90, "sent", 2, 1, true), "tier": "friends"}})
	await typed.send(ROOM, "sent", "", {"revision": 2, "tick": 1})
	_check(_texts()[-1] == "sent", "A sent message is saved")
	api.free()
	# Bounded.
	var many: Array = []
	for id in range(100, 100 + Keep.MAX_MESSAGES + 20): many.append(_message(id, "x".repeat(200), 3, 1))
	Keep.keep(GUEST, ROOM, many)
	var size := FileAccess.get_file_as_bytes(Keep.root.path_join(GUEST).path_join(ROOM + ".json")).size()
	_check(_texts(GUEST).size() <= Keep.MAX_MESSAGES and size <= Keep.MAX_BYTES, "The file is bounded (%d bytes)" % size)
	Keep.erase_owner(GUEST)
	_check(not DirAccess.dir_exists_absolute(Keep.root.path_join(GUEST)), "An erased identity's copies go whole")

func _turns_and_removal() -> void:
	Keep.erase_owner(HOST)
	TypedChat.clear()
	var a := "a".repeat(64)
	var b := "b".repeat(64)
	var room := {"revision": 3, "host_id": HOST, "guest_id": GUEST, "open_turns": {"turn_hashes": [a]}, "recording_a": null}
	Keep.note_reply(HOST, ROOM, room)
	Keep.note_reply(HOST, ROOM, {"receipt": {"recording_hash": b, "accepted_revision": 4}})
	room.revision = 9
	Keep.note_reply(HOST, ROOM, room)
	var held := Keep.read(HOST, ROOM)
	_check(held.peer == GUEST and int(held.turns[a]) == 3 and int(held.turns[b]) == 4, "A turn keeps the lowest revision it was seen at, and a receipt names it")
	TypedChat.absorb(ROOM, _view([_message(1, "during a", 2, 4), _message(2, "during b", 3, 4), _message(3, "mine", 3, 6, true), _message(4, "early", 0, 1)]), HOST)
	held = Keep.read(HOST, ROOM)
	var during := func(turn: String, first: bool) -> Array: return Keep.of_turn(held, turn, first).map(func(message: Dictionary) -> String: return message.text)
	_check(during.call(a, false) == ["during a"] and during.call(a, true) == ["during a", "early"] and during.call(b, false) == ["during b", "mine"], "A line belongs to the turn made from its revision")
	TypedChat.hide_local(ROOM, 2)
	_check(not "during b" in _texts(), "A reported line leaves the saved copy at once")
	TypedChat.absorb(ROOM, _view([_message(2, "during b", 3, 4)]), HOST)
	_check(not "during b" in _texts(), "A read while the report is on its way does not put it back")
	TypedChat.unhide_local(ROOM, 2)
	_check("during b" in _texts(), "A report that did not go out leaves the line")
	Keep.drop_blocked(HOST, [GUEST])
	_check(_texts() == ["mine"], "A blocked player's lines leave the saved copy; your own stay")
	Keep.drop_turns(HOST, ROOM, [b])
	TypedChat.clear()
	TypedChat.absorb(ROOM, _view([_message(3, "mine", 3, 6, true)]), HOST)
	_check(_texts().is_empty(), "A deleted replay takes its lines, and a later read does not bring them back")

func _turn(id_slot: String, hash_value: String, duration: int, handoff: int) -> Dictionary:
	return {"recording_hash": hash_value, "player_slot": id_slot, "duration_ticks": duration, OpenTurns.HANDOFF_TICK: handoff}

func _leaks_nowhere() -> void:
	Keep.erase_owner(HOST)
	var turns := [_turn("p0", "c".repeat(64), 100, 0), _turn("p1", "d".repeat(64), 80, 0), _turn("p0", "e".repeat(64), 60, 30)]
	for index in range(3): Keep.note_reply(HOST, ROOM, {"receipt": {"recording_hash": turns[index].recording_hash, "accepted_revision": index + 1}})
	Keep.keep(HOST, ROOM, [_message(1, "one", 0, 40), _message(2, "two", 1, 10), _message(3, "end", 1), _message(4, "three", 2, 5)])
	var chat := ReplayChat.new()
	chat.open(HOST, ROOM)
	chat.begin(turns, 1, true)
	_check(chat._due == {41: [["p0", "one"]], 11: [["p1", "two"]], 80: [["p1", "end"]]}, "Each line falls on the tick after it was said, on its turn's pip, one without a tick at the turn's end (%s)" % str(chat._due))
	chat.begin(turns, 2, true)
	_check(chat._due == {6: [["p0", "three"]], 50: [["p1", "end"]]}, "Beside a later turn the friend's lines go on from the hand-off (%s)" % str(chat._due))
	chat.open(HOST, "")
	chat.begin(turns, 1, true)
	_check(chat._due.is_empty(), "A leaderboard run has no typed lines")
	# The recording: a turn played while the copy holds typed lines carries its quick line and nothing typed.
	var sim := _sim(level)
	sim.chat_enabled = true
	_wear(sim, "")
	sim.step({ChatLines.USE: [1]})
	TypedChat.absorb(ROOM, _view([_message(9, SECRET, 1, int(sim.tick))]), HOST)
	for _tick in range(40): sim.step({})
	var record: Dictionary = sim.export_recording()
	_check(record.has(ChatLines.RECORD_KEY) and not JSON.stringify(record).contains(SECRET), "Typed text never enters a recording")

func _in_the_replay() -> void:
	Keep.erase_owner(HOST)
	var checkpoint: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/%s.json" % FINAL))
	var pair: Dictionary = CheckpointPairs.pairs(Registry.FIRST_STEPS, checkpoint, 0)[0]
	var entry := {"schema_version": 1, "room": {"family": "chapter", "room_id": ROOM, "host_id": HOST, "guest_id": GUEST, "chapter_key": Registry.FIRST_STEPS, "title": "First Steps"}, "pair": pair}
	var turns: Array = OpenTurns.pair_turns(pair)
	for index in range(turns.size()): Keep.note_reply(HOST, ROOM, {"receipt": {"recording_hash": turns[index].recording_hash, "accepted_revision": index + 1}})
	Keep.keep(HOST, ROOM, [_message(1, SECRET, turns.size() - 1, 3)])
	var before := JSON.stringify(entry)
	var api := Api.new()
	root.add_child(api)
	var view := View.new()
	view.entry = entry
	view.api = api
	view.identity = _owner.identity
	view.settings = {"sound": false, "haptics": false, "reduced_motion": true}
	root.add_child(view)
	while view.mode in ["ready", "loading", "preparing"]: await process_frame
	view.set_physics_process(false)
	view._stretch = View._stretches(turns).size() - 1
	view._start_part()
	var slot := str(turns[-1].player_slot)
	_check(view.replay_chat._due.has(4) and view.replay_chat.bubbles._shown.is_empty(), "The room's replay holds the line for its tick")
	for _tick in range(4): view._step()
	_check(is_instance_valid(view.replay_chat.bubbles._shown.get(slot)), "The typed line shows over its pip in the live bubble (%s)" % view.mode)
	view.replay_chat.clear()
	view.replay_chat.note({"tick": 999, "events": ["chat:%s:1" % slot]})
	_check(is_instance_valid(view.replay_chat.bubbles._shown.get(slot)), "A recorded quick line shows in the replay")
	_check(JSON.stringify(entry) == before and api.sent.is_empty(), "Showing it changes no replay part and asks the server nothing")
	var collection := Collection.new(api, _owner.identity)
	collection._owner = HOST
	collection._forget_typed_lines(entry)
	_check(_texts().is_empty(), "Deleting the replay deletes its lines")
	view.queue_free()
	api.queue_free()
	await process_frame

func _leaderboard_submit() -> void:
	Keep.keep(HOST, BOARD_ROOM, [_message(1, SECRET, 0, 1)])
	OpenTurnStore.erase_owner(HOST)
	var store := OpenTurnStore.new(HOST, BOARD_ROOM)
	var stage: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/sleeping-lighthouse-v3-final-checkpoint.json"))
	var final := stage
	while stage.get("proof") is Dictionary and not stage.proof.is_empty():
		for turn: Dictionary in stage.proof.turns: store.keep_turn(int(stage.stage_index) - 1, turn)
		store.keep_checkpoint(stage)
		stage = stage.proof.checkpoint
	store.keep_final(final)
	var api := Api.new()
	var boards := Leaderboards.new(api, HOST)
	await boards.post_room(BOARD_ROOM, Registry.resolve(final))
	_check(api.sent.size() == 1 and api.sent[0].body.has("checkpoint") and not JSON.stringify(api.sent).contains(SECRET), "The leaderboard submit carries the run and no typed text")
	OpenTurnStore.erase_owner(HOST)
	api.free()
