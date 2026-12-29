extends SceneTree
## The world picker's tiles: their picture, this phone's best times, the current
## level and the runs under way, and which level Play Solo marks as current
## (presentation/journey_flow.gd current_level).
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
const TapReach = preload("res://presentation/kit/tap_reach.gd")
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
	await _tiles()
	await _runs()
	await _taps()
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
	config.entries = _tiled()
	config.start = WorldPicker.FLORA
	config.reduced_motion = true
	config.play = func(key: String) -> void: played.append(key)
	if set_up.is_valid(): set_up.call(config)
	var picker: Control = WorldPicker.new(config)
	root.add_child(picker)
	return picker

func _settle() -> void:
	for i in range(3): await process_frame

func _tiles() -> void:
	var shelf := Shelf.new()
	root.add_child(shelf)
	var host := _picker(func(config: WorldPickerConfig) -> void: config.mode = WorldPickerConfig.FRIEND)
	await _settle()
	var art := host.tiles[0].find_child("TilePicture", true, false) as TextureRect
	_check(art != null and host.tiles[0].find_child("BestTime", true, false) == null, "Hosting has a picture on each tile and no times")
	while shelf.busy(): await process_frame
	_check(art.texture != null and art.modulate.a == 1.0, "The shelf fills the picture, with no fade under Reduce motion")
	_check(art.texture.get_width() == 480 and art.get_parent().clip_children == CanvasItem.CLIP_CHILDREN_DISABLED, "A tile draws the middle-sized copy, with no clip pass")
	for item: Dictionary in WorldPicker.registry_entries():
		var key := str(item.key)
		for copy: String in [Thumbnails.small_path(key), Thumbnails.tile_path(key)]:
			_check(ResourceLoader.exists(copy), "%s ships its smaller pictures: run python scripts/chapter_small_pictures.py" % key)
			_check(_copy_matches_big(key, copy), "%s's %s is made from its current big picture: run python scripts/chapter_small_pictures.py" % [key, copy])
	host.free()
	shelf.free()
	var long_name := "A very long chapter name that could never sit on one line of a small tile, not even nearly"
	var solo := _picker(func(config: WorldPickerConfig) -> void:
		config.entries[1].title = long_name
		config.entries[0].letter_readable = true
		config.marks = {str(config.entries[0].mark): {"solo": true}, str(config.entries[1].mark): {"solo": true}}
		config.bests = {str(config.entries[0].key): "0:48.2"})
	await _settle()
	var first: Control = solo.tiles[0]
	var time := first.find_child("BestTime", true, false) as Label
	_check(time != null and time.text == "0:48.2" and solo.tiles[1].find_child("BestTime", true, false) == null, "A best shows on its tile; a finished chapter without one shows the tick alone")
	_check(first.open_button.accessibility_name.contains("done") and first.open_button.accessibility_name.contains("0:48.2") and first.open_button.accessibility_name.ends_with(" · Solo"), "A screen reader hears the level, done, the best and what a tap does: " + first.open_button.accessibility_name)
	var title := solo.tiles[1].find_child("Title", true, false) as Label
	_check(title.get_line_count() > 1 and title.max_lines_visible == 2 and solo.tiles[1].get_global_rect().grow(0.5).encloses(title.get_global_rect()), "A long name takes two lines inside its tile")
	var letter: Button = first.letter_button
	var pill := first.find_child("DonePill", true, false) as Control
	var envelope := letter.get_child(0) as Control
	_check(letter.size.x >= 85.0 and letter.size.y >= 85.0 and first.get_global_rect().grow(10.5).encloses(letter.get_global_rect()) and not envelope.get_global_rect().intersects(pill.get_global_rect()), "The letter button is a finger's size, clear of the tick and best")
	_check(solo.tiles[2].letter_button == null, "A tile whose letter cannot be read has no button")
	solo.free()

## The current level and the runs under way, each on its own tile.
func _runs() -> void:
	played.clear()
	var continued: Array[String] = []
	var picker := _picker(func(config: WorldPickerConfig) -> void:
		var here := str(config.entries[2].key)
		var other := str(config.entries[3].key)
		config.current = here
		config.playing = func(key: String) -> Dictionary: return {"mode": "normal", "stage": 2, "stages": 2} if key == here else {}
		config.waiting = func(key: String) -> Dictionary: return {"mode": "hard", "stage": 1, "stages": 2} if key == other else {}
		config.on_continue = func(key: String) -> void: continued.append(key))
	await _settle()
	var here: Control = picker.tiles[2]
	var other: Control = picker.tiles[3]
	_check((here.find_child("StageTagWords", true, false) as Label).text == "Stage 2 of 2" and here.find_child("CurrentPlay", true, false) != null and (here.find_child("CurrentRing", true, false) as Control).visible, "The current level wears the ring, the Play mark and its stage")
	_check(here.open_button.accessibility_name.ends_with(" · Stage 2 of 2 · Continue"), "Its tap is read as Continue: " + here.open_button.accessibility_name)
	_check(picker.tiles[0].find_child("StageTag", true, false) == null and picker.tiles[0].find_child("CurrentPlay", true, false) == null, "Other tiles carry neither")
	here.open_button.pressed.emit()
	_check(played == [str(picker.entries[2].key)], "A tap on the current picture plays it")
	other.run_button.pressed.emit()
	other.run_button.pressed.emit()
	_check(continued == [str(picker.entries[3].key)] and played.size() == 1, "The strip continues the other mode once, and plays nothing")
	other.open_button.pressed.emit()
	_check(played.size() == 2 and continued.size() == 1, "The picture above the strip plays")
	var strip := other.find_child("RunStrip", true, false) as Control
	var words := other.find_child("RunStripWords", true, false) as Control
	_check(strip.get_global_rect().grow(0.5).encloses(words.get_global_rect()) and other.get_global_rect().grow(0.5).encloses(strip.get_global_rect()), "The strip's words fit it")
	picker.open_world(WorldPicker.SPACE)
	_check(picker.tiles.is_empty(), "Space has no tiles")
	picker.free()

