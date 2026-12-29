extends Node
## The Wardrobe (POLLEN-RULES.md "The shop", boards 5b and 10): the page, its
## confirm and short-of-Pollen cards, buying and wearing. The server decides
## what is sold and holds what is owned and worn (services/wardrobe_client.gd);
## this flow only shows the last confirmed answer and sends what the player asks.
##
## Main hosts it as a child and reads Main only through this host contract
## (read at call time, so Main or a test can swap a service):
## - services: api, _names_scope, saves (reduced motion)
## - screen: mode, overlay (the page's parent), ui (the cards' parent),
##   _clear_overlay, _toast, and _mark_screen_back when Main has it (Android Back)
## - soundscape when Main has it (play_fixed_cue): worn, taken off and bought,
##   and a picked Bell sound item's own sound.
##   wear_item() stays quiet: its caller (a room's Wear it) sounds it on its own.
## - pollen_store_flow when Main has it: its `purchase` engine, through which
##   the short card buys the bundle it suggests.
## It asks Main to leave through back_requested. Settings opens it with
## show_wardrobe() when available(), and the display name flow calls refresh()
## after a saved change.
##
## What the build shows comes from services/pollen_surfaces.gd, and what the
## server has on from its capabilities (services/wardrobe.gd): the Wardrobe
## needs POLLEN_WARDROBE, the shop POLLEN_SHOP too. Without the shop (a build
## that sells nothing, as iOS without a store, or a server with the shop off)
## the Wardrobe only wears what the player owns, earned items and item bloom
## drops, with the balance: no shelf of the week, no price and no Buy. Its All
## items tab shows only while an earned item the player does not own is
## offered, and it opens on Owned once the player owns something.
## Until the player picks a tab, the page opens on All items with the shop,
## and on any build while the player owns nothing yet (owner, 2026-11-03), so
## an empty Owned is never the first thing shown; Owned stays one tap away
## (_start_tab, read on every draw until the player touches the page, so an
## answer that comes after opening, such as the first read or the shop's
## switch, still decides it; _keep_tab).
## Earned items (catalogue tier "earned") show in All items once the server
## offers them, owned or not, so players know they exist: never sold, never on
## the shelf, never counted as something to buy (Get more, the short card).
## Picking one the player does not own puts it on the big pip and says how it
## is earned (services/cosmetic_catalog.gd earn).
## While bundles sell too (the server's POLLEN_BUNDLES and a build that sells
## them, services/pollen_surfaces.gd bundles_visible), the balance chip's + asks
## the host to open the Pollen store (store_requested), and the short card
## buys the bundle it suggests in place, at the store's price: once that Pollen
## arrives the item's confirm card opens on the new balance, so the item still
## takes its own Buy tap.
## The chip's balance asks for the Pollen page (pollen_requested), and its
## Fruit half, while Fruits show, the Fruits page (fruits_requested).
## Hooks for later phases: reaction packs (owned `packs`, the server's
## `offered_packs`) and sets (`sets`) are kept by services/wardrobe.gd and
## priced by the server. The page lists items only: the Faces tab is still to
## build (its hooks are services/face_packs.gd faces_tab_visible and pack_rows),
## and no set exists yet.
##
## Faces (faces board 4): the resting faces list under the Face chip like any
## item, with Classic first (CLASSIC: the face every pip has, worn by wearing
## no resting face). While the server keeps reaction slots (services/
## reaction_slots.gd kept) the chips end with Reactions: the slot row and every
## face (presentation/wardrobe_reactions.gd). Picking a face shows it on the
## big pip; an owned one goes in a slot with Put in a slot, then a tap on a
## place (a swap when it sat in another); a locked place picks the next
## reaction slot to buy. A change is kept at once as the pending look (it
## survives the app closing) and sent once, when the Wardrobe closes
## (_save_slots), or by the next sync after that.
##
## Offline (services/connectivity.gd) the Wardrobe still opens once this
## player has a wardrobe saved from an earlier read: what they own, what they
## wear and the catalogue as last saved. Wear and Take off work at once
## (services/wardrobe_client.gd sync sends them when the app is next online;
## friends see the new look after that). Buying needs the server: All items
## stays browsable with its last prices, and Buy greys with a line saying so.
## A player with nothing saved sees no Wardrobe offline (available).
##
## The Orchard (Fruits boards 4a and 4b): while Fruits show
## (services/pollen_surfaces.gd fruits_visible) the slot chips end with an
## Orchard chip, the "orchard" tab, which turns the right panel into the plum
## Orchard (presentation/wardrobe_orchard.gd): the Orchard items the server
## sells for Fruits, the sprigs, and each Orchard set at its price
## (services/wardrobe.gd set_cost). Every price goes through services/wardrobe.gd
## sale, so a list, card, confirm or spend is only ever in the currency the item
## is charged in: All items and the shelf of the week are Pollen only, an Orchard
## item shows only in the Orchard (and in Owned once owned), and only while the
## server's offered list and fruit_prices hold it. A Fruit purchase reads the
## Fruit balance (services/fruit_wallet.gd), is blocked while it is below 0,
## and opens the same confirm and short cards in Fruits (wardrobe_sheets.gd);
## the short card's Get Fruits shows only while Fruit packs sell
## (fruit_packs_visible) and asks for the store (fruits_store_requested).
## show_orchard() opens the Wardrobe on the Orchard (the Fruits page's "Open the Orchard").
##
## Records (services/records.gd, content/cosmetics/records.gd): the Records chip
## sells music for Fruits like the Orchard's items (the same sale and Fruits gate),
## but lists on All items and Owned, never in the Orchard. Tapping a record's card
## plays it over the current music (the Soundscape's play_preview, before buying
## too) with a little record player beside the pip; the main button is Stop while
## it plays. An owned record is chosen or put away through the usual equip, and the
## Home and Menus switches (kept in the settings save) say where it plays. The
## preview stops with Stop, a change of chip or tab, or the page going.
##
## The main button goes through a BusyTapGate (presentation/busy_tap_gate.gd):
## a tap while the wardrobe is still being read waits for that read instead of
## being dropped, so the first tap always registers.
## Back goes through Main's back history (menu_opened, when Main has it:
## presentation/menu_back.gd), told which screen the Wardrobe opened over.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Wardrobe = preload("res://services/wardrobe.gd")
const WardrobeClient = preload("res://services/wardrobe_client.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
## Its confirmations sound on the host's soundscape (play_on).
const Soundscape = preload("res://services/soundscape.gd")
const Outfit = preload("res://services/outfit.gd")
const OwnLook = preload("res://services/own_look.gd")
const Records = preload("res://services/records.gd")
const FileDownloads = preload("res://services/file_downloads.gd")
const DownloadToast = preload("res://presentation/download_toast.gd")
const WearFit = preload("res://presentation/kit/wear_fit.gd")
const FeaturedShelf = preload("res://services/featured_shelf.gd")
const ChapterRegistry = preload("res://services/chapter_registry.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PAGE_PATH := "res://presentation/wardrobe_page.gd"
const Sheets = preload("res://presentation/wardrobe_sheets.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const BusyTapGate = preload("res://presentation/busy_tap_gate.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const PollenChip = preload("res://presentation/kit/pollen_chip.gd")
const ReactionSlots = preload("res://services/reaction_slots.gd")
const ReactionCatalog = preload("res://services/reaction_catalog.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const FirstWardrobe = preload("res://services/first_wardrobe.gd")
const Personality = preload("res://services/personality.gd")
const Feelings = preload("res://presentation/feelings.gd")

const MODE_WARDROBE := "wardrobe"
## Its name in Main's back history (presentation/menu_back.gd).
const MENU_SCREEN := "wardrobe"
## The Face chip's Classic card: no resting face worn.
const CLASSIC := "rest_classic"
## The chip of the reaction slots and faces.
const REACTIONS := "reactions"
const FRUITS := "fruits"
const POLLEN := "pollen"

signal back_requested
## The balance chip's +: open the Pollen store.
signal store_requested
## The balance chip's balance: open the Pollen page.
signal pollen_requested
## The balance chip's Fruit half: open the Fruits page.
signal fruits_requested
## The Fruit short card's Get Fruits: open the store on its Fruit packs (only while they sell).
signal fruits_store_requested
## The tabs beside the shop's two (All items, Owned): a slot chip leaves any of them.
const SIDE_TABS := ["orchard", "abilities", "talk"]

var host: Node
var client: RefCounted
## What this build shows (services/pollen_surfaces.gd); tests set their own.
var surfaces: RefCounted
var _page: Control
var _sheet: WeakRef = null
## The tab the player picked ("all", "owned" or "orchard"); empty until they pick one (_start_tab decides it).
var _tab := ""
## The tab a slot chip goes back to from the Orchard.
var _shop_tab := ""
## "orchard" while the player left the Orchard for the store's Fruit packs (Get Fruits): reopen() comes back to it.
var _reopen_tab := ""
## The item picked when the player left for Get Fruits, picked again by reopen().
var _reopen_pick := ""
var _selected := ""
var _kind := ""
## A face is being put in a slot: the next place tapped takes it.
var _swapping := false
var _view_mode := "you"
var _gate: BusyTapGate
var _status := ""
## A look whose send got no answer while online goes again after these
## (RefreshSchedule's failure pace); tests set shorter ones.
var sync_retry_ms: Array = preload("res://services/refresh_schedule.gd").FAILURE_DELAYS_MS
## Sends of a pending look that got no answer while online, in a row (sync_retry_ms).
var _sync_misses := 0
var _retry := false
## Tests: the week the shelf shows (-1: this week on the phone's clock).
var week := -1

func _init(main: Node = null) -> void:
	host = main

func _client() -> RefCounted:
	# Main's one client, shared with the Fruit spends so one request at a time holds across them.
	if client == null: client = host.wardrobe_client() if host.has_method("wardrobe_client") else WardrobeClient.new(host.api, host._names_scope)
	if not client.changed.is_connected(_redraw): client.changed.connect(_redraw)
	# The server's featured item comes with the capabilities read, which can land while the page is open.
	if client.store != null and client.store.has_signal("featured_changed") and not client.store.featured_changed.is_connected(_redraw): client.store.featured_changed.connect(_redraw)
	# The Orchard and the chip's Fruit half follow the Fruits its client keeps (a pack bought, Fruits turned into Pollen).
	if client.fruits != null and not client.fruits.changed.is_connected(_fruits_changed): client.fruits.changed.connect(_fruits_changed)
	# The Abilities tab follows what its client keeps (a level bought, XP, the one worn).
	if client.abilities != null and not client.abilities.changed.is_connected(_fruits_changed): client.abilities.changed.connect(_fruits_changed)
	return client

func _surfaces() -> RefCounted:
	if surfaces == null: surfaces = PollenSurfaces.shared()
	return surfaces

## Whether Settings and Home may offer the Wardrobe: the server has the
## wardrobe on for this player and the build shows the Wardrobe; offline, only
## while a wardrobe from an earlier read is saved (there is something to show).
func available() -> bool:
	if host == null or not _surfaces().wardrobe_visible(): return false
	if _client().scope().is_empty(): return false
	return _client().online() or not _view().is_empty()

## Whether this build shows the Wardrobe at all (Home offers it before the server's first answer).
func build_shows() -> bool:
	return _surfaces().wardrobe_visible()

func is_open() -> bool:
	return is_instance_valid(_page) and _page.is_inside_tree() and not _page.is_queued_for_deletion()

## Opens the Wardrobe over the screen `from` ("settings", "home", or where
## show_orchard was asked from; "" when Back comes to it).
func show_wardrobe(from: String = "settings") -> void:
	if not available(): return
	host.mode = MODE_WARDROBE
	host._clear_overlay()
	var reduced: bool = bool(host.saves.data.settings.get("reduced_motion", false)) if host.get("saves") != null else false
	_page = LazyScripts.fetch(PAGE_PATH).new(reduced, _soundscape())
	_page.back_pressed.connect(func() -> void: back_requested.emit())
	_page.tab_chosen.connect(set_tab)
	_page.kind_chosen.connect(set_kind)
	_page.view_chosen.connect(set_view)
	_page.item_chosen.connect(select)
	_page.more_chosen.connect(show_more)
	_page.action_pressed.connect(tap_action)
	_page.slot_chosen.connect(choose_slot)
	_page.ability_buy.connect(func(id: String) -> void: await ability_step(id, false))
	_page.ability_upgrade.connect(func(id: String) -> void: await ability_step(id, true))
	_page.ability_wear.connect(wear_ability)
	_page.ability_pick.connect(select)
	_page.talk_picked.connect(pick_talk)
	# However the page goes (Back, the store, a mode change), changed slots go once.
	_page.tree_exiting.connect(_save_slots)
	# A record being tried goes quiet with the page.
	_page.tree_exiting.connect(_page_leaving)
	_page.record_switch_chosen.connect(set_record_switch)
	_page.record_play_pressed.connect(toggle_record)
	# "Download music": the same ask as a tap on the record, without playing it when it lands.
	_page.record_ask = _say_record_missing.bind(false)
	_page.retry_pressed.connect(refresh)
	_page.plus_pressed.connect(func() -> void: if bundles(): store_requested.emit())
	_page.pollen_pressed.connect(func() -> void: pollen_requested.emit())
	_page.fruits_pressed.connect(func() -> void: fruits_requested.emit())
	host.overlay.add_child(_page)
	# Behind its shade Main draws a still of the world, not the world (_service_world_cover).
	if "overlay_shade" in host: host.overlay_shade = _page.shade
	_gate = BusyTapGate.new(_page)
	if host.has_method("_mark_screen_back"): host._mark_screen_back(_page.back_button)
	if host.has_method("menu_opened"): host.menu_opened(MENU_SCREEN, from, _page.back_button)
	_tab = ""
	_shop_tab = ""
	_reopen_tab = ""
	_selected = ""
	_kind = ""
	_swapping = false
	_view_mode = "you"
	_stop_preview()
	var sound := _soundscape()
	if sound != null and sound.has_signal("preview_changed") and not sound.preview_changed.is_connected(_redraw): sound.preview_changed.connect(_redraw)
	_status = PlayerCopy.WARDROBE_LOADING if _view().is_empty() else ""
	_retry = false
	_redraw()
	# Offline the saved wardrobe shows as it is; the read comes once the phone is back online (connectivity_changed).
	if _client().online(): refresh()

## The one way in to the Orchard (the Fruits page's "Open the Orchard"): the
## Wardrobe opened on its Orchard tab over the screen `from` (Main's back
## history). While Fruits do not show it opens as show_wardrobe does, and the Orchard
## shows once the server says Fruits are on (its first read).
func show_orchard(from: String = "fruits") -> void:
	show_wardrobe(from)
	if not is_open(): return
	_tab = "orchard"
	_redraw()

## Opens the Wardrobe again (Back from the store it opened, or the store's
## receipt, `from` "store"): on the Orchard when the player left it for Get Fruits.
func reopen(from: String = "") -> void:
	var tab := _reopen_tab
	var pick := _reopen_pick
	_reopen_pick = ""
	if tab != "orchard":
		show_wardrobe(from)
		return
	show_orchard(from)
	if is_open() and not pick.is_empty(): select(pick)

## The phone went offline or came back (Main follows services/connectivity.gd):
## a look put on offline is sent, and an open page reads again and redraws (Buy).
func connectivity_changed(online: bool) -> void:
	if host == null or _client().scope().is_empty(): return
	# A card left open (confirm, short of Pollen) would buy offline: it closes.
	if not online: _close_sheet()
	_redraw()
	if not online: return
	_sync_misses = 0
	await sync_pending()
	if is_open(): refresh()

## Sends a look put on and not confirmed yet (Main, after a Pollen flush and
## once the identity is read). Nothing while there is none.
func sync_pending() -> void:
	if host == null or _client().scope().is_empty(): return
	_after_sync(await _client().sync())

## A send that got no answer while the phone still reads as online (a server
## error, one timeout) goes again soon, a few times, instead of waiting for the
## next resume; offline, the connection coming back sends it.
func _after_sync(answer: Dictionary) -> void:
	if not answer.get("pending", false) or not _client().online() or _client().busy():
		if not answer.get("pending", false): _sync_misses = 0
		return
	if _sync_misses >= sync_retry_ms.size() or not is_inside_tree(): return
	var wait := float(sync_retry_ms[_sync_misses]) / 1000.0
	_sync_misses += 1
	get_tree().create_timer(wait).timeout.connect(sync_pending)

## Reads the wardrobe again; the page redraws with the answer.
func refresh() -> void:
	if _client().scope().is_empty(): return
	var answer: Dictionary = await _client().refresh()
	if answer.get("code", "") == "busy": return
	var nothing := _view().is_empty()
	_status = PlayerCopy.WARDROBE_OFFLINE if not answer.get("ok", false) and nothing else ""
	_retry = not _status.is_empty()
	_redraw()

func set_tab(tab: String) -> void:
	_stop_preview()
	var shown := model()
	if tab in SIDE_TABS and not str(shown.tab) in SIDE_TABS: _shop_tab = str(shown.tab)
	# All items and Owned on the Orchard or Abilities filter that tab (model.ownership) and stay on it.
	if tab in ["all", "owned"] and str(shown.tab) in ["orchard", "abilities"]:
		_shop_tab = tab
		_redraw()
		return
	_tab = _allowed_tab(tab if tab in ["all", "owned", "orchard", "abilities", "talk"] else "all", bool(shown.all_items), bool(shown.orchard), bool(shown.abilities_on), bool(shown.talk_on))
	_kind = ""
	_redraw()

## The Owned tab's Get more card: All items on slot `kind`, in one step, or on
## the first slot with something to buy when this one has nothing more (the
## earned leaves).
func show_more(kind: String) -> void:
	if not shop(): return
	var buyable := _buyable_slots(model().items)
	_tab = "all"
	_shop_tab = ""
	_kind = kind if kind in buyable or buyable.is_empty() else str(buyable[0])
	if not _kind in Catalog.chips(): _kind = ""
	_redraw()

## The slot chips (cosmetic_catalog.gd chips: a slot, or the little extras
## together), in shop order, with something on sale for Pollen the player
## does not own (All items' list: the Orchard has its own chip).
static func _buyable_slots(items: Array) -> Array:
	return Catalog.chips().filter(func(chip: String) -> bool: return items.any(func(entry: Dictionary) -> bool: return bool(entry.sold) and not bool(entry.owned) and Catalog.chip(entry.slot) == chip and entry.currency != FRUITS))

## A slot chip: Hat, Body, Leaf, Trails or Extras. From a side tab (SIDE_TABS) it goes back to the tab the
## player came from (All items unless they came from Owned).
func set_kind(kind: String) -> void:
	if kind != Catalog.chip(Records.SLOT): _stop_preview()
	var shown := model()
	_keep_tab(shown)
	if _tab in SIDE_TABS:
		_tab = _allowed_tab(_shop_tab if not _shop_tab.is_empty() else "all", bool(shown.all_items), false)
	_kind = kind if kind in Catalog.chips() or kind == REACTIONS else ""
	_swapping = false
	_redraw()

## The pip switch: "you", or "friend" (your pip in a friend's room: mint).
func set_view(view: String) -> void:
	_view_mode = view if view in ["you", "friend"] else "you"
	_redraw()

## The main button's tap: it waits for a wardrobe read or a purchase in flight
## (the gate), then acts on the item that was picked when it was tapped.
func tap_action(id: String) -> void:
	if not is_open() or _gate == null: return
	_gate.tap(_page.action_button, "", func() -> bool: return not _client().busy(), func() -> void: await act(id), func() -> bool: return is_open() and (_selected == id or _selected.is_empty()))

## The tab shown for the one asked for: Owned while All items does not show
## (`all_items`: the shop, or an earned item listed and not owned), and All
## items (or Owned) while the Orchard does not (`orchard`: Fruits show).
static func _allowed_tab(tab: String, all_items: bool, orchard: bool = false, abilities: bool = false, talk: bool = false) -> String:
	if tab == "orchard" and orchard: return "orchard"
	if tab == "abilities" and abilities: return "abilities"
	if tab == "talk" and talk: return "talk"
	return "all" if tab in ["all", "orchard", "abilities", "talk"] and all_items else "owned"

## The player touched the page: the tab on screen stays, so a late answer never
## moves them off it (first taps register), as when the Orchard was asked for
## (show_orchard) before the read that turns Fruits on.
func _keep_tab(shown: Dictionary) -> void:
	if _tab != str(shown.tab): _tab = str(shown.tab)

## The tab shown before the player picks one: All items while the shop sells
## (`selling`) or the player owns nothing yet (`owns_any`), else Owned.
static func _start_tab(selling: bool, owns_any: bool) -> String:
	return "all" if selling or not owns_any else "owned"

func select(id: String) -> void:
	var shown := model()
	_keep_tab(shown)
	# One try-on for everything: an item, a set, a face or an ability (the Abilities tab's cards pick through here too).
	_selected = id if Catalog.has(id) or AbilityCatalog.has(id) or id == CLASSIC or ReactionCatalog.is_face(id) or not _entry_in(shown.sets, id).is_empty() else ""
	_swapping = false
	# A Bell sound item is heard, not seen: picking it plays it once.
	if not Catalog.sound(_selected).is_empty(): Soundscape.play_on(host, Catalog.sound(_selected))
	# A record is heard before it is bought: its card plays it over the current music.
	if Records.is_record(_selected): _play_preview(_selected)
	else: _stop_preview()
	_redraw()

## The soundscape of the host while it has one, else null.
func _soundscape() -> Node:
	var sound: Variant = host.get("soundscape") if host != null else null
	return sound if sound is Node and is_instance_valid(sound) and (sound as Node).has_method("play_preview") else null

## Plays record `id` over the current music; one already playing is left to play.
func _play_preview(id: String) -> void:
	var sound := _soundscape()
	if sound == null or sound.preview_path == Catalog.music(id): return
	if not sound.play_preview(Catalog.music(id)): _say_record_missing(id)
	elif download_toast != null and download_toast.following() != id: download_toast.close()

## The pop-up for the picked record while its music is on its way (presentation/download_toast.gd).
var download_toast: DownloadToast
## The record that starts to play when it lands: the tapped one, until the player puts its pop-up away.
var _awaited := ""

func _download_pop_up() -> DownloadToast:
	if download_toast == null:
		download_toast = DownloadToast.new()
		download_toast.dismissed.connect(func(_id: String) -> void: _awaited = "")
		add_child(download_toast)
	var ui: Variant = host.get("ui")
	download_toast.theme = (ui as Control).theme if ui is Control else null
	var saves: Variant = host.get("saves")
	download_toast.reduced_motion = saves != null and bool(saves.data.settings.get("reduced_motion", false))
	return download_toast

## A record whose music is not on the phone: it is asked for, and the tap says why nothing plays.
func _say_record_missing(id: String, play_after: bool = true) -> FileDownloads.State:
	var downloads: Node = FileDownloads.current
	if downloads == null: return FileDownloads.State.OFFLINE
	_awaited = id if play_after else ""
	var state: FileDownloads.State = downloads.ask(id)
	match state:
		FileDownloads.State.OFFLINE:
			_download_pop_up().close()
			_toast(PlayerCopy.OFFLINE_NEEDS_CONNECTION)
		FileDownloads.State.LOADING: _download_pop_up().follow(PlayerCopy.RECORD_DOWNLOADING, id, PlayerCopy.RECORD_DOWNLOAD_BACKGROUND, downloads)
	return state

## A download failed: said here while its record is still picked on the open page. False when it was not
## (presentation/level_music_notice.gd then says it).
func record_failed(id: String) -> bool:
	var here := is_open() and _selected == id
	if here and host.has_method("_news"): host._news(PlayerCopy.RECORD_DOWNLOAD_FAILED)
	return here

## A download landed: the record still picked on the open page starts to play.
func record_arrived(id: String) -> void:
	if not is_open() or _selected != id or _awaited != id: return
	_play_preview(id)
	_redraw()

## The record's play square: stops record `id` while it plays, else plays it over the current music.
func toggle_record(id: String) -> void:
	if not Records.is_record(id): return
	if previewing() == id: _stop_preview()
	else: _play_preview(id)
	_redraw()

## The record being tried, or "": the one whose music the soundscape previews.
func previewing() -> String:
	var sound := _soundscape()
	return Records.id_of_music(str(sound.preview_path)) if sound != null else ""

## The page is going: the preview stops without drawing the page on its way out.
func _page_leaving() -> void:
	_leaving = true
	_stop_preview()
	_leaving = false

var _leaving := false

func _stop_preview() -> void:
	# Another pick, another chip or the page going: its download carries on by itself.
	_awaited = ""
	if download_toast != null: download_toast.close()
	var sound := _soundscape()
	if sound != null: sound.stop_preview()

## A Home or Menus switch (Records.HOME_KEY or MENUS_KEY): kept on this device in
## the settings save, and the music follows at once (Main's _apply_settings).
func set_record_switch(key: String, on: bool) -> void:
	if not key in [Records.HOME_KEY, Records.MENUS_KEY]: return
	var settings_flow: Variant = host.get("settings_flow") if host != null else null
	if settings_flow != null and is_instance_valid(settings_flow) and settings_flow.has_method("save_setting"): settings_flow.save_setting(key, on)
	_redraw()

## A tap on reaction slot `index`: while a face is being put in, the open place
## takes it (a swap when it sat in another); a locked place picks the next
## reaction slot to buy.
func choose_slot(index: int) -> void:
	var view := _view()
	if not ReactionSlots.kept(view): return
	if index >= ReactionSlots.open_count(view):
		_selected = ReactionSlots.next_unlock(view)
		_swapping = false
	elif _swapping and ReactionCatalog.is_face(_selected):
		var scope: Dictionary = _client().scope()
		var slots := ReactionSlots.placed(_slots(), _selected, index)
		# Kept now as the pending look (saved, not sent): the close sends it once.
		if not scope.is_empty() and slots != _slots(): _client().store.put_on(str(scope.server), str(scope.owner), _look(), int(Time.get_unix_time_from_system() * 1000.0), slots)
		_swapping = false
	_redraw()

## The reaction slots shown: a change waiting to be sent, else as kept.
func _slots() -> Array:
	var scope: Dictionary = _client().scope()
	return [] if scope.is_empty() else _client().store.effective_slots(str(scope.server), str(scope.owner))

## Sends a change of slots made here, once, with the look (services/
## wardrobe_client.gd sync): offline it waits like any look.
func _save_slots() -> void:
	_swapping = false
	var scope: Dictionary = _client().scope()
	if scope.is_empty() or _client().store.pending(str(scope.server), str(scope.owner)).is_empty(): return
	_after_sync(await _client().sync())

## The picked item's (or Orchard set's) button: buy it, or wear it or take it
## off when owned. A Fruit price reads the Fruit balance, is blocked while that
## is below 0, and opens the confirm and short cards in Fruits.
func act(id: String) -> void:
	var entry := _entry(id)
	if entry.is_empty() or _client().busy(): return
	if bool(entry.get("face", false)) and bool(entry.owned):
		# Put in a slot, or Cancel while the row waits for a place.
		_swapping = not _swapping
		_redraw()
		return
	if bool(entry.owned):
		if not bool(entry.get("set", false)): await _wear(entry)
		return
	if bool(entry.locked):
		var chapter := str(entry.get("unlock_name", ""))
		_toast(PlayerCopy.REFUSED_ITEM_LOCKED_BY % chapter if not chapter.is_empty() else PlayerCopy.REFUSED_ITEM_LOCKED)
		return
	if not bool(entry.sold) or not shop(): return
	var fruit: bool = entry.currency == FRUITS
	if fruit and not orchard():
		_toast(PlayerCopy.ORCHARD_ERRORS.fruits_disabled)
		return
	if not _client().online():
		_offline_reason()
		return
	# A balance the server has not said yet is read first; no card shows a guess.
	if not _known(fruit):
		await refresh()
		entry = _entry(id)
		if not is_open(): return
		if not _known(fruit):
			_toast(PlayerCopy.WARDROBE_ERROR)
			return
		if entry.is_empty() or not bool(entry.sold) or bool(entry.owned): return
	if fruit and _fruit_balance() < 0:
		_toast(PlayerCopy.ORCHARD_ERRORS.fruits_blocked)
		return
	var balance := _fruit_balance() if fruit else _balance()
	var price := int(entry.price)
	var kind := "set" if bool(entry.get("set", false)) else "item"
	_close_sheet()
	var parent: Control = host.ui
	var opener: Control = _page.action_button if is_open() else null
	if balance < price and fruit:
		var scope: Dictionary = _client().scope()
		# The smallest Fruit pack that covers the gap, and Get Fruits, only while packs sell.
		_sheet = weakref(Sheets.short_of(parent, {"currency": FRUITS, "cost": price, "balance": balance, "opener": opener,
			"offer": _client().fruits.offer(str(scope.server), str(scope.owner)), "get_fruits": _get_fruits(), "priced": _fruit_prices()}))
	elif balance < price:
		# The card suggests the smallest bundle that covers the gap and buys it in place.
		var card: Control = Sheets.short(parent, str(entry.name), str(entry.tier), price, balance, _buyer(), _after_bundle.bind(id), opener, true, _view().get("bundles", {}))
		card.set_meta(&"short_for", id)
		_sheet = weakref(card)
	else: _sheet = weakref(Sheets.confirm(parent, id, str(entry.name), price, balance, func() -> void: confirm_buy(id, price, kind), opener, str(entry.currency), entry.get("outfit", {})))

## Get Fruits on the Fruit short card: asks for the store's Fruit packs, or an
## empty Callable (no pack line, no button) while they do not sell.
func _get_fruits() -> Callable:
	if not _surfaces().fruit_packs_visible(_client().fruits, _client().scope()): return Callable()
	return func() -> void:
		var pick := _selected
		fruits_store_requested.emit()
		# The store opened in the Wardrobe's place (it clears the overlay); one that could not open leaves the page up.
		if not is_open():
			_reopen_tab = "orchard"
			_reopen_pick = pick

## The packs the store priced, so the Fruit short card names only one the Fruits
## tab shows; null while the prices are not read yet (a read starts then).
func _fruit_prices() -> Variant:
	var buyer: Variant = _buyer()
	if buyer == null: return null
	if not buyer.priced():
		buyer.ensure_prices()
		return null
	return buyer.packages

## The Pollen store's purchase engine (presentation/bundle_purchase.gd) while bundles sell, else null.
func _buyer() -> Node:
	var store: Variant = host.get("pollen_store_flow") if host != null else null
	if not bundles() or not store is Object or not is_instance_valid(store) or not store.available(): return null
	return store.get("purchase")

## A bundle bought on item `id`'s short card arrived: while that card is still
## up, it closes and the item's card opens on the new balance (the confirm
## card, or the short card again when the bundle only got closer). Nothing is spent here.
func _after_bundle(id: String) -> void:
	var open: Variant = _sheet.get_ref() if _sheet != null else null
	if not open is Control or not is_instance_valid(open) or (open as Control).is_queued_for_deletion() or str((open as Control).get_meta(&"short_for", "")) != id: return
	_close_sheet()
	if not is_open(): return
	_redraw()
	await act(id)

## The confirm card's Buy: sends the purchase (`kind` "item" or "set") at the
## cost the card showed, in the item's own currency (the server prices it so).
## Short of Fruits after all (another phone spent them), the short card opens on
## the balance read again; with Fruits turned off, the Orchard closes.
func confirm_buy(id: String, cost: int, kind: String = "item") -> void:
	_close_sheet()
	if not shop(): return
	if not _client().online():
		_offline_reason()
		_redraw()
		return
	var named := str(_entry(id).get("name", Catalog.display_name(id)))
	var answer: Dictionary = await _client().buy(kind, id, cost)
	var code := str(answer.get("code", ""))
	if answer.get("ok", false):
		Soundscape.play_on(host, "ui_bought")
		_toast(PlayerCopy.WARDROBE_BOUGHT % named)
		# An Orchard piece bought: the set's cost for this player changed, and only the server says it (one read).
		if str((answer.receipt as Dictionary).get("currency", "")) == FRUITS and not _view().get("fruit_sets", {}).is_empty(): await refresh()
	elif code == "fruits_short" and is_open() and _fruit_balance() < cost:
		# The read that followed the refusal (services/wardrobe_client.gd STALE) says it is short: its card opens.
		_redraw()
		await act(id)
		if _sheet == null: _toast(_error_line(code))
	else:
		if code == "fruits_disabled": await refresh()
		_toast(_error_line(code))
	_redraw()

func _wear(entry: Dictionary) -> void:
	var look := _look()
	if bool(entry.worn) or entry.id == CLASSIC: look.erase(str(entry.slot))
	else: look[str(entry.slot)] = str(entry.id)
	var answer: Dictionary = await _client().wear(look)
	if not answer.get("ok", false): _toast(_error_line(str(answer.get("code", ""))))
	else: Soundscape.play_on(host, "ui_taken_off" if bool(entry.worn) else "ui_worn")
	_after_sync(answer)
	var sound := _soundscape()
	if sound != null: sound.refresh_music()
	_redraw()

## Wears one owned item in its slot, over the rest of the look: the results
## card's Wear it after an item bloom brought it. True once it is worn here
## (the server confirms it with the next sync when not at once).
func wear_item(id: String) -> bool:
	if not available() or Catalog.slot(id).is_empty(): return false
	var look := _look()
	look[Catalog.slot(id)] = id
	var answer: Dictionary = await _client().wear(look)
	_after_sync(answer)
	_redraw()
	return bool(answer.get("ok", false))

## Whether bundles sell: the build sells them and the server has them on.
func bundles() -> bool:
	return _surfaces().store_sells(_client().store, _client().scope())

## Whether the shop shows: the build sells and the server has the shop on.
func shop() -> bool:
	if not _surfaces().shop_visible(): return false
	var scope: Dictionary = _client().scope()
	return not scope.is_empty() and _client().store.shop(str(scope.server), str(scope.owner))

## Whether the Orchard shows: the shop shows, Fruits show for this player
## (services/pollen_surfaces.gd fruits_visible, the client's Fruit store) and
## the server's last read priced the Orchard (fruit_prices: FRUITS on there).
func orchard() -> bool:
	return shop() and _surfaces().fruits_visible(_client().fruits, _client().scope()) and not (_view().get("fruit_prices", {}) as Dictionary).is_empty()

## The page's model (presentation/wardrobe_page.gd), from the kept wardrobe and wallet.
## Without the shop it lists only what the player owns, with no price. Each
## entry has its `currency`; an Orchard item is sold only while the Orchard
## shows and the server prices it in Fruits (services/wardrobe.gd sale), and
## the Orchard's sets come in `sets`, priced by services/wardrobe.gd set_cost.
func model() -> Dictionary:
	var selling := shop()
	var fruits_on := selling and orchard()
	var view := _view()
	var owned: Array = view.get("items", [])
	var look := _look()
	var unlocked: Array = view.get("unlocked", [])
	var offered: Array = view.get("offered", [])
	var playing := previewing()
	var items: Array = []
	var by_tier := {}
	for id: String in Catalog.shop_order():
		var mine := id in owned
		var fruit := Catalog.currency(id) == FRUITS
		# The server's catalogue decides what shows: what it sells, anything owned, and every earned item it offers.
		# A price only in the currency the item is charged in, and an Orchard price only while the Orchard shows.
		var sale: Dictionary = Wardrobe.sale(view, id) if selling and (fruits_on or not fruit) else {}
		var sold: bool = not sale.is_empty() and Catalog.sold(id) and id in offered
		var earned: bool = Catalog.tier(id) == Catalog.EARNED and id in offered
		if not mine and not sold and not earned: continue
		if Catalog.slot(id).is_empty() or Catalog.held(id): continue
		var unlock := Catalog.unlock(id)
		var entry := {"id": id, "name": Catalog.display_name(id), "tier": Catalog.tier(id), "slot": Catalog.slot(id), "price": int(sale.get("price", 0)), "currency": FRUITS if fruit else POLLEN,
			"owned": mine, "worn": look.get(Catalog.slot(id)) == id, "playing": id == playing, "sold": sold, "locked": not mine and not unlock.is_empty() and not id in unlocked,
			"unlock_name": _chapter_name(unlock), "earn": Catalog.earn(id)}
		# Classic heads the resting faces: everyone's, worn while none is.
		if entry.slot == "rest_face" and _entry_in(items, CLASSIC).is_empty():
			items.append({"id": CLASSIC, "name": PlayerCopy.REST_FACE_CLASSIC, "tier": ReactionSlots.FREE_TIER, "slot": "rest_face", "price": 0, "currency": POLLEN,
				"owned": true, "worn": not look.has("rest_face"), "sold": false, "locked": false, "unlock_name": "", "earn": "", "classic": true})
		items.append(entry)
		# The shelf of the week is Pollen only.
		if sold and not fruit: (by_tier.get_or_add(entry.tier, []) as Array).append(id)
	var offline: bool = not _client().online()
	var featured: Array = FeaturedShelf.shelf(week if week >= 0 else FeaturedShelf.this_week(), by_tier, "" if offline else _server_featured()).map(func(slot: Dictionary) -> String: return slot.id) if selling else []
	# All items shows with the shop, and without it while an earned item is listed and not owned.
	var all_items: bool = selling or items.any(func(entry: Dictionary) -> bool: return entry.tier == Catalog.EARNED and not bool(entry.owned))
	var owns_any: bool = items.any(func(entry: Dictionary) -> bool: return bool(entry.owned))
	var abilities_on := abilities_visible()
	var talk_on := FirstWardrobe.offered()
	var tab := _allowed_tab(_tab if not _tab.is_empty() else _start_tab(selling, owns_any), all_items, fruits_on, abilities_on, talk_on)
	# The slot chips list only slots with something in this tab (in the Orchard, the tab they go back to); a chip with nothing left falls back to the first.
	var chips_tab := tab if not tab in SIDE_TABS else _allowed_tab(_shop_tab if not _shop_tab.is_empty() else "all", all_items)
	# The Orchard's sets: buy offers under All items, the sets the player completed under Owned (the one filter every card goes through).
	var sets: Array = _orchard_sets(view, owned, offered, look).filter(func(entry: Dictionary) -> bool: return bool(entry.owned) == (chips_tab == "owned")) if fruits_on else []
	var kinds: Array = []
	var page_script: Script = LazyScripts.fetch(PAGE_PATH)
	for chip: String in Catalog.chips():
		if items.any(func(entry: Dictionary) -> bool: return Catalog.chip(entry.slot) == chip and page_script.in_tab(entry, chips_tab)): kinds.append(chip)
	# The reaction slots and faces, while the server keeps slots.
	var reacting_on := ReactionSlots.kept(view)
	if reacting_on: kinds.append(REACTIONS)
	var slots := _slots() if reacting_on else []
	var faces: Array = ReactionSlots.faces(view, slots, selling) if reacting_on else []
	var unlock: Dictionary = ReactionSlots.unlock_entry(view, selling) if reacting_on else {}
	var reaction_entries: Array = faces + ([unlock] if not unlock.is_empty() else [])
	var listed: Array = items.filter(func(entry: Dictionary) -> bool: return page_script.in_tab(entry, tab))
	var reacting: bool = tab != "orchard" and _kind == REACTIONS and reacting_on
	# The Abilities tab's cards are picks like any item: a pick is an entry of the tab shown, so only the tab's own pick is ever tried on.
	var ability_view: Dictionary = abilities_model(chips_tab == "owned") if tab == "abilities" else {}
	var ability_picks: Array = (ability_view.get("entries", []) as Array).map(_ability_pick_entry)
	var picks: Array = ability_picks if tab == "abilities" else (listed + sets if tab == "orchard" else (reaction_entries if reacting else listed))
	var first_slotted := ""
	for face: Variant in slots: if first_slotted.is_empty() and str(face) != "": first_slotted = str(face)
	var selected := _selected if not _entry_in(picks, _selected).is_empty() else ("" if tab == "abilities" else (first_slotted if reacting else _default_pick(listed, look, featured if tab == "all" else [])))
	var picked := _entry_in(items + sets + reaction_entries + ability_picks, selected)
	# With no chip picked, the chip of the picked item's slot, so its card is on screen; none in the Orchard.
	var kind: String = ""
	var picked_chip := Catalog.chip(str(picked.get("slot", "")))
	if reacting: kind = REACTIONS
	elif tab != "orchard": kind = _kind if _kind in kinds and _kind != REACTIONS else (picked_chip if not picked.is_empty() and picked_chip in kinds else (str(kinds[0]) if not kinds.is_empty() else ""))
	var preview := Outfit.from(look)
	preview.merge(OwnLook.with_pack({}, _client().abilities.equipped()), true)
	if not picked.is_empty() and (bool(picked.get("set", false)) or bool(picked.get("ability", false))): preview.merge(picked.outfit, true)
	elif not picked.is_empty() and picked.get("classic", false): preview.erase("rest_face")
	elif not picked.is_empty() and not bool(picked.worn) and picked.slot in Catalog.slots(): preview[str(picked.slot)] = str(picked.id)
	# The big pip makes the picked face (moving on its own face clock), else its resting face.
	var face: StringName = ReactionCatalog.spirit_expression(selected) if reacting and ReactionCatalog.is_face(selected) else SpiritLook.NORMAL
	# Owned ends with Get more on every slot while the shop has anything the player does not own (show_more picks where it leads).
	var more := selling and tab == "owned" and not _buyable_slots(items).is_empty()
	var settings: Dictionary = host.saves.data.settings if host != null and host.get("saves") != null else {}
	var records := {"playing": playing, "switches": items.any(func(entry: Dictionary) -> bool: return entry.slot == Records.SLOT and bool(entry.owned)),
		"home": Records.switch_on(settings, true), "menus": Records.switch_on(settings, false)}
	var made := {"records": records, "balance": _balance() if _surfaces().wallet_visible() else -1, "balance_known": _surfaces().wallet_visible() and _balance_known(), "fruits": PollenChip.fruits_for(_client().scope(), _surfaces(), _client().fruits), "status": _status, "retry": _retry, "shop": selling, "all_items": all_items, "bundles": bundles() and not offline, "tab": tab, "ownership": chips_tab, "owned_only": chips_tab == "owned", "kind": kind, "kinds": kinds,
		"buy_offline": selling and offline, "note": PlayerCopy.WARDROBE_OFFLINE_NOTE if offline and not view.is_empty() else "",
		"abilities_on": abilities_on, "abilities_view": ability_view,
		"talk_on": talk_on,
		"orchard": fruits_on, "sets": sets, "fruits_blocked": fruits_on and _fruit_balance() < 0,
		"more": more, "selected": selected, "view": _view_mode, "preview": _preview(Outfit.from(preview), picked), "preview_face": face, "featured": featured, "items": items,
		"reaction_entries": reaction_entries, "reactions": {"slots": slots, "open": ReactionSlots.open_count(view), "unlock": unlock, "faces": faces, "selected": selected,
			"swapping": _swapping and reacting, "shop": selling, "color": "mint" if _view_mode == "friend" else "peach"} if reacting_on else {}}
	if tab == "talk": made.merge(_talk_model(), true)
	return made

## The Talk tab's share of the page's model: Elder's question, the four answers with the player's own ringed, and the
## big pip as that one.
func _talk_model() -> Dictionary:
	var words := FirstWardrobe.words()
	var mine := Personality.own(host.saves.data.settings) if host.get("saves") != null else Personality.DEFAULT
	return {"guide": words.ask.merged({"sounds": words.sounds}), "talk": {"answers": words.answers, "picked": mine},
		"pip_name": str(Feelings.TEMPERS[mine].name), "pip_pose": Feelings.temper(mine), "selected": ""}

## One of the four pips: kept in settings, so it counts from the next talk.
func pick_talk(mood: String) -> void:
	var settings_flow: Variant = host.get("settings_flow") if host != null else null
	if not mood in Personality.LIST or settings_flow == null or not settings_flow.save_setting(Personality.SETTING, mood): return
	_redraw()

## Whether the Abilities tab shows: the shop shows and the server said it sells abilities
## to this player (services/ability_state.gd on, kept from its last read).
func abilities_visible() -> bool:
	var scope: Dictionary = _client().scope()
	return shop() and not scope.is_empty() and _client().abilities.on(str(scope.server), str(scope.owner))

## The Abilities tab's model (presentation/wardrobe_abilities.gd): each ability the server
## sells, commonest rarity first, with the level owned, whether it is worn, and its next step.
## `owned_only` (the Owned toggle) lists only those the player has bought.
func abilities_model(owned_only: bool = false) -> Dictionary:
	var scope: Dictionary = _client().scope()
	if scope.is_empty(): return {}
	var server := str(scope.server)
	var owner := str(scope.owner)
	var state: RefCounted = _client().abilities
	var entries: Array = []
	var rules: Dictionary = state.rules(server, owner)
	# Commonest first, rarest last, catalog order within a rarity: the shared sort (cosmetic_catalog.gd sorted_by_tier).
	var rarity_of := func(id: String) -> String: return str(rules.abilities.get(id, AbilityCatalog.rarity(id)))
	var sold: Array[String] = []
	sold.assign(Catalog.sorted_by_tier(state.sold_ids(server, owner), rarity_of))
	for id: String in sold:
		var level: int = state.level(server, owner, id)
		var step: Dictionary = state.next_step(server, owner, id)
		entries.append({"id": id, "name": str(PlayerCopy.ABILITY_NAMES.get(id, id.capitalize())), "rarity": str(rules.abilities.get(id, AbilityCatalog.rarity(id))),
			"level": level, "max_level": int(rules.get("max_level", AbilityCatalog.MAX_LEVEL)), "worn": state.worn(server, owner) == id and level > 0,
			"picked": id == ability_picked(), "step": step,
			# The player level the next step needs while it is not reached (services/player_level.gd), else 0: the card shows locked.
			"lock": 0 if step.is_empty() else _client().levels.ability_lock(server, owner, id, int(step.level))})
	if owned_only: entries = entries.filter(func(entry: Dictionary) -> bool: return int(entry.level) > 0)
	return {"status": _status, "entries": entries}

## The ability whose card the Abilities tab marks as the big pip's: the one picked (_selected, the wardrobe's one try-on), else the one worn, "" for none.
func ability_picked() -> String:
	var scope: Dictionary = _client().scope()
	if scope.is_empty(): return ""
	var state: RefCounted = _client().abilities
	var sold: Array[String] = state.sold_ids(str(scope.server), str(scope.owner))
	if _selected in sold: return _selected
	var worn: String = state.worn(str(scope.server), str(scope.owner))
	return worn if worn in sold else ""

## An ability card as a pick (the shape a set is): its back item at the level owned (level 1 for one not bought
## yet) is the outfit the preview pip tries on over the owned look. An ability with no model file yet
## (pip_wear/ability_back.gd) shows the pip bare: the model is the hook.
static func _ability_pick_entry(entry: Dictionary) -> Dictionary:
	return {"id": entry.id, "ability": true, "worn": entry.worn, "owned": int(entry.level) > 0, "outfit": {Outfit.BACK: Outfit.back_of(str(entry.id), maxi(int(entry.level), 1))}}

## Buying (`upgrade` false) or levelling up (true) ability `id` at the price its card showed: the
## short card while the balance is short, else the confirm card, then the spend.
func ability_step(id: String, upgrade: bool) -> void:
	var scope: Dictionary = _client().scope()
	if not is_open() or _client().busy(): return
	if scope.is_empty() or not shop():
		_toast(PlayerCopy.REFUSED_UNAVAILABLE)
		return
	var step: Dictionary = _client().abilities.next_step(str(scope.server), str(scope.owner), id)
	if step.is_empty() or (upgrade and not bool(step.ready)):
		_toast(PlayerCopy.REFUSED_UNAVAILABLE)
		return
	var lock: int = _client().levels.ability_lock(str(scope.server), str(scope.owner), id, int(step.level))
	if lock > 0:
		_toast(PlayerCopy.LEVEL_NEEDS % lock)
		return
	if not _client().online():
		_offline_reason()
		return
	var fruit: bool = str(step.currency) == FRUITS
	if not _known(fruit):
		await refresh()
		if not is_open(): return
		if not _known(fruit):
			_toast(PlayerCopy.WARDROBE_ERROR)
			return
	if fruit and _fruit_balance() < 0:
		_toast(PlayerCopy.ORCHARD_ERRORS.fruits_blocked)
		return
	var balance := _fruit_balance() if fruit else _balance()
	var price := int(step.price)
	var named := str(PlayerCopy.ABILITY_NAMES.get(id, id.capitalize()))
	_close_sheet()
	var parent: Control = host.ui
	if balance < price and fruit:
		_sheet = weakref(Sheets.short_of(parent, {"currency": FRUITS, "cost": price, "balance": balance, "opener": null,
			"offer": _client().fruits.offer(str(scope.server), str(scope.owner)), "get_fruits": _get_fruits(), "priced": _fruit_prices()}))
	elif balance < price:
		_sheet = weakref(Sheets.short(parent, named, AbilityCatalog.rarity(id), price, balance, _buyer(), Callable(), null, true, _view().get("bundles", {})))
	else:
		var level := int(step.level)
		_sheet = weakref(Sheets.confirm_of(parent, {"id": id, "item_name": named, "cost": price, "balance": balance, "opener": null, "currency": str(step.currency), "bare": true,
			"title": PlayerCopy.ABILITY_LEVEL_UP_FOR + " " + named + "?" if upgrade else PlayerCopy.WARDROBE_CONFIRM_TITLE % named, "note": "", "row": named,
			"action": PlayerCopy.ABILITY_LEVEL_UP_FOR if upgrade else PlayerCopy.WARDROBE_BUY_FOR,
			"buy": func() -> void: await confirm_ability(id, level, price)}))

## The confirm card's Buy: sends the step at the cost the card showed.
func confirm_ability(id: String, level: int, price: int) -> void:
	_close_sheet()
	if not shop(): return
	if not _client().online():
		_offline_reason()
		_redraw()
		return
	var named := str(PlayerCopy.ABILITY_NAMES.get(id, id.capitalize()))
	var answer: Dictionary = await _client().buy_ability(id, level, price)
	var code := str(answer.get("code", ""))
	if answer.get("ok", false):
		Soundscape.play_on(host, "ui_bought" if level == 1 else "ui_ability_up_%d" % mini(level, 3))
		_toast(PlayerCopy.ABILITY_BOUGHT % named if level == 1 else PlayerCopy.ABILITY_LEVELLED % [named, level])
	else:
		_toast(str(PlayerCopy.ABILITY_ERRORS.get(code, _error_line(code))))
	_redraw()

## Wears ability `id`, or takes it off when it is the one worn (on this phone: the server keeps no look for it).
func wear_ability(id: String) -> void:
	var scope: Dictionary = _client().scope()
	if scope.is_empty(): return
	var state: RefCounted = _client().abilities
	var taking_off: bool = state.worn(str(scope.server), str(scope.owner)) == id
	# Taking it off clears the try-on too, so the big pip's pack goes with it (else the pick keeps showing it).
	_selected = "" if taking_off else id
	if state.wear(str(scope.server), str(scope.owner), "" if taking_off else id):
		Soundscape.play_on(host, "ui_taken_off" if taking_off else "ui_ability_equip")
		_client().report_back.call_deferred()
	_redraw()

## The Orchard's sets: each set the server sells for Fruits whose pieces it
## offers. One with a piece the player lacks is a buy offer at the server's cost
## for it (services/wardrobe.gd set_cost; no cost, no card); one with every
## piece owned is a completed set, owned and priceless. The model lists the
## first under All items and the second under Owned: {id,
## set, name, outfit (every piece worn), price,
## full, currency, owned, sold, worn, locked, tier, slot}.
## The preview's outfit: a leaf being looked at shows, so a hat that would
## hide it comes off the preview (kit/wear_fit.gd shown_with).
static func _preview(outfit: Dictionary, picked: Dictionary) -> Dictionary:
	return WearFit.shown_with(outfit) if str(picked.get("slot", "")) == "leaf" else outfit

func _orchard_sets(view: Dictionary, owned: Array, offered: Array, look: Dictionary) -> Array:
	var sets: Array = []
	for set_id: String in (view.get("fruit_sets", {}) as Dictionary):
		var cost := Wardrobe.set_cost(view, set_id, owned)
		var pieces := Wardrobe.set_pieces(view, set_id)
		var complete: bool = not pieces.is_empty() and pieces.all(func(id: String) -> bool: return id in owned)
		if (cost.is_empty() and not complete) or (not cost.is_empty() and cost.currency != FRUITS) or not pieces.all(func(id: String) -> bool: return id in offered and Catalog.has(id) and not Catalog.slot(id).is_empty()): continue
		var outfit := {}
		# One hat, body and leaf to wear: the first piece in each slot (the Apple hood, the Orchard skin, the Apple leaf).
		for id: String in pieces:
			if not outfit.has(Catalog.slot(id)): outfit[Catalog.slot(id)] = id
		sets.append({"id": set_id, "set": true, "name": PlayerCopy.WARDROBE_SET % str(PlayerCopy.ORCHARD_SETS.get(set_id, set_id.capitalize())), "outfit": outfit,
			"price": 0 if complete else int(cost.cost), "full": 0 if complete else int(cost.full), "currency": FRUITS, "owned": complete, "sold": not complete, "locked": false,
			"worn": outfit.keys().all(func(slot: String) -> bool: return look.get(slot) == outfit[slot]), "tier": "set", "slot": ""})
	return sets

## The item picked while the player has picked none: what they wear, else the
## shelf's top slot, else the first item the tab lists (`items`).
static func _default_pick(items: Array, look: Dictionary, featured: Array) -> String:
	for slot: String in Catalog.slots():
		if look.has(slot) and not _entry_in(items, str(look[slot])).is_empty(): return str(look[slot])
	if not featured.is_empty(): return str(featured.front())
	return str(items[0].id) if not items.is_empty() else ""

func _redraw() -> void:
	if is_open() and not _leaving: _page.render(model())

## The client's kept Fruits changed (a read, a spend, a pack): the Orchard and
## the chip follow, once at the end of the frame, so a wallet read that changes
## both the wardrobe and the Fruits draws the page once more, not once per store.
var _fruits_redraw_queued := false
func _fruits_changed(_server: String, _owner: String) -> void:
	if _fruits_redraw_queued: return
	_fruits_redraw_queued = true
	(func() -> void:
		_fruits_redraw_queued = false
		_redraw()).call_deferred()

## The id of the item the server features this launch (services/wardrobe.gd
## featured_code), or "" for none or a code this build has no item for. The
## shelf takes it only when it sells it (services/featured_shelf.gd).
func _server_featured() -> String:
	var scope: Dictionary = _client().scope()
	return "" if scope.is_empty() else Catalog.of_code(_client().store.featured_code(str(scope.server), str(scope.owner)))

func _view() -> Dictionary:
	var scope: Dictionary = _client().scope()
	return {} if scope.is_empty() else _client().store.view(str(scope.server), str(scope.owner))

## What the player wears on this phone: a look put on and not confirmed yet, else the server's.
func _look() -> Dictionary:
	var scope: Dictionary = _client().scope()
	return {} if scope.is_empty() else _client().store.effective_look(str(scope.server), str(scope.owner))

## Why buying waits: the phone is offline. Asks the server once, so a connection that came back shows at once.
func _offline_reason() -> void:
	OfflineHold.refuse(_toast)

func _balance() -> int:
	var scope: Dictionary = _client().scope()
	if scope.is_empty(): return -1
	var wallet: Dictionary = _client().wallet.wallet(str(scope.server), str(scope.owner))
	return int(wallet.get("balance", -1)) if not wallet.is_empty() else -1

## Whether the server has said the balance (a refund may leave it below zero, even at -1).
func _balance_known() -> bool:
	var scope: Dictionary = _client().scope()
	return not scope.is_empty() and not _client().wallet.wallet(str(scope.server), str(scope.owner)).is_empty()

func _entry(id: String) -> Dictionary:
	var shown := model()
	return _entry_in(shown.items + shown.sets + shown.reaction_entries, id)

## Whether the server has said the balance a purchase is in: the Fruit one (`fruit`) or the Pollen one.
func _known(fruit: bool) -> bool:
	if not fruit: return _balance_known()
	var scope: Dictionary = _client().scope()
	return not scope.is_empty() and not _client().fruits.part(str(scope.server), str(scope.owner)).is_empty()

## The Fruit balance as last said (below 0 after a refund), or 0 while unknown (_known).
func _fruit_balance() -> int:
	var scope: Dictionary = _client().scope()
	return 0 if scope.is_empty() else int(_client().fruits.balance(str(scope.server), str(scope.owner)))

static func _entry_in(items: Array, id: String) -> Dictionary:
	for entry: Dictionary in items:
		if entry.id == id: return entry
	return {}

## Chapter titles by level id, worked out once (a descriptor reads its definition).
static var _chapter_names: Dictionary = {}

## A chapter's title by its level id (any version), for a Special's unlock line.
static func _chapter_name(level_id: String) -> String:
	if level_id.is_empty(): return ""
	if not _chapter_names.has(level_id):
		_chapter_names[level_id] = level_id
		for key: String in ChapterRegistry.keys():
			var descriptor: Dictionary = ChapterRegistry.descriptor(key)
			if str(descriptor.get("level_id", "")) == level_id:
				_chapter_names[level_id] = str(descriptor.get("title", level_id))
				break
	return str(_chapter_names[level_id])

## A refusal's words. Without the shop, the ones that name buying or a price read plainly.
func _error_line(code: String) -> String:
	if PlayerCopy.ORCHARD_ERRORS.has(code): return str(PlayerCopy.ORCHARD_ERRORS[code])
	if not shop() and code in ["not_owned", "pollen_short", "pollen_price_changed"]: return PlayerCopy.WARDROBE_ERROR
	return str(PlayerCopy.WARDROBE_ERRORS.get(code, PlayerCopy.WARDROBE_ERROR))

func _close_sheet() -> void:
	var open: Variant = _sheet.get_ref() if _sheet != null else null
	if open is Control and is_instance_valid(open) and open.has_method("close"): open.close(false)
	_sheet = null

func _toast(text: String) -> void:
	if host != null and host.has_method("_toast"): host._toast(text)
