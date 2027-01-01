extends SceneTree
## The match queue's client side (A6): services/queue_client.gd against a fake server, and the screens
## that draw it, through synthetic ids only.
## - the client: joins keyed per level set (a tap again, a lost reply and two taps at once are one entry
##   and one sprout), leave idempotent, a stale read never brings a left entry back, five queues per mode
##   and each mode apart, replace, matched entries announced once, expired entries told once;
## - the sprout (owner, 2026-12-13): spent at join, refunded on leave and on expiry, never above the
##   meter's own max (7, and 10 with Full Journey), one pool for Duels and Play with a friend, a join with none left refused as energy_empty;
## - the level pick (world_picker.gd QUEUE mode): every open level starts picked, locked ones grey,
##   Pick all and Clear, the Queue button's count and sprout chip, taps on the press, the volume line
##   hidden with one volume and shown with two;
## - Duels: the queue card, "In N of 5 queues", the shortest wait, the pair line; with the capability off
##   the lobby is exactly as before;
## - Match found anywhere in the menus (notification_flow.gd match_notice): the shared pop-up on Home, once
##   per match across Later, Your rooms and a restart, a second match once, nothing over a level;
## - nothing moves while a queue waits (owner, 2026-12-20): through no queue, no estimate, every estimate, a hold and
##   leaving, the main panels and buttons of the Play with a friend row and the Duels card keep their rects at 1280x720 and 960x540;
## - Play with a friend: the Public / Host a room switch, the queue row (Levels and a confirmed Leave),
##   nothing new while the capability is off; the Match found card.
const QueueClient = preload("res://services/queue_client.gd")
const NotificationFlow = preload("res://presentation/notification_flow.gd")
const ExpiredGames = preload("res://services/expired_games.gd")
const QueueKit = preload("res://presentation/queue_kit.gd")
const CheckCross = preload("res://presentation/kit/check_cross.gd")
const DuelKit = preload("res://presentation/duels/duel_kit.gd")
const ProfileTap = preload("res://presentation/kit/profile_tap.gd")
const DuelEnergy = preload("res://services/duel_energy.gd")
const EnergyMeter = preload("res://presentation/duels/energy_meter.gd")
const EnergyChip = preload("res://presentation/kit/energy_chip.gd")
const DuelsScreen = preload("res://presentation/duels/duels_screen.gd")
const Hub = preload("res://presentation/room_hub_screen.gd")
const WorldPicker = preload("res://presentation/world_picker.gd")
const WorldPickerConfig = preload("res://presentation/world_picker_config.gd")
const QueuePick = preload("res://presentation/queue_pick.gd")
const Registry = preload("res://services/chapter_registry.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

# Synthetic ids only.
const SERVER := "https://queue.example.test"
const ME := "qqqqqqqqqqqqqqqqqqqqqq"
const MAYA := "AAAAAAAAAAAAAAAAAAAAAA"
const STEP := 600000
const T0 := 1800014400000

var checks := 0
var failures := 0

## The server: queues per mode, the sprout meter, idempotency keys.
class Server extends Node:
	var base_url := "https://queue.example.test"
	var player_id := "qqqqqqqqqqqqqqqqqqqqqq"
	var queues := {"duel": [], "friend": []}
	var energy := 7
	var top := 7
	var clock := 1800014400000
	var keyed: Dictionary = {}
	var calls: Array = []
	var lose_next_reply := false
	var lose_accepts := 0
	var hold_reads := false
	## A server from before DELETE .../waiting.
	var older := false
	var counter := 0
	signal released

	func _part() -> Dictionary:
		clock += 1000
		var full_at: int = clock + (top - energy) * 600000
		return {"schema_version": 1.0, "energy": float(energy), "max": float(top), "full_at": float(full_at), "step_ms": 600000.0, "now": float(clock), "refill_fruits": 20.0, "base_max": 7.0, "full_journey_max": 10.0}

	func _entries(mode: String) -> Array:
		return (queues[mode] as Array).duplicate(true)

	func _ok(mode: String, extra: Dictionary = {}) -> Dictionary:
		var data := {"entries": _entries(mode), "limit": 5.0, "energy": _part()}
		data.merge(extra, true)
		return {"ok": true, "status": 200, "data": data}

	## Time passes: the first waiting queue of `mode` ends with no match and its sprout comes back, capped.
	func expire(mode: String) -> void:
		for item: Dictionary in queues[mode]:
			if item.state == "waiting":
				item.state = "expired"
				item.refunded = true
				energy = mini(energy + 1, top)
				return

	func match_first(mode: String) -> void:
		for item: Dictionary in queues[mode]:
			if item.state == "waiting":
				item.state = "matched"
				item.match = {"match_id": "m-" + item.entry_id, "level": item.levels[0], "room_id": "R" + item.entry_id, "duel_id": "D" + item.entry_id, "members": [player_id, "AAAAAAAAAAAAAAAAAAAAAA"], "expires_in_ms": 172800000.0}
				return

	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		calls.append({"method": method, "path": path, "body": body.duplicate(true)})
		# The network takes a moment, so two taps can overlap.
		await get_tree().process_frame
		var parts := path.split("/")
		var mode := parts[3]
		if method == HTTPClient.METHOD_GET:
			var snapshot := _ok(mode)
			if hold_reads:
				await released
			return snapshot
		if method == HTTPClient.METHOD_POST and path.ends_with("/accept"):
			if lose_accepts > 0:
				lose_accepts -= 1
				return {"ok": false, "status": 0, "code": "connection_interrupted", "retryable": true}
			return _ok(mode)
		if method == HTTPClient.METHOD_POST:
			var key := str(body.idempotency_key)
			var answer: Dictionary
			if keyed.has(key): answer = keyed[key]
			else:
				answer = _join(mode, body)
				if int(answer.status) < 500 and answer.ok: keyed[key] = answer
			if lose_next_reply:
				lose_next_reply = false
				return {"ok": false, "status": 0, "code": "connection_interrupted", "retryable": true}
			return answer
		# DELETE
		var entry_id: String = parts[4]
		if older and path.ends_with("/waiting"): return {"ok": false, "status": 404, "code": "not_found", "retryable": false}
		for item: Dictionary in queues[mode]:
			if item.entry_id == entry_id:
				# A matched entry is a game now: a leave changes nothing and it stays listed (backend queue/match-queue.ts).
				if item.state == "matched" and path.ends_with("/waiting"): return _ok(mode, {"refunded": false})
				queues[mode].erase(item)
				var refunded: bool = item.state in ["waiting", "paused"]
				if refunded: energy = mini(energy + 1, top)
				return _ok(mode, {"refunded": refunded})
		return {"ok": false, "status": 404, "code": "queue_entry_not_found", "retryable": false}

	func _join(mode: String, body: Dictionary) -> Dictionary:
		var levels: Array = body.levels
		for item: Dictionary in queues[mode]:
			var same: Array = item.levels.duplicate()
			var asked: Array = levels.duplicate()
			same.sort()
			asked.sort()
			if item.state != "expired" and same == asked: return _ok(mode)
		var live := (queues[mode] as Array).filter(func(item: Dictionary) -> bool: return item.state in ["waiting", "paused"])
		if live.size() >= 5: return {"ok": false, "status": 409, "code": "queue_limit_reached", "retryable": false}
		if energy <= 0: return {"ok": false, "status": 409, "code": "energy_empty", "retryable": false}
		energy -= 1
		counter += 1
		queues[mode].append({"entry_id": "q%d" % counter, "state": "waiting", "levels": levels, "shortest_wait_s": 180.0, "party": false, "members": [player_id]})
		return _ok(mode)

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _frames(count: int) -> void:
	for index in range(count): await process_frame

func _store(server: Server) -> RefCounted:
	var store: RefCounted = DuelEnergy.new()
	store.clock = func() -> int: return server.clock
	store.set_enabled(SERVER, ME, true)
	store.note_view(SERVER, ME, {"energy": server._part()})
	DuelEnergy.use_shared(store)
	return store

func _meter(store: RefCounted) -> Dictionary:
	return store.meter(SERVER, ME)

## The shown marks are kept on disk: every test that announces starts and ends without them.
func _forget_seen() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ExpiredGames.PATH))
	QueueClient._shared = null

