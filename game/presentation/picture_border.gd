extends Control
## The border a shared picture is framed in (presentation/picture_mode.gd). It
## grows the picture outward at the picture's own resolution, so nothing in the
## shot is ever covered. Built from the game's own pieces: the letter paper
## (presentation/letter/letter_paper.gd) and the pip's leaf.
const LetterPaper = preload("res://presentation/letter/letter_paper.gd")
const Look = preload("res://presentation/spirit_look.gd")
const SoftEdges = preload("res://presentation/kit/soft_edges.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const NAME_FONT = preload("res://assets/fonts/fredoka.ttf")

## Margins for a picture 1080 high; they scale with it.
const SIDE := 44.0
const FOOT := 80.0
const NAME_SIZE := 34
const DARK := Color("12302f")
const INK := Color("6d5a41")
const LEAF := Color("72a468")
const LEAF_LIGHT := Color("9cc588")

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

func setup(texture: Texture2D) -> void:
	picture = texture
	size = Vector2(framed_size(Vector2i(texture.get_size())))

func _draw() -> void:
	var u := unit(Vector2i(picture.get_size()))
	var inner := Rect2(picture_rect(Vector2i(picture.get_size())))
	var outer := Rect2(Vector2.ZERO, size)
	draw_rect(outer, DARK)
	draw_style_box(LetterPaper.make(), outer.grow(-6.0 * u))
	draw_texture_rect(picture, inner, false)
	# The lip round the picture, wholly outside it.
	SoftEdges.outline(self, inner.grow(4.0 * u), LetterPaper.RIM, 4.0 * u)
	var foot := (inner.end.y + size.y) * 0.5
	var font_size := roundi(NAME_SIZE * u)
	var text := PlayerCopy.PICTURE_NAME
	var wide := NAME_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(NAME_FONT, Vector2((size.x - wide) * 0.5, foot + font_size * 0.34), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)
	for side: float in [-1.0, 1.0]: _sprig(Vector2(size.x * 0.5 + side * (wide * 0.5 + 22.0 * u), foot + 4.0 * u), side, u)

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
