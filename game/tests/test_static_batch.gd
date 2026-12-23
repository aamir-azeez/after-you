extends SceneTree
## kit/static_batch.gd folds a world's plain static leaves into one mesh per
## look and leaves everything that can change as its own node.
## - Plain leaves whose looks differ only in colour become one batch whose
##   vertices are the leaves' vertices in the root's space, in order, with
##   their normals (a stretched leaf's too) and each leaf's colour, drawn
##   with the shared palette look; glowing leaves batch per material.
## - Held nodes (owner variables) and what is under them, scripted nodes,
##   hidden, see-through, textured, meta-tagged and mirrored leaves stay; a
##   root is folded once. A scripted node under the root holds
##   what its own variables name; a freed node in a variable is skipped.
## - With "containers", a held plain container's leaves batch under it, in
##   its space, so moving or hiding the container moves or hides them; a
##   "keep" container stays whole. A batch reports its leaves' boxes.
## - start() and step() over many small budgets fold exactly what fold()
##   does, what owners and scripted nodes hold included (looked through a few
##   values at a time: nested arrays and dictionaries, keys too, four levels
##   deep and no deeper); a group whose leaf went meanwhile stays as it was,
##   and a part of the tree freed between steps is skipped.
## - On Home the bridge planks with their posts, the plate and the actors
##   stay; the island's static leaves are folded, and the keepsake layer folds
##   its own still parts and keeps its moving parts.
## - With "still", a held node held only to be found keeps its node but its
##   plain leaves fold with the batches around it; a held or kept node under
##   it stays, and a still leaf itself stays. plan() names the leaves fold()
##   folds, and where their batches go, without changing anything.
## - Chapter worlds fold their terrain on their first frame (over several
##   frames on a chapter screen) and keep what they change later. Turn of the
##   Tide keeps everything the tide moves (its _static_keep) whole, at any
##   depth, and folds its floors like every world; every tide, basin,
##   chamber, crossing and ghost shows the same on a folded and an unfolded
##   world. A faded raised floor fades its batches, and a journey's bubbles
##   weigh the same scenery once it is folded.
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Registry = preload("res://services/chapter_registry.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const FoldLook = preload("res://tests/fold_look.gd")
const WISHING_WELL := "the-wishing-well@2"
const HOUSE := "a-house-for-two@2"
const CONSERVATORY := "conservatory@2"
const LONG_WAY_HOME := "long-way-home@3"
const TURN_OF_THE_TIDE := "turn-of-the-tide@3"

var checks := 0
var failures := 0

class Owner:
	extends RefCounted
	var held: Array = []
	var by_name: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)

func _leaf(parent: Node, mesh: Mesh, color: Color, at: Vector3) -> MeshInstance3D:
	var leaf := MeshInstance3D.new()
	leaf.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	leaf.material_override = material
	leaf.position = at
	parent.add_child(leaf)
	return leaf