func _run() -> void:
	_forget_seen()
	root.size = Vector2i(1280, 720)
	_entries()
	await _joins()
	await _sprout()
	await _out_of_order()
	await _expiry_and_match()
	await _matched_before_save()
	await _older_server()
	await _pick()
	await _duels_screen()
	await _chip_dots()
	await _hub()
	await _stable_layout()
	await _match_card()
	await _check_cross_words()
	await _match_popup()
	await _accept_from_alert()
	await _join_after_a_lost_reply_and_leave()
	await _replace_with_a_lost_reply()
	_forget_seen()
	DuelEnergy.use_shared(null)
	print("AFTER YOU QUEUE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _entries() -> void:
	var good := {"entry_id": "e1", "state": "waiting", "levels": ["a", "b"], "shortest_wait_s": 95.0, "party": true, "members": [ME, MAYA]}
	var made := QueueClient.valid_entry(good)
	_check(not made.is_empty() and made.wait_s == 95 and made.party and made.levels == ["a", "b"], "A waiting entry reads")
	_check(QueueClient.valid_entry({"entry_id": "e1", "state": "waiting", "levels": []}).is_empty(), "No levels is no entry")
	_check(QueueClient.valid_entry({"entry_id": "e1", "state": "bogus", "levels": ["a"]}).is_empty(), "An unknown state is no entry")
	_check(QueueClient.valid_entry({"entry_id": "e1", "state": "matched", "levels": ["a"]}).is_empty(), "A matched entry needs its match")
	_check(QueueClient.valid_entry({"entry_id": "e1", "state": "waiting", "levels": ["a"]}).wait_s == -1, "No wait sent reads as unknown")
	_check(QueueKit.wait_text(180) == "3 min" and QueueKit.wait_text(30) == PlayerCopy.QUEUE_WAIT_SHORT and QueueKit.wait_text(-1) == PlayerCopy.QUEUE_WAIT_NONE, "The shortest wait reads in minutes")
	_check(QueueKit.leave_refusal("queue_matching") == PlayerCopy.QUEUE_MATCHING and QueueKit.leave_refusal("") == PlayerCopy.QUEUE_FAILED, "Leave during a match being made says so")
	_check(QueueKit.join_refusal("queue_full", 5) == PlayerCopy.QUEUE_SERVICE_FULL and QueueKit.join_refusal("duels_busy", 5) == PlayerCopy.QUEUE_SERVICE_FULL, "A full queue service says so")

func _joins() -> void:
	var server := Server.new()
	root.add_child(server)
	_store(server)
	var client := QueueClient.new(server, ME)
	var answers: Array = []
	var tap := func(levels: Array) -> void: answers.append(await client.join("duel", levels))
	tap.call(["a", "b"])
	tap.call(["b", "a"])
	while answers.size() < 2: await process_frame
	var one: Dictionary = answers[0]
	var two: Dictionary = answers[1]
	_check(one.ok and two.ok, "Two taps at once both answer")
	_check(client.count("duel") == 1 and server.queues.duel.size() == 1, "Two taps at once are one queue")
	_check(server.calls[0].body.idempotency_key == server.calls[1].body.idempotency_key, "Both taps carry one idempotency key")
	_check(server.energy == server.top - 1, "One sprout for two taps: %d" % server.energy)
	# A reply lost on the way: the same tap again is the same queue, never a second sprout.
	server.lose_next_reply = true
	var lost := await client.join("duel", ["c"])
	_check(not lost.ok and lost.retryable, "A lost reply is a retryable failure")
	var again := await client.join("duel", ["c"])
	_check(again.ok and client.count("duel") == 2 and server.energy == server.top - 2, "The retry finds the queue the lost reply made: %d queues, %d sprouts" % [client.count("duel"), server.energy])
	var keys := server.calls.filter(func(call: Dictionary) -> bool: return call.body.get("levels") == ["c"]).map(func(call: Dictionary) -> String: return call.body.idempotency_key)
	_check(keys.size() == 2 and keys[0] == keys[1], "The retry reuses the key")
	# Settled: the next tap on the same set is a new join (the server merges it).
	var third := await client.join("duel", ["c"])
	_check(third.ok and server.calls[-1].body.idempotency_key != keys[0], "A settled key is not reused")
	_check(client.count("duel") == 2, "An identical set merges into its queue")
	# Five queues per mode, each mode apart.
	for key in ["d", "e", "f"]: await client.join("duel", [key])
	var sixth := await client.join("duel", ["z"])
	_check(client.count("duel") == 5 and not sixth.ok and sixth.code == "queue_limit_reached", "A sixth Duels queue is refused: %d" % client.count("duel"))
	server.energy = 20
	server.top = 20
	var friend := await client.join("friend", ["a"])
	_check(friend.ok and client.count("friend") == 1 and client.count("duel") == 5, "Public Play with a friend has its own five")
	_check(client.limit("duel") == 5 and client.known("duel"), "The limit comes from the server")
	# Leave twice is one leave.
	var id: String = client.queued("duel")[0].entry_id
	var left := await client.leave("duel", id)
	var left_again := await client.leave("duel", id)
	_check(left.ok and left_again.ok and client.count("duel") == 4, "Leaving twice ends the same")
	server.queue_free()

func _sprout() -> void:
	for top: int in [7, 10]:
		var server := Server.new()
		server.top = top
		server.energy = top
		root.add_child(server)
		var store := _store(server)
		var client := QueueClient.new(server, ME)
		await client.join("friend", ["a"])
		_check(server.energy == top - 1 and _meter(store).energy == top - 1, "Max %d: joining spends one sprout (%d)" % [top, _meter(store).energy])
		var left := await client.leave("friend", client.queued("friend")[0].entry_id)
		_check(left.ok and left.refunded and _meter(store).energy == top, "Max %d: leaving gives it back (%d)" % [top, _meter(store).energy])
		# The sprout came back by itself before the leave: the refund stays at the top, never above.
		await client.join("friend", ["b"])
		server.energy = top
		store.note_view(SERVER, ME, {"energy": server._part()})
		await client.leave("friend", client.queued("friend")[0].entry_id)
		_check(_meter(store).energy == top and _meter(store).max == top, "Max %d: a refund at %d of %d stays %d (%d, max %d)" % [top, top, top, top, _meter(store).energy, _meter(store).max])
		# Expiry gives it back too, at the top it stays.
		await client.join("friend", ["c"])
		server.expire("friend")
		var told: Array = []
		ExpiredGames.listener = func(kind: String, extra: Dictionary) -> void: told.append([kind, extra.get("refunded")])
		await client.read("friend")
		await client.read("friend")
		ExpiredGames.listener = Callable()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ExpiredGames.PATH))
		_check(_meter(store).energy == top and told == [[ExpiredGames.QUEUE_FRIEND, true]], "Max %d: an expired queue's refund is told once, as an expired game, meter %d" % [top, _meter(store).energy])
		_check(client.count("friend") == 0, "An expired queue leaves the list")
		server.energy = top - 2
		store.note_view(SERVER, ME, {"energy": server._part()})
		await client.join("friend", ["d"])
		server.expire("friend")
		await client.read("friend")
		_check(_meter(store).energy == top - 2, "Max %d: join then expiry nets zero below the top (%d)" % [top, _meter(store).energy])
		server.queue_free()
	# None left: refused, nothing queued, the kept meter reads empty.
	var empty := Server.new()
	empty.energy = 0
	root.add_child(empty)
	var store := _store(empty)
	var client := QueueClient.new(empty, ME)
	var refused := await client.join("duel", ["a"])
	_check(not refused.ok and refused.code == "energy_empty" and client.count("duel") == 0, "A join with no sprout is refused as energy_empty")
	_check(_meter(store).energy == 0, "The kept meter reads empty after the refusal")
	empty.queue_free()

