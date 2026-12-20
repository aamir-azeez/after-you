extends RefCounted
## The torn white paper edge of a sticker, made from the finished composite's
## silhouette (the union of every part, hats and hoods included), never from one
## part. The silhouette comes in as a small alpha image, one pixel per CELL canvas
## units, so the edge has the same shape at every sticker size. Each cell gets its
## distance to the silhouette (blurred smooth); the edge is where that distance
## meets WIDTH, changed only by a handful of large tear features, so between
## them the outline is a clean smooth curve:
##   bite   a shallow scoop out of the edge
##   flap   a small tongue of paper standing out
##   run    a straight torn stretch that sits back from the rest, with an angled step at its start
## There are FEATURES_MIN to FEATURES_MAX of them, unevenly spaced round the sticker, each at
## least MIN_FEATURE units across (about 8% of a sticker's width) and BITE_MIN to FLAP_MAX deep
## (3 to 6% of it). Nothing smaller is ever added: no grain, no per-pixel noise. The outline is
## traced (marching squares), its grid facets cut off, and written as an SVG path, so it
## is crisp at any size. The same seed always tears the same way.
const CELL := 3.0
const WIDTH := 30.0
const FEATURES_MIN := 6
const FEATURES_MAX := 10
const MIN_FEATURE := 44.0
const BITE_MIN := 13.0
const BITE_MAX := 22.0
const FLAP_MIN := 10.0
const FLAP_MAX := 18.0
## A step's ramp, so an angled break is a shoulder some 5% of the width long, not a snap.
const STEP_RAMP := 14.0
## The paper never reaches less than this far past the art, whatever tears stack up there.
const MIN_REACH := 14.0
const WHITE := "#ffffff"
const FAR := 1.0e9
## Cells past which a cell is too far from the paper to matter, and the blur radius (cells) that smooths the distances.
const REACH_CELLS := 30.0
const BLUR := 3

## The edge as a complete SVG (white, canvas sized) for `silhouette` (alpha at 1/CELL px per unit).
static func svg(silhouette: Image, canvas: Vector2, seed_value: int) -> String:
	var field := field_of(silhouette, seed_value)
	var d := outline(field, silhouette.get_width(), silhouette.get_height())
	return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d"><path fill-rule="evenodd" fill="%s" d="%s"/></svg>' % [int(canvas.x), int(canvas.y), WHITE, d]

## Per cell: how far past the torn edge it is (negative: inside the paper), in canvas units.
static func field_of(silhouette: Image, seed_value: int) -> PackedFloat32Array:
	var w := silhouette.get_width()
	var h := silhouette.get_height()
	var seen := distances(silhouette)
	var dist: PackedFloat32Array = seen.dist
	var near: PackedByteArray = seen.near
	var features := plan(dist, w, h, seed_value)
	var field := PackedFloat32Array()
	field.resize(w * h)
	for y in h:
		for x in w:
			var i := y * w + x
			if near[i] == 0:
				field[i] = FAR
				continue
			var at := Vector2((x + 0.5) * CELL, (y + 0.5) * CELL)
			field[i] = dist[i] * CELL - reach_at(features, at)
	return field

## The tear features of a silhouette and seed (see plan()).
static func features_of(silhouette: Image, seed_value: int) -> Array:
	return plan(distances(silhouette).dist, silhouette.get_width(), silhouette.get_height(), seed_value)

## Each cell's distance to the silhouette in cells, smoothed (`dist`), and whether it is near enough to matter (`near`).
static func distances(silhouette: Image) -> Dictionary:
	var w := silhouette.get_width()
	var h := silhouette.get_height()
	var bytes := silhouette.get_data()
	var dist := PackedFloat32Array()
	dist.resize(w * h)
	for i in w * h: dist[i] = 0.0 if bytes[i * 4 + 3] > 127 else FAR
	var diag := 1.41421356
	for y in h:
		for x in w:
			var i := y * w + x
			var best := dist[i]
			if x > 0: best = minf(best, dist[i - 1] + 1.0)
			if y > 0:
				best = minf(best, dist[i - w] + 1.0)
				if x > 0: best = minf(best, dist[i - w - 1] + diag)
				if x < w - 1: best = minf(best, dist[i - w + 1] + diag)
			dist[i] = best
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			var best := dist[i]
			if x < w - 1: best = minf(best, dist[i + 1] + 1.0)
			if y < h - 1:
				best = minf(best, dist[i + w] + 1.0)
				if x < w - 1: best = minf(best, dist[i + w + 1] + diag)
				if x > 0: best = minf(best, dist[i + w - 1] + diag)
			dist[i] = best
	# The distances come in whole steps of a cell, which would make the outline jitter by a cell: blur them smooth.
	var near := PackedByteArray()
	near.resize(w * h)
	for i in w * h:
		near[i] = 1 if dist[i] < REACH_CELLS else 0
		dist[i] = minf(dist[i], REACH_CELLS)
	dist = _blur(_blur(dist, w, h, BLUR, true), w, h, BLUR, false)
	return {"dist": dist, "near": near}