func _run() -> void:
	var root := Node3D.new()
	root.position = Vector3(1, 2, 3)
	get_root().add_child(root)
	var group := Node3D.new()
	group.rotation = Vector3(0, 0.7, 0)
	group.scale = Vector3(2, 2, 2)
	# Within one cell (StaticBatch.CELL) of the root's floor plan.
	group.position = Vector3(1, 0, 4)
	root.add_child(group)
	var box := BoxMesh.new()
	box.size = Vector3(0.4, 0.2, 0.6)
	var sphere := SphereMesh.new()
	var plain: Array[MeshInstance3D] = []
	for i in range(3): plain.append(_leaf(group, box, Color("c4b090"), Vector3(i, 0, 0)))
	plain.append(_leaf(root, sphere, Color("c4b090"), Vector3(0, 1, 0)))
	var other := _leaf(root, box, Color("8b7964"), Vector3(0, 0, 2))
	var other2 := _leaf(root, box, Color("8b7964"), Vector3(0, 0, 3))
	var held := _leaf(root, box, Color("c4b090"), Vector3(5, 0, 0))
	var held_parent := _leaf(root, box, Color("c4b090"), Vector3(6, 0, 0))
	var under_held := _leaf(held_parent, box, Color("c4b090"), Vector3(0, 1, 0))
	var by_name := _leaf(root, box, Color("c4b090"), Vector3(7, 0, 0))
	var scripted := Node3D.new()
	var behaviour := GDScript.new()
	behaviour.source_code = "extends Node3D\n"
	behaviour.reload()
	scripted.set_script(behaviour)
	root.add_child(scripted)
	var under_script := _leaf(scripted, box, Color("c4b090"), Vector3(8, 0, 0))
	var hidden := _leaf(root, box, Color("c4b090"), Vector3(9, 0, 0))
	hidden.visible = false
	var see_through := _leaf(root, box, Color(1, 1, 1, 0.5), Vector3(10, 0, 0))
	(see_through.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var tagged := _leaf(root, box, Color("c4b090"), Vector3(11, 0, 0))
	tagged.set_meta("celebration_clear_point", Vector2.ZERO)
	var stretched := _leaf(root, box, Color("c4b090"), Vector3(4, 0, 1))
	stretched.scale = Vector3(1, 2, 1)
	stretched.rotation = Vector3(0.3, 0, 0)
	var mirrored := _leaf(root, box, Color("c4b090"), Vector3(13, 0, 0))
	mirrored.scale = Vector3(-1, 1, 1)
	var glowing := _leaf(root, box, Color("c4b090"), Vector3(14, 0, 0))
	(glowing.material_override as StandardMaterial3D).emission_enabled = true
	var glowing2 := _leaf(root, box, Color("8b7964"), Vector3(15, 0, 0))
	var glow: Material = glowing.material_override
	glowing2.material_override = glow
	# Plain leaves a cell away (StaticBatch.CELL) batch on their own.
	var far: Array[MeshInstance3D] = [_leaf(root, box, Color("c4b090"), Vector3(StaticBatch.CELL * 2.0, 0, 0)), _leaf(root, box, Color("8b7964"), Vector3(StaticBatch.CELL * 2.0 + 1.0, 0, 0))]
	plain.append_array([other, other2, stretched])
	var owner := Owner.new()
	owner.held = [held, held_parent]
	owner.by_name = {"x": by_name}
	# The vertices the plain leaves draw, in the root's space, with the normals
	# and colours they are drawn with (a stretched leaf's normals turn by the
	# inverse transpose, as the renderer turns them).
	var expected := PackedVector3Array()
	var expected_normals := PackedVector3Array()
	var expected_colors := PackedColorArray()
	for leaf: MeshInstance3D in plain:
		var arrays := leaf.mesh.surface_get_arrays(0)
		var xform: Transform3D = root.global_transform.affine_inverse() * leaf.global_transform
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for index in indices:
			expected.append(xform * vertices[index])
			expected_normals.append((xform.basis.inverse().transposed() * normals[index]).normalized())
			expected_colors.append((leaf.material_override as StandardMaterial3D).albedo_color)
	await process_frame
	var result: Dictionary = StaticBatch.fold(root, [owner])
	await process_frame
	_check(result.folded == 11 and result.batches == 3, "Seven plain leaves of two colours, one stretched, fold into one batch, two glowing leaves into their own, and two leaves a cell away into a third (%s)" % str(result))
	var batches: Array = root.find_children("StaticBatch*", "MeshInstance3D", false, false)
	_check(batches.size() == 3, "Three batch meshes under the root")
	var far_parts: Array = (batches[2] as Node).get_meta(StaticBatch.PARTS_META, []) if batches.size() > 2 else []
	_check(far_parts.size() == 2 and far.all(func(leaf: Variant) -> bool: return not is_instance_valid(leaf) or not (leaf as Node).is_inside_tree()), "The leaves a cell away fold into a batch of their own")
	var first: MeshInstance3D = batches[0] if batches.size() > 0 else null
	if first != null:
		var arrays := first.mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var same := indices.size() == expected.size() and colors.size() == vertices.size()
		var lit := same
		var tinted := same
		for i in range(mini(indices.size(), expected.size()) if same else 0):
			if not vertices[indices[i]].is_equal_approx(expected[i]): same = false
			if normals[indices[i]].normalized().dot(expected_normals[i]) < 0.999: lit = false
			# Vertex colours are kept as bytes.
			var color := colors[indices[i]]
			if absf(color.r - expected_colors[i].r) > 0.003 or absf(color.g - expected_colors[i].g) > 0.003 or absf(color.b - expected_colors[i].b) > 0.003: tinted = false
		_check(same, "The batch draws the leaves' triangles, in the root's space and order (%d vertices)" % indices.size())
		_check(lit, "The batch's normals are the leaves' own, a stretched leaf's too")
		_check(tinted, "The batch's vertices carry each leaf's colour")
		var look := first.material_override as StandardMaterial3D
		_check(look.vertex_color_use_as_albedo and look.vertex_color_is_srgb and look.albedo_color == Color.WHITE and Primitives.is_shared(look), "The batch draws with the shared palette look")
	var second: MeshInstance3D = batches[1] if batches.size() > 1 else null
	_check(second != null and second.material_override == glow and second.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] == null, "Glowing leaves keep their own look, in a batch of their own")
	for leaf: MeshInstance3D in plain: _check(not is_instance_valid(leaf) or not leaf.is_inside_tree(), "A folded leaf leaves the tree")
	for kept: Node in [held, held_parent, under_held, by_name, under_script, hidden, see_through, tagged, mirrored]:
		_check(is_instance_valid(kept) and kept.is_inside_tree(), "Stays its own node: " + str(kept.position))
	_check(StaticBatch.fold(root, [owner]).folded == 0, "A root is folded once")
	root.queue_free()
	await _containers()
	await _still()
	await _scripted_and_freed()
	await _steps()
	await _reuse()
	await _held_over_steps()
	await _home()
	await _chapters()
	print("STATIC BATCH: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _home() -> void:
	change_scene_to_file("res://main.tscn")
	var guard := 0
	while (current_scene == null or current_scene.get("mode") != "home") and guard < 600:
		await process_frame
		guard += 1
	var app: Node = current_scene
	var world: Node3D = app.world
	var terrain: Node3D = world.terrain
	# Home opens with its fold still to do: the island folds over the frames
	# after, never all in the frame Home is made in.
	_check(app.home_stage_view.folding() and terrain.find_children("StaticBatch*", "MeshInstance3D", false, false).is_empty(), "Home folds its island over frames, not in the frame it opens in")
	var frames := 0
	while app.home_stage_view.folding() and frames < 120:
		await process_frame
		frames += 1
	_check(not app.home_stage_view.folding(), "Home's fold finishes within a few frames (%d)" % frames)
	for i in range(2): await process_frame
	_check(terrain.has_meta(StaticBatch.FOLDED_META), "Home folds its island")
	_check(not terrain.find_children("StaticBatch*", "MeshInstance3D", false, false).is_empty(), "Home has batches")
	var decks_ok: bool = world.pulled_decks.size() == world.crossing_pieces.size() and not world.pulled_decks.is_empty()
	for deck: Node in world.pulled_decks: decks_ok = decks_ok and is_instance_valid(deck) and deck.is_inside_tree() and not deck.find_children("*", "MeshInstance3D", true, false).is_empty()
	_check(decks_ok, "Every bridge deck stays whole, for its rope bridge to pull")
	_check(is_instance_valid(world.plate) and world.plate.is_inside_tree(), "The plate stays")
	var actors_ok: bool = true
	for role: String in world.actors: actors_ok = actors_ok and is_instance_valid(world.actors[role]) and world.actors[role].is_inside_tree()
	_check(actors_ok, "The spirits stay")
	var layer: Node = app.home_stage_view._keepsake_layer
	_check(is_instance_valid(layer) and layer.is_inside_tree() and layer.get_parent() == terrain, "The keepsake layer stands on the island")
	_check(not terrain.find_children("StaticBatch*", "MeshInstance3D", false, false).any(func(batch: Node) -> bool: return layer.is_ancestor_of(batch)), "Home's own fold leaves the keepsake layer to fold its props")
	app.queue_free()
	for i in range(3): await process_frame
	await create_timer(0.15).timeout

## The triangles a mesh draws, as vertices in the given space.
func _drawn(mesh: Mesh, xform: Transform3D) -> PackedVector3Array:
	var arrays := mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var drawn := PackedVector3Array()
	if indices.is_empty():
		for vertex in vertices: drawn.append(xform * vertex)
	else:
		for index in indices: drawn.append(xform * vertices[index])
	return drawn

func _same(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	if a.size() != b.size(): return false
	for i in range(a.size()):
		if not a[i].is_equal_approx(b[i]): return false
	return true

func _batches(node: Node) -> Array:
	return node.find_children("StaticBatch*", "MeshInstance3D", false, false)

func _marked(world: Node3D) -> Array:
	return world.terrain.find_children("*", "MeshInstance3D", true, false).filter(func(mesh: Node) -> bool: return mesh.has_meta("cutaway") or mesh.has_meta("glass_original_alpha") or mesh.has_meta("glass_original_shadow"))

func _see_through(batch: Node) -> bool:
	return ((batch as MeshInstance3D).material_override as StandardMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA

## The cutaway marks a mesh only while it is faded, so whatever stands solid at
## the fold joins a batch, and a fade that lands while the fold is running
## never leaves a batch stuck faded or solid.
func _fades_and_folds() -> void:
	var plain := _world(CONSERVATORY)
	await process_frame
	var expected: int = _terrain_batches(plain.terrain).size()
	_check(expected > 0 and _marked(plain).is_empty(), "Conservatory: no solid mesh is marked, so its rooms fold (%d batches at the terrain)" % expected)
	plain.get_parent().queue_free()
	for key: String in [CONSERVATORY, HOUSE]:
		var unfaded := _world(key)
		await process_frame
		var batches: int = unfaded.terrain.find_children("StaticBatch*", "MeshInstance3D", true, false).size()
		unfaded.get_parent().queue_free()
		var early := _world(key)
		for raised: Node3D in early._upper_islands: early._set_cutaway(raised, true)
		for raised: Node3D in early._upper_islands: early._set_cutaway(raised, false)
		_check(not early._upper_islands.is_empty() and _marked(early).is_empty(), key + ": a floor faded and restored carries no mark")
		await process_frame
		var after: int = early.terrain.find_children("StaticBatch*", "MeshInstance3D", true, false).size()
		_check(after == batches, "%s: and folds as one never faded (%d batches, %d)" % [key, after, batches])
		early.get_parent().queue_free()
	var spread := _world(HOUSE)
	spread.fold_over_frames = true
	await process_frame
	var floors: Array = spread._upper_islands
	var frames := 0
	while spread.scenery_folding() and frames < 600:
		for raised: Node3D in floors: spread._set_cutaway(raised, frames % 2 == 0)
		await process_frame
		frames += 1
	for faded: bool in [true, false]:
		for raised: Node3D in floors: spread._set_cutaway(raised, faded)
		var right := true
		for raised: Node3D in floors:
			for mesh: Node in raised.find_children("*", "MeshInstance3D", true, false):
				var look := (mesh as MeshInstance3D).material_override as StandardMaterial3D
				if look != null and mesh.name.begins_with("StaticBatch"): right = right and _see_through(mesh) == faded
		_check(right, "A floor fading in and out while it folds leaves every batch %s with its floor" % ("faded" if faded else "solid"))
	spread.get_parent().queue_free()
	await process_frame

func _containers() -> void:
	var root := Node3D.new()
	root.position = Vector3(-1, 0.5, 2)
	get_root().add_child(root)
	var box := BoxMesh.new()
	box.size = Vector3(0.3, 0.2, 0.5)
	var held := Node3D.new()
	held.position = Vector3(2, 1, 0)
	held.rotation = Vector3(0, 0.4, 0)
	root.add_child(held)
	var inside: Array[MeshInstance3D] = []
	for i in range(3): inside.append(_leaf(held, box, Color("c4b090"), Vector3(i, 0, 0)))
	# Another look than its neighbours' (not only another colour): no partner.
	var lone := _leaf(held, box, Color("8b7964"), Vector3(0, 0, 1))
	(lone.material_override as StandardMaterial3D).roughness = 0.4
	var nested := Node3D.new()
	nested.position = Vector3(0, 0.5, 0)
	held.add_child(nested)
	for i in range(2): _leaf(nested, box, Color("c4b090"), Vector3(0, 0, i))
	var kept := Node3D.new()
	root.add_child(kept)
	var kept_leaves: Array[MeshInstance3D] = []
	for i in range(2): kept_leaves.append(_leaf(kept, box, Color("c4b090"), Vector3(5, 0, i)))
	var owner := Owner.new()
	owner.held = [held, nested, kept]
	# The vertices the held container's leaves draw, in its own space.
	var expected := PackedVector3Array()
	for leaf: MeshInstance3D in inside: expected.append_array(_drawn(leaf.mesh, held.global_transform.affine_inverse() * leaf.global_transform))
	var boxes: Array = []
	for leaf: MeshInstance3D in inside: boxes.append(leaf.global_transform * leaf.get_aabb())
	await process_frame
	var plain: Dictionary = StaticBatch.fold(root, [owner])
	_check(plain.folded == 0 and _batches(held).is_empty(), "Without the containers option a held container stays whole (%s)" % str(plain))
	root.remove_meta(StaticBatch.FOLDED_META)
	var result: Dictionary = StaticBatch.fold(root, [owner], {"containers": true, "keep": [kept]})
	_check(result.folded == 5 and result.batches == 2, "A held container's leaves and its nested container's leaves batch (%s)" % str(result))
	var under: Array = _batches(held)
	_check(under.size() == 1 and _batches(nested).size() == 1 and _batches(root).is_empty(), "Each held container gets its own batch, none at the root")
	if under.size() == 1:
		var batch: MeshInstance3D = under[0]
		_check(batch.transform == Transform3D.IDENTITY and _same(_drawn(batch.mesh, Transform3D.IDENTITY), expected), "The batch draws the leaves' triangles in the container's space")
		var parts: Array[AABB] = StaticBatch.part_boxes(batch)
		var matched := parts.size() == boxes.size()
		for i in range(mini(parts.size(), boxes.size())): matched = matched and parts[i].position.is_equal_approx(boxes[i].position) and parts[i].size.is_equal_approx(boxes[i].size)
		_check(matched, "The batch reports each folded leaf's own box (%d)" % parts.size())
		var before: Vector3 = batch.global_position
		held.position += Vector3(0, 0, 3)
		_check(batch.global_position.is_equal_approx(before + Vector3(0, 0, 3)), "Moving the container moves its batch")
		held.visible = false
		_check(not batch.is_visible_in_tree(), "Hiding the container hides its batch")
	_check(is_instance_valid(lone) and lone.is_inside_tree(), "A leaf with no partner stays")
	for leaf: MeshInstance3D in kept_leaves: _check(is_instance_valid(leaf) and leaf.is_inside_tree() and leaf.get_parent() == kept, "A kept container's leaves stay")
	var plain_mesh := MeshInstance3D.new()
	plain_mesh.mesh = box
	plain_mesh.material_override = StandardMaterial3D.new()
	root.add_child(plain_mesh)
	var own: Array[AABB] = StaticBatch.part_boxes(plain_mesh)
	_check(own.size() == 1 and own[0] == plain_mesh.global_transform * plain_mesh.get_aabb(), "A plain mesh reports its own box")
	root.queue_free()
	await process_frame

## Floors held only to be found fold their plain pieces together at the root;
## what is held, kept or a lone piece under them stays, and plan() names
## exactly what fold() then folds, changing nothing itself.
func _still() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var box := BoxMesh.new()
	box.size = Vector3(0.4, 0.1, 0.4)
	var floors: Array[Node3D] = []
	var pieces: Array[MeshInstance3D] = []
	for f in range(2):
		var floor_node := Node3D.new()
		floor_node.position = Vector3(f * 3.0, 0.5 * f, 0)
		root.add_child(floor_node)
		floors.append(floor_node)
		for i in range(2): pieces.append(_leaf(floor_node, box, Color("c4b090"), Vector3(i, 0, 0)))
	var marker := _leaf(floors[0], box, Color("c4b090"), Vector3(0, 0, 2))
	var lone := _leaf(floors[0], box, Color("8b7964"), Vector3(0, 0, -2))
	(lone.material_override as StandardMaterial3D).roughness = 0.4
	var moving := Node3D.new()
	floors[1].add_child(moving)
	var moving_leaves: Array[MeshInstance3D] = []
	for i in range(2): moving_leaves.append(_leaf(moving, box, Color("aa9988"), Vector3(0, 1, i)))
	var kept := Node3D.new()
	floors[1].add_child(kept)
	var kept_leaves: Array[MeshInstance3D] = []
	for i in range(2): kept_leaves.append(_leaf(kept, box, Color("c4b090"), Vector3(2, 0, i)))
	var owner := Owner.new()
	owner.held = [floors[0], floors[1], marker, moving, kept]
	var options := {"containers": true, "keep": [kept], "still": floors}
	await process_frame
	var planned: Array = StaticBatch.plan(root, [owner], options)
	var planned_leaves: Array = planned.map(func(entry: Array) -> Node: return entry[0])
	var expected: Array = pieces + moving_leaves
	_check(planned.size() == expected.size() and expected.all(func(leaf: Node) -> bool: return leaf in planned_leaves), "plan() names the floors' pieces and the moving container's leaves (%d)" % planned.size())
	var where_ok := true
	for entry: Array in planned: where_ok = where_ok and entry[1] == (moving if entry[0] in moving_leaves else root)
	_check(where_ok, "plan() puts the floors' pieces at the root and a held container's leaves under it")
	_check(not root.has_meta(StaticBatch.FOLDED_META) and pieces.all(func(leaf: Node) -> bool: return leaf.is_inside_tree()), "plan() changes nothing")
	var result: Dictionary = StaticBatch.fold(root, [owner], options)
	_check(result.folded == 6 and result.batches == 2, "The still floors' pieces fold into one batch and the moving container's into its own (%s)" % str(result))
	_check(_batches(root).size() == 1 and _batches(moving).size() == 1 and _batches(floors[0]).is_empty() and _batches(floors[1]).is_empty(), "No batch goes under a still floor")
	for node: Node in [floors[0], floors[1], marker, lone, moving] + kept_leaves:
		_check(is_instance_valid(node) and node.is_inside_tree(), "Stays its own node under a still floor: " + str(node.name))
	root.queue_free()
	await process_frame

func _scripted_and_freed() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var box := BoxMesh.new()
	var named: Array[MeshInstance3D] = []
	for i in range(3): named.append(_leaf(root, box, Color("c4b090"), Vector3(i, 0, 0)))
	var keeper := Node3D.new()
	var behaviour := GDScript.new()
	behaviour.source_code = "extends Node3D\nvar watched: Node3D\n"
	behaviour.reload()
	keeper.set_script(behaviour)
	root.add_child(keeper)
	keeper.set("watched", named[0])
	var gone := Node3D.new()
	root.add_child(gone)
	var owner := Owner.new()
	owner.held = [gone]
	gone.free()
	await process_frame
	var result: Dictionary = StaticBatch.fold(root, [owner])
	_check(result.folded == 2 and result.batches == 1, "A freed node in a variable is skipped and the fold goes on (%s)" % str(result))
	_check(is_instance_valid(named[0]) and named[0].is_inside_tree(), "A leaf a scripted node under the root names stays")
	root.queue_free()
	await process_frame

## A tree whose owner and scripted node hold leaves at every depth the fold
## looks through, among many plain values, and one leaf just past it.
func _held_tree() -> Dictionary:
	var root := Node3D.new()
	get_root().add_child(root)
	var box := BoxMesh.new()
	var leaves: Dictionary = {}
	for name: String in ["deep", "too_deep", "key", "value", "watched", "plain"]:
		for twin in range(2): leaves[name + str(twin)] = _leaf(root, box, Color("c4b090"), Vector3(leaves.size(), 0, 0))
	var filler: Array = []
	for i in range(400): filler.append({"n": i, "list": [i, str(i)]})
	var owner := Owner.new()
	owner.held = [filler, [[[leaves.deep0]]], [[[[leaves.too_deep0]]]]]
	owner.by_name = {leaves.key0: 1, "nested": {"value": leaves.value0}, "filler": filler}
	var keeper := Node3D.new()
	var behaviour := GDScript.new()
	behaviour.source_code = "extends Node3D\nvar watched: Array = []\n"
	behaviour.reload()
	keeper.set_script(behaviour)
	root.add_child(keeper)
	keeper.set("watched", [filler, leaves.watched0])
	return {"root": root, "owner": owner, "leaves": leaves}

func _held_over_steps() -> void:
	var whole := _held_tree()
	var stepped := _held_tree()
	await process_frame
	var expected: Dictionary = StaticBatch.fold(whole.root, [whole.owner])
	var job := StaticBatch.start(stepped.root, [stepped.owner])
	var calls := 0
	var waiting := 0
	while not StaticBatch.step(job, 1) and calls < 100000:
		calls += 1
		if not (job.holding as Array).is_empty(): waiting += 1
	_check(waiting > 10, "What the owners hold is looked through over many steps (%d of %d)" % [waiting, calls])
	_check(job.folded == expected.folded and job.batches == expected.batches, "Stepped, the fold keeps what fold() keeps (%d leaves, %d batches; fold() %d, %d)" % [job.folded, job.batches, expected.folded, expected.batches])
	for tree: Dictionary in [whole, stepped]:
		var leaves: Dictionary = tree.leaves
		for name: String in ["deep0", "key0", "value0", "watched0"]:
			_check(is_instance_valid(leaves[name]) and (leaves[name] as Node).is_inside_tree(), "A leaf held as %s stays its own node" % name)
		for name: String in ["too_deep0", "plain0"]:
			_check(not is_instance_valid(leaves[name]) or not (leaves[name] as Node).is_inside_tree(), "A leaf named only past four levels (or not at all) folds: " + name)
		(tree.root as Node).queue_free()
	await process_frame

func _tree() -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(0, 1, 0)
	get_root().add_child(root)
	var box := BoxMesh.new()
	var sphere := SphereMesh.new()
	for i in range(30):
		var parent: Node3D = root
		if i % 3 == 0:
			parent = Node3D.new()
			parent.position = Vector3(0, i * 0.1, 0)
			root.add_child(parent)
		_leaf(parent, sphere if i % 2 == 0 else box, Color("c4b090") if i % 4 < 2 else Color("8b7964"), Vector3(i * 0.3, 0, 0))
	return root

func _steps() -> void:
	var whole := _tree()
	var stepped := _tree()
	await process_frame
	var expected: Dictionary = StaticBatch.fold(whole, [])
	var job := StaticBatch.start(stepped, [])
	var calls := 0
	while not StaticBatch.step(job, 1) and calls < 10000: calls += 1
	_check(calls > 1, "A tiny budget spreads the fold over many steps (%d)" % calls)
	_check(calls < 10000, "Every step moves the fold on, even past its budget")
	_check(job.folded == expected.folded and job.batches == expected.batches, "Stepped, the fold folds what fold() does (%d leaves, %d batches)" % [job.folded, job.batches])
	var a: Array = _batches(whole)
	var b: Array = _batches(stepped)
	var same := a.size() == b.size() and not a.is_empty()
	for i in range(mini(a.size(), b.size())): same = same and _same(_drawn(a[i].mesh, Transform3D.IDENTITY), _drawn(b[i].mesh, Transform3D.IDENTITY))
	_check(same, "Stepped, every batch draws the same triangles")
	whole.queue_free()
	stepped.queue_free()
	# A leaf that goes while the job waits keeps its group as it was.
	var root := Node3D.new()
	get_root().add_child(root)
	var box := BoxMesh.new()
	var first: Array[MeshInstance3D] = []
	for i in range(3): first.append(_leaf(root, box, Color("c4b090"), Vector3(i, 0, 0)))
	for i in range(2): (_leaf(root, box, Color("8b7964"), Vector3(i, 0, 2)).material_override as StandardMaterial3D).roughness = 0.4
	await process_frame
	var waiting := StaticBatch.start(root, [])
	while not waiting.walk.is_empty() or not waiting.owners.is_empty() or not waiting.scan.is_empty(): StaticBatch.step(waiting, 1)
	root.remove_child(first[2])
	first[2].queue_free()
	StaticBatch.step(waiting, 0)
	_check(waiting.done and waiting.folded == 2 and waiting.batches == 1, "Only the group whose leaves all remain is folded (%d leaves)" % waiting.folded)
	_check(first[0].is_inside_tree() and first[1].is_inside_tree(), "The broken group's other leaves stay")
	root.queue_free()
	await process_frame
	# A part of the tree freed between steps (a rebuilt piece) is skipped, while
	# the job looks for scripted nodes or for leaves.
	for phase: String in ["scan", "walk"]:
		var shrinking := _tree()
		await process_frame
		var partial := StaticBatch.start(shrinking, [])
		var guard := 0
		while guard < 100000 and (partial[phase] as Array).size() < 2 and not partial.done:
			StaticBatch.step(partial, 1)
			guard += 1
		var inside: Array = partial[phase]
		var doomed: Node = inside.back()[0] if inside.size() > 1 else null
		_check(doomed != null and doomed != shrinking, "The %s reached a container to free" % phase)
		if doomed != null and doomed != shrinking: doomed.free()
		StaticBatch.step(partial, 0)
		_check(partial.done and partial.folded > 0, "Freed mid-%s, the rest still folds (%d leaves)" % [phase, partial.folded])
		shrinking.queue_free()
		await process_frame
	# A root that goes ends its job.
	var lost := _tree()
	await process_frame
	var orphan := StaticBatch.start(lost, [])
	lost.queue_free()
	await process_frame
	_check(StaticBatch.step(orphan, 0), "A job whose root has gone ends")

## A world built again folds into the same groups: their batches reuse the
## meshes the first fold made this session, and a group that changed builds
## its own.
func _reuse() -> void:
	var first := _tree()
	var again := _tree()
	var moved := _tree()
	var shifted: MeshInstance3D = moved.find_children("*", "MeshInstance3D", true, false)[0]
	shifted.position += Vector3(0, 0, 0.5)
	await process_frame
	StaticBatch.fold(first, [])
	StaticBatch.fold(again, [])
	StaticBatch.fold(moved, [])
	var a: Array = _batches(first)
	var b: Array = _batches(again)
	var c: Array = _batches(moved)
	var reused := a.size() == b.size() and not a.is_empty()
	for i in range(mini(a.size(), b.size())): reused = reused and is_same(a[i].mesh, b[i].mesh)
	_check(reused, "The same tree folded again reuses every batch mesh (%d batches)" % b.size())
	var same := a.size() == b.size()
	for i in range(mini(a.size(), b.size())): same = same and _same(_drawn(a[i].mesh, Transform3D.IDENTITY), _drawn(b[i].mesh, Transform3D.IDENTITY))
	_check(same, "A reused batch draws the same triangles")
	var fresh := 0
	var drawn_moved := false
	for i in range(mini(a.size(), c.size())):
		if is_same(a[i].mesh, c[i].mesh): continue
		fresh += 1
		var drawn := _drawn(c[i].mesh, Transform3D.IDENTITY)
		drawn_moved = drawn.size() > 0 and not _same(drawn, _drawn(a[i].mesh, Transform3D.IDENTITY))
	_check(a.size() == c.size() and fresh == 1 and drawn_moved, "Only the group with a moved leaf builds a batch of its own, drawing the leaf where it now is (%d fresh)" % fresh)
	var counted := 0
	for kept: ArrayMesh in StaticBatch._kept_batches.values(): counted += kept.surface_get_array_len(0)
	_check(StaticBatch._kept_vertices == counted and counted <= StaticBatch.KEPT_VERTICES, "The kept batches stay within their vertex bound, counted exactly (%d)" % counted)
	var signature: Variant = StaticBatch._kept_batches.keys()[0]
	var kept_first: ArrayMesh = StaticBatch._kept_batches[signature]
	_check(StaticBatch._keep_batch(signature, ArrayMesh.new()) == kept_first and StaticBatch._kept_vertices == counted, "A batch built twice at once is kept once")
	for root: Node3D in [first, again, moved]: root.queue_free()
	await process_frame

func _world(key: String) -> Node3D:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	get_root().add_child(viewport)
	var world: Node3D = Registry.world_script(key).new()
	viewport.add_child(world)
	GraphicsPolicy.apply(world, {"graphics_quality": "balanced"})
	world.load_level(Registry.definition(key))
	return world

func _chapters() -> void:
	for key: String in [WISHING_WELL, Registry.FIRST_STEPS, Registry.LIGHTHOUSE]:
		var world := _world(key)
		var terrain: Node3D = world.terrain
		var held: Dictionary = {}
		StaticBatch._collect_held(world, held)
		var meshes := terrain.find_children("*", "MeshInstance3D", true, false).size()
		await process_frame
		_check(terrain.has_meta(StaticBatch.FOLDED_META) and not world.scenery_folding(), key + ": the world folds its terrain on its first frame")
		var batches := terrain.find_children("StaticBatch*", "MeshInstance3D", true, false).size()
		var after := terrain.find_children("*", "MeshInstance3D", true, false).size()
		_check(batches > 0 and after < meshes, "%s: %d meshes become %d (%d batches)" % [key, meshes, after, batches])
		var kept := true
		for id: int in held:
			var node := instance_from_id(id) as Node
			if node != null and not node.is_queued_for_deletion() and not node.is_inside_tree(): kept = false
		_check(kept, key + ": every node the world names stays in the tree")
		world.get_parent().queue_free()
		await process_frame
	# A chapter screen folds over several frames, to the same batches.
	var direct := _world(WISHING_WELL)
	await process_frame
	var expected: int = direct.terrain.find_children("StaticBatch*", "MeshInstance3D", true, false).size()
	direct.get_parent().queue_free()
	var spread := _world(WISHING_WELL)
	spread.fold_over_frames = true
	var frames := 0
	while (spread.scenery_folding() or frames == 0) and frames < 600:
		await process_frame
		frames += 1
	_check(frames > 1 and spread.terrain.find_children("StaticBatch*", "MeshInstance3D", true, false).size() == expected, "A chapter screen's world folds over %d frames to the same %d batches" % [frames, expected])
	spread.get_parent().queue_free()
	await _tide()
	# A raised floor fades and returns with its batches (kit/cutaway.gd).
	var house := _world(HOUSE)
	await process_frame
	var raised: Node3D = house._upper_islands[0] if not house._upper_islands.is_empty() else null
	var faded: Array = _batches(raised) if raised != null else []
	_check(not faded.is_empty(), "A raised floor's leaves batch under it")
	if raised != null:
		house._set_cutaway(raised, true)
		var see_through := true
		for batch: MeshInstance3D in faded: see_through = see_through and (batch.material_override as StandardMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
		_check(see_through, "Fading the raised floor fades its batches")
		house._set_cutaway(raised, false)
		var opaque := true
		for batch: MeshInstance3D in faded: opaque = opaque and (batch.material_override as StandardMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
		_check(opaque, "and brings them back")
	house.get_parent().queue_free()
	await _fades_and_folds()
	# A journey's bubbles weigh the same scenery boxes folded and unfolded.
	StaticBatch.enabled = false
	var journey := _world(LONG_WAY_HOME)
	await process_frame
	journey._gather_scenery()
	var unfolded: Dictionary = journey._sceneries.duplicate()
	journey._sceneries.clear()
	StaticBatch.enabled = true
	journey._fold_static_scenery()
	_check(journey.terrain.has_meta(StaticBatch.FOLDED_META), "The journey world folded")
	journey._gather_scenery()
	var described := func(box: AABB) -> String: return "%.3f %.3f %.3f %.3f %.3f %.3f" % [box.position.x, box.position.y, box.position.z, box.size.x, box.size.y, box.size.z]
	var matched: bool = unfolded.size() == journey._sceneries.size() and unfolded.size() > 1
	for bubble: Variant in unfolded:
		var old: Array = unfolded[bubble]
		var now: Array = journey._sceneries.get(bubble, [])
		var left: Array = old.map(described)
		var right: Array = now.map(described)
		left.sort()
		right.sort()
		matched = matched and left == right
	_check(matched, "Bubbles weigh the same scenery boxes once the world is folded (%d bubbles)" % unfolded.size())
	journey.get_parent().queue_free()
	await process_frame

## Every node a world's variables name; what it keeps whole; and everything
## under what it keeps.
func _under_held(world: Node3D) -> Dictionary:
	var held: Dictionary = {}
	StaticBatch._collect_held(world, held)
	var kept: Dictionary = {}
	for node: Node in world._static_keep(): kept[node.get_instance_id()] = true
	var under: Dictionary = {}
	for id: int in kept:
		var node := instance_from_id(id) as Node
		if node == null or not world.terrain.is_ancestor_of(node): continue
		under[id] = true
		for child: Node in node.find_children("*", "", true, false): under[child.get_instance_id()] = true
	for id: int in held.keys():
		var node := instance_from_id(id) as Node
		if node == null or not world.terrain.is_ancestor_of(node): held.erase(id)
	return {"held": held, "kept": kept, "kept_under": under}

func _tide_state(sim: RefCounted, controls: Dictionary, bridges: Dictionary = {}, entered: Array = []) -> Dictionary:
	var state: Dictionary = sim.snapshot().duplicate(true)
	for id: String in controls: state.controls[id] = controls[id]
	for id: String in bridges: state.bridges[id] = bridges[id]
	if not entered.is_empty(): state["route_progress"] = {"entered_routes": entered}
	return state

## A world's every named node and every piece its terrain draws
## (tests/fold_look.gd).
func _named_look(world: Node3D) -> Array:
	return FoldLook.look(world)

## The batches `terrain`'s own fold made: not those a piece folds into
## itself as it is built (a pad's planks, under its own folded root).
func _terrain_batches(terrain: Node3D) -> Array:
	return terrain.find_children("StaticBatch*", "MeshInstance3D", true, false).filter(func(batch: Node) -> bool:
		var up := batch.get_parent()
		while up != null and up != terrain:
			if up.has_meta(StaticBatch.FOLDED_META): return false
			up = up.get_parent()
		return true)

func _tide() -> void:
	var Simulation: Script = Registry.simulation_script(TURN_OF_THE_TIDE)
	var Journey: Script = load("res://core/journey/stage_catalog.gd")
	var level: Dictionary = Registry.definition(TURN_OF_THE_TIDE)
	for index in range(level.stages.size()):
		var tide := _world(TURN_OF_THE_TIDE)
		tide.show_stage(level.stages[index])
		var before: Dictionary = _under_held(tide)
		var meshes: int = tide.terrain.find_children("*", "MeshInstance3D", true, false).size()
		for i in range(2): await process_frame
		var name := "Turn of the Tide stage %d" % (index + 1)
		var batches: Array = _terrain_batches(tide.terrain)
		var after: int = tide.terrain.find_children("*", "MeshInstance3D", true, false).size()
		_check(tide.terrain.has_meta(StaticBatch.FOLDED_META) and batches.size() > 0 and after < meshes, "%s folds: %d meshes become %d (%d batches)" % [name, meshes, after, batches.size()])
		var kept := true
		for id: int in before.held.keys() + before.kept_under.keys():
			var node := instance_from_id(id) as Node
			if node == null or not node.is_inside_tree(): kept = false
		_check(kept, name + ": every named node, and everything under what the tide moves, stays as built")
		var clear := true
		for batch: Node in batches:
			var up := batch.get_parent()
			while up != null and up != tide.terrain:
				if before.kept.has(up.get_instance_id()): clear = false
				up = up.get_parent()
		_check(clear, name + ": no batch sits under anything the tide moves, at any depth")
		var floors := 0
		for batch: Node in batches:
			if batch.get_parent() == tide.terrain: floors += 1
		_check(floors > 0, name + ": the floors' plain pieces fold together at the terrain (%d batches there)" % floors)
		if index == 0:
			# A kept node freed before the next fold is skipped, never asked its type.
			var gone := Node3D.new()
			tide._boats.append(gone)
			gone.free()
			var keep: Array = tide._static_keep()
			_check(not keep.is_empty() and keep.all(func(node: Variant) -> bool: return is_instance_valid(node)), name + ": a freed kept node is left out of the next fold's keep list")
			tide._boats.pop_back()
		tide.get_parent().queue_free()
		await process_frame
	# The same states on an unfolded and a folded world look the same where
	# anything changes: the second stage with every tide, basin and chamber,
	# a crossing kept, ghosts shown, and back.
	var checkpoint: Dictionary = Journey.initial_checkpoint(level)
	checkpoint.stage_index = 1
	checkpoint.completed_stage_id = str(level.stages[0].id)
	checkpoint.next_stage_id = str(level.stages[1].id)
	checkpoint.mechanisms.latched_bridges = ["sand-1", "slipway"]
	var sim: RefCounted = Simulation.new()
	sim.simulation_version = Registry.preferred_rules(TURN_OF_THE_TIDE)
	sim._reset_trusted(level, str(level.stages[1].id), checkpoint, {}, "a")
	var plain := _world(TURN_OF_THE_TIDE)
	var folded := _world(TURN_OF_THE_TIDE)
	for world: Node3D in [plain, folded]:
		world.reduced_motion = true
		world.show_stage(level.stages[1])
		world.present_history(checkpoint)
	# The plain world is marked as folded, so it never folds (as in
	# test_fold_present), and runs like the folded one until both have
	# finished their scenery, its floors' grounding included.
	plain.terrain.set_meta(StaticBatch.FOLDED_META, true)
	var settle := 0
	while (settle < 2 or plain.scenery_settling() or folded.scenery_settling()) and settle < 600:
		await process_frame
		settle += 1
	_check(_terrain_batches(plain.terrain).is_empty() and folded.terrain.has_meta(StaticBatch.FOLDED_META) and not _terrain_batches(folded.terrain).is_empty(), "One world stays unfolded to compare against")
	# From here both only present, frame for frame alike.
	plain.process_mode = Node.PROCESS_MODE_DISABLED
	folded.process_mode = Node.PROCESS_MODE_DISABLED
	var routes: Array = []
	for route: Dictionary in level.bridges: routes.append(str(route.id))
	var states: Array = []
	for tide_value: String in ["low", "half", "high"]:
		for basin: String in ["shut", "low", "half", "high"]:
			states.append(_tide_state(sim, {"tide": tide_value, "basin": basin, "chamber": tide_value}))
	var open: Dictionary = {}
	for id: String in routes: open[id] = true
	states.append(_tide_state(sim, {"tide": "high", "basin": "low"}, open, routes.slice(0, 4)))
	states.append(_tide_state(sim, {"tide": "low", "basin": "high"}))
	states.append(sim.snapshot())
	var same := true
	var where := ""
	var marks_same := true
	for state: Dictionary in states:
		plain.present(state, true)
		folded.present(state, true)
		# Bubble placement: the scenery marks (wheels,
		# knobs, pads) and every bubble's lift come out the same.
		for world: Node3D in [plain, folded]:
			world._lift_bubbles()
			world._clear_scenery()
		var lifts := func(world: Node3D) -> Array: return world._bubbles.map(func(bubble: Object) -> float: return bubble.lift if is_instance_valid(bubble) else -1.0)
		if plain._scenery_marks.slice(0, plain._scenery_mark_count) != folded._scenery_marks.slice(0, folded._scenery_mark_count) or lifts.call(plain) != lifts.call(folded) or plain.scenery_backstop != folded.scenery_backstop: marks_same = false
		var a := _named_look(plain)
		var b := _named_look(folded)
		if a != b:
			same = false
			where = str(state.controls)
			for row: String in a:
				if row not in b: print("  unfolded only: ", row)
			for row: String in b:
				if row not in a: print("  folded only: ", row)
	_check(same, "Every tide, basin, kept crossing and ghost looks the same folded and unfolded " + where)
	_check(marks_same, "Bubbles weigh the same wheel, knob and pad marks and lift alike, folded or not")
	plain.get_parent().queue_free()
	folded.get_parent().queue_free()
	await process_frame