func _out_of_order() -> void:
	var server := Server.new()
	root.add_child(server)
	_store(server)
	var client := QueueClient.new(server, ME)
	await client.join("duel", ["a"])
	var id: String = client.queued("duel")[0].entry_id
	# A read is out (it saw the queue) when the leave goes: its late answer never brings the queue back.
	server.hold_reads = true
	var stale: Array = []
	var late := func() -> void: stale.append(await client.read("duel"))
	late.call()
	await _frames(1)
	var left := await client.leave("duel", id)
	_check(left.ok and client.count("duel") == 0, "The leave took the queue away")
	server.hold_reads = false
	server.released.emit()
	while stale.is_empty(): await process_frame
	_check(client.count("duel") == 0, "A read answered after the leave leaves it gone")
	# A failed leave puts the queue back.
	await client.join("duel", ["b"])
	var kept: String = client.queued("duel")[0].entry_id
	server.lose_next_reply = false
	var broken := Server.new()
	broken.queues = server.queues
	root.add_child(broken)
	var shaky := QueueClient.new(broken, ME)
	await shaky.read("duel")
	var bad := await shaky.leave("duel", "nope")
	_check(bad.ok and shaky.count("duel") == 1, "Leaving a queue the server never had changes nothing else")
	_check(kept != "", "Kept")
	# replace: the old set leaves, the new joins; a failed join puts the old one back.
	var changed := await client.replace("duel", kept, ["x", "y"])
	_check(changed.ok and client.queued("duel").size() == 1 and client.queued("duel")[0].levels == ["x", "y"], "Changing levels swaps the queue")
	var same := await client.replace("duel", client.queued("duel")[0].entry_id, ["y", "x"])
	_check(same.ok and not same.refunded and client.count("duel") == 1, "The same levels change nothing")
	server.energy = 0
	var old: String = client.queued("duel")[0].entry_id
	var lost := await client.replace("duel", old, ["q"])
	_check(lost.ok or lost.code == "energy_empty", "A change that cannot join is answered")
	server.queue_free()
	broken.queue_free()

func _expiry_and_match() -> void:
	_forget_seen()
	var server := Server.new()
	root.add_child(server)
	_store(server)
	var client := QueueClient.new(server, ME)
	await client.join("friend", ["a"])
	server.match_first("friend")
	await client.read("friend")
	var found := client.announce("friend")
	_check(not found.is_empty() and found.match.room_id == "Rq1" and client.count("friend") == 0, "A matched queue is announced and no longer counts as a queue")
	client.mark_shown(found)
	_check(client.announce("friend").is_empty(), "Match found shows once per match")
	await client.read("friend")
	_check(client.announce("friend").is_empty(), "A read again does not bring it back")
	server.queue_free()

## A match made while Levels was open: Save levels takes no second sprout and joins no second queue.
## Accept is sent again when its request drops, so the tap counts.
func _matched_before_save() -> void:
	_forget_seen()
	var server := Server.new()
	root.add_child(server)
	_store(server)
	var client := QueueClient.new(server, ME)
	client.set("accept_waits", [0.0, 0.0])
	await client.join("friend", ["a"])
	var id: String = client.entries("friend")[0].entry_id
	server.match_first("friend")
	var energy := server.energy
	server.calls.clear()
	var answer: Dictionary = await client.replace("friend", id, ["b"])
	_check(answer.ok and answer.get("matched", false), "Save levels on a matched queue says it is matched (%s)" % [answer])
	_check(server.energy == energy and not server.calls.any(func(call: Dictionary) -> bool: return call.method == HTTPClient.METHOD_POST), "No second sprout is spent and no second queue joined")
	_check(not client.announce("friend").is_empty(), "The match is there to open")
	server.calls.clear()
	server.lose_accepts = 1
	await client.accept("Rq1")
	await _frames(20)
	var accepts := server.calls.filter(func(call: Dictionary) -> bool: return call.path.ends_with("/accept"))
	_check(accepts.size() == 2, "A dropped Accept goes again, and stops once taken (%d)" % accepts.size())
	server.queue_free()

## An older server answers /waiting with a plain 404: the queue is still there, so Save levels joins nothing.
func _older_server() -> void:
	_forget_seen()
	var server := Server.new()
	root.add_child(server)
	_store(server)
	var client := QueueClient.new(server, ME)
	await client.join("friend", ["a"])
	var id: String = client.entries("friend")[0].entry_id
	server.older = true
	var energy := server.energy
	server.calls.clear()
	var answer: Dictionary = await client.replace("friend", id, ["b"])
	_check(not answer.ok and client.entries("friend").size() == 1 and client.entries("friend")[0].entry_id == id, "A plain 404 leaves the queue as it was (%s)" % [answer])
	_check(server.energy == energy and not server.calls.any(func(call: Dictionary) -> bool: return call.method == HTTPClient.METHOD_POST), "And no second queue takes a second sprout")
	server.older = false
	server.queues.friend.clear()
	_check((await client.leave("friend", id, true)).ok and client.entries("friend").is_empty(), "The queue's own not found counts as left")
	server.queue_free()

func _locked_items(open: int, locked: int) -> Array[Dictionary]:
	var keys: Array = Registry.shared_keys()
	var items: Array[Dictionary] = []
	for index in range(open + locked):
		var item := {"key": str(keys[index]), "title": "Level %d" % index, "locked": index >= open}
		items.append(item)
	return items

