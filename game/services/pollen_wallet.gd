extends RefCounted
## Pollen on this phone: a copy of what the server last confirmed. The server
## holds the only real wallet (backend/src/pollen/wallet.ts); nothing here
## counts Pollen.
##
## Kept per server and player (a scope), in one small file written whole with
## AtomicFile:
## - enabled: the server said Pollen earning is on (its capabilities);
## - item_blooms: the server said item blooms drop (its capabilities), so Help
##   publishes their odds;
## - wallet: the last confirmed balance, lifetime earned and bank, or {};
## - claims: accepted turns whose credit did not come back confirmed, to send
##   to POST /v1/pollen/turn-claims (services/pollen_client.gd). The server
##   pays each turn once, so sending one twice is harmless;
## - results: the newest confirmed turn receipts, for the results line, each
##   marked once its line was shown (presentation/pollen_result_line.gd once);
##   one kept by a build from before the mark reads as shown, so it never shows again;
##   a room's first clear that the room's finish paid this player is kept among
##   them too, under ROOM_CLEAR, from its clear claim's answer;
## - clears: first clears waiting to be claimed (POST /v1/pollen/clear-claims):
##   "room:<room_id>" for a room this player saw finished together, and
##   "level:<level_id>" for a chapter finished solo. Each is sent until the
##   server confirms it, then remembered in `cleared` so it is never sent again;
## - stage_pay: the server pays Pollen per completed stage (backend STAGE_POLLEN),
##   as its last turn reply or receipt said: a stage's receipt carries
##   `turn.stage`, a turn that pays nothing itself answers {stage_pay: true}, and
##   a turn's receipt without `turn.stage` (a server that pays per turn) clears it.
##   While it holds, Turn saved shows no Pollen lines and the stage cleared card
##   shows the stage's (relay_preview.gd);
## - fish_pay: what the Fishing rod's catches sell for and the most they pay a stage, a game and a day, as the server's
##   capabilities said ({} while they don't pay); fish_day: what a day had left after its last receipt; fish_games: what the
##   last games (a room's id, or a solo run's) paid so far; clear_fish: the catches a waiting solo clear carries, by its
##   key, with what they add. Together they let a catch show its true price at once, offline too (services/fish_pay.gd).
##
## Every value read from the file or a server reply is checked; anything that
## fails is dropped. A file that cannot be read reads as empty, and the client
## then asks the server for the wallet again, so nothing is lost.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const PlayerLevel = preload("res://services/player_level.gd")
const FishPay = preload("res://services/fish_pay.gd")

const PATH := "user://pollen_wallet.json"
const VERSION := 1
## The request header that asks the server for Pollen (capabilities, turns).
const HEADER := "X-AfterYou-Pollen: 1"
## Turns kept waiting to be claimed; older ones go first.
const MAX_CLAIMS := 32
## The server refuses a claim for a turn older than this (rates.json turn_claim_days).
const CLAIM_DAYS := 28
const MAX_RESULTS := 8
## First clears waiting, and first clears already settled (remembered so they are not sent again).
const MAX_CLEARS := 32
const MAX_CLEARED := 256
## Games whose catches' pay is remembered (fish_games).
const MAX_FISH_GAMES := 16
const LEVEL_PATTERN := "^[a-z0-9-]{1,64}$"
const BONUSES := ["first_try", "gold_pace", "silver_pace", "hard"]
## Item bloom tiers (backend rates.json item_blooms); an earned item never drops.
const BLOOM_TIERS := ["common", "uncommon", "rare", "epic", "special"]
const ITEM_PATTERN := "^[a-z0-9_]{1,40}$"
const HASH_PATTERN := "^[a-f0-9]{64}$"
## Where a room's first clear is kept among the results, in place of a turn's recording hash.
const ROOM_CLEAR := "room-clear"
## A chapter's first solo clear is kept among the results too: under this room id (22 characters, as a room's), its
## `recording_hash` SOLO_CLEAR + the finish id of a solo finish just made (or the chapter key for a first clear found at launch). Its receipt
## carries the XP the finish gave (a repeat's with its note), for the solo end card.
const SOLO_ROOM := "solo-first-clear-level"
const SOLO_CLEAR := "solo-"

## A result was kept for one of this player's turns, or for a room's first clear
## (`recording_hash` ROOM_CLEAR): a screen still up for it may show its line now.
signal result_noted(server: String, owner: String, room_id: String, recording_hash: String)

## A confirmed receipt brought an item bloom's item: it is owned now (the
## wardrobe follows it, services/wardrobe.gd follow_drops, so it shows it at once).
signal item_dropped(server: String, owner: String, item_id: String)

static var _shared: RefCounted = null
static var _hash := RegEx.create_from_string(HASH_PATTERN)
static var _level := RegEx.create_from_string(LEVEL_PATTERN)
static var _finish := RegEx.create_from_string("^[a-f0-9]{16}$")
static var _item := RegEx.create_from_string(ITEM_PATTERN)

var path := PATH
## The last save failed (see unsaved).
var _unsaved := false
var _scopes: Dictionary = {}
## Clears the server does not know the level of yet ({scope key|clear key}): they stay waiting and are sent again by the
## next run of the app, which is also the first one after an update. Never saved.
var _unknown: Dictionary = {}
## The Fruits each confirmed receipt also feeds (services/fruit_wallet.gd), the
## shared one unless a test sets its own.
var fruits: RefCounted = null

static func shared() -> RefCounted:
	if _shared == null: _shared = LazyScripts.fetch("res://services/pollen_wallet.gd").new()
	return _shared

