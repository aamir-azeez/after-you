extends SceneTree
## The abilities a player owns on the phone (services/ability_state.gd), with fake
## transports and synthetic ids only:
## - the server's `abilities` part: rules checked, levels that only grow, a read
##   without the part hiding abilities, a restart keeping everything;
## - wearing (owned only) and equipped(), what the game reads: {id, level} or {};
## - XP: a finished stage gives the worn ability 1, capped at the last level's need,
##   and the next step says when it is ready;
## - the spend (services/wardrobe_client.gd buy_ability): its body, the XP an
##   upgrade carries, a refusal reading the wallet again, and the receipt's level.
const AbilityState = preload("res://services/ability_state.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const WardrobeClient = preload("res://services/wardrobe_client.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const Connectivity = preload("res://services/connectivity.gd")

# Synthetic ids only.
const SERVER := "https://abilities.example.test"
const ME := "aaaaaaaaaaaaaaaaaaaaaa"
const OTHER := "bbbbbbbbbbbbbbbbbbbbbb"

var checks := 0
var failures := 0
var _paths: Array[String] = []

class Online extends RefCounted:
	signal changed(online: bool)
	func online() -> bool: return true
	func check_now() -> void: pass

class Server extends RefCounted:
	var replies: Array = []
	var sent: Array = []
	func call_it(method: int, path: String, body: Dictionary) -> Dictionary:
		await Engine.get_main_loop().process_frame
		sent.append({"method": method, "path": path, "body": body.duplicate(true)})
		return replies.pop_front() if not replies.is_empty() else {"ok": false, "status": 0, "code": "connection_interrupted"}

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

func _path(stem: String) -> String:
	var path := "user://test-abilities-%s-%s.json" % [stem, Crypto.new().generate_random_bytes(6).hex_encode()]
	_paths.append(path)
	return path

func _run() -> void:
	Connectivity.use_shared(Online.new())
	PollenSurfaces.set_shared_for_tests(true, true)
	_rules()
	_reads()
	_wearing()
	_locking()
	_change_note()
	_xp()
	_xp_locked()
	_levelups()
	await _spend()
	Connectivity.use_shared(null)
	PollenSurfaces.set_shared_for_tests(null)
	for path: String in _paths:
		for candidate: String in [path, path + ".tmp", path + ".backup"]:
			if FileAccess.file_exists(candidate): DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))
	print("ABILITY STATE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

## The server's rules as JSON gives them (whole numbers come as floats).
static func rules() -> Dictionary:
	var pollen := func(price: float) -> Dictionary: return {"currency": "pollen", "price": price}
	var fruits := func(price: float) -> Dictionary: return {"currency": "fruits", "price": price}
	return {"max_level": 3.0, "xp": {"2": 20.0, "3": 60.0},
		"steps": {"common": [pollen.call(5000.0), pollen.call(10000.0), fruits.call(50.0)], "epic": [fruits.call(100.0), pollen.call(25000.0), fruits.call(100.0)],
			"special": [fruits.call(200.0), pollen.call(50000.0), fruits.call(200.0)]},
		"abilities": {"sleep": "common", "swap": "epic", "throw": "special", "lifesaver": "epic", "squirter": "common", "fishingrod": "common", "yoyo": "epic"}}

## What a server whose second set is off (BACK_ITEMS) says.
static func first_set(levels: Dictionary = {}) -> Dictionary:
	var out := part(levels)
	for id: String in AbilityCatalog.BACK_ITEMS: out.abilities.rules.abilities.erase(id)
	return out

static func part(levels: Dictionary = {}) -> Dictionary:
	return {"abilities": {"rules": rules(), "levels": levels}}

func _state(stem: String = "state") -> RefCounted:
	return AbilityState.new(_path(stem))

# --- The rules ---------------------------------------------------------------------

func _rules() -> void:
	var kept := AbilityState.checked_rules(rules())
	_check(not kept.is_empty() and kept.max_level == 3 and kept.xp["3"] == 60 and kept.steps.epic[0].price == 100, "The server's rules are kept")
	_check(kept.abilities.size() == AbilityCatalog.ids().size() and AbilityCatalog.ids().all(func(id: String) -> bool: return kept.abilities.has(id) and kept.abilities[id] == AbilityCatalog.rarity(id)), "The catalog's ids and rarities match the server's")
	var bad := rules()
	bad.steps.common[1].price = 0.0
	_check(AbilityState.checked_rules(bad).is_empty(), "A step with no price is off the contract")
	bad = rules()
	bad.steps.epic.pop_back()
	_check(AbilityState.checked_rules(bad).is_empty(), "A row with a missing step is off the contract")
	bad = rules()
	bad.steps.common[0].currency = "gems"
	_check(AbilityState.checked_rules(bad).is_empty(), "An unknown currency is off the contract")
	_check(AbilityState.checked_rules(null).is_empty() and AbilityState.checked_rules({}).is_empty(), "No rules is none")

# --- Reads and restarts --------------------------------------------------------------

func _reads() -> void:
	var state := _state("reads")
	_check(not state.on(SERVER, ME) and state.sold_ids(SERVER, ME).is_empty(), "Nothing shows before the server has said")
	_check(not state.note_view(SERVER, ME, {"balance": 1.0}), "A read without the part keeps nothing")
	_check(state.note_view(SERVER, ME, part({"sleep": 2.0, "bogus-id": 1.0, "swap": 9.0})), "A read with the part is kept")
	_check(state.on(SERVER, ME) and state.level(SERVER, ME, "sleep") == 2 and state.level(SERVER, ME, "swap") == 0 and state.level(SERVER, ME, "bogus-id") == 0, "Its levels are kept, a bad id or level dropped")
	_check(state.sold_ids(SERVER, ME) == ["sleep", "swap", "throw", "lifesaver", "squirter", "fishingrod", "yoyo"], "The ids it sells, in catalog order")
	state.note_view(SERVER, ME, first_set())
	_check(state.sold_ids(SERVER, ME) == ["sleep", "swap", "throw", "lifesaver"], "A server whose second set is off sells none of it")
	state.note_view(SERVER, ME, part({"sleep": 1.0}))
	_check(state.level(SERVER, ME, "sleep") == 2, "A late read never takes a level back")
	var again := AbilityState.new(state.path)
	_check(again.on(SERVER, ME) and again.level(SERVER, ME, "sleep") == 2 and again.rules(SERVER, ME) == state.rules(SERVER, ME), "A restart keeps the rules and levels")
	_check(not again.on(SERVER, OTHER) and again.level(SERVER, OTHER, "sleep") == AbilityState.free_level("sleep"), "Another player has their own")
	state.note_view(SERVER, ME, {"balance": 1.0})
	_check(not state.on(SERVER, ME) and state.level(SERVER, ME, "sleep") == 2, "A read without the part hides abilities and keeps what was bought")
	_check(state.clear_owner(ME) and AbilityState.new(state.path).level(SERVER, ME, "sleep") == AbilityState.free_level("sleep"), "Deleting the player clears theirs")

# --- Wearing -------------------------------------------------------------------------

func _wearing() -> void:
	var state := _state("wearing")
	state.note_view(SERVER, ME, part({"sleep": 1.0}))
	_check(state.equipped().is_empty(), "Nothing is worn at first")
	_check(not state.wear(SERVER, ME, "swap") and not state.wear(SERVER, ME, "nothing"), "One not owned can not be worn")
	_check(state.wear(SERVER, ME, "sleep") and state.equipped() == {"id": "sleep", "level": 1}, "An owned ability is worn: equipped() says id and level")
	state.note_spend(SERVER, ME, {"kind": "ability", "id": "sleep:2", "cost": 10000.0})
	_check(state.equipped() == {"id": "sleep", "level": 2}, "A level bought shows in equipped()")
	_check(not state.note_spend(SERVER, ME, {"kind": "ability", "id": "sleep:1"}) and state.level(SERVER, ME, "sleep") == 2, "A receipt for a level already owned changes nothing")
	var again := AbilityState.new(state.path)
	_check(again.equipped() == {"id": "sleep", "level": 2}, "A restart keeps what is worn")
	_check(state.wear(SERVER, ME, "") and state.equipped().is_empty(), "Taking it off leaves none")
	state.note_spend(SERVER, ME, {"kind": "ability", "id": "swap:1"})
	state.wear(SERVER, ME, "swap")
	state.note_view(SERVER, ME, {"balance": 1.0})
	_check(state.equipped().is_empty(), "While the server does not sell abilities, none is equipped")
	state.note_view(SERVER, ME, part({"fishingrod": 2.0}))
	_check(state.wear(SERVER, ME, "fishingrod") and state.equipped() == {"id": "fishingrod", "level": 2}, "One of the second set is worn like the first")
	state.note_view(SERVER, ME, first_set({"fishingrod": 2.0}))
	_check(state.equipped().is_empty() and AbilityState.new(state.path).equipped().is_empty(), "Its server switched the second set off: an owned one is not worn, offline too")
	state.note_view(SERVER, ME, part({"fishingrod": 2.0}))
	_check(state.equipped() == {"id": "fishingrod", "level": 2}, "Switched on again it is back on")

# --- The ability a level keeps ----------------------------------------------------------

func _change_note() -> void:
	var state := _state("note")
	state.note_view(SERVER, ME, part({"sleep": 1.0, "swap": 1.0, "throw": 1.0}))
	for id in ["sleep", "swap", "throw"]: state.note_spend(SERVER, ME, {"kind": "ability", "id": id + ":1"})
	state.wear(SERVER, ME, "sleep")
	state.level_worn("g", state.equipped())
	_check(not state.take_change_note("g", "sleep"), "Nothing changed: no note")
	state.wear(SERVER, ME, "swap")
	_check(state.take_change_note("g", "swap"), "The first Record after a change says it")
	_check(not state.take_change_note("g", "swap"), "and only once")
	_check(not AbilityState.new(state.path).take_change_note("g", "swap"), "also after a restart")
	_check(state.take_change_note("g", "throw"), "Changing again says it again once")
	_check(not state.take_change_note("g", "throw"), "and then is quiet")
	_check(not state.take_change_note("g", "sleep") and state.take_change_note("g", "swap"), "Back to the kept one is quiet and re-arms the note")
	_check(not state.take_change_note("other", "swap"), "A game that kept nothing never says it")
	_check(not state.take_change_note("g", ""), "Taking it off says nothing")
	_check(state.take_change_note("g", "swap"), "but wearing one again does")

func _locking() -> void:
	var state := _state("locking")
	state.note_view(SERVER, ME, part({"sleep": 1.0, "swap": 1.0}))
	state.wear(SERVER, ME, "sleep")
	var first: Dictionary = state.level_worn("relay|solo", state.equipped())
	_check(first == {"id": "sleep", "level": 1}, "A level starts with the ability worn")
	state.wear(SERVER, ME, "swap")
	_check(state.level_worn("relay|solo", state.equipped()) == first, "Wearing another one does not change the level in play, whatever turns are saved or taken back")
	state.wear(SERVER, ME, "")
	_check(state.level_worn("relay|solo", state.equipped()) == first, "Taking it off does not change it either")
	var resumed := AbilityState.new(state.path)
	resumed.wear(SERVER, ME, "swap")
	_check(resumed.level_worn("relay|solo", resumed.equipped()) == first, "A resumed level (the app closed and opened) keeps it too")
	state.release_level("relay|solo")
	state.wear(SERVER, ME, "swap")
	_check(state.level_worn("relay|solo", state.equipped()) == {"id": "swap", "level": 1}, "A released level (not begun, finished or started over) picks up what is worn now")
	state.wear(SERVER, ME, "sleep")
	_check(state.level_worn("relay|solo", state.equipped()) == {"id": "swap", "level": 1}, "and keeps that, not the next pick")
	state.wear(SERVER, ME, "")
	_check(state.level_worn("relay|room-x", state.equipped()).is_empty(), "A new level picks up what is worn now (nothing)")
	state.wear(SERVER, ME, "swap")
	var next: Dictionary = state.level_worn("tide|solo", state.equipped())
	_check(next == {"id": "swap", "level": 1}, "A new level picks up the new pick, the first keeps its own")
	first = state.level_worn("relay|solo", state.equipped())
	var again := AbilityState.new(state.path)
	again.wear(SERVER, ME, "")
	_check(again.level_worn("relay|solo", again.equipped()) == first and again.level_worn("tide|solo", again.equipped()) == next, "Both resumed levels keep theirs")
	# The seam the live turn asks (services/ability_equip.gd).
	var Equip: GDScript = load("res://services/ability_equip.gd")
	AbilityState.use_shared(_state("seam"))
	# One dictionary the source hands out (a lambda keeps its own copy of a plain variable).
	var worn := {"id": "throw", "level": 2}
	Equip.use_source(func() -> Dictionary: return worn)
	_check(Equip.in_level("a|solo") == {"id": "throw", "level": 2}, "The seam locks what is worn at the start")
	worn.id = "sleep"
	worn.level = 1
	_check(Equip.in_level("a|solo") == {"id": "throw", "level": 2} and Equip.in_level("b|solo") == worn, "and keeps it while a new level takes the new one")
	Equip.use_source(Callable())
	AbilityState.use_shared(null)

# --- XP --------------------------------------------------------------------------------

## XP goes to the ability the level was played with, never to the one worn now.
func _xp_locked() -> void:
	var state := _state("xplock")
	state.note_view(SERVER, ME, part({"sleep": 1.0, "swap": 1.0}))
	state.wear(SERVER, ME, "sleep")
	var played: Dictionary = state.level_worn("xp|solo", state.equipped())
	state.wear(SERVER, ME, "swap")
	_check(state.note_stage_finished(str(played.id)) == "sleep" and state.xp(SERVER, ME, "sleep") == 1 and state.xp(SERVER, ME, "swap") == 0, "A stage played with Sleep gives Sleep the XP, not the Swap worn since")

func _xp() -> void:
	var state := _state("xp")
	_check(state.note_stage_finished("") == "", "No XP with nothing kept")
	state.note_view(SERVER, ME, part({"sleep": 1.0}))
	_check(state.note_stage_finished("swap") == "", "No XP for an ability not owned")
	state.wear(SERVER, ME, "sleep")
	var step: Dictionary = state.next_step(SERVER, ME, "sleep")
	_check(step.level == 2 and step.currency == "pollen" and step.price == 10000 and step.xp_needed == 20 and step.xp == 0 and not step.ready, "The next step of Sleep: level 2 for Pollen, 20 XP, none yet")
	for stage in 19: state.note_stage_finished("sleep")
	_check(state.xp(SERVER, ME, "sleep") == 19 and not state.next_step(SERVER, ME, "sleep").ready, "A finished stage gives the worn ability 1 XP")
	_check(state.note_stage_finished("sleep") == "sleep" and state.next_step(SERVER, ME, "sleep").ready, "At 20 XP the level up is ready")
	_check(AbilityState.new(state.path).xp(SERVER, ME, "sleep") == 20, "XP survives a restart")
	state.note_spend(SERVER, ME, {"kind": "ability", "id": "sleep:2"})
	var third: Dictionary = state.next_step(SERVER, ME, "sleep")
	_check(third.level == 3 and third.currency == "fruits" and third.price == 50 and third.xp_needed == 60 and not third.ready, "The last step costs Fruits and 60 XP in all")
	for stage in 100: state.note_stage_finished("sleep")
	_check(state.xp(SERVER, ME, "sleep") == 60, "XP stops at the last level's need")
	state.note_spend(SERVER, ME, {"kind": "ability", "id": "sleep:3"})
	_check(state.next_step(SERVER, ME, "sleep").is_empty() and state.note_stage_finished("sleep") == "", "At the top level there is no next step and no more XP")
	var buy: Dictionary = state.next_step(SERVER, ME, "swap")
	_check(buy.level == 1 and buy.currency == "fruits" and buy.price == 100 and buy.xp_needed == 0 and buy.ready, "A first buy needs no XP: Swap costs Fruits")

# --- Level-up moments ---------------------------------------------------------------------

func _levelups() -> void:
	var state := _state("levelups")
	state.note_view(SERVER, ME, part({"sleep": 1.0, "swap": 2.0}))
	state.wear(SERVER, ME, "sleep")
	_check(state.levelup_due().is_empty() and state.take_levelup().is_empty(), "Levels owned when first heard of are not news")
	state.note_spend(SERVER, ME, {"kind": "ability", "id": "sleep:2"})
	_check(state.levelup_due() == {"id": "sleep", "from": 1, "level": 2}, "A level reached queues the moment, from the level before")
	_check(state.levelup_due() == state.levelup_due(), "Asking does not take it")
	_check(state.take_levelup() == {"id": "sleep", "from": 1, "level": 2} and state.take_levelup().is_empty(), "The moment is taken once")
	_check(AbilityState.new(state.path).take_levelup().is_empty(), "It does not play again after a restart")
	state.note_spend(SERVER, ME, {"kind": "ability", "id": "sleep:3"})
	var again := AbilityState.new(state.path)
	_check(again.levelup_due() == {"id": "sleep", "from": 2, "level": 3}, "A level reached and not yet shown survives a restart")
	again.take_levelup()
	_check(AbilityState.new(state.path).levelup_due().is_empty(), "A shown level stays shown after a restart")
	state.take_levelup()
	state.note_spend(SERVER, ME, {"kind": "ability", "id": "swap:3"})
	_check(state.levelup_due().is_empty() and state.take_levelup().is_empty(), "A level of an ability that is not worn plays no moment, and is not kept for later")
	state.wear(SERVER, ME, "swap")
	_check(state.levelup_due().is_empty(), "Wearing it later does not replay that level")
	var first := _state("levelups-first")
	first.note_view(SERVER, ME, part({}))
	first.note_spend(SERVER, ME, {"kind": "ability", "id": "throw:1"})
	first.wear(SERVER, ME, "throw")
	_check(first.levelup_due().is_empty() and first.take_levelup().is_empty(), "A first buy is not a level-up moment")

# --- The spend -------------------------------------------------------------------------

static func _ok(data: Dictionary) -> Dictionary:
	return {"ok": true, "status": 200, "data": data.merged({"schema_version": 1.0})}

func _client(server: Server, abilities: RefCounted) -> RefCounted:
	var wardrobe: RefCounted = Wardrobe.new(_path("wardrobe"))
	wardrobe.set_enabled(SERVER, ME, true, true)
	var wallet: RefCounted = PollenWallet.new(_path("wallet"))
	wallet.set_enabled(SERVER, ME, true)
	wallet.note_wallet(SERVER, ME, {"schema_version": 1.0, "balance": 90000.0, "earned": 90000.0, "bank": 12.0})
	var fruits: RefCounted = FruitWallet.new(_path("fruits"))
	fruits.set_enabled(SERVER, ME, true, true)
	var client: RefCounted = WardrobeClient.new(null, func() -> Dictionary: return {"server": SERVER, "owner": ME}, server.call_it, wardrobe, wallet, null, fruits, null, abilities)
	client.connectivity = Online.new()
	return client

func _spend() -> void:
	var server := Server.new()
	var state := _state("spend")
	# One that is never free, at the common prices.
	var sold := part()
	sold.abilities.rules.abilities.throw = "common"
	state.note_view(SERVER, ME, sold)
	var client := _client(server, state)
	server.replies = [{"ok": false, "status": 0, "code": "connection_interrupted"}, _ok({"kind": "ability", "id": "throw:1", "pieces": [], "cost": 5000.0, "currency": "pollen", "balance": 85000.0})]
	var answer: Dictionary = await client.buy_ability("throw", 1, 5000)
	var body: Dictionary = server.sent[0].body if not server.sent.is_empty() else {}
	_check(answer.ok and server.sent.size() == 2 and server.sent[0].body == server.sent[1].body, "A tap with no answer goes again with the same key and body")
	_check(body.get("kind") == "ability" and body.get("id") == "throw:1" and body.get("expected_cost") == 5000 and not body.has("xp") and server.sent[0].path == WardrobeClient.SPEND_PATH, "A first buy sends kind ability, id throw:1 and the price, no XP: %s" % [body])
	_check(state.level(SERVER, ME, "throw") == 1, "The receipt keeps the level")
	server.sent.clear()
	for stage in 20: state.note_stage_finished("")
	state.wear(SERVER, ME, "throw")
	for stage in 20: state.note_stage_finished("throw")
	server.replies = [_ok({"kind": "ability", "id": "throw:2", "pieces": [], "cost": 10000.0, "currency": "pollen", "balance": 75000.0})]
	var up: Dictionary = await client.buy_ability("throw", 2, 10000)
	_check(up.ok and server.sent[0].body.id == "throw:2" and server.sent[0].body.xp == 20 and server.sent[0].body.expected_cost == 10000, "An upgrade sends the next id, its price and the phone's XP: %s" % [server.sent[0].body])
	_check(state.level(SERVER, ME, "throw") == 2 and state.equipped().level == 2, "and the level shows")
	server.sent.clear()
	var wrong: Dictionary = await client.buy_ability("throw", 3, 49)
	_check(not wrong.ok and wrong.code == "invalid_pollen_spend" and server.sent.is_empty(), "A price that is not the card's is refused here, nothing sent")
	var skip: Dictionary = await client.buy_ability("swap", 2, 25000)
	_check(not skip.ok and skip.code == "invalid_pollen_spend" and server.sent.is_empty(), "A step that is not the next one is refused here, nothing sent")
	server.replies = [{"ok": false, "status": 409, "code": "ability_xp_short"}, {"ok": true, "status": 200, "data": {"schema_version": 1.0, "balance": 75000.0, "earned": 90000.0, "bank": 12.0,
		"wardrobe": {"items": [], "packs": [], "look": {}, "look_revision": 1.0, "offered": [], "offered_packs": [], "sets": {}, "unlocked": [], "prices": {}},
		"abilities": {"rules": rules(), "levels": {"throw": 2.0}}}}]
	var short: Dictionary = await client.buy_ability("throw", 3, 50)
	_check(not short.ok and short.code == "ability_xp_short" and server.sent.size() == 2 and server.sent[1].path == WardrobeClient.WALLET_PATH, "xp_short reads the wallet again")
	_check(short.code in WardrobeClient.STALE, "and is a stale refusal")
	server.sent.clear()
	var off_state := _state("spend-off")
	var off: Dictionary = await _client(server, off_state).buy_ability("throw", 1, 5000)
	_check(not off.ok and off.code == "abilities_disabled" and server.sent.is_empty(), "Abilities off: refused here, nothing sent")
