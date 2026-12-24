extends SceneTree
## Sending Pollen claims and reading the wallet (services/pollen_client.gd),
## through a fake transport as the display name tests do:
## - nothing is sent while the server has not said Pollen is on;
## - claims go four to a request, one request at a time, and a flush asked for
##   while one is out runs after it, never beside it;
## - credited claims keep their receipts, refused ones go, and a failed request
##   or a server pause keeps them for the next flush;
## - the wallet is read only when this phone has none, or when its wardrobe
##   came under another offered tag than the server's now (an item released,
##   or a read from before tags): then once, so a friend's item shows here;
## - a server that keeps answering "retry" costs a few requests, not a loop;
## - an answer that arrives after the player changed is not recorded.
const PollenWallet = preload("res://services/pollen_wallet.gd")
const Client = preload("res://services/pollen_client.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const Outfit = preload("res://services/outfit.gd")

# Synthetic ids only.
const ME := "aaaaaaaaaaaaaaaaaaaaaa"
const OTHER := "bbbbbbbbbbbbbbbbbbbbbb"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"

var checks := 0
var failures := 0
var _paths: Array[String] = []

class Api extends Node:
	var base_url := "https://pollen.example.test"
	var player_id := "aaaaaaaaaaaaaaaaaaaaaa"

## A transport that answers from a queue, one frame later, and counts how
## many requests are out at once.
class Fake extends RefCounted:
	var tree: SceneTree
	var sent: Array = []
	var replies: Array = []
	var out := 0
	var most_out := 0
	func call_it(method: int, path: String, body: Dictionary) -> Dictionary:
		sent.append({"method": method, "path": path, "body": body.duplicate(true)})
		out += 1
		most_out = maxi(most_out, out)
		await tree.process_frame
		await tree.process_frame
		out -= 1
		var reply: Variant = replies.pop_front() if not replies.is_empty() else {"ok": false, "code": "connection_interrupted"}
		return reply.call(body) if reply is Callable else reply

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await _off()
	await _claims()
	await _one_at_a_time()
	await _failures()
	await _rate_limited()
	_saved_on_the_way_out()
	await _wallet_read()
	await _bounded()
	await _identity_change()
	await _first_clears()
	await _solo_finishes()
	await _solo_repeat_offline()
	await _rejected_claim()
	await _wardrobe_offered()
	Catalog.set_offered([])
	for path: String in _paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	print("AFTER YOU POLLEN CLIENT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _store() -> RefCounted:
	var path := "user://test-pollen-client-%s.json" % Crypto.new().generate_random_bytes(6).hex_encode()
	_paths.append(path)
	return PollenWallet.new(path)

static func _hash(n: int) -> String:
	return ("%x" % n).lpad(64, "0")

static func _receipt(earned: int, balance: int) -> Dictionary:
	return {"schema_version": 1.0, "earned": float(earned), "balance": float(balance), "clears": [],
		"turn": {"kind": "bank", "base": 89.0, "bonuses": [], "bonus_percent": 0.0, "amount": 89.0, "bloom": 1.0, "bloom_extra": 0.0, "boost_percent": 0.0, "boost": 0.0, "total": float(earned)}}

## The claims route's answer: each claim credited with `earned`, in order.
static func _credited(earned: int) -> Callable:
	return func(body: Dictionary) -> Dictionary:
		var results: Array = []
		var balance := 0
		for claim: Dictionary in body.claims:
			balance += earned
			results.append({"room_id": claim.room_id, "recording_hash": claim.recording_hash, "status": "credited", "receipt": _receipt(earned, balance)})
		return {"ok": true, "data": {"schema_version": 1.0, "results": results}}

static func _wallet(balance: int) -> Dictionary:
	return {"ok": true, "data": {"schema_version": 1.0, "balance": float(balance), "earned": float(balance), "bank": 12.0}}

func _setup(enabled: bool = true) -> Dictionary:
	var api := Api.new()
	root.add_child(api)
	var store := _store()
	var fake := Fake.new()
	fake.tree = self
	var who := {"owner": ME}
	var scope := func() -> Dictionary: return {"server": api.base_url, "owner": who.owner}
	var client: RefCounted = Client.new(api, scope, fake.call_it, store)
	if enabled: store.set_enabled(api.base_url, ME, true)
	return {"api": api, "store": store, "fake": fake, "client": client, "who": who}

func _settle(client: RefCounted) -> void:
	for i in range(40):
		if not client.sending(): return
		await process_frame

func _off() -> void:
	var t := _setup(false)
	t.store.queue_claim(t.api.base_url, ME, ROOM, _hash(1))
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.is_empty(), "While Pollen is off nothing is sent, even a claim waiting")
	t.api.queue_free()

func _claims() -> void:
	var t := _setup()
	t.store.note_wallet(t.api.base_url, ME, {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0})
	for n in range(1, 7): t.store.queue_claim(t.api.base_url, ME, ROOM, _hash(n))
	t.fake.replies = [_credited(89), _credited(89)]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 2 and t.fake.sent[0].path == "/v1/pollen/turn-claims" and t.fake.sent[0].method == HTTPClient.METHOD_POST, "Six claims go in two requests")
	_check(t.fake.sent[0].body.claims.size() == 4 and t.fake.sent[1].body.claims.size() == 2, "four to a request")
	_check(t.fake.sent[0].body == {"schema_version": 1, "claims": [{"room_id": ROOM, "recording_hash": _hash(1)}, {"room_id": ROOM, "recording_hash": _hash(2)}, {"room_id": ROOM, "recording_hash": _hash(3)}, {"room_id": ROOM, "recording_hash": _hash(4)}]}, "The body is the contract's")
	_check(t.store.claims(t.api.base_url, ME).is_empty() and not t.store.result_for(t.api.base_url, ME, ROOM, _hash(6)).is_empty(), "Each credited claim keeps its receipt and stops waiting")
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 2, "Nothing waiting and a wallet kept: a flush sends nothing")
	t.api.queue_free()

