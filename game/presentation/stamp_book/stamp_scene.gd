extends RefCounted
## The talk the stamp book opens with the first time (services/stamp_book.gd RULE "scene"), played over its page by the
## levels' own talk player. Its words are the level's talk file; without one, or once heard, nothing shows. Pictures
## the script asks for between lines are passed over until something draws them.
const Registry = preload("res://services/chapter_registry.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const TalkRun = preload("res://services/talk_run.gd")
const TalkScript = preload("res://services/talk_script.gd")
const TalkView = preload("res://presentation/talk/talk_view.gd")
const Sticker = preload("res://presentation/talk/talk_sticker.gd")
const StampBook = preload("res://services/stamp_book.gd")
const CastNames = preload("res://services/cast_names.gd")
const DisplayNames = preload("res://services/display_names.gd")
const Personality = preload("res://services/personality.gd")

var run := TalkRun.new()
var view: Control
var _reduced := false

## The talk file of the level the book opens after, {} without one.
func _words() -> Dictionary:
	for key: String in Registry.offered_keys():
		if key.get_slice("@", 0) == StampBook.RULE.opens_after: return TalkScript.read(Registry.talk(key))
	return {}

## The talk's lines while it is still to be heard, else none.
func waiting(settings: Dictionary = {}) -> Array:
	var level: String = StampBook.RULE.opens_after
	var trigger: String = StampBook.RULE.scene
	if not run.due("%s:%s" % [level, trigger]): return []
	var words := _words()
	if words.is_empty(): return []
	var cues := TalkCues.new()
	cues.setup(TalkCues.of(words))
	# A story line keeps its pages until it is said, as in a level's talk.
	return TalkCues.pages(TalkScript.spoken(cues.talk(trigger), Personality.solo(settings)))

## Starts the talk over `page` when it is due; false when there is nothing to say. `skip`: makes the Skip button; `settings`:
## the player's, for how their pip talks.
func open(page: Control, soundscape: Node, reduced: bool, skip: Callable, settings: Dictionary = {}) -> bool:
	var lines := waiting(settings)
	if lines.is_empty(): return false
	var words := _words()
	_reduced = reduced
	view = TalkView.new()
	view.reduced = reduced
	view.soundscape = soundscape
	view.sounds = words.get("sounds", {})
	page.add_child(view)
	var skipping: Button = skip.call()
	skipping.name = "TalkSkip"
	skipping.pressed.connect(run.skip)
	view.open(_sticker, null, skipping)
	view.go_on.connect(run.go_on)
	view.picked.connect(run.reply)
	run.line_up.connect(_line_up)
	run.hook_due.connect(func(_hook: String) -> void: run.hook_answered(""))
	run.ended.connect(_ended)
	run.start("%s:%s" % [StampBook.RULE.opens_after, StampBook.RULE.scene], lines)
	return true

func _sticker() -> Control:
	var made := Sticker.new()
	made.reduced = _reduced
	return made

func _line_up(line: Dictionary, _replies: Array) -> void:
	if line.has("picture"):
		view.rest()
		run.go_on.call_deferred()
		return
	var shown := line.duplicate()
	shown.place = "panel"
	view.say(shown, str(line.get("speaker", "")), TalkCues.words(line, CastNames.called({"orange_name": DisplayNames.shared().own_checked()})), 0.0, Callable())

func _ended(_leaves: bool, _answers: Dictionary) -> void:
	view.queue_free()
