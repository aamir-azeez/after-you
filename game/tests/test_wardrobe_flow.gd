extends SceneTree
## The Wardrobe on screen (presentation/wardrobe_flow.gd, wardrobe_page.gd,
## wardrobe_sheets.gd), as Pollen board 5b draws it, with a stand-in host and a
## fake transport:
## - it opens only while the server has the wardrobe on, on every build;
## - the page lists what the server sells, with the shelf of the week in its own
##   panel, the slot chips, tier frames, prices with the grain;
## - no Pollen price names a money figure (cards, the Buy button and the
##   confirm card; the owner removed the about $X hints, 2026-11-02);
## - the main button says Buy for [grain] N, Wear or Take off; a tap
##   while the wardrobe is still being read waits for the read (first taps);
## - Buy opens the confirm card (the pip, balance, cost, what is left) and
##   only its Buy sends, at the cost the card showed;
## - a short balance opens the short card (Needed box, It stays in the shop,
##   Keep playing with friends) and sends nothing; only while bundles sell it
##   names the smallest bundle that covers the gap (the first bundle gift
##   counted) and its Get Pollen asks for the store on that bundle, for every
##   tier; a Special that is not unlocked cannot be bought;
## - the balance chip's + shows only while bundles sell; its balance asks for the Pollen page;
## - the pip switch draws your pip in mint "as your friend sees you";
## - an earned item has the Earned frame and a Not for sale chip;
## - All items lists every earned item the server offers, owned or not, on its
##   slot chip: one not owned has the lock, no price and no Buy, picking it puts
##   it on the big pip and says how it is earned, and it is never on the shelf,
##   never bought, never behind Get more or the short card; one owned says Yours;
## - Wear and Take off send the whole look; Back asks the host to leave and
##   remembers where the Wardrobe was opened from;
## - a build without the shop (iOS selling nothing) and a server with the shop
##   off show the same frame on Owned: no price, no Buy, no shelf, no +, and All
##   items only while an earned item not owned is offered, with no sale wording;
## - an empty list shows the one hanger drawing (presentation/empty_state.gd)
##   with its case's line: nothing owned, nothing in the shop, or the shop off;
##   never while loading or offline, made once and still on idle frames;
## - every slot of Owned ends with a Get more card (the hanger drawing, no pip)
##   while the shop has anything not owned; it opens All items on its slot, or
##   on a slot with something to buy; never on All items, with nothing owned,
##   or without the shop.
## - the server's featured item (capabilities pollen_featured_code, by item
##   code) takes the shelf's top slot and is the default pick, drawn as soon as
##   it arrives; no code, an unknown one, an item the shelf does not sell (not
##   offered, earned, an Orchard item) or being offline keep the built-in shelf.
## - the Orchard (Fruits boards 4a and 4b): no Orchard item ever lists, prices
##   or buys in Pollen, and none shows while Fruits are off or the server gives
##   no Fruit price; with Fruits on the Orchard chip opens the plum Orchard with
##   its cards, sprigs and set (465, 390 with the hood owned, one piece at its own
##   price); its branch, every Fruit and leaf on a stalk from the bough or a
##   twig, clear of the title, the chips and the cards; the confirm and short cards in Fruits; Get Fruits only while Fruit
##   packs sell; a Fruit balance below 0 blocks buying; fruits_short and
##   fruits_disabled land on their cards.
## - the records (Records chip): sold in Fruits like the Orchard, listed on All items and
##   Owned and never in the Orchard, hidden with Fruits off; a card plays its record over
##   the music with the record player beside the pip and the button as Stop; Stop, another
##   chip or leaving stops it; an owned one is chosen or put away through the usual equip,
##   and the Home and Menus switches are kept in the settings.
const Personality = preload("res://services/personality.gd")
const BackLayers = preload("res://presentation/back_layers.gd")
const ChapterIndex = preload("res://content/chapters/index.gd")
const TalkScript = preload("res://services/talk_script.gd")
const FirstWardrobe = preload("res://services/first_wardrobe.gd")
const FirstWardrobeSuite = preload("res://tests/test_first_wardrobe.gd")
const Flow = preload("res://presentation/wardrobe_flow.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const WardrobeClient = preload("res://services/wardrobe_client.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const FileDownloads = preload("res://services/file_downloads.gd")
const RecordDownloads = preload("res://services/record_downloads.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const TierFrame = preload("res://presentation/kit/tier_frame.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const Page = preload("res://presentation/wardrobe_page.gd")
const TileGrid = preload("res://presentation/kit/tile_grid.gd")
const EvenRow = preload("res://presentation/kit/even_row.gd")
const FeaturedShelf = preload("res://services/featured_shelf.gd")
const Sheets = preload("res://presentation/wardrobe_sheets.gd")
const Bundles = preload("res://services/pollen_bundles.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const Connectivity = preload("res://services/connectivity.gd")
const Soundscape = preload("res://services/soundscape.gd")
const Tabs = preload("res://presentation/wardrobe_tabs.gd")
const AbilityLines = preload("res://presentation/ability_lines.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const AbilityState = preload("res://services/ability_state.gd")
const AbilityStateTest = preload("res://tests/test_ability_state.gd")
const PlayerLevelTest = preload("res://tests/test_player_level.gd")
const PlayerLevelStore = preload("res://services/player_level.gd")

# Synthetic ids only.
const ME := "aaaaaaaaaaaaaaaaaaaaaa"
const SERVER := "https://wardrobe-flow.example.test"
const SOLD := ["daisy", "seashell", "straw_hat", "tide", "lantern", "lighthouse_lamp"]
## The records as the server sells them (catalog.json), Fruit prices by id.
const RECORDS := {"rain_on_the_roof": 100, "lantern_walk": 80, "low_tide": 200, "night_porch": 300, "morning_kettle": 100, "picnic_hill": 100, "snow_day": 200, "firefly_garden": 80, "sleepy_train": 300, "autumn_leaves": 100, "little_boat": 200, "stargazing": 300}
## The Orchard as the server sells it (catalog.json), Fruit prices by id.
const ORCHARD := ["apple_hood", "blueberry_hood", "blossom_crown", "orchard_skin", "apple_leaf", "sprig_coral", "sprig_plum", "sprig_sun", "sprig_sky"]
const FRUIT_PRICES := {"apple_hood": 100, "blueberry_hood": 100, "blossom_crown": 100, "orchard_skin": 200, "apple_leaf": 50, "sprig_coral": 20, "sprig_plum": 20, "sprig_sun": 20, "sprig_sky": 20}

var checks := 0
var failures := 0
var _paths: Array[String] = []

## Stands in for the Pollen store's purchase engine (presentation/bundle_purchase.gd):
## nothing priced yet, so a short card's button names its bundle and waits.
class StubBuyer extends Node:
	signal prices_changed(loaded: bool)
	var flow: Node
	var loads := 0
	func priced() -> bool: return false
	func loading() -> bool: return loads > 0
	func load_prices() -> void: loads += 1
	func ensure_prices() -> void: if not loading(): load_prices()
	func price(_bundle: String) -> String: return ""
	func ready_to_buy() -> bool: return false
	func buy(_bundle: String, _done: Callable) -> String: return "busy"
	func take_unseen() -> Array: return []

## Stands in for Main's Pollen store flow: whether it sells, and its engine.
class StoreStub extends Node:
	var on := true
	var purchase: Node
	var opened: Array = []
	func available() -> bool: return on
	func show_store(from: String = "wardrobe") -> void: opened.append(from)

## The settings flow's one write, counted.
class Keeper:
	var saves: Object
	var kept: Array = []
	func save_setting(key: String, value: Variant) -> bool:
		kept.append([key, value])
		return saves.save_setting(key, value)

class Host extends Node:
	var api: Node = null
	var pollen_store_flow: Node = null
	var mode := ""
	var running := true
	var overlay: Control
	var ui: Control
	var soundscape: Node
	var saves: Object
	var settings_flow: Object
	var toasts: Array = []
	var scope := {}
	## The screens the Wardrobe said it opened over (Main's back history, menu_opened).
	var opened: Array = []
	func menu_opened(_screen: String, from: String, _back: Button) -> void: opened.append(from)
	func _names_scope() -> Dictionary: return scope
	func _clear_overlay() -> void:
		for child: Node in overlay.get_children(): child.queue_free()
	func _toast(text: String) -> void: toasts.append(text)
	func _news(text: String) -> void: toasts.append(text)

## Main's settings save, as far as the Wardrobe's record switches reach it.
class SettingsStub extends Object:
	var data := {"settings": {}}
	func save_setting(key: String, value: Variant) -> bool:
		data.settings[key] = value
		return true

class Fake extends RefCounted:
	var tree: SceneTree
	var sent: Array = []
	var replies: Array = []
	## Frames each answer takes.
	var delay := 1
	func call_it(method: int, path: String, body: Dictionary) -> Dictionary:
		sent.append({"method": method, "path": path, "body": body.duplicate(true)})
		for i in range(delay): await tree.process_frame
		var reply: Variant = replies.pop_front() if not replies.is_empty() else {"ok": false, "status": 0, "code": "connection_interrupted"}
		return reply.call(body) if reply is Callable else reply

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

func _path(stem: String) -> String:
	var path := "user://test-wardrobe-flow-%s-%s.json" % [stem, Crypto.new().generate_random_bytes(6).hex_encode()]
	_paths.append(path)
	return path

static func _answer(items: Array, look: Dictionary, balance: int, unlocked: Array = [], bundles: Variant = null) -> Dictionary:
	var data := {"schema_version": 1.0, "balance": float(balance), "earned": float(maxi(balance, 0)), "bank": 12.0, "name_price": 0.0,
		"wardrobe": {"items": items, "packs": [], "look": look, "look_revision": 1.0, "offered": SOLD + ["gold_leaf", "every_hard", "top_ten_ribbon"],
			"offered_packs": [], "sets": {}, "unlocked": unlocked}}
	if bundles != null: data.bundles = bundles
	return {"ok": true, "status": 200, "data": data}

func _frames(count: int = 6) -> void:
	for i in range(count): await process_frame

## `bundles`: the server has bundles on and the build sells them.
func _setup(on: bool = true, bundles: bool = false) -> Dictionary:
	var host := Host.new()
	host.overlay = Control.new()
	host.ui = Control.new()
	host.overlay.size = Vector2(1600, 738)
	host.ui.size = Vector2(1600, 738)
	root.add_child(host)
	host.add_child(host.overlay)
	host.add_child(host.ui)
	host.scope = {"server": SERVER, "owner": ME}
	var store: RefCounted = Wardrobe.new(_path("store"))
	var wallet: RefCounted = PollenWallet.new(_path("wallet"))
	var fruits: RefCounted = FruitWallet.new(_path("fruits"))
	var fake := Fake.new()
	fake.tree = self
	var flow: Node = Flow.new(host)
	host.add_child(flow)
	flow.client = WardrobeClient.new(null, host._names_scope, fake.call_it, store, wallet, null, fruits)
	flow.week = 3
	flow.surfaces = PollenSurfaces.new(true, bundles)
	if bundles:
		var stub := StoreStub.new()
		stub.purchase = StubBuyer.new()
		stub.purchase.flow = stub
		stub.add_child(stub.purchase)
		host.add_child(stub)
		host.pollen_store_flow = stub
	# The shared wardrobe releases what the server offers (services/wardrobe.gd); the flow here uses its own store.
	preload("res://services/cosmetic_catalog.gd").set_offered(SOLD + ["gold_leaf", "every_hard", "top_ten_ribbon"])
	if on:
		store.set_enabled(SERVER, ME, true, true, bundles)
		wallet.set_enabled(SERVER, ME, true)
	return {"host": host, "store": store, "wallet": wallet, "fruits": fruits, "fake": fake, "flow": flow}

func _run() -> void:
	await _gates()
	await _buying()
	await _server_featured()
	await _first_tap_waits()
	await _short_card()
	await _gets_fit()
	await _page_parts()
	await _offline()
	await _negative_balance()
	await _wearing()
	await _owned_only()
	await _server_shop_off()
	await _empty_lists()
	await _get_more()
	await _earned_in_shop()
	await _earned_without_shop()
	await _start_tab()
	await _orchard_money_safety()
	await _fruit_items()
	await _take_off()
	await _every_tab()
	await _fits_every_screen()
	await _orchard_confirm()
	await _confirm_notes()
	await _orchard_short()
	await _orchard_blocked_and_refused()
	await _records_listing()
	await _records_listen()
	await _abilities_tab()
	await _ability_max_level()
	await _ability_wear_taps()
	await _one_tryon()
	await _ability_gates()
	await _tab_rows()
	await _talk_bubble()
	await _records_choose()
	await _records_download_note()
	await _records_download_button()
	for path: String in _paths:
		for suffix: String in ["", ".tmp", ".backup"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)
	preload("res://services/cosmetic_catalog.gd").set_offered([])
	print("AFTER YOU WARDROBE FLOW: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _gates() -> void:
	var off := _setup(false)
	_check(not off.flow.available(), "No Wardrobe while the server has the wardrobe off")
	off.flow.show_wardrobe()
	_check(off.host.overlay.get_child_count() == 0 and off.fake.sent.is_empty(), "Opening it then shows and sends nothing")
	var hidden := _setup()
	hidden.flow.surfaces = PollenSurfaces.new(false)
	_check(hidden.flow.available(), "A build that sells nothing still has the Wardrobe")
	_check(not PollenSurfaces.new(false, true).bundles_visible() and not PollenSurfaces.new(true).bundles_visible() and PollenSurfaces.new(true, true).bundles_visible(), "Only a build that sells and sells bundles shows bundles")
	off.host.queue_free()
	hidden.host.queue_free()
	await _frames(2)

func _buying() -> void:
	var t := _setup()
	t.fake.replies = [_answer([], {}, 24000)]
	t.flow.show_wardrobe()
	_check(t.host.mode == Flow.MODE_WARDROBE and t.flow.is_open() and t.host.opened.back() == "settings", "The page opens, from Settings by default")
	await _frames()
	var model: Dictionary = t.flow.model()
	_check(model.balance == 24000 and model.items.size() == 9 and model.items.filter(func(entry: Dictionary) -> bool: return entry.sold).size() == 6 and t.fake.sent.size() == 1 and t.fake.sent[0].path == "/v1/pollen", "It reads the wardrobe and lists the six items the server sells, and the three earned ones")
	_check(model.featured.size() == 4 and model.featured[0] == "lighthouse_lamp", "Week 3's shelf: the Special in the top slot, first, then the Commons and the Uncommon")
	_check(model.selected == "lighthouse_lamp", "With nothing picked, the shelf's top slot is on the big pip")
	_check(t.host.overlay.find_child("WardrobeCard_daisy", true, false) != null and t.host.overlay.find_child("WardrobeShelfCard_lighthouse_lamp", true, false) != null, "The items and the shelf are drawn")
	var item_ranks: Array = []
	for card: Node in (t.host.overlay.find_child("WardrobeItems", true, false) as Control).get_children():
		if card.has_meta("tier"): item_ranks.append(Catalog.tier_rank(str(card.get_meta("tier"))))
	var item_order := true
	for i in range(1, item_ranks.size()): item_order = item_order and int(item_ranks[i - 1]) <= int(item_ranks[i])
	_check(item_ranks.size() == 6 and item_order, "The All items tab lists commonest first: %s" % str(item_ranks))
	_check("24,000" in _texts(t.host.overlay.find_child("WardrobeBalance", true, false)), "The chip shows the balance grouped")
	_check(not _plus_shown(t.host.overlay), "No + on the chip while bundles do not sell")
	t.flow.set_kind("body")
	t.flow.select("tide")
	_check(t.flow.model().preview == {"body": "tide"}, "The picked item shows on the big pip")
	var action: Button = t.host.overlay.find_child("WardrobeAction", true, false)
	var words := _texts(action)
	_check(words == [PlayerCopy.WARDROBE_BUY_FOR, "20,000"] and action.find_child("PollenMark", true, false) != null, "Its button says Buy for [grain] 20,000 and nothing more: " + str(words))
	await t.flow.act("tide")
	var sheet: Node = t.host.ui.find_child("WardrobeConfirm", true, false)
	_check(sheet != null and t.fake.sent.size() == 1, "Buy opens the confirm card and sends nothing yet")
	var texts := _texts(sheet)
	_check("24,000" in texts and "Tide" in texts and "4,000" in texts and _no_money(sheet), "The card shows the balance, the item, the cost and what is left, with no money figure: " + str(texts))
	_check(sheet.find_child("WardrobeConfirmPip", true, false) != null and sheet.find_children("PollenMark", "", true, false).size() == 3, "It shows the item on a pip and the grain on each row")
	t.fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "op": "spend", "kind": "item", "id": "tide", "pieces": ["tide"], "cost": 20000.0, "balance": 4000.0}}]
	await t.flow.confirm_buy("tide", 20000)
	_check(t.fake.sent.size() == 2 and t.fake.sent[1].path == "/v1/pollen/spend" and t.fake.sent[1].body.expected_cost == 20000 and t.fake.sent[1].body.id == "tide", "Its Buy sends the purchase at the cost the card showed")
	_check("tide" in t.store.view(SERVER, ME).items and t.flow.model().balance == 4000 and PlayerCopy.WARDROBE_BOUGHT % "Tide" in t.host.toasts, "Then it is owned, the balance follows, and the player is told")
	_check(_texts(t.host.overlay.find_child("WardrobeAction", true, false)) == [PlayerCopy.WARDROBE_WEAR], "The bought item now offers Wear")
	var lamp: Dictionary = t.flow._entry("lighthouse_lamp")
	_check(lamp.locked and str(lamp.unlock_name) != "level-next", "A Special waits for its chapter, named by title")
	t.flow.select("lighthouse_lamp")
	_check((t.host.overlay.find_child("WardrobeAction", true, false) as Button).disabled and PlayerCopy.WARDROBE_LOCKED % lamp.unlock_name in _texts(t.host.overlay), "A locked Special's button is off and says where it opens")
	await t.flow.act("lighthouse_lamp")
	_check(t.fake.sent.size() == 2, "A locked Special cannot be bought")
	var back := {"asked": false}
	t.flow.back_requested.connect(func() -> void: back.asked = true)
	(t.host.overlay.find_child("WardrobeBack", true, false) as Button).pressed.emit()
	_check(back.asked, "Back asks the host to leave")
	t.flow.show_wardrobe("home")
	_check(t.host.opened.back() == "home", "Opened from Home, the back history hears it opened over Home")
	t.host.queue_free()
	await _frames(2)

## The shop's featured item from the server: the top slot and the default pick, or the built-in shelf.
func _server_featured() -> void:
	var t := _setup()
	t.fake.replies = [_answer([], {}, 24000)]
	t.flow.show_wardrobe()
	await _frames()
	var built_in: Array = t.flow.model().featured
	_check(built_in == ["lighthouse_lamp", "seashell", "daisy", "straw_hat"] and t.store.featured_code(SERVER, ME) == 0, "With no featured item from the server, the built-in shelf of week 3 shows: " + str(built_in))
	# Codes arrive as JSON numbers: 4 is the Tide (content/cosmetics/tide.gd).
	t.store.note_featured(SERVER, ME, 4.0)
	var model: Dictionary = t.flow.model()
	_check(model.featured == ["tide", "seashell", "daisy", "straw_hat"] and model.selected == "tide", "The server's pick takes the top slot, first on the shelf, and is the default pick: " + str(model.featured))
	_check(t.host.overlay.find_child("WardrobeShelfCard_tide", true, false) != null, "An open Wardrobe draws the new pick as soon as it arrives")
	t.store.note_featured(SERVER, ME, 1.0)
	model = t.flow.model()
	_check(model.featured.front() == "daisy" and model.featured.count("daisy") == 1 and model.featured.has("seashell"), "A Common featured moves to the top slot and is not shown twice: " + str(model.featured))
	# Unknown, earned (Gold leaf, 7), Orchard (Apple hood, 10, Fruits only) and malformed codes keep the built-in shelf.
	for code: Variant in [998.0, 7.0, 10.0, "4", -1.0, 4.5, null]:
		t.store.note_featured(SERVER, ME, code)
		_check(t.flow.model().featured == built_in, "A featured code of %s keeps the built-in shelf" % [code])
	t.store.note_featured(SERVER, ME, 4.0)
	var offline: RefCounted = Connectivity.new()
	while offline.online(): offline.note_unreached()
	t.flow.client.connectivity = offline
	_check(t.flow.model().featured == built_in, "Offline, the built-in shelf shows")
	t.host.queue_free()
	await _frames(2)
	# An item the server does not offer (not released) is never featured.
	var hidden := _setup()
	var answer := _answer([], {}, 24000)
	answer.data.wardrobe.offered = (answer.data.wardrobe.offered as Array).filter(func(id: String) -> bool: return id != "tide")
	hidden.fake.replies = [answer]
	hidden.store.note_featured(SERVER, ME, 4.0)
	hidden.flow.show_wardrobe()
	await _frames()
	var shown: Dictionary = hidden.flow.model()
	_check(shown.featured == built_in and not shown.items.any(func(entry: Dictionary) -> bool: return entry.id == "tide"), "An unreleased item is neither listed nor featured: " + str(shown.featured))
	hidden.host.queue_free()
	await _frames(2)

## A Buy tapped while the first read is still out waits for it, then opens the card: the first tap registers.
func _first_tap_waits() -> void:
	var t := _setup()
	t.store.note_view(SERVER, ME, _answer([], {}, 24000).data)
	t.wallet.note_wallet(SERVER, ME, _answer([], {}, 24000).data)
	t.fake.delay = 12
	t.fake.replies = [_answer([], {}, 24000)]
	t.flow.show_wardrobe()
	await process_frame
	t.flow.select("daisy")
	_check(t.flow._client().busy(), "The read is still out")
	t.flow.tap_action("daisy")
	await _frames(3)
	_check(t.host.ui.find_child("WardrobeConfirm", true, false) == null, "The tap waits while the read is out")
	await _frames(20)
	_check(t.host.ui.find_child("WardrobeConfirm", true, false) != null, "Then the confirm card opens, without a second tap")
	t.host.queue_free()
	await _frames(2)

func _short_card() -> void:
	for bundles: bool in [false, true]:
		var t := _setup(true, bundles)
		t.fake.replies = [_answer([], {}, 14500)]
		t.flow.show_wardrobe()
		await _frames()
		_check(_plus_shown(t.host.overlay) == bundles, "The chip's + shows only while bundles sell (%s)" % bundles)
		var opened: Array = []
		var pollen := {"count": 0}
		t.flow.store_requested.connect(func() -> void: opened.append("store"))
		t.flow.pollen_requested.connect(func() -> void: pollen.count += 1)
		var chip: Control = t.host.overlay.find_child("PollenChip", true, false)
		chip.amount_pressed.emit()
		_check(pollen.count == 1 and opened.is_empty(), "The chip's balance asks for the Pollen page")
		if bundles:
			chip.plus_pressed.emit()
			_check(opened == ["store"], "The chip's + asks for the store")
			opened.clear()
		t.flow.select("tide")
		await t.flow.act("tide")
		var sheet: Node = t.host.ui.find_child("WardrobeShort", true, false)
		var words := _texts(sheet)
		_check(sheet != null and t.fake.sent.size() == 1, "A short balance opens the short card and sends nothing")
		_check(PlayerCopy.WARDROBE_SHORT_NOTE % ["Tide", "20,000", "14,500"] in words and PlayerCopy.WARDROBE_SHORT_NEEDED in words and "5,500" + PlayerCopy.WARDROBE_SHORT_MORE in words, "It says what it costs, what you have and Needed: 5,500 more: " + str(words))
		_check(not "It stays in the shop." in words and PlayerCopy.WARDROBE_SHORT_EARN in words, "It says to keep playing with friends, and no more that it stays in the shop")
		_check(not words.any(func(text: String) -> bool: return text.contains("$") or text.contains("week") or text.contains("day")), "It never shows money or a time to earn it")
		_check((PlayerCopy.WARDROBE_SHORT_BUNDLE % "Pouch" in words) == bundles and words.any(func(text: String) -> bool: return text.contains("Pinch") or text.contains("Basket") or text.contains("Wheelbarrow")) == false,
			"While bundles sell it names the smallest bundle that covers 5,500, the Pouch (%s): %s" % [bundles, words])
		var buy: BaseButton = sheet.find_child("WardrobeShortBuy", true, false)
		_check((buy != null) == bundles and (sheet.find_child("WardrobeShortBundle", true, false) != null) == bundles and sheet.find_child("WardrobeGetPollen", true, false) == null, "The bundle and its buy button show only while bundles sell (%s)" % bundles)
		if buy != null:
			_check(_texts(buy) == ["Pouch"] and t.host.pollen_store_flow.purchase.loads == 1, "Before the store priced it the button names the Pouch, and the card asks for the prices: " + str(_texts(buy)))
			buy.pressed.emit()
			await _frames(2)
			_check(opened.is_empty() and t.host.ui.find_child("WardrobeShort", true, false) != null, "Its tap stays on the card and opens no store page")
		sheet.close()
		await _frames(2)
		t.flow.select("lantern")
		await t.flow.act("lantern")
		var epic: Node = t.host.ui.find_child("WardrobeShort", true, false)
		_check(epic != null and (PlayerCopy.WARDROBE_SHORT_BUNDLE % "Basket" in _texts(epic)) == bundles, "Short 35,500 for an Epic: the jar bundle, shown as the Basket, while bundles sell (%s)" % bundles)
		if bundles:
			var gets: Node = epic.find_child("WardrobeShortBundleGets", true, false)
			_check(gets != null and gets.find_child("PollenMark", true, false) != null and _texts(gets) == ["44,000" + PlayerCopy.WARDROBE_SHORT_BUNDLE_GETS], "Under it the grain and what the Jar gives, its bonus in: " + str(_texts(gets)))
		_check(t.flow.model().get("bundles") == bundles, "The model says whether bundles sell")
		t.host.queue_free()
		await _frames(2)
	# A Special 99,500 short points to the Basket (unlocked here so it is buyable).
	var s := _setup(true, true)
	s.fake.replies = [_answer([], {}, 500, ["lighthouse_lamp"])]
	s.flow.show_wardrobe()
	await _frames()
	s.flow.select("lighthouse_lamp")
	await s.flow.act("lighthouse_lamp")
	var special: Node = s.host.ui.find_child("WardrobeShort", true, false)
	_check(special != null and PlayerCopy.WARDROBE_SHORT_BUNDLE % "Wheelbarrow" in _texts(special) and special.find_child("WardrobeShortBuy", true, false) != null, "Short 99,500 for a Special: the basket bundle, shown as the Wheelbarrow")
	s.host.queue_free()
	await _frames(2)
	# With the first bundle gift on, a 50,000 gap is the jar's 44,000 and its 8,800 gift (shown as the Basket); past the basket (the Wheelbarrow) it gets you closest.
	for row: Array in [[0, "jar", PlayerCopy.WARDROBE_SHORT_BUNDLE], [-100000, "basket", PlayerCopy.WARDROBE_SHORT_BUNDLE_CLOSEST]]:
		var g := _setup(true, true)
		g.fake.replies = [_answer([], {}, row[0], [], {"first_gift": true, "first_gift_percent": 20.0, "spent_usd_cents": 0.0})]
		g.flow.show_wardrobe()
		await _frames()
		g.flow.select("lantern")
		await g.flow.act("lantern")
		var gifted: Node = g.host.ui.find_child("WardrobeShort", true, false)
		_check(gifted != null and row[2] % Bundles.display_name(row[1]) in _texts(gifted), "Balance %d with the gift on: %s" % [row[0], _texts(gifted)])
		# The store's confirm card sums the same: the bundle with its bonus and the 20% gift.
		var total := Bundles.adds(str(row[1]), {"first_gift": true, "first_gift_percent": 20})
		var value: Label = gifted.find_child("WardrobeShortBundleGets", true, false).find_child("PollenAmountValue", true, false)
		var long := PollenMoney.grouped(total) + PlayerCopy.WARDROBE_SHORT_BUNDLE_GETS_GIFT
		var fits := value.get_theme_font("font").get_string_size(long, HORIZONTAL_ALIGNMENT_LEFT, -1, value.get_theme_font_size("font_size")).x <= value.size.x
		_check(value.text == (long if fits else PollenMoney.grouped(total) + PlayerCopy.WARDROBE_SHORT_BUNDLE_GETS) and PollenMoney.grouped(total) == ("52,800" if row[1] == "jar" else "138,000"), "With the gift on it gives %s, naming the gift only while that fits: %s" % [PollenMoney.grouped(total), value.text])
		g.host.queue_free()
		await _frames(2)

## The frame's parts: tier frames and glow, the slot chips, the pip switch and the earned chip.
func _page_parts() -> void:
	var t := _setup()
	t.fake.replies = [_answer(["gold_leaf"], {}, 24000)]
	t.flow.show_wardrobe()
	await _frames()
	var page: Node = t.host.overlay
	_check(page.find_child("WardrobeShelf", true, false).visible and page.find_child("WardrobeStays", true, false).visible, "The shelf sits in its own panel and the page says every item stays in the shop")
	var chips: Array = page.find_child("WardrobeKinds", true, false).get_children().map(func(node: Node) -> String: return node.name)
	_check(chips == ["WardrobeKind_hat", "WardrobeKind_body", "WardrobeKind_leaf"], "Slot chips: Hat, Body and Leaf: " + str(chips))
	t.flow.set_kind("hat")
	var grid: Node = page.find_child("WardrobeItems", true, false)
	_check(grid.get_children().all(func(card: Node) -> bool: return str(t.flow._entry(str(card.name).trim_prefix("WardrobeCard_")).slot) == "hat"), "The Hat chip lists hats only")
	var lantern: Button = page.find_child("WardrobeCard_lantern", true, false)
	var style := lantern.get_theme_stylebox("normal") as StyleBoxFlat
	_check(style.border_color == TierFrame.frame("epic") and style.shadow_size > 0, "An Epic card has its frame and its glow")
	var daisy := (page.find_child("WardrobeCard_daisy", true, false) as Button).get_theme_stylebox("normal") as StyleBoxFlat
	_check(daisy.border_color == TierFrame.frame("common") and daisy.shadow_size == 0, "A Common card has its frame and no glow")
	_check(_texts(lantern).has(TierFrame.word("epic")) and lantern.find_child("TierMark", true, false) != null and lantern.find_child("PollenMark", true, false) != null and _no_money(lantern), "A card has the tier mark and word and the grain, with no money figure: " + str(_texts(lantern)))
	var shelf_card: Node = page.find_child("WardrobeShelfCard_lighthouse_lamp", true, false)
	_check(shelf_card != null and shelf_card.find_child("PollenAmountValue", true, false) != null and _no_money(shelf_card), "A shelf card has its price with no money figure: " + str(_texts(shelf_card)))
	t.flow.set_kind("leaf")
	var leaf: Button = page.find_child("WardrobeCard_gold_leaf", true, false)
	_check(leaf != null and (leaf.get_theme_stylebox("normal") as StyleBoxFlat).border_color == TierFrame.frame("earned") and leaf.find_child("WardrobeNotForSale", true, false) != null, "An earned item has the Earned frame and the Not for sale chip")
	var pip: Control = page.find_child("WardrobePip", true, false)
	t.flow.set_view("friend")
	await process_frame
	var friend: Control = page.find_child("WardrobePip", true, false)
	_check(friend != pip and friend._color == SpiritLook.MINT and t.flow.model().view == "friend", "As your friend sees you: the pip is mint")
	t.flow.set_view("you")
	_check((page.find_child("WardrobePip", true, false) as Control)._color == SpiritLook.PEACH, "Your pip: peach again")
	_check(PlayerCopy.WARDROBE_DRAG in _texts(page), "Drag to turn your pip.")
	_check(PlayerCopy.WARDROBE_NOTE == "Customize your little pip!" and PlayerCopy.WARDROBE_NOTE in _texts(page), "The header says Customize your little pip!")
	t.host.queue_free()
	await _frames(2)

## Nothing kept and no answer: the page says the wardrobe isn't reachable and offers Try again, which reads again.
func _offline() -> void:
	var t := _setup()
	t.flow.show_wardrobe()
	_check(PlayerCopy.WARDROBE_LOADING in _texts(t.host.overlay), "While the first read is out the page says it is opening")
	await _frames()
	var page: Node = t.host.overlay
	_check(PlayerCopy.WARDROBE_OFFLINE in _texts(page) and (page.find_child("WardrobeRetry", true, false) as Control).visible, "Offline: the page says so and offers Try again")
	_check(page.find_child("PollenChip", true, false) == null and not (page.find_child("WardrobeAction", true, false) as Control).visible, "Offline: no balance it does not know and no button")
	t.fake.replies = [_answer([], {}, 24000)]
	(page.find_child("WardrobeRetry", true, false) as Button).pressed.emit()
	await _frames()
	_check(t.fake.sent.size() == 2 and not PlayerCopy.WARDROBE_OFFLINE in _texts(page) and "24,000" in _texts(page.find_child("WardrobeBalance", true, false)), "Try again reads again and the page fills in")
	t.host.queue_free()
	await _frames(2)

## A refund the server took back leaves the balance below zero: it shows as it is, and Buy says why it can't.
func _negative_balance() -> void:
	var t := _setup()
	t.fake.replies = [_answer([], {}, -2100)]
	t.flow.show_wardrobe()
	await _frames()
	_check("-2,100" in _texts(t.host.overlay.find_child("WardrobeBalance", true, false)), "A balance below zero shows as it is")
	t.flow.set_kind("hat")
	t.flow.select("daisy")
	await t.flow.act("daisy")
	var sheet: Node = t.host.ui.find_child("WardrobeShort", true, false)
	_check(sheet != null and "3,100" + PlayerCopy.WARDROBE_SHORT_MORE in _texts(sheet) and t.fake.sent.size() == 1, "The short card counts the real gap (3,100 more) and nothing is sent")
	t.host.queue_free()
	await _frames(2)

func _wearing() -> void:
	var t := _setup()
	t.store.note_view(SERVER, ME, _answer(["daisy", "tide"], {}, 3000).data)
	t.wallet.note_wallet(SERVER, ME, _answer([], {}, 3000).data)
	t.fake.replies = [_answer(["daisy", "tide"], {}, 3000)]
	t.flow.show_wardrobe()
	await _frames()
	t.flow.select("daisy")
	_check(_texts(t.host.overlay.find_child("WardrobeAction", true, false)) == [PlayerCopy.WARDROBE_WEAR], "An owned item offers Wear")
	t.fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "op": "equip", "look": {"hat": "daisy"}, "revision": 9.0e12}}]
	await t.flow.act("daisy")
	_check(t.fake.sent[-1].path == "/v1/pollen/equip" and t.fake.sent[-1].body.look == {"hat": "daisy"}, "Wear sends the whole look")
	_check(t.flow.model().items.filter(func(entry: Dictionary) -> bool: return entry.worn).map(func(entry: Dictionary) -> String: return entry.id) == ["daisy"], "Then it shows as worn")
	_check(_texts(t.host.overlay.find_child("WardrobeAction", true, false)) == [PlayerCopy.WARDROBE_TAKE_OFF], "A worn item offers Take off")
	t.fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "op": "equip", "look": {}, "revision": 9.0e12 + 1}}]
	await t.flow.act("daisy")
	_check(t.fake.sent[-1].body.look == {} and t.store.view(SERVER, ME).look.is_empty(), "Take off sends the look without it")
	t.flow.set_tab("owned")
	_check(t.host.overlay.find_child("WardrobeCard_lantern", true, false) == null and t.host.overlay.find_child("WardrobeCard_daisy", true, false) != null, "Owned lists only what the player has")
	# A worn item the server no longer releases ("bud" ships unreleased, not offered here) is off the big pip.
	t.store.note_view(SERVER, ME, _answer(["bud", "daisy"], {"leaf": "bud", "hat": "daisy"}, 3000).data)
	var drawn: Dictionary = t.flow.model().preview
	_check(drawn.get("hat") == "daisy" and not "bud" in drawn.values(), "The big pip drops a withdrawn worn item and keeps the rest: %s" % [drawn])
	t.host.queue_free()
	await _frames(2)

