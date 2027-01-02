extends SceneTree

const Main = preload("res://tests/unlocked_main.gd")
const Storage = preload("res://services/local_save.gd")
const Purchases = preload("res://services/purchases.gd")
const Unlocks = preload("res://services/chapter_unlocks.gd")
const Index = preload("res://content/chapters/index.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const OWNER := "PPPPPPPPPPPPPPPPPPPPPP"
const TOKEN := "DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"
var checks := 0
var failures := 0
var path := "user://purchase-recovery-%d.json" % Time.get_ticks_usec()

class Store extends Purchases:
	var configure_calls := 0
	var offer_calls := 0
	var refresh_calls := 0
	func _connect_native() -> bool: return true
	func configure_store(_key: String, _owner: String, _mode: String) -> String:
		configure_calls += 1
		return "setup-%d" % configure_calls
	func fetch_offerings() -> String:
		offer_calls += 1
		return "offer-%d" % offer_calls
	func refresh_customer_info() -> String:
		refresh_calls += 1
		return "refresh-%d" % refresh_calls

class Screen extends Main:
	var opened := ""
	func _open_chapter_preview(scene: String, _replay_context: Dictionary = {}, _hard: Dictionary = {}) -> void: opened = scene

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var screen := Screen.new()
	screen.saves = Storage.new(path)
	screen.saves.data.settings.haptics = false
	_check(screen.saves.flush(), "The isolated store fixture starts with audio muted")
	root.add_child(screen)
	screen.set_physics_process(false)
	screen.set_process(false)
	screen.world.set_process(false)
	screen.purchases.queue_free()
	var store := Store.new()
	screen.purchases = store
	screen.add_child(store)
	store.completed.connect(screen.store_flow.purchase_completed)
	store.failed.connect(screen.store_flow.purchase_failed)
	screen.config.revenuecat_public_key = "goog_public_key"
	screen.config.purchase_mode = "google_play"
	screen.config.entitlement_id = "full_journey_play"
	store._configuration = {"purchase_mode":"google_play","entitlement_id":"full_journey_play"}
	screen.api.player_id = OWNER
	screen.api.device_token = TOKEN
	screen.identity_data = {"player_id":OWNER,"device_token":TOKEN}
	screen.identity_loading = false
	screen.identity_read_state = screen.IdentityReadState.LOADED
	store.customer_info = {"schema_version":1,"mode":"google_play","entitlements":{"full_journey_play":{"active":true,"store":"PLAY_STORE","product_id":"after_you_full_journey"}}}
	_check(store.has_entitlement(), "Fixture is an existing buyer with cached SDK information")
	screen.store_flow.configure_purchases()
	var old_request: String = screen.store_flow.store_configure_request
	store.failed.emit(old_request,"configure","network_error","Offline",false)
	_check(not screen.store_flow.store_configured and screen.store_flow.store_configure_request.is_empty(), "Failed offline setup settles without marking the store ready")
	screen.journey_flow.show_journey()
	screen.journey_flow.open_solo_chapter("long-way-home@4")
	# The paywall paints before its deferred store retry starts.
	await process_frame
	_check(screen.mode == "paywall" and store.configure_calls == 2 and screen.opened.is_empty(), "Cached buyer can retry setup from Long Way Home without restarting or bypassing admission")
	await screen.store_flow.resume_purchase_access()
	screen.store_flow._load_store()
	_check(store.configure_calls == 2, "Foreground and repeated retry coalesce while configuration is pending")
	store.completed.emit(old_request,"configure",store.customer_info)
	_check(not screen.store_flow.store_configured, "An expired earlier configure response cannot complete the new request")
	store.completed.emit(screen.store_flow.store_configure_request,"configure",store.customer_info)
	_check(screen.store_flow.identity_ready(), "Current-account configuration recovers after networking returns")
	screen.journey_flow.open_solo_chapter("long-way-home@4")
	_check(screen.opened == Main.ChapterRegistry.solo_scene("long-way-home@4"), "Recovered buyer opens through the normal independently checked scene gate")
	# The unlocked store's button opens what that level's chapter card opens. With no such level out, it opens the chapters.
	var pick := Unlocks.store_pick()
	var card_scene := "" if pick.is_empty() else Main.ChapterRegistry.solo_scene(pick)
	screen.opened = ""
	screen.store_flow._show_full_journey_unlocked()
	var enter := _button(screen.overlay, PlayerCopy.FULL_JOURNEY_TO_CHAPTERS if pick.is_empty() else str(Index.data(pick).store_button))
	_check(enter != null, "The card after a purchase has a way on")
	if enter != null: enter.pressed.emit()
	_check(screen.opened == card_scene and (not pick.is_empty() or screen.mode == "journey"), "And it leads to that level, or to the chapters")
	# A reconnect without an entitlement must not become a paid unlock.
	screen.opened = ""
	screen.store_flow.store_configured = false
	store.customer_info = {"schema_version":1,"entitlements":{}}
	screen._show_home()
	screen.application_backgrounded = true
	await screen.store_flow.resume_purchase_access()
	_check(store.configure_calls == 2, "Backgrounded application does not restart purchase setup")
	screen.application_backgrounded = false
	await screen.store_flow.resume_purchase_access()
	_check(store.configure_calls == 3, "Foreground retries idle incomplete initialization once")
	await screen.store_flow.resume_purchase_access()
	_check(store.configure_calls == 3, "Paired foreground events do not issue duplicate setup")
	store.completed.emit(screen.store_flow.store_configure_request,"configure",store.customer_info)
	screen.journey_flow.open_solo_chapter("long-way-home@4")
	_check(screen.opened.is_empty() and screen.mode == "paywall", "A recovered nonbuyer stays locked")
	# Recovery must not let an old identity's completion unlock the replacement.
	screen.store_flow.store_configured = false
	screen.store_flow.configure_purchases()
	var stale: String = screen.store_flow.store_configure_request
	screen.api.player_id = "N".repeat(22)
	screen.identity_restart_required = true
	store.customer_info = {"schema_version":1,"mode":"google_play","entitlements":{"full_journey_play":{"active":true,"store":"PLAY_STORE","product_id":"after_you_full_journey"}}}
	store.completed.emit(stale,"configure",store.customer_info)
	await screen.store_flow.resume_purchase_access()
	_check(not screen.store_flow.store_configured and not screen.store_flow.identity_ready() and store.configure_calls == 4, "Identity recovery rejects the previous account's completion and suppresses setup retries")
	screen.journey_flow.open_solo_chapter("long-way-home@4")
	_check(screen.opened.is_empty(), "Stale cached access never admits a recovered identity")
	# Keep the viewport available until deferred safe-area callbacks have drained.
	# queue_free disposes the tree after those calls; detaching first does not.
	screen.queue_free()
	await process_frame
	await process_frame
	await create_timer(0.15).timeout
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	print("PURCHASE RECOVERY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _button(node: Node, text: String) -> Button:
	for button: Button in node.find_children("*", "Button", true, false):
		if button.text == text: return button
	return null

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
