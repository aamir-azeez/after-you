extends SceneTree
## What the Fishing rod's catches sell for on the phone (services/fish_pay.gd), as backend/test/fishing.test.ts has the server
## work it out: the casts that count, the stage, game and day limits, the solo claim, what the wallet keeps between games
## (services/pollen_wallet.gd), the end cards' one Fishing row, and the "+N" over the pip (kit/pollen_rise.gd).
const FishPay = preload("res://services/fish_pay.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const Client = preload("res://services/pollen_client.gd")
const Breakdown = preload("res://presentation/pollen_breakdown.gd")
const PollenRise = preload("res://presentation/kit/pollen_rise.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

# Synthetic ids only.
const SERVER := "https://fish.example.test"
const ME := "aaaaaaaaaaaaaaaaaaaaaa"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
const LEVEL := "first-steps"
## The server's capability (backend/src/pollen/fishing.ts FISH_PAY), numbers as JSON gives them.
const TOLD := {"prices": [1.0, 1.0, 1.0, 2.0, 2.0, 2.0, 3.0, 3.0, 4.0, 5.0], "stage": 20.0, "game": 50.0, "day": 200.0}

var checks := 0
var failures := 0
var rules: Dictionary = FishPay.checked_rules(TOLD)
var _path := "user://test-fish-pay-%s.json" % Crypto.new().generate_random_bytes(6).hex_encode()

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FAIL: " + label)

func _run() -> void:
	_rules()
	_casts()
	_limits()
	_claim()
	_kept()
	_solo_wallet()
	_cards()
	_rise()
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(_path + suffix): DirAccess.remove_absolute(_path + suffix)
	print("FISH PAY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _turn(uses: String, slot: String = "p0", level: int = 3, code: int = 7, ticks: int = 18000) -> Dictionary:
	return {"checkpoint_hash": "0a1b2c" + "0".repeat(58), "player_slot": slot, "duration_ticks": ticks, "recording_hash": "f".repeat(64), "ability": {"code": code, "level": level, "uses": uses}}

func _pair(first: Dictionary, last: Dictionary) -> Dictionary:
	return {"a": first, "b": last, "passes": []}

func _busy(count: int) -> String:
	return ",".join(range(count).map(func(index: int) -> String: return str(index * 900)))

func _rules() -> void:
	_check(rules == {"prices": [1, 1, 1, 2, 2, 2, 3, 3, 4, 5], "stage": 20, "game": 50, "day": 200}, "The capability is kept as whole numbers (%s)" % str(rules))
	for bad: Variant in [null, true, {}, TOLD.merged({"prices": [1.0]}, true), TOLD.merged({"day": -1.0}, true), TOLD.merged({"stage": "20"}, true), TOLD.merged({"game": null}, true)]:
		_check(FishPay.checked_rules(bad).is_empty(), "%s is no rules" % str(bad))

func _casts() -> void:
	# The casts of backend/test/fishing.test.ts.
	_check(FishPay.casts(_turn("0,900,2000")) == [0, 900, 2000] and FishPay.casts(_turn("0,899,900")) == [0, 900] and FishPay.casts(_turn("0,900", "p0", 1)) == [0], "Casts closer than the rest don't count")
	_check(FishPay.casts(_turn("4940", "p0", 3, 7, 5000)) == [4940] and FishPay.casts(_turn("4941", "p0", 3, 7, 5000)).is_empty(), "Only a cast reeled in by the last tick counts")
	_check(FishPay.casts(_turn("0", "p0", 1, 1)).is_empty() and FishPay.casts({}).is_empty() and FishPay.casts(_turn("0:50:90")).is_empty(), "Only the rod's casts count")
	# Catch 6 of 0a1b2c at tick 0 for p0, 8 at tick 41 for p1 (fishing.test.ts catchOf).
	_check(FishPay.worth([_turn("0"), _turn("41", "p1")], rules) == 3 + 4, "Each sells at its own price")

func _limits() -> void:
	var game := {"closed": 0, "paid": 0, "day": 200}
	_check(FishPay.sale(rules, game, 0, 3) == {"amount": 3, "why": ""}, "A catch sells at its price")
	_check(FishPay.sale(rules, game, 18, 5) == {"amount": 2, "why": ""}, "The last one in a stage sells for what is left")
	_check(FishPay.sale(rules, game, 20, 5) == {"amount": 0, "why": FishPay.STAGE}, "Then the stage is full")
	game.closed = 40
	_check(FishPay.sale(rules, game, 8, 5) == {"amount": 2, "why": ""} and FishPay.sale(rules, game, 10, 5) == {"amount": 0, "why": FishPay.GAME}, "The game's limit counts its finished stages")
	game = {"closed": 0, "paid": 0, "day": 4}
	_check(FishPay.sale(rules, game, 0, 3).amount == 3 and FishPay.sale(rules, game, 3, 3).amount == 1 and FishPay.sale(rules, game, 6, 3) == {"amount": 0, "why": FishPay.DAY}, "The day's limit holds within a stage")
	# A solo run finished with 12 sold, its last stage (4 of them) played again.
	game = {"closed": 8, "paid": 12, "day": 100}
	_check(FishPay.sale(rules, game, 0, 3) == {"amount": 0, "why": FishPay.PAID} and FishPay.sale(rules, game, 3, 3) == {"amount": 2, "why": ""}, "A redo sells only what goes past what was paid")
	# A room's finished stages are what it paid.
	_check(FishPay.sale(rules, {"closed": 45, "paid": 45, "day": 100}, 0, 5).amount == 5 and FishPay.sale(rules, {"closed": 48, "paid": 48, "day": 100}, 0, 5).amount == 2, "A room's next stage sells up to the game's limit")

func _claim() -> void:
	var plain := _turn("", "p1")
	_check(FishPay.solo_claim([_pair(plain, plain)], rules).is_empty() and FishPay.solo_claim([], rules).is_empty(), "No catch, nothing in the claim")
	var claim := FishPay.solo_claim([_pair(_turn("0,900,2000"), _turn("41", "p1")), _pair(plain, plain), _pair(_turn("0,100", "p0", 1), plain)], rules)
	_check(claim == {"game": "f".repeat(16), "stages": ["0a1b2c:p0:3:0,900,2000/0a1b2c:p1:3:41", "0a1b2c:p0:1:0"]}, "The claim names the run and each stage's casts (%s)" % str(claim))
	_check(FishPay.claim_worth(claim, rules) == FishPay.stages_worth([_pair(_turn("0,900,2000"), _turn("41", "p1")), _pair(_turn("0", "p0", 1), plain)], rules), "Read back, it comes to the same")
	var full := _pair(_turn(_busy(20)), _turn(_busy(20), "p1"))
	var long := FishPay.solo_claim([full, full, full, full, full], rules)
	_check(FishPay.claim_worth(long, rules) == 50 and long.stages.size() == 3 and JSON.stringify(long).length() < 700, "Past the limits it stays small and comes to the game's limit (%d)" % JSON.stringify(long).length())

static func _receipt(earned: int, fish: Dictionary, extra: Dictionary = {}) -> Dictionary:
	return {"schema_version": 1.0, "earned": float(earned), "balance": 500.0, "clears": [], "fish": fish}.merged(extra, true)

static func _stage(total: int) -> Dictionary:
	return {"turn": {"kind": "bank", "stage": true, "amount": float(total), "total": float(total), "bonus_percent": 0.0, "bonuses": [], "bonus_percents": [], "base": float(total), "boost": 0.0, "boost_percent": 0.0, "bloom": 1.0, "bloom_extra": 0.0}}

func _today() -> int:
	return floori(Time.get_unix_time_from_system() / 86400.0)

func _kept() -> void:
	var store: RefCounted = PollenWallet.new(_path)
	store.note_fish_pay(SERVER, ME, TOLD)
	_check(store.fish_pay(SERVER, ME).is_empty(), "Nothing sells while Pollen is off")
	store.set_enabled(SERVER, ME, true)
	_check(store.fish_pay(SERVER, ME) == rules and store.fish_day_left(SERVER, ME) == 200 and store.fish_paid(SERVER, ME, ROOM) == 0, "A new day has all of its limit")
	var today := _today()
	store.note_receipt(SERVER, ME, ROOM, "1".repeat(64), _receipt(105, {"earned": 5.0, "left": 150.0, "game": 5.0, "day": float(today)}, _stage(100)))
	store.note_receipt(SERVER, ME, ROOM, "2".repeat(64), _receipt(107, {"earned": 7.0, "left": 143.0, "game": 12.0, "day": float(today)}, _stage(100)))
	# A room read brings an older day's receipt late.
	store.note_receipt(SERVER, ME, "S".repeat(22), "3".repeat(64), _receipt(103, {"earned": 3.0, "left": 0.0, "game": 3.0, "day": float(today - 2)}, _stage(100)))
	_check(store.fish_day_left(SERVER, ME) == 143 and store.fish_paid(SERVER, ME, ROOM) == 12 and store.stages_paid(SERVER, ME, ROOM) == 2, "The newest day's count and each game's pay are kept")
	store = PollenWallet.new(_path)
	_check(store.fish_pay(SERVER, ME) == rules and store.fish_day_left(SERVER, ME) == 143 and store.fish_paid(SERVER, ME, ROOM) == 12, "They are there with no internet after a restart")
	store._scopes[PollenWallet.scope_key(SERVER, ME)].fish_day.day = today - 1
	_check(store.fish_day_left(SERVER, ME) == 200, "The next day starts again")
	store.note_fish_pay(SERVER, ME, null)
	_check(store.fish_pay(SERVER, ME).is_empty(), "A server that stops buying clears the rules")
	_check(PollenWallet.checked_receipt(_receipt(5, {"earned": 5.0, "left": 1.0, "game": 5.0})).is_empty(), "A receipt without its day is refused")
	store.clear_owner(ME)

## A solo run's catches wait with its finish claim, count against the day meanwhile, and settle to what the server paid.
func _solo_wallet() -> void:
	var store: RefCounted = PollenWallet.new(_path)
	store.set_enabled(SERVER, ME, true)
	store.set_solo_repeat(SERVER, ME, true)
	store.note_fish_pay(SERVER, ME, TOLD)
	var claim := FishPay.solo_claim([_pair(_turn("0"), _turn("41", "p1"))], rules)
	var client: RefCounted = Client.new(null, func() -> Dictionary: return {"server": SERVER, "owner": ME}, func(_method: int, _path: String, _body: Dictionary) -> Dictionary: return {"ok": false}, store)
	var one := "0123456789abcdef"
	var key := "solo:%s:%s" % [LEVEL, one]
	_check(client.note_solo_clear(LEVEL, one, claim) == one, "The finish takes its catches along")
	store = PollenWallet.new(_path)
	_check(store.solo_repeat(SERVER, ME) and store.clear_claims(SERVER, ME) == [{"key": key, "claim": {"level_id": LEVEL, "finish": one, "fish": claim}}], "They wait in the one claim, offline and after a restart (%s)" % str(store.clear_claims(SERVER, ME)))
	_check(store.fish_waiting(SERVER, ME, key) == 7 and store.fish_day_left(SERVER, ME) == 193 and store.fish_paid(SERVER, ME, claim.game) == 7, "What they add counts already")
	# The same run finished again adds nothing.
	var two := "solo:%s:%s" % [LEVEL, "fedcba9876543210"]
	store.queue_clear(SERVER, ME, two, claim)
	_check(store.fish_waiting(SERVER, ME, two) == 0 and store.fish_day_left(SERVER, ME) == 193, "The same catches are never counted twice")
	store.note_fish_pay(SERVER, ME, null)
	_check(not store.clear_claims(SERVER, ME)[0].claim.has("fish"), "A server that doesn't buy them never sees the field")
	store.note_fish_pay(SERVER, ME, TOLD)
	client = Client.new(null, func() -> Dictionary: return {}, Callable(), store)
	var fish := {"earned": 7.0, "left": 193.0, "game": 7.0, "day": float(_today())}
	client._settle_clears({"server": SERVER, "owner": ME}, store.clear_claims(SERVER, ME, 1), {"ok": true, "data": {"results": [{"level_id": LEVEL, "finish": one, "status": "credited", "receipt": _receipt(27, fish, {"xp": {"gain": 10.0, "total": 110.0, "level": 2.0, "note": "repeat"}})}]}})
	_check(store.fish_waiting(SERVER, ME, key) == 0 and store.fish_day_left(SERVER, ME) == 193 and store.fish_paid(SERVER, ME, claim.game) == 7, "Settled, the server's own numbers stand")
	var kept: Dictionary = store.result_for(SERVER, ME, PollenWallet.SOLO_ROOM, PollenWallet.SOLO_CLEAR + one)
	_check(_shown(kept) == ["Fishing 7", PlayerCopy.LEVEL_XP_REPEAT + " 20", PlayerCopy.POLLEN_ROW_EARNED + " 27"], "The solo card lists both and their sum (%s)" % str(_shown(kept)))
	store.settle_clear(SERVER, ME, two, {"status": "credited", "receipt": _receipt(307, fish, {"clears": [{"kind": "clear", "total": 300.0, "boost_percent": 0.0}], "xp": {"gain": 60.0, "total": 170.0, "level": 2.0}})})
	_check(_shown(store.result_for(SERVER, ME, PollenWallet.SOLO_ROOM, PollenWallet.SOLO_CLEAR + "fedcba9876543210")) == ["Fishing 7"], "A first clear's card shows its catches alone")

func _shown(receipt: Dictionary) -> Array:
	return Breakdown.rows(receipt).map(func(row: Dictionary) -> String: return "%s %s" % [row.label, row.value])

## The end card's Fishing row is the whole game's, and the sum under it counts it once.
func _cards() -> void:
	var last := PollenWallet.checked_receipt(_receipt(105, {"earned": 5.0, "left": 90.0, "game": 17.0, "day": 1.0}, _stage(100)))
	_check(_shown(last) == [PlayerCopy.POLLEN_ROW_BASE + " 100", PlayerCopy.POLLEN_ROW_THIS_STAGE + " 100", "Fishing 5", PlayerCopy.POLLEN_ROW_EARNED + " 105"], "A stage's card has the stage's catches (%s)" % str(_shown(last)))
	_check(_shown(Breakdown.whole_game(last, 17)).slice(2) == ["Fishing 17", PlayerCopy.POLLEN_ROW_EARNED + " 117"], "The end card has the game's in one row")
	var none := PollenWallet.checked_receipt({"schema_version": 1.0, "earned": 100.0, "balance": 1.0, "clears": []}.merged(_stage(100)))
	_check(_shown(Breakdown.whole_game(none, 17)).slice(2) == ["Fishing 17", PlayerCopy.POLLEN_ROW_EARNED + " 117"] and Breakdown.whole_game(none, 0) == none and Breakdown.whole_game({}, 17).is_empty(), "Also when the last stage had none, and nothing is added where nothing sold")

func _rise() -> void:
	var hud := Control.new()
	root.add_child(hud)
	var heard := [0]
	for still: bool in [false, true]:
		var rise: Control = PollenRise.start(hud, 3, func() -> Variant: return Vector2(400, 300), 1.6, still, func() -> void: heard[0] += 1)
		_check((rise.get_child(0).get_child(0) as Label).text == "+3" and rise.get_child(0).get_child(1).name == "PollenMark", "It is the amount and the Pollen mark")
		rise._process(1.5)
		_check(not rise.visible, "It waits for the hurrah")
		rise._process(0.2)
		var low := rise.position.y
		_check(rise.visible and rise.modulate.a == 1.0, "Then it shows over the pip")
		rise._process(0.6)
		_check(is_equal_approx(rise.position.y, low) if still else rise.position.y < low, "It rises, or stays put under Reduce motion")
		rise._process(2.0)
		_check(rise.is_queued_for_deletion(), "And goes")
	_check(heard[0] == 2, "It sounds once each")
	var gone: Control = PollenRise.start(hud, 1, func() -> Variant: return null, 0.0, false)
	gone._process(0.5)
	_check(not gone.visible, "With no pip in view nothing shows")
	hud.queue_free()