## The same wardrobe on both builds: the one that sells shows the shop, the one that sells nothing only what is owned.
func _owned_only() -> void:
	for sells: bool in [true, false]:
		var t := _setup()
		t.flow.surfaces = PollenSurfaces.new(sells, sells)
		t.store.set_enabled(SERVER, ME, true, true, true)
		t.store.note_view(SERVER, ME, _answer(["daisy"], {}, 3000).data)
		t.wallet.note_wallet(SERVER, ME, _answer([], {}, 3000).data)
		t.fake.replies = [_answer(["daisy"], {}, 3000)]
		t.flow.show_wardrobe()
		await _frames()
		var model: Dictionary = t.flow.model()
		var page: Node = t.host.overlay
		var shelf: Control = page.find_child("WardrobeShelf", true, false)
		var all_tab: Control = page.find_child("WardrobeTab_all", true, false)
		_check(t.flow.available() and "3,000" in _texts(page.find_child("WardrobeBalance", true, false)), "%s: the Wardrobe opens with the balance" % _build(sells))
		if sells:
			_check(model.shop and model.tab == "all" and model.items.size() == 9 and all_tab.visible and shelf.visible and _plus_shown(page), "Selling: the tabs, the shelf, every item and the chip's +")
			_check(t.flow._error_line("not_owned") == PlayerCopy.WARDROBE_ERRORS.not_owned, "Selling: refusals keep their words")
		else:
			_check(not model.shop and not model.bundles and model.tab == "owned" and model.featured.is_empty() and model.items.map(func(entry: Dictionary) -> String: return entry.id) == ["daisy", "gold_leaf", "every_hard", "top_ten_ribbon"], "Selling nothing: the owned item and the earned ones, no shelf, no bundles")
			_check(all_tab.visible and (page.find_child("WardrobeTab_owned", true, false) as Control).visible and not shelf.visible and page.find_child("WardrobeCard_tide", true, false) == null and not _plus_shown(page), "Selling nothing: Owned first with All items for the earned ones, no shelf, no item on sale, no +")
			_check(not _texts(page).any(func(text: String) -> bool: return text.contains("$") or text.contains("Buy") or text.contains("sale") or text.contains("about") or text == PlayerCopy.WARDROBE_STAYS), "Selling nothing: no price anywhere: " + str(_texts(page)))
			t.flow.set_tab("all")
			_check(t.flow.model().tab == "all" and page.find_child("WardrobeCard_tide", true, false) == null and not _texts(page).any(func(text: String) -> bool: return text.contains("Buy") or text.contains("sale")), "Selling nothing: All items holds no item on sale and no sale wording")
			t.flow.set_tab("owned")
			var sent: int = t.fake.sent.size()
			await t.flow.act("tide")
			t.flow.confirm_buy("tide", 20000)
			await _frames()
			_check(t.fake.sent.size() == sent and t.host.ui.get_child_count() == 0, "Selling nothing: an item on sale is never bought and no card opens")
			_check(["not_owned", "pollen_short", "pollen_price_changed"].all(func(code: String) -> bool: return t.flow._error_line(code) == PlayerCopy.WARDROBE_ERROR) and t.flow._error_line("busy") == PlayerCopy.WARDROBE_ERRORS.busy, "Selling nothing: a refusal never says buy or price")
			t.flow.select("daisy")
			_check(_texts(page.find_child("WardrobeAction", true, false)) == [PlayerCopy.WARDROBE_WEAR], "Selling nothing: an owned item offers Wear")
			t.fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "op": "equip", "look": {"hat": "daisy"}, "revision": 9.0e12}}]
			await t.flow.act("daisy")
			_check(t.fake.sent[-1].path == "/v1/pollen/equip" and t.fake.sent[-1].body.look == {"hat": "daisy"}, "Selling nothing: Wear sends the look")
			t.store.note_view(SERVER, ME, _answer([], {}, 3000).data)
			t.flow._redraw()
			_check(PlayerCopy.WARDROBE_NOTHING_EARNED in _texts(page) and not PlayerCopy.WARDROBE_NOTHING_OWNED in _texts(page), "Selling nothing: an empty Wardrobe never mentions buying")
		t.host.queue_free()
		await _frames(2)

