extends Control
## A character's line over their head while the level plays on, never to be taken for a real player's chat (chat_bubble.gd).
## This part takes a place by the speaker, clear of everybody and of the controls, stays exactly there on the screen for as long as
## the line is up, and takes no touch; how it looks is LOOK, one script to swap for another look.
const LOOK = preload("res://presentation/talk/talk_bubble_plank.gd")
const PlaybackPace = preload("res://presentation/playback_pace.gd")
const POP := 0.24
const EDGE := 18.0
## Standing below its speaker costs this much of the way (px): over the head reads first.
const BELOW := 60.0
## And beside it this much: over the head reads first.
const ASIDE := 70.0
## Room a bubble leaves round everyone and every name (px), where there is any.
const BREATH := 14.0
const OVER := 1.5
const LABEL_TALL := 36.0
## The one whose top is this near (px) under the point a bubble belongs to is its speaker.
const OWN := 60.0
## How quickly its tail turns after the speaker (a second).
const TURNS := 9.0
## The line of somebody out of the picture stands here in it (a share of it each way): never in the corner nearest to them.
const NOBODY_BY := Vector2(0.5, 0.34)
## Somebody whose head is only this far (px) past the edge is at the edge, not gone: the line stands by them there.
const JUST_OUT := 260.0
## After every camera writer, as chat_bubble.gd's.
const FOLLOW_PRIORITY := 200

var reduced := false
## The point over the speaker's head in this control's parent, or null while there is none.
var follow: Callable
## Rects to stay clear of, in the parent's space.
var avoid: Callable
## The part of the parent it stays in (a scene's picture between its bars); all of it when not set.
var room: Callable
var words: Label
var _look: Control
var _age := 0.0
var _gone := -1.0
var _scale := 1.0
## Where the line before it stood on the screen, INF for none: it takes that place too when nobody is in it.
var after := Vector2.INF
## Where it is on the screen, INF before it is first seen.
var stands := Vector2.INF
## In play: () -> the point of the world its speaker says it from, or null, and (point) -> where the view has that now.
var spot: Callable
var seen: Callable
var _spot := Vector3.INF
## The world they walk in: its replay may run fast, and they with it.
var world: Node
## Where its tail points.
var _tip := Vector2.INF

## `sticker`: a new talk_sticker.gd for the look to use, or to free.
func _init(id: String, text: String, mood: String, sticker: Control, taps := false) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = FOLLOW_PRIORITY
	_look = LOOK.new(id, text, mood, sticker, taps)
	size = _look.size
	words = _look.words
	add_child(_look)
	visible = false

func wait_for_tap(on: bool) -> void:
	_look.wait_for_tap(on, reduced)

func close() -> void:
	if _gone < 0.0: _gone = 0.0

## Gone now if it was closing (talk_view.gd cut()).
func end_shut() -> void:
	if _gone < 0.0: return
	visible = false
	queue_free()

func _process(delta: float) -> void:
	if _gone >= 0.0:
		_gone += delta
		if _gone >= 0.16:
			queue_free()
			return
	# One that fades stays where it was read: whoever said it may be gone to the next stage already.
	if _gone < 0.0 or stands == Vector2.INF:
		var at: Variant = follow.call() if follow.is_valid() else null
		# A scene that cut away from who speaks takes the bubble with them; in play it stays, wherever the view and they go.
		visible = (at is Vector2 or (stands != Vector2.INF and not room.is_valid())) and (not room.is_valid() or (room.call() as Rect2).has_point(at))
		# Its pop starts when it is first seen.
		if visible: place(at if at is Vector2 else _tip, delta)
	if not visible: return
	_age += delta
	var k := 1.0 if reduced else clampf(_age / POP, 0.0, 1.0)
	var grown := 1.0 + 2.2 * pow(k - 1.0, 3) + 1.2 * pow(k - 1.0, 2)
	scale = Vector2.ONE * maxf(grown, 0.05) * _scale
	modulate.a = (clampf(_age / 0.12, 0.0, 1.0)) * (1.0 - clampf(_gone / 0.16, 0.0, 1.0) if _gone >= 0.0 else 1.0)

