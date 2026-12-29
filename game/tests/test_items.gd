extends SceneTree
## Items (name tags, whistles, sprout refills; item board 3) through fake transports and synthetic ids only:
## - the table and its pictures, and the kept counts following the wallet read and spend receipts, off when absent;
## - the item button's states (some, none, busy, blocked);
## - the one buy card: affordable, short, the purchase it sends and the tap after it;
## - the name card with a tag, with none and offline;
## - the store's Items cards, and Ask Elder Cane off by default.
const Items = preload("res://services/items.gd")
const ItemButton = preload("res://presentation/item_button.gd")
const ItemBuy = preload("res://presentation/item_buy.gd")
const WardrobeClient = preload("res://services/wardrobe_client.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const Connectivity = preload("res://services/connectivity.gd")
const DisplayNamePrompt = preload("res://presentation/display_name_prompt.gd")
const StorePage = preload("res://presentation/pollen_store_page.gd")
const AskElder = preload("res://presentation/ask_elder.gd")
const Index = preload("res://content/chapters/index.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

# Synthetic ids only.
const SERVER := "https://items.example.test"
const ME := "iiiiiiiiiiiiiiiiiiiiii"

var checks := 0
var failures := 0
var _paths: Array[String] = []

class Online extends RefCounted:
	var on := true
	signal changed(online: bool)
	func online() -> bool: return on
	func check_now() -> void: pass

class Server extends RefCounted:
	var sent: Array = []
	func call_it(method: int, path: String, body: Dictionary) -> Dictionary:
		await Engine.get_main_loop().process_frame
		sent.append([method, path, body.duplicate(true)])
		return {"ok": false, "status": 0, "code": "connection_interrupted"}

class Store extends Node:
	var purchase: Node = null
	func available() -> bool: return true
	func fruit_packs_sell() -> bool: return false

class Host extends Node:
	var client: RefCounted
	var pollen_store_flow: Node
	var opened: Array = []
	var said: Array = []
	func open_store(tab: String) -> void: opened.append(tab)
	func wardrobe_client() -> RefCounted: return client
	func _toast(text: String) -> void: said.append(text)

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _path(name: String) -> String:
	var path := "user://test_items_%s.json" % name
	_paths.append(path)
	return path

func _frames(count: int = 3) -> void:
	for index in range(count): await process_frame

static func _view(tags: int, whistles: int) -> Dictionary:
	return {"items": {"schema_version": 1.0, "counts": {"name_tag": float(tags), "whistle": float(whistles), "sprout_refill": 0.0}, "prices": {}, "name_tag_cost": 1.0}}

func _run() -> void:
	var online := Online.new()
	Connectivity.use_shared(online)
	var items: RefCounted = Items.new()
	Items.use_shared(items)
	_table(items)
	await _buttons()
	await _card(items, online)
	await _name_card(online)
	await _store_cards()
	_check(AskElder.on() == Index.story_on(), "Ask Elder Cane is on exactly with the story")
	Items.use_shared(null)
	Connectivity.use_shared(null)
	for path: String in _paths:
		for candidate: String in [path, path + ".tmp", path + ".bak"]:
			if FileAccess.file_exists(candidate): DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))
	print("ITEMS %s (%d checks, %d failures)" % ["OK" if failures == 0 else "FAILED", checks, failures])
	quit(0 if failures == 0 else 1)

func _table(items: RefCounted) -> void:
	_check(Items.table().size() == 3, "Three items in the table")
	for row: Dictionary in Items.table():
		_check(ItemButton.art(str(row.id), 8.0).texture != null, "%s has its picture" % row.id)
		for number: int in Items.PACKS: _check(items.price(SERVER, ME, str(row.id), number) > 0, "%s has a price for %d" % [row.id, number])
	_check(not items.enabled(SERVER, ME), "Items are off until the server says")
	items.note_view(SERVER, ME, _view(1, 3))
	_check(items.enabled(SERVER, ME) and items.count(SERVER, ME, Items.WHISTLE) == 3 and items.name_tag_cost(SERVER, ME) == 1, "The wallet read's counts are kept")
	items.note_spend(SERVER, ME, {})
	_check(items.count(SERVER, ME, Items.NAME_TAG) == 1, "A receipt with no items leaves them")
	items.note_view(SERVER, ME, {})
	_check(not items.enabled(SERVER, ME), "A read with no items part turns them off")