## The server's wallet read with the wardrobe on and the shop off: owned items only, no prices, no name price.
static func _owned_answer(items: Array, balance: int) -> Dictionary:
	return {"ok": true, "status": 200, "data": {"schema_version": 1.0, "balance": float(balance), "earned": float(balance), "bank": 12.0,
		"wardrobe": {"items": items, "packs": [], "look": {}, "look_revision": 1.0, "offered": ["daisy", "seashell", "straw_hat", "tide", "lantern", "lighthouse_lamp", "gold_leaf", "top_ten_ribbon"]}}}

## The wardrobe on and the shop off on the server, on the build that sells (Android) and the one that sells nothing (iPhone).
func _server_shop_off() -> void:
	for sells: bool in [true, false]:
		var t := _setup(false)
		t.store.set_enabled(SERVER, ME, true, false, true)
		t.wallet.set_enabled(SERVER, ME, true)
		t.flow.surfaces = PollenSurfaces.new(sells, sells)
		var label := "%s, shop off" % _build(sells)
		t.store.note_view(SERVER, ME, _owned_answer(["gold_leaf", "top_ten_ribbon"], 3000).data)
		t.wallet.note_wallet(SERVER, ME, _owned_answer([], 3000).data)
		t.fake.replies = [_owned_answer(["gold_leaf", "top_ten_ribbon"], 3000)]
		_check(t.flow.available() and not t.store.bundles(SERVER, ME), label + ": the Wardrobe opens, and bundles never sell without the shop")
		t.flow.show_wardrobe()
		await _frames()
		var model: Dictionary = t.flow.model()
		var page: Node = t.host.overlay
		_check("3,000" in _texts(page.find_child("WardrobeBalance", true, false)) and not _plus_shown(page), label + ": the balance shows, with no +")
		var ids: Array = model.items.map(func(entry: Dictionary) -> String: return entry.id)
		ids.sort()
		_check(not model.shop and model.tab == "owned" and model.featured.is_empty() and ids == ["gold_leaf", "top_ten_ribbon"], label + ": only the earned items: " + str(ids))
		_check(model.items.all(func(entry: Dictionary) -> bool: return entry.owned and not entry.sold and not entry.locked and int(entry.price) == 0), label + ": nothing on sale, locked or priced")
		_check(not (page.find_child("WardrobeTab_all", true, false) as Control).visible and not (page.find_child("WardrobeShelf", true, false) as Control).visible, label + ": Owned alone and no shelf")
		var words := _texts(page)
		_check(not words.any(func(text: String) -> bool: return text.contains("$") or text.contains("Buy") or text.contains("sale") or text.contains("about")), label + ": no price and no buy wording: " + str(words))
		_check(page.find_child("WardrobeNotForSale", true, false) == null, label + ": no Not for sale chip when nothing is sold")
		t.flow.set_tab("all")
		_check(t.flow.model().tab == "owned", label + ": All items cannot be chosen")
		var sent: int = t.fake.sent.size()
		await t.flow.act("tide")
		t.flow.confirm_buy("tide", 1000)
		await _frames()
		_check(t.fake.sent.size() == sent and t.host.ui.get_child_count() == 0, label + ": nothing is bought and no card opens")
		_check(t.flow._error_line("not_owned") == PlayerCopy.WARDROBE_ERROR, label + ": a refusal never says buy")
		t.flow.select("gold_leaf")
		_check(_texts(page.find_child("WardrobeAction", true, false)) == [PlayerCopy.WARDROBE_WEAR], label + ": an earned item offers Wear")
		t.fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "op": "equip", "look": {"leaf": "gold_leaf"}, "revision": 9.0e12}}]
		await t.flow.act("gold_leaf")
		_check(t.fake.sent[-1].path == "/v1/pollen/equip" and t.fake.sent[-1].body.look == {"leaf": "gold_leaf"}, label + ": Wear sends the look")
		t.store.note_view(SERVER, ME, _owned_answer([], 3000).data)
		t.flow._redraw()
		_check(PlayerCopy.WARDROBE_NOTHING_EARNED in _texts(page) and not PlayerCopy.WARDROBE_NOTHING_OWNED in _texts(page), label + ": the empty Wardrobe says " + PlayerCopy.WARDROBE_NOTHING_EARNED)
		t.host.queue_free()
		await _frames(2)

func _empty_lists() -> void:
	var t := _setup()
	t.flow.show_wardrobe()
	var page: Node = t.host.overlay
	_check(_empty(page) == null, "Empty lists: no drawing while the first read is out")
	await _frames()
	_check(_empty(page) == null and PlayerCopy.WARDROBE_OFFLINE in _texts(page), "Empty lists: offline says so, with no drawing")
	t.fake.replies = [_answer([], {}, 24000)]
	await t.flow.refresh()
	_check(_empty(page) == null and (page.find_child("WardrobeItems", true, false) as Control).visible, "Empty lists: none while things are on sale")
	t.flow.set_tab("owned")
	var empty: Control = _empty(page)
	_check(empty != null and empty.art == "wardrobe" and _texts(page).count(PlayerCopy.WARDROBE_NOTHING_OWNED) == 1 and not (page.find_child("WardrobeItems", true, false) as Control).visible, "Nothing owned: the drawing with its line, once")
	await _frames(3)
	var drawn: int = empty.draw_count if empty != null else -1
	t.flow._redraw()
	await _frames(20)
	_check(drawn >= 1 and _empty(page) == empty and empty.draw_count == drawn, "Nothing owned: a redraw with nothing new keeps the drawing, and idle frames draw nothing")
	t.flow.set_tab("all")
	_check(_empty(page) == null and (page.find_child("WardrobeItems", true, false) as Control).visible, "Back to All items: the drawing goes and the items show again")
	t.flow.set_tab("owned")
	var bare: Dictionary = _answer([], {}, 24000).data
	bare.wardrobe.offered = []
	t.store.note_view(SERVER, ME, bare)
	t.flow.set_tab("all")
	empty = _empty(page)
	_check(empty != null and empty.art == "wardrobe" and PlayerCopy.WARDROBE_NOTHING_IN_SHOP in _texts(page) and not (page.find_child("WardrobeShelf", true, false) as Control).visible, "Nothing in the shop: the drawing with its line")
	t.flow.set_tab("owned")
	_check(_texts(page).has(PlayerCopy.WARDROBE_NOTHING_OWNED) and not _texts(page).has(PlayerCopy.WARDROBE_NOTHING_IN_SHOP), "Both tabs empty: switching tabs changes the line")
	t.store.set_enabled(SERVER, ME, true, false, true)
	t.flow._redraw()
	empty = _empty(page)
	_check(empty != null and empty.art == "wardrobe" and PlayerCopy.WARDROBE_NOTHING_EARNED in _texts(page) and not PlayerCopy.WARDROBE_NOTHING_OWNED in _texts(page), "The shop off: the drawing says what you earn shows here")
	t.host.queue_free()
	await _frames(2)

func _get_more() -> void:
	var t := _setup()
	t.store.note_view(SERVER, ME, _answer(["daisy", "gold_leaf"], {}, 24000).data)
	t.wallet.note_wallet(SERVER, ME, _answer([], {}, 24000).data)
	t.fake.replies = [_answer(["daisy", "gold_leaf"], {}, 24000)]
	t.flow.show_wardrobe()
	await _frames()
	var page: Node = t.host.overlay
	_check(page.find_child("WardrobeGetMore", true, false) == null, "Get more: not on All items")
	t.flow.set_tab("owned")
	var kinds: Array = t.flow.model().kinds
	_check(kinds == ["hat", "leaf"], "Get more: Owned has the Hat and Leaf chips: " + str(kinds))
	for kind: String in kinds:
		t.flow.set_kind(kind)
		var grid: Node = page.find_child("WardrobeItems", true, false)
		var tile: Button = page.find_child("WardrobeGetMore", true, false)
		_check(tile != null and tile.get_parent() == grid and grid.get_child(-1) == tile and grid.get_child_count() == 2 and tile.custom_minimum_size == (Page.CARD_HEAD_SIZE if kind in Page.HEAD_KINDS else Page.CARD_SIZE), "Get more: the last card on Owned %s, an item card's size" % kind)
		_check(tile != null and _texts(tile) == [PlayerCopy.WARDROBE_GET_MORE] and tile.accessibility_name == PlayerCopy.WARDROBE_GET_MORE and tile.find_child("PipAvatar*", true, false) == null and tile.find_children("*", "SubViewport", true, false).is_empty(), "Get more: its words and the hanger drawing, with no pip render on %s" % kind)
	t.flow.select("gold_leaf")
	var picked: Button = page.find_child("WardrobeGetMore", true, false)
	_check(picked != null and (picked.get_theme_stylebox("normal") as StyleBoxFlat).bg_color.a == 0.0 and (picked.get_theme_stylebox("normal") as StyleBoxFlat).border_width_left == 0, "Get more: picking an item leaves the card's dashed look alone")
	picked.pressed.emit()
	var model: Dictionary = t.flow.model()
	_check(model.tab == "all" and model.kind == "hat" and page.find_child("WardrobeGetMore", true, false) == null, "Get more on Leaf (nothing more to buy there): All items on Hat: %s %s" % [model.tab, model.kind])
	t.flow.set_tab("owned")
	t.flow.set_kind("hat")
	page.find_child("WardrobeGetMore", true, false).pressed.emit()
	model = t.flow.model()
	_check(model.tab == "all" and model.kind == "hat" and page.find_child("WardrobeCard_seashell", true, false) != null, "Get more on Hat: All items on Hat")
	t.flow.set_tab("owned")
	_check(t.flow.model().more and page.find_child("WardrobeGetMore", true, false) != null, "Get more: back on Owned")
	t.store.set_enabled(SERVER, ME, true, false, true)
	t.flow._redraw()
	_check(not t.flow.model().more and page.find_child("WardrobeGetMore", true, false) == null, "Get more: gone when the shop turns off while Owned shows")
	t.store.set_enabled(SERVER, ME, true, true, false)
	t.store.note_view(SERVER, ME, _answer(SOLD + ["gold_leaf"], {}, 24000).data)
	t.flow.set_tab("owned")
	_check(page.find_child("WardrobeGetMore", true, false) == null, "Get more: none once everything on sale is owned")
	t.store.note_view(SERVER, ME, _answer([], {}, 24000).data)
	t.flow._redraw()
	_check(page.find_child("WardrobeGetMore", true, false) == null and _empty(page) != null, "Get more: none on an empty Owned, which keeps its drawing")
	t.host.queue_free()
	await _frames(2)
	for sells: bool in [true, false]:
		var off := _setup(false)
		off.store.set_enabled(SERVER, ME, true, false, true)
		off.wallet.set_enabled(SERVER, ME, true)
		off.flow.surfaces = PollenSurfaces.new(sells, sells)
		off.store.note_view(SERVER, ME, _owned_answer(["gold_leaf", "top_ten_ribbon"], 3000).data)
		off.fake.replies = [_owned_answer(["gold_leaf", "top_ten_ribbon"], 3000)]
		off.flow.show_wardrobe()
		await _frames()
		_check(off.flow.model().tab == "owned" and off.host.overlay.find_child("WardrobeCard_gold_leaf", true, false) != null and off.host.overlay.find_child("WardrobeGetMore", true, false) == null, "%s, shop off: no Get more" % _build(sells))
		off.flow.show_more("hat")
		_check(off.flow.model().tab == "owned", "%s, shop off: Get more never opens All items" % _build(sells))
		off.host.queue_free()
		await _frames(2)

## The page's empty list drawing, or null.
static func _empty(page: Node) -> Control:
	var found: Array = page.find_children("EmptyState", "", true, false).filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())
	return found[0] if found.size() == 1 else null

## Whether the balance chip's + shows.
static func _plus_shown(page: Node) -> bool:
	var plus: Node = page.find_child("PollenChipPlus", true, false)
	return plus != null and (plus as Control).is_visible_in_tree()

static func _build(sells: bool) -> String:
	return "Selling" if sells else "Selling nothing"

## Whether nothing visible under `node` names money ("$" or "about").
static func _no_money(node: Node) -> bool:
	return not _texts(node).any(func(text: String) -> bool: return text.contains("$") or text.contains("about"))

## The gift's longer words show only while they fit: the total alone on a narrow line, the words on a wide one.
func _gets_fit() -> void:
	for row: Array in [[150.0, "138,000" + PlayerCopy.WARDROBE_SHORT_BUNDLE_GETS], [900.0, "138,000" + PlayerCopy.WARDROBE_SHORT_BUNDLE_GETS_GIFT]]:
		var holder := Control.new()
		root.add_child(holder)
		var line: HBoxContainer = Sheets._gets_line(138000, true)
		holder.add_child(line)
		line.size = Vector2(row[0], 24)
		await _frames(3)
		var value: Label = line.find_child("PollenAmountValue", true, false)
		_check(value.text == row[1] and line.size.x <= row[0] + 0.5, "At %d px the line says %s" % [row[0], value.text])
		holder.queue_free()
	await _frames(2)

## Every visible word under `node`.
## A finger down and up on a greyed button (it has no `pressed` to emit).
func _tap_greyed(button: Button) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = button.size * 0.5
		button.gui_input.emit(event)

static func _texts(node: Node) -> Array:
	var out: Array = []
	if node == null: return out
	if node is CanvasItem and not (node as CanvasItem).visible: return out
	if (node is Label or node is Button) and not str(node.text).is_empty(): out.append(node.text)
	for child: Node in node.get_children(): out.append_array(_texts(child))
	return out

## Earned items in All items on the build that sells: every one the server
## offers, on its slot chip, locked with no price; picking one tries it on and
## says how it is earned; nothing buys it, features it or counts it as more to buy.
func _earned_in_shop() -> void:
	var earned := ["gold_leaf", "every_hard", "top_ten_ribbon"]
	var t := _setup()
	t.store.note_view(SERVER, ME, _answer(["daisy"], {}, 100).data)
	t.wallet.note_wallet(SERVER, ME, _answer([], {}, 100).data)
	t.fake.replies = [_answer(["daisy"], {}, 100)]
	t.flow.show_wardrobe()
	await _frames()
	var page: Node = t.host.overlay
	var model: Dictionary = t.flow.model()
	var rows: Array = model.items.filter(func(entry: Dictionary) -> bool: return entry.id in earned)
	_check(model.tab == "all" and rows.size() == 3 and rows.all(func(entry: Dictionary) -> bool: return not entry.owned and not entry.sold and int(entry.price) == 0 and not entry.locked and entry.tier == "earned"), "Earned in the shop: all three listed, not owned, not sold, no price")
	_check(rows.all(func(entry: Dictionary) -> bool: return entry.earn == Catalog.earn(entry.id) and not str(entry.earn).is_empty()), "Earned in the shop: each row carries how it is earned")
	for kind: Array in [["leaf", ["gold_leaf", "every_hard"]], ["hat", ["top_ten_ribbon"]]]:
		t.flow.set_kind(kind[0])
		for id: String in kind[1]:
			var card: Button = page.find_child("WardrobeCard_" + id, true, false)
			_check(card != null and card.find_child("WardrobeNotForSale", true, false) != null and card.find_child("PollenMark", true, false) == null and card.find_child("WardrobeTag", true, false) == null and _texts(card).has(TierFrame.word("earned")), "Earned in the shop: %s on the %s chip with the Earned word and lock, no price, no Yours: %s" % [id, kind[0], _texts(card)])
	_check(t.flow.model().kinds == ["hat", "body", "leaf"], "Earned in the shop: the Leaf chip shows for the earned leaves")
	var weeks_clean := true
	for week: int in range(0, 60):
		t.flow.week = week
		if (t.flow.model().featured as Array).any(func(id: String) -> bool: return id in earned): weeks_clean = false
	t.flow.week = 3
	_check(weeks_clean, "Earned in the shop: never on the Featured shelf, any week")
	for id: String in earned:
		t.flow.select(id)
		var action: Control = page.find_child("WardrobeAction", true, false)
		var note: Label = page.find_child("WardrobeItemNote", true, false)
		_check(not action.visible and note.visible and note.text == Catalog.earn(id) and (page.find_child("WardrobeItemName", true, false) as Label).text == Catalog.display_name(id), "Earned in the shop: picking %s shows its name and how it is earned, with no button: %s" % [id, note.text])
		_check(t.flow.model().preview.get(Catalog.slot(id), "") == id, "Earned in the shop: picking %s tries it on the big pip" % id)
	_check(PlayerCopy.COSMETIC_GOLD_LEAF_EARN == "Hold first place on any chapter board, together." and PlayerCopy.COSMETIC_EVERY_HARD_EARN == "Clear every chapter on Hard, together." and PlayerCopy.COSMETIC_TOP_TEN_RIBBON_EARN == "Finish in a chapter board's top 10, together.", "Earned in the shop: the three lines")
	t.flow.select("top_ten_ribbon")
	t.flow.set_tab("owned")
	var owned_model: Dictionary = t.flow.model()
	_check(owned_model.selected == "daisy" and not owned_model.preview.has("leaf") and owned_model.preview.get("hat", "") == "daisy" and not (page.find_child("WardrobeItemNote", true, false) as Control).visible, "Earned in the shop: on Owned an earned item picked on All items gives way to what is owned: %s" % [owned_model.selected])
	t.flow.set_tab("all")
	_check(t.flow.model().selected == "top_ten_ribbon", "Earned in the shop: back on All items it is picked again")
	var sent: int = t.fake.sent.size()
	await t.flow.act("every_hard")
	await _frames()
	_check(t.fake.sent.size() == sent and t.host.ui.get_child_count() == 0, "Earned in the shop: nothing is sent and no card opens, not even the short card on a low balance")
	t.flow.set_tab("owned")
	_check(not t.flow.model().items.any(func(entry: Dictionary) -> bool: return entry.id in earned and entry.owned) and page.find_child("WardrobeCard_gold_leaf", true, false) == null, "Earned in the shop: Owned lists none of them")
	t.store.note_view(SERVER, ME, _answer(SOLD + ["gold_leaf"], {}, 100).data)
	t.flow._redraw()
	_check(not t.flow.model().more and page.find_child("WardrobeGetMore", true, false) == null and Flow._buyable_slots(t.flow.model().items).is_empty(), "Earned in the shop: with everything on sale owned, the earned ones left never bring Get more")
	t.flow.set_tab("all")
	t.flow.set_kind("leaf")
	var mine: Button = page.find_child("WardrobeCard_gold_leaf", true, false)
	_check(mine != null and PlayerCopy.WARDROBE_OWNED_TAG in _texts(mine) and mine.find_child("WardrobeNotForSale", true, false) != null, "Earned in the shop: an owned one still says Yours: %s" % [_texts(mine)])
	t.flow.select("gold_leaf")
	_check(_texts(page.find_child("WardrobeAction", true, false)) == [PlayerCopy.WARDROBE_WEAR] and not (page.find_child("WardrobeItemNote", true, false) as Control).visible, "Earned in the shop: an owned one offers Wear")
	t.host.queue_free()
	await _frames(2)

