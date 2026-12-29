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

func _open(reduced: bool) -> Control:
	var config := WorldPickerConfig.new()
	config.entries = _tiled()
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
	_check(picker.state == "flora" and picker.tiles.size() == picker.entries.size(), "Flora and Fauna opens with a tile for every chapter")
	for step in range(3): await process_frame
	var tile: Control = picker.tiles[1]
	var title := tile.find_child("Title", true, false) as Label
	_check(title.text == str(picker.entries[1].title) and (tile.find_child("Number", true, false) as Label).text == "2", "A tile carries its number and the registry's chapter name")
	var grid := picker.find_child("WorldGrid", true, false) as GridContainer
	var view: Rect2 = picker._scroll.get_global_rect()
	_check(grid.columns == 4 and picker.tiles.slice(0, 12).all(func(one: Control) -> bool: return view.grow(1.0).encloses(one.get_global_rect())), "Twelve levels fit four across with no scrolling")
	_check(tile.open_button.size.is_equal_approx(tile.size) and tile.size.x > 200.0 and tile.size.y >= 150.0, "The whole picture takes the tap")
	var back_button: Control = picker.find_child("WorldBack", true, false)
	_check(back_button.size.y < 80.0 and back_button.size.x < 260.0, "The back button is a small pill, not its icon's size")
	tile.open_button.pressed.emit()
	_check(played == [str(picker.entries[1].key)], "A tap on a picture plays that level at once")
	tile.open_button.pressed.emit()
	_check(played.size() == 1, "A double tap plays it once")
	picker.open_world(WorldPicker.SPACE)
	await process_frame
	_check(picker.state == "space" and picker.tiles.is_empty(), "Space opens with no chapters")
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
	var numbered: Array = moving.entries.map(func(item: Dictionary) -> String: return str(item.key))
	var school: Dictionary = ChapterArt.entry("pip-school@1")
	school.start_here = true
	var with_school: Array[Dictionary] = [school]
	with_school.append_array(moving.config.entries)
	moving.set_entries(with_school)
	await process_frame
	_check(moving.entries.map(func(item: Dictionary) -> String: return str(item.key)) == numbered and moving.tile_for("pip-school@1") == null, "A solo only level takes no tile and no number")
	var beside: Button = moving.find_child("Aside", true, false)
	_check(beside != null and beside.text.ends_with(PlayerCopy.START_HERE) and moving.opener_for("pip-school@1") == beside, "It is a small button beside the grid")
	played.clear()
	beside.pressed.emit()
	_check(played == ["pip-school@1"], "which plays it")
	moving.config.playing = func(key: String) -> Dictionary: return {"mode": "normal", "stage": 2, "stages": 3} if key == "pip-school@1" else {}
	moving.set_entries(with_school)
	await process_frame
	beside = moving.opener_for("pip-school@1")
	_check(beside.text == "%s · %s" % [school.title, PlayerCopy.CONTINUE_STAGE % [2, 3]], "A run under way says its stage, as a tile does: " + beside.text)
	moving.config.playing = Callable()
	moving.set_entries(with_school)
	await process_frame
	beside = moving.opener_for("pip-school@1")
	moving.refresh_marks({str(school.mark): {"solo": true}})
	var fill := (beside.get_theme_stylebox("normal") as StyleBoxFlat).bg_color
	_check(beside.text == str(school.title) and fill == WorldPicker.ASIDE_FILL and beside.icon != null, "A finish while the picker is open ticks it and clears Start here and its mint: " + beside.text)
	# Back on the worlds page the button is gone: the flow's timed refresh must not meet it.
	moving._show("worlds")
	await process_frame
	_check(moving.aside_buttons.is_empty() and moving.opener_for("pip-school@1") == null, "Leaving the contents forgets its side button")
	moving.refresh_marks({})
	moving.refresh_current("pip-school@1")
	moving.free()

## A picker for `mode` on the contents page, over copies of the registry's entries.
func _configured(mode: String, setup: Callable = Callable()) -> Control:
	var config := WorldPickerConfig.new()
	config.mode = mode
	config.entries = _tiled()
	config.start = WorldPicker.FLORA
	config.reduced_motion = true
	config.play = func(key: String) -> void: played.append(key)
	config.back = func() -> void: left += 1
	if setup.is_valid(): setup.call(config)
	var picker: Control = WorldPicker.new(config)
	root.add_child(picker)
	return picker

