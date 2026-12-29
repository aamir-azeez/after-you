extends Control
## One quick chat line in a speech bubble: the world label's cream body and tan edge
## (kit/label_bubble.gd), Nunito ink, and a dot in the sender's pip colour so the
## player sees whose line it is. The one bubble component: over a pip in a level
## (pop, following the pip) and by the status in the room list (tail to the left,
## drawn once). Presentation only; its pop is a short scale up that Reduce motion
## skips, and nothing runs per frame except a following bubble.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const Art = preload("res://presentation/empty_state_art.gd")
const LongPress = preload("res://presentation/long_press.gd")
const BubbleLife = preload("res://presentation/kit/bubble_life.gd")
var _font: FontVariation
const SCRIPT_PATH := "res://presentation/chat_bubble.gd"
const FILL := Color("fff6e2")
const EDGE := Color("b98d5f")
const INK := Color("21403a")
const TAIL_NONE := 0
const TAIL_DOWN := 1
const TAIL_LEFT := 2
## Under what it speaks of (a line on a row of its own under the friend's avatar): the tail on the top edge, over the avatar.
const TAIL_UP := 3
const POP_SECONDS := 0.22
## A bubble you answered stays this much longer.
const ANSWERED_SECONDS := 1.5
## A following bubble's process priority: after every camera writer (end_reactions.gd FOLLOW_PRIORITY).
const FOLLOW_PRIORITY := 200
## How far over a pip's feet a level bubble's tail points (just above the face bubble's, so the two do not stack).
const HEIGHT := 2.45
const SECONDS := 3.0
## Where a lifted bubble's tail ends: over the pip's head (just under its name label), so it points at its speaker.
const HEAD := 1.15
## The most room a level bubble takes across: a longer line wraps at its own size.
const LEVEL_WIDTH := 560.0
var text := ""
var color := "peach"
var tail := TAIL_DOWN
var font_size := 26
var follow: Callable
## How long a bubble over a pip stays (kit/bubble_life.gd), in its own seconds at any replay speed: words take as long to read.
var life: BubbleLife
## A friend's typed line you can answer: a small reply arrow ends the bubble and a tap on the bubble emits `tapped`, a long press `held`.
var replyable := false
## The bubble being answered: a gold ring around it (board 1c) while the reply field is open.
var glow := false
const GLOW := Color("f2b64b")
signal tapped
## A press held on the same bubble (Report and Block).
signal held
## A bubble lifted off its pip (to clear a control or the other pip's head) keeps its tail running down to the speaker: the tail
## grows by `_stretch` pixels and its tip sits `_tip_dx` to the side of the body's middle (a bubble held inside the screen).
var _stretch := 0.0
var _tip_dx := 0.0
var _pad := Vector2(18, 10)
var _dot := 12.0
var _reach := 10.0
const MIN_SIZE := 15
## What a row's stretching child (the friend's name) keeps, so a long line never squeezes it to a letter a row.
const NAME_ROOM := 88.0
var _base_size := 0
var _max_text := -1.0
var _room := -1.0
var _wrapped := false
## Wraps at once instead of trying smaller words first, and breaks a word longer than the row.
var _keep_size := false
var _text_size := Vector2.ZERO

## Nunito at the game's weight 600 (the file's own default is the thinnest); one per bubble, so nothing static outlives the session.
func _nunito() -> FontVariation:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = LazyScripts.fetch("res://assets/fonts/nunito.ttf")
		_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600.0}
	return _font

## A number never splits from its unit or the word before it: the spaces around a digit run are no-break spaces.
## The one place every surface's line passes (level, rooms list, room strip).
static func glue_numbers(line: String) -> String:
	var out := RegEx.new()
	out.compile("(?<=\\S) (?=\\d)|(?<=\\d) (?=\\S)")
	return out.sub(line, "\u00A0", true)

static func make(line: String, spirit_color: String, tail_kind: int = TAIL_DOWN, size_px: int = 26) -> Control:
	var bubble = LazyScripts.fetch(SCRIPT_PATH).new()
	bubble.text = glue_numbers(line)
	bubble.color = spirit_color
	bubble.tail = tail_kind
	bubble.font_size = size_px
	bubble.name = "ChatBubble"
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.accessibility_name = line
	bubble._fit()
	return bubble