## Without the shop (the build that sells nothing, and the server's shop off):
## an earned item not owned shows on All items, which opens beside Owned, with
## its lock and word and no sale wording; with every earned item owned, Owned is alone.
func _earned_without_shop() -> void:
	for sells: bool in [true, false]:
		var t := _setup(false)
		t.store.set_enabled(SERVER, ME, true, false, true)
		t.wallet.set_enabled(SERVER, ME, true)
		t.flow.surfaces = PollenSurfaces.new(sells, sells)
		var label := "%s, shop off" % _build(sells)
		var answer := _answer(["gold_leaf"], {"leaf": "gold_leaf"}, 3000)
		t.store.note_view(SERVER, ME, answer.data)
		t.wallet.note_wallet(SERVER, ME, answer.data)
		t.fake.replies = [answer]
		t.flow.show_wardrobe()
		await _frames()
		var page: Node = t.host.overlay
		var model: Dictionary = t.flow.model()
		_check(not model.shop and model.all_items and model.tab == "owned" and (page.find_child("WardrobeTab_all", true, false) as Control).visible and not (page.find_child("WardrobeStays", true, false) as Control).visible, label + ": opens on Owned, with All items beside it")
		t.flow.set_tab("all")
		model = t.flow.model()
		var ids: Array = model.items.map(func(entry: Dictionary) -> String: return entry.id)
		_check(model.tab == "all" and model.kinds == ["hat", "leaf"] and ids == ["gold_leaf", "every_hard", "top_ten_ribbon"] and page.find_child("WardrobeCard_every_hard", true, false) != null, label + ": All items lists the earned items and nothing on sale: " + str(ids))
		t.flow.set_kind("hat")
		var ribbon: Node = page.find_child("WardrobeCard_top_ten_ribbon", true, false)
		_check(ribbon != null and ribbon.find_child("WardrobeNotForSale", true, false) == null and _texts(ribbon).has(TierFrame.word("earned")) and ribbon.find_child("TierMark", true, false) != null, label + ": an earned card keeps its word and lock mark, with no Not for sale chip")
		t.flow.select("top_ten_ribbon")
		var note: Label = page.find_child("WardrobeItemNote", true, false)
		_check(note.visible and note.text == Catalog.earn("top_ten_ribbon") and not (page.find_child("WardrobeAction", true, false) as Control).visible, label + ": picking one says how it is earned, with no button")
		_check(not _texts(page).any(func(text: String) -> bool: return text.contains("$") or text.contains("Buy") or text.contains("sale") or text.contains("about")), label + ": no sale wording: " + str(_texts(page)))
		var sent: int = t.fake.sent.size()
		await t.flow.act("top_ten_ribbon")
		_check(t.fake.sent.size() == sent and t.host.ui.get_child_count() == 0, label + ": nothing is sent")
		var all_owned := _answer(["gold_leaf", "every_hard", "top_ten_ribbon"], {}, 3000)
		t.store.note_view(SERVER, ME, all_owned.data)
		t.flow._redraw()
		_check(not t.flow.model().all_items and t.flow.model().tab == "owned" and not (page.find_child("WardrobeTab_all", true, false) as Control).visible, label + ": every earned item owned: Owned alone")
		t.host.queue_free()
		await _frames(2)
		var bare := _setup(false)
		bare.store.set_enabled(SERVER, ME, true, false, true)
		bare.wallet.set_enabled(SERVER, ME, true)
		bare.flow.surfaces = PollenSurfaces.new(sells, sells)
		bare.store.note_view(SERVER, ME, _answer([], {}, 3000).data)
		bare.fake.replies = [_answer([], {}, 3000)]
		bare.flow.show_wardrobe()
		await _frames()
		var empty_model: Dictionary = bare.flow.model()
		_check(empty_model.tab == "all" and empty_model.all_items and (bare.host.overlay.find_child("WardrobeTab_owned", true, false) as Control).visible, label + ": nothing owned opens on All items, with Owned one tap away")
		bare.flow.set_tab("owned")
		empty_model = bare.flow.model()
		_check(empty_model.tab == "owned" and str(empty_model.selected).is_empty() and (empty_model.preview as Dictionary).is_empty() and PlayerCopy.WARDROBE_NOTHING_EARNED in _texts(bare.host.overlay), label + ": the empty Owned, one tap away, has nothing picked or tried on")
		bare.host.queue_free()
		await _frames(2)

## The tab the Wardrobe opens on (owner, 2026-11-03): All items while the player
## owns nothing yet, on a build that sells (Android) and one that sells nothing
## (iPhone without a store), from Settings and from Home, even when the first
## read comes after the page opened; Owned stays one tap away and a picked tab
## holds until the page opens again. A player who owns something opens on
## Owned without the shop, and on All items once the shop's switch arrives.
func _start_tab() -> void:
	for sells: bool in [true, false]:
		for from: String in ["settings", "home"]:
			var label := "%s, from %s" % [_build(sells), from]
			var t := _setup(false)
			t.store.set_enabled(SERVER, ME, true, sells, true)
			t.wallet.set_enabled(SERVER, ME, true)
			t.flow.surfaces = PollenSurfaces.new(sells, sells)
			t.fake.replies = [_answer([], {}, 3000), _answer([], {}, 3000)]
			t.flow.show_wardrobe(from)
			await _frames()
			var page: Node = t.host.overlay
			var model: Dictionary = t.flow.model()
			_check(t.fake.sent.size() == 1 and model.tab == "all" and model.all_items and (page.find_child("WardrobeTab_owned", true, false) as Control).visible, label + ": the first read after opening, nothing owned: All items, Owned beside it")
			t.flow.set_tab("owned")
			t.flow._redraw()
			_check(t.flow.model().tab == "owned", label + ": Owned, once picked, holds through a redraw")
			t.flow.show_wardrobe(from)
			await _frames()
			_check(t.flow.model().tab == "all", label + ": opening again starts on All items again")
			t.host.queue_free()
			await _frames(2)
	var keeper := _setup(false)
	keeper.store.set_enabled(SERVER, ME, true, false, false)
	keeper.wallet.set_enabled(SERVER, ME, true)
	keeper.flow.surfaces = PollenSurfaces.new(true, false)
	var answer := _answer(["daisy"], {"hat": "daisy"}, 3000)
	keeper.store.note_view(SERVER, ME, answer.data)
	keeper.wallet.note_wallet(SERVER, ME, answer.data)
	keeper.fake.replies = [answer]
	keeper.flow.show_wardrobe()
	await _frames()
	_check(not keeper.flow.model().shop and keeper.flow.model().tab == "owned", "Something owned, shop off: opens on Owned")
	keeper.store.set_enabled(SERVER, ME, true, true, false)
	keeper.flow._redraw()
	_check(keeper.flow.model().shop and keeper.flow.model().tab == "all", "The shop's switch after opening: All items")
	keeper.host.queue_free()
	await _frames(2)
	# A tap on an item holds the tab: a late read that turns up an owned item never moves the player off it.
	var tapped := _setup(false)
	tapped.store.set_enabled(SERVER, ME, true, false, true)
	tapped.wallet.set_enabled(SERVER, ME, true)
	tapped.flow.surfaces = PollenSurfaces.new(false)
	var empty := _answer([], {}, 3000)
	tapped.store.note_view(SERVER, ME, empty.data)
	tapped.wallet.note_wallet(SERVER, ME, empty.data)
	tapped.fake.replies = [empty]
	tapped.flow.show_wardrobe()
	await _frames()
	tapped.flow.select("every_hard")
	_check(tapped.flow.model().tab == "all" and tapped.flow.model().selected == "every_hard", "Nothing owned: All items, the tapped item picked")
	var late := _answer(["gold_leaf"], {}, 3000)
	tapped.store.note_view(SERVER, ME, late.data)
	tapped.flow._redraw()
	_check(tapped.flow.model().tab == "all" and tapped.flow.model().selected == "every_hard", "A late read with an owned item keeps All items and the tapped item")
	tapped.host.queue_free()
	await _frames(2)

# The Orchard (Fruits boards 4a and 4b) --------------------------------------

## The server's set rule (spend.ts setCost): the missing pieces' full price, 26% off and rounded down to 5 from two missing, one at its own price.
static func _set_price(missing: Array) -> int:
	var full := 0
	for id: String in missing: full += int(FRUIT_PRICES[id])
	return full if missing.size() < 2 else int(floor(full * 74.0 / 500.0)) * 5

## A wallet answer with the Orchard sold: Fruit prices, the Orchard set and the Fruits part.
static func _orchard_answer(items: Array, look: Dictionary, balance: int, fruits: int, fruit_prices: Variant = null) -> Dictionary:
	var answer := _answer(items, look, balance)
	var part: Dictionary = answer.data.wardrobe
	part.offered = (part.offered as Array) + ORCHARD
	part.fruit_prices = FRUIT_PRICES.duplicate() if fruit_prices == null else fruit_prices
	part.fruit_sets = {"orchard": ORCHARD}
	# What the server says the set costs this player: its pieces not owned, with its set rule (spend.ts).
	var missing: Array = (part.fruit_sets.orchard as Array).filter(func(id: String) -> bool: return not id in items)
	part.fruit_set_costs = {"orchard": float(_set_price(missing))} if not missing.is_empty() else {}
	answer.data.fruits = {"schema_version": 1.0, "balance": float(fruits), "earned": float(maxi(fruits, 0)), "first_pack_gift": false, "first_pack_percent": 100.0, "achievements": []}
	return answer

## A Wardrobe whose server sells the Orchard; `on`: Fruits on for the player, `packs`: Fruit packs sell too.
## `faces`: the server sells every face item too (the Face and Reactions chips).
func _orchard_setup(items: Array, fruits: int, on: bool = true, packs: bool = false, look: Dictionary = {}, faces: bool = false) -> Dictionary:
	var t := _setup(true, packs)
	var face_ids: Array = Catalog.ids().filter(func(id: String) -> bool: return Catalog.slot(id) in ["rest_face", "reaction", "reaction_slot"]) if faces else []
	preload("res://services/cosmetic_catalog.gd").set_offered(SOLD + ["gold_leaf", "every_hard", "top_ten_ribbon"] + ORCHARD + face_ids)
	if on: t.fruits.set_enabled(SERVER, ME, true, packs)
	var answer := _orchard_answer(items, look, 24000, fruits)
	if faces:
		var part: Dictionary = answer.data.wardrobe
		part.offered = (part.offered as Array) + face_ids
		var prices: Dictionary = part.get("prices", {})
		for id: String in face_ids: prices[id] = float(Catalog.price(id))
		part.prices = prices
		part.faces = ["aww"]
		part.reactions = ["happy", "aww", "sad", "squeeze", "", ""]
		part.reaction_slots = 4.0
	t.fake.replies = [answer]
	t.flow.show_wardrobe()
	await _frames()
	return t

## Money safety first: no Fruit item ever lists, prices or buys in Pollen.
func _orchard_money_safety() -> void:
	# Fruits off for the player (no capability yet) while the server offers the Fruit items: none anywhere.
	var off := await _orchard_setup([], 101, false)
	var model: Dictionary = off.flow.model()
	_check(not off.flow.fruits_sell() and model.sets.is_empty() and model.items.all(func(entry: Dictionary) -> bool: return not entry.id in ORCHARD), "Fruits off: no Fruit item or set in the model: " + str(model.items.map(func(entry: Dictionary) -> String: return entry.id)))
	_check(off.host.overlay.find_child("WardrobeCard_apple_hood", true, false) == null, "Fruits off: no Apple hood card")
	off.host.queue_free()
	await _frames(2)
	# Fruits on here, but the server's prices hold no Fruit prices (FRUITS off there): still nothing at the tier's 100 read as Pollen.
	var unpriced := _setup()
	preload("res://services/cosmetic_catalog.gd").set_offered(SOLD + ORCHARD)
	unpriced.fruits.set_enabled(SERVER, ME, true)
	unpriced.fake.replies = [_orchard_answer([], {}, 24000, 101, {})]
	unpriced.flow.show_wardrobe()
	await _frames()
	_check(unpriced.flow.model().items.all(func(entry: Dictionary) -> bool: return not entry.id in ORCHARD) and unpriced.flow.model().sets.is_empty() and not unpriced.flow.fruits_sell(), "No Fruit price from the server: no Fruit item or set")
	unpriced.host.queue_free()
	await _frames(2)
	var on := await _orchard_setup([], 101)
	model = on.flow.model()
	var fruit_entries: Array = model.items.filter(func(entry: Dictionary) -> bool: return entry.id in ORCHARD)
	_check(fruit_entries.size() == ORCHARD.size() and fruit_entries.all(func(entry: Dictionary) -> bool: return entry.currency == "fruits" and entry.sold and entry.price == FRUIT_PRICES[entry.id]), "Fruits on: every Fruit item is sold in Fruits at the server's Fruit price")
	_check(not model.items.any(func(entry: Dictionary) -> bool: return entry.sold and entry.currency == "pollen" and Catalog.currency(entry.id) == "fruits"), "No Fruit item is sold for Pollen")
	_check(model.featured.all(func(id: String) -> bool: return not id in ORCHARD), "The shelf of the week has no Fruit item")
	on.host.queue_free()
	await _frames(2)
	# Every Pollen item owned and the Fruit items not: Owned still offers Get more.
	var full := await _orchard_setup(SOLD, 101)
	full.flow.set_tab("owned")
	_check(full.flow.model().more and not Flow._buyable_slots(full.flow.model().items).is_empty(), "Get more counts Fruit items too")
	full.host.queue_free()
	await _frames(2)

## Fruit items sit in their slot's section like any item, only the price differs; a saved "orchard" tab opens All; a
## piece's confirm card offers its set.
func _fruit_items() -> void:
	var t := await _orchard_setup([], 900)
	var page: Node = t.host.overlay
	t.flow.set_tab("orchard")
	_check(t.flow.model().tab == "all" and page.find_child("WardrobeKind_orchard", true, false) == null, "No Orchard tab: the old tab opens All items")
	for row: Array in [["hat", "apple_hood", "100"], ["body", "orchard_skin", "200"], ["leaf", "sprig_sun", "20"]]:
		t.flow.set_kind(row[0])
		await _frames(2)
		var card: Node = page.find_child("WardrobeCard_" + row[1], true, false)
		_check(card != null and row[2] in _texts(card) and card.find_child("FruitMark", true, false) != null and card.find_child("PollenMark", true, false) == null, "%s lists under %s with its Fruit price" % [row[1], row[0]])
		if card == null: continue
		(card as Button).pressed.emit()
		var action: Button = page.find_child("WardrobeAction", true, false)
		_check(t.flow.model().selected == row[1] and t.flow.model().preview.get(row[0], "") == row[1] and _texts(action) == [PlayerCopy.WARDROBE_BUY_FOR, row[2]] and action.find_child("FruitMark", true, false) != null, "%s: tried on, and the button buys it for Fruits: %s" % [row[1], _texts(action)])
	await t.flow.act("apple_hood")
	var sheet: Node = t.host.ui.find_child("WardrobeConfirm", true, false)
	var offer: Button = null if sheet == null else sheet.find_child("WardrobeSetOffer", true, false)
	_check(offer != null and _texts(offer) == ["All %d Fruit items for" % ORCHARD.size(), "465"], "With none owned, the piece's card offers all of them at 465: %s" % [[] if offer == null else _texts(offer)])
	if offer != null:
		offer.pressed.emit()
		await _frames(2)
		var cards: Array = t.host.ui.get_children().filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())
		_check(cards.size() == 1 and "465" in _texts(cards[0]) and cards[0].find_child("WardrobeSetOffer", true, false) == null, "It opens the set's own confirm card")
		_check(cards.size() == 1 and PlayerCopy.WARDROBE_CONFIRM_TITLE % "all %d Fruit items" % ORCHARD.size() in _texts(cards[0]), "which names them the same way: %s" % [[] if cards.is_empty() else _texts(cards[0])])
	t.fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "op": "spend", "kind": "set", "id": "orchard", "pieces": ORCHARD, "cost": 465.0, "currency": "fruits", "balance": 24000.0, "fruit_balance": 435.0}}]
	await t.flow.confirm_buy("orchard", 465, "set")
	var spends: Array = t.fake.sent.filter(func(entry: Dictionary) -> bool: return entry.path == "/v1/pollen/spend")
	var sent: Dictionary = spends.back().body if not spends.is_empty() else {"kind": "", "id": "", "expected_cost": 0}
	_check(sent.kind == "set" and sent.id == "orchard" and sent.expected_cost == 465, "Its Buy sends the set at 465")
	_check(t.flow.model().sets.is_empty() and t.flow.model().balance == 24000 and t.fruits.balance(SERVER, ME) == 435, "The pieces are owned, the Pollen untouched and the Fruits down to 435")
	_check("All %d Fruit items are yours." % ORCHARD.size() in t.host.toasts, "The toast names them too: %s" % [t.host.toasts])
	t.host.queue_free()
	await _frames(2)
	# Some owned: the offer counts the ones still missing.
	t = await _orchard_setup(ORCHARD.slice(5), 900)
	_check(t.flow.model().sets.size() == 1 and t.flow.model().sets[0].name == "the other 5 Fruit items", "With four owned the set is the other 5: %s" % [t.flow.model().sets])
	await t.flow.act(ORCHARD[0])
	sheet = t.host.ui.find_child("WardrobeConfirm", true, false)
	offer = null if sheet == null else sheet.find_child("WardrobeSetOffer", true, false)
	_check(offer != null and _texts(offer)[0] == "The other 5 Fruit items for", "and the piece's card offers them by that count")
	t.host.queue_free()
	await _frames(2)
	# One piece left: nothing to save on a set, so no offer.
	var last := await _orchard_setup(ORCHARD.filter(func(id: String) -> bool: return id != "apple_leaf"), 900)
	last.flow.set_kind("leaf")
	await last.flow.act("apple_leaf")
	_check(last.host.ui.find_child("WardrobeConfirm", true, false) != null and last.host.ui.find_child("WardrobeSetOffer", true, false) == null, "The last missing piece offers no set")
	last.host.queue_free()
	await _frames(2)