func _one_at_a_time() -> void:
	var t := _setup()
	t.store.note_wallet(t.api.base_url, ME, {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0})
	t.store.queue_claim(t.api.base_url, ME, ROOM, _hash(1))
	t.fake.replies = [_credited(89), _credited(89)]
	t.client.flush()
	await process_frame
	# A turn accepted while the first request is out queues a claim and asks again.
	t.store.queue_claim(t.api.base_url, ME, ROOM, _hash(2))
	t.client.flush()
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.most_out == 1, "Never two requests at once")
	_check(t.fake.sent.size() == 2 and t.fake.sent[1].body.claims == [{"room_id": ROOM, "recording_hash": _hash(2)}], "The flush asked for while one was out ran after it")
	t.api.queue_free()

func _failures() -> void:
	var t := _setup()
	t.store.note_wallet(t.api.base_url, ME, {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0})
	for n in range(1, 4): t.store.queue_claim(t.api.base_url, ME, ROOM, _hash(n))
	t.fake.replies = [{"ok": false, "status": 0, "code": "connection_interrupted"}]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 1 and t.store.claims(t.api.base_url, ME).size() == 3, "A failed request keeps every claim and stops until the next flush")
	t.fake.replies = [{"ok": true, "data": {"schema_version": 1.0, "results": [
		{"room_id": ROOM, "recording_hash": _hash(1), "status": "refused", "code": "pollen_claim_expired"},
		{"room_id": ROOM, "recording_hash": _hash(2), "status": "retry"},
		{"room_id": ROOM, "recording_hash": _hash(3), "status": "credited", "receipt": _receipt(89, 89)}]}}]
	t.client.flush()
	await _settle(t.client)
	var left: Array = t.store.claims(t.api.base_url, ME).map(func(entry: Dictionary) -> String: return entry.recording_hash)
	_check(left == [_hash(2)], "Refused goes for good, credited is kept, a server pause waits")
	t.fake.replies = [{"ok": true, "data": {"schema_version": 1.0, "results": []}}]
	t.client.flush()
	await _settle(t.client)
	_check(t.store.claims(t.api.base_url, ME).size() == 1, "An answer that does not match the claims sent changes nothing")
	t.api.queue_free()

func _rate_limited() -> void:
	var t := _setup()
	t.store.note_wallet(t.api.base_url, ME, {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0})
	t.store.queue_claim(t.api.base_url, ME, ROOM, _hash(1))
	t.fake.replies = [{"ok": false, "status": 429, "code": "rate_limited", "retry_after_ms": 60000}]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 1 and t.store.claims(t.api.base_url, ME).size() == 1, "A 429 keeps the claim queued")
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 1, "and the next flush sends nothing while the server's wait runs")
	t.client._held_until = 0
	t.fake.replies = [{"ok": true, "data": {"schema_version": 1.0, "results": [{"room_id": ROOM, "recording_hash": _hash(1), "status": "credited", "receipt": _receipt(89, 89)}]}}]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 2 and t.store.claims(t.api.base_url, ME).is_empty(), "After the wait the claim goes and is credited")
	t.api.queue_free()