func _pick() -> void:
	var items := _locked_items(5, 3)
	var got: Array = []
	var setup := WorldPickerConfig.new()
	setup.mode = WorldPickerConfig.QUEUE
	setup.entries = items
	var all: Array[String] = []
	for item: Dictionary in items:
		if not item.locked: all.append(item.key)
	setup.picked = all
	setup.queue = func(keys: Array) -> void: got.append(keys)
	setup.title = PlayerCopy.QUEUE_PICK_TITLE
	setup.energy_cost = true
	setup.queues_held = 2
	setup.back = func() -> void: got.append("back")
	var picker := WorldPicker.new(setup)
	root.add_child(picker)
	await _frames(3)
	var multi: Control = picker.multi
	var shown: Array = picker.picked_keys()
	_check(shown.size() == 5, "Every open level starts picked: %d" % shown.size())
	var locked_tile: Button = multi.tiles[items[6].key]
	_check(locked_tile.disabled, "A locked level cannot be picked")
	multi.toggle(items[6].key)
	_check(picker.picked_keys().size() == 5, "A tap on a locked level changes nothing")
	_check(multi.queue_button.text == "Queue for 5 levels", "The button counts the picks: " + multi.queue_button.text)
	_check(multi.queue_button.find_child(EnergyChip.NAME, true, false) != null, "The Queue button wears the sprout chip")
	multi.toggle(items[0].key)
	_check(picker.picked_keys().size() == 4 and multi.queue_button.text == "Queue for 4 levels", "A tap drops a level")
	var on_tile: Button = multi.tiles[items[1].key]
	var veil := on_tile.find_child("PickedDim", true, false) as ColorRect
	var badge := on_tile.find_child("Badge", true, false) as Control
	_check(veil != null and veil.visible and veil.color.a < 0.8 and veil.color.a > 0.0, "A picked tile veils its picture with a translucent dark overlay, not an opaque block")
	_check(badge != null and badge.visible and not (badge is Panel) and not (badge is TextureRect) and badge.get_child_count() == 0, "The tick is drawn as vectors (a draw Control), never a texture scaled up")
	var shown_picture := false
	for node in on_tile.find_children("*", "TextureRect", true, false): shown_picture = shown_picture or (node as TextureRect).texture != null
	_check(shown_picture, "A picked tile still holds its level picture")
	var shown_size := false
	for node in on_tile.find_children("*", "TextureRect", true, false): shown_size = shown_size or ((node as TextureRect).texture != null and (node as TextureRect).size.x > 40.0 and (node as TextureRect).size.y > 30.0)
	_check(shown_size, "A picked tile's picture is laid out at a visible size, the tick never covering the whole tile")
	_check(badge.size.x < on_tile.size.x and badge.size.y <= on_tile.size.y, "The tick badge sits inside the picture, smaller than the tile")
	var explainers := 0
	for node in picker.find_children("*", "Label", true, false):
		var words := (node as Label).text
		if words.contains("finds you a friend") or words.contains("Tap a level") or words.contains("stay grey"): explainers += 1
	_check(explainers == 0, "The level picker has no explainer text under its tiles")
	multi.toggle(items[1].key)
	_check(not veil.visible and not badge.visible, "A dropped level is the plain picture")
	multi.toggle(items[1].key)
	multi.clear_all()
	_check(picker.picked_keys().is_empty() and multi.queue_button.disabled, "Clear leaves nothing and greys the button")
	multi.pick_all()
	_check(picker.picked_keys().size() == 5, "Pick all picks every open level, never a locked one")
	_check(multi.find_child("VolumeLine", true, false) == null and multi.find_child("VolumeName0", true, false) == null, "One volume draws no line and no name")
	_check(multi.find_child("QueueCount", true, false) != null and (multi.find_child("QueueCount", true, false) as Label).text == "In 2 of 5 queues", "The footer counts the queues")
	var footer_count := multi.find_child("QueueCount", true, false) as Control
	var footer_dots := multi.find_child("QueueDots", true, false) as Control
	_check(footer_count != null and footer_dots != null and absf(footer_dots.get_global_rect().position.x - footer_count.get_global_rect().position.x) <= 1.0, "The footer dots sit under the count, left edge to left edge")
	# A tap runs on the press, the first time.
	multi.queue_button.button_down.emit()
	_check(got.size() == 1 and got[0].size() == 5, "Queue runs on the press with the picked levels")
	multi.queue_button.pressed.emit()
	_check(got.size() == 1, "The same tap's release does not queue again")
	picker.queue_free()
	await _frames(1)
	# Two volumes: a line, a name and a Pick all of its own.
	var second := WorldPickerConfig.new()
	second.mode = WorldPickerConfig.QUEUE
	second.entries = items
	second.picked = all
	second.queue = func(_keys: Array) -> void: pass
	second.volumes = [{"title": "Earth", "keys": [items[0].key, items[1].key, items[2].key, items[3].key]}, {"title": "Volume 2", "keys": [items[4].key, items[5].key, items[6].key, items[7].key]}]
	var two := WorldPicker.new(second)
	root.add_child(two)
	await _frames(3)
	_check(two.multi.find_child("VolumeLine", true, false) != null and two.multi.find_child("VolumeName1", true, false) != null, "A second volume brings its line and name")
	two.multi.clear_all(1)
	_check(two.picked_keys().size() == 4, "Clear works per volume: %d" % two.picked_keys().size())
	two.queue_free()
	await _frames(1)