func _fruits() -> RefCounted:
	return fruits if fruits != null else FruitWallet.shared()

## Installs a store as the shared one (tests), or clears it with null.
static func use_shared(store: RefCounted) -> void:
	_shared = store

func _init(storage_path: String = PATH) -> void:
	path = storage_path
	_load()

# --- Checks ----------------------------------------------------------------

static func _count(value: Variant, top: int = 9007199254740991) -> bool:
	return Typed.whole_number(value) and float(value) >= 0.0 and float(value) <= float(top)

## A balance: a whole number, below zero only after a refund took back what it paid.
static func _balance(value: Variant) -> bool:
	return Typed.whole_number(value) and absf(float(value)) <= 9007199254740991.0

static func valid_room(value: Variant) -> bool:
	return Typed.valid_id(value)

static func valid_hash(value: Variant) -> bool:
	return value is String and _hash.search(value) != null

## A wallet answer (GET /v1/pollen) as kept: whole numbers only.
static func checked_wallet(value: Variant) -> Dictionary:
	if not value is Dictionary or not Typed.equal(value.get("schema_version"), 1): return {}
	if not _balance(value.get("balance")): return {}
	for field: String in ["earned", "bank"]:
		if not _count(value.get(field)): return {}
	return {"balance": Typed.as_int(value.balance), "earned": Typed.as_int(value.earned), "bank": Typed.as_int(value.bank)}

## A turn credit's receipt (the turn reply's `pollen`, or a claim's) as kept,
## or {} when any part of it is not the contract's.
static func checked_receipt(value: Variant) -> Dictionary:
	if not value is Dictionary or not Typed.equal(value.get("schema_version"), 1) or not _count(value.get("earned")) or not _balance(value.get("balance")): return {}
	var clears: Variant = _checked_clears(value.get("clears"))
	if clears == null: return {}
	var kept := {"earned": Typed.as_int(value.earned), "balance": Typed.as_int(value.balance), "clears": clears}
	# A room clear claim's answer: the first clears the room's finish paid already.
	if value.has("paid_clears"):
		var paid: Variant = _checked_clears(value.paid_clears)
		if paid == null: return {}
		kept["paid_clears"] = paid
	if value.has("turn"):
		var turn: Variant = value.turn
		if not turn is Dictionary or not turn.get("kind") in ["bank", "after_bank"]: return {}
		for field: String in ["amount", "total", "bonus_percent", "boost", "bloom_extra"]:
			if not _count(turn.get(field)): return {}
		if not _count(turn.get("boost_percent"), 100) or not Typed.as_int(turn.get("bloom"), 0) in [1, 2, 3]: return {}
		var bonuses: Variant = turn.get("bonuses")
		if not bonuses is Array or bonuses.size() > BONUSES.size() or bonuses.any(func(bonus: Variant) -> bool: return not bonus in BONUSES): return {}
		var reason: Variant = turn.get("reason", "")
		if not reason in ["", "repeat", "bank_empty", "late"]: return {}
		var from: Variant = turn.get("boost_from", [])
		if not from is Array or from.size() > 2 or from.any(func(who: Variant) -> bool: return not who in ["you", "partner"]): return {}
		kept["turn"] = {"kind": turn.kind, "amount": Typed.as_int(turn.amount), "total": Typed.as_int(turn.total), "bonuses": bonuses.duplicate(),
			"bonus_percent": Typed.as_int(turn.bonus_percent), "bloom": Typed.as_int(turn.bloom), "bloom_extra": Typed.as_int(turn.bloom_extra),
			"boost_percent": Typed.as_int(turn.boost_percent), "boost": Typed.as_int(turn.boost), "reason": reason, "boost_from": from.duplicate()}
		# A completed stage's pay (backend STAGE_POLLEN), not a turn's.
		if turn.has("stage"):
			if not Typed.equal(turn.stage, true): return {}
			kept.turn["stage"] = true
		# For the results card's own rows: the base, and each bonus's percent (a server
		# from before them sends neither; the card then shows the plain line).
		if turn.has("base"):
			if not _count(turn.base): return {}
			kept.turn["base"] = Typed.as_int(turn.base)
		if turn.has("bonus_percents"):
			var percents: Variant = turn.bonus_percents
			if not percents is Array or percents.size() != bonuses.size() or percents.any(func(percent: Variant) -> bool: return not _count(percent, 100)): return {}
			kept.turn["bonus_percents"] = percents.map(func(percent: Variant) -> int: return Typed.as_int(percent))
		# A friend duel's turn: its premium, already in the total, and its percent (backend pollen/earn.ts price).
		if turn.has("duel"):
			if not _count(turn.duel) or not _count(turn.get("duel_percent"), 100): return {}
			kept.turn["duel"] = Typed.as_int(turn.duel)
			kept.turn["duel_percent"] = Typed.as_int(turn.duel_percent)
		# A public duel's turn: the duel extra is held, outside the total, until the duel ends (backend pollen/duel-pay.ts).
		if turn.has("duel_held"):
			if not _count(turn.duel_held) or not _count(turn.get("duel_percent"), 100): return {}
			kept.turn["duel_held"] = Typed.as_int(turn.duel_held)
			kept.turn["duel_percent"] = Typed.as_int(turn.duel_percent)
	if value.has("item_bloom"):
		var bloom := checked_item_bloom(value.item_bloom)
		if bloom.is_empty(): return {}
		kept["item_bloom"] = bloom
	# The Fishing rod's catches this credit sold, counted in `earned`, and what the day has left (backend pollen/fishing.ts).
	if value.has("fish"):
		var fish := {}
		for field: String in ["earned", "left", "game", "day"]:
			if not value.fish is Dictionary or not _count(value.fish.get(field)): return {}
			fish[field] = Typed.as_int(value.fish[field])
		kept["fish"] = fish
	_keep_fruit_parts(value, kept)
	# The player XP this credit gave (services/player_level.gd), while the server counts levels.
	var xp := PlayerLevel.checked_xp(value.get("xp"))
	if not xp.is_empty(): kept["xp"] = xp
	return kept