func _buttons() -> void:
	var button := Button.new()
	root.add_child(button)
	var spec := {"action": "Save", "item": Items.NAME_TAG, "have": 3}
	ItemButton.paint(button, spec)
	_check(button.get_meta(ItemButton.STATE) == "some" and button.find_child("ItemHave", true, false).text == PlayerCopy.ITEM_HAVE % "3", "Holding some: the cost and the count")
	spec.have = 0
	ItemButton.paint(button, spec)
	_check(button.get_meta(ItemButton.STATE) == "none" and button.accessibility_name == PlayerCopy.ITEM_GET % "name tag", "Holding none: get one")
	spec.busy = "Saving…"
	ItemButton.paint(button, spec)
	_check(button.get_meta(ItemButton.STATE) == "busy" and button.disabled, "Busy takes no taps")
	ItemButton.paint(button, {"action": "Save", "item": Items.NAME_TAG, "have": 1, "blocked": true})
	_check(button.get_meta(ItemButton.STATE) == "blocked" and not button.disabled, "Blocked greys and still takes the tap")
	button.queue_free()
	for have: int in [1, 12, 1000]: await _price_fits(have)

## What is drawn of the cost and of the count under it is clear of each other and inside the shortest button that shows
## them, as far from its top as from its bottom.
func _price_fits(have: int) -> void:
	var button := Button.new()
	root.add_child(button)
	button.size.y = 50.0
	ItemButton.paint(button, {"action": "Ask", "item": Items.WHISTLE, "have": have, "font_size": 17})
	await _frames(2)
	var feet := {}
	for part: String in ["ItemCost", "ItemHave"]:
		var label := button.find_child(part, true, false) as Label
		feet[part] = label.global_position.y - button.global_position.y + label.get_theme_font("font").get_ascent(label.get_theme_font_size("font_size"))
		_check(button.get_global_rect().encloses(Rect2(label.global_position.x, button.global_position.y, label.size.x, 1.0)), "%s is as wide as the button holds with %d" % [part, have])
	var over: float = feet.ItemCost - ItemButton.COST_SIZE * ItemButton.Price.DRAWN
	var under: float = button.size.y - feet.ItemHave - ItemButton.HAVE_SIZE * ItemButton.Price.TAIL
	_check(over >= 3.9 and absf(over - under) <= 0.5, "As much room over the cost as under the count's tail: %.1f and %.1f" % [over, under])
	_check(feet.ItemHave - ItemButton.HAVE_SIZE * ItemButton.Price.DRAWN - feet.ItemCost >= 2.9, "The count is clear of the cost")
	button.queue_free()

