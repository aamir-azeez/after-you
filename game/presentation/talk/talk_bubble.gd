extends Control
## A character's line over their head while the level plays on, never to be taken for a real player's chat (chat_bubble.gd).
## This part follows the speaker, stays on the screen, keeps off the controls and takes no touch; how it looks is LOOK, one
## script to swap for another look.
const LOOK = preload("res://presentation/talk/talk_bubble_plank.gd")
const POP := 0.24
const EDGE := 10.0
const STAYS := 90.0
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
var _aside := Vector2.INF

## `sticker`: a new talk_sticker.gd for the look to use, or to free.
func _init(id: String, text: String, mood: String, sticker: Control) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = FOLLOW_PRIORITY
	_look = LOOK.new(id, text, mood, sticker)
	size = _look.size
	words = _look.words
	add_child(_look)
	visible = false

func close() -> void:
	if _gone < 0.0: _gone = 0.0

func _process(delta: float) -> void:
	_age += delta
	if _gone >= 0.0:
		_gone += delta
		if _gone >= 0.16:
			queue_free()
			return
	var at: Variant = follow.call() if follow.is_valid() else null
	visible = at is Vector2
	if not visible: return
	place(at)
	var k := 1.0 if reduced else clampf(_age / POP, 0.0, 1.0)
	var grown := 1.0 + 2.2 * pow(k - 1.0, 3) + 1.2 * pow(k - 1.0, 2)
	scale = Vector2.ONE * maxf(grown, 0.05) * _scale
	modulate.a = (clampf(_age / 0.12, 0.0, 1.0)) * (1.0 - clampf(_gone / 0.16, 0.0, 1.0) if _gone >= 0.0 else 1.0)

## Stands with its tail at `at`, inside the parent and off whatever it must not cover.
func place(at: Vector2) -> void:
	var room := (get_parent() as Control).size
	_scale = clampf(minf(room.x / 1600.0, room.y / 720.0), 0.7, 1.4)
	# The whole of it, with what sticks out of the look.
	var out: Vector4 = _look.margin * _scale
	var box := size * _scale + Vector2(out.x + out.z, out.y + out.w)
	var inside := Rect2(Vector2(EDGE, EDGE), Vector2(maxf(room.x - EDGE * 2.0, box.x), maxf(room.y - EDGE * 2.0, box.y)))
	var spot := _within(Rect2(at - Vector2(out.x + size.x * _scale * 0.5, box.y), box), inside)
	if avoid.is_valid():
		var taken: Array = avoid.call()
		var free := _clear(spot, taken, inside)
		# Where it stood aside last stays its place while that is still free, so it never hops about as pips walk.
		if free == spot: _aside = Vector2.INF
		else:
			var kept := Rect2(spot.position + _aside, spot.size)
			if _aside != Vector2.INF and inside.encloses(kept) and not taken.any(func(each: Rect2) -> bool: return each.intersects(kept)) and _aside.length() < (free.position - spot.position).length() + STAYS: free = kept
			_aside = free.position - spot.position
			spot = free
	var body := spot.position + Vector2(out.x, out.y)
	var tip := (at - body) / _scale
	pivot_offset = Vector2(clampf(tip.x, 0.0, size.x), size.y)
	position = body - pivot_offset * (1.0 - _scale)
	_look.point(tip.x if tip.y > size.y - 6.0 and tip.x > 0.0 and tip.x < size.x else -1.0)

static func _within(spot: Rect2, inside: Rect2) -> Rect2:
	spot.position = spot.position.clamp(inside.position, inside.end - spot.size)
	return spot

## The nearest place to `spot` that covers none of `taken`: beside, over or under whatever is in the way.
static func _clear(spot: Rect2, taken: Array, inside: Rect2) -> Rect2:
	const GAP := 6.0
	if not taken.any(func(each: Rect2) -> bool: return each.intersects(spot)): return spot
	var best := spot
	var least := INF
	var xs := [spot.position.x]
	var ys := [spot.position.y]
	for each: Rect2 in taken:
		xs.append_array([each.position.x - spot.size.x - GAP, each.end.x + GAP])
		ys.append_array([each.position.y - spot.size.y - GAP, each.end.y + GAP])
	for x: float in xs:
		for y: float in ys:
			var tried := Rect2(Vector2(x, y), spot.size)
			var far := tried.position.distance_squared_to(spot.position)
			if far >= least or not inside.encloses(tried) or taken.any(func(each: Rect2) -> bool: return each.intersects(tried)): continue
			best = tried
			least = far
	return best
