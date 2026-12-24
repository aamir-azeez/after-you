extends RefCounted
## Concept only (train/story-places-proto, never landed): the places the story
## script names that no level shows yet, built onto a level for one capture
## shot (capture preset "level", field "kit"). kit.what: "ropes", "stream",
## "sea" or "pink".

const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const WaterLook = preload("res://presentation/kit/water_look.gd")
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const FallsWater := preload("res://presentation/kit/falls_water.gdshader")
const CarriedItem = preload("res://presentation/kit/pieces/carried_item.gd")
const PipWear = preload("res://presentation/kit/pip_wear_kit.gd")

const SCHOOL := "res://assets/models/school_house.glb"
const ROPE_COLORS := {"rope": Color("a87b45"), "trim": Color("c9664a")}
const ROPE_X := 0.53
const ROPE_TOP := 1.56
const ROPE_END := 0.78
const PINK := Color("e2779c")

static func capture(world: Node3D, key: String, _stage_id: String, kit: Dictionary) -> Node:
	var holder := Node3D.new()
	holder.name = "StoryPlaces"
	world.terrain.add_child(holder)
	match str(kit.what):
		"ropes": _ropes(world)
		"stream": _stream(world, holder, key)
		"sea": _sea(holder)
		"pink": _pink(world)
	return holder

static func _ropes(world: Node3D) -> void:
	var found: Array = world.terrain.find_children("CourtBell*", "Node3D", true, false)
	print("KIT ropes on %d bells" % found.size())
	for bell: Node3D in found:
		for side: float in [-1.0, 1.0]:
			var rope := Models.moving(SCHOOL, "school_rope", ROPE_COLORS, bell)
			rope.position = Vector3(side * ROPE_X, ROPE_TOP, 0.0)
			rope.scale = Vector3(1.5, (ROPE_TOP - ROPE_END) / 2.1, 2.0)

## The pink of the book: every navy part of a pipsport under `root`.
static func _pink(root: Node) -> void:
	var count := 0
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var material: Material = mesh.material_override
		if material == null and mesh.mesh != null: material = mesh.get_active_material(0)
		if not material is StandardMaterial3D: continue
		var color := (material as StandardMaterial3D).albedo_color
		for pair: Array in [[CarriedItem.NAVY, PINK], [CarriedItem.NAVY.lightened(0.25), PINK.lightened(0.3)]]:
			if color.is_equal_approx(pair[0]):
				var made := (material as StandardMaterial3D).duplicate() as StandardMaterial3D
				made.albedo_color = pair[1]
				mesh.material_override = made
				count += 1
	print("KIT pink parts %d" % count)

