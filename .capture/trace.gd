extends RefCounted













const KINDS := ["MeshInstance3D", "MultiMeshInstance3D", "Sprite3D", "Decal"]

const SHADOW_LIMIT := 96




const CELL := 0.06
const INSET := 0.05
const FEET := 0.05
const STEP := 0.05

const MAX_CELLS := 6000
const COARSE := 4
const FLAT_SKIP := 0.03

const HUGE := 12.0

var _view: SubViewport
var _file: FileAccess
var _entities: Dictionary = {}    ## id -> {"kind", "members": [node], "last": signature}
var _shadow_mm: Array = []
var _frames := 0
var _movers: Array = []           ## [frame, id, AABB] of every visible pip and solid prop box
var _clip_ms := 0
var _ms := 0

func begin(view: SubViewport, path: String) -> void:
	_view = view
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	_file = FileAccess.open(path, FileAccess.WRITE)

func _is_candidate(node: Node) -> bool:
	for kind: String in KINDS:
		if node.is_class(kind): return true
	return false


func _classify(node: Node) -> Array:
	var cursor: Node = node
	while cursor != null and cursor != _view:
		if cursor.has_meta("ending_prop"): return ["prop:" + str(cursor.get_meta("ending_prop")), "prop"]
		if cursor is Node3D and cursor != node and cursor.get("ground_shadow") is Node3D: return ["pip:" + str(cursor.name), "pip"]
		cursor = cursor.get_parent()
	if node is Decal: return ["decal:" + str(_view.get_path_to(node)), "decal"]
	if node.name == &"GroundShadow": return ["shadow:" + str(node.get_parent().name), "shadow"]
	return [str(_view.get_path_to(node)), "scenery"]

func _scan() -> void:
	var cam := _view.get_camera_3d()
	var statics: Array = []
	_entities.clear()
	_shadow_mm.clear()
	for node: Node in _view.find_children("*", "VisualInstance3D", true, false):
		if not _is_candidate(node): continue
		if node.name == &"Shadows" and node.get_parent() != null and node.get_parent().name == &"ContactShadows":
			_shadow_mm.append(node)
			continue
		var info := _classify(node)
		var id: String = info[0]
		var kind: String = info[1]
		if not _entities.has(id): _entities[id] = {"kind": kind, "members": [], "last": ""}
		_entities[id].members.append(node)
		if kind == "scenery":
			var box := _box_of(node)
			statics.append({"id": id, "box": _r6(box), "v": 1 if (node as Node3D).is_visible_in_tree() else 0, "a": _r(_alpha_of(node)), "mm": _instances(node)})
	var ids := _entities.keys()
	for id: String in ids:
		var entity: Dictionary = _entities[id]
		entity.tracked = entity.kind != "scenery"
	_file.store_line(JSON.stringify({"static": statics, "view": _view_size(), "entities": ids.size(), "shadow_multimeshes": _shadow_mm.size()}))
	if cam == null: print("NOTE trace: the view has no camera")

func _view_size() -> Array:
	var size := _view.get_visible_rect().size
	return [size.x, size.y]

func _instances(node: Node) -> int:
	return (node as MultiMeshInstance3D).multimesh.visible_instance_count if node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null else 0

func _box_of(node: Node) -> AABB:
	var local: AABB = (node as VisualInstance3D).get_aabb()
	return (node as Node3D).global_transform * local


func _alpha_of(node: Node) -> float:
	if node is Sprite3D: return (node as Sprite3D).modulate.a
	if node is Decal: return (node as Decal).modulate.a
	if not node is GeometryInstance3D: return 1.0
	var a := 1.0 - (node as GeometryInstance3D).transparency
	var mat: Material = (node as GeometryInstance3D).material_override
	if mat == null and node is MeshInstance3D: mat = (node as MeshInstance3D).get_active_material(0)
	if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		a *= (mat as BaseMaterial3D).albedo_color.a
	return a


