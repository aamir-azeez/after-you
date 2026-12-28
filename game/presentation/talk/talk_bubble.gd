extends Control
## A character's line over their head while the level plays on, never to be taken for a real player's chat (chat_bubble.gd).
## This part keeps beside the speaker, stays on the screen, keeps off the controls and takes no touch; how it looks is LOOK, one
## script to swap for another look.
const LOOK = preload("res://presentation/talk/talk_bubble_plank.gd")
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
## It keeps still on the screen while its speaker steps, hops and turns: only one who has gone this far from under it (px across
## and down) is followed, and it rests again once it is NEAR its place beside them.
const HOLDS := Vector2(90.0, 44.0)
const NEAR := 5.0
## The furthest it ever goes from where it came up (px across and down), as a line that travels can't be read. Past that only
## its tail goes on pointing at them, and once they have left the screen it stays where it is.
const LEASH := Vector2(170.0, 100.0)
const SLOW := 24.0
## How quickly it comes along (a second), with no jerk at either end, and how quickly its tail does.
const COMES := 6.0
const TURNS := 9.0
## After every camera writer, as chat_bubble.gd's.
const FOLLOW_PRIORITY := 200

var reduced := false
## The point over the speaker's head in this control's parent, or null while there is none.
var follow: Callable
## Rects to stay clear of, in the parent's space.
var avoid: Callable
## Those of them it never goes over on its way either: the screen's own controls.
var controls: Callable
## The part of the parent it stays in (a scene's picture between its bars); all of it when not set.
var room: Callable
var words: Label
var _look: Control
var _age := 0.0
var _gone := -1.0
var _scale := 1.0
## Where it is on the screen, INF before its first place, how far that should be from over its speaker's head, and its speed there.
var _at := Vector2.INF
var _aside := Vector2.ZERO
var _speed := Vector2.ZERO
var _comes := false
## Where it came up, and the place beside its speaker it last had to be at.
var _first := Vector2.INF
var _goal := Vector2.INF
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

func _process(delta: float) -> void:
	if _gone >= 0.0:
		_gone += delta
		if _gone >= 0.16:
			queue_free()
			return
	var at: Variant = follow.call() if follow.is_valid() else null
	# A scene that cut away from who speaks takes the bubble with them.
	visible = at is Vector2 and (not room.is_valid() or (room.call() as Rect2).has_point(at))
	if not visible: return
	# Its pop starts when it is first seen.
	_age += delta
	place(at, delta)
	var k := 1.0 if reduced else clampf(_age / POP, 0.0, 1.0)
	var grown := 1.0 + 2.2 * pow(k - 1.0, 3) + 1.2 * pow(k - 1.0, 2)
	scale = Vector2.ONE * maxf(grown, 0.05) * _scale
	modulate.a = (clampf(_age / 0.12, 0.0, 1.0)) * (1.0 - clampf(_gone / 0.16, 0.0, 1.0) if _gone >= 0.0 else 1.0)

## Stands with its tail at `at`, inside the parent and, as it comes up, off whatever it must not cover. The side it takes then
## it keeps until its line is over, whoever walks and wherever the view goes: a line that changes sides can't be read.
func place(at: Vector2, delta := 0.0) -> void:
	var whole := (get_parent() as Control).size
	_scale = clampf(minf(whole.x / 1600.0, whole.y / 720.0), 0.7, 1.4)
	var into: Rect2 = room.call() if room.is_valid() else Rect2(Vector2.ZERO, whole)
	# The whole of it, with what sticks out of the look.
	var out: Vector4 = _look.margin * _scale
	var box := size * _scale + Vector2(out.x + out.z, out.y + out.w)
	var inside := Rect2(into.position + Vector2.ONE * EDGE, Vector2(maxf(into.size.x - EDGE * 2.0, box.x), maxf(into.size.y - EDGE * 2.0, box.y)))
	var spot := _within(Rect2(at - Vector2(out.x + size.x * _scale * 0.5, box.y), box), inside)
	if _at == Vector2.INF:
		_at = _clear(spot, avoid.call() if avoid.is_valid() else [], inside, at).position
		_aside = _at - spot.position
		_first = _at
		_goal = _at
		_tip = at
	else:
		if Rect2(Vector2.ZERO, whole).has_point(at): _goal = _reach(_within(Rect2(spot.position + _aside, box), inside))
		_come_along(_goal, delta)
		_tip = at if reduced else _tip.lerp(at, 1.0 - exp(-delta * TURNS))
	var body := _at + Vector2(out.x, out.y)
	var tip := (_tip - body) / _scale
	pivot_offset = Vector2(clampf(tip.x, 0.0, size.x), size.y)
	position = body - pivot_offset * (1.0 - _scale)
	_look.point(tip)

## To `place_now` on the screen when that has gone too far off, or it is on its way.
func _come_along(place_now: Vector2, delta: float) -> void:
	var off := _at - place_now
	if absf(off.x) > HOLDS.x * _scale or absf(off.y) > HOLDS.y * _scale: _comes = true
	if not _comes: return
	if reduced:
		_at = place_now
		_comes = false
		return
	# A spring that never swings past, worked out whole so any frame length ends in the same place.
	var push := (_speed + off * COMES) * delta
	var left := exp(-COMES * delta)
	_at = place_now + (off + push) * left
	_speed = (_speed - push * COMES) * left
	if _at.distance_to(place_now) < NEAR and _speed.length() < SLOW:
		_comes = false
		_speed = Vector2.ZERO

## How far towards `wanted` it may go: LEASH from where it came up, and over no control it is not on already.
func _reach(wanted: Rect2) -> Vector2:
	var far := LEASH * _scale
	var to := _first + (wanted.position - _first).clamp(-far, far)
	var here := Rect2(_at, wanted.size)
	var off_these: Array = controls.call().filter(func(each: Rect2) -> bool: return not each.intersects(here)) if controls.is_valid() else []
	for stop: Vector2 in [to, Vector2(to.x, _at.y), Vector2(_at.x, to.y)]:
		var swept := here.merge(Rect2(stop, wanted.size))
		if not off_these.any(func(each: Rect2) -> bool: return each.intersects(swept)): return stop
	return _at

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