## The Fruits parts a receipt may carry while FRUITS is on, each left out on its
## own when it is off the contract, so the Pollen line still shows:
## - turn.sunshine: the extra Pollen Sunshine paid on this bank turn, already in
##   the turn's total ("Sunshine x2" on the results card);
## - sunshine_left: Sunshine turns left after this one;
## - fruits: {balance, paid: [{id, amount}]}, achievements this credit paid
##   (services/fruit_wallet.gd checked_credit).
static func _keep_fruit_parts(value: Dictionary, kept: Dictionary) -> void:
	if kept.has("turn") and value.turn.has("sunshine") and _count(value.turn.sunshine) and int(value.turn.sunshine) > 0 and kept.turn.kind == "bank":
		kept.turn["sunshine"] = Typed.as_int(value.turn.sunshine)
	if _count(value.get("sunshine_left")): kept["sunshine_left"] = Typed.as_int(value.sunshine_left)
	var credit := FruitWallet.checked_credit(value.get("fruits"))
	if not credit.is_empty(): kept["fruits"] = credit

## First clear lines as kept, or null when any is not the contract's.
static func _checked_clears(value: Variant) -> Variant:
	if not value is Array or value.size() > 4: return null
	var kept := []
	for clear: Variant in value:
		if not clear is Dictionary or not clear.get("kind") in ["clear", "hardclear"] or not _count(clear.get("total")) or not _count(clear.get("boost_percent"), 100): return null
		var line := {"kind": clear.kind, "total": Typed.as_int(clear.total), "boost_percent": Typed.as_int(clear.boost_percent)}
		# Its amount before the boost, the boost and its chapter, for the card's own rows.
		for field: String in ["amount", "boost"]:
			if clear.has(field):
				if not _count(clear[field]): return null
				line[field] = Typed.as_int(clear[field])
		if clear.has("level_id"):
			if not clear.level_id is String or _level.search(clear.level_id) == null: return null
			line["level_id"] = clear.level_id
		kept.append(line)
	return kept

## An item bloom as kept: {tier, item_id} for a dropped item, or {tier, pollen}
## when the player owned every item of that tier; {} when it is not the contract's.
static func checked_item_bloom(value: Variant) -> Dictionary:
	if not value is Dictionary or not value.get("tier") in BLOOM_TIERS: return {}
	var item: Variant = value.get("item_id")
	if item is String and _item.search(item) != null and not value.has("pollen"): return {"tier": value.tier, "item_id": item}
	if not value.has("item_id") and _count(value.get("pollen")) and int(value.pollen) > 0: return {"tier": value.tier, "pollen": Typed.as_int(value.pollen)}
	return {}

# --- Scopes ----------------------------------------------------------------

static func scope_key(server: String, owner: String) -> String:
	return server.strip_edges().trim_suffix("/") + "|" + owner

func _scope(server: String, owner: String, create: bool = false) -> Dictionary:
	if owner.is_empty() or server.strip_edges().is_empty(): return {}
	var key := scope_key(server, owner)
	if not _scopes.has(key):
		if not create: return {}
		_scopes[key] = {"enabled": false, "item_blooms": false, "stage_pay": false, "wallet": {}, "claims": [], "results": [], "clears": [], "cleared": []}
	return _scopes[key]

## Whether the server said Pollen earning is on for this player.
func enabled(server: String, owner: String) -> bool:
	return bool(_scope(server, owner).get("enabled", false))

## Whether this phone keeps any answer from the server for this player.
func told(server: String, owner: String) -> bool:
	return not _scope(server, owner).is_empty()

func set_enabled(server: String, owner: String, on: bool) -> void:
	var scope := _scope(server, owner, on)
	if scope.is_empty() or bool(scope.enabled) == on: return
	scope.enabled = on
	_save()

## Whether the server said item blooms drop for this player (Help shows their odds then).
func item_blooms(server: String, owner: String) -> bool:
	var scope := _scope(server, owner)
	return not scope.is_empty() and bool(scope.enabled) and bool(scope.get("item_blooms", false))

func set_item_blooms(server: String, owner: String, on: bool) -> void:
	var scope := _scope(server, owner, on)
	if scope.is_empty() or bool(scope.get("item_blooms", false)) == on: return
	scope.item_blooms = on
	_save()

## Whether the server said it counts repeat solo finishes (its capabilities, SOLO_REPEAT_XP): only then does a claim carry a finish id.
func solo_repeat(server: String, owner: String) -> bool:
	var scope := _scope(server, owner)
	return not scope.is_empty() and bool(scope.enabled) and bool(scope.get("solo_repeat", false))

func set_solo_repeat(server: String, owner: String, on: bool) -> void:
	var scope := _scope(server, owner, on)
	if scope.is_empty() or bool(scope.get("solo_repeat", false)) == on: return
	scope.solo_repeat = on
	_save()

# --- The Fishing rod's catches ------------------------------------------------

