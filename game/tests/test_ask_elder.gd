extends SceneTree
## Ask Elder Cane (presentation/ask_elder.gd) in a real solo level, with made-up hints of one, two and eight steps:
## - off with the story: today's free line, no button; on: no free line anywhere, the button in play;
## - the first tap spends one whistle, the pip toots, Elder turns up and says the step with a dot for each step; the next ones go
##   through the hint card, which reads the heard ones for free and has no next row after the last;
## - no tick, no change of the simulation or the recording while he talks or the card is open;
## - a skip, a pause, the lobby and leaving mid way never lose a paid step, and it is there after a restart; a start over asks afresh;
## - a whistle blown offline is spent once at the server, whatever was lost on the way.
const Preview = preload("res://relay_preview.gd")
const Journey = preload("res://services/relay_journey.gd")
const Index = preload("res://content/chapters/index.gd")
const LevelWords = preload("res://services/level_words.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Items = preload("res://services/items.gd")
const Whistles = preload("res://services/whistles.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const WardrobeClient = preload("res://services/wardrobe_client.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const Connectivity = preload("res://services/connectivity.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const LevelShop = preload("res://services/level_shop.gd")
const ItemButton = preload("res://presentation/item_button.gd")
const TalkScript = preload("res://services/talk_script.gd")
const KEY := "first-steps@2"
# Synthetic only.
const SERVER := "https://whistles.example.test"
const ME := "wwwwwwwwwwwwwwwwwwwwww"
var checks := 0
var failures := 0
var directory := "user://ask-elder-%s" % Crypto.new().generate_random_bytes(8).hex_encode()

class Online extends RefCounted:
	var on := true
	signal changed(online: bool)
	func online() -> bool: return on
	func check_now() -> void: pass

## The spend route as the server keeps it: each key once, its first receipt again after that.
class Server extends RefCounted:
	var whistles := 3
	var receipts := {}
	## Answers lost on their way back.
	var lose := 0
	var keys: Array = []
	func items() -> Dictionary:
		return {"schema_version": 1.0, "counts": {"name_tag": 0.0, "whistle": float(whistles), "sprout_refill": 0.0}, "prices": {}, "name_tag_cost": 1.0}
	func call_it(method: int, _path: String, body: Dictionary) -> Dictionary:
		await Engine.get_main_loop().process_frame
		if method == HTTPClient.METHOD_GET: return {"ok": true, "status": 200, "data": wallet()}
		keys.append(body.idempotency_key)
		if not receipts.has(body.idempotency_key):
			if whistles < 1: return {"ok": false, "status": 402, "code": "items_short"}
			whistles -= 1
			receipts[body.idempotency_key] = {"schema_version": 1.0, "op": "use_item", "balance": 0.0, "items": items()}
		if lose > 0:
			lose -= 1
			return {"ok": false, "status": 0, "code": "connection_interrupted"}
		return {"ok": true, "status": 200, "data": receipts[body.idempotency_key].duplicate(true)}
	func wallet() -> Dictionary:
		return {"schema_version": 1.0, "balance": 0.0, "earned": 0.0, "bank": 0.0, "items": items(),
			"wardrobe": {"items": [], "packs": [], "look": {}, "look_revision": 1.0, "offered": []}}

class Shop extends Node:
	var client: RefCounted
	func wardrobe_client() -> RefCounted: return client

class Main extends Node:
	var api := {"base_url": SERVER, "player_id": ME, "device_token": "synthetic"}
	var scope := {"server": SERVER, "owner": ME}
	func _names_scope() -> Dictionary: return scope

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1600, 720)
	DirAccess.make_dir_recursive_absolute(directory)
	Connectivity.use_shared(Online.new())
	TalkScript.folder = directory.path_join("no-talks/")
	await _off()
	OS.set_environment(Index.STORY_ENV, "1")
	for count: int in [1, 2, 8]: await _whole_list(count)
	await _never_lost()
	await _none_left()
	await _hard()
	_kept()
	_shop()
	await _settles()
	OS.set_environment(Index.STORY_ENV, "")
	LevelWords.file = LevelWords.FILE
	Whistles.use_shared(null)
	Items.use_shared(null)
	Connectivity.use_shared(null)
	for filename: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	print("ASK ELDER: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

# --- The pieces -------------------------------------------------------------

## `count` made-up steps for the first turn.
func _words(count: int) -> Array:
	var steps: Array = range(count).map(func(at: int) -> String: return "Plum number %d." % (at + 1))
	var file := FileAccess.open(directory.path_join("words-%d.json" % count), FileAccess.WRITE)
	file.store_string(JSON.stringify({"hints": {"FIRST_STEPS_LIFT_HINT_A_SOLO": steps, "FIRST_STEPS_LIFT_HINT_A": ["Somebody else's plum."]}}))
	file.close()
	LevelWords.file = directory.path_join("words-%d.json" % count)
	return steps

## This player with `have` whistles at the server's last count, and a ledger in `name`.
func _ledger(name: String, have: int) -> RefCounted:
	Items.use_shared(Items.new())
	var ledger: RefCounted = Whistles.new(directory.path_join(name + ".json"))
	ledger.scope_source = func() -> Dictionary: return {"server": SERVER, "owner": ME}
	Items.shared().changed.connect(ledger.note)
	Whistles.use_shared(ledger)
	var server := Server.new()
	server.whistles = have
	Items.shared().note_view(SERVER, ME, server.wallet())
	return ledger

func _open(name: String) -> Node:
	var screen: Node = Preview.new()
	screen.chapter_key = KEY
	screen.journey = Journey.new(directory.path_join(name + "-journey.json"), null, KEY)
	screen.settings = {"haptics": false, "reduced_motion": true, "assistance": true, "left_handed": false}
	screen.level_talk.run.seen.path = directory.path_join(name + "-seen.json")
	screen.level_talk.notes.path = directory.path_join(name + "-notes.json")
	screen.ending_flow.seen.path = directory.path_join(name + "-ending.json")
	root.add_child(screen)
	screen.set_physics_process(false)
	screen.set_process(false)
	for _frame in 600:
		if screen.mode != "loading": break
		await process_frame
		screen._poll_journal_load()
	return screen

func _close(screen: Node) -> void:
	root.remove_child(screen)
	screen.free()
	await process_frame

func _button(screen: Node) -> Button:
	return screen.controls.elder_button

func _asked(screen: Node) -> bool:
	return is_instance_valid(_button(screen)) and _button(screen).visible

## The pip toots and Elder is there, by hand.
func _arrive(screen: Node) -> void:
	var arrival: CanvasLayer = screen.ask_elder._call
	arrival.set_process(false)
	for _step in 100:
		if not arrival.playing(): return
		arrival.advance(0.05)

## His words to their end, then a tap, until the turn is on again.
func _hear(screen: Node) -> void:
	for _step in 400:
		if not screen.level_talk.talking(): return
		var view: Control = screen.level_talk.view
		if view != null and view._out: view.tapped()
		if screen.level_talk.view != null: screen.level_talk.view._process(0.1)
		if is_instance_valid(screen.level_talk.shot): screen.level_talk.shot._process(0.1)
	_check(false, "He goes again")

func _card(screen: Node) -> Control:
	return screen.controls.ui.find_child("HintCard", true, false)

func _rows(card: Control) -> Array:
	return card.find_child("HintsHeard", true, false).get_child(0).get_children().map(func(row: Node) -> String: return row.find_children("*", "Label", true, false)[1].text)

# --- The cases --------------------------------------------------------------

func _off() -> void:
	_words(2)
	_ledger("off", 3)
	var screen: Node = await _open("off")
	_check(_all_words(screen.overlay).contains(PlayerCopy.from_canonical(PlayerCopy.FIRST_STEPS_LIFT_HINT_A, true)), "Off, the level's page has today's hint")
	screen._start_play()
	_same(screen.controls.hint_label.text, PlayerCopy.from_canonical(PlayerCopy.FIRST_STEPS_LIFT_HINT_A, true), "Off, the free line is today's")
	_check(not _asked(screen), "and there is no button")
	await _close(screen)

## Every step of a list, one whistle each, then none to ask for.
func _whole_list(count: int) -> void:
	var steps := _words(count)
	var ledger := _ledger("list-%d" % count, count + 1)
	var screen: Node = await _open("list-%d" % count)
	var today := PlayerCopy.from_canonical(PlayerCopy.FIRST_STEPS_LIFT_HINT_A, true)
	_check(not _all_words(screen.overlay).contains(today), "On, the ready page has no hint")
	screen._start_play()
	_same(screen.controls.hint_label.text, "", "On, no hint is free in play")
	_check(_asked(screen) and _button(screen).get_meta(ItemButton.STATE) == "some", "The button asks for a whistle")
	for index in 5: screen.sim.step({})
	var before := [screen.sim.state_hash(), int(screen.sim.tick), JSON.stringify(screen.sim.snapshot())]
	for at in count:
		_button(screen).pressed.emit()
		if at > 0:
			var card := _card(screen)
			_check(card != null and screen.mode == "paused" and not screen.running, "From the second ask it opens the card, and the turn stands still")
			_same(_rows(card), steps.slice(0, at), "with the hints heard so far")
			(card.find_child("AskNext", true, false) as Button).pressed.emit()
			await process_frame
		_check(screen.mode == LevelTalk.MODE and not screen.running and not screen.hud.visible, "Step %d of %d holds the level" % [at + 1, count])
		_same(ledger.count(), count - at, "and costs one whistle")
		_arrive(screen)
		_same(screen.level_talk.view.panel.words.text, steps[at], "Elder says that step")
		_same(screen.level_talk.view.panel._dots_of, [at + 1, count], "with a dot for each")
		_hear(screen)
		_check(screen.mode == "play" and screen.running and screen.hud.visible, "and the turn goes on")
		_same([screen.sim.state_hash(), int(screen.sim.tick), JSON.stringify(screen.sim.snapshot())], before, "exactly where it was")
	screen._update_hud(screen.sim.snapshot())
	_check(_button(screen).get_meta(ItemButton.STATE) == "free", "The button has no price once there is something to read")
	_button(screen).pressed.emit()
	_same(_rows(_card(screen)), steps, "All of them can be read again")
	_check(_card(screen).find_child("NextHint", true, false) == null, "and there is none left to ask for")
	await process_frame
	await process_frame
	var panel: Control = _card(screen).find_child("ModalPanel", true, false)
	_check(panel.get_global_rect().end.y <= 720.0 and panel.get_global_rect().position.y >= 0.0, "The card fits the screen with %d" % count)
	_card(screen).close()
	await process_frame
	_same(ledger.count(), 1, "Reading costs nothing")
	_check(screen.mode == "play" and screen.running, "Closing it plays on")
	await _close(screen)

func _all_words(from: Node) -> String:
	return "\n".join(from.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text))

## However he is left, the step paid for is there to read.
func _never_lost() -> void:
	var steps := _words(8)
	var ledger := _ledger("lost", 9)
	var screen: Node = await _open("lost")
	screen._start_play()
	_button(screen).pressed.emit()
	_check(screen.ask_elder._call.playing() and screen.level_talk.view.sticker.modulate.a == 0.0, "He is on his way")
	screen._pause()
	_check(screen.mode == "paused" and not screen.ask_elder._call.visible, "A pause on the way holds him")
	screen.level_talk.resume()
	_check(screen.mode == LevelTalk.MODE and screen.ask_elder._call.visible and screen.ask_elder._call.playing(), "and he comes on after it")
	screen.level_talk.view.tapped()
	_check(not screen.ask_elder._call.playing() and screen.level_talk.view.panel.words.text == steps[0] and screen.level_talk.view.sticker.modulate.a == 1.0, "A tap brings him at once, with his words")
	_hear(screen)
	_same([ledger.count(), ledger.heard("solo|" + KEY, "a-little-lift|a")], [8, 1], "One whistle, one hint")
	# Skipped while he is still on his way, and as the plank comes up.
	for early: bool in [true, false]:
		screen.ask_elder.next()
		var arrival: CanvasLayer = screen.ask_elder._call
		arrival.set_process(false)
		if not early:
			while not arrival._coming: arrival.advance(0.01)
		screen.level_talk.skip()
		_hear(screen)
		_check(screen.mode == "play" and screen.running and not arrival.playing() and not is_instance_valid(arrival._whistle), "Skipped, the turn goes on")
	_same([ledger.count(), ledger.heard("solo|" + KEY, "a-little-lift|a")], [6, 3], "and both hints are kept")
	screen.ask_elder.next()
	screen._pause()
	screen._to_lobby()
	_check(not screen.level_talk.talking() and not screen.ask_elder._call.playing(), "The lobby puts him away")
	_same(ledger.heard("solo|" + KEY, "a-little-lift|a"), 4, "with the hint kept")
	screen._start_play()
	screen.ask_elder.next()
	await _close(screen)
	# The app opens again.
	var again: RefCounted = Whistles.new(ledger.path)
	again.scope_source = ledger.scope_source
	Whistles.use_shared(again)
	screen = await _open("lost")
	screen._start_play()
	_same([again.count(), screen.ask_elder.heard()], [4, 5], "The app closed on him: five heard, five spent")
	_button(screen).pressed.emit()
	_same(_rows(_card(screen)), steps.slice(0, 5), "and all five are in the card")
	_card(screen).close()
	screen.ask_elder.level_restarted()
	_same([again.count(), screen.ask_elder.heard()], [4, 0], "A start over asks afresh, and gives no whistle back")
	await _close(screen)

func _none_left() -> void:
	_words(2)
	var ledger := _ledger("none", 0)
	var screen: Node = await _open("none")
	screen._start_play()
	_check(_asked(screen) and _button(screen).get_meta(ItemButton.STATE) == "none", "With no whistle the button offers one")
	_button(screen).pressed.emit()
	_check(screen.mode == "play" and screen.ask_elder.heard() == 0 and ledger.waiting(SERVER, ME).is_empty(), "With nobody signed in to buy, the tap changes nothing")
	_check(not screen.toast.text.is_empty() if "toast" in screen else true, "and says why")
	await _close(screen)

func _hard() -> void:
	_words(2)
	_ledger("hard", 3)
	var screen: Node = await _open("hard")
	screen._start_play()
	_check(_asked(screen), "In play it can be asked")
	screen.ask_elder._at = []
	var flow: Variant = screen.hard_flow
	screen.hard_flow = HardOn.new()
	_check(screen.ask_elder.steps().is_empty(), "Not in Hard")
	screen.hard_flow = flow
	await _close(screen)

class HardOn extends RefCounted:
	func on() -> bool: return true

## The ledger alone: per player, bounded, and a broken file is an empty one.
func _kept() -> void:
	var ledger := _ledger("kept", 3)
	_check(ledger.blow("room|one", "s|a") and ledger.blow("room|one", "s|a") and ledger.blow("room|two", "s|b"), "Three to blow")
	_check(not ledger.blow("room|two", "s|b") and ledger.count() == 0 and ledger.heard("room|two", "s|b") == 1, "and no fourth")
	var read: RefCounted = Whistles.new(ledger.path)
	read.scope_source = ledger.scope_source
	_same([read.count(), read.heard("room|one", "s|a"), read.heard("room|one", "s|b")], [0, 2, 0], "Read back from the phone")
	read.scope_source = func() -> Dictionary: return {"server": SERVER, "owner": "vvvvvvvvvvvvvvvvvvvvvv"}
	_same([read.count(), read.heard("room|one", "s|a")], [0, 0], "Another player has none of it")
	_check(read.clear_owner(ME) and Whistles.new(ledger.path).waiting(SERVER, ME).is_empty(), "A deleted account's go")
	var file := FileAccess.open(ledger.path, FileAccess.WRITE)
	file.store_string("{")
	file.close()
	_same(Whistles.new(ledger.path).waiting(SERVER, ME), [], "A broken file is an empty one")

## What a solo level is handed by Main, once.
func _shop() -> void:
	var main := Main.new()
	var level := Node.new()
	root.add_child(level)
	var ledger := _ledger("shop", 2)
	ledger.scope_source = main._names_scope
	LevelShop.hand_over(main)
	main.free()
	_same(ledger.count(), 0, "Main gone, nobody is asked for")
	var shop: Node = LevelShop.take(level)
	_same(ledger.count(), 2, "until the level says who plays")
	_check(shop != null and shop._names_scope().owner == ME and shop.api.player_id == ME and shop.wardrobe_client() != null, "A solo level can spend and buy for the player")
	_check(LevelShop.take(level) == null, "It is handed over once")
	main = Main.new()
	main.scope = {}
	LevelShop.hand_over(main)
	_check(LevelShop.take(level) == null, "Nobody signed in, no shop")
	level.free()
	main.free()

func _settles() -> void:
	var ledger := _ledger("settles", 5)
	var server := Server.new()
	server.whistles = 5
	var online := Online.new()
	online.on = false
	var wardrobe: RefCounted = Wardrobe.new(directory.path_join("wardrobe.json"))
	wardrobe.set_enabled(SERVER, ME, true, true)
	var client: RefCounted = WardrobeClient.new(null, func() -> Dictionary: return {"server": SERVER, "owner": ME}, server.call_it, wardrobe, PollenWallet.new(directory.path_join("wallet.json")))
	client.connectivity = online
	ledger.blow("solo|x", "s|a")
	ledger.blow("solo|x", "s|a")
	await client.sync()
	_same([server.keys.size(), ledger.count(), ledger.waiting(SERVER, ME).size()], [0, 3, 2], "Offline they wait, and are already gone from the count")
	online.on = true
	await client.sync()
	_same([server.whistles, ledger.count(), ledger.waiting(SERVER, ME).size()], [3, 3, 0], "Online each is spent once")
	_check(server.receipts.size() == 2, "under its own key")
	# The server took it and no answer came back.
	server.lose = 3
	ledger.blow("solo|x", "s|a")
	await client.sync()
	_same([server.whistles, ledger.count(), ledger.waiting(SERVER, ME).size()], [2, 2, 1], "A lost answer leaves it waiting")
	var opened: RefCounted = Whistles.new(ledger.path)
	opened.scope_source = ledger.scope_source
	Items.shared().changed.disconnect(ledger.note)
	Items.shared().changed.connect(opened.note)
	Whistles.use_shared(opened)
	await client.sync()
	_same([server.whistles, opened.count(), opened.waiting(SERVER, ME).size()], [2, 2, 0], "and the same key after a restart takes no second one")
	# Another phone spent the rest first.
	server.whistles = 0
	opened.blow("solo|x", "s|a")
	await client.sync()
	_same([server.whistles, opened.count(), opened.waiting(SERVER, ME).size(), opened.heard("solo|x", "s|a")], [0, 0, 0, 4], "One the server has no whistle for goes, and the hint stays")

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if okay: return
	failures += 1
	push_error(label)
	print("FAIL: " + label)