## The tear features for this silhouette and seed: [{kind, at, dir, depth, size}], placed round the sticker
## on rays from its centre, at uneven angles, where the paper's edge runs. `dist` is in cells.
static func plan(dist: PackedFloat32Array, w: int, h: int, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var centre := Vector2.ZERO
	var count := 0
	for i in w * h:
		if dist[i] <= 0.01:
			centre += Vector2(i % w, i / w)
			count += 1
	if count == 0: return []
	centre /= count
	var total := rng.randi_range(FEATURES_MIN, FEATURES_MAX)
	var found: Array = []
	var step := TAU / total
	var start := rng.randf() * TAU
	for k in total:
		# Uneven spacing: each ray is pushed up to a third of a step either way.
		var angle := start + step * (k + rng.randf_range(-0.34, 0.34))
		var dir := Vector2(cos(angle), sin(angle))
		var edge := _edge_along(dist, w, h, centre, dir)
		if edge.x < 0.0: continue
		var kind := rng.randi_range(0, 2)
		var feature := {"at": edge * CELL, "normal": dir}
		match kind:
			0:
				feature.kind = "bite"
				feature.depth = rng.randf_range(BITE_MIN, BITE_MAX)
				feature.size = rng.randf_range(MIN_FEATURE, MIN_FEATURE + 28.0) / 2.355
			1:
				feature.kind = "flap"
				feature.depth = rng.randf_range(FLAP_MIN, FLAP_MAX)
				feature.size = rng.randf_range(MIN_FEATURE, MIN_FEATURE + 16.0) / 2.355
			_:
				feature.kind = "run"
				feature.depth = rng.randf_range(BITE_MIN - 3.0, BITE_MAX - 6.0)
				feature.size = rng.randf_range(80.0, 120.0)
				# The run follows the outline (the ray's tilt); its step is angled a little off square.
				feature.normal = dir.rotated(rng.randf_range(-0.45, 0.45))
		found.append(feature)
	return found

## Where, in cells, the ray from `from` along `dir` first reaches the paper's edge (WIDTH out), or (-1, -1).
static func _edge_along(dist: PackedFloat32Array, w: int, h: int, from: Vector2, dir: Vector2) -> Vector2:
	var p := from
	var left := false
	for n in 400:
		p += dir
		var x := int(p.x)
		var y := int(p.y)
		if x < 0 or y < 0 or x >= w or y >= h: return Vector2(-1, -1)
		var d := dist[y * w + x]
		if d > 0.5: left = true
		if left and d * CELL >= WIDTH: return p
	return Vector2(-1, -1)

## How far the paper reaches at a canvas point: WIDTH, less where a bite or run cuts in, more where a flap stands out.
static func reach_at(features: Array, at: Vector2) -> float:
	var reach := WIDTH
	for f: Dictionary in features:
		var rel: Vector2 = at - (f.at as Vector2)
		var normal: Vector2 = f.normal
		match str(f.kind):
			"bite":
				reach -= float(f.depth) * exp(-rel.length_squared() / (2.0 * float(f.size) * float(f.size)))
			"flap":
				reach += float(f.depth) * exp(-rel.length_squared() / (2.0 * float(f.size) * float(f.size)))
			"run":
				# along = distance along the outline from the run's start; the cut holds for `size` units, then the edge returns.
				var tangent := Vector2(-normal.y, normal.x)
				var along := rel.dot(tangent)
				var across := rel.dot(normal)
				var inside := smoothstep(-STEP_RAMP, STEP_RAMP, along) * (1.0 - smoothstep(float(f.size) - STEP_RAMP * 2.0, float(f.size), along))
				reach -= float(f.depth) * inside * exp(-across * across / (2.0 * 60.0 * 60.0))
	return maxf(reach, MIN_REACH)

## A box blur along rows (or columns) with edge cells repeated.
static func _blur(values: PackedFloat32Array, w: int, h: int, radius: int, rows: bool) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w * h)
	var lines := h if rows else w
	var length := w if rows else h
	var span := float(radius * 2 + 1)
	for line in lines:
		var step := 1 if rows else w
		var base := line * w if rows else line
		var sum := 0.0
		for k in range(-radius, radius + 1): sum += values[base + clampi(k, 0, length - 1) * step]
		for k in length:
			out[base + k * step] = sum / span
			sum += values[base + clampi(k + radius + 1, 0, length - 1) * step] - values[base + clampi(k - radius, 0, length - 1) * step]
	return out

