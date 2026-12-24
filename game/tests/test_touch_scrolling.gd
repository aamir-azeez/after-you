extends SceneTree
## Touch drag versus tap across the app's scrolling lists and its themed
## dropdowns. A drag that starts on a control inside a list scrolls that list
## and never activates the control; a short tap still activates it once.
## Input goes through real viewport routing: on the root window, screen touches
## enter through Input.parse_input_event and the engine's own mouse emulation;
## for the full app inside a SubViewport, the same mouse-then-touch event pairs
## are pushed in the order the engine produces them. Turning on
## Input.emulate_touch_from_mouse makes this headless display report a
## touchscreen, which enables ScrollContainer's native drag handling.

const BackLayers = preload("res://presentation/back_layers.gd")
const Changelog = preload("res://services/changelog.gd")
const Main = preload("res://main.gd")
const Storage = preload("res://services/local_save.gd")
const FakeApi = preload("res://tests/fake_rooms_api.gd")
const Hub = preload("res://presentation/room_hub_screen.gd")
const WorldPicker = preload("res://presentation/world_picker.gd")
const Driver = preload("res://tests/world_picker_driver.gd")
const Friends = preload("res://presentation/friends_screen.gd")
const Controls = preload("res://presentation/control_theme.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Thumbs = preload("res://services/chapter_thumbnail_catalog.gd")
const Licenses = preload("res://services/licenses.gd")
const FRIENDS_OWNER := "OOOOOOOOOOOOOOOOOOOOOO"

class Inbox extends RefCounted:
	var rooms: Array = []
	func view() -> Dictionary: return {"rooms": rooms, "stale": false, "error": ""}
	func unread(_room: Dictionary) -> bool: return false
	func confirm_room_rendered(_version: int, _id: String) -> bool: return false
	func refresh() -> bool: return true

class FriendsStub extends RefCounted:
	var last_code := ""
	func hint(_granted: bool) -> void: pass
	var busy := false
	var last_error := ""
	var page: Dictionary = {}
	func context() -> Dictionary: return {"base_url": "https://friends.invalid", "player_id": "OOOOOOOOOOOOOOOOOOOOOO"}
	func view() -> Dictionary: return page
	func refresh_due(_manual: bool = false) -> bool: return false
	func refresh_wait_ms(_manual: bool = false) -> int: return 0
	func join_wait_ms() -> int: return 0
	func refresh(_manual: bool = false) -> bool: return true

class NicknameStub extends RefCounted:
	func display_name(_server: String, _owner: String, friend: String, _fallback: String = "") -> String: return "Pal " + friend.substr(0, 2)
	func nickname(_server: String, _owner: String, _friend: String) -> String: return ""

class SharedStub extends RefCounted:
	var listed: Array = []
	func rooms() -> Array: return listed
	func memories(_key: String, _local: bool = false) -> Array: return [{"id": "kept"}]
	func updated_at(_room: Dictionary) -> int: return 0

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var original_touch_emulation := Input.emulate_touch_from_mouse
	Input.emulate_touch_from_mouse = true
	var can_drag := DisplayServer.is_touchscreen_available()
	_check(can_drag, "This display reports a touchscreen once touch emulation is on; drag gestures are exercised")
	if can_drag:
		await _adoption()
		await _hub()
		await _friends()
		await _app()
	Input.emulate_touch_from_mouse = original_touch_emulation
	_check(Input.emulate_touch_from_mouse == original_touch_emulation, "Restore the process input setting")
	print("AFTER YOU TOUCH SCROLLING: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _adoption() -> void:
	# A synthetic list proves the shared helper on its own: rows added after it
	# runs still pass drags up, including through a panel card, while a text
	# field keeps its own gestures.
	var host := Control.new()
	host.size = Vector2(1280, 720)
	host.theme = Theme.new()
	host.theme.default_font = preload("res://assets/fonts/nunito.ttf")
	host.theme.default_font_size = 20
	Controls.install_buttons(host.theme)
	root.add_child(host)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(100, 100)
	scroll.size = Vector2(600, 320)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	host.add_child(scroll)
	Controls.touch_scroll(scroll)
	Controls.touch_scroll(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var taps := [0]
	var cards: Array[PanelContainer] = []
	var buttons: Array[Button] = []
	var labels: Array[Label] = []
	for index: int in range(10):
		var card := PanelContainer.new()
		list.add_child(card)
		var row := HBoxContainer.new()
		card.add_child(row)
		var label := Label.new()
		label.text = "Row %d" % index
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var button := Button.new()
		button.text = "Open %d" % index
		button.custom_minimum_size = Vector2(140, 52)
		button.pressed.connect(func(): taps[0] += 1)
		row.add_child(button)
		cards.append(card)
		buttons.append(button)
		labels.append(label)
	var field := LineEdit.new()
	list.add_child(field)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 40
	list.add_child(spacer)
	await _settle()
	var adopted := true
	for control: Control in cards + buttons:
		adopted = adopted and control.mouse_filter == Control.MOUSE_FILTER_PASS
	_check(adopted and spacer.mouse_filter == Control.MOUSE_FILTER_PASS, "Rows added after touch_scroll pass drags up, including panel cards and spacers")
	_check(field.mouse_filter == Control.MOUSE_FILTER_STOP, "A text field inside the list keeps its own gestures")
	_check(scroll.child_entered_tree.get_connections().size() == 1, "Repeated touch_scroll calls do not stack watchers")
	_check(scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page, "The synthetic list overflows")
	await _drag(root, buttons[1].get_global_rect().get_center(), Vector2(0, -120))
	_check(scroll.scroll_vertical > 0 and taps[0] == 0, "Touch drag from a button inside a panel card scrolls without pressing it")
	await _rest(scroll)
	var before := scroll.scroll_vertical
	await _drag(root, labels[3].get_global_rect().get_center(), Vector2(0, -90))
	_check(scroll.scroll_vertical > before and taps[0] == 0, "Touch drag from a card's text scrolls the list")
	await _rest(scroll)
	scroll.scroll_vertical = 0
	await _settle()
	await _tap(root, buttons[0].get_global_rect().get_center())
	_check(taps[0] == 1, "A short touch tap still presses the button exactly once")
	# Negative control: the panel's default STOP filter blocks the same drag.
	cards[2].mouse_filter = Control.MOUSE_FILTER_STOP
	await _drag(root, labels[2].get_global_rect().get_center(), Vector2(0, -120))
	_check(scroll.scroll_vertical == 0, "Restoring a panel's STOP filter reproduces the blocked drag")
	cards[2].mouse_filter = Control.MOUSE_FILTER_PASS
	host.queue_free()
	await _settle()


func _hub() -> void:
	var inbox := Inbox.new()
	var keys: Array = Registry.keys()
	for index: int in range(8):
		var key: String = keys[index % keys.size()]
		inbox.rooms.append({"api_version": 2, "room_id": "room-%d" % index, "chapter_key": key, "chapter_title": str(Registry.descriptor(key).title), "member_ids": ["me", "friend"], "status": "your_turn" if index % 2 == 0 else "waiting_for_their_turn", "part": 1, "stage_count": 2})
	# The fixture keeps the hub's minimal chapter shape: key, title and stage count.
	var chapters: Array[Dictionary] = []
	for key: String in keys:
		chapters.append({"key": key, "title": str(Registry.descriptor(key).title), "stage_count": 2})
	var hub := Hub.new()
	hub.client = inbox
	hub.set_chapters(chapters)
	hub.display_name = func(member: String) -> String: return "" if member == "me" else "Sam"
	hub.thumbnail_for = func(key: String) -> String: return Thumbs.path(key)
	var opened := [0]
	var hosted: Array = []
	var picked: Array[String] = []
	hub.room_open_requested.connect(func(_room: Dictionary, _source: Control): opened[0] += 1)
	hub.host_requested.connect(func(key: String, _visibility: String, _source: Control): hosted.append(key))
	hub.chapter_picked.connect(func(key: String): picked.append(key))
	root.add_child(hub)
	await _settle()
	await _settle()
	var choice: Button = hub._chapter_choice
	_check(hub.find_children("*", "OptionButton", true, false).is_empty() and choice != null and choice.text == str(chapters[0].title), "The hub names its chapter on a button instead of a dropdown")
	_check(choice.mouse_filter == Control.MOUSE_FILTER_PASS and choice.size.y >= 48.0, "The chapter button passes drags up and keeps a full touch target")
	# Tap: the world picker replaces the hub as a page, open at the current chapter.
	await _tap(root, choice.get_global_rect().get_center())
	await _settle()
	await _settle()
	var page: Control = hub._picker_page
	var picker: Control = hub._picker
	_check(page != null and page.visible and not hub._layout.visible and picker != null and picker.get_script() == WorldPicker, "A tap opens the world picker as a page")
	if picker == null:
		hub.queue_free()
		return
	var rows: Array = picker.rows
	var families := {}
	for item: Dictionary in chapters: families[str(item.key).get_slice("@", 0)] = true
	_check(rows.size() == families.size(), "One line per chapter")
	_check(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(picker.get_global_rect()), "The picker fits the window")
	var scroll: ScrollContainer = picker._scroll
	var bar := scroll.get_v_scroll_bar()
	_check(bar.max_value > bar.page, "Long chapter lists scroll inside the picker")
	var buttons_ok := true
	for row: Control in rows:
		var play := Driver.button(picker, str(row.get_meta("chapter_key")))
		buttons_ok = buttons_ok and play != null and play.get_meta("completion_variant") == "friend" and play.accessibility_name.ends_with(" · Host a room")
	_check(buttons_ok, "Every line has one friend-marked button")
	picker.select_chapter(-1)
	await _settle()
	# Drag over a line head: the list scrolls and nothing is chosen.
	var first_head := (rows[0] as Control).find_child("ChapterLine", true, false) as Button
	scroll.scroll_vertical = 0
	await _settle()
	await _drag(root, first_head.get_global_rect().get_center(), Vector2(0, -120))
	_check(scroll.scroll_vertical > 0, "A touch drag that starts on a chapter line scrolls the picker")
	_check(page.visible and picked.is_empty() and hub.selected_key() == str(chapters[0].key), "That drag keeps the picker open and chooses nothing")
	await _rest(scroll)
	var mouse_before := scroll.scroll_vertical
	await _mouse_drag(root, scroll.get_global_rect().get_center(), Vector2(0, 80))
	_check(scroll.scroll_vertical < mouse_before and picked.is_empty() and page.visible, "A mouse-emulated drag scrolls the picker back without choosing")
	await _rest(scroll)
	# Tap a fully visible line other than the current one, then its button.
	var target: Control = null
	for row: Control in rows:
		var head := row.find_child("ChapterLine", true, false) as Control
		if row.get_meta("chapter_key") != hub.selected_key() and scroll.get_global_rect().grow(0.5).encloses(head.get_global_rect()): target = row; break
	_check(target != null, "A different chapter line is fully visible")
	if target != null:
		var key := str(target.get_meta("chapter_key"))
		await _tap(root, (target.find_child("ChapterLine", true, false) as Control).get_global_rect().get_center())
		await _settle()
		_check(picked.is_empty() and page.visible, "A tap on a line only opens it")
		var play := target.find_child("WorldPlay", true, false) as Button
		scroll.ensure_control_visible(play)
		await _settle()
		await _tap(root, play.get_global_rect().get_center())
		await _settle()
		_check(picked == [key] and hub.selected_key() == key, "A short tap on its button chooses that chapter once")
		_check(hub._hero_title.text == str(Registry.descriptor(key).title) and choice.text == hub._hero_title.text, "The hub picture and button follow the chosen chapter")
		_check(not page.visible and hub._layout.visible, "Choosing returns to the hub")
	# Reopening starts at the current chapter, its line open and whole in view.
	await _tap(root, choice.get_global_rect().get_center())
	await _settle()
	await _settle()
	picker = hub._picker
	scroll = picker._scroll
	var current: Control = picker.row_for(hub.selected_key())
	_check(page.visible and current != null and picker.rows[picker.selected] == current, "The reopened picker has the current chapter open")
	_check(current != null and scroll.get_global_rect().grow(0.5).encloses(current.get_global_rect()), "The reopened picker starts at the current chapter")
	# Back, Escape and Android Back close it without choosing.
	var back := _find_button(page, "Back")
	await _tap(root, back.get_global_rect().get_center())
	await _settle()
	_check(not page.visible and picked.size() == 1, "The page Back returns to the hub without choosing")
	await _tap(root, choice.get_global_rect().get_center())
	await _settle()
	_action("ui_cancel", true)
	_action("ui_cancel", false)
	await _settle()
	_check(not page.visible and hub._layout.visible, "ui_cancel closes the picker")
	await _tap(root, choice.get_global_rect().get_center())
	await _settle()
	BackLayers.close_top(root)
	await _settle()
	_check(not page.visible and picked.size() == 1 and is_instance_valid(hub), "Android Back closes the picker without choosing and keeps the hub")
	# Keyboard and gamepad: accept opens it with focus on the current chapter,
	# and accepting a chapter chooses it and returns focus to the button.
	choice.grab_focus()
	_action("ui_accept", true)
	_action("ui_accept", false)
	await _settle()
	await _settle()
	var focused := root.gui_get_focus_owner()
	_check(page.visible and focused != null and focused.name == "ChapterLine", "ui_accept opens the picker with focus on the current chapter line")
	var next := root.gui_get_focus_owner()
	for step in range(3):
		if next != null and next.name == "WorldPlay": break
		_action("ui_down", true)
		_action("ui_down", false)
		await _settle()
		next = root.gui_get_focus_owner()
	_check(next != null and next != focused and next.name == "WorldPlay", "Arrow keys move on to the opened chapter button")
	_action("ui_accept", true)
	_action("ui_accept", false)
	await _settle()
	_check(next != null and hub.selected_key() == str(next.get_meta("completion_chapter")) and not page.visible and choice.has_focus(), "Accept chooses the focused chapter and focus returns to the chapter button")
	_check(hosted.is_empty(), "Choosing never hosts by itself")
	var host_button: Button = null
	for button: Button in hub._right_column.find_children("*", "Button", true, false):
		if button.text == "Host a room": host_button = button
	host_button.pressed.emit()
	_check(hosted == [hub.selected_key()], "Host a room hosts the chosen chapter")
	# A drag that starts on the chapter button scrolls the host column and
	# leaves the picker closed. Extra content makes the column overflow.
	var filler := Control.new()
	filler.custom_minimum_size.y = 420
	hub._right_column.add_child(filler)
	await _settle()
	var column := hub._right_scroll
	column.scroll_vertical = 0
	await _settle()
	_check(column.get_v_scroll_bar().max_value > column.get_v_scroll_bar().page, "The host column overflows for the drag check")
	_check(column.get_global_rect().encloses(choice.get_global_rect()), "The chapter button is visible in the host column")
	await _drag(root, choice.get_global_rect().get_center(), Vector2(0, -100))
	_check(column.scroll_vertical > 0 and not page.visible, "A touch drag from the chapter button scrolls the host column and opens nothing")
	await _rest(column)
	column.ensure_control_visible(host_button)
	await _settle()
	var column_before := column.scroll_vertical
	var hosted_before := hosted.size()
	await _drag(root, host_button.get_global_rect().get_center(), Vector2(0, 80 if column_before > 0 else -80))
	_check(column.scroll_vertical != column_before and hosted.size() == hosted_before, "A drag from Host a room scrolls the column without hosting")
	await _rest(column)
	column.scroll_vertical = 0
	await _settle()
	await _mouse_drag(root, choice.get_global_rect().get_center(), Vector2(0, -100))
	_check(column.scroll_vertical > 0 and not page.visible, "A mouse-emulated drag from the chapter button behaves the same")
	await _rest(column)
	hub._right_column.remove_child(filler)
	filler.queue_free()
	column.scroll_vertical = 0
	await _settle()
	# Layout holds at phone sizes, with the picker inside the safe margins.
	for size: Vector2i in [Vector2i(1560, 720), Vector2i(1280, 720), Vector2i(800, 360)]:
		root.size = size
		await _settle()
		hub.open_chapter_picker()
		await _settle()
		await _settle()
		# The window stretch keeps a short landscape screen wide in layout units.
		var screen := root.get_visible_rect()
		picker = hub._picker
		var inside := picker.get_global_rect()
		back = _find_button(hub._picker_page, "Back")
		_check(screen.encloses(inside) and screen.encloses(back.get_global_rect()) and back.get_global_rect().position.y >= inside.position.y and back.get_global_rect().end.y <= inside.end.y, "The picker and its Back fit at " + str(size))
		var overflow := false
		for row: Control in picker.rows:
			overflow = overflow or row.get_global_rect().end.x > inside.end.x + 0.5
		_check(not overflow, "Lines stay inside the picker at " + str(size))
		hub.close_chapter_picker()
	root.size = Vector2i(1280, 720)
	await _settle()
	# Rooms list: drags from a card's text and from its action scroll the list.
	var rooms := hub._rooms_scroll
	_check(rooms.get_v_scroll_bar().max_value > rooms.get_v_scroll_bar().page, "Eight rooms overflow the rooms list")
	var heading: Label = null
	for label: Label in hub._rooms_list.find_children("*", "Label", true, false):
		if rooms.get_global_rect().encloses(label.get_global_rect()) and label.get_theme_font_size("font_size") == 22: heading = label; break
	if heading != null:
		await _drag(root, heading.get_global_rect().get_center(), Vector2(0, -100))
		_check(rooms.scroll_vertical > 0 and opened[0] == 0, "A drag from a room card's title scrolls the rooms list")
	await _rest(rooms)
	var room_button: Button = null
	for button: Button in hub._rooms_list.find_children("*", "Button", true, false):
		if rooms.get_global_rect().encloses(button.get_global_rect()) and not button.disabled: room_button = button; break
	var rooms_before := rooms.scroll_vertical
	await _drag(root, room_button.get_global_rect().get_center(), Vector2(0, 90))
	_check(rooms.scroll_vertical < rooms_before and opened[0] == 0, "A drag from a room's action scrolls without opening the room")
	await _rest(rooms)
	await _tap(root, room_button.get_global_rect().get_center())
	_check(opened[0] == 1, "A short tap on that action opens the room once")
	hub.queue_free()
	await _settle()


func _friends() -> void:
	var stub := FriendsStub.new()
	var friends: Array = []
	for index: int in range(8):
		friends.append({"player_id": "F%d" % index + "Q".repeat(20), "status": "accepted", "online": index % 2 == 0, "join_available": false, "request_id": ""})
	stub.page = {"friends": friends, "friend_code": "ABCD1234", "shared_room": null}
	var screen: CanvasLayer = Friends.new()
	screen.client = stub
	screen.nickname_store = NicknameStub.new()
	var closes := [0]
	screen.closed.connect(func(): closes[0] += 1)
	root.add_child(screen)
	await _settle()
	await _settle()
	var outer: ScrollContainer = screen._scroll
	var inner: ScrollContainer = null
	for node: Node in outer.find_children("*", "ScrollContainer", true, false): inner = node
	_check(inner != null, "The friend list scrolls inside the page")
	if inner == null:
		screen.queue_free()
		return
	_check(inner.get_v_scroll_bar().max_value > inner.get_v_scroll_bar().page, "Eight friends overflow the friend list")
	var name_label: Label = null
	for label: Label in inner.find_children("*", "Label", true, false):
		if label.text == "Pal " + str(friends[1].player_id).substr(0, 2) and inner.get_global_rect().encloses(label.get_global_rect()): name_label = label; break
	_check(name_label != null, "A friend's name is visible")
	if name_label != null:
		var card := _panel_ancestor(name_label)
		_check(card != null and card.mouse_filter == Control.MOUSE_FILTER_PASS, "Friend cards pass drags up to their list")
		await _drag(root, name_label.get_global_rect().get_center(), Vector2(0, -100))
		_check(inner.scroll_vertical > 0 and screen._remove.is_empty() and closes[0] == 0, "A drag from a friend's name scrolls the friend list")
		await _rest(inner)
		inner.scroll_vertical = 0
		await _settle()
		# Negative control: the card's former STOP filter blocks that drag.
		if card != null:
			card.mouse_filter = Control.MOUSE_FILTER_STOP
			await _drag(root, name_label.get_global_rect().get_center(), Vector2(0, -100))
			_check(inner.scroll_vertical == 0, "The former STOP card reproduces the blocked friend-list drag")
			card.mouse_filter = Control.MOUSE_FILTER_PASS
	# A drag that starts on a friend's code also scrolls, and copies nothing.
	var copies: Array = []
	screen.clipboard_copy = func(text: String) -> void: copies.append(text)
	var row_code: Button = null
	for button: Button in inner.find_children("FriendRowCode", "Button", true, false):
		if inner.get_global_rect().encloses(button.get_global_rect()): row_code = button; break
	_check(row_code != null and row_code.mouse_filter == Control.MOUSE_FILTER_PASS, "A friend's code is a pass-through tap target")
	if row_code != null:
		inner.scroll_vertical = 0
		await _settle()
		await _drag(root, row_code.get_global_rect().get_center(), Vector2(0, -100))
		_check(inner.scroll_vertical > 0 and copies.is_empty(), "A drag from a friend's code scrolls the friend list without copying")
		await _rest(inner)
		inner.scroll_vertical = 0
		await _settle()
	# The page itself scrolls from a drag on the code card when it overflows.
	var content: Control = screen._content
	content.custom_minimum_size.y = outer.size.y + 360.0
	await _settle()
	_check(outer.get_v_scroll_bar().max_value > outer.get_v_scroll_bar().page, "The Friends page overflows for the drag check")
	var code_label: Label = null
	for label: Label in outer.find_children("*", "Label", true, false):
		if label.text == "Your friend code": code_label = label
	if code_label != null:
		outer.ensure_control_visible(code_label)
		await _settle()
		var page_before := outer.scroll_vertical
		await _drag(root, code_label.get_global_rect().get_center(), Vector2(0, -100 if page_before == 0 else 100))
		_check(outer.scroll_vertical != page_before, "A drag from the friend-code card scrolls the Friends page")
	await _rest(outer)
	outer.scroll_vertical = 0
	await _settle()
	# A short tap on a row action still works.
	var remove: Button = null
	for button: Button in inner.find_children("*", "Button", true, false):
		if button.tooltip_text == "Remove friend" and inner.get_global_rect().encloses(button.get_global_rect()): remove = button; break
	_check(remove != null, "A Remove friend action is visible")
	if remove != null:
		await _tap(root, remove.get_global_rect().get_center())
		_check(not screen._remove.is_empty(), "A short tap on Remove friend opens its confirmation")
	screen.close()
	await _settle()


func _panel_ancestor(node: Node) -> PanelContainer:
	var parent := node.get_parent()
	while parent != null:
		if parent is PanelContainer: return parent
		parent = parent.get_parent()
	return null


func _app() -> void:
	var path := "user://touch-scrolling-" + Crypto.new().generate_random_bytes(8).hex_encode() + ".json"
	var storage := Storage.new(path)
	storage.data.settings.haptics = false
	# A save from a launch after the one-time settings change (LocalSave.settle_settings), so startup writes nothing.
	storage.data[Storage.SETTINGS_MIGRATION_KEY] = Storage.SETTINGS_MIGRATION
	storage.data[Changelog.TIP_KEY] = Changelog.current_version()  # the What's new tip already shown, so startup writes nothing
	_check(storage.flush(), "Prepare an isolated muted save")
	var saved_bytes := FileAccess.get_file_as_string(path)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 540)
	viewport.handle_input_locally = true
	root.add_child(viewport)
	var app := Main.new()
	app.saves = storage
	viewport.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	var api := FakeApi.new()
	app.add_child(api)
	app.api = api
	app.identity_loading = false
	await _settle()
	await _account(app, viewport, api)
	viewport.size = Vector2i(1280, 720)
	await _settle()
	await _settings(app, viewport)
	await _settings_tiles(app, viewport)
	await _licenses(app, viewport)
	await _room_selector(app, viewport)
	_check(FileAccess.get_file_as_string(path) == saved_bytes, "Gestures never modify the isolated save on disk")
	viewport.queue_free()
	await _settle()
	await create_timer(0.15).timeout
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(path + suffix)


func _account(app: Node, viewport: SubViewport, api: Node) -> void:
	app.settings_flow.show_settings("account")
	await _settle()
	await _settle()
	_check(app.settings_flow.showing("account"), "Account & recovery opens")
	var scroll := app.overlay.find_child("SettingsRows", true, false) as ScrollContainer
	_check(scroll != null and scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page, "Account & recovery overflows its panel at this height")
	if scroll == null: return
	var passing := true
	for button: BaseButton in scroll.find_children("*", "BaseButton", true, false):
		passing = passing and button.mouse_filter == Control.MOUSE_FILTER_PASS
	_check(passing, "Every Account & recovery action passes drags to its panel")
	var hosting := scroll.find_child("hosting_access", true, false) as Button
	_check(hosting != null and scroll.get_global_rect().encloses(hosting.get_global_rect()), "Check hosting access is visible")
	if hosting == null: return
	var calls: int = api.calls.size()
	await _drag(viewport, hosting.get_global_rect().get_center(), Vector2(0, -120))
	_check(scroll.scroll_vertical > 0, "A touch drag from an account action scrolls the panel")
	_check(app.settings_flow.showing("account") and api.calls.size() == calls and is_instance_valid(scroll) and scroll.is_inside_tree(), "That drag does not run the action")
	await _rest(scroll)
	scroll.scroll_vertical = 0
	await _settle()
	hosting.mouse_filter = Control.MOUSE_FILTER_STOP
	await _drag(viewport, hosting.get_global_rect().get_center(), Vector2(0, -120))
	_check(scroll.scroll_vertical == 0 and app.settings_flow.showing("account"), "The former STOP action reproduces the owner's blocked Account drag")
	hosting.mouse_filter = Control.MOUSE_FILTER_PASS
	await _mouse_drag(viewport, hosting.get_global_rect().get_center(), Vector2(0, -120))
	_check(scroll.scroll_vertical > 0 and app.settings_flow.showing("account"), "A mouse-emulated drag from the action scrolls too")
	await _rest(scroll)
	var details := scroll.find_child("recovery_details", true, false) as Button
	scroll.ensure_control_visible(details)
	await _settle()
	await _tap(viewport, details.get_global_rect().get_center())
	var box: VBoxContainer = app.settings_flow.detail("recovery_details")
	_check(app.settings_flow.showing("account") and box != null and box.visible, "A short tap still opens recovery details, in place")


func _settings(app: Node, viewport: SubViewport) -> void:
	app.settings_flow.show_settings("account")
	await _settle()
	var scroll := app.overlay.find_child("SettingsRows", true, false) as ScrollContainer
	var rail := app.overlay.find_child("SettingsRail", true, false) as ScrollContainer
	_check(scroll != null and rail != null and app.overlay.find_children("*", "ScrollContainer", true, false).size() == 2, "Settings scrolls its rail and its panel, nothing else")
	if scroll == null: return
	var delete := scroll.find_child("delete_identity", true, false) as Button
	_check(delete != null and delete.mouse_filter == Control.MOUSE_FILTER_PASS, "Settings rows pass drags to the panel")
	if delete == null: return
	scroll.ensure_control_visible(delete)
	await _settle()
	var before := scroll.scroll_vertical
	_check(before > 0, "Delete online identity sits below the first screen of Account & recovery")
	await _drag(viewport, delete.get_global_rect().get_center(), Vector2(0, 110))
	_check(scroll.scroll_vertical < before and app.settings_flow.showing("account"), "A drag from a settings row scrolls without acting")
	await _rest(scroll)
	scroll.ensure_control_visible(delete)
	await _settle()
	await _tap(viewport, delete.get_global_rect().get_center())
	_check(app.mode == "account" and _find_button(app.overlay, "Keep my identity") != null, "A short tap on the row still acts: Delete asks first")


## A Settings page longer than its panel (a temporary fixture of eight more
## switches and three rows): a drag that starts on a tile scrolls the panel
## and never flips the tile; Done and the rail stay put. (test_settings taps.)
func _settings_tiles(app: Node, viewport: SubViewport) -> void:
	app.settings_flow.show_settings("play")
	await _settle()
	var keys := ["haptics", "skip_waits", "reduced_motion", "assistance", "left_handed", "photo_prompts", "share_online_status"]
	for index: int in range(keys.size()):
		app.settings_flow._rows.append({"id": "long_%d" % index, "category": "play", "kind": "toggle", "label": "Long page switch %d" % index, "note": "A switch on a long page", "key": keys[index], "icon": preload("res://assets/ui/settings/haptics.svg")})
	for index: int in range(3):
		app.settings_flow._rows.append({"id": "long_row_%d" % index, "category": "play", "kind": "link", "label": "Long page row %d" % index, "open": func(): pass})
	app.settings_flow._select("play")
	await _settle()
	var scroll := app.overlay.find_child("SettingsRows", true, false) as ScrollContainer
	var tile := scroll.find_child("long_0", true, false) as CheckButton
	scroll.ensure_control_visible(tile)
	await _settle()
	scroll.scroll_vertical = maxi(0, scroll.scroll_vertical - 1)
	await _settle()
	var was := tile.button_pressed
	var saved: Dictionary = app.saves.data.settings.duplicate(true)
	var done := (app.overlay.find_child("SettingsDone", true, false) as Control).get_global_rect()
	var rail := (app.overlay.find_child("category_play", true, false) as Control).get_global_rect()
	var before := scroll.scroll_vertical
	await _drag(viewport, tile.get_global_rect().get_center(), Vector2(0, -120))
	_check(scroll.scroll_vertical > before, "A drag from a Settings tile scrolls the panel")
	_check(tile.button_pressed == was and app.saves.data.settings == saved, "That drag never flips the tile")
	_check((app.overlay.find_child("SettingsDone", true, false) as Control).get_global_rect() == done and (app.overlay.find_child("category_play", true, false) as Control).get_global_rect() == rail, "Done and the rail stay put while the panel scrolls")
	await _rest(scroll)
	await _settings_spirit(app, viewport, scroll)


## The header spirit turns under a drag that starts on it, and that drag
## never scrolls the panel or the rail; a drag that starts on the panel never
## turns it. The rail and Done still answer afterwards.
func _settings_spirit(app: Node, viewport: SubViewport, scroll: ScrollContainer) -> void:
	var spirit := app.overlay.find_child("SettingsSpirit", true, false) as Control
	var rail := app.overlay.find_child("SettingsRail", true, false) as ScrollContainer
	_check(spirit != null and rail != null and scroll.scroll_vertical > 0, "The header spirit is on the page and the panel is part way down")
	if spirit == null or rail == null: return
	var rows := scroll.scroll_vertical
	var rail_at := rail.scroll_vertical
	var tile := scroll.find_child("long_0", true, false) as CheckButton
	var was := tile.button_pressed
	var center := spirit.get_global_rect().get_center()
	await _drag(viewport, center, Vector2(90, 120))
	_check(not is_zero_approx(spirit.turn.offset), "A touch drag that starts on the spirit turns it")
	_check(not spirit.turn.dragging(), "and lets go on release")
	_check(scroll.scroll_vertical == rows and rail.scroll_vertical == rail_at, "That drag scrolls neither the panel nor the rail")
	_check(tile.button_pressed == was and app.settings_flow.showing("play"), "and acts on nothing else")
	var turned: float = spirit.turn.offset
	await _mouse_drag(viewport, center, Vector2(-60, 40))
	_check(spirit.turn.offset != turned and scroll.scroll_vertical == rows, "A mouse drag on the spirit turns it too, without scrolling")
	turned = spirit.turn.offset
	await _drag(viewport, tile.get_global_rect().get_center(), Vector2(120, 110))
	_check(spirit.turn.offset == turned, "A drag that starts on the panel does not turn the spirit")
	await _rest(scroll)
	await _tap(viewport, (app.overlay.find_child("category_everyday", true, false) as Control).get_global_rect().get_center())
	_check(app.settings_flow.showing("everyday"), "The rail still opens a category after the spirit turns")
	await _tap(viewport, (app.overlay.find_child("SettingsDone", true, false) as Control).get_global_rect().get_center())
	_check(not app.settings_flow.is_open(), "Done still leaves Settings")


func _licenses(app: Node, viewport: SubViewport) -> void:
	# The list the owner reported as working uses the same path.
	app.settings_flow.show_licenses()
	await _settle()
	var scroll := app.overlay.find_child("SettingsRows", true, false) as ScrollContainer
	if scroll == null:
		_check(false, "Licenses has its scrolling list")
		return
	var row := scroll.find_child("license_2", true, false) as Button
	scroll.ensure_control_visible(row)
	await _settle()
	var before := scroll.scroll_vertical
	await _drag(viewport, row.get_global_rect().get_center(), Vector2(0, -110))
	_check(scroll.scroll_vertical > before and app.settings_flow.showing("about"), "A drag from a license row scrolls the list")
	await _rest(scroll)
	row = scroll.find_child("license_0", true, false) as Button
	scroll.ensure_control_visible(row)
	await _settle()
	await _tap(viewport, row.get_global_rect().get_center())
	_check(app.mode == "license_text", "A short tap still opens a license")


func _room_selector(app: Node, viewport: SubViewport) -> void:
	# "Choose another room" uses the same themed selector. It is built here in a
	# scrolling card with enough rows to overflow; its own room switch is
	# replaced by a counter so only the gesture is observed.
	var shared := SharedStub.new()
	# Chapter rooms are listed for a signed-in player.
	app.identity_read_state = app.IdentityReadState.LOADED
	app.api.player_id = "H".repeat(22)
	app.api.device_token = "synthetic-token"
	for index: int in range(12):
		shared.listed.append({"family": "chapter", "room_id": "R%021d" % index, "title": "Room %d" % index, "host_id": "host", "guest_id": "guest"})
	app.shared_replays = shared
	app.replays_flow.replay_partner_label = func(_friend: String) -> String: return "Sam"
	var list: VBoxContainer = app._scroll_list(app._card(700))
	app.replays_flow._add_shared_room_selector(list)
	var fillers := [0]
	for index: int in range(6):
		list.add_child(app._button("Filler %d" % index, func(): fillers[0] += 1, false))
	await _settle()
	var options: Array[Node] = list.find_children("*", "OptionButton", true, false)
	_check(options.size() == 1, "The room selector is built")
	if options.size() != 1: return
	var option := options[0] as OptionButton
	for connection: Dictionary in option.item_selected.get_connections(): option.item_selected.disconnect(connection.callable)
	var chosen: Array[int] = []
	option.item_selected.connect(func(index: int): chosen.append(index))
	var scroll := list.get_parent() as ScrollContainer
	_check(scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page, "The selector's card list overflows")
	await _drag(viewport, option.get_global_rect().get_center(), Vector2(0, -100))
	_check(scroll.scroll_vertical > 0 and Controls.choice_list(option) == null and not option.get_popup().visible, "A drag from Choose another room scrolls its list and opens nothing")
	await _rest(scroll)
	scroll.scroll_vertical = 0
	await _settle()
	await _tap(viewport, option.get_global_rect().get_center())
	var choices := Controls.choice_list(option)
	_check(choices != null and choices.rows.size() == 12, "A tap opens every room in the in-page list")
	if choices == null: return
	_check(choices.layer > 1, "The room list draws above the app's interface layer")
	await _settle()
	await _drag(viewport, choices.rows[1].get_global_rect().get_center(), Vector2(0, -100))
	_check(choices.scroll.scroll_vertical > 0 and chosen.is_empty() and Controls.choice_list(option) == choices, "A drag over the room list scrolls it and chooses nothing")
	await _rest(choices.scroll)
	var target := _visible_row(choices, option.selected)
	_check(target != null, "A different room row is fully visible")
	if target != null:
		var index := int(target.get_meta("choice_index"))
		await _tap(viewport, target.get_global_rect().get_center())
		_check(chosen == [index] and option.selected == index and Controls.choice_list(option) == null, "A short tap chooses that room once")
	_check(fillers[0] == 0, "No gesture pressed a neighbouring action")


func _visible_row(list: Controls.ChoiceList, skip: int = -1) -> Button:
	var view := list.scroll.get_global_rect().grow(0.5)
	for row: Button in list.rows:
		if int(row.get_meta("choice_index")) != skip and view.encloses(row.get_global_rect()): return row
	return null


func _find_button(node: Node, text: String) -> Button:
	for button: Button in node.find_children("*", "Button", true, false):
		if button.text == text: return button
	return null


func _touch(target: Viewport, at: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = at
	touch.pressed = pressed
	if target == root:
		Input.parse_input_event(touch)
		Input.flush_buffered_events()
		return
	# The engine's order for an emulated touch: the mouse event, then the touch.
	var mouse := InputEventMouseButton.new()
	mouse.position = at
	mouse.global_position = at
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	mouse.pressed = pressed
	target.push_input(mouse, true)
	target.push_input(touch, true)


func _touch_move(target: Viewport, at: Vector2, relative: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = at
	drag.relative = relative
	drag.velocity = relative * 60.0
	if target == root:
		Input.parse_input_event(drag)
		Input.flush_buffered_events()
		return
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	motion.relative = relative
	motion.velocity = relative * 60.0
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	target.push_input(motion, true)
	target.push_input(drag, true)


func _tap(target: Viewport, at: Vector2) -> void:
	# A fingertip wobbles a few pixels; Android forwards every move.
	_touch(target, at, true)
	_touch_move(target, at + Vector2(2, 1), Vector2(2, 1))
	_touch_move(target, at + Vector2(1, 3), Vector2(-1, 2))
	_touch(target, at + Vector2(1, 3), false)
	await _settle()


func _drag(target: Viewport, start: Vector2, distance: Vector2) -> void:
	_touch(target, start, true)
	for step: int in range(1, 9):
		_touch_move(target, start + distance * float(step) / 8.0, distance / 8.0)
	_touch(target, start + distance, false)
	await _settle()


func _mouse_drag(target: Viewport, start: Vector2, distance: Vector2) -> void:
	# Mouse-only path, as a desktop pointer or a platform's emulated stream.
	var press := InputEventMouseButton.new()
	press.position = start
	press.global_position = start
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	target.push_input(press, true)
	for step: int in range(1, 9):
		var motion := InputEventMouseMotion.new()
		motion.position = start + distance * float(step) / 8.0
		motion.global_position = motion.position
		motion.relative = distance / 8.0
		motion.velocity = motion.relative * 60.0
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		target.push_input(motion, true)
	var release := press.duplicate() as InputEventMouseButton
	release.position = start + distance
	release.global_position = release.position
	release.button_mask = 0
	release.pressed = false
	target.push_input(release, true)
	await _settle()


func _action(action: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	root.push_input(event)


func _rest(scroll: ScrollContainer) -> void:
	# Let a released fling decelerate fully before the next measurement.
	var last := -1
	var steady := 0
	for _frame: int in range(300):
		await process_frame
		if not is_instance_valid(scroll): return
		steady = steady + 1 if scroll.scroll_vertical == last else 0
		if steady >= 3: return
		last = scroll.scroll_vertical


func _settle() -> void:
	await process_frame
	await process_frame


func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)
