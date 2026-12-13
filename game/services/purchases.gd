class_name PurchaseService
extends Node
const PlayerCopy = preload("res://presentation/player_copy.gd")
## RevenueCat facade for the Android and iOS plugins. Desktop builds report unavailable;
## they never simulate a purchase.

signal completed(request_id: String, operation: String, payload: Dictionary)
signal failed(request_id: String, operation: String, code: String, message: String, cancelled: bool)
signal customer_info_changed(payload: Dictionary)
signal review_verification_started(request_id: String)

const ReviewAccess = preload("res://services/review_access.gd")
const PurchaseSession = preload("res://services/purchase_session.gd")
const NativeBridge = preload("res://services/native_bridge.gd")
const PlatformSupport = preload("res://services/platform_support.gd")
const Typed = preload("res://services/typed_values.gd")
const StoreCurrency = preload("res://services/store_currency.gd")
## Full Journey is sold as a monthly or yearly subscription. The earlier
## one-time products stay admitted so anyone who bought them keeps access.
const PLAY_PRODUCT := "after_you_full_journey"
const TEST_PRODUCT := "full_journey_lifetime"
const PLAY_SUBSCRIPTIONS: Array[String] = ["after_you_full_journey_monthly", "after_you_full_journey_yearly"]
const TEST_SUBSCRIPTIONS: Array[String] = ["full_journey_monthly", "full_journey_yearly"]
## Store package types in display order, with the billing period each one names.
const SUBSCRIPTION_PERIODS := {"MONTHLY": "month", "ANNUAL": "year"}
const PLAY_SUBSCRIPTIONS_URL := "https://play.google.com/store/account/subscriptions?package=com.aamirazeez.afteryou"
## App Store subscriptions in the same group. There is no one-time product on iOS.
const APP_STORE_SUBSCRIPTIONS: Array[String] = ["after_you_full_journey_monthly_ios", "after_you_full_journey_yearly_ios"]
const APP_STORE_SUBSCRIPTIONS_URL := "https://apps.apple.com/account/subscriptions"

var customer_info: Dictionary = {}
var offerings: Dictionary = {}
var _native: Object
var native_factory: Callable
var _session: Node
var _session_generation := -1
var _session_identity_generation := -1
var _pending: Dictionary = {}
var _configuration: Dictionary = read_configuration()
var review_access_factory: Callable
var _review_access: Node
var _review_payload: Dictionary = {}
var _review_generation := 0
var _backgrounded := false

static func read_configuration() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://app_config.json"))
	return parsed if parsed is Dictionary else {}

func _ready() -> void:
	_connect_native()

## Google Play runs everywhere but iOS (desktop builds stand in for Android), the App Store
## only on iOS, and RevenueCat's Test Store on both phones.
static func store_enabled(configuration: Dictionary) -> bool:
	var mode: Variant = configuration.get("purchase_mode")
	var entitlement: Variant = configuration.get("entitlement_id")
	if Typed.equal(mode, "google_play"): return Typed.equal(entitlement, "full_journey_play") and not PlatformSupport.is_ios()
	if Typed.equal(mode, "app_store"): return Typed.equal(entitlement, "full_journey_play") and PlatformSupport.is_ios()
	return Typed.equal(mode, "test_store") and Typed.equal(entitlement, "full_journey")

## The one rule every paid-content surface asks: true only on iOS while this build sells
## nothing (no App Store or Test Store configuration, or no store key). App Review rejects
## locked content that can't be bought, so such a build lists only the free chapters. It
## reads the configuration alone, so a screen never redraws mid-session. Android, desktop
## and iOS with a store are unchanged. Joining a friend's room is not a paid surface.
static func paid_content_hidden(configuration: Dictionary) -> bool:
	if not PlatformSupport.is_ios(): return false
	return not store_enabled(configuration) or str(configuration.get("revenuecat_public_key", "")).is_empty()

## Where a subscriber manages the subscription, or "" when the store has no such page.
static func subscriptions_url(configuration: Dictionary) -> String:
	if not store_enabled(configuration): return ""
	match configuration.get("purchase_mode"):
		"google_play": return PLAY_SUBSCRIPTIONS_URL
		"app_store": return APP_STORE_SUBSCRIPTIONS_URL
	return ""