## Take off unpicks: the big pip shows what is really worn and no card keeps a ring; a refusal puts it back and says why.
func _take_off() -> void:
	var t := await _orchard_setup(["daisy", "apple_leaf"], 0, true, false, {"hat": "daisy"})
	t.flow.set_kind("hat")
	t.flow.select("daisy")
	var action: Button = t.host.overlay.find_child("WardrobeAction", true, false)
	_check(_texts(action) == [PlayerCopy.WARDROBE_TAKE_OFF] and t.flow.model().preview.get("hat", "") == "daisy", "A worn item offers Take off")
	t.fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "op": "equip", "look": {}, "revision": 9.0e12}}]
	action.pressed.emit()
	var model: Dictionary = t.flow.model()
	_check(model.selected == "" and model.kind == "hat" and not model.preview.has("hat") and not action.visible, "At once: nothing picked, the chip stays, the pip is bare and no button: %s" % [model.preview])
	_check(t.host.overlay.find_children("WardrobeCard_*", "Button", true, false).all(func(card: Button) -> bool: return not card.button_pressed), "No card keeps its ring")
	action.pressed.emit()
	await _frames(4)
	_check(t.fake.sent.filter(func(entry: Dictionary) -> bool: return entry.path == "/v1/pollen/equip").size() == 1, "A second quick tap sends nothing")
	# Refused: worn again, picked again, and the reason shows.
	t.flow.select("daisy")
	t.fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "op": "equip", "look": {"hat": "daisy"}, "revision": 9.0e12 + 1}}]
	await t.flow.act("daisy")
	t.host.toasts.clear()
	t.fake.replies = [{"ok": false, "status": 403, "code": "not_owned"}, _orchard_answer(["daisy", "apple_leaf"], {"hat": "daisy"}, 24000, 0)]
	await t.flow.act("daisy")
	await _frames(4)
	_check(t.flow.model().selected == "daisy" and t.flow.model().preview.get("hat", "") == "daisy" and not t.host.toasts.is_empty(), "A refused Take off leaves it worn, picked and explained: %s %s" % [t.flow.model().preview, t.host.toasts])
	t.host.queue_free()
	await _frames(2)

## Every tab of the one table (wardrobe_tabs.gd), so a tab added later is covered: a Featured card and one of the tab's
## own cards each try on at a tap, offer their action, and wear and come off through the one path.
func _every_tab() -> void:
	OS.set_environment(ChapterIndex.STORY_ENV, "1")
	var folder: String = TalkScript.folder
	TalkScript.folder = "user://wardrobe-every-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(TalkScript.folder)
	var words := TalkScript.path(FirstWardrobe.KEY)
	var file := FileAccess.open(words, FileAccess.WRITE)
	file.store_string(JSON.stringify(FirstWardrobeSuite.stand_in()))
	file.close()
	var owned: Array = SOLD + ORCHARD
	var t := await _orchard_setup(owned, 900, true, false, {}, true)
	var state: RefCounted = AbilityState.new(_path("every-tab"))
	state.note_view(SERVER, ME, AbilityStateTest.part({"sleep": 1.0, "swap": 2.0}))
	t.flow.client.abilities = state
	t.flow.set_tab("all")
	await _frames(3)
	var page: Node = t.host.overlay
	var model: Dictionary = t.flow.model()
	var tabs := Tabs.list(model.kinds, model)
	_check(not "talk" in tabs and page.find_child("WardrobeKind_talk", true, false) == null and tabs.has(Tabs.ABILITIES) and tabs.has(Tabs.REACTIONS) and tabs.has("leaf"), "Every kind of tab is here: %s" % [tabs])
	for tab: String in tabs:
		t.flow.set_tab("all")
		await _frames(2)
		(page.find_child("WardrobeKind_" + tab, true, false) as Button).pressed.emit()
		await _frames(2)
		var row := Tabs.row(tab)
		var shelf: Control = page.find_child("WardrobeShelf", true, false)
		if shelf.is_visible_in_tree():
			for card: Node in page.find_child("WardrobeFeatured", true, false).get_children():
				if card.is_queued_for_deletion(): continue
				await _try_tab_card(t, str(card.get_meta("item_id")), card as Button, tab)
				break
		else: _check(false, "%s shows the Featured shelf" % tab)
		var own: Button = null
		match str(row.source):
			"abilities":
				var button: Button = page.find_child("AbilityCard_sleep", true, false).find_child("AbilityWear", true, false)
				button.pressed.emit()
				await _frames(2)
				_check(state.worn(SERVER, ME) == "sleep" and t.flow.model().preview.get("back", "") == "sleep:1", "Abilities: Wear wears it on the big pip")
				(page.find_child("AbilityCard_sleep", true, false).find_child("AbilityWear", true, false) as Button).pressed.emit()
				await _frames(2)
				_check(state.worn(SERVER, ME) == "" and t.flow.model().preview.get("back", "") == "" and t.flow.model().selected == "", "Abilities: Take off unpicks it")
			"reactions":
				var faces: Array = t.flow.model().reaction_entries
				t.flow.select(str(faces[0].id))
				_check(t.flow.model().selected == faces[0].id, "Reactions: a face picks")
			_:
				if str(row.offered).is_empty():
					var cards: Array = page.find_child("WardrobeItems", true, false).get_children().filter(func(card: Node) -> bool: return not card.is_queued_for_deletion() and str(card.get_meta("item_id", "")) in owned)
					if not cards.is_empty(): own = cards.front()
					if own != null: await _try_tab_card(t, str(own.get_meta("item_id")), own, tab)
	t.host.queue_free()
	await _frames(2)
	DirAccess.remove_absolute(words)
	DirAccess.remove_absolute(TalkScript.folder)
	TalkScript.folder = folder
	OS.set_environment(ChapterIndex.STORY_ENV, "")

## Tap, preview, action, Take off on one owned card.
func _try_tab_card(t: Dictionary, id: String, card: Button, tab: String) -> void:
	var slot := Catalog.slot(id)
	card.pressed.emit()
	await _frames(2)
	var model: Dictionary = t.flow.model()
	var action: Button = t.host.overlay.find_child("WardrobeAction", true, false)
	var tried := Catalog.slot(id) in Catalog.slots()
	_check(model.selected == id and (not tried or str(model.preview.get(slot, "")) == id), "%s: a tap on %s tries it on: %s %s" % [tab, id, model.selected, model.preview])
	_check(action.is_visible_in_tree() and _texts(action) == [PlayerCopy.RECORD_CHOOSE if slot == "record" else PlayerCopy.WARDROBE_WEAR], "%s: %s offers its action: %s" % [tab, id, _texts(action)])
	if not tried and slot != "record": return
	t.fake.replies = []
	action.pressed.emit()
	await _frames(4)
	_check(_texts(action) == [PlayerCopy.RECORD_PUT_AWAY if slot == "record" else PlayerCopy.WARDROBE_TAKE_OFF], "%s: %s is worn: %s" % [tab, id, _texts(action)])
	action.pressed.emit()
	await _frames(4)
	model = t.flow.model()
	_check(model.selected == "" and str(model.preview.get(slot, "")) != id and not action.visible, "%s: Take off unpicks %s: %s %s" % [tab, id, model.selected, model.preview])

## The safe areas the Wardrobe gets on landscape screens, in units (the root
## stretch is canvas_items, expand, at 1280x720, and SafeArea.fit_width keeps a
## safe area at least 1280 wide): a 16:9 phone (1280x720, 1920x1080), the
## 1600x738 phone, a 20:9 phone (2400x1080, 800x360), the same with a 136 px
## camera hole, an iPhone with both side insets (2556x1179, 186 px each side)
## and a 4:3 iPad (1366x1024, 2732x2048).
const SCREENS := [Vector2(1280, 720), Vector2(1561, 720), Vector2(1600, 720), Vector2(1509, 720), Vector2(1334, 720), Vector2(1280, 960), Vector2(1426, 720)]
## Common landscape phones as [pixel width, pixel height, side inset in pixels]; the page gets their safe area in units.
const PHONES := [[2400, 1080, 0], [2400, 1080, 136], [2340, 1080, 0], [1920, 1080, 0], [2532, 1170, 132], [2778, 1284, 180], [1334, 750, 0]]

## A phone's page size in units: the stretch scales by the smaller side, and the safe area is at least 1280 wide.
static func _page_size(phone: Array) -> Vector2:
	var scale := minf(float(phone[0]) / 1280.0, float(phone[1]) / 720.0)
	return Vector2(maxf(1280.0, floorf(float(phone[0] - 2 * phone[2]) / scale)), floorf(float(phone[1]) / scale))

## Every tab on every screen: each control that shows is inside the page, and
## the header, the pip panel and the shop or Orchard never cover each other.
func _fits_every_screen() -> void:
	var t := await _orchard_setup(["daisy", "straw_hat"], 101, true, false, {}, true)
	var page: Control = t.host.overlay
	# The Abilities tab shows too, so every right panel is measured: its bottom and the pip panel's stay on screen.
	var abilities: RefCounted = AbilityState.new(_path("fits-abilities"))
	abilities.note_view(SERVER, ME, AbilityStateTest.part({"sleep": 1.0, "swap": 2.0}))
	t.flow.client.abilities = abilities
	var views := [["all", "hat"], ["all", "body"], ["all", "leaf"], ["all", "rest_face"], ["all", "reactions"], ["owned", "hat"], ["abilities", ""]]
	var screens: Array = SCREENS + PHONES.map(_page_size)
	for screen: Vector2 in screens:
		page.size = screen
		for view: Array in views:
			t.flow.set_tab(view[0])
			if not (view[1] as String).is_empty(): t.flow.set_kind(view[1])
			await _frames(3)
			var label := "%s on %s %s" % [screen, view[0], view[1]]
			var outside: Array = []
			_outside(page, Rect2(Vector2.ZERO, screen).grow(0.5), outside)
			_check(outside.is_empty(), "%s: every control is on screen: %s" % [label, outside.slice(0, 6)])
			var right := "WardrobeShopPanel"
			var blocks: Array = ["WardrobeHeader", "WardrobePipPanel", right].map(func(id: String) -> Control: return page.find_child(id, true, false))
			var covered := false
			for a in range(blocks.size()):
				for b in range(a + 1, blocks.size()): covered = covered or (blocks[a] as Control).get_global_rect().intersects((blocks[b] as Control).get_global_rect())
			_check(not covered and blocks.all(func(block: Control) -> bool: return block.is_visible_in_tree()), "%s: the header, the pip panel and the shop sit apart" % label)
			_check(blocks.all(func(block: Control) -> bool: return block.get_global_rect().end.y <= screen.y + 0.5), "%s: the bottom edges of the pip panel and the right panel are on screen: %s" % [label, blocks.map(func(block: Control) -> float: return block.get_global_rect().end.y)])
			var scroll_bar: ScrollContainer = page.find_child("WardrobeScroll", true, false)
			_check(scroll_bar.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER and not scroll_bar.get_v_scroll_bar().visible, "%s: the shop page shows no scrollbar" % label)
			if view == ["all", "hat"]: _shelf_one_line(page, t.flow.model().featured, label)
			var featured_here := not (t.flow.model().featured as Array).is_empty()
			_check((page.find_child("WardrobeShelf", true, false) as Control).visible == (featured_here and t.flow.model().ownership != "owned"), "%s: the featured shelf shows on every shop tab when this week has featured items" % label)
			for grid_name: String in ["WardrobeItems", "ReactionFaces"]: _grid_fills(page, grid_name, label)
	t.host.queue_free()
	await _frames(2)
	_tile_grid_rule()

## The shelf on a screen: every featured card on one line, none below
## TileGrid.MIN_SCALE of the full card, all inside the row, none clipped; and
## the largest shelf the catalog allows (one top slot, the Common and Uncommon
## slots) laid out in the same row width.
func _shelf_one_line(page: Control, featured: Array, label: String) -> void:
	var row: Control = page.find_child("WardrobeFeatured", true, false)
	var cards: Array = row.get_children().filter(func(card: Control) -> bool: return card.is_visible_in_tree())
	var ids: Array = cards.map(func(card: Control) -> String: return str(card.get_meta("item_id", "")))
	var full: Vector2 = Page.SHELF_CARD_SIZE
	var line := row.get_global_rect().grow(0.5)
	_check(not cards.is_empty() and cards.all(func(card: Control) -> bool: return is_equal_approx(card.global_position.y, (cards[0] as Control).global_position.y)), "%s: the shelf is one line: %s" % [label, cards.map(func(card: Control) -> Vector2: return card.global_position)])
	_check(cards.all(func(card: Control) -> bool: return card.size.x >= floorf(full.x * TileGrid.MIN_SCALE) and card.size.x <= full.x * TileGrid.MAX_WIDEN and card.size.y <= full.y and line.encloses(card.get_global_rect())), "%s: shelf cards keep a usable size and stay in the row %s: %s" % [label, line, cards.map(func(card: Control) -> Rect2: return card.get_global_rect())])
	var last: Control = cards.back()
	var capped: bool = last.size.x >= full.x * TileGrid.MAX_WIDEN - 0.5
	_check(capped or row.get_global_rect().end.x - last.get_global_rect().end.x <= float(row.separation) + 0.5, "%s: the shelf fills its row, %.1f empty at the right" % [label, row.get_global_rect().end.x - last.get_global_rect().end.x])
	_check(ids == featured, "%s: every featured card shows, in order: %s of %s" % [label, ids, featured])
	var most := 1 + FeaturedShelf.COMMON_SLOTS + FeaturedShelf.UNCOMMON_SLOTS
	var probe := TileGrid.new()
	probe.single_row = true
	probe.tile = full
	probe.size = Vector2(row.size.x, 0.0)
	root.add_child(probe)
	for i in range(most): probe.add_child(Control.new())
	probe.notification(Container.NOTIFICATION_SORT_CHILDREN)
	var kids := probe.get_children()
	var tail: float = row.size.x - ((kids.back() as Control).position.x + (kids.back() as Control).size.x)
	var inside := tail <= float(row.separation) + 0.5 and kids.all(func(kid: Control) -> bool: return kid.position.x >= 0.0 and kid.position.x + kid.size.x <= row.size.x + 0.5 and is_equal_approx(kid.position.y, 0.0) and kid.size.x >= floorf(full.x * TileGrid.MIN_SCALE))
	_check(inside, "%s: the largest shelf (%d) fits one row %.0f wide: %s" % [label, most, row.size.x, kids.map(func(kid: Control) -> Rect2: return Rect2(kid.position, kid.size))])
	probe.free()

## A grid of cards on a screen: where it shows, its cards share each row out
## whole, so the gap at the right is no more than one gap between cards, and
## none is narrower than the card's own size.
func _grid_fills(page: Control, grid_name: String, label: String) -> void:
	var grid: Control = page.find_child(grid_name, true, false)
	if grid == null or not grid.is_visible_in_tree(): return
	var cards: Array = grid.get_children().filter(func(card: Control) -> bool: return card.is_visible_in_tree())
	if cards.size() < 2: return
	var tile: Vector2 = grid.tile
	var columns: int = TileGrid.plan(grid.size.x, tile.x, grid.separation, cards.size(), false).columns
	var used: float = columns * (cards[0] as Control).size.x + (columns - 1) * grid.separation
	_check(grid.size.x - used <= float(grid.separation) + 0.5, "%s: %s fills its width in %d columns, %.1f empty at the right of %.1f" % [label, grid_name, columns, grid.size.x - used, grid.size.x])
	_check(cards.size() < 2 or is_equal_approx((cards[1] as Control).position.x, (cards[0] as Control).position.x + (cards[0] as Control).size.x + grid.separation), "%s: %s cards sit a gap apart" % [label, grid_name])
	_check(cards.all(func(card: Control) -> bool: return card.size.x >= tile.x - 0.5 and card.get_global_rect().position.x >= grid.get_global_rect().position.x - 0.5), "%s: %s cards keep their size" % [label, grid_name])

## The layout rule (kit/tile_grid.gd plan): a grid takes the columns that hold
## the tile and shares the row out exactly; a single row keeps every tile, at
## full size where they fit and smaller where they do not, never below MIN_SCALE.
func _tile_grid_rule() -> void:
	var grid := TileGrid.plan(1000.0, 200.0, 10.0, 7, false)
	_check(grid.columns == 4 and is_equal_approx(float(grid.width) * 4.0 + 30.0, 1000.0), "A 1000 wide grid of 200 tiles: 4 columns sharing the row: " + str(grid))
	_check(TileGrid.plan(150.0, 200.0, 10.0, 3, false).columns == 1, "A line narrower than one tile still has one column")
	_check(TileGrid.plan(1000.0, 100.0, 10.0, 6, true) == {"columns": 6, "width": 950.0 / 6.0}, "Six 100 px tiles share 1000 px, a little wider")
	_check(is_equal_approx(float(TileGrid.plan(3000.0, 100.0, 10.0, 4, true).width), 100.0 * TileGrid.MAX_WIDEN), "A single row's tiles widen only so far")
	var shrunk := TileGrid.plan(600.0, 100.0, 10.0, 6, true)
	_check(shrunk.columns == 6 and is_equal_approx(float(shrunk.width), 550.0 / 6.0), "Six tiles in 600 px share the line, smaller: " + str(shrunk))
	_check(is_equal_approx(float(TileGrid.plan(10.0, 100.0, 10.0, 6, true).width), 100.0 * TileGrid.MIN_SCALE), "A single row never goes below MIN_SCALE")

