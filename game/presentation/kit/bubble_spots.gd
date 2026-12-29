extends RefCounted
## Where a bubble over a pip goes when the screen's edge or a button is in its way: a chat line (presentation/quick_chat_player.gd)
## and a reaction's face (presentation/end_reactions.gd) alike.
## How far a bubble steps away from its pip to clear a control, and the most steps, so its tail stays a tail.
const STEP := 14.0
const MAX_STEPS := 6
## How far a bubble slides aside, in its own widths, once straight over and straight under the pip are taken.
const SLIDES := [-0.25, 0.25, -0.4, 0.4]
## How far it keeps from the screen's edge.
const EDGE := 8.0

## The first of `spots` that touches nothing in `blocked`, or null.
static func first_free(spots: Array, blocked: Array) -> Variant:
	for spot: Rect2 in spots:
		if not blocked.any(func(rect: Rect2) -> bool: return rect.intersects(spot)): return spot
	return null

## The bodies of `size` standing on `bottom` and on up to `steps` steps of `step` from it, over or under `x`, that are inside
## the screen from top to bottom.
static func column(x: float, bottom: float, step: float, size: Vector2, bounds: Rect2, steps: int = MAX_STEPS) -> Array:
	var spots: Array = []
	for index in range(steps + 1):
		var top := bottom + step * index - size.y
		if top >= bounds.position.y - 0.5 and top + size.y <= bounds.end.y + 0.5: spots.append(inside(x - size.x * 0.5, top, size, bounds))
	return spots

## A body of `size` at `left`, `top`, moved sideways into the screen.
static func inside(left: float, top: float, size: Vector2, bounds: Rect2) -> Rect2:
	return Rect2(Vector2(clampf(left, bounds.position.x, maxf(bounds.position.x, bounds.end.x - size.x)), top), size)

## `spots` slid aside.
static func aside(spots: Array, size: Vector2, bounds: Rect2) -> Array:
	var slid: Array = []
	for slide: float in SLIDES:
		for spot: Rect2 in spots: slid.append(inside(spot.position.x + slide * size.x, spot.position.y, size, bounds))
	return slid

## A bubble of `size` standing on `point`, kept on the screen and, where it can be, clear of `blocked`: lifted, then slid aside,
## then lowered.
static func over(point: Vector2, size: Vector2, bounds: Rect2, blocked: Array) -> Rect2:
	var bottom := clampf(point.y, bounds.position.y + size.y, maxf(bounds.position.y + size.y, bounds.end.y))
	var home := inside(point.x - size.x * 0.5, bottom - size.y, size, bounds)
	if blocked.is_empty() or first_free([home], blocked) != null: return home
	var spots := column(point.x, bottom, -STEP, size, bounds)
	var found: Variant = first_free(spots + aside(spots, size, bounds) + column(point.x, bottom, STEP, size, bounds, MAX_STEPS * 2), blocked)
	return found if found != null else home
