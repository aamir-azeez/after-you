extends RefCounted
## World kit: a stair the river runs down. A stair a water control keeps shut
## (the Falls' mill steps and old riverbed, which the mill's sluice sends the
## race down one at a time) shows its cause instead of a chain: a timber
## sluice gate across the stair's head, its plank lifted, and the river
## pouring from under it down the steps in the river's own water (the body's
## tint and ripples) with foam where it lands. Opening the stair lets the
## plank down and the water drains away down the steps. The gate stands at the
## water's source, so no pipe or rope runs to it.
## The chapter's dressing lists the stairs ("flooded_stairs": [stair ids]);
## water_world builds, presents and advances this kit, so a new level needs
## no code of its own.
##
## Presentation only: shown from the snapshot's open routes, so live play, the
## memory and every replay agree. Cost: three small nodes per stair, the water
## and foam folded away while the stair is open.
const Props = preload("res://presentation/kit/props.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
## The water lies this far over the treads' slope (m), and spans the stair's width less this on each side.
const LIFT := 0.14
const SIDE_GAP := 0.06
## The gate stands this far down the stair from its head (m); its plank lifts this far when it lets the water through.
const GATE_IN := 0.2
const GATE_LIFT := 0.3
## How fast the water rises or drains (full depth a second).
const RATE := 1.8
## Under this much of it, the water is not drawn.
const GONE := 0.02

## stair id -> {pivot, water, foam, plank, shown (0 to 1), target (0 or 1)}
var _sheets: Dictionary = {}

## Lays a gate and its water on each of `ids` found in `view.stairs`, under
## `parent`. `river` gives the water material for a stair's rect (cm).
func build(parent: Node3D, view: Dictionary, ids: Array, river: Callable) -> void:
	clear()
	for stair: Dictionary in view.get("stairs", []):
		if str(stair.id) not in ids: continue
		var r: Array = stair.rect_cm
		var along_x: bool = str(stair.axis) == "x"
		var foot_at := Vector2(float(r[0]), (float(r[1]) + float(r[3])) * 0.5) if along_x else Vector2((float(r[0]) + float(r[2])) * 0.5, float(r[1]))
		var head_at := Vector2(float(r[2]), foot_at.y) if along_x else Vector2(foot_at.x, float(r[3]))
		var foot := Vector3(foot_at.x, float(stair.from_height_cm), foot_at.y) / 100.0
		var head := Vector3(head_at.x, float(stair.get("to_height_cm", stair.from_height_cm)), head_at.y) / 100.0
		var width := (float(r[3]) - float(r[1]) if along_x else float(r[2]) - float(r[0])) / 100.0 - SIDE_GAP * 2.0
		var rise := head - foot
		var flat := Vector3(rise.x, 0, rise.z).normalized()
		var below_gate := rise - flat * (GATE_IN + 0.08)
		var pivot := Node3D.new()
		pivot.name = "StairCascade_" + str(stair.id)
		pivot.position = foot
		parent.add_child(pivot)
		var chosen := _style()
		if chosen != "":
			pivot.rotation.y = atan2(-flat.z, flat.x)
			_sheets[str(stair.id)] = _styled(chosen, pivot, Vector2(rise.x, rise.z).length(), rise.y, width, river.call(r))
			_apply(_sheets[str(stair.id)], 0.0)
			continue
		# The gate across the head, facing down the stair.
		var gate := Node3D.new()
		gate.position = rise - flat * GATE_IN
		gate.rotation.y = PI * 0.5 if along_x else 0.0
		pivot.add_child(gate)
		var plank := Parts.sluice_gate(width, Vector3.ZERO, gate)
		# The river from under the gate to the foot.
		var water := MeshInstance3D.new()
		water.mesh = _wedge(below_gate, width, along_x)
		water.material_override = river.call(r)
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(water)
		var foam_surface := SurfaceTool.new()
		foam_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		Props._falls_foam(foam_surface, Vector3(0, LIFT * 0.4, 0), Vector2(0.3, width * 0.5 + 0.1) if along_x else Vector2(width * 0.5 + 0.1, 0.3))
		var foam := MeshInstance3D.new()
		foam.mesh = foam_surface.commit()
		foam.material_override = Props._falls_material()
		foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(foam)
		_sheets[str(stair.id)] = {"pivot": pivot, "water": water, "foam": foam, "plank": plank, "shown": 0.0, "target": 0.0}
		_apply(_sheets[str(stair.id)], 0.0)

## The water's body: a wedge from the foot (at the origin) up to `top` (relative
## to the foot) lying LIFT over the treads' slope, `width` across, with its two
## sides down to the slope, both ways round.
static func _wedge(top: Vector3, width: float, along_x: bool) -> ArrayMesh:
	var half := (Vector3.BACK if along_x else Vector3.RIGHT) * width * 0.5
	var lift := Vector3(0, LIFT, 0)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads := [[-half + lift, half + lift, top + half + lift, top - half + lift], [-half + lift, top - half + lift, top - half, -half], [half + lift, top + half + lift, top + half, half]]
	for quad: Array in quads:
		for order: Array in [[0, 1, 2, 0, 2, 3], [0, 2, 1, 0, 3, 2]]:
			for index: int in order:
				var vertex: Vector3 = quad[index]
				surface.set_normal(Vector3.UP)
				surface.set_uv(Vector2(vertex.x, vertex.z))
				surface.add_vertex(vertex)
	return surface.commit()

func clear() -> void:
	_sheets.clear()

func is_empty() -> bool:
	return _sheets.is_empty()

## Sets where each gate and its water go from the snapshot's open routes: shut
## means the gate is up and the water runs. `immediate` (a seek, a retry,
## reduced motion) jumps there.
func present(state: Dictionary, immediate: bool) -> void:
	var routes: Dictionary = state.get("bridges", {})
	for id: String in _sheets:
		var sheet: Dictionary = _sheets[id]
		sheet.target = 0.0 if bool(routes.get(id, false)) else 1.0
		if immediate: _apply(sheet, sheet.target)

## Drains or fills the water that is on its way; nothing once it rests.
func advance(delta: float) -> void:
	for id: String in _sheets:
		var sheet: Dictionary = _sheets[id]
		if is_equal_approx(float(sheet.shown), float(sheet.target)): continue
		_apply(sheet, move_toward(float(sheet.shown), float(sheet.target), RATE * delta))

## Whether any water is still moving.
func moving() -> bool:
	for sheet: Dictionary in _sheets.values():
		if not is_equal_approx(float(sheet.shown), float(sheet.target)): return true
	return false

## The water's level `shown` (0 drained, 1 running): its height scales about
## the foot, so it runs down the steps to nothing, and the gate's plank lifts.
func _apply(sheet: Dictionary, shown: float) -> void:
	sheet.shown = shown
	var water := sheet.water as Node3D
	if not is_instance_valid(water): return
	water.visible = shown > GONE
	(sheet.foam as Node3D).visible = shown > GONE
	water.scale = Vector3(1.0, maxf(shown, 0.001), 1.0)
	(sheet.plank as Node3D).position.y = float(sheet.get("base", Parts.SLUICE_SHUT)) + float(sheet.get("lift", GATE_LIFT)) * shown
	if sheet.has("pond"): (sheet.pond as Node3D).position.y = -POND_DROP * shown


# ---- prototype styles (train/water-gate-options), picked by res://cascade_style.txt ----
static func _style() -> String:
	var f := FileAccess.open("res://cascade_style.txt", FileAccess.READ)
	return f.get_as_text().strip_edges() if f != null else ""

const ROCK := Color("8f9479")
const ROCK_LIGHT := Color("a5a78d")
const MOSS := Color("7fa35a")
const STONE_WALL := Color("b9ad98")
const STONE_CAP := Color("8d8168")
const ROPE := Color("e6d5a8")
const POND_DROP := 0.18
const CLIFF := Color("7b7f66")

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, upright: bool) -> void:
	var pts := [a, b, c, d]
	for order: Array in [[0, 1, 2, 0, 2, 3], [0, 2, 1, 0, 3, 2]]:
		for i: int in order:
			var v: Vector3 = pts[i]
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(v.x + v.z, v.y) if upright else Vector2(v.x, v.z))
			st.add_vertex(v)