## The outlines as one SVG path.
static func outline(field: PackedFloat32Array, w: int, h: int) -> String:
	var d := PackedStringArray()
	for loop: Array in loops(field, w, h):
		var pts := PackedStringArray()
		for p: Vector2 in loop: pts.append("%.1f,%.1f" % [p.x, p.y])
		d.append("M" + " L".join(pts) + "Z")
	return " ".join(d)

## Closed outlines of the field's zero level (marching squares), facets cut off, in canvas units.
static func loops(field: PackedFloat32Array, w: int, h: int) -> Array:
	var adjacent := {}
	for j in h - 1:
		for i in w - 1:
			var tl := field[j * w + i]
			var tr := field[j * w + i + 1]
			var br := field[(j + 1) * w + i + 1]
			var bl := field[(j + 1) * w + i]
			var bits := (1 if tl < 0.0 else 0) | (2 if tr < 0.0 else 0) | (4 if br < 0.0 else 0) | (8 if bl < 0.0 else 0)
			if bits == 0 or bits == 15: continue
			# Edge ids: top and bottom are horizontal edges, left and right vertical ones.
			var top := (j * w + i) * 2
			var bottom := ((j + 1) * w + i) * 2
			var left := (j * w + i) * 2 + 1
			var right := (j * w + i + 1) * 2 + 1
			var pairs: Array = []
			match bits:
				1, 14: pairs = [[left, top]]
				2, 13: pairs = [[top, right]]
				3, 12: pairs = [[left, right]]
				4, 11: pairs = [[right, bottom]]
				6, 9: pairs = [[top, bottom]]
				7, 8: pairs = [[left, bottom]]
				5, 10:
					var centre_in := (tl + tr + br + bl) < 0.0
					if (bits == 5) == centre_in: pairs = [[top, right], [left, bottom]]
					else: pairs = [[left, top], [right, bottom]]
			for pair: Array in pairs:
				_link(adjacent, pair[0], pair[1])
	var visited := {}
	var found: Array = []
	for start: int in adjacent:
		if visited.has(start): continue
		var chain: Array[Vector2] = []
		var prev := -1
		var cur := start
		while true:
			visited[cur] = true
			chain.append(_point(field, w, cur))
			var nxt := -1
			for candidate: int in adjacent[cur]:
				if candidate != prev and not visited.has(candidate):
					nxt = candidate
					break
			if nxt < 0: break
			prev = cur
			cur = nxt
		if chain.size() > 12: found.append(_smooth(_smooth(chain)))
	return found

## One round of corner cutting on a closed outline: takes the grid's facets off so the tear is smooth at any size.
static func _smooth(points: Array[Vector2]) -> Array[Vector2]:
	var cut: Array[Vector2] = []
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		cut.append(a.lerp(b, 0.25))
		cut.append(a.lerp(b, 0.75))
	return cut

static func _link(adjacent: Dictionary, a: int, b: int) -> void:
	if not adjacent.has(a): adjacent[a] = []
	if not adjacent.has(b): adjacent[b] = []
	adjacent[a].append(b)
	adjacent[b].append(a)

## The canvas point where the field crosses zero on grid edge `id`.
static func _point(field: PackedFloat32Array, w: int, id: int) -> Vector2:
	var cell := id >> 1
	var x := cell % w
	var y := cell / w
	var vertical := (id & 1) == 1
	var a := field[cell]
	var b := field[cell + w] if vertical else field[cell + 1]
	var t := 0.5 if is_equal_approx(a, b) else clampf(a / (a - b), 0.0, 1.0)
	var px := (x + 0.5) * CELL
	var py := (y + 0.5) * CELL
	if vertical: return Vector2(px, py + t * CELL)
	return Vector2(px + t * CELL, py)
