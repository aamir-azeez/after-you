extends SceneTree
## Play with a friend's right panel (Start another journey, both sides) fits inside the safe
## rect at every supported size: its Public / Host a room switch, the picked badge, every tile
## column, the Queue button with its sprout chip, the Energy meter in the header, the join row.
## Every visible control's horizontal extent lies inside the safe rect, and the panel never
## needs a sideways scroll. Synthetic ids only.
const SafeArea = preload("res://presentation/safe_area.gd")
const Hub = preload("res://presentation/room_hub_screen.gd")
const DuelEnergy = preload("res://services/duel_energy.gd")
const EnergyMeter = preload("res://presentation/duels/energy_meter.gd")
const Registry = preload("res://services/chapter_registry.gd")
const SERVER := "https://fit.example.test"
const ME := "ffffffffffffffffffffff"
const T0 := 1800014400000
## [physical pixels, native insets (left, top, right, bottom), name, whether the Public side must show whole without scrolling].
## The last two are narrow safe areas (the hub drops to compact and stacked layouts), where a scroll is fine.
const SCREENS := [
	[Vector2i(1280, 720), Vector4.ZERO, "1280x720", true],
	[Vector2i(1282, 758), Vector4.ZERO, "1282x758", true],
	[Vector2i(2400, 1080), Vector4.ZERO, "2400x1080 tall phone", true],
	[Vector2i(2400, 1080), Vector4(110, 0, 110, 0), "2400x1080, cutouts both sides", true],
	[Vector2i(1024, 768), Vector4.ZERO, "1024x768 4:3", true],
	[Vector2i(1280, 720), Vector4(120, 0, 120, 0), "1280x720, wide cutouts (compact)", false],
	[Vector2i(1280, 720), Vector4(250, 0, 250, 0), "1280x720, huge cutouts (stacked)", false],
]

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _settle() -> void:
	for i in range(5): await process_frame

