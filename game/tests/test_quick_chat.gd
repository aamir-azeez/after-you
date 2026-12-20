extends "res://tests/ability_witness.gd"
## Quick chat (core/physical/chat_lines.gd): the one phrase table, the recorded
## line (header, frames, errors), the rules' cooldown and cap, the friend's replay
## showing the same line on the same tick, and the line changing nothing in the
## world or its state hash.
const ChatLines = preload("res://core/physical/chat_lines.gd")
const QuickChat = preload("res://services/quick_chat.gd")

func _suite() -> String:
	return "chat"

func _say(sim: RefCounted, args: Array) -> bool:
	var slot := str(sim.active_slot)
	var state: Dictionary = sim.step({ChatLines.USE: args})
	return state.events.any(func(event: String) -> bool: return event.begins_with("chat:" + slot + ":"))

func _chat() -> void:
	# The table.
	var ids: Array = ChatLines.PHRASES.map(func(entry: Dictionary) -> int: return int(entry.id))
	_check(ids.size() == 15 and ids.size() == ChatLines.PHRASES.reduce(func(found: Dictionary, entry: Dictionary) -> Dictionary:
		found[entry.id] = true
		return found, {}).size(), "Fifteen phrases, each id once")
	_check(ChatLines.phrases_on(ChatLines.TAB_HELLO).size() == 8 and ChatLines.phrases_on(ChatLines.TAB_PLANS).size() == 7 and ChatLines.phrases_on(ChatLines.TAB_HELLO).size() <= 8, "Hello fills the 4 x 2 grid and Plans fits in it")
	_check(ChatLines.text_of([1]) == "Hi!" and ChatLines.text_of([12, 1]) == "Wait 10 sec" and ChatLines.text_of([12, 4]) == "Wait 60 sec" and ChatLines.text_of([12]).is_empty() and ChatLines.text_of([1, 0]).is_empty() and ChatLines.text_of([99]).is_empty() and ChatLines.text_of([12, 5]).is_empty() and ChatLines.text_of([1.5]).is_empty(), "Words come from the table; only Wait a bit takes a step, 0 to 4")
	_check(ChatLines.code_of([12, 3]) == "12:3" and ChatLines.parse_code("12:3") == [12, 3] and ChatLines.parse_code("1") == [1] and ChatLines.parse_code("01").is_empty() and ChatLines.parse_code("12").is_empty() and ChatLines.parse_code("1:0").is_empty() and ChatLines.parse_code("").is_empty() and ChatLines.parse_code(5).is_empty(), "A line's wire form is id or id:step, plain decimals")
	# The header.
	var uses := [[10, 1], [100, 12, 2]]
	var header := ChatLines.header(uses)
	_check(header == "10:1,100:12:2" and ChatLines.parse_uses(header) == uses and ChatLines.parse_uses("").is_empty() and ChatLines.parse_uses("10:1,").is_empty() and ChatLines.parse_uses("10").is_empty(), "A header is one string of tick:id(:step)")
	_check(ChatLines.header_error(header, 200).is_empty() and ChatLines.header_error(header, 100) == "Invalid chat.", "A line must fall inside the turn")
	var bad := ["", "10:1,50:2", "10:99", "10:12", "10:1:0", "010:1", "100:1,10:2", " 10:1", "10:1,100:12:9"]
	_check(bad.all(func(value: String) -> bool: return ChatLines.header_error(value, 1000) == "Invalid chat."), "An empty, too close, unknown, stepless, misspelt or unordered header is refused")
	var nine := ",".join(range(9).map(func(index: int) -> String: return "%d:1" % (index * 90)))
	_check(ChatLines.header_error(nine, 2000) == "Invalid chat." and ChatLines.header_error(",".join(range(8).map(func(index: int) -> String: return "%d:1" % (index * 90))), 2000).is_empty(), "Eight lines a turn, no more")
	var frames := ChatLines.expand_frames({ChatLines.RECORD_KEY: header}, range(200).map(func(_each: Variant) -> Dictionary: return {}))
	_check(frames[10][ChatLines.USE] == [1] and frames[100][ChatLines.USE] == [12, 2] and not frames[11].has(ChatLines.USE), "The header goes back onto the frames, each on its tick")
	var Primitives: GDScript = load("res://core/physical/recording_primitives.gd")
	_check(Primitives.valid_input({ChatLines.USE: [12, 1]}) and not Primitives.valid_input({ChatLines.USE: [12]}) and not Primitives.valid_input({ChatLines.USE: "hi"}), "An input's line is checked")
	# A room that does not read chat records nothing.
	var closed := _sim(level)
	_wear(closed, "")
	_say(closed, [1])
	_still(closed, 20)
	_check(not _export(closed).has(ChatLines.RECORD_KEY), "Without a chat room a line is ignored and not recorded")
	# A chat room: cooldown, cap, the record and its replay.
	var plain := _sim(level)
	_wear(plain, "")
	_until(plain, 400)
	var sim := _sim(level)
	sim.chat_enabled = true
	_wear(sim, "")
	_check(sim.chat_wait() == 0, "Nothing said: no wait")
	_still(sim, 4)
	_check(_say(sim, [1]), "A line is taken")
	var said_at := int(sim.tick) - 1
	_check(sim.chat_wait() == ChatLines.COOLDOWN_TICKS - 1 or sim.chat_wait() == ChatLines.COOLDOWN_TICKS, "Just said, it waits 3 s (%d)" % sim.chat_wait())
	_still(sim, 20)
	_check(not _say(sim, [2]), "A line inside the cooldown is not taken")
	_still(sim, ChatLines.COOLDOWN_TICKS - 22)
	_check(_say(sim, [12, 2]), "A line after the cooldown is taken")
	while int(sim.tick) < 400 and not sim.finished: sim.step({})
	var record := _export(sim)
	_check(str(record.get(ChatLines.RECORD_KEY, "")) == "%d:1,%d:12:2" % [said_at, said_at + ChatLines.COOLDOWN_TICKS], "The record keeps the two lines (%s)" % str(record.get(ChatLines.RECORD_KEY)))
	_check(record.final_state_hash == _export(plain).final_state_hash and sim.state_hash() == plain.state_hash(), "A line changes nothing in the world or its hash")
	_check(_replays(record).valid, "A turn with lines replays (%s)" % str(_replays(record).get("error", "")))
	# Lines are presentation: a line changed and hashed again is another valid turn (nothing in the world depends on it),
	# but one changed under the old hash is refused, so a stored turn cannot be edited.
	var edited: Dictionary = record.duplicate(true)
	edited[ChatLines.RECORD_KEY] = "%d:1,%d:12:3" % [said_at, said_at + ChatLines.COOLDOWN_TICKS]
	_check(not _replays(edited).valid, "A line changed under the old hash does not replay")
	_check(_replays(_rehashed(edited.duplicate(true))).valid, "The same change hashed again is another turn with the same world")
	var malformed: Dictionary = record.duplicate(true)
	malformed[ChatLines.RECORD_KEY] = "5:99"
	_check(_replays(_rehashed(malformed)).get("error", "") == "Invalid chat.", "A malformed chat key is refused")
	# Eight a turn.
	var talker := _sim(level)
	talker.chat_enabled = true
	_wear(talker, "")
	var taken := 0
	for _attempt in range(9):
		if _say(talker, [1]): taken += 1
		_still(talker, ChatLines.COOLDOWN_TICKS)
	_check(taken == ChatLines.MAX_LINES and talker.chat_wait() == -1, "At most eight lines a turn (%d)" % taken)
	# The friend's replay says the same line on the same tick, live or on a retry of the watch.
	var friend := _sim(level, record)
	var again := _sim(level, record)
	var seen: Array = []
	var seen_again: Array = []
	for _tick in range(400):
		if friend.finished or again.finished: break
		for event: String in friend.step({}).events: if event.begins_with("chat:"): seen.append([int(friend.tick) - 1, event])
		for event: String in again.step({}).events: if event.begins_with("chat:"): seen_again.append([int(again.tick) - 1, event])
	var other := "p1" if str(sim.active_slot) == "p0" else "p0"
	_check(seen.size() == 2 and seen == seen_again and seen[0][1] == "chat:%s:1" % str(sim.active_slot) and seen[1][1] == "chat:%s:12:2" % str(sim.active_slot) and seen[0][0] == said_at, "The friend's replay shows the same lines on the same ticks (%s, partner slot %s)" % [str(seen), other])
	# Settings and the end line.
	_check(QuickChat.enabled({}) and QuickChat.enabled({"quick_chat": true}) and not QuickChat.enabled({"quick_chat": false}), "Quick chat is on unless the player turned it off")
	QuickChat.clear_picks()
	QuickChat.pick_line("run", [5])
	_check(QuickChat.picked_line("run") == [5] and QuickChat.picked_line("other").is_empty(), "The end line is kept per run")
	QuickChat.pick_line("run", [5])
	_check(QuickChat.picked_line("run").is_empty(), "Picking it again takes it back")
	QuickChat.pick_line("run", [12])
	_check(QuickChat.picked_line("run").is_empty(), "A line the table does not allow is no pick")
	QuickChat.clear_picks()