## A claim whose save failed is written when the app goes away, so closing it before the next request loses nothing.
func _saved_on_the_way_out() -> void:
	var setup := _setup()
	var store: RefCounted = setup.store
	var good: String = store.path
	store.path = "user://missing-folder-%d/wallet.json" % Time.get_ticks_usec()
	store.queue_claim(setup.api.base_url, ME, ROOM, _hash(1))
	_check(store.unsaved(), "The claim's save failed")
	store.path = good
	setup.client.save_waiting()
	_check(not store.unsaved() and PollenWallet.new(good).claims(setup.api.base_url, ME).size() == 1, "Leaving the app writes the claim, and a restart still has it")
	setup.api.queue_free()

func _wallet_read() -> void:
	var t := _setup()
	t.fake.replies = [_wallet(1200)]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 1 and t.fake.sent[0].path == "/v1/pollen" and t.fake.sent[0].method == HTTPClient.METHOD_GET, "A phone with no wallet asks for it")
	_check(t.store.wallet(t.api.base_url, ME) == {"balance": 1200, "earned": 1200, "bank": 12}, "and keeps the answer")
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 1, "Once kept, it is not asked for again on every flush")
	var broken := _setup()
	broken.fake.replies = [{"ok": true, "data": {"schema_version": 1.0, "balance": 2.5, "earned": 0.0, "bank": 0.0}}]
	broken.client.flush()
	await _settle(broken.client)
	_check(broken.store.wallet(broken.api.base_url, ME).is_empty(), "A broken wallet answer is not kept")
	t.api.queue_free()
	broken.api.queue_free()

func _bounded() -> void:
	var t := _setup()
	t.store.note_wallet(t.api.base_url, ME, {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0})
	t.store.queue_claim(t.api.base_url, ME, ROOM, _hash(1))
	var pause := {"ok": true, "data": {"schema_version": 1.0, "results": [{"room_id": ROOM, "recording_hash": _hash(1), "status": "retry"}]}}
	t.fake.replies = [pause, pause, pause, pause, pause, pause]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 1 and t.store.claims(t.api.base_url, ME).size() == 1, "A flush where nothing moved stops after one request")
	t.api.queue_free()
	# A claim the server cannot pay yet goes behind the others, so newer ones are tried next time.
	var r := _setup()
	r.store.note_wallet(r.api.base_url, ME, {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0})
	for n in range(1, 6): r.store.queue_claim(r.api.base_url, ME, ROOM, _hash(n))
	var held := func(body: Dictionary) -> Dictionary:
		return {"ok": true, "data": {"schema_version": 1.0, "results": body.claims.map(func(claim: Dictionary) -> Dictionary: return {"room_id": claim.room_id, "recording_hash": claim.recording_hash, "status": "retry"})}}
	r.fake.replies = [held]
	r.client.flush()
	await _settle(r.client)
	var order: Array = r.store.claims(r.api.base_url, ME).map(func(entry: Dictionary) -> String: return entry.recording_hash)
	_check(order == [_hash(5), _hash(1), _hash(2), _hash(3), _hash(4)], "Claims the server could not pay yet go behind the one it has not seen")
	r.api.queue_free()

func _identity_change() -> void:
	var t := _setup()
	t.store.note_wallet(t.api.base_url, ME, {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0})
	t.store.queue_claim(t.api.base_url, ME, ROOM, _hash(1))
	t.fake.replies = [_credited(89)]
	t.client.flush()
	await process_frame
	t.who.owner = OTHER
	await _settle(t.client)
	_check(t.store.result_for(t.api.base_url, ME, ROOM, _hash(1)).is_empty() and t.store.claims(t.api.base_url, ME).size() == 1, "An answer that comes back after the player changed is not recorded")
	t.api.queue_free()

## The clear-claims route's answer: each claim credited with `earned`.
static func _clears_credited(earned: int) -> Callable:
	return func(body: Dictionary) -> Dictionary:
		var results: Array = []
		for claim: Dictionary in body.claims:
			var answer := claim.duplicate()
			answer.merge({"status": "credited", "receipt": {"schema_version": 1.0, "earned": float(earned), "balance": float(earned), "clears": []}})
			results.append(answer)
		return {"ok": true, "data": {"schema_version": 1.0, "results": results}}