## The server's `fish_pay` capability; anything else (null) means the catches don't pay.
func note_fish_pay(server: String, owner: String, value: Variant) -> void:
	var rules := FishPay.checked_rules(value)
	var scope := _scope(server, owner, not rules.is_empty())
	if scope.is_empty() or scope.get("fish_pay", {}) == rules: return
	scope["fish_pay"] = rules
	_save()

## What catches sell for (services/fish_pay.gd checked_rules), or {} while they don't pay.
func fish_pay(server: String, owner: String) -> Dictionary:
	var scope := _scope(server, owner)
	return scope.get("fish_pay", {}) if bool(scope.get("enabled", false)) else {}

## What a game's catches have paid (a room's id, or fish_pay.gd solo_game), with a solo finish that still waits to be claimed.
func fish_paid(server: String, owner: String, game: String) -> int:
	var scope := _scope(server, owner)
	var paid := 0
	for entry: Dictionary in scope.get("fish_games", []):
		if entry.game == game: paid = int(entry.paid)
	for waiting: Dictionary in scope.get("clear_fish", {}).values():
		if waiting.claim.game == game: paid += int(waiting.adds)
	return paid

## What today (UTC) still pays, less what waits to be claimed.
func fish_day_left(server: String, owner: String) -> int:
	var scope := _scope(server, owner)
	var last: Dictionary = scope.get("fish_day", {})
	var left := int(last.left) if int(last.get("day", -1)) >= floori(Time.get_unix_time_from_system() / 86400.0) else int(scope.get("fish_pay", {}).get("day", 0))
	for waiting: Dictionary in scope.get("clear_fish", {}).values(): left -= int(waiting.adds)
	return maxi(0, left)

## How many of a room's stages have paid this player, among the results kept.
func stages_paid(server: String, owner: String, room_id: String) -> int:
	return _scope(server, owner).get("results", []).filter(func(entry: Dictionary) -> bool: return entry.room_id == room_id and entry.receipt.get("turn", {}).get("stage", false) == true).size()

## What the catches of a solo finish waiting under `key` add once it is claimed.
func fish_waiting(server: String, owner: String, key: String) -> int:
	return int(_scope(server, owner).get("clear_fish", {}).get(key, {}).get("adds", 0))

## A receipt's catches: the game's pay so far (`game`), and its day's.
static func _note_fish(scope: Dictionary, game: String, receipt: Dictionary) -> void:
	if not receipt.has("fish"): return
	var games: Array = scope.get("fish_games", [])
	var paid := int(receipt.fish.game)
	for entry: Dictionary in games:
		if entry.game == game: paid = maxi(paid, int(entry.paid))
	games = games.filter(func(entry: Dictionary) -> bool: return entry.game != game)
	games.append({"game": game, "paid": paid})
	scope["fish_games"] = games.slice(maxi(0, games.size() - MAX_FISH_GAMES))
	var last: Dictionary = scope.get("fish_day", {})
	if int(receipt.fish.day) > int(last.get("day", -1)): scope["fish_day"] = {"day": int(receipt.fish.day), "left": int(receipt.fish.left)}
	elif int(receipt.fish.day) == int(last.day): scope["fish_day"] = {"day": int(last.day), "left": mini(int(last.left), int(receipt.fish.left))}

## A waiting solo clear's catches read back from the file, or {} when they are not {claim: {game, stages}, adds}.
static func _checked_clear_fish(value: Variant) -> Dictionary:
	if not value is Dictionary or not value.get("claim") is Dictionary or not _count(value.get("adds")): return {}
	var claim: Dictionary = value.claim
	if not claim.get("game") is String or _finish.search(claim.game) == null or not claim.get("stages") is Array or claim.stages.is_empty() or claim.stages.any(func(stage: Variant) -> bool: return not stage is String): return {}
	return {"claim": {"game": claim.game, "stages": claim.stages.duplicate()}, "adds": Typed.as_int(value.adds)}

## Whether the server pays per completed stage (see `stage_pay` above).
func stage_pay(server: String, owner: String) -> bool:
	return bool(_scope(server, owner).get("stage_pay", false))

## What a turn reply's `pollen` says about stage pay: a stage's receipt or the
## {stage_pay: true} answer turns it on, a turn's own receipt (a server that pays
## per turn) turns it off, and anything else leaves it.
func note_stage_pay(server: String, owner: String, pollen: Variant) -> void:
	if not pollen is Dictionary: return
	var on: Variant = null
	if Typed.equal(pollen.get("stage_pay"), true): on = true
	elif pollen.get("turn") is Dictionary: on = Typed.equal(pollen.turn.get("stage"), true)
	var scope := _scope(server, owner, on == true)
	if on == null or scope.is_empty() or bool(scope.get("stage_pay", false)) == on: return
	scope.stage_pay = on
	_save()

## The newest stage pay result kept for a room, as the receipt
## pollen_result_line.gd once takes ({room_id, recording_hash}), or {}: the stage
## cleared card's line, whichever member played the closing turn (once shows it
## once, and again only on a redraw of the same screen).
func stage_result(server: String, owner: String, room_id: String) -> Dictionary:
	var scope := _scope(server, owner)
	if scope.is_empty(): return {}
	for index in range(scope.results.size() - 1, -1, -1):
		var entry: Dictionary = scope.results[index]
		if entry.room_id == room_id and (entry.receipt as Dictionary).get("turn", {}).get("stage", false) == true:
			return {"room_id": room_id, "recording_hash": entry.recording_hash}
	return {}