func _fit() -> void:
	if _base_size == 0: _base_size = font_size
	font_size = _base_size
	_measure()
	# Too wide for its row: smaller words down to MIN_SIZE, then two lines, never past the row.
	if _room > 0.0:
		_limit()
		while _text_size.x > _max_text and font_size > MIN_SIZE and not _keep_size:
			font_size -= 1
			_measure()
			_limit()
		# Two lines only where the words have a place to break (a glued number never splits): otherwise one line at the least size.
		if _text_size.x > _max_text and (_keep_size or font_size == MIN_SIZE and text.contains(" ")):
			_wrapped = true
			_measure()
	var body := Vector2(_pad.x * 2.0 + _dot + 8.0 + _text_size.x + _reply_room(), _pad.y * 2.0 + maxf(float(font_size) * 1.2, _text_size.y))
	custom_minimum_size = body + (Vector2(0, _reach + _stretch) if tail in [TAIL_DOWN, TAIL_UP] else Vector2(_reach, 0) if tail == TAIL_LEFT else Vector2.ZERO)
	size = custom_minimum_size
	pivot_offset = Vector2(size.x * 0.5, size.y) if tail == TAIL_DOWN else Vector2(_up_x(), 0) if tail == TAIL_UP else Vector2(0, size.y * 0.5)
	queue_redraw()

## Lengthens an upright tail by `stretch` pixels and moves its tip `tip_dx` sideways, so a lifted bubble still points at its
## speaker. Refits only when either changed (whole pixels).
func set_pointer(stretch: float, tip_dx: float) -> void:
	stretch = roundf(maxf(stretch, 0.0))
	tip_dx = roundf(tip_dx)
	if is_equal_approx(stretch, _stretch) and is_equal_approx(tip_dx, _tip_dx): return
	_stretch = stretch
	_tip_dx = tip_dx
	_fit()

## The bubble's height without a stretch: what a placement judges the body by.
func body_height() -> float:
	return size.y - _stretch

## The room the reply arrow takes at the bubble's end.
func _reply_room() -> float:
	return float(font_size) * 1.3 if replyable else 0.0

## Makes the bubble a friend's line you can answer (the reply arrow, a tap on it); refits. `answer` false: no arrow, only
## the long press.
func make_replyable(answer: bool = true) -> void:
	replyable = answer
	mouse_filter = Control.MOUSE_FILTER_STOP
	LongPress.attach(self, held.emit, tapped.emit)
	_fit()

func set_glow(on: bool) -> void:
	if glow == on: return
	glow = on
	queue_redraw()

## Changes which edge the tail is on, and refits.
func set_tail(kind: int) -> void:
	if tail == kind: return
	tail = kind
	_fit()

## Where an upward tail points: over the friend's avatar, at the row's left; in a level at its pip.
func _up_x() -> float:
	return size.x * 0.5 + _tip_dx if _keep_size else minf(size.x * 0.5, 30.0)

## Where an upright tail grows from the body: straight by its tip, inside the round corners, so it never runs far aside.
func _root_x(tip: float) -> float:
	var corner := minf(24.0 + _reach * 0.8, size.x * 0.5)
	return clampf(tip, corner, size.x - corner)

func _measure() -> void:
	_pad = Vector2(font_size * 0.7, font_size * 0.4)
	_dot = font_size * 0.46
	_reach = font_size * 0.4
	_text_size = _nunito().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, _max_text if _wrapped else -1.0, font_size, -1, _breaks())

## Where a wrapped line may break.
func _breaks() -> int:
	return TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | (TextServer.BREAK_ADAPTIVE if _keep_size else 0)

## The words' width at this font size: the row's room less the bubble's own chrome.
func _limit() -> void:
	_max_text = maxf(_room - (font_size * 1.4 + font_size * 0.46 + 8.0 + (font_size * 0.4 if tail == TAIL_LEFT else 0.0) + _reply_room()), 40.0)

## The words' most width in a row `room` wide (the bubble's own chrome taken off); refits at once.
func fit_width(room: float) -> void:
	if is_equal_approx(room, _room): return
	_room = room
	_wrapped = false
	_fit()

