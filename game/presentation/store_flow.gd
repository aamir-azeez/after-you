extends Node
## The Full Journey store, paywall, purchase, restore and tester-code flow.
##
## Main hosts it as a child. The flow keeps its own state and screens, asks Main
## to navigate through the signals below, and reads Main only through this host
## contract (read at call time, so Main or a test can swap a service):
## - services: purchases, tester_access, config, api, saves (the restore purchase
##   mark), pollen_client
## - screen: mode, store_view_generation, application_backgrounded,
##   identity_restart_required, overlay
## - card kit: _card, _label, _paragraph, _button, _style, _screen_shell,
##   _replay_preview_thumb, _toast
## - identity and access rules: _ensure_identity, _relay_identity, _tester_context,
##   _tester_checks_enabled, _tester_active, _tester_owned, _store_owned,
##   _switched_off, _load_cached_tester,
##   _hosting_lock_reason, _store_identity_settled, _purchase_session_identity,
##   _chapter_unlocks
##
## Cancel rule: every host._card() and host._screen_shell() clears the overlay,
## which bumps host.store_view_generation. Each await here keeps the generation
## it started with and stops if it changed, so a late store or tester answer
## never draws over a screen the player has since opened.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const PaidThumbnails = preload("res://presentation/paid_level_thumbnails.gd")
const ChapterRegistry = preload("res://services/chapter_registry.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const PlatformSupport = preload("res://services/platform_support.gd")
const Purchases = preload("res://services/purchases.gd")
const Typed = preload("res://services/typed_values.gd")
const KeyboardLift = preload("res://presentation/kit/keyboard_lift.gd")
const Benefits = preload("res://presentation/full_journey_benefits.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenGrant = preload("res://services/pollen_grant.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const StoreSupport = preload("res://services/store_support.gd")
const TesterSwitches = preload("res://services/tester_switches.gd")
const BenefitPanel = preload("res://presentation/kit/benefit_panel.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const DuelEnergy = preload("res://services/duel_energy.gd")
const PurchaseErrors = preload("res://services/purchase_errors.gd")
const ContactUs = preload("res://services/contact_us.gd")
const ContactButton = preload("res://presentation/kit/contact_button.gd")
## The save's mark for a friend code that came back (Play Games / Game Center or recovery) whose
## purchases are read again once the store is set up for it: its player id.
const RESTORE_SYNC_KEY := "restore_purchase_sync"
const CREAM := Color("eceddb")
const GOLD := Color("f1c48a")
## The card's chapter lines sit a size under the paragraphs elsewhere, as board 3 draws them.
const INTRO_SIZE := 15
## The details column's gap between its parts, and the renewal terms' size:
## tight enough that the whole column, duel energy perk and all, fits a 720
## tall screen without a scroll.
const DETAILS_GAP := 5
const TERMS_SIZE := 14
## Room the card keeps above and below its details column on a short screen.
const DETAILS_MARGIN := 60.0
## Main's mode while a store card is up, including the locked-hosting page.
const MODE_PAYWALL := "paywall"
const MODE_TESTER_ACCESS := "tester_access"

signal settings_requested
signal chapters_requested
signal rooms_requested
## Enter the Lighthouse after a purchase; Main opens what the chapter card opens.
signal lighthouse_requested
signal google_play_requested

var host: Node
## The current store offering: {"offering_id", "packages"} with the monthly and yearly packages.
var purchase_offer: Dictionary={}
## Store screens opened from Settings return there.
var store_from_settings := false
var tester_action_pending := false
var tester_store_manual := false
var store_configured := false
var restore_requested := false
var store_action_pending := false
var store_action_request := ""
var store_configure_request := ""
var store_read_request := ""
var store_read_views: Dictionary = {}
var store_owner := ""
## The code of the last failed store request, for the reference a Contact us draft carries.
var store_failure_code := ""
var store_restore_view := -1
## The quiet purchase read after a restore ("" for none).
var restore_sync_request := ""

func _init(main: Node = null) -> void:
	host = main

func show_paywall(manual_store: bool = false) -> void:
	host.mode=MODE_PAYWALL
	tester_store_manual = manual_store
	if not manual_store: store_from_settings = false
	if host._tester_checks_enabled():
		var loading: VBoxContainer = host._card(680)
		loading.add_child(host._label("Checking saved access…",30,CREAM,true))
		_add_store_back(loading)
		var view: int = host.store_view_generation
		await host._load_cached_tester()
		if host.mode != MODE_PAYWALL or view != host.store_view_generation: return
	if host._tester_owned() and not manual_store:
		_show_tester_active()
		return
	var card := _full_journey_card()
	if not _play_store_enabled():
		add_store_elsewhere(card)
		_add_store_back(card)
		return
	var key := str(host.config.get("revenuecat_public_key",""))
	if key.is_empty() or not host.purchases.is_available():
		card.add_child(host._paragraph(Purchases.store_unavailable_text(host.config,PlayerCopy.MAIN_FC1F8BAE026C),600))
	else:
		card.add_child(host._paragraph(PlayerCopy.MAIN_DD823B20A782,600))
		_load_store.call_deferred()
	if not key.is_empty() and host.purchases.is_available():
		card.add_child(host._button("Retry store",func(): _load_store(true),false))
		card.add_child(host._button("Restore purchases",restore_purchases,false))
	_add_store_back(card)

func _add_store_back(card: VBoxContainer) -> void:
	var view: int = host.store_view_generation
	var label := "Back to settings" if store_from_settings else "Back to chapters"
	card.add_child(host._back_button(label,func():
		if host.mode == MODE_PAYWALL and view == host.store_view_generation: leave_store(),false))

func leave_store() -> void:
	if host.mode != MODE_PAYWALL: return
	if store_from_settings:
		store_from_settings = false
		settings_requested.emit()
	else: chapters_requested.emit()

func _play_store_enabled() -> bool:
	return Purchases.store_enabled(host.config)

## A build without a store points to the Google Play listing and to tester access. An iOS
## App Store build shows neither: no other store, and no code that unlocks paid content.
## make_button(text, callback, primary) -> Button builds each button, so a
## caller on another surface (Settings' cream panel) keeps its own look; Main's
## card kit by default.
func add_store_elsewhere(card: VBoxContainer, make_button: Callable = Callable()) -> void:
	var make: Callable = make_button if make_button.is_valid() else host._button
	if PlatformSupport.play_listing_offered(): card.add_child(make.call("Get it on Google Play",func(): google_play_requested.emit(),true))
	if PlatformSupport.tester_code_offered(): card.add_child(make.call("Tester code",show_tester_access,false))

## Every store state shares this card: the paid chapters on the left, and on
## the right the title and what the subscription pays for. Callers add the
## state's own actions to the returned column.
func _full_journey_card() -> VBoxContainer:
	var card: VBoxContainer = host._card(1120)
	var columns := HBoxContainer.new()
	columns.name = "FullJourneyCard"
	columns.add_theme_constant_override("separation",24)
	card.add_child(columns)
	var gallery := PaidThumbnails.gallery(clampf(host.overlay.size.y-160.0,300.0,560.0))
	gallery.custom_minimum_size.x = 470
	columns.add_child(gallery)
	var column := VBoxContainer.new()
	column.name = "FullJourneyDetails"
	# Board 3 sets the column tighter than other cards, so every panel fits beside the chapters.
	column.add_theme_constant_override("separation",DETAILS_GAP)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	# The column scrolls on its own only when a screen is too short for it, so
	# the card never runs off the screen and its last button stays reachable.
	var details := ScrollContainer.new()
	details.name = "FullJourneyDetailsScroll"
	details.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details.follow_focus = true
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ControlTheme.touch_scroll(details)
	columns.add_child(details)
	details.add_child(column)
	column.minimum_size_changed.connect(_fit_details.bind(details,column))
	_fit_details.call_deferred(details,column)
	column.add_child(host._label("Full Journey",32,CREAM,true))
	var benefits := _benefits()
	for line: String in benefits.intro:
		var intro: Label = host._paragraph(line,0)
		intro.add_theme_font_size_override("font_size",INTRO_SIZE)
		column.add_child(intro)
	for panel: Dictionary in benefits.panels:
		column.add_child(BenefitPanel.make(panel))
	if Typed.equal(host.config.get("purchase_mode"), "test_store"):
		column.add_child(host._paragraph(PlayerCopy.MAIN_38EAC523F08C,0))
	return column

## The details column at its own height, up to what the screen leaves the card.
func _fit_details(details: ScrollContainer, column: VBoxContainer) -> void:
	if not is_instance_valid(details) or not is_instance_valid(column): return
	details.custom_minimum_size.y = minf(column.get_combined_minimum_size().y,maxf(300.0,host.overlay.size.y-DETAILS_MARGIN))

## What the subscription brings, chapters first (presentation/full_journey_benefits.gd).
## The Pollen panels follow what the server last said for the signed-in player,
## and show only on a build that names Full Journey Pollen; the Fruit tile only
## while Fruits show (services/pollen_surfaces.gd fruits_visible); the duel
## energy perk only while the server charges energy (services/duel_energy.gd).
func _benefits() -> Dictionary:
	var scope: Dictionary = host._names_scope() if host.has_method("_names_scope") else {}
	if scope.is_empty(): return Benefits.content(false, false)
	var server := str(scope.server)
	var owner := str(scope.owner)
	# While Fruits show, the monthly gifts are the Pollen and Fruit tiles, the Fruits from the server's ladder and grant.
	var fruits: Variant = null
	if PollenSurfaces.shared().fruits_visible(FruitWallet.shared(), scope): fruits = FruitWallet.shared().part(server, owner)
	var energy: Dictionary = DuelEnergy.shared().perk(server, owner)
	return Benefits.content(PollenWallet.shared().enabled(server, owner), PollenGrant.shared().enabled(server, owner), PollenGrant.shared().ladder(server, owner), PollenSurfaces.shared().full_journey_visible(), fruits, energy)

## The one subscription offer used by the store card and locked hosting: each
## store package with its store price and period, the renewal terms, Restore
## and the privacy policy. Prices always come from the store.
func _add_subscription_choices(card: VBoxContainer) -> void:
	var choices := HBoxContainer.new()
	choices.name = "SubscriptionChoices"
	choices.add_theme_constant_override("separation",12)
	card.add_child(choices)
	for package: Dictionary in purchase_offer.get("packages",[]):
		var option: Button = host._button(_subscription_price_text(package),_buy_full_journey.bind(package))
		option.name = "Subscribe_"+str(package.get("period",""))
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choices.add_child(option)
	var terms: Label = host._paragraph(_subscription_terms(),0)
	terms.name = "SubscriptionTerms"
	terms.add_theme_font_size_override("font_size",TERMS_SIZE)
	card.add_child(terms)
	_add_store_links(card)

func _subscription_terms() -> String:
	match host.config.get("purchase_mode"):
		"test_store": return PlayerCopy.SUBSCRIPTION_TERMS_TEST
		"app_store": return PlayerCopy.SUBSCRIPTION_TERMS_APP_STORE
	return PlayerCopy.SUBSCRIPTION_TERMS_PLAY

static func _subscription_price_text(package: Dictionary) -> String:
	return (PlayerCopy.SUBSCRIPTION_YEARLY if package.get("period") == "year" else PlayerCopy.SUBSCRIPTION_MONTHLY) % str(package.get("price",""))

## Restore, Manage subscription for a subscriber, the privacy policy and, on iOS, the
## Terms of Use that App Review asks every subscription screen to link.
func _add_store_links(card: VBoxContainer) -> void:
	var links := HBoxContainer.new()
	links.name = "StoreLinks"
	links.add_theme_constant_override("separation",12)
	card.add_child(links)
	var buttons: Array[Button] = [host._button("Restore purchases",restore_purchases,false)]
	if _manage_subscription_available():
		buttons.append(host._button(PlayerCopy.SUBSCRIPTION_MANAGE,_open_subscription_management,false))
	if not _privacy_url().is_empty():
		buttons.append(host._button(PlayerCopy.SUBSCRIPTION_PRIVACY,func(): OS.shell_open(_privacy_url()),false))
	if PlatformSupport.is_ios():
		var terms: Button = host._button(PlayerCopy.SUBSCRIPTION_TERMS_OF_USE,_open_terms_of_use,false)
		terms.name = "TermsOfUse"
		buttons.append(terms)
	for button: Button in buttons:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		links.add_child(button)

## Apple's standard licence agreement, the Terms of Use every iOS subscription screen links.
func _open_terms_of_use() -> void:
	OS.shell_open(PlatformSupport.APPLE_TERMS_URL)

func _manage_subscription_available() -> bool:
	return host.config.get("purchase_mode") in ["google_play","app_store"] and not Purchases.subscriptions_url(host.config).is_empty() and host.purchases.has_method("has_subscription") and host.purchases.has_subscription()

func _open_subscription_management() -> void:
	OS.shell_open(Purchases.subscriptions_url(host.config))

func _privacy_url() -> String:
	var base := str(host.config.get("api_base_url","")).trim_suffix("/")
	return base+"/privacy" if base.begins_with("https://") else ""

func show_store_from_settings() -> void:
	store_from_settings = true
	show_paywall(true)

func show_hosting_locked(chapter_key: String) -> void:
	host.mode = MODE_PAYWALL
	var descriptor := ChapterRegistry.descriptor(chapter_key)
	var test_store := str(host.config.get("purchase_mode","")) == "test_store"
	var shell: Dictionary = host._screen_shell("Host a room",func(): rooms_requested.emit())
	var body := HBoxContainer.new()
	body.name = "HostingLocked"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",24)
	shell.outer.add_child(body)
	# The chapter picture keeps a steady 16:9 cover crop in rounded corners.
	var picture_area := AspectRatioContainer.new()
	picture_area.ratio = 16.0/9.0
	picture_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picture_area.size_flags_stretch_ratio = 1.15
	body.add_child(picture_area)
	var frame: Control = host._replay_preview_thumb(chapter_key,Vector2.ZERO,20)
	frame.get_child(0).name = "HostingLockedHero"
	picture_area.add_child(frame)
	# Details scroll on their own whenever a short screen cannot fit them.
	var details := ScrollContainer.new()
	details.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details.follow_focus = true
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ControlTheme.touch_scroll(details)
	body.add_child(details)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(column)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var panel_style: StyleBoxFlat = host._style(Color("1b443e"),20)
	for edge: String in ["left","top","right","bottom"]: panel_style.set("content_margin_"+edge,26)
	panel.add_theme_stylebox_override("panel",panel_style)
	column.add_child(panel)
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation",12)
	panel.add_child(card)
	var title: Label = host._label(str(descriptor.get("title",chapter_key)),32,CREAM,true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card.add_child(title)
	card.add_child(host._label("Full Journey",22,GOLD))
	# A Test Store build offers no purchase here, so it names none.
	if not test_store: card.add_child(host._paragraph(PlayerCopy.SUBSCRIPTION_PURPOSE,0))
	# "Full Journey is only required for the host. A friend may join by invitation."
	card.add_child(host._paragraph(PlayerCopy.COOPERATIVE_HOST_ACCESS,0))
	if test_store:
		# This build's purchase cannot unlock hosting, so point to tester access
		# instead of offering a checkout that would not grant it.
		var owned: bool = host._hosting_lock_reason() == Purchases.HOSTING_NEEDS_TESTER_CODE
		card.add_child(host._paragraph(PlayerCopy.HOSTING_NEEDS_TESTER_CODE if owned else PlayerCopy.MAIN_FAD34E850ED9,0))
		if PlatformSupport.tester_code_offered():
			var code: Button = host._button("Tester code",show_tester_access)
			code.name = "HostingLockedTester"
			card.add_child(code)
	elif _play_store_enabled() and host.purchases.is_available() and not purchase_offer.is_empty():
		# Show the real store prices only when the store actually provided them.
		_add_subscription_choices(card)
	else:
		var unlock: Button = host._button("Unlock Full Journey",show_paywall)
		unlock.name = "HostingLockedUnlock"
		card.add_child(unlock)
		card.add_child(host._button("Restore purchases",restore_purchases,false))

func _show_store_offer() -> void:
	if not _play_store_enabled():
		show_paywall(tester_store_manual)
		return
	if host._tester_owned() and not tester_store_manual:
		_show_tester_active()
		return
	if host._store_owned():
		_show_full_journey_unlocked()
		return
	var card := _full_journey_card()
	_add_subscription_choices(card)
	_add_store_back(card)

func _show_full_journey_unlocked() -> void:
	if not _play_store_enabled():
		show_paywall(tester_store_manual)
		return
	var card: VBoxContainer = host._card(680)
	card.add_child(host._label("Full Journey unlocked.",34,CREAM,true))
	if Typed.equal(host.config.get("purchase_mode"), "test_store"):
		card.add_child(host._paragraph(PlayerCopy.MAIN_FAD34E850ED9,620))
	elif _manage_subscription_available():
		card.add_child(host._paragraph(PlayerCopy.for_platform(PlayerCopy.SUBSCRIPTION_ACTIVE,PlayerCopy.SUBSCRIPTION_ACTIVE_IOS),620))
	# The Lighthouse leads the Full Journey part of the chapter chain: until the
	# player reaches it, the card says what opens it and leads to their chapters.
	var unlocks: Dictionary = host._chapter_unlocks()
	if ChapterUnlocks.reached(ChapterRegistry.LIGHTHOUSE,unlocks):
		card.add_child(host._button("Enter the Lighthouse",func(): lighthouse_requested.emit()))
	else:
		card.add_child(host._paragraph(PlayerCopy.FULL_JOURNEY_NOT_REACHED % [ChapterUnlocks.title(ChapterUnlocks.opens_after(ChapterRegistry.LIGHTHOUSE)),ChapterUnlocks.title(ChapterRegistry.LIGHTHOUSE)],620))
		card.add_child(host._button(PlayerCopy.FULL_JOURNEY_TO_CHAPTERS,func(): chapters_requested.emit()))
	_add_store_links(card)
	_add_store_back(card)

func _buy_full_journey(package: Dictionary) -> void:
	if not _play_store_enabled(): return
	# Only a package from the offering on screen can be bought.
	if store_action_pending or host.mode!=MODE_PAYWALL or not package in purchase_offer.get("packages",[]): return
	if not identity_ready():
		host._toast(PlayerCopy.MAIN_5FE98B59E6BA)
		return
	# A tester testing as a free player never starts a real purchase.
	if host._switched_off():
		host._toast(PlayerCopy.TESTER_JOURNEY_BUY_HELD)
		return
	if host.purchases.has_entitlement():
		_show_full_journey_unlocked()
		return
	# Money moves only on this run's answer (services/store_support.gd); Restore stays open.
	if not StoreSupport.shared().may_buy():
		host._toast(PlayerCopy.PURCHASES_49387E2DE82E_IOS if StoreSupport.shared().read_now() else PlayerCopy.POLLEN_STORE_OFFLINE)
		return
	store_action_pending=true
	var card := _full_journey_card()
	card.add_child(host._paragraph(PlayerCopy.MAIN_8A2FF5596F1C,600))
	store_action_request=host.purchases.purchase(str(package.offering_id),str(package.id))

## The store is set up for the identity Main holds now, and nothing holds that identity.
func identity_ready() -> bool:
	return store_configured and not store_owner.is_empty() and host.api.player_id==store_owner and host._store_identity_settled()

func _load_store(force_refresh: bool = false) -> void:
	if not _play_store_enabled(): return
	if store_action_pending or host.mode != MODE_PAYWALL: return
	_show_store_status(PlayerCopy.MAIN_DD823B20A782)
	store_read_request=""
	var view: int = host.store_view_generation
	if not await host._ensure_identity(Callable(), false):
		if host.mode == MODE_PAYWALL and view == host.store_view_generation:
			_show_store_problem(PlayerCopy.MAIN_5FE98B59E6BA)
		return
	if host.mode != MODE_PAYWALL or view != host.store_view_generation: return
	# An iPhone opens the store only once this run's read says the server takes App Store purchases.
	if host.has_method("_read_store_support") and not await host._read_store_support():
		if host.mode == MODE_PAYWALL and view == host.store_view_generation:
			_show_store_problem(PlayerCopy.PURCHASES_49387E2DE82E_IOS if StoreSupport.shared().read_now() else PlayerCopy.POLLEN_STORE_OFFLINE)
		return
	if host.mode != MODE_PAYWALL or view != host.store_view_generation: return
	if store_configured:
		if identity_ready():
			_track_store_read(host.purchases.refresh_customer_info_fresh() if force_refresh else host.purchases.refresh_customer_info())
		else: _show_store_problem(PlayerCopy.MAIN_5FE98B59E6BA)
	else:
		configure_purchases(tester_store_manual)

func _track_store_read(id: String) -> void:
	store_read_request=id
	store_read_views[id]=host.store_view_generation

func _accept_store_read(id: String) -> bool:
	# Other customer refreshes retain their existing authoritative UI updates.
	if not store_read_views.has(id): return true
	var view: int=store_read_views[id]
	store_read_views.erase(id)
	if id != store_read_request: return false
	store_read_request=""
	return host.mode == MODE_PAYWALL and view == host.store_view_generation and not store_action_pending

func _show_store_status(message: String) -> void:
	var card := _full_journey_card()
	card.add_child(host._paragraph(message,600))
	card.add_child(host._button("Retry store",func(): _load_store(true),false))
	card.add_child(host._button("Restore purchases",restore_purchases,false))
	card.add_child(ContactButton.new(ContactUs.ref_for(store_failure_code,str(host.api.player_id))))
	_add_store_back(card)

func _show_store_problem(message: String) -> void:
	if host.mode != MODE_PAYWALL: return
	_show_store_status(message if not message.is_empty() else "Store unavailable")

func restore_purchases() -> void:
	if not _play_store_enabled(): return
	if store_action_pending: return
	store_action_pending=true
	var view: int = host.store_view_generation
	store_restore_view=view
	if not await host._ensure_identity(Callable(), false, true):
		store_action_pending=false
		return
	if view!=host.store_view_generation:
		store_action_pending=false
		return
	if store_configured:
		if not identity_ready():
			store_action_pending=false
			return
		store_action_request=host.purchases.restore()
	else:
		restore_requested=true
		configure_purchases(true)

## A friend code came back to this phone: its purchases are read again, quietly, once the store
## is set up for it (now, or after the restart a replaced friend code needs). The mark is saved,
## so a restart or a lost answer still reads them.
func sync_after_restore(player: String) -> void:
	if not player.is_empty(): host.saves.update_values({RESTORE_SYNC_KEY: player})

func _restore_sync_due() -> bool:
	var saves: Variant = host.get("saves")
	if saves == null: return false
	var owner: Variant = saves.data.get(RESTORE_SYNC_KEY)
	return owner is String and not owner.is_empty() and owner == host.api.player_id and identity_ready()

## Android's restore reads the store account's purchases with no sheet, so Full Journey moved to
## this friend code shows at once; an iPhone's restore may ask for an Apple sign-in, so there only a
## fresh read goes (Restore purchases stays the player's own tap).
func _start_restore_sync() -> void:
	if not restore_sync_request.is_empty() or store_action_pending or not _restore_sync_due(): return
	restore_sync_request = host.purchases.refresh_customer_info_fresh() if PlatformSupport.is_ios() else host.purchases.restore()

## The quiet read answered: the wallet, Full Journey's monthly Pollen and any Pollen or Fruit pack
## moved to this friend code follow, through the same reads and claim a purchase uses.
func _finish_restore_sync(succeeded: bool) -> void:
	restore_sync_request = ""
	if not succeeded: return
	host.saves.update_values({}, [RESTORE_SYNC_KEY])
	var pollen: Variant = host.get("pollen_client")
	if pollen is RefCounted: await pollen.after_restore(host.purchases.has_entitlement())

func purchase_completed(id: String, operation: String, payload: Dictionary) -> void:
	if not _play_store_enabled(): return
	if not id.is_empty() and id == restore_sync_request:
		_finish_restore_sync(true)
		return
	if operation in ["get_customer_info","get_offerings"] and not _accept_store_read(id): return
	if operation=="configure":
		if id!=store_configure_request or id.is_empty(): return
		store_configure_request=""
		if host.api.player_id!=store_owner or host.identity_restart_required: return
		store_configured=true
		_start_restore_sync()
		if restore_requested:
			restore_requested=false
			if store_restore_view!=host.store_view_generation or not identity_ready():
				store_action_pending=false
				return
			store_action_request=host.purchases.restore()
		elif host.mode==MODE_PAYWALL:
			if identity_ready() and host._store_owned(): _show_full_journey_unlocked()
			else: _track_store_read(host.purchases.fetch_offerings())
	elif operation=="get_offerings":
		if host.mode!=MODE_PAYWALL or store_action_pending or not identity_ready():
			return
		if host._store_owned():
			_show_full_journey_unlocked()
			return
		purchase_offer=Purchases.select_subscription_offer(payload,host.config)
		if purchase_offer.is_empty():
			_show_store_problem(PlayerCopy.MAIN_A986D201176A)
			return
		_show_store_offer()
	elif operation=="get_customer_info":
		if host.mode==MODE_PAYWALL and not store_action_pending and identity_ready():
			if host._store_owned(): _show_full_journey_unlocked()
			else: _track_store_read(host.purchases.fetch_offerings())
	elif operation in ["purchase_package","restore_purchases"]:
		if id!=store_action_request or id.is_empty(): return
		store_action_request=""
		store_action_pending=false
		if not identity_ready(): return
		host._toast("Full Journey unlocked." if host.purchases.has_entitlement() else PurchaseErrors.not_found_line(operation))
		# The monthly Pollen starts with the wallet read this sends (services/pollen_client.gd), not on the next launch.
		var pollen: Variant = host.get("pollen_client")
		if host.purchases.has_entitlement() and pollen is RefCounted: pollen.note_full_journey_bought()
		if host.mode==MODE_PAYWALL:
			if host._store_owned(): _show_full_journey_unlocked()
			elif not purchase_offer.is_empty(): _show_store_offer()
			else: show_paywall(tester_store_manual)
		# The player's own Restore did what the quiet read after a restore would.
		if operation == "restore_purchases" and _restore_sync_due(): _finish_restore_sync(true)

func purchase_failed(id: String,operation: String,code: String,message: String,cancelled: bool) -> void:
	# The quiet read stays quiet; its mark asks again on the next launch.
	if not id.is_empty() and id == restore_sync_request:
		_finish_restore_sync(false)
		return
	# Every offerings read of this flow is tracked; another flow's (the Pollen store's) is its own to report.
	if operation == "get_offerings" and not store_read_views.has(id): return
	if operation in ["get_customer_info","get_offerings"] and not _accept_store_read(id): return
	if operation=="configure":
		if id!=store_configure_request or id.is_empty(): return
		store_configure_request=""
		if not store_action_request.is_empty(): return
		store_action_pending=false
		restore_requested=false
	elif operation in ["purchase_package","restore_purchases"]:
		if id!=store_action_request or id.is_empty(): return
		store_action_request=""
		store_action_pending=false
	# The native code decides the line (services/purchase_errors.gd); a cancel is only a quiet toast.
	var line := PurchaseErrors.line(code, operation, cancelled, message)
	if not cancelled: store_failure_code = code
	if operation in ["purchase_package","restore_purchases","configure"]:
		if host.mode==MODE_PAYWALL and not purchase_offer.is_empty() and identity_ready(): _show_store_offer()
	if host.mode == MODE_PAYWALL and not store_action_pending and (operation in ["configure","get_customer_info","get_offerings"] or purchase_offer.is_empty()):
		_show_store_problem(line)
	host._toast(line)

func configure_purchases(manual_store: bool = false) -> void:
	if host.purchases is Purchases and host._purchase_session_identity():
		host.purchases.bind_session(host.api.player_id, host.api.device_token)
	if host._tester_checks_enabled():
		var context: String = host._tester_context()
		await host._load_cached_tester()
		if context.is_empty() or context != host._tester_context() or _tester_cache_checking(): return
		if host._tester_owned() and not manual_store: return
	if not _play_store_enabled() or host.identity_restart_required or not store_configure_request.is_empty():
		return
	var key := str(host.config.get("revenuecat_public_key",""))
	if not key.is_empty() and not host.api.player_id.is_empty() and not store_configured:
		store_owner=host.api.player_id
		store_configure_request=host.purchases.configure_store(key,host.api.player_id,str(host.config.get("purchase_mode","")))

func _tester_cache_checking() -> bool:
	return is_instance_valid(host.tester_access) and host.tester_access.cache_checking

func show_tester_access() -> void:
	host.mode = MODE_TESTER_ACCESS
	var card: VBoxContainer = host._card(700)
	card.add_child(host._label("Tester access",32,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.MAIN_BA73581A5C04,620))
	card.add_child(host._back_button("Back to settings",func(): settings_requested.emit(),false))
	var view: int = host.store_view_generation
	if not await host._ensure_identity(Callable(), false):
		if host.mode == MODE_TESTER_ACCESS and view == host.store_view_generation: _tester_form(PlayerCopy.for_platform(PlayerCopy.MAIN_B39BBA0B04B0,PlayerCopy.MAIN_B39BBA0B04B0_IOS))
		return
	await host._load_cached_tester()
	if host.mode != MODE_TESTER_ACCESS or view != host.store_view_generation: return
	if host._tester_active(): _show_tester_active()
	else: _tester_form()

func _tester_form(message: String = "") -> void:
	host.mode = MODE_TESTER_ACCESS
	var card: VBoxContainer = host._card(700)
	card.add_child(host._label("Tester code",32,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.MAIN_A44444872701,620))
	if not message.is_empty(): card.add_child(host._paragraph(message,620))
	_add_code_field(card, "Redeem tester code")
	var restore: Button = host._button("Restore tester access",_restore_tester_access,false)
	restore.disabled = not host._relay_identity().ready or tester_action_pending
	card.add_child(restore)
	card.add_child(host._paragraph(PlayerCopy.MAIN_2E2A18416368,620))
	card.add_child(host._back_button("Back to settings",func(): settings_requested.emit(),false))

## The tester code field and its button. Masked; the code is cleared from the field on submit.
func _add_code_field(card: VBoxContainer, label: String) -> void:
	var field := LineEdit.new()
	field.name = "TesterCode"
	field.placeholder_text = "Tester code"
	field.secret = true
	field.max_length = 128
	field.custom_minimum_size.y = 52
	KeyboardLift.attach(field)
	card.add_child(field)
	var submit: Button = host._button(label,func(): _submit_tester_code(field))
	submit.disabled = not host._relay_identity().ready or tester_action_pending
	card.add_child(submit)

func _show_tester_active(message: String = "") -> void:
	host.mode = MODE_TESTER_ACCESS
	var card: VBoxContainer = host._card(700)
	card.add_child(host._label("Tester access active",32,CREAM,true))
	if not message.is_empty(): card.add_child(host._paragraph(message,620))
	card.add_child(host._back_button("Back to chapters",func(): chapters_requested.emit()))
	# A tester's own test codes are typed here too (services/tester_switches.gd), where a code may be offered.
	if PlatformSupport.tester_code_offered(): _add_code_field(card, "Use code")
	if _play_store_enabled(): card.add_child(host._button("Store purchases",show_store_from_settings,false))
	elif PlatformSupport.play_listing_offered(): card.add_child(host._button("Get it on Google Play",func(): google_play_requested.emit(),false))
	card.add_child(host._back_button("Back to settings",func(): settings_requested.emit(),false))

func _submit_tester_code(field: LineEdit) -> void:
	if tester_action_pending or not is_instance_valid(field) or not host._relay_identity().ready: return
	var code := field.text
	field.clear()
	await _request_tester_access(code, false)

func _restore_tester_access() -> void:
	await _request_tester_access("", true)

func _request_tester_access(code: String, restoring: bool) -> void:
	if tester_action_pending or not host._relay_identity().ready: return
	tester_action_pending = true
	var context: String = host._tester_context()
	var card: VBoxContainer = host._card(700)
	card.add_child(host._label("Restoring tester access…" if restoring else "Checking tester code…",30,CREAM,true))
	card.add_child(host._paragraph(PlayerCopy.MAIN_C7E8A28B2803,620))
	card.add_child(host._back_button("Back to settings",func(): settings_requested.emit(),false))
	var view: int = host.store_view_generation
	var result: Dictionary = await host.tester_access.restore(host.api.base_url, host.api.player_id) if restoring else await host.tester_access.redeem(host.api.base_url, host.api.player_id, code)
	code = ""
	tester_action_pending = false
	if context != host._tester_context(): return
	# A test code is carried out even when its screen has gone: the server has said yes.
	var test_message := _apply_test_action(str(result.test_action)) if result.get("ok",false) and result.has("test_action") else ""
	if result.get("ok", false) and host.purchases is Purchases: host.purchases.invalidate_session_reads()
	host.tester_access.note_cache_checked(context, host.api.base_url, host.api.player_id, host.api.device_token)
	if host.application_backgrounded or host.mode != MODE_TESTER_ACCESS: return
	if view != host.store_view_generation:
		_refresh_tester_screen_if_idle()
		return
	if not test_message.is_empty():
		if host._tester_active(): _show_tester_active(test_message)
		else: _tester_form(test_message)
	elif result.get("ok",false) and result.get("granted",false) and result.get("durable",false) and host._tester_active():
		_show_tester_active()
	elif result.get("ok",false) and not result.get("granted",false):
		_tester_form(PlayerCopy.MAIN_B7C7E85171CD)
	elif str(result.get("code", "")) in ["tester_rate_limited", "rate_limited"]:
		_tester_form(PlayerCopy.TESTER_RATE_LIMITED)
	else:
		_tester_form(PlayerCopy.MAIN_85B232C00485)

## Keeps a test code's action on this phone and says what changed. Home, the chapters and the
## store read the switches when they next draw.
func _apply_test_action(action: String) -> String:
	var applied: Dictionary = TesterSwitches.shared().apply(action)
	# The server has already flipped a Full Journey switch, so typing that code again would flip it back.
	if not applied.get("ok", false): return PlayerCopy.TESTER_JOURNEY_NOT_SAVED if action.begins_with("full_journey") else PlayerCopy.TESTER_SWITCH_NOT_SAVED
	match str(applied.get("state", "")):
		"all": return PlayerCopy.TESTER_KEEPSAKES_ALL
		"fresh": return PlayerCopy.TESTER_KEEPSAKES_FRESH
		"real": return PlayerCopy.TESTER_KEEPSAKES_REAL
		"off": return PlayerCopy.TESTER_JOURNEY_OFF
	return PlayerCopy.TESTER_JOURNEY_ON

func resume_purchase_access() -> void:
	if host._tester_checks_enabled(): await host._load_cached_tester()
	if host.application_backgrounded or _tester_cache_checking(): return
	_refresh_tester_screen_if_idle()
	if host._tester_owned(): return
	if not store_configured:
		if host._relay_identity().ready and not store_action_pending:
			configure_purchases()
		return
	if host.purchases is Purchases and host.purchases.needs_review_verification() and identity_ready():
		host.purchases.refresh_customer_info()

func _refresh_tester_screen_if_idle() -> void:
	if host.mode != MODE_TESTER_ACCESS or tester_action_pending or host.application_backgrounded: return
	if host._tester_active(): _show_tester_active()
	else: _tester_form()
