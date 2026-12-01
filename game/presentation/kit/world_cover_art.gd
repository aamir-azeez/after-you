extends Control
## The art behind a world's book cover, code-drawn so it fits any cover size.
## The two covers are a pair: the same dotted orbit line, one tilted ornament in
## each corner, a soft light from the upper right, and the world's own things
## laid in layers. Night (Space): a gradient sky, a banded planet with its ring
## passing behind and in front, a crescent, stars and a rocket on a dotted path.
## Paper (Flora and Fauna): a pressed-botanical page, ferns, leaves and little
## flowers in quiet tones with a snail and a butterfly. Both keep the left third
## and the top quiet so the title reads, and fade low behind the pictures.
const PAPER_TONES := [Color("c4cba6"), Color("b3bf98"), Color("d3c7a1"), Color("cdb8a4")]
const NIGHT_INK := Color("b0bee2")
const STAR := Color("e2e4f0")

var night := false

func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0: return
	if night: _draw_night()
	else: _draw_paper()

# --- Space ---

func _draw_night() -> void:
	var w := size.x
	var h := size.y
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# Sky: darker at the top, a faint glow rising behind the planet.
	var bands := 24
	for i in range(bands):
		var t := i / float(bands - 1)
		draw_rect(Rect2(0, h * i / bands, w, h / bands + 1.0), Color("0f1736").lerp(Color("1d2a5c"), t * t))
	for ring in range(5):
		draw_circle(Vector2(w * 0.8, h * 0.34), minf(w, h) * (0.5 - ring * 0.07), Color(0.42, 0.5, 0.86, 0.035))
	var unit := minf(w, h)
	# Stars, two sizes, never over the title's corner.
	for i in range(70):
		var at := Vector2(rng.randf_range(0.12, 0.99) * w, rng.randf_range(0.03, 0.97) * h)
		if at.x < w * 0.5 and at.y < h * 0.42: continue
		var big := i % 9 == 0
		draw_circle(at, rng.randf_range(1.6, 2.3) if big else rng.randf_range(0.8, 1.5), STAR if i % 3 != 0 else Color("8fa2d6"))
	for at: Vector2 in [Vector2(0.58, 0.46), Vector2(0.93, 0.62), Vector2(0.2, 0.7), Vector2(0.45, 0.8), Vector2(0.66, 0.13)]:
		_sparkle(Vector2(at.x * w, at.y * h), unit * 0.03)
	# The dotted orbit of the same kind the contents use for its leaders.
	_dotted_arc(Vector2(w * 0.8, h * 0.34), Vector2(unit * 0.5, unit * 0.2), deg_to_rad(-12.0), 0.62, 5.8, Color(NIGHT_INK, 0.45))
	# The planet, its ring behind and in front.
	var planet := Vector2(w * 0.8, h * 0.34)
	var radius := unit * 0.19
	_ring_half(planet, radius, true)
	draw_circle(planet, radius, Color("4a5da0"))
	for band: Array in [[-0.55, 0.16, Color("5b70b6")], [-0.12, 0.2, Color("3f5194")], [0.38, 0.18, Color("5668ac")]]:
		_band(planet, radius, float(band[0]), float(band[1]), band[2])
	_lit_edge(planet, radius)
	_ring_half(planet, radius, false)
	# A crescent moon by the title's far side.
	var moon := Vector2(w * 0.2, h * 0.64)
	var moon_r := unit * 0.045
	draw_circle(moon, moon_r, Color("f1e4c4"))
	draw_circle(moon + Vector2(moon_r * 0.5, -moon_r * 0.25), moon_r * 0.88, Color("182350"))
	# The rocket and the dotted path it flew.
	var rocket := Vector2(w * 0.62, h * 0.72)
	_rocket_path(rocket, unit)
	_rocket(rocket, unit * 0.0042, deg_to_rad(34.0))