func _first_clears() -> void:
	var t := _setup()
	t.store.note_wallet(t.api.base_url, ME, {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0})
	var solo: Array = ["first-steps", "high-and-low"]
	t.client.solo_levels = func() -> Array: return solo
	t.store.queue_clear(t.api.base_url, ME, "room:" + ROOM)
	t.store.queue_claim(t.api.base_url, ME, ROOM, _hash(1))
	# Offline: everything waits, in order, and nothing is lost.
	t.fake.replies = [{"ok": false, "status": 0, "code": "connection_interrupted"}]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 1 and t.store.clear_claims(t.api.base_url, ME).size() == 1 and t.store.claims(t.api.base_url, ME).size() == 1, "Offline, turn claims and first clears wait")
	t.fake.replies = [_credited(89), _clears_credited(1200)]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 3 and t.fake.sent[1].path == "/v1/pollen/turn-claims" and t.fake.sent[2].path == "/v1/pollen/clear-claims", "Turn claims go first, then first clears")
	_check(t.fake.sent[2].body == {"schema_version": 1, "claims": [{"room_id": ROOM}, {"level_id": "first-steps"}, {"level_id": "high-and-low"}]}, "A finished room and the chapters finished solo go as the route takes them")
	_check(t.store.clear_claims(t.api.base_url, ME).is_empty() and t.store.cleared(t.api.base_url, ME, "room:" + ROOM) and t.store.cleared(t.api.base_url, ME, "level:high-and-low"), "Confirmed first clears are settled")
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 3, "and never sent again, though the keepsakes still show them")
	solo.append("rolling-home")
	t.fake.replies = [{"ok": true, "data": {"schema_version": 1.0, "results": [{"level_id": "rolling-home", "status": "retry"}]}}]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 4 and t.store.clear_claims(t.api.base_url, ME).size() == 1, "A newly finished chapter is claimed; a server pause keeps it")
	t.api.queue_free()

## A solo finish just made goes as its own claim with a run id, the server tells a first clear from a repeat, a finish waiting
## keeps the launch-time claim for its chapter out, and an answer settles the chapter's first clear but never the id.
func _solo_finishes() -> void:
	var t := _setup()
	t.store.note_wallet(t.api.base_url, ME, {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0})
	var solo: Array = ["first-steps"]
	t.client.solo_levels = func() -> Array: return solo
	var one := "0123456789abcdef"
	var two := "fedcba9876543210"
	# The server has not said it counts finish ids: the plain first-clear claim goes, as to an older server.
	_check(t.client.note_solo_clear("first-steps", one) == "", "Without the capability the end card reads the XP under the chapter, where the plain claim keeps it")
	_check(t.store.clear_waiting(t.api.base_url, ME, "first-steps") and not t.store.clear_waiting(t.api.base_url, ME, "relay"), "A queued solo claim is reported as waiting, for its chapter only (the end card says it is saved)")
	_check(t.store.clear_claims(t.api.base_url, ME) == [{"key": "level:first-steps", "claim": {"level_id": "first-steps"}}], "Without the capability a finish queues the plain claim: " + str(t.store.clear_claims(t.api.base_url, ME)))
	t.fake.replies = [_clears_credited(0)]
	await _settle(t.client)
	t.store.settle_clear(t.api.base_url, ME, "level:first-steps", {"status": "refused"})
	_check(t.client.note_solo_clear("first-steps", two) == two, "A repeat the server does not count reads under its own run id, so no older row shows")
	t.store.set_solo_repeat(t.api.base_url, ME, true)
	t.fake.replies = [{"ok": false, "status": 0, "code": "connection_interrupted"}]
	_check(t.client.note_solo_clear("first-steps", one) == one, "With the capability the end card reads the XP under the run id")
	await _settle(t.client)
	_check(t.store.solo_waiting(t.api.base_url, ME, "first-steps") and t.store.clear_claims(t.api.base_url, ME) == [{"key": "solo:first-steps:" + one, "claim": {"level_id": "first-steps", "finish": one}}], "Offline, the finish waits as a claim with its run id: " + str(t.store.clear_claims(t.api.base_url, ME)))
	t.fake.replies = [_clears_credited(0)]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.back().body == {"schema_version": 1, "claims": [{"level_id": "first-steps", "finish": one}]}, "The launch-time claim for its chapter is not queued beside the waiting finish: " + str(t.fake.sent.back().body))
	_check(t.store.cleared(t.api.base_url, ME, "level:first-steps") and t.store.clear_claims(t.api.base_url, ME).is_empty(), "A finish's answer settles its chapter's first clear")
	t.fake.replies = [_clears_credited(0)]
	t.client.note_solo_clear("first-steps", two)
	await _settle(t.client)
	_check(t.fake.sent.back().body == {"schema_version": 1, "claims": [{"level_id": "first-steps", "finish": two}]}, "A repeat finish of a settled chapter is claimed with its own id: " + str(t.fake.sent.back().body))
	var sent: int = t.fake.sent.size()
	t.client.note_solo_clear("first-steps", "not-a-finish-id")
	await _settle(t.client)
	_check(t.fake.sent.size() == sent and t.store.clear_claims(t.api.base_url, ME).is_empty(), "A malformed run id is never queued")
	t.api.queue_free()

