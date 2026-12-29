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
const BubbleSpots = preload("res://presentation/kit/bubble_spots.gd")
const QuickChat = preload("res://services/quick_chat.gd")
const Look = preload("res://presentation/spirit_look.gd")
## The gap between a pip's feet and the bubble under it.
const UNDER := 6.0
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
## arrow and a tap on it calls it (the in-game bar opens marked "Replying to <name>"). `on_hold` is its long press. With either
## it stays a little longer, to be read and tapped.
func show_text(slot: String, text: String, on_reply: Callable = Callable(), on_hold: Callable = Callable()) -> void:
	if text.is_empty() or not QuickChat.enabled(settings) or not is_instance_valid(world) or not is_instance_valid(hud): return
	var actors: Variant = world.get("actors")
	var actor: Variant = actors.get(slot) if actors is Dictionary else null
	var camera: Variant = world.get("camera")
	if not actor is Node3D or not camera is Camera3D: return
	clear(slot)
	var color := str(Look.SLOT_COLOR_NAMES.get(slot, "peach"))
	var refs := [weakref(camera), weakref(actor), weakref(hud)]
	var holder := [null]
	var follow := func() -> Variant: return _placed(EndReactions.point_above(refs[0], refs[1], refs[2], ChatBubble.HEIGHT), holder[0], EndReactions.point_above(refs[0], refs[1], refs[2], ChatBubble.HEAD), EndReactions.point_above(refs[0], refs[1], refs[2], 0.0))
	var at: Variant = EndReactions.point_above(camera, actor, hud, ChatBubble.HEIGHT)
	if not at is Vector2: return
	var bubble: Control = ChatBubble.pop(hud, at, text, color, settings, REPLY_SECONDS if on_reply.is_valid() or on_hold.is_valid() else ChatBubble.SECONDS, follow, on_reply, on_hold)
	holder[0] = bubble
	if bubble != null: bubble.set_meta("slot", slot)
	_shown[slot] = bubble

## Keeps the bubble over `slot` on screen and glowing while its reply is written (on), or lets it fade out again (off).
func answering(slot: String, on: bool) -> void:
	var bubble: Variant = _shown.get(slot)
	if not is_instance_valid(bubble): return
	(bubble as Control).call("set_glow", on)
	(bubble as Control).call("keep", on)

## Where the lines on screen are, in the HUD's space.
func rects() -> Array:
	return _shown.values().filter(func(bubble: Variant) -> bool: return is_instance_valid(bubble)).map(func(bubble: Control) -> Rect2: return Rect2(bubble.position, bubble.size))

func clear(slot: String = "") -> void:
	for key: Variant in (_shown.keys() if slot.is_empty() else [slot]):
		var bubble: Variant = _shown.get(key)
		if is_instance_valid(bubble): (bubble as Node).queue_free()
		_shown.erase(key)

## Where the bubble's tail tip goes, over the pip at `point` or, with the tail up, under its feet at `foot`: the nearest spot
## whose body is inside the screen and clear of every control, world label and the other pip. Over the pip first, then under
## it (a pip near the top has the timer over it), then slid aside; failing all, clear of the controls at least, even over its
## own pip. null while the pip is out of view.
func _placed(point: Variant, bubble: Variant, head: Variant = null, foot: Variant = null) -> Variant:
	if not point is Vector2 or not bubble is Control or not is_instance_valid(bubble): return point
	var chat := bubble as Control
	var size := Vector2(chat.size.x, chat.call("body_height"))
	var bounds := Rect2(Vector2.ZERO, hud.size).grow(-BubbleSpots.EDGE)
	var speaker: Vector2 = point
	var over := clampf(speaker.y, bounds.position.y + size.y, bounds.end.y)
	var controls: Array = avoid.call() if avoid.is_valid() else []
	var others: Array = clear_of.call(str(bubble.get_meta("slot", ""))) if clear_of.is_valid() else []
	# Straight over, unless the screen's edge would press the bubble down on the speaker's own head.
	var above := BubbleSpots.column(speaker.x, over, -BubbleSpots.STEP, size, bounds) if not head is Vector2 or over <= maxf((head as Vector2).y, speaker.y) else []
	var under := BubbleSpots.column(speaker.x, (foot as Vector2).y + UNDER + size.y, BubbleSpots.STEP, size, bounds) if foot is Vector2 else []
	# One already under its pip goes back over it only when it fits there as it is, so it never flips to and fro.
	var straight := above.slice(0, 1) + under + above.slice(1) if chat.get("tail") == ChatBubble.TAIL_UP else above + under
	var found: Variant = BubbleSpots.first_free(straight, controls + others)
	if found == null:
		var aside := BubbleSpots.aside(straight, size, bounds)
		found = BubbleSpots.first_free(aside, controls + others)
		if found == null: found = BubbleSpots.first_free(straight + aside + BubbleSpots.column(speaker.x, over, BubbleSpots.STEP, size, bounds, BubbleSpots.MAX_STEPS * 2), controls)
	var body: Rect2 = found if found != null else BubbleSpots.inside(speaker.x - size.x * 0.5, over - size.y, size, bounds)
	var below: bool = foot is Vector2 and body.position.y >= (foot as Vector2).y
	chat.call("set_tail", ChatBubble.TAIL_UP if below else ChatBubble.TAIL_DOWN)
	# Lifted or slid aside: the tail stretches to the speaker, so the line never reads as another pip's, and stays on the screen.
	var middle := body.get_center().x
	var lean := clampf(speaker.x - middle, -size.x * 0.5, size.x * 0.5) if absf(speaker.x - middle) > 1.0 else 0.0
	if below:
		var gap := maxf(body.position.y - (foot as Vector2).y - UNDER, 0.0)
		chat.call("set_pointer", gap, lean)
		return Vector2(middle, body.position.y - gap)
	var reach := maxf(speaker.y - body.end.y, 0.0)
	# A lifted bubble's tail runs on down to the pip's head, where the speaker is.
	if reach > 0.0 and head is Vector2 and (head as Vector2).y > speaker.y: reach += (head as Vector2).y - speaker.y
	reach = minf(reach, hud.size.y - body.end.y)
	chat.call("set_pointer", reach, lean)
	return Vector2(middle, body.end.y + reach)
