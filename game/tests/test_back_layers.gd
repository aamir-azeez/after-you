extends SceneTree
## Android Back (presentation/back_layers.gd): one press closes the topmost thing open over a
## screen and nothing under it. Every card, sheet, list, picker and page the game opens over a
## screen is opened here over another open card, and a real Back is sent to the whole tree:
## - the first press closes that sheet alone (or takes the one step back inside it), the next
##   the card under it, and only then does the screen itself go back;
## - a hidden screen never answers, and two screens never answer one press;
## - the pages with a suite of their own are pressed there (Friends, the board, a profile, the
##   world picker in the hub, Explore, the chat bar and drawer).
## test_shared_paths.gd (back) keeps a new sheet or screen from going around it.
const BackLayers = preload("res://presentation/back_layers.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const Registry = preload("res://services/chapter_registry.gd")

## A screen as Main is: it goes back only when a press reaches it.
class Page extends Control:
	var backs := 0
	func _notification(what: int) -> void:
		if what == NOTIFICATION_WM_GO_BACK_REQUEST and BackLayers.reaches(self): backs += 1

var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	root.size = Vector2i(1280, 720)
	await _cards()
	await _lists_and_faces()
	await _pages()
	await _duel_pages()
	await _screens()
	print("BACK LAYERS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## One Back, as the phone sends it: every node in the tree hears it.
func _press() -> void:
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _settle()

func _settle() -> void:
	for frame in range(3): await process_frame

func _page() -> Page:
	var page := Page.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(page)
	return page

func _script(path: String) -> Variant: return load("res://presentation/" + path + ".gd")

## `open`: Callable(page) opens the sheet over it, awaited. `inner`: Callable(page) takes it a step further
## inside itself, so the first press only steps back.
func _sheet(name: String, open: Callable, inner: Callable = Callable()) -> void:
	var page := _page()
	InGameModal.open(page, "Under", "Under")
	await _settle()
	var under := BackLayers.top(page)
	await open.call(page)
	await _settle()
	var sheet := BackLayers.top(page)
	_check(sheet != null and sheet != under, "%s takes Back" % name)
	if inner.is_valid():
		await inner.call(page)
		await _settle()
		await _press()
		_check(BackLayers.top(page) == sheet, "%s: Back first steps back inside it" % name)
	await _press()
	# A short closing move may still play out; the press is spent all the same.
	for frame in range(120):
		if BackLayers.top(page) == under: break
		await process_frame
	_check(BackLayers.top(page) == under and page.backs == 0, "%s: one Back closes it and nothing under it" % name)
	await _press()
	_check(BackLayers.top(page) == null and page.backs == 0, "%s: the next closes the card it was over" % name)
	await _press()
	_check(page.backs == 1, "%s: then the screen goes back" % name)
	page.free()

func _nothing() -> void: pass

func _cards() -> void:
	await _sheet("A card", func(page: Control) -> void: InGameModal.open(page, "Card", "Card"))
	await _sheet("The quick chat list", func(page: Control) -> void:
		var opener := Button.new()
		page.add_child(opener)
		_script("quick_chat_picker").open_over(page, func(_args: Array) -> void: pass, opener),
		func(page: Control) -> void: _step_into_wait(page))
	await _sheet("Block", func(page: Control) -> void: _script("block_popup").open(page, "Sam", _nothing))
	await _sheet("Report", func(page: Control) -> void: _script("report_popup").open(page, {"name": "Sam", "send": func(_reason: String) -> bool: return true}))
	await _sheet("Report or block a message", func(page: Control) -> void: _script("typed_chat_safety").open(page, null, {"text": "Hello"}, "Sam", _nothing))
	await _sheet("The age question", func(page: Control) -> void: _script("typed_chat_age").new()._question(page, null))
	await _sheet("What's new", func(page: Control) -> void:
		_script("whats_new_card").open(page, _entry(), func() -> Array: return [_entry()], _nothing),
		func(page: Control) -> void: (page.find_child("WhatsNewEarlier", true, false) as Button).pressed.emit())
	await _sheet("Turning Fruits into Pollen", func(page: Control) -> void: _script("fruit_convert_sheet").open(page, {"pollen_per_fruit": 300, "step": 10}, 101, 24000, func(_count: int) -> void: pass))
	await _sheet("Buying Pollen", func(page: Control) -> void: _script("pollen_store_sheets").confirm(page, "pollen_1", "$1.99", 0, 100, true, _nothing))
	await _sheet("The Pollen receipt", func(page: Control) -> void: _script("pollen_store_sheets").receipt(page, {"bundle": "pollen_1", "pollen": 100, "first_gift": 0}, 200, "$1.99", _nothing))
	await _sheet("Purchases", func(page: Control) -> void: _script("pollen_purchases_view").open(page))
	await _sheet("The monthly Pollen card", func(page: Control) -> void: _script("pollen_grant_card").open(page, {"key": "grant:1790000000000:2", "amount": 4750, "next": 5000, "top": 12000, "months": 2}))
	await _sheet("Buying an item", func(page: Control) -> void: _script("wardrobe_sheets").confirm(page, "daisy", "Daisy", 100, 500, _nothing))
	await _sheet("Not enough Fruits", func(page: Control) -> void: _script("wardrobe_sheets").short_of(page, {"currency": "fruits", "cost": 10, "balance": 4, "offer": {}, "get_fruits": _nothing}))
	await _sheet("Not enough Pollen", func(page: Control) -> void: _script("wardrobe_sheets").short(page, "Daisy", "", 100, 40))
	await _sheet("Public duels, the first time", func(page: Control) -> void: _script("duels/public_sheets").first_time(page, _nothing))
	await _sheet("The community rules", func(page: Control) -> void: _script("duels/public_sheets").rules_entry(page, {}, _nothing, _nothing))
	await _sheet("Another player's card", func(page: Control) -> void: _script("duels/public_sheets").stranger(page, {"name": "Kite", "partner": false, "color": "peach", "over": false, "duel_id": "c".repeat(32)}, {}, {"add": _nothing, "mute": _nothing, "report": _nothing, "block": _nothing}))
	await _sheet("Match found", func(page: Control) -> void: _script("queue_kit").match_card(page, {"entry_id": "q1", "state": "matched", "levels": [Registry.RELAY], "match": {"match_id": "m1", "level": Registry.RELAY, "room_id": "R1", "duel_id": ""}}, "You and Maya", null, _nothing, _nothing))
	await _sheet("The username question", func(page: Control) -> void: _script("display_name_prompt").open(page, {"username": true, "edit": true, "own": {"choice": "typed", "name": "OldPip", "fold": true}}))
	await _sheet("The report warning", func(page: Control) -> void: _script("report_warning_card").show_over(page, "p1", 1000, "user://back-layers-warning.json"))
	DirAccess.remove_absolute("user://back-layers-warning.json")
	var resume: Node = _script("photo_resume_prompt").new()
	root.add_child(resume)
	await _sheet("Carry on with a photo", func(page: Control) -> void: resume.show_prompt(page, {"room_id": "A".repeat(22)}))
	resume.queue_free()

func _entry() -> Dictionary: return {"version": "0.9.1", "date": "2026-12-24", "highlights": [{"icon": "gift", "text": "A new line"}]}

## The quick chat list's "Wait N" line opens its second step.
func _step_into_wait(page: Control) -> void:
	var picker: Control = page.find_child("QuickChatPicker", true, false)
	var body: VBoxContainer = picker.find_child("QuickChatBody", true, false)
	_script("quick_chat_picker")._steps(picker, body, func(_args: Array) -> void: pass)

func _lists_and_faces() -> void:
	await _sheet("A drop-down list", func(page: Control) -> void:
		var button := OptionButton.new()
		for item: String in ["One", "Two"]: button.add_item(item)
		page.add_child(button)
		await process_frame
		_script("control_theme").open_choices(button))
	await _sheet("A room's menu", func(page: Control) -> void:
		var button := Button.new()
		button.custom_minimum_size = Vector2(60, 60)
		page.add_child(button)
		await process_frame
		var entries: Array[Dictionary] = [{"id": "leave", "title": "Leave"}]
		_script("room_card_menu").open(button, entries))
	await _sheet("The reaction faces", func(page: Control) -> void:
		var host := VBoxContainer.new()
		host.position = Vector2(400, 520)
		host.size = Vector2(566, 0)
		page.add_child(host)
		var row: Control = _script("end_reactions").attach(host, {"run": "a".repeat(64), "pick": true, "settings": {"reduced_motion": true}})
		await _settle()
		row.open_faces())
	await _sheet("A leaderboard celebration", func(page: Control) -> void:
		_script("leaderboard_celebration").open(page, {"entry_id": "B".repeat(22), "board": Runs.board_key(Registry.LIGHTHOUSE), "rank": 3, "ticks": 6300, "names": null, "gold_leaf": false, "partner": ""}, true))

func _pages() -> void:
	await _sheet("Your friend asks to play again", func(page: Control) -> void: page.add_child(_redo_screen()))
	await _sheet("Playing safely", func(page: Control) -> void:
		var client: RefCounted = load("res://services/safety_client.gd").new(null, func() -> Dictionary: return {"ready": false})
		page.add_child(_script("safety_screen").new(client, _nothing)))

func _redo_screen() -> Node:
	var screen: Node = _script("redo_screen").new()
	screen.client = RedoClient.new()
	return screen

class RedoClient extends RefCounted:
	var last_error := ""
	func _context() -> Dictionary: return {"room": "r"}
	func pending() -> Dictionary: return {}
	func view() -> Dictionary: return {"request": {"status": "pending"}}
	func can_accept() -> bool: return true
	func can_cancel() -> bool: return false
	func can_request() -> bool: return false
	func refresh() -> void: pass

## A duel page (duel_page_base.gd) with a card over it, over Duels.
func _duel_pages() -> void:
	var page := _page()
	var over: CanvasLayer = _script("duels/duel_page_base").new()
	BackLayers.add(over, over.close)
	page.add_child(over)
	await _settle()
	over.sheet("Question", "Question")
	await _settle()
	await _press()
	_check(is_instance_valid(over) and BackLayers.top(page) == over and page.backs == 0, "Back closes the card on a duel page and keeps the page")
	await _press()
	_check(BackLayers.top(page) == null and page.backs == 0, "then the page, and keeps Duels")
	page.free()

func _screens() -> void:
	# A card over the screen a hidden one lies under: the hidden one never answers, nor its cards.
	var hidden := _page()
	InGameModal.open(hidden, "Buried", "Buried")
	var shown := _page()
	hidden.visible = false
	await _settle()
	var buried := hidden.get_node("Buried")
	await _press()
	_check(shown.backs == 1 and hidden.backs == 0 and is_instance_valid(buried) and not buried.is_queued_for_deletion(), "A hidden screen and its cards never take Back")
	# Two shown screens, one over the other: one press, one answer.
	hidden.visible = true
	buried.free()
	await _press()
	_check(shown.backs + hidden.backs == 2, "One press is answered by one screen")
	hidden.free()
	# The highest layer wins over the later one in the tree.
	var high := CanvasLayer.new()
	high.layer = 9
	shown.add_child(high)
	var area := Control.new()
	high.add_child(area)
	var top := InGameModal.open(area, "High", "High")
	InGameModal.open(shown, "Low", "Low")
	await _settle()
	_check(BackLayers.top(shown) == top, "The card drawn on top closes first")
	top.free()
	shown.get_node("Low").free()
	# A card on another screen (its own viewport) lies over nothing here, however high it draws.
	var other := SubViewport.new()
	root.add_child(other)
	var raised := CanvasLayer.new()
	raised.layer = 9
	other.add_child(raised)
	var there := Control.new()
	raised.add_child(there)
	var away := InGameModal.open(there, "Away", "Away")
	await _settle()
	var backs := shown.backs
	_check(BackLayers.top(shown, true) == null, "A card on another screen is not over this one")
	await _press()
	_check(shown.backs == backs + 1 and is_instance_valid(away) and not away.is_queued_for_deletion(), "so Back reaches the screen and leaves that card open")
	other.free()
	shown.free()
	_check(BackLayers.top(root) == null and not BackLayers.close_top(root), "With nothing open there is nothing to close")