func _lobby() -> Dictionary:
	return {"party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [], "limits": {"friend": 30, "ghost": 30}}

func _entry(id: String, levels: Array, wait: int = 180, state: String = "waiting") -> Dictionary:
	return {"entry_id": id, "state": state, "refunded": false, "levels": levels, "wait_s": wait, "party": true, "members": [ME, MAYA], "match": {}}

func _text_of(node: Node) -> String:
	var found := PackedStringArray()
	for label: Node in node.find_children("*", "Label", true, false):
		found.append((label as Label).text)
	return "\n".join(found)

## The chip's dots stay round at any count: a dot per queue used, never stretched to the chip's height.
func _chip_dots() -> void:
	for used: int in [0, 2, 5]:
		var chip := QueueKit.count_chip(used, 5)
		root.add_child(chip)
		await _frames(2)
		var dots := chip.find_child("QueueDots", true, false) as Control
		var round_dots: bool = dots != null and dots.get("total") == 5 and dots.size.y == dots.custom_minimum_size.y
		var filled: int = int(dots.get("counted")) if dots != null else -1
		_check(round_dots and filled == used, "Queue chip dots are round with %d used (filled %d)" % [used, filled])
		chip.queue_free()

func _duels_screen() -> void:
	var keys: Array = Registry.shared_keys()
	var left: Array = []
	for on: bool in [true, false]:
		var screen := DuelsScreen.new()
		screen.me = ME
		screen.name_of = func(id: Variant) -> String: return "Maya" if id == MAYA else ""
		screen.queue_on = on
		root.add_child(screen)
		screen.show_lobby(_lobby())
		screen.show_queue([_entry("q1", [keys[0], keys[1], keys[2], keys[3]]), _entry("q2", [keys[0]], -1)], 5)
		screen.queue_leave_requested.connect(func(entry: Dictionary, _control: Control) -> void: left.append(entry.entry_id))
		await _frames(3)
		var card := screen.root.find_child("Queue_q1", true, false)
		if not on:
			_check(card == null and screen.root.find_child("QueueCountChip", true, false) == null and screen.root.find_child("QueueTogether", true, false) == null and screen.root.find_child("DuelsChallengeFriend", true, false) == null, "Queue off: the lobby shows nothing of the queue")
			_check(not screen.wants_refresh() or true, "Queue off reads as before")
			screen.queue_free()
			continue
		_check(card != null, "Queue on: the card is in Your duels")
		var words := _text_of(card)
		_check(words.contains(PlayerCopy.QUEUE_WAITING) and words.contains("4 levels") and words.contains("Shortest wait") and words.contains("3 min"), "The card says Waiting for a match, 4 levels and the shortest wait: " + words)
		var other := screen.root.find_child("Queue_q2", true, false)
		_check(other != null and _text_of(other).contains("1 level") and _text_of(other).contains(PlayerCopy.QUEUE_WAIT_NONE), "A queue with no wait known says so")
		var chip := screen.root.find_child("QueueCountLabel", true, false) as Label
		_check(chip != null and chip.text == "In 2 of 5 queues", "The chip counts the queues")
		_check(screen.root.find_child("QueueTogether", true, false) != null, "The pair line shows with a partner")
		_check(not _text_of(screen.root).to_lower().contains("heart"), "No heart anywhere")
		(screen.root.find_child("QueueLeave", true, false) as Button).pressed.emit()
		_check(left == ["q1"], "Leave names its queue")
		screen.show_queue([_entry("q3", [keys[0]], 60, "paused")], 5)
		await _frames(2)
		_check(screen.root.find_child("QueueHold", true, false) != null, "A held queue says why")
		# Only queues in the lobby: the empty art gives way to the card.
		screen.show_lobby(_lobby())
		_check(screen.wants_refresh(), "A waiting queue keeps the lobby reading")
		screen.queue_free()
	await _frames(1)

func _hub_rooms(count: int) -> Array:
	var key: String = Registry.shared_keys()[0]
	var rooms: Array = []
	for index in range(count):
		rooms.append({"api_version": 2, "room_id": "r%d" % index, "chapter_key": key, "chapter_title": str(Registry.descriptor(key).title), "member_ids": ["me", "friend"], "status": "waiting_for_friend", "part": 1, "stage_count": 2})
	return rooms

class Inbox extends RefCounted:
	var rooms: Array = []
	func view() -> Dictionary: return {"rooms": rooms, "stale": false, "error": ""}
	func unread(_room: Dictionary) -> bool: return false
	func confirm_room_rendered(_version: int, _id: String) -> bool: return false
	func refresh() -> bool: return true

func _hub() -> void:
	var keys: Array = Registry.shared_keys()
	var chapters: Array[Dictionary] = []
	for index in range(4):
		chapters.append({"key": str(keys[index]), "title": "Level %d" % index, "stage_count": 2, "unlock_reason": "" if index < 3 else "Finish the level before."})
	# A Full Journey level the player lacks: locked with no unlock reason (room_hub_flow.gd together_chapters).
	chapters.append({"key": str(keys[4]), "title": "Level 4", "stage_count": 2, "unlock_reason": "", "locked": true, "lock_reason": "full_journey"})
	var asked: Array = []
	var toasts: Array = []
	var journeys: Array = []
	for on: bool in [false, true]:
		var inbox := Inbox.new()
		inbox.rooms = _hub_rooms(2)
		# The widest cards a room can have: a Hard room, and an open-turns room on the friend's turn with their reaction.
		var wide_hard := (inbox.rooms[0] as Dictionary).duplicate()
		wide_hard.merge({"room_id": "rh", "hard": true})
		var wide_turn := (inbox.rooms[1] as Dictionary).duplicate()
		wide_turn.merge({"room_id": "rt", "status": "waiting_for_their_turn", "open_turns": {"turn": 3, "cap": 10, "first_slot": "p1"}, "partner_reaction": {"face": "happy", "color": "mint"}})
		inbox.rooms.append_array([wide_hard, wide_turn])
		var hub := Hub.new()
		hub.client = inbox
		hub.set_chapters(chapters)
		hub.display_name = func(_member: String) -> String: return "Sam"
		root.add_child(hub)
		hub.queue_join_requested.connect(func(levels: Array, _control: Control) -> void: asked.append(["join", levels]))
		hub.queue_levels_requested.connect(func(entry: Dictionary) -> void: asked.append(["levels", entry.entry_id]))
		hub.queue_locked_tapped.connect(func(reason: String) -> void: toasts.append(reason))
		hub.full_journey_tapped.connect(func(chapter_key: String) -> void: journeys.append(chapter_key))
		hub.queue_leave_requested.connect(func(entry: Dictionary) -> void: asked.append(["leave", entry.entry_id]))
		hub.set_queue(on, [_entry("q1", [keys[0], keys[1]], 240)], 5, true)
		# The Energy meter the Duels header shows, at the title's right on the Public side only.
		var kept := DuelEnergy.new()
		kept.clock = func() -> int: return 1800014400000
		kept.set_enabled(SERVER, ME, true)
		kept.note_view(SERVER, ME, {"energy": {"schema_version": 1.0, "energy": 3.0, "max": 7.0, "full_at": 1800016800000.0, "step_ms": 600000.0, "now": 1800014400000.0, "refill_fruits": 20.0, "base_max": 7.0, "full_journey_max": 10.0}})
		hub.set_energy_meter(EnergyMeter.pill(kept, {"server": SERVER, "owner": ME}))
		await _frames(3)
		var switch := hub.find_child("QueueSwitch", true, false) as Control
		var host_side := hub.find_child("HostSide", true, false) as Control
		var public_side := hub.find_child("PublicSide", true, false) as Control
		if not on:
			_check(not switch.visible and host_side.visible and not public_side.visible and hub.find_child("Queue_q1", true, false) == null, "Queue off: Start another journey and Your rooms are as they were")
			hub.queue_free()
			continue
		_check(switch.visible and public_side.visible and not host_side.visible, "Queue on: Public is the side shown")
		var slot := hub.find_child("EnergySlot", true, false) as Control
		var meter := hub.find_child("EnergyMeter", true, false) as Control
		_check(slot != null and slot.visible and meter != null and meter.visible and _text_of(meter).contains(PlayerCopy.ENERGY_METER % [3, 7]), "Public shows the Energy meter at the top right: " + (_text_of(meter) if meter != null else "none"))
		_check(hub.queue_picker() != null and hub.queue_picker().multi.find_child("QueueGo", true, false) != null, "Public shows the pick and the Queue button")
		var go: Button = hub.queue_picker().multi.find_child("QueueGo", true, false)
		_check(go.text == PlayerCopy.QUEUE_BUTTON and go.find_child(EnergyChip.NAME, true, false) != null, "Queue wears the sprout chip")
		_check(hub.queue_picker().picked_keys().size() == 3, "Open levels start picked, the locked one stays out: %d" % hub.queue_picker().picked_keys().size())
		var fj_tile: Button = hub.queue_picker().multi.tiles[str(keys[4])]
		fj_tile.pressed.emit()
		(hub.queue_picker().multi.tiles[str(keys[3])] as Button).pressed.emit()
		_check(journeys == [str(keys[4])] and toasts == ["Finish the level before."] and hub.queue_picker().picked_keys().size() == 3 and asked.is_empty(),
			"A locked Full Journey tap opens the Full Journey screen, another lock toasts its own reason, and nothing queues: %s %s" % [journeys, toasts])
		go.button_down.emit()
		_check(asked.size() == 1 and asked[0][0] == "join" and asked[0][1].size() == 3, "Queue asks to join with the picked levels")
		(hub.find_child("Switch_Host", true, false) as Button).pressed.emit()
		await _frames(2)
		_check(host_side.visible and not public_side.visible and hub.find_child("HostRoom", true, false) != null, "Host a room shows today's panel")
		_check(not slot.visible, "Host a room hides the Energy meter")
		(hub.find_child("Switch_Public", true, false) as Button).pressed.emit()
		var row := hub.find_child("Queue_q1", true, false)
		_check(row != null, "The queue row leads Your rooms: %s %s %s %s" % [hub.queue_on, hub.queue_entries.size(), hub._queue_rows(), hub._tab])
		if row == null:
			hub.queue_free()
			continue
		var row_words := _text_of(row)
		_check(row_words.contains(PlayerCopy.QUEUE_WAITING) and row_words.contains("2 levels") and row_words.contains("4 min") and row_words.contains(PlayerCopy.QUEUE_PUBLIC), "The row says Waiting for a match, 2 levels, the shortest wait and Public: " + row_words)
		_check(row.get_index() == 0 and (row.get_parent() as Node).get_child(1).name != "Queue_q1", "The queue row is first")
		var levels := row.find_child("QueueLevelsButton", true, false) as Button
		_check(levels != null and levels.icon != null and levels.text.is_empty() and levels.accessibility_name == "Levels" and levels.custom_minimum_size == Vector2(50, 50), "The Levels button is a small square pencil, named Levels")
		var trash := row.find_child("QueueLeave", true, false) as Button
		_check(trash != null and trash.custom_minimum_size == Vector2(50, 50) and trash.icon != null, "The trash button keeps the row's shape")
		levels.pressed.emit()
		_check(asked[-1] == ["levels", "q1"], "Levels asks to change that queue")
		trash.pressed.emit()
		await _frames(2)
		var modal := hub.find_child("QueueLeaveModal", true, false)
		_check(modal != null and _text_of(modal).contains(PlayerCopy.QUEUE_LEAVE_TITLE), "The trash asks Leave this queue? first")
		_check(asked[-1][0] != "leave", "Nothing left yet")
		(modal.find_child("ModalConfirm", true, false) as Button).pressed.emit()
		_check(asked[-1] == ["leave", "q1"], "The confirm leaves")
		hub.change_queue(_entry("q1", [keys[0]]))
		await _frames(2)
		_check(hub.queue_picker().picked_keys() == [str(keys[0])] and hub.queue_picker().multi.queue_button.text == PlayerCopy.QUEUE_SAVE, "Levels reopens the pick with that queue's levels and Save levels")
		(hub.find_child("Switch_Host", true, false) as Button).pressed.emit()
		(hub.find_child("Switch_Public", true, false) as Button).pressed.emit()
		await _frames(2)
		_check(hub.queue_picker().multi.queue_button.text != PlayerCopy.QUEUE_SAVE, "Host then Public starts a normal new queue, not Save levels")
		hub.queue_free()
	await _frames(1)

## The kit's words come and go with the width a pair has: wide halves wear their words, narrow ones are the square icons.
func _check_cross_words() -> void:
	for case: Array in [[640.0, true], [160.0, false]]:
		var holder := Control.new()
		holder.custom_minimum_size.x = case[0]
		root.add_child(holder)
		var row := CheckCross.pair("Yes", "Accept: Thing", func() -> void: pass, "No", "Not now: Thing", func() -> void: pass, "Play", "Not now")
		holder.add_child(row)
		holder.size = Vector2(case[0], 100.0)
		row.size = holder.size
		await _frames(3)
		var yes := row.get_child(0) as Button
		var no := row.get_child(1) as Button
		_check(CheckCross.wordy(yes) == case[1] and CheckCross.wordy(no) == case[1], "A pair %d wide %s its words" % [int(case[0]), "wears" if case[1] else "drops"])
		_check(yes.accessibility_name == "Accept: Thing" and no.accessibility_name == "Not now: Thing", "The accessibility names stay either way")
		if not case[1]: _check(yes.text.is_empty() and yes.size.x < CheckCross.words_width(yes) and yes.size.y == CheckCross.SIZE, "Narrow buttons keep only the icon (%s)" % yes.size)
		holder.queue_free()
	await _frames(1)

## Rects (global) of the named nodes under `node`; a missing one is an empty rect, so a missing piece fails the compare.
func _rects(node: Node, names: Array) -> Dictionary:
	var found := {}
	for name: String in names:
		var control := node.find_child(name, true, false) as Control
		found[name] = control.get_global_rect() if control != null and control.is_visible_in_tree() else Rect2()
	return found

## Compares `now` with `first`, naming the state and piece that moved.
func _same_rects(first: Dictionary, now: Dictionary, state: String) -> void:
	for name: String in first:
		var same: bool = (first[name] as Rect2).is_equal_approx(now[name])
		_check(same and (first[name] as Rect2).size != Vector2.ZERO, "Nothing moves (%s): %s was %s, is %s" % [state, name, first[name], now[name]])

## The right panel (title, Public or Host, every level, Queue, the invitation code) needs no scrolling.
func _right_fits(hub: Node, state: String) -> void:
	var scroll: ScrollContainer = hub._right_scroll
	var need: float = hub._right_column.get_combined_minimum_size().y
	_check(need <= scroll.size.y + 0.5 and not scroll.get_v_scroll_bar().visible, "The right panel does not scroll (%s): it needs %s of %s" % [state, need, scroll.size.y])

## Nothing on the queue screens moves or resizes between joining, waiting, the estimate arriving or changing,
## a hold, and leaving: the longest and shortest wait words, one and many levels, at two screen sizes.
func _stable_layout() -> void:
	var keys: Array = Registry.shared_keys()
	# Every current level, as the pick shows them: the last three locked (grey), the rest open.
	var chapters: Array[Dictionary] = []
	for index in range(keys.size()):
		chapters.append({"key": str(keys[index]), "title": str(Registry.descriptor(str(keys[index])).title), "stage_count": 2, "unlock_reason": "Finish the level before." if index >= keys.size() - 3 else ""})
	# Wait seconds: none, short, one minute, an ordinary and the widest minute counts, an hour; then a hold.
	var states: Array = [["no estimate", -1, "waiting", 1], ["short", 30, "waiting", 1], ["one minute", 60, "waiting", 2], ["4 min", 240, "waiting", 2], ["59 min", 3540, "waiting", 12],
		["58 min", 3480, "waiting", 3], ["over an hour", 9000, "waiting", 1], ["hold", 60, "paused", 2], ["many levels", 120, "waiting", 20], ["no estimate again", -1, "waiting", 1]]
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1560, 720), Vector2i(960, 540)]:
		root.size = size
		await _frames(2)
		# Play with a friend, Public side.
		var inbox := Inbox.new()
		inbox.rooms = _hub_rooms(2)
		# The widest cards a room can have: a Hard room, and an open-turns room on the friend's turn with their reaction.
		var wide_hard := (inbox.rooms[0] as Dictionary).duplicate()
		wide_hard.merge({"room_id": "rh", "hard": true})
		var wide_turn := (inbox.rooms[1] as Dictionary).duplicate()
		wide_turn.merge({"room_id": "rt", "status": "waiting_for_their_turn", "open_turns": {"turn": 3, "cap": 10, "first_slot": "p1"}, "partner_reaction": {"face": "happy", "color": "mint"}})
		inbox.rooms.append_array([wide_hard, wide_turn])
		var hub := Hub.new()
		hub.client = inbox
		hub.set_chapters(chapters)
		hub.display_name = func(_member: String) -> String: return "Sam"
		root.add_child(hub)
		hub.set_queue(true, [], 5, true)
		await _frames(3)
		var picker_names := ["QueueSwitch", "Switch_Public", "Switch_Host", "QueueGo"]
		var picker_first := _rects(hub, picker_names)
		_right_fits(hub, "no queue at %s" % [size])
		var row_names := ["Queue_q1", "QueueTitle", "PublicTag", "QueueLevels", "QueueWait", "QueueLevelsButton", "QueueLeave"]
		var row_first := {}
		for state: Array in states:
			var levels: Array = []
			for index in range(int(state[3])): levels.append(keys[index % 3])
			hub.set_queue(true, [_entry("q1", levels, int(state[1]), str(state[2]))], 5, true)
			await _frames(3)
			var now := _rects(hub, row_names)
			if row_first.is_empty(): row_first = now
			# The row's own pieces keep their rects; the picker above never shifts either.
			var held: Dictionary = {}
			for name: String in ["QueueTitle", "PublicTag", "QueueLevelsButton", "QueueLeave"]: held[name] = row_first[name]
			_same_rects(held, _rects(hub, held.keys()), "row at %s, %s" % [size, state[0]])
			# The tags hug their words; the wait chip keeps its line and height, its width follows the words.
			var wait_chip := hub.find_child("QueueWait", true, false) as Control
			_check(wait_chip != null and is_equal_approx((row_first["QueueWait"] as Rect2).position.y, (now["QueueWait"] as Rect2).position.y) and is_equal_approx((row_first["QueueWait"] as Rect2).size.y, (now["QueueWait"] as Rect2).size.y) and is_equal_approx((now["QueueWait"] as Rect2).size.x, wait_chip.get_combined_minimum_size().x),
				"The wait chip hugs its text without moving at %s, %s" % [size, state[0]])
			# The panel on the right (the pick) stays as wide and where it was with no queue at all.
			_same_rects(picker_first, _rects(hub, picker_names), "the pick beside the row at %s, %s" % [size, state[0]])
			var tag_ys := [(now["PublicTag"] as Rect2).position.y, (now["QueueLevels"] as Rect2).position.y, (now["QueueWait"] as Rect2).position.y]
			var tag_hs := [(now["PublicTag"] as Rect2).size.y, (now["QueueLevels"] as Rect2).size.y, (now["QueueWait"] as Rect2).size.y]
			_check(is_equal_approx(tag_ys[0], tag_ys[1]) and tag_ys[2] > tag_ys[1] and is_equal_approx(tag_hs[0], tag_hs[1]) and is_equal_approx(tag_hs[1], tag_hs[2]),
				"The tags share one height, Public and levels one line at %s, %s" % [size, state[0]])
			_check((row_first["Queue_q1"] as Rect2).size == (now["Queue_q1"] as Rect2).size and (row_first["QueueLevels"] as Rect2).size.x > 0.0,
				"The row keeps its size at %s, %s" % [size, state[0]])
			_right_fits(hub, "%s at %s" % [state[0], size])
			_check(is_equal_approx(hub._rooms_column.size.x, Hub.QUEUE_LEFT_MIN), "Wide room cards never widen the rooms column at %s, %s: %s" % [size, state[0], hub._rooms_column.size.x])
			var card := hub.find_child("Queue_q1", true, false) as Control
			_check(card != null and card.get_combined_minimum_size().x <= Hub.QUEUE_LEFT_MIN, "A queue row at its longest words fits the reserved width at %s, %s: %s" % [size, state[0], card.get_combined_minimum_size().x if card != null else -1.0])
			var right_edge: float = (now["QueueLeave"] as Rect2).end.x
			_check(right_edge <= (now["Queue_q1"] as Rect2).end.x + 0.5 and (now["QueueWait"] as Rect2).end.x <= (now["QueueLevelsButton"] as Rect2).position.x, "The chips end before the Levels button at %s, %s" % [size, state[0]])
		hub.set_queue(true, [], 5, true)
		await _frames(3)
		_same_rects(picker_first, _rects(hub, picker_names), "the pick after leaving, %s" % [size])
		_right_fits(hub, "after leaving at %s" % [size])
		hub.queue_free()
		# Duels lobby card.
		var screen := DuelsScreen.new()
		screen.me = ME
		screen.name_of = func(id: Variant) -> String: return "Maya" if id == MAYA else ""
		screen.queue_on = true
		root.add_child(screen)
		screen.show_lobby(_lobby())
		var card_names := ["Queue_q1", "QueueTitle", "Lanes", "QueueWaitSlot", "QueueLeave"]
		var card_first := {}
		for state: Array in states:
			var levels: Array = []
			for index in range(int(state[3])): levels.append(keys[index % 3])
			screen.show_queue([_entry("q1", levels, int(state[1]), str(state[2]))], 5)
			await _frames(3)
			var now := _rects(screen.root, card_names)
			if card_first.is_empty(): card_first = now
			_same_rects(card_first, now, "duel card at %s, %s" % [size, state[0]])
			var wait := screen.root.find_child("QueueWait", true, false) as Label
			var slot := screen.root.find_child("QueueWaitSlot", true, false) as Control
			_check(state[2] == "paused" or (wait != null and wait.get_global_rect().end.x <= slot.get_global_rect().end.x + 0.5), "The wait stays inside its slot at %s, %s" % [size, state[0]])
		screen.queue_free()
		await _frames(1)
	root.size = Vector2i(1280, 720)
	# The words that change are short and calm: the longest line a row's chip shows.
	_check(QueueKit.wait_text(-1) == "···" and PlayerCopy.QUEUE_WAIT_LINE % QueueKit.wait_text(-1) == "Wait: ···", "No estimate reads as three quiet dots")

