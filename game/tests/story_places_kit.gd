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
const ROPE_COLORS := {"rope": Color("a87b45"), "trim": Color("c9664a")}
const ROPE_X := 0.53
const ROPE_TOP := 1.56
const ROPE_END := 0.72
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

## One stream under the back edge: straight from the west, a bend back, a bend
## toward the camera, and over the end as a fall among the stars, the book
## riding on it. The same piece in both levels, placed by `at`.
static func _stream(holder: Node3D, key: String) -> void:
	var at := Vector3(9.4, -0.35, -7.0) if key.begins_with("conservatory") else Vector3(22.6, 0.55, -4.4)
	var points: Array = []
	for i in range(14): points.append([at + Vector3(-26.0 + 2.0 * i, 0, 0.18 * sin(i * 1.3)), 0.95])
	var radius := 1.4
	for i in range(1, 9):
		var a := PI * 0.5 * i / 8.0
		points.append([at + Vector3(sin(a) * radius, 0, (1.0 - cos(a)) * radius), 0.95])
	var lip: Vector3 = points.back()[0] + Vector3(0, 0, 1.3)
	points.append([lip, 0.95])
	# Over the lip: forward a little, then nearly straight down, thinning.
	var fall: Array = [[lip, 0.95]]
	for i in range(1, 11):
		var t := i / 10.0
		fall.append([lip + Vector3(0, -2.6 * t * t, 0.75 * sqrt(t)), lerpf(0.95, 0.35, t)])
	points.append_array(fall.slice(1))
	_strip(holder, points, 0.34, 0.06, Primitives.shared_material(Color("5d6b63")))
	_strip(holder, points, 0.0, 0.0, _water(Color(0.33, 0.64, 0.72, 0.97)))
	var foam := Primitives.shared_material(Color("e8f6f2"))
	for offset: float in [-0.26, 0.02, 0.24]:
		var streak: Array = []
		for i in range(fall.size()):
			var width := float(fall[i][1])
			streak.append([fall[i][0] + Vector3(offset * width, 0.012, 0.012), 0.07 * width])
		_strip(holder, streak, 0.0, 0.0, foam)
	var tip: Vector3 = fall.back()[0]
	var spots: Array = []
	for spot: Array in [[-0.3, -0.25, 0.17], [0.28, -0.45, 0.13], [0.0, -0.75, 0.1], [-0.5, -0.85, 0.08], [0.55, -0.1, 0.09]]:
		spots.append([tip.x + spot[0], tip.y + spot[1], spot[2]])
	var stars := PipWear.stars("story-stream-%s" % key, spots, Color("f4efd8"))
	stars.position.z = tip.z
	holder.add_child(stars)
	var book_at := at + Vector3(-0.4 if key.begins_with("conservatory") else -1.6, 0.03, 0.0)
	var book: RefCounted = CarriedItem.build("pipsport", book_at, holder)
	book.root.rotation.y = 0.5
	_pink(holder)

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