## Collects each visible button, label or panel under `node` that leaves
## `inside`, skipping what a scroll holds out of view on purpose. A row that
## scrolls sideways (the Orchard's cards) keeps its view inside; what it holds
## may run past, clipped by the view.
func _outside(node: Node, inside: Rect2, found: Array) -> void:
	if node is ScrollContainer and ((node as ScrollContainer).get_v_scroll_bar().max_value > (node as Control).size.y + 0.5): return
	if node is ScrollContainer and (node as Control).is_visible_in_tree() and ((node as ScrollContainer).get_h_scroll_bar().max_value > (node as Control).size.x + 0.5):
		var view := (node as Control).get_global_rect()
		if not inside.encloses(view): found.append("%s view %s" % [node.name, view])
		return
	if node is Control and (node as Control).is_visible_in_tree() and (node is Button or node is Label or node is PanelContainer or node is TextureRect):
		var rect := (node as Control).get_global_rect()
		if rect.has_area() and not inside.encloses(rect): found.append("%s %s" % [node.name, rect])
	for child: Node in node.get_children(): _outside(child, inside, found)

## Where the Featured shelf and the tab row sit (rects in the page), the same on every tab.
func _chrome(page: Control) -> Dictionary:
	var out := {}
	for key: String in ["shelf", "kinds"]:
		var node: Control = page.find_child("WardrobeShelf" if key == "shelf" else "WardrobeKinds", true, false)
		out[key] = Rect2(node.get_global_rect().position - page.get_global_rect().position, node.size) if node != null and node.is_visible_in_tree() else Rect2()
	return out

## Board 4b: the confirm card in Fruits, and a Fruit purchase.
func _orchard_confirm() -> void:
	var t := await _orchard_setup([], 151)
	t.flow.set_kind("hat")
	t.flow.select("apple_hood")
	await t.flow.act("apple_hood")
	var sheet: Node = t.host.ui.find_child("WardrobeConfirm", true, false)
	var words := _texts(sheet)
	_check(sheet != null and PlayerCopy.WARDROBE_CONFIRM_TITLE % "Apple hood" in words and PlayerCopy.WARDROBE_CONFIRM_NOTE in words, "Buy opens Buy Apple hood? with its line: " + str(words))
	_check("151" in words and "100" in words and "51" in words and sheet.find_child("WardrobeConfirmLines", true, false).find_children("FruitMark", "", true, false).size() == 3 and sheet.find_children("PollenMark", "", true, false).is_empty(), "You have 151, the hood 60, 91 left, each with the Fruit and no grain")
	var buy: Button = sheet.find_child("WardrobeConfirmBuy", true, false)
	_check(_texts(buy) == [PlayerCopy.WARDROBE_BUY_FOR, "100"] and buy.find_child("FruitMark", true, false) != null and _no_money(sheet), "Its Buy says Buy for [Fruit] 100, with no money figure")
	var sends: int = t.fake.sent.size()
	t.fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "op": "spend", "kind": "item", "id": "apple_hood", "pieces": ["apple_hood"], "cost": 100.0, "currency": "fruits", "balance": 24000.0, "fruit_balance": 51.0}}, _orchard_answer(["apple_hood"], {}, 24000, 51)]
	buy.pressed.emit()
	await _frames(8)
	var spend: Dictionary = t.fake.sent[sends] if t.fake.sent.size() > sends else {}
	_check(t.fake.sent.size() == sends + 2 and spend.path == "/v1/pollen/spend" and spend.body.kind == "item" and spend.body.id == "apple_hood" and spend.body.expected_cost == 100 and str(spend.body.idempotency_key).length() == 32, "Its Buy sends the hood at 60 with its own key")
	_check(t.fake.sent.back().path == "/v1/pollen" and t.flow.model().sets.size() == 1 and t.flow.model().sets[0].price == 390, "Then one read brings the set's new cost from the server: 390 for the eight left")
	_check("apple_hood" in t.store.view(SERVER, ME).items and t.fruits.balance(SERVER, ME) == 51 and t.flow.model().balance == 24000 and PlayerCopy.WARDROBE_BOUGHT % "Apple hood" in t.host.toasts, "Owned, 51 Fruits left, the Pollen untouched, and the player is told")
	_check(_texts(t.host.overlay.find_child("WardrobeAction", true, false)) == [PlayerCopy.WARDROBE_WEAR], "The Apple hood now offers Wear")
	t.host.queue_free()
	await _frames(2)

## A reaction slot's card says what it is for, not that it is a look; a record's says neither.
func _confirm_notes() -> void:
	var t := await _orchard_setup([], 101, true, false, {}, true)
	t.flow.set_kind(t.flow.REACTIONS)
	t.flow._open_card(t.flow._entry("reaction_slot_5"), false)
	var words := _texts(t.host.ui.find_child("WardrobeConfirm", true, false))
	_check("There's room for one you left out." in words and not PlayerCopy.WARDROBE_CONFIRM_NOTE in words, "A reaction slot's card has its own line: " + str(words))
	var sheets := preload("res://presentation/wardrobe_sheets.gd")
	_check(sheets.note_of("record").is_empty() and sheets.note_of("hat") == PlayerCopy.WARDROBE_CONFIRM_NOTE, "A record gets no looks line, a hat keeps it")
	t.host.queue_free()
	await _frames(2)

## Board 4b: the short card in Fruits; Get Fruits only while Fruit packs sell.
func _orchard_short() -> void:
	for packs: bool in [false, true]:
		var t := await _orchard_setup([], 100, true, packs)
		var asked := {"store": 0}
		# The host opens the store in the Wardrobe's place (it clears the overlay, as Main's store does).
		t.flow.fruits_store_requested.connect(func() -> void:
			asked.store += 1
			t.host._clear_overlay())
		t.flow.set_kind("body")
		t.flow.select("orchard_skin")
		await t.flow.act("orchard_skin")
		var sheet: Node = t.host.ui.find_child("WardrobeShort", true, false)
		var words := _texts(sheet)
		_check(sheet != null and t.host.ui.find_child("WardrobeConfirm", true, false) == null and PlayerCopy.ORCHARD_SHORT_TITLE in words and PlayerCopy.ORCHARD_SHORT_NEED in words and "100" + PlayerCopy.ORCHARD_SHORT_MORE in words, "100 Fruits for the 200 skin: You need [Fruit] 100 more (%s): %s" % [packs, words])
		_check(sheet.find_child("WardrobeShortLine", true, false).find_child("FruitMark", true, false) != null and sheet.find_children("PollenMark", "", true, false).is_empty() and not PlayerCopy.WARDROBE_SHORT_EARN in words, "The Fruit, no grain and no Pollen words")
		var get_fruits: Button = sheet.find_child("WardrobeGetFruits", true, false)
		var bundle_line := words.any(func(line: String) -> bool: return line.ends_with(" to buy this.") or line.ends_with(" gets you closest."))
		_check((get_fruits != null) == packs and bundle_line == packs, "The bundle line and Get Fruits show only while Fruit packs sell (%s)" % packs)
		if get_fruits != null:
			_check(_texts(get_fruits) == [PlayerCopy.ORCHARD_GET_FRUITS] and get_fruits.find_child("FruitMark", true, false) != null, "Get Fruits has the Fruit")
			get_fruits.pressed.emit()
			await _frames(2)
			_check(asked.store == 1 and t.host.ui.find_child("WardrobeShort", true, false) == null, "Get Fruits asks for the store and the card closes")
			t.flow.reopen()
			await _frames(2)
			_check(t.flow.is_open() and t.flow.model().tab == "all" and t.flow.model().kind == "body" and t.host.opened.back() == "" and t.flow.model().selected == "orchard_skin", "Back from the store reopens the Body section on the item picked")
			t.flow.reopen()
			await _frames(2)
			_check(t.flow.model().selected != "orchard_skin", "Only once: the next reopen is the Wardrobe as it opens")
		_check(t.fake.sent.filter(func(sent: Dictionary) -> bool: return sent.path == "/v1/pollen/spend").is_empty(), "Nothing is spent")
		t.host.queue_free()
		await _frames(2)
	# The same card with no item: Sunshine and converting open it as an Orchard item does.
	var holder := Control.new()
	holder.size = Vector2(1600, 738)
	root.add_child(holder)
	var bare: Control = Sheets.short_of(holder, {"currency": "fruits", "cost": 10, "balance": 4, "offer": {}, "get_fruits": func() -> void: pass})
	_check("6" + PlayerCopy.ORCHARD_SHORT_MORE in _texts(bare) and PlayerCopy.WARDROBE_SHORT_BUNDLE % "Handful" in _texts(bare), "short_of works without an item: 6 more, the Handful")
	holder.queue_free()
	await _frames(2)

## A refund left the Fruits below 0: a Fruit Buy greys and says why; the server's refusals map to their cards.
func _orchard_blocked_and_refused() -> void:
	var t := await _orchard_setup([], -5)
	t.flow.set_kind("hat")
	t.flow.select("apple_hood")
	var action: Button = t.host.overlay.find_child("WardrobeAction", true, false)
	_check(action.disabled and PlayerCopy.ORCHARD_ERRORS.fruits_blocked in _texts(t.host.overlay), "Below 0 a Fruit Buy greys and says spending is paused")
	await t.flow.act("apple_hood")
	_check(t.host.ui.get_child_count() == 0 and PlayerCopy.ORCHARD_ERRORS.fruits_blocked in t.host.toasts and t.fake.sent.size() == 1, "Its action opens no card, sends nothing and says why")
	t.host.queue_free()
	await _frames(2)
	# fruits_short: the server read again (another phone spent them) and the short card opens on the new balance.
	var s := await _orchard_setup([], 101)
	s.fake.replies = [{"ok": false, "status": 402, "code": "fruits_short"}, _orchard_answer([], {}, 24000, 40)]
	await s.flow.confirm_buy("apple_hood", 100)
	_check(s.host.ui.find_child("WardrobeShort", true, false) != null and "60" + PlayerCopy.ORCHARD_SHORT_MORE in _texts(s.host.ui), "fruits_short: the short card opens on the balance read again")
	s.host.queue_free()
	await _frames(2)
	# fruits_disabled: the Orchard closes on the next read and the player is told.
	var d := await _orchard_setup([], 101)
	# A 503 is sent again with the same key (services/wardrobe_client.gd MAX_SENDS) before it counts.
	var off := {"ok": false, "status": 503, "code": "fruits_disabled"}
	d.fake.replies = [off, off, off, _orchard_answer([], {}, 24000, 101, {})]
	await d.flow.confirm_buy("apple_hood", 100)
	_check(PlayerCopy.ORCHARD_ERRORS.fruits_disabled in d.host.toasts and d.flow.model().tab == "all" and not d.flow.fruits_sell(), "fruits_disabled: the player is told and the Fruit items go")
	d.host.queue_free()
	await _frames(2)

# Records ---------------------------------------------------------------------

## A Wardrobe whose server sells the records for Fruits (`on`: Fruits on for the player), with a
## soundscape that has every record file and the settings save a switch lands in.
func _records_setup(items: Array, look: Dictionary, on: bool = true) -> Dictionary:
	var t := _setup(true, false)
	preload("res://services/cosmetic_catalog.gd").set_offered(SOLD + RECORDS.keys() + ORCHARD)
	if on: t.fruits.set_enabled(SERVER, ME, true, false)
	var answer := _orchard_answer(items, look, 24000, 900)
	var part: Dictionary = answer.data.wardrobe
	part.offered = (part.offered as Array) + RECORDS.keys()
	var prices: Dictionary = part.fruit_prices
	for id: String in RECORDS: prices[id] = float(RECORDS[id])
	t.fake.replies = [answer]
	var sound := Soundscape.new()
	var clip := AudioStreamWAV.new()
	# A long clip (an hour at one sample a second), so no preview ends on its own while the test waits.
	clip.mix_rate = 1
	clip.data = PackedByteArray(PackedByteArray([0]).duplicate())
	clip.data.resize(3600)
	sound.music_loader = func(_path: String) -> AudioStream: return clip
	t.host.add_child(sound)
	t.host.soundscape = sound
	var stub := SettingsStub.new()
	t.host.saves = stub
	t.host.settings_flow = stub
	t.flow.show_wardrobe()
	await _frames()
	t["sound"] = sound
	t["settings"] = stub
	return t

## The wait before the download pop-up ends when the test says so.
signal download_note_due
signal download_note_never
signal download_button_release

## "Download music" in the Play square's place on an owned record whose file is missing.
func _records_download_button() -> void:
	var t := await _records_setup(["low_tide", "night_porch"], {})
	RecordDownloads.dir_override = "user://test-wardrobe-button-%s" % Crypto.new().generate_random_bytes(6).hex_encode()
	var clip: AudioStream = t.sound.music_loader.call("")
	t.sound.music_loader = func(path: String) -> AudioStream: return clip if FileAccess.file_exists(path) else null
	Connectivity.use_shared(Connectivity.new())
	FileDownloads._tries.clear()
	FileDownloads._given_up.clear()
	var downloads: Node = FileDownloads.new()
	RecordDownloads.attach(downloads, Callable(), "")
	downloads.base_url = SERVER
	var answers := [FileDownloads.Result.BAD]
	var served := ProjectSettings.globalize_path("res://").path_join("../backend/public/records").simplify_path()
	downloads.transport = func(id: String, part: String) -> int:
		if answers[0] == FileDownloads.Result.BAD: return FileDownloads.Result.BAD
		await download_button_release
		DirAccess.copy_absolute(served.path_join(RecordDownloads.path(id).get_file()), part)
		return FileDownloads.Result.OK
	t.host.add_child(downloads)
	t.flow._download_pop_up().wait = func() -> void: await process_frame
	t.flow.set_kind("records")
	t.flow.select("low_tide")
	var page: Control = t.flow._page
	var button: Button = page.find_child("WardrobeRecordDownload", true, false)
	var play: Button = page.find_child("WardrobeRecordPlay", true, false)
	_check(button.visible and not play.visible and button.text == PlayerCopy.DOWNLOAD_MUSIC and not button.disabled, "Missing and failed: Download music where Play is")
	# Offline it says why and asks nothing.
	Connectivity.shared().force(false)
	t.host.toasts.clear()
	button.pressed.emit()
	_check(t.host.toasts == [PlayerCopy.OFFLINE_NEEDS_CONNECTION] and not button.disabled, "Offline: the offline reason, once: %s" % [t.host.toasts])
	Connectivity.shared().force(true)
	downloads._queue.clear()
	answers[0] = FileDownloads.Result.OK
	button.pressed.emit()
	_check(button.disabled and button.downloading() and downloads.coming("low_tide"), "A tap starts it and the button shows it coming")
	download_button_release.emit()
	for i in 200:
		if play.visible: break
		await process_frame
	_check(play.visible and not button.visible and t.flow.previewing().is_empty(), "Landed: it turns back into Play")
	# Leaving the page mid-download leaves nothing listening.
	t.flow.select("night_porch")
	button.pressed.emit()
	_check(downloads.coming("night_porch"), "Coming as the page is left")
	t.flow._download_pop_up().close()
	page.free()
	_check(downloads.arrived.get_connections().all(func(row: Dictionary) -> bool: return is_instance_valid((row.callable as Callable).get_object())), "Freed with its button, it listens to nothing")
	download_button_release.emit()
	for i in 200:
		if RecordDownloads.ready("night_porch"): break
		await process_frame
	_check(RecordDownloads.ready("night_porch"), "And the download carries on")
	Connectivity.use_shared(null)
	for file: String in DirAccess.get_files_at(RecordDownloads.dir()): DirAccess.remove_absolute(RecordDownloads.dir().path_join(file))
	DirAccess.remove_absolute(RecordDownloads.dir())
	RecordDownloads.dir_override = ""
	t.host.queue_free()
	await _frames()

## A tap on a record that is not on the phone brings the download pop-up only if it
## is still missing and still picked when the wait ends; a failure says so at once.
func _records_download_note() -> void:
	var t := await _records_setup([], {})
	RecordDownloads.dir_override = "user://test-wardrobe-records-%s" % Crypto.new().generate_random_bytes(6).hex_encode()
	var clip: AudioStream = t.sound.music_loader.call("")
	t.sound.music_loader = func(path: String) -> AudioStream: return clip if FileAccess.file_exists(path) else null
	var downloads: Node = FileDownloads.new()
	RecordDownloads.attach(downloads, Callable(), "")
	downloads.base_url = SERVER
	var answers := [FileDownloads.Result.OK]
	downloads.transport = func(_id: String, _part: String) -> int:
		if answers[0] == FileDownloads.Result.BAD: return FileDownloads.Result.BAD
		await download_note_never
		return FileDownloads.Result.OK
	t.host.add_child(downloads)
	var pop: CanvasLayer = t.flow._download_pop_up()
	pop.wait = func() -> void: await download_note_due
	var share := [0.4]
	pop.progress_of = func(_id: String) -> float: return share[0]
	t.flow.set_kind("records")
	t.host.toasts.clear()
	t.flow.select("low_tide")
	_check(not pop.showing() and t.host.toasts.is_empty(), "A tap shows nothing about downloading at once")
	download_note_due.emit()
	_check(pop.showing() and pop.label.text == PlayerCopy.RECORD_DOWNLOADING and pop.button.text == "Download in the background" and pop.button.custom_minimum_size.y >= 48.0, "Still missing after the wait, the pop-up comes with its button")
	for i in 3: await process_frame
	_check(pop.card.size.y < 160.0, "It is a short card, clear of the cards below: %s" % pop.card.size)
	_check(absf(pop.bar.bar.value - 0.4) < 0.01 or pop.bar.target == 0.4, "Its bar follows the download's progress: %s" % pop.bar.target)
	t.flow.select("night_porch")
	_check(pop.showing() and pop.following() == "night_porch", "Another record switches it at once")
	pop.button.pressed.emit()
	_check(not pop.showing(), "The button puts it away")
	var served := ProjectSettings.globalize_path("res://").path_join("../backend/public/records").simplify_path()
	DirAccess.make_dir_recursive_absolute(RecordDownloads.dir())
	var land := func(id: String) -> void:
		DirAccess.copy_absolute(served.path_join(RecordDownloads.path(id).get_file()), RecordDownloads.path(id))
		downloads.arrived.emit(id)
		t.flow.record_arrived(id)
	land.call("night_porch")
	_check(t.flow.previewing().is_empty(), "Put away, it does not start by itself when it lands")
	t.flow.select("night_porch")
	_check(t.flow.previewing() == "night_porch", "A new tap plays it")
	t.flow.select("snow_day")
	download_note_due.emit()
	_check(pop.showing(), "Up again for the next one")
	land.call("snow_day")
	_check(not pop.showing() and t.flow.previewing() == "snow_day", "Landing while up, it closes and the record plays")
	t.flow.select("autumn_leaves")
	land.call("autumn_leaves")
	download_note_due.emit()
	_check(not pop.showing() and t.flow.previewing() == "autumn_leaves", "Arriving before the wait ends, it just plays")
	answers[0] = FileDownloads.Result.BAD
	downloads._active = ""
	downloads._queue.clear()
	downloads.failed.connect(t.flow.record_failed)
	t.flow.select("stargazing")
	download_note_due.emit()
	_check(not pop.showing() and t.host.toasts == [PlayerCopy.RECORD_DOWNLOAD_FAILED], "A failure says so at once and no pop-up follows: %s" % [t.host.toasts])
	answers[0] = FileDownloads.Result.OK
	t.flow.select("little_boat")
	download_note_due.emit()
	_check(pop.showing(), "Up before the page goes")
	t.host._clear_overlay()
	await _frames()
	_check(not pop.showing() and downloads._active == "little_boat", "Leaving the page closes it and the download carries on")
	downloads.queue_free()
	await _frames()
	for file: String in DirAccess.get_files_at(RecordDownloads.dir()): DirAccess.remove_absolute(RecordDownloads.dir().path_join(file))
	DirAccess.remove_absolute(RecordDownloads.dir())
	RecordDownloads.dir_override = ""