func _connect_native() -> bool:
	if not store_enabled(_configuration): return false
	if is_instance_valid(_session): return true
	if _native == null:
		if native_factory.is_valid(): _native = native_factory.call()
		else: _native = NativeBridge.singleton("purchases")
		if _native == null: return false
	_session = PurchaseSession.shared(get_tree(), _native)
	_session_identity_generation = _session.identity_generation()
	_session.request_result.connect(_on_result)
	_session.request_error.connect(_on_error)
	_session.customer_info_updated.connect(_on_customer_info)
	return true

func bind_session(owner: String, token: String) -> void:
	if _connect_native() and is_instance_valid(_session):
		_session.bind_context(_configuration, owner, token)
		_session_identity_generation = _session.identity_generation()

static func suspend_session(clear: bool) -> void:
	PurchaseSession.suspend_shared(clear)
	if clear: ReviewAccess.forget_shared()

func invalidate_session_reads() -> void:
	if is_instance_valid(_session): _session.invalidate()
	ReviewAccess.forget_shared()

func is_available() -> bool:
	return store_enabled(_configuration) and _connect_native()

func configure_store(public_key: String, player_id: String, mode: String) -> String:
	return _request("configure", [public_key, player_id, mode])

func fetch_offerings() -> String:
	return _request("get_offerings", [])

func refresh_customer_info() -> String:
	return _request("get_customer_info", [])

func refresh_customer_info_fresh() -> String:
	ReviewAccess.forget_shared()
	return _request("get_customer_info", [], true)

func purchase(offering_id: String, package_id: String) -> String:
	return _request("purchase_package", [offering_id, package_id])

func restore() -> String:
	return _request("restore_purchases", [])

func has_entitlement(entitlement_id: String = "") -> bool:
	if is_instance_valid(_session) and not _session.accepts(_configuration, _session_generation, _session_identity_generation): return false
	if not entitlement_id.is_empty() and not Typed.equal(entitlement_id, _configuration.get("entitlement_id", "")):
		return false
	return entitled_payload(customer_info)

func entitled_payload(payload: Dictionary) -> bool:
	if is_instance_valid(_session) and not _session.accepts(_configuration, _session_generation, _session_identity_generation): return false
	return entitled_for_configuration(payload, _configuration) or (not _backgrounded and not _review_payload.is_empty() and payload == _review_payload and review_candidate(payload, _configuration))

func needs_review_verification() -> bool:
	return review_candidate(customer_info, _configuration)

func invalidate_review_access() -> void:
	_review_generation += 1
	_review_payload.clear()
	# The shared verifier may be serving another scene. Local generations already
	# reject this caller's late reply; scene destruction must not cancel peers.
	if is_instance_valid(_review_access) and not _review_access is ReviewAccess: _review_access.invalidate()

static func review_candidate(payload: Dictionary, configuration: Dictionary) -> bool:
	if not Typed.equal(configuration.get("purchase_mode"), "google_play") or not Typed.equal(configuration.get("entitlement_id"), "full_journey_play") or not Typed.equal(payload.get("schema_version"), 1) or not Typed.equal(payload.get("mode"), "google_play"): return false
	var entries: Variant = payload.get("entitlements")
	if not entries is Dictionary: return false
	var entry: Variant = entries.get("full_journey_play")
	return entry is Dictionary and entry.get("active") is bool and entry.active and entry.get("store") == "PROMOTIONAL"

