extends RefCounted
## Motes: a few soft sprites that loop for ever as a pure function of the clock, with no nodes, no randomness and no state. An ending's
## "motes" prop (services/ending_scene.gd, presentation/ending_player.gd) draws them; its alpha is the gate, so a prop fades a stream
## or a fizz in and out. The same clock gives the same motes at any frame rate, and a skip needs nothing.
##   "mode": "rise", bubbles and puffs climbing from the prop's origin: "height" (m, scaled by the prop's level, so bubbles in a sight
##           glass only rise to the fluid), "spread" [x, z] (half widths of where they start), "drift" [x, z] (how far each leans over its
##           climb), "wobble" (m, a gentle side to side), "grow" (the size it reaches at the top, 1 stays the same), "scatter" (they
##           climb all over a wide spread, where a narrow stream may go up in one slanting line).
##   "mode": "path", blobs sliding along a line: "path" is its control points [x, y, z] (m, in the prop's own frame), smoothed the way
##           the Blender kit smooths a tube through the same points (so a blob follows a hose model), each blob born small at the start,
##           swelling over the hose and shrinking away into the far end.
##   Both: "count" (sprites), "rate" (loops a second), "size" [radius] (m).
## Every mote is placed by place(); sizes are diameters in the prop's own metres.

## Smoothing steps between two control points (models: ay_kit.py tube's smooth=3 for a hose).
const SMOOTH := 3
## How much of a loop a mote spends growing in and fading out.
const EDGE := 0.14
## From one rising mote to the next, how far on it starts across and in depth (shares of the spread).
const STREAM := Vector2(0.381966, 0.755)
const SCATTER := Vector2(0.754878, 0.56984)

## The spec with its defaults filled and (for a path) the smoothed line and its running lengths.
static func prepare(spec: Dictionary) -> Dictionary:
	var size: Array = spec.get("size", [0.1])
	var spread: Array = spec.get("spread", [0.0, 0.0])
	var drift: Array = spec.get("drift", [0.0, 0.0])
	var prepared := {"mode": str(spec.get("mode", "rise")), "count": maxi(int(spec.get("count", 1)), 1), "rate": float(spec.get("rate", 0.5)),
		"radius": float(size[0]), "height": float(spec.get("height", 1.0)), "spread": Vector2(float(spread[0]), float(spread[1])),
		"drift": Vector2(float(drift[0]), float(drift[1])), "wobble": float(spec.get("wobble", 0.0)), "grow": float(spec.get("grow", 1.0)), "steps": SCATTER if spec.get("scatter", false) else STREAM,
		"points": PackedVector3Array(), "lengths": PackedFloat32Array(), "total": 0.0}
	if prepared.mode == "path":
		var line := smooth(spec.get("path", []))
		var run := 0.0
		var lengths := PackedFloat32Array()
		for index in range(line.size()):
			if index > 0: run += line[index].distance_to(line[index - 1])
			lengths.append(run)
		prepared.points = line
		prepared.lengths = lengths
		prepared.total = run
	return prepared

## "" when `spec` is a motes prop this can draw, else what is wrong.
static func problem(spec: Dictionary) -> String:
	if str(spec.get("mode", "rise")) not in ["rise", "path"]: return "motes mode is rise or path"
	if not spec.get("size") is Array or (spec.size as Array).is_empty() or float((spec.size as Array)[0]) <= 0.0: return "motes need a size [radius]"
	if int(spec.get("count", 1)) < 1 or int(spec.get("count", 1)) > 16: return "motes count is 1 to 16 (they cost a sprite each)"
	if float(spec.get("rate", 0.5)) <= 0.0: return "motes rate is above zero"
	for key: String in ["spread", "drift"]:
		if spec.has(key) and not (spec[key] is Array and (spec[key] as Array).size() == 2): return "motes %s is [x, z]" % key
	if str(spec.get("mode", "rise")) == "path":
		var path: Variant = spec.get("path")
		if not path is Array or (path as Array).size() < 2: return "a path of motes needs two or more points"
		for point: Variant in path:
			if not (point is Array and (point as Array).size() == 3): return "a path point is [x, y, z]"
	return ""

## A Catmull-Rom line through `control` (points [x, y, z]) with SMOOTH steps between each, as the Blender kit's tube makes it.
static func smooth(control: Array) -> PackedVector3Array:
	var pts: Array[Vector3] = []
	for point: Array in control: pts.append(Vector3(float(point[0]), float(point[1]), float(point[2])))
	var out := PackedVector3Array()
	if pts.size() < 3:
		for point: Vector3 in pts: out.append(point)
		return out
	for index in range(pts.size() - 1):
		var p0: Vector3 = pts[index - 1] if index > 0 else pts[index]
		var p1: Vector3 = pts[index]
		var p2: Vector3 = pts[index + 1]
		var p3: Vector3 = pts[index + 2] if index + 2 < pts.size() else p2
		for step in range(SMOOTH + 1):
			if step == SMOOTH and index < pts.size() - 2: continue
			var u := float(step) / float(SMOOTH)
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u * u + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u * u * u))
	return out

## Mote `index` at clock `t` (seconds): {"offset": Vector3 in the prop's own metres, "size": its diameter}; a size of 0 is not there.
## `level` (0 to 1) scales how high a rising mote climbs.
static func place(prepared: Dictionary, index: int, t: float, level: float = 1.0) -> Dictionary:
	var count: int = prepared.count
	var radius: float = prepared.radius
	if prepared.mode == "path":
		var u := fposmod(float(prepared.rate) * t + float(index) / float(count), 1.0)
		var swell := 1.0 + 0.12 * sin(TAU * (u * 3.0 + float(index) * 0.37))
		return {"offset": _along(prepared, u), "size": radius * 2.0 * swell * _edges(u)}
	var phase := fposmod(float(prepared.rate) * t + fposmod(float(index) * 0.618034, 1.0), 1.0)
	var steps: Vector2 = prepared.steps
	var across := fposmod(float(index) * steps.x + 0.17, 1.0) * 2.0 - 1.0
	var depth := fposmod(float(index) * steps.y + 0.61, 1.0) * 2.0 - 1.0
	var spread: Vector2 = prepared.spread
	var drift: Vector2 = prepared.drift
	var wobble := float(prepared.wobble) * sin(TAU * (phase * 1.5 + float(index) * 0.29))
	var offset := Vector3(across * spread.x + drift.x * phase + wobble, phase * float(prepared.height) * level, depth * spread.y + drift.y * phase)
	return {"offset": offset, "size": radius * 2.0 * lerpf(1.0, float(prepared.grow), phase) * _edges(phase) * (1.0 if level > 0.001 else 0.0)}

## Born small, full over the middle of a loop, shrinking away at the end.
static func _edges(u: float) -> float:
	return smoothstep(0.0, EDGE, u) * (1.0 - smoothstep(1.0 - EDGE, 1.0, u))

## The point `u` (0 to 1) of the way along a path by its length.
static func _along(prepared: Dictionary, u: float) -> Vector3:
	var points: PackedVector3Array = prepared.points
	var lengths: PackedFloat32Array = prepared.lengths
	if points.is_empty(): return Vector3.ZERO
	var at := u * float(prepared.total)
	for index in range(1, points.size()):
		if at <= lengths[index]:
			var span := maxf(lengths[index] - lengths[index - 1], 0.0001)
			return points[index - 1].lerp(points[index], (at - lengths[index - 1]) / span)
	return points[points.size() - 1]
