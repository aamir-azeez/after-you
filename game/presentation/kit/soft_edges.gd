extends RefCounted
## Smooth edges for anything drawn tilted. The game has no 2D multisampling (it
## would cost every screen), and a tilted square edge then shows stair-steps:
## StyleBoxFlat only anti-aliases when a corner is rounded, and draw_rect and
## draw_line are not smoothed unless asked. Cards, papers and picture frames that
## tilt build their look here, so they all share one fix.
const MIN_RADIUS := 2

## The style with its edge smoothed: a tiny corner radius if it has none (it
## switches the engine's anti-aliasing on, and is invisible), anti_aliasing on.
static func box(style: StyleBoxFlat, radius: int = MIN_RADIUS) -> StyleBoxFlat:
	style.anti_aliasing = true
	if style.corner_radius_top_left + style.corner_radius_top_right + style.corner_radius_bottom_left + style.corner_radius_bottom_right == 0:
		style.set_corner_radius_all(radius)
	return style

## A rectangle's outline with smooth edges, drawn inside `rect` (draw_rect's
## outline is not smoothed).
static func outline(canvas: CanvasItem, rect: Rect2, color: Color, width: float = 2.0) -> void:
	var inner := rect.grow(-width * 0.5)
	var corners := PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y), inner.position])
	canvas.draw_polyline(corners, color, width, true)

## A filled rectangle with smooth edges: the fill plus a hairline of its own colour round it.
static func fill(canvas: CanvasItem, rect: Rect2, color: Color) -> void:
	canvas.draw_rect(rect.grow(-0.5), color)
	var corners := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y), rect.position])
	canvas.draw_polyline(corners.duplicate(), color, 1.0, true)
