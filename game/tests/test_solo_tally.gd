extends SceneTree
## The phone's solo tally (services/solo_tally.gd) and how it rides on the clear-claims request
## (services/pollen_client.gd):
## - counting goes on while the server does not take it; only sending waits;
## - ticks and finished chapters are kept and survive a restart; a corrupt file reads as empty;
## - one send carries at most the time since the last confirmed send; the rest waits for a later one;
## - the saved solo turns' time from before is carried over once, never on a brand new install;
## - one send has one sequence number, and a send with no confirmed reply goes again unchanged;
## - it goes with a clear claim that goes anyway, or alone once SEND_EVERY has passed, never otherwise;
## - a first clear that still waits for its own claim is not counted twice;
## - which screen ticks are solo play time (relay_preview.gd counts_solo_time): a talk, its bubbles,
##   an ending film and the friend's turn count; pause, the app in the background, cards, Watch
##   replays from a list and online rooms do not.
const SoloTally = preload("res://services/solo_tally.gd")
const Preview = preload("res://relay_preview.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const Client = preload("res://services/pollen_client.gd")

const ME := "aaaaaaaaaaaaaaaaaaaaaa"
const NOW := 1800000000

var checks := 0
var failures := 0
var _paths: Array[String] = []

class Api extends Node:
	var base_url := "https://tally.example.test"

class Fake extends RefCounted:
	var tree: SceneTree
	var sent: Array = []
	var replies: Array = []
	func call_it(method: int, path: String, body: Dictionary) -> Dictionary:
		sent.append({"method": method, "path": path, "body": body.duplicate(true)})
		await tree.process_frame
		var reply: Variant = replies.pop_front() if not replies.is_empty() else {"ok": false, "code": "connection_interrupted"}
		return reply.call(body) if reply is Callable else reply

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_counting()
	_sequence()
	_allowance()
	_file()
	_carry()
	_screen_time()
	await _rides()
	for path: String in _paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	print("AFTER YOU SOLO TALLY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _path() -> String:
	var path := "user://test-solo-tally-%s.json" % Crypto.new().generate_random_bytes(6).hex_encode()
	_paths.append(path)
	return path

func _counting() -> void:
	var tally := SoloTally.new(_path())
	tally.add_time(100)
	tally.record_finish("first-steps")
	_check(tally.take(NOW, true).is_empty(), "Off: nothing is sent")
	tally.set_on(true)
	tally.add_time(50)
	tally.add_time(-5)
	tally.record_finish("Bad Id")
	tally.record_finish("rolling-home")
	tally.add_time(7)
	tally.record_finish("first-steps")
	var body := tally.take(NOW, true)
	_check(body.ticks == 157 and body.plays == {"first-steps": 2, "rolling-home": 1} and body.seq == 1, "What was played while off is sent once on; a bad level id is ignored")
	_check(tally.take(NOW, false).seq == 1, "Nothing new is made while a send waits for its reply")

func _sequence() -> void:
	var tally := SoloTally.new(_path())
	tally.set_on(true)
	_check(tally.take(NOW, true).is_empty(), "Nothing to say, nothing sent")
	_add(tally, "first-steps", 30)
	_check(tally.take(NOW, false).seq == 1, "The first tally is due at once")
	tally.confirm(1.0, NOW)
	_add(tally, "first-steps", 30)
	_check(tally.take(NOW + 60, false).is_empty(), "A new count waits for SEND_EVERY when no claim goes")
	_check(tally.take(NOW + SoloTally.SEND_EVERY, false).seq == 2, "It is due after SEND_EVERY")
	tally.confirm(1, NOW)
	_check(tally.take(NOW, false).seq == 2, "A reply for another seq confirms nothing")
	tally.confirm(2, NOW + SoloTally.SEND_EVERY)
	_add(tally, "first-steps", 30)
	_check(tally.take(NOW + SoloTally.SEND_EVERY + 120, true).seq == 3, "A clear claim that goes anyway takes it along")
	var held := SoloTally.new(tally.path)
	_check(held.take(NOW, false) == {"seq": 3, "ticks": 30, "plays": {"first-steps": 1}}, "A restart resends the same send, same seq")
	var claimed := SoloTally.new(_path())
	claimed.set_on(true)
	_add(claimed, "first-steps", 20)
	_add(claimed, "rolling-home", 20)
	_add(claimed, "rolling-home", 20)
	var waiting := func(level: String) -> bool: return level == "first-steps" or level == "rolling-home"
	var body := claimed.take(NOW, true, waiting)
	_check(body.ticks == 60 and body.plays == {"rolling-home": 1}, "A first clear still waiting for its own claim is not counted twice")
	var dropped := SoloTally.new(_path())
	dropped.set_on(true)
	dropped.record_finish("first-steps")
	_check(dropped.take(NOW, true, waiting).is_empty() and dropped.take(NOW, true).is_empty(), "A game its first clear claim counts is never sent later either")

## Ticks and, when `level` is set, one finished game of it.
static func _add(tally: RefCounted, level: String, ticks: int) -> void:
	tally.add_time(ticks)
	if not level.is_empty(): tally.record_finish(level)

func _allowance() -> void:
	var tally := SoloTally.new(_path())
	tally.set_on(true)
	tally.add_time(30)
	tally.take(NOW, false)
	tally.confirm(1, NOW)
	# Two hours played offline, sent with a claim ten minutes after the last confirmed send.
	tally.add_time(2 * 3600 * SoloTally.TICK_RATE)
	var early := tally.take(NOW + 600, true)
	_check(early.ticks == (600 - SoloTally.MARGIN) * SoloTally.TICK_RATE, "One send carries at most the time since the last confirmed send")
	tally.confirm(early.seq, NOW + 600)
	var later := tally.take(NOW + 600 + 3 * 3600, false)
	_check(later.ticks == 2 * 3600 * SoloTally.TICK_RATE - early.ticks, "The rest goes in a later send, none of it lost")
	tally.confirm(later.seq, NOW + 600 + 3 * 3600)
	_check(tally.take(NOW + 10 * 86400, true).is_empty(), "Nothing is left once it all went")
	var fresh := SoloTally.new(_path())
	fresh.set_on(true)
	fresh.add_time(SoloTally.MAX_TICKS)
	_check(fresh.take(NOW, false).ticks == (SoloTally.FIRST_SPAN - SoloTally.MARGIN) * SoloTally.TICK_RATE, "A first send carries at most the server's first week")
	var skewed := SoloTally.new(_path())
	skewed.set_on(true)
	skewed.add_time(10)
	skewed.take(NOW, false)
	skewed.confirm(1, NOW)
	skewed.add_time(SoloTally.TICK_RATE * 7200)
	_check(skewed.take(NOW - 86400, true).is_empty(), "A clock set back sends nothing at once")
	_check(skewed.take(NOW - 86400 + SoloTally.SEND_EVERY, false).ticks == (SoloTally.SEND_EVERY - SoloTally.MARGIN) * SoloTally.TICK_RATE, "and the wait runs again from the new clock instead of stalling")

func _screen_time() -> void:
	var counts: Callable = Preview.counts_solo_time
	_check(counts.call("play", false, false, true), "A live solo turn counts")
	_check(not counts.call("play", false, false, false), "A turn that is not running (being checked, a card coming) does not count")
	_check(counts.call("watch", false, false, true), "The other pip's last turn played back counts")
	_check(counts.call("talk", false, false, false), "A story talk holding the level counts, its turn stopped")
	_check(counts.call("bubble_tail", false, false, false), "The last bubbles of a finished turn count")
	_check(counts.call("ending", false, false, false), "An ending film counts")
	_check(not counts.call("paused", false, false, false), "The pause card does not count")
	_check(not counts.call("paused", false, false, true), "A paused turn does not count, even while it was running")
	_check(not counts.call("play", false, true, true), "The app in the background does not count")
	_check(not counts.call("talk", false, true, false), "A talk with the app in the background does not count")
	_check(not counts.call("play", true, false, true), "An online room does not count, live turn or not")
	_check(not counts.call("ending", true, false, false), "An online room's ending does not count")
	_check(not counts.call("replay", false, false, true), "A Watch replay opened from a list does not count")
	for card: String in ["ready", "review", "complete", "bloom", "drowning", "loading", "error"]:
		_check(not counts.call(card, false, false, true), "The %s card does not count" % card)

func _file() -> void:
	var path := _path()
	var tally := SoloTally.new(path)
	tally.set_on(true)
	_add(tally, "first-steps", 40)
	tally.carry_saved(false, [])
	var again := SoloTally.new(path)
	_check(again.is_on() and again.carried() and again.take(NOW, true).ticks == 40, "The count survives a restart")
	for bad: String in ["not json", "{\"schema_version\":1,\"on\":true,\"next_seq\":1,\"sent_at\":0,\"open\":{\"ticks\":-1,\"plays\":{}},\"pending\":{}}", "{\"schema_version\":1,\"on\":true,\"next_seq\":1,\"sent_at\":0,\"open\":{\"ticks\":1,\"plays\":{\"Bad Id\":1}},\"pending\":{}}"]:
		var broken := _path()
		var file := FileAccess.open(broken, FileAccess.WRITE)
		file.store_string(bad)
		file.close()
		var read := SoloTally.new(broken)
		_check(not read.is_on() and not read.carried() and read.take(NOW, true).is_empty(), "A corrupt file reads as empty")

## A journal file as relay_journey.gd keeps it, and a kept attempt beside it (attempt_archive.gd).
func _journal(path: String, relay: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "generation": 1, "relay": relay}))
	file.close()

