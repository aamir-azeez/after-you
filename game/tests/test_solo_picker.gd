extends SceneTree
## The parts a screen turns on in the world picker: the small picture on each
## line, this phone's best times and the Continue card, and which chapter Play
## Solo's card opens (presentation/journey_flow.gd continue_card).
const WorldPicker = preload("res://presentation/world_picker.gd")
const WorldPickerConfig = preload("res://presentation/world_picker_config.gd")
const JourneyFlow = preload("res://presentation/journey_flow.gd")
const Registry = preload("res://services/chapter_registry.gd")
const SoloBests = preload("res://services/solo_bests.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const FinishTimeLine = preload("res://presentation/finish_time_line.gd")
const HardMode = preload("res://services/hard_mode.gd")
const Shelf = preload("res://presentation/chapter_thumbnail_shelf.gd")
const Thumbnails = preload("res://services/chapter_thumbnail_catalog.gd")
const SoloRunWaiting = preload("res://services/solo_run_waiting.gd")
const WAITING := "user://test-solo-picker-waiting.json"
const BESTS := "user://test-solo-picker-bests.json"
var checks := 0
var failures := 0
var played: Array[String] = []
var written: Array[String] = []

class Host extends Node:
	var saves := {"data": {"settings": {}}}
	var marks := {}
	var hard := {}
	func _chapter_marks() -> Dictionary: return marks
	func hard_states() -> Dictionary: return hard

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.remove_absolute(WAITING)
	SoloRunWaiting.use_path(WAITING)
	await _rows()
	await _card()
	await _parts()
	_bests()
	_chooses()
	for path: String in written: DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(BESTS)
	SoloBests.use_path(SoloBests.PATH)
	DirAccess.remove_absolute(WAITING)
	SoloRunWaiting.use_path(SoloRunWaiting.KEPT_PATH)
	print("solo_picker: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _picker(set_up: Callable = Callable()) -> Control:
	var config := WorldPickerConfig.new()
	config.entries = WorldPicker.registry_entries()
	config.start = WorldPicker.FLORA
	config.reduced_motion = true
	config.play = func(key: String) -> void: played.append(key)
	if set_up.is_valid(): set_up.call(config)
	var picker: Control = WorldPicker.new(config)
	root.add_child(picker)
	return picker

func _settle() -> void:
	for i in range(3): await process_frame

func _rows() -> void:
	var plain := _picker()
	await _settle()
	_check(plain.find_child("RowPicture", true, false) == null and plain.find_child("ContinueCard", true, false) == null and plain.find_child("Dots", true, false) != null, "A picker that turns nothing on draws as before")
	plain.free()
	var shelf := Shelf.new()
	root.add_child(shelf)
	var host := _picker(func(config: WorldPickerConfig) -> void:
		config.mode = WorldPickerConfig.FRIEND
		config.row_pictures = true)
	await _settle()
	var art := host.rows[0].find_child("RowPicture", true, false) as TextureRect
	_check(art != null and host.rows[0].find_child("Dots", true, false) != null and host.rows[0].find_child("BestTime", true, false) == null, "Hosting has a picture on each line, its stage dots and no times")
	while shelf.busy(): await process_frame
	_check(art.texture != null and art.modulate.a == 1.0, "The shelf fills the small picture, with no fade under Reduce motion")
	_check(art.texture.get_width() == 216 and art.texture.get_image().has_mipmaps() and art.get_parent().clip_children == CanvasItem.CLIP_CHILDREN_DISABLED, "A line draws the small copy, with no clip pass")
	for item: Dictionary in WorldPicker.registry_entries():
		var key := str(item.key)
		_check(ResourceLoader.exists(Thumbnails.small_path(key)), "%s ships a small picture: run python scripts/chapter_small_pictures.py" % key)
		_check(_small_matches_big(key), "%s's small picture is made from its current big picture: run python scripts/chapter_small_pictures.py" % key)
	host.free()
	shelf.free()
	var long_name := "A very long chapter name that could never sit on one line of a small phone, not even nearly"
	var solo := _picker(func(config: WorldPickerConfig) -> void:
		config.entries[1].title = long_name
		config.marks = {str(config.entries[0].mark): {"solo": true}, str(config.entries[1].mark): {"solo": true}}
		config.row_pictures = true
		config.show_bests = true
		config.bests = {str(config.entries[0].key): "0:48.2"})
	await _settle()
	var time := solo.rows[0].find_child("BestTime", true, false) as Label
	_check(time != null and time.text == "0:48.2" and solo.rows[1].find_child("BestTime", true, false) == null and solo.find_child("Dots", true, false) == null, "A best shows on its line; a finished chapter without one shows nothing there")
	var head := solo.rows[0].find_child("ChapterLine", true, false) as Button
	_check(head.accessibility_name.contains("done") and head.accessibility_name.ends_with("0:48.2"), "A screen reader hears the name, done and the best: " + head.accessibility_name)
	var line := solo.rows[1].find_child("Title", true, false).get_parent() as Control
	var title := solo.rows[1].find_child("Title", true, false) as Label
	_check(title.get_line_count() > 1 and title.get_global_rect().end.x <= line.get_global_rect().end.x + 0.5 and line.get_combined_minimum_size().x <= line.size.x + 0.5, "A long name wraps inside its line")
	solo.select_chapter(0)
	await _settle()
	_check(time.visible and time.get_global_rect().end.x > line.get_global_rect().end.x - 8.0, "The best stays at the end of an open line")
	solo.refresh_marks(solo.marks)
	solo.free()

func _card() -> void:
	played.clear()
	var picker := _picker(func(config: WorldPickerConfig) -> void:
		config.row_pictures = true
		config.resume = {"key": str(config.entries[2].key), "stage": 2, "stages": 2})
	await _settle()
	var card := picker.find_child("ContinueCard", true, false) as Control
	var go := picker.find_child("WorldContinue", true, false) as Button
	_check(card != null and (card.find_child("ContinueStage", true, false) as Label).text == "Stage 2 of 2" and card.find_child("ContinuePicture", true, false) != null, "The card shows the picture and the stage")
	_check(card.get_global_rect().end.y <= picker.rows[0].get_global_rect().position.y, "The card sits over the lines")
	_check((go.find_child("PlayWord", true, false) as Label).text == "Play" and go.accessibility_name.begins_with("Continue · ") and go.accessibility_name.contains("Stage 2 of 2"), "Its Play names the chapter for a screen reader")
	go.pressed.emit()
	_check(played == [str(picker.entries[2].key)], "Its Play opens that chapter")
	var kept: Control = picker.rows[0]
	picker.refresh_resume({"key": str(picker.entries[0].key), "stage": 0, "stages": 2})
	await _settle()
	var next := picker.find_child("ContinueCard", true, false) as Control
	_check(next != null and str(next.get_meta("chapter_key")) == str(picker.entries[0].key) and picker.rows[0] == kept and next.get_index() == 0, "A changed card takes the old one's place, keeping the lines")
	picker.open_world(WorldPicker.SPACE)
	_check(picker.find_child("ContinueCard", true, false) == null, "Space has no card")
	picker.free()
	var locked := _picker(func(config: WorldPickerConfig) -> void:
		config.entries[2].locked = true
		config.resume = {"key": str(config.entries[2].key), "stage": 0, "stages": 2})
	await _settle()
	_check(locked.find_child("ContinueCard", true, false) == null, "No card for a chapter that cannot be opened")
	locked.free()

## Free and paid chapters are headed as two parts, unless the list is in story order.
func _parts() -> void:
	for story_order: bool in [false, true]:
		var picker := _picker(func(config: WorldPickerConfig) -> void:
			for item: Dictionary in config.entries: item.story_order = story_order)
		await _settle()
		var headed := picker.find_children("*", "Label", true, false).filter(func(label: Label) -> bool: return label.text.to_lower().begins_with("part "))
		_check(headed.size() == (0 if story_order else 2), "Part headings with story order %s: %d" % [story_order, headed.size()])
		picker.free()

func _bests() -> void:
	SoloBests.use_path(BESTS)
	DirAccess.remove_absolute(BESTS)
	var key := str(WorldPicker.registry_entries()[0].key)
	var board := Runs.board_key(key)
	SoloBests.note(SoloBests.slot(board, -1, false), "a", 60 * Runs.TICK_RATE)
	SoloBests.note(SoloBests.slot(board, 0, true), "b", Runs.TICK_RATE)
	_check(FinishTimeLine.page_bests([key], false) == {key: "1:00.0"}, "The whole chapter's best is read")
	_check(FinishTimeLine.page_bests([key], true).is_empty(), "A stage's best or the other mode's is not shown")

func _journal(key: String, pairs: int) -> void:
	var path := str(Registry.descriptor(key).local_path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	var kept: Array = []
	for i in range(pairs): kept.append({})
	file.store_string(JSON.stringify({"relay": {"pairs": kept, "a": {"turn": 1}}}))
	file.close()
	written.append(path)

func _chooses() -> void:
	var host := Host.new()
	var flow := JourneyFlow.new(host)
	var shown := WorldPicker._arranged(WorldPicker.registry_entries())
	for item: Dictionary in shown: item.locked = false
	var first: Dictionary = shown[0]
	_check(flow.continue_card(shown) == {"key": str(first.key), "stage": 0, "stages": int(first.stage_count)}, "A new player is offered the first chapter")
	host.marks = {str(first.mark): {"solo": true}}
	_check(flow.continue_card(shown).key == str(shown[1].key), "Then the next one not finished")
	var later: Dictionary = shown[2]
	_journal(str(later.key), 1)
	_check(flow.continue_card(shown) == {"key": str(later.key), "stage": 2, "stages": int(later.stage_count)}, "A run left unfinished comes first")
	var parsed := SoloRunWaiting.parses
	SoloRunWaiting.use_path(WAITING)
	flow.continue_card(shown)
	_check(SoloRunWaiting.parses == parsed, "An unchanged journal is not parsed again, even after a restart")
	_journal(str(later.key), int(later.stage_count))
	flow.continue_card(shown)
	flow.continue_card(shown)
	_check(SoloRunWaiting.parses == parsed + 1, "A changed journal is parsed once, and nothing waiting is remembered")
	_journal(str(later.key), 1)
	later.locked = true
	_check(flow.continue_card(shown).key == str(shown[1].key), "A run in a chapter that cannot be opened is passed over")
	later.locked = false
	shown[1].locked = true
	_journal(str(later.key), int(later.stage_count))
	_check(flow.continue_card(shown).is_empty(), "No card when the next chapter cannot be opened")
	shown[1].locked = false
	_journal(str(later.key), 1)
	for item: Dictionary in shown: host.marks[str(item.mark)] = {"solo": true}
	_check(flow.continue_card(shown).is_empty(), "No card once every chapter is finished")
	host.saves.data.settings.hard_chip = true
	host.hard = {str(first.key): {HardMode.SOLO: HardMode.DONE}}
	_check(flow.continue_card(shown).key == str(shown[1].key), "On Hard it offers the next not finished on Hard")
	flow.free()
	host.free()

## Whether a key's small picture is the one made from its current big picture
## (scripts/chapter_small_pictures.py writes the sidecar with the big file's SHA-256).
func _small_matches_big(key: String) -> bool:
	var big := Thumbnails.path(key)
	var sidecar := Thumbnails.small_path(key) + ".sha256"
	if not FileAccess.file_exists(big) or not FileAccess.file_exists(sidecar):
		return false
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(FileAccess.get_file_as_bytes(big))
	return hashing.finish().hex_encode() == FileAccess.get_file_as_string(sidecar).strip_edges()

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
