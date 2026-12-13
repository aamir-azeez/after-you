extends StyleBox
## The letter paper's look, drawn as one anti-aliased shape so the tilt stays
## smooth (presentation/kit/soft_edges.gd says why): a soft shadow, a paper that
## may have a deckled edge, a dog-ear or a fold, a speckle of grain, and little
## extras laid on it (tape, a wax seal, a stitched border). LetterView picks one
## by name from STYLES; "now" is not here, it is the plain StyleBoxFlat paper.
const PAPER_EDGE := Color("e2dac6")
const TAPE := Color(0.98, 0.95, 0.80, 0.78)
const TAPE_EDGE := Color(0.80, 0.74, 0.55, 0.55)
const SEAL := Color("91d6c6")
const SEAL_RING := Color("6fb8a6")
const SEAL_LEAF := Color("3a6b5f")
const SHADOW := Color(0.16, 0.09, 0.02, 0.30)

## Per style: paper colour, corner radius, deckle (px the edge wanders in), dogear (px),
## grain (specks a 1000 px square), tape, seal, fold, stitch, rules ("line" or "dots"),
## rule colour, lift (px the paper's extras stand above it).
const STYLES := {
	"a": {"paper": Color("f8f1de"), "radius": 3, "deckle": 3.4, "grain": 1.6, "rules": "line", "rule": Color(0.78, 0.72, 0.6, 0.38)},
	"b": {"paper": Color("f7f2e3"), "radius": 7, "tape": true, "grain": 1.2, "rules": "dots", "rule": Color(0.7, 0.64, 0.52, 0.62), "lift": 10},
	"c": {"paper": Color("f9f2e0"), "radius": 5, "seal": true, "fold": true, "grain": 1.2, "rules": "line", "rule": Color(0.8, 0.74, 0.62, 0.45)},
	"d": {"paper": Color("f6f1df"), "radius": 4, "dogear": 54.0, "stitch": true, "grain": 0.8, "rules": "dots", "rule": Color(0.7, 0.64, 0.52, 0.6)},
}

var look: Dictionary = {}

static func make(name: String) -> StyleBox:
	var style := new()
	style.look = STYLES[name]
	style.set_content_margin(SIDE_LEFT, 40)
	style.set_content_margin(SIDE_RIGHT, 40)
	style.set_content_margin(SIDE_TOP, 30)
	style.set_content_margin(SIDE_BOTTOM, 34)
	return style

func _draw(canvas: RID, rect: Rect2) -> void:
	var radius: int = look.get("radius", 3)
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(0, 0, 0, 0)
	shadow.set_corner_radius_all(radius)
	shadow.shadow_color = SHADOW
	shadow.shadow_size = 12
	shadow.shadow_offset = Vector2(4, 8)
	shadow.anti_aliasing = true
	shadow.draw(canvas, rect)
	var points := _outline(rect, radius)
	var paper: Color = look.paper
	RenderingServer.canvas_item_add_polygon(canvas, points, PackedColorArray([paper]))
	_grain(canvas, rect)
	if look.get("fold", false): _fold(canvas, rect)
	if look.get("dogear", 0.0) > 0.0: _dogear(canvas, rect, paper)
	if look.get("stitch", false): _stitch(canvas, rect)
	var ring := points.duplicate()
	ring.append(points[0])
	RenderingServer.canvas_item_add_polyline(canvas, ring, PackedColorArray([PAPER_EDGE]), 2.0, true)
	if look.get("tape", false):
		_tape(canvas, rect.position + Vector2(rect.size.x * 0.12, 2.0), -9.0)
		_tape(canvas, rect.position + Vector2(rect.size.x * 0.88, 2.0), 7.0)
	if look.get("seal", false): _seal(canvas, rect.end - Vector2(64.0, 12.0), 24.0)

## The paper's edge, clockwise from the top left: straight sides (wandering inward
## where there is a deckle), rounded corners, and a cut top right with a dog-ear.
func _outline(rect: Rect2, radius: int) -> PackedVector2Array:
	var amp: float = look.get("deckle", 0.0)
	var cut: float = look.get("dogear", 0.0)
	var r := float(radius)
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
		if side == 1 and cut > 0.0:
			out.append(Vector2(b.x - cut, a.y))
			out.append(Vector2(b.x, a.y + cut))
		else:
			for i in range(5): out.append(from + Vector2.from_angle(start + PI * 0.5 * i / 4.0) * r)
		var steps := maxi(1, int(long / 12.0)) if amp > 0.0 else 1
		for i in range(1, steps):
			var s := t + i * 12.0
			var wobble := (sin(s * 0.9 + 1.3) * 0.5 + sin(s * 2.3 + 0.4) * 0.3 + sin(s * 5.1) * 0.2) * 0.5 + 0.5
			out.append(from + along * (long * i / steps) - inward * r + inward * wobble * amp)
		t += long
	return out

func _grain(canvas: RID, rect: Rect2) -> void:
	var density: float = look.get("grain", 0.0)
	if density <= 0.0: return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var count := int(rect.get_area() / 1000000.0 * density * 1000.0)
	for _i in range(count):
		var at := rect.position + Vector2(rng.randf_range(6.0, rect.size.x - 6.0), rng.randf_range(6.0, rect.size.y - 6.0))
		var length := rng.randf_range(1.5, 4.0)
		var tilt := Vector2.from_angle(rng.randf() * TAU) * length
		var tone := Color(0.55, 0.42, 0.25, rng.randf_range(0.05, 0.13))
		RenderingServer.canvas_item_add_line(canvas, at, at + tilt, tone, 1.2, true)