func _alpha_known(node: Node) -> bool:
	if not node is GeometryInstance3D: return true
	var mat: Material = (node as GeometryInstance3D).material_override
	if mat == null and node is MeshInstance3D: mat = (node as MeshInstance3D).get_active_material(0)
	return not mat is ShaderMaterial

func _decal_fade(node: Decal, cam: Camera3D) -> float:
	if not node.distance_fade_enabled or cam == null: return 1.0
	var d := cam.global_position.distance_to(node.global_position)
	return clampf(1.0 - (d - node.distance_fade_begin) / maxf(node.distance_fade_length, 0.0001), 0.0, 1.0)

func _tex_of(node: Node) -> Vector2:
	if node is Sprite3D and (node as Sprite3D).texture != null: return Vector2((node as Sprite3D).texture.get_size())
	if node is Decal and (node as Decal).texture_albedo != null: return Vector2((node as Decal).texture_albedo.get_size())
	if node is MeshInstance3D:
		var mat: Material = (node as MeshInstance3D).material_override
		if mat == null: mat = (node as MeshInstance3D).get_active_material(0)
		if mat is BaseMaterial3D and (mat as BaseMaterial3D).albedo_texture != null: return Vector2((mat as BaseMaterial3D).albedo_texture.get_size())
	return Vector2.ZERO


func _rect_of(box: AABB, cam: Camera3D, size: Vector2) -> Array:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var any := false
	for i in range(8):
		var p := box.position + box.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)
		if cam.is_position_behind(p): continue
		var s := cam.unproject_position(p) / size
		lo = lo.min(s)
		hi = hi.max(s)
		any = true
	return _r4([lo.x, lo.y, hi.x, hi.y]) if any else []

func record(index: int, t: float, plan: Dictionary) -> void:
	var started := Time.get_ticks_usec()
	if _frames == 0: _scan()
	var cam := _view.get_camera_3d()
	var size := _view.get_visible_rect().size
	var entities: Array = []
	for id: String in _entities:
		var entity: Dictionary = _entities[id]
		var members: Array = entity.members
		if not entity.tracked:


			var first: Variant = members[0]
			if not is_instance_valid(first): continue
			var node: Node = first
			var n3 := node as Node3D
			var now: Array = [n3.is_visible_in_tree(), n3.global_transform, (node as GeometryInstance3D).transparency if node is GeometryInstance3D else 0.0]
			if entity.last is String:
				entity.last = now
				continue
			if entity.last == now: continue
			entity.tracked = true
		var visible := false
		var alpha := 0.0
		var union := AABB()
		var have := false
		var tex := Vector2.ZERO
		var unknown := false
		var fade := 1.0
		for member: Variant in members:

			if not is_instance_valid(member): continue
			var node: Node = member
			var n3 := node as Node3D
			if not _alpha_known(node): unknown = true
			if not n3.is_visible_in_tree(): continue
			visible = true
			var box := _box_of(node)
			if node is MultiMeshInstance3D and _instances(node) == 0: continue
			union = box if not have else union.merge(box)
			have = true
			alpha = maxf(alpha, _alpha_of(node))
			if node is Decal: fade = _decal_fade(node as Decal, cam)
			if tex == Vector2.ZERO: tex = _tex_of(node)
		var record := {"id": id, "k": entity.kind, "v": 1 if visible and have else 0}
		if unknown: record.au = 1
		if have:
			record.box = _r6([union.position.x, union.position.y, union.position.z, union.size.x, union.size.y, union.size.z])
			record.a = _r(alpha * fade)
			if entity.kind == "decal": record.fade = _r(fade)
			if cam != null:

				var rect := _rect_of(AABB(union.position + Vector3(union.size.x * 0.1, 0.0, union.size.z * 0.1), union.size * Vector3(0.8, 1.0, 0.8)), cam, size)
				record.rect = rect
				if tex != Vector2.ZERO and not rect.is_empty():
					var px := maxf((rect[2] - rect[0]) * _out_size().x, (rect[3] - rect[1]) * _out_size().y)
					record.tex = [int(tex.x), int(tex.y), _r(maxf(tex.x, tex.y) / maxf(px, 1.0))]
		entities.append(record)
		if have and visible and (entity.kind == "pip" or entity.kind == "prop") and alpha * fade > 0.3 and minf(union.size.x, minf(union.size.y, union.size.z)) >= FLAT_SKIP and maxf(union.size.x, maxf(union.size.y, union.size.z)) <= HUGE: _movers.append([index, id, union])
	var shadows: Array = []
	for mm_member: Variant in _shadow_mm:
		if not is_instance_valid(mm_member): continue
		var mm_node: Node = mm_member
		if not (mm_node as Node3D).is_visible_in_tree(): continue
		var mm := (mm_node as MultiMeshInstance3D).multimesh
		if mm == null: continue
		var count := mini(mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count, SHADOW_LIMIT)
		for i in range(count):
			var local := mm.get_instance_transform(i)
			if local.basis.get_scale().x < 0.001: continue
			var world := (mm_node as Node3D).global_transform * local
			shadows.append(_r4([world.origin.x, world.origin.y, world.origin.z, world.basis.get_scale().x * 0.5]))
	var cam_record := {}
	if cam != null:
		var b := cam.global_transform.basis
		cam_record = {"pos": _r4([cam.global_position.x, cam.global_position.y, cam.global_position.z]), "fwd": _r4([-b.z.x, -b.z.y, -b.z.z]),
			"fov": _r(cam.fov), "size": _r(cam.size), "ortho": cam.projection == Camera3D.PROJECTION_ORTHOGONAL}
	_file.store_line(JSON.stringify({"i": index, "t": _r(t), "cam": cam_record, "plan": plan, "e": entities, "sh": shadows}))
	_frames += 1
	_ms += Time.get_ticks_usec() - started


