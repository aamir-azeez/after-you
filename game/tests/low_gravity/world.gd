extends "res://presentation/journey_world.gd"
## The low gravity test level's world: the journey world, with a ringed planet and its moon behind it, small rocks and
## lost things drifting round it, the rocket on the lookout and the glass garden on the porch. Whatever a pip lands on
## gives a little. Everything here is presentation.
const Models = preload("res://presentation/kit/models.gd")
const Dressing = preload("res://tests/low_gravity/dressing.gd")
const FogMarshEnding = preload("res://content/endings/fog_marsh.gd")
const ROCKET := "res://assets/models/marsh_rocket.glb"
const ROCKET_SCALE := 0.3
const HOME := "res://assets/models/home_remodel.glb"
const PLANET := preload("res://tests/low_gravity/planet.gdshader")
const RING := preload("res://tests/low_gravity/planet_ring.gdshader")
const ROCK := {"rock": Color("8d86a3"), "rock_dark": Color("6d6787"), "moss": Color("7fa564")}
## How far the planet slides against the camera: nearly not at all.
const PLANET_PARALLAX := 0.06
const PLANET_AT := Vector3(3.6, 1.35, -60.0)
## Drifting rocks: [x, y, z (m), size, turn], behind and below the floors.
const ROCKS := [[-12.6, -0.9, -1.0, 2.4], [-9.4, -1.9, 6.6, 1.6], [-5.3, 1.5, -3.6, 2.0], [-3.2, -1.7, 6.9, 2.2], [-3.4, -0.5, -2.2, 1.3], [1.9, -1.6, 5.4, 1.8],
	[3.75, 0.5, 1.9, 1.5], [3.9, 1.1, -3.4, 2.0], [6.4, -0.3, 4.4, 2.3], [9.8, 0.6, 4.0, 1.7], [12.7, 1.7, -0.6, 2.2], [0.2, 2.7, -5.4, 1.5], [-8.2, 2.2, -4.6, 1.8]]
## A landing's give: how deep (a share of the prop's height), how springy and how quickly it settles.
const GIVE := 0.10
const GIVE_RATE := 17.0
const GIVE_FADE := 5.0

var _sky_far: Node3D
var _drifters: Array = []
var _springs: Dictionary = {}
var _solid_props: Dictionary = {}
var _nose_light: Node3D

func show_stage(stage: Dictionary) -> void:
	_drifters.clear()
	_springs.clear()
	_solid_props.clear()
	await super.show_stage(stage)
	_build_sky()
	_build_rocks()
	_build_drifters()
	_build_rocket()
	_build_glasshouse()
	for prop: Node in terrain.find_children("Prop_*", "Node3D", true, false):
		var spec: Dictionary = prop.get_meta("dressing_spec", {})
		if spec.get("solid") is Array: _solid_props["scenery-%s-%d-%d-" % [spec.kind, int(spec.at[0]), int(spec.at[1])]] = prop

## Props that give stay out of the folded scenery.
func _dressed_prop(prop: Node3D) -> void:
	super._dressed_prop(prop)

func _static_keep() -> Array:
	return super._static_keep() + terrain.find_children("Prop_tree", "Node3D", true, false) + terrain.find_children("Prop_crate*", "Node3D", true, false) + terrain.find_children("Prop_b*", "Node3D", true, false) + terrain.find_children("Drift*", "Node3D", true, false)

func _build_sky() -> void:
	if is_instance_valid(_sky_far): _sky_far.queue_free()
	_sky_far = Node3D.new()
	_sky_far.name = "Planet"
	camera.add_child(_sky_far)
	_sky_far.position = PLANET_AT
	_ball(2.05, Color("e0a173"), Color("b8657a"), 5.0, Vector3.ZERO)
	var ring := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8.8, 8.8)
	ring.mesh = plane
	var look := ShaderMaterial.new()
	look.shader = RING
	ring.material_override = look
	ring.rotation = Vector3(0.42, 0.0, -0.32)
	_sky_far.add_child(ring)
	_ball(0.42, Color("cfd6ea"), Color("8f97bd"), 0.0, Vector3(-6.9, 0.65, 0.0))
	_ball(0.17, Color("a8d9c4"), Color("5f8f9a"), 3.0, Vector3(-9.6, -0.35, 0.0))