func _run() -> void:
	var original := {"size": root.size, "content_scale_size": root.content_scale_size, "content_scale_mode": root.content_scale_mode,
		"content_scale_aspect": root.content_scale_aspect, "content_scale_factor": root.content_scale_factor}
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_factor = 1.0
	for screen: Array in SCREENS:
		await _test_screen(screen[0], screen[1], screen[2], screen[3])
	SafeArea.simulate(Rect2())
	SafeArea.poll(self)
	await _settle()
	for property: String in original: root.set(property, original[property])
	await _settle()
	print("AFTER YOU ROOM HUB FIT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

class Inbox extends RefCounted:
	var rooms: Array = []
	func view() -> Dictionary: return {"rooms": rooms, "stale": false, "error": ""}
	func unread(room: Dictionary) -> bool: return room.chapter_title == "Conservatory"
	func confirmed(_room: Dictionary) -> bool: return true
	func confirm_room_rendered(_version: int, _id: String) -> bool: return false
	func refresh() -> bool: return true

func _chapters() -> Array[Dictionary]:
	var chapters: Array[Dictionary] = []
	for key: Variant in Registry.shared_keys():
		chapters.append({"key": str(key), "title": str(Registry.descriptor(str(key)).get("title", key)), "stage_count": 2, "unlock_reason": ""})
	return chapters

func _test_screen(size: Vector2i, insets: Vector4, name: String, whole: bool) -> void:
	root.size = size
	SafeArea.simulate(Rect2(insets.x, insets.y, size.x - insets.x - insets.z, size.y - insets.y - insets.w))
	SafeArea.poll(self)
	await _settle()
	var safe := SafeArea.rect(root)
	var kept := DuelEnergy.new()
	kept.clock = func() -> int: return T0
	kept.set_enabled(SERVER, ME, true)
	kept.note_view(SERVER, ME, {"energy": {"schema_version": 1.0, "energy": 3.0, "max": 7.0, "full_at": T0 + 2400000.0, "step_ms": 600000.0, "now": float(T0), "refill_fruits": 20.0, "base_max": 7.0, "full_journey_max": 10.0}})
	var inbox := Inbox.new()
	# The longest word of any level's name, with every tag and the unread dot, on a room to play and on a finished one.
	for index in range(6):
		inbox.rooms.append({"api_version": 2, "room_id": ("RSTUVW"[index]).repeat(22), "chapter_key": ["high-and-low@2", "long-way-home@4", "turn-of-the-tide@3", "conservatory@3", "conservatory@3", "conservatory@3"][index],
			"chapter_title": ["High and Low", "Long Way Home", "Turn of the Tide", "Conservatory", "Conservatory", "Conservatory"][index], "member_ids": ["me", "friend"], "status": ["your_turn", "waiting_for_their_turn", "waiting_for_their_turn", "your_turn", "waiting_for_their_turn", "completed"][index], "hard": index in [2, 4],
			"revision": 6, "remote_activity_sequence": 0, "activity_at": 0, "family": "relay", "open_turns": {"turn": 3, "cap": 10, "first_slot": "p1"}})
	var hub := Hub.new()
	hub.client = inbox
	hub.set_chapters(_chapters())
	hub.display_name = func(_member: String) -> String: return "Sam"
	root.add_child(hub)
	hub.set_queue(true, [], 5, true)
	hub.set_energy_meter(EnergyMeter.pill(kept, {"server": SERVER, "owner": ME}))
	for side: String in ["Public", "Host a room"]:
		hub.set_public_side(side == "Public")
		await _settle()
		_fits(hub, safe, "%s, %s" % [name, side], whole)
		if side == "Public": _cards(hub, "%s, room cards" % name, 5)
	hub._select_tab("Completed")
	await _settle()
	_cards(hub, "%s, finished rooms" % name, 1)
	hub.queue_free()
	await _settle()

## Every visible control of the right panel (and the header's Energy meter) sits inside the safe rect sideways,
## and the right column is no wider than the scroll that holds it.
func _fits(hub: CanvasLayer, safe: Rect2, context: String, whole: bool) -> void:
	var scroll: ScrollContainer = hub._right_scroll
	_check(scroll.get_global_rect().position.x >= safe.position.x - 0.5 and scroll.get_global_rect().end.x <= safe.end.x + 0.5, "%s: the right panel is inside the safe area: %s vs %s" % [context, scroll.get_global_rect(), safe])
	_check(hub._right_column.size.x <= scroll.size.x + 0.5 and hub._right_column.get_combined_minimum_size().x <= scroll.size.x + 0.5, "%s: the right column needs no sideways scroll: min %.0f, room %.0f" % [context, hub._right_column.get_combined_minimum_size().x, scroll.size.x])
	var seen := 0
	for node: Node in hub._right_column.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree() or control.size.x <= 0.0: continue
		seen += 1
		var rect := control.get_global_rect()
		_check(rect.position.x >= safe.position.x - 0.5 and rect.end.x <= safe.end.x + 0.5, "%s: %s (%s) runs off the safe area sideways: %s vs %s" % [context, control.name, control.get_class(), rect, safe])
	_check(seen > 10, "%s: the panel's controls were found (%d)" % [context, seen])
	var meter := hub.find_child("EnergyMeter", true, false) as Control
	if meter != null and meter.is_visible_in_tree():
		_check(safe.grow(0.5).encloses(meter.get_global_rect()), "%s: the Energy meter is inside the safe area: %s" % [context, meter.get_global_rect()])
	if whole and context.ends_with("Public"):
		# Nothing to scroll: the levels, Queue and the Invitation code row all show at the default view, level names on one line.
		var bar: VScrollBar = scroll.get_v_scroll_bar()
		_check(bar.max_value <= scroll.size.y + 0.5, "%s: the Public side needs no scroll: content %.0f, view %.0f" % [context, bar.max_value, scroll.size.y])
		var code := hub._join_code as Control
		_check(scroll.get_global_rect().grow(0.5).encloses(code.get_global_rect()) and safe.grow(0.5).encloses(code.get_global_rect()), "%s: the Invitation code row shows whole: %s in %s" % [context, code.get_global_rect(), scroll.get_global_rect()])
		for label: Node in hub.find_children("*", "Label", true, false):
			var tile := label.get_parent().get_parent() as Button if label.get_parent() != null else null
			if tile != null and tile.name.begins_with("Level_"):
				_check((label as Label).get_line_count() == 1, "%s: the level name %s stays on one line" % [context, (label as Label).text])
	if context.ends_with("Public"):
		var go := hub.find_child("QueueGo", true, false) as Control
		var tiles := hub.find_children("Level_*", "Button", true, false)
		_check(go != null and tiles.size() == Registry.shared_keys().size(), "%s: every level tile and the Queue button are there (%d)" % [context, tiles.size()])
		if go != null: _check(safe.grow(0.5).encloses(go.get_global_rect()) or go.get_global_rect().end.y > safe.end.y, "%s: Queue sits inside the safe width: %s" % [context, go.get_global_rect()])

## Each room card has its Open and trash buttons in the top row, level with the level name, and nothing in the card
## is clipped or runs past the list, which never needs to scroll sideways. No level's name breaks inside a word. The
## panel's switch sits at the panel's right edge.
func _cards(hub: CanvasLayer, context: String, count: int) -> void:
	var list: Control = hub._rooms_list
	var cards := list.get_children().filter(func(node: Node) -> bool: return node is PanelContainer and node.is_visible_in_tree())
	_check(cards.size() == count, "%s: every card drawn (%d)" % [context, cards.size()])
	_check(list.get_combined_minimum_size().x <= hub._rooms_scroll.size.x + 0.5, "%s: the cards fit their column: %.0f in %.0f" % [context, list.get_combined_minimum_size().x, hub._rooms_scroll.size.x])
	for card: Control in cards:
		var heading: Label = null
		for label: Label in card.find_children("*", "Label", true, false):
			if label.get_theme_font_size("font_size") == 22: heading = label; break
		var open: Button = null
		for button: Button in card.find_children("*", "Button", true, false):
			if button.text != "": open = button; break
		var remove := card.find_child("RoomMenu" if count == 1 else "RemoveRoom", true, false) as Control
		_check(heading != null and open != null and remove != null, "%s: a card has its name and both buttons" % context)
		if heading == null or open == null or remove == null: continue
		for word: String in heading.text.split(" "):
			_check(heading.get_theme_font("font").get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x <= heading.size.x, "%s: \"%s\" keeps its words whole in %.0f" % [context, heading.text, heading.size.x])
		_check(open.get_global_rect().position.y < heading.get_global_rect().end.y + 8.0, "%s: Open sits level with %s, not mid-card: %s vs %s" % [context, heading.text, open.get_global_rect(), heading.get_global_rect()])
		_check(remove.get_global_rect().position.y < heading.get_global_rect().end.y + 8.0, "%s: the trash sits in the top row too" % context)
		_check(card.get_global_rect().grow(0.5).encloses(open.get_global_rect()) and card.get_global_rect().grow(0.5).encloses(remove.get_global_rect()), "%s: the buttons stay inside the card" % context)
		for label: Label in card.find_children("*", "Label", true, false):
			if not label.is_visible_in_tree() or label.text == "": continue
			_check(label.size.x + 0.5 >= label.get_minimum_size().x and card.get_global_rect().grow(0.5).encloses(label.get_global_rect()), "%s: \"%s\" is not clipped (%s in %s)" % [context, label.text, label.get_global_rect(), card.get_global_rect()])
	var title_row := hub.find_child("TitleRow", true, false) as Control
	var switch := hub.find_child("QueueSwitch", true, false) as Control
	if title_row != null and switch != null and switch.is_visible_in_tree():
		_check(absf(switch.get_global_rect().end.x - title_row.get_global_rect().end.x) < 1.5, "%s: the Public / Host a room switch hugs the header's right edge: %s vs %s" % [context, switch.get_global_rect(), title_row.get_global_rect()])