static func entitled_for_configuration(payload: Dictionary, configuration: Dictionary) -> bool:
	if not store_enabled(configuration): return false
	var entries: Variant = payload.get("entitlements", {})
	if not entries is Dictionary: return false
	var entry: Variant = entries.get(configuration.get("entitlement_id"), {})
	if not entry is Dictionary or not entry.get("active") is bool or not entry.active: return false
	# The SDK reports an active subscription through its paid period and any
	# store grace period, and inactive once it lapses, so no clock check here.
	if not admitted_product(entry.get("product_id"), configuration): return false
	if Typed.equal(configuration.get("purchase_mode"), "test_store"):
		return payload.get("schema_version") == 1 and payload.get("mode") == "test_store" and entry.get("store") == "TEST_STORE"
	if Typed.equal(configuration.get("purchase_mode"), "app_store"):
		return payload.get("schema_version") == 1 and payload.get("mode") == "app_store" and entry.get("store") == "APP_STORE"
	# Promotional reviewer access requires its separate authenticated check.
	# Test Store receipts never unlock the Google Play configuration.
	return Typed.equal(payload.get("schema_version"), 1) and Typed.equal(payload.get("mode"), "google_play") and Typed.equal(entry.get("store"), "PLAY_STORE")

## Google Play subscription IDs can arrive as "product" or "product:base_plan".
static func store_product(product_id: Variant) -> String:
	return str(product_id).get_slice(":", 0) if product_id is String else ""

static func subscription_products(configuration: Dictionary) -> Array[String]:
	if Typed.equal(configuration.get("purchase_mode"), "app_store"): return APP_STORE_SUBSCRIPTIONS
	return TEST_SUBSCRIPTIONS if Typed.equal(configuration.get("purchase_mode"), "test_store") else PLAY_SUBSCRIPTIONS

static func admitted_product(product_id: Variant, configuration: Dictionary) -> bool:
	var product := store_product(product_id)
	if product.is_empty(): return false
	if Typed.equal(configuration.get("purchase_mode"), "app_store"): return product in APP_STORE_SUBSCRIPTIONS
	return product == (TEST_PRODUCT if Typed.equal(configuration.get("purchase_mode"), "test_store") else PLAY_PRODUCT) or product in subscription_products(configuration)

## Why hosting a Full Journey chapter is locked: "" when it is open,
## HOSTING_NEEDS_TESTER_CODE when this GitHub Test Store build's purchase unlocked
## solo only, otherwise HOSTING_NEEDS_FULL_JOURNEY. An accepted tester code opens
## hosting in every build. The one rule every hosting lock and its message read.
const HOSTING_NEEDS_TESTER_CODE := "tester_code"
const HOSTING_NEEDS_FULL_JOURNEY := "full_journey"
static func hosting_lock_reason(configuration: Dictionary, owned: bool, tester_active: bool) -> String:
	if tester_active: return ""
	if Typed.equal(configuration.get("purchase_mode"), "test_store"):
		return HOSTING_NEEDS_TESTER_CODE if owned else HOSTING_NEEDS_FULL_JOURNEY
	return "" if owned else HOSTING_NEEDS_FULL_JOURNEY

## True when the owned Full Journey is a subscription, so the player can manage it.
static func subscribed_for_configuration(payload: Dictionary, configuration: Dictionary) -> bool:
	if not entitled_for_configuration(payload, configuration): return false
	var entry: Dictionary = payload.entitlements[configuration.entitlement_id]
	return store_product(entry.get("product_id")) in subscription_products(configuration)

static func select_subscription_offer(payload: Dictionary, configuration: Dictionary) -> Dictionary:
	# Read the native formatter's real schema from the current offering only.
	# Keep the monthly and yearly packages for admitted subscription products;
	# a leftover one-time package is never offered again.
	var current_id: String=str(payload.get("current_id",""))
	for entry: Variant in payload.get("offerings",[]):
		if not entry is Dictionary or str(entry.get("id",""))!=current_id:
			continue
		var packages: Array[Dictionary] = []
		for type: String in SUBSCRIPTION_PERIODS:
			for item: Variant in entry.get("packages",[]):
				if not item is Dictionary or not Typed.equal(item.get("type",""), type) or str(item.get("price","")).is_empty() or str(item.get("id","")).is_empty(): continue
				if not store_product(item.get("product_id")) in subscription_products(configuration): continue
				var selected: Dictionary=item.duplicate(true)
				selected["offering_id"]=current_id
				selected["period"]=SUBSCRIPTION_PERIODS[type]
				packages.append(selected)
				break
		return {"offering_id": current_id, "packages": packages} if not packages.is_empty() else {}
	return {}

