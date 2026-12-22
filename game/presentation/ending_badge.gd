extends Control
## A turn ending's round badge (turn_endings.gd): the spirit's head drawn flat
## with the ending's expression (empty_state_art.gd, the game's own face
## shapes) and the picture of what ended the turn (PICTURES): bubbles, a pit, a falling,
## floating or thrown item, a clock, a padlock, a ring arrow. Drawn once; nothing moves, so Reduce motion needs nothing.
##   var badge := EndingBadge.new(); badge.setup(ending, 118.0)
const UiTokens = preload("res://presentation/ui_tokens.gd")
const Art = preload("res://presentation/empty_state_art.gd")
const RIM := Color("2a6d70")
const POOL := Color("3f8f92")
const WATER := Color("5fb3b3")
const LINE := Color("a8e0da")
const BUBBLE := UiTokens.CREAM
## One picture per way a turn ends (turn_endings.gd KINDS "picture"): where the head sits (in radii from the disc's centre, `half` its half width),
## where it looks, the water line's height when there is water, and the `_draw_<draw>` that adds the cause.
const PICTURES := {
	"bubbles": {"draw": "bubbles", "water": 0.30},
	"dropped": {"draw": "dropped", "head": Vector2(-0.2, -0.05), "half": 0.46, "look": Vector2(1.0, 1.0)},
	"thrown": {"draw": "thrown", "head": Vector2(-0.2, 0.02), "half": 0.46, "look": Vector2(1.0, -0.6)},
	"clock": {"draw": "clock", "head": Vector2(-0.2, -0.05), "half": 0.46},
	"slip_lock": {"draw": "slip_lock", "head": Vector2(-0.2, -0.05), "half": 0.46},
	"again": {"draw": "again", "head": Vector2(0.0, 0.0), "half": 0.42},
	"fell_pit": {"draw": "fell_pit", "head": Vector2(0.0, 0.2), "half": 0.4, "look": Vector2(0.0, -1.0)},
	"float_dock": {"draw": "float_dock", "head": Vector2(-0.46, -0.06), "half": 0.4, "look": Vector2(1.0, 0.4), "water": 0.3},
}

var _ending: Dictionary = {}

func setup(ending: Dictionary, diameter: float) -> void:
	_ending = ending
	custom_minimum_size = Vector2(diameter, diameter)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()

func _draw() -> void:
	var radius := minf(size.x, size.y) * 0.5
	var center := size * 0.5
	draw_circle(center, radius, RIM)
	draw_circle(center, radius * 0.93, POOL)
	var picture: Dictionary = PICTURES.get(str(_ending.get("picture", "")), PICTURES.bubbles)
	var head: Vector2 = picture.get("head", Vector2(0.0, 0.08))
	var half: float = picture.get("half", 0.62)
	var scale := radius * half / (Art.Look.HEAD_HALF.x * Art.UNIT)
	# Drawn as a face alone, the head is centred on the transform's origin.
	var at := Transform2D(0.0, Vector2(scale, scale), 0.0, center + head * radius)
	var options := {"color": str(_ending.get("color", "peach")), "eyes": str(_ending.get("badge", "dot")), "look": picture.get("look", Vector2.ZERO), "tilt": picture.get("tilt", 0.0)}
	# Fainter copies of the head trailing behind it, drawn first.
	for echo: Array in picture.get("echoes", []):
		Art.spirit(self, Transform2D(0.0, Vector2(scale, scale), 0.0, center + (head + echo[0] as Vector2) * radius), options.merged({"alpha": echo[1]}), true)
	Art.spirit(self, at, options, true)
	var level := center.y + radius * float(picture.get("water", 1.0))
	if picture.has("water"):
		draw_colored_polygon(_water(center, radius * 0.93, level), Color(WATER, 0.82))
		draw_polyline(_wave(center, radius * 0.93, level), LINE, maxf(2.0, radius * 0.05), true)
	call("_draw_" + str(picture.get("draw", "bubbles")), center, radius, level)

## Rings of air rising from a drowned spirit.
func _draw_bubbles(center: Vector2, radius: float, _level: float) -> void:
	for spec: Array in [[0.55, -0.62, 0.07], [0.68, -0.40, 0.05], [0.40, -0.80, 0.04]]:
		draw_arc(center + Vector2(float(spec[0]), float(spec[1])) * radius, float(spec[2]) * radius, 0.0, TAU, 16, Color(BUBBLE, 0.9), maxf(1.5, radius * 0.025), true)

