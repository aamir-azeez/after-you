extends RefCounted
## Concept only (train/story-places-proto, never landed): the places the story
## script names that no level shows yet, built onto a level for one capture
## shot (capture preset "level", field "kit"). kit.what: "ropes", "stream",
## "sea" or "pink".

const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const WaterLook = preload("res://presentation/kit/water_look.gd")
const CarriedItem = preload("res://presentation/kit/pieces/carried_item.gd")
const PipWear = preload("res://presentation/kit/pip_wear_kit.gd")

const SCHOOL := "res://assets/models/school_house.glb"
const ROPE_COLORS := {"rope": Color("d1b98c"), "trim": Color("c9664a")}
const ROPE_X := 0.37
const ROPE_TOP := 1.56
const ROPE_END := 0.55
const PINK := Color("e2779c")

static func capture(world: Node3D, key: String, _stage_id: String, kit: Dictionary) -> Node:
	var holder := Node3D.new()
	holder.name = "StoryPlaces"
	world.terrain.add_child(holder)
	match str(kit.what):
		"ropes": _ropes(world)
		"stream": _stream(holder, key)
		"sea": _sea(holder)
		"pink": _pink(world)
	return holder

static func _ropes(world: Node3D) -> void:
	var found: Array = world.terrain.find_children("CourtBell*", "Node3D", true, false)
	print("KIT ropes on %d bells" % found.size())
	for bell: Node3D in found:
		for side: float in [-1.0, 1.0]:
			var rope := Models.moving(SCHOOL, "school_rope", ROPE_COLORS, bell)
			rope.position = Vector3(side * ROPE_X, ROPE_TOP, -0.12)
			rope.scale = Vector3(1.5, (ROPE_TOP - ROPE_END) / 2.1, 1.5)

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

## A flat strip along `points` ([Vector3, width]) facing up, `drop` under them.
static func _strip(holder: Node3D, points: Array, widen: float, drop: float, material: Material) -> void:
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edges: Array = []
	for i in range(points.size()):
		var at: Vector3 = points[i][0]
		var ahead: Vector3 = points[mini(i + 1, points.size() - 1)][0] - points[maxi(i - 1, 0)][0]
		ahead.y = 0.0
		var across := ahead.normalized().cross(Vector3.UP) * (float(points[i][1]) + widen) * 0.5
		edges.append([at - across + Vector3.DOWN * drop, at + across + Vector3.DOWN * drop])
	for i in range(edges.size() - 1):
		for v: Vector3 in [edges[i][0], edges[i + 1][0], edges[i][1], edges[i + 1][0], edges[i + 1][1], edges[i][1]]:
			shape.set_normal(Vector3.UP)
			shape.add_vertex(v)
	var node := MeshInstance3D.new()
	node.mesh = shape.commit()
	node.material_override = material
	holder.add_child(node)

## One stream under the back edge: straight from the west, round one bend,
## and off among the stars, thinner and thinner, the book riding on it. The
## same piece in both levels, placed by `at` (its bend, terrain metres).
static func _stream(holder: Node3D, key: String) -> void:
	var at := Vector3(6.6, -0.35, -5.6) if key.begins_with("conservatory") else Vector3(19.6, 0.55, -3.3)
	var points: Array = []
	for i in range(13): points.append([at + Vector3(-24.0 + 2.0 * i, 0, 0.18 * sin(i * 1.3)), 0.95])
	var radius := 1.7
	for i in range(1, 9):
		var a := PI * 0.5 * i / 8.0
		points.append([at + Vector3(sin(a) * radius, -0.02 * i, -(1.0 - cos(a)) * radius), 0.95 - 0.02 * i])
	var from: Vector3 = points.back()[0]
	for i in range(1, 9):
		points.append([from + Vector3(0.16 * i * i / 8.0, -0.035 * i * i, -0.55 * i), lerpf(0.79, 0.06, i / 8.0)])
	_strip(holder, points, 0.34, 0.05, Primitives.shared_material(Color("5d6b63")))
	_strip(holder, points, 0.0, 0.0, _water(Color(0.33, 0.64, 0.72, 0.97)))
	var tip: Vector3 = points.back()[0]
	var spots: Array = []
	for spot: Array in [[0.05, 0.05, 0.16], [0.38, -0.2, 0.11], [0.2, -0.55, 0.09], [-0.3, -0.05, 0.08], [0.62, -0.62, 0.07]]:
		spots.append([tip.x + spot[0], tip.y + spot[1], spot[2]])
	var stars := PipWear.stars("story-stream-%s" % key, spots, Color("f4efd8"))
	stars.position.z = tip.z - 0.2
	holder.add_child(stars)
	var book_at := at + Vector3(-1.6, 0.03, 0.0)
	var book: RefCounted = CarriedItem.build("pipsport", book_at, holder)
	book.root.rotation.y = 0.5
	_pink(holder)

static func _sea(holder: Node3D) -> void:
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := -0.55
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