static func _water(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = WaterLook.SHADER
	material.render_priority = -2
	material.set_shader_parameter("base_color", color)
	material.set_shader_parameter("ripples", WaterLook.ripple_texture())
	material.set_shader_parameter("edges", WaterLook.open_texture())
	material.set_shader_parameter("floor_on", 0.0)
	material.set_shader_parameter("clock", 3.0)
	return material

static func _stream(world: Node3D, holder: Node3D, key: String) -> void:
	var at := Vector3(9.4, -0.35, -7.0) if key.begins_with("conservatory") else Vector3(22.6, 0.55, -4.4)
	var rough: Array = []
	for i in range(14): rough.append(at + Vector3(-26.0 + 2.0 * i, 0, 0.18 * sin(i * 1.3)))
	var radius := 1.4
	for i in range(1, 9):
		var a := PI * 0.5 * i / 8.0
		rough.append(at + Vector3(sin(a) * radius, 0, (1.0 - cos(a)) * radius))
	rough.append(rough.back() + Vector3(0, 0, 1.3))
	# Evenly spaced, each with its own two bank widths so no edge runs ruled.
	var curve := Curve3D.new()
	for i in range(rough.size()):
		var tangent: Vector3 = (rough[mini(i + 1, rough.size() - 1)] - rough[maxi(i - 1, 0)]) / 6.0
		curve.add_point(rough[i], -tangent, tangent)
	var run := curve.get_baked_length()
	var count := int(run / 0.2)
	var spine: Array = []
	for i in range(count + 1):
		var d := run * i / count
		var here := curve.sample_baked(d)
		var ahead := curve.sample_baked(minf(d + 0.1, run)) - curve.sample_baked(maxf(d - 0.1, 0.0))
		var across := ahead.normalized().cross(Vector3.UP).normalized()
		var wide: Array = []
		for side: float in [0.0, 1.0]:
			wide.append(0.56 + 0.08 * sin(d * 1.35 + side * 2.1) + 0.045 * sin(d * 3.4 + side * 4.0))
		spine.append([here, across, wide[0], wide[1], d])
	# The cross section, one side: [out from the water's edge, height].
	var profile: Array = [[0.34, -0.42], [0.33, 0.0], [0.23, 0.09], [0.08, 0.08], [-0.02, -0.09], [-0.16, -0.19]]
	var looks: Array = [Primitives.shared_material(Color("8c6a4b")), Primitives.shared_material(Color("93b962")),
		Primitives.shared_material(Color("a9cf72")), Primitives.shared_material(Color("b59a72")), Primitives.shared_material(Color("8a7c60"))]
	for side in range(2):
		var out := -1.0 if side == 0 else 1.0
		for k in range(profile.size() - 1):
			var one: Array = []
			var two: Array = []
			for s: Array in spine:
				var p: Array = []
				for c: Array in [profile[k], profile[k + 1]]:
					p.append(s[0] + s[1] * out * (float(s[2 + side]) + float(c[0])) + Vector3.UP * float(c[1]))
				one.append(p[0 if side == 0 else 1])
				two.append(p[1 if side == 0 else 0])
			_band(holder, one, two, looks[k])
	var bed_left: Array = []
	var bed_right: Array = []
	var left: Array = []
	var right: Array = []
	var wet: Array[Rect2] = []
	for s: Array in spine:
		bed_left.append(s[0] - s[1] * (float(s[2]) - 0.16) + Vector3.DOWN * 0.19)
		bed_right.append(s[0] + s[1] * (float(s[3]) - 0.16) + Vector3.DOWN * 0.19)
		left.append(s[0] - s[1] * (float(s[2]) + 0.01) + Vector3.DOWN * 0.04)
		right.append(s[0] + s[1] * (float(s[3]) + 0.01) + Vector3.DOWN * 0.04)
	_band(holder, bed_left, bed_right, WaterLook.bed_material("pebbles"))
	for i in range(spine.size() - 1):
		for step in range(5):
			var t := step / 5.0
			var centre: Vector3 = (left[i].lerp(left[i + 1], t) + right[i].lerp(right[i + 1], t)) * 0.5
			var half: float = left[i].distance_to(right[i]) * 0.5
			var z := -half
			while z < half:
				var x := sqrt(maxf(half * half - z * z, 0.0))
				wet.append(Rect2(centre.x - x, centre.z + z, x * 2.0, 0.04))
				z += 0.04
	# Turn of the Tide's harbour water (content/water/turn_of_the_tide_v3.gd).
	var sheet := _band(holder, left, right, null)
	var look := WaterLook.new(world)
	look.start({})
	var level := at.y - 0.04
	look.dress("stream", {"color": Color(0.25, 0.42, 0.47, 0.84), "bed": level - 0.7, "floor": false}, sheet, [])
	look.show_level("stream", level)
	var water := sheet.material_override as ShaderMaterial
	var map: Dictionary = WaterLook._edge_map(WaterLook._map_rect(wet), wet, [], [])
	water.set_shader_parameter("edges", map.texture)
	water.set_shader_parameter("edge_rect", map.rect)
	water.set_shader_parameter("clock", 3.0)
	water.set_shader_parameter("stream", 1.0)
	var book_at := at + Vector3(-0.4 if key.begins_with("conservatory") else -1.6, -0.01, 0.0)
	water.set_shader_parameter("rings", PackedVector4Array([Vector4(book_at.x, book_at.z, 0.2, 1.0)]))
	water.set_shader_parameter("ring_count", 1)
	# The shared foam, a straight cut every few steps down each bank.
	var foam: RefCounted = WaterlineFoam.build(holder, "StreamFoam")
	for edge: Array in [left, right]:
		var i := 0
		while i < edge.size() - 1:
			var j := mini(i + 3, edge.size() - 1)
			var along: Vector3 = edge[j] - edge[i]
			var mid: Vector3 = (edge[i] + edge[j]) * 0.5 + Vector3.UP * WaterlineFoam.FOAM_LIFT
			foam.line(mid, along.length(), 0.85, 0.0, atan2(-along.z, along.x))
			i = j
	foam.commit()
	foam.set_clock(3.0)
	# Stones along the banks.
	var rocks: Array = [Primitives.shared_material(Color("b7ae96")), Primitives.shared_material(Color("8e8a7c")), Primitives.shared_material(Color("cfc7b0"))]
	for i in range(3, spine.size() - 1, 4):
		var s: Array = spine[i]
		var side := 0 if sin(i * 2.7) < 0.0 else 1
		var out := -1.0 if side == 0 else 1.0
		var size := 0.06 + 0.05 * absf(sin(i * 1.9))
		for n in range(1 + (i / 4) % 2):
			var rock := MeshInstance3D.new()
			var ball := SphereMesh.new()
			ball.radial_segments = 8
			ball.rings = 4
			ball.radius = size * (1.0 - 0.35 * n)
			ball.height = ball.radius * 1.3
			rock.mesh = ball
			rock.material_override = rocks[(i + n) % 3]
			rock.position = s[0] + s[1] * out * (float(s[2 + side]) + 0.06 + 0.04 * n) + Vector3(0.17 * n, 0.06, 0)
			holder.add_child(rock)
	var tip := _fall(holder, left.back(), right.back())
	var spots: Array = []
	for spot: Array in [[-0.3, -0.25, 0.17], [0.28, -0.45, 0.13], [0.0, -0.75, 0.1], [-0.5, -0.85, 0.08], [0.55, -0.1, 0.09]]:
		spots.append([tip.x + spot[0], tip.y + spot[1], spot[2]])
	var stars := PipWear.stars("story-stream-%s" % key, spots, Color("f4efd8"))
	stars.position.z = tip.z
	holder.add_child(stars)
	var book: RefCounted = CarriedItem.build("pipsport", book_at, holder)
	book.root.rotation.y = 0.5
	_pink(holder)

## The Falls' running water (kit/falls_water.gdshader) over the lip between
## `left` and `right`: forward a little, then nearly straight down, thinning.
## Returns the foot.
static func _fall(holder: Node3D, left: Vector3, right: Vector3) -> Vector3:
	var lip := (left + right) * 0.5
	var width := left.distance_to(right)
	var half := (right - left) * 0.5
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	var along := 0.0
	var last := lip
	for i in range(13):
		var t := i / 12.0
		var centre := lip + Vector3(0, -2.6 * t * t, 0.75 * sqrt(t))
		along += last.distance_to(centre)
		last = centre
		var reach := half * lerpf(1.0, 0.45, t)
		rows.append([centre - reach, centre + reach, along, clampf(t * 3.0, 0.0, 1.0)])
	for i in range(12):
		for v: Array in [[i, 0], [i + 1, 0], [i, 1], [i + 1, 0], [i + 1, 1], [i, 1]]:
			var row: Array = rows[v[0]]
			shape.set_color(Color(1.0, row[3], 1.0, 1.0))
			shape.set_uv(Vector2(v[1], row[2]))
			shape.set_uv2(Vector2(width, along))
			shape.set_normal(Vector3.UP)
			shape.add_vertex(row[v[1]])
	var node := MeshInstance3D.new()
	node.mesh = shape.commit()
	var material := ShaderMaterial.new()
	material.shader = FallsWater
	material.set_shader_parameter("clock", 3.0)
	material.set_shader_parameter("edge_reach", 0.2)
	material.set_shader_parameter("water_color", Color(0.56, 0.75, 0.78, 0.9))
	node.material_override = material
	holder.add_child(node)
	return last

## A lit strip between two equal runs of points (`one` on the left going along),
## each face with its own normal, its UV.x the metres along.
static func _band(holder: Node3D, one: Array, two: Array, material: Material) -> MeshInstance3D:
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 0.0
	for i in range(one.size() - 1):
		var next: float = along + one[i].distance_to(one[i + 1])
		for t: Array in [[one[i], one[i + 1], two[i], along, next, along, 0.0, 0.0, 1.0], [one[i + 1], two[i + 1], two[i], next, next, along, 0.0, 1.0, 1.0]]:
			var normal: Vector3 = (t[2] - t[0]).cross(t[1] - t[0]).normalized()
			for k in range(3):
				shape.set_normal(normal)
				shape.set_uv(Vector2(t[3 + k], t[6 + k]))
				shape.add_vertex(t[k])
		along = next
	var node := MeshInstance3D.new()
	node.mesh = shape.commit()
	node.material_override = material
	holder.add_child(node)
	return node

static func _sea(holder: Node3D) -> void:
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := -1.5
	var a := Vector3(-40, y, -34)
	var b := Vector3(52, y, -34)
	var c := Vector3(-40, y, 30)
	var d := Vector3(52, y, 30)
	for v: Vector3 in [a, b, c, b, d, c]:
		shape.set_normal(Vector3.UP)
		shape.add_vertex(v)
	var node := MeshInstance3D.new()
	node.mesh = shape.commit()
	node.material_override = _water(Color(0.075, 0.185, 0.27, 1.0))
	holder.add_child(node)
