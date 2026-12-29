extends SceneTree
## Ask Elder Cane (presentation/ask_elder.gd) in a real solo level, with made-up hints of one, two and eight steps:
## - off with the story: today's free line, no button; on: no free line anywhere, the button in play;
## - the first tap spends one whistle, the pip toots, Elder turns up and says the step with a dot for each step; the next ones go
##   through the hint card, which reads the heard ones for free and has no next row after the last;
## - no tick, no change of the simulation or the recording while he talks or the card is open;
## - a skip, a pause, the lobby and leaving mid way never lose a paid step, and it is there after a restart; a start over asks afresh;
## - a whistle blown offline is spent once at the server, whatever was lost on the way;
## - a buy card that opens again stops the turn again; a throw aim waits under the talk and the card; a solo level sends what was
##   blown as the phone comes back; before the server ever answered there are the item's start, also with nobody signed in;
## - Hard and duels ask too, a solo level's Hard run with heard hints of its own;
## - a solo level with no friend code makes one on the tap that would buy, claims the finished levels and opens the buy card;
## - with Play Games and a server that asks for the account (the stand-in refuses a spend from an unlinked code, as the server
##   does): the tap signs in by online play's card when needed and links, the turn waits behind a card meanwhile, and nothing
##   is made while signed out or while the account's own friend code could come back.
const Preview = preload("res://relay_preview.gd")
const Journey = preload("res://services/relay_journey.gd")
const Index = preload("res://content/chapters/index.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LevelWords = preload("res://services/level_words.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Items = preload("res://services/items.gd")
## A one-time gift of the item table: three whistles.
const GIFT := "pip_school"
const Whistles = preload("res://services/whistles.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const WardrobeClient = preload("res://services/wardrobe_client.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const Connectivity = preload("res://services/connectivity.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const LevelAccount = preload("res://presentation/level_account.gd")
const Talk = preload("res://presentation/talk/talk_panel.gd")
const ItemButton = preload("res://presentation/item_button.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const PollenClient = preload("res://services/pollen_client.gd")
const Secrets = preload("res://tests/test_identity_wait.gd").Secrets
const PlatformGames = preload("res://services/platform_games/platform_games.gd")
const WEB_CLIENT := "123456789012-syntheticclientabc.apps.googleusercontent.com"
const MADE := "nnnnnnnnnnnnnnnnnnnnnn"
const CAPABILITIES := {"api_version": 2, "simulation_version": 2, "recording_version": 2, "mutations_enabled": true, "validation": "structural_client_replay_required", "chapters": [], "pollen_version": 1, "pollen_wardrobe_version": 1}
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
	var probe: Callable
	func online() -> bool: return on
	func check_now() -> void: pass

## The spend route as the server keeps it: each key once, its first receipt again after that.
class Server extends RefCounted:
	var whistles := 3
	var receipts := {}
	## Answers lost on their way back.
	var lose := 0
	var keys: Array = []
	var balance := 0.0
	## The code every spend is refused with, or "".
	var refuse := ""
	## Gift id -> how often it was asked for.
	var gifts := {}
	var no_gifts := false
	var refuse_status := 409
	## Spends that arrived, refused ones too.
	var spends := 0
	## REQUIRE_PLATFORM (backend platform-gate.ts): a spend from a friend code with no platform link is refused.
	var required := false
	var linked := false
	var gated := 0
	func items() -> Dictionary:
		return {"schema_version": 1.0, "counts": {"name_tag": 0.0, "whistle": float(whistles), "sprout_refill": 0.0}, "prices": {}, "name_tag_cost": 1.0}
	func call_it(method: int, _path: String, body: Dictionary) -> Dictionary:
		await Engine.get_main_loop().process_frame
		if method == HTTPClient.METHOD_GET: return {"ok": true, "status": 200, "data": wallet()}
		if _path == PollenClient.CLEARS_PATH:
			balance += 1200 * body.claims.size()
			return {"ok": true, "status": 200, "data": {"results": body.claims.map(func(claim: Dictionary) -> Dictionary: return claim.merged({"status": "credited", "credited": 1200, "balance": int(balance)}))}}
		if required and not linked:
			gated += 1
			return {"ok": false, "status": 403, "code": "platform_required"}
		if body.kind == "item_gift": return gift(body)
		spends += 1
		if not refuse.is_empty(): return {"ok": false, "status": refuse_status, "code": refuse}
		keys.append(body.idempotency_key)
		if not receipts.has(body.idempotency_key):
			if whistles < 1: return {"ok": false, "status": 402, "code": "items_short"}
			whistles -= 1
			receipts[body.idempotency_key] = {"schema_version": 1.0, "op": "use_item", "balance": 0.0, "items": items()}
		if lose > 0:
			lose -= 1
			return {"ok": false, "status": 0, "code": "connection_interrupted"}
		return {"ok": true, "status": 200, "data": receipts[body.idempotency_key].duplicate(true)}
	## backend/src/pollen/items.ts giveGift: once per player, whatever key asks.
	func gift(body: Dictionary) -> Dictionary:
		if no_gifts: return {"ok": false, "status": 404, "code": "unknown_item"}
		if not body.id in gifts: whistles += int(Items.gift(body.id).whistle)
		gifts[body.id] = int(gifts.get(body.id, 0)) + 1
		if lose > 0:
			lose -= 1
			return {"ok": false, "status": 0, "code": "connection_interrupted"}
		return {"ok": true, "status": 200, "data": {"schema_version": 1.0, "op": "item_gift", "balance": 0.0, "items": items()}}
	func wallet() -> Dictionary:
		return {"schema_version": 1.0, "balance": balance, "earned": balance, "bank": 0.0, "items": items(),
			"wardrobe": {"items": [], "packs": [], "look": {}, "look_revision": 1.0, "offered": []}}

class Shop extends Node:
	var client: RefCounted
	func wardrobe_client() -> RefCounted: return client
	func _toast(_line: String) -> void: pass
	func _names_scope() -> Dictionary: return {}

class Main extends Node:
	var api := {"base_url": SERVER, "player_id": ME, "device_token": "synthetic"}
	var scope := {"server": SERVER, "owner": ME}
	func _names_scope() -> Dictionary: return scope

## A phone with no friend code: what Main hands a level.
class Unsigned extends Node:
	var api := {"base_url": SERVER, "player_id": "", "device_token": ""}
	var allowed := true
	var home_keepsakes: RefCounted = Finished.new()
	func _names_scope() -> Dictionary: return {}
	func quiet_identity_allowed() -> bool: return allowed

class Provider extends "res://services/platform_games/games_provider.gd":
	var signed := true
	## Whether the sign-in sheet signs in, once shown.
	var sheet := true
	var sheets := 0
	func kind() -> String: return PLAY_GAMES
	func available() -> bool: return true
	func authenticate(interactive: bool) -> Dictionary:
		await Engine.get_main_loop().process_frame
		if interactive:
			sheets += 1
			signed = sheet
		return {"ok": true, "signed_in": signed, "player_key": "a".repeat(64) if signed else ""}
	func server_credential(_web_client_id: String) -> Dictionary: return {"ok": true, "credential": {"server_auth_code": "4/0Asynthetic-code"}}

class Finished extends RefCounted:
	func solo_finished_levels() -> Array[String]: return ["first-steps"]

class Api extends RoomsApi:
	var server: RefCounted
	var made := 0
	## Friend code answers lost on their way back.
	var lose := 0
	## The account has a friend code of its own waiting; link answers lost on their way back.
	var waiting := false
	var lose_link := 0
	var links := 0
	## While true the account's restore check gets no answer; `asked` once one waits.
	var held := false
	var asked := false
	func request_json_with_headers(method: int, path: String, body: Dictionary, _extra: PackedStringArray, still: Callable = Callable()) -> Dictionary:
		return await request_json(method, path, body, still)
	func request_json(method: int, path: String, body: Dictionary = {}, still: Callable = Callable()) -> Dictionary:
		await Engine.get_main_loop().process_frame
		if path == "/v1/platform/restore":
			if not body.has("schema_version"): return {"ok": false, "status": 400, "code": "invalid_platform_request"}
			while held:
				asked = true
				await Engine.get_main_loop().process_frame
			return {"ok": true, "status": 200, "data": {"provider": "play_games", "linked": waiting}}
		if path == "/v1/platform/link":
			links += 1
			if lose_link > 0:
				lose_link -= 1
				return {"ok": false, "status": 0, "code": "connection_interrupted"}
			server.linked = true
			return {"ok": true, "status": 200, "data": {"provider": "play_games", "status": "linked", "changed": true}}
		if path == "/v1/identity":
			made += 1
			if lose > 0:
				lose -= 1
				return {"ok": false, "status": 0, "code": "connection_interrupted", "error": "lost"}
			return {"ok": true, "status": 201, "data": {"player_id": MADE, "device_token": "synthetic-token", "recovery_code": "synthetic-recovery"}}
		if path == "/v2/capabilities": return {"ok": true, "status": 200, "data": CAPABILITIES.merged({"play_games_version": 1, "play_games_web_client_id": WEB_CLIENT, "platform_required_version": 1, "platform_linked": server.linked})}
		return await server.call_it(method, path, body)

class Room extends RefCounted:
	var coordinator: RefCounted = Duel.new()

class Duel extends RefCounted:
	func duel_room() -> bool: return true
	func snapshot() -> Dictionary: return {"room_id": "duel-room"}

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1600, 720)
	DirAccess.make_dir_recursive_absolute(directory)
	Connectivity.use_shared(Online.new())
	TalkScript.folder = directory.path_join("no-talks/")
	if not Index.STORY: await _off()
	OS.set_environment(Index.STORY_ENV, "1")
	for count: int in [1, 2, 8]: await _whole_list(count)
	await _never_lost()
	await _none_left()
	await _hard()
	await _quiet_code()
	await _platform_account()
	await _buy_again()
	await _aim_waits()
	_kept()
	_before_any_answer()
	await _shop()
	await _settles()
	await _gift()
	await _gift_in_a_level()
	await _items_off()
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
	_check(_all_words(screen.overlay).contains(screen.level_talk.standing(PlayerCopy.from_canonical(PlayerCopy.FIRST_STEPS_LIFT_HINT_A, true))), "Off, the level's page has today's hint")
	screen._start_play()
	_same(screen.controls.hint_label.text, screen.level_talk.standing(PlayerCopy.from_canonical(PlayerCopy.FIRST_STEPS_LIFT_HINT_A, true)), "Off, the free line is today's")
	_check(not _asked(screen), "and there is no button")
	await _close(screen)

## Every step of a list, one whistle each, then none to ask for.
func _whole_list(count: int) -> void:
	var steps := _words(count)
	var ledger := _ledger("list-%d" % count, count + 1)
	var screen: Node = await _open("list-%d" % count)
	var today: String = screen.level_talk.standing(PlayerCopy.from_canonical(PlayerCopy.FIRST_STEPS_LIFT_HINT_A, true))
	_check(not _all_words(screen.overlay).contains(today), "On, the ready page has no hint")
	screen._start_play()
	_same(screen.controls.hint_label.text, "", "On, no hint is free in play")
	_check(_asked(screen) and _button(screen).get_meta(ItemButton.STATE) == "some", "The button asks for a whistle")
	_same(_steps_shown(_button(screen)), _expected_steps(0, count), "with a ring for each hint there is, or their number")
	var held := _last(_button(screen), "ItemHave") as Label
	_same(held.text, PlayerCopy.ITEM_HAVE % str(count + 1), "and how many are held")
	var size := held.get_theme_font_size("font_size")
	_check(size * 340.0 / 720.0 >= 10.0 and (_last(_button(screen), "ItemCost") as Label).get_theme_font_size("font_size") > size + 4, "large enough on a phone, under a clearly bigger cost")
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
		_same(screen.level_talk.view.panel._count.text, "%d of %d" % [at + 1, count], "and his plate says which of them")
		_check(screen.world.actors.values().all(func(pip: Node) -> bool: return pip.find_children("*", "Label3D", true, false).all(func(tag: Node) -> bool: return not tag.has_meta("replay_role_badge") or not tag.visible)), "No name tag lies over the level while he talks")
		_hear(screen)
		_check(screen.mode == "play" and screen.running and screen.hud.visible, "and the turn goes on")
		_same([screen.sim.state_hash(), int(screen.sim.tick), JSON.stringify(screen.sim.snapshot())], before, "exactly where it was")
	screen._update_hud(screen.sim.snapshot())
	_check(_button(screen).get_meta(ItemButton.STATE) == "free", "The button has no price once there is something to read")
	_same(_steps_shown(_button(screen)), _expected_steps(count, count), "and all of them count as heard")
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

# The button is painted again as its state changes: the last painting is the one that shows.
func _last(button: Button, named: String) -> Node:
	var found := button.find_children(named, "", true, false).filter(func(each: Node) -> bool: return not each.is_queued_for_deletion())
	return found[-1] if not found.is_empty() else null

func _steps_shown(button: Button) -> Variant:
	var dots := _last(button, "ItemSteps")
	if dots != null: return [dots.filled(), dots.total()]
	var words := _last(button, "ItemStepCount") as Label
	return words.text if words != null else null

func _expected_steps(heard: int, total: int) -> Variant:
	return [heard, total] if total <= ItemButton.MOST_DOTS else "%d of %d" % [heard, total]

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

## Hard and a duel ask like any level: the same steps, a Hard solo run's heard ones its own.
func _hard() -> void:
	_words(2)
	var ledger := _ledger("hard", 3)
	var screen: Node = await _open("hard")
	screen._start_play()
	var normal: PackedStringArray = screen.ask_elder.steps()
	_button(screen).pressed.emit()
	_arrive(screen)
	_hear(screen)
	_same(screen.ask_elder.heard(), 1, "One heard in the normal run")
	var flow: Variant = screen.hard_flow
	screen.hard_flow = HardOn.new()
	screen.ask_elder._at = []
	_same(screen.ask_elder.steps(), normal, "Hard has the same steps")
	_same([screen.ask_elder._run, screen.ask_elder.heard()], ["hard|" + KEY, 0], "and keeps its own heard ones")
	ledger.blow(screen.ask_elder._run, screen.ask_elder._place)
	screen.ask_elder.level_restarted()
	_same(screen.ask_elder.heard(), 0, "A new Hard run asks afresh")
	screen.hard_flow = flow
	screen.ask_elder._at = []
	_same(screen.ask_elder.heard(), 1, "and the normal run keeps what it heard")
	# A duel is a room: the clock counts the level's ticks there too, so it stops as under a pause (checked above).
	var journey: RefCounted = screen.journey
	screen.online_session = Room.new()
	screen.journey = screen.online_session.coordinator
	screen.ask_elder._at = []
	_check(screen._duel_room(), "In a duel")
	_same(Array(screen.ask_elder.steps()), ["Somebody else's plum."], "A duel has the hints, in a room's wording")
	_same(screen.ask_elder._run, "room|duel-room", "kept for its room")
	screen.online_session = null
	screen.journey = journey
	await _close(screen)

class HardOn extends RefCounted:
	func on() -> bool: return true

## No friend code yet: the tap that would buy makes one, claims what was finished and shows the card.
func _quiet_code() -> void:
	_words(2)
	var ledger := _ledger("quiet", 3)
	var mine := [{}]
	ledger.scope_source = func() -> Dictionary: return mine[0]
	while ledger.count() > 0: ledger.blow("solo|other", "s|a")
	var server := Server.new()
	server.whistles = 0
	var wallet: RefCounted = PollenWallet.new(directory.path_join("quiet-wallet.json"))
	var wardrobe: RefCounted = Wardrobe.new(directory.path_join("quiet-wardrobe.json"))
	PollenWallet.use_shared(wallet)
	Wardrobe.use_shared(wardrobe)
	var screen: Node = await _open("quiet")
	screen._start_play()

	var unsigned := Unsigned.new()
	unsigned.allowed = false
	LevelAccount.hand_over(unsigned)
	_check(LevelAccount.take(screen) == null, "Where none may be made there is no account")
	screen.player_host = null
	_button(screen).pressed.emit()
	_same([screen.mode, screen._toast_line.text], ["play", PlayerCopy.ITEM_PLAY_ONCE_WHISTLES], "and the tap says why")

	unsigned.allowed = true
	LevelAccount.hand_over(unsigned)
	var account: Node = LevelAccount.take(screen)
	_check(account != null and account._names_scope().is_empty(), "Where one may be, the account waits for the tap")
	var api := Api.new()
	api.base_url = SERVER
	api.server = server
	api.lose = 1
	account.add_child(api)
	account.api = api
	account.secrets = Secrets.new()
	account.add_child(account.secrets)
	var client: RefCounted = WardrobeClient.new(null, account._names_scope, server.call_it, wardrobe, wallet)
	client.connectivity = Online.new()
	account._client = client
	mine[0] = {}
	ledger.scope_source = account._names_scope
	screen.player_host = account

	_same(await account.ready_to_buy(), "lost", "A lost answer says so")
	_check(account._names_scope().is_empty() and account.secrets.values.is_empty(), "and nobody is signed in")
	_button(screen).pressed.emit()
	_same(await account.ready_to_buy(), PlayerCopy.MAIN_21155817127A, "A second tap meanwhile is told to wait")
	var card: Node = null
	for _frame in 200:
		await process_frame
		card = screen.controls.ui.find_child("WardrobeShort", true, false)
		if card != null: break
	_check(card != null and screen.mode == "paused", "The same tap goes on to the buy card")
	_same([api.made, account._names_scope().get("owner"), account.secrets.values.has("player_identity")], [2, MADE, true], "One friend code, kept")
	_same(int(wallet.wallet(SERVER, MADE).get("balance", 0)), 1200, "with the finished level's Pollen claimed")
	_same([ledger.waiting(SERVER, MADE).size(), server.whistles], [0, 0], "and what was blown before is theirs and sent")
	_same(await account.ready_to_buy(), "", "The next buy goes straight on")
	_same(api.made, 2, "with the same code")
	if card != null: card.close()
	PollenWallet.use_shared(null)
	Wardrobe.use_shared(null)
	await _close(screen)

## A level of a phone with Play Games, on a server that asks for the account. `with`: "signed", "sheet", "waiting",
## "lose_link", and "code" for a friend code Main had, not linked yet.
func _phone(name: String, with: Dictionary = {}) -> Dictionary:
	_words(2)
	var ledger := _ledger(name, 3)
	# A phone with no friend code has none left either; one from before has none at the server.
	if not with.get("code", false): ledger.scope_source = func() -> Dictionary: return {}
	while ledger.count() > 0: ledger.blow("solo|other", "s|a")
	var server := Server.new()
	server.whistles = 0
	server.required = true
	var wallet: RefCounted = PollenWallet.new(directory.path_join(name + "-wallet.json"))
	var wardrobe: RefCounted = Wardrobe.new(directory.path_join(name + "-wardrobe.json"))
	PollenWallet.use_shared(wallet)
	Wardrobe.use_shared(wardrobe)
	# A friend code from before had the shop's offer and its wallet read at Home.
	if with.get("code", false):
		wardrobe.set_enabled(SERVER, ME, true, true)
		wallet.note_wallet(SERVER, ME, server.wallet())
	var provider := Provider.new()
	provider.signed = with.get("signed", true)
	provider.sheet = with.get("sheet", true)
	var games: Node = PlatformGames.new()
	games.configure(provider, directory.path_join(name + "-platform.json"))
	games.name = "PlatformGames"
	root.add_child(games)
	var screen: Node = await _open(name)
	screen._start_play()
	var main: Node
	if with.get("code", false):
		main = Main.new()
	else:
		main = Unsigned.new()
	LevelAccount.hand_over(main)
	main.free()
	var account: Node = LevelAccount.take(screen)
	account.config = {"play_games_web_client_id": WEB_CLIENT}
	account.identity_data = {"recovery_code": "synthetic-recovery"} if with.get("code", false) else {}
	var api := Api.new()
	api.base_url = SERVER
	if with.get("code", false):
		api.player_id = ME
		api.device_token = "synthetic"
	api.server = server
	api.waiting = with.get("waiting", false)
	api.lose_link = with.get("lose_link", 0)
	account.add_child(api)
	account.api = api
	account.secrets = Secrets.new()
	account.add_child(account.secrets)
	var client: RefCounted = WardrobeClient.new(null, account._names_scope, server.call_it, wardrobe, wallet)
	client.connectivity = Online.new()
	account._client = client
	ledger.scope_source = account._names_scope
	screen.player_host = account
	return {"screen": screen, "account": account, "api": api, "server": server, "games": games, "provider": provider, "ledger": ledger}

func _done(phone: Dictionary) -> void:
	var card: Node = phone.screen.controls.ui.find_child("WardrobeShort", true, false)
	if card != null: card.close()
	await _close(phone.screen)
	root.remove_child(phone.games)
	phone.games.free()
	PollenWallet.use_shared(null)
	Wardrobe.use_shared(null)

func _until_card(screen: Node, named: String) -> Node:
	# The account check polls on a timer, so the bound is a time, not frames.
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		var card: Node = screen.controls.ui.find_child(named, true, false)
		if card != null and not card.is_queued_for_deletion(): return card
		await process_frame
	return null

## Past whatever the tap still has under way.
func _settled(phone: Dictionary) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if not phone.account._readying: return

func _platform_account() -> void:
	# The headless build's own service, which has no provider, stands aside meanwhile.
	var own: Node = root.get_node("PlatformGames")
	own.name = "PlatformGamesAside"

	var phone := await _phone("signed-in")
	var screen: Node = phone.screen
	_button(screen).pressed.emit()
	var wait: Node = screen.controls.ui.find_child("BuyWait", true, false)
	_check(wait != null and screen.mode == "paused" and not screen.running, "The first tap shows it is working and the turn waits")
	_same(await phone.account.ready_to_buy(), PlayerCopy.MAIN_21155817127A, "A second tap meanwhile is told to wait")
	_check(await _until_card(screen, "WardrobeShort") != null and screen.mode == "paused", "Signed in: the one tap makes the code, links it and opens the buy card")
	_same([phone.api.made, phone.api.links, phone.provider.sheets], [1, 1, 0], "One code, one link, no sheet")
	_same([phone.server.gated, phone.ledger.waiting(SERVER, MADE).size()], [0, 0], "and the server takes its spends")
	await _done(phone)

	phone = await _phone("signed-out", {"signed": false})
	screen = phone.screen
	_button(screen).pressed.emit()
	var ask := await _until_card(screen, "PlatformSignInModal")
	_check(ask != null and phone.api.made == 0, "Signed out: online play's sign-in card, and no code made")
	_check(screen.mode == "paused" and not screen.controls.ui.find_child("BuyWait", true, false).visible, "over a waiting turn, alone")
	ask.find_child("ModalConfirm", true, false).pressed.emit()
	_check(await _until_card(screen, "WardrobeShort") != null, "Signing in goes on to the buy card")
	_same([phone.api.made, phone.api.links, phone.provider.sheets, phone.server.gated], [1, 1, 1, 0], "with one linked code")
	await _done(phone)

	for refused: Array in [["not-now", "ModalCancel"], ["sheet-closed", "ModalConfirm"]]:
		phone = await _phone(refused[0], {"signed": false, "sheet": false})
		screen = phone.screen
		_button(screen).pressed.emit()
		ask = await _until_card(screen, "PlatformSignInModal")
		ask.find_child(refused[1], true, false).pressed.emit()
		await _settled(phone)
		_same([screen.mode, screen._toast_line.text], ["play", RoomsApi.platform_required_line()], "%s: the turn goes on and a line says why" % refused[0])
		_check(phone.api.made == 0 and phone.account.secrets.values.is_empty() and screen.controls.ui.find_child("WardrobeShort", true, false) == null, "with no code left behind and no buy card")
		await _done(phone)

	phone = await _phone("old-code", {"waiting": true})
	screen = phone.screen
	_button(screen).pressed.emit()
	await _settled(phone)
	_same([screen.mode, screen._toast_line.text], ["play", PlayerCopy.PLATFORM_GAMES_BRING_BACK_FIRST % "Play Games"], "A friend code waiting on the account: online play's line")
	_check(phone.api.made == 0 and phone.account.secrets.values.is_empty(), "and none made over it")
	await _done(phone)

	# Signed out with a code on the account: it shows only once signed in, and still none is made over it.
	phone = await _phone("signs-in-to-an-old-code", {"signed": false, "waiting": true})
	screen = phone.screen
	_button(screen).pressed.emit()
	(await _until_card(screen, "PlatformSignInModal")).find_child("ModalConfirm", true, false).pressed.emit()
	await _settled(phone)
	_same([screen.mode, screen._toast_line.text], ["play", PlayerCopy.PLATFORM_GAMES_BRING_BACK_FIRST % "Play Games"], "Signing in finds the account's own code: the same line")
	_check(phone.api.made == 0 and phone.account.secrets.values.is_empty(), "and none made")
	await _done(phone)

	# The link is tried twice within one tap (the check, then the gate), so both answers are lost.
	phone = await _phone("lost-link", {"lose_link": 2})
	screen = phone.screen
	_button(screen).pressed.emit()
	await _settled(phone)
	_same([screen.mode, screen._toast_line.text], ["play", PlayerCopy.PLATFORM_GAMES_TRY_LATER], "A lost link answer says so")
	_button(screen).pressed.emit()
	_check(await _until_card(screen, "WardrobeShort") != null, "and the next tap links the same code")
	_same([phone.api.made, phone.api.links, phone.server.gated], [1, 3, 0], "never a second code")
	await _done(phone)

	phone = await _phone("unlinked", {"code": true})
	screen = phone.screen
	_button(screen).pressed.emit()
	_check(await _until_card(screen, "WardrobeShort") != null, "A code from before with no link is linked by the tap")
	_same([phone.api.made, phone.api.links], [0, 1], "and kept")
	await _done(phone)

	# Signed in from the card with the answer still out: the waiting card is back, and Back is its to take.
	for back: bool in [false, true]:
		phone = await _phone("slow-after-sign-in-%s" % back, {"signed": false})
		screen = phone.screen
		phone.api.held = true
		_button(screen).pressed.emit()
		(await _until_card(screen, "PlatformSignInModal")).find_child("ModalConfirm", true, false).pressed.emit()
		var deadline := Time.get_ticks_msec() + 20000
		while not phone.api.asked and Time.get_ticks_msec() < deadline: await process_frame
		var shown: Control = screen.controls.ui.find_child("BuyWait", true, false)
		_check(phone.api.asked and shown != null and shown.is_visible_in_tree() and screen.mode == "paused", "The sheet closed, the answer still out: the waiting card shows")
		if back:
			root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			for _frame in 3: await process_frame
			_check(screen.mode == "play" and screen.controls.ui.find_child("BuyWait", true, false) == null, "Back cancels: the turn goes on, not to the lobby")
		phone.api.held = false
		await _settled(phone)
		for _frame in 5: await process_frame
		if back:
			_check(screen.mode == "play" and screen.controls.ui.find_child("WardrobeShort", true, false) == null and screen.controls.ui.find_child("BuyWait", true, false) == null, "and the late answer opens nothing")
			_check(phone.api.made == 0, "nor makes a code")
		else: _check(await _until_card(screen, "WardrobeShort") != null, "and the answer brings the buy card")
		await _done(phone)

	# The level moves on, or the player closes the waiting card: no card follows.
	for left: String in ["finished", "closed"]:
		phone = await _phone(left, {"signed": left == "finished"})
		screen = phone.screen
		_button(screen).pressed.emit()
		if left == "finished": screen.mode = "bloom"
		else: screen.controls.ui.find_child("BuyWait", true, false).close()
		await _settled(phone)
		for _frame in 5: await process_frame
		_same(screen.mode, "bloom" if left == "finished" else "play", "%s: the level is left as it is" % left)
		_check(screen.controls.ui.find_child("WardrobeShort", true, false) == null and screen.controls.ui.find_child("PlatformSignInModal", true, false) == null, "and nothing opens over it")
		await _done(phone)

	own.name = "PlatformGames"

## A signed-in shop on `screen` whose spends go to `server`.
func _sell(screen: Node, name: String, server: RefCounted) -> RefCounted:
	var wardrobe: RefCounted = Wardrobe.new(directory.path_join(name + "-wardrobe.json"))
	wardrobe.set_enabled(SERVER, ME, true, true)
	var wallet: RefCounted = PollenWallet.new(directory.path_join(name + "-wallet.json"))
	wallet.note_wallet(SERVER, ME, server.wallet())
	var client: RefCounted = WardrobeClient.new(null, func() -> Dictionary: return {"server": SERVER, "owner": ME}, server.call_it, wardrobe, wallet)
	client.connectivity = Online.new()
	var shop := Shop.new()
	shop.client = client
	screen.add_child(shop)
	screen.player_host = shop
	return client

## The card that opens again (a new price; a pack bought is the same path) stops the turn again.
func _buy_again() -> void:
	_words(2)
	_ledger("again", 0)
	var screen: Node = await _open("again")
	screen._start_play()
	var server := Server.new()
	server.whistles = 0
	server.balance = 100000.0
	server.refuse = "pollen_price_changed"
	_sell(screen, "again", server)
	_button(screen).pressed.emit()
	var first: Node = screen.controls.ui.find_child("WardrobeShort", true, false)
	_check(first != null and screen.mode == "paused" and not screen.running, "The buy card stops the turn")
	(first.find_child("ItemBuy", true, false) as Button).pressed.emit()
	var second: Node = null
	for _frame in 60:
		await process_frame
		var cards: Array = screen.controls.ui.find_children("WardrobeShort*", "", true, false).filter(func(card: Node) -> bool: return not card.is_queued_for_deletion())
		if not cards.is_empty() and cards[-1] != first:
			second = cards[-1]
			break
	_check(second != null and screen.mode == "paused" and not screen.running, "Opened again, the turn stands still again")
	if second != null: second.close()
	_check(screen.mode == "play" and screen.running, "and goes on as it closes")
	await _close(screen)

## An aim in the air waits under his talk and under the card, and sweeps on after.
func _aim_waits() -> void:
	_words(2)
	_ledger("aim", 3)
	var screen: Node = await _open("aim")
	screen._start_play()
	var aim: Control = screen.controls.throw_aim
	aim._phase = "power"
	_button(screen).pressed.emit()
	_check(aim._held and not aim.visible, "Held while he comes and talks")
	_arrive(screen)
	_hear(screen)
	_check(screen.mode == "play" and aim.aiming() and not aim._held, "and given back after")
	_button(screen).pressed.emit()
	_check(_card(screen) != null and aim._held, "Held under the card")
	_card(screen).close()
	_check(not aim._held, "and no longer held once it closes")
	aim.close()
	await _close(screen)

## Items turned off at the server: heard once, nothing sent again in this session, and every whistle kept for later.
func _items_off() -> void:
	_words(2)
	var ledger := _ledger("off", 3)
	_check(ledger.blow("solo|off", "one|p0") and ledger.blow("solo|off", "two|p0"), "Two are blown")
	var screen: Node = await _open("off")
	var server := Server.new()
	server.refuse = "items_disabled"
	server.refuse_status = 503
	var client := _sell(screen, "off", server)
	await client.sync()
	await client.sync()
	_same([server.spends, Whistles.shared().waiting(SERVER, ME).size()], [1, 2], "Items off is asked once, and both whistles wait")
	server.refuse = ""
	WardrobeClient._items_off = ""
	var later: RefCounted = WardrobeClient.new(null, client._scope, server.call_it, client.store, client.wallet)
	later.connectivity = Online.new()
	await later.sync()
	_same(Whistles.shared().waiting(SERVER, ME), [], "The next session sends them")
	await _close(screen)

## Nothing from the server yet: the item's start, also with nobody signed in, taken over once by who signs in.
func _before_any_answer() -> void:
	Items.use_shared(Items.new())
	var ledger: RefCounted = Whistles.new(directory.path_join("start.json"))
	var player := {}
	ledger.scope_source = func() -> Dictionary: return player
	var start := int(Items.row(Items.WHISTLE).start)
	_same([start, ledger.count()], [3, 3], "Never online, there are the start's")
	_check(ledger.blow("solo|x", "s|a"), "and one can be blown with nobody signed in")
	var read: RefCounted = Whistles.new(ledger.path)
	_same([read.count(), read.heard("solo|x", "s|a")], [2, 1], "kept on the phone")
	player = {"server": SERVER, "owner": ME}
	ledger.scope_source = func() -> Dictionary: return player
	ledger.adopt(SERVER, ME)
	ledger.adopt(SERVER, ME)
	_same([ledger.count(), ledger.heard("solo|x", "s|a"), ledger.waiting(SERVER, ME).size(), ledger.left(SERVER, ME)], [2, 1, 1, 2], "Signed in, the hint and the spend are theirs, once")
	ledger.scope_source = func() -> Dictionary: return {}
	_same([ledger.waiting("", "").size(), ledger.heard("solo|x", "s|a")], [0, 0], "and nothing is left behind")
	# The server counts from the same start and has not had the spend yet, then has.
	Items.shared().changed.connect(ledger.note)
	var server := Server.new()
	Items.shared().note_view(SERVER, ME, server.wallet())
	_same(ledger.left(SERVER, ME), 2, "No whistle is granted twice")
	server.whistles = 2
	ledger.settle(SERVER, ME, ledger.waiting(SERVER, ME)[0])
	Items.shared().note_view(SERVER, ME, server.wallet())
	_same(ledger.left(SERVER, ME), 2, "before or after it is sent")
	var off: Dictionary = server.wallet()
	off.erase("items")
	Items.shared().note_view(SERVER, ME, off)
	_same(ledger.left(SERVER, ME), 0, "Items turned off for this player: none")

## The ledger alone: per player, bounded, and a broken file is an empty one.
func _kept() -> void:
	var ledger := _ledger("kept", 3)
	_check(ledger.blow("room|one", "s|a") and ledger.blow("room|one", "s|a") and ledger.blow("room|two", "s|b"), "Three to blow")
	_check(not ledger.blow("room|two", "s|b") and ledger.count() == 0 and ledger.heard("room|two", "s|b") == 1, "and no fourth")
	var read: RefCounted = Whistles.new(ledger.path)
	read.scope_source = ledger.scope_source
	_same([read.count(), read.heard("room|one", "s|a"), read.heard("room|one", "s|b")], [0, 2, 0], "Read back from the phone")
	read.scope_source = func() -> Dictionary: return {"server": SERVER, "owner": "vvvvvvvvvvvvvvvvvvvvvv"}
	_same([read.count(), read.heard("room|one", "s|a")], [3, 0], "Another player has the start's and no hint")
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
	LevelAccount.hand_over(main)
	main.free()
	_same(ledger.count(), 3, "Main gone, nobody is asked for")
	var shop: Node = LevelAccount.take(level)
	_same(ledger.count(), 2, "until the level says who plays")
	_check(shop != null and shop._names_scope().owner == ME and shop.api.player_id == ME and shop.wardrobe_client() != null, "A solo level can spend and buy for the player")
	_check(LevelAccount.take(level) == null, "It is handed over once")
	_check(shop.api.connectivity == Connectivity.shared() and shop.get_children().any(func(child: Node) -> bool: return child.get_script() == LevelAccount.ConnectivityProbe), "Its answers say whether the server is reached, and it asks while it isn't")
	var server := Server.new()
	server.whistles = 2
	var wardrobe: RefCounted = Wardrobe.new(directory.path_join("shop-wardrobe.json"))
	wardrobe.set_enabled(SERVER, ME, true, true)
	shop._client = WardrobeClient.new(null, shop._names_scope, server.call_it, wardrobe, PollenWallet.new(directory.path_join("shop-wallet.json")))
	ledger.blow("solo|x", "s|a")
	Connectivity.shared().changed.emit(true)
	for _frame in 20:
		if ledger.waiting(SERVER, ME).is_empty(): break
		await process_frame
	_same([server.whistles, ledger.waiting(SERVER, ME).size()], [1, 0], "Back online, what was blown goes at once")
	main = Main.new()
	main.scope = {}
	LevelAccount.hand_over(main)
	_check(LevelAccount.take(level) == null, "Nobody signed in, no shop")
	level.free()
	main.free()

## A client of `server` for this player.
func _client(name: String, server: RefCounted) -> RefCounted:
	var wardrobe: RefCounted = Wardrobe.new(directory.path_join(name + "-wardrobe.json"))
	wardrobe.set_enabled(SERVER, ME, true, true)
	return WardrobeClient.new(null, func() -> Dictionary: return {"server": SERVER, "owner": ME}, server.call_it, wardrobe, PollenWallet.new(directory.path_join(name + "-wallet.json")))

## The school's whistles: in the count at once, once a player, and never twice when the server gives them too.
func _gift() -> void:
	var ledger: RefCounted = Whistles.new(directory.path_join("gift.json"))
	Items.use_shared(Items.new())
	Items.shared().changed.connect(ledger.note)
	Whistles.use_shared(ledger)
	_same(ledger.count(), 3, "Everyone starts with three")
	ledger.give(GIFT)
	ledger.give(GIFT)
	_same([ledger.count(), ledger.given(GIFT)], [6, true], "The school gives three more, once, with nobody signed in and no server")
	ledger.scope_source = func() -> Dictionary: return {"server": SERVER, "owner": ME}
	ledger.adopt(SERVER, ME)
	ledger = Whistles.new(ledger.path)
	ledger.scope_source = func() -> Dictionary: return {"server": SERVER, "owner": ME}
	Items.shared().changed.connect(ledger.note)
	Whistles.use_shared(ledger)
	_same(ledger.count(), 6, "They go with the player who signs in, and are kept on the phone")
	var server := Server.new()
	var client := _client("gift", server)
	await client.sync()
	_same(server.gifts, {}, "A server with items off is not asked")
	Items.shared().note_view(SERVER, ME, server.wallet())
	_same(ledger.count(), 6, "Its count without them, and them")
	server.no_gifts = true
	ledger.blow("solo|x", "s|a")
	await client.sync()
	_same([ledger.count(), ledger.waiting(SERVER, ME).size(), ledger.gifts_waiting(SERVER, ME).size()], [5, 0, 1], "A server that gives none yet holds no whistle up, and they wait")
	server.no_gifts = false
	server.lose = 1
	await client.sync()
	_same([server.whistles, ledger.count(), ledger.gifts_waiting(SERVER, ME)], [5, 5, {}], "Given there too, its count has them, though the first answer was lost")
	var asked: int = server.gifts[GIFT]
	ledger.give(GIFT)
	await client.sync()
	_same([ledger.count(), server.gifts[GIFT]], [5, asked], "Finished again, there is no second gift and nothing is asked")
	Items.shared().note_view(SERVER, ME, {})
	_same(ledger.count(), 0, "Items off for the player: none")
	ledger.scope_source = func() -> Dictionary: return {"server": SERVER, "owner": "vvvvvvvvvvvvvvvvvvvvvv"}
	ledger.give(GIFT)
	Items.shared().changed.emit(SERVER, "vvvvvvvvvvvvvvvvvvvvvv")
	_same(ledger.count(), 0, "nor a gift still waiting")

## The talk's own way to them (level_talk.gd give_hint_items): said only while whistles are in play.
func _gift_in_a_level() -> void:
	var ledger := _ledger("gift-level", 3)
	var screen: Node = await _open("gift-level")
	screen.chapter_key = Registry.keys().filter(func(key: String) -> bool: return Registry.gift(key) == GIFT)[0]
	var said: Array = []
	for on: String in ["1", ""]:
		OS.set_environment(Index.STORY_ENV, on)
		screen.level_talk.give_hint_items(func(answer: String) -> void: said.append(answer))
	OS.set_environment(Index.STORY_ENV, "1")
	_same([said, ledger.count()], [["whistles", "whistles" if Index.STORY else ""], 6], "Given with the story on or off, and spoken of only with it on")
	await _close(screen)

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
