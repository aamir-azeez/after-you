extends SceneTree
## The story's letters and hints (services/level_words.gd), with made-up words: they stand where the chapter has a story and the
## file has an entry, today's words stand everywhere else, solo lines stay solo, and the letter card shows sender and sign-off.
const LevelWords = preload("res://services/level_words.gd")
const Index = preload("res://content/chapters/index.gd")
const Registry = preload("res://services/chapter_registry.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ChapterControls = preload("res://presentation/chapter_controls.gd")
const LetterView = preload("res://presentation/letter/letter_view.gd")
const CastNames = preload("res://services/cast_names.gd")
const MADE := "user://level-words-test.json"
## The newest version of a level and an older one.
const KEY := "relay-isles@3"
const OTHER := "first-steps@2"
## One whose letter calls the pips by name.
const PIPS := "high-and-low@2"
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var plain := Registry.letter(OTHER)
	var lift := PlayerCopy.from_canonical(PlayerCopy.FIRST_STEPS_LIFT_HINT_A)
	var grow := PlayerCopy.from_canonical(PlayerCopy.FIRST_STEPS_GROW_HINT_A)
	var shared := PlayerCopy.from_canonical(PlayerCopy.CONSERVATORY_ABOVE_HINT_B)
	_check(PlayerCopy.LONG_WAY_HOME_PATH_HINT_B == PlayerCopy.CONSERVATORY_ABOVE_HINT_B, "Two levels still share a line (else drop that part of this suite)")
	_check(LevelWords.steps(OTHER, PlayerCopy.FIRST_STEPS_LIFT_HINT_A, false) == PackedStringArray([lift]), "With the story off a hint is today's")
	_free_line(lift)
	_every_turn_has_one()
	var file := FileAccess.open(MADE, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"letters": {"first-steps": {"text": "Apples for {elder}.", "sender": "{Elder}", "sign_off": "From a long way up the hill, with every good wish there is, {elder}"},
			"relay-isles": {"text": "Pears.", "sender": "A neighbour", "sign_off": "Bye", "friend": true},
			"high-and-low": {"text": "Figs for {blue_name}.", "hello": "{orange_name}! {blue_name}! Up!", "ps": "Mind {crab}, {orange_name}.", "to": "For {orange_name}, up top", "sender": "A neighbour", "sign_off": "Yours, {blue_name}", "friend": true}},
		"hints": {"FIRST_STEPS_LIFT_HINT_A": ["Plum one.", "Plum two, {elder}.", "Plum three."], "FIRST_STEPS_LIFT_HINT_A_SOLO": ["Plum alone."],
			"TURN_OF_THE_TIDE_V2_SLACK_HINT_B": ["Fig."], "CONSERVATORY_ABOVE_HINT_B": ["Date."], "LONG_WAY_HOME_PATH_HINT_B": ["Lime."]}}))
	file.close()
	_check(Registry.letter(OTHER) == plain, "With the story off a letter is today's")
	LevelWords.file = MADE
	_letters(plain)
	_hints(lift, grow, shared)
	await _card()
	LevelWords.file = "user://no-such-words.json"
	_check(Registry.letter(OTHER) == plain and LevelWords.steps(OTHER, PlayerCopy.FIRST_STEPS_LIFT_HINT_A, false) == PackedStringArray([lift]), "With no file, today's words")
	DirAccess.remove_absolute(MADE)
	print("LEVEL WORDS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Ask Elder has something to tell on every turn of every level.
func _every_turn_has_one() -> void:
	var bare: Array = []
	for key: String in Registry.keys():
		for stage: Dictionary in Registry.definition(key).stages:
			for role: String in ["a", "b"]:
				if Registry.ask_line(key, stage, role).is_empty(): bare.append("%s %s %s" % [key, stage.id, role])
	_check(bare.is_empty(), "Every turn has a line for Ask Elder: %s" % [bare])

func _letters(plain: Dictionary) -> void:
	var told := Registry.letter(OTHER)
	_check(told.body == CastNames.fill("Apples for {elder}.") and told.signoff.ends_with(CastNames.fill("{elder}")), "A letter's words and sign-off, names filled: %s" % told)
	_check(told.from.is_empty(), "A sign-off that names the sender is not signed twice")
	_check(told.stamp == plain.stamp and told.address == plain.address and told.greeting == plain.greeting, "The envelope and greeting stay")
	var names := {"to": "Sam", "from": "Robin"}
	_check(ChapterControls.with_names(told, names).from.is_empty(), "A friend's name doesn't take a character's place")
	_check(ChapterControls.with_names(Registry.letter(KEY), names).from == "Robin", "It signs a letter from the friend's pip")
	_check(ChapterControls.with_names(Registry.letter(KEY), {}).from == "A neighbour", "Solo, that one keeps its sender")
	var greeted := ChapterControls.with_names(Registry.letter(PIPS), names.merged({"called": CastNames.called({"orange_name": "Sam", "blue_name": "Robin"})}))
	_check([greeted.hello, greeted.body, greeted.ps, greeted.signoff, greeted.from] == ["Sam! Robin! Up!", "Figs for Robin.", CastNames.fill("Mind {crab}, Sam."), "Yours, Robin", ""], "A letter's own hello and PS, with the players' names, signed once: %s" % greeted)
	_check(greeted.to == "For Sam, up top", "The envelope keeps the writer's line, with the player's name: %s" % greeted.to)
	_check(ChapterControls.with_names(Registry.letter(KEY), names).to == PlayerCopy.LETTER_TO_NAMED % "Sam" and not Registry.letter(KEY).has("to"), "A letter with none of its own is to the player")
	var alone := ChapterControls.with_names(Registry.letter(PIPS), {})
	_check(alone.signoff == CastNames.put("Yours, {blue_name}", CastNames.called()) and not str(alone).contains("_name}"), "Solo, the pips' own")
	_check(told.hello.is_empty() and told.ps.is_empty(), "A letter without them has neither")
	_check(Registry.letter("fog-marsh@1").body != "" and not Registry.letter("fog-marsh@1").has("from"), "A level with no entry keeps today's letter")

func _hints(lift: String, grow: String, shared: String) -> void:
	var say := func(key: String, today: String, solo: bool) -> String: return "/".join(LevelWords.steps(key, today, solo))
	_check(say.call(OTHER, PlayerCopy.FIRST_STEPS_LIFT_HINT_A, false) == CastNames.fill("Plum one./Plum two, {elder}./Plum three."), "A hint has every step the file gives it")
	_check(say.call(OTHER, PlayerCopy.FIRST_STEPS_LIFT_HINT_A, true) == "Plum alone.", "Solo has its own")
	_check(say.call(OTHER, PlayerCopy.FIRST_STEPS_GROW_HINT_A, false) == grow, "A hint with no entry is today's")
	_check(say.call("turn-of-the-tide@3", PlayerCopy.TURN_OF_THE_TIDE_V2_SLACK_HINT_B, false) == "Fig.", "A story line")
	_check(say.call("turn-of-the-tide@3", PlayerCopy.TURN_OF_THE_TIDE_V2_SLACK_HINT_B, true) == "Fig.", "Solo with no wording of its own takes the same")
	_check(say.call("conservatory@3", PlayerCopy.CONSERVATORY_ABOVE_HINT_B, false) == "Date." and say.call("long-way-home@3", PlayerCopy.LONG_WAY_HOME_PATH_HINT_B, false) == "Lime.", "A line two levels share is each level's own")
	_check(say.call(OTHER, PlayerCopy.CONSERVATORY_ABOVE_HINT_B, false) == shared, "And nobody else's")
	_check(say.call("", PlayerCopy.FIRST_STEPS_LIFT_HINT_A, false) == lift, "No chapter, today's")
	_check(LevelWords.steps(OTHER, "", false).is_empty(), "No line, no steps")
	_check(LevelWords.line(OTHER, PlayerCopy.FIRST_STEPS_LIFT_HINT_A, false) == "Plum one.", "A line that stands on the screen is the first")

## A hint nobody asked for: today's with the story off, none with it on.
func _free_line(lift: String) -> void:
	_check(LevelWords.free_hint(PlayerCopy.from_canonical(PlayerCopy.FIRST_STEPS_LIFT_HINT_A, false)) == ("" if Index.story_on() else lift), "The free line is today's, and none once the story ships")
	OS.set_environment(Index.STORY_ENV, "1")
	_check(LevelWords.free_hint(PlayerCopy.from_canonical(PlayerCopy.FIRST_STEPS_LIFT_HINT_A, false)).is_empty(), "With the story on no hint is free")
	OS.set_environment(Index.STORY_ENV, "")

func _card() -> void:
	var view := LetterView.new()
	root.size = Vector2i(1600, 720)
	view.size = Vector2(1600, 720)
	root.add_child(view)
	var back := Button.new()
	view.configure("A level", Registry.letter(KEY), ThemeDB.fallback_font, true, back)
	await process_frame
	await process_frame
	var labels := view.paper.find_children("*", "Label", true, false)
	var said := labels.map(func(label: Label) -> String: return label.text)
	var told := Registry.letter(KEY)
	_check(told.signoff in said and told.from in said, "The card shows sender and sign-off: %s" % [said])
	_check(labels.all(func(label: Label) -> bool: return label.size.x <= view.paper.size.x), "A long sign-off wraps on the paper")
	view.queue_free()
	# The longest names there are, one word each and not in the pen's letters.
	for size: Vector2 in [Vector2(1600, 720), Vector2(900, 720)]:
		for name: String in ["W".repeat(18), "Ж".repeat(18)]:
			view = LetterView.new()
			view.size = size
			root.add_child(view)
			view.configure("A level", ChapterControls.with_names(Registry.letter(PIPS), {"called": CastNames.called({"orange_name": name, "blue_name": name})}), ThemeDB.fallback_font, true, Button.new())
			await process_frame
			await process_frame
			labels = view.paper.find_children("*", "Label", true, false)
			said = labels.map(func(label: Label) -> String: return label.text)
			_check(said.front() == "%s! %s! Up!" % [name, name] and said.back() == PlayerCopy.LETTER_PS % CastNames.fill("Mind {crab}, %s." % name), "Its hello comes first and its PS last: %s" % [said])
			_check(labels.all(func(label: Label) -> bool: return label.size.x <= view.paper.size.x) and view.body.placed().all(func(piece: Dictionary) -> bool: return piece.at.x + piece.width <= view.body.size.x + 1.0), "Nobody's name runs off the paper at %s: %s in %.0f" % [size, view.body.placed(), view.body.size.x])
			view.queue_free()

func _check(value: bool, label: String) -> void:
	checks += 1
	if value: return
	failures += 1
	push_error(label)
	print("FAIL: " + label)