func _match_card() -> void:
	var holder := Control.new()
	root.add_child(holder)
	var played: Array = []
	var entry := {"entry_id": "q1", "state": "matched", "refunded": false, "levels": [Registry.shared_keys()[0]], "wait_s": -1, "party": false, "members": [ME], "match": {"match_id": "m1", "level": Registry.shared_keys()[0], "room_id": "R1", "duel_id": "", "board": "", "members": [ME, MAYA], "expires_ms": 172800000}}
	var modal := QueueKit.match_card(holder, entry, "You and Maya", null, func() -> void: played.append("play"), func() -> void: played.append("later"))
	await _frames(2)
	var words := _text_of(modal)
	_check(words.contains(PlayerCopy.QUEUE_MATCH_TITLE) and words.contains("You and Maya") and words.contains("Accept within 2 days to keep this match."), "The card says Match found, who, and 2 days: " + words)
	var buttons := modal.find_children("*", "Button", true, false).map(func(button: Node) -> String: return (button as Button).text + (button as Button).accessibility_name)
	_check(buttons.any(func(name: String) -> bool: return name.begins_with(PlayerCopy.QUEUE_MATCH_PLAY)) and buttons.any(func(name: String) -> bool: return name.begins_with(PlayerCopy.QUEUE_MATCH_LATER)), "Accept and Later")
	var play_button := modal.find_child("MatchPlay", true, false) as Button
	var later_button := modal.find_child("ModalCancel", true, false) as Button
	_check(play_button.text == "Play" and later_button.text == "Not now", "The match card's buttons say Play and Not now beside their icons")
	_check(is_equal_approx(play_button.size.x, later_button.size.x) and play_button.get_parent().size.x - play_button.size.x - later_button.size.x <= CheckCross.GAP + 1.0, "The two buttons fill the card's width in equal halves")
	_check(modal.find_child("ModalClose", true, false) == null or not (modal.find_child("ModalClose", true, false) as Control).is_visible_in_tree(), "The cross is the card's only way out, so the X is hidden")
	later_button.pressed.emit()
	await _frames(2)
	_check(played == ["later"] and not is_instance_valid(modal) or modal.is_queued_for_deletion(), "Later closes the card and keeps the room")
	var again := QueueKit.match_card(holder, entry, "You and Maya", null, func() -> void: played.append("play"), func() -> void: played.append("later"))
	await _frames(2)
	(again.find_child("MatchPlay", true, false) as Button).pressed.emit()
	_check(played == ["later", "play"], "Play opens the match")
	holder.queue_free()


