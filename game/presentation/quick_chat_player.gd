extends RefCounted
## Quick chat over a chapter world: shows each line a tick says (the events
## "chat:<slot>:<id>(:<step>)" of core/physical/runtime.gd) as a bubble over the
## sender's pip, for the live turn, the friend's replay, a memory and a retry
## alike, since every path reads the same recorded line on the same tick. The
## bubble is presentation only (it never touches the rules): one at a time per
## pip, SECONDS long, following the pip and kept clear of the HUD controls and
## the world's label bubbles. Show quick chat off shows none.
##
## The screen sets world, hud, settings and `avoid`, then calls note_state(state)
## after each shown tick.
const ChatLines = preload("res://core/physical/chat_lines.gd")
const ChatBubble = preload("res://presentation/chat_bubble.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")
const QuickChat = preload("res://services/quick_chat.gd")
const Look = preload("res://presentation/spirit_look.gd")
## How far a bubble steps up to clear a control, and the most steps.
const STEP := 14.0
const MAX_STEPS := 12
## A friend's typed line stays longer than a quick line: long enough to read and tap.
const REPLY_SECONDS := 8.0
var world: Node
var hud: Control
var settings: Dictionary = {}
## Callable() -> Array of Rect2 in the HUD's space the bubble must not cover (the screen's controls).
var avoid: Callable
## Callable(slot) -> Array of Rect2 (HUD space) that only a bubble over `slot` must clear: the other pip's head, so a friend's
## line never covers your own pip.
var clear_of: Callable
var _shown: Dictionary = {}

## The tick's lines, each on its sender's pip.
func note_state(state: Dictionary) -> void:
	for event: Variant in state.get("events", []):
		var tag := str(event)
		if not tag.begins_with("chat:"): continue
		var parts := tag.split(":")
		if parts.size() < 3: continue
		var args: Array = []
		for part: String in parts.slice(2): args.append(part.to_int())
		show_line(parts[1], args)

## `args` (a recorded line) over the pip in `slot`; nothing while quick chat is off.
func show_line(slot: String, args: Array) -> void:
	show_text(slot, ChatLines.text_of(args))

## `text` over the pip in `slot` as the same bubble. A friend's typed line passes `on_reply`: its bubble then ends in a reply
## arrow and a tap on it calls it (the in-game bar opens marked "Replying to <name>"), and it stays a little longer to be tapped.
func show_text(slot: String, text: String, on_reply: Callable = Callable(), on_hold: Callable = Callable()) -> void:
	if text.is_empty() or not QuickChat.enabled(settings) or not is_instance_valid(world): return
	var actors: Variant = world.get("actors")
	show_over(actors.get(slot) if actors is Dictionary else null, slot, str(Look.SLOT_COLOR_NAMES.get(slot, "peach")), text, ChatBubble.SECONDS if not on_reply.is_valid() else REPLY_SECONDS, on_reply, on_hold)

## The bubble itself over any figure standing in the world, whoever speaks: one at a time per `key`, `seconds` long.
func show_over(actor: Variant, key: String, color: String, text: String, seconds: float, on_reply: Callable = Callable(), on_hold: Callable = Callable()) -> void:
	var camera: Variant = world.get("camera") if is_instance_valid(world) else null
	if text.is_empty() or not is_instance_valid(hud) or not actor is Node3D or not camera is Camera3D: return
	clear(key)
	var refs := [weakref(camera), weakref(actor), weakref(hud)]
	var holder := [null]
	var follow := func() -> Variant: return _placed(EndReactions.point_above(refs[0], refs[1], refs[2], ChatBubble.HEIGHT), holder[0], EndReactions.point_above(refs[0], refs[1], refs[2], ChatBubble.HEAD))
	var at: Variant = EndReactions.point_above(camera, actor, hud, ChatBubble.HEIGHT)
	if not at is Vector2: return
	var bubble: Control = ChatBubble.pop(hud, at, text, color, settings, seconds, follow, on_reply, on_hold)
	holder[0] = bubble
	if bubble != null: bubble.set_meta("slot", key)
	_shown[key] = bubble

## Keeps the bubble over `slot` on screen and glowing while its reply is written (on), or lets it fade out again (off).
func answering(slot: String, on: bool) -> void:
	var bubble: Variant = _shown.get(slot)
	if not is_instance_valid(bubble): return
	var fade: Variant = (bubble as Node).get_meta("fade", null)
	if fade is Tween and fade.is_valid(): fade.kill()
	(bubble as Control).modulate.a = 1.0
	(bubble as Control).call("set_glow", on)
	if on: return
	var out := (bubble as Control).create_tween()
	out.tween_interval(1.5)
	out.tween_property(bubble, "modulate:a", 0.0, 0.3)
	out.tween_callback((bubble as Node).queue_free)
	(bubble as Node).set_meta("fade", out)

## Where the lines on screen are, in the HUD's space.
func rects() -> Array:
	return _shown.values().filter(func(bubble: Variant) -> bool: return is_instance_valid(bubble)).map(func(bubble: Control) -> Rect2: return Rect2(bubble.position, bubble.size))

func clear(slot: String = "") -> void:
	for key: Variant in (_shown.keys() if slot.is_empty() else [slot]):
		var bubble: Variant = _shown.get(key)
		if is_instance_valid(bubble): (bubble as Node).queue_free()
		_shown.erase(key)

## Where the bubble's tail tip goes: `point` lifted until the body is clear of every control and
## world label, and kept inside the screen. null while the pip is out of view.
func _placed(point: Variant, bubble: Variant, head: Variant = null) -> Variant:
	if not point is Vector2 or not bubble is Control or not is_instance_valid(bubble): return point
	var chat := bubble as Control
	var size := Vector2(chat.size.x, chat.call("body_height"))
	var tip: Vector2 = point
	var bounds := Rect2(Vector2.ZERO, hud.size).grow(-8.0)
	tip.x = clampf(tip.x, bounds.position.x + size.x * 0.5, bounds.end.x - size.x * 0.5)
	var blocked: Array = avoid.call() if avoid.is_valid() else []
	if clear_of.is_valid(): blocked.append_array(clear_of.call(str(bubble.get_meta("slot", ""))))
	var home := tip
	var clear := false
	for _step in range(MAX_STEPS):
		var body := Rect2(tip - Vector2(size.x * 0.5, size.y), size)
		if not blocked.any(func(rect: Rect2) -> bool: return rect.intersects(body)):
			clear = true
			break
		tip.y -= STEP
	# No clear spot above: the bubble stays on its pip rather than run off to the screen's top edge.
	if not clear: tip = home
	tip.y = maxf(tip.y, bounds.position.y + size.y)
	# Lifted or slid aside: the tail stretches down to the speaker, so the line never reads as another pip's.
	var pointed: Vector2 = point
	var reach := maxf(pointed.y - tip.y, 0.0)
	# A lifted bubble's tail runs on down to the pip's head, where the speaker is.
	if reach > 0.0 and head is Vector2 and (head as Vector2).y > pointed.y: reach += (head as Vector2).y - pointed.y
	chat.call("set_pointer", reach, pointed.x - tip.x if reach > 0.0 or absf(pointed.x - tip.x) > 1.0 else 0.0)
	return Vector2(tip.x, tip.y + reach)