## What every flow gets from the one picker: ticks, locks, Hard, the closing line,
## Back, and the current level.
func _behaviours() -> void:
	# Ticks follow the mode's own progress and restyle in place.
	var solo := _configured(WorldPickerConfig.SOLO, func(config: WorldPickerConfig) -> void:
		config.marks = {str(config.entries[0].mark): {"solo": true, "friend": false}})
	await process_frame
	await process_frame
	var first_tick := solo.tiles[0].find_child("ChapterDone", true, false) as Control
	var second_tick := solo.tiles[1].find_child("ChapterDone", true, false) as Control
	_check(first_tick.is_visible_in_tree() and not second_tick.is_visible_in_tree(), "A chapter done solo shows a tick; others none")
	var title := solo.tiles[1].find_child("Title", true, false) as Control
	var where := title.get_global_rect()
	var tile_before: Control = solo.tiles[1]
	solo.refresh_marks({str(solo.entries[1].mark): {"solo": true}})
	await process_frame
	_check(not first_tick.is_visible_in_tree() and second_tick.is_visible_in_tree() and solo.tiles[1] == tile_before and title.get_global_rect().is_equal_approx(where), "New marks move the tick in place without rebuilding or moving the name")
	_check(solo.tiles[1].open_button.accessibility_name.contains(" · done"), "A screen reader hears that it is done")
	solo.refresh_current(str(solo.entries[2].key))
	_check((solo.tiles[2].find_child("CurrentRing", true, false) as Control).visible and solo.tiles[2].find_child("CurrentPlay", true, false) != null and not (solo.tiles[1].find_child("CurrentRing", true, false) as Control).visible, "The current level wears the ring and the Play mark")
	var friend_marks := {str(solo.entries[2].mark): {"solo": false, "friend": true}}
	solo.free()
	var friends := _configured(WorldPickerConfig.FRIEND, func(config: WorldPickerConfig) -> void: config.marks = friend_marks)
	await process_frame
	_check((friends.tiles[2].find_child("ChapterDone", true, false) as Control).is_visible_in_tree() and not (friends.tiles[0].find_child("ChapterDone", true, false) as Control).is_visible_in_tree(), "Hosting reads the friend progress, not the solo one")
	var host_button := Driver.button(friends, str(friends.entries[0].key))
	_check(host_button.accessibility_name.ends_with(" · Host a room"), "A hosting picker names the action")
	friends.free()
	# Locks: a lock on the picture, the reason read out, a dimmed picture, and the tap still reports.
	var locked := _configured(WorldPickerConfig.SOLO, func(config: WorldPickerConfig) -> void:
		config.entries[1].locked = true
		config.entries[1].note = "Finish First Steps to open this chapter")
	await process_frame
	var key := str(locked.entries[1].key)
	var lock_button := Driver.button(locked, key)
	await process_frame
	var lock_tile: Control = locked.tile_for(key)
	var art := lock_tile.find_child("TilePicture", true, false) as CanvasItem
	_check(lock_tile.find_child("TileLock", true, false) != null and locked.tiles[0].find_child("TileLock", true, false) == null, "Only the locked chapter carries a lock")
	_check(lock_button.accessibility_name.contains("Finish First Steps"), "Its button names the reason")
	_check(art.self_modulate == ChapterArt.LOCKED_PICTURE_TINT and float(art.material.get_shader_parameter("saturation")) <= 0.35, "Its picture is dimmed and desaturated")
	played.clear()
	lock_button.pressed.emit()
	_check(played == [key], "A locked chapter is still reported on Play, so the screen can say why or offer it")
	locked.free()
	# Hard: its chip, its marks beside the tick, and no Hard in a duel.
	var toggled: Array[bool] = []
	var hard := _configured(WorldPickerConfig.SOLO, func(config: WorldPickerConfig) -> void:
		config.hard = HardMode.SOLO
		config.hard_chip = true
		config.hard_states = {str(config.entries[0].key): {"solo": HardMode.OPEN, "together": HardMode.LOCKED}}
		config.on_hard = func(on: bool) -> void: toggled.append(on))
	await process_frame
	var hard_mark: Control = hard.tiles[0].find_child("HardMark", true, false)
	_check(hard._hard_chip != null and hard_mark != null and hard_mark.look == HardMode.OPEN and hard.tiles[1].find_child("HardMark", true, false) == null, "Hard has its chip, and a tile shows the mark only once that hard play is open")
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
	_check(duel._hard_chip == null and duel.tiles[0].find_child("HardMark", true, false) == null and pick.accessibility_name.ends_with(" · Pick"), "A duel has no Hard chip or marks, and says Pick")
	duel.free()
	# The closing line, and no world labels in the pictures.
	root.size = Vector2i(1280, 960)
	var listed := _configured(WorldPickerConfig.SOLO)
	for step in range(3): await process_frame
	_check(listed.coming_soon != null and listed.coming_soon.visible and listed.coming_soon.text == PlayerCopy.CHAPTERS_COMING_SOON, "The grid closes with the more chapters line where it fits")
	var none := _configured(WorldPickerConfig.SOLO, func(config: WorldPickerConfig) -> void: config.entries = [] as Array[Dictionary])
	await process_frame
	_check(not none.coming_soon.visible, "A picker with no chapters shows no more chapters line")
	none.free()
	# More than twelve scroll, and the current level is in view when the grid opens.
	root.size = Vector2i(1280, 720)
	var many := _configured(WorldPickerConfig.SOLO, func(config: WorldPickerConfig) -> void:
		var more: Array[Dictionary] = []
		for i in range(30):
			var item: Dictionary = config.entries[i % config.entries.size()].duplicate()
			item.key = "%s@%d" % [str(item.key).get_slice("@", 0), i + 20]
			item.level_key = item.key
			more.append(item)
		config.entries = more
		config.current = str(more[29].key))
	for step in range(5): await process_frame
	var scroll: ScrollContainer = many._scroll
	_check(scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page, "Thirty levels scroll")
	_check(scroll.scroll_vertical > 0 and scroll.get_global_rect().grow(1.0).encloses(many.tiles[29].get_global_rect()), "The current level is in view when the grid opens")
	many.free()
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

## The chapters that take a tile, so entry N is tile N: a solo only level (the story's Pip School) has a button beside the grid.
func _tiled() -> Array[Dictionary]:
	return WorldPicker.registry_entries().filter(func(item: Dictionary) -> bool: return not Registry.solo_only(str(item.key)))

func _check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
	return value