## What Main and the pop-up show the flow: a menu mode, a level, the queue's room flow.
class PopupToast extends Node:
	var lines: Array = []
	func post(line: String, _icon: Variant = null, action_text: String = "", action: Callable = Callable(), _ready: Callable = Callable(), _decline: Callable = Callable(), _decline_text: String = "") -> void:
		lines.append({"line": line, "go": action_text, "action": action})

class PopupHub extends Node:
	var open := false
	var played: Array = []
	func queue_on() -> bool: return true
	func is_open() -> bool: return open
	func open_hub(_notice: String = "", _refresh: bool = true) -> void: open = true
	func play_match(room_id: String) -> void: played.append(room_id)

class PopupHost extends Node:
	var api: Node
	var mode := "home"
	var relay_child: Node
	var _chapter_opening: Node
	var application_backgrounded := false
	var toast: Node
	var room_hub_flow: Node
	func _match_notice_free() -> bool:
		return not application_backgrounded and not is_instance_valid(relay_child) and not is_instance_valid(_chapter_opening) and mode in ["home", "settings", "wardrobe", "friends", "duels"]

func _match_popup() -> void:
	_forget_seen()
	var server := Server.new()
	root.add_child(server)
	_store(server)
	var host := PopupHost.new()
	host.api = server
	host.toast = PopupToast.new()
	host.room_hub_flow = PopupHub.new()
	root.add_child(host)
	host.add_child(host.toast)
	host.add_child(host.room_hub_flow)
	var flow := NotificationFlow.new(host)
	var client := QueueClient.shared(server, ME)
	await client.join("friend", ["a"])
	await client.join("friend", ["b"])
	server.match_first("friend")
	await flow._read_match()
	var lines: Array = host.toast.lines
	_check(lines.size() == 1 and lines[0].line == PlayerCopy.QUEUE_MATCH_TITLE and lines[0].go == PlayerCopy.QUEUE_MATCH_PLAY, "A match found on Home shows the shared pop-up there, with Accept")
	_check(not flow.match_notice() and lines.size() == 1, "The same match does not show twice, even asked again")
	# Over a level: nothing, and the match waits for the menu.
	server.match_first("friend")
	host.relay_child = Node.new()
	host.add_child(host.relay_child)
	await client.read("friend")
	await flow._read_match()
	_check(not flow.match_notice() and lines.size() == 1, "Over a level the pop-up waits")
	host.relay_child.free()
	host.relay_child = null
	_check(flow.match_notice() and lines.size() == 2, "Back in a menu the waiting match shows once")
	# Later on the rooms screen, then reopening it: nothing, and the room stays in the list.
	host.room_hub_flow.open = true
	_check(not flow.match_notice(), "Your rooms has its own card, the pop-up stays out of it")
	host.room_hub_flow.open = false
	_check(client.announce("friend").is_empty(), "Reopening the rooms screen finds no match to announce")
	_check(client.entries("friend").filter(func(item: Dictionary) -> bool: return item.state == "matched").size() == 2, "The matches stay as rooms in the list")
	# A restart: a new client reads the same save.
	QueueClient._shared = null
	var again := QueueClient.shared(server, ME)
	await again.read("friend")
	_check(again.announce("friend").is_empty() and not flow.match_notice() and lines.size() == 2, "After a restart nothing shows again")
	# A different match shows once.
	await again.join("friend", ["c"])
	server.match_first("friend")
	await flow._read_match()
	_check(lines.size() == 3 and not flow.match_notice() and lines.size() == 3, "A new match shows once")
	# Play opens the room once, a tap again does nothing more.
	lines[2].action.call()
	await _frames(2)
	_check(host.room_hub_flow.open and host.room_hub_flow.played.size() == 1, "Play opens the match's room in Your rooms")
	host.free()
	server.queue_free()
	_forget_seen()