## A room read's stage receipts (backend wallet.ts stageReceipts, by the closing
## turn's hash): each one not kept yet is kept as that turn's result, so the
## member who did not play the closing turn gets the stage's line. Its presence
## says the server pays per stage. `closing` is the hash of the turn that closed
## the room's latest stage ("" when unknown): when no receipt for it came, it
## waits as a claim (a partner credit that did not land), dropped again as soon
## as a later read or claim brings its receipt.
func note_stages(server: String, owner: String, room_id: String, pollen: Variant, closing: String = "") -> void:
	if not pollen is Dictionary or not pollen.get("stages") is Dictionary or not valid_room(room_id): return
	var scope := _scope(server, owner, true)
	if scope.is_empty(): return
	if not bool(scope.get("stage_pay", false)):
		scope.stage_pay = true
		_save()
	# The server lists them newest first; kept oldest first, so the newest stays the newest result.
	var hashes: Array = pollen.stages.keys()
	hashes.reverse()
	for recording_hash: Variant in hashes:
		if recording_hash is String and valid_hash(recording_hash) and result_for(server, owner, room_id, recording_hash).is_empty():
			note_receipt(server, owner, room_id, recording_hash, pollen.stages[recording_hash])
	if valid_hash(closing) and result_for(server, owner, room_id, closing).is_empty(): queue_claim(server, owner, room_id, closing)

## The last confirmed wallet ({} until the server has said).
func wallet(server: String, owner: String) -> Dictionary:
	var scope := _scope(server, owner)
	return (scope.wallet as Dictionary).duplicate() if not scope.is_empty() else {}

func note_wallet(server: String, owner: String, value: Variant) -> bool:
	var kept := checked_wallet(value)
	var scope := _scope(server, owner, not kept.is_empty())
	if kept.is_empty() or scope.is_empty(): return false
	if scope.wallet != kept:
		scope.wallet = kept
		_save()
	return true

## A balance the server confirmed after a spend (services/wardrobe_client.gd).
## Earned and bank are only ever taken from a wallet answer.
func note_balance(server: String, owner: String, balance: Variant) -> bool:
	var scope := _scope(server, owner)
	if scope.is_empty() or (scope.wallet as Dictionary).is_empty() or not _balance(balance): return false
	if int(scope.wallet.balance) != Typed.as_int(balance):
		scope.wallet.balance = Typed.as_int(balance)
		_save()
	return true

## A confirmed receipt for one turn: kept for its results line, its claim goes,
## and the balance follows it.
func note_receipt(server: String, owner: String, room_id: String, recording_hash: String, value: Variant) -> bool:
	var kept := checked_receipt(value)
	var scope := _scope(server, owner, not kept.is_empty())
	if kept.is_empty() or scope.is_empty() or not valid_room(room_id) or not valid_hash(recording_hash): return false
	_drop_claim(scope, room_id, recording_hash)
	_keep_result(scope, room_id, recording_hash, kept)
	_note_fish(scope, room_id, kept)
	# The receipt's balance is the server's newest; earned and bank are only ever
	# taken from a wallet answer, so a phone that has none asks for one.
	if not (scope.wallet as Dictionary).is_empty(): scope.wallet.balance = kept.balance
	_save()
	# Its Fruits, achievements paid and Sunshine turns left go to the Fruit store.
	_fruits().note_receipt(server, owner, kept)
	PlayerLevel.shared().note_receipt(server, owner, kept)
	result_noted.emit(server, owner, room_id, recording_hash)
	# An item bloom's item is owned now: the wardrobe shows it without asking again.
	if kept.has("item_bloom") and kept.item_bloom.has("item_id"): item_dropped.emit(server, owner, str(kept.item_bloom.item_id))
	return true

## The kept receipt for one of this player's turns, or {}.
func result_for(server: String, owner: String, room_id: String, recording_hash: String) -> Dictionary:
	var scope := _scope(server, owner)
	if scope.is_empty(): return {}
	for entry: Dictionary in scope.results:
		if entry.room_id == room_id and entry.recording_hash == recording_hash: return (entry.receipt as Dictionary).duplicate(true)
	return {}

## Whether the line for one of this player's turns was shown already.
func result_shown(server: String, owner: String, room_id: String, recording_hash: String) -> bool:
	return _result_shown(_scope(server, owner), room_id, recording_hash)

## The line for one of this player's turns was shown: it is never shown again.
func mark_shown(server: String, owner: String, room_id: String, recording_hash: String) -> void:
	var scope := _scope(server, owner)
	if scope.is_empty(): return
	for entry: Dictionary in scope.results:
		if entry.room_id == room_id and entry.recording_hash == recording_hash and not entry.shown:
			entry.shown = true
			_save()
			return

## Keeps one result, newest last. The same credit noted again (a retried reply, a
## settled claim) keeps whether its line was shown.
static func _keep_result(scope: Dictionary, room_id: String, recording_hash: String, kept: Dictionary) -> void:
	var shown := _result_shown(scope, room_id, recording_hash)
	var results: Array = scope.results.filter(func(entry: Dictionary) -> bool: return entry.recording_hash != recording_hash or entry.room_id != room_id)
	results.append({"room_id": room_id, "recording_hash": recording_hash, "receipt": kept, "shown": shown})
	scope.results = results.slice(maxi(0, results.size() - MAX_RESULTS))

static func _result_shown(scope: Dictionary, room_id: String, recording_hash: String) -> bool:
	for entry: Dictionary in scope.get("results", []):
		if entry.room_id == room_id and entry.recording_hash == recording_hash: return bool(entry.shown)
	return false