func _card(items: RefCounted, online: Online) -> void:
	var fruits: RefCounted = FruitWallet.new(_path("fruits"))
	var wardrobe: RefCounted = Wardrobe.new(_path("wardrobe"))
	wardrobe.set_enabled(SERVER, ME, true, true)
	var wallet: RefCounted = PollenWallet.new(_path("wallet"))
	wallet.set_enabled(SERVER, ME, true)
	wallet.note_wallet(SERVER, ME, {"schema_version": 1.0, "balance": 1200.0, "earned": 1200.0, "bank": 0.0})
	var server := Server.new()
	var host := Host.new()
	host.client = WardrobeClient.new(null, func() -> Dictionary: return {"server": SERVER, "owner": ME}, server.call_it, wardrobe, wallet, null, fruits)
	host.client.connectivity = online
	root.add_child(host)
	var page := Control.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(page)
	items.note_view(SERVER, ME, _view(1, 0))
	var card: Control = ItemBuy.open(page, host, Items.WHISTLE)
	await _frames()
	_check(card != null and card.find_child("ItemBuy", true, false) != null and card.find_child("ItemSeeBundles", true, false) == null, "Affordable: Buy, and no bundles without a store")
	card.find_child("ItemBuy", true, false).pressed.emit()
	await _frames(6)
	_check(server.sent.size() >= 1 and server.sent[0][2].kind == "buy_item" and server.sent[0][2].id == "whistle:1" and int(server.sent[0][2].expected_cost) == 250, "Buy sends one whistle at its price")
	_check(not host.said.is_empty(), "A purchase with no answer says why")
	wallet.note_wallet(SERVER, ME, {"schema_version": 1.0, "balance": 120.0, "earned": 1200.0, "bank": 0.0})
	var short: Control = ItemBuy.open(page, host, Items.WHISTLE)
	await _frames()
	_check(short != null and short.find_child("WardrobeShortNeed", true, false) != null and short.find_child("ItemBuy", true, false) == null, "Short: what is needed, and no Buy")
	short.close(false)
	await _frames()
	host.pollen_store_flow = Store.new()
	host.add_child(host.pollen_store_flow)
	var level: Control = ItemBuy.open(page, host, Items.WHISTLE, Callable(), null, 1, false)
	await _frames()
	_check(level.find_child("ItemSeeBundles", true, false) == null, "In a level nothing leads off the screen")
	level.close(false)
	await _frames()
	var full: Control = ItemBuy.open(page, host, Items.WHISTLE)
	await _frames()
	full.find_child("ItemSeeBundles", true, false).pressed.emit()
	_check(host.opened == ["items"], "See bundles opens the Store by Main's one way")
	online.on = false
	host.said.clear()
	_check(ItemBuy.open(page, host, Items.WHISTLE) == null and not host.said.is_empty(), "Offline says why and opens nothing")
	online.on = true
	page.queue_free()
	host.queue_free()
	await _frames()

func _name_card(online: Online) -> void:
	var page := Control.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(page)
	var saved: Array = []
	var wanted: Array = []
	var context := {"edit": true, "own": {"choice": "typed", "name": "Fern"}, "anonymous": "Quiet Moss", "platform": "",
		"save": func(_choice: String, name: String) -> Dictionary:
			saved.append(name)
			return {"closed": true},
		"tag": {"have": 1, "cost": 1}, "get_tag": func(names: Array) -> void: wanted.append(names), "reduced_motion": true}
	var modal: Control = DisplayNamePrompt.open(page, context)
	await _frames()
	var prompt: Node = modal.find_child("DisplayNamePrompt", true, false)
	var save: Button = modal.find_child("DisplayNameSave", true, false)
	_check(not save.has_meta(ItemButton.STATE), "The name already set costs nothing")
	prompt.field.text = "Reed"
	prompt._typed("Reed")
	_check(save.get_meta(ItemButton.STATE, "") == "some", "A new name shows its tag on Save")
	online.on = false
	online.changed.emit(false)
	_check(save.get_meta(ItemButton.STATE, "") == "blocked", "Offline greys it")
	save.pressed.emit()
	_check(saved.is_empty(), "Offline saves nothing")
	online.on = true
	online.changed.emit(true)
	prompt.set_tag({"have": 0, "cost": 1})
	_check(save.get_meta(ItemButton.STATE, "") == "none", "With no tag Save offers one")
	save.pressed.emit()
	await _frames()
	_check(wanted == [["Reed", ""]] and saved.is_empty(), "Its tap asks for a tag with the name kept")
	page.queue_free()
	await _frames()

func _store_cards() -> void:
	var page: Control = StorePage.new()
	root.add_child(page)
	var rows: Array = []
	for row: Dictionary in Items.table(): rows.append({"id": row.id, "title": row.plural, "currency": row.currency, "have": 2, "prices": row.prices})
	page.render({"balance": 1200, "tabs": true, "tab": "items", "items_tab": true, "items": rows})
	await _frames()
	_check(page.button("whistle:12") != null and page.button("name_tag:1") != null, "A price button for each pack")
	_check(page.find_child("PollenStoreTab_items", true, false).visible and page.find_child("PollenStorePurchases", true, false) != null, "The Items tab, with Previous purchases")
	_check(page.find_child("PollenStoreEarn", true, false) == null, "No Pollen footer on the Items tab")
	var pressed: Array = []
	page.item_pressed.connect(func(id: String, number: int) -> void: pressed.append("%s:%d" % [id, number]))
	page.button("whistle:5").pressed.emit()
	_check(pressed == ["whistle:5"], "A price button names its pack")
	page.queue_free()
	await _frames()
