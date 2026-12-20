extends SceneTree

const Main = preload("res://main.gd")
const Purchases = preload("res://services/purchases.gd")
const Access = preload("res://services/chapter_access.gd")
const Storage = preload("res://services/local_save.gd")
const Session = preload("res://services/purchase_session.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const LOCKED := {"purchase_mode":"tester_only","entitlement_id":"full_journey","revenuecat_public_key":""}
const GITHUB := {"purchase_mode":"github","entitlement_id":"full_journey","revenuecat_public_key":""}
const OLD := {"schema_version":1,"mode":"google_play","entitlements":{"full_journey":{"active":true,"store":"PLAY_STORE"}}}
var checks := 0
var failures := 0
var path := "user://github-access-%d.json" % Time.get_ticks_usec()

class Probe extends Purchases:
	var connects := 0
	func _connect_native() -> bool:
		connects += 1
		return false

class Screen extends Main:
	var play_links := 0
	func _open_google_play() -> void: play_links += 1

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280,720)
	await _provider_boundary()
	await _menu_boundary(LOCKED)
	await _menu_boundary(GITHUB)
	Session.suspend_shared(true)
	await create_timer(0.15).timeout
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	print("GITHUB ACCESS: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _provider_boundary() -> void:
	for configuration: Dictionary in [LOCKED, GITHUB, {"purchase_mode":"google_play","entitlement_id":"full_journey","revenuecat_public_key":"goog_mismatched_key"}, {}]:
		var service := Probe.new()
		service._configuration = configuration.duplicate(true)
		root.add_child(service)
		var initial := service.connects
		var errors: Array = []
		var results: Array = []
		service.failed.connect(func(id,operation,code,_message,_cancelled): errors.append([id,operation,code]))
		service.completed.connect(func(id,operation,_payload): results.append([id,operation]))
		service.customer_info = OLD.duplicate(true)
		_check(not service.has_entitlement() and not service.is_available(), "Old SDK cache and native availability cannot unlock a restricted configuration")
		var requests := [service.configure_store("goog_retired_key","P".repeat(22),"google_play"),service.fetch_offerings(),service.refresh_customer_info(),service.purchase("journey","lifetime"),service.restore()]
		service._on_result(requests[-1],"restore_purchases",JSON.stringify(OLD))
		service._on_customer_info(JSON.stringify(OLD))
		await process_frame
		_check(errors.size() == 5 and results.is_empty() and service.connects == initial, "Configure, offers, refresh, buy and restore all settle without entering the native store")
		for error: Array in errors: _check(error[2] == "store_disabled", "Restricted provider request fails explicitly")
		_check(not service.has_entitlement() and service._pending.is_empty(), "Late old restore and customer-info callbacks leave access closed")
		service.queue_free()
		await process_frame
	var store := Purchases.new()
	store._configuration = LOCKED.duplicate(true)
	store.customer_info = OLD.duplicate(true)
	var gate := Access.new()
	gate.purchase_service_factory = func(): return store
	root.add_child(gate)
	gate.check_access()
	await process_frame
	_check(gate.state == "hold" and not gate.is_granted(), "Direct paid scene admission rejects retained access")
	gate.set_backgrounded(true)
	gate.set_backgrounded(false)
	await process_frame
	_check(not gate.is_granted(), "Returning from background does not restore the retired store grant")
	gate.queue_free()
	await process_frame

func _menu_boundary(configuration: Dictionary) -> void:
	var screen := Screen.new()
	screen.saves = Storage.new(path)
	root.add_child(screen)
	screen.set_process(false)
	screen.set_physics_process(false)
	screen.world.set_process(false)
	screen.config.merge(configuration,true)
	screen.purchases._configuration = configuration.duplicate(true)
	screen.purchases.customer_info = OLD.duplicate(true)
	var before := screen.saves.data.duplicate(true)
	screen.store_flow.show_paywall()
	_check(screen.mode == "paywall", "A retained buyer reaches the paywall")
	_check(_has_text(screen.overlay,PlayerCopy.PURCHASE_STORE_OFF),"The paywall says purchases are off in this version")
	_check(_button(screen.overlay,"Get it on Google Play") != null and _button(screen.overlay,"Tester code") == null, "Restricted paywall offers the store download and no code")
	_check(_button(screen.overlay,"Restore purchases") == null and _button(screen.overlay,"Retry store") == null, "Restricted paywall offers no retired free store actions")
	_button(screen.overlay,"Get it on Google Play").pressed.emit()
	_check(screen.play_links == 1, "The visible access action invokes its real controller route")
	var old_package := {"offering_id":"old","id":"old","price":"Free","period":"month"}
	screen.store_flow.purchase_offer = {"offering_id":"old","packages":[old_package]}
	screen.store_flow._buy_full_journey(old_package)
	await screen.store_flow.restore_purchases()
	await screen.store_flow._load_store()
	await screen.store_flow.configure_purchases(true)
	screen.store_flow.purchase_completed("old","configure",OLD)
	_check(not screen.store_flow.store_configured and not screen.store_flow.store_action_pending and screen.purchases._pending.is_empty(), "Direct old store controller actions cannot configure or buy")
	screen.store_flow._show_store_offer()
	_check(_button(screen.overlay,"Get it on Google Play") != null, "An old offering callback cannot recreate the free checkout")
	_check(screen.saves.data == before, "Denied access preserves the complete local saved game")
	screen.journey_flow.show_journey()
	_check(screen.mode == "journey", "The free chapters remain open")
	screen.queue_free()
	await process_frame
	await process_frame

func _button(node: Node, label: String) -> Button:
	if node is Button and node.text == label: return node
	for child: Node in node.get_children():
		var found := _button(child,label)
		if found != null: return found
	return null

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func _has_text(node: Node, text: String) -> bool:
	if node is Label and node.text == text: return true
	for child: Node in node.get_children():
		if _has_text(child,text): return true
	return false
