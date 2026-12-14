extends SceneTree

const Access = preload("res://services/chapter_access.gd")
const Purchases = preload("res://services/purchases.gd")
var checks := 0
var failures := 0

class Store extends Purchases:
	var requests: Array[String] = []
	func _connect_native() -> bool: return true
	func refresh_customer_info() -> String:
		var id := "access-%d" % requests.size()
		requests.append(id)
		return id
	func answer(id: String, active: bool) -> void:
		customer_info = {"schema_version": 1, "mode": "google_play", "entitlements": {"full_journey_play": {"active": active, "store": "PLAY_STORE", "product_id": Purchases.PLAY_PRODUCT}}}
		customer_info_changed.emit(customer_info)
		completed.emit(id, "get_customer_info", customer_info)
	func revoke() -> void:
		customer_info_changed.emit({"schema_version": 1, "entitlements": {}})

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	await _purchase_lifecycle()
	await _background_lifecycle()
	await _direct_desktop_fails_closed()
	print("CHAPTER ACCESS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _purchase_lifecycle() -> void:
	var store := Store.new()
	store._configuration = {"purchase_mode": "google_play", "entitlement_id": "full_journey_play"}
	var gate := Access.new()
	gate.purchase_service_factory = func(): return store
	root.add_child(gate)
	_check(not gate.is_granted(), "Premium admission starts closed before any journal is eligible to load")
	gate.check_access()
	_check(gate.state == "checking" and store.requests.size() == 1, "Admission asks for fresh provider information")
	gate.check_access()
	_check(store.requests.size() == 1, "Repeated scene checks coalesce while the request is pending")
	store.customer_info_changed.emit({"schema_version": 1, "entitlements": {"full_journey_play": {"active": true}}})
	_check(not gate.is_granted(), "Unsolicited active customer information never grants access")
	store.answer("unowned", true)
	_check(not gate.is_granted(), "Another request's completion cannot grant access")
	store.answer(store.requests[-1], false)
	_check(gate.state == "hold" and gate.reason == "purchase_required", "A nonbuyer remains held")
	gate.check_access()
	var expired: String = store.requests[-1]
	gate._deadline = Time.get_ticks_msec() - 1
	gate._process(0.0)
	_check(gate.state == "hold" and gate.reason == "timeout", "A lost provider callback has a bounded hold")
	store.answer(expired, true)
	_check(not gate.is_granted(), "Timed-out success cannot grant access later")
	gate.check_access()
	store.answer(store.requests[-1], true)
	_check(gate.is_granted() and gate.reason == "purchase", "Only the exact successful provider request admits a buyer")
	store.revoke()
	_check(not gate.is_granted() and gate.reason == "purchase_revoked", "Explicit entitlement loss immediately suspends admission")
	gate.check_access()
	var stale: String = store.requests[-1]
	gate.set_backgrounded(true)
	store.answer(stale, true)
	_check(not gate.is_granted() and gate.reason == "backgrounded", "A backgrounded scene ignores its former completion")
	gate.set_backgrounded(false)
	var count := store.requests.size()
	gate.set_backgrounded(false)
	_check(store.requests.size() == count and gate.state == "checking", "Foreground and paired focus events perform one fresh check")
	store.answer(stale, true)
	_check(not gate.is_granted(), "An earlier foreground generation cannot satisfy the current check")
	store.answer(store.requests[-1], true)
	_check(gate.is_granted(), "The current foreground result restores admission without controlling gameplay")
	gate.check_access()
	var review: String = store.requests[-1]
	store.review_verification_started.emit(review)
	_check(gate._deadline - Time.get_ticks_msec() > 29000, "Authenticated review verification receives the bounded extended deadline")
	store.failed.emit(review, "get_customer_info", "unavailable", "", false)
	_check(gate.state == "hold" and gate.reason == "provider_unavailable", "Provider failure remains closed and retryable")
	gate.check_access()
	var leaving: String = store.requests[-1]
	gate.close()
	store.answer(leaving, true)
	_check(not gate.is_granted() and gate.reason == "closed", "Closing invalidates late success before scene destruction")
	gate.queue_free()
	await process_frame

func _background_lifecycle() -> void:
	var store := Store.new()
	store._configuration = {"purchase_mode": "google_play", "entitlement_id": "full_journey_play"}
	var gate := Access.new()
	gate.purchase_service_factory = func(): return store
	gate.api_base_url = "https://example.invalid"
	root.add_child(gate)
	gate.check_access()
	var first: String = store.requests[-1]
	gate.set_backgrounded(true)
	store.answer(first, true)
	_check(not gate.is_granted() and gate.reason == "backgrounded", "A stale answer cannot unlock a backgrounded scene")
	gate.set_backgrounded(false)
	_check(gate.state == "checking" and store.requests.size() == 2, "Foreground asks for fresh provider information again")
	gate._deadline = Time.get_ticks_msec() - 1
	gate._process(0.0)
	_check(not gate.is_granted() and gate.reason == "timeout", "A timed-out provider answer fails closed")
	gate.queue_free()
	await process_frame

func _direct_desktop_fails_closed() -> void:
	var gate := Access.new()
	root.add_child(gate)
	gate.check_access()
	await process_frame
	_check(not gate.is_granted() and gate.state == "hold", "Using the admission service without a configured Android provider never invents an entitlement")
	gate.queue_free()
	await process_frame

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
