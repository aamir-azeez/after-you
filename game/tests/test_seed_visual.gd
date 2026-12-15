extends SceneTree
## Every world that draws a seed builds it through SeedVisual, leaves included.
const Registry = preload("res://services/chapter_registry.gd")
const SeedVisual = preload("res://presentation/seed_visual.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const IslandWorld = preload("res://presentation/island_world.gd")
const HomeLayout = preload("res://presentation/home_layout.gd")
const Index = preload("res://content/chapters/index.gd")
## Families whose worlds carry the seed. Every other world carries a lens or a ball.
const SEEDED_FAMILIES := ["relay", "first-steps"]
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_builder()
	for key: String in Registry.keys():
		var world: Node3D = Registry.world_script(key).new()
		root.add_child(world)
		world.set_process(false)
		world.load_level(Registry.definition(key))
		world.show_stage(Registry.definition(key).stages[0])
		if Index.data(key).family in SEEDED_FAMILIES: _check_seeded(world, key)
		elif "seed" in Index.data(key).piece_styles.values():
			# A carried item in the "seed" style (kit/pieces/carried_item.gd) is the shared seed too.
			var seeds := _seeds(world)
			_check(not seeds.is_empty() and seeds.all(func(found: Node) -> bool: return SeedVisual.leaves(found).size() == SeedVisual.LEAF_COUNT), "A carried seed comes from the shared builder, leaves and all: " + key)
		else: _check(world.seed == null and _seeds(world).is_empty(), "A seedless chapter draws no seed: " + key)
		world.free()
	var island := IslandWorld.new()
	root.add_child(island)
	island.set_process(false)
	island.load_level(HomeLayout.LEVEL)
	_check_seeded(island, "Home")
	island.free()
	await process_frame
	print("AFTER YOU SEED VISUAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check_builder() -> void:
	var host := IslandWorld.new()
	root.add_child(host)
	var parent := Node3D.new()
	host.add_child(parent)
	var body := SeedVisual.create(SeedVisual.BODY_HALF_HEIGHT, Color("efba73"), Vector3(0, 0.27, 0), parent)
	var shape := body.mesh as SphereMesh
	var leaves := SeedVisual.leaves(body)
	_check(body.has_meta(SeedVisual.META) and body.scale == Vector3.ONE and is_equal_approx(shape.radius, SeedVisual.BODY_RADIUS) and is_equal_approx(shape.height, 0.576), "At keepsake size the body matches the icon seed")
	var stem := body.get_node_or_null("SeedStem") as MeshInstance3D
	var glow := body.get_node_or_null("SeedGlow") as MeshInstance3D
	_check(leaves.size() == SeedVisual.LEAF_COUNT and leaves[0].position.is_equal_approx(SeedVisual.LEAF_AT) and stem != null and stem.position.y > 0.0, "The leaf sits on a stem above the body, as in the icon")
	_check(glow != null and (glow.material_override as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and is_equal_approx((glow.material_override as StandardMaterial3D).albedo_color.a, SeedVisual.GLOW_ALPHA), "The seed carries a soft unshaded glow")
	SeedVisual.tint_glow(body, Color("91d6c6"))
	_check(Color((glow.material_override as StandardMaterial3D).albedo_color, 1.0) == Color("91d6c6"), "The glow follows the carry colour")
	var upright := true
	for leaf: MeshInstance3D in leaves:
		upright = upright and leaf.position.y > 0.0 and absf(leaf.rotation.z) < 0.7 and is_zero_approx(leaf.rotation.x) and is_zero_approx(leaf.rotation.y)
		upright = upright and leaf.material_override != body.material_override
	_check(upright, "Leaves point up from the body and keep their own green material")
	# A lean seed (the Bell Arch keepsake's): the same shape and leaf, no glow, the kit's shared look, far fewer faces.
	var lean := SeedVisual.create(0.12, Color("91d6c6"), Vector3.ZERO, parent, true)
	_check(lean.get_node_or_null("SeedGlow") == null and SeedVisual.leaves(lean).size() == SeedVisual.LEAF_COUNT and Primitives.is_shared(lean.material_override), "A lean seed has its leaf, no glow and a shared look")
	var faces := func(node: Node) -> int: return node.find_children("*", "MeshInstance3D", true, false).reduce(func(sum: int, found: Node) -> int: return sum + (found as MeshInstance3D).mesh.get_faces().size() / 3, 0) + (node as MeshInstance3D).mesh.get_faces().size() / 3
	_check(faces.call(lean) * 3 < faces.call(body), "A lean seed draws about a quarter of the faces: %d against %d" % [faces.call(lean), faces.call(body)])
	var small := SeedVisual.create(0.13, Color("ffda83"), Vector3.ZERO, parent)
	_check(is_equal_approx((small.mesh as SphereMesh).height, 0.26), "A gameplay seed keeps the old seed's vertical size")
	(small.material_override as StandardMaterial3D).albedo_color = Color("91d6c6")
	var leaf_material := SeedVisual.leaves(small)[0].material_override as StandardMaterial3D
	_check(leaf_material.albedo_color == SeedVisual.LEAF, "Carry colour changes the body only, never the leaves")
	host.free()

func _check_seeded(world: Node3D, label: String) -> void:
	_check(world.seed is MeshInstance3D and world.seed.has_meta(SeedVisual.META), "The world's seed comes from the shared builder: " + label)
	_check(SeedVisual.leaves(world.seed).size() == SeedVisual.LEAF_COUNT, "The world's seed has its leaves: " + label)
	var carried := 0
	var leafed := true
	for found: Node in _seeds(world):
		leafed = leafed and SeedVisual.leaves(found).size() == SeedVisual.LEAF_COUNT
		# The First Light keepsake landmark is the same seed on its pedestal.
		if not (is_instance_valid(world.keepsake_landmark) and world.keepsake_landmark.is_ancestor_of(found)): carried += 1
	_check(carried == 1 and leafed, "The world draws one gameplay seed and every seed it shows is leafed: " + label)

func _seeds(node: Node) -> Array[Node]:
	var found: Array[Node] = []
	if node.has_meta(SeedVisual.META): found.append(node)
	for child: Node in node.get_children(): found.append_array(_seeds(child))
	return found

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
