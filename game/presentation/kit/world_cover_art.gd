extends Control
## The art behind a world's book cover, code-drawn so it fits any cover size.
## Earth is a botanical sticker sheet: every picture (fern, leaves, flowers,
## snail, butterfly, two pips) is a hand-wobbled shape in several tones with a
## cream die-cut border and a soft lift, laid out as one composition. Space is
## a night cover: a blotchy ringed planet, a moon, a rocket with a pip at its
## window and a constellation. Both keep the title's corner quiet.
## PAPER_VARIANT and NIGHT_VARIANT (1 to 3) pick the layout.
const PAPER_VARIANT := 1
const NIGHT_VARIANT := 2

const SAGE := [Color("c4cba6"), Color("b3bf98"), Color("9fb283"), Color("86a06f"), Color("d3c7a1")]
const BORDER := Color("fbf8ea")
const LIFT := Color(0.3, 0.34, 0.2, 0.16)
const PEACH := Color("f4c38d")
const MINT := Color("91d6c6")
const NIGHT_INK := Color("b0bee2")
const STAR := Color("e2e4f0")

var night := false
var _glow: GradientTexture2D

func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0: return
	if night: _draw_night()
	else: _draw_paper()

# --- Shape tools. A part is [points, color, width]: width 0 is a filled shape, more is a line. ---

static func _h(i: int, seed_: float) -> float:
	return fposmod(sin(i * 12.9898 + seed_ * 78.233) * 43758.5453, 1.0) - 0.5