func _band(center: Vector2, radius: float, y: float, thickness: float, color: Color) -> void:
	var half := radius * thickness
	var cy := center.y + y * radius
	var points: PackedVector2Array = []
	var steps := 18
	for i in range(steps + 1):
		var py := cy - half + 2.0 * half * i / steps
		var dy := (py - center.y) / radius
		if absf(dy) >= 0.995: continue
		var dx := sqrt(1.0 - dy * dy) * radius
		points.append(Vector2(center.x - dx, py))
	for i in range(steps, -1, -1):
		var py := cy - half + 2.0 * half * i / steps
		var dy := (py - center.y) / radius
		if absf(dy) >= 0.995: continue
		var dx := sqrt(1.0 - dy * dy) * radius
		points.append(Vector2(center.x + dx, py))
	if points.size() >= 3: draw_colored_polygon(points, color)

func _lit_edge(center: Vector2, radius: float) -> void:
	draw_arc(center, radius - 1.5, deg_to_rad(200.0), deg_to_rad(290.0), 24, Color(0.78, 0.84, 1.0, 0.55), 3.0, true)

func _ring_half(center: Vector2, radius: float, back: bool) -> void:
	var tilt := deg_to_rad(-12.0)
	var from := PI if back else 0.0
	var points: PackedVector2Array = []
	for step in range(41):
		var a := from + step / 40.0 * PI
		var p := Vector2(cos(a) * radius * 1.7, sin(a) * radius * 0.42).rotated(tilt) + center
		points.append(p)
	draw_polyline(points, Color("c9d2f0") if not back else Color("7f90c8"), maxf(3.0, radius * 0.07), true)
	var inner: PackedVector2Array = []
	for step in range(41):
		var a := from + step / 40.0 * PI
		inner.append(Vector2(cos(a) * radius * 1.46, sin(a) * radius * 0.36).rotated(tilt) + center)
	draw_polyline(inner, Color("a6b4e2") if not back else Color("5d6ea8"), maxf(1.5, radius * 0.03), true)

func _rocket_path(at: Vector2, unit: float) -> void:
	# A dotted curve from the lower left, ending at the flame.
	var from := Vector2(size.x * 0.3, size.y * 0.97)
	var to := at + Vector2(-unit * 0.085, unit * 0.11)
	var control := Vector2(from.x + (to.x - from.x) * 0.15, to.y + unit * 0.03)
	var path: PackedVector2Array = []
	for step in range(25):
		var t := step / 24.0
		path.append(from.lerp(control, t).lerp(control.lerp(to, t), t))
	_dots_along(path, 9.0, Color(NIGHT_INK, 0.5), 1.8)

func _rocket(at: Vector2, s: float, angle: float) -> void:
	draw_set_transform(at, angle, Vector2(s, s))
	# Flame, outer then inner.
	draw_colored_polygon(PackedVector2Array([Vector2(-7, 15), Vector2(0, 46), Vector2(7, 15)]), Color("f1a65f"))
	draw_colored_polygon(PackedVector2Array([Vector2(-4, 15), Vector2(0, 34), Vector2(4, 15)]), Color("f8d89a"))
	# Fins.
	draw_colored_polygon(PackedVector2Array([Vector2(-9, 2), Vector2(-24, 24), Vector2(-9, 17)]), Color("e8a8a0"))
	draw_colored_polygon(PackedVector2Array([Vector2(9, 2), Vector2(24, 24), Vector2(9, 17)]), Color("d98f88"))
	# Body, a lit half and a shaded half.
	var body := PackedVector2Array([Vector2(0, -38), Vector2(8, -26), Vector2(11, -8), Vector2(11, 17), Vector2(-11, 17), Vector2(-11, -8), Vector2(-8, -26)])
	draw_colored_polygon(body, Color("eceddb"))
	draw_colored_polygon(PackedVector2Array([Vector2(3, -37), Vector2(8, -26), Vector2(11, -8), Vector2(11, 17), Vector2(4, 17), Vector2(5, -8)]), Color("c9cbb0"))
	draw_colored_polygon(PackedVector2Array([Vector2(0, -38), Vector2(8, -26), Vector2(-8, -26)]), Color("e8a8a0"))
	draw_rect(Rect2(-11, 8, 22, 4), Color("e8a8a0"))
	# Round window with a ring.
	draw_circle(Vector2(0, -9), 6.8, Color("c9cbb0"))
	draw_circle(Vector2(0, -9), 5.4, Color("34508a"))
	draw_circle(Vector2(-1.2, -10.2), 2.2, Color("8fb3e4"))
	draw_set_transform(Vector2.ZERO)

