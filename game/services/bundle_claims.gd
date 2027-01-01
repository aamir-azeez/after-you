extends RefCounted
## Claims the Pollen bundles the player bought (POST /v1/pollen/bundle-claims,
## backend/src/pollen/bundle-settle.ts). The phone never says what was bought
## or how much it adds: the server reads the player's store purchases from
## RevenueCat itself, credits each one once into its own ledger, and takes back
## refunded ones. So a claim is always safe to send again, in any order.
##
## The store page sets a `pending` mark in a small file before the store's
## sheet opens (mark_pending), so a purchase is never forgotten: not when the app
## is closed during the sheet, nor when the sheet reports a failure for a payment
## that settles later. Only a purchase the player cancelled drops the mark. While
## it is set, the claim goes again on each flush (services/pollen_client.gd calls
## flush() on launch, resume and each capabilities read) until an answer credits
## something, MAX_EMPTY answers credited nothing, or MARK_DAYS have passed.
## Receipts the player has not seen yet stay with it, with the balance their
## answer gave, so the store shows them the next time it opens.
##
## Fruit packs are claimed on the same route, in the same claim: the answer's
## `fruit_credited`, `fruit_refunded` and `fruit_balance` sit beside the Pollen
## ones (`credited`, `refunded` and `balance` stay Pollen only), the Fruit
## balance goes to services/fruit_wallet.gd, and a Fruit receipt waits in its
## own unseen list (unseen_fruits) for the Fruits tab. A claim whose answer
## credits a Fruit pack counts as credited, as a Pollen one does.
##
## A claim whose answer was lost left the server paid and the phone waiting. The next answer lists that
## purchase in `already`: one bought since the mark (`bought_at`) and with no receipt here yet (`got`)
## counts as credited.
##
## The mark also counts the purchases the store took that no receipt answered yet (`awaited`, by
## bundle), so the same pack bought twice keeps the claim waiting until both are credited. A friend
## code that came back sets `owed` (owe()): one claim the server still has to answer, however often
## the phone is offline or the app closes, with no expiry and nothing shown.
##
## A claim never gives up silently: when the server refuses it (400), when MAX_EMPTY answers
## credited nothing, or when MARK_DAYS pass, the entry keeps a `failed` code (failure_code())
## and the store shows "we couldn't add your Pollen yet" with Try again (retry()) and Contact us.
## The mark's `since` stays, so a later retry or the owner can still settle the purchase;
## the next credit clears it.
##
## Kept per server and player (a scope) in one file written whole with AtomicFile.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const Typed = preload("res://services/typed_values.gd")
const Bundles = preload("res://services/pollen_bundles.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const Presence = preload("res://services/friend_presence.gd")

const PATH := "user://pollen_bundle_claims.json"
const VERSION := 1
const CLAIM_PATH := "/v1/pollen/bundle-claims"
## Receipts kept while unseen; more than this keeps the newest.
const MAX_UNSEEN := 8
## Answers that credit nothing before a waiting claim stops.
const MAX_EMPTY := 12
## As the server's own check (backend/src/pollen/bundle-provider.ts).
const ORDER_PATTERN := "^[A-Za-z0-9._:-]{1,128}$"
## Days a mark keeps asking before it stops.
const MARK_DAYS := 7
## Orders kept once their receipt came, so `already` never shows one twice.
const MAX_GOT := 32
## How much older than the mark a purchase may read (the store's clock against the server's).
const CLOCK_SLACK_S := 120
## The codes a give-up keeps.
const FAILURES := ["claim_refused", "claim_not_found", "claim_expired"]

## A claim answered: `credited` and `refunded` are what that answer applied.
signal settled(credited: Array, refunded: Array)
## Every send's answer, as claim() returns it. A claim asked while a send runs takes that send's answer.
signal answered(answer: Dictionary)

static var _shared: RefCounted = null
static var _order := RegEx.create_from_string(ORDER_PATTERN)

var path := PATH
## The last save failed (see unsaved).
var _unsaved := false
var wardrobe: RefCounted
var wallet: RefCounted
## The Fruits a claim's answer feeds (services/fruit_wallet.gd).
var fruits: RefCounted
var _api: Node
var _scope_source: Callable
var _transport: Callable
var _scopes: Dictionary = {}
var _sending := false

static func shared() -> RefCounted:
	if _shared == null: _shared = LazyScripts.fetch("res://services/bundle_claims.gd").new()
	return _shared

## Installs a store as the shared one (tests), or clears it with null.
static func use_shared(store: RefCounted) -> void:
	_shared = store

func _init(storage_path: String = PATH, wardrobe_store: RefCounted = null, pollen: RefCounted = null, fruit_store: RefCounted = null) -> void:
	path = storage_path
	wardrobe = wardrobe_store if wardrobe_store != null else Wardrobe.shared()
	wallet = pollen if pollen != null else PollenWallet.shared()
	fruits = fruit_store if fruit_store != null else FruitWallet.shared()
	_load()

## Where claims go: Main's api and _names_scope, or a test's transport(method, path, body).
func connect_to(api: Node, scope_source: Callable, transport: Callable = Callable()) -> void:
	_api = api
	_scope_source = scope_source
	_transport = transport

## {server, owner} while the server has said Pollen bundles or Fruit packs sell for the signed-in player, else {}.
func scope() -> Dictionary:
	var value: Variant = _scope_source.call() if _scope_source.is_valid() else null
	if not value is Dictionary or value.is_empty() or not Presence.valid_id(value.get("owner")): return {}
	var server := str(value.server)
	var owner := str(value.owner)
	var selling: bool = wardrobe.bundles(server, owner) or (fruits != null and wardrobe.shop(server, owner) and fruits.packs(server, owner))
	return value if selling else {}

func sending() -> bool:
	return _sending

## Whether a claim waits for the signed-in player (and is still young enough to ask).
func pending() -> bool:
	var context := scope()
	if context.is_empty(): return false
	var entry := _entry(context)
	return bool(entry.get("pending", false)) and _now() - int(entry.get("since", 0)) <= MARK_DAYS * 86400

## Sets the mark before a purchase opens the store's sheet. True when this
## call set it (a mark already waiting stays as it is).
func mark_pending() -> bool:
	var context := scope()
	if context.is_empty(): return false
	var entry := _entry(context, true)
	if bool(entry.pending) and pending(): return false
	# A claim still open or given up keeps the time of its oldest unanswered purchase.
	if int(entry.bought_at) == 0 or (not bool(entry.pending) and str(entry.failed).is_empty()): entry.bought_at = _now()
	_wait(entry)
	entry.awaited = {}
	_save()
	return true

## A fresh wait on `entry`, from now.
func _wait(entry: Dictionary) -> void:
	entry.pending = true
	entry.empty = 0
	entry.failed = ""
	entry.since = _now()
	entry.quiet = false

## The purchase that asked has its receipts: a mark still open keeps asking, and ends without a word,
## unless another purchase still waits for its own (`awaited`).
func quiet() -> void:
	var context := scope()
	if context.is_empty() or _entry(context).is_empty() or not (_entry(context).awaited as Dictionary).is_empty(): return
	_entry(context).quiet = true
	_save()

## Purchases of `bundle` the store took that no receipt has answered yet.
func awaited(bundle: String) -> int:
	if not pending(): return 0
	return int(_entry(scope()).awaited.get(bundle, 0))

## The claim stays waiting until `count` more receipts of `bundle` came (none or less: nothing to wait for).
func await_receipts(bundle: String, count: int) -> void:
	var context := scope()
	if context.is_empty(): return
	var entry := _entry(context, true)
	if count > 0:
		_wait(entry)
		entry.awaited[bundle] = count
	else: entry.awaited.erase(bundle)
	_save()

## A friend code came back to this phone: a claim is owed until the server answers one. Saved at
## once, before the capabilities read that says whether packs sell to this player.
func owe() -> void:
	var value: Variant = _scope_source.call() if _scope_source.is_valid() else null
	if not value is Dictionary or value.is_empty() or not Presence.valid_id(value.get("owner")): return
	_entry(value, true).owed = true
	_save()

func _owed(context: Dictionary) -> bool:
	return not context.is_empty() and bool(_entry(context).get("owed", false))

## Drops a mark this purchase set (the player cancelled the sheet).
func drop_mark() -> void:
	var context := scope()
	if context.is_empty() or _entry(context).is_empty(): return
	var entry := _entry(context)
	entry.pending = not (entry.awaited as Dictionary).is_empty()
	_save()

static func _now() -> int:
	return int(Time.get_unix_time_from_system())

## Why a claim gave up ("" while none has): "claim_refused", "claim_not_found" or "claim_expired".
func failure_code() -> String:
	var context := scope()
	if context.is_empty(): return ""
	var entry := _entry(context)
	if entry.is_empty(): return ""
	# A mark that outlived its days without an answer is a give-up too.
	if str(entry.get("failed", "")).is_empty() and bool(entry.get("pending", false)) and _now() - int(entry.get("since", 0)) > MARK_DAYS * 86400:
		entry.pending = false
		entry.awaited = {}
		entry.failed = "" if bool(entry.quiet) else "claim_expired"
		_save()
	return str(entry.get("failed", ""))

## Try again after a give-up: one more answer, and if it credits nothing the claim gives up again.
func retry() -> Dictionary:
	var context := scope()
	if context.is_empty(): return {"ok": false, "code": "pollen_bundles_disabled", "credited": [], "refunded": []}
	if _sending: return await answered
	var entry := _entry(context, true)
	entry.failed = ""
	entry.pending = true
	entry.empty = MAX_EMPTY - 1
	entry.since = _now()
	_save()
	return await _send(context)

## Marks a claim as waiting (a purchase just went through) and sends it.
## The claim stays waiting until an answer credits something (or MAX_EMPTY answers did not).
## {ok, code, credited, refunded, balance}.
func claim() -> Dictionary:
	var context := scope()
	if context.is_empty(): return {"ok": false, "code": "pollen_bundles_disabled", "credited": [], "refunded": []}
	# A flush already sends this claim (the app's return from the store's sheet sends it).
	if _sending: return await answered
	if not pending(): mark_pending()
	return await _send(context)

## One claim with no waiting mark: a friend code just came back to this phone, so a purchase
## RevenueCat moved to it is paid now, and nothing keeps asking when there is none.
func claim_once() -> Dictionary:
	var context := scope()
	if context.is_empty(): return {"ok": false, "code": "pollen_bundles_disabled", "credited": [], "refunded": []}
	if _sending:
		var earlier: Dictionary = await answered
		# One already on its way from before the friend code came back does not settle what is owed.
		if _sending or not _owed(context): return earlier
	return await _send(context)

## Sends a waiting or owed claim, if any. Safe to call at any time.
func flush() -> void:
	retry_save()
	if _sending or not (pending() or _owed(scope())): return
	await _send(scope())

func _send(context: Dictionary) -> Dictionary:
	if _sending: return {"ok": false, "code": "busy", "credited": [], "refunded": []}
	_sending = true
	# Only a claim sent after the friend code came back answers what is owed.
	var owing := _owed(context)
	var response := await _request(HTTPClient.METHOD_POST, CLAIM_PATH, {"schema_version": 1})
	_sending = false
	var answer := _settle(context, response, owing)
	answered.emit(answer)
	return answer

## What a claim's server response means here, kept before it is returned.
func _settle(context: Dictionary, response: Dictionary, owing: bool) -> Dictionary:
	if scope() != context: return {"ok": false, "code": "identity_changed", "credited": [], "refunded": []}
	var answer := checked_answer(response.get("data")) if response.get("ok", false) else {}
	if answer.is_empty():
		var status := int(response.get("status", 0))
		# Only a refusal of the claim itself is final; anything else (a changed device, a pause) asks again later.
		if status == 400:
			var refused := _entry(context, true)
			# Only a claim a purchase is waiting on gives up; a friend code's one-off claim has nothing to lose.
			if bool(refused.pending) and not bool(refused.quiet): refused.failed = "claim_refused"
			refused.pending = false
			refused.awaited = {}
			if owing: refused.owed = false
			_save()
		return {"ok": false, "code": str(response.get("code", "connection_interrupted")), "credited": [], "refunded": []}
	var entry := _entry(context, true)
	# A claim right after a purchase that found nothing new yet stays waiting (RevenueCat may list
	# the purchase a moment later), for at most MAX_EMPTY answers, so a purchase that never lands stops asking.
	# A Fruit pack credited counts as much as a Pollen bundle.
	if bool(entry.pending): _take_already(entry, answer)
	var none: bool = answer.credited.is_empty() and answer.fruit_credited.is_empty()
	if owing: entry.owed = false
	for receipt: Dictionary in answer.credited + answer.fruit_credited:
		if not str(receipt.order).is_empty() and not receipt.order in entry.got: (entry.got as Array).append(receipt.order)
	while (entry.got as Array).size() > MAX_GOT: (entry.got as Array).pop_front()
	for receipt: Dictionary in answer.credited + answer.fruit_credited:
		var left := int(entry.awaited.get(receipt.bundle, 0)) - 1
		if left > 0: entry.awaited[receipt.bundle] = left
		else: entry.awaited.erase(receipt.bundle)
	entry.empty = int(entry.get("empty", 0)) + 1 if none and bool(entry.pending) else 0
	var gave_up: bool = bool(entry.pending) and none and int(entry.empty) >= MAX_EMPTY
	entry.pending = bool(entry.pending) and (none or not (entry.awaited as Dictionary).is_empty()) and not gave_up
	if gave_up:
		entry.awaited = {}
		entry.failed = "" if bool(entry.quiet) else "claim_not_found"
	elif not none: entry.failed = ""
	for receipt: Dictionary in answer.credited:
		var kept := receipt.duplicate()
		kept.balance = answer.balance
		(entry.unseen as Array).append(kept)
	while (entry.unseen as Array).size() > MAX_UNSEEN: (entry.unseen as Array).pop_front()
	for receipt: Dictionary in answer.fruit_credited:
		var kept := receipt.duplicate()
		if answer.has("fruit_balance"): kept.balance = answer.fruit_balance
		(entry.unseen_fruits as Array).append(kept)
	while (entry.unseen_fruits as Array).size() > MAX_UNSEEN: (entry.unseen_fruits as Array).pop_front()
	_save()
	wallet.note_balance(context.server, context.owner, answer.balance)
	if fruits != null and answer.has("fruit_balance"): fruits.note_balance(context.server, context.owner, answer.fruit_balance)
	settled.emit(answer.credited, answer.refunded)
	var result := {"ok": true, "code": "", "credited": answer.credited, "refunded": answer.refunded, "balance": answer.balance, "fruit_credited": answer.fruit_credited, "fruit_refunded": answer.fruit_refunded}
	if answer.has("fruit_balance"): result["fruit_balance"] = answer.fruit_balance
	return result

## Adds to `answer`'s receipts those it says were paid before that this mark is still waiting for.
func _take_already(entry: Dictionary, answer: Dictionary) -> void:
	var waited := _now() - int(entry.bought_at) + CLOCK_SLACK_S
	for paid: Dictionary in answer.already:
		if int(paid.age_s) <= waited and not paid.receipt.order in entry.got:
			(answer.fruit_credited if paid.receipt.has("fruits") else answer.credited).append(paid.receipt)

## Credited receipts the player has not seen yet, oldest first.
func unseen() -> Array:
	var context := scope()
	return (_entry(context).get("unseen", []) as Array).duplicate(true) if not context.is_empty() else []

## The player saw these receipts.
func mark_seen() -> void:
	var context := scope()
	if context.is_empty(): return
	var entry := _entry(context)
	if entry.is_empty() or (entry.unseen as Array).is_empty(): return
	entry.unseen = []
	_save()

## Credited Fruit pack receipts the player has not seen yet, oldest first
## (checked_fruit_receipt, each with the Fruit balance its answer gave).
func unseen_fruits() -> Array:
	var context := scope()
	return (_entry(context).get("unseen_fruits", []) as Array).duplicate(true) if not context.is_empty() else []

## The player saw the Fruit pack receipts.
func mark_fruits_seen() -> void:
	var context := scope()
	if context.is_empty(): return
	var entry := _entry(context)
	if entry.is_empty() or (entry.unseen_fruits as Array).is_empty(): return
	entry.unseen_fruits = []
	_save()

## A claim answer as kept, or {} when any part is not the contract's.
static func checked_answer(value: Variant) -> Dictionary:
	if not value is Dictionary or not Typed.equal(value.get("schema_version"), 1) or not Typed.whole_number(value.get("balance")): return {}
	if not value.get("credited") is Array or not value.get("refunded") is Array or value.credited.size() > 100 or value.refunded.size() > 100: return {}
	# A receipt that fails its check is left out; the balance the server gave still counts.
	var credited: Array = []
	for item: Variant in value.credited:
		var kept := checked_receipt(item)
		if not kept.is_empty(): credited.append(kept)
	var refunded: Array = []
	for item: Variant in value.refunded:
		if not item is Dictionary or not str(item.get("bundle", "")) in Bundles.ids() or not Typed.whole_number(item.get("amount")): continue
		var back := {"bundle": str(item.bundle), "amount": Typed.as_int(item.amount), "order": str(item.get("order", ""))}
		if item.get("store") == Bundles.APP_STORE: back.store = Bundles.APP_STORE
		refunded.append(back)
	var answer := {"balance": Typed.as_int(value.balance), "credited": credited, "refunded": refunded, "fruit_credited": [], "fruit_refunded": [], "already": []}
	var already: Variant = value.get("already")
	if already is Array and already.size() <= 100:
		for item: Variant in already:
			var kept := checked_receipt(item)
			if kept.is_empty(): kept = checked_fruit_receipt(item)
			if not kept.is_empty() and not str(kept.order).is_empty() and Typed.whole_number(item.get("age_s")):
				answer.already.append({"receipt": kept, "age_s": Typed.as_int(item.age_s)})
	_keep_fruit_parts(value, answer)
	return answer

## The Fruit packs a claim answer carries (a server from before Fruits sends
## none). A list or line off the contract is left out on its own; the Pollen
## part still counts.
static func _keep_fruit_parts(value: Dictionary, answer: Dictionary) -> void:
	if Typed.whole_number(value.get("fruit_balance")): answer["fruit_balance"] = Typed.as_int(value.fruit_balance)
	var credited: Variant = value.get("fruit_credited")
	if credited is Array and credited.size() <= 100:
		for item: Variant in credited:
			var kept := checked_fruit_receipt(item)
			if not kept.is_empty(): answer.fruit_credited.append(kept)
	var refunded: Variant = value.get("fruit_refunded")
	if refunded is Array and refunded.size() <= 100:
		for item: Variant in refunded:
			if not item is Dictionary or not str(item.get("bundle", "")) in Bundles.ids(Bundles.FRUITS) or not Typed.whole_number(item.get("amount")) or not Typed.whole_number(item.get("pollen_taken")) or float(item.pollen_taken) < 0.0: continue
			var order: Variant = item.get("order", "")
			if not order is String or (not order.is_empty() and _order.search(order) == null): continue
			var back := {"bundle": str(item.bundle), "amount": Typed.as_int(item.amount), "order": order, "pollen_taken": Typed.as_int(item.pollen_taken)}
			if item.get("store") == Bundles.APP_STORE: back.store = Bundles.APP_STORE
			answer.fruit_refunded.append(back)

## One credited Fruit pack as kept, or {}: {bundle, fruits, first_gift, order,
## purchased_at, usd_cents, store?, balance?}.
static func checked_fruit_receipt(item: Variant) -> Dictionary:
	if not item is Dictionary or not str(item.get("bundle", "")) in Bundles.ids(Bundles.FRUITS): return {}
	for field: String in ["fruits", "first_gift", "purchased_at", "usd_cents"]:
		if not Typed.whole_number(item.get(field)) or float(item.get(field)) < 0.0: return {}
	var order: Variant = item.get("order", "")
	if not order is String or (not order.is_empty() and _order.search(order) == null): return {}
	var kept := {"bundle": str(item.bundle), "fruits": Typed.as_int(item.fruits), "first_gift": Typed.as_int(item.first_gift), "order": order,
		"purchased_at": Typed.as_int(item.purchased_at), "usd_cents": Typed.as_int(item.usd_cents)}
	if item.get("store") == Bundles.APP_STORE: kept.store = Bundles.APP_STORE
	if Typed.whole_number(item.get("balance")): kept.balance = Typed.as_int(item.balance)
	return kept

## One credited purchase as kept, or {}.
static func checked_receipt(item: Variant) -> Dictionary:
	if not item is Dictionary or not str(item.get("bundle", "")) in Bundles.ids(): return {}
	for field: String in ["pollen", "first_gift", "purchased_at", "usd_cents"]:
		if not Typed.whole_number(item.get(field)) or float(item.get(field)) < 0.0: return {}
	var order: Variant = item.get("order", "")
	if not order is String or (not order.is_empty() and _order.search(order) == null): return {}
	var kept := {"bundle": str(item.bundle), "pollen": Typed.as_int(item.pollen), "first_gift": Typed.as_int(item.first_gift), "order": order,
		"purchased_at": Typed.as_int(item.purchased_at), "usd_cents": Typed.as_int(item.usd_cents)}
	# An App Store purchase names its store, so its receipt says "App Store transaction".
	if item.get("store") == Bundles.APP_STORE: kept.store = Bundles.APP_STORE
	# A kept receipt also has the balance its answer gave.
	if Typed.whole_number(item.get("balance")): kept.balance = Typed.as_int(item.balance)
	return kept

func _entry(context: Dictionary, create: bool = false) -> Dictionary:
	var key := Wardrobe.scope_key(str(context.server), str(context.owner))
	if not _scopes.has(key):
		if not create: return {}
		_scopes[key] = {"pending": false, "empty": 0, "since": 0, "failed": "", "unseen": [], "unseen_fruits": [], "awaited": {}, "owed": false, "bought_at": 0, "got": [], "quiet": false}
	return _scopes[key]

func _request(method: int, route: String, body: Dictionary) -> Dictionary:
	var response: Variant
	if _transport.is_valid(): response = await _transport.call(method, route, body)
	elif is_instance_valid(_api): response = await _api.request_json(method, route, body)
	return response if response is Dictionary else {"ok": false, "code": "invalid_response"}

## Forgets everything kept for a player on every server (account deletion).
## False when the file, or a damaged copy of it kept aside, could not be changed (services/deleted_identity_stores.gd tries again).
func clear_owner(owner: String) -> bool:
	for key: String in _scopes.keys():
		if key.get_slice("|", 1) == owner: _scopes.erase(key)
	# Written even when nothing changed: a damaged file read as empty, and the
	# copy of it kept aside (AtomicFile.read_json), hold every player's bundle claims here.
	var saved := _save()
	return AtomicFile.remove_unreadable(path) and saved

func _load() -> void:
	_scopes = {}
	var parsed: Variant = AtomicFile.read_json(path, func(value: Variant) -> bool:
		return value is Dictionary and Typed.equal(value.get("schema_version"), VERSION) and value.get("scopes") is Dictionary)
	if not parsed is Dictionary: return
	for key: Variant in parsed.scopes:
		var value: Variant = parsed.scopes[key]
		if not key is String or not key.contains("|") or not value is Dictionary: continue
		var unseen: Array = []
		for item: Variant in (value.unseen if value.get("unseen") is Array else []):
			var kept := checked_receipt(item)
			if not kept.is_empty(): unseen.append(kept)
		var unseen_fruits: Array = []
		for item: Variant in (value.unseen_fruits if value.get("unseen_fruits") is Array else []):
			var kept := checked_fruit_receipt(item)
			if not kept.is_empty(): unseen_fruits.append(kept)
		var waits := {}
		var listed: Variant = value.get("awaited")
		if listed is Dictionary:
			for bundle: Variant in listed:
				var count := Typed.as_int(listed[bundle], 0)
				if (str(bundle) in Bundles.ids() or str(bundle) in Bundles.ids(Bundles.FRUITS)) and count > 0: waits[str(bundle)] = mini(count, MAX_UNSEEN)
		var got: Array = (value.got if value.get("got") is Array else []).filter(func(order: Variant) -> bool: return order is String and _order.search(order) != null)
		_scopes[key] = {"bought_at": maxi(0, Typed.as_int(value.get("bought_at"), 0)), "got": got.slice(-MAX_GOT), "quiet": Typed.equal(value.get("quiet"), true), "awaited": waits, "owed": Typed.equal(value.get("owed"), true), "pending": Typed.equal(value.get("pending"), true), "empty": clampi(Typed.as_int(value.get("empty"), 0), 0, MAX_EMPTY), "since": maxi(0, Typed.as_int(value.get("since"), 0)), "failed": str(value.get("failed")) if str(value.get("failed", "")) in FAILURES else "",
			"unseen": unseen.slice(-MAX_UNSEEN), "unseen_fruits": unseen_fruits.slice(-MAX_UNSEEN)}
		# A claim the old app left open has no `bought_at`: count from its mark, never from the start of time.
		var entry: Dictionary = _scopes[key]
		if entry.bought_at == 0 and (entry.pending or not str(entry.failed).is_empty()):
			entry.bought_at = entry.since if entry.since > 0 else _now()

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
