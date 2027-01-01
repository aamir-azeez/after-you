extends RefCounted
## Sends this player's waiting Pollen claims (POST /v1/pollen/turn-claims), its
## waiting first clears (POST /v1/pollen/clear-claims: rooms seen finished
## together, and chapters finished solo as the Home keepsake marks show), and
## reads the wallet (GET /v1/pollen) when this phone has none, or its wardrobe
## needs it (services/wardrobe.gd needs_read), recording each answer in
## PollenWallet. One request at a time: a flush asked for while one
## runs goes once that one returns. Main flushes at launch (once the server's
## capabilities are read) and on every resume. Nothing is sent while the server
## has not said Pollen earning is on.
## While the monthly grant is on, a phone that has Full Journey also reads the
## wallet at most every GRANT_READ_MS: the server pays an instalment that is due
## inside that read (services/pollen_grant.gd keeps what it says). That read says
## so in FULL_JOURNEY_HEADER, and the read right after a Full Journey purchase or
## restore says "bought", so a subscriber the server has not seen yet is paid at
## once (backend/src/pollen/routes.ts grantHint; the server bounds each).
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenGrant = preload("res://services/pollen_grant.gd")
const WalletReply = preload("res://services/wallet_reply.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const DuelEnergy = preload("res://services/duel_energy.gd")
const AbilityState = preload("res://services/ability_state.gd")
const PlayerLevel = preload("res://services/player_level.gd")
const Typed = preload("res://services/typed_values.gd")
const SoloTally = preload("res://services/solo_tally.gd")
const Presence = preload("res://services/friend_presence.gd")
const CLAIMS_PATH := "/v1/pollen/turn-claims"
const CLEARS_PATH := "/v1/pollen/clear-claims"
const WALLET_PATH := "/v1/pollen"
const HISTORY_PATH := "/v1/pollen/history"
const PollenHistory = preload("res://services/pollen_history.gd")
## Claims per request: the server's MAX_CLAIMS_PER_REQUEST.
const PER_REQUEST := 4
## Requests one flush may make, so a server that keeps answering "retry" costs
## a few requests, not a loop.
const MAX_REQUESTS := 4
## How often a Full Journey phone reads the wallet for the monthly grant (memory
## only, so each launch reads once). A free player's phone never reads for it.
const GRANT_READ_MS := 6 * 3600 * 1000
## The wallet read's word on Full Journey: "1" while this phone has it, "bought"
## on the read right after a purchase or restore. It only lets the server look.
const FULL_JOURNEY_HEADER := "X-AfterYou-Full-Journey"
## Answered "bought" reads one purchase may make while the store has not listed
## it yet, each at least BOUGHT_RETRY_MS after the last (the server looks again
## after ten minutes: backend/src/pollen/grant.ts BOUGHT_GAP_MS).
const BOUGHT_TRIES := 3
const BOUGHT_RETRY_MS := 11 * 60 * 1000

## A flush finished; the wallet or a result may have changed.
signal settled

## Bundle purchases still to claim (services/bundle_claims.gd); Main sets it.
var bundle_claims: RefCounted

var wallet: RefCounted
## The wardrobe kept from the same wallet read while the shop is on (services/wardrobe.gd).
var wardrobe: RefCounted
## The monthly grant kept from the same wallet read while it is on (services/pollen_grant.gd).
var grant: RefCounted
## The Fruits kept from the same wallet read while they are on (services/fruit_wallet.gd).
var fruits: RefCounted
## The duel energy meter kept from the same wallet read while it is on (services/duel_energy.gd).
var energy: RefCounted
## The abilities kept from the same reads (services/ability_state.gd).
var abilities: RefCounted
## The player level kept from the same reads (services/player_level.gd).
var levels: RefCounted
## () -> bool: whether this phone holds Full Journey (Main's cached entitlement).
var subscribed: Callable
## () -> bool: a Full Journey purchase or restore is under way (Main: store_flow.store_action_pending).
## The grant's own reads wait for it: the store reports Full Journey (and the app
## resumes from the store's sheet) before the purchase's answer, and a plain read
## sent then would spend the server's look before the "bought" read could use it.
var purchasing: Callable
## Scope key -> Time.get_ticks_msec() of the last wallet read made for the grant.
var _grant_read_at: Dictionary = {}
## Scope key -> {left, at}: a Full Journey purchase or restore waits for a wallet
## read that shows its monthly Pollen: `left` answered tries, none before `at`
## (Time.get_ticks_msec()). Memory only.
var _bought: Dictionary = {}
var _api: Node
## () -> {server, owner} of the signed-in player, or {}.
var _scope: Callable
var _transport: Callable
## () -> Array of level ids this player finished solo (Main: HomeKeepsakes.solo_finished_levels).
var solo_levels: Callable
## This phone's solo play count; it rides on the clear-claims request (services/solo_tally.gd).
var solo_tally: RefCounted = null
var _sending := false
var _again := false
## Time.get_ticks_msec() until which a 429 on a claim route holds the queue (0: not held). Memory only; the claims stay queued.
var _held_until := 0
## The server's claim routes allow about 5 a minute per player: after a 429 wait its Retry-After, at least this long.
const RATE_LIMIT_WAIT_MS := 60 * 1000

## transport(method, path, body) -> response, for tests; else the API's queue.
func _init(api: Node, scope_source: Callable, transport: Callable = Callable(), store: RefCounted = null) -> void:
	_api = api
	_scope = scope_source
	_transport = transport
	wallet = store if store != null else PollenWallet.shared()
	wardrobe = Wardrobe.shared()
	grant = PollenGrant.shared()
	fruits = FruitWallet.shared()
	energy = DuelEnergy.shared()
	abilities = AbilityState.shared()
	levels = PlayerLevel.shared()
	solo_tally = SoloTally.shared()

## {server, owner} while the server has said Pollen earning is on, else {}.
func scope() -> Dictionary:
	var value: Variant = _scope.call() if _scope.is_valid() else null
	if not value is Dictionary or value.is_empty() or not Presence.valid_id(value.get("owner")): return {}
	return value if wallet.enabled(str(value.server), str(value.owner)) else {}

func sending() -> bool:
	return _sending

## Sends what waits. Safe to call at any time: it returns at once and works in
## the background, one request after another.
func flush() -> void:
	# A bundle purchase whose claim got no answer goes again (services/bundle_claims.gd).
	if bundle_claims != null: bundle_claims.flush()
	if _sending:
		_again = true
		return
	if Time.get_ticks_msec() < _held_until: return
	_run()

## A claim request answered 429 holds the queue for the server's wait: nothing is dropped, the claims go again at a later flush.
func _note_rate_limit(answer: Dictionary) -> void:
	if int(answer.get("status", 0)) == 429: _held_until = Time.get_ticks_msec() + maxi(RATE_LIMIT_WAIT_MS, int(answer.get("retry_after_ms", 0)))

func _run() -> void:
	_sending = true
	var requests := 0
	var isolating := false
	while requests < MAX_REQUESTS:
		_again = false
		var context := scope()
		if context.is_empty(): break
		var batch: Array = wallet.claims(context.server, context.owner, PER_REQUEST)
		if not batch.is_empty():
			requests += 1
			var response: Dictionary = await _request(HTTPClient.METHOD_POST, CLAIMS_PATH, {"schema_version": 1, "claims": batch})
			_note_rate_limit(response)
			if scope() != context or not _settle_claims(context, batch, response): break
			continue
		_queue_solo(context)
		var clears: Array = wallet.clear_claims(context.server, context.owner, 1 if isolating else PER_REQUEST)
		# The solo tally goes with a clear claim that goes anyway, or alone when it is due (services/solo_tally.gd).
		var tally: Dictionary = solo_tally.take(int(Time.get_unix_time_from_system()), not clears.is_empty(), func(level: String) -> bool: return not wallet.cleared(context.server, context.owner, "level:" + level))
		if not clears.is_empty() or not tally.is_empty():
			requests += 1
			var body := {"schema_version": 1, "claims": clears.map(func(entry: Dictionary) -> Dictionary: return entry.claim)}
			if not tally.is_empty(): body["tally"] = tally
			var answer: Dictionary = await _request(HTTPClient.METHOD_POST, CLEARS_PATH, body)
			_note_rate_limit(answer)
			if scope() != context: break
			# A 400 names no claim: resend one at a time, and a single claim the server rejects is dropped (settled as refused) so it never blocks the queue behind it.
			if answer.get("status") == 400 and not clears.is_empty():
				if clears.size() > 1: isolating = true
				else:
					push_warning("pollen: clear claim dropped after a 400: " + str(clears[0].key))
					wallet.settle_clear(context.server, context.owner, clears[0].key, {"status": "refused"})
				continue
			var counted: Variant = Typed.as_dict(answer.get("data")).get("tally")
			if not tally.is_empty() and answer.get("ok", false) and counted is Dictionary: solo_tally.confirm(counted.get("seq"), int(Time.get_unix_time_from_system()))
			if clears.is_empty():
				if not answer.get("ok", false) or counted == null: break
				continue
			if not _settle_clears(context, clears, answer): break
			continue
		# A phone with no wallet (a new install, or a file that could not be read) asks for it,
		# and so does one whose wardrobe is missing or older than the server's offered items
		# (services/wardrobe.gd needs_read), or whose Fruits are on with none kept
		# (services/fruit_wallet.gd needs_read), or whose duel energy is on with none kept or
		# a stale one (services/duel_energy.gd needs_read): the same read carries them all.
		if wallet.wallet(context.server, context.owner).is_empty() or _wardrobe_stale(context) or _fruits_stale(context) or _energy_stale(context) or _grant_due(context) or _bought_waiting(context):
			requests += 1
			var bought := _bought_waiting(context)
			var read: Dictionary = await _request(HTTPClient.METHOD_GET, WALLET_PATH, {}, grant_headers(context))
			if scope() != context or not read.get("ok", false): break
			# Every store the read feeds keeps its part (services/wallet_reply.gd); a wallet part that cannot be kept stops the flush.
			if not WalletReply.note(context.server, context.owner, read.get("data"), wallet, wardrobe, grant, fruits, energy, abilities, levels).wallet: break
			# Only an answered read counts for the grant: an offline launch tries again on the next flush.
			var key := PollenWallet.scope_key(context.server, context.owner)
			if _grant_wanted(context): _grant_read_at[key] = Time.get_ticks_msec()
			if bought: _note_bought_read(key, read.get("data"))
		if not _again: break
	_sending = false
	settled.emit()

## A Full Journey phone while the grant is on.
func _grant_wanted(context: Dictionary) -> bool:
	return grant != null and grant.enabled(context.server, context.owner) and subscribed.is_valid() and bool(subscribed.call()) and not (purchasing.is_valid() and bool(purchasing.call()))

## The grant wants a wallet read: none yet this launch, or the last one is GRANT_READ_MS old.
func _grant_due(context: Dictionary) -> bool:
	if not _grant_wanted(context): return false
	var key := PollenWallet.scope_key(context.server, context.owner)
	return not _grant_read_at.has(key) or Time.get_ticks_msec() - int(_grant_read_at[key]) >= GRANT_READ_MS

## A Full Journey purchase or restore just went through: the next flush reads the
## wallet saying "bought", so its first monthly Pollen comes with that read.
func note_full_journey_bought() -> void:
	var context := scope()
	if context.is_empty(): return
	_bought[PollenWallet.scope_key(context.server, context.owner)] = {"left": BOUGHT_TRIES, "at": 0}
	flush()

## A friend code came back to this phone and its store purchases were read again: the wallet is
## read (saying "bought" when Full Journey came with it), then one bundle claim pays any Pollen or
## Fruit pack the store moved to it (services/bundle_claims.gd claim_once; the wallet read first
## says whether packs sell to this player).
func after_restore(full_journey: bool) -> void:
	if full_journey: note_full_journey_bought()
	else: flush()
	if _sending: await settled
	if bundle_claims != null: await bundle_claims.claim_once()

## Saved before the restore's own mark goes, so an app kill or a dropped claim is retried
## (services/bundle_claims.gd owe).
func owe_bundle_claim() -> void:
	if bundle_claims != null: bundle_claims.owe()

func _bought_waiting(context: Dictionary) -> bool:
	if grant == null or not grant.enabled(context.server, context.owner): return false
	var waiting: Variant = _bought.get(PollenWallet.scope_key(context.server, context.owner))
	return waiting is Dictionary and Time.get_ticks_msec() >= int(waiting.at)

## A "bought" read was answered: done once it shows a monthly Pollen paid, else
## tried again later (RevenueCat may list a new purchase a little late), at most BOUGHT_TRIES times.
func _note_bought_read(key: String, data: Variant) -> void:
	var waiting: Variant = _bought.get(key)
	if not waiting is Dictionary: return
	var kept: Dictionary = PollenGrant.checked_grant(data.get("grant") if data is Dictionary else null)
	var paid: bool = kept.has("latest")
	if paid or int(waiting.left) <= 1: _bought.erase(key)
	else: _bought[key] = {"left": int(waiting.left) - 1, "at": Time.get_ticks_msec() + BOUGHT_RETRY_MS}

## The wallet read's Full Journey header, or none while the grant is off or this phone has no word to give.
func grant_headers(context: Dictionary) -> PackedStringArray:
	if _bought_waiting(context): return PackedStringArray([FULL_JOURNEY_HEADER + ": bought"])
	if _grant_wanted(context): return PackedStringArray([FULL_JOURNEY_HEADER + ": 1"])
	return PackedStringArray()

func _wardrobe_stale(context: Dictionary) -> bool:
	return wardrobe != null and wardrobe.needs_read(context.server, context.owner)

## Fruits are on and no Fruits part is kept yet (a phone that read the wallet before FRUITS went on).
func _fruits_stale(context: Dictionary) -> bool:
	return fruits != null and fruits.needs_read(context.server, context.owner)

## Duel energy is on and its meter is missing or stale (services/duel_energy.gd needs_read).
func _energy_stale(context: Dictionary) -> bool:
	return energy != null and energy.needs_read(context.server, context.owner)

## Records each claim's answer; false when the request itself failed (sent again later).
func _settle_claims(context: Dictionary, batch: Array, response: Dictionary) -> bool:
	var data: Variant = response.get("data")
	if not response.get("ok", false) or not data is Dictionary or not data.get("results") is Array or data.results.size() != batch.size(): return false
	var progressed := false
	for index in range(batch.size()):
		var answer: Variant = data.results[index]
		if not answer is Dictionary or answer.get("room_id") != batch[index].room_id or answer.get("recording_hash") != batch[index].recording_hash: continue
		wallet.settle_claim(context.server, context.owner, batch[index].room_id, batch[index].recording_hash, answer)
		progressed = progressed or answer.get("status") in ["credited", "refused"]
	return progressed

## A chapter just finished solo (relay_preview.gd): it is claimed now, so the end card gets its XP without waiting
## for the next launch or resume. `finish` is the run's id (16 hex characters, made once per finish): the server pays a
## first clear in full and a repeat less, once per id (SOLO_REPEAT_XP). With no id (a card reopened) only a first clear
## not settled or waiting is queued, as at launch. Returns the run id the end card reads the XP under: the finish id when
## the claim carries it, "" when it goes as the chapter's first clear (its result is kept under the chapter, pollen_wallet.gd
## settle_clear), and the finish id again when nothing pays (a repeat the server does not count), so no old row shows.
## `fish`: the run's catches (fish_pay.gd solo_claim), sold with a claim that carries the finish id.
func note_solo_clear(level: String, finish: String = "", fish: Dictionary = {}) -> String:
	var context := scope()
	if context.is_empty(): return finish
	# A finish id goes only when the server said it counts them; an older server rejects the unknown field.
	var counted: bool = not finish.is_empty() and wallet.solo_repeat(context.server, context.owner)
	var key := "solo:%s:%s" % [level, finish] if counted else "level:" + level
	if wallet.queue_clear(context.server, context.owner, key, fish if counted else {}): flush()
	return finish if counted or wallet.cleared(context.server, context.owner, key) else ""

## Chapters finished solo that have no first clear settled yet wait to be claimed.
func _queue_solo(context: Dictionary) -> void:
	if not solo_levels.is_valid(): return
	var levels: Variant = solo_levels.call()
	if not levels is Array: return
	for level: Variant in levels:
		# A finish just made waits as its own claim, which settles the first clear too.
		if level is String and not wallet.solo_waiting(context.server, context.owner, level): wallet.queue_clear(context.server, context.owner, "level:" + level)

## Records each first clear's answer; false when the request itself failed or nothing moved.
func _settle_clears(context: Dictionary, batch: Array, response: Dictionary) -> bool:
	var data: Variant = response.get("data")
	if not response.get("ok", false) or not data is Dictionary or not data.get("results") is Array or data.results.size() != batch.size(): return false
	var progressed := false
	for index in range(batch.size()):
		var answer: Variant = data.results[index]
		var claim: Dictionary = batch[index].claim
		# The answer names the claim back, except its catches.
		if not answer is Dictionary or claim.keys().any(func(field: String) -> bool: return field != "fish" and answer.get(field) != claim[field]): continue
		wallet.settle_clear(context.server, context.owner, batch[index].key, answer)
		progressed = progressed or answer.get("status") in ["credited", "refused"]
	return progressed

## The Pollen from play page's one read (GET /v1/pollen/history), when the page
## opens and never on a timer: checked (services/pollen_history.gd), or {} when
## it could not be read or Pollen earning is off.
func history() -> Dictionary:
	var context := scope()
	if context.is_empty(): return {}
	var response: Dictionary = await _request(HTTPClient.METHOD_GET, HISTORY_PATH, {})
	if scope() != context or not response.get("ok", false): return {}
	return PollenHistory.checked(response.get("data"))

## `headers`: extra request headers (only the grant's); a test transport takes them as a fourth argument.
func _request(method: int, path: String, body: Dictionary, headers: PackedStringArray = PackedStringArray()) -> Dictionary:
	var response: Variant
	if _transport.is_valid() and headers.is_empty(): response = await _transport.call(method, path, body)
	elif _transport.is_valid(): response = await _transport.call(method, path, body, headers)
	elif is_instance_valid(_api) and headers.is_empty(): response = await _api.request_json(method, path, body)
	elif is_instance_valid(_api): response = await _api.request_json_with_headers(method, path, body, headers)
	return response if response is Dictionary else {"ok": false, "code": "invalid_response"}