# --- Flora and Fauna ---

func _draw_paper() -> void:
	var w := size.x
	var h := size.y
	var unit := minf(w, h)
	# Pressed leaves live on the right and along the foot, low in tone.
	_fern(Vector2(w * 1.02, h * 0.62), deg_to_rad(-118.0), unit * 0.62, 0.55, PAPER_TONES[0])
	_fern(Vector2(w * 0.96, h * 1.04), deg_to_rad(-100.0), unit * 0.44, -0.4, PAPER_TONES[1])
	_leaf(Vector2(w * 0.86, h * 0.1), deg_to_rad(125.0), unit * 0.2, unit * 0.06, PAPER_TONES[1])
	_leaf(Vector2(w * 0.93, h * 0.2), deg_to_rad(80.0), unit * 0.16, unit * 0.05, PAPER_TONES[0])
	_leaf(Vector2(w * 0.74, h * 0.06), deg_to_rad(150.0), unit * 0.14, unit * 0.045, PAPER_TONES[2])
	_dotted_arc(Vector2(w * 0.78, h * 0.3), Vector2(unit * 0.5, unit * 0.2), deg_to_rad(-12.0), 0.62, 5.8, Color(0.55, 0.6, 0.45, 0.5))
	_flower(Vector2(w * 0.8, h * 0.3), unit * 0.05, Color("e9b3a6"), Color("f1c48a"))
	_flower(Vector2(w * 0.9, h * 0.46), unit * 0.034, Color("f1d2a0"), Color("d9a06e"))
	_flower(Vector2(w * 0.64, h * 0.12), unit * 0.03, Color("e9b3a6"), Color("f1c48a"))
	_flower(Vector2(w * 0.3, h * 0.97), unit * 0.032, Color("e9b3a6"), Color("f1c48a"))
	_flower(Vector2(w * 0.55, h * 0.99), unit * 0.026, Color("f1d2a0"), Color("d9a06e"))
	# The foot: a low vine under the pictures.
	_vine(Vector2(w * 0.1, h * 0.98), Vector2(w * 0.7, h * 0.99), unit * 0.04)
	_snail(Vector2(w * 0.7, h * 0.6), unit * 0.0034)
	_butterfly(Vector2(w * 0.5, h * 0.43), unit * 0.0032, deg_to_rad(-18.0))

func _leaf(base: Vector2, angle: float, length: float, width: float, color: Color) -> void:
	var points: PackedVector2Array = []
	var steps := 12
	for i in range(steps + 1):
		var t := i / float(steps)
		var half := sin(t * PI) * width * (1.0 - 0.25 * t)
		points.append(base + Vector2(t * length, -half).rotated(angle))
	for i in range(steps, -1, -1):
		var t := i / float(steps)
		var half := sin(t * PI) * width * (1.0 - 0.25 * t)
		points.append(base + Vector2(t * length, half).rotated(angle))
	draw_colored_polygon(points, color)
	draw_line(base, base + Vector2(length * 0.92, 0).rotated(angle), color.darkened(0.12), maxf(1.0, width * 0.1), true)

func _fern(base: Vector2, angle: float, length: float, bend: float, color: Color) -> void:
	var spine: PackedVector2Array = []
	var steps := 18
	for i in range(steps + 1):
		var t := i / float(steps)
		var a := angle + bend * t * t
		var p := base if i == 0 else spine[i - 1] + Vector2(length / steps, 0).rotated(angle + bend * (t * t))
		spine.append(p)
		if i > 0 and i < steps - 1:
			var reach := length * 0.2 * sin(PI * (0.12 + 0.88 * (1.0 - t)))
			_leaf(p, a + 1.15, reach, reach * 0.3, color)
			_leaf(p, a - 1.15, reach, reach * 0.3, color)
	draw_polyline(spine, color.darkened(0.1), maxf(1.5, length * 0.012), true)

