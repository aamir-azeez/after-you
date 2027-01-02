extends SceneTree
## The space look (content/dressing/skies.gd, presentation/kit/far_sky.gd and space_set.gd): every sky, far thing, floor and
## prop in its data really builds, stays inside its own size and budget, and moves the way its data says, and the landmark
## grows with the stages.
const Skies = preload("res://content/dressing/skies.gd")
const Look = preload("res://presentation/kit/look.gd")
const FarSky = preload("res://presentation/kit/far_sky.gd")
const SpaceSet = preload("res://presentation/kit/space_set.gd")
const Props = preload("res://presentation/kit/props.gd")
const Lively = preload("res://presentation/kit/lively.gd")
const Kit = preload("res://content/space/kit.gd")
const Sets = preload("res://content/space/sets.gd")
const Goal = preload("res://presentation/kit/pieces/goal.gd")
const CarriedItem = preload("res://presentation/kit/pieces/carried_item.gd")
const Models = preload("res://presentation/kit/models.gd")
const Surfaces = preload("res://presentation/kit/surfaces.gd")
## The most triangles one prop, and all of one sky's far things, may take.
const PROP_TRIANGLES := 4000
const SKY_TRIANGLES := 30000
## A prop may lean this far out of its stated size (m): a lamp's hook, a swaying sheet.
const SPARE := 0.12

var _checks := 0
var _failed := 0
var _root: Node3D

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	_checks += 1
	if ok: return
	_failed += 1
	printerr("FAIL: " + what)

func _run() -> void:
	_root = Node3D.new()
	root.add_child(_root)
	_check_skies()
	_check_landmark()
	_check_props()
	_check_sets()
	_check_floors()
	print("SPACE LOOK: %d checks, %d failures" % [_checks, _failed])
	_root.free()
	quit(1 if _failed > 0 else 0)

func _camera() -> Camera3D:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 5.8
	_root.add_child(camera)
	camera.look_at_from_position(Vector3(6, 12, 20), Vector3.ZERO)
	return camera

func _triangles(node: Node) -> int:
	var found := 0
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		if (mesh as MeshInstance3D).mesh != null: found += (mesh as MeshInstance3D).mesh.get_faces().size() / 3
	return found

func _check_skies() -> void:
	var camera := _camera()
	for name: String in Skies.SKIES:
		_check(Look.PRESETS.has(name) and str(Look.preset(name).get("vista", "")) == name, "Sky %s has a look of its name" % name)
		var sky := FarSky.new()
		_root.add_child(sky)
		sky.dress(name, {}, "one", true)
		sky.advance(20.0, camera)
		var meshes := sky.find_children("*", "MeshInstance3D", true, false)
		_check(meshes.is_empty() == (Skies.sky(name).far as Array).is_empty() and meshes.all(func(mesh: Node) -> bool: return (mesh as MeshInstance3D).mesh != null), "Every far thing of %s is built" % name)
		_check(_triangles(sky) <= SKY_TRIANGLES, "The far things of %s take %d triangles, at most %d" % [name, _triangles(sky), SKY_TRIANGLES])
		sky.free()
	camera.free()

func _check_landmark() -> void:
	var camera := _camera()
	var sky := FarSky.new()
	_root.add_child(sky)
	var far := {"landmark": {"kind": "patch_rocket", "at": [0.3, 0.1], "size": 0.32, "stages": {"two": {"size": 0.6}}}}
	var shares: Array[float] = []
	for stage: String in ["one", "two"]:
		sky.dress("ringed_giant", far, stage, true)
		sky.advance(0.0, camera)
		shares.append(sky.landmark_share(camera, 2.2))
	_check(shares[0] > 0.0 and shares[1] > shares[0] * 1.5, "The landmark grows from stage to stage (%s)" % [shares])
	sky.free()
	camera.free()

func _check_props() -> void:
	for kind: String in SpaceSet.KINDS.keys() + SpaceSet.LINES.keys():
		_check(Kit.SOLIDS.has(kind) or Kit.LINES.has(kind) or kind in Kit.SOFT, "%s says how it is stood on (content/space/kit.gd)" % kind)
		var spec := {"kind": kind, "from": [0, 0], "to": [180, 0]} if SpaceSet.LINES.has(kind) else {"kind": kind, "at": [0, 0]}
		for variant in range(2):
			var prop := Props.build(spec.merged({"variant": variant}), _root, 0.0, true)
			_check(prop != null and _triangles(prop) > 0 and _triangles(prop) <= PROP_TRIANGLES, "%s builds within %d triangles" % [kind, PROP_TRIANGLES])
			if prop == null: continue
			var extent := Props.extent(spec)
			var box := _box(prop)
			var allowed := (extent.rect as Rect2).grow(SPARE)
			_check(allowed.encloses(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)), "%s stays on its own ground: %s in %s" % [kind, box, extent.rect])
			_check(box.end.y <= float(extent.base) + float(extent.height) + SPARE and box.position.y >= float(extent.base) - SPARE, "%s is as tall as it says: %s in %.2f + %.2f" % [kind, box, extent.base, extent.height])
			_check_lively(kind, prop)
			prop.free()