func _records_listing() -> void:
	var t := await _records_setup([], {})
	var model: Dictionary = t.flow.model()
	var entries: Array = model.items.filter(func(entry: Dictionary) -> bool: return entry.slot == "record")
	_check(entries.size() == 12 and entries.all(func(entry: Dictionary) -> bool: return entry.currency == "fruits" and entry.sold and entry.price == RECORDS[entry.id]), "Fruits on: the twelve records are sold in Fruits at their tier prices")
	_check("records" in model.kinds and not model.records.switches, "The Records chip shows, with no switches before one is owned")
	_check(entries.all(func(entry: Dictionary) -> bool: return Page.in_tab(entry, "all")), "A record lists on All items")
	_check(not model.featured.any(func(id: String) -> bool: return id in RECORDS), "No record is on the shelf of the week")
	var overlay: Node = t.host.overlay
	var chips: Array = overlay.find_child("WardrobeKinds", true, false).get_children().map(func(chip: Node) -> String: return str(chip.name))
	_check(chips.back() == "WardrobeKind_records" and chips[-2] == "WardrobeKind_leaf", "The Records chip follows the slot chips: %s" % [chips])
	t.flow.set_kind("records")
	await _frames()
	var cards: Array = overlay.find_child("WardrobeItems", true, false).get_children().map(func(card: Node) -> String: return str(card.name))
	_check(cards == RECORDS.keys().map(func(id: String) -> String: return "WardrobeCard_" + id), "The Records chip lists the twelve records in order: %s" % [cards])
	_check(overlay.find_child("WardrobeCard_low_tide", true, false).find_child("RecordSleeve", true, false) != null, "A record card shows its sleeve")
	t.host.queue_free()
	await _frames(2)
	# Fruits hidden: nothing of the records for a player who does not own one.
	var off := await _records_setup([], {}, false)
	var hidden: Dictionary = off.flow.model()
	_check(not hidden.items.any(func(entry: Dictionary) -> bool: return entry.slot == "record") and not "records" in hidden.kinds, "Fruits off: no record and no Records chip")
	off.host.queue_free()
	await _frames(2)
	# Owned records stay under Owned, with the switches.
	var mine := await _records_setup(["low_tide"], {})
	mine.flow.set_tab("owned")
	mine.flow.set_kind("records")
	await _frames()
	_check(mine.flow.model().items.filter(func(entry: Dictionary) -> bool: return entry.slot == "record" and entry.owned).map(func(entry: Dictionary) -> String: return entry.id) == ["low_tide"], "An owned record shows under Owned")
	_check(mine.flow.model().records.switches and (mine.host.overlay.find_child("WardrobeRecordSwitches", true, false) as Control).visible, "Once one is owned the Home and Menus switches show on the Records chip")
	mine.flow.set_tab("all")
	mine.flow.set_kind("hat")
	await _frames()
	_check(not (mine.host.overlay.find_child("WardrobeRecordSwitches", true, false) as Control).visible, "The switches show only on the Records chip")
	# The left controls follow the picked item's own kind, never the open tab.
	mine.flow.set_kind("records")
	mine.flow.select("tide")
	await _frames()
	_check(not (mine.host.overlay.find_child("WardrobeRecordSwitches", true, false) as Control).visible and not (mine.host.overlay.find_child("WardrobeRecordPlay", true, false) as Control).visible, "A skin picked while Records is open has no record switches or play button")
	mine.flow.select("low_tide")
	await _frames()
	_check((mine.host.overlay.find_child("WardrobeRecordSwitches", true, false) as Control).visible and (mine.host.overlay.find_child("WardrobeRecordPlay", true, false) as Control).visible, "A picked record shows its play button and switches")
	mine.host.queue_free()
	await _frames(2)

## The Abilities tab: its cards fill the row like the item grid, its Back button has the wardrobe's padding, and a
## tapped card puts its back item on the preview pip.
func _abilities_tab() -> void:
	var t := _setup(true, false)
	var state: RefCounted = AbilityState.new(_path("abilities"))
	state.note_view(SERVER, ME, AbilityStateTest.part({"sleep": 1.0, "swap": 2.0}))
	t.flow.client.abilities = state
	t.flow.show_wardrobe()
	await _frames()
	t.flow.set_tab("abilities")
	await _frames(3)
	var overlay: Node = t.host.overlay
	var grid: TileGrid = overlay.find_child("AbilityCards", true, false)
	var cards: Array = grid.get_children()
	_check(cards.size() == 7 and grid.size.x > 0.0, "Every ability the server sells has a card")
	var shown_ids: Array = cards.map(func(card: Node) -> String: return str(card.name).trim_prefix("AbilityCard_"))
	_check(shown_ids == ["sleep", "squirter", "fishingrod", "swap", "lifesaver", "yoyo", "throw"], "Abilities come commonest first (the Commons, then the Epics, each in catalog order, then Special): %s" % str(shown_ids))
	var row: Array = cards.filter(func(card: Control) -> bool: return is_equal_approx(card.position.y, (cards[0] as Control).position.y))
	var filled := 0.0
	for card: Control in row: filled += card.size.x
	_check(is_equal_approx(filled + grid.separation * (row.size() - 1), grid.size.x) and (row[0] as Control).size.x >= grid.tile.x, "The cards share the row exactly, none left empty at the right")
	_check(overlay.find_child("AbilitiesBack", true, false) == null, "The Abilities tab has no Back button of its own")
	var kinds: Control = overlay.find_child("WardrobeKinds", true, false)
	_check(kinds.find_child("WardrobeKind_abilities", true, false) != null, "The shared tab row shows on the Abilities tab")
	t.flow.set_kind("hat")
	await _frames(3)
	_check(not (overlay.find_child("WardrobeAbilities", true, false) as Control).visible and overlay.find_child("WardrobeItems", true, false).is_visible_in_tree(), "A slot chip leaves the Abilities tab for the shop")
	t.flow.set_tab("abilities")
	await _frames(3)
	var said := func(id: String, node_name: String) -> String:
		var label: Label = overlay.find_child("AbilityCard_" + id, true, false).find_child(node_name, true, false)
		return label.text if label != null and label.visible else ""
	_check(said.call("sleep", "AbilityLevel_1") == "Level 1: Rests 30 s before you can use it again" and said.call("sleep", "AbilityLevel_2") == "Level 2: Rests 20 s before you can use it again" and said.call("sleep", "AbilityLevel_3") != "", "Every card lists its three levels: Sleep")
	_check(said.call("swap", "AbilityLevel_2") == "Level 2: Ready every 2nd turn" and said.call("swap", "AbilityLevel_3") == "Level 3: Ready every turn", "in turns: Swap")
	_check(said.call("throw", "AbilityLevel_1") == "Level 1: Rests 150 s before you can use it again" and said.call("lifesaver", "AbilityLevel_1") == "Level 1: Ready every 3rd turn", "A card to buy lists them too")
	var sleep_card: Control = overlay.find_child("AbilityCard_sleep", true, false)
	var rows: Array = [1, 2, 3].map(func(n: int) -> Label: return sleep_card.find_child("AbilityLevel_%d" % n, true, false))
	_check(rows[0].modulate.a == 1.0 and rows[1].modulate.a < 1.0 and rows[2].modulate.a < 1.0, "Levels still to come are dimmed, the reached one is not")
	_check(sleep_card.find_child("AbilityXp", true, false) != null and sleep_card.find_child("AbilityXp", true, false).get_index() == rows[1].get_index() + 1, "The XP so far sits under the next locked level")
	var tallest := 0.0
	for card: Node in (overlay.find_child("AbilityCards", true, false) as Control).get_children(): tallest = maxf(tallest, (card as Control).size.y)
	_check(tallest > 0.0 and tallest < 520.0, "The cards are as tall as their content: %s" % tallest)
	for id: String in AbilityCatalog.ids():
		for level in range(1, AbilityCatalog.MAX_LEVEL + 1):
			var line: String = AbilityLines.level_line(id, level)
			var number := str(AbilityCatalog.cooldown(id, level))
			var by_turns := AbilityCatalog.cooldown_unit(id) == AbilityCatalog.UNIT_TURNS
			_check(not line.is_empty() and (by_turns or number in line), "%s level %d: its line is built from the catalog's number %s: %s" % [id, level, number, line])
	_check(t.flow.model().preview.get("back", "") == "", "No back item is tried before a card is tapped or worn")
	t.flow.select("swap")
	await _frames()
	_check(t.flow.model().preview.get("back", "") == "swap:2", "A tapped card puts its back item on the preview pip, at the level owned")
	t.flow.select("throw")
	_check(t.flow.model().preview.get("back", "") == "throw:1", "One not bought yet shows at level 1")
	t.flow.wear_ability("sleep")
	_check(state.worn(SERVER, ME) == "sleep" and t.flow.model().preview.get("back", "") == "sleep:1", "Wearing one shows it too")
	state.note_view(SERVER, ME, AbilityStateTest.first_set({"sleep": 1.0, "swap": 2.0}))
	var listed: Array = t.flow.abilities_model().entries.map(func(entry: Dictionary) -> String: return str(entry.id))
	_check(listed == ["sleep", "swap", "lifesaver", "throw"], "A server whose second set is off shows none of it: %s" % str(listed))
	t.flow.set_tab("all")
	_check(t.flow.model().preview.get("back", "") == "sleep:1", "Away from the tab the preview is the cosmetics' again, over the worn ability")
	t.host.queue_free()
	await _frames(2)

## The card buttons on the Abilities tab: the card itself takes no tap (a tap that redrew the cards ate the button's
## press, so the first Wear only previewed), the first Wear wears, Preview on one not owned tries it on without wearing,
## and Take off clears the worn ability, the big pip's pack and the saved file.
func _ability_wear_taps() -> void:
	var t := _setup(true, false)
	var file := _path("abilities-wear")
	var state: RefCounted = AbilityState.new(file)
	state.note_view(SERVER, ME, AbilityStateTest.part({"sleep": 1.0, "swap": 2.0}))
	t.flow.client.abilities = state
	t.flow.show_wardrobe()
	await _frames()
	t.flow.set_tab("abilities")
	await _frames(3)
	var overlay: Node = t.host.overlay
	var button := func(id: String, node_name: String) -> Button: return overlay.find_child("AbilityCard_" + id, true, false).find_child(node_name, true, false)
	_check((overlay.find_child("AbilityCard_sleep", true, false) as Control).gui_input.get_connections().is_empty(), "A card takes no tap of its own, only its buttons")
	_check(button.call("sleep", "CardAction") == null and button.call("throw", "CardAction") != null and PlayerCopy.WARDROBE_PREVIEW in _texts(button.call("throw", "CardAction")), "Preview shows on a card not owned, not on an owned one")
	button.call("throw", "CardAction").pressed.emit()
	await _frames(3)
	_check(state.worn(SERVER, ME) == "" and t.flow.model().preview.get("back", "") == "throw:1", "Preview tries it on the big pip and wears nothing")
	button.call("sleep", "AbilityWear").pressed.emit()
	await _frames(3)
	_check(state.worn(SERVER, ME) == "sleep" and PlayerCopy.WARDROBE_TAKE_OFF in _texts(button.call("sleep", "AbilityWear")), "The first Wear tap wears it")
	button.call("sleep", "AbilityWear").pressed.emit()
	await _frames(3)
	_check(state.worn(SERVER, ME) == "" and state.equipped().is_empty() and t.flow.model().preview.get("back", "") == "", "Take off clears the worn ability and the pack on the big pip")
	_check(PlayerCopy.WARDROBE_WEAR in _texts(button.call("sleep", "AbilityWear")), "The button says Wear again")
	var again: RefCounted = AbilityState.new(file)
	again.note_view(SERVER, ME, AbilityStateTest.part({"sleep": 1.0, "swap": 2.0}))
	_check(again.worn(SERVER, ME) == "", "It stays off after a restart")
	t.host.queue_free()
	await _frames(2)

## The wardrobe has one try-on: abilities and cosmetics go through the same pick, so only the last one tried
## stays, on top of the owned look (the worn ability), whichever tab or card it came from.
func _one_tryon() -> void:
	var t := _setup(true, false)
	var state: RefCounted = AbilityState.new(_path("abilities-tryon"))
	t.flow.client.abilities = state
	t.fake.replies = [_answer([], {}, 24000)]
	t.flow.show_wardrobe()
	await _frames(3)
	# The shop's read lands first; the abilities the server sells are noted after it.
	state.note_view(SERVER, ME, AbilityStateTest.part({"sleep": 1.0, "swap": 2.0}))
	t.flow.set_tab("abilities")
	t.flow.wear_ability("sleep")
	var tried := func() -> Dictionary:
		var preview: Dictionary = t.flow.model().preview
		return {"back": str(preview.get("back", "")), "body": str(preview.get("body", "")), "hat": str(preview.get("hat", ""))}
	# Ability, then a cosmetic in another tab.
	t.flow.select("throw")
	_check(tried.call() == {"back": "throw:1", "body": "", "hat": ""}, "An unowned ability is tried on over nothing else: %s" % str(tried.call()))
	t.flow.set_tab("all")
	t.flow.set_kind("body")
	t.flow.select("tide")
	_check(tried.call() == {"back": "sleep:1", "body": "tide", "hat": ""}, "A cosmetic after an ability: the ability is gone, the owned look stays: %s" % str(tried.call()))
	# The cosmetic does not follow to the Abilities tab; the next ability replaces nothing but the owned look.
	t.flow.set_tab("abilities")
	_check(tried.call() == {"back": "sleep:1", "body": "", "hat": ""}, "The Abilities tab shows the owned look, not the cosmetic tried elsewhere: %s" % str(tried.call()))
	t.flow.select("throw")
	t.flow.select("lifesaver")
	_check(tried.call() == {"back": "lifesaver:1", "body": "", "hat": ""}, "An ability after an ability: only the last one stays: %s" % str(tried.call()))
	# A cosmetic, then an ability, then another cosmetic.
	t.flow.set_tab("all")
	t.flow.set_kind("hat")
	t.flow.select("straw_hat")
	t.flow.set_tab("abilities")
	t.flow.select("throw")
	_check(tried.call() == {"back": "throw:1", "body": "", "hat": ""}, "An ability after a cosmetic: the cosmetic is gone: %s" % str(tried.call()))
	t.flow.set_tab("all")
	t.flow.set_kind("body")
	_check(tried.call().back == "sleep:1", "Back in a cosmetic tab the ability tried is gone: %s" % str(tried.call()))
	t.flow.select("tide")
	_check(tried.call() == {"back": "sleep:1", "body": "tide", "hat": ""}, "A cosmetic after a cosmetic and an ability: %s" % str(tried.call()))
	# Leaving the wardrobe forgets the try-on.
	t.flow.set_tab("abilities")
	t.flow.select("throw")
	t.flow.show_wardrobe()
	await _frames()
	t.flow.set_tab("abilities")
	_check(tried.call() == {"back": "sleep:1", "body": "", "hat": ""}, "Reopening starts from the owned look: %s" % str(tried.call()))
	t.host.queue_free()
	await _frames(2)

## At the top level the level-up button stays in its place, greyed and saying Max level, the size of the one it replaces.
func _ability_max_level() -> void:
	var t := _setup(true, false)
	var state: RefCounted = AbilityState.new(_path("abilities-max"))
	state.note_view(SERVER, ME, AbilityStateTest.part({"sleep": 2.0, "swap": 3.0}))
	t.flow.client.abilities = state
	t.flow.show_wardrobe()
	await _frames()
	t.flow.set_tab("abilities")
	await _frames(3)
	var overlay: Node = t.host.overlay
	var top: Button = overlay.find_child("AbilityCard_swap", true, false).find_child("AbilityUpgrade", true, false)
	var below: Button = overlay.find_child("AbilityCard_sleep", true, false).find_child("AbilityUpgrade", true, false)
	_check(top != null and top.is_visible_in_tree() and top.disabled and PlayerCopy.ABILITY_MAX_LEVEL in _texts(top), "A top level ability keeps its button, greyed, saying Max level")
	_check(below != null and top != null and is_equal_approx(top.size.y, below.size.y), "It is the size of the level-up button")
	OfflineHold.say_default = t.host._toast
	t.host.toasts.clear()
	_tap_greyed(top)
	_tap_greyed(below)
	var need := int(t.flow.abilities_model().entries.filter(func(each: Dictionary) -> bool: return each.id == "sleep")[0].step.xp_needed)
	_check(below.disabled and t.host.toasts == [PlayerCopy.ABILITY_MAX_LEVEL, PlayerCopy.ABILITY_XP_MORE % str(need)], "A tap on either greyed button says why: %s" % [t.host.toasts])
	# Wear A then B: exactly one card (B) says Take off, and it is the one the pips read.
	var taking_off := func() -> Array:
		return overlay.find_children("AbilityWear", "Button", true, false).filter(func(button: Button) -> bool: return PlayerCopy.WARDROBE_TAKE_OFF in _texts(button)).map(func(button: Button) -> String: return button.get_parent().get_parent().name)
	t.flow.wear_ability("sleep")
	t.flow.wear_ability("swap")
	await _frames(3)
	_check(taking_off.call() == ["AbilityCard_swap"] and state.equipped().get("id") == "swap", "After sleep then swap only swap says Take off: %s" % [taking_off.call()])
	t.flow.wear_ability("sleep")
	t.flow.wear_ability("sleep")
	t.flow.wear_ability("swap")
	await _frames(3)
	_check(taking_off.call() == ["AbilityCard_swap"] and state.worn(SERVER, ME) == "swap", "Quick taps leave one card on Take off")
	var tagged: Array = overlay.find_children("WardrobeTag", "Control", true, false).map(func(tag: Node) -> String: return tag.get_parent().get_parent().get_parent().name)
	_check(tagged == ["AbilityCard_swap"] and _texts(overlay.find_child("AbilitiesNote", true, false)) == [PlayerCopy.ABILITIES_NOTE] and PlayerCopy.ABILITIES_NOTE == "Takes effect on a new game.", "Only the worn card has the Wearing tag, and the line above says it takes effect on a new game: %s" % [tagged])
	_check(not "Wearing" in _texts(overlay.find_child("AbilityCard_swap", true, false).find_child("AbilityLevels", true, false)), "The level lines no longer say Wearing")
	t.host.queue_free()
	await _frames(2)