func _flower(at: Vector2, r: float, petal: Color, center: Color) -> void:
	for i in range(5):
		draw_circle(at + Vector2(r * 0.62, 0).rotated(i * TAU / 5.0 - 0.3), r * 0.46, petal)
	draw_circle(at, r * 0.36, center)

func _vine(from: Vector2, to: Vector2, amp: float) -> void:
	var points: PackedVector2Array = []
	for i in range(31):
		var t := i / 30.0
		points.append(from.lerp(to, t) + Vector2(0, sin(t * TAU * 1.5) * amp * 0.5))
	draw_polyline(points, PAPER_TONES[1], 2.0, true)
	for i in range(2, 30, 4):
		_leaf(points[i], (-1.0 if (i / 4) % 2 == 0 else 1.0) * 1.0 - 0.3, amp * 1.4, amp * 0.45, PAPER_TONES[0] if i % 8 < 4 else PAPER_TONES[2])

func _snail(at: Vector2, s: float) -> void:
	draw_set_transform(at, 0.0, Vector2(s, s))
	draw_colored_polygon(PackedVector2Array([Vector2(-26, 8), Vector2(-26, 0), Vector2(-20, -8), Vector2(-17, -2), Vector2(2, -2), Vector2(20, 4), Vector2(24, 8)]), Color("c9a898"))
	draw_line(Vector2(-22, -6), Vector2(-26, -16), Color("c9a898"), 2.0, true)
	draw_line(Vector2(-18, -6), Vector2(-17, -16), Color("c9a898"), 2.0, true)
	draw_circle(Vector2(0, -8), 15.0, Color("e0b9a6"))
	draw_arc(Vector2(0, -8), 9.0, 0.5, TAU - 1.0, 18, Color("b8917f"), 1.6, true)
	draw_arc(Vector2(0, -8), 4.0, 0.0, TAU - 1.5, 12, Color("b8917f"), 1.6, true)
	draw_set_transform(Vector2.ZERO)

func _butterfly(at: Vector2, s: float, angle: float) -> void:
	draw_set_transform(at, angle, Vector2(s, s))
	for side: float in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([Vector2(0, -2), Vector2(side * 22, -20), Vector2(side * 28, -6), Vector2(side * 4, 2)]), Color("e9b3a6"))
		draw_colored_polygon(PackedVector2Array([Vector2(0, 1), Vector2(side * 20, 4), Vector2(side * 14, 18), Vector2(side * 2, 6)]), Color("f1c48a"))
	draw_line(Vector2(0, -8), Vector2(0, 10), Color("8d7a62"), 2.5, true)
	draw_line(Vector2(0, -8), Vector2(-5, -15), Color("8d7a62"), 1.2, true)
	draw_line(Vector2(0, -8), Vector2(5, -15), Color("8d7a62"), 1.2, true)
	draw_set_transform(Vector2.ZERO)

# --- Shared ---

## The same dotted line as the contents' leaders, as an arc of an ellipse.
func _dotted_arc(center: Vector2, radii: Vector2, tilt: float, from_turn: float, gap: float, color: Color) -> void:
	var points: PackedVector2Array = []
	for step in range(121):
		var a := (from_turn + step / 120.0 * 0.8) * TAU
		points.append(Vector2(cos(a) * radii.x, sin(a) * radii.y).rotated(tilt) + center)
	_dots_along(points, gap, color, 1.6)

func _dots_along(points: PackedVector2Array, gap: float, color: Color, radius: float) -> void:
	var carried := 0.0
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var length := a.distance_to(b)
		var at := gap - carried
		while at <= length:
			draw_circle(a.lerp(b, at / length), radius, color)
			at += gap
		carried = length - (at - gap)

func _sparkle(at: Vector2, r: float) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.2, -r * 0.2), at + Vector2(r, 0), at + Vector2(r * 0.2, r * 0.2), at + Vector2(0, r), at + Vector2(-r * 0.2, r * 0.2), at + Vector2(-r, 0), at + Vector2(-r * 0.2, -r * 0.2)]), STAR)
