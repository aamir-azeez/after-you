extends SceneTree
## What a failed purchase says (services/purchase_errors.gd), a paid claim that gives up (services/bundle_claims.gd
## failure_code and retry: never silent, kept on disk, cleared by a credit), and the Contact us draft
## (services/contact_us.gd, presentation/kit/contact_button.gd): app version, platform and a short reference,
## never the full player id.
const PurchaseErrors = preload("res://services/purchase_errors.gd")
const BundleClaims = preload("res://services/bundle_claims.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const ContactUs = preload("res://services/contact_us.gd")
const ContactButton = preload("res://presentation/kit/contact_button.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

const ME := "bbbbbbbbbbbbbbbbbbbbbb"
const SERVER := "https://purchase-errors.example.test"

class Fake:
	extends RefCounted
	var replies: Array = []
	func call_it(_method: int, _route: String, _body: Dictionary) -> Dictionary:
		return replies.pop_front() if not replies.is_empty() else {"ok": false, "code": "connection_interrupted"}

var checks := 0
var failures := 0
var _paths: Array[String] = []
var _opened: Array[String] = []

func _initialize() -> void: _run.call_deferred()
func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay: failures += 1; push_error(message)

func _run() -> void:
	_mapping()
	await _claims()
	await _contact()
	for path in _paths:
		for suffix in ["", ".tmp"]: DirAccess.remove_absolute(path + suffix)
	print("PURCHASE ERRORS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _mapping() -> void:
	var cases := {
		"revenuecat_PaymentPendingError": PlayerCopy.PURCHASE_FAILED_PENDING, "revenuecat_20": PlayerCopy.PURCHASE_FAILED_PENDING,
		"revenuecat_ProductAlreadyPurchasedError": PlayerCopy.PURCHASE_FAILED_OWNED, "revenuecat_6": PlayerCopy.PURCHASE_FAILED_OWNED,
		"revenuecat_NetworkError": PlayerCopy.PURCHASE_FAILED_NETWORK, "revenuecat_10": PlayerCopy.PURCHASE_FAILED_NETWORK, "revenuecat_35": PlayerCopy.PURCHASE_FAILED_NETWORK,
		"revenuecat_StoreProblemError": PlayerCopy.PURCHASE_FAILED_STORE, "revenuecat_ProductNotAvailableForPurchaseError": PlayerCopy.PURCHASE_FAILED_STORE, "revenuecat_23": PlayerCopy.PURCHASE_FAILED_STORE,
		"revenuecat_SomethingNew": PlayerCopy.PURCHASE_FAILED_OTHER,
	}
	for code: String in cases:
		_check(PurchaseErrors.line(code, "purchase_package", false, "native line") == cases[code], "%s says its own line" % code)
	_check(PurchaseErrors.line("revenuecat_PurchaseCancelledError", "purchase_package", true, "native") == PlayerCopy.MAIN_B621C76A2638, "A cancel is the quiet line")
	_check(PurchaseErrors.line("revenuecat_NetworkError", "get_offerings", false, "") == PlayerCopy.PURCHASE_READ_NETWORK, "A price read that can't reach the store does not talk about a charge")
	_check(PurchaseErrors.line("activity_unavailable", "purchase_package", false, "Reopen the app before trying again.") == "Reopen the app before trying again.", "A code of ours keeps its own plain line")
	_check(PurchaseErrors.not_found_line("purchase_package") == PlayerCopy.PURCHASE_PAID_NOT_UNLOCKED and PurchaseErrors.not_found_line("restore_purchases") == PlayerCopy.MAIN_FF5EB2A130CC, "Paid but not unlocked points to Restore; a restore that finds nothing says so")
	for text: String in [PlayerCopy.PURCHASE_FAILED_PENDING, PlayerCopy.PURCHASE_FAILED_OTHER, PlayerCopy.PURCHASES_49387E2DE82E, PlayerCopy.PURCHASE_STORE_OFF, PlayerCopy.PURCHASES_79A34D6B63D8]:
		_check(not text.contains("Google Play") and not text.contains("build") and not text.contains("configured") and not text.contains("—"), "No store name or developer word: " + text)

func _path(stem: String) -> String:
	var path := "user://test-purchase-errors-%s-%s.json" % [stem, Crypto.new().generate_random_bytes(6).hex_encode()]
	_paths.append(path)
	return path

func _claims_for(fake: Fake, path: String = "") -> RefCounted:
	var store: RefCounted = Wardrobe.new(_path("wardrobe"))
	var wallet: RefCounted = PollenWallet.new(_path("wallet"))
	store.set_enabled(SERVER, ME, true, true, true)
	wallet.set_enabled(SERVER, ME, true)
	var claims: RefCounted = BundleClaims.new(path if not path.is_empty() else _path("claims"), store, wallet, FruitWallet.new(_path("fruits")))
	claims.connect_to(null, func() -> Dictionary: return {"server": SERVER, "owner": ME}, fake.call_it)
	return claims

static func _empty_answer() -> Dictionary:
	return {"ok": true, "status": 200, "data": {"schema_version": 1.0, "balance": 9000.0, "pending": false, "credited": [], "refunded": []}}

static func _credited_answer() -> Dictionary:
	var receipt := {"bundle": "pinch", "pollen": 5000.0, "first_gift": 0.0, "order": "GPA.1234-5678-9012-34567", "purchased_at": 1.8e12, "usd_cents": 149.0}
	return {"ok": true, "status": 200, "data": {"schema_version": 1.0, "balance": 14000.0, "pending": false, "credited": [receipt], "refunded": []}}

func _claims() -> void:
	var fake := Fake.new()
	var claims := _claims_for(fake)
	_check(claims.failure_code().is_empty(), "A fresh claim has not given up")
	# A refusal of the claim itself ends it, and says so.
	claims.mark_pending()
	fake.replies = [{"ok": false, "status": 400, "code": "invalid_pollen_bundle_claim"}]
	await claims.flush()
	_check(not claims.pending() and claims.failure_code() == "claim_refused", "A refused claim is a visible give-up, not a silent stop")
	var reloaded := _claims_for(fake, claims.path)
	_check(reloaded.failure_code() == "claim_refused", "The give-up is kept on disk")
	# Try again: one more answer; nothing found gives up again, a credit clears it.
	fake.replies = [_empty_answer()]
	await claims.retry()
	_check(claims.failure_code() == "claim_not_found" and not claims.pending(), "Try again that still finds nothing gives up again, in one answer")
	fake.replies = [_credited_answer()]
	await claims.retry()
	_check(claims.failure_code().is_empty() and claims.unseen().size() == 1 and not claims.pending(), "Try again that is credited clears the give-up and keeps the receipt")
	# Twelve empty answers give up.
	var patient := _claims_for(fake)
	patient.mark_pending()
	for i in range(BundleClaims.MAX_EMPTY):
		_check(patient.failure_code().is_empty(), "Still waiting after %d empty answers" % i)
		fake.replies = [_empty_answer()]
		await patient.flush()
	_check(patient.failure_code() == "claim_not_found", "Twelve empty answers give up visibly")
	# A new purchase starts clean.
	patient.mark_pending()
	_check(patient.failure_code().is_empty() and patient.pending(), "A new purchase clears the old give-up and waits")
	# A friend code's one-off claim that is refused has no purchase to lose.
	var friend := _claims_for(fake)
	fake.replies = [{"ok": false, "status": 400, "code": "invalid_pollen_bundle_claim"}]
	await friend.claim_once()
	_check(friend.failure_code().is_empty(), "A one-off claim with no waiting purchase never shows a give-up")
	# A waiting claim older than its days gives up too.
	var old := _claims_for(fake)
	old.mark_pending()
	old._entry(old.scope()).since = int(Time.get_unix_time_from_system()) - (BundleClaims.MARK_DAYS + 1) * 86400
	_check(old.failure_code() == "claim_expired" and not old.pending(), "A claim that waited past its days gives up visibly")
	# Server pauses and a changed device are not give-ups.
	var paused := _claims_for(fake)
	paused.mark_pending()
	fake.replies = [{"ok": false, "status": 503, "code": "pollen_bundles_disabled"}]
	await paused.flush()
	_check(paused.pending() and paused.failure_code().is_empty(), "A server pause keeps waiting and is not a give-up")

func _contact() -> void:
	var player := "cccccccccccccccccccccc"
	var ref := ContactUs.ref_for("claim_refused", player)
	_check(ref.begins_with("claim_refused-") and not ref.contains(player) and ref.length() == "claim_refused-".length() + ContactUs.HASH_LENGTH, "The reference is the code and a short hash, never the player id: " + ref)
	_check(ContactUs.ref_for("", "") == "", "No code and no id make no reference")
	var body := ContactUs.body(ref, "9.9.9", "TestOS")
	_check(body.begins_with("\n\n") and body.contains("App version: 9.9.9") and body.contains("Platform: TestOS") and body.contains("Reference: " + ref) and not body.contains(player), "The body leaves a blank line, then version, platform and reference: " + body)
	var link := ContactUs.mailto(ref, "9.9.9", "TestOS")
	_check(link.begins_with("mailto:" + ContactUs.ADDRESS + "?subject=After%20You%20help&body=") and not link.contains(player), "The mail link has the subject and no player id: " + link)
	ContactUs.opener = func(url: String) -> int:
		_opened.append(url)
		return ERR_UNAVAILABLE
	var button: ContactButton = ContactButton.new(ref)
	root.add_child(button)
	button.press()
	_check(_opened.size() == 1 and _opened[0].contains(ref) and button.address.visible and button.note.visible and button.address.text == ContactUs.ADDRESS, "When no mail app opens, the address shows as text")
	ContactUs.opener = func(url: String) -> int:
		_opened.append(url)
		return OK
	button.press()
	_check(_opened.size() == 2 and not button.address.visible and not button.note.visible, "When mail opens, the address hides again")
	button.set_reference("other")
	button.press()
	_check(_opened[2].contains("other"), "A new failing code goes in the next draft")
	ContactUs.opener = Callable()
	button.queue_free()
	await process_frame
