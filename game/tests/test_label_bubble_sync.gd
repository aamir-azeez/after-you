extends SceneTree
## A label bubble fits its pills, body and tail only when something it reads
## moved (presentation/kit/label_bubble.gd sync): a settled bubble returns early,
## and each kind of change still refits it.
const LabelBubble = preload("res://presentation/kit/label_bubble.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)

func _run() -> void:
	var terrain := Node3D.new()
	root.add_child(terrain)
	var bubble: Node3D = LabelBubble.create(terrain, Vector3(0.4, 0.6, 0.2), ["rose", "moss", "sky"], "rose")
	bubble.sync()
	var fitted: int = bubble.fits
	for frame in 120: bubble.sync()
	_check(bubble.fits == fitted, "A settled bubble is not fitted again every frame")
	var pill: MeshInstance3D = bubble.labels[2].get_meta("backing")
	var width: float = bubble.body.scale.x
	(pill.mesh as QuadMesh).size = (pill.mesh as QuadMesh).size + Vector2(0.5, 0.0)
	bubble.sync()
	_check(bubble.fits == fitted + 1 and bubble.body.scale.x > width, "A wider pill refits the body around it")
	fitted = bubble.fits
	bubble.sync()
	_check(bubble.fits == fitted, "and the refit settles at once")
	var stretch: float = bubble._stretch
	bubble.set_anchor(Vector3(0.4, 0.2, 0.2))
	bubble.sync()
	_check(bubble._stretch != stretch and bubble.fits == fitted + 1, "A moved anchor stretches the tail")
	fitted = bubble.fits
	bubble.set_lift(0.5)
	bubble.sync()
	_check(bubble.fits == fitted + 1, "A lift is fitted")
	fitted = bubble.fits
	var dark_before: ShaderMaterial = bubble.worn_look()
	for label: Label3D in bubble.labels: label.modulate = Color(1, 1, 1)
	bubble.sync()
	_check(bubble.fits == fitted + 1 and bubble.worn_look() != dark_before, "Light letters on every value take the dark body")
	fitted = bubble.fits
	bubble.labels[0].position += Vector3(0.0, 0.0, 0.3)
	bubble.sync()
	_check(bubble.fits == fitted + 1, "A moved label is put back on the row")
	bubble.queue_free()
	terrain.queue_free()
	await process_frame
	print("Label bubble sync: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