func has_subscription() -> bool:
	return has_entitlement() and subscribed_for_configuration(customer_info, _configuration)

func _request(operation: String, arguments: Array, force: bool = false) -> String:
	if operation != "get_offerings": invalidate_review_access()
	if operation in ["purchase_package", "restore_purchases"]: ReviewAccess.forget_shared()
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	_pending[id] = operation
	if not store_enabled(_configuration):
		_store_disabled.call_deferred(id, operation)
		return id
	if not _connect_native():
		_unavailable.call_deferred(id, operation)
		return id
	_session.dispatch(id, operation, arguments, _configuration, force, _session_identity_generation, _session_generation)
	return id

func _store_disabled(id: String, operation: String) -> void:
	_on_error(id, operation, "store_disabled", store_unavailable_text(_configuration, PlayerCopy.PURCHASE_STORE_OFF), false)

## What a build that can't sell says about it. A free-chapters-only iOS build reuses its
## App Store wording, never the old free-chapter list; every other build says `elsewhere`.
static func store_unavailable_text(configuration: Dictionary, elsewhere: String) -> String:
	return PlayerCopy.PURCHASES_49387E2DE82E_IOS if paid_content_hidden(configuration) else elsewhere

func _unavailable(id: String, operation: String) -> void:
	_on_error(id, operation, "android_required", PlayerCopy.for_platform(PlayerCopy.PURCHASES_49387E2DE82E, PlayerCopy.PURCHASES_49387E2DE82E_IOS), false)

func _on_result(id: String, operation: String, payload_json: String) -> void:
	if not store_enabled(_configuration):
		_store_disabled(id, operation)
		return
	if _pending.get(id, "") != operation:
		return
	var parsed: Variant = JSON.parse_string(payload_json)
	if not parsed is Dictionary or not Typed.equal(parsed.get("schema_version", 0), 1):
		_on_error(id, operation, "invalid_native_response", PlayerCopy.PURCHASES_79A34D6B63D8, false)
		return
	_pending.erase(id)
	var session_generation: int = _session.current_generation() if is_instance_valid(_session) else -1
	if operation == "get_offerings":
		offerings = parsed
		StoreCurrency.note(parsed)
	else:
		customer_info = parsed
		_review_payload.clear()
		if review_candidate(parsed, _configuration):
			var generation := _review_generation
			review_verification_started.emit(id)
			if not is_instance_valid(_review_access):
				if review_access_factory.is_valid():
					_review_access = review_access_factory.call()
					add_child(_review_access)
				else: _review_access = ReviewAccess.shared(get_tree())
			var authorized: bool = await _review_access.verify(str(parsed.get("player_id", "")), str(_configuration.get("api_base_url", "")))
			if not is_inside_tree() or generation != _review_generation or customer_info != parsed or _backgrounded or (is_instance_valid(_session) and not _session.accepts(_configuration, session_generation, _session_identity_generation)):
				failed.emit(id, operation, "review_access_changed", PlayerCopy.PURCHASES_1A3E50F05727, false)
				return
			if authorized: _review_payload = parsed.duplicate(true)
		_session_generation = session_generation
		customer_info_changed.emit(customer_info)
	completed.emit(id, operation, parsed)

func _on_error(id: String, operation: String, code: String, message: String, cancelled: bool) -> void:
	if _pending.get(id, "") != operation:
		return
	_pending.erase(id)
	failed.emit(id, operation, code, message, cancelled)

func _on_customer_info(payload_json: String) -> void:
	if not store_enabled(_configuration): return
	if is_instance_valid(_session) and _session.identity_generation() != _session_identity_generation: return
	var parsed: Variant = JSON.parse_string(payload_json)
	if parsed is Dictionary and Typed.equal(parsed.get("schema_version", 0), 1):
		if parsed != customer_info:
			invalidate_review_access()
			ReviewAccess.forget_shared()
		customer_info = parsed
		if is_instance_valid(_session): _session_generation = _session.current_generation()
		customer_info_changed.emit(customer_info)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_backgrounded = true
		invalidate_review_access()
		ReviewAccess.forget_shared()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_backgrounded = false

func _exit_tree() -> void:
	invalidate_review_access()