func _ball(radius: float, light: Color, dark: Color, bands: float, at: Vector3) -> void:
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 64
	mesh.rings = 32
	ball.mesh = mesh
	var look := ShaderMaterial.new()
	look.shader = PLANET
	look.set_shader_parameter("light", light)
	look.set_shader_parameter("dark", dark)
	look.set_shader_parameter("bands", bands)
	ball.material_override = look
	ball.position = at
	ball.rotation.z = -0.32
	_sky_far.add_child(ball)

func _drifter(node: Node3D, at: Vector3, bob: float, turn: float, slide := Vector3.ZERO) -> void:
	node.position = at
	_drifters.append({"node": node, "at": at, "bob": bob, "turn": turn, "slide": slide, "phase": float(_drifters.size()) * 1.7})

func _build_rocks() -> void:
	for index in range(ROCKS.size()):
		var rock: Array = ROCKS[index]
		var holder := Node3D.new()
		holder.name = "DriftRock%d" % index
		terrain.add_child(holder)
		var stone := Models.moving(HOME, "crag_mid" if index % 3 else "crag_small", ROCK, holder)
		stone.scale = Vector3.ONE * float(rock[3]) * (1.0 if index % 3 else 1.5)
		stone.rotation.y = float(index) * 1.3
		if index in [2, 6, 11]:
			Props.build({"kind": "pine" if index != 6 else "flowers", "at": [0, 0], "size": 0.42 if index != 6 else 0.6}, holder, 0.03 * float(rock[3]), true)
		_drifter(holder, Vector3(rock[0], rock[1], rock[2]), 0.09, 0.03 if index % 2 else -0.03)

## Lost things, drifting by: a rowing boat with a lantern, a crate and a watering can.
func _build_drifters() -> void:
	var boat := Node3D.new()
	boat.name = "DriftBoat"
	terrain.add_child(boat)
	Props.build({"kind": "boat", "at": [0, 0], "size": 1.0}, boat, 0.0, true)
	Props.build({"kind": "lantern", "at": [38, 0], "size": 0.55}, boat, 0.14, true)
	_drifter(boat, Vector3(-4.6, 1.9, -5.2), 0.14, 0.05, Vector3(0.10, 0.0, 0.0))
	var crate := Node3D.new()
	crate.name = "DriftCrate"
	terrain.add_child(crate)
	Props.build({"kind": "crate", "at": [0, 0], "size": 0.9}, crate, -0.14, true)
	_drifter(crate, Vector3(4.1, 2.9, -3.0), 0.12, 0.22)

func _build_rocket() -> void:
	var spec: Dictionary = Dressing.OWN[0]
	var root := Node3D.new()
	root.name = "Rocket"
	terrain.add_child(root)
	root.position = Vector3(float(spec.at[0]) / 100.0, 2.4 - 0.06, float(spec.at[1]) / 100.0)
	root.scale = Vector3.ONE * ROCKET_SCALE
	var colors: Dictionary = {}
	for slot: String in FogMarshEnding.COLORS: colors[slot] = Color(FogMarshEnding.COLORS[slot])
	colors.merge({"hull": Color("efe6d2"), "nose": Color("c4574a"), "teal": Color("c4574a"), "grime": Color("d8cdb4"), "board": Color("d8cdb4"), "patch": Color("e8c47a"), "moss": Color("d8cdb4"),
		"glass": {"color": Color("ffe0a0"), "glow": Color("f2a94e"), "energy": 1.2}}, true)
	for part: String in ["rocket_body", "rocket_fins", "rocket_ports", "rocket_window", "rocket_door"]:
		var node := Models.still(ROCKET, part, colors, root)
		node.transform = Models.transform(ROCKET, part)

