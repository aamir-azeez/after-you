extends Control
## The one player of a talk that holds the level, whichever look a line asks for ("place"): the plank panel with the sticker,
## the big moment close on the speaker, or a bubble over their head. Every look has the same letters coming up with the voice,
## the same tap, the same reply planks and the same Skip. It knows nothing of what is said next: presentation/level_talk.gd
## tells it each line and hears back go_on, picked and skipped.
const Cast = preload("res://presentation/talk/talk_cast.gd")
const Panel_ = preload("res://presentation/talk/talk_panel.gd")
const Moment = preload("res://presentation/talk/talk_moment.gd")
const Bubble = preload("res://presentation/talk/talk_bubble.gd")
const Sticker = preload("res://presentation/talk/talk_sticker.gd")
const TalkCorner = preload("res://presentation/talk/talk_corner.gd")
const TalkVoice = preload("res://services/talk_voice.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const BOX := Vector2(1600, 720)
## The panel comes up before its first letter, and a picked reply said out loud goes on by itself this long after its last.
const FIRST_LETTER := 0.3
const PICKED_HOLD := 0.45
const FADE := 0.14
signal go_on
signal picked(index: int)

var reduced := false
var soundscape: Node
var sounds := {}
var panel: Control
var moment: Control
## The card to read, once a line of it came up (post_card.gd).
var card: Control
var sticker: Control
## () -> {slot: the name of its player}, for whoever speaks.
var players: Callable
var _make: Callable
var _box := Control.new()
var _bubble: Control
## () -> what a bubble keeps off (everyone standing here and their names), in this control's space.
var avoid: Callable
var _buttons: Array[Button] = []
var _label: Label
var _look: Control
var _text := ""
var _plan := {}
var _who: Array = []
var _at := 0.0
var _blip: Array[int] = []
var _plans: Array[Dictionary] = []
var _word := -1
var _replies: Array = []
var _auto := false
var _out := false
var _waiting := false
var _held := false
var _closing := false
## () -> whether the line may start (talk_shot.gd there()); a tap before then brings its words all at once when it does.
var there: Callable
## The actions of the line up (talk_acts.gd), when it has any.
var acts: RefCounted
var _tapped := false
## What a tap does instead while there is nothing to read: whoever speaks is still on the way (level_talk.gd visit()), or the
## last words are gone (level_talk.gd _ended()).
var instead: Callable

func _init() -> void:
	name = "TalkView"
	mouse_filter = Control.MOUSE_FILTER_STOP

## `make`: () -> a new talk_sticker.gd that knows the pips here. `pause` null where nothing pauses (the stamp book); Skip
## stands where it always does.
func open(make: Callable, pause: Button, skipping: Button) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_make = make
	sticker = make.call()
	panel = Panel_.new(sticker)
	panel.reduced = reduced
	panel.players = players
	moment = Moment.new()
	moment.reduced = reduced
	moment.players = players
	add_child(moment.shade)
	SafeArea.bleed(moment.shade)
	_box.size = BOX
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_box.add_child(moment)
	_box.add_child(panel)
	panel.answers.picked.connect(_picked)
	moment.answers.picked.connect(_picked)
	_buttons = [skipping]
	if pause != null: _buttons.push_front(pause)
	TalkCorner.stand(self, pause, skipping)
	resized.connect(_fit)
	_fit()

func _fit() -> void:
	var grown := minf(size.x / BOX.x, size.y / BOX.y)
	_box.scale = Vector2.ONE * grown
	_box.position = Vector2((size.x - BOX.x * grown) * 0.5, size.y - BOX.y * grown)

## Gets the speakers of the lines to come ready, a little each time it is called.
func warm(who: String, mood: String) -> void:
	sticker.warm(who, mood)
	if soundscape != null and soundscape.has_method("warm_talk"):
		for voice: String in Cast.voices(who): soundscape.warm_talk(voice)

## Shows `line` said by `who` (a character, a slot, "both") in `text`. `side` places a big moment's words; `head` is where a
## bubble hangs. `wait`: seconds before the first letter (talk_acts.gd line()).
func say(line: Dictionary, who: String, text: String, side: float, head: Callable, wait: float = 0.0) -> void:
	_beat = 0.0
	if is_beat(line, text): return _play_beat(float(line.get("lasts", BEAT)), wait)
	var mood := str(line.get("mood", "normal"))
	var place := Cast.CARD if who == Cast.CARD else str(line.get("place", "panel"))
	_replies = line.get("replies", []) if line.get("replies") is Array else []
	_auto = bool(line.get("picked", false))
	_text = text
	_drop_bubble()
	if place != "panel": panel.close()
	if place != "moment": moment.close()
	if place != Cast.CARD and card != null: card.close()
	match place:
		Cast.CARD:
			_open_card()
			card.say(text)
			_look = card
			_label = card.words
		"moment":
			moment.say(who, text, side)
			_look = moment
			_label = moment.words
		"bubble":
			_bubble = Bubble.new(who, text, Sticker.look_for(who, mood, str(line.get("cue", ""))), _make.call(), true)
			_bubble.reduced = reduced
			# Not over its speaker until the camera is there.
			_bubble.follow = func() -> Variant: return head.call() if _closing or _may_start() else null
			if avoid.is_valid(): _bubble.avoid = func() -> Array: return avoid.call() + _buttons.map(func(button: Button) -> Rect2: return Rect2(button.position, button.size))
			_bubble.words.visible_characters = 0
			add_child(_bubble)
			move_child(_bubble, _box.get_index())
			_look = null
			_label = _bubble.words
		_:
			panel.say(who, Sticker.look_for(who, mood, str(line.get("cue", ""))), text, _replies, line.get("count", []))
			_look = panel
			_label = panel.words
	_who = Cast.voices(who)
	_plans.clear()
	_blip.clear()
	var cue := str(line.get("cue", ""))
	var silent := who == Cast.CARD or not cue.is_empty()
	for voice: String in _who:
		_plans.append(TalkVoice.silent() if silent else TalkVoice.plan(voice, text, mood, sounds))
		_blip.append(0)
	_hold_looks(not _may_start())
	# Up already, the plank never stands there empty.
	_at = minf(-FIRST_LETTER if place == "panel" and not panel.landed() else 0.0, -wait)
	_word = -1
	_out = false
	_waiting = false
	_tapped = false
	if not silent: return
	if soundscape != null and not cue.is_empty(): soundscape.play_fixed_cue(cue)
	if who != Cast.CARD: sticker.beat()
	_acts_to(0.0)
	_all_out()

## A line with no words, only what its tags ask for: no plank and no big words, everybody is seen doing it for "lasts" seconds
## (BEAT), then the talk goes on by itself.
static func is_beat(line: Dictionary, text: String) -> bool:
	return text.is_empty() and not line.has("cue") and line.has("acts") and not line.has("replies")

func _play_beat(seconds: float, wait: float) -> void:
	rest()
	# Still being told: nothing is out to be read, and nothing waits for a tap.
	_out = false
	_waiting = false
	_beat = maxf(seconds, 0.01)
	_at = -wait

func _end_beat() -> void:
	_beat = 0.0
	_waiting = true
	_next()

## A tap: the rest of the letters at once, then the next line. A question waits for its answer.
func tapped() -> void:
	if _held or _closing: return
	if instead.is_valid(): instead.call()
	elif _beat > 0.0:
		# Cut short: whoever is in the middle of something stops.
		if acts != null: acts.stop()
		_end_beat()
	elif not _out and not _may_start(): _tapped = true
	elif not _out: _through()
	elif _replies.is_empty(): _next()

func _open_card() -> void:
	if card != null: return
	card = LazyScripts.fetch("res://presentation/talk/post_card.gd").new()
	card.reduced = reduced
	add_child(card.back)
	move_child(card.back, _box.get_index())
	SafeArea.bleed(card.back)
	_box.add_child(card)

func _may_start() -> bool:
	return not there.is_valid() or there.call()

## No plank and no big words while the camera is still on its way.
func _hold_looks(on: bool) -> void:
	moment.hold_words(on)
	panel.hold(on)

func hold(on: bool) -> void:
	_held = on
	visible = not on
	if on and soundscape != null and soundscape.has_method("stop_talk"): soundscape.stop_talk()

## The words are gone at once; what is left fades with the camera's way back.
func close() -> void:
	_closing = true
	_label = null
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.close()
	moment.close()
	if card != null: card.close()
	if is_instance_valid(_bubble): _bubble.close()
	for button: Button in _buttons: button.visible = false
	if soundscape != null and soundscape.has_method("stop_talk"): soundscape.stop_talk()

## No words up, for a picture the talk stops at; a tap goes on.
func rest() -> void:
	_beat = 0.0
	panel.close()
	moment.close()
	if card != null: card.close()
	_drop_bubble()
	_label = null
	_look = null
	_replies = []
	_out = true
	_waiting = true

## Where the panel draws its speaker once it is up, on the canvas.
func sticker_place() -> Rect2:
	return get_global_transform_with_canvas() * (_box.get_transform() * Rect2(sticker.position, sticker.size))

## Where its buttons are, and its plank when `words` come: nothing else opens there.
func taken(words := true, answers := 0) -> Array:
	return ([_box.get_transform() * panel.place()] if words else []) + ([_box.get_transform() * panel.answers_place(answers)] if answers > 0 else []) + _buttons.map(func(button: Button) -> Rect2: return button.get_rect())

func _picked(index: int) -> void:
	if not _held and not _closing: picked.emit(index)

func _next() -> void:
	if not _waiting: return
	_waiting = false
	go_on.emit()

## The rest of the letters at once.
func _through() -> void:
	if acts != null: acts.through()
	_all_out()

## Every letter is up. An action still waiting for the one before it has its turn yet (_process()).
func _all_out() -> void:
	_out = true
	_waiting = true
	if _label != null: _label.visible_characters = -1
	if not _replies.is_empty():
		if _look == null: panel.say(_answerer(), "normal", "", _replies)
		(_look if _look != null else panel).ask(_replies)
	elif _auto: _at = maxf(_at, 0.0)
	elif _look != null: _look.wait_for_tap(true)
	elif is_instance_valid(_bubble): _bubble.wait_for_tap(true)

func _answerer() -> String:
	return str(sticker.who) if not str(sticker.who).is_empty() else "p0"

## The camera is somewhere else at once: what was closing belongs to the shot before, and is gone with it, whatever it was.
func cut() -> void:
	_leave_shot.call_deferred()

func _leave_shot() -> void:
	for look: Variant in [panel, moment, card] + get_children():
		if look != null and look.has_method("end_shut"): look.end_shut()

func _drop_bubble() -> void:
	if is_instance_valid(_bubble): _bubble.close()
	_bubble = null

func _process(delta: float) -> void:
	if _held or _closing: return
	if _beat > 0.0:
		if not _may_start(): return
		_at += delta
		_acts_to(_at)
		if _at >= _beat: _end_beat()
		return
	if _label == null: return
	# A line that is a sound is all out at once, and its words still wait for the camera.
	if _may_start(): _hold_looks(false)
	if not _out:
		if not _may_start(): return
		if _tapped:
			_through()
			return
	_at += delta
	if _out:
		_acts_to(INF)
		if _auto and _waiting:
			_hold_left -= delta
			if _hold_left <= 0.0: _next()
		return
	_hold_left = PICKED_HOLD
	var word := -1
	for index in _plans.size():
		var plan: Dictionary = _plans[index]
		while _blip[index] < plan.blips.size() and _at >= float(plan.blips[_blip[index]][0]):
			if soundscape != null and soundscape.has_method("say_blip"): soundscape.say_blip(str(_who[index]), plan.blips[_blip[index]])
			_blip[index] += 1
	for mark: float in _plans[0].marks:
		if _at >= mark: word += 1
	if word != _word:
		_word = word
		sticker.beat()
		if acts != null: acts.word()
	var letters := TalkVoice.shown(_plans[0], _text, _at)
	_label.visible_characters = letters
	var over := _at >= float(_plans[0].length) - 0.05
	_acts_to(INF if over else _at)
	if over: _all_out()

func _acts_to(at: float) -> void:
	if acts != null: acts.reached(at)

var _hold_left := 0.0
## How long the line with no words that is up lasts, 0 for any other.
var _beat := 0.0
const BEAT := 3.0

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		tapped()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") and is_visible_in_tree():
		get_viewport().set_input_as_handled()
		tapped()