func _out_size() -> Vector2:
	return Vector2(_view.size)

func finish() -> void:
	if _file != null:
		var started := Time.get_ticks_usec()
		var pass_result := _clip_pass()
		_file.store_line(JSON.stringify({"clip": pass_result[0], "drop": pass_result[1]}))
		_clip_ms = (Time.get_ticks_usec() - started) / 1000
		_file.close()
	print("TRACE %d frames, %d entities, %.1f ms a frame, %d ms for the clipping pass" % [_frames, _entities.size(), _ms / 1000.0 / maxi(_frames, 1), _clip_ms])




func _clip_pass() -> Array:
	var out: Array = []
	var drops: Array = []
	if _movers.is_empty(): return [out, drops]
	var region: AABB = _movers[0][2]
	for m: Array in _movers: region = region.merge(m[2])
	region = region.grow(0.3)
	var names: Array = []
	var fine := {}
	var coarse := {}
	for id: String in _entities:
		var entity: Dictionary = _entities[id]
		if entity.kind != "scenery": continue
		var first: Variant = entity.members[0]
		if not is_instance_valid(first): continue
		var node: Node = first
		if not node is MeshInstance3D or not (node as MeshInstance3D).is_visible_in_tree(): continue
		var mi := node as MeshInstance3D
		if mi.mesh == null or _alpha_of(mi) < 0.9 or not region.intersects(_box_of(mi)): continue
		var mat: Material = mi.material_override if mi.material_override != null else mi.get_active_material(0)
		if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: continue

		if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null and (mat as ShaderMaterial).shader.code.contains("ALPHA"): continue
		var index := names.size()
		names.append(id)
		var faces := mi.mesh.get_faces()
		var xf := mi.global_transform
		var i := 0
		while i + 2 < faces.size():
			var a := xf * faces[i]
			var b := xf * faces[i + 1]
			var c := xf * faces[i + 2]
			i += 3
			var lo := a.min(b).min(c)
			var hi := a.max(b).max(c)
			if not region.intersects(AABB(lo, hi - lo)): continue
			var n := maxi(1, ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / STEP))
			for u in range(n + 1):
				for v in range(n + 1 - u):
					var p := a + (b - a) * (float(u) / n) + (c - a) * (float(v) / n)
					if not region.has_point(p): continue
					var key := Vector3i((p / CELL).floor())
					fine[key] = index
					coarse[Vector3i((p / (CELL * COARSE)).floor())] = index
	var cache := {}
	for m: Array in _movers:
		var box: AABB = m[2]
		var core := _core(box)
		if core.size.x <= 0.0 or core.size.y <= 0.0 or core.size.z <= 0.0: continue
		var sig := "%s|%s" % [m[1], core]
		if not cache.has(sig):
			var counts := {}
			var cell := CELL
			var grid := fine
			var lo := Vector3i((core.position / cell).floor())
			var hi := Vector3i(((core.position + core.size) / cell).floor())
			if (hi.x - lo.x + 1) * (hi.y - lo.y + 1) * (hi.z - lo.z + 1) > MAX_CELLS:
				cell = CELL * COARSE
				grid = coarse

				var big := core.grow(-cell)
				if big.size.x > 0.0 and big.size.y > 0.0 and big.size.z > 0.0: core = big
				lo = Vector3i((core.position / cell).floor())
				hi = Vector3i(((core.position + core.size) / cell).floor())
			for x in range(lo.x, hi.x + 1):
				for y in range(lo.y, hi.y + 1):
					for z in range(lo.z, hi.z + 1):
						var hit: Variant = grid.get(Vector3i(x, y, z))
						if hit != null: counts[hit] = int(counts.get(hit, 0)) + 1
			cache[sig] = counts
		for hit: int in cache[sig]:
			out.append([m[0], m[1], names[hit], cache[sig][hit]])
	for m: Array in _movers:
		if not str(m[1]).begins_with("prop:"): continue
		var dsig := "drop|%s|%s" % [m[1], m[2]]
		if not cache.has(dsig): cache[dsig] = _drop(fine, m[2])
		drops.append([m[0], m[1], cache[dsig]])
	return [out, drops]

