extends RefCounted
## How long a bubble over a pip lives, for a reaction's face (presentation/end_reactions.gd pop) and a chat line
## (presentation/chat_bubble.gd pop) alike: it pops in, stays `hold` seconds, fades and is freed. It is the bubble's own frame that
## counts, so a paused screen (the HUD hidden) holds it as it is, and one a replay set off can run at the replay's pace.
const PlaybackPace = preload("res://presentation/playback_pace.gd")
const FADE := 0.3
var hold := 0.0
## Up for as long as its reply is being written.
var kept := false
var _age := 0.0
## What it grows from as it pops in, 1 for no pop, and in how long.
var _from := 1.0
var _grows := 0.0
## The world whose turn it goes with (playback_pace.gd), null for one that keeps to life.
var _world: WeakRef

func _init(seconds: float, from: float = 1.0, grows: float = 0.0, world: Node = null) -> void:
	hold = seconds
	_from = from
	_grows = grows
	if world != null: _world = weakref(world)

## Lets a kept bubble go after `seconds` more.
func let_go(seconds: float) -> void:
	kept = false
	_from = 1.0
	_age = 0.0
	hold = seconds

## One frame of `bubble`. False once it is over, and freed.
func advance(bubble: Control, delta: float) -> bool:
	var parent := bubble.get_parent() as CanvasItem
	if parent != null and not parent.is_visible_in_tree(): return true
	_age += maxf(delta, 0.0) * (PlaybackPace.of(_world.get_ref()) if _world != null else 1.0)
	bubble.scale = Vector2.ONE * (float(Tween.interpolate_value(_from, 1.0 - _from, minf(_age, _grows), _grows, Tween.TRANS_BACK, Tween.EASE_OUT)) if _from < 1.0 and _age < _grows else 1.0)
	if kept: return true
	bubble.modulate.a = 1.0 - clampf((_age - hold) / FADE, 0.0, 1.0)
	if _age < hold + FADE: return true
	bubble.queue_free()
	return false
