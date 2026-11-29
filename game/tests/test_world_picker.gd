extends SceneTree
## The world picker prototype (presentation/world_picker.gd): it opens on two
## worlds of equal rank, Flora and Fauna lists exactly the registry's chapters
## and Space has none and is only teased; the flights, the chapter's stage lamps
## and Play follow a tap, with Reduce motion cutting rather than flying.
const WorldPicker = preload("res://presentation/world_picker.gd")
const Registry = preload("res://services/chapter_registry.gd")
var checks := 0
var failures := 0
var played: Array[String] = []
var left := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	_lists()
	await _flow()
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
	var picker: Control = WorldPicker.new()
	picker.entries = WorldPicker.registry_entries()
	picker.marks = {str(picker.entries[0].mark): {"solo": true}}
	picker.reduced_motion = reduced
	picker.play = func(key: String) -> void: played.append(key)
	picker.back = func() -> void: left += 1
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

func _check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
	return value
