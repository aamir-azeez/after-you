extends SceneTree
## How the water looks (presentation/kit/water_look.gd), on Turn of the Tide
## and on a bare host with every add-on switched off:
## - every body and walled stub's flood draws with the water shader; still
##   water that shows its floor has a seabed sheet in the dressing's style,
##   laid only under its own water; water whose level moves (the harbour, the
##   chamber) reads deep and has none, nor has the open sea ("floor": false);
## - how deep it reads follows the shown level, and the edge map
##   follows it: the stepping stones stand in the water at low and are under
##   it at high, and open water reads open;
## - rings spread from the moored boats and from a pip on a stepping stone at
##   half (or wading on one at high), never from a pip on a quay, a terrace
##   or a jetty at any level, at
##   most GraphicsPolicy.water_rings() spots, written only when they change;
## - the clock moves only in advance() and holds under Reduce motion;
## - with the block's add-ons off, or no floor, rings or lamps, nothing is
##   built for them and nothing fails;
## - every seabed style makes its own material of the seabed shader, drawn
##   from the plan (its sheet carries no UVs, so it never repeats a tile), its
##   detail following the quality as the water's does; nothing in the
##   simulation reads the look.
const TideCatalog = preload("res://core/journey/stage_catalog.gd")
const JourneyCatalog = preload("res://core/journey/stage_catalog.gd")
const World = preload("res://presentation/tide_world.gd")
const WaterBodies = preload("res://presentation/kit/water_bodies.gd")
const WaterLook = preload("res://presentation/kit/water_look.gd")
const Looks = preload("res://content/water/looks.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const Dressing = preload("res://content/dressing/catalog.gd")
const FallsCurtain = preload("res://presentation/kit/pieces/falls_curtain.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const SHADER := preload("res://presentation/kit/water_surface.gdshader")
var checks := 0
var failures := 0

## The least a host of the water kit gives it.
class BareHost extends Node3D:
	var terrain: Node3D
	var chapter_definition := {"islands": [], "bridges": [], "stairs": [], "stages": []}
	var reduced_motion := false
	var dressing := {}
	func _init() -> void:
		terrain = Node3D.new()
		add_child(terrain)
	func _build_step() -> void:
		pass

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var level := TideCatalog.definition("turn-of-the-tide@3")
	await _tide(level)
	await _bare()
	_falls_shelf()
	_styles()
	_policy()
	_visual_only()
	print("WATER LOOK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _tide(level: Dictionary) -> void:
	var checkpoint := JourneyCatalog.initial_checkpoint(level)
	var world: Node3D = World.new()
	root.add_child(world)
	world.reduced_motion = true
	world.set_process(false)
	world.load_level(level)
	world.show_stage(level.stages[0])
	world.present_history(checkpoint)
	var waters: WaterBodies = world.waters
	var look: WaterLook = waters.look
	for id: String in waters.bodies:
		var sheet := (waters.bodies[id] as Node3D).get_node("Water") as MeshInstance3D
		var material := sheet.material_override as ShaderMaterial
		_check(material != null and material.shader == SHADER, "Water body %s draws with the water shader" % id)
	for flood: Dictionary in waters.floods.values():
		var fill := (flood.node as Node3D).get_child(0) as MeshInstance3D
		_check((fill.material_override as ShaderMaterial).shader == SHADER and (fill.material_override as ShaderMaterial).get_shader_parameter(&"edges") == WaterLook.open_texture(), "A walled stub's flood draws as water with no edge map")
	# The harbour and the chamber rise and fall with their wheels, so they read
	# deep at every level and draw no seabed (Looks.MOVING_DEPTH): nothing
	# standing in them shows its foot as the tide moves.
	for id: String in ["harbour", "chamber"]:
		var lowest: float = waters.levels_of(id).values().min()
		_check(look.bodies[id].bed == null and _param(waters, id, &"floor_on") == 0.0 and is_equal_approx(waters.deep_floor(id), lowest - Looks.MOVING_DEPTH), "%s moves with the tide, so it reads deep and shows no seabed" % id)
	_check(look.bodies.sea.bed == null and _param(waters, "sea", &"floor_on") == 0.0, "The open sea switches its floor off: no seabed, its tint only")
	# Depth and edges follow the level.
	var harbour := "harbour"
	_check(is_equal_approx(_param(waters, harbour, &"depth_m"), waters.rest_level(harbour) - waters.deep_floor(harbour)), "The harbour reads as deep as its level stands over its deep floor")
	var low_map: Variant = _param(waters, harbour, &"edges")
	var stone := _stone(world)
	var stones := Vector2(stone.x, stone.y)
	var maps: Dictionary = look.bodies[harbour].maps
	_check(maps.size() == 3, "The harbour keeps an edge map for each of its levels")
	_check(stones.is_finite(), "A stepping stone stands in the harbour")
	if stones.is_finite():
		_check(_rim(maps.low, stone) > 0.35 and _rim(maps.high, stone) < 0.1, "The stepping stones stand in the water at low (their rims are edges) and lie under it at high: %.2f, %.2f" % [_rim(maps.low, stone), _rim(maps.high, stone)])
	var open := _open_spot(maps.high)
	_check(open.is_finite() and WaterLook._solid_at(maps.high, open) < 0.05, "Open water reads open in the edge map")
	waters.set_level(harbour, float(waters.levels_of(harbour).high), true)
	_check(is_equal_approx(_param(waters, harbour, &"depth_m"), float(waters.levels_of(harbour).high) - waters.deep_floor(harbour)) and _param(waters, harbour, &"edges") != low_map, "At high the harbour reads deeper and its edges follow the high ones")
	waters.set_level(harbour, float(waters.levels_of(harbour).low), true)
	# Rings: the moored boats ride the water.
	look.present()
	var spots := look.ring_spots()
	var boats := 0
	for boat: Node3D in world._boats:
		for spot: Vector4 in spots:
			if Vector2(spot.x, spot.y).distance_to(Vector2(boat.position.x, boat.position.z)) < 0.06: boats += 1
	_check(world._boats.size() > 0 and boats == world._boats.size(), "Rings spread from every moored boat (%d of %d)" % [boats, world._boats.size()])
	_check(_param(waters, harbour, &"ring_count") == spots.size(), "The harbour's shader gets the ring spots")
	var written: Variant = _param(waters, harbour, &"rings")
	look.present()
	_check(is_same(_param(waters, harbour, &"rings"), written), "Spots that did not change are not written again")
	# A pip spreads rings only in or on the water: on a stepping stone at half
	# (the board's frame), whose top stands as far above the water as the
	# terrace floor beside it, or wading on one under the water at high. Never
	# on a quay or a terrace beside the water or on a jetty over it, at any
	# level; far above the water, none.
	var pip: Node3D = world.actors.values()[0]
	var kept := pip.global_position
	var top := _stone_top(world)
	# Spots (cm) just inside each floor's edge, open harbour within reach.
	var dry := {"on the west quay beside the water": [-132, -254, _height(level, "w-quay")],
		"on the west terrace beside the water": [-132, 100, _height(level, "w-terrace")],
		"on the first jetty over the water": [-64, -352, _height(level, "jetty-1")]}
	for value: String in ["low", "half", "high"]:
		waters.set_level(harbour, float(waters.levels_of(harbour)[value]), true)
		pip.global_position = kept + Vector3(0, 5.0, 0)
		look.present()
		var none := look.ring_spots().size()
		for where: String in dry:
			var at: Array = dry[where]
			pip.global_position = world.terrain.to_global(Vector3(at[0] / 100.0, at[2], at[1] / 100.0))
			look.present()
			_check(look.ring_spots().size() == none, "A pip %s at %s spreads no rings: %s" % [where, value, look.ring_spots()])
		pip.global_position = world.terrain.to_global(Vector3(stones.x, top, stones.y)) if stones.is_finite() else kept
		look.present()
		var on_stone := false
		for spot: Vector4 in look.ring_spots(): on_stone = on_stone or Vector2(spot.x, spot.y).distance_to(stones) < 0.06
		# At high the stones lie under the water, so a pip on one wades.
		if value == "low": _check(not on_stone, "A pip on a stepping stone at low, far above the water, spreads none")
		# A pip's rings come before a still prop's, so with every spot taken one of those gives way.
		else: _check(look.ring_spots().size() == mini(none + 1, look._spots.size()) and on_stone, "A pip on a stepping stone at %s spreads rings: %s" % [value, look.ring_spots()])
	pip.global_position = kept + Vector3(0, 5.0, 0)
	look.present()
	_check(look.ring_spots().size() == spots.size(), "A pip far above the water spreads none")
	pip.global_position = kept
	waters.set_level(harbour, float(waters.levels_of(harbour).low), true)
	# The low quality draws at most four spots.
	world.apply_graphics_quality("low")
	look.present()
	_check(look.ring_spots().size() <= 4 and _param(waters, harbour, &"detail") == 0.0, "Low draws one ripple layer and at most four ring spots")
	world.apply_graphics_quality("balanced")
	look.present()
	_check(_param(waters, harbour, &"detail") == 1.0, "Balanced draws both ripple layers again")
	# The clock moves only with the world, never under Reduce motion.
	var before := look.clock
	waters.advance(0.5)
	_check(look.clock == before, "Under Reduce motion the water holds still")
	world.reduced_motion = false
	waters.advance(0.5)
	_check(is_equal_approx(look.clock, before + 0.5) and is_equal_approx(_param(waters, harbour, &"clock"), look.clock), "The water's clock moves with the world's frames")
	# Dusk warms the glints by the lamps.
	_check(_param(waters, harbour, &"warm") == float(preload("res://presentation/kit/look.gd").preset(world.look_name()).get("glints", 0.0)), "The glints are as warm as the light says")
	_check(int(_param(waters, harbour, &"lamp_count")) > 0, "The harbour's lamps warm the glints near them")
	world.queue_free()
	await process_frame

## A stepping stone in the harbour: its middle (terrain metres) and its
## radius, or NaN.
func _stone(world: Node3D) -> Vector3:
	for node: Node in world.terrain.find_children("SteppingStone*", "MeshInstance3D", true, false):
		var stone := node as MeshInstance3D
		if not stone.is_visible_in_tree() and not stone.visible: continue
		var at: Vector3 = world.terrain.to_local(stone.global_position)
		if world.waters.body_of([int(at.x * 100.0) - 1, int(at.z * 100.0) - 1, int(at.x * 100.0) + 1, int(at.z * 100.0) + 1]) != "harbour": continue
		var size := (stone.mesh as BoxMesh).size
		return Vector3(at.x, at.z, minf(size.x, size.z) * 0.5)
	return Vector3(NAN, NAN, NAN)

## The top (terrain metres) of the stepping stone _stone() finds, or NaN.
func _stone_top(world: Node3D) -> float:
	var found := _stone(world)
	for node: Node in world.terrain.find_children("SteppingStone*", "MeshInstance3D", true, false):
		var stone := node as MeshInstance3D
		var at: Vector3 = world.terrain.to_local(stone.global_position)
		if Vector2(at.x, at.z).distance_to(Vector2(found.x, found.y)) < 0.01: return at.y + (stone.mesh as BoxMesh).size.y * 0.5
	return NAN

## A floor or crossing's walking height (metres) in the definition.
func _height(level: Dictionary, id: String) -> float:
	for item: Dictionary in level.islands + level.bridges:
		if item.id == id: return float(item.get("height_cm", 0)) / 100.0
	return NAN

## The most solid share round a stone's rim in a map.
func _rim(map: Dictionary, stone: Vector3) -> float:
	var most := 0.0
	for k in range(8):
		var angle := TAU * float(k) / 8.0
		most = maxf(most, WaterLook._solid_at(map, Vector2(stone.x, stone.y) + Vector2(cos(angle), sin(angle)) * stone.z))
	return most

func _open_spot(map: Dictionary) -> Vector2:
	var image: Image = map.image
	var rect: Vector4 = map.rect
	for j in range(image.get_height()):
		for i in range(image.get_width()):
			if image.get_pixel(i, j).r == 0.0:
				var ok := true
				for dj in range(-2, 3):
					for di in range(-2, 3):
						ok = ok and image.get_pixel(clampi(i + di, 0, image.get_width() - 1), clampi(j + dj, 0, image.get_height() - 1)).r == 0.0
				if ok: return Vector2(rect.x + (i + 0.5) * rect.z / image.get_width(), rect.y + (j + 0.5) * rect.w / image.get_height())
	return Vector2(NAN, NAN)

func _param(waters: WaterBodies, id: String, name: StringName) -> Variant:
	var sheet := (waters.bodies[id] as Node3D).get_node("Water") as MeshInstance3D
	return (sheet.material_override as ShaderMaterial).get_shader_parameter(name)

## A water block with every add-on off, on a host with no dressing, lamps or pips.
func _bare() -> void:
	var host := BareHost.new()
	root.add_child(host)
	var block := {"seabed": -0.5, "rate": 1.0, "wall_top": 0.4, "inset": 0, "bounds": [-500, -500, 500, 500],
		"bodies": [{"id": "pond", "node": "Pond", "selector": "", "rest": "still", "rects": [[-300, -200, 300, 200]], "levels": {"still": 0.0}, "color": Color(0.3, 0.5, 0.5, 0.85)}],
		"marks": {}, "stone": Color.GRAY, "coping": Color.GRAY, "pit_floor": Color.GRAY, "plinth": Color.GRAY, "fender": Color.GRAY, "piers": [],
		"look": {"floor": false, "rings": false, "sparkles": false}}
	var waters := WaterBodies.new(host)
	waters.start({}, block)
	await waters.build_bodies()
	await waters.look.build_edges(waters.bodies)
	var pond: Node3D = waters.bodies.pond
	var material := (pond.get_node("Water") as MeshInstance3D).material_override as ShaderMaterial
	_check(waters.look.bodies.pond.bed == null and host.terrain.find_children("Seabed", "", true, false).is_empty() and material.get_shader_parameter(&"floor_on") == 0.0 and material.get_shader_parameter(&"sparkles") == 0.0, "A block that switches its add-ons off builds no seabed and draws no glints")
	var boat := Node3D.new()
	host.terrain.add_child(boat)
	waters.ripple_from(boat)
	waters.occupy(PackedVector2Array(), {}, true)
	_check(int(material.get_shader_parameter(&"ring_count")) == 0, "A block with rings off draws none, even with a float on it")
	_check(int(material.get_shader_parameter(&"lamp_count")) == 0, "No dressing, no lamps: the glints stay cool")
	_check(WaterLook._solid_at(waters.look.bodies.pond.maps.still, Vector2.ZERO) < 0.05, "The middle of a plain pond reads open water")
	waters.advance(0.25)
	_check(is_equal_approx(waters.look.clock, 0.25), "A bare host's water still moves with its frames")
	# Turned back on with no floor under the dressing: the default sand.
	block.look = {}
	waters.start({}, block)
	await waters.build_bodies()
	_check(waters.look.bodies.pond.bed != null and waters.look.bodies.pond.bed.material_override == WaterLook.bed_material(Looks.DEFAULT_SEABED), "With no seabed pick, a floor shows the default sand")
	# Still water shows its seabed just above its floor, over its own water only,
	# drawn from the plan with no tile repeating.
	var bed: MeshInstance3D = waters.look.bodies.pond.bed
	if bed != null:
		var verts: PackedVector3Array = bed.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var outside := 0
		for index in range(0, verts.size(), 3):
			var middle := (verts[index] + verts[index + 1] + verts[index + 2]) / 3.0 * 100.0
			if not WaterBodies.covered(middle.x, middle.z, block.bodies[0].rects): outside += 1
		_check(is_equal_approx(bed.position.y, float(block.seabed) + WaterLook.BED_LIFT) and outside == 0 and bed.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] == null, "Still water's seabed lies just above its floor, under its own water, with no UVs (%d outside)" % outside)
	# Water whose level moves reads deep and draws none.
	block.bodies[0].levels = {"still": 0.0, "up": 0.3}
	waters.start({}, block)
	await waters.build_bodies()
	_check(waters.look.bodies.pond.bed == null and is_equal_approx(waters.deep_floor("pond"), -Looks.MOVING_DEPTH), "Water whose level moves draws no seabed and reads deep")
	host.queue_free()
	await process_frame

func _styles() -> void:
	var seen := {}
	for style: String in Looks.SEABEDS:
		var material := WaterLook.bed_material(style)
		var stones := int(material.get_shader_parameter(&"stone_count"))
		var density := float(material.get_shader_parameter(&"density"))
		_check(material.shader == WaterLook.BED_SHADER and stones == (Looks.SEABEDS[style].stones as Array).size() and stones >= 1 and stones <= 5 and density > 0.0 and density <= 1.0, "Seabed style %s draws with the seabed shader, its pebbles in 1 to 5 colours" % style)
		seen[material] = true
	_check(seen.size() == Looks.SEABEDS.size(), "Each seabed style looks its own")
	_check(Looks.SEABEDS.keys() == preload("res://content/dressing/prop_styles.gd").SLOTS.seabed.keys(), "The seabed look slot offers exactly the styles the water has")

func _policy() -> void:
	_check(GraphicsPolicy.water_rings("low") == 4 and GraphicsPolicy.water_rings("balanced") == 8 and GraphicsPolicy.water_rings("high") == 8, "Low draws four ring spots, the rest eight")
	_check(not GraphicsPolicy.water_detail("low") and GraphicsPolicy.water_detail("balanced"), "Low leaves out the second ripple layer")

## Nothing in the simulation, recordings or checkpoints reads the look.
func _visual_only() -> void:
	var found: Array = []
	for folder: String in ["res://core", "res://services"]:
		_walk(folder, found)
	_check(found.is_empty(), "Only presentation reads the water look: %s" % [found])

func _walk(path: String, found: Array) -> void:
	for name: String in DirAccess.get_directories_at(path): _walk(path.path_join(name), found)
	for name: String in DirAccess.get_files_at(path):
		if not name.ends_with(".gd"): continue
		var source := FileAccess.get_file_as_string(path.path_join(name))
		if "load(\"res://presentation/kit/water_look.gd\")" in source or "load(\"res://content/water/looks.gd\")" in source: found.append(path.path_join(name))

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)

## The rock shelf behind the falls, short and as long as a path: no moss drape is
## stretched across (a flat blade over air or water), the plain core stays inside
## the courses of the gorge's rock, and what stands at the path's level is marked
## for the contact shadow.
func _falls_shelf() -> void:
	for span: float in [8.0, 26.0]:
		var host := Node3D.new()
		root.add_child(host)
		FallsCurtain.build(Rect2(0, 0, span, 3.0), 0.0, host, -1.0)
		var blades := 0
		var drapes := 0
		var walk: Array[Node] = [host]
		while not walk.is_empty():
			var node: Node = walk.pop_back()
			walk.append_array(node.get_children())
			if not node is MeshInstance3D or not str(node.name).begins_with("moss"): continue
			drapes += 1
			var stretch := Vector3.ONE
			var up: Node = node
			while up != host.get_parent() and up is Node3D:
				stretch *= (up as Node3D).scale
				up = up.get_parent()
			if stretch.x / stretch.y > 1.5 or stretch.x / stretch.y < 1.0 / 1.5 or stretch.z / stretch.y > 1.5 or stretch.z / stretch.y < 1.0 / 1.5: blades += 1
		_check(drapes > 0 and blades == 0, "A %.0f m shelf's moss is never stretched into a flat blade: %d of %d drapes" % [span, blades, drapes])
		var shelf: Node = host.find_child("ShelfFace", true, false)
		_check(shelf != null and shelf.is_in_group(ContactShadows.GROUP), "A %.0f m shelf's face is marked for the contact shadow" % span)
		var rock: Node = host.find_child("ShelfRock", true, false)
		var boxes := 0
		if rock != null:
			for part: Node in rock.get_children():
				if part is MeshInstance3D and (part as MeshInstance3D).mesh is BoxMesh: boxes += 1
		_check(rock != null and boxes == 1 and rock.find_children("*", "MeshInstance3D", true, false).size() > 10, "A %.0f m shelf's rock is the gorge's courses round one plain core, not a bare box: %d boxes, %d parts" % [span, boxes, rock.find_children("*", "MeshInstance3D", true, false).size() if rock != null else 0])
		host.queue_free()
