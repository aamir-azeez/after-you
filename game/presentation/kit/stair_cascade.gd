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

## The gate's plank, the water and the foam move or show with the stair: the
## static fold (water_world _static_keep) keeps them whole.
func moving_parts() -> Array:
	var parts: Array = []
	for sheet: Dictionary in _sheets.values(): parts.append_array([sheet.plank, sheet.water, sheet.foam])
	return parts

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
	(sheet.plank as Node3D).position.y = Parts.SLUICE_SHUT + GATE_LIFT * shown