## Player level gates (services/player_level.gd): a card that needs a level not yet reached stays in place, locked with the level
## it needs, its buy sends nothing and says what is missing; reaching the level opens it. A server that counts no levels gates nothing.
func _ability_gates() -> void:
	var t := _setup(true, false)
	var state: RefCounted = AbilityState.new(_path("abilities-gates"))
	state.note_view(SERVER, ME, AbilityStateTest.part({"sleep": 1.0}))
	t.flow.client.abilities = state
	var levels: RefCounted = PlayerLevelStore.new()
	t.flow.client.levels = levels
	var entry := func(id: String) -> Dictionary:
		for each: Dictionary in t.flow.abilities_model().entries:
			if each.id == id: return each
		return {}
	_check(entry.call("swap").lock == 0 and entry.call("throw").lock == 0, "A server that counts no levels gates nothing")
	levels.note_view(SERVER, ME, PlayerLevelTest.answer(0.0))
	_check(entry.call("sleep").lock == 4 and entry.call("swap").lock == 3 and entry.call("lifesaver").lock == 6 and entry.call("throw").lock == 9, "At level 1 the model locks Swap at 3, Lifesaver at 6 and Throw at 9, and Sleep's level 2 at 4")
	t.flow.show_wardrobe()
	await _frames()
	t.flow.set_tab("abilities")
	await _frames(3)
	var overlay: Node = t.host.overlay
	var card: Control = overlay.find_child("AbilityCard_throw", true, false)
	_check(card != null and card.find_child("LockChip", true, false) != null and card.find_child("AbilityBuy", true, false).disabled, "The Throw card stays in place, locked, its button greyed")
	t.host.toasts.clear()
	var sent_before: int = t.fake.sent.size()
	await t.flow.act("throw")
	_check(t.host.toasts == [PlayerCopy.LEVEL_NEEDS % 9] and t.host.ui.get_child_count() == 0 and t.fake.sent.size() == sent_before, "Buying it opens no card, sends nothing and says what is missing: %s" % [t.host.toasts])
	OfflineHold.say_default = t.host._toast
	t.host.toasts.clear()
	_tap_greyed(card.find_child("AbilityBuy", true, false))
	_check(t.host.toasts == [PlayerCopy.LEVEL_NEEDS % 9], "A tap on its greyed button says the level: %s" % [t.host.toasts])
	levels.note_view(SERVER, ME, PlayerLevelTest.answer(float(PlayerLevelStore.xp_for_level(PlayerLevelStore.checked_rules(PlayerLevelTest.rules_json()), 9))))
	_check(entry.call("throw").lock == 0 and entry.call("swap").lock == 0 and entry.call("lifesaver").lock == 0, "At level 9 they open")
	# The shared toggle: Owned filters Abilities to the abilities bought, on the same tab; All items brings them back.
	t.flow.set_tab("owned")
	await _frames(2)
	var owned_ids: Array = (t.flow.model().abilities_view.entries as Array).map(func(each: Dictionary) -> String: return each.id)
	_check(t.flow.model().tab == "abilities" and t.flow.model().ownership == "owned" and owned_ids == ["sleep"] and overlay.find_child("AbilityCard_throw", true, false) == null, "Owned on Abilities stays on the tab and lists only what is owned: %s" % [owned_ids])
	t.flow.set_tab("all")
	await _frames(2)
	_check(t.flow.model().tab == "abilities" and t.flow.model().ownership == "all" and (t.flow.model().abilities_view.entries as Array).size() > 1, "All items brings every ability back")
	t.host.queue_free()
	await _frames(2)

## Every view's tab row is the one list (presentation/wardrobe_tabs.gd).
## The Talk tab is left by every other tab of the row and by All items and Owned, with Abilities and Orchard or without.
## The speech bubble by the big pip asks Elder's question where the list was; a pick is kept once, and every tab, chip, a
## second tap and Back leave it. The friend's view has no bubble.
func _talk_bubble() -> void:
	OS.set_environment(ChapterIndex.STORY_ENV, "1")
	var folder: String = TalkScript.folder
	TalkScript.folder = "user://wardrobe-talk-%d/" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(TalkScript.folder)
	var words := TalkScript.path(FirstWardrobe.KEY)
	var file := FileAccess.open(words, FileAccess.WRITE)
	file.store_string(JSON.stringify(FirstWardrobeSuite.stand_in()))
	file.close()
	for abilities: bool in [false, true]:
		var t := await _orchard_setup(["daisy"], 101, true, false, {}, true)
		var state: RefCounted = AbilityState.new(_path("talk-bubble"))
		if abilities: state.note_view(SERVER, ME, AbilityStateTest.part({"sleep": 1.0}))
		t.flow.client.abilities = state
		var keeper := Keeper.new()
		t.host.saves = SettingsStub.new()
		keeper.saves = t.host.saves
		t.host.settings_flow = keeper
		var backs := [0]
		t.flow.back_requested.connect(func() -> void: backs[0] += 1)
		var taps := [["WardrobeKind_hat", "all", "hat"], ["WardrobeKind_leaf", "all", "leaf"], ["WardrobeTab_all", "all", ""], ["WardrobeTab_owned", "owned", ""], ["WardrobeTalkBubble", "all", ""], ["WardrobeBack", "all", ""]]
		if abilities: taps.append(["WardrobeKind_abilities", "abilities", ""])
		for tap: Array in taps:
			t.flow.set_tab("all")
			await _frames(3)
			var bubble := t.host.overlay.find_child("WardrobeTalkBubble", true, false) as Button
			_check(bubble != null and bubble.is_visible_in_tree(), "The bubble shows by your pip")
			bubble.pressed.emit()
			await _frames(3)
			var answers := t.host.overlay.find_child("WardrobeAnswers", true, false) as Control
			_check(t.flow.model().get("talking", false) and answers.is_visible_in_tree() and not (t.host.overlay.find_child("WardrobeShelf", true, false) as Control).is_visible_in_tree(), "The bubble asks the question where the shelf was")
			var button := t.host.overlay.find_child(tap[0], true, false) as Button
			_check(button != null and button.is_visible_in_tree(), "The question shows " + tap[0])
			if button == null: continue
			button.pressed.emit()
			await _frames(3)
			var model: Dictionary = t.flow.model()
			_check(model.tab == tap[1] and not model.has("talk") and not answers.is_visible_in_tree() and (tap[2].is_empty() or model.kind == tap[2]), "%s leaves the question: %s %s" % [tap[0], model.tab, model.kind])
		_check(backs[0] == 0, "Back on the question stays in the Wardrobe")
		(t.host.overlay.find_child("WardrobeTalkBubble", true, false) as Button).pressed.emit()
		await _frames(3)
		(t.host.overlay.find_child("Answer_grumbly", true, false) as Button).pressed.emit()
		await _frames(3)
		_check(keeper.kept == [["personality", "grumbly"]] and t.flow.model().talk.picked == "grumbly" and t.flow.model().bubble == "grumbly", "A pick is saved once and the bubble follows: %s" % [keeper.kept])
		_check(BackLayers.close_top(t.host), "Android's Back has the question to close")
		await _frames(3)
		_check(not t.flow.model().get("talking", false), "and closes it")
		# Every way's answer fits its two lines, and a tall hat drops the words instead of being covered.
		var shown := t.host.overlay.find_child("WardrobeTalkBubble", true, false) as Button
		var line := shown.find_child("Words", true, false) as Label
		t.flow.select("daisy")
		for mood: String in Personality.LIST:
			t.flow.pick_talk(mood)
			await _frames(3)
			_check(line.is_visible_in_tree() and line.get_line_count() <= 2 and line.get_visible_line_count() == line.get_line_count(), "%s: the bubble holds its words: %d lines, %d seen" % [mood, line.get_line_count(), line.get_visible_line_count()])
		t.flow.select("lighthouse_lamp")
		await _frames(3)
		_check(not line.is_visible_in_tree() and shown.size.x == shown.size.y, "A tall hat keeps its room: only the face: %s" % shown.size)
		(t.host.overlay.find_child("WardrobeView_friend", true, false) as Button).pressed.emit()
		await _frames(3)
		_check(t.flow.model().bubble == "" and not (t.host.overlay.find_child("WardrobeTalkBubble", true, false) as Control).is_visible_in_tree(), "Your friend's view has no bubble")
		# A pip preview out of the tree (its page closing) draws nothing in the bubble's reach, and does not error.
		var preview: Node = null
		for node: Node in t.host.overlay.find_children("*", "TextureRect", true, false):
			if node.has_method("reaches"): preview = node
		_check(preview != null, "The bubble's pip preview is on the page")
		if preview != null:
			var holder := preview.get_parent()
			holder.remove_child(preview)
			_check(not preview.reaches(Rect2(0, 0, 100, 100)), "A preview out of the tree reaches nothing")
			holder.add_child(preview)
		t.host.queue_free()
		await _frames(2)
	DirAccess.remove_absolute(words)
	DirAccess.remove_absolute(TalkScript.folder)
	TalkScript.folder = folder
	OS.set_environment(ChapterIndex.STORY_ENV, "")

func _tab_rows() -> void:
	var t := await _orchard_setup(["daisy"], 101, true, false, {}, true)
	preload("res://services/cosmetic_catalog.gd").set_offered(SOLD + ORCHARD)
	var state: RefCounted = AbilityState.new(_path("tabs"))
	state.note_view(SERVER, ME, AbilityStateTest.part({"sleep": 1.0}))
	t.flow.client.abilities = state
	var overlay: Node = t.host.overlay
	t.flow.set_tab("all")
	await _frames(3)
	var model: Dictionary = t.flow.model()
	var list := Tabs.list(model.kinds, model)
	var ids := func(row: Node, prefix: String) -> Array:
		return row.get_children().map(func(chip: Node) -> String: return chip.name.trim_prefix(prefix))
	_check(ids.call(overlay.find_child("WardrobeKinds", true, false), "WardrobeKind_") == list, "The shop's tab row is the list: %s" % [ids.call(overlay.find_child("WardrobeKinds", true, false), "WardrobeKind_")])
	var row: Control = overlay.find_child("WardrobeKinds", true, false)
	var lines := {}
	for chip: Control in row.get_children(): lines[snappedf(chip.position.y, 0.5)] = (lines.get(snappedf(chip.position.y, 0.5), []) as Array) + [chip]
	var even := not lines.is_empty()
	for line: Array in lines.values():
		var wide := 0.0
		for chip: Control in line: wide += chip.size.x
		even = even and is_equal_approx(wide + 8.0 * (line.size() - 1), row.size.x) and line.all(func(chip: Control) -> bool: return is_equal_approx(chip.size.x, (line[0] as Control).size.x) and chip.size.x >= chip.get_combined_minimum_size().x)
	_check(even, "The shop's tabs fill the row, equal widths on each line, no label cut: %s" % [row.get_children().map(func(chip: Control) -> Rect2: return Rect2(chip.position, chip.size))])
	_check(EvenRow.plan(400.0, 76.0, 8.0, 8) == [4, 4] and EvenRow.plan(700.0, 76.0, 8.0, 7) == [7] and EvenRow.plan(400.0, 76.0, 8.0, 7) == [4, 3] and EvenRow.plan(50.0, 76.0, 8.0, 3) == [1, 1, 1], "Tabs go on the fewest even lines that keep every label")
	# Switching tabs moves nothing above the content: the shelf and the tab row keep their rects on every tab.
	t.flow.set_tab("all")
	t.flow.set_kind("hat")
	await _frames(4)
	var base := _chrome(overlay)
	_check(base.shelf.size.y > 0.0 and base.kinds.size.y > 0.0, "The Hat tab shows the shelf and the tab row: %s" % [base])
	for kind: String in list:
		if Tabs.row(kind).side: t.flow.set_tab(kind)
		else:
			t.flow.set_tab("all")
			t.flow.set_kind(kind)
		await _frames(4)
		_check(_chrome(overlay) == base, "The %s tab keeps the shelf and the tab row where Hat has them: %s against %s" % [kind, _chrome(overlay), base])
	t.host.queue_free()
	await _frames(2)

func _records_listen() -> void:
	var t := await _records_setup([], {})
	var sound: Soundscape = t.sound
	var overlay: Node = t.host.overlay
	t.flow.set_kind("records")
	t.flow.select("lantern_walk")
	await _frames()
	_check(sound.preview_path == Catalog.music("lantern_walk") and t.flow.previewing() == "lantern_walk", "Tapping a record before buying plays it")
	var pip: Node = overlay.find_child("WardrobePip", true, false)
	_check(pip.record_player_shown() and pip.record_player_playing(), "The record player stands beside the pip while it plays")
	var play: Button = overlay.find_child("WardrobeRecordPlay", true, false)
	var glyph: Node = play.get_node("ButtonContent").get_child(0)
	var main: Button = overlay.find_child("WardrobeAction", true, false)
	_check(_texts(main).size() == 2 and play.visible and glyph.is_playing() and play.accessibility_name == PlayerCopy.RECORD_STOP, "The main button stays Buy and the square beside it is the stop square")
	_check(play.custom_minimum_size.x >= main.custom_minimum_size.y and play.custom_minimum_size.y >= main.custom_minimum_size.y, "The play square is as big as the main button is tall")
	_check(PlayerCopy.RECORD_PLAYING in _texts(overlay.find_child("WardrobeCard_lantern_walk", true, false)) and not PlayerCopy.RECORD_PLAYING in _texts(overlay.find_child("WardrobeCard_low_tide", true, false)), "Only the playing card says Playing")
	_check((overlay.find_child("RecordPill", true, false) as Control).visible and "Lantern Walk" in _texts(overlay.find_child("WardrobeHeader", true, false)), "The header's pill names the record")
	t.flow.select("low_tide")
	await _frames()
	_check(sound.preview_path == Catalog.music("low_tide") and t.flow.model().records.playing == "low_tide", "Another record takes over")
	play.pressed.emit()
	await _frames()
	_check(sound.preview_path.is_empty() and not pip.record_player_shown(), "Stop ends it and the player goes")
	_check(not glyph.is_playing() and play.accessibility_name == PlayerCopy.RECORD_PLAY and play.visible, "The square is the play triangle again")
	_check(_texts(main).size() == 2 and t.fake.sent.size() == 1, "The button is still Buy, and Stop sent nothing")
	play.pressed.emit()
	await _frames()
	_check(sound.preview_path == Catalog.music("low_tide"), "The play triangle plays it again")
	t.flow.set_kind("records")
	t.flow.select("low_tide")
	t.flow.set_kind("hat")
	_check(sound.preview_path.is_empty(), "Another chip stops it")
	t.flow.set_kind("records")
	t.flow.select("night_porch")
	_check(not sound.preview_path.is_empty(), "Playing again")
	t.host.overlay.get_child(0).free()
	await _frames(2)
	_check(sound.preview_path.is_empty(), "Leaving the Wardrobe stops it")
	t.host.queue_free()
	await _frames(2)
	# Offline a record still plays (it needs no server), and Buy sends nothing.
	var o := await _records_setup([], {})
	var offline: RefCounted = Connectivity.new()
	while offline.online(): offline.note_unreached()
	o.flow.client.connectivity = offline
	o.flow.set_kind("records")
	o.flow.select("night_porch")
	await o.flow.act("night_porch")
	var sent: int = o.fake.sent.size()
	o.flow.select("night_porch")
	_check(o.sound.preview_path == Catalog.music("night_porch") and o.fake.sent.size() == sent and o.host.ui.get_child_count() == 0, "Offline a record plays and nothing is bought")
	o.host.queue_free()
	await _frames(2)

func _records_choose() -> void:
	var t := await _records_setup(["low_tide", "night_porch"], {})
	var overlay: Node = t.host.overlay
	t.flow.set_tab("owned")
	t.flow.set_kind("records")
	t.flow.select("low_tide")
	await _frames()
	t.sound.stop_preview()
	await _frames()
	_check(_texts(overlay.find_child("WardrobeAction", true, false)) == [PlayerCopy.RECORD_CHOOSE], "An owned record offers Choose")
	t.fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "op": "equip", "look": {"record": "low_tide"}, "revision": 9.0e12}}]
	var before: int = t.fake.sent.size()
	await t.flow.act("low_tide")
	_check(t.fake.sent.size() == before + 1 and t.fake.sent[-1].path == "/v1/pollen/equip" and t.fake.sent[-1].body.look == {"record": "low_tide"}, "Choose equips it in the record slot through the usual equip")
	_check(t.flow.model().items.filter(func(entry: Dictionary) -> bool: return entry.worn).map(func(entry: Dictionary) -> String: return entry.id) == ["low_tide"], "It shows as chosen")
	_check(_texts(overlay.find_child("WardrobeAction", true, false)) == [PlayerCopy.RECORD_PUT_AWAY] and PlayerCopy.RECORD_ON in _texts(overlay.find_child("WardrobeCard_low_tide", true, false)), "The chosen record says On and offers Put away")
	t.fake.replies = [{"ok": true, "status": 200, "data": {"schema_version": 1.0, "op": "equip", "look": {}, "revision": 9.0e12 + 1}}]
	await t.flow.act("low_tide")
	_check(t.fake.sent[-1].body.look == {} and t.flow.model().items.all(func(entry: Dictionary) -> bool: return not entry.worn), "Put away sends the look without it")
	# The two switches live in the settings save, on until turned off.
	_check(t.flow.model().records.home and t.flow.model().records.menus, "Both switches start on")
	var home: CheckButton = overlay.find_child("WardrobeRecordSwitch_record_home", true, false)
	home.button_pressed = false
	await _frames()
	_check(t.settings.data.settings.get("record_home", true) == false and not t.flow.model().records.home and t.flow.model().records.menus, "The Home switch is kept in the settings")
	var menus: CheckButton = overlay.find_child("WardrobeRecordSwitch_record_menus", true, false)
	menus.button_pressed = false
	await _frames()
	_check(t.settings.data.settings.get("record_menus", true) == false and not t.flow.model().records.menus, "The Menus switch is kept in the settings")
	t.flow.set_record_switch("sound", false)
	_check(not t.settings.data.settings.has("sound"), "Only the two record switches can be set here")
	t.host.queue_free()
	await _frames(2)