func _carry() -> void:
	var journal := _path()
	_journal(journal, {"pairs": [{"a": {"duration_ticks": 300}, "b": {"duration_ticks": 200}, "passes": [{"duration_ticks": 50}]}], "a": {"duration_ticks": 40}, "passes": [{"duration_ticks": 10}], "draft": {"duration_ticks": 999}})
	var archive := journal + ".attempt-" + "ab".repeat(32) + ".json"
	_paths.append(archive)
	var file := FileAccess.open(archive, FileAccess.WRITE)
	file.store_string(JSON.stringify({"archive_version": 1, "relay": {"pairs": [{"a": {"duration_ticks": 100}, "b": {"duration_ticks": SoloTally.MAX_SAVED_TURN + 1}}], "a": {}}}))
	file.close()
	var unreadable := _path()
	file = FileAccess.open(unreadable, FileAccess.WRITE)
	file.store_string("not json")
	file.close()
	_check(SoloTally.saved_ticks([journal, unreadable, _path()]) == 700, "Saved turns' ticks: pairs, passes, the open turn and kept attempts; drafts, absurd turns and bad files add nothing")
	# A phone from 0.9.0: its count holds 0.9.0's kept turns still unsent, and those are in the journals already.
	var path := _path()
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema_version": 1, "on": true, "next_seq": 2, "sent_at": NOW - 86400, "open": {"ticks": 200, "plays": {}}, "pending": {}}))
	file.close()
	var tally := SoloTally.new(path)
	_check(not tally.carried(), "A count from 0.9.0 has not carried its saved turns yet")
	# Two calls in one go carry once, and the main thread never waits for the journals.
	tally.carry_saved(true, [journal])
	_check(not tally.carried(), "The saved turns are read on a worker thread")
	await tally.carry_saved(true, [journal])
	while not tally.carried(): await process_frame
	_check( tally.take(NOW, false).ticks == 700, "The saved turns are carried once, less what the count already held")
	var restored := SoloTally.new(_path())
	restored.set_on(true)
	await restored.carry_saved(false, [journal])
	_check(restored.carried() and restored.take(NOW, false).is_empty(), "A brand new install carries nothing over")

