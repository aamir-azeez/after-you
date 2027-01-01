extends RefCounted
## Characters' bubbles while a level plays on: one on screen at a time, each long enough to read, over whoever says it, with
## its voice. A small Skip stands beside Pause while a story's bubbles are up. The level's screen and a shared replay show them
## through this one; it holds nothing up and never takes a touch but Skip's.
const Bubble = preload("res://presentation/talk/talk_bubble.gd")
const TalkShot = preload("res://presentation/talk/talk_shot.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const TalkVoice = preload("res://services/talk_voice.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")
const Sticker = preload("res://presentation/talk/talk_sticker.gd")
const PlaybackPace = preload("res://presentation/playback_pace.gd")
## Over a pip the line starts above its name, where a friend's chat does.
## A line stays its own length, and this much longer, and a little more for each letter.
const AFTER := 1.1
const PER_LETTER := 0.03
## With something waiting for the bubbles to be read (wrap_up()), a line stays a shorter time after its last letter, longer
## for a longer line.
const WRAP := 1.0
const WRAP_PER_LETTER := 0.015
## A bubble keeps its own seconds at any replay speed, so while Fast-forward is held the turn runs on under it. A replayed line
## still waiting this many of the turn's seconds behind it is too late to say.
const LATE := 0.5
## The last bubble of `talk` is gone.
signal over(talk: String)

var world: Node3D
var layer: Control
var settings := {}
var soundscape: Node
var sounds := {}
var avoid: Callable
## (layer) -> the part of it the bubbles stay in.
var room: Callable
## (id) -> the Node3D that says it.
var figure: Callable
## () -> a new talk_sticker.gd that knows the pips here.
var sticker: Callable
## The actions of the bubble up (talk_acts.gd).
var acts: RefCounted
## (id): who speaks now, "" for nobody any more.
var speaks: Callable
## () -> a Skip button that calls skip(), or no button when it is not set.
var skip_button: Callable
## () -> where Skip ends, from the right edge: left of whatever shows there, which may come and go while bubbles are up.
var skip_end: Callable
## Set while what is added is a line of a friend's replay: the player's own go ahead of those still waiting.
var replayed := false
var _queue: Array[Dictionary] = []
var _up: Dictionary = {}
var _teller: Node
var _skip: Button
var _after: Callable
## Where the last bubble stood on the screen, and the talk it was of: that talk's next line stands there too, whoever says it.
var _stood := Vector2.INF
var _stood_in := ""

## `cue`: the sound the line is, in place of a voice. `listeners`: {id: the feeling the line gives them}. `does`: its actions.
## `louder`: decibels its voice is up, against something loud beside it.
## `to`: whom or what the line names as the one it is said to.
func add(who: String, text: String, mood: String, talk: String, cue := "", listeners: Dictionary = {}, does: Array = [], louder := 0.0, to := "") -> void:
	var at := _queue.size()
	if not replayed:
		# A talk that is up is finished first.
		for index in _queue.size():
			if _queue[index].replayed and _queue[index].talk != _up.get("talk"):
				at = index
				break
	_queue.insert(at, {"who": who, "text": text, "mood": mood, "talk": talk, "cue": cue, "listeners": listeners, "does": does, "louder": louder, "to": to, "replayed": replayed, "behind": 0.0})

## Drops the replayed talks not begun yet.
func drop_waiting() -> void:
	_queue = _queue.filter(func(line: Dictionary) -> bool: return not line.replayed or line.talk == _up.get("talk"))

func busy() -> bool:
	return not _up.is_empty() or not _queue.is_empty()

## What is on screen now, "" for nothing.
func text() -> String:
	return str(_up.get("text", ""))

func show_next() -> void:
	if not _up.is_empty() or _queue.is_empty() or not is_instance_valid(layer): return
	var next: Dictionary = _queue.pop_front()
	var stands: Node3D = figure.call(next.who)
	_up = next
	next.plan = TalkVoice.plan(str(Cast.voices(next.who)[0]), next.text, next.mood, sounds) if str(next.cue).is_empty() else TalkVoice.silent()
	if is_instance_valid(soundscape) and not str(next.cue).is_empty(): soundscape.play_fixed_cue(next.cue)
	next.age = 0.0
	if speaks.is_valid(): speaks.call(next.who)
	if stands != null and acts != null: next.age = -acts.line(next.does, next.who, next.plan if str(next.cue).is_empty() else {}, next.text, _tell.bind(next.listeners), next.to)
	elif stands != null: _tell(next.listeners)
	next.blip = 0
	next.stay = float(next.plan.length) + AFTER + PER_LETTER * str(next.text).length()
	if _after.is_valid(): next.stay = minf(next.stay, float(next.plan.length) + _wrapped(next.text))
	if stands == null:
		next.stay = 0.0
	else:
		var tall: float = (stands.height() if stands.has_method("height") else TalkShot.PIP_TALL) * 1.08
		var bubble := Bubble.new(next.who, next.text, Sticker.look_for(next.who, next.mood, str(next.cue)), sticker.call())
		bubble.name = "TalkBubble"
		bubble.reduced = bool(settings.get("reduced_motion", false))
		if avoid.is_valid(): bubble.avoid = _taken
		if room.is_valid(): bubble.room = room.bind(layer)
		if not str(next.talk).is_empty() and next.talk == _stood_in: bubble.after = _stood
		bubble.words.visible_characters = 0
		# Not up before its first word.
		bubble.follow = func() -> Variant: return EndReactions.point_above(layer.get_viewport().get_camera_3d(), stands, layer, tall) if is_instance_valid(stands) and is_instance_valid(layer) and float(next.age) >= 0.0 else null
		bubble.world = world
		bubble.spot = func() -> Variant: return stands.global_position + Vector3(0, tall, 0) if is_instance_valid(stands) and stands.is_inside_tree() else null
		bubble.seen = func(point: Vector3) -> Variant: return EndReactions.seen_at(layer.get_viewport().get_camera_3d(), point, layer)
		layer.add_child(bubble)
		next.bubble = bubble
		# A sound is not said, so whoever makes it goes on with what they were doing ("*CRUNCH*" mid bite).
		if str(next.cue).is_empty(): _feel(stands, next.mood, true)
	if not is_instance_valid(_teller):
		_teller = Teller.new()
		_teller.owner_ = self
		layer.add_child(_teller)
	if skip_button.is_valid() and not str(next.talk).is_empty() and not is_instance_valid(_skip): _add_skip()

## What the line up gives those who only hear it.
func _tell(listeners: Dictionary) -> void:
	for id: String in listeners: _feel(figure.call(id), listeners[id], false)

func _feel(stands: Node3D, feeling: String, aloud: bool) -> void:
	if stands != null and stands.has_method("feel"): stands.feel(feeling, float(_up.plan.length) - (minf(_up.age, 0.0) if aloud else 0.0), aloud, bool(settings.get("reduced_motion", false)))

func _add_skip() -> void:
	_skip = skip_button.call()
	_skip.name = "TalkBubbleSkip"
	layer.add_child(_skip)
	_skip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_place_skip()

func _place_skip() -> void:
	if not is_instance_valid(_skip): return
	_skip.offset_right = skip_end.call()
	_skip.offset_left = _skip.offset_right - 110.0
	_skip.offset_top = 20.0
	_skip.offset_bottom = 70.0

## What a bubble keeps off, Skip included.
func _taken() -> Array:
	return avoid.call() + ([Rect2(_skip.position, _skip.size)] if is_instance_valid(_skip) else [])

## Skip: this talk's bubbles are over, and count as heard.
func skip() -> void:
	var talk := str(_up.get("talk", ""))
	_queue = _queue.filter(func(line: Dictionary) -> bool: return line.talk != talk)
	if is_instance_valid(soundscape) and soundscape.has_method("stop_talk"): soundscape.stop_talk()
	if acts != null: acts.stop()
	_done()

## The turn is over: what is up and what waits still comes up letter by letter and stays readable, a little shorter, and then
## `then`.
func wrap_up(then: Callable) -> void:
	_after = then
	if not _up.is_empty(): _up.stay = minf(_up.stay, maxf(_up.age, float(_up.plan.length)) + _wrapped(_up.text))

static func _wrapped(text: String) -> float:
	return WRAP + WRAP_PER_LETTER * text.length()

## Gone at once, unheard (a new turn, a card, the screen leaving).
func clear() -> void:
	_queue.clear()
	if acts != null: acts.stop()
	_after = Callable()
	if is_instance_valid(_up.get("bubble")): _up.bubble.queue_free()
	_up = {}
	_settle()

func _done() -> void:
	var talk := str(_up.get("talk", ""))
	# With another line waiting it goes at once: two planks never lie on each other, not even as one fades.
	if is_instance_valid(_up.get("bubble")):
		_stood = _up.bubble.stands
		_stood_in = talk
		if _queue.is_empty(): _up.bubble.close()
		else: _up.bubble.free()
	_up = {}
	if not _queue.any(func(line: Dictionary) -> bool: return line.talk == talk): over.emit(talk)
	show_next()
	if not _up.is_empty(): return
	_settle()
	var then := _after
	_after = Callable()
	if then.is_valid(): then.call()

func _settle() -> void:
	if acts != null: acts.line([], "")
	if speaks.is_valid(): speaks.call("")
	if is_instance_valid(_teller): _teller.queue_free()
	_teller = null
	if is_instance_valid(_skip): _skip.queue_free()
	_skip = null

func advance(delta: float) -> void:
	_place_skip()
	if _up.is_empty(): return
	var ahead := delta * (PlaybackPace.of(world) - 1.0)
	if ahead > 0.0 and not _queue.is_empty(): _fall_behind(ahead)
	_up.age += delta
	var plan: Dictionary = _up.plan
	var bubble: Variant = _up.get("bubble")
	if is_instance_valid(bubble):
		var letters := TalkVoice.shown(plan, _up.text, _up.age) if _up.age < plan.length else str(_up.text).length()
		bubble.words.visible_characters = letters if _up.age < plan.length else -1
		if acts != null: acts.reached(_up.age if _up.age < plan.length else INF)
		while _up.blip < plan.blips.size() and _up.age >= float(plan.blips[_up.blip][0]):
			if is_instance_valid(soundscape) and soundscape.has_method("say_blip"): soundscape.say_blip(str(Cast.voices(_up.who)[0]), plan.blips[_up.blip], _up.louder)
			_up.blip += 1
	if _up.age >= _up.stay: _done()

## The replay ran `seconds` on past what waits.
func _fall_behind(seconds: float) -> void:
	for line: Dictionary in _queue:
		if line.replayed: line.behind += seconds
	_queue = _queue.filter(func(line: Dictionary) -> bool: return float(line.behind) <= LATE)

## The bubbles' clock while any is up: it stops with the screen they hang on.
class Teller extends Node:
	var owner_: RefCounted
	func _process(delta: float) -> void:
		if get_parent().is_visible_in_tree(): owner_.advance(delta)
