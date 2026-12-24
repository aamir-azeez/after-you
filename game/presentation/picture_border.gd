extends Control
## The border a shared picture is framed in (presentation/picture_mode.gd). It
## grows the picture outward at the picture's own resolution, so nothing in the
## shot is ever covered. Built from the game's own pieces: the letter paper
## (presentation/letter/letter_paper.gd), wood and the pip's leaf.
const LetterPaper = preload("res://presentation/letter/letter_paper.gd")
const Look = preload("res://presentation/spirit_look.gd")
const SoftEdges = preload("res://presentation/kit/soft_edges.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const NAME_FONT = preload("res://assets/fonts/fredoka.ttf")

const PAPER := &"paper"
const WOOD := &"wood"
const VINE := &"vine"
const NIGHT := &"night"
const STYLES: Array[StringName] = [PAPER, WOOD, VINE, NIGHT]

## Margins for a picture 1080 high; they scale with it.
const SIDE := 44.0
const FOOT := 80.0
const NAME_SIZE := 34
const DARK := Color("12302f")
const INK := Color("6d5a41")
const PLANK := Color("a17d60")
const PLANK_LIGHT := Color("c4a47f")
const PLANK_DARK := Color("7c5d45")
const LEAF := Color("72a468")
const LEAF_LIGHT := Color("9cc588")

var style: StringName = PAPER
var picture: Texture2D

static func unit(picture_size: Vector2i) -> float:
	return picture_size.y / 1080.0

## Where the picture sits in the framed one.
static func picture_rect(picture_size: Vector2i) -> Rect2i:
	var side := roundi(SIDE * unit(picture_size))
	return Rect2i(Vector2i(side, side), picture_size)

static func framed_size(picture_size: Vector2i) -> Vector2i:
	var inner := picture_rect(picture_size)
	return Vector2i(inner.end.x + inner.position.x, inner.end.y + roundi(FOOT * unit(picture_size)))

func setup(texture: Texture2D, look: StringName) -> void:
	picture = texture
	style = look
	size = Vector2(framed_size(Vector2i(texture.get_size())))

func _draw() -> void:
	var u := unit(Vector2i(picture.get_size()))
	var inner := Rect2(picture_rect(Vector2i(picture.get_size())))
	var outer := Rect2(Vector2.ZERO, size)
	var name_color := UiTokens.CREAM
	match style:
		PAPER:
			draw_rect(outer, DARK)
			draw_style_box(LetterPaper.make(), outer.grow(-6.0 * u))
			name_color = INK
		WOOD:
			_planks(outer, inner, u)
		VINE:
			draw_rect(outer, DARK)
		NIGHT:
			draw_rect(outer, DARK)
			_stars(outer, inner, u)
	draw_texture_rect(picture, inner, false)
	# The lip round the picture, wholly outside it.
	var lip := {PAPER: LetterPaper.RIM, WOOD: UiTokens.CREAM, VINE: UiTokens.CREAM, NIGHT: UiTokens.CREAM}[style] as Color
	SoftEdges.outline(self, inner.grow(4.0 * u), lip, 4.0 * u)
	var foot := (inner.end.y + size.y) * 0.5
	var font_size := roundi(NAME_SIZE * u)
	var text := PlayerCopy.PICTURE_NAME
	var wide := NAME_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(NAME_FONT, Vector2((size.x - wide) * 0.5, foot + font_size * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, name_color)
	match style:
		PAPER:
			for side: float in [-1.0, 1.0]: _sprig(Vector2(size.x * 0.5 + side * (wide * 0.5 + 22.0 * u), foot + 4.0 * u), side, u)
		VINE:
			_vine(inner, u)
		NIGHT:
			_sprig(Vector2(size.x * 0.5 + wide * 0.5 + 18.0 * u, foot + 4.0 * u), 1.0, u)

## The pip's own leaf, stalk at `at`, pointing along `angle` (0 is up).
func _leaf(at: Vector2, angle: float, length: float, color: Color) -> void:
	var points := PackedVector2Array()
	var steps := 12
	for step: int in range(steps + 1):
		var t := float(step) / steps
		points.append(at + Vector2(Look.leaf_half_width(t) * Look.LEAF_WIDTH / Look.LEAF_LENGTH * 0.5, -t).rotated(angle) * length)
	for step: int in range(steps - 1, 0, -1):
		var t := float(step) / steps
		points.append(at + Vector2(-Look.leaf_half_width(t) * Look.LEAF_WIDTH / Look.LEAF_LENGTH * 0.5, -t).rotated(angle) * length)
	draw_colored_polygon(points, color)
	points.append(points[0])
	draw_polyline(points, color, 1.0, true)

func _sprig(at: Vector2, side: float, u: float) -> void:
	var tip := at + Vector2(side * 46.0, -6.0) * u
	draw_line(at, tip, LEAF, 3.0 * u, true)
	_leaf(at.lerp(tip, 0.3), side * 0.5, 24.0 * u, LEAF)
	_leaf(at.lerp(tip, 0.55), side * 2.4, 22.0 * u, LEAF_LIGHT)
	_leaf(tip, side * 1.4, 26.0 * u, LEAF)

## Four mitred planks with their grain.
func _planks(outer: Rect2, inner: Rect2, u: float) -> void:
	var o := [outer.position, Vector2(outer.end.x, 0), outer.end, Vector2(0, outer.end.y)]
	var i := [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for side: int in range(4):
		var next := (side + 1) % 4
		var shade: Color = [PLANK_LIGHT, PLANK, PLANK_DARK, PLANK][side]
		draw_colored_polygon(PackedVector2Array([o[side], o[next], i[next], i[side]]), shade)
		for line: int in range(14):
			var across := rng.randf_range(0.12, 0.88)
			var from := rng.randf_range(0.04, 0.6)
			var to := from + rng.randf_range(0.12, 0.34)
			var a: Vector2 = (o[side] as Vector2).lerp(i[side], across)
			var b: Vector2 = (o[next] as Vector2).lerp(i[next], across)
			draw_line(a.lerp(b, from), a.lerp(b, to), Color(PLANK_DARK.darkened(0.25), 0.35), 2.5 * u, true)
		draw_line(o[side], i[side], PLANK_DARK.darkened(0.35), 3.0 * u, true)

## A vine climbing two opposite corners, kept to the margin.
func _vine(inner: Rect2, u: float) -> void:
	var half := SIDE * u * 0.5
	for turn: float in [1.0, -1.0]:
		var corner := Vector2(half, size.y - FOOT * u * 0.5) if turn > 0.0 else Vector2(size.x - half, half)
		for run: Vector2 in [Vector2(turn * size.x * 0.34, 0), Vector2(0, -turn * size.y * 0.55)]:
			var across := Vector2(-run.y, run.x).normalized()
			var points := PackedVector2Array()
			for step: int in range(33):
				var t := step / 32.0
				points.append(corner + run * t + across * sin(t * TAU * 2.5) * 6.0 * u * (1.0 - t * 0.5))
			draw_polyline(points, LEAF, 5.0 * u, true)
			for step: int in range(3, 33, 4):
				var flip := 1.0 if (step / 4) % 2 == 0 else -1.0
				# Lying close along the vine, so no tip reaches the picture.
				_leaf(points[step], run.angle() + PI * 0.5 + flip * 1.2, (40.0 - step * 0.4) * u, LEAF if flip > 0.0 else LEAF_LIGHT)

func _stars(outer: Rect2, inner: Rect2, u: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for _i: int in range(420):
		var at := Vector2(rng.randf() * outer.size.x, rng.randf() * outer.size.y)
		if inner.grow(10.0 * u).has_point(at): continue
		draw_circle(at, rng.randf_range(1.2, 3.0) * u, Color(UiTokens.CREAM, rng.randf_range(0.25, 0.8)), true, -1.0, true)