func _store(api: Node) -> Dictionary:
	var wallet := PollenWallet.new(_path())
	wallet.set_enabled(api.base_url, ME, true)
	wallet.note_wallet(api.base_url, ME, {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0})
	var tally := SoloTally.new(_path())
	tally.set_on(true)
	var api_fake := Fake.new()
	api_fake.tree = self
	var client: RefCounted = Client.new(api, func() -> Dictionary: return {"server": api.base_url, "owner": ME}, api_fake.call_it, wallet)
	client.solo_tally = tally
	return {"wallet": wallet, "tally": tally, "fake": api_fake, "client": client}

func _settle(client: RefCounted) -> void:
	for i in range(40):
		if not client.sending(): return
		await process_frame

static func _counted(body: Dictionary) -> Dictionary:
	return {"ok": true, "data": {"schema_version": 1.0, "tally": {"seq": body.tally.seq}, "results": []}}

func _rides() -> void:
	var api := Api.new()
	root.add_child(api)
	# Alone, when due; a lost reply sends the same seq again; the confirmed one is gone.
	var t := _store(api)
	_add(t.tally, "first-steps", 90)
	t.fake.replies = [{"ok": false, "code": "connection_interrupted"}, _counted]
	t.client.flush()
	await _settle(t.client)
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 2 and t.fake.sent[0].path == "/v1/pollen/clear-claims" and t.fake.sent[0].body == t.fake.sent[1].body, "A lost reply sends the same tally again")
	_check(t.fake.sent[1].body.claims == [] and t.fake.sent[1].body.tally == {"seq": 1, "ticks": 90, "plays": {}}, "Alone it carries no claims, and leaves out the game its first clear claim counts")
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 2, "Once counted, a flush sends nothing more")
	# Not due again until SEND_EVERY, and no claim to ride on.
	_add(t.tally, "first-steps", 10)
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 2, "Not due: nothing is sent on a flush")
	# Ten minutes on, so the ride may carry what was played since (SoloTally.allowance).
	t.tally._sent_at -= 600
	# With a clear claim that goes anyway.
	t.wallet.queue_clear(api.base_url, ME, "level:rolling-home")
	t.fake.replies = [func(body: Dictionary) -> Dictionary: return {"ok": true, "data": {"schema_version": 1.0, "tally": {"seq": body.tally.seq}, "results": [{"level_id": "rolling-home", "status": "refused", "code": "full_journey_required"}]}}]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 3 and t.fake.sent[2].body.claims == [{"level_id": "rolling-home"}] and t.fake.sent[2].body.tally.seq == 2, "It rides on a clear claim that goes anyway")
	_check(t.wallet.cleared(api.base_url, ME, "level:rolling-home") and t.tally.take(NOW + 1000000000, true).is_empty(), "The claim settled and the tally was confirmed")
	# A server that takes no tally (no tally in the reply) keeps it for later and costs one request.
	var u := _store(api)
	_add(u.tally, "first-steps", 5)
	u.fake.replies = [{"ok": true, "data": {"schema_version": 1.0, "results": []}}]
	u.client.flush()
	await _settle(u.client)
	_check(u.fake.sent.size() == 1 and not u.tally.take(NOW, false).is_empty(), "No confirmation: kept, and no loop")
	# Off: nothing counted, nothing sent.
	var o := _store(api)
	o.tally.set_on(false)
	_add(o.tally, "first-steps", 5)
	o.client.flush()
	await _settle(o.client)
	_check(o.fake.sent.is_empty(), "Off: nothing is sent")
	api.queue_free()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