## A soft crease across the letter where it was folded: a faint shade under a faint light.
func _fold(canvas: RID, rect: Rect2) -> void:
	var y := rect.position.y + rect.size.y * 0.56
	RenderingServer.canvas_item_add_line(canvas, Vector2(rect.position.x + 2.0, y), Vector2(rect.end.x - 2.0, y), Color(0.45, 0.33, 0.15, 0.09), 3.0, true)
	RenderingServer.canvas_item_add_line(canvas, Vector2(rect.position.x + 2.0, y + 2.5), Vector2(rect.end.x - 2.0, y + 2.5), Color(1, 1, 1, 0.35), 2.0, true)

func _dogear(canvas: RID, rect: Rect2, paper: Color) -> void:
	var d: float = look.dogear
	var tip := Vector2(rect.end.x - d, rect.position.y + d)
	var flap := PackedVector2Array([Vector2(rect.end.x - d, rect.position.y), tip, Vector2(rect.end.x, rect.position.y + d)])
	RenderingServer.canvas_item_add_polygon(canvas, PackedVector2Array([flap[0] + Vector2(2, 3), tip + Vector2(2, 5), flap[2] + Vector2(3, 3)]), PackedColorArray([Color(0.16, 0.09, 0.02, 0.18)]))
	RenderingServer.canvas_item_add_polygon(canvas, flap, PackedColorArray([paper.darkened(0.07)]))
	RenderingServer.canvas_item_add_polyline(canvas, PackedVector2Array([flap[0], tip, flap[2]]), PackedColorArray([PAPER_EDGE]), 2.0, true)

## A dashed border sewn just inside the edge.
func _stitch(canvas: RID, rect: Rect2) -> void:
	var inner := rect.grow(-12.0)
	var cut: float = look.get("dogear", 0.0)
	var colour := Color(SEAL_RING, 0.85)
	var runs := [
		[inner.position, Vector2(inner.end.x - cut, inner.position.y)],
		[Vector2(inner.end.x, inner.position.y + cut), inner.end],
		[inner.end, Vector2(inner.position.x, inner.end.y)],
		[Vector2(inner.position.x, inner.end.y), inner.position],
	]
	for run: Array in runs:
		var from: Vector2 = run[0]
		var to: Vector2 = run[1]
		var long := from.distance_to(to)
		var along := (to - from) / maxf(long, 1.0)
		var at := 0.0
		while at + 9.0 <= long:
			RenderingServer.canvas_item_add_line(canvas, from + along * at, from + along * (at + 9.0), colour, 2.2, true)
			at += 16.0
	if cut > 0.0:
		var tip := Vector2(inner.end.x - cut, inner.position.y)
		var corner := Vector2(inner.end.x, inner.position.y + cut)
		var long := tip.distance_to(corner)
		var along := (corner - tip) / long
		var at := 0.0
		while at + 9.0 <= long:
			RenderingServer.canvas_item_add_line(canvas, tip + along * at, tip + along * (at + 9.0), colour, 2.2, true)
			at += 16.0

## A strip of washi tape over the top edge, ends notched.
func _tape(canvas: RID, centre: Vector2, degrees: float) -> void:
	var half := Vector2(40.0, 13.0)
	var shape := PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x - 4.0, -half.y * 0.5), Vector2(half.x, 0), Vector2(half.x - 4.0, half.y * 0.5), Vector2(half.x, half.y), Vector2(-half.x, half.y), Vector2(-half.x + 4.0, half.y * 0.5), Vector2(-half.x, 0), Vector2(-half.x + 4.0, -half.y * 0.5)])
	var placed := PackedVector2Array()
	for point in shape: placed.append(centre + point.rotated(deg_to_rad(degrees)))
	RenderingServer.canvas_item_add_polygon(canvas, placed, PackedColorArray([TAPE]))
	var ring := placed.duplicate()
	ring.append(placed[0])
	RenderingServer.canvas_item_add_polyline(canvas, ring, PackedColorArray([TAPE_EDGE]), 1.2, true)

## A wax seal in the game's mint with a leaf pressed in, the rim a little uneven.
func _seal(canvas: RID, centre: Vector2, radius: float) -> void:
	var rim := PackedVector2Array()
	for i in range(40):
		var angle := TAU * i / 40.0
		rim.append(centre + Vector2.from_angle(angle) * radius * (1.0 + 0.05 * sin(angle * 7.0) + 0.03 * sin(angle * 3.0 + 1.0)))
	var drop := PackedVector2Array()
	for point in rim: drop.append(point + Vector2(2, 4))
	RenderingServer.canvas_item_add_polygon(canvas, drop, PackedColorArray([Color(0.16, 0.09, 0.02, 0.25)]))
	RenderingServer.canvas_item_add_polygon(canvas, rim, PackedColorArray([SEAL]))
	var ring := rim.duplicate()
	ring.append(rim[0])
	RenderingServer.canvas_item_add_polyline(canvas, ring, PackedColorArray([SEAL_RING]), 2.0, true)
	var inner := PackedVector2Array()
	for i in range(33): inner.append(centre + Vector2.from_angle(TAU * i / 32.0) * radius * 0.72)
	RenderingServer.canvas_item_add_polyline(canvas, inner, PackedColorArray([Color(SEAL_RING, 0.8)]), 1.5, true)
	var leaf := PackedVector2Array([centre + Vector2(0, -radius * 0.45), centre + Vector2(radius * 0.32, 0), centre + Vector2(0, radius * 0.45), centre + Vector2(-radius * 0.32, 0)])
	RenderingServer.canvas_item_add_polygon(canvas, leaf, PackedColorArray([SEAL_LEAF]))