static func _drop(grid: Dictionary, box: AABB) -> float:
	var nx := mini(maxi(1, int(box.size.x / CELL)), 14)
	var nz := mini(maxi(1, int(box.size.z / CELL)), 14)
	var top := floori((box.position.y + box.size.y * 0.5) / CELL)
	var bottom := floori((box.position.y - 3.0) / CELL)
	for yi in range(top, bottom - 1, -1):
		for i in range(nx):
			for k in range(nz):
				var x := box.position.x + box.size.x * (i + 0.5) / nx
				var z := box.position.z + box.size.z * (k + 0.5) / nz
				if grid.has(Vector3i(floori(x / CELL), yi, floori(z / CELL))): return maxf(0.0, box.position.y - (yi + 1) * CELL)
	return 3.0

static func _core(box: AABB) -> AABB:
	var s := Vector3(minf(INSET, box.size.x * 0.25), minf(INSET, box.size.y * 0.25), minf(INSET, box.size.z * 0.25))
	var feet := minf(FEET, box.size.y * 0.25)
	return AABB(box.position + Vector3(s.x, s.y + feet, s.z), box.size - Vector3(s.x * 2.0, s.y * 2.0 + feet, s.z * 2.0))

static func _r(v: float) -> float:
	return snappedf(v, 0.001)

static func _r4(values: Array) -> Array:
	return values.map(func(v: float) -> float: return snappedf(v, 0.0001))

static func _r6(values: Variant) -> Array:
	var list: Array = []
	if values is AABB:
		var box := values as AABB
		list = [box.position.x, box.position.y, box.position.z, box.size.x, box.size.y, box.size.z]
	else:
		list = values
	return list.map(func(v: float) -> float: return snappedf(v, 0.001))
