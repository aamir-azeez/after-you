extends Node
## Display names on screen (services/display_names.gd): the first-run prompt,
## the prompt opened from Friends to change the name, and the Display name
## chip in the Friends header. The server is asked only to save a choice
## (services/display_name_client.gd); everything shown comes from the names
## this phone keeps.
##
## The first-run prompt opens once, the first time the player opens Friends or
## taps Play with your friend after the server shows names, over the screen
## that opened (the action is never held up). It never waits on the network:
## if this phone has not yet heard that names are on, it waits for a later visit.
##
## Main hosts it as a child and it reads Main only through this host contract
## (read at call time): api, _names_scope, saves (reduced motion), _toast,
## soundscape (the pip's grab tick), and the PlatformGames autoload (its state
## read when the prompt opens and followed through its changed signal while the
## prompt is open, since Play Games is checked a few seconds after launch). Every
## card that offers the platform name (the first-run prompt and Change) opens
## through _open, so all of them read the one source: PlatformGames.name_offered,
## ensure_started, account_key and player_name, which signs in on the tap when
## it has to.
## While the shop is on, the prompt shows the name change price from the
## wardrobe and wallet this phone keeps, and a saved change asks wardrobe_flow
## (refresh) to read them again. While the balance is short, the prompt's "Get
## Pollen" opens the Wardrobe's short of Pollen card (presentation/
## wardrobe_sheets.gd, pollen board 6), which buys its bundle in place through
## the Pollen store's purchase engine (pollen_store_flow, when Main has it and bundles sell).
##
## While the server has players pick usernames (services/usernames.gd), the
## same prompt opens in its username mode instead: once a run for a player
## with none (over Home at launch, Friends, or Play with your friend), and from
## the chip's Change. A username is saved online only, with the answer on the
## card (taken, refused, the price); the GET read fills the price and the
## suggested name after the card opens. The Friends page then shows the new
## friend code at once (friends_flow username_changed).
##
## Where the server takes both (DisplayNames.two_names), that card is the names
## page: a display name over the username, saved together. Home offers it once
## to a player still missing one (home_offer).
const LazyScripts = preload("res://services/lazy_scripts.gd")
const DisplayNames = preload("res://services/display_names.gd")
const DisplayNameClient = preload("res://services/display_name_client.gd")
const PROMPT_PATH := "res://presentation/display_name_prompt.gd"
const Chip = preload("res://presentation/display_name_chip.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const PlatformGames = preload("res://services/platform_games/platform_games.gd")
const GamesProvider = preload("res://services/platform_games/games_provider.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const Items = preload("res://services/items.gd")
const ITEM_BUY_PATH := "res://presentation/item_buy.gd"
const PollenWallet = preload("res://services/pollen_wallet.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const WardrobeSheets = preload("res://presentation/wardrobe_sheets.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const Connectivity = preload("res://services/connectivity.gd")
const Usernames = preload("res://services/usernames.gd")

## The player's own name or where it stands changed (chips redraw).
signal changed

var host: Node
var client: RefCounted
var _chips: Array[WeakRef] = []
var _prompt: WeakRef = null
## The name change price the open prompt shows ({} for none), fixed when it opened, so Save records that very price.
var _prompt_price: Dictionary = {}
## The name tag cost the open prompt shows ({} while names do not cost tags).
var _prompt_tag: Dictionary = {}
## The names typed on a card that left to get a name tag ([name, display name]), by player: that way can lead to the
## Store and back with the card gone, so the next card opens with them until one is saved or closed.
var _kept_draft: Dictionary = {}
## The short of Pollen card opened from the prompt, while it is open.
var _short: WeakRef = null
## Tests: a stand-in for the PlatformGames autoload.
var games: Node = null
## Tests: transport(method, path, body) -> response in place of the API's queue.
var username_transport: Callable = Callable()

func _init(main: Node = null) -> void:
	host = main

func _client() -> RefCounted:
	if client == null:
		client = DisplayNameClient.new(host.api, host._names_scope)
		client.settled.connect(_settled)
	return client

## {server, owner} of the signed-in player, or {} (Main's one source).
func scope() -> Dictionary:
	return host._names_scope() if host != null else {}

func enabled() -> bool:
	var current := scope()
	return not current.is_empty() and DisplayNames.shared().enabled(current.server, current.owner)

## The first-run prompt over `parent`, once per player, when names are on and
## the player has not chosen yet. True when it opened.
func maybe_ask(parent: Control, hint_later: bool = false) -> bool:
	# Usernames never open by themselves: only the online gate (require_username) and Settings (edit) show that card.
	if usernames_on(): return false
	if not enabled() or prompt_open() or not is_instance_valid(parent) or not parent.is_inside_tree(): return false
	var current := scope()
	var own: Dictionary = DisplayNames.shared().own(current.server, current.owner)
	if not str(own.choice).is_empty() or own.asked: return false
	DisplayNames.shared().mark_asked(current.server, current.owner)
	_open(parent, false, null, hint_later)
	return true

## The prompt opened to change the name (the Friends chip's Change).
## A name change needs the server: offline it says why and asks the server once.
func edit(parent: Control, opener: Control = null) -> void:
	if not enabled() or prompt_open() or not is_instance_valid(parent): return
	if OfflineHold.refuse(): return
	if usernames_on(): _open_username(parent, true, opener)
	else: _open(parent, true, opener)

# --- Usernames ----------------------------------------------------------------

## Whether the server has this player pick a username (what it last said).
func usernames_on() -> bool:
	var current := scope()
	return not current.is_empty() and DisplayNames.shared().usernames_on(current.server, current.owner)

## Whether that card is the names page (the server takes a display name beside the username).
func two_names() -> bool:
	var current := scope()
	return not current.is_empty() and DisplayNames.shared().two_names(current.server, current.owner)

## The display name this player chose, or "" for none.
func own_name() -> String:
	var current := scope()
	return DisplayNames.shared().own_name(current.server, current.owner) if not current.is_empty() else ""

## Whether this player is still to give one of the two names.
func _names_missing() -> bool:
	return two_names() and (username().is_empty() or own_name().is_empty())

## The names page once for a player still missing a name, only online and only while Home is free for a card
## (Main._home_free_for_card). Main asks every frame, so a busy Home only puts it off.
func home_offer() -> void:
	if str(host.get("mode")) != "home" or prompt_open(): return
	var current := scope()
	if current.is_empty(): return
	var names: RefCounted = DisplayNames.shared()
	if not names.two_names(current.server, current.owner) or names.names_asked(current.server, current.owner): return
	# Nothing to ask: marked too, so Home stops looking.
	if not _names_missing():
		names.mark_names_asked(current.server, current.owner)
		return
	if not host.has_method("_home_free_for_card") or not host._home_free_for_card() or not Connectivity.shared().online(): return
	var parent: Variant = host.get("ui")
	if not parent is Control or not parent.is_inside_tree(): return
	names.mark_names_asked(current.server, current.owner)
	_open_username(parent, false, null, true)

## A level's own way in (presentation/level_account.gd): the names page once over `parent`, for a player still missing a
## name and only online. Returns when it has closed; offline it opens nothing and Home asks another time.
func ask_in_level(parent: Control) -> void:
	if _names_missing() and Connectivity.shared().online(): await _ask_and_wait(parent, true)

## Opens the names card when none is up and waits for it to close. A player who has seen the names page is not
## offered it again on Home.
func _ask_and_wait(parent: Control, hint_later: bool) -> void:
	if prompt_open() or not is_instance_valid(parent) or not parent.is_inside_tree(): return
	var current := scope()
	if two_names(): DisplayNames.shared().mark_names_asked(current.server, current.owner)
	_open_username(parent, false, null, hint_later)
	var modal: Variant = _prompt.get_ref() if _prompt != null else null
	if modal is Control and modal.has_signal("closed"): await modal.closed

## This player's username as the server last confirmed it, or "".
func username() -> String:
	var current := scope()
	return DisplayNames.shared().username(current.server, current.owner) if not current.is_empty() else ""

## The gate before a player's first online play (a queue, a public duel, hosting or joining a friend's room): true
## at once when usernames are off or this player has one. Otherwise the username card opens over `parent`, this
## waits for it to close and says true when a username was saved. Closed without one, a toast says why and it is false.
func require_username(parent: Control) -> bool:
	if not usernames_on() or not username().is_empty(): return true
	await _ask_and_wait(parent, false)
	var named := not username().is_empty()
	if not named and host != null and host.has_method("_toast"): host._toast(PlayerCopy.USERNAME_NEEDED)
	return named

func _open_username(parent: Control, editing: bool, opener: Control, hint_later: bool = false) -> void:
	_prompt_price = {}
	var current := scope()
	_prompt_tag = _tag_for(current, -1 if not username().is_empty() else 0)
	var context := {
		"username": true,
		"two_names": two_names(),
		"edit": editing,
		"own": _own_username(),
		"alias": _own_alias(),
		"save": _save_username,
		"reduced_motion": bool(host.saves.data.settings.get("reduced_motion", false)) if host.saves != null else false,
		"haptic": func() -> void: if is_instance_valid(host.get("soundscape")): host.soundscape.tap_haptic(),
		"dismissed": func() -> void:
			_kept_draft.erase(str(current.get("owner", "")))
			if hint_later and host.has_method("_toast"): host._toast(PlayerCopy.USERNAME_LATER_HINT),
		"price": {},
		"get_pollen": func(link: Control) -> void: _open_short(parent, link),
		"draft": _kept_draft.get(str(current.get("owner", "")), []),
		"get_tag": func(names: Array) -> void: _get_tag(parent, names, func() -> void: _open_username(parent, editing, null)),
	}
	if not _prompt_tag.is_empty(): context["tag"] = _prompt_tag
	var modal: Control = LazyScripts.fetch(PROMPT_PATH).open(parent, context, opener)
	_prompt = weakref(modal)
	_read_username(modal, editing)

## The own username as the prompt prices it: a change of capitals alone is no change.
func _own_username() -> Dictionary:
	return {"choice": "typed", "name": username(), "fold": true, "display": own_name()}

## The player's short name from the friends page ("" for none), which they may take as a username.
func _own_alias() -> String:
	var friends: Variant = host._friends_client(false) if host != null and host.has_method("_friends_client") else null
	return str(friends.friend_alias()) if friends is Object and friends.has_method("friend_alias") else ""

## GET /v1/profile/username once the card is open: the username the server
## holds, the change price while the shop is on, and a suggested name. A card
## that opened by itself closes when the player turns out to have one already
## (a phone that never heard it, such as a new install).
func _read_username(modal: Control, editing: bool) -> void:
	var current := scope()
	var response: Dictionary = await _username_request(HTTPClient.METHOD_GET, {})
	var data: Variant = response.get("data")
	if scope() != current: return
	if not response.get("ok", false) or not data is Dictionary:
		# The card stays open and says why the held name and price did not load.
		var failed: Node = modal.find_child("DisplayNamePrompt", true, false) if is_instance_valid(modal) and not modal.is_queued_for_deletion() else null
		if failed != null and failed.has_method("settle"): failed.settle()
		if failed != null and failed.has_method("say"): failed.say(RoomsApi.result_line(response, HTTPClient.METHOD_GET, Usernames.PATH) if not response.is_empty() else PlayerCopy.ERR_UNREACHED)
		return
	var held: Variant = data.get("username")
	if held is String and Usernames.valid_own(held): _keep_username(current, held)
	var shown: Variant = data.get("display_name")
	if two_names() and shown is String: _keep_name(current, shown)
	var prompt: Node = modal.find_child("DisplayNamePrompt", true, false) if is_instance_valid(modal) and not modal.is_queued_for_deletion() else null
	if prompt == null: return
	if held is String and not editing and not prompt.busy() and not _names_missing():
		prompt.close_quietly()
		return
	var tag_cost: Variant = data.get("name_tag_cost")
	# The server sends it only while names cost tags, which may be news here: the wallet may not be read yet.
	if tag_cost is int or tag_cost is float:
		_prompt_tag = {"have": int(data.get("name_tags", 0)), "cost": int(tag_cost), "name_cost": int(data.get("display_name_tag_cost", 0))}
		prompt.set_tag(_prompt_tag)
	var priced: Variant = data.get("pollen_price") if _prompt_tag.is_empty() else null
	var wallet: Dictionary = PollenWallet.shared().wallet(str(current.server), str(current.owner))
	if (priced is int or priced is float) and not wallet.is_empty():
		_prompt_price = {"price": int(priced), "balance": int(wallet.balance), "shown": PollenSurfaces.shared().shop_visible(),
			"next": int(data.get("pollen_price_next", -1)), "name_price": int(data.get("name_price", 0)), "name_next": int(data.get("name_price_next", -1)), "offer": Wardrobe.shared().view(str(current.server), str(current.owner)).get("bundles", {})}
		prompt.set_price(_prompt_price)
	prompt.set_held(held if held is String and Usernames.valid_own(held) else "", shown if shown is String and DisplayNames.valid_own(shown) else "")
	var suggestion: Variant = data.get("suggestion")
	prompt.set_suggestion(suggestion if suggestion is String and Usernames.problem(suggestion, _own_alias()).is_empty() else "")

## The prompt's Save in username mode: PUT /v1/profile/username, waiting for
## the answer, which the card shows when it is a no.
func _save_username(_choice: String, name: String, display: String = "") -> Dictionary:
	var current := scope()
	if current.is_empty(): return {"closed": true}
	var body := {"schema_version": 1, "username": name}
	if not display.is_empty(): body["display_name"] = display
	# While the shop is on, the price shown beside Save goes too, so the server never charges one the player did not see.
	# With name tags, the count shown beside Save goes instead (0 when none was shown).
	var prompts: GDScript = LazyScripts.fetch(PROMPT_PATH)
	if not _prompt_tag.is_empty():
		var tagged: Array = prompts.names_priced(_prompt_tag, _own_username(), name, display)
		body["name_tags"] = _tags_shown(tagged[0], tagged[1], "typed", tagged[2])
	elif Wardrobe.shared().shop(str(current.server), str(current.owner)):
		var priced: Array = prompts.names_priced(_prompt_price, _own_username(), name, display)
		body["pollen_price"] = prompts.choice_cost(priced[0], priced[1], "typed", priced[2])
	var response: Dictionary = await _username_request(HTTPClient.METHOD_PUT, body)
	if scope() != current: return {"closed": true}
	var data: Variant = response.get("data")
	if response.get("ok", false) and data is Dictionary and Usernames.valid_own(data.get("username")):
		_kept_draft.erase(str(current.owner))
		_keep_username(current, str(data.username))
		if data.get("display_name") is String: _keep_name(current, data.display_name)
		_refresh_wardrobe(true)
		return {"closed": true}
	var code := str(response.get("code", ""))
	var refused := code
	# A code with no line of its own here (a wait, a busy tap, usernames off, an outage) says its reason
	# in the shared server-code words, the wait included (RoomsApi.error_message).
	var said := ""
	var about_name := not display.is_empty() and code.contains("display_name")
	if code == "items_short":
		said = str(PlayerCopy.FRUIT_SPEND_ERRORS[code])
		code = "network"
	elif about_name and code == "display_name_locked": said = str(PlayerCopy.USERNAME_ERRORS.username_locked)
	elif about_name and code != "display_name_limited": pass
	elif not PlayerCopy.USERNAME_ERRORS.has(code) or code == "username_limited":
		said = RoomsApi.error_message(code, HTTPClient.METHOD_PUT, Usernames.PATH, int(response.get("status", 0)), int(response.get("retry_after_ms", 0)))
		# The names page keeps the display name's own code, which says which field the line is under.
		if not about_name: code = "network"
	_refresh_wardrobe(refused in ["pollen_short", "name_change_price", "items_short"])
	# The price shown was out of date (or never read): the open card reads it again.
	var open: Variant = _prompt.get_ref() if _prompt != null else null
	if refused in ["name_change_price", "items_short"] and open is Control and is_instance_valid(open): _read_username(open, true)
	var refusal := {"closed": false, "code": refusal_code(code)}
	if not said.is_empty(): refusal["text"] = said
	return refusal

## A username the server confirmed: kept, the chips redraw and Friends shows the new code.
func _keep_username(current: Dictionary, name: String) -> void:
	if DisplayNames.shared().username(current.server, current.owner) == name: return
	DisplayNames.shared().set_username(current.server, current.owner, name)
	_refresh_chips()
	var friends: Variant = host.get("friends_flow") if host != null else null
	if friends is Object and is_instance_valid(friends) and friends.has_method("username_changed"): friends.username_changed(name)

## A display name the server holds beside the username: kept, and the chips redraw.
func _keep_name(current: Dictionary, name: String) -> void:
	if own_name() == name: return
	DisplayNames.shared().confirm_name(current.server, current.owner, name)
	_refresh_chips()

func _refresh_wardrobe(read: bool) -> void:
	var wardrobe: Variant = host.get("wardrobe_flow") if host != null else null
	if read and wardrobe is Object and is_instance_valid(wardrobe) and wardrobe.has_method("refresh"): wardrobe.refresh()

func _username_request(method: int, body: Dictionary) -> Dictionary:
	if username_transport.is_valid(): return await username_transport.call(method, Usernames.PATH, body)
	if host == null or not is_instance_valid(host.get("api")): return {"ok": false, "code": "network"}
	return await host.api.request_json(method, Usernames.PATH, body)

func prompt_open() -> bool:
	return _prompt != null and _prompt.get_ref() != null

## hint_later: closing it with nothing saved says where to find it (when it
## opened somewhere other than Friends, whose header shows the name).
func _open(parent: Control, editing: bool, opener: Control, hint_later: bool = false) -> void:
	var current := scope()
	var items: RefCounted = Items.shared()
	if not items.changed.is_connected(_items_changed): items.changed.connect(_items_changed)
	_prompt_tag = _tag_for(current)
	var names: RefCounted = DisplayNames.shared()
	var platform := _games()
	var context := {
		"edit": editing,
		"own": names.own(current.server, current.owner),
		"anonymous": DisplayNames.anonymous_name(current.owner),
		"platform": _platform_label,
		"platform_changed": Signal(platform, &"changed") if platform != null and platform.has_signal(&"changed") else Signal(),
		"platform_account": _platform_account,
		"read_platform": _read_platform,
		"save": _save,
		"reduced_motion": bool(host.saves.data.settings.get("reduced_motion", false)) if host.saves != null else false,
		"haptic": func() -> void: if is_instance_valid(host.get("soundscape")): host.soundscape.tap_haptic(),
		"dismissed": func() -> void:
			_kept_draft.erase(str(current.get("owner", "")))
			if hint_later and host.has_method("_toast"): host._toast(PlayerCopy.DISPLAY_NAME_LATER_HINT),
		"price": {} if not _prompt_tag.is_empty() else _price_for_prompt(current),
		"get_pollen": func(link: Control) -> void: _open_short(parent, link),
		"draft": _kept_draft.get(str(current.get("owner", "")), []),
		"get_tag": func(names: Array) -> void: _get_tag(parent, names, func() -> void: _open(parent, editing, null)),
	}
	if not _prompt_tag.is_empty(): context["tag"] = _prompt_tag
	var modal: Control = LazyScripts.fetch(PROMPT_PATH).open(parent, context, opener)
	_prompt = weakref(modal)
	# An offer this session never learned (a launch read that failed) is read again; the card follows it.
	if platform != null: platform.ensure_started()
	# Flush a send that waited from an earlier visit.
	_client().flush()

## {have, cost, name_cost} while a rename costs a name tag (services/items.gd), {} while it does not; `cost` under 0
## takes the server's word for the next display name, which `name_cost` always is.
static func _tag_for(current: Dictionary, cost: int = -1) -> Dictionary:
	var items: RefCounted = Items.shared()
	if current.is_empty() or not items.enabled(str(current.server), str(current.owner)): return {}
	var name_cost: int = items.name_tag_cost(str(current.server), str(current.owner))
	return {"have": items.count(str(current.server), str(current.owner), Items.NAME_TAG), "cost": name_cost if cost < 0 else mini(cost, 1), "name_cost": name_cost}

## The name tags the open card showed beside Save for this choice (0 when it took none).
func _tags_shown(tag: Dictionary, own: Dictionary, choice: String, name: String) -> int:
	return int(tag.get("have", 0)) if LazyScripts.fetch(PROMPT_PATH).choice_tags(tag, own, choice, name) > 0 else 0

## The name tags held or the cost changed (a wallet read, a spend): an open display name card follows. The username
## card takes both from its own read.
func _items_changed(server: String, owner: String) -> void:
	var current := scope()
	if current.is_empty() or str(current.server) != server or str(current.owner) != owner or usernames_on(): return
	var modal: Variant = _prompt.get_ref() if _prompt != null else null
	if not modal is Control or (modal as Control).is_queued_for_deletion(): return
	var prompt: Node = (modal as Control).find_child("DisplayNamePrompt", true, false)
	var tag := _tag_for(current)
	if prompt == null or tag.is_empty(): return
	_prompt_tag = tag
	prompt.set_tag(tag)

## Save with no name tag left: the buy card, and once one is bought the name card again with what was typed.
func _get_tag(parent: Control, names: Array, back: Callable) -> void:
	_kept_draft[str(scope().get("owner", ""))] = names
	if is_instance_valid(parent): LazyScripts.fetch(ITEM_BUY_PATH).open(parent, host, Items.NAME_TAG, back)

## What the next name change costs and the balance it comes from, as the prompt
## shows them ({} while the shop is off or this phone has not heard the price).
## `shown` is false on a build that shows no price (services/pollen_surfaces.gd);
## `offer` is the wardrobe's bundles part, for the short card's suggested bundle.
static func name_price(current: Dictionary) -> Dictionary:
	if current.is_empty(): return {}
	var price: int = Wardrobe.shared().name_price(str(current.server), str(current.owner))
	var wallet: Dictionary = PollenWallet.shared().wallet(str(current.server), str(current.owner))
	return {} if price < 0 or wallet.is_empty() else {"price": price, "balance": int(wallet.balance), "shown": PollenSurfaces.shared().shop_visible(),
		"next": Wardrobe.shared().name_price_next(str(current.server), str(current.owner)), "offer": Wardrobe.shared().view(str(current.server), str(current.owner)).get("bundles", {})}

func _price_for_prompt(current: Dictionary) -> Dictionary:
	_prompt_price = name_price(current)
	return _prompt_price

## The short of Pollen card for the change the open prompt prices (board 5b's
## card). Only while the Pollen store can open, it suggests the smallest bundle
## that covers the change and buys it in place (presentation/short_card_buy.gd)
## through the store's purchase engine; once that Pollen arrives the card
## closes and the prompt shows the new balance, so Save is still the tap that spends.
func _open_short(parent: Control, opener: Control) -> void:
	var open: Variant = _short.get_ref() if _short != null else null
	if (open is Node and is_instance_valid(open) and not open.is_queued_for_deletion()) or _prompt_price.is_empty() or not bool(_prompt_price.get("shown", false)) or not is_instance_valid(parent): return
	var store: Variant = host.get("pollen_store_flow") if host != null else null
	var buyer: Node = store.get("purchase") if store is Object and is_instance_valid(store) and store.available() else null
	var card: Control = WardrobeSheets.short(parent, PlayerCopy.DISPLAY_NAME_SHORT_ITEM, "", int(_prompt_price.price), int(_prompt_price.balance), buyer, _after_bundle, opener, false, _prompt_price.get("offer", {}))
	# The prompt's name tag draws one step up (over its pip); the card goes over the whole prompt.
	card.z_index = 1
	_short = weakref(card)

## A bundle bought on the short card arrived: the card closes and the open
## prompt shows its price and balance again from what this phone now keeps.
func _after_bundle() -> void:
	var open: Variant = _short.get_ref() if _short != null else null
	if open is Control and is_instance_valid(open) and open.has_method("close"): open.close(false)
	_short = null
	var modal: Variant = _prompt.get_ref() if _prompt != null else null
	if not modal is Control or not is_instance_valid(modal) or (modal as Control).is_queued_for_deletion(): return
	var price := name_price(scope())
	var prompt: Node = (modal as Control).find_child("DisplayNamePrompt", true, false)
	# A price this phone cannot say now leaves the prompt's own, which the server checks on Save.
	if prompt == null or price.is_empty(): return
	_prompt_price = price
	prompt.set_price(price)

## The Friends header's Display name chip, or null while names are off.
func chip() -> Control:
	if not enabled(): return null
	var made: Control = Chip.new(bool(host.saves.data.settings.get("reduced_motion", false)) if host.saves != null else false)
	made.change_requested.connect(func(source: Control) -> void: edit(_chip_parent(made), source))
	# Change is greyed while offline (presentation/offline_hold.gd).
	if made.get("change_button") is BaseButton: OfflineHold.hold(made.change_button)
	_chips.append(weakref(made))
	_show_chip(made)
	return made

## The page root a chip sits in, so the prompt covers the whole screen.
static func _chip_parent(chip_node: Control) -> Control:
	var node: Node = chip_node
	while node.get_parent() != null and node.get_parent() is Control: node = node.get_parent()
	return node as Control

func _show_chip(made: Control) -> void:
	var current := scope()
	if current.is_empty() or not is_instance_valid(made): return
	var names: RefCounted = DisplayNames.shared()
	# Where the two are apart the chip shows the display name; the username is the friend code beside it.
	var held: String = "" if names.shows_own_name(current.server, current.owner) else names.username(current.server, current.owner)
	if not held.is_empty(): made.show_name(held, names.own(current.server, current.owner), true)
	else: made.show_name(names.own_shown(current.server, current.owner), names.own(current.server, current.owner))

func _refresh_chips() -> void:
	var kept: Array[WeakRef] = []
	for ref: WeakRef in _chips:
		var made: Control = ref.get_ref()
		if made == null: continue
		_show_chip(made)
		kept.append(ref)
	_chips = kept
	changed.emit()

## The platform row's label while Play Games or Game Center can give the name
## (offered, and signed in or able to sign in on the tap), else "".
func _platform_label() -> String:
	var platform := _games()
	if platform == null or not platform.name_offered(): return ""
	return PlayerCopy.DISPLAY_NAME_GAME_CENTER if platform.kind() == GamesProvider.GAME_CENTER else PlayerCopy.DISPLAY_NAME_PLAY_GAMES

## The signed-in platform account ("" for none), so the card drops a name read from another one.
func _platform_account() -> String:
	var platform := _games()
	return platform.account_key() if platform != null else ""

## The gamer name; the service signs in first when the quiet check did not.
func _read_platform() -> Dictionary:
	var platform := _games()
	if platform == null: return {"ok": false, "code": "unavailable"}
	# The sign-in sheet shows only while the card that asked is still open (not a later one).
	var asked := _prompt
	return await platform.player_name(func() -> bool: return _prompt == asked and asked != null and asked.get_ref() != null)

## The PlatformGames service, or null (no autoload, or this node is out of the tree).
func _games() -> Node:
	if is_instance_valid(games): return games
	return PlatformGames.shared(get_tree()) if is_inside_tree() else null

## The prompt's Save: kept on this phone at once, then sent, waiting a moment
## for the answer so a refusal shows on the card. A send that takes longer goes
## on in the background and the card closes.
func _save(choice: String, name: String) -> Dictionary:
	var current := scope()
	if current.is_empty(): return {"closed": true}
	var own: Dictionary = DisplayNames.shared().own(current.server, current.owner)
	var shown: int = LazyScripts.fetch(PROMPT_PATH).choice_cost(_prompt_price, own, choice, name)
	if DisplayNames.shared().choose(current.server, current.owner, choice, name).is_empty():
		var wrong := DisplayNames.problem(name) if choice != "anonymous" else ""
		return {"closed": false, "code": wrong if not wrong.is_empty() else "characters"}
	var revision := int(DisplayNames.shared().own(current.server, current.owner).revision)
	_client().note_shown_price(revision, shown)
	_client().note_shown_tags(revision, _tags_shown(_prompt_tag, own, choice, name))
	_refresh_chips()
	var answer: Dictionary = await _client().send(DisplayNameClient.SAVE_WAIT_MS)
	_refresh_chips()
	if answer.get("done", false) and not answer.get("ok", false):
		var refusal := {"closed": false, "code": refusal_code(str(answer.get("code", "")))}
		if PlayerCopy.FRUIT_SPEND_ERRORS.has(refusal.code): answer["text"] = PlayerCopy.FRUIT_SPEND_ERRORS[refusal.code]
		if not str(answer.get("text", "")).is_empty(): refusal["text"] = answer.text
		return refusal
	# A typed or platform name needs the server's word check, so it is not kept without an answer: a send that
	# failed (offline, or the server's word list not loaded) says why on the card and the name is not saved.
	if not answer.get("done", false) and choice != "anonymous" and not _client().sending() and not _client().scope().is_empty():
		DisplayNames.shared().settle(current.server, current.owner, int(DisplayNames.shared().own(current.server, current.owner).revision), {"ok": false, "code": "name_needs_server"})
		_refresh_chips()
		return {"closed": false, "code": "name_needs_server"}
	_kept_draft.erase(str(current.owner))
	# Kept on this phone after a send that did not go through: say the friends will see it later.
	# A send still out (a slow server) says nothing here; a refusal that comes later is said by _settled.
	if not answer.get("done", false) and not _client().sending() and not _client().scope().is_empty() and host != null and host.has_method("_toast"): host._toast(PlayerCopy.DISPLAY_NAME_SAVED_OFFLINE)
	return {"closed": true}

## The server's code as the player hears it: a price refusal on a build that
## shows no price (services/pollen_surfaces.gd) names no price.
static func refusal_code(code: String) -> String:
	return "name_price_hidden" if code in ["pollen_short", "name_change_price"] and not PollenSurfaces.shared().shop_visible() else code

## A send that came back after its card closed: a refusal is said once.
func _settled(answer: Dictionary) -> void:
	_refresh_chips()
	# A saved change may have spent Pollen or used the free change, and a price refusal means
	# the price shown was out of date: read the wardrobe again.
	var wardrobe: Variant = host.get("wardrobe_flow") if host != null else null
	if (answer.get("ok", false) or str(answer.get("code", "")) in ["pollen_short", "name_change_price", "items_short"]) and wardrobe is Object and is_instance_valid(wardrobe) and wardrobe.has_method("refresh"): wardrobe.refresh()
	if answer.get("ok", false) or prompt_open(): return
	var code := refusal_code(str(answer.get("code", "")))
	var line := str(answer.get("text", "")) if not str(answer.get("text", "")).is_empty() else str(PlayerCopy.DISPLAY_NAME_ERRORS.get(code, PlayerCopy.FRUIT_SPEND_ERRORS.get(code, "")))
	if not line.is_empty() and host.has_method("_news"): host._news(line)

## Sends a choice still waiting (after a friends read).
func flush() -> void:
	if not scope().is_empty(): _client().flush()
	_refresh_chips()
