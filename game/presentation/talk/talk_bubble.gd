extends Control
## A character's line over their head while the level plays on, never to be taken for a real player's chat (chat_bubble.gd).
## This part follows the speaker, stays on the screen, keeps off the controls and takes no touch; how it looks is LOOK, one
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
## It leaves its place once its words are out and it has covered something there, or had somebody before its tail, for LINGERS
## seconds (what only goes by, or a view still on its way, moves nothing) and when another is this much better, and it glides
## there in about GLIDE seconds.
const LINGERS := 0.5
const STAYS := 90.0
const GLIDE := 0.2
## After every camera writer, as chat_bubble.gd's.
const FOLLOW_PRIORITY := 200

var reduced := false
## The point over the speaker's head in this control's parent, or null while there is none.
var follow: Callable
## Rects to stay clear of, in the parent's space.
var avoid: Callable
var words: Label
var _look: Control
var _age := 0.0
var _gone := -1.0
var _scale := 1.0
## How far from over its speaker's head it stands, INF before its first place, and what is left of its way there.
var _aside := Vector2.INF
var _way := Vector2.ZERO
var _covers := 0.0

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
	visible = at is Vector2
	if not visible: return
	# Its pop starts when it is first seen.
	_age += delta
	place(at, delta)
	var k := 1.0 if reduced else clampf(_age / POP, 0.0, 1.0)
	var grown := 1.0 + 2.2 * pow(k - 1.0, 3) + 1.2 * pow(k - 1.0, 2)
	scale = Vector2.ONE * maxf(grown, 0.05) * _scale
	modulate.a = (clampf(_age / 0.12, 0.0, 1.0)) * (1.0 - clampf(_gone / 0.16, 0.0, 1.0) if _gone >= 0.0 else 1.0)

## Stands with its tail at `at`, inside the parent and off whatever it must not cover.
func place(at: Vector2, delta := 0.0) -> void:
	var room := (get_parent() as Control).size
	_scale = clampf(minf(room.x / 1600.0, room.y / 720.0), 0.7, 1.4)
	# The whole of it, with what sticks out of the look.
	var out: Vector4 = _look.margin * _scale
	var box := size * _scale + Vector2(out.x + out.z, out.y + out.w)
	var inside := Rect2(Vector2(EDGE, EDGE), Vector2(maxf(room.x - EDGE * 2.0, box.x), maxf(room.y - EDGE * 2.0, box.y)))
	var spot := _within(Rect2(at - Vector2(out.x + size.x * _scale * 0.5, box.y), box), inside)
	if avoid.is_valid():
		var taken: Array = avoid.call()
		var next := _clear(spot, taken, inside, at)
		if _aside != Vector2.INF:
			var kept := _within(Rect2(spot.position + _aside, spot.size), inside)
			var covers := taken.any(func(each: Rect2) -> bool: return each.intersects(kept))
			_covers = _covers + delta if covers or _between(kept, taken, at) > 0.0 else 0.0
			var typing := words.visible_characters >= 0
			if typing or _covers < LINGERS or not covers and _score(kept, taken, at) < _score(next, taken, at) + STAYS: next = kept
			else: _covers = 0.0
			if not reduced: _way += spot.position + _aside - next.position
		_aside = next.position - spot.position
		_way *= exp(-delta * 4.0 / GLIDE)
		spot = Rect2(next.position + _way, spot.size)
	var body := spot.position + Vector2(out.x, out.y)
	var tip := (at - body) / _scale
	pivot_offset = Vector2(clampf(tip.x, 0.0, size.x), size.y)
	position = body - pivot_offset * (1.0 - _scale)
	_look.point(tip)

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
	# Too crowded to leave room round them: touching is better than covering.
	if least == INF and breath > 0.0: return _clear(spot, taken, inside, at, 0.0)
	return best

## How far from its speaker a bubble at `box` reads: the gap, and more for one below or with somebody in between.
static func _score(box: Rect2, taken: Array, at: Vector2) -> float:
	return at.distance_to(at.clamp(box.position, box.end)) + absf(box.get_center().x - at.x) * 0.2 + (BELOW if box.position.y > at.y else 0.0) + (ASIDE if box.end.y > at.y else 0.0) + _between(box, taken, at)

## Somebody between a bubble and its speaker makes the tail seem to be theirs: the longer the tail runs over others, the
## worse. A name label the tail ends in does not count.
static func _between(box: Rect2, taken: Array, at: Vector2) -> float:
	var from := at.clamp(box.position, box.end)
	var found := 0.0
	for each: Rect2 in taken:
		if each.size.y < LABEL_TALL and each.has_point(at): continue
		var over := 0
		for step in 16:
			if each.has_point(from.lerp(at, step / 16.0)): over += 1
		found += from.distance_to(at) * OVER * over / 16.0
	return found
