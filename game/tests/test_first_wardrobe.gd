extends SceneTree
## The two Wardrobe pages a new player starts on (services/first_wardrobe.gd, presentation/first_wardrobe.gd) and the free
## Sleep they put on (services/ability_state.gd). The words here are stand-ins: the game reads its own from the build.
## With the story off there are no pages; tests/test_story_opening.gd runs the rest with it on.
const FirstWardrobe = preload("res://services/first_wardrobe.gd")
const FirstOpening = preload("res://services/first_opening.gd")
const Flow = preload("res://presentation/first_opening_flow.gd")
const Pages = preload("res://presentation/first_wardrobe.gd")
const Tabs = preload("res://presentation/wardrobe_tabs.gd")
const Personality = preload("res://services/personality.gd")
const TalkScript = preload("res://services/talk_script.gd")
const AbilityState = preload("res://services/ability_state.gd")
const AbilityEquip = preload("res://services/ability_equip.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
const Main = preload("res://main.gd")
const Storage = preload("res://services/local_save.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const AudioMix = preload("res://services/audio_mix.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SERVER := "https://example.test"
const OWNER := "player-one"
var checks := 0
var failures := 0
var directory := ""

class AppFlow extends Flow:
	func _app_itself() -> bool: return true

class App extends Main:
	var opened: Array = []
	var said: Array = []
	func _chapter_marks() -> Dictionary: return {}
	func _toast(text: String) -> void: said.append(text)
	func _open_chapter_preview(scene: String, _replay_context: Dictionary = {}, _hard: Dictionary = {}) -> void:
		opened.append(scene)

static func stand_in() -> Dictionary:
	var line := func(mood: String, text: Variant) -> Dictionary: return {"speaker": "elder", "mood": mood, "place": "panel", "text": text}
	var options: Array = ["One.", "Two.", "Three.", "Four."].map(func(text: String) -> Dictionary: return {"text": text, "leads_to": []})
	return {"id": "wardrobe", "scenes": [
		{"trigger": "wardrobe_open", "lines": [line.call("normal", ["Hello there. <cane_tap>", "Again."]), line.call("joy", ["Which?"]), {"choice": "orange", "options": options}]},
		{"trigger": "wardrobe_back", "lines": [line.call("thinking", ["Back."])]},
		{"trigger": "wardrobe_first_item_tried", "lines": [line.call("normal", ["Worn."])]}]}

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	directory = "user://first-wardrobe-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(directory.path_join("talk"))
	TalkScript.folder = directory.path_join("talk") + "/"
	_check(not FirstWardrobe.offered(), "No words, no pages")
	var file := FileAccess.open(TalkScript.path(FirstWardrobe.KEY), FileAccess.WRITE)
	file.store_string(JSON.stringify(stand_in()))
	file.close()
	_words()
	if Index.story_on():
		_free_sleep()
		await _pages()
		await _resume()
	else: _story_off()
	_remove(directory)
	print("FIRST WARDROBE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _words() -> void:
	var words := FirstWardrobe.words()
	_same(words.hello.map(func(line: Dictionary) -> String: return line.text), ["Hello there.", "Again."], "The hello is read page by page, without its action tags")
	_same([words.ask.text, words.ask.mood, words.answers, words.back.text, words.worn.text], ["Which?", "joy", ["One.", "Two.", "Three.", "Four."], "Back.", "Worn."], "The question, its answers and the two lines after")
	var short := stand_in()
	short.scenes.pop_back()
	_same(FirstWardrobe.parse(short), {}, "A file short of a line has no pages")
	_same(Tabs.list(["hat"], {"abilities_on": true}), ["hat", Tabs.ABILITIES] as Array[String], "There is no Talk tab")

func _story_off() -> void:
	_check(not FirstWardrobe.offered() and AbilityState.free_level("sleep") == 0, "With the story off there are no pages and nothing is free")
	var state: RefCounted = AbilityState.new(directory.path_join("off.json"))
	_check(not state.wear("", "", "sleep") and state.equipped().is_empty(), "and nothing is put on")

func _free_sleep() -> void:
	var path := directory.path_join("abilities.json")
	var state: RefCounted = AbilityState.new(path)
	_check(state.equipped().is_empty(), "Nothing is worn before it is put on")
	_check(not state.wear("", "", "swap"), "A new player can wear no other")
	_check(state.wear("", "", "sleep"), "Sleep goes on with no player and no server")
	_same(AbilityState.new(path).equipped(), {"id": "sleep", "level": 1}, "and is still on after a restart")
	# An older server sells abilities and leaves Sleep out; then one with abilities off.
	var rules := {"max_level": 3, "xp": {"2": 10, "3": 30}, "steps": {"common": [{"currency": "pollen", "price": 1}, {"currency": "pollen", "price": 2}, {"currency": "pollen", "price": 3}]},
		"abilities": {"sleep": "common"}}
	state.note_view(SERVER, OWNER, {"abilities": {"rules": rules, "levels": {}}})
	_same(state.equipped(), {"id": "sleep", "level": 1}, "The first read keeps it on")
	_check(state.worn(SERVER, OWNER) == "sleep" and state.level(SERVER, OWNER, "sleep") == 1, "as the player's own")
	_same(state.next_step(SERVER, OWNER, "sleep").get("level"), 2, "What is left to buy is the second level")
	state.note_view(SERVER, OWNER, {})
	_same(state.equipped(), {"id": "sleep", "level": 1}, "A server with abilities off does not take it off")
	state.note_view(SERVER, OWNER, {"abilities": {"rules": rules, "levels": {"sleep": 2}}})
	_same(state.equipped(), {"id": "sleep", "level": 2}, "A level bought counts")
	_check(state.wear("", "", "") and state.equipped().is_empty(), "Taken off with the player not yet read, it is off the player's")

func _app() -> App:
	Flow._level_opened = false
	var app := App.new()
	app.saves = Storage.new(directory.path_join("journey-%d.json" % Time.get_ticks_usec()))
	root.add_child(app)
	app.set_process(false)
	app.set_physics_process(false)
	app.first_opening = AppFlow.new(app)
	app.first_opening.decide()
	return app

func _open(app: App) -> Pages:
	app._show_home()
	for _frame in range(4): await process_frame
	return app.first_opening.pages

## A tap of its own, well after the last one.
func _press(pages: Pages, button: String) -> void:
	pages._acted_at = -Pages.TouchInput.SAME_TAP_MSEC
	_tap(pages, button)

func _tap(pages: Pages, button: String) -> void:
	(pages.page().find_child(button, true, false) as Button).pressed.emit()

func _pages() -> void:
	AbilityState.use_shared(AbilityState.new(directory.path_join("worn.json")))
	var app := _app()
	var pages: Pages = await _open(app)
	_check(pages != null and app.mode == Pages.MODE and app.opened.is_empty(), "A new player meets the Wardrobe before the level")
	var model: Dictionary = pages.model()
	_check(model.talking and not model.has("talk") and model.guide.text == "Hello there." and model.guide.waits, "Elder says hello first")
	var words := pages.page().find_child("GuideWords", true, false) as Label
	_check(Rect2(Vector2.ZERO, pages.page().guide.size).encloses(Rect2(words.position, words.size)), "His words are on the plank from the first frame: %s" % [words.size])
	# "Tap to continue" has its own row under the words, however long the line and however narrow the plank.
	var guide: Control = pages.page().guide
	var was: Vector2 = guide.size
	for wide: float in [was.x, 420.0]:
		guide.size.x = wide
		guide.say("Good morning. I knocked yesterday, but you were asleep. " + "Again. ".repeat(int(wide) % 2 + 3), "calm", {}, true)
		guide.finish()
		var tap: Control = guide._more
		# talk_go_on.gd draws its letters from 6 under its place, their tops a full size above that.
		var tap_top: float = tap.position.y + 6.0 - tap._font.get_ascent(tap.SIZE)
		_check(tap.visible and words.position.y + words.size.y <= tap_top and tap.position.y + 14.0 <= guide.custom_minimum_size.y, "Tap to continue is under the words at %d wide: %s over %s" % [wide, words.position.y + words.size.y, tap_top])
	guide.size = was
	guide.say(model.guide.text, "calm", {}, true)
	var next := pages.page().action_button as Button
	_check(model.pip_name == "" and next.disabled and next.modulate.a == 0.0, "Nothing to press or name before the question")
	pages.page().guide_tapped.emit()
	pages.page().guide_tapped.emit()
	model = pages.model()
	_check(model.guide.text == "Which?" and model.talk.picked == "" and model.pip_name == "" and not next.disabled and next.modulate.a == 1.0, "The question brings Next, with no pip picked")
	# A phone's bottom inset takes height from the page: the four names stay whole.
	app.overlay.offset_bottom -= 50.0
	for _frame in range(4): await process_frame
	var list := (pages.page().find_child("WardrobeScroll", true, false) as Control).get_global_rect()
	for answer: Node in pages.page().answers.get_children():
		var named: float = (answer.get_global_rect().position.y + answer._name.position.y + answer._name.size.y)
		_check(named <= list.end.y + 0.5, "%s is whole on a short safe height: %s under %s" % [answer.name, named, list.end.y])
	app.overlay.offset_bottom += 50.0
	_press(pages, "Answer_calm")
	_same(Personality.own(app.saves.data.settings), Personality.CALM, "A tap on a pip is kept at once")
	_same((pages.page().find_child("WardrobeItemName", true, false) as Label).text, "Calm", "and the big pip is that one")
	_press(pages, "WardrobeKind_hat")
	_same(app.said, [PlayerCopy.WARDROBE_NOTHING_OWNED], "A tab with nothing says why")
	_press(pages, "WardrobeAction")
	_tap(pages, "WardrobeAction")
	_check(AbilityEquip.equipped().is_empty(), "A double tap on Next does not put Sleep on unseen")
	model = pages.model()
	_check(model.tab == "abilities" and model.action.label == PlayerCopy.WARDROBE_WEAR and model.abilities_view.entries[0].level == 1, "Next: the one thing for its back")
	app.said.clear()
	pages.page().item_chosen.emit("swap")
	_same(app.said, [PlayerCopy.LEVEL_NEEDS % 3], "Another one says the level it needs")
	_press(pages, "WardrobeAction")
	_tap(pages, "WardrobeAction")
	for _frame in range(4): await process_frame
	_check(app.mode == Pages.MODE and app.opened.is_empty(), "A double tap on Wear does not leave for the level")
	model = pages.model()
	_check(model.action.label == PlayerCopy.WARDROBE_DONE and model.guide.text == "Worn.", "Wear puts it on, and the button is Done")
	_same(AbilityEquip.equipped(), {"id": "sleep", "level": 1}, "The level to come wears it")
	_check(_heard(app, Pages.CRASH) and model.guide.after == Pages.CRASH_SECONDS, "Things come down the first time, and Elder lets them")
	_check(SoundCues.clip(SoundCues.CUES[Pages.CRASH]).get_length() <= Pages.CRASH_SECONDS, "all the way")
	pages.page().action_pressed.emit("sleep")
	pages.page().action_pressed.emit("sleep")
	_check(_heard(app, "ui_ability_equip") and pages.model().guide.after == 0.0, "Off and on again is the plain sound")
	var guide: Control = pages.page().guide
	guide.say("Waits.", "normal", {}, false, 5.0)
	guide._process(4.9)
	_check(guide.words.visible_characters == 0, "Not a letter until then")
	guide._process(60.0)
	_check(guide.typed(), "and then the whole line")
	_check(pages.page().find_child("WardrobeKind_talk", true, false) == null and model.bubble == Personality.CALM, "No Talk chip: the bubble by the pip says how it talks")
	_press(pages, "WardrobeTalkBubble")
	_check(pages.model().talking and pages.model().talk.picked == Personality.CALM, "The bubble goes to the question")
	_press(pages, "WardrobeAction")
	_press(pages, "WardrobeBack")
	_check(pages.model().talking and pages.model().has("talk"), "Back goes to the question")
	_press(pages, "WardrobeAction")
	_press(pages, "WardrobeAction")
	for _frame in range(4): await process_frame
	_same(app.saves.data[FirstWardrobe.SAVE_KEY], FirstWardrobe.DONE, "Done is kept")
	_same(app.opened, [Registry.solo_scene(Registry.opening_key())], "and the level opens")
	app.queue_free()
	await process_frame

func _heard(app: App, cue: String) -> bool:
	var clip := SoundCues.clip(SoundCues.CUES[cue])
	return (app.soundscape.voices + [app.soundscape.long_voice]).any(func(voice: AudioStreamPlayer) -> bool: return voice.stream == clip)

func _resume() -> void:
	AbilityState.use_shared(AbilityState.new(directory.path_join("resume.json")))
	var app := _app()
	var pages: Pages = await _open(app)
	pages.page().tab_chosen.emit("abilities")
	_press(pages, "WardrobeAction")
	AudioMix.set_volumes(1.0, 0.0, 1.0)
	_press(pages, "WardrobeAction")
	_check(pages.model().guide.text == "Worn." and pages.model().guide.after == 0.0, "With the sound off he waits for nothing")
	AudioMix.set_volumes(1.0, 1.0, 1.0)
	var saved := app.saves.data.duplicate(true)
	app.queue_free()
	await process_frame
	var again := _app()
	again.saves.data.merge(saved, true)
	again.first_opening.value = FirstOpening.LEVEL
	pages = await _open(again)
	_check(pages != null and pages.model().tab == "abilities", "An app closed on the second page comes back to it")
	pages.page().action_pressed.emit("sleep")
	pages.page().action_pressed.emit("sleep")
	_check(pages.model().guide.text == "Worn." and not _heard(again, Pages.CRASH), "and nothing comes down a second time")
	_press(pages, "WardrobeBack")
	_press(pages, "WardrobeBack")
	for _frame in range(4): await process_frame
	_check(again.saves.data[FirstWardrobe.SAVE_KEY] == FirstWardrobe.DONE and again.opened.size() == 1, "Back from the first page goes on to the level")
	again.queue_free()
	await process_frame
	_gates()
	AbilityState.use_shared(null)

## The cards' levels are the server's own (not to hand in a copy without the backend).
func _gates() -> void:
	var source := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../backend/src/pollen/player-level.ts"))
	if source.is_empty(): return
	var found := RegEx.create_from_string("gates: Object\\.freeze\\(\\{([^}]*)\\}").search(source)
	_check(found != null, "The server's gates are read")
	if found == null: return
	var gates := {}
	for pair: String in found.get_string(1).split(","): gates[pair.get_slice(":", 0).strip_edges()] = int(pair.get_slice(":", 1))
	_same(Pages.GATES, {"sleep": gates.ability_tier_2, "swap": gates.swap, "lifesaver": gates.lifesaver, "throw": gates.throw}, "The cards ask the server's levels")

func _remove(path: String) -> void:
	for folder: String in DirAccess.get_directories_at(path): _remove(path.path_join(folder))
	for name: String in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(name))
	DirAccess.remove_absolute(path)

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if okay: return
	failures += 1
	push_error(label)
	print("FAIL: " + label)