## Keeps `bubble` inside `row` (a box container it sits in): what the row's other children and gaps leave of its width,
## refit whenever the row is resized.
## `spill`: a bubble that cannot fit its row on one line at the least size (a glued number has no place to break) moves to
## a row of its own under it, in the row's vertical parent, rather than squeeze the row's other children.
static func fit_in(row: BoxContainer, bubble: Control, spill: bool = false) -> void:
	bubble.set_meta("row_index", bubble.get_index())
	var refit := func() -> void:
		if not is_instance_valid(bubble) or row.size.x <= 0.0: return
		# A row never shrinks below what its children ask, so its parent's width is the room that counts.
		var parent := row.get_parent_control()
		var width := minf(row.size.x, parent.size.x) if parent != null and parent.size.x > 0.0 else row.size.x
		var others := 0.0
		var count := 0
		for child: Node in row.get_children():
			if child is Control and child.visible:
				count += 1
				if child != bubble: others += maxf((child as Control).get_combined_minimum_size().x, minf(_one_line(child), width * 0.5) if (child as Control).size_flags_horizontal & Control.SIZE_EXPAND else 0.0)
		var below := bubble.get_parent() != row
		if below: count += 1
		var room := width - others - float(row.get_theme_constant("separation")) * float(maxi(count - 1, 0))
		bubble.fit_width(room)
		if not spill or not parent is VBoxContainer or bubble.get_parent() == null: return
		var overflows := bubble.custom_minimum_size.x > room + 0.5
		if overflows:
			bubble.set_tail(TAIL_UP)
			bubble.fit_width(width)
			if not below: _move_below.call_deferred(row, bubble)
		elif below:
			bubble.set_tail(TAIL_LEFT)
			_move_back.call_deferred(row, bubble)
	row.resized.connect(refit)
	refit.call_deferred()

static func _move_below(row: BoxContainer, bubble: Control) -> void:
	var column := row.get_parent()
	if not is_instance_valid(bubble) or column == null or bubble.get_parent() != row: return
	var holder := HBoxContainer.new()
	holder.name = "FriendLineRow"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(holder)
	column.move_child(holder, row.get_index() + 1)
	bubble.reparent(holder)

static func _move_back(row: BoxContainer, bubble: Control) -> void:
	if not is_instance_valid(bubble) or not is_instance_valid(row) or bubble.get_parent() == row: return
	var holder := bubble.get_parent()
	bubble.reparent(row)
	row.move_child(bubble, mini(int(bubble.get_meta("row_index", row.get_child_count())), row.get_child_count() - 1))
	if holder != null: holder.queue_free()