## A repeat finish made offline waits in the same queue as a first clear, rides the one batched clear request when the phone is back
## (no request of its own, none on a timer), is paid once whatever the retries, and its Pollen reaches the wallet and the solo end card's result.
func _solo_repeat_offline() -> void:
	var t := _setup()
	t.store.note_wallet(t.api.base_url, ME, {"schema_version": 1.0, "balance": 40.0, "earned": 40.0, "bank": 12.0})
	t.store.set_solo_repeat(t.api.base_url, ME, true)
	t.store.queue_clear(t.api.base_url, ME, "level:first-steps")
	t.store.settle_clear(t.api.base_url, ME, "level:first-steps", {"status": "refused"})
	var solo: Array = ["first-steps"]
	t.client.solo_levels = func() -> Array: return solo
	var one := "0123456789abcdef"
	var two := "fedcba9876543210"
	# Offline: both repeats of a chapter already cleared wait, each under its own run id, and nothing is sent twice.
	t.fake.replies = [{"ok": false, "status": 0, "code": "connection_interrupted"}, {"ok": false, "status": 0, "code": "connection_interrupted"}]
	t.client.note_solo_clear("first-steps", one)
	await _settle(t.client)
	t.client.note_solo_clear("first-steps", two)
	await _settle(t.client)
	var waiting: Array = t.store.clear_claims(t.api.base_url, ME).map(func(entry: Dictionary) -> String: return entry.key)
	_check(waiting == ["solo:first-steps:" + one, "solo:first-steps:" + two], "Offline repeats wait as claims, one per finish: " + str(waiting))
	_check(t.store.result_for(t.api.base_url, ME, t.store.SOLO_ROOM, t.store.SOLO_CLEAR + one).is_empty(), "Offline, the end card has no receipt, so it shows no pay row")
	# Back online: one request carries both; the first finish's reply is lost, so both are sent again, and are paid once.
	var paid := func(body: Dictionary) -> Dictionary:
		var results: Array = []
		for claim: Dictionary in body.claims:
			var answer := claim.duplicate()
			answer.merge({"status": "credited", "receipt": {"schema_version": 1.0, "earned": 10.0, "balance": 50.0, "clears": [], "xp": {"gain": 10.0, "total": 110.0, "level": 2.0, "note": "repeat", "pollen": 10.0}}})
			results.append(answer)
		return {"ok": true, "data": {"schema_version": 1.0, "results": results}}
	t.fake.replies = [{"ok": false, "status": 0, "code": "connection_interrupted"}, paid]
	var before: int = t.fake.sent.size()
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() - before == 1 and t.store.clear_claims(t.api.base_url, ME).size() == 2, "A lost reply keeps both claims queued")
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() - before == 2 and t.fake.sent.back().body.claims.size() == 2, "The repeats go together in one clear request (resent once after a lost reply): " + str(t.fake.sent.size() - before))
	_check(t.store.clear_claims(t.api.base_url, ME).is_empty(), "Both repeats are settled")
	var kept: Dictionary = t.store.result_for(t.api.base_url, ME, t.store.SOLO_ROOM, t.store.SOLO_CLEAR + one)
	_check(int(kept.get("earned", -1)) == 10 and kept.xp.note == "repeat", "The repeat's Pollen is kept for the solo end card: " + str(kept))
	_check(int(t.store.wallet(t.api.base_url, ME).balance) == 50, "The wallet takes the balance the server answered, not a sum of its own")
	var sent: int = t.fake.sent.size()
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == sent, "Nothing is sent once everything is settled")
	t.api.queue_free()