## The thing a spirit lost: a small gold pack with a lid, a strap and a handle, in the badge's own flat colours.
func _item(center: Vector2, radius: float, grow: float, tilt: float) -> void:
	var at := Transform2D(tilt, Vector2(radius, radius) * grow, 0.0, center)
	var edge := maxf(1.5, radius * 0.03)
	var body := Art.round_rect(Rect2(-0.5, -0.36, 1.0, 0.86), 0.2)
	var lid := Art.round_rect(Rect2(-0.58, -0.5, 1.16, 0.34), 0.14)
	Art.stroke(self, at, PackedVector2Array([Vector2(-0.22, -0.5), Vector2(-0.2, -0.78), Vector2(0.2, -0.78), Vector2(0.22, -0.5)]), Art.INK, 0.14)
	Art.edged(self, at, body, edge, Art.INK)
	Art.edged(self, at, lid, edge, Art.INK)
	Art.fill(self, at, body, Art.GOLD)
	Art.fill(self, at, lid, Art.GOLD.darkened(0.18))
	Art.fill(self, at, Art.round_rect(Rect2(-0.1, -0.16, 0.2, 0.5), 0.08), Art.PAPER)

## An item dropped: it falls away below the spirit's hand, with speed lines above it.
func _draw_dropped(center: Vector2, radius: float, _level: float) -> void:
	for x: float in [0.4, 0.58, 0.76]:
		draw_line(center + Vector2(x, -0.12 - 0.1 * float(x == 0.58)) * radius, center + Vector2(x, 0.1 - 0.1 * float(x == 0.58)) * radius, LINE, maxf(2.0, radius * 0.04), true)
	_item(center + Vector2(0.5, 0.4) * radius, radius, 0.27, 0.35)

## An item thrown: a dotted arc from the spirit up and away, the item at its end.
func _draw_thrown(center: Vector2, radius: float, _level: float) -> void:
	var from := center + Vector2(-0.02, -0.34) * radius
	var control := center + Vector2(0.28, -0.86) * radius
	var to := center + Vector2(0.56, 0.1) * radius
	for step in range(1, 6):
		var t := float(step) / 6.0
		var dot := from.lerp(control, t).lerp(control.lerp(to, t), t)
		draw_circle(dot, radius * 0.035, Color(LINE, 0.9), true, -1.0, true)
	_item(to + Vector2(-0.04, 0.06) * radius, radius, 0.27, 0.7)

## A turn's clock run out: a round clock beside the sad spirit.
func _draw_clock(center: Vector2, radius: float, _level: float) -> void:
	var at := Transform2D(0.0, Vector2(radius, radius) * 0.27, 0.0, center + Vector2(0.5, 0.4) * radius)
	Art.edged(self, at, Art.ellipse(Vector2.ZERO, Vector2(1, 1)), maxf(1.5, radius * 0.03), Art.INK)
	Art.fill(self, at, Art.ellipse(Vector2.ZERO, Vector2(1, 1)), Art.PAPER)
	Art.stroke(self, at, PackedVector2Array([Vector2(0, 0.1), Vector2(0, -0.62)]), Art.INK, 0.16)
	Art.stroke(self, at, PackedVector2Array([Vector2(0, 0.0), Vector2(0.44, 0.22)]), Art.INK, 0.16)

## The wavy water line across the disc at `level`.
func _wave(center: Vector2, radius: float, level: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var half := sqrt(maxf(radius * radius - pow(level - center.y, 2.0), 0.0))
	for index in range(25):
		var x := lerpf(center.x - half, center.x + half, float(index) / 24.0)
		points.append(Vector2(x, level + sin(float(index) / 24.0 * TAU * 2.0) * radius * 0.035))
	return points

## The water below the wave: the wave left to right, then the disc's lower
## arc from its right end round the bottom back to the left.
func _water(center: Vector2, radius: float, level: float) -> PackedVector2Array:
	var points := _wave(center, radius, level)
	var start := asin(clampf((level - center.y) / radius, -1.0, 1.0))
	for index in range(1, 24):
		var angle := lerpf(start, PI - start, float(index) / 24.0)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return points

## A ring arrow curling round the spirit: a stage started over (Hard).
func _draw_again(center: Vector2, radius: float, _level: float) -> void:
	var start := deg_to_rad(-35.0)
	var end := deg_to_rad(-320.0)
	var points := PackedVector2Array()
	for step in range(33):
		points.append(center + Vector2.from_angle(lerpf(start, end, float(step) / 32.0)) * radius * 0.68)
	draw_polyline(points, LINE, maxf(3.0, radius * 0.09), true)
	var tip := points[points.size() - 1]
	var along := (tip - points[points.size() - 2]).normalized()
	var side := along.orthogonal()
	draw_colored_polygon(PackedVector2Array([tip + along * radius * 0.24, tip + side * radius * 0.17, tip - side * radius * 0.17]), LINE)

## The disc, for cutting shapes that run past the rim.
func _disc() -> PackedVector2Array:
	return Art.ellipse(Vector2.ZERO, Vector2(0.93, 0.93))

func _rect(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])

