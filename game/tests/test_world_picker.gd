extends SceneTree
## The world picker prototype (presentation/world_picker.gd): it opens on two
## worlds of equal rank, Flora and Fauna lists exactly the registry's chapters
## and Space has none and is only teased; the flights, the chapter's stage lamps
## and Play follow a tap, with Reduce motion cutting rather than flying.
const WorldPicker = preload("res://presentation/world_picker.gd")
const WorldPickerConfig = preload("res://presentation/world_picker_config.gd")
const Registry = preload("res://services/chapter_registry.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const HardMode = preload("res://services/hard_mode.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const Driver = preload("res://tests/world_picker_driver.gd")
var checks := 0
var failures := 0
var played: Array[String] = []
var left := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	_lists()
	await _flow()
	await _behaviours()
	print("world_picker: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _lists() -> void:
	var entries := WorldPicker.registry_entries()
	_check(not entries.is_empty(), "The registry has chapters to list")
	var worlds := WorldPicker.worlds(entries)
	_check(worlds.size() == 2 and worlds[0].id == WorldPicker.FLORA and worlds[1].id == WorldPicker.SPACE, "Two worlds, Flora and Fauna then Space")
	var wanted: Array[String] = []
	var families := {}
	for key: String in Registry.offered_keys():
		if not Registry.solo_scene(key).is_empty(): families[key.get_slice("@", 0)] = true
	for family: String in families: wanted.append(family)
	var listed: Array[String] = []
	for key: String in worlds[0].chapters: listed.append(key.get_slice("@", 0))
	wanted.sort()
	var sorted_listed := listed.duplicate()
	sorted_listed.sort()
	_check(sorted_listed == wanted, "Flora and Fauna lists each chapter the registry offers once, however many versions it has")
	_check(worlds[1].chapters.is_empty() and not worlds[1].open and worlds[0].open, "Space has no chapters and is not open")
	var free_seen_after_paid := false
	var paid := false
	for item: Dictionary in entries:
		if bool(item.premium): paid = true
		elif paid: free_seen_after_paid = true
	_check(not free_seen_after_paid, "Free chapters come before the Full Journey")

func _open(reduced: bool) -> Control:
	var config := WorldPickerConfig.new()
	config.entries = WorldPicker.registry_entries()
	config.marks = {str(config.entries[0].mark): {"solo": true}}
	config.reduced_motion = reduced
	config.play = func(key: String) -> void: played.append(key)
	config.back = func() -> void: left += 1
	var picker: Control = WorldPicker.new(config)
	root.add_child(picker)
	return picker

func _flow() -> void:
	var picker := _open(true)
	await process_frame
	await process_frame
	_check(picker.state == "worlds" and picker.covers.has(WorldPicker.FLORA) and picker.covers.has(WorldPicker.SPACE), "It opens on the two volumes")
	_check(absf(picker.covers[WorldPicker.FLORA].size.y - picker.covers[WorldPicker.SPACE].size.y) < 2.0 and absf(picker.covers[WorldPicker.FLORA].size.x - picker.covers[WorldPicker.SPACE].size.x) < 2.0, "The volumes are of equal size")
	picker.open_world(WorldPicker.SPACE)
	_check(picker.state == "worlds", "Space's pages stay shut from the worlds page")
	var space: Control = picker.covers[WorldPicker.SPACE]
	_check(space.modulate != Color.WHITE and is_zero_approx(space.rotation), "With Reduce motion the shut cover still answers, without moving: %s" % space.modulate)
	picker.open_world(WorldPicker.FLORA)
	await process_frame
	_check(picker.state == "flora" and picker.rows.size() == picker.entries.size(), "Flora and Fauna opens with a line for every chapter")
	var title := picker.rows[1].find_child("Title", true, false) as Label
	_check(title.text == str(picker.entries[1].title), "A line carries the registry's chapter name")
	var dots: Control = picker.rows[1].find_child("Dots", true, false)
	_check(dots.count == maxi(int(picker.entries[1].stage_count), 1), "A line has one dot per stage")
	picker.select_chapter(1)
	await process_frame
	var play_button: Control = picker.rows[1].find_child("WorldPlay", true, false)
	var picture: Control = picker.rows[1].find_child("Picture", true, false)
	_check(picker.selected == 1 and picture != null and picker.rows[1].find_child("StageSquares", true, false) == null, "The chosen line opens in place with its picture and no stage squares")
	_check(play_button.size.x >= picture.size.x - 2.0 and play_button.size.y >= 60.0, "Play spans the opened line and is tall")
	_check(picture.size.x >= picker.rows[1].size.x * 0.9, "The picture spans the row")
	var back_button: Control = picker.find_child("WorldBack", true, false)
	_check(back_button.size.y < 80.0 and back_button.size.x < 260.0, "The back button is a small pill, not its icon's size")
	_check(picker.rows[0].size.y < 100.0 and picker.rows[2].size.y < 100.0, "Every other line keeps its size")
	picker._play_selected()
	_check(played == [str(picker.entries[1].key)], "Play opens the chosen chapter")
	picker.select_chapter(2)
	_check(picker.selected == 2 and not picker.rows[1].find_child("Detail", true, false).visible, "Choosing another line closes the first")
	picker.open_world(WorldPicker.SPACE)
	await process_frame
	_check(picker.state == "space" and picker.rows.is_empty(), "Space opens with no chapters")
	picker._go_back()
	_check(picker.state == "worlds", "Back from Space returns to the worlds")
	picker.open_world(WorldPicker.FLORA)
	await process_frame
	picker._go_back()
	_check(picker.state == "worlds", "Back from the contents returns to the worlds")
	picker._go_back()
	_check(left == 1, "Back from the worlds leaves the picker")
	picker.free()
	var moving := _open(false)
	await process_frame
	moving.open_world(WorldPicker.FLORA)
	await process_frame
	_check(moving.state == "flora", "With motion on it opens the same")
	moving.free()

## A picker for `mode` on the contents page, over copies of the registry's entries.
func _configured(mode: String, setup: Callable = Callable()) -> Control:
	var config := WorldPickerConfig.new()
	config.mode = mode
	config.entries = WorldPicker.registry_entries()
	config.start = WorldPicker.FLORA
	config.reduced_motion = true
	config.play = func(key: String) -> void: played.append(key)
	config.back = func() -> void: left += 1
	if setup.is_valid(): setup.call(config)
	var picker: Control = WorldPicker.new(config)
	root.add_child(picker)
	return picker

## What every flow gets from the one picker: ticks, locks, Hard, the closing line,
## Back, and a visible line above an opened one.
func _behaviours() -> void:
	# Ticks follow the mode's own progress and restyle in place.
	var solo := _configured(WorldPickerConfig.SOLO, func(config: WorldPickerConfig) -> void:
		config.marks = {str(config.entries[0].mark): {"solo": true, "friend": false}})
	await process_frame
	await process_frame
	var first_tick := solo.rows[0].find_child("ChapterDone", true, false) as Control
	var second_tick := solo.rows[1].find_child("ChapterDone", true, false) as Control
	var dots: Control = solo.rows[0].find_child("Dots", true, false)
	_check(first_tick.visible and not second_tick.visible and dots.filled == dots.count and (solo.rows[1].find_child("Dots", true, false)).filled == 0, "A chapter done solo shows a tick and full dots; others show neither")
	var title := solo.rows[1].find_child("Title", true, false) as Control
	var where := title.get_global_rect()
	var row_before: Control = solo.rows[1]
	solo.refresh_marks({str(solo.entries[1].mark): {"solo": true}})
	await process_frame
	_check(not first_tick.visible and second_tick.visible and solo.rows[1] == row_before and title.get_global_rect().is_equal_approx(where), "New marks move the tick in place without rebuilding or reflowing the name")
	var friend_marks := {str(solo.entries[2].mark): {"solo": false, "friend": true}}
	solo.free()
	var friends := _configured(WorldPickerConfig.FRIEND, func(config: WorldPickerConfig) -> void: config.marks = friend_marks)
	await process_frame
	_check((friends.rows[2].find_child("ChapterDone", true, false) as Control).visible and not (friends.rows[0].find_child("ChapterDone", true, false) as Control).visible, "Hosting reads the friend progress, not the solo one")
	var host_button := Driver.button(friends, str(friends.entries[0].key))
	await process_frame
	_check(host_button.text == "Host" and host_button.get_meta("completion_variant") == "friend" and host_button.accessibility_name.ends_with(" · Host a room"), "A hosting picker says Host and names the action")
	friends.free()
	# Locks: a lock beside the name, the reason in the opened line, a dimmed picture, and Play still reports.
	var locked := _configured(WorldPickerConfig.SOLO, func(config: WorldPickerConfig) -> void:
		config.entries[1].locked = true
		config.entries[1].note = "Finish First Steps to open this chapter")
	await process_frame
	var key := str(locked.entries[1].key)
	var lock_button := Driver.button(locked, key)
	await process_frame
	var lock_row: Control = locked.row_for(key)
	var caption := lock_row.find_child("Caption", true, false) as Label
	var art := lock_row.find_child("LevelPicture", true, false) as CanvasItem
	_check(lock_row.find_child("RowLock", true, false) != null and locked.rows[0].find_child("RowLock", true, false) == null, "Only the locked chapter carries a lock")
	_check(caption.text.begins_with("Finish First Steps") and caption.get_theme_color("font_color") == ChapterArt.GOLD and lock_button.accessibility_name.contains("Finish First Steps"), "Its opened line says why in gold, and its button names the reason")
	_check(art.self_modulate == ChapterArt.LOCKED_PICTURE_TINT and art.material != null, "Its picture is dimmed and desaturated")
	played.clear()
	lock_button.pressed.emit()
	_check(played == [key], "A locked chapter is still reported on Play, so the screen can say why or offer it")
	locked.free()
	# Hard: its chip, its marks after the tick, and no Hard in a duel.
	var toggled: Array[bool] = []
	var hard := _configured(WorldPickerConfig.SOLO, func(config: WorldPickerConfig) -> void:
		config.hard = HardMode.SOLO
		config.hard_chip = true
		config.hard_states = {str(config.entries[0].key): {"solo": HardMode.OPEN, "together": HardMode.LOCKED}}
		config.on_hard = func(on: bool) -> void: toggled.append(on))
	await process_frame
	var hard_mark: Control = hard.rows[0].find_child("HardMark", true, false)
	_check(hard._hard_chip != null and hard_mark != null and hard_mark.look == HardMode.OPEN and hard.rows[1].find_child("HardMark", true, false) == null, "Hard has its chip, and a line shows the mark only once that hard play is open")
	hard._hard_chip.button_pressed = true
	_check(toggled == [true] and hard.config.hard_on, "The Hard chip tells the screen, which hands back its chapters")
	hard.refresh_hard({str(hard.entries[0].key): {"solo": HardMode.DONE, "together": HardMode.LOCKED}})
	_check(hard_mark.look == HardMode.DONE, "Hard marks restyle in place")
	hard.free()
	var duel := _configured(WorldPickerConfig.DUEL, func(config: WorldPickerConfig) -> void:
		config.hard = HardMode.SOLO
		config.hard_chip = true
		config.hard_states = {str(config.entries[0].key): {"solo": HardMode.OPEN}})
	await process_frame
	var pick := Driver.button(duel, str(duel.entries[0].key))
	_check(duel._hard_chip == null and duel.rows[0].find_child("HardMark", true, false) == null and pick.text == "Pick", "A duel has no Hard chip or marks, and says Pick")
	duel.free()
	# The closing line, and no world labels in the pictures.
	var listed := _configured(WorldPickerConfig.SOLO)
	await process_frame
	_check(listed.coming_soon != null and listed.coming_soon.visible and listed.coming_soon.text == PlayerCopy.CHAPTERS_COMING_SOON, "The list closes with the more chapters line")
	var none := _configured(WorldPickerConfig.SOLO, func(config: WorldPickerConfig) -> void: config.entries = [] as Array[Dictionary])
	await process_frame
	_check(not none.coming_soon.visible, "A picker with no chapters shows no more chapters line")
	none.free()
	# An opened line keeps the whole line above it in view.
	var last: int = listed.rows.size() - 1
	listed.select_chapter(last)
	for step in range(4): await process_frame
	var scroll: ScrollContainer = listed._scroll
	var above: Control = listed.rows[last - 1]
	var opened_top: float = listed.rows[last].get_global_rect().position.y
	_check(scroll.get_global_rect().grow(1.0).encloses(above.get_global_rect()) and opened_top >= scroll.get_global_rect().position.y and opened_top < scroll.get_global_rect().end.y, "Opening a line keeps the line above it whole in view, and its own top")
	listed.select_chapter(-1)
	for step in range(4): await process_frame
	var shut: Control = listed.rows[last]
	_check(shut.size.y < 100.0, "A closed line goes back to its own height")
	# Back: the weight comes from the shared theme; Back from the contents leaves a direct picker.
	var back_button := listed.find_child("WorldBack", true, false) as Button
	_check(not back_button.has_theme_font_override("font"), "The Back button takes its font weight from the shared theme")
	left = 0
	listed.config.direct = true
	listed._go_back()
	_check(left == 1, "Back from the contents of a direct picker leaves it")
	listed.config.direct = false
	listed._go_back()
	_check(left == 1 and listed.state == "worlds", "Back from the contents of a Play Solo picker goes to the worlds first")
	listed.free()

func _check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
	return value
