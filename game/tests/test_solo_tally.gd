extends SceneTree
## The phone's solo tally (services/solo_tally.gd) and how it rides on the clear-claims request
## (services/pollen_client.gd):
## - nothing is counted or sent while the server does not take it;
## - ticks and finished chapters are kept per level and survive a restart; a corrupt file reads as empty;
## - one send has one sequence number, and a send with no confirmed reply goes again unchanged;
## - it goes with a clear claim that goes anyway, or alone once SEND_EVERY has passed, never otherwise;
## - a first clear that still waits for its own claim is not counted twice.
const SoloTally = preload("res://services/solo_tally.gd")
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
	_file()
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
	tally.record("first-steps", 100, true)
	_check(tally.take(NOW, true).is_empty(), "Off: nothing is counted")
	tally.set_on(true)
	tally.record("first-steps", 100, false)
	tally.record("first-steps", 50, true)
	tally.record("Bad Id", 10, true)
	tally.record("rolling-home", 7, true)
	tally.record("first-steps", -5, true)
	var body := tally.take(NOW, true)
	_check(body.ticks == 157 and body.plays == {"first-steps": 2, "rolling-home": 1} and body.seq == 1, "Ticks and finished chapters per level; a bad level id is ignored")
	_check(tally.take(NOW, false).seq == 1, "Nothing new is made while a send waits for its reply")

func _sequence() -> void:
	var tally := SoloTally.new(_path())
	tally.set_on(true)
	_check(tally.take(NOW, true).is_empty(), "Nothing to say, nothing sent")
	tally.record("first-steps", 30, true)
	_check(tally.take(NOW, false).seq == 1, "The first tally is due at once")
	tally.confirm(1.0, NOW)
	tally.record("first-steps", 30, true)
	_check(tally.take(NOW + 60, false).is_empty(), "A new count waits for SEND_EVERY when no claim goes")
	_check(tally.take(NOW + SoloTally.SEND_EVERY, false).seq == 2, "It is due after SEND_EVERY")
	tally.confirm(1, NOW)
	_check(tally.take(NOW, false).seq == 2, "A reply for another seq confirms nothing")
	tally.confirm(2, NOW + SoloTally.SEND_EVERY)
	tally.record("first-steps", 30, true)
	_check(tally.take(NOW + SoloTally.SEND_EVERY + 1, true).seq == 3, "A clear claim that goes anyway takes it along")
	var held := SoloTally.new(tally.path)
	_check(held.take(NOW, false) == {"seq": 3, "ticks": 30, "plays": {"first-steps": 1}}, "A restart resends the same send, same seq")
	var claimed := SoloTally.new(_path())
	claimed.set_on(true)
	claimed.record("first-steps", 20, true)
	claimed.record("rolling-home", 20, true)
	claimed.record("rolling-home", 20, true)
	var body := claimed.take(NOW, true, func(level: String) -> bool: return level == "first-steps" or level == "rolling-home")
	_check(body.ticks == 60 and body.plays == {"rolling-home": 1}, "A first clear still waiting for its own claim is not counted twice")

func _file() -> void:
	var path := _path()
	var tally := SoloTally.new(path)
	tally.set_on(true)
	tally.record("first-steps", 40, true)
	var again := SoloTally.new(path)
	_check(again.is_on() and again.take(NOW, true).ticks == 40, "The count survives a restart")
	for bad: String in ["not json", "{\"schema_version\":1,\"on\":true,\"next_seq\":1,\"sent_at\":0,\"open\":{\"ticks\":-1,\"plays\":{}},\"pending\":{}}", "{\"schema_version\":1,\"on\":true,\"next_seq\":1,\"sent_at\":0,\"open\":{\"ticks\":1,\"plays\":{\"Bad Id\":1}},\"pending\":{}}"]:
		var broken := _path()
		var file := FileAccess.open(broken, FileAccess.WRITE)
		file.store_string(bad)
		file.close()
		var read := SoloTally.new(broken)
		_check(not read.is_on() and read.take(NOW, true).is_empty(), "A corrupt file reads as empty")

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
	t.tally.record("first-steps", 90, true)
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
	t.tally.record("first-steps", 10, true)
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 2, "Not due: nothing is sent on a flush")
	# With a clear claim that goes anyway.
	t.wallet.queue_clear(api.base_url, ME, "level:rolling-home")
	t.fake.replies = [func(body: Dictionary) -> Dictionary: return {"ok": true, "data": {"schema_version": 1.0, "tally": {"seq": body.tally.seq}, "results": [{"level_id": "rolling-home", "status": "refused", "code": "unsupported_chapter"}]}}]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 3 and t.fake.sent[2].body.claims == [{"level_id": "rolling-home"}] and t.fake.sent[2].body.tally.seq == 2, "It rides on a clear claim that goes anyway")
	_check(t.wallet.cleared(api.base_url, ME, "level:rolling-home") and t.tally.take(NOW + 1000000000, true).is_empty(), "The claim settled and the tally was confirmed")
	# A server that takes no tally (no tally in the reply) keeps it for later and costs one request.
	var u := _store(api)
	u.tally.record("first-steps", 5, true)
	u.fake.replies = [{"ok": true, "data": {"schema_version": 1.0, "results": []}}]
	u.client.flush()
	await _settle(u.client)
	_check(u.fake.sent.size() == 1 and not u.tally.take(NOW, false).is_empty(), "No confirmation: kept, and no loop")
	# Off: nothing counted, nothing sent.
	var o := _store(api)
	o.tally.set_on(false)
	o.tally.record("first-steps", 5, true)
	o.client.flush()
	await _settle(o.client)
	_check(o.fake.sent.is_empty(), "Off: nothing is sent")
	api.queue_free()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
