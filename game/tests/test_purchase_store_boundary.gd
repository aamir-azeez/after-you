extends SceneTree

const Purchases = preload("res://services/purchases.gd")
const WrongTypes = preload("res://tests/wrong_types.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	var play := {"purchase_mode":"google_play", "entitlement_id":"full_journey_play"}
	var github := {"purchase_mode":"github", "entitlement_id":"full_journey"}
	var payload := {"schema_version":1,"mode":"google_play","entitlements":{
		"full_journey":{"active":true,"store":"PLAY_STORE"},
		"full_journey_play":{"active":true,"store":"PLAY_STORE","product_id":"after_you_full_journey","sandbox":false}}}
	_check(Purchases.entitled_for_configuration(payload, play), "Actual Play store entitlement is eligible")
	payload.entitlements.full_journey_play.sandbox = true
	_check(Purchases.entitled_for_configuration(payload, play), "Play license test stays a Play store purchase")
	payload.entitlements.full_journey_play.product_id = "other_product"
	_check(not Purchases.entitled_for_configuration(payload, play), "Wrong Play product cannot unlock")
	payload.entitlements.full_journey_play.product_id = "after_you_full_journey"
	for store in ["PROMOTIONAL", "UNKNOWN_STORE", "APP_STORE", ""]:
		payload.entitlements.full_journey_play.store = store
		_check(not Purchases.entitled_for_configuration(payload, play), "Other store cannot unlock Play")
	payload.entitlements.full_journey_play.store = "PLAY_STORE"
	payload.mode = "app_store"
	_check(not Purchases.entitled_for_configuration(payload, play), "Wrong configured native mode cannot unlock")
	payload.mode = "google_play"
	payload.entitlements.erase("full_journey_play")
	_check(not Purchases.entitled_for_configuration(payload, play), "Existing demo buyer cannot unlock Play")
	_check(not Purchases.entitled_for_configuration(payload, github), "A Play-mode response cannot grant access in the GitHub APK")
	_check(not Purchases.entitled_for_configuration(payload, {"purchase_mode":"tester_only","entitlement_id":"full_journey"}), "Tester-only configuration ignores purchases")
	_check(not Purchases.entitled_for_configuration(payload, {"purchase_mode":"google_play","entitlement_id":"full_journey"}), "Misconfigured Play entitlement fails closed")
	_check(not Purchases.entitled_for_configuration(payload, {}), "Missing configuration fails closed")
	var service := Purchases.new()
	service._configuration = play
	service.customer_info = payload
	_check(not service.has_entitlement("full_journey"), "Explicit old entitlement cannot bypass store boundary")
	service.free()
	_github_boundary(github, play)
	print("Purchase store boundary: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _github_boundary(github: Dictionary, play: Dictionary) -> void:
	var payload := {"schema_version":1,"mode":"google_play","entitlements":{
		"full_journey":{"active":true,"store":"PLAY_STORE","product_id":Purchases.PLAY_PRODUCT},
		"full_journey_play":{"active":true,"store":"PLAY_STORE","product_id":Purchases.PLAY_PRODUCT}}}
	_check(not Purchases.store_enabled(github) and not Purchases.entitled_for_configuration(payload, github), "The GitHub APK has no store and no receipt unlocks it")
	for variant: Dictionary in WrongTypes.variants(play):
		_check(not Purchases.store_enabled(variant.value) and not Purchases.review_candidate(payload, variant.value), "A configuration with a wrongly typed field enables no store: " + variant.path)
	var service := Purchases.new()
	service._configuration = github
	service.customer_info = payload
	_check(not service.has_entitlement("full_journey") and not service.has_entitlement("full_journey_play"), "No entitlement lookup unlocks the GitHub APK")
	service.free()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
