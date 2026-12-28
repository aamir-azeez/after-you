extends SceneTree
## Who and what lives beside the path: the small things that notice a pip (kit/lively.gd), the characters who are not pips
## (kit/talker.gd), and an ending moving what its level stands ("placed" props, presentation/ending_player.gd).
const Lively = preload("res://presentation/kit/lively.gd")
const Talker = preload("res://presentation/kit/talker.gd")
const Registry = preload("res://services/chapter_registry.gd")
const TalkCamera = preload("res://presentation/talk/talk_camera.gd")
const EndingPlayer = preload("res://presentation/ending_player.gd")
const Index = preload("res://content/chapters/index.gd")
const KEY := "pip-school@1"
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_lively()
	_talkers()
	await _placed()
	print("LEVEL NEIGHBOURS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _lively() -> void:
	var prop := Node3D.new()
	root.add_child(prop)
	for how: Dictionary in [{"move": "sway", "near": 1.0}, {"move": "spin", "near": 1.0}, {"move": "hop", "near": 1.0}, {"move": "drift", "from": -2.0, "to": 2.0, "period": 10.0}]:
		var node := Node3D.new()
		prop.add_child(node)
		node.position = Vector3(1, 0, 1)
		Lively.mark(node, how)
	var nodes := Lively.found(prop)
	_check(nodes.size() == 4, "Every marked node of a prop is found")
	var far := PackedVector3Array([Vector3(9, 0, 9)])
	Lively.advance(nodes, 2.0, far)
	_check(nodes[2].position.is_equal_approx(Vector3(1, 0, 1)), "A chick stays at its spot while no pip is near")
	Lively.advance(nodes, 2.1, PackedVector3Array([Vector3(1.4, 0, 1)]))
	Lively.advance(nodes, 3.2, far)
	_check(nodes[2].position.x < 0.9, "It hops away from a pip that comes close")
	Lively.advance(nodes, 9.0, far)
	_check(nodes[2].position.is_equal_approx(Vector3(1, 0, 1)), "And comes home again")
	Lively.still(nodes)
	_check(nodes.all(func(node: Node3D) -> bool: return node.transform == node.get_meta(Lively.REST)), "Reduce motion puts everything at rest")
	prop.free()

func _talkers() -> void:
	for file: String in DirAccess.get_files_at(Talker.FOLDER):
		if not file.ends_with(".json") or not ResourceLoader.exists(Talker.path(file.trim_suffix(".json"))): continue
		var id := file.trim_suffix(".json")
		var talker := Talker.new()
		root.add_child(talker)
		talker.setup(id, 0.4)
		for mood: String in ["normal", "joy", "sad", "surprised", "thinking", "no such mood"]:
			talker.feel(mood, 1.0, true)
			talker.advance(0.1, PackedVector3Array(), false)
			_check(talker._clip != "idle", "%s acts a line out (%s)" % [id, mood])
			for _step in range(60): talker.advance(0.1, PackedVector3Array(), false)
			_check(talker._clip == "idle", "%s goes back to standing (%s)" % [id, mood])
		for _step in range(40): talker.advance(0.1, PackedVector3Array([talker.global_position + Vector3(2, 0, 0)]), false)
		_check(absf(talker.rotation.y - 0.4) > 0.2 and absf(talker.rotation.y - 0.4) <= Talker.TURN + 0.01, "%s turns to a pip near it, no further than it can" % id)
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		root.add_child(camera)
		camera.look_at_from_position(Vector3(0, 0.6, 4), Vector3(0, 0.6, 0))
		talker.face_to(camera)
		_check(is_zero_approx(talker._steep), "%s has its own face for a level view" % id)
		camera.look_at_from_position(Vector3(6, 24, 4), Vector3.ZERO)
		talker.face_to(camera)
		_check(is_equal_approx(talker._steep, 1.0), "%s lifts its face for a view from high up" % id)
		camera.free()
		talker.free()

func _placed() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 432)
	root.add_child(viewport)
	var world: Node3D = Registry.world_script(KEY).new()
	viewport.add_child(world)
	world.configure_camera_exploration(func() -> bool: return false, func(_point: Vector2) -> bool: return false)
	var level := Registry.definition(KEY)
	world.load_level(level)
	await world.show_stage(level.stages[-1])
	var bell: Node3D = world.find_child("SchoolBell", true, false)
	var door: Node3D = world.find_child("SchoolDoorL", true, false)
	var elder: Node3D = world.talkers.elder
	var bell_rest := bell.transform
	var door_rest := door.transform
	var stood := elder.position
	var player: Node = EndingPlayer.new()
	root.add_child(player)
	player.set_process(false)
	var said: Array = []
	player.line_due.connect(func(id: String) -> void: said.append(id))
	var swung := 0.0
	_check(player.start(world, load("res://content/endings/%s.gd" % Index.data(KEY).ending).DATA, {}), "The ending starts")
	for _frame in range(4000):
		if not player.playing: break
		player.advance(1.0 / 30.0)
		if player.playing: swung = maxf(swung, bell.basis.y.angle_to(bell_rest.basis.y))
	_check(not player.playing and said == ["crunch", "dong", "dong"], "It plays to its end, each of its noises said once")
	_check(swung > 0.3 and bell.transform.is_equal_approx(bell_rest), "The level's own bell swings and hangs still again")
	_check(not door.transform.is_equal_approx(door_rest), "What \"stays\" stays as the scene left it")
	_check(elder.position.distance_to(stood) > 2.0, "A character the scene walked somewhere stands there")
	_check(world.has_meta(TalkCamera.FROM_META), "A talk after it glides on from where it ended")
	_check(player.start(world, load("res://content/endings/%s.gd" % Index.data(KEY).ending).DATA, {}), "It plays again")
	player.advance(0.0)
	_check(elder.position.is_equal_approx(stood), "A rewatch starts from where the level stood it")
	player.stop()
	viewport.free()
	player.free()