func _build_glasshouse() -> void:
	var spec: Dictionary = Dressing.OWN[1]
	var root := Node3D.new()
	root.name = "Glasshouse"
	terrain.add_child(root)
	root.position = Vector3(float(spec.at[0]) / 100.0, 0.6, float(spec.at[1]) / 100.0)
	Primitives.mesh_node(Primitives.cylinder_mesh(0.55, 0.12, 0.53, 32), Primitives.shared_material(Color("c9b79a")), Vector3(0, 0.06, 0), root)
	Primitives.mesh_node(Primitives.cylinder_mesh(0.49, 0.03, 0.49, 32), Primitives.shared_material(Color("6f5440")), Vector3(0, 0.125, 0), root)
	Props.build({"kind": "fern", "at": [-16, 4], "size": 0.9, "pot": false}, root, 0.13, true)
	Props.build({"kind": "flowers", "at": [12, 10], "size": 0.55}, root, 0.13, true)
	Props.build({"kind": "tree", "at": [6, -10], "size": 0.3}, root, 0.13, true)
	var dome := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.52
	mesh.height = 0.58
	mesh.is_hemisphere = true
	mesh.radial_segments = 32
	mesh.rings = 10
	dome.mesh = mesh
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.78, 0.93, 0.95, 0.26)
	glass.roughness = 0.1
	glass.rim_enabled = true
	glass.rim = 0.9
	dome.material_override = glass
	dome.position.y = 0.12
	root.add_child(dome)
	for turn in range(4):
		var rib := MeshInstance3D.new()
		var arc := TorusMesh.new()
		arc.inner_radius = 0.515
		arc.outer_radius = 0.535
		rib.mesh = arc
		rib.material_override = Primitives.shared_material(Color("efe2c4"))
		rib.rotation = Vector3(PI * 0.5, turn * PI * 0.25, 0)
		rib.position.y = 0.12
		root.add_child(rib)

func present(state: Dictionary, immediate: bool = false) -> void:
	super.present(state, immediate)
	for event: Variant in state.get("events", []):
		if not str(event).begins_with("landed:"): continue
		var on := str(state.players[str(event).get_slice(":", 1)].surface_id)
		for prefix: String in _solid_props:
			if on.begins_with("on:" + prefix): _springs[prefix] = 0.0

func _process(delta: float) -> void:
	super._process(delta)
	if is_instance_valid(_sky_far) and is_instance_valid(camera): _sky_far.position = PLANET_AT - Vector3(camera.global_position.x - 6.0, 0, 0) * PLANET_PARALLAX

func _advance_ambient(delta: float) -> void:
	super._advance_ambient(delta)
	var clock := 0.0 if reduced_motion else time
	for drifter: Dictionary in _drifters:
		if not is_instance_valid(drifter.node): continue
		var beat: float = clock * 0.55 + drifter.phase
		drifter.node.position = drifter.at + Vector3(0, sin(beat) * drifter.bob, 0) + drifter.slide * (fposmod(clock + 20.0, 90.0) - 20.0)
		drifter.node.rotation = Vector3(sin(beat * 0.7) * 0.09, clock * drifter.turn, cos(beat * 0.6) * 0.09)
	for prefix: String in _springs.keys():
		_springs[prefix] = float(_springs[prefix]) + delta
		var age: float = _springs[prefix]
		var give := 0.0 if reduced_motion else sin(age * GIVE_RATE) * exp(-age * GIVE_FADE) * GIVE
		_solid_props[prefix].scale = Vector3(1.0 + give * 0.5, 1.0 - give, 1.0 + give * 0.5)
		if age > 1.2:
			_solid_props[prefix].scale = Vector3.ONE
			_springs.erase(prefix)