## An accepted turn whose credit did not come back confirmed: kept to claim. The
## claim stays queued in memory when the save fails (unsaved() says so) and is
## written again by the next save or claims() pass.
## `now_ms` is this phone's clock, used only to let old claims go.
func queue_claim(server: String, owner: String, room_id: String, recording_hash: String, now_ms: int = -1) -> bool:
	var scope := _scope(server, owner, true)
	if scope.is_empty() or not valid_room(room_id) or not valid_hash(recording_hash): return false
	if not result_for(server, owner, room_id, recording_hash).is_empty(): return false
	var now := now_ms if now_ms >= 0 else int(Time.get_unix_time_from_system() * 1000.0)
	var claims: Array = scope.claims.filter(func(entry: Dictionary) -> bool: return entry.room_id != room_id or entry.recording_hash != recording_hash)
	claims.append({"room_id": room_id, "recording_hash": recording_hash, "at": now})
	scope.claims = _fresh(claims, now)
	_save()
	return true

## Up to `limit` claims to send, oldest first, as the claims route takes them.
func claims(server: String, owner: String, limit: int = MAX_CLAIMS, now_ms: int = -1) -> Array:
	var scope := _scope(server, owner)
	if scope.is_empty(): return []
	# A claim queued while the disk refused the save is written as soon as a save works again.
	retry_save()
	var now := now_ms if now_ms >= 0 else int(Time.get_unix_time_from_system() * 1000.0)
	var kept := _fresh(scope.claims, now)
	if kept.size() != scope.claims.size():
		scope.claims = kept
		_save()
	return kept.slice(0, limit).map(func(entry: Dictionary) -> Dictionary: return {"room_id": entry.room_id, "recording_hash": entry.recording_hash})

## The server's answer to one claim: credited keeps the receipt, refused lets
## the claim go for good, anything else keeps it for the next send, behind the
## others, so one the server cannot pay yet never holds up newer ones.
func settle_claim(server: String, owner: String, room_id: String, recording_hash: String, answer: Variant) -> void:
	var scope := _scope(server, owner)
	if scope.is_empty() or not answer is Dictionary: return
	if answer.get("status") == "credited" and note_receipt(server, owner, room_id, recording_hash, answer.get("receipt")): return
	if answer.get("status") == "refused" or answer.get("status") == "credited":
		_drop_claim(scope, room_id, recording_hash)
	else:
		var waiting: Array = scope.claims.filter(func(entry: Dictionary) -> bool: return entry.room_id == room_id and entry.recording_hash == recording_hash)
		_drop_claim(scope, room_id, recording_hash)
		scope.claims.append_array(waiting)
	_save()

# --- First clears ------------------------------------------------------------

## A first clear's key: "room:<room_id>" (finished together), "level:<level_id>" (finished solo, found at launch) or
## "solo:<level_id>:<finish id>" (a solo finish just made: the server tells a first clear from a repeat, once per finish id).
static func valid_clear(key: Variant) -> bool:
	if not key is String: return false
	if key.begins_with("room:"): return valid_room(key.substr(5))
	if key.begins_with("solo:"): return solo_key_parts(key).size() == 2
	return key.begins_with("level:") and _level.search(key.substr(6)) != null

## "solo:<level>:<finish>" as [level, finish], or [] when the key is not one. A finish id is 16 hex characters (the server's rule).
static func solo_key_parts(key: String) -> Array:
	var parts := key.substr(5).split(":")
	if parts.size() != 2 or _level.search(parts[0]) == null or _finish.search(parts[1]) == null: return []
	return [parts[0], parts[1]]

## Whether a solo finish of `level` waits to be claimed (its launch-time first-clear claim is not queued beside it).
func solo_waiting(server: String, owner: String, level: String) -> bool:
	for key: String in _scope(server, owner).get("clears", []):
		if key.begins_with("solo:") and solo_key_parts(key).front() == level: return true
	return false

## Whether any claim for a solo finish of `level` waits to be sent (a finish id's or the chapter's own).
func clear_waiting(server: String, owner: String, level: String) -> bool:
	return solo_waiting(server, owner, level) or ("level:" + level) in _scope(server, owner).get("clears", [])

## Whether the one claim waiting for `level` is its first clear: none settled yet, and no earlier finish ahead of it.
func first_clear_waiting(server: String, owner: String, level: String) -> bool:
	if cleared(server, owner, "level:" + level): return false
	return _scope(server, owner).get("clears", []).filter(func(key: String) -> bool: return key == "level:" + level or key.begins_with("solo:%s:" % level)).size() == 1

## Queues a first clear to claim, unless it waits already or the server settled it. `fish`: a solo finish's catches
## (fish_pay.gd solo_claim), sold with it.
func queue_clear(server: String, owner: String, key: String, fish: Dictionary = {}) -> bool:
	if not valid_clear(key): return false
	var scope := _scope(server, owner, true)
	if scope.is_empty() or key in scope.cleared or key in scope.clears: return false
	if not fish.is_empty() and not fish_pay(server, owner).is_empty():
		var adds := mini(fish_day_left(server, owner), maxi(0, FishPay.claim_worth(fish, fish_pay(server, owner)) - fish_paid(server, owner, fish.game)))
		scope.get_or_add("clear_fish", {})[key] = {"claim": fish, "adds": adds}
	scope.clears.append(key)
	scope.clears = scope.clears.slice(maxi(0, scope.clears.size() - MAX_CLEARS))
	_drop_loose_fish(scope)
	_save()
	return true

