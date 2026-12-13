extends StyleBox
## The letter paper's look, drawn as one anti-aliased shape so the tilt stays
## smooth (presentation/kit/soft_edges.gd says why): a warm soft shadow, a paper
## with a deckled (torn-looking) edge, and a speckle of grain.
const PAPER := Color("f8f1de")
const RIM := Color("e2dac6")
const SHADOW := Color(0.16, 0.09, 0.02, 0.30)
const RADIUS := 3
const DECKLE := 3.4
const GRAIN := 1.6
## The ruled line under each line of writing (LetterText draws it).
const RULE := Color(0.78, 0.72, 0.6, 0.38)
## The blank margin under the sign-off, which may sit in the pocket.
const FOOT := 34

static func make() -> StyleBox:
	var style := new()
	style.set_content_margin(SIDE_LEFT, 40)
	style.set_content_margin(SIDE_RIGHT, 40)
	style.set_content_margin(SIDE_TOP, 30)
	style.set_content_margin(SIDE_BOTTOM, FOOT)
	return style

func _draw(canvas: RID, rect: Rect2) -> void:
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(0, 0, 0, 0)
	shadow.set_corner_radius_all(RADIUS)
	shadow.shadow_color = SHADOW
	shadow.shadow_size = 12
	shadow.shadow_offset = Vector2(4, 8)
	shadow.anti_aliasing = true
	shadow.draw(canvas, rect)
	var points := _outline(rect)
	RenderingServer.canvas_item_add_polygon(canvas, points, PackedColorArray([PAPER]))
	_grain(canvas, rect)
	var ring := points.duplicate()
	ring.append(points[0])
	RenderingServer.canvas_item_add_polyline(canvas, ring, PackedColorArray([RIM]), 2.0, true)

## The paper's edge, clockwise from the top left: straight sides wandering inward
## (the deckle), with rounded corners.
func _outline(rect: Rect2) -> PackedVector2Array:
	var r := float(RADIUS)
	var out := PackedVector2Array()
	var a := rect.position
	var b := rect.end
	var corners := [[Vector2(a.x + r, a.y + r), PI], [Vector2(b.x - r, a.y + r), PI * 1.5], [Vector2(b.x - r, b.y - r), 0.0], [Vector2(a.x + r, b.y - r), PI * 0.5]]
	var t := 0.0
	for side in range(4):
		var from: Vector2 = corners[side][0]
		var to: Vector2 = corners[(side + 1) % 4][0]
		var run: Vector2 = (to - from)
		var long := run.length()
		var along := run / maxf(long, 1.0)
		var inward := Vector2(-along.y, along.x)
		# Corner arc of this side's start.
		var start: float = corners[side][1]
		for i in range(5): out.append(from + Vector2.from_angle(start + PI * 0.5 * i / 4.0) * r)
		var steps := maxi(1, int(long / 12.0))
		for i in range(1, steps):
			var s := t + i * 12.0
			var wobble := (sin(s * 0.9 + 1.3) * 0.5 + sin(s * 2.3 + 0.4) * 0.3 + sin(s * 5.1) * 0.2) * 0.5 + 0.5
			out.append(from + along * (long * i / steps) - inward * r + inward * wobble * DECKLE)
		t += long
	return out

func _grain(canvas: RID, rect: Rect2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var count := int(rect.get_area() / 1000000.0 * GRAIN * 1000.0)
	for _i in range(count):
		var at := rect.position + Vector2(rng.randf_range(6.0, rect.size.x - 6.0), rng.randf_range(6.0, rect.size.y - 6.0))
		var length := rng.randf_range(1.5, 4.0)
		var tilt := Vector2.from_angle(rng.randf() * TAU) * length
		var tone := Color(0.55, 0.42, 0.25, rng.randf_range(0.05, 0.13))
		RenderingServer.canvas_item_add_line(canvas, at, at + tilt, tone, 1.2, true)
