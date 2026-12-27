extends RefCounted
## What the Fishing rod's catches sell for, worked out on the phone the moment one comes up, by the same sums as the server
## (backend/src/pollen/fishing.ts, which has the numbers and does the paying). The prices and limits are the server's
## `fish_pay` capability, kept in services/pollen_wallet.gd: with none kept, nothing sells and nothing is shown.
const Abilities = preload("res://core/physical/abilities.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const Typed = preload("res://services/typed_values.gd")

## Why a catch sold for nothing (sale): a limit is reached, or what it adds was sold already (a redone stage).
const STAGE := "stage"
const GAME := "game"
const DAY := "day"
const PAID := "paid"

## The server's `fish_pay` as kept: {prices, stage, game, day}, or {} when it is not that.
static func checked_rules(value: Variant) -> Dictionary:
	if not value is Dictionary or not value.get("prices") is Array or value.prices.size() != Abilities.catches().size(): return {}
	for number: Variant in value.prices + [value.get(STAGE), value.get(GAME), value.get(DAY)]:
		if not Typed.whole_number(number) or float(number) < 0.0 or float(number) > 100000.0: return {}
	return {"prices": value.prices.map(func(price: Variant) -> int: return Typed.as_int(price)), STAGE: Typed.as_int(value[STAGE]), GAME: Typed.as_int(value[GAME]), DAY: Typed.as_int(value[DAY])}

## The ticks of `record`'s casts whose line came in, no closer together than the rod's rest; [] for a turn with no rod.
static func casts(record: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var worn: Variant = record.get(Abilities.RECORD_KEY)
	if not worn is Dictionary or AbilityCatalog.of_code(int(worn.get("code", 0))) != AbilityCatalog.FISHING_ROD: return out
	var rest := AbilityCatalog.cooldown(AbilityCatalog.FISHING_ROD, int(worn.get("level", 1))) * Abilities.TICK_RATE
	var next := 0
	for use: Array in Abilities.parse_uses(worn.get("uses", "")):
		var tick := int(use[0])
		if use.size() != 1 or tick < next or tick + Abilities.REEL_TICKS > int(record.get("duration_ticks", 0)): continue
		out.append(tick)
		next = tick + rest
	return out

static func price(record: Dictionary, tick: int, rules: Dictionary) -> int:
	return int(rules.prices[Abilities.catch_of(str(record.checkpoint_hash), str(record.player_slot), tick)])

## What `turns`' catches come to, before any limit.
static func worth(turns: Array, rules: Dictionary) -> int:
	var sum := 0
	for turn: Dictionary in turns:
		for tick: int in casts(turn): sum += price(turn, tick, rules)
	return sum

## What finished solo stages (`pairs`) come to, each up to the stage's limit.
static func stages_worth(pairs: Array, rules: Dictionary) -> int:
	return pairs.reduce(func(sum: int, pair: Dictionary) -> int: return sum + mini(int(rules.stage), worth(OpenTurns.pair_turns(pair), rules)), 0)

## What one more catch sells for: {amount, why}, `why` "" or the limit that left it at nothing. `sold`: this stage's catches
## before it; `worth_now`: what the catch adds. `game` is this game so far: {closed: its finished stages, paid: what the server paid
## for it already (a room's are the same number), day: what the day has left}.
static func sale(rules: Dictionary, game: Dictionary, sold: int, worth_now: int) -> Dictionary:
	var owed := func(stage: int) -> int: return mini(int(game.day), maxi(0, mini(int(rules.game), int(game.closed) + mini(int(rules.stage), stage)) - int(game.paid)))
	var before: int = owed.call(sold)
	var amount: int = owed.call(sold + worth_now) - before
	if amount > 0: return {"amount": amount, "why": ""}
	if sold >= int(rules.stage): return {"amount": 0, "why": STAGE}
	if int(game.closed) + sold >= int(rules.game): return {"amount": 0, "why": GAME}
	return {"amount": 0, "why": DAY if before >= int(game.day) else PAID}

## The solo run `turn` opened, as its finish claim names it: the same however often the run is finished again.
static func solo_game(first_turn: Dictionary) -> String:
	return str(first_turn.get("recording_hash", "")).left(16)

## A finished solo run's catches as its finish claim carries them ({game, stages}, fishing.ts soloFish), or {} with none.
## A stage or a game past its limit needs no more casts, so the claim stays small.
static func solo_claim(pairs: Array, rules: Dictionary) -> Dictionary:
	var stages: Array = []
	var total := 0
	for pair: Dictionary in pairs:
		var parts: PackedStringArray = []
		var stage := 0
		for turn: Dictionary in OpenTurns.pair_turns(pair):
			var ticks: PackedStringArray = []
			for tick: int in casts(turn):
				if stage >= int(rules.stage) or total + stage >= int(rules.game): break
				stage += price(turn, tick, rules)
				ticks.append(str(tick))
			if not ticks.is_empty(): parts.append("%s:%s:%d:%s" % [str(turn.checkpoint_hash).left(6), turn.player_slot, int(turn[Abilities.RECORD_KEY].level), ",".join(ticks)])
		total += mini(stage, int(rules.stage))
		if not parts.is_empty(): stages.append("/".join(parts))
	return {} if stages.is_empty() else {"game": solo_game(OpenTurns.pair_turns(pairs[0])[0]), "stages": stages}

## What a claim's casts come to with these rules, up to the game's limit.
static func claim_worth(claim: Dictionary, rules: Dictionary) -> int:
	var total := 0
	for stage: String in claim.stages:
		var turns := Array(stage.split("/")).map(func(turn: String) -> Dictionary:
			var part := turn.split(":")
			return {"checkpoint_hash": part[0], "player_slot": part[1], "duration_ticks": 1 << 30, Abilities.RECORD_KEY: {"code": AbilityCatalog.code(AbilityCatalog.FISHING_ROD), "level": int(part[2]), "uses": part[3]}})
		total += mini(int(rules.stage), worth(turns, rules))
	return mini(int(rules.game), total)
