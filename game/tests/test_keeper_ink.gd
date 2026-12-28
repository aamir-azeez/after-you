extends SceneTree
## The stamp keeper's ink (kit/ink_circle.gd): his walk leaves small violet footprints left and right, evenly spaced, and a slam throws rings up
## that are gone again.
const InkCircle = preload("res://presentation/kit/ink_circle.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_steps()
	_pops()
	print("KEEPER INK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(value: bool, message: String) -> void:
	checks += 1
	if value: return
	failures += 1
	push_error("FAIL: " + message)

func _steps() -> void:
	var path := PackedVector2Array([Vector2.ZERO, Vector2(2, 0)])
	var vertices: PackedVector3Array = InkCircle.steps_mesh(path).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var each := InkCircle.SOLE_CORNERS + 3 * InkCircle.TOE_CORNERS
	var feet: Array[Vector2] = []
	for at in range(0, vertices.size(), each):
		var middle := Vector3.ZERO
		for corner in InkCircle.SOLE_CORNERS: middle += vertices[at + corner] / float(InkCircle.SOLE_CORNERS)
		feet.append(Vector2(middle.x, middle.z))
	_check(feet.size() == int(2.0 / InkCircle.STRIDE + 0.5), "One footprint a stride (%d)" % feet.size())
	for index in range(2, feet.size()):
		_check(signf(feet[index].y) != signf(feet[index - 1].y), "Print %d is the other foot" % index)
		_check(absf(feet[index].x - feet[index - 2].x - InkCircle.STRIDE * 2.0) < 0.005, "Print %d is evenly spaced" % index)
	var walk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/characters/keeper.json")).clips.walk
	_check(is_equal_approx(InkCircle.STRIDE * 2.0, float(walk.speed) * float(walk.length)), "A print for each step of his walk")
	_check(InkCircle.steps_mesh(PackedVector2Array([Vector2.ZERO, Vector2(InkCircle.STRIDE * 0.25, 0)])).get_surface_count() == 0, "A walk shorter than a step leaves no print")

func _pops() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var made := InkCircle.pops(holder, 0.04)
	var shown := func() -> int: return made.filter(func(pop: MeshInstance3D) -> bool: return pop.visible).size()
	for age: float in [-0.1, InkCircle.POP_TIME + 0.01]:
		InkCircle.pose_pops(made, Vector3.ZERO, age)
		_check(shown.call() == 0, "No ring in the air %.2f s from the hit" % age)
	InkCircle.pose_pops(made, Vector3.ZERO, InkCircle.POP_TIME * 0.4)
	_check(shown.call() == InkCircle.POPS, "Every ring is up after the hit")
	_check(made[0].position.y > 0.05 and made[0].position.distance_to(made[1].position) > 0.05, "They fly up and apart")
	holder.free()
