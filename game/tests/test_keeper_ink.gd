extends SceneTree
## The stamp keeper's ink (kit/ink_circle.gd): his footprints step left and right without a gap, he stands with both feet
## before what he stamps, and a splat on a rounded thing lies on it.
const InkCircle = preload("res://presentation/kit/ink_circle.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_steps()
	_splat()
	print("KEEPER INK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(value: bool, message: String) -> void:
	checks += 1
	if value: return
	failures += 1
	push_error("FAIL: " + message)

## The middle of each print of a steps mesh, on the floor.
func _feet(mesh: ArrayMesh) -> PackedVector2Array:
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var found := PackedVector2Array()
	for at in range(0, points.size(), InkCircle.FOOT_CORNERS):
		var middle := Vector3.ZERO
		for corner in InkCircle.FOOT_CORNERS: middle += points[at + corner] / float(InkCircle.FOOT_CORNERS)
		found.append(Vector2(middle.x, middle.z))
	return found

func _steps() -> void:
	# In along x, a stop at (1, 0) to stamp what is at (1, -1), and on along x.
	var feet := _feet(InkCircle.steps_mesh(PackedVector2Array([Vector2.ZERO, Vector2(1, 0), Vector2(2, 0)]), [[1, 100, -100]]))
	var pair := -1
	for index in feet.size() - 1:
		var apart := feet[index + 1] - feet[index]
		if absf(apart.y) < 0.01:
			pair = index
			_check(absf(absf(apart.x) - InkCircle.FOOT_APART * 2.0) < 0.02, "Both feet side by side where he stands")
			_check(absf(feet[index].x + apart.x * 0.5 - 1.0) < 0.02, "He stands on the spot he stamps from")
		elif pair != index - 1: _check(signf(feet[index].y) != signf(feet[index + 1].y), "Print %d is the other foot's" % (index + 1))
		_check(apart.length() < InkCircle.STRIDE * 1.7, "No gap after print %d" % index)
	_check(pair > 4 and pair < feet.size() - 6, "Prints lead to where he stands and away again")

func _splat() -> void:
	var ball := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = 0.4
	shape.height = 0.8
	ball.mesh = shape
	root.add_child(ball)
	var splat := InkCircle.splat_on(ball, Vector3(0.1, 0.1, 2.0), Vector3.FORWARD, 0.12, 1)
	_check(splat != null and splat.get_parent() == ball, "A splat is carried by what it landed on")
	var points: PackedVector3Array = splat.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var off := 0.0
	for index: int in splat.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]: off = maxf(off, absf(points[index].length() - 0.4))
	_check(off < 0.012, "Every drop lies on the ball (%.3f m off it)" % off)
	_check(InkCircle.splat_on(ball, Vector3(2, 0, 2), Vector3.FORWARD, 0.12, 1) == null, "A splat that misses is none")
	ball.free()
