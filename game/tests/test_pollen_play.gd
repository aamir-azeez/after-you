extends SceneTree
## Pollen from play and Home's Pollen chip (pollen boards 7b and 1):
## - Home's chip (kit/pollen_chip.gd, tested in test_pollen_chip.gd): the gain
##   after earning, worked out from what a chip last showed (never after a spend,
##   none on the first chip), and no plus while the shop is off;
## - the page: loading, offline with Try again, the bank with its rules, an
##   empty bank's tail in the server's numbers, recent turns with their bonuses,
##   a bloom or why one paid a little, their chapter's picture and when they
##   were played, what first clears still pay, first clears paid or not, the
##   owner's footnote, and the Full Journey sentence left out on a build that
##   names no Full Journey; the own pip shows in a short list's spare room and
##   never in a long one; the back square; it lays out inside the screen at
##   1280x720, 1600x738 and 800x360;
## - the flow: opens from Home, Settings, the Wardrobe or the Pollen store and
##   goes back there, reads once per opening; the chip's balance opens the page,
##   its plus shows only while the Pollen store can open and opens it with Back
##   to Home or the page, and on a page the store opened it goes Back instead;
## - purchases (pollen boards 1 and 2, Batch D): the history's purchases checked
##   (and read from older servers' entries); the Previous purchases sheet with
##   each bundle and refund and its receipt line, money only in US dollars and
##   never a total, its empty, loading and offline states inside the screen at
##   every size; the page itself, titled Pollen, never lists purchases.
const Page = preload("res://presentation/pollen_play_page.gd")
const Flow = preload("res://presentation/pollen_play_flow.gd")
const PollenChip = preload("res://presentation/kit/pollen_chip.gd")
const PollenHistory = preload("res://services/pollen_history.gd")
const PollenSurfaces = preload("res://services/pollen_surfaces.gd")
const FruitWallet = preload("res://services/fruit_wallet.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const HomeMenu = preload("res://presentation/home_menu.gd")
const HomeStage = preload("res://presentation/home_stage.gd")
const PurchasesView = preload("res://presentation/pollen_purchases_view.gd")
const TurnsView = preload("res://presentation/pollen_turns_view.gd")
const Spare = preload("res://presentation/pollen_play_spare.gd")
const StoreCurrency = preload("res://services/store_currency.gd")

const SIZES := [Vector2i(1280, 720), Vector2i(1561, 720), Vector2i(1600, 720)]
const CURRENCY_PATH := "user://test_pollen_play_store_currency.json"

class FakeWallet:
	extends RefCounted
	var balance := 24000
	func wallet(_server: String, _owner: String) -> Dictionary:
		return {"balance": balance, "earned": balance, "bank": 15}

class FakeClient:
	extends RefCounted
	var wallet := FakeWallet.new()
	var on := true
	var answer: Dictionary = {}
	var reads := 0
	func scope() -> Dictionary:
		return {"server": "https://synthetic.invalid", "owner": "OOOOOOOOOOOOOOOOOOOOOO"} if on else {}
	func history() -> Dictionary:
		reads += 1
		await Engine.get_main_loop().process_frame
		return answer.duplicate(true)

class Host:
	extends Node
	var pollen_client := FakeClient.new()
	var mode := "home"
	var running := false
	var overlay := Control.new()
	var title_font: Font = null
	## The screens the page said it opened over (Main's back history, menu_opened).
	var opened: Array = []
	func _init() -> void:
		overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(overlay)
	func _clear_overlay() -> void:
		for child: Node in overlay.get_children():
			overlay.remove_child(child)
			child.queue_free()
	func menu_opened(_screen: String, from: String, _back: Button) -> void:
		opened.append(from)

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	StoreCurrency.use_path(CURRENCY_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CURRENCY_PATH))
	_store_currency()
	await _page_states()
	await _flow()
	await _home_slot()
	_purchase_history()
	_solo_history()
	await _purchase_card()
	await _purchase_flow()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CURRENCY_PATH))
	print("AFTER YOU POLLEN PLAY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

## An offerings payload as services/purchases.gd hands it on, its packages in `currency`.
static func _offerings(currency: String) -> Dictionary:
	return {"schema_version": 1.0, "offerings": [{"id": "pollen", "packages": [{"id": "pinch", "product_id": "after_you_pollen_pinch", "price": "x", "price_micros": 990000.0, "currency": currency}]}]}

## The store's currency (services/store_currency.gd): unknown at first, kept from an
## offerings read, kept across a restart, and never taken from a malformed code.
func _store_currency() -> void:
	_check(StoreCurrency.code() == "" and not StoreCurrency.usd(), "Before any offerings read the currency is unknown, so no money shows")
	StoreCurrency.note({"schema_version": 1.0, "offerings": []})
	_check(StoreCurrency.code() == "", "An offerings read that names no currency changes nothing")
	StoreCurrency.note(_offerings("EUR"))
	_check(StoreCurrency.code() == "EUR" and not StoreCurrency.usd(), "An offerings read names the store's currency")
	StoreCurrency.note(_offerings("usd<b>"))
	_check(StoreCurrency.code() == "EUR", "A malformed code is ignored")
	StoreCurrency.note(_offerings("USD"))
	StoreCurrency.use_path(CURRENCY_PATH)
	_check(StoreCurrency.usd(), "The currency is kept across a restart")

static func _history(left: int = 15) -> Dictionary:
	return PollenHistory.checked(_history_value(left))

static func _history_value(left: int = 15) -> Dictionary:
	return {"schema_version": 1.0, "entries": [
		{"kind": "turn", "amount": 250.0, "at": 3.0, "level_id": "relay-isles", "stage_id": "relay", "role": "a", "bonuses": ["first_try", "gold_pace"], "bloom": 2.0},
		{"kind": "turn", "amount": 185.0, "at": 2.0, "level_id": "relay-isles", "stage_id": "garden", "role": "b", "bonuses": ["first_try"]},
		{"kind": "turn", "amount": 10.0, "at": 1.0, "level_id": "relay-isles", "stage_id": "garden", "role": "b", "reason": "repeat"}],
		"first_clears": [{"level_id": "first-steps", "price": 1200.0, "paid": 1200.0}, {"level_id": "relay-isles", "price": 1200.0}, {"level_id": "conservatory", "price": 2000.0}],
		"bank": {"left": float(left), "refill": 12.0, "cap": 36.0, "tail": [{"pay": 10.0, "turns": 36.0}, {"pay": 1.0, "turns": 64.0}]}}

## A busy player: 30 turns, the newest played just now, and every free chapter cleared.
## Times are whole milliseconds, as the server sends them: the system clock has
## parts of a millisecond on Linux, and checked() drops a turn whose time is not whole.
static func _busy() -> Dictionary:
	var now := floorf(Time.get_unix_time_from_system() * 1000.0)
	var turns := []
	for index in range(30):
		turns.append({"kind": "turn", "amount": 111.0, "at": now - index * 3600000.0, "level_id": "first-steps", "stage_id": "a-little-lift", "role": "a", "bonuses": ["first_try"], "bloom": 2.0 if index % 5 == 0 else 1.0})
	var value := _history_value()
	value.entries = turns
	value.first_clears = [{"level_id": "first-steps", "price": 1200.0, "paid": 1200.0}, {"level_id": "relay-isles", "price": 1200.0, "paid": 1200.0}]
	return PollenHistory.checked(value)

static func _label(node: Node, label_name: String) -> Variant:
	var found := node.find_child(label_name, true, false) as Label if node != null else null
	return found.text if found != null else null

func _viewport(size: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	root.add_child(viewport)
	return viewport

func _page_states() -> void:
	for size: Vector2i in SIZES:
		var viewport := _viewport(size)
		var page := Page.new()
		viewport.add_child(page)
		page.render({"chip": PollenChip.make(24000, false), "full_journey": true, "status": PlayerCopy.POLLEN_PLAY_LOADING, "retry": false, "history": {}})
		await _settle()
		_check(_texts(page).has(PlayerCopy.POLLEN_PLAY_LOADING) and page.find_child("PollenPlayRetry", true, false) == null, "Loading says so, with no Try again")
		page.render({"chip": PollenChip.make(24000, false), "full_journey": true, "status": PlayerCopy.POLLEN_PLAY_OFFLINE, "retry": true, "history": {}})
		await _settle()
		_check(page.find_child("PollenPlayRetry", true, false) != null, "Offline offers Try again")
		page.render({"chip": PollenChip.make(24000, false), "full_journey": true, "status": "", "retry": false, "history": _history()})
		await _settle()
		var texts := _texts(page)
		_check((page.find_child("PollenBankLeft", true, false) as Label).text == "15" and texts.has("+12 every Monday") and texts.has("holds up to 36") and is_equal_approx((page.find_child("PollenBankBar", true, false) as ProgressBar).value, 15.0), "The bank: turns left, the Monday refill and the cap, from the server: " + str(texts))
		_check(texts.has("The Relay Isles, stage 1") and texts.has("First try · gold pace") and texts.has("The Relay Isles, stage 2") and texts.has(PlayerCopy.POLLEN_TURN_REPEAT), "Recent turns name the place, their bonuses, and why one paid a little")
		_check(page.find_children("PollenBloomTag", "", true, false).size() == 1, "A bloomed turn carries its small flower tag")
		_check(texts.has("+1,200 earned") and page.find_children("*PollenClearRow*", "", true, false).size() == 2 and texts.has(PlayerCopy.POLLEN_CLEARS_FULL_JOURNEY + " " + PlayerCopy.POLLEN_CLEARS_HARD), "First clears: paid and not, free chapters only, with the Full Journey sentence: " + str(texts))
		_check(texts.has("Full Journey chapters pay more. Your first Hard clear together pays the same amount again"), "The footnote is the owner's words, exactly")
		_check((page.find_child("PollenClearsLeft", true, false) as Label).text == "1,200" and texts.has("still to earn from 1 first clear") and texts.has("1 of 2 cleared") and is_equal_approx((page.find_child("PollenClearsBoxBar", true, false) as ProgressBar).value, 1.0),
			"What first clears still pay, the server's prices summed, and how many are cleared: " + str(texts))
		_check(page.find_child("PollenBankTail", true, false) == null, "A bank with turns left needs no tail line")
		_check(page.find_child("PollenTurnRow0", true, false).find_child("ChapterPicture", true, false) != null and page.find_child("PollenClearRow0", true, false).find_child("ChapterPicture", true, false) != null, "Turns and clears show their chapter's picture")
		# The fixture's turns are at 1 to 3 ms, under a second after the epoch: no real time.
		_check(page.find_child("PollenTurnWhen", true, false) == null, "A turn with no real time says no time")
		var back := page.find_child("PollenPlayBack", true, false) as Button
		_check(back.text.is_empty() and back.icon != null and back.accessibility_name == PlayerCopy.POLLEN_PLAY_BACK and back.custom_minimum_size == Vector2(56, 56), "Back is the board's coral square, named for screen readers")
		_layout(page, size, "the full page")
		page.render({"chip": PollenChip.make(24000, false), "full_journey": true, "status": "", "retry": false, "history": _busy()})
		await _settle()
		_check(page.find_children("PollenTurnRow*", "", true, false).size() == 30 and not (page.find_child("PollenPlaySpare", true, false) as Spare).showing(), "A long list scrolls and leaves no room for the pip at %s" % size)
		_check(str(_label(page.find_child("PollenTurnRow0", true, false), "PollenTurnWhen")).begins_with("Today, "), "Each turn says when it was played")
		var bar := (page.find_child("PollenTurnsCard", true, false).find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer).get_v_scroll_bar()
		var first := page.find_child("PollenTurnRow0", true, false) as Control
		var inset := first.get_parent().get_parent() as MarginContainer if first != null else null
		_check(first != null and bar.visible and inset.get_theme_constant("margin_right") == Page.GUTTER and first.get_global_rect().end.x <= bar.get_global_rect().position.x - Page.GUTTER + 0.5,
			"A long list's rows keep the scroll bar's room clear at %s" % size)
		_check(page.find_children("PollenPlaySpare", "", true, false).size() == 1, "A redraw leaves one spare room")
		_check((page.find_child("PollenClearsLeft", true, false) as Label).text == "2,400" and _texts(page).has(PlayerCopy.POLLEN_CLEARS_ALL_PAID) and _texts(page).has("2 of 2 cleared"), "Every free chapter cleared: what they paid")
		_layout(page, size, "a busy player's page")
		page.render({"chip": PollenChip.make(0, false), "full_journey": true, "status": "", "retry": false, "history": PollenHistory.checked({"schema_version": 1.0, "entries": [], "first_clears": _history_value().first_clears,
			"bank": {"left": 12.0, "refill": 12.0, "cap": 36.0, "tail": []}})})
		await _settle()
		_check(page.find_child("PollenTurnsNone", true, false) != null and (page.find_child("PollenPlaySpare", true, false) as Spare).showing(), "No turns yet: the line, with the pip in the room under it at %s" % size)
		var none := page.find_child("PollenTurnsNone", true, false)
		var short_inset := none.get_parent().get_parent() as MarginContainer if none != null else null
		_check(short_inset != null and short_inset.get_theme_constant("margin_right") == 0, "A list that fits gives the room back at %s" % size)
		_layout(page, size, "a new player's page")
		page.render({"chip": PollenChip.make(24000, false), "full_journey": false, "status": "", "retry": false, "history": _history(0)})
		await _settle()
		texts = _texts(page)
		var tail := page.find_child("PollenBankTail", true, false) as Label
		_check(texts.has(PlayerCopy.POLLEN_BANK_EMPTY_LINE) and tail != null and tail.text == "After the bank runs out, each turn earns 10 for the next 36 turns, then 1 for the next 64, then nothing until Monday, when the bank gains 12 more turns.", "An empty bank says what turns still earn, in the server's numbers: " + (tail.text if tail != null else "none"))
		_check(texts.has("Your first Hard clear together pays the same amount again") and not texts.any(func(text: String) -> bool: return text.contains("Full Journey")), "A build that names no Full Journey leaves its sentence out")
		_layout(page, size, "the page with an empty bank")
		viewport.queue_free()
		await _settle()

## Every label inside the screen, and a short one on one row.
func _layout(page: Control, size: Vector2i, context: String) -> void:
	var screen := Rect2(Vector2.ZERO, Vector2(size))
	for label: Label in page.find_children("*", "Label", true, false):
		if not label.is_visible_in_tree(): continue
		var rect := label.get_global_rect()
		var inside := screen.grow(0.5).encloses(rect)
		var scroll := label.get_parent()
		while scroll != null and not scroll is ScrollContainer: scroll = scroll.get_parent()
		if scroll != null: inside = inside or not (scroll as ScrollContainer).get_global_rect().intersects(rect)
		_check(inside, "'%s' stays inside the screen in %s at %s" % [label.text, context, size])
		if label.autowrap_mode == TextServer.AUTOWRAP_OFF: continue
		_check(label.get_line_count() <= 4 and label.size.x >= 120.0, "'%s' wraps by words, %d wide, in %s at %s" % [label.text, label.size.x, context, size])

func _flow() -> void:
	PollenSurfaces.set_shared_for_tests(true)
	var viewport := _viewport(SIZES[1])
	var host := Host.new()
	viewport.add_child(host)
	var flow := Flow.new(host)
	host.add_child(flow)
	host.pollen_client.answer = _history()
	Flow.forget_shown()
	var back: Array = []
	flow.back_requested.connect(func() -> void: back.append(host.opened.back()))
	flow.open_from_home()
	_check(host.mode == Flow.MODE and _texts(host.overlay).has(PlayerCopy.POLLEN_PLAY_LOADING), "Opening shows the page at once, loading")
	await _settle()
	_check(host.pollen_client.reads == 1 and _texts(host.overlay).has("+12 every Monday"), "It reads the history once and draws it")
	(host.overlay.find_child("PollenPlayBack", true, false) as Button).pressed.emit()
	flow.open_from_settings()
	await _settle()
	(host.overlay.find_child("PollenPlayBack", true, false) as Button).pressed.emit()
	flow.open_from_store()
	await _settle()
	(host.overlay.find_child("PollenPlayBack", true, false) as Button).pressed.emit()
	flow.open_from_wardrobe()
	await _settle()
	(host.overlay.find_child("PollenPlayBack", true, false) as Button).pressed.emit()
	_check(back == ["home", "settings", "store", "wardrobe"] and host.pollen_client.reads == 4, "Back goes where it opened from; each opening reads once: " + str(back))
	flow.reopen()
	await _settle()
	_check(flow.is_open() and host.opened.back() == "" and host.pollen_client.reads == 5, "Opening again tells the back history it came back")
	host.pollen_client.answer = {}
	flow.open_from_home()
	await _settle()
	_check(_texts(host.overlay).has(PlayerCopy.POLLEN_PLAY_OFFLINE) and host.overlay.find_child("PollenPlayRetry", true, false) != null, "A read that fails offers Try again")
	host.pollen_client.answer = _history()
	(host.overlay.find_child("PollenPlayRetry", true, false) as Button).pressed.emit()
	await _settle()
	_check(_texts(host.overlay).has("+12 every Monday"), "Try again reads again")
	_check(host.overlay.find_child("PollenChip", true, false) != null, "The page's header shows the chip")
	# Home's chip: the gain after earning, from what a chip last showed.
	var gains: Array = []
	for balance: int in [24000, 24125, 23000, 23000]:
		host.pollen_client.wallet.balance = balance
		var made := flow.chip()
		gains.append(made.gain_label.text if made.gain_label.visible else "")
		made.free()
	_check(gains == ["", "+125", "", ""], "The gain shows just after earning, never after a spend or on the first chip: " + str(gains))
	await _chip_routes(flow, host, back)
	# While the shop is off it opens this page, and no plus shows.
	PollenSurfaces.set_shared_for_tests(false)
	host._clear_overlay()
	host.mode = "home"
	await _settle()
	var chip := flow.chip()
	_check(chip != null and chip.plus_icon == null and chip.plus_button == null, "A build that sells nothing shows the chip without its plus")
	chip.amount_pressed.emit()
	_check(host.mode == Flow.MODE, "The chip's balance opens the Pollen page")
	chip.free()
	host.pollen_client.on = false
	_check(flow.chip() == null and not flow.available(), "No chip and no page while the server has Pollen off")
	PollenSurfaces.set_shared_for_tests(null)
	viewport.queue_free()
	await _settle()

## Home's chip sits left of Full Journey, or in its place while it is hidden.
func _home_slot() -> void:
	for size: Vector2i in SIZES:
		var viewport := _viewport(size)
		var holder := Control.new()
		holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		viewport.add_child(holder)
		var menu := HomeMenu.new()
		holder.add_child(menu)
		var noop := func() -> void: pass
		menu.build({"play": func(_button: Button) -> void: pass, "solo": noop, "friends": noop, "replays": noop, "invite": noop, "whats_new": noop, "settings": noop, "full_journey": noop}, HomeStage.heading_font())
		menu.set_pollen_chip(PollenChip.make(24000, true))
		await _settle()
		var chip := menu.pollen_slot.get_child(0) as Control
		var journey := menu.journey_offer.get_global_rect()
		_check(chip.get_global_rect().end.x <= journey.position.x - 8.0 and absf(chip.get_global_rect().get_center().y - journey.get_center().y) <= 1.0 and Rect2(Vector2.ZERO, Vector2(size)).encloses(chip.get_global_rect()), "The chip sits left of Full Journey, level with it, at %s: %s %s" % [size, chip.get_global_rect(), journey])
		menu.journey_offer.visible = false
		await _settle()
		_check(absf(chip.get_global_rect().end.x - (size.x - HomeMenu.RIGHT)) <= 1.0, "With Full Journey hidden the chip takes its place at %s" % size)
		viewport.queue_free()
		await _settle()

const PURCHASES := [
	{"kind": "bundlerefund", "amount": -21000.0, "at": 1.80e12 + 3000.0, "bundle": "pouch", "order": "GPA.1234-5678-9012-34567", "usd_cents": 399.0},
	{"kind": "bundle", "amount": 115000.0, "at": 1.80e12 + 2000.0, "bundle": "basket", "order": "GPA.2222-3333-4444-55555", "usd_cents": 1999.0},
	{"kind": "bundle", "amount": 21000.0, "at": 1.80e12 + 1000.0, "bundle": "pouch", "order": "GPA.1234-5678-9012-34567", "usd_cents": 399.0},
	{"kind": "bundle", "amount": 5000.0, "at": 1.80e12, "bundle": "pinch"}]

static func _with_purchases(lines: Array = PURCHASES, spent: Variant = 1999.0) -> Dictionary:
	var value := {"schema_version": 1.0, "entries": [], "first_clears": [], "purchases": lines}
	if spent != null: value.spent_usd_cents = spent
	return value

## What a solo run paid beyond its first clear sits among the turns, at its level, saying so.
func _solo_history() -> void:
	var lines: Array = PollenHistory.checked({"schema_version": 1.0, "entries": [{"kind": "solo", "amount": 23.0, "at": 4.0, "level_id": "first-steps"},
		{"kind": "solo", "amount": 0.0, "at": 3.0, "level_id": "first-steps"}, {"kind": "solo", "amount": 5.0, "at": 2.0, "level_id": "not-here"}]}).turns
	_check(lines.size() == 1 and lines[0].amount == 23 and TurnsView.turn_note(lines[0]) == PlayerCopy.POLLEN_TURN_SOLO and TurnsView.place(lines[0]) == PollenHistory.chapter_title("first-steps"),
		"A solo line shows its level and says it was played solo: " + str(lines))

func _purchase_history() -> void:
	var kept := PollenHistory.checked(_with_purchases())
	_check(kept.purchases.size() == 4 and kept.spent_usd_cents == 1999 and kept.purchases[0].kind == "bundlerefund" and kept.purchases[0].amount == -21000 and kept.purchases[3].usd_cents == -1 and kept.purchases[3].order == "",
		"Purchases keep their order, a refund's negative Pollen and an unknown price as -1: " + str(kept.purchases))
	var bad := [{"kind": "bundle", "amount": 5000.0, "at": 1.0, "bundle": "chest"}, {"kind": "bundle", "amount": -5000.0, "at": 1.0, "bundle": "pinch"},
		{"kind": "bundlerefund", "amount": 5000.0, "at": 1.0, "bundle": "pinch"}, {"kind": "bundle", "amount": 5000.0, "at": 1.0, "bundle": "pinch", "order": "<b>x</b>"},
		{"kind": "turn", "amount": 5000.0, "at": 1.0, "bundle": "pinch"}, {"kind": "bundle", "amount": 5000.5, "at": 1.0, "bundle": "pinch"}, "pinch"]
	_check(PollenHistory.checked(_with_purchases(bad)).purchases.is_empty(), "A line off the contract is left out")
	_check(PollenHistory.checked(_with_purchases(PURCHASES, null)).spent_usd_cents == -1, "Without the server's figure the money spent is unknown, never a guess")
	var long := PollenHistory.checked(_with_purchases(range(101).map(func(_i: int) -> Dictionary: return PURCHASES[3])))
	_check(long.purchases.size() == 100, "A longer list keeps its first 100 and the rest of the history")
	var broken := _history_value()
	broken.purchases = "pinch"
	var kept_rest := PollenHistory.checked(broken)
	_check(kept_rest.purchases.is_empty() and kept_rest.turns.size() == 3 and not kept_rest.bank.is_empty(), "A purchases part off the contract reads as none; turns, clears and the bank still show")
	var older := PollenHistory.checked({"schema_version": 1.0, "entries": [{"kind": "turn", "amount": 250.0, "at": 3.0, "level_id": "relay-isles", "stage_id": "relay", "role": "a"}, PURCHASES[2]]})
	_check(older.turns.size() == 1 and older.purchases.size() == 1 and older.purchases[0].bundle == "pouch" and older.spent_usd_cents == -1, "An older server's history: its bundle entries are the purchases, its turns stay turns, the total is left to the wallet read")
	_check(PollenHistory.checked({"schema_version": 1.0, "entries": []}).purchases.is_empty(), "No purchases reads as none")
	_check(PurchasesView.receipt_line({"usd_cents": 399, "order": "GPA.1"}) == PlayerCopy.POLLEN_STORE_ORDER % ["$3.99", "GPA.1"] and PurchasesView.receipt_line({"usd_cents": -1, "order": "GPA.1"}) == PlayerCopy.POLLEN_STORE_ORDER_ONLY % "GPA.1"
		and PurchasesView.receipt_line({"usd_cents": 99, "order": ""}) == "$0.99", "The receipt line is the store receipt's Paid line, from what the server kept")

## The chip's two halves on Home and on the page, with a stand-in Pollen store.
func _chip_routes(flow: Node, host: Node, back: Array) -> void:
	var routes: Array = []
	var sells := {"on": false}
	host._clear_overlay()
	host.mode = "home"
	await _settle()
	_check(not _has_plus(flow) and flow.chip_state()[1] == false, "No plus while no Pollen store is wired")
	flow.store_route = func(from: String) -> void: routes.append(from)
	flow.store_sells = func() -> bool: return sells.on
	_check(not _has_plus(flow) and flow.chip_state()[1] == false, "No plus while the Pollen store cannot sell")
	sells.on = true
	var home_chip: Control = flow.chip()
	_check(home_chip.plus_button != null and flow.chip_state()[1] == true, "A plus once the Pollen store sells, and Home's chip state says so")
	home_chip.plus_pressed.emit()
	_check(routes == ["home"] and host.mode == "home", "Home's plus opens the store with Back to Home")
	home_chip.amount_pressed.emit()
	_check(flow.is_open() and host.opened.back() == "home", "Home's balance opens the Pollen page")
	await _settle()
	var page_chip: Control = host.overlay.find_child("PollenChip", true, false)
	page_chip.plus_pressed.emit()
	_check(routes == ["home", "pollen"], "The page's plus opens the store with Back to the page")
	var reads: int = host.pollen_client.reads
	page_chip.amount_pressed.emit()
	await _settle()
	_check(flow.is_open() and host.opened.back() == "home" and host.pollen_client.reads == reads, "The page's own balance does nothing")
	back.clear()
	flow.open_from_store()
	await _settle()
	(host.overlay.find_child("PollenChip", true, false) as Control).plus_pressed.emit()
	_check(routes == ["home", "pollen", "pollen"] and back.is_empty(), "On a page the store opened, the plus opens the store over it (the back history goes back to it)")
	sells.on = false
	home_chip.plus_pressed.emit()
	_check(routes == ["home", "pollen", "pollen"], "A plus left on screen does nothing once the store stops selling")
	home_chip.free()
	# Fruits (board 2): the Fruit half only while Fruits show, and each chip's halves go where that chip is.
	sells.on = true
	var kept_surfaces: RefCounted = flow.surfaces
	flow.surfaces = PollenSurfaces.new(true)
	var fruit_path := "user://test-pollen-play-fruits-%d.json" % Time.get_ticks_usec()
	var kept_fruits: RefCounted = FruitWallet.new(fruit_path)
	flow.fruits = kept_fruits
	var scope: Dictionary = host.pollen_client.scope()
	_check(flow.chip_state()[2] == [] and _fruit_half(flow) == false, "Fruits off: no Fruit half on Home's chip, and its state says so")
	kept_fruits.set_enabled(str(scope.server), str(scope.owner), true)
	_check(flow.chip_state()[2] == [PollenChip.WAITING] and _fruit_half(flow) == true, "Fruits on: the Fruit half shows the placeholder before the first Fruits read, and Home's chip state changes with it")
	var fruit_routes: Array = []
	flow.fruits_route = func(from: String) -> void: fruit_routes.append(from)
	var page_chip_fruits: Control = flow.chip()
	page_chip_fruits.fruits_pressed.emit()
	var fruits_page_chip: Control = flow.chip(Flow.FROM_FRUITS)
	fruits_page_chip.fruits_pressed.emit()
	fruits_page_chip.plus_pressed.emit()
	_check(fruit_routes == ["pollen"] and routes.back() == Flow.FROM_FRUITS, "The Pollen page's Fruit half opens the Fruits page with Back to it; on the Fruits page the Fruit half does nothing and the plus opens the store with Back there: %s %s" % [fruit_routes, routes])
	fruits_page_chip.amount_pressed.emit()
	await _settle()
	_check(flow.is_open() and host.opened.back() == Flow.FROM_FRUITS, "The Fruits page's Pollen half opens this page over the Fruits page")
	page_chip_fruits.free()
	fruits_page_chip.free()
	flow.fruits = null
	flow.fruits_route = Callable()
	flow.surfaces = kept_surfaces
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(fruit_path + suffix): DirAccess.remove_absolute(fruit_path + suffix)
	flow.store_route = Callable()
	flow.store_sells = Callable()

## Whether a fresh chip from `flow` has its Fruit half (the chip is freed).
static func _fruit_half(flow: Node) -> bool:
	var made: Control = flow.chip()
	var half := made.fruits_button != null
	made.free()
	return half

## Whether a fresh chip from `flow` has its plus (the chip is freed).
static func _has_plus(flow: Node) -> bool:
	var made: Control = flow.chip()
	var plus := made.plus_button != null
	made.free()
	return plus

## The Previous purchases sheet (presentation/pollen_purchases_view.gd) at every size,
## and the Pollen page, titled Pollen, with its two cards and no purchases.
func _purchase_card() -> void:
	for size: Vector2i in SIZES + [Vector2i(1600, 738)]:
		var viewport := _viewport(size)
		var holder := Control.new()
		holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		viewport.add_child(holder)
		var bought := PollenHistory.checked(_with_purchases())
		var sheet := PurchasesView.open(holder)
		PurchasesView.render(sheet, {"status": PlayerCopy.POLLEN_PLAY_LOADING})
		await _settle()
		_check(_texts(sheet).has(PlayerCopy.POLLEN_PURCHASES_TITLE) and _texts(sheet).has(PlayerCopy.POLLEN_PLAY_LOADING) and sheet.find_child("PollenPurchasesNone", true, false) == null, "Loading: the sheet's title and nothing it does not know")
		PurchasesView.render(sheet, {"lines": bought.purchases, "money": true})
		await _settle()
		var texts := _texts(sheet)
		_check(sheet.find_children("PollenPurchaseRow*", "", true, false).size() == 4 and texts.has(PlayerCopy.POLLEN_PURCHASE_REFUNDED % "Pouch") and texts.has("Wheelbarrow") and texts.has("Pinch")
			and texts.has(PlayerCopy.POLLEN_STORE_ORDER % ["$19.99", "GPA.2222-3333-4444-55555"]), "Each bundle and refund with its receipt line: " + str(texts))
		_check(sheet.find_child("PollenPurchaseRow0", true, false).find_children("BundleArt", "", true, false).size() == 1, "A purchase row has its bundle's art")
		_check(not texts.has("$19.99") and sheet.find_child("PollenPurchasesTotal", true, false) == null, "No total is ever shown")
		_layout(sheet.find_child("PollenPurchasesCard", true, false), size, "the receipts list")
		# A store selling in another currency: the same purchases, no money anywhere.
		PurchasesView.render(sheet, {"lines": bought.purchases, "money": false})
		await _settle()
		var local := _texts(sheet)
		_check(not local.any(func(text: String) -> bool: return text.contains("$")) and sheet.find_children("PollenPurchaseRow*", "", true, false).size() == 4 and local.has(PlayerCopy.POLLEN_STORE_ORDER_ONLY % "GPA.2222-3333-4444-55555"),
			"Not in US dollars: each bundle with its order and no money at %s: %s" % [size, str(local)])
		PurchasesView.render(sheet, {"lines": [], "money": true})
		await _settle()
		_check(sheet.find_child("PollenPurchasesNone", true, false) != null and sheet.find_children("PollenPurchaseRow*", "", true, false).is_empty(), "No purchases yet")
		var page := Page.new()
		viewport.add_child(page)
		var history := _history()
		history.purchases = bought.purchases
		page.render({"chip": PollenChip.make(24000, true), "full_journey": true, "status": "", "retry": false, "history": history})
		await _settle()
		_check((page.find_child("PollenPlayTitle", true, false) as Label).text == "Pollen" and page.find_child("PollenPurchasesCard", true, false) == null and page.find_children("PollenPurchaseRow*", "", true, false).is_empty(), "The page is Pollen, with no purchases on it at %s" % size)
		_check(page.find_child("PollenTurnRow0", true, false).find_child("ChapterPicture", true, false) != null, "Two cards keep their chapter pictures at %s" % size)
		viewport.queue_free()
		await _settle()

## The page from Settings on a Google Play build while bundles sell: purchases
## in the history never show here, nor any money.
func _purchase_flow() -> void:
	var viewport := _viewport(SIZES[1])
	var host := Host.new()
	viewport.add_child(host)
	var flow := Flow.new(host)
	host.add_child(flow)
	host.pollen_client.answer = PollenHistory.checked(_with_purchases())
	PollenSurfaces.set_shared_for_tests(true, true)
	StoreCurrency.note(_offerings("USD"))
	flow.open_from_settings()
	await _settle()
	var texts := _texts(host.overlay)
	_check(host.overlay.find_child("PollenPurchasesCard", true, false) == null and not texts.any(func(text: String) -> bool: return text.contains("$") or text.contains("Google Play")) and texts.has("Pollen"),
		"The Pollen page from Settings lists no purchases and no money: " + str(texts))
	PollenSurfaces.set_shared_for_tests(null)
	viewport.queue_free()
	await _settle()

static func _texts(node: Node) -> Array:
	return node.find_children("*", "Label", true, false).filter(func(label: Label) -> bool: return label.is_visible_in_tree()).map(func(label: Label) -> String: return label.text)

func _settle() -> void:
	for frame in range(4): await process_frame

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
