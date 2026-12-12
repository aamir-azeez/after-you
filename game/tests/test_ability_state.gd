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
	_xp()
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
		"abilities": {"sleep": "common", "swap": "epic", "throw": "special", "lifesaver": "epic"}}

static func part(levels: Dictionary = {}) -> Dictionary:
	return {"abilities": {"rules": rules(), "levels": levels}}

func _state(stem: String = "state") -> RefCounted:
	return AbilityState.new(_path(stem))

# --- The rules ---------------------------------------------------------------------

func _rules() -> void:
	var kept := AbilityState.checked_rules(rules())
	_check(not kept.is_empty() and kept.max_level == 3 and kept.xp["3"] == 60 and kept.steps.epic[0].price == 100, "The server's rules are kept")
	_check(kept.abilities.keys().size() == 4 and AbilityCatalog.ids().all(func(id: String) -> bool: return kept.abilities.has(id) and kept.abilities[id] == AbilityCatalog.rarity(id)), "The catalog's four ids and rarities match the server's")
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
	_check(state.sold_ids(SERVER, ME) == ["sleep", "swap", "throw", "lifesaver"], "The ids it sells, in catalog order")
	state.note_view(SERVER, ME, part({"sleep": 1.0}))
	_check(state.level(SERVER, ME, "sleep") == 2, "A late read never takes a level back")
	var again := AbilityState.new(state.path)
	_check(again.on(SERVER, ME) and again.level(SERVER, ME, "sleep") == 2 and again.rules(SERVER, ME) == state.rules(SERVER, ME), "A restart keeps the rules and levels")
	_check(not again.on(SERVER, OTHER) and again.level(SERVER, OTHER, "sleep") == 0, "Another player has their own")
	state.note_view(SERVER, ME, {"balance": 1.0})
	_check(not state.on(SERVER, ME) and state.level(SERVER, ME, "sleep") == 2, "A read without the part hides abilities and keeps what was bought")
	_check(state.clear_owner(ME) and AbilityState.new(state.path).level(SERVER, ME, "sleep") == 0, "Deleting the player clears theirs")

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
	state.wear(SERVER, ME, "sleep")
	state.note_view(SERVER, ME, {"balance": 1.0})
	_check(state.equipped().is_empty(), "While the server does not sell abilities, none is equipped")

# --- The ability a level keeps ----------------------------------------------------------

func _locking() -> void:
	var state := _state("locking")
	state.note_view(SERVER, ME, part({"sleep": 1.0, "swap": 1.0}))
	state.wear(SERVER, ME, "sleep")
	var first: Dictionary = state.level_worn("relay|solo", 0, state.equipped())
	_check(first == {"id": "sleep", "level": 1}, "A level starts with the ability worn")
	_check(state.level_worn("relay|solo", 1, state.equipped()) == first, "The first saved turn keeps it")
	state.wear(SERVER, ME, "swap")
	_check(state.level_worn("relay|solo", 1, state.equipped()) == first, "Wearing another one does not change the level in play")
	_check(state.level_worn("relay|solo", 3, state.equipped()) == first, "It stays for every later stage and turn")
	state.wear(SERVER, ME, "")
	_check(state.level_worn("relay|solo", 3, state.equipped()) == first, "Taking it off does not change it either")
	state.wear(SERVER, ME, "swap")
	_check(state.level_worn("relay|solo", 0, state.equipped()) == {"id": "swap", "level": 1}, "Starting the level again (a restart or a start over: none saved) picks up what is worn now")
	state.wear(SERVER, ME, "sleep")
	_check(state.level_worn("relay|solo", 0, state.equipped()) == {"id": "sleep", "level": 1}, "and so does starting it again before its first turn is saved")
	state.wear(SERVER, ME, "swap")
	first = state.level_worn("relay|solo", 0, state.equipped())
	state.wear(SERVER, ME, "")
	_check(state.level_worn("relay|room-x", 0, state.equipped()).is_empty(), "A new level picks up what is worn now (nothing)")
	state.wear(SERVER, ME, "swap")
	var next: Dictionary = state.level_worn("tide|solo", 0, state.equipped())
	_check(next == {"id": "swap", "level": 1} and state.level_worn("relay|solo", 3, state.equipped()) == first, "A new level picks up the new pick, the first keeps its own")
	var again := AbilityState.new(state.path)
	again.wear(SERVER, ME, "")
	_check(again.level_worn("relay|solo", 3, again.equipped()) == first and again.level_worn("tide|solo", 3, again.equipped()) == next, "A resumed level keeps it too")
	_check(again.level_worn("relay|solo", 0, again.equipped()).is_empty(), "A level started over (fewer turns saved) is new and takes what is worn")
	# The seam the live turn asks (services/ability_equip.gd).
	var Equip: GDScript = load("res://services/ability_equip.gd")
	AbilityState.use_shared(_state("seam"))
	# One dictionary the source hands out (a lambda keeps its own copy of a plain variable).
	var worn := {"id": "throw", "level": 2}
	Equip.use_source(func() -> Dictionary: return worn)
	_check(Equip.in_level("a|solo", 0) == {"id": "throw", "level": 2}, "The seam locks what is worn at the start")
	worn.id = "sleep"
	worn.level = 1
	_check(Equip.in_level("a|solo", 1) == {"id": "throw", "level": 2} and Equip.in_level("b|solo", 0) == worn, "and keeps it while a new level takes the new one")
	Equip.use_source(Callable())
	AbilityState.use_shared(null)