## On a 568x320 phone (the screen 720 units high), where each tap on a tile with a
## strip and a letter lands.
func _taps() -> void:
	TapReach.simulate(320.0 / 720.0)
	var picker := _picker(func(config: WorldPickerConfig) -> void:
		config.entries[0].letter_readable = true
		config.waiting = func(_key: String) -> Dictionary: return {"mode": "hard", "stage": 1, "stages": 2})
	await _settle()
	var tile: Control = picker.tiles[0]
	var strip := (tile.find_child("RunStrip", true, false) as Control).get_global_rect()
	var play: Button = tile.open_button
	var go: Button = tile.run_button
	var letter: Button = tile.letter_button
	var box := tile.get_global_rect()
	var x := box.get_center().x
	_check(_takes(tile, strip.get_center()) == go and _takes(tile, Vector2(x, strip.position.y + 1.0)) == go and _takes(tile, Vector2(x, strip.end.y - 1.0)) == go, "A tap on the drawn strip continues")
	var missed := 0
	for above: float in [1.0, 8.0, 20.0]:
		if _takes(tile, Vector2(x, strip.position.y - above)) != play: missed += 1
	_check(missed == 0 and _takes(tile, Vector2(x, strip.end.y + 2.0)) == play and _takes(tile, Vector2(box.position.x + 2.0, strip.get_center().y)) == play, "Just above, under and beside the strip plays")
	var reach := TapReach.TAP_POINTS / TapReach.points_per_unit(tile)
	var taken := TapReach.rect(letter)
	taken.position += letter.global_position
	_check(taken.size.x >= reach * 0.95 and taken.size.y >= reach * 0.95 and _takes(tile, taken.get_center()) == letter, "The letter button takes a finger's size: %s of %s" % [taken.size, reach])
	_check(not taken.intersects(strip) and not taken.has_point(Vector2(x, (box.position.y + strip.position.y) * 0.5)), "It takes neither the strip nor the middle of the picture")
	picker.free()
	TapReach.simulate(0.0)

## The tile's button a finger at `at` lands on: the topmost that takes it.
func _takes(tile: Control, at: Vector2) -> Button:
	for index in range(tile.get_child_count() - 1, -1, -1):
		var button := tile.get_child(index) as Button
		if button != null and TapReach.takes(button, at - button.global_position): return button
	return null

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
	if not Registry.opening_key().is_empty():
		_check(flow.current_level(shown) == str(shown[1].key), "The tutorial is passed over for one who is not new")
		first.start_here = true
	_check(flow.current_level(shown) == str(first.key), "A new player is offered the first chapter")
	host.marks = {str(first.mark): {"solo": true}}
	_check(flow.current_level(shown) == str(shown[1].key), "Then the next one not finished")
	var later: Dictionary = shown[2]
	_journal(str(later.key), 1)
	_check(flow.current_level(shown) == str(later.key) and flow.playing_run(str(later.key)) == {"mode": "normal", "stage": 2, "stages": int(later.stage_count)}, "A run left unfinished comes first")
	var parsed := SoloRunWaiting.parses
	SoloRunWaiting.use_path(WAITING)
	flow.current_level(shown)
	_check(SoloRunWaiting.parses == parsed, "An unchanged journal is not parsed again, even after a restart")
	_journal(str(later.key), int(later.stage_count))
	flow.current_level(shown)
	flow.current_level(shown)
	_check(SoloRunWaiting.parses == parsed + 1, "A changed journal is parsed once, and nothing waiting is remembered")
	_journal(str(later.key), 1)
	later.locked = true
	_check(flow.current_level(shown) == str(shown[1].key), "A run in a chapter that cannot be opened is passed over")
	later.locked = false
	shown[1].locked = true
	_journal(str(later.key), int(later.stage_count))
	_check(flow.current_level(shown) == str(shown[2].key), "A chapter that cannot be opened is passed over for the next one that can")
	for item: Dictionary in shown.slice(1): item.locked = true
	_check(flow.current_level(shown).is_empty(), "No current level when no chapter left can be opened")
	for item: Dictionary in shown.slice(2): item.locked = false
	shown[1].locked = false
	_journal(str(later.key), 1)
	for item: Dictionary in shown: host.marks[str(item.mark)] = {"solo": true}
	_check(flow.current_level(shown).is_empty(), "No current level once every chapter is finished")
	host.saves.data.settings.hard_chip = true
	host.hard = {str(first.key): {HardMode.SOLO: HardMode.DONE}}
	_check(flow.current_level(shown) == str(shown[1].key), "On Hard it offers the next not finished on Hard")
	flow.free()
	host.free()

## Whether a key's smaller picture is the one made from its current big picture
## (scripts/chapter_small_pictures.py writes the sidecar with the big file's SHA-256).
func _copy_matches_big(key: String, copy: String) -> bool:
	var big := Thumbnails.path(key)
	var sidecar := copy + ".sha256"
	if not FileAccess.file_exists(big) or not FileAccess.file_exists(sidecar):
		return false
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(FileAccess.get_file_as_bytes(big))
	return hashing.finish().hex_encode() == FileAccess.get_file_as_string(sidecar).strip_edges()

## The chapters that take a tile, so entry N is tile N: a solo only level (the story's Pip School) has a button beside the grid.
func _tiled() -> Array[Dictionary]:
	return WorldPicker.registry_entries().filter(func(item: Dictionary) -> bool: return not Registry.solo_only(str(item.key)))

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
