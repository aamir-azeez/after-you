extends SceneTree
## One list holds what the characters are called (content/cast_names.json, services/cast_names.gd):
## - no other player text types a name, and a PlayerCopy line with a placeholder is filled wherever a screen uses it;
## - every talk still fits its panel, bubble, moment and reply with the names in it, the pips' at the longest a player's can be;
## - other names in the list reach a talk, a button and a level summary, with none of the old ones left.
const CastNames = preload("res://services/cast_names.gd")
const Support = preload("res://tests/cast_names_support.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Index = preload("res://content/chapters/index.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Changelog = preload("res://services/changelog.gd")
const TalkActions = preload("res://services/talk_actions.gd")
const TalkScript = preload("res://services/talk_script.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const TalkCast = preload("res://presentation/talk/talk_cast.gd")
const TalkPanel = preload("res://presentation/talk/talk_panel.gd")
const TalkMoment = preload("res://presentation/talk/talk_moment.gd")
const TalkBubble = preload("res://presentation/talk/talk_bubble.gd")
const DisplayNames = preload("res://services/display_names.gd")
const TalkSticker = preload("res://presentation/talk/talk_sticker.gd")
const LetterView = preload("res://presentation/letter/letter_view.gd")
const DuelKit = preload("res://presentation/duels/duel_kit.gd")
const Actions = preload("res://presentation/action_buttons.gd")
## What fits, in letters. The story script is written to the same (claude-20261011/story/work-2/compile.py).
const FITS := {"panel": 64, "bubble": 40, "moment": 40}
const REPLY_FITS := 24
## The longest player name a line leaves room for, and the other placeholders a line may hold with what they turn into.
const OTHERS := {"name": "xxxxxxxxxxxxxxxxxx", "orange_name": "xxxxxxxxxxxxxxxxxx", "blue_name": "xxxxxxxxxxxxxxxxxx", "other_name": "xxxxxxxxxxxxxxxxxx", "played_name": "xxxxxxxxxxxxxxxxxx", "whistle": "whistle", "whistles": "whistles"}
## Those a reply can't have: a button is not said by anybody.
const NOT_ON_A_REPLY := ["name", "orange_name", "blue_name", "other_name", "played_name"]
## Made up, so they are never the names in the list.
const OTHER_NAMES := {"elder": {"name": "Quibble Zandoodle", "short": "Quibble"}, "keeper": {"name": "the plim wombler", "short": "the wombler"},
	"otter": {"name": "Frazzo"}, "crab": {"name": "the snibbet"}, "frog": {"name": "Oggwin"}, "plant": {"name": "Yorbert"},
	"orange": {"name": "Wumple", "pip": true}, "blue": {"name": "Tosk", "pip": true}}
const LINE := "{Elder_short} asked {otter}, {keeper} and {crab}. {elder} waits. {Keeper_short}!"
## A level whose summary names somebody.
const NAMED_LEVEL := "a-house-for-two@2"
## A source file's folders with nothing a player reads in them.
const NOT_PLAYER_TEXT := ["res://tests", "res://addons", "res://.godot", "res://assets"]
## Word lists, not sentences: a character may be called a word that is in them.
const WORD_LISTS := ["res://content/anonymous_names.json", "res://content/username_rules.json"]
## Strings that hold a word somebody is now called for another reason (a "Moss" hood and a character called Moss).
const SAME_WORD: Array[String] = []
## A pip may be called an everyday word; before these it is that word.
const PIP_WORD := "(?! (?:on|doesn't) )"
## What a player can read is in these; the text after the mark is a comment.
const SOURCES := {"gd": "#", "tscn": ";", "json": ""}
var checks := 0
var failures := 0
var _placeholder := RegEx.create_from_string("\\{([A-Za-z_]+)\\}")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1600, 720)
	_the_list()
	_forms()
	_no_name_typed()
	_every_line_filled()
	_talks_fit()
	await _longest_names()
	await _renamed()
	print("CAST NAMES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _the_list() -> void:
	var listed: Dictionary = CastNames.names()
	for id: String in TalkCast.WHO:
		if TalkCast.WHO[id].has("name") or TalkCast.WHO[id].has("called"): continue
		_check(listed.has(id), "%s talks, so the list has a name for them" % id)
		_same(TalkCast.who(id).name, CastNames.tag(id), "%s's name tag comes from the list" % id)
	for id: String in listed:
		var entry: Dictionary = listed[id]
		for key: String in entry:
			if key == "pip" and entry[key] == true: continue
			_check(key in ["name", "short"] and entry[key] is String and not entry[key].is_empty() and entry[key].strip_edges() == entry[key] and not entry[key].contains("{"), "%s's \"%s\" is a plain name" % [id, key])
		_check(entry.has("name"), "%s has a name" % id)
	_same(listed.keys().filter(func(id: String) -> bool: return listed[id].has("pip")), [TalkScript.PLAYER, TalkScript.FRIEND], "Both pips have a name of their own")

func _forms() -> void:
	var kept := CastNames.names()
	CastNames.use(OTHER_NAMES)
	_same(CastNames.fill(LINE), "Quibble asked Frazzo, the plim wombler and the snibbet. Quibble Zandoodle waits. The wombler!", "Each placeholder is its own form of the name")
	_same([CastNames.tag("elder"), CastNames.tag("keeper"), CastNames.tag("otter"), CastNames.tag("nobody")], ["Quibble Zandoodle", "Plim wombler", "Frazzo", ""], "A name tag has the name alone")
	_same(CastNames.fill("{name}, {otter_tag}! {unknown} {orange_name}"), "{name}, Frazzo! {unknown} {orange_name}", "Other placeholders are left for whoever fills them")
	var pips := "{orange_name}, {blue_name}, {orange_name} {crab}"
	_same(CastNames.put(pips, CastNames.called()), "Wumple, Tosk, Wumple {crab}", "A pip whose player has no name goes by its own")
	_same(CastNames.put(pips, CastNames.called({"orange_name": "Mo", "blue_name": ""})), "Mo, Tosk, Mo {crab}", "else by the player's")
	_same(CastNames.put(pips, CastNames.called({"orange_name": "{blue_name}", "blue_name": "$1 %s"})), "{blue_name}, $1 %s, {blue_name} {crab}", "A player's name is never read for placeholders")
	_same([CastNames.names_pip("{crab}"), CastNames.names_pip("Oh, {blue_name}"), CastNames.names_pip("{other_name}"), CastNames.names_pip("{played_name}")], [false, true, true, true], "A line that calls a pip is known")
	_same([CastNames.called().has("name"), CastNames.called({"name": "Mo"}).name], [false, "Mo"], "Nobody stands in for a missing {name}")
	_same(CastNames.fill_all({"a": ["{blue_name}"]}, CastNames.called({"blue_name": "Mo"})), {"a": ["Mo"]}, "All of something is filled at once with them too")
	var plain := {"a": ["one", {"b": 2}]}
	_check(is_same(CastNames.fill_all(plain), plain), "What holds no name is not copied")
	var held := {"a": ["{elder}", {"b": "{crab}"}], "c": 3}
	_same(CastNames.fill_all(held), {"a": ["Quibble Zandoodle", {"b": "the snibbet"}], "c": 3}, "Every string inside is filled")
	_same(held.a[0], "{elder}", "What is filled is a copy")
	CastNames.use({})
	_same(CastNames.fill(LINE), LINE, "With no list the placeholders show")
	CastNames.use(kept)

## No string of the game has a name typed into it. scripts/test-cast-names.py looks at the server, the phone plugins and the README.
func _no_name_typed() -> void:
	var sample := _typed_pattern({"elder": {"name": "Elder Cane", "short": "Elder"}, "keeper": {"name": "the stamp keeper", "short": "the keeper"}, "crab": {"name": "the crab"}})
	_same(_typed_in("const A := \"Ask Elder Cane\" # as \"Elder\" said\n## \"Elder\"\nconst B := \"{elder}\"\nvar c := 'Mind the crab.'\nconst D := \"On a crab. {Crab}, an otter.\"", "gd", sample),
		["1: Ask Elder Cane", "4: Mind the crab."], "A typed name is found in a string, not in a comment, and an animal is not a name")
	_same(_typed_in("{\"text\": [\"The keeper's scared\"], \"speaker\": \"keeper\"}", "json", sample), ["1: The keeper's scared"], "A typed name is found in a talk file")
	_same(_typed_in("[\"Mo on the bench!\", \"Mo, look!\", \"Mo is here\"]", "json", _typed_pattern({"blue": {"name": "Mo", "pip": true}})), ["1: Mo, look!", "1: Mo is here"], "A pip's name that is an everyday word is found only where it is the pip")
	var typed := _typed_pattern(CastNames.names())
	var files := _files("res://")
	_check(files.size() > 300, "The guard reads the game's files (%d)" % files.size())
	for path: String in files:
		if path == CastNames.FILE or path in WORD_LISTS: continue
		for found: String in _typed_in(FileAccess.get_file_as_string(path), path.get_extension(), typed):
			if found.get_slice(": ", 1) in SAME_WORD: continue
			_check(false, "A character's name is typed in %s:%s\nWrite its placeholder (services/cast_names.gd), or list the string in SAME_WORD if it is not about them" % [path, found])

func _files(folder: String) -> Array:
	var result: Array = []
	if folder.trim_suffix("/") in NOT_PLAYER_TEXT: return result
	for file: String in DirAccess.get_files_at(folder):
		if SOURCES.has(file.get_extension()): result.append(folder.path_join(file))
	for inside: String in DirAccess.get_directories_at(folder): result.append_array(_files(folder.path_join(inside)))
	return result

func _typed_pattern(names: Dictionary) -> RegEx:
	var forms: Array = []
	for id: String in names:
		var tag := str(names[id].name).trim_prefix(CastNames.THE)
		for form: String in [names[id].name, names[id].get("short", names[id].name), tag.left(1).to_upper() + tag.substr(1)]:
			for each: String in [form, form.left(1).to_upper() + form.substr(1)]:
				if names[id].has("pip"): each += PIP_WORD
				if each not in forms: forms.append(each)
	return RegEx.create_from_string("(?<![A-Za-z_{])(%s)(?![A-Za-z_])" % "|".join(forms))

func _typed_in(source: String, kind: String, typed: RegEx) -> Array:
	var result: Array = []
	if typed.search(source) == null: return result
	var lines := source.split("\n")
	for index in lines.size():
		if typed.search(lines[index]) == null: continue
		for text: String in _strings(lines[index], str(SOURCES[kind])):
			if typed.search(text) != null: result.append("%d: %s" % [index + 1, text])
	return result

## The quoted strings of one line of code, up to its comment.
func _strings(line: String, comment: String) -> Array:
	var result: Array = []
	var quote := ""
	var start := 0
	var at := 0
	while at < line.length():
		var letter := line[at]
		if quote.is_empty():
			if not comment.is_empty() and line.substr(at, comment.length()) == comment: break
			if letter in ["\"", "'"]:
				quote = letter
				start = at + 1
		elif letter == "\\": at += 1
		elif letter == quote:
			result.append(line.substr(start, at - start))
			quote = ""
		at += 1
	# A string that goes on in the next line.
	if not quote.is_empty(): result.append(line.substr(start))
	return result

## A PlayerCopy line with a name in it is filled as it is used: by the chapter descriptors and PlayerCopy.text(), or on the spot.
func _every_line_filled() -> void:
	_same(_unfilled("ASK", "button(PlayerCopy.ASK)\nbutton(CastNames.fill(PlayerCopy.ASK))\nlabel(Copy.ASK % 2, PlayerCopy.ASK_MORE)"), [1, 3], "A line used without its names is found")
	var holding: Array = []
	var copy: Dictionary = (PlayerCopy as Script).get_script_constant_map()
	for key: String in copy:
		var tokens := _placeholders_in(copy[key])
		for token: String in tokens: _check(token in CastNames.placeholders() or OTHERS.has(token), "PlayerCopy.%s: {%s} stands for nobody" % [key, token])
		if key != "TEXT" and tokens.any(func(token: String) -> bool: return token in CastNames.placeholders()): holding.append(key)
	var shown := _files("res://").filter(func(path: String) -> bool: return path.get_extension() == "gd" and not path.begins_with("res://content/chapters/") and not path.begins_with("res://content/blocks/"))
	if not holding.is_empty():
		for path: String in shown:
			var source := FileAccess.get_file_as_string(path)
			for key: String in holding:
				for line: int in _unfilled(key, source): _check(false, "%s:%d shows PlayerCopy.%s without its names: CastNames.fill(PlayerCopy.%s)" % [path, line, key, key])
	for key: String in Index.keys():
		for token: String in _placeholders_in(Index.data(key)): _check(OTHERS.has(token), "%s: {%s} stands for nobody" % [key, token])
	for path: String in [Changelog.PATH, Changelog.ARCHIVE_PATH]:
		for token: String in _placeholders_in(CastNames.fill_all(JSON.parse_string(FileAccess.get_file_as_string(path)))): _check(false, "%s: {%s} stands for nobody" % [path, token])

func _unfilled(key: String, source: String) -> Array:
	var result: Array = []
	if not source.contains("." + key): return result
	var used := RegEx.create_from_string("(CastNames\\.fill\\()?\\b[A-Z]\\w*\\.%s\\b" % key)
	var lines := source.split("\n")
	for index in lines.size():
		if lines[index].strip_edges().begins_with("#"): continue
		for found: RegExMatch in used.search_all(lines[index]):
			if found.get_string(1).is_empty(): result.append(index + 1)
	return result

func _placeholders_in(value: Variant) -> Array:
	var result: Array = []
	if value is String:
		for found: RegExMatch in _placeholder.search_all(value): result.append(found.get_string(1))
	elif value is Array:
		for each: Variant in value: result.append_array(_placeholders_in(each))
	elif value is Dictionary:
		for key: Variant in value: result.append_array(_placeholders_in(value[key]))
	return result

func _talks_fit() -> void:
	for folder: String in [TalkScript.FOLDER, "res://tests/fixtures/talk/"]:
		if not DirAccess.dir_exists_absolute(folder): continue
		for file: String in DirAccess.get_files_at(folder):
			if file.get_extension() != "json": continue
			for problem: String in _too_long(TalkScript.read(folder + file)): _check(false, "%s, %s" % [file, problem])
	var level := {"scenes": [{"trigger": "open", "lines": [
		{"speaker": "otter", "place": "bubble", "text": ["Short.", "{Elder} is waiting by the old bench."]},
		{"speaker": "blue", "place": "panel", "pairs": {"calm": {"calm": ["Yes, {orange_name}."], "cheery": ["{orange_name}! {blue_name}! {orange_name}! Come, {elder}!"]}}},
		{"choice": "orange", "options": [{"text": "{blue_name}?"}, {"text": "Wait for {elder}", "leads_to": [{"speaker": "blue", "place": "moment", "variants": {"calm": ["{Elder}! {Elder}!"]}}]}]}]}]}
	var kept := CastNames.names()
	CastNames.use({"elder": {"name": "Bo"}})
	_same(_too_long(CastNames.fill_all(level)), ["open: a panel holds 64 letters, this has 69: xxxxxxxxxxxxxxxxxx! xxxxxxxxxxxxxxxxxx! xxxxxxxxxxxxxxxxxx! Come, Bo!", "open: {blue_name} stands for nobody"], "A short name fits, but not three of a player's in one line, nor one on a button")
	level.scenes[0].lines[1].pairs.calm.erase("cheery")
	level.scenes[0].lines[2].options.pop_front()
	CastNames.use({"elder": {"name": "Bartholomew the Third"}})
	_same(_too_long(CastNames.fill_all(level)), ["open: a bubble holds 40 letters, this has 50: Bartholomew the Third is waiting by the old bench.",
		"open: a reply holds 24 letters, this has 30: Wait for Bartholomew the Third", "open: a moment holds 40 letters, this has 45: Bartholomew the Third! Bartholomew the Third!"], "A name that is too long says which lines")
	CastNames.use(kept)

## The lines of a talk file (names filled in) that do not fit where they are shown, and any placeholder nobody fills.
func _too_long(level: Dictionary) -> Array:
	var result: Array = []
	for scene: Dictionary in level.get("scenes", []): _measure(scene.get("lines", []), str(scene.get("trigger", "")), result)
	for id: Variant in level.get("lines", []): _measure([id], str(id.get("id", "")), result)
	return result

func _measure(lines: Array, at: String, result: Array) -> void:
	for line: Dictionary in lines:
		var place := str(line.get("place", "panel"))
		for said: Variant in [line.get("text"), line.get("text_without_name")] + _values(line.get("variants")) + _values(line.get("pairs")).map(_values).reduce(func(all: Array, each: Array) -> Array: return all + each, []): _fits(said, place, int(FITS.get(place, FITS.moment)), at, result)
		for option: Dictionary in line.get("options", []) + line.get("replies", []):
			for said: Variant in [option.get("text")] + _values(option.get("variants")): _fits(said, "reply", REPLY_FITS, at, result)
			_measure(option.get("leads_to", option.get("then", [])), at, result)
		_measure(line.get("then", []), at, result)

func _values(variants: Variant) -> Array:
	return variants.values() if variants is Dictionary else []

func _fits(said: Variant, place: String, most: int, at: String, result: Array) -> void:
	for page: Variant in said if said is Array else [said]:
		if not page is String: continue
		var text: String = TalkActions.take(CastNames.put(page, OTHERS if place != "reply" else _on_a_reply())).text
		if text.length() > most: result.append("%s: a %s holds %d letters, this has %d: %s" % [at, place, most, text.length(), text])
		for token: String in _placeholders_in(text): result.append("%s: {%s} stands for nobody" % [at, token])

func _on_a_reply() -> Dictionary:
	var others := OTHERS.duplicate()
	for key: String in NOT_ON_A_REPLY: others.erase(key)
	return others

## The longest names there can be, in the widest letters, in the longest line of each look: whole, and inside it.
func _longest_names() -> void:
	var widest := "W".repeat(DisplayNames.MAX_LENGTH)
	var called := CastNames.called({"orange_name": widest, "blue_name": DisplayNames.short("Mm Ww " .repeat(9))})
	_same(called.values().map(func(name: String) -> int: return name.length()), [18, 18], "Both are as long as a name gets")
	var long := CastNames.put("{blue_name}, {orange_name}, where is my good old hat", called)
	_same(long.length(), int(FITS.panel), "The panel's line is as long as one gets")
	var short := CastNames.put("{orange_name}, where is my hat now", called)
	_check(short.length() <= int(FITS.bubble), "A bubble's or moment's line is one that fits (%d)" % short.length())
	for replies: Array in [[], [{"text": "Yes"}, {"text": "No"}]]:
		var panel := TalkPanel.new(TalkSticker.new())
		root.add_child(panel)
		panel.say("p0", "normal", long, replies)
		panel._up = 1.0
		panel._wide = panel._wide_to(not replies.is_empty())
		panel._place()
		for _frame in 3: await process_frame
		_check(panel._plank.get_rect().encloses(panel.words.get_rect()), "A panel with %d replies holds it: %s in %s" % [replies.size(), panel.words.get_rect(), panel._plank.get_rect()])
		panel.free()
	var tagged := TalkPanel.new(TalkSticker.new())
	root.add_child(tagged)
	tagged.players = func() -> Dictionary: return {"p0": widest}
	tagged.say("p0", "normal", "Hello.", [{"text": "Yes"}])
	tagged._up = 1.0
	tagged._place()
	_same(tagged._tab_text.text, widest, "A pip's tag is its player's name")
	_check(tagged._tab.position.x + tagged._tab.size.x < tagged._plank.position.x + tagged._plank.size.x, "and the longest one stays on the plank")
	tagged.say("p1", "normal", "Hello.", [])
	_same(tagged._tab_text.text, CastNames.called().blue_name, "A pip with no player's name has the list's")
	tagged.free()
	var moment := TalkMoment.new()
	root.add_child(moment)
	moment.players = func() -> Dictionary: return {"p0": widest}
	moment.say("p0", long, 1.0)
	_check(moment._name.text == widest and moment._name.get_line_count() == 1, "A moment's name stays on its line")
	moment._amount = 1.0
	moment._place()
	await process_frame
	_check(moment.words.size.x <= TalkMoment.COLUMN and moment.words.size.y <= TalkMoment.TALL + 12.0, "A moment holds it: %s" % moment.words.size)
	moment.free()
	for id: String in ["nobody", "p0"]:
		for text: String in [short, long, widest + "!"]:
			var bubble := TalkBubble.new(id, text, "normal", TalkSticker.new() if id == "p0" else Control.new())
			root.add_child(bubble)
			await process_frame
			_check(Rect2(Vector2.ZERO, bubble.size).encloses(bubble.words.get_rect()), "A bubble holds \"%s\": %s in %s" % [text, bubble.words.get_rect(), bubble.size])
			bubble.free()

## Other names, and a talk, a button and a level summary with a placeholder in them, as a player sees them.
func _renamed() -> void:
	var kept := CastNames.names()
	var old := _typed_pattern(kept)
	var new := _typed_pattern(OTHER_NAMES)
	Support.call_them(OTHER_NAMES)
	# A talk, read from its file: each character's tag, a panel, a big moment and an answer.
	var talks := "user://cast-names-%s.json" % Crypto.new().generate_random_bytes(8).hex_encode()
	var speakers: Array = CastNames.names().keys().filter(func(id: String) -> bool: return TalkCast.WHO.has(id))
	var lines: Array = speakers.map(func(id: String) -> Dictionary: return {"speaker": id, "mood": "normal", "place": "panel", "text": [LINE + " {blue_name}!"]})
	lines[-1].place = "moment"
	lines.append({"choice": "orange", "options": [{"text": "Ask {elder_short}", "leads_to": []}, {"text": "{Otter_tag}!", "leads_to": []}]})
	_write(talks, JSON.stringify({"scenes": [{"trigger": "open", "lines": lines}]}))
	var said := TalkCues.pages(TalkScript.spoken(TalkScript.lines(TalkScript.read(talks)), {}, []))
	_same(said.size(), speakers.size(), "The talk has a line for each character")
	for line: Dictionary in said:
		var shown: Control = TalkMoment.new() if line.place == "moment" else TalkPanel.new(TalkSticker.new())
		root.add_child(shown)
		if shown is TalkMoment: shown.say(line.speaker, TalkCues.words(line, CastNames.called({"name": "Maya"})), 1.0)
		else: shown.say(line.speaker, line.mood, TalkCues.words(line, CastNames.called({"name": "Maya"})), line.get("replies", []))
		if line.has("replies"): shown.ask(line.replies)
		await process_frame
		var seen := _seen(shown)
		_check(CastNames.tag(line.speaker) in seen and CastNames.fill(LINE) + " Tosk!" in seen, "%s talks under the new name: %s" % [line.speaker, seen])
		if line.has("replies"): _check("Ask Quibble" in seen and "Frazzo!" in seen, "The answers have the new names: %s" % [seen])
		_only_new(seen, old, new, "A talk")
		shown.free()
	# A button.
	var button := DuelKit.button(CastNames.fill("Ask {elder}"), func() -> void: pass)
	root.add_child(button)
	_same(_seen(button), ["Ask Quibble Zandoodle"], "A button has the new name")
	button.free()
	# A level summary with a name in it.
	var level: Dictionary = Registry.descriptor(NAMED_LEVEL)
	_check("Yorbert" in str(level.summary), "A level's summary has the new name: %s" % level.summary)
	_only_new([level.summary], old, new, "A summary")
	var letter := LetterView.new()
	root.add_child(letter)
	letter.configure(str(level.title), Registry.letter(NAMED_LEVEL), ThemeDB.fallback_font, true, Actions.create("back", func() -> void: pass))
	letter.open(true)
	await process_frame
	var written := " ".join(letter.body.placed().map(func(piece: Dictionary) -> String: return str(piece.text)))
	_check("Yorbert" in written, "The level's letter has the new name: %s" % written)
	_only_new(_seen(letter) + [written], old, new, "A letter")
	letter.free()
	# Everything else there is today.
	for text: String in _strings_in([Index._data, PlayerCopy.TEXT.keys().map(PlayerCopy.text)]): if old.search(text) != null: _check(false, "An old name is left: " + text)
	Support.call_them(kept)
	_same(CastNames.fill("{elder}"), str(kept.elder.name), "The test puts the names back")
	DirAccess.remove_absolute(talks)

func _only_new(seen: Array, old: RegEx, new: RegEx, what: String) -> void:
	for text: String in seen: _check(old.search(text) == null and not text.contains("{"), "%s has no old name and no placeholder: %s" % [what, text])
	_check(seen.any(func(text: String) -> bool: return new.search(text) != null), what + " was looked at")

## Every text on `node` and in it.
func _seen(node: Node) -> Array:
	var result: Array = []
	if (node is Label or node is Button or node is RichTextLabel) and not str(node.text).is_empty(): result.append(str(node.text))
	for child: Node in node.get_children(): result.append_array(_seen(child))
	return result

func _strings_in(value: Variant) -> Array:
	if value is String: return [value]
	var result: Array = []
	if value is Array or value is Dictionary:
		for each: Variant in value if value is Array else value.values(): result.append_array(_strings_in(each))
	return result

func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _same(value: Variant, expected: Variant, message: String) -> void:
	_check(var_to_str(value) == var_to_str(expected), "%s: %s, not %s" % [message, value, expected])

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