## One shape cut to the disc: ink edge, then its colour.
func _solid(center: Vector2, radius: float, points: PackedVector2Array, color: Color, edged := true) -> void:
	var at := Transform2D(0.0, Vector2(radius, radius), 0.0, center)
	for part: PackedVector2Array in Geometry2D.intersect_polygons(points, _disc()):
		if edged: Art.edged(self, at, part, maxf(1.5, radius * 0.03), Art.INK)
		Art.fill(self, at, part, color)

## Earth with a grass top, cut to the disc.
func _ground(center: Vector2, radius: float, x: float, y: float, w: float, h: float) -> void:
	_solid(center, radius, _rect(x, y, w, h), Art.CLIFF)
	_solid(center, radius, _rect(x, y, w, 0.09), Art.GRASS, false)

## The rim drawn over whatever ran past it.
func _rim(center: Vector2, radius: float) -> void:
	draw_arc(center, radius * 0.97, 0.0, TAU, 64, RIM, radius * 0.08, true)

## A gold padlock beside the spirit: the turn is locked out, not kept.
func _draw_slip_lock(center: Vector2, radius: float, _level: float) -> void:
	var at := Transform2D(0.0, Vector2(radius, radius) * 0.3, 0.0, center + Vector2(0.5, 0.42) * radius)
	var edge := maxf(1.5, radius * 0.03)
	var shackle := PackedVector2Array([Vector2(-0.34, -0.3)])
	for step in range(13):
		shackle.append(Vector2(0.0, -0.62) + Vector2.from_angle(PI + float(step) / 12.0 * PI) * Vector2(0.34, 0.3))
	shackle.append(Vector2(0.34, -0.3))
	Art.stroke(self, at, shackle, Art.INK, 0.3)
	Art.stroke(self, at, shackle, Art.PAPER.darkened(0.12), 0.14)
	var body := Art.round_rect(Rect2(-0.62, -0.3, 1.24, 1.0), 0.2)
	Art.edged(self, at, body, edge, Art.INK)
	Art.fill(self, at, body, Art.GOLD)
	Art.fill(self, at, Art.ellipse(Vector2(0.0, 0.14), Vector2(0.1, 0.1)), Art.INK)
	Art.fill(self, at, Art.round_rect(Rect2(-0.04, 0.14, 0.08, 0.28), 0.03), Art.INK)

## A pit in the ground, the spirit down in it.
func _draw_fell_pit(center: Vector2, radius: float, _level: float) -> void:
	_solid(center, radius, _rect(-0.5, 0.25, 1.0, 1.0), Color(RIM, 0.9), false)
	_ground(center, radius, -1.0, 0.25, 0.5, 1.0)
	_ground(center, radius, 0.5, 0.25, 0.5, 1.0)
	_rim(center, radius)

## A dock with the item drifting off the end.
func _draw_float_dock(center: Vector2, radius: float, level: float) -> void:
	_item(Vector2(center.x + radius * 0.5, level - radius * 0.07), radius, 0.27, -0.2)
	draw_polygon_water_over(center, radius, level, 0.2, 0.8)
	for x: float in [-0.9, -0.2]:
		_solid(center, radius, Art.round_rect(Rect2(x - 0.05, 0.3, 0.1, 0.55), 0.03), Art.SAND.darkened(0.2))
	_solid(center, radius, Art.round_rect(Rect2(-1.0, 0.22, 0.9, 0.13), 0.03), Art.SAND)
	_rim(center, radius)

## Water drawn again over the foot of an item so it sits in the water, not on it (the same colour the translucent water shows).
func draw_polygon_water_over(center: Vector2, radius: float, level: float, from_x: float, to_x: float) -> void:
	var y := (level - center.y) / radius
	_solid(center, radius, _rect(from_x, y, to_x - from_x, 0.3), POOL.lerp(WATER, 0.82), false)
	draw_polyline(_wave(center, radius * 0.93, level), LINE, maxf(2.0, radius * 0.05), true)