## Catches kept for a clear that no longer waits go with it.
static func _drop_loose_fish(scope: Dictionary) -> void:
	for key: String in scope.get("clear_fish", {}).keys():
		if not key in scope.clears: scope.clear_fish.erase(key)

## A first clear this player's own turn claim already carries (the turn that finished the
## chapter pays its clears with it): never sent as a clear claim of its own.
func mark_cleared(server: String, owner: String, key: String) -> void:
	if not valid_clear(key): return
	var scope := _scope(server, owner, true)
	if scope.is_empty() or key in scope.cleared: return
	scope.clears.erase(key)
	_remember_cleared(scope, key)
	_save()

## Up to `limit` waiting first clears, as {key, claim} with the claim as the route takes it.
func clear_claims(server: String, owner: String, limit: int = MAX_CLEARS) -> Array:
	var scope := _scope(server, owner)
	if scope.is_empty(): return []
	var sendable: Array = scope.clears.filter(func(key: String) -> bool: return not _unknown.has(scope_key(server, owner) + "|" + key))
	return sendable.slice(0, limit).map(func(key: String) -> Dictionary:
		if key.begins_with("solo:"):
			var parts := solo_key_parts(key)
			var claim := {"level_id": parts[0], "finish": parts[1]}
			# Only a server that says catches pay knows the field.
			if scope.get("clear_fish", {}).has(key) and not fish_pay(server, owner).is_empty(): claim["fish"] = scope.clear_fish[key].claim
			return {"key": key, "claim": claim}
		return {"key": key, "claim": {"room_id": key.substr(5)} if key.begins_with("room:") else {"level_id": key.substr(6)}})

## The server's answer to one first clear: credited or refused settles it for good (a refusal
## is final: no facts for the room, or no Full Journey for a paid one); anything else keeps
## it for the next send, behind the others. A server that does not know a solo claim's level
## (unsupported_chapter: the app reached the phone before the deploy) settles nothing: see _unknown.
func settle_clear(server: String, owner: String, key: String, answer: Variant) -> void:
	var scope := _scope(server, owner)
	if scope.is_empty() or not answer is Dictionary or not key in scope.clears: return
	if answer.get("status") == "refused" and answer.get("code") == "unsupported_chapter" and not key.begins_with("room:"):
		_unknown[scope_key(server, owner) + "|" + key] = true
		return
	scope.clears.erase(key)
	var sold: Dictionary = scope.get("clear_fish", {}).get(key, {})
	var room := ""
	var solo := ""
	if answer.get("status") in ["credited", "refused"]:
		# A solo finish settles its chapter's first clear for good ("level:"); the finish id itself is never claimed twice (the server counts it once).
		var parts := solo_key_parts(key) if key.begins_with("solo:") else []
		var level_key: String = "level:" + str(parts[0]) if not parts.is_empty() else key
		if not level_key in scope.cleared: _remember_cleared(scope, level_key)
		var receipt := checked_receipt(answer.get("receipt"))
		_drop_loose_fish(scope)
		if not sold.is_empty(): _note_fish(scope, sold.claim.game, receipt)
		if not receipt.is_empty() and not (scope.wallet as Dictionary).is_empty(): scope.wallet.balance = receipt.balance
		# A first clear may pay an achievement (its first chapter together): the Fruit store keeps it.
		if not receipt.is_empty():
			_fruits().note_receipt(server, owner, receipt)
			PlayerLevel.shared().note_receipt(server, owner, receipt)
		# A room's first clear, for its end card: what this claim paid, or else what the
		# room's finish paid already (a server from before `paid_clears` says nothing).
		var lines: Array = receipt.get("clears", []) if not receipt.get("clears", []).is_empty() else receipt.get("paid_clears", [])
		if key.begins_with("room:") and not lines.is_empty():
			room = key.substr(5)
			var earned: int = lines.reduce(func(sum: int, line: Dictionary) -> int: return sum + int(line.total), 0)
			var line := {"earned": earned, "balance": receipt.balance, "clears": lines}
			# Achievements this claim paid show on the room's end card with its first clear.
			if receipt.has("fruits"): line["fruits"] = receipt.fruits
			# The XP the clear gave (the friend of the player whose turn finished the room has it only here).
			if receipt.has("xp"): line["xp"] = receipt.xp
			_keep_result(scope, room, ROOM_CLEAR, line)
		# A solo finish's XP (a first clear, or a repeat with its note), for the solo end card: kept under its finish id, else under the chapter.
		# A repeat's Pollen (SOLO_REPEAT_XP: 10 a stage, 30 a day) shows in the card's Pollen row; a first clear's Pollen is not shown on the solo card.
		# The catches it sold show beside either.
		if (key.begins_with("level:") or not parts.is_empty()) and (receipt.has("xp") or receipt.has("fish")):
			solo = SOLO_CLEAR + (str(parts[1]) if not parts.is_empty() else key.substr(6))
			var line := {"earned": int(receipt.earned) if not parts.is_empty() and lines.is_empty() else int(receipt.get("fish", {}).get("earned", 0)), "balance": receipt.balance, "clears": []}
			for part: String in ["xp", "fish"]:
				if receipt.has(part): line[part] = receipt[part]
			_keep_result(scope, SOLO_ROOM, solo, line)
	else:
		scope.clears.append(key)
	_save()
	if not room.is_empty(): result_noted.emit(server, owner, room, ROOM_CLEAR)
	if not solo.is_empty(): result_noted.emit(server, owner, SOLO_ROOM, solo)

## Whether a first clear is settled (tests and the client's queueing).
func cleared(server: String, owner: String, key: String) -> bool:
	return key in _scope(server, owner).get("cleared", [])

