extends SceneTree
## The stamp book: what each level shows (services/stamp_book.gd), its stamps, the open book at the screens it must fit,
## still once painted, the stamp landing beside a finish card, Home's button and the first talk over the page.
const StampBook = preload("res://services/stamp_book.gd")
const StampArt = preload("res://presentation/letter/stamp_art.gd")
const StampPage = preload("res://presentation/stamp_book/stamp_page.gd")
const StampLanding = preload("res://presentation/stamp_book/stamp_landing.gd")
const StampScene = preload("res://presentation/stamp_book/stamp_scene.gd")
const HomeMenu = preload("res://presentation/home_menu.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const TalkScript = preload("res://services/talk_script.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SCREENS := {"phone": Vector2i(1600, 720), "wide": Vector2i(2160, 720), "16:9": Vector2i(1280, 720), "tablet": Vector2i(1280, 880)}

var checks := 0
var failures := 0
var _folder := ""
var _backs := 0

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _run() -> void:
	_folder = "user://stamp-book-test-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(_folder)
	_off()
	OS.set_environment(Index.STORY_ENV, "1")
	_rule()
	_art()
	await _pages()
	await _landing()
	await _home_button()
	await _first_talk()
	OS.set_environment(Index.STORY_ENV, "")
	StampBook.use_path(StampBook.PATH)
	for file: String in DirAccess.get_files_at(_folder): DirAccess.remove_absolute(_folder.path_join(file))
	DirAccess.remove_absolute(_folder)
	print("AFTER YOU STAMP BOOK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _fresh(name: String) -> void:
	StampBook.use_path(_folder.path_join(name + ".json"))

func _off() -> void:
	OS.set_environment(Index.STORY_ENV, "")
	if Index.STORY: return
	_fresh("off")
	StampBook.sync([StampBook.RULE.opens_after])
	StampBook.finished("first-steps@2", true)
	StampBook.waiting("room", "first-steps@2")
	_check(not StampBook.is_open() and not FileAccess.file_exists(_folder.path_join("off.json")), "With the story off nothing shows and nothing is written")

func _rule() -> void:
	var opener: String = StampBook.RULE.opens_after
	_fresh("rule")
	StampBook.finished("first-steps@2", true)
	_check(not StampBook.is_open() and StampBook.stamp("first-steps", true) == StampBook.RING, "A finish before the book is there leaves a plain ring")
	_check(StampBook.stamp("relay-isles", false) == StampBook.EMPTY, "A level not cleared is empty")
	StampBook.finished(opener + "@1", true)
	_check(StampBook.is_open() and StampBook.stamp(opener, true) == StampBook.RING and not StampBook.due(opener + "@1"), "The opening level shows the book and holds a plain ring")
	_check(StampBook.stamp("first-steps", true) == StampBook.RING, "What was cleared earlier keeps its ring")
	StampBook.finished("relay-isles@3", false)
	_check(StampBook.stamp("relay-isles", true) == StampBook.RING, "Only opening a finished level again changes nothing")
	StampBook.finished("first-steps@2", true)
	_check(StampBook.stamp("first-steps", true) == StampBook.PICTURE and StampBook.due("first-steps@2"), "Finishing an old level again gives its picture, still to land")
	StampBook.landed("first-steps@2")
	_check(not StampBook.due("first-steps@2"), "It lands once")
	StampBook.finished("first-steps@2", true)
	_check(not StampBook.due("first-steps@2"), "Another finish lands nothing")
	StampBook.finished(opener + "@1", true)
	_check(StampBook.stamp(opener, true) == StampBook.RING, "The opening level never gets a picture")
	StampBook.waiting("room-a", "high-and-low@2")
	StampBook.finished("high-and-low@2", false, "room-b")
	_check(StampBook.stamp("high-and-low", false) == StampBook.EMPTY, "Another room's card does not count")
	StampBook.finished("high-and-low@2", false, "room-a")
	_check(StampBook.due("high-and-low@2"), "A room seen unfinished counts when its finish is seen")
	_fresh("synced")
	StampBook.sync(["first-steps"])
	_check(not StampBook.is_open(), "Other clears do not show the book")
	StampBook.sync(["first-steps", opener])
	_check(StampBook.is_open() and StampBook.stamp("first-steps", true) == StampBook.RING, "An existing save opens the book with plain rings")
	var broken := FileAccess.open(_folder.path_join("broken.json"), FileAccess.WRITE)
	broken.store_string("{nonsense")
	broken.close()
	_fresh("broken")
	_check(not StampBook.is_open() and StampBook.stamp("first-steps", false) == StampBook.EMPTY, "A broken file reads as none")

func _art() -> void:
	var rings := {}
	for key: String in Registry.offered_keys():
		var level := key.get_slice("@", 0)
		if level not in StampBook.RULE.ring_always:
			_check(StampArt.PRINTS.has(level), "Every level has its picture stamp: " + level)
			var picture := StampArt.print_texture(level, true, 112.0).get_image()
			_check(picture.get_size() == Vector2i(112, 112) and not picture.get_used_rect().size.x < 60, "The picture stamp draws: " + level)
		var ring := StampArt.print_texture(level, false, 112.0).get_image()
		_check(ring.get_used_rect().size.x >= 60, "The plain ring draws: " + level)
		_check(ring.get_data() == StampArt.print_texture(level, false, 112.0).get_image().get_data(), "A level's ring is the same every time: " + level)
		rings[ring.get_data()] = true
	_check(rings.size() > 6, "The rings differ from level to level")

func _levels(count: int, cleared: int, long: bool = false) -> Array:
	var keys := Registry.offered_keys()
	var result: Array = []
	for index in range(count):
		var key: String = keys[index % keys.size()]
		var level := key.get_slice("@", 0) if index < keys.size() else "more-%d" % index
		result.append({"level": level, "title": "The Very Long Way Round the Sleeping Conservatory" if long else str(Registry.descriptor(key).title), "cleared": index < cleared})
	return result

func _frames(count: int = 3) -> void:
	for index in range(count): await process_frame

func _pages() -> void:
	_fresh("pages")
	StampBook.sync([StampBook.RULE.opens_after])
	for level: String in ["the-falls", "long-way-home"]: StampBook.finished(level + "@1", true)
	var total := Registry.offered_keys().size()
	for screen: String in SCREENS:
		root.size = SCREENS[screen]
		root.content_scale_size = SCREENS[screen]
		for case: Array in [[total, 1, false], [total, total, true], [9, 4, false], [18, 9, true]]:
			var page := StampPage.new(ThemeDB.fallback_font, _levels(case[0], case[1], case[2]), func() -> void: _backs += 1)
			root.add_child(page)
			await _frames()
			var bounds := page.get_global_rect()
			var book: Control = page.find_child("StampBookPages", true, false)
			var names := book.find_children("Name_*", "Label", false, false)
			var what := "%s, %d levels" % [screen, case[0]]
			_check(names.size() == case[0], "Every level is in the book: " + what)
			for index in range(names.size()):
				var label: Label = names[index]
				_check(bounds.encloses(label.get_global_rect()) and book.get_global_rect().grow(1.0).encloses(label.get_global_rect()), "A name stays in the book: %s, %s" % [what, label.text])
				_check(not label.accessibility_name.is_empty(), "A screen reader has a name to read: " + what)
				for other in range(index + 1, names.size()):
					_check(not label.get_global_rect().grow(-1.0).intersects((names[other] as Label).get_global_rect().grow(-1.0)), "Names do not overlap: %s, %s and %s" % [what, label.text, names[other].text])
			var stamps := book.get_children().filter(func(node: Node) -> bool: return node is TextureRect)
			var expected := names.filter(func(node: Node) -> bool: return node.get_meta(&"stamp") != StampBook.EMPTY).size()
			_check(stamps.size() == expected, "A stamp for every level cleared and no more: " + what)
			var painted: int = page.painted
			await _frames(5)
			_check(page.painted == painted and painted > 0, "Nothing is painted again while nothing changes: " + what)
			var before := _backs
			page.back_button.pressed.emit()
			_check(_backs == before + 1 and page.back_button.accessibility_name == "Back", "The back button leaves: " + what)
			page.free()
	root.size = SCREENS.phone
	root.content_scale_size = SCREENS.phone

func _landing() -> void:
	for fresh: bool in [true, false]:
		var holder := Control.new()
		holder.size = Vector2(1600, 720)
		root.add_child(holder)
		var card := PanelContainer.new()
		card.position = Vector2(1040, 100)
		card.size = Vector2(540, 450)
		holder.add_child(card)
		var landing := StampLanding.new("long-way-home", ThemeDB.fallback_font, fresh, true, null)
		var thumps := [0]
		landing.landed.connect(func() -> void: thumps[0] += 1)
		holder.add_child(landing)
		await _frames(4)
		var page: Control = landing.find_child("StampPage", false, false)
		_check(thumps[0] == int(fresh), "Only a fresh landing counts as landed (fresh %s)" % fresh)
		_check(page != null and landing.down and page.accessibility_name == PlayerCopy.STAMP_NEW, "The stamp is down (fresh %s)" % fresh)
		if page != null:
			_check(page.position.x + page.size.x < card.position.x and page.position.x > 0, "It stands left of the card (fresh %s)" % fresh)
			_check(landing.mouse_filter == Control.MOUSE_FILTER_IGNORE and page.mouse_filter == Control.MOUSE_FILTER_IGNORE, "It takes no tap")
		holder.free()

func _home_button() -> void:
	var holder := Control.new()
	holder.size = Vector2(1280, 720)
	root.add_child(holder)
	var menu := HomeMenu.new()
	holder.add_child(menu)
	var nothing := func() -> void: pass
	var actions := {}
	for name: String in ["play", "solo", "friends", "replays", "invite", "whats_new", "leaderboard", "settings", "full_journey", "picture", "stamps"]: actions[name] = nothing
	menu.build(actions, ThemeDB.fallback_font)
	await _frames()
	_check(not menu.stamps_button.visible, "Home hides the button until the book is there")
	_check(menu.show_stamps(true) and not menu.show_stamps(true), "It shows once")
	await _frames()
	var button := menu.stamps_button.get_global_rect()
	_check(button.size.y >= 48.0 and holder.get_global_rect().encloses(button) and not button.intersects(menu.picture_button.get_global_rect()), "The button sits left of the camera: %s" % button)
	_check(menu.stamps_button in menu.header_actions(), "The island keeps clear of it")
	holder.free()

func _first_talk() -> void:
	var folder := _folder.path_join("talk") + "/"
	DirAccess.make_dir_recursive_absolute(folder)
	var level: String = StampBook.RULE.opens_after
	var file := FileAccess.open(folder + level.replace("-", "_") + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"scenes": [{"trigger": StampBook.RULE.scene, "lines": [{"speaker": "keeper", "mood": "normal", "place": "panel", "text": ["One."]}, {"picture": "something drawn"}]}]}))
	file.close()
	TalkScript.folder = folder
	var page := Control.new()
	page.size = Vector2(1600, 720)
	root.add_child(page)
	var skip := func() -> Button: return Button.new()
	var first := StampScene.new()
	first.run.seen.path = _folder.path_join("seen.json")
	_check(first.open(page, null, true, skip), "The talk opens the first time")
	await _frames()
	_check(first.run.running and first.view != null, "It is up over the page")
	first.run.skip()
	await _frames()
	_check(page.get_child_count() == 0, "Skip takes it away")
	var again := StampScene.new()
	again.run.seen.path = first.run.seen.path
	_check(not again.open(page, null, true, skip), "Once heard it stays away")
	TalkScript.folder = TalkScript.FOLDER
	DirAccess.remove_absolute(folder + level.replace("-", "_") + ".json")
	DirAccess.remove_absolute(folder)
	page.free()