## Every level's own set: each kind is named for its slot, builds inside its size, and stands as the goal, item or lift it says.
func _check_sets() -> void:
	for slot in range(1, 13):
		var held := Sets.of("%02d_" % slot + "any")
		if held == null: continue
		# A set all cut out of paper has no model file.
		_check(str(held.MODEL).is_empty() or not Models.parts(held.MODEL).is_empty(), "Set %02d has its model" % slot)
		for kind: String in held.KINDS:
			_check(kind.begins_with("%02d_" % slot) and Sets.of(kind) == held, "%s is named for its slot" % kind)
			var prop := Props.build({"kind": kind, "at": [0, 0]}, _root, 0.0, true)
			_check(prop != null and _triangles(prop) > 0 and _triangles(prop) <= PROP_TRIANGLES, "%s builds within %d triangles" % [kind, PROP_TRIANGLES])
			if prop == null: continue
			var half: Vector3 = held.KINDS[kind].half
			var box := _box(prop)
			_check(Rect2(-half.x, -half.y, half.x * 2.0, half.y * 2.0).grow(SPARE).encloses(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)), "%s stays on its own ground: %s in %s" % [kind, box, half])
			_check(box.size.y <= half.z + SPARE, "%s is as tall as it says: %s in %.2f" % [kind, box, half.z])
			_check_lively(kind, prop)
			prop.free()
			if Sets.fits("goal", kind):
				var goal := Goal.build(kind, Vector3.ZERO, 0.6, _root)
				_check(goal.root.get_node_or_null("SetGoalModel") != null, "%s stands behind its plate" % kind)
				goal.root.free()
			if Sets.fits("carried_item", kind):
				var item := CarriedItem.build(kind, Vector3.ZERO, _root)
				_check(_triangles(item.root) > 0, "%s can be carried" % kind)
				item.root.free()

## Something moves by itself, the way back to rest is exact, and a pip close by changes the pose where the data says it does.
func _check_lively(kind: String, prop: Node3D) -> void:
	var nodes := Lively.found(prop)
	if nodes.is_empty(): return
	var rest: Array = nodes.map(func(node: Node3D) -> Transform3D: return node.transform)
	var stirred := false
	for tenth in range(60):
		Lively.advance(nodes, tenth * 0.1, PackedVector3Array())
		stirred = stirred or nodes.map(func(node: Node3D) -> Transform3D: return node.transform) != rest
	_check(stirred, "%s moves by itself" % kind)
	Lively.still(nodes)
	_check(nodes.map(func(node: Node3D) -> Transform3D: return node.transform) == rest, "%s comes back to rest" % kind)
	Lively.advance(nodes, 3.0, PackedVector3Array([Vector3(0.1, 0, 0.1)]))
	Lively.advance(nodes, 3.2, PackedVector3Array())
	var met: Array = nodes.map(func(node: Node3D) -> Transform3D: return node.transform)
	for node: Node3D in nodes: node.remove_meta(Lively.WOKEN)
	Lively.advance(nodes, 3.2, PackedVector3Array())
	# A stand's hats take turns, so one of them is enough.
	var hats := range(nodes.size()).filter(func(index: int) -> bool: return str(nodes[index].get_meta(Lively.META).move) == "hat")
	_check(hats.is_empty() or hats.any(func(index: int) -> bool: return nodes[index].transform != met[index]), "%s drops a hat on a pip" % kind)
	for index in range(nodes.size()):
		if not index in hats and float(nodes[index].get_meta(Lively.META).get("near", 0.0)) > 0.0: _check(nodes[index].transform != met[index], "%s notices a pip" % kind)

func _box(prop: Node3D) -> AABB:
	var found := AABB()
	var first := true
	for node: Node in prop.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var box := mesh.global_transform * mesh.get_aabb()
		found = box if first else found.merge(box)
		first = false
	return found

func _check_floors() -> void:
	for style: String in ["moon_moss", "cheese_rock", "moon_dust", "moon_dock", "star_glass"]:
		_check(Surfaces.STYLES.has(style) and Surfaces.STEP_OF.has(style), "Floor %s has its look and its step sound" % style)
