extends SceneTree
## Hard clarity (0.9.1): the Chapters page wears Hard while the chip is on (header tint, lit line,
## "Hard · no retries" pill), a chapter card shows a strip for a solo run waiting in the other mode
## with a Continue that switches the chip and opens it, and a Hard room's card carries a mint pill.
const WorldPicker = preload("res://presentation/world_picker.gd")
const WorldPickerConfig = preload("res://presentation/world_picker_config.gd")
const JourneyFlow = preload("res://presentation/journey_flow.gd")
const SoloRunWaiting = preload("res://services/solo_run_waiting.gd")
const HardMode = preload("res://services/hard_mode.gd")
const LocalSave = preload("res://services/local_save.gd")
const Registry = preload("res://services/chapter_registry.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Hub = preload("res://presentation/room_hub_screen.gd")
const InboxClient = preload("res://services/room_inbox_client.gd")
const ME := "aaaaaaaaaaaaaaaaaaaaaa"
const FRIEND := "bbbbbbbbbbbbbbbbbbbbbb"
const SAVE := "user://hard-clarity-test-save.json"
var checks := 0
var failures := 0
var _key := ""

## A stand-in for Main that owns what Play Solo's page reads, and notes what it was asked to open.
class Host extends Node:
	const SCREEN_BACK := &"screen_back"
	var saves: LocalSave
	var mode := ""
	var overlay := Control.new()
	var overlay_shade: Control
	var opened: Array = []
	var toasts: Array[String] = []
	var fruit_spend_flow: Object = null
	var marks: Dictionary = {}
	func _init(store: LocalSave) -> void:
		saves = store
		add_child(overlay)
	func _clear_overlay() -> void:
		for child: Node in overlay.get_children():
			overlay.remove_child(child)
			child.queue_free()
	func _full_journey_access() -> bool: return true
	func _paid_content_hidden() -> bool: return false
	func _chapter_marks() -> Dictionary: return marks
	func _chapter_unlocks() -> Dictionary: return {"frontier": 99}
	func hard_states(_together: Variant = null) -> Dictionary: return {}
	func _show_home() -> void: pass
	func _toast(text: String) -> void: toasts.append(text)
	func _news(text: String) -> void: toasts.append(text)
	func _open_chapter_preview(scene: String, _context: Dictionary = {}, hard: Dictionary = {}) -> void: opened.append({"scene": scene, "hard": hard})
	func _open_premium_chapter(scene: String, _context: Dictionary = {}, hard: Dictionary = {}) -> void: opened.append({"scene": scene, "hard": hard})

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	for candidate: String in Registry.offered_keys():
		if not Registry.solo_scene(candidate).is_empty() and HardMode.eligible(candidate) and int(Registry.descriptor(candidate).stage_count) >= 2 and not bool(Registry.descriptor(candidate).premium):
			_key = candidate
			break
	_check(not _key.is_empty(), "A free chapter with Hard and two stages exists")
	_reader()
	await _page()
	await _strip()
	await _continue()
	await _room_pill()
	print("HARD CLARITY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _journal(pairs: int, draft := false) -> String:
	var relay := {"pairs": [], "a": {}, "draft": {"x": 1} if draft else {}}
	for i in range(pairs): relay.pairs.append({"n": i})
	return JSON.stringify({"version": 1, "relay": relay})

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _reader() -> void:
	var path := "user://hard-clarity-journal.json"
	DirAccess.remove_absolute(path)
	_check(SoloRunWaiting.in_journal(path, 2, SoloRunWaiting.HARD).is_empty(), "No journal, no run waiting")
	_write(path, _journal(0))
	_check(SoloRunWaiting.in_journal(path, 2, SoloRunWaiting.HARD).is_empty(), "A journal with nothing played is no run")
	_write(path, _journal(0, true))
	_check(SoloRunWaiting.in_journal(path, 2, SoloRunWaiting.HARD) == {"mode": "hard", "stage": 1, "stages": 2}, "A draft on the first stage is a run at stage 1")
	_write(path, _journal(1))
	_check(SoloRunWaiting.in_journal(path, 2, SoloRunWaiting.NORMAL) == {"mode": "normal", "stage": 2, "stages": 2}, "One stage kept of two is a run at stage 2")
	_write(path, _journal(2))
	_check(SoloRunWaiting.in_journal(path, 2, SoloRunWaiting.NORMAL).is_empty(), "A finished chapter is no run waiting")
	_write(path, "not json")
	_check(SoloRunWaiting.in_journal(path, 2, SoloRunWaiting.NORMAL).is_empty(), "An unreadable journal is no run")
	DirAccess.remove_absolute(path)
	_check(HardMode.journal_path(_key).ends_with("-hard.json") and SoloRunWaiting.waiting(_key, SoloRunWaiting.HARD).is_empty(), "A chapter with no Hard journal has no Hard run waiting")

func _picker(hard_on: bool, waiting: Variant = null) -> WorldPicker:
	var config := WorldPickerConfig.new()
	var entries: Array[Dictionary] = [ChapterArt.entry(_key)]
	config.entries = entries
	config.marks = {_key: {"solo": true}}
	config.reduced_motion = true
	config.hard = HardMode.SOLO
	config.hard_chip = true
	config.hard_on = hard_on
	config.start = "flora"
	config.play = func(_chosen: String) -> void: pass
	config.back = func() -> void: pass
	config.on_hard = func(_on: bool) -> void: pass
	if waiting is Dictionary:
		config.waiting = func(_chosen: String) -> Dictionary: return waiting
		config.on_continue = func(chosen: String) -> void: set_meta("continued", chosen)
	var picker := WorldPicker.new(config)
	root.add_child(picker)
	return picker

func _settle() -> void:
	for i in range(4): await process_frame

func _page() -> void:
	var off := _picker(false)
	await _settle()
	_check(off.find_child("HardPagePill", true, false) == null and off.find_child("HardTint", true, false) == null, "Hard off: the page has no pill and no tint")
	_check(off.find_child("HardChipPeak", true, false) == null, "Hard off: the chip has no lit edge or peak")
	off.queue_free()
	var on := _picker(true)
	await _settle()
	var pill := on.find_child("HardPagePill", true, false) as Control
	var words := on.find_child("HardPageWords", true, false) as Label
	_check(pill != null and words != null and words.text == PlayerCopy.HARD_PAGE_PILL and PlayerCopy.HARD_PAGE_PILL == "Hard · no retries", "Hard on: the pill beside the title reads Hard · no retries")
	var heading := on.find_child("WorldHeading", true, false) as Label
	_check(pill != null and heading != null and pill.get_parent() == heading.get_parent() and pill.get_index() == heading.get_index() + 1, "The pill sits right after the page title")
	var tint := on.find_child("HardTint", true, false) as ColorRect
	var chips := on.find_child("WorldChips", true, false) as Control
	_check(tint != null and chips != null and tint.global_position.y + tint.size.y >= chips.global_position.y + chips.size.y, "The header tint reaches under the chips row")
	_check(tint != null and tint.size.y < 400.0, "The tint stays a header band")
	_check(on.find_child("HardChipPeak", true, false) != null, "Hard on: the Hard chip wears the lit edge and the peak")
	on.queue_free()

func _strip() -> void:
	for run: Dictionary in [{"mode": "hard", "stage": 2, "stages": 2}, {"mode": "normal", "stage": 2, "stages": 2}]:
		var hard: bool = run.mode == "hard"
		var picker := _picker(not hard, run)
		await _settle()
		_check(picker.find_child("RunStrip", true, false) == null, "A closed card shows no strip")
		picker.select_chapter(0)
		await _settle()
		var words := picker.find_child("RunStripWords", true, false) as Label
		var go := picker.find_child("RunContinue", true, false) as Button
		_check(words != null and words.text == ("Hard run · stage 2 of 2" if hard else "Normal run · stage 2 of 2"), "The strip reads the other mode's run: " + str(run.mode))
		_check(go != null and go.text == ("Continue Hard" if hard else "Continue Normal"), "The strip's button names the mode: " + str(run.mode))
		_check(picker.find_child("WorldPlay", true, false) != null, "The card keeps its own Play beside the strip: " + str(run.mode))
		var strip := picker.find_child("RunStrip", true, false) as Control
		var picture := picker.find_child("Picture", true, false) as Control
		_check(strip != null and picture != null and strip.get_parent() == picture and strip.global_position.y + strip.size.y <= picture.global_position.y + picture.size.y + 1.0 and strip.global_position.y > picture.global_position.y + picture.size.y * 0.5, "The strip lies along the bottom of the picture: " + str(run.mode))
		_check(go != null and go.size.y >= 48.0, "The Continue button is a full tap target: " + str(run.mode))
		remove_meta("continued")
		if go != null: go.pressed.emit()
		_check(has_meta("continued") and get_meta("continued") == _key, "Continue hands the chapter to the screen: " + str(run.mode))
		picker.queue_free()
	var none := _picker(false, {})
	await _settle()
	none.select_chapter(0)
	await _settle()
	_check(none.find_child("RunStrip", true, false) == null, "No run waiting, no strip")
	none.queue_free()

func _continue() -> void:
	DirAccess.remove_absolute(SAVE)
	var store := LocalSave.new(SAVE)
	store.load_data()
	var host := Host.new(store)
	root.add_child(host)
	host.marks = {_key: {"solo": true, "friend": false}}
	var flow := JourneyFlow.new(host)
	host.add_child(flow)
	var normal_path := str(Registry.descriptor(_key).local_path)
	var hard_path := HardMode.journal_path(_key)
	# A Hard run waits while the chip is Normal.
	_write(hard_path, _journal(1))
	DirAccess.remove_absolute(normal_path)
	flow.hard = false
	flow.show_journey()
	await _settle()
	flow.picker.open_world("flora")
	await _settle()
	flow.picker.select_chapter(flow.picker._index_of(_key))
	await _settle()
	var strip := flow.picker.find_child("RunStrip", true, false)
	_check(strip != null and str(strip.get_meta("run_mode")) == "hard", "Chip Normal, a Hard run waiting: the card shows the Hard strip")
	(flow.picker.find_child("RunContinue", true, false) as Button).pressed.emit()
	await _settle()
	_check(flow.hard and bool(store.data.settings.get("hard_chip", false)), "Continue Hard turns the chip on in the save")
	_check(host.opened.size() == 1 and host.opened[0].hard == {"chapter_key": _key, "kind": "play"}, "Continue Hard opens the chapter as a Hard run, where it was left")
	_check(flow.picker.find_child("HardPagePill", true, false) != null, "The page behind already wears Hard")
	# A Normal run waits while the chip is Hard.
	_write(normal_path, _journal(1))
	DirAccess.remove_absolute(hard_path)
	host.opened.clear()
	flow.show_journey()
	await _settle()
	flow.picker.select_chapter(flow.picker._index_of(_key))
	await _settle()
	strip = flow.picker.find_child("RunStrip", true, false)
	_check(strip != null and str(strip.get_meta("run_mode")) == "normal", "Chip Hard, a Normal run waiting: the card shows the Normal strip")
	(flow.picker.find_child("RunContinue", true, false) as Button).pressed.emit()
	await _settle()
	_check(not flow.hard and not bool(store.data.settings.get("hard_chip", true)), "Continue Normal turns the chip off in the save")
	_check(host.opened.size() == 1 and host.opened[0].hard.is_empty(), "Continue Normal opens the chapter as an ordinary run")
	# Both modes have a run: the chip's own mode keeps its Play and the strip names the other.
	_write(hard_path, _journal(1))
	flow.show_journey()
	await _settle()
	flow.picker.select_chapter(flow.picker._index_of(_key))
	await _settle()
	_check(flow.picker.find_child("WorldPlay", true, false) != null and str(flow.picker.find_child("RunStrip", true, false).get_meta("run_mode")) == "hard", "Both runs waiting: Play for the chip's mode, the strip for the other")
	DirAccess.remove_absolute(hard_path)
	DirAccess.remove_absolute(normal_path)
	DirAccess.remove_absolute(SAVE)
	host.queue_free()

class Inbox extends RefCounted:
	var rooms: Array = []
	func view() -> Dictionary: return {"rooms": rooms, "stale": false, "error": ""}
	func unread(_room: Dictionary) -> bool: return false
	func confirmed(_room: Dictionary) -> bool: return true
	func confirm_room_rendered(_version: int, _id: String) -> bool: return false
	func refresh() -> bool: return true

func _room(id: String, extra: Dictionary = {}) -> Dictionary:
	var key: String = Registry.offered_keys()[0]
	var room := {"api_version": 2, "room_id": id, "chapter_key": key, "chapter_title": str(Registry.descriptor(key).title), "member_ids": [ME, FRIEND], "status": "your_turn",
		"revision": 1, "remote_activity_sequence": 0, "activity_at": 0, "family": "relay"}
	room.merge(extra, true)
	return room

func _room_pill() -> void:
	# The inbox client's row checks and mapping are in test_room_inbox_client.
	var server := {"room_id": ME + "1", "chapter": {"id": "first-steps", "version": 2}, "membership": {"host_id": ME, "guest_id": FRIEND, "you_are_host": true},
		"status": "your_turn", "revision": 1, "remote_activity_sequence": 0, "activity_at": null, "family": "relay", "api_version": 2}
	var plain: Dictionary = server.duplicate(true)
	plain.room_id = "cccccccccccccccccccccc"
	var hard: Dictionary = server.duplicate(true)
	hard.room_id = "dddddddddddddddddddddd"
	hard.hard = true
	var bad: Dictionary = server.duplicate(true)
	bad.hard = "yes"
	_check(InboxClient.valid_server_room(hard) and InboxClient.valid_server_room(plain) and not InboxClient.valid_server_room(bad), "The server row's hard is true or absent")
	var inbox := Inbox.new()
	inbox.rooms = [_room("hardroom", {"hard": true}), _room("plainroom")]
	var hub := Hub.new()
	hub.client = inbox
	hub.display_name = func(member: String) -> String: return "" if member == ME else "Sam"
	root.add_child(hub)
	await _settle()
	var action: Button = hub.room_action("hardroom")
	var plain_action: Button = hub.room_action("plainroom")
	var tag: Node = action.get_parent().find_child("HardTag", true, false) if action != null else null
	_check(tag != null and plain_action != null and plain_action.get_parent().find_child("HardTag", true, false) == null, "Only the Hard room's card has the pill")
	var label := tag.find_child("HardTagWords", true, false) as Label if tag != null else null
	_check(label != null and label.text == PlayerCopy.HARD_CHIP, "The pill says Hard")
	var heading: Node = action.get_parent().get_child(0) if action != null else null
	_check(heading is Label and tag != null and tag.get_index() == heading.get_index() + 1, "The pill sits right after the chapter name")
	hub.queue_free()

func _check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
	return value