# --- XP --------------------------------------------------------------------------------

func _xp() -> void:
	var state := _state("xp")
	_check(state.note_stage_finished() == "", "No XP with nothing worn")
	state.note_view(SERVER, ME, part({"sleep": 1.0}))
	_check(state.note_stage_finished() == "", "No XP while nothing is worn")
	state.wear(SERVER, ME, "sleep")
	var step: Dictionary = state.next_step(SERVER, ME, "sleep")
	_check(step.level == 2 and step.currency == "pollen" and step.price == 10000 and step.xp_needed == 20 and step.xp == 0 and not step.ready, "The next step of Sleep: level 2 for Pollen, 20 XP, none yet")
	for stage in 19: state.note_stage_finished()
	_check(state.xp(SERVER, ME, "sleep") == 19 and not state.next_step(SERVER, ME, "sleep").ready, "A finished stage gives the worn ability 1 XP")
	_check(state.note_stage_finished() == "sleep" and state.next_step(SERVER, ME, "sleep").ready, "At 20 XP the level up is ready")
	_check(AbilityState.new(state.path).xp(SERVER, ME, "sleep") == 20, "XP survives a restart")
	state.note_spend(SERVER, ME, {"kind": "ability", "id": "sleep:2"})
	var third: Dictionary = state.next_step(SERVER, ME, "sleep")
	_check(third.level == 3 and third.currency == "fruits" and third.price == 50 and third.xp_needed == 60 and not third.ready, "The last step costs Fruits and 60 XP in all")
	for stage in 100: state.note_stage_finished()
	_check(state.xp(SERVER, ME, "sleep") == 60, "XP stops at the last level's need")
	state.note_spend(SERVER, ME, {"kind": "ability", "id": "sleep:3"})
	_check(state.next_step(SERVER, ME, "sleep").is_empty() and state.note_stage_finished() == "", "At the top level there is no next step and no more XP")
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
	state.note_view(SERVER, ME, part())
	var client := _client(server, state)
	server.replies = [{"ok": false, "status": 0, "code": "connection_interrupted"}, _ok({"kind": "ability", "id": "sleep:1", "pieces": [], "cost": 5000.0, "currency": "pollen", "balance": 85000.0})]
	var answer: Dictionary = await client.buy_ability("sleep", 1, 5000)
	var body: Dictionary = server.sent[0].body if not server.sent.is_empty() else {}
	_check(answer.ok and server.sent.size() == 2 and server.sent[0].body == server.sent[1].body, "A tap with no answer goes again with the same key and body")
	_check(body.get("kind") == "ability" and body.get("id") == "sleep:1" and body.get("expected_cost") == 5000 and not body.has("xp") and server.sent[0].path == WardrobeClient.SPEND_PATH, "A first buy sends kind ability, id sleep:1 and the price, no XP: %s" % [body])
	_check(state.level(SERVER, ME, "sleep") == 1, "The receipt keeps the level")
	server.sent.clear()
	for stage in 20: state.note_stage_finished()
	state.wear(SERVER, ME, "sleep")
	for stage in 20: state.note_stage_finished()
	server.replies = [_ok({"kind": "ability", "id": "sleep:2", "pieces": [], "cost": 10000.0, "currency": "pollen", "balance": 75000.0})]
	var up: Dictionary = await client.buy_ability("sleep", 2, 10000)
	_check(up.ok and server.sent[0].body.id == "sleep:2" and server.sent[0].body.xp == 20 and server.sent[0].body.expected_cost == 10000, "An upgrade sends the next id, its price and the phone's XP: %s" % [server.sent[0].body])
	_check(state.level(SERVER, ME, "sleep") == 2 and state.equipped().level == 2, "and the level shows")
	server.sent.clear()
	var wrong: Dictionary = await client.buy_ability("sleep", 3, 49)
	_check(not wrong.ok and wrong.code == "invalid_pollen_spend" and server.sent.is_empty(), "A price that is not the card's is refused here, nothing sent")
	var skip: Dictionary = await client.buy_ability("swap", 2, 25000)
	_check(not skip.ok and skip.code == "invalid_pollen_spend" and server.sent.is_empty(), "A step that is not the next one is refused here, nothing sent")
	server.replies = [{"ok": false, "status": 409, "code": "ability_xp_short"}, {"ok": true, "status": 200, "data": {"schema_version": 1.0, "balance": 75000.0, "earned": 90000.0, "bank": 12.0,
		"wardrobe": {"items": [], "packs": [], "look": {}, "look_revision": 1.0, "offered": [], "offered_packs": [], "sets": {}, "unlocked": [], "prices": {}},
		"abilities": {"rules": rules(), "levels": {"sleep": 2.0}}}}]
	var short: Dictionary = await client.buy_ability("sleep", 3, 50)
	_check(not short.ok and short.code == "ability_xp_short" and server.sent.size() == 2 and server.sent[1].path == WardrobeClient.WALLET_PATH, "xp_short reads the wallet again")
	_check(short.code in WardrobeClient.STALE, "and is a stale refusal")
	server.sent.clear()
	var off_state := _state("spend-off")
	var off: Dictionary = await _client(server, off_state).buy_ability("sleep", 1, 5000)
	_check(not off.ok and off.code == "abilities_disabled" and server.sent.is_empty(), "Abilities off: refused here, nothing sent")