## What a stretching child keeps: the widest of its labels on one line (the friend's name and status never wrap for a bubble),
## at least NAME_ROOM.
static func _one_line(node: Node) -> float:
	var widest := 0.0
	for label: Node in node.find_children("*", "Label", true, false):
		var font: Font = (label as Label).get_theme_font("font")
		var size: int = (label as Label).get_theme_font_size("font_size")
		widest = maxf(widest, font.get_string_size((label as Label).text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	return maxf(widest, NAME_ROOM)

func _body() -> Rect2:
	match tail:
		TAIL_DOWN: return Rect2(Vector2.ZERO, Vector2(size.x, size.y - _reach - _stretch))
		TAIL_LEFT: return Rect2(Vector2(_reach, 0), Vector2(size.x - _reach, size.y))
		TAIL_UP: return Rect2(Vector2(0, _reach + _stretch), Vector2(size.x, size.y - _reach - _stretch))
	return Rect2(Vector2.ZERO, size)

func _draw() -> void:
	var body := _body().grow(-1.5)
	var radius := int(minf(body.size.y * 0.5, 24.0))
	var look := ControlTheme.rounded(FILL, radius, EDGE)
	look.set_border_width_all(3)
	var points := PackedVector2Array()
	if tail == TAIL_DOWN:
		var tip := size.x * 0.5 + _tip_dx
		var x := _root_x(tip)
		points = PackedVector2Array([Vector2(x - _reach * 0.8, body.end.y - 1.0), Vector2(tip, size.y - 1.5), Vector2(x + _reach * 0.8, body.end.y - 1.0)])
	elif tail == TAIL_UP:
		var tip := _up_x()
		var x := _root_x(tip) if _keep_size else tip
		points = PackedVector2Array([Vector2(x - _reach * 0.8, body.position.y + 1.0), Vector2(tip, 1.5), Vector2(x + _reach * 0.8, body.position.y + 1.0)])
	elif tail == TAIL_LEFT:
		var y := size.y * 0.5
		points = PackedVector2Array([Vector2(body.position.x + 1.0, y - _reach * 0.8), Vector2(1.5, y), Vector2(body.position.x + 1.0, y + _reach * 0.8)])
	if glow:
		var ring := ControlTheme.rounded(Color(GLOW, 0.14), radius + 8, GLOW)
		ring.set_border_width_all(4)
		draw_style_box(ring, body.grow(8.0))
	draw_style_box(look, body)
	if not points.is_empty():
		draw_colored_polygon(points, FILL)
		draw_polyline(PackedVector2Array([points[0], points[1], points[2]]), EDGE, 3.0, true)
		# The tail's base hides the body's edge between its two corners, and stops short of them.
		var inset := Vector2(2.5, 0) if tail in [TAIL_DOWN, TAIL_UP] else Vector2(0, 2.5)
		draw_line(points[0] + inset, points[2] - inset, FILL, 3.0)
	var dot_center := Vector2(body.position.x + _pad.x + _dot * 0.5, body.get_center().y)
	draw_circle(dot_center, _dot * 0.5 + 1.5, EDGE)
	draw_circle(dot_center, _dot * 0.5, Art.SPIRITS.get(color, Art.PEACH))
	var at := Vector2(dot_center.x + _dot * 0.5 + 8.0, body.get_center().y + float(font_size) * 0.36)
	if _wrapped:
		var top := body.get_center().y - _text_size.y * 0.5 + _nunito().get_ascent(font_size)
		draw_multiline_string(_nunito(), Vector2(at.x, top), text, HORIZONTAL_ALIGNMENT_LEFT, _max_text, font_size, -1, INK, _breaks())
	else:
		draw_string(_nunito(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)
	if replyable: _draw_reply(body)

func _draw_reply(body: Rect2) -> void:
	var radius := float(font_size) * 0.55
	var center := Vector2(body.end.x - _pad.x * 0.6 - radius, body.get_center().y)
	draw_circle(center, radius, Color("d9ecdf"))
	var ink := Color("2f6a5f")
	var u := radius * 0.5
	draw_polyline(PackedVector2Array([center + Vector2(-u * 0.2, -u), center + Vector2(-u, 0), center + Vector2(-u * 0.2, u)]), ink, 2.5, true)
	draw_polyline(PackedVector2Array([center + Vector2(-u, 0), center + Vector2(u * 0.7, 0), center + Vector2(u, u * 0.5)]), ink, 2.5, true)

func _ready() -> void:
	process_priority = FOLLOW_PRIORITY
	set_process(follow.is_valid() or life != null)

func _process(delta: float) -> void:
	if life != null and not life.advance(self, delta): return
	if not follow.is_valid(): return
	var at: Variant = follow.call()
	# Behind the camera it hides, and comes back with its pip.
	visible = at is Vector2
	if visible: position = (at as Vector2) - Vector2(size.x * 0.5, 0.0 if tail == TAIL_UP else size.y)

## Stays up while its reply is written (on), then goes a little after (off).
func keep(on: bool) -> void:
	if life == null: return
	if on: life.kept = true
	else: life.let_go(ANSWERED_SECONDS)

## A level bubble over `parent` (the HUD), its tail's tip at `at`, following `follow`
## (Callable() -> Vector2 or null, as EndReactions.point_above) while it lives:
## pops in, stays `hold` seconds, fades, and is freed. Reduce motion: no pop.
static func pop(parent: Control, at: Vector2, line: String, spirit_color: String, settings: Dictionary = {}, hold: float = SECONDS, follow_point: Callable = Callable(), on_reply: Callable = Callable(), on_hold: Callable = Callable()) -> Control:
	if not is_instance_valid(parent) or line.is_empty(): return null
	var bubble = make(line, spirit_color)
	bubble.name = "ChatBubble"
	if on_reply.is_valid() or on_hold.is_valid():
		bubble.make_replyable(on_reply.is_valid())
		if on_reply.is_valid(): bubble.tapped.connect(on_reply)
		if on_hold.is_valid(): bubble.held.connect(on_hold)
	bubble.follow = follow_point
	var from := 1.0 if bool(settings.get("reduced_motion", false)) else 0.5
	bubble.life = BubbleLife.new(hold, from, POP_SECONDS)
	bubble.scale = Vector2.ONE * from
	parent.add_child(bubble)
	# In the tree: outside it a control never gets narrower than it was.
	bubble._keep_size = true
	bubble.fit_width(clampf(parent.size.x - 16.0, 240.0, LEVEL_WIDTH))
	bubble.position = at - Vector2(bubble.size.x * 0.5, bubble.size.y)
	return bubble