static func _mesh(parent: Node3D, st: SurfaceTool, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

## Stepped water: a thin sheet over each tread and a falling sheet down each riser,
## so the water hugs the stair and drops tread to tread, with foam where it lands.
## `start` is the x the water begins at (the gate or the trough lip), `top_y` the height it leaves from.
static func _stepped(pivot: Node3D, length: float, h: float, w: float, material: Material, start: float, top_y: float) -> Array:
	var s := length / 10.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foam := SurfaceTool.new()
	foam.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := w * 0.5
	var tops: Array = []
	for i: int in range(10): tops.append(maxf(h * float(i + 1) / 10.0, 0.02) + 0.03)
	for i: int in range(10):
		var x0 := float(i) * s + 0.02
		var x1 := minf(float(i + 1) * s - 0.02, start)
		if x1 <= x0: continue
		_quad(st, Vector3(x0, tops[i], -hw), Vector3(x1, tops[i], -hw), Vector3(x1, tops[i], hw), Vector3(x0, tops[i], hw), false)
		var xe := float(i) * s - 0.012
		var low: float = tops[i - 1] if i > 0 else 0.02
		_quad(st, Vector3(xe, low, -hw), Vector3(xe, tops[i], -hw), Vector3(xe, tops[i], hw), Vector3(xe, low, hw), true)
		Props._falls_foam(foam, Vector3(xe + 0.1, low + 0.012, 0), Vector2(0.14, hw - 0.03))
	if top_y > h + 0.1:
		var top_tread: float = tops[9]
		var xs := start - 0.04
		_quad(st, Vector3(xs, top_tread, -hw + 0.04), Vector3(xs, top_y, -hw + 0.04), Vector3(xs, top_y, hw - 0.04), Vector3(xs, top_tread, hw - 0.04), true)
		Props._falls_foam(foam, Vector3(xs - 0.1, top_tread + 0.012, 0), Vector2(0.16, hw - 0.1))
	return [_mesh(pivot, st, material), _mesh(pivot, foam, Props._falls_material())]

## A boulder with a spring in it: water spills from its mouth down to `target_y`.
static func _spring(pivot: Node3D, x: float, y: float, material: Material, target_y: float) -> void:
	var rocks := [[Vector3(0.9, 0.9, 1.5), Vector3(0.45, 0.45, 0), 0.3, ROCK], [Vector3(0.7, 1.15, 1.0), Vector3(0.5, 0.57, -0.45), -0.4, ROCK_LIGHT], [Vector3(0.6, 0.6, 0.8), Vector3(0.1, 0.3, 0.55), 0.7, ROCK_LIGHT]]
	for r: Array in rocks:
		_rock(pivot, (r[0] as Vector3) * 1.25, r[3], Vector3(x, y, 0) + (r[1] as Vector3), float(r[2]))
	_rock(pivot, Vector3(0.8, 0.2, 1.1), MOSS, Vector3(x + 0.45, y + 0.9, 0), 0.3)
	Parts.box(Vector3(0.1, 0.22, 0.4), Color("56594a"), Vector3(x - 0.02, y + 0.3, 0), pivot)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(st, Vector3(x - 0.07, target_y, -0.18), Vector3(x - 0.07, y + 0.4, -0.18), Vector3(x - 0.07, y + 0.4, 0.18), Vector3(x - 0.07, target_y, 0.18), true)
	_mesh(pivot, st, material)
	var foam := SurfaceTool.new()
	foam.begin(Mesh.PRIMITIVE_TRIANGLES)
	Props._falls_foam(foam, Vector3(x - 0.22, target_y + 0.012, 0), Vector2(0.22, 0.26))
	_mesh(pivot, foam, Props._falls_material())

static func _rock(parent: Node3D, size: Vector3, color: Color, at: Vector3, yaw: float) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 6
	sphere.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	var node := MeshInstance3D.new()
	node.mesh = sphere
	node.material_override = material
	node.scale = size
	node.position = at
	node.rotation.y = yaw
	parent.add_child(node)
	return node

static func _flat(pivot: Node3D, x0: float, x1: float, y: float, hw: float, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(st, Vector3(x0, y, -hw), Vector3(x1, y, -hw), Vector3(x1, y, hw), Vector3(x0, y, hw), false)
	_mesh(pivot, st, material)

## The dam: a stone wall across the stair's head holds a pond on the yard, the gate stands in the wall.
## The pond is fed from the cliff side: "dam-fall" pours a fall off a rock buttress into its back,
## "dam-stream" runs a stone channel in from a rock outcrop, stepping down in two little falls.
## The pond stands at the wall's rim while the gate is shut and sinks POND_DROP while it runs.
func _dam(sheet: Dictionary, pivot: Node3D, length: float, h: float, w: float, material: Material, style: String) -> void:
	var hw := w * 0.5 + 0.5
	var wall_h := 0.62
	var dx := length + 0.1
	var depth := 2.1
	var seg := hw - w * 0.5
	var full := h + 0.5
	var chan := style == "dam-stream"
	var cw := 0.7
	for sz: float in [-1.0, 1.0]:
		Parts.box(Vector3(0.28, wall_h, seg), STONE_WALL, Vector3(dx, h + wall_h * 0.5, sz * (w * 0.5 + seg * 0.5)), pivot)
		Parts.box(Vector3(0.32, 0.06, seg + 0.04), STONE_CAP, Vector3(dx, h + wall_h + 0.03, sz * (w * 0.5 + seg * 0.5)), pivot)
		Parts.box(Vector3(depth, wall_h, 0.2), STONE_WALL, Vector3(dx + depth * 0.5, h + wall_h * 0.5, sz * hw), pivot)
		Parts.box(Vector3(depth + 0.04, 0.06, 0.26), STONE_CAP, Vector3(dx + depth * 0.5, h + wall_h + 0.03, sz * hw), pivot)
		if chan:
			var zl := hw - cw * 0.5
			Parts.box(Vector3(0.2, wall_h, zl), STONE_WALL, Vector3(dx + depth, h + wall_h * 0.5, sz * (cw * 0.5 + zl * 0.5)), pivot)
			Parts.box(Vector3(0.26, 0.06, zl + 0.04), STONE_CAP, Vector3(dx + depth, h + wall_h + 0.03, sz * (cw * 0.5 + zl * 0.5)), pivot)
	if not chan:
		Parts.box(Vector3(0.2, wall_h, hw * 2.0), STONE_WALL, Vector3(dx + depth, h + wall_h * 0.5, 0), pivot)
		Parts.box(Vector3(0.26, 0.06, hw * 2.0 + 0.04), STONE_CAP, Vector3(dx + depth, h + wall_h + 0.03, 0), pivot)
	var pond := Node3D.new()
	pivot.add_child(pond)
	_flat(pond, dx + 0.12, dx + depth - 0.08, full, hw - 0.1, material)
	sheet.pond = pond
	var gate := Node3D.new()
	gate.position = Vector3(dx - 0.02, h, 0)
	gate.rotation.y = PI * 0.5
	pivot.add_child(gate)
	sheet.plank = Parts.sluice_gate(w, Vector3.ZERO, gate)
	var ex := dx + depth + 0.1
	if chan: _stream(pivot, ex, h, full, cw, material)
	else: _buttress(pivot, pond, ex + 0.2, h, full, material)
	var made := _stepped(pivot, length, h, w, material, dx - 0.12, h)
	sheet.water = made[0]
	sheet.foam = made[1]

## A cliff buttress behind the pond: a dark rock face with the stream coming over its top, in the waterfall's own water, falling into the pond.
func _buttress(pivot: Node3D, pond: Node3D, x0: float, h: float, full: float, material: Material) -> void:
	var top := h + 3.0
	var low := full - POND_DROP - 0.03
	Parts.box(Vector3(1.0, top - h, 2.3), CLIFF, Vector3(x0 + 0.5, h + (top - h) * 0.5, 0), pivot)
	for r: Array in [[Vector3(1.0, 1.5, 0.8), Vector3(x0 + 0.75, top - 0.7, -1.2), 0.4, ROCK_LIGHT], [Vector3(1.0, 1.4, 0.8), Vector3(x0 + 0.75, top - 0.8, 1.2), -0.3, ROCK], [Vector3(0.9, 0.7, 0.7), Vector3(x0 + 0.1, h + 0.35, 1.2), 0.5, ROCK], [Vector3(0.8, 0.6, 0.7), Vector3(x0 + 0.1, h + 0.3, -1.2), -0.6, ROCK_LIGHT], [Vector3(1.2, 1.0, 1.3), Vector3(x0 + 1.1, top - 0.3, 0.0), 0.2, ROCK_LIGHT]]:
		_rock(pivot, r[0], r[3], r[1], float(r[2]))
	_rock(pivot, Vector3(0.9, 0.2, 1.0), MOSS, Vector3(x0 + 1.1, top + 0.25, 0.0), 0.2)
	# the stream's lip on the top, a ribbon of stream back into the rock, the fall to the pond
	var lip := x0 - 0.02
	var fall := Node3D.new()
	fall.position = Vector3(lip, 0, 0)
	fall.rotation.y = -PI * 0.5
	pivot.add_child(fall)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crest := Props._falls_crest(Vector3(0, top + 0.02, -1.3), top + 0.025, 0.0, low, 0.34, 0.1, 0.12)
	Props._falls_strip(surface, 1.1, crest[0], crest[1])
	var foam := SurfaceTool.new()
	foam.begin(Mesh.PRIMITIVE_TRIANGLES)
	Props._falls_foam(foam, Vector3(lip - 0.36, full + 0.02, 0), Vector2(0.36, 0.5))
	_mesh(pond, foam, Props._falls_material())
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	node.material_override = Props._falls_material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fall.add_child(node)
	Parts.box(Vector3(0.14, 0.16, 0.12), ROCK, Vector3(lip - 0.0, top + 0.08, -0.38), pivot)
	Parts.box(Vector3(0.14, 0.16, 0.12), ROCK, Vector3(lip - 0.0, top + 0.08, 0.38), pivot)

## A stone channel running in from a rock outcrop, in three levels with a little fall between each, ending in the pond's east wall.
func _stream(pivot: Node3D, x0: float, h: float, full: float, cw: float, material: Material) -> void:
	var run := 0.95
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fo := SurfaceTool.new()
	fo.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k: int in range(3):
		var xa := x0 + float(k) * run
		var y := full + float(k) * 0.24
		Parts.box(Vector3(run, y - h - 0.02, cw + 0.3), ROCK_LIGHT, Vector3(xa + run * 0.5, h + (y - h - 0.02) * 0.5, 0), pivot)
		for sz: float in [-1.0, 1.0]:
			Parts.box(Vector3(run, 0.2, 0.12), ROCK, Vector3(xa + run * 0.5, y + 0.08, sz * (cw * 0.5 + 0.09)), pivot)
		_quad(st, Vector3(xa, y, -cw * 0.5), Vector3(xa + run, y, -cw * 0.5), Vector3(xa + run, y, cw * 0.5), Vector3(xa, y, cw * 0.5), false)
		if k > 0:
			_quad(st, Vector3(xa, y - 0.24, -cw * 0.5 + 0.05), Vector3(xa, y, -cw * 0.5 + 0.05), Vector3(xa, y, cw * 0.5 - 0.05), Vector3(xa, y - 0.24, cw * 0.5 - 0.05), true)
			Props._falls_foam(fo, Vector3(xa - 0.18, y - 0.24 + 0.012, 0), Vector2(0.18, cw * 0.5 - 0.06))
	_mesh(pivot, st, material)
	_mesh(pivot, fo, Props._falls_material())
	# the outcrop the stream comes out of: a rock face with a dark mouth at the top level
	var xe := x0 + 3.0 * run
	var ye := full + 0.48
	Parts.box(Vector3(0.9, 1.5, 1.8), ROCK, Vector3(xe + 0.45, h + 0.75, 0), pivot)
	Parts.box(Vector3(0.12, 0.5, cw - 0.1), Color("3f4b3a"), Vector3(xe - 0.02, ye + 0.26, 0), pivot)
	for r: Array in [[Vector3(1.3, 1.9, 1.5), Vector3(xe + 0.6, h + 0.9, -0.95), 0.4, ROCK_LIGHT], [Vector3(1.2, 1.7, 1.4), Vector3(xe + 0.6, h + 0.8, 0.95), -0.4, ROCK], [Vector3(1.0, 0.9, 1.3), Vector3(xe + 0.5, h + 1.55, 0.0), 0.3, ROCK_LIGHT]]:
		_rock(pivot, r[0], r[3], r[1], float(r[2]))
	_rock(pivot, Vector3(0.9, 0.2, 1.0), MOSS, Vector3(xe + 0.5, h + 2.0, 0.0), 0.2)

func _styled(style: String, pivot: Node3D, length: float, h: float, w: float, material: Material) -> Dictionary:
	var sheet := {"pivot": pivot, "shown": 0.0, "target": 0.0}
	var gate_x := length - 0.2
	match style:
		"flume":
			var bed := h + 0.55
			var run := 2.6
			var mid := gate_x + run * 0.5 - 0.1
			Parts.box(Vector3(run, 0.05, w - 0.1), Parts.TIMBER, Vector3(mid, bed - 0.025, 0), pivot)
			for sz: float in [-1.0, 1.0]:
				Parts.box(Vector3(run, 0.34, 0.05), Parts.TIMBER_LIGHT, Vector3(mid, bed + 0.17, sz * (w * 0.5 - 0.05)), pivot)
			for k: int in range(4):
				var tx := gate_x + 0.2 + float(k) * 0.8
				for sz: float in [-1.0, 1.0]: Parts.box(Vector3(0.09, bed - h, 0.09), Parts.TIMBER_DARK, Vector3(tx, h + (bed - h) * 0.5, sz * (w * 0.5 - 0.05)), pivot)
				Parts.box(Vector3(0.07, 0.07, w), Parts.TIMBER_DARK, Vector3(tx, bed - 0.12, 0), pivot)
			_flat(pivot, gate_x, gate_x + run - 0.1, bed + 0.2, w * 0.5 - 0.08, material)
			var gate := Node3D.new()
			gate.position = Vector3(gate_x, bed, 0)
			gate.rotation.y = PI * 0.5
			pivot.add_child(gate)
			sheet.plank = Parts.sluice_gate(w, Vector3.ZERO, gate)
			_spring(pivot, gate_x + run + 0.3, h, material, bed + 0.2)
			var made := _stepped(pivot, length, h, w, material, gate_x, bed)
			sheet.water = made[0]
			sheet.foam = made[1]
		"dam", "dam-fall", "dam-stream":
			_dam(sheet, pivot, length, h, w, material, style)
		"ledge":
			var zlen := 0.9
			var lx := gate_x + 0.6
			var top := h + 0.13
			var rim := 0.2
			var cw := 0.9
			# a rock ledge from the stream behind into the gate: slab, rims, the water standing on it
			Parts.box(Vector3(cw + 0.2, 0.1, zlen + w * 0.5 + 0.1), ROCK_LIGHT, Vector3(lx, h + 0.05, (-zlen + w * 0.5) * 0.5), pivot)
			Parts.box(Vector3(lx - gate_x + cw * 0.5, 0.1, w + 0.12), ROCK_LIGHT, Vector3((gate_x + lx + cw * 0.5) * 0.5, h + 0.05, 0), pivot)
			Parts.box(Vector3(0.16, rim, zlen + w * 0.5 + 0.1), ROCK, Vector3(lx + cw * 0.5 + 0.08, h + 0.1 + rim * 0.5, (-zlen + w * 0.5) * 0.5), pivot)
			Parts.box(Vector3(0.16, rim, zlen - w * 0.5), ROCK, Vector3(lx - cw * 0.5 - 0.08, h + 0.1 + rim * 0.5, (-zlen - w * 0.5) * 0.5 - 0.0), pivot)
			for sz: float in [-1.0, 1.0]:
				Parts.box(Vector3(lx - gate_x - cw * 0.5 + 0.1, rim, 0.12), ROCK, Vector3((gate_x + lx - cw * 0.5) * 0.5, h + 0.1 + rim * 0.5, sz * (w * 0.5 + 0.06)), pivot)
			var chan := SurfaceTool.new()
			chan.begin(Mesh.PRIMITIVE_TRIANGLES)
			_quad(chan, Vector3(lx - cw * 0.5, top, -zlen), Vector3(lx + cw * 0.5, top, -zlen), Vector3(lx + cw * 0.5, top, w * 0.5), Vector3(lx - cw * 0.5, top, w * 0.5), false)
			_quad(chan, Vector3(gate_x + 0.05, top, -w * 0.5 + 0.02), Vector3(lx, top, -w * 0.5 + 0.02), Vector3(lx, top, w * 0.5 - 0.02), Vector3(gate_x + 0.05, top, w * 0.5 - 0.02), false)
			_mesh(pivot, chan, material)
			# the stream's rock behind it: a basin up on the rock, the water pouring over its front lip onto the ledge
			var up := h + 0.85
			_rock(pivot, Vector3(1.6, 0.8, 1.0), ROCK, Vector3(lx, h + 0.4, -zlen - 0.5), 0.2)
			_rock(pivot, Vector3(1.0, 0.9, 1.0), ROCK_LIGHT, Vector3(lx + 0.75, h + 0.3, -zlen - 0.3), 0.6)
			_rock(pivot, Vector3(1.0, 0.8, 1.0), ROCK_LIGHT, Vector3(lx - 0.75, h + 0.25, -zlen - 0.3), -0.5)
			var up_st := SurfaceTool.new()
			up_st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_quad(up_st, Vector3(lx - 0.45, up, -zlen - 1.0), Vector3(lx + 0.45, up, -zlen - 1.0), Vector3(lx + 0.45, up, -zlen + 0.02), Vector3(lx - 0.45, up, -zlen + 0.02), false)
			_quad(up_st, Vector3(lx - 0.4, top, -zlen + 0.02), Vector3(lx - 0.4, up, -zlen + 0.02), Vector3(lx + 0.4, up, -zlen + 0.02), Vector3(lx + 0.4, top, -zlen + 0.02), true)
			_mesh(pivot, up_st, material)
			var fo := SurfaceTool.new()
			fo.begin(Mesh.PRIMITIVE_TRIANGLES)
			Props._falls_foam(fo, Vector3(lx, top + 0.012, -zlen + 0.25), Vector2(0.4, 0.25))
			_mesh(pivot, fo, Props._falls_material())
			var gate := Node3D.new()
			gate.position = Vector3(gate_x, h, 0)
			gate.rotation.y = PI * 0.5
			pivot.add_child(gate)
			sheet.plank = Parts.sluice_gate(w, Vector3.ZERO, gate)
			var made := _stepped(pivot, length, h, w, material, gate_x, top)
			sheet.water = made[0]
			sheet.foam = made[1]
		"door":
			var dh := 1.0
			var holder := Node3D.new()
			holder.position = Vector3(gate_x, h, 0)
			pivot.add_child(holder)
			var door := Node3D.new()
			holder.add_child(door)
			Parts.box(Vector3(0.1, dh, w - 0.2), Color("b08a5d"), Vector3(0, dh * 0.5 + 0.02, 0), door)
			Parts.box(Vector3(0.14, 0.08, w - 0.14), Parts.TIMBER_DARK, Vector3(0, 0.2, 0), door)
			Parts.box(Vector3(0.14, 0.08, w - 0.14), Parts.TIMBER_DARK, Vector3(0, dh - 0.12, 0), door)
			Parts.box(Vector3(0.025, 0.25, 0.025), ROPE, Vector3(0.1, dh + 0.14, 0.0), door)
			for sz: float in [-1.0, 1.0]:
				Parts.box(Vector3(0.14, dh + 0.55, 0.12), Parts.TIMBER_DARK, Vector3(gate_x, h + (dh + 0.55) * 0.5, sz * (w * 0.5 - 0.02)), pivot)
			Parts.box(Vector3(0.5, 0.1, w + 0.08), Parts.TIMBER_DARK, Vector3(gate_x + 0.12, h + dh + 0.58, 0), pivot)
			Parts.box(Vector3(0.025, 0.6, 0.025), ROPE, Vector3(gate_x + 0.34, h + dh - 0.05, 0.0), pivot)
			Parts.box(Vector3(0.22, 0.26, 0.22), Parts.STONE, Vector3(gate_x + 0.34, h + dh - 0.5, 0), pivot)
			sheet.plank = door
			sheet.base = dh - 0.05
			sheet.lift = -(dh - 0.05)
			var e1 := Node3D.new()
			pivot.add_child(e1)
			var e2 := Node3D.new()
			pivot.add_child(e2)
			sheet.water = e1
			sheet.foam = e2
	return sheet