func _remember_cleared(scope: Dictionary, key: String) -> void:
	scope.cleared.append(key)
	scope.cleared = scope.cleared.slice(maxi(0, scope.cleared.size() - MAX_CLEARED))

func _drop_claim(scope: Dictionary, room_id: String, recording_hash: String) -> void:
	scope.claims = scope.claims.filter(func(entry: Dictionary) -> bool: return entry.room_id != room_id or entry.recording_hash != recording_hash)

static func _fresh(claims: Array, now: int) -> Array:
	var oldest := now - CLAIM_DAYS * 86400000
	var kept := claims.filter(func(entry: Dictionary) -> bool: return int(entry.at) >= oldest and int(entry.at) <= now + 86400000)
	return kept.slice(maxi(0, kept.size() - MAX_CLAIMS))

## Forgets everything kept for a player on every server (account deletion).
## False when the file, or a damaged copy of it kept aside, could not be changed (services/deleted_identity_stores.gd tries again).
func clear_owner(owner: String) -> bool:
	for key: String in _scopes.keys():
		if key.get_slice("|", 1) == owner: _scopes.erase(key)
	# Written even when nothing changed: a damaged file read as empty, and the
	# copy of it kept aside (AtomicFile.read_json), hold every player's wallet here.
	var saved := _save()
	return AtomicFile.remove_unreadable(path) and saved

# --- File ------------------------------------------------------------------

func _load() -> void:
	_scopes = {}
	var parsed: Variant = AtomicFile.read_json(path, func(value: Variant) -> bool:
		return value is Dictionary and Typed.equal(value.get("schema_version"), VERSION) and value.get("scopes") is Dictionary)
	if not parsed is Dictionary or not parsed.get("scopes") is Dictionary: return
	for key: Variant in parsed.scopes:
		var value: Variant = parsed.scopes[key]
		if not key is String or not key.contains("|") or not value is Dictionary: continue
		var scope := {"enabled": Typed.equal(value.get("enabled"), true), "item_blooms": Typed.equal(value.get("item_blooms"), true), "stage_pay": Typed.equal(value.get("stage_pay"), true), "solo_repeat": Typed.equal(value.get("solo_repeat"), true), "wallet": {}, "claims": [], "results": [], "clears": [], "cleared": []}
		for list: String in ["clears", "cleared"]:
			if value.get(list) is Array:
				for entry: Variant in value[list]:
					if valid_clear(entry) and not entry in scope[list]: scope[list].append(entry)
		scope.clears = scope.clears.slice(maxi(0, scope.clears.size() - MAX_CLEARS))
		scope.cleared = scope.cleared.slice(maxi(0, scope.cleared.size() - MAX_CLEARED))
		scope["fish_pay"] = FishPay.checked_rules(value.get("fish_pay"))
		var last: Dictionary = Typed.as_dict(value.get("fish_day"))
		if _count(last.get("day")) and _count(last.get("left")): scope["fish_day"] = {"day": Typed.as_int(last.day), "left": Typed.as_int(last.left)}
		if value.get("fish_games") is Array:
			scope["fish_games"] = value.fish_games.filter(func(entry: Variant) -> bool: return entry is Dictionary and entry.get("game") is String and _count(entry.get("paid"))).map(func(entry: Dictionary) -> Dictionary: return {"game": entry.game, "paid": Typed.as_int(entry.paid)})
		scope["clear_fish"] = {}
		for clear: String in scope.clears:
			var fish := _checked_clear_fish(Typed.as_dict(value.get("clear_fish")).get(clear))
			if not fish.is_empty(): scope.clear_fish[clear] = fish
		var kept_wallet: Variant = value.get("wallet")
		if kept_wallet is Dictionary and not kept_wallet.is_empty(): scope.wallet = checked_wallet(kept_wallet.merged({"schema_version": 1}))
		if value.get("claims") is Array:
			for entry: Variant in value.claims:
				if entry is Dictionary and valid_room(entry.get("room_id")) and valid_hash(entry.get("recording_hash")) and _count(entry.get("at")):
					scope.claims.append({"room_id": entry.room_id, "recording_hash": entry.recording_hash, "at": Typed.as_int(entry.at)})
			scope.claims = scope.claims.slice(maxi(0, scope.claims.size() - MAX_CLAIMS))
		if value.get("results") is Array:
			for entry: Variant in value.results:
				if not entry is Dictionary or not valid_room(entry.get("room_id")) or not (valid_hash(entry.get("recording_hash")) or entry.get("recording_hash") == ROOM_CLEAR or str(entry.get("recording_hash", "")).begins_with(SOLO_CLEAR)): continue
				var receipt := checked_receipt(Typed.as_dict(entry.get("receipt")).merged({"schema_version": 1}))
				if not receipt.is_empty(): scope.results.append({"room_id": entry.room_id, "recording_hash": entry.recording_hash, "receipt": receipt, "shown": entry.get("shown") != false})
			scope.results = scope.results.slice(maxi(0, scope.results.size() - MAX_RESULTS))
		_scopes[key] = scope

func _save() -> bool:
	_unsaved = not AtomicFile.write_text(path, JSON.stringify({"schema_version": VERSION, "scopes": _scopes}))
	return not _unsaved

## True while the last save failed: what is in memory (a claim, a receipt) is the
## only copy and the next save writes it whole.
func unsaved() -> bool:
	return _unsaved

## Writes again when the last save failed. True when nothing is left unsaved.
func retry_save() -> bool:
	return not _unsaved or _save()
