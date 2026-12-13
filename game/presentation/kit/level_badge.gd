extends Control
## The player level's badge, and the one place it is drawn: a flat mint flower (six petals round a heart) with the level
## number in its middle; the top level is gold. Flat shapes, no outline, redrawn only when the level changes.
## `make(level, side)` builds one; set `level` to change it. Its pivot is its middle, so a bounce scales from there.
const ShopKit = preload("res://presentation/kit/shop_kit.gd")

const PETAL := Color("8fd6b0")
const HEART := Color("5fb88e")
const INK := Color("1f3d33")
const GOLD_PETAL := Color("f0cf6d")
const GOLD_HEART := Color("d9a93a")
const GOLD_INK := Color("4a3410")
const PETALS := 6
## The petal circles' radius and their distance from the middle, as a share of the badge's half width.
const PETAL_R := 0.4
const PETAL_AT := 0.58
const HEART_R := 0.56

var level := 1: set = set_level
var top := false

static func make(level_value: int, side: float, top_level: bool = false) -> Control:
	var badge: Control = load("res://presentation/kit/level_badge.gd").new()
	badge.name = "LevelBadge"
	badge.custom_minimum_size = Vector2(side, side)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.top = top_level
	badge.level = level_value
	return badge

func set_level(value: int) -> void:
	level = value
	accessibility_name = "Level %d" % value
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED: pivot_offset = size / 2.0

func _draw() -> void:
	var middle := size / 2.0
	var half := minf(size.x, size.y) / 2.0
	var petal := GOLD_PETAL if top else PETAL
	for index in PETALS:
		var angle := TAU * index / PETALS - PI / 2.0
		draw_circle(middle + Vector2.from_angle(angle) * half * PETAL_AT, half * PETAL_R, petal)
	draw_circle(middle, half * HEART_R, GOLD_HEART if top else HEART)
	var font := ShopKit.bold_font()
	var text := str(level)
	var font_size := int(half * (0.78 if text.length() < 2 else 0.64))
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(middle.x - width / 2.0, middle.y + font_size * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, GOLD_INK if top else INK)
