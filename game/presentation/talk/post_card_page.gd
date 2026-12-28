extends Control
## One page of the post office's card (post_card.gd): cream card with a printed frame, a round mark in the corner and ruled lines.
const Cast = preload("res://presentation/talk/talk_cast.gd")
const InkCircle = preload("res://presentation/kit/ink_circle.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PenFont = preload("res://presentation/letter/pen_font.gd")
## Clear of Skip and Pause above it, and of "Tap to continue" under it.
const AT := Vector2(120, 88)
const AREA := Vector2(1360, 560)
const PRINT_SIZE := 96
const PEN_SIZE := 78
const LINE := 112.0
const PEN_INK := Color("343a38")

var text := ""
var _heading := Cast.heading()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = AT
	size = AREA
	pivot_offset = AREA * Vector2(0.1, 0.5)

func _draw() -> void:
	draw_style_box(_paper(Color(0.16, 0.1, 0.05, 0.22)), Rect2(Vector2(5, 9), AREA))
	draw_style_box(_paper(UiTokens.CREAM), Rect2(Vector2.ZERO, AREA))
	var frame := _paper(Color.TRANSPARENT)
	frame.border_color = InkCircle.INK
	frame.set_border_width_all(5)
	draw_style_box(frame, Rect2(Vector2(26, 26), AREA - Vector2(52, 52)))
	# The round mark, a little heavier on one side.
	var mark := Vector2(AREA.x - 118, 112)
	draw_arc(mark, 48, 0.0, TAU, 48, Color(InkCircle.INK, 0.85), 9, true)
	draw_arc(mark, 48, 0.5, 2.9, 24, InkCircle.INK, 14, true)
	var lines := text.split("\n")
	var printed := text == text.to_upper()
	var font: Font = _heading if printed else PenFont.for_text(text.replace("\n", " "))
	var most := AREA.x - 200.0
	var letters := PRINT_SIZE if printed else PEN_SIZE
	for line: String in lines:
		var wide := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
		if wide > most: letters = int(letters * most / wide)
	var top := AREA.y * 0.5 - LINE * (lines.size() - 1) * 0.5 + letters * 0.34
	for index in lines.size():
		var y := top + LINE * index
		if not printed: draw_line(Vector2(100, y + 18), Vector2(AREA.x - 100, y + 18), Color(InkCircle.INK, 0.35), 3)
		draw_string(font, Vector2(100, y), lines[index], HORIZONTAL_ALIGNMENT_CENTER, AREA.x - 200, letters, InkCircle.INK if printed else PEN_INK)

func _paper(color: Color) -> StyleBoxFlat:
	var made := StyleBoxFlat.new()
	made.bg_color = color
	made.set_corner_radius_all(18)
	return made
