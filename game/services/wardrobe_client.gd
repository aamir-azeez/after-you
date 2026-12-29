extends RefCounted
## Talks to the wardrobe routes (backend/src/pollen/routes.ts) and records each
## answer: the wallet read (GET /v1/pollen, which carries the wardrobe while it
## is on and the monthly grant, services/pollen_grant.gd, while that pays), a
## look (POST /v1/pollen/equip, POLLEN_WARDROBE) and a purchase (POST
## /v1/pollen/spend, POLLEN_SHOP). Nothing is sent while the server has not said
## the wardrobe is on, and no purchase while it has not said the shop is.
##
## Safe to repeat and to send out of order:
## - every purchase and look carries its own idempotency key, kept for that one
##   action, so a send that got no answer goes again with the same key and the
##   server answers the first receipt (never a second charge);
## - a look also carries a revision (this phone's clock, never below the last
##   one confirmed), so an older look that arrives late never replaces a newer one;
## - a purchase names the cost the confirm sheet showed (`expected_cost`), so a
##   price that changed in between is refused instead of charged;
## - one request at a time: an action asked for while one is out answers "busy".
##
## Fruits (services/fruit_wallet.gd) are spent on the same route the same way:
## an Orchard item or set through buy() with its cost in Fruits, Fruits into
## Pollen through convert() and Sunshine through buy_sunshine(), each with its
## own key, its retries and its refusals as any purchase. Each receipt is kept
## through services/wallet_reply.gd note_spend: `balance` stays the Pollen
## balance, `fruit_balance` the Fruit one, `sunshine_left` the Sunshine turns.
## A duel energy refill (refill_energy(), Fruits too) keeps the receipt's
## `energy` meter in services/duel_energy.gd the same way, and opening a level
## (unlock_level(), Fruits too) keeps the level open in services/fruit_wallet.gd.
## Buying or upgrading an ability (buy_ability(), Pollen or Fruits by the step)
## keeps its level in services/ability_state.gd.
##
## Wearing works offline (services/wardrobe.gd pending): wear() puts the look on
## this phone at once, with its revision and key fixed then, and sync() sends
## it with the equip call whenever the app reaches the server (now, or from
## Main when the phone is back online and after each Pollen flush). A send
## with no answer keeps it for the next sync; an answer settles it; a refusal
## drops it and reads the wardrobe again. Only the newest look put on is sent:
## a newer one put on while a send is out goes next, in the same sync. Nothing
## is sent while services/connectivity.gd says offline. Buying never queues:
## it needs an answer, so offline it is refused ("offline").
const Wardrobe = preload("res://services/wardrobe.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenGrant = preload("res://services/pollen_grant.gd")
const WalletReply = preload("res://services/wallet_reply.gd")
const Presence = preload("res://services/friend_presence.gd")
const Typed = preload("res://services/typed_values.gd")
const Connectivity = preload("res://services/connectivity.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const DuelEnergy = preload("res://services/duel_energy.gd")
const AbilityState = preload("res://services/ability_state.gd")
const Outfit = preload("res://services/outfit.gd")
const PlayerLevel = preload("res://services/player_level.gd")
const SpendKeys = preload("res://services/spend_keys.gd")
const Items = preload("res://services/items.gd")
const Whistles = preload("res://services/whistles.gd")

const WALLET_PATH := "/v1/pollen"
const SPEND_PATH := "/v1/pollen/spend"
const EQUIP_PATH := "/v1/pollen/equip"
## Tells the server which ability the pip wears on its back, for other players' view of the profile.
const BACK_PATH := "/v1/pollen/back"
## Sends of one action that got no answer before it gives up.
const MAX_SENDS := 3
## Answers after which the phone reads the wardrobe again, because what it showed was out of date.
const STALE := ["already_owned", "pollen_price_changed", "not_for_sale", "not_owned", "pollen_locked", "fruits_short", "fruits_blocked", "sunshine_active", "energy_full", "level_free", "level_unlocks_disabled", "ability_xp_short", "ability_step_locked", "abilities_disabled", "level_required", "items_short", "items_disabled"]
## The spend kinds that turn Fruits into Pollen, and that buy Sunshine (the server's spend route).
const CONVERT := "convert"
const SUNSHINE := "sunshine"
## The spend kind and id that fill the duel energy meter for Fruits.
const ENERGY := "energy"
## The spend kind that opens a level for Fruits (id: the level id).
const LEVEL := "level"
## The spend kind that buys or upgrades an ability (id: `<ability>:<level>`, with the phone's XP for it).
const ABILITY := "ability"
## Equip refusals that will not pass: the look put on goes. Anything else
## (rate limits, a token problem, an update needed, a server error) keeps it.
const FINAL_REFUSALS := ["invalid_pollen_equip", "not_owned", "identity_absent"]

## Answers after which a blown whistle is over though none was taken: the hint it paid for stays the player's.
const WHISTLE_OVER := ["items_short", "idempotency_key_reused", "invalid_pollen_spend"]

## The wardrobe or the balance changed.
signal changed

var store: RefCounted
var wallet: RefCounted
## The monthly grant kept from the same wallet read (services/pollen_grant.gd): a read
## made here may be the one that pays an instalment, and its card must still show.
var grant: RefCounted
## The Fruits kept from the same reads and spends (services/fruit_wallet.gd).
var fruits: RefCounted
## The duel energy meter kept from the same reads and the refill's receipt (services/duel_energy.gd).
var energy: RefCounted
## The abilities kept from the same reads and spends (services/ability_state.gd).
var abilities: RefCounted
## The player level kept from the same reads (services/player_level.gd).
var levels: RefCounted
## The keys of purchases with no receipt yet, kept on disk (services/spend_keys.gd).
var keys: RefCounted
var _api: Node
## () -> {server, owner} of the signed-in player, or {} (Main's _names_scope).
var _scope: Callable
var _transport: Callable
var _busy := false
## The revision the last back report went with (the told value itself is kept per player in services/ability_state.gd back_told).
var _back_revision := 0
## "server|owner" whose item spends the server has switched off: their whistles and gifts wait
## for another session, whichever client asks (Main's, or a solo level's own).
static var _items_off := ""
var _back_off := false
var _back_busy := false
## The pack refused as not owned ("<server and player>|<pack>") and whether a read had listed it as owned by then.
var _back_refused := ""
var _back_refused_listed := false
## Whether the server is reached (services/connectivity.gd); tests set their own.
var connectivity: RefCounted

## transport(method, path, body) -> response, for tests; else the API's queue.
func _init(api: Node, scope_source: Callable, transport: Callable = Callable(), wardrobe: RefCounted = null, pollen: RefCounted = null, monthly: RefCounted = null, fruit_store: RefCounted = null, energy_store: RefCounted = null, ability_store: RefCounted = null) -> void:
	_api = api
	_scope = scope_source
	_transport = transport
	store = wardrobe if wardrobe != null else Wardrobe.shared()
	wallet = pollen if pollen != null else PollenWallet.shared()
	grant = monthly if monthly != null else PollenGrant.shared()
	fruits = fruit_store if fruit_store != null else FruitWallet.shared()
	energy = energy_store if energy_store != null else DuelEnergy.shared()
	abilities = ability_store if ability_store != null else AbilityState.shared()
	levels = PlayerLevel.shared()
	keys = SpendKeys.shared()

## {server, owner} while the server has said the wardrobe is on, else {}.
func scope() -> Dictionary:
	var value: Variant = _scope.call() if _scope.is_valid() else null
	if not value is Dictionary or value.is_empty() or not Presence.valid_id(value.get("owner")): return {}
	return value if store.enabled(str(value.server), str(value.owner)) else {}

func busy() -> bool:
	return _busy

func online() -> bool:
	return (connectivity if connectivity != null else Connectivity.shared()).online()

## Reads the wallet and wardrobe. {ok, code}. A look put on and not sent yet goes after it.
func refresh() -> Dictionary:
	var context := scope()
	if context.is_empty(): return {"ok": false, "code": "pollen_wardrobe_disabled"}
	if _busy: return {"ok": false, "code": "busy"}
	_busy = true
	var response := await _request(HTTPClient.METHOD_GET, WALLET_PATH, {})
	_busy = false
	var answer := _note_wallet(context, response)
	_sync_later()
	if answer.ok: report_back.call_deferred()
	return answer

## Tells the server the ability worn on the pip's back ("<ability>:<level>", "" for none) when it differs from what the server last confirmed
## for this player (kept on this phone, so a launch or a wallet read with nothing changed sends nothing), so other players see the pack on the profile. Nothing is sent for a player who wears none and never told it;
## offline or refused it waits for the next wear or wallet read. {ok, code}.
func report_back() -> Dictionary:
	var context := scope()
	if context.is_empty() or abilities == null or _back_off: return {"ok": false, "code": "pollen_wardrobe_disabled"}
	if _back_busy: return {"ok": false, "code": "busy"}
	var told: Variant = abilities.back_told(str(context.server), str(context.owner))
	var worn: Dictionary = abilities.equipped()
	var back := Outfit.back_of(str(worn.get("id", "")), int(worn.get("level", 0))) if not worn.is_empty() else ""
	if (told == null and back.is_empty()) or told == back: return {"ok": true, "code": ""}
	# Refused as not owned (a server without this free level yet): not sent again until a wallet read lists it (or a new launch).
	var what: String = abilities.scope_key(str(context.server), str(context.owner)) + "|" + back
	var listed: bool = abilities.server_owns(str(context.server), str(context.owner), back)
	if what == _back_refused and listed == _back_refused_listed: return {"ok": false, "code": "not_owned"}
	if not online(): return {"ok": false, "code": "connection_interrupted"}
	_back_revision = maxi(_back_revision + 1, int(Time.get_unix_time_from_system() * 1000.0))
	_back_busy = true
	var response := await _send(BACK_PATH, {"schema_version": 1, "revision": _back_revision, "back": back})
	_back_busy = false
	if scope() != context: return {"ok": false, "code": "connection_interrupted"}
	if response.get("ok", false):
		abilities.note_back_told(str(context.server), str(context.owner), back)
		# What was worn changed while this went out: tell the server the newer one too.
		report_back.call_deferred()
		return {"ok": true, "code": ""}
	# A server that does not take it (older, or abilities off) is not asked again this launch; a lost connection is asked again.
	if int(response.get("status", 0)) in [400, 404, 405, 503]: _back_off = true
	if str(response.get("code", "")) == "not_owned":
		_back_refused = what
		_back_refused_listed = listed
	return {"ok": false, "code": str(response.get("code", "connection_interrupted"))}

## Buys `id` (kind "item", "set" or "pack") for the cost the player saw: in
## Pollen, or in Fruits for an Orchard item or set (services/wardrobe.gd
## spend_currency). {ok, code, receipt}.
func buy(kind: String, id: String, cost: int) -> Dictionary:
	return await _spend(kind, id, cost, false)

## Turns `count` Fruits into Pollen, one way (the Pollen it makes shows before
## the player confirms: services/fruit_wallet.gd convert_pollen). `count` is a
## whole number of the server's steps. {ok, code, receipt}; the receipt's
## `pollen` is the Pollen added.
func convert(count: int) -> Dictionary:
	var context := scope()
	if not context.is_empty() and fruits.enabled(str(context.server), str(context.owner)) and not fruits.convert_valid(str(context.server), str(context.owner), count):
		return {"ok": false, "code": "invalid_pollen_spend", "receipt": {}}
	return await _spend(CONVERT, str(count), count, true)

## Buys Sunshine at the price the server last said (services/fruit_wallet.gd
## sunshine). {ok, code, receipt}; refused "sunshine_active" while turns are left.
func buy_sunshine() -> Dictionary:
	var context := scope()
	var price := 0
	if not context.is_empty(): price = int(fruits.sunshine(str(context.server), str(context.owner)).get("price", 0))
	if not context.is_empty() and fruits.enabled(str(context.server), str(context.owner)) and price <= 0:
		return {"ok": false, "code": "invalid_pollen_spend", "receipt": {}}
	return await _spend(SUNSHINE, SUNSHINE, price, true)

## Fills the duel energy meter at the price the server last said
## (services/duel_energy.gd meter's refill_fruits), only below its max.
## {ok, code, receipt}; refused "energy_full" at the max (the meter is read
## again with the wallet, as STALE says), "energy_disabled" while energy is off.
func refill_energy() -> Dictionary:
	var context := scope()
	if not context.is_empty() and not energy.enabled(str(context.server), str(context.owner)): return {"ok": false, "code": "energy_disabled", "receipt": {}}
	var price := 0
	if not context.is_empty(): price = int(energy.meter(str(context.server), str(context.owner)).get("refill_fruits", 0))
	if not context.is_empty() and price <= 0: return {"ok": false, "code": "invalid_pollen_spend", "receipt": {}}
	var sent_at := 0 if context.is_empty() else int(energy.server_now(str(context.server), str(context.owner)))
	var answer := await _spend(ENERGY, ENERGY, price, true)
	# A kept key may be answered with the receipt of an earlier tap whose replies were all lost: one made
	# before this send. It bought nothing now, so this tap goes on to buy while the meter is still not full.
	if not answer.ok or not answer.get("reused", false) or scope() != context: return answer
	var made: Dictionary = DuelEnergy.checked(answer.receipt.get("energy"))
	if made.is_empty() or int(made.now) >= sent_at: return answer
	answer.old = true
	var meter: Dictionary = energy.meter(str(context.server), str(context.owner))
	if meter.is_empty() or int(meter.energy) >= int(meter.max): return answer
	# Without the read after it, the meter is not known well enough to spend again.
	if not answer.read.ok: return {"ok": false, "code": answer.read.code, "receipt": {}}
	return await _spend(ENERGY, ENERGY, price, true)

## Opens level `level_id` for `price` Fruits, the price its card showed (the
## descriptor's "unlock", which the server's table is pinned to). {ok, code,
## receipt}; refused "already_owned" once it is open (the wallet is read again
## and shows it open), "level_free" with Full Journey, and
## "level_unlocks_disabled" while the server does not sell levels.
func unlock_level(level_id: String, price: int) -> Dictionary:
	var context := scope()
	if not context.is_empty() and not fruits.level_unlocks_on(str(context.server), str(context.owner)): return {"ok": false, "code": "level_unlocks_disabled", "receipt": {}}
	if price <= 0 or not FruitWallet.valid_level(level_id): return {"ok": false, "code": "invalid_pollen_spend", "receipt": {}}
	return await _spend(LEVEL, level_id, price, true)

## Buys level 1 of ability `id`, or upgrades it to the next level, at the price
## its card showed (services/ability_state.gd next_step), with this phone's XP
## for it. {ok, code, receipt}; refused "ability_xp_short" while the XP is short,
## "already_owned" once the step is bought and "abilities_disabled" while the
## server does not sell them. A step priced in Fruits needs Fruits on too.
func buy_ability(id: String, level: int, price: int) -> Dictionary:
	var context := scope()
	var xp := 0
	if not context.is_empty():
		var server := str(context.server)
		var owner := str(context.owner)
		if not abilities.on(server, owner): return {"ok": false, "code": "abilities_disabled", "receipt": {}}
		var step: Dictionary = abilities.next_step(server, owner, id)
		if step.is_empty() or int(step.level) != level or int(step.price) != price: return {"ok": false, "code": "invalid_pollen_spend", "receipt": {}}
		xp = int(step.xp)
	if price <= 0 or level < 1: return {"ok": false, "code": "invalid_pollen_spend", "receipt": {}}
	var fruit_step: bool = not context.is_empty() and str(abilities.next_step(str(context.server), str(context.owner), id).get("currency", "")) == "fruits"
	return await _spend(ABILITY, "%s:%d" % [id, level], price, fruit_step, {"xp": xp} if level > 1 else {})

## Buys `number` (1, 5 or 12) of item `id` for the price shown (services/items.gd). {ok, code, receipt}.
func buy_items(id: String, number: int, price: int) -> Dictionary:
	return await _spend("buy_item", "%s:%d" % [id, number], price, false)

## Uses one of item `id` now: a sprout refill (which fills duel energy). A whistle is blown on the phone first and goes with
## sync(), and a name tag goes with the rename itself.
func use_item(id: String) -> Dictionary:
	return await _spend("use_item", id, 0, false)

## One spend: never queued (it needs an answer, so offline it is refused), one
## key for every send of it, the receipt kept in every store it feeds.
## `fruit_only`: a convert or Sunshine, which needs Fruits on too.
func _spend(kind: String, id: String, cost: int, fruit_only: bool, extra: Dictionary = {}) -> Dictionary:
	var context := scope()
	if context.is_empty() or not store.shop(str(context.server), str(context.owner)): return {"ok": false, "code": "pollen_shop_disabled", "receipt": {}}
	if fruit_only and not fruits.enabled(str(context.server), str(context.owner)): return {"ok": false, "code": "fruits_disabled", "receipt": {}}
	if not online(): return {"ok": false, "code": "offline", "receipt": {}}
	if _busy: return {"ok": false, "code": "busy", "receipt": {}}
	_busy = true
	# The key of a request with no receipt yet comes back with it, so a
	# committed spend whose reply was lost is answered, never made twice (services/spend_keys.gd).
	var request := SpendKeys.signature(kind, id, cost, extra)
	var kept: Dictionary = keys.key_for(str(context.server), str(context.owner), request, new_key)
	var body := {"schema_version": 1, "idempotency_key": kept.key, "kind": kind, "id": id, "expected_cost": cost}
	body.merge(extra)
	var response := await _send(SPEND_PATH, body)
	var answer := _answer(response)
	# Only the receipt spends the key. A refusal keeps it: the request limit, the sign-in and a login page on
	# the way answer before the server looks for the key's receipt, and an earlier send may still land after
	# any refusal. Sent again it buys once either way. A key the server holds for another request goes.
	if answer.ok or answer.code == "idempotency_key_reused":
		keys.settle(str(context.server), str(context.owner), request)
	if answer.ok and scope() == context:
		# A receipt the server replays may be older than what shows: the balances it carries are
		# left out, and the wallet is read below.
		var receipt: Dictionary = answer.receipt
		if kept.reused: receipt = WalletReply.without_balances(receipt)
		WalletReply.note_spend(context.server, context.owner, receipt, wallet, store, fruits, energy, abilities)
		changed.emit()
	_busy = false
	# A reply that came but is no receipt may still have charged: the wallet is read.
	if not answer.ok and (answer.code in STALE or response.get("ok", false)): await refresh()
	elif answer.ok and kept.reused:
		answer.reused = true
		answer.read = await refresh()
	else: _sync_later()
	return answer

## Wears `look` ({slot: id}; {} for the default look): on this phone at once,
## offline too, then sent (sync). {ok, code, receipt, pending}: ok once it is
## worn here; `pending` while the server has not confirmed it yet.
## `reactions`: the reaction slots to keep beside it (services/wardrobe.gd
## put_on), else the slots shown now.
func wear(look: Dictionary, reactions: Variant = null) -> Dictionary:
	var context := scope()
	if context.is_empty(): return {"ok": false, "code": "pollen_wardrobe_disabled"}
	var put: Dictionary = store.put_on(str(context.server), str(context.owner), look, int(Time.get_unix_time_from_system() * 1000.0), reactions)
	if put.is_empty(): return {"ok": false, "code": "not_owned"}
	changed.emit()
	return await sync()

## Sends the whistles blown and the look put on that the server has not confirmed yet, if any, while it is
## reached; the newest look each time round. {ok, code, receipt, pending} of the look.
func sync() -> Dictionary:
	var context := scope()
	if context.is_empty(): return {"ok": false, "code": "pollen_wardrobe_disabled"}
	var server := str(context.server)
	var owner := str(context.owner)
	var waiting := {"ok": true, "code": "", "receipt": {}, "pending": true}
	if store.pending(server, owner).is_empty(): waiting = {"ok": true, "code": "", "receipt": {}}
	if not _unsent(server, owner): return waiting
	# Offline it waits for the next sync; a send already out sends this one next.
	if not online() or _busy: return waiting
	_busy = true
	await _send_whistles(context)
	var answer := waiting
	var stale := false
	while true:
		var put: Dictionary = store.pending(server, owner)
		if put.is_empty() or scope() != context or not online(): break
		var body := {"schema_version": 1, "idempotency_key": put.key, "revision": put.revision, "look": (put.look as Dictionary).duplicate()}
		if put.has("reactions"): body.reactions = (put.reactions as Array).duplicate()
		var response := await _send(EQUIP_PATH, body)
		if scope() != context: break
		answer = _answer(response)
		if answer.ok:
			store.settle_look(server, owner, str(put.key), answer.receipt)
			changed.emit()
			continue
		if answer.code in FINAL_REFUSALS:
			# Refused for good (an item no longer owned, a revision off the clock): the confirmed look shows again.
			store.drop_pending(server, owner, str(put.key))
			changed.emit()
			stale = true
		else: answer = waiting
		break
	_busy = false
	if stale: await refresh()
	return answer

## A sync once the current call returns: a look put on while a read or a
## purchase was out goes as soon as the slot is free.
func _sync_later() -> void:
	var context := scope()
	if not context.is_empty() and _unsent(str(context.server), str(context.owner)): sync.call_deferred()

func _unsent(server: String, owner: String) -> bool:
	if not store.pending(server, owner).is_empty(): return true
	return _items_off != server + "|" + owner and not (Whistles.shared().waiting(server, owner).is_empty() and _gifts_due(server, owner).is_empty())

## Asked for only once items are on for the player: before that the server gives none.
func _gifts_due(server: String, owner: String) -> Dictionary:
	return Whistles.shared().gifts_waiting(server, owner) if Items.shared().enabled(server, owner) else {}

## The gifts given and the whistles blown on this phone (services/whistles.gd), oldest first, each with its key. One the server
## has not answered stays for the next sync, and so does a gift it will not give yet.
func _send_whistles(context: Dictionary) -> void:
	var server := str(context.server)
	var owner := str(context.owner)
	if _items_off == server + "|" + owner: return
	var blown: RefCounted = Whistles.shared()
	var recount: Array = []
	var gifts := _gifts_due(server, owner)
	for key: String in gifts.values() + blown.waiting(server, owner):
		if scope() != context or not online(): break
		var first: bool = blown.first_send(key)
		var gift: Variant = gifts.find_key(key)
		var body := {"schema_version": 1, "idempotency_key": key, "kind": "use_item" if gift == null else "item_gift", "id": Items.WHISTLE if gift == null else gift, "expected_cost": 0}
		var answer := _answer(await _send(SPEND_PATH, body))
		if scope() != context: return
		if answer.ok and first:
			WalletReply.note_spend(context.server, context.owner, answer.receipt, wallet, store, fruits, energy, abilities)
			blown.settle(server, owner, key)
			changed.emit()
		elif answer.ok or gift == null and answer.code in WHISTLE_OVER: recount.append(key)
		elif answer.code == "items_disabled":
			_items_off = server + "|" + owner
			break
		elif gift == null: break
	if recount.is_empty(): return
	# An old receipt or a refusal says nothing about how many are left, so these go only with a fresh count.
	if not _note_wallet(context, await _request(HTTPClient.METHOD_GET, WALLET_PATH, {})).ok: return
	for key: String in recount: blown.settle(server, owner, key)

## A fresh idempotency key: 32 hex characters.
static func new_key() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

## Sends one action, again with the same body and key when no answer came. "items_disabled" is
## an answer, though a 503: items are off.
func _send(path: String, body: Dictionary) -> Dictionary:
	var response: Dictionary = {}
	for attempt in range(MAX_SENDS):
		# No more tries once the phone reads as offline: the action keeps its key for later.
		if attempt > 0 and not online(): break
		response = await _request(HTTPClient.METHOD_POST, path, body)
		if response.get("ok", false) or response.get("code") == "items_disabled" or int(response.get("status", 0)) > 0 and int(response.get("status", 0)) < 500: break
	return response

static func _answer(response: Dictionary) -> Dictionary:
	var data: Variant = response.get("data")
	if response.get("ok", false) and data is Dictionary and Typed.equal(data.get("schema_version"), 1): return {"ok": true, "code": "", "receipt": data}
	return {"ok": false, "code": str(response.get("code", "connection_interrupted")), "receipt": {}}

func _note_wallet(context: Dictionary, response: Dictionary) -> Dictionary:
	if not response.get("ok", false) or scope() != context: return {"ok": false, "code": str(response.get("code", "connection_interrupted"))}
	var data: Variant = response.get("data")
	# Every store the read feeds keeps its part, the grant's too (services/wallet_reply.gd).
	var kept: Dictionary = WalletReply.note(context.server, context.owner, data, wallet, store, grant, fruits, energy, abilities, levels)
	var noted: bool = kept.wallet and kept.wardrobe
	# A receipt or level a failed save left only in memory is written again.
	fruits.retry_save()
	abilities.retry_save()
	if noted: changed.emit()
	return {"ok": noted, "code": "" if noted else "invalid_response"}

func _request(method: int, path: String, body: Dictionary) -> Dictionary:
	var response: Variant
	if _transport.is_valid(): response = await _transport.call(method, path, body)
	elif is_instance_valid(_api): response = await _api.request_json(method, path, body)
	return response if response is Dictionary else {"ok": false, "code": "invalid_response"}