## Stands with its tail at `at`, inside the parent and, as it comes up, off whatever it must not cover. That place it keeps until its
## line is over, whoever walks and wherever the view goes: a line that moves can't be read. Only its tail turns after the speaker.
func place(at: Vector2, delta := 0.0) -> void:
	var whole := (get_parent() as Control).size
	_scale = clampf(minf(whole.x / 1600.0, whole.y / 720.0), 0.7, 1.4)
	var into: Rect2 = room.call() if room.is_valid() else Rect2(Vector2.ZERO, whole)
	# The whole of it, with what sticks out of the look.
	var out: Vector4 = _look.margin * _scale
	var box := size * _scale + Vector2(out.x + out.z, out.y + out.w)
	var inside := Rect2(into.position + Vector2.ONE * EDGE, Vector2(maxf(into.size.x - EDGE * 2.0, box.x), maxf(into.size.y - EDGE * 2.0, box.y)))
	if stands == Vector2.INF:
		stands = _first_place(at, box, out.x + size.x * _scale * 0.5, inside)
		_tip = at
	else: _tip = at if reduced else _trail(at, 1.0 - exp(-delta * PlaybackPace.of(world) * TURNS))
	# A screen that turned or was made smaller still holds it.
	stands = _within(Rect2(stands, box), inside).position
	var body := stands + Vector2(out.x, out.y)
	var tip := (_tip - body) / _scale
	pivot_offset = Vector2(clampf(tip.x, 0.0, size.x), size.y)
	position = body - pivot_offset * (1.0 - _scale)
	_look.point(tip)

## The tail goes `share` of the way after the speaker. It is the speaker it is slow to follow, never the view: a drag, a pinch or
## a following camera takes it along at once.
func _trail(at: Vector2, share: float) -> Vector2:
	var now: Variant = spot.call() if spot.is_valid() else null
	if not now is Vector3: return _tip.lerp(at, share)
	_spot = now if _spot == Vector3.INF else _spot.lerp(now, share)
	var shown: Variant = seen.call(_spot)
	return shown if shown is Vector2 else at

## Where the line before it stood, as near there as is free, or else by its speaker's head at `at`. `middle`: how far along it its own middle is.
func _first_place(at: Vector2, box: Vector2, middle: float, inside: Rect2) -> Vector2:
	var taken: Array = avoid.call() if avoid.is_valid() else []
	if after != Vector2.INF:
		var kept := _within(Rect2(after, box), inside)
		return _clear(kept, taken, inside, kept.get_center()).position
	var by := at.clamp(inside.position, inside.end) if inside.grow(JUST_OUT).has_point(at) else inside.position + inside.size * NOBODY_BY
	return _clear(_within(Rect2(by - Vector2(middle, box.y), box), inside), taken, inside, by).position

static func _within(spot: Rect2, inside: Rect2) -> Rect2:
	spot.position = spot.position.clamp(inside.position, inside.end - spot.size)
	return spot

## `spot` when it covers none of `taken`, else the free place beside, over or under them that is nearest to `at`, its speaker.
static func _clear(spot: Rect2, taken: Array, inside: Rect2, at: Vector2, breath := BREATH) -> Rect2:
	var free := not taken.any(func(each: Rect2) -> bool: return each.grow(breath).intersects(spot))
	if free and _between(spot, taken, at) == 0.0: return spot
	var best := spot
	var least := _score(spot, taken, at) if free else INF
	var xs := [spot.position.x, at.x - 40.0, at.x - spot.size.x + 40.0]
	var ys := [spot.position.y]
	for each: Rect2 in taken:
		var round_it := each.grow(breath)
		xs.append_array([round_it.position.x - spot.size.x, round_it.end.x])
		ys.append_array([round_it.position.y - spot.size.y, round_it.end.y])
	for x: float in xs:
		for y: float in ys:
			var tried := Rect2(Vector2(x, y), spot.size)
			if not inside.encloses(tried) or taken.any(func(each: Rect2) -> bool: return each.grow(breath).intersects(tried)): continue
			var far := _score(tried, taken, at)
			if far >= least: continue
			best = tried
			least = far
	if breath <= 0.0 or least < INF and best.end.y <= at.y: return best
	# Too crowded over the head to leave room round everything: touching a name there is better than standing beside the
	# speaker, whom a turning view slides under it, and anything is better than covering.
	var near := _clear(spot, taken, inside, at, 0.0)
	return near if least == INF or near.end.y <= at.y and _score(near, taken, at) < least else best

## How far from its speaker a bubble at `box` reads: the gap, and more for one below or with somebody in between.
static func _score(box: Rect2, taken: Array, at: Vector2) -> float:
	return at.distance_to(at.clamp(box.position, box.end)) + absf(box.get_center().x - at.x) * 0.2 + (BELOW if box.position.y > at.y else 0.0) + (ASIDE if box.end.y > at.y else 0.0) + _between(box, taken, at)

## Somebody between a bubble and its speaker makes the tail seem to be theirs: the longer the tail runs over others, the
## worse. A name label the tail ends in does not count, nor does the speaker, whose own body a tail from below crosses.
static func _between(box: Rect2, taken: Array, at: Vector2) -> float:
	var from := at.clamp(box.position, box.end)
	var found := 0.0
	for each: Rect2 in taken:
		if each.size.y < LABEL_TALL and each.has_point(at): continue
		if at.x >= each.position.x and at.x <= each.end.x and absf(each.position.y - at.y) < OWN: continue
		var over := 0
		for step in 16:
			if each.has_point(from.lerp(at, step / 16.0)): over += 1
		found += from.distance_to(at) * OVER * over / 16.0
	return found