## Catmull-Rom through the points, so edges curve like a cut by hand.
static func _smooth(pts: PackedVector2Array, closed: bool = true, sub: int = 4) -> PackedVector2Array:
	var n := pts.size()
	var out := PackedVector2Array()
	var count := n if closed else n - 1
	for i in range(count):
		var p0 := pts[(i - 1 + n) % n] if (closed or i > 0) else pts[i]
		var p1 := pts[i]
		var p2 := pts[(i + 1) % n]
		var p3 := pts[(i + 2) % n] if (closed or i + 2 < n) else p2
		for s in range(sub):
			var t := s / float(sub)
			out.append(0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	if not closed: out.append(pts[n - 1])
	return out

static func _wobble(pts: PackedVector2Array, amount: float, seed_: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(pts.size()):
		out.append(pts[i] + Vector2(_h(i, seed_), _h(i, seed_ + 3.7)) * amount)
	return out

static func _blob(c: Vector2, rx: float, ry: float, rot: float = 0.0, n: int = 14, wob: float = 0.05, seed_: float = 1.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(n):
		var a := TAU * i / n
		var k := 1.0 + _h(i, seed_) * wob * 2.0
		pts.append(c + Vector2(cos(a) * rx * k, sin(a) * ry * k).rotated(rot))
	return _smooth(pts, true, 3)

## A leaf along +x with a bent midrib: the shape, its lower half for shade, and the rib.
static func _leaf(length: float, width: float, bend: float, tone: Color, seed_: float = 1.0) -> Array:
	var top := PackedVector2Array()
	var low := PackedVector2Array()
	var rib := PackedVector2Array()
	var steps := 9
	for i in range(steps + 1):
		var t := i / float(steps)
		var cy := bend * length * t * t
		var half := sin(pow(t, 0.75) * PI) * width * (1.0 - 0.2 * t)
		if i > 0 and i < steps: half *= 1.0 + _h(i, seed_) * 0.14
		top.append(Vector2(t * length, cy - half))
		low.append(Vector2(t * length, cy + half))
		rib.append(Vector2(t * length * 0.97, cy))
	var outline := PackedVector2Array(top)
	for i in range(steps, -1, -1): outline.append(low[i])
	var shade := PackedVector2Array(rib)
	for i in range(steps, -1, -1): shade.append(low[i])
	return [[outline, tone, 0.0], [shade, tone.darkened(0.07), 0.0], [rib, tone.darkened(0.2), maxf(1.0, width * 0.09)]]

static func _moved(parts: Array, at: Vector2, rot: float = 0.0, sc: float = 1.0) -> Array:
	var out: Array = []
	for part: Array in parts:
		var pts := PackedVector2Array()
		for p: Vector2 in part[0]: pts.append(at + (p * sc).rotated(rot))
		out.append([pts, part[1], float(part[2]) * sc])
	return out

static func _fern(length: float, bend: float, tones: Array, seed_: float = 1.0) -> Array:
	var parts: Array = []
	var spine := PackedVector2Array()
	var steps := 20
	var at := Vector2.ZERO
	var dirs: Array = []
	for i in range(steps + 1):
		var t := i / float(steps)
		var dir := bend * t * t
		dirs.append(dir)
		spine.append(at)
		at += Vector2(length / steps, 0).rotated(dir)
	for i in range(2, steps):
		var t := i / float(steps)
		var reach := length * 0.27 * pow(1.0 - t, 0.8) * minf(1.0, 0.45 + t * 3.0)
		for side: float in [-1.0, 1.0]:
			var tone: Color = tones[(i + (0 if side < 0.0 else 1)) % tones.size()]
			var ang: float = float(dirs[i]) + side * (1.2 - 0.35 * t + _h(i, seed_ + side) * 0.25)
			var r: float = reach * (0.92 + _h(i + 40, seed_ + side) * 0.3)
			parts.append_array(_moved(_leaf(r, r * 0.26, side * 0.08, tone, seed_ + i), spine[i], ang))
	parts.append_array(_moved(_leaf(length * 0.12, length * 0.035, 0.0, tones[0], seed_), spine[steps - 1], float(dirs[steps])))
	parts.append([spine, (tones[tones.size() - 1] as Color).darkened(0.12), maxf(2.0, length * 0.018)])
	return parts

static func _flower(r: float, petal: Color, heart: Color, count: int = 5, seed_: float = 1.0) -> Array:
	var parts: Array = []
	for i in range(count):
		var a := TAU * i / count + _h(i, seed_) * 0.3
		var c := Vector2(r * 0.5, 0).rotated(a)
		parts.append([_blob(c, r * 0.5, r * 0.34, a, 10, 0.05, seed_ + i), petal.lerp(Color.WHITE, 0.08 * (i % 2)), 0.0])
		parts.append([PackedVector2Array([Vector2(r * 0.18, 0).rotated(a), Vector2(r * 0.7, 0).rotated(a)]), petal.darkened(0.12), maxf(1.0, r * 0.05)])
	parts.append([_blob(Vector2.ZERO, r * 0.3, r * 0.3, 0.0, 10, 0.06, seed_), heart, 0.0])
	for i in range(3):
		parts.append([_blob(Vector2(r * 0.1, 0).rotated(i * 2.1 + seed_), r * 0.05, r * 0.05, 0.0, 6, 0.0), heart.darkened(0.28), 0.0])
	return parts

## A stem with a leaf on it, from the flower's centre at the origin growing down (+y).
static func _stem(length: float, sway: float, leaf_at: float, tone: Color, seed_: float = 1.0) -> Array:
	var spine := PackedVector2Array([Vector2.ZERO, Vector2(sway * 0.5, length * 0.4), Vector2(sway, length * 0.75), Vector2(sway * 0.6, length)])
	var line := _smooth(spine, false, 5)
	var parts: Array = [[line, (SAGE[3] as Color).lerp(tone, 0.3), maxf(2.0, length * 0.03)]]
	var base: Vector2 = line[int(line.size() * leaf_at)]
	parts.append_array(_moved(_leaf(length * 0.42, length * 0.09, -0.15, tone, seed_), base, deg_to_rad(-35.0) if sway >= 0.0 else deg_to_rad(215.0)))
	return parts

static func _snail() -> Array:
	var body_c := PackedVector2Array([Vector2(-54, 3), Vector2(-42, 11), Vector2(-10, 14), Vector2(26, 13), Vector2(46, 10), Vector2(55, 0), Vector2(54, -14), Vector2(46, -27), Vector2(39, -30), Vector2(35, -19), Vector2(26, -9), Vector2(-4, -7), Vector2(-34, -5), Vector2(-50, -2)])
	var skin := Color("d4ac9a")
	var parts: Array = [[_smooth(_wobble(body_c, 1.5, 2.0), true, 4), skin, 0.0]]
	for stalk: Array in [[Vector2(42, -27), Vector2(48, -46)], [Vector2(36, -24), Vector2(34, -44)]]:
		parts.append([PackedVector2Array([stalk[0], stalk[1]]), skin, 3.0])
		parts.append([_blob(stalk[1], 3.2, 3.2, 0.0, 8, 0.0), skin.darkened(0.1), 0.0])
	parts.append([_blob(Vector2(47, -19), 1.5, 1.5, 0.0, 6, 0.0), Color("6b5448"), 0.0])
	var shell := Color("e6bfae")
	parts.append([_blob(Vector2(-8, -27), 29, 27, 0.3, 16, 0.04, 5.0), shell, 0.0])
	parts.append([_blob(Vector2(-3, -22), 21, 19, 0.3, 14, 0.03, 6.0), shell.lightened(0.07), 0.0])
	var spiral := PackedVector2Array()
	for i in range(34):
		var a := i * 0.34
		spiral.append(Vector2(-8, -27) + Vector2(cos(a), sin(a)) * (2.0 + i * 0.7))
	parts.append([spiral, Color("b8917f"), 3.4])
	return parts

static func _butterfly(spread: float = 1.0) -> Array:
	var parts: Array = []
	var pink := Color("e9b3a6")
	var gold := Color("f1c48a")
	for side: float in [-1.0, 1.0]:
		var k := spread if side > 0.0 else 1.0
		var fore := PackedVector2Array([Vector2(0, -9), Vector2(side * 9 * k, -27), Vector2(side * 28 * k, -38), Vector2(side * 40 * k, -27), Vector2(side * 34 * k, -10), Vector2(side * 14 * k, -3)])
		var hind := PackedVector2Array([Vector2(0, -2), Vector2(side * 30 * k, 0), Vector2(side * 35 * k, 13), Vector2(side * 23 * k, 24), Vector2(side * 8 * k, 14), Vector2(0, 8)])
		parts.append([_smooth(fore, true, 4), pink, 0.0])
		parts.append([_smooth(hind, true, 4), gold, 0.0])
		parts.append([_blob(Vector2(side * 28 * k, -26), 5.0, 5.0, 0.0, 8, 0.0), Color("fbf0dc"), 0.0])
		parts.append([_blob(Vector2(side * 24 * k, 12), 4.0, 4.0, 0.0, 8, 0.0), Color("fbf0dc"), 0.0])
		parts.append([PackedVector2Array([Vector2(0, -8), Vector2(side * 24 * k, -26)]), pink.darkened(0.15), 1.4])
		parts.append([PackedVector2Array([Vector2(0, 0), Vector2(side * 24 * k, 10)]), gold.darkened(0.15), 1.4])
	var ink := Color("8d7a62")
	parts.append([PackedVector2Array([Vector2(0, -12), Vector2(0, 18)]), ink, 6.0])
	parts.append([_blob(Vector2(0, -15), 4.6, 4.6, 0.0, 8, 0.0), ink, 0.0])
	for side: float in [-1.0, 1.0]:
		parts.append([_smooth(PackedVector2Array([Vector2(side * 1.5, -18), Vector2(side * 4, -28), Vector2(side * 10, -33)]), false, 4), ink, 1.4])
		parts.append([_blob(Vector2(side * 10.5, -33), 2.0, 2.0, 0.0, 6, 0.0), ink, 0.0])
	return parts

## A pip: a soft round body with two eyes. The shared look, drawn small for a cover.
static func _pip(tone: Color, look: Vector2 = Vector2.ZERO) -> Array:
	var body := PackedVector2Array([Vector2(-20, 14), Vector2(-24, -2), Vector2(-16, -18), Vector2(0, -24), Vector2(16, -18), Vector2(24, -2), Vector2(20, 14), Vector2(0, 19)])
	var parts: Array = [[_smooth(body, true, 4), tone, 0.0]]
	parts.append([_smooth(PackedVector2Array([Vector2(24, -2), Vector2(20, 14), Vector2(0, 19), Vector2(10, 8)]), true, 3), tone.darkened(0.08), 0.0])
	for ex: float in [-8.0, 8.0]:
		parts.append([_blob(Vector2(ex, -4) + look, 3.4, 4.2, 0.0, 8, 0.0), Color("3b2f2c"), 0.0])
		parts.append([_blob(Vector2(ex + 1.0, -5.5) + look, 1.1, 1.1, 0.0, 6, 0.0), Color.WHITE, 0.0])
	parts.append([_blob(Vector2(-15, 5), 3.6, 2.4, 0.0, 8, 0.0), tone.lerp(Color("e08a7a"), 0.5), 0.0])
	parts.append([_blob(Vector2(15, 5), 3.6, 2.4, 0.0, 8, 0.0), tone.lerp(Color("e08a7a"), 0.5), 0.0])
	return parts

# --- Drawing parts ---

func _fill(parts: Array, grow: float, tint: Variant = null) -> void:
	for part: Array in parts:
		var pts: PackedVector2Array = part[0]
		var color: Color = tint if tint != null else part[1]
		var width := float(part[2])
		if width > 0.0:
			if pts.size() >= 2: draw_polyline(pts, color, width + grow * 2.0, true)
		elif pts.size() >= 3:
			if grow > 0.0:
				var closed := PackedVector2Array(pts)
				closed.append(pts[0])
				draw_polyline(closed, color, grow * 2.0, true)
			draw_colored_polygon(pts, color)

## One picture: a soft lift under it, the cream border around it, then its tones.
func _stick(parts: Array, at: Vector2, rot: float = 0.0, sc: float = 1.0, border: float = 3.2) -> void:
	var b := border / sc
	if border > 0.0:
		draw_set_transform(at + Vector2(border * 0.35, border * 0.9), rot, Vector2(sc, sc))
		_fill(parts, b, LIFT)
		draw_set_transform(at, rot, Vector2(sc, sc))
		_fill(parts, b, BORDER)
	draw_set_transform(at, rot, Vector2(sc, sc))
	_fill(parts, 0.0)
	draw_set_transform(Vector2.ZERO)

# --- Earth ---

func _draw_paper() -> void:
	var w := size.x
	var h := size.y
	var u := minf(w, h)
	var fern_tones: Array = [SAGE[2], SAGE[3], SAGE[1]]
	var pale_tones: Array = [SAGE[0], SAGE[1]]
	var rose := Color("e9b3a6")
	var butter := Color("f1d2a0")
	match PAPER_VARIANT:
		1: # Sheet: the big fern holds the right edge, the small things step down to the snail.
			_stick(_fern(u * 0.78, 0.5, fern_tones, 2.0), Vector2(w * 1.03, h * 0.86), deg_to_rad(-104.0), 1.0, 3.2)
			_stick(_fern(u * 0.44, -0.55, pale_tones, 4.0), Vector2(w * 0.66, h * 0.9), deg_to_rad(-72.0), 1.0, 3.2)
			_stick(_pip(PEACH), Vector2(w * 0.74, h * 0.2), deg_to_rad(-8.0), u * 0.0034)
			_stick(_pip(MINT), Vector2(w * 0.81, h * 0.17), deg_to_rad(10.0), u * 0.0030)
			_stick(_leaf(u * 0.36, u * 0.11, 0.12, SAGE[1], 7.0), Vector2(w * 0.66, h * 0.37), deg_to_rad(-24.0))
			_stick(_leaf(u * 0.22, u * 0.07, -0.1, SAGE[4], 9.0), Vector2(w * 0.9, h * 0.07), deg_to_rad(140.0))
			_stick(_stem(u * 0.3, u * 0.03, 0.55, SAGE[2], 3.0) + _flower(u * 0.07, rose, Color("f1c48a"), 5, 3.0), Vector2(w * 0.6, h * 0.45), 0.0)
			_stick(_stem(u * 0.26, -u * 0.03, 0.5, SAGE[1], 5.0) + _flower(u * 0.05, butter, Color("d9a06e"), 6, 5.0), Vector2(w * 0.86, h * 0.46), 0.0)
			_stick(_butterfly(0.82), Vector2(w * 0.5, h * 0.33), deg_to_rad(24.0), u * 0.0032)
			_stick(_snail(), Vector2(w * 0.6, h * 0.66), 0.0, u * 0.0025)
		2: # Garden path: a long leaf is the ground, the snail carries a pip across it.
			_stick(_fern(u * 0.62, 0.55, fern_tones, 2.0), Vector2(w * 1.02, h * 0.5), deg_to_rad(-122.0), 1.0, 3.2)
			_stick(_leaf(u * 0.9, u * 0.12, -0.1, SAGE[1], 7.0), Vector2(w * 0.32, h * 0.78), deg_to_rad(-6.0))
			_stick(_leaf(u * 0.4, u * 0.09, 0.2, SAGE[3], 8.0), Vector2(w * 0.86, h * 0.74), deg_to_rad(-52.0))
			_stick(_pip(MINT), Vector2(w * 0.43, h * 0.55), deg_to_rad(6.0), u * 0.0028)
			_stick(_snail(), Vector2(w * 0.62, h * 0.73), 0.0, u * 0.0026)
			_stick(_pip(PEACH, Vector2(1.5, -1)), Vector2(w * 0.595, h * 0.47), deg_to_rad(-6.0), u * 0.0028)
			_stick(_butterfly(0.9), Vector2(w * 0.52, h * 0.22), deg_to_rad(-16.0), u * 0.003)
			for spec: Array in [[0.74, 0.1, rose, 0.052], [0.9, 0.24, butter, 0.04]]:
				_stick(_stem(u * 0.3, u * 0.025, 0.5, SAGE[2], 3.0) + _flower(u * float(spec[3]), spec[2], Color("f1c48a"), 5, 3.0 + float(spec[0])), Vector2(w * float(spec[0]), h * float(spec[1])), 0.0)
		3: # Frame: leaves arc round the top right, the small family sits in the clear middle.
			_stick(_fern(u * 0.7, 0.75, fern_tones, 2.0), Vector2(w * 0.5, h * -0.04), deg_to_rad(8.0), 1.0, 3.2)
			_stick(_fern(u * 0.66, 0.7, pale_tones, 4.0), Vector2(w * 1.04, h * 0.98), deg_to_rad(-96.0), 1.0, 3.2)
			_stick(_leaf(u * 0.3, u * 0.09, 0.1, SAGE[1], 7.0), Vector2(w * 0.7, h * 0.34), deg_to_rad(-40.0))
			_stick(_stem(u * 0.3, u * 0.03, 0.55, SAGE[2], 3.0) + _flower(u * 0.07, rose, Color("f1c48a"), 5, 3.0), Vector2(w * 0.93, h * 0.2), 0.0)
			_stick(_stem(u * 0.24, -u * 0.03, 0.5, SAGE[1], 5.0) + _flower(u * 0.05, butter, Color("d9a06e"), 6, 5.0), Vector2(w * 0.7, h * 0.18), 0.0)
			_stick(_pip(PEACH), Vector2(w * 0.5, h * 0.62), deg_to_rad(-6.0), u * 0.0034)
			_stick(_pip(MINT), Vector2(w * 0.43, h * 0.65), deg_to_rad(8.0), u * 0.0028)
			_stick(_snail(), Vector2(w * 0.66, h * 0.62), 0.0, u * 0.0026)
			_stick(_butterfly(0.85), Vector2(w * 0.6, h * 0.42), deg_to_rad(18.0), u * 0.0032)

# --- Space ---

func _draw_night() -> void:
	var w := size.x
	var h := size.y
	var u := minf(w, h)
	var bands := 48
	for i in range(bands):
		var t := i / float(bands - 1)
		draw_rect(Rect2(0, h * i / bands, w, h / bands + 1.0), Color("0e1634").lerp(Color("1e2b5e"), t * t))
	var planet := Vector2(w * 0.8, h * 0.34)
	var radius := u * 0.2
	match NIGHT_VARIANT:
		2:
			planet = Vector2(w * 0.78, h * 0.3)
			radius = u * 0.17
		3:
			planet = Vector2(w * 0.88, h * 0.5)
			radius = u * 0.42
	_glow_at(planet, radius * 2.6)
	_stars(w, h)
	match NIGHT_VARIANT:
		1:
			_constellation([Vector2(0.5, 0.1), Vector2(0.56, 0.2), Vector2(0.64, 0.15), Vector2(0.7, 0.07), Vector2(0.6, 0.03)], w, h, u)
			_planet(planet, radius, -0.2)
			_moon(Vector2(w * 0.2, h * 0.7), u * 0.06)
			_trail(Vector2(w * 0.3, h * 0.99), Vector2(w * 0.57, h * 0.76), u)
			_rocket(Vector2(w * 0.6, h * 0.7), u * 0.0058, deg_to_rad(36.0))
		2:
			_constellation([Vector2(0.46, 0.14), Vector2(0.52, 0.24), Vector2(0.6, 0.2), Vector2(0.58, 0.08)], w, h, u)
			_planet(planet, radius, -0.2)
			_ground(Vector2(w * 0.78, h * 1.62), h * 0.92)
			_moon(Vector2(w * 0.28, h * 0.66), u * 0.045)
			_rocket(Vector2(w * 0.74, h * 0.62), u * 0.0058, 0.0)
			_stick(_pip(PEACH, Vector2(2, -2)), Vector2(w * 0.56, h * 0.725), 0.0, u * 0.0034, 0.0)
			_stick(_pip(MINT, Vector2(2, -2)), Vector2(w * 0.63, h * 0.73), 0.0, u * 0.0030, 0.0)
		3:
			_constellation([Vector2(0.46, 0.09), Vector2(0.53, 0.17), Vector2(0.62, 0.12), Vector2(0.68, 0.04)], w, h, u)
			_planet(planet, radius, -0.3)
			_moon(Vector2(w * 0.2, h * 0.72), u * 0.045)
			_trail(Vector2(w * 0.18, h * 0.95), Vector2(w * 0.5, h * 0.72), u)
			_rocket(Vector2(w * 0.52, h * 0.69), u * 0.0046, deg_to_rad(52.0))

func _glow_at(at: Vector2, r: float) -> void:
	if _glow == null:
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(0.45, 0.52, 0.9, 0.2), Color(0.45, 0.52, 0.9, 0.07), Color(0.45, 0.52, 0.9, 0.0)])
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 256
		_glow.height = 256
	draw_texture_rect(_glow, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false)

func _stars(w: float, h: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in range(80):
		var at := Vector2(rng.randf_range(0.1, 0.99) * w, rng.randf_range(0.03, 0.97) * h)
		if at.x < w * 0.5 and at.y < h * 0.4: continue
		var r := rng.randf_range(0.8, 1.5) if i % 8 != 0 else rng.randf_range(1.8, 2.6)
		var tone := STAR if i % 3 != 0 else Color("8fa2d6")
		if i % 8 == 0: draw_circle(at, r * 2.6, Color(tone, 0.12))
		draw_circle(at, r, tone)

func _constellation(points: Array, w: float, h: float, u: float) -> void:
	var pts := PackedVector2Array()
	for p: Vector2 in points: pts.append(Vector2(p.x * w, p.y * h))
	draw_polyline(pts, Color(NIGHT_INK, 0.3), 1.4, true)
	for p: Vector2 in pts:
		draw_circle(p, u * 0.016, Color(STAR, 0.14))
		draw_circle(p, u * 0.0075, STAR)

func _moon(at: Vector2, r: float) -> void:
	draw_circle(at, r, Color("efe0bd"))
	for c: Array in [[Vector2(-0.3, -0.25), 0.22], [Vector2(0.3, 0.1), 0.28], [Vector2(-0.15, 0.4), 0.15]]:
		draw_circle(at + (c[0] as Vector2) * r, r * float(c[1]), Color("d8c79f"))
	draw_colored_polygon(_lune(at, r, 80.0, 250.0, 0.22), Color(0.09, 0.13, 0.31, 0.32))

## The shaded side of a ball: from angle a0 to a1 along its edge, back along a gentler curve.
func _lune(c: Vector2, r: float, a0: float, a1: float, depth: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var from := deg_to_rad(a0)
	var to := deg_to_rad(a1)
	if to < from: to += TAU
	var steps := 24
	for i in range(steps + 1):
		var a := lerpf(from, to, i / float(steps))
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	var e0 := pts[steps]
	var e1 := pts[0]
	var mid := (e0 + e1) * 0.5
	var ctrl := mid + (c - mid).normalized() * r * depth * 2.0
	for i in range(1, steps):
		var t := i / float(steps)
		pts.append(e0.lerp(ctrl, t).lerp(ctrl.lerp(e1, t), t))
	return pts

func _ring_band(c: Vector2, rx: float, ry: float, thick: float, tilt: float, front: bool, color: Color) -> void:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var from := 0.0 if front else PI
	for i in range(41):
		var a := from + i / 40.0 * PI
		outer.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(tilt))
		inner.append(c + Vector2(cos(a) * (rx - thick), sin(a) * (ry - thick * 0.3)).rotated(tilt))
	inner.reverse()
	outer.append_array(inner)
	draw_colored_polygon(outer, color)

func _planet(c: Vector2, r: float, tilt: float) -> void:
	_ring_band(c, r * 1.75, r * 0.42, r * 0.2, tilt, false, Color("a99a86"))
	_ring_band(c, r * 1.42, r * 0.34, r * 0.12, tilt, false, Color("8d82a0"))
	draw_circle(c, r, Color("5568ad"))
	# Blotchy surface: seas and a storm, never stripes.
	var seeds := [[Vector2(-0.35, -0.4), 0.42, 0.22, 0.4], [Vector2(0.2, -0.05), 0.5, 0.2, -0.2], [Vector2(-0.3, 0.38), 0.4, 0.17, 0.1], [Vector2(0.28, 0.5), 0.26, 0.12, 0.3]]
	for s: Array in seeds:
		draw_colored_polygon(_blob(c + (s[0] as Vector2) * r, r * float(s[1]), r * float(s[2]), float(s[3]), 14, 0.12, float(s[1]) * 9.0), Color("6e81c4"))
	draw_colored_polygon(_blob(c + Vector2(0.3, 0.28) * r, r * 0.17, r * 0.11, 0.2, 12, 0.06, 4.0), Color("e7a88f"))
	draw_colored_polygon(_blob(c + Vector2(0.3, 0.28) * r, r * 0.09, r * 0.055, 0.2, 10, 0.05, 5.0), Color("f2c9a4"))
	draw_colored_polygon(_lune(c, r, 70.0, 240.0, 0.26), Color(0.08, 0.1, 0.3, 0.4))
	draw_arc(c, r - 2.0, deg_to_rad(205.0), deg_to_rad(285.0), 24, Color(0.82, 0.87, 1.0, 0.5), 3.0, true)
	_ring_band(c, r * 1.75, r * 0.42, r * 0.2, tilt, true, Color("e8d3ad"))
	_ring_band(c, r * 1.42, r * 0.34, r * 0.12, tilt, true, Color("d4b78f"))

func _ground(c: Vector2, r: float) -> void:
	draw_circle(c, r, Color("9aa3c8"))
	draw_circle(c, r - 3.0, Color("b4bcdc"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in range(9):
		var a := deg_to_rad(rng.randf_range(-132.0, -62.0))
		var at := c + Vector2(cos(a), sin(a)) * (r * rng.randf_range(0.82, 0.97))
		var cr := rng.randf_range(0.012, 0.03) * r
		draw_circle(at, cr, Color("8f98bf"))
		draw_circle(at + Vector2(-cr * 0.2, -cr * 0.2), cr * 0.72, Color("a2abd0"))

## Smoke puffs the rocket left behind, growing as they go.
func _trail(from: Vector2, to: Vector2, u: float) -> void:
	var ctrl := Vector2(from.x + (to.x - from.x) * 0.1, to.y + (from.y - to.y) * 0.1)
	for i in range(9):
		var t := i / 8.0
		var p := from.lerp(ctrl, t).lerp(ctrl.lerp(to, t), t)
		draw_circle(p, u * (0.012 + t * 0.03), Color(0.78, 0.84, 1.0, 0.05 + t * 0.12))

func _rocket(at: Vector2, s: float, angle: float) -> void:
	draw_set_transform(at, angle, Vector2(s, s))
	draw_colored_polygon(_smooth(PackedVector2Array([Vector2(-9, 16), Vector2(0, 52), Vector2(9, 16)]), true, 4), Color("f1a65f"))
	draw_colored_polygon(_smooth(PackedVector2Array([Vector2(-5, 16), Vector2(0, 38), Vector2(5, 16)]), true, 4), Color("f8d89a"))
	for side: float in [-1.0, 1.0]:
		draw_colored_polygon(_smooth(PackedVector2Array([Vector2(side * 11, -2), Vector2(side * 28, 20), Vector2(side * 24, 28), Vector2(side * 10, 18)]), true, 4), Color("e8a8a0") if side < 0.0 else Color("d98f88"))
	var body := PackedVector2Array([Vector2(0, -46), Vector2(11, -30), Vector2(15, -6), Vector2(14, 16), Vector2(8, 22), Vector2(-8, 22), Vector2(-14, 16), Vector2(-15, -6), Vector2(-11, -30)])
	draw_colored_polygon(_smooth(body, true, 4), Color("eceddb"))
	draw_colored_polygon(_smooth(PackedVector2Array([Vector2(5, -38), Vector2(11, -30), Vector2(15, -6), Vector2(14, 16), Vector2(8, 22), Vector2(6, 22), Vector2(9, 0)]), true, 3), Color("c9cbb0"))
	draw_colored_polygon(_smooth(PackedVector2Array([Vector2(0, -46), Vector2(11, -30), Vector2(-11, -30)]), true, 4), Color("e8a8a0"))
	draw_rect(Rect2(-14.5, 10, 29, 4), Color("e8a8a0"))
	draw_circle(Vector2(0, -12), 9.2, Color("c9cbb0"))
	draw_circle(Vector2(0, -12), 7.6, Color("34508a"))
	draw_set_transform(Vector2.ZERO)
	# The pip at the window, clipped by drawing it small inside the glass.
	_stick(_pip(PEACH, Vector2(1, -1)), at + Vector2(0, 3.0 * s).rotated(angle) + Vector2(0, -12.0 * s).rotated(angle), angle, s * 0.2, 0.0)
	draw_set_transform(at, angle, Vector2(s, s))
	draw_arc(Vector2(0, -12), 7.6, deg_to_rad(200), deg_to_rad(250), 8, Color(0.8, 0.9, 1.0, 0.7), 1.6, true)
	draw_set_transform(Vector2.ZERO)