## A 400 on a clear claim never blocks the queue: the batch is resent one claim at a time and only the rejected one is dropped.
func _rejected_claim() -> void:
	var t := _setup()
	t.store.note_wallet(t.api.base_url, ME, {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0})
	t.store.queue_clear(t.api.base_url, ME, "level:first-steps")
	t.store.queue_clear(t.api.base_url, ME, "level:high-and-low")
	var reject_first := func(body: Dictionary) -> Dictionary:
		if body.claims[0].level_id == "first-steps": return {"ok": false, "status": 400, "code": "invalid_pollen_claim"}
		return _clears_credited(5).call(body)
	t.fake.replies = [reject_first, reject_first, reject_first]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 3 and t.fake.sent[0].body.claims.size() == 2 and t.fake.sent[1].body.claims.size() == 1 and t.fake.sent[2].body.claims == [{"level_id": "high-and-low"}], "A 400 resends the claims one at a time: " + str(t.fake.sent.map(func(s: Dictionary) -> int: return s.body.claims.size())))
	_check(t.store.clear_claims(t.api.base_url, ME).is_empty() and t.store.cleared(t.api.base_url, ME, "level:high-and-low"), "The rejected claim is dropped and the one behind it settles")
	t.api.queue_free()

## A wallet answer with the wardrobe on and the shop off, offering `offered`.
static func _wardrobe_answer(offered: Array) -> Dictionary:
	return {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0,
		"wardrobe": {"items": [], "packs": [], "look": {}, "look_revision": 0.0, "offered": offered}}

## A friend's phone kept a wardrobe read that offered only its own items (an
## app before 0.7.5, or a read while the shop was off), so a friend's Gold leaf
## drew as the plain pip. The server's offered tag reads it again once.
func _wardrobe_offered() -> void:
	var t := _setup()
	var server: String = t.api.base_url
	t.store.note_wallet(server, ME, {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 12.0})
	var path := "user://test-pollen-client-wardrobe-%s.json" % Crypto.new().generate_random_bytes(6).hex_encode()
	_paths.append(path)
	var wardrobe: RefCounted = Wardrobe.new(path)
	wardrobe.scope_source = func() -> Dictionary: return {"server": server, "owner": ME}
	wardrobe.set_enabled(server, ME, true, false)
	wardrobe.note_view(server, ME, _wardrobe_answer([]))
	t.client.wardrobe = wardrobe
	var friend := {"leaf": "gold_leaf", "hat": "daisy"}
	_check(Outfit.from(friend) == friend, "Offered nothing, the phone still draws a friend's look it has the models for")
	# A server that sends no tag (not deployed yet) costs no read.
	wardrobe.note_offered_tag(server, ME, null)
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.is_empty(), "No tag from the server: no wallet read")
	wardrobe.note_offered_tag(server, ME, "0badf00d")
	t.fake.replies = [{"ok": true, "data": _wardrobe_answer(["daisy", "gold_leaf"])}]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 1 and t.fake.sent[0].path == "/v1/pollen", "A wardrobe kept under no tag is read again once: " + str(t.fake.sent))
	_check(Catalog.released("gold_leaf") and Outfit.from(friend) == friend, "and the friend's Gold leaf and Daisy draw")
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 1, "The same tag again: no read")
	var again: RefCounted = Wardrobe.new(path)
	again.note_offered_tag(server, ME, "0badf00d")
	_check(not again.needs_read(server, ME), "The tag is kept with the read, so the next launch reads nothing")
	again.note_offered_tag(server, ME, "1234abcd")
	_check(again.needs_read(server, ME), "A new tag (an item released) reads once more")
	for bad: Variant in ["0BADF00D", "0badf00", 7, ""]:
		again.note_offered_tag(server, ME, bad)
		_check(not again.needs_read(server, ME), "A tag off the contract is none: " + str(bad))
	# A read that fails keeps the old tag, so the next flush asks again.
	wardrobe.note_offered_tag(server, ME, "feedc0de")
	t.fake.replies = [{"ok": false, "status": 0, "code": "connection_interrupted"}]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 2 and wardrobe.needs_read(server, ME), "A failed read leaves the tag unstored")
	# An answered read this build cannot keep (a slot from a newer catalogue) counts as read: no read on every flush.
	var newer := _wardrobe_answer(["daisy", "gold_leaf"])
	newer.wardrobe.look = {"wing": "feather"}
	t.fake.replies = [{"ok": true, "data": newer}]
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 3 and not wardrobe.needs_read(server, ME), "An answer this build cannot keep stores the tag")
	_check(Outfit.from(friend) == friend, "and the kept view still draws the friend's items")
	t.client.flush()
	await _settle(t.client)
	_check(t.fake.sent.size() == 3, "and the next flush reads nothing")
	t.api.queue_free()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