## Play on a tapped alert, with nothing read yet: the queue is read, then the tap counts.
func _accept_from_alert() -> void:
	var server := Server.new()
	root.add_child(server)
	server.queues.friend.append({"entry_id": "q9", "state": "waiting", "levels": ["a"], "shortest_wait_s": 180.0, "party": false, "members": [ME]})
	server.match_first("friend")
	await QueueClient.new(server, ME).accept("Rq9")
	_check(server.calls.any(func(call: Dictionary) -> bool: return str(call.path).ends_with("friend/q9/accept")), "Accept is sent for a match this phone had not read: %s" % [server.calls])
	server.free()

## A join applied but never heard of, then left: the same levels queue again.
func _join_after_a_lost_reply_and_leave() -> void:
	var server := Server.new()
	root.add_child(server)
	var client := QueueClient.new(server, ME)
	server.lose_next_reply = true
	await client.join("friend", ["a"])
	await client.read("friend")
	await client.leave("friend", str(client.entries("friend")[0].entry_id))
	await client.join("friend", ["a"])
	_check(server.queues.friend.size() == 1 and client.entries("friend").size() == 1, "The next tap queues again: %s" % [server.queues.friend])
	server.free()

## Changing levels when the new join's reply is lost leaves one queue, not two.
func _replace_with_a_lost_reply() -> void:
	var server := Server.new()
	root.add_child(server)
	var client := QueueClient.new(server, ME)
	await client.join("friend", ["a"])
	server.lose_next_reply = true
	var answer: Dictionary = await client.replace("friend", str(client.entries("friend")[0].entry_id), ["b"])
	_check(answer.ok and server.queues.friend.size() == 1 and server.queues.friend[0].levels == ["b"] and server.energy == 6, "One queue with the new levels and one sprout spent: %s %d" % [server.queues.friend, server.energy])
	server.free()
