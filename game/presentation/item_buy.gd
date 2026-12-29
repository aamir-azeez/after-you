extends RefCounted
## The one buy card for an item (item board 3), made from the short of Pollen card
## (presentation/wardrobe_sheets.gd short_of): buy the one needed, or when the balance is short the smallest currency
## pack that covers it, or "See bundles" for the store's Items tab. Whatever was behind closes first, so there are
## never two cards at once; a purchase runs `back`, which puts the player where they were to tap once more.
##
## `host` is the screen's Main-like owner: wardrobe_client(), _names_scope(), _toast(text), and when it has them
## pollen_store_flow (its purchase engine) with open_store(tab), and soundscape.
const Items = preload("res://services/items.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const Sheets = preload("res://presentation/wardrobe_sheets.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const Soundscape = preload("res://services/soundscape.gd")
const FruitSpendFlow = preload("res://presentation/fruit_spend_flow.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")

## `can_leave` false (in a level) offers nothing that leaves the screen: no store and no Get Fruits.
## Opens the card for `number` of item `id` over `parent`. Returns the modal, or null when it says why not instead.
## `shown` (card) runs for every card opened, also one opened again after a pack or a new price.
static func open(parent: Control, host: Node, id: String, back: Callable = Callable(), opener: Control = null, number: int = 1, can_leave: bool = true, shown: Callable = Callable()) -> Control:
	var say := Callable(host, "_toast")
	if OfflineHold.refuse(say) or not is_instance_valid(parent) or not parent.is_inside_tree(): return null
	var client: RefCounted = host.wardrobe_client()
	var scope: Dictionary = client.scope()
	if scope.is_empty():
		host._toast(error_line("items_disabled"))
		return null
	var server := str(scope.server)
	var owner := str(scope.owner)
	var items: RefCounted = Items.shared()
	var row := Items.row(id)
	var currency := str(row.get("currency", ""))
	var fruit := currency == Sheets.FRUITS
	# An item priced in Fruits is bought only while Fruits show.
	if fruit and not PollenSurfaces.shared().fruits_visible(client.fruits, scope):
		host._toast(error_line("items_disabled"))
		return null
	var cost: int = items.price(server, owner, id, number)
	var balance: int = client.fruits.balance(server, owner) if fruit else int(client.wallet.wallet(server, owner).get("balance", 0))
	var store: Node = host.get("pollen_store_flow")
	var sells: bool = store != null and store.available()
	var modal_ref: Array = []
	var again := func() -> void: open(parent, host, id, back, opener, number, can_leave, shown)
	var spec := {"item": id, "number": number, "cost": cost, "balance": balance, "currency": currency, "opener": opener,
		"buy": func() -> void: _buy(parent, host, id, number, cost, back, modal_ref, again)}
	if sells:
		if can_leave:
			spec["see_bundles"] = func() -> void:
				modal_ref[0].close(false)
				host.open_store("items")
		if not fruit:
			spec["buyer"] = store.purchase
			spec["credited"] = func() -> void:
				if is_instance_valid(modal_ref[0]): modal_ref[0].close(false)
				again.call()
			spec["offer"] = client.store.view(server, owner).get("bundles", {})
		else:
			spec["offer"] = client.fruits.offer(server, owner)
			if can_leave and store.fruit_packs_sell():
				spec["get_fruits"] = func() -> void: host.open_store("fruits")
	var modal: Control = Sheets.short_of(parent, spec)
	modal_ref.append(modal)
	if shown.is_valid() and modal != null: shown.call(modal)
	return modal

## The card's Buy: the card closes, the purchase goes, then `back` puts the player where they were.
static func _buy(parent: Control, host: Node, id: String, number: int, cost: int, back: Callable, modal: Array, again: Callable) -> void:
	var client: RefCounted = host.wardrobe_client()
	if client.busy():
		host._toast(error_line("busy"))
		return
	modal[0].close(false)
	var answer: Dictionary = await client.buy_items(id, number, cost)
	if not is_instance_valid(host): return
	if answer.get("ok", false):
		Soundscape.play_on(host, "ui_bought")
		if back.is_valid(): back.call()
	else:
		host._toast(error_line(str(answer.get("code", ""))))
		# Short after all, or a new price: the card again, with what the server says now.
		if str(answer.get("code", "")) in ["pollen_short", "fruits_short", "pollen_price_changed"] and is_instance_valid(parent): again.call()

## Why a spend was refused, in the Fruit spends' words.
static func error_line(code: String) -> String:
	# The server's platform account rule, in the words online play has for it.
	if code == "platform_required": return RoomsApi.platform_required_line()
	return FruitSpendFlow.error_line(code)
