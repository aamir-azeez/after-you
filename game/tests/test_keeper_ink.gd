extends SceneTree
## The stamp keeper's ink (kit/ink_circle.gd): his walk leaves small violet footprints left and right, evenly spaced, and a slam throws rings up
## that are gone again. A print on a thing is wholly on it, in its shape.
const InkCircle = preload("res://presentation/kit/ink_circle.gd")
const Props = preload("res://presentation/kit/props.gd")
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
const EndingScene = preload("res://services/ending_scene.gd")
const Talker = preload("res://presentation/kit/talker.gd")
const STORIES := "res://content/story/"
const ENDINGS := "res://content/endings/"
## How much of a print has to be on something.
const WHOLE := 0.97
var checks := 0
var failures := 0

func _initialize() -> void:
	_steps()
	_pops()
	_laid()
	_on_things()
	_on_pips()
	_on_pages()
	_on_characters()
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
	var each := InkCircle.FOOT_CORNERS
	var feet: Array[Vector2] = []
	for at in range(0, vertices.size(), each):
		var middle := Vector3.ZERO
		for corner in each: middle += vertices[at + corner] / float(each)
		feet.append(Vector2(middle.x, middle.z))
		var reach := range(each).map(func(corner: int) -> float: return (vertices[at + corner] - middle).length())
		_check(reach.max() < reach.min() * 1.6, "Print %d is a plain round one" % feet.size())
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

## On a ball it lies all over the curve, a hair proud of it, and goes along with it; beside it there is nothing to print on.
func _laid() -> void:
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	root.add_child(ball)
	var ring := Node3D.new()
	ball.add_child(ring)
	ring.position.y = 0.5
	var mark := InkCircle.build(ring, {"radius": 20})
	_check(InkCircle.stamp(ring, ball) >= WHOLE, "A print on a ball is all on it")
	var place := ring.transform * mark.transform
	var gaps: Array = Array(mark.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]).map(func(point: Vector3) -> float: return (place * point).length() - 0.5)
	# The ball itself is faceted: a flat print would stand 0.08 off it at the rim.
	_check(gaps.min() > -0.004 and gaps.max() < InkCircle.PROUD + 0.004, "It follows the ball (%.4f to %.4f)" % [gaps.min(), gaps.max()])
	_check(ball.is_ancestor_of(mark), "It goes along with the ball")
	# A picture stamp's print does the same, its picture whole on it.
	var holder := Node3D.new()
	ball.add_child(holder)
	holder.position.y = 0.5
	var picture := InkCircle.picture(holder, StandardMaterial3D.new(), 0.3)
	_check(InkCircle.stamp(holder, ball) >= WHOLE, "A picture on a ball is all on it")
	var drawn := picture.mesh.surface_get_arrays(0)
	var shape: PackedVector3Array = drawn[Mesh.ARRAY_VERTEX]
	var on_picture: PackedVector2Array = drawn[Mesh.ARRAY_TEX_UV]
	_check(on_picture[0] == Vector2.ZERO and on_picture[-1] == Vector2.ONE and shape.size() == on_picture.size(), "Every bit of the picture is on it")
	_check(Array(shape).all(func(point: Vector3) -> bool: return absf((holder.transform * point).length() - 0.5) < 0.012), "It follows the ball too")
	var beside := Node3D.new()
	root.add_child(beside)
	beside.position = Vector3(2, 0, 0)
	InkCircle.build(beside, {"radius": 20})
	_check(InkCircle.stamp(beside, ball) == 0.0 and beside.get_parent() == root, "Beside it there is nothing to print on")
	beside.free()
	ball.free()

## Every print on a thing of a level: on its side or its top, never over an opening or an edge.
func _on_things() -> void:
	var found := 0
	for file: String in DirAccess.get_files_at(STORIES):
		if not file.ends_with(".gd"): continue
		var data: Variant = load(STORIES + file).get_script_constant_map().get("DATA", {})
		var riders: Dictionary = data.get("riders", {}) if data is Dictionary else {}
		for id: String in riders:
			if str(riders[id].spec.kind) != "ink_circle": continue
			var on := _spec(data, str(riders[id].on))
			_check(not on.is_empty(), "%s %s is on a prop of its level" % [file, id])
			if on.is_empty(): continue
			var holder := Node3D.new()
			root.add_child(holder)
			Props.build(on.merged({"at": [0, 0], "rot": 0}, true), holder, 0.0, false)
			var thing: Node3D = holder.find_child(str(riders[id].on), true, false)
			var ring := Props.build(riders[id].spec, thing, 0.0, false)
			var at: Array = riders[id].at
			ring.position += Vector3(at[0], at[1], at[2])
			var share := InkCircle.stamp(ring, thing)
			_check(share >= WHOLE, "%s %s is wholly on its thing (%.2f)" % [file, id, share])
			found += 1
			holder.free()
	_check(found >= 4, "The levels have prints on things (%d)" % found)

## The row a level's story has under this name.
static func _spec(data: Dictionary, name: String) -> Dictionary:
	for stage: String in data.get("props", {}):
		for spec: Dictionary in data.props[stage]:
			if str(spec.get("name", "")) == name: return spec
	for id: String in data.get("riders", {}):
		if str(data.riders[id].spec.get("name", "")) == name: return data.riders[id].spec
	return {}

## Every print of a film on a page (a prop that turns, so what rides it is placed in its own space): inside one half of it, off the fold,
## and the way up the page is.
func _on_pages() -> void:
	var found := 0
	for file: String in DirAccess.get_files_at(ENDINGS):
		if not file.ends_with(".gd"): continue
		var props: Dictionary = load(ENDINGS + file).get_script_constant_map().get("DATA", {}).get("props", {})
		for id: String in props:
			var print_: Dictionary = props[id]
			var page: Dictionary = props.get(str(print_.get("ride", "")), {})
			if str(print_.get("spec", {}).get("kind", "")) != "stamp_print" or page.is_empty(): continue
			var off: Array = range(3).map(func(axis: int) -> float: return float(print_.at[axis]) - float(page.at[axis]))
			var scene: Node3D = load(str(page.model)).instantiate()
			var lies: AABB = (scene.find_child(str(page.part), true, false) as MeshInstance3D).mesh.get_aabb()
			scene.free()
			var half := Rect2(0.0 if off[0] > 0.0 else lies.position.x, lies.position.z, lies.end.x if off[0] > 0.0 else -lies.position.x, lies.size.z)
			var ink := Rect2(off[0], off[2], 0, 0).grow(float(print_.spec.width) / 200.0)
			_check(half.encloses(ink), "%s %s lies inside one half of its page (%s in %s)" % [file, id, ink, half])
			_check(print_.get("rot", [0, 0, 0]) == [0, 0, 0], "%s %s is the way up its page is" % [file, id])
			_check(off[1] > 0.0 and off[1] < 0.03, "%s %s lies on its page, not in or over it (%.3f)" % [file, id, off[1]])
			found += 1
	_check(found >= 1, "The films have prints on pages (%d)" % found)

func _on_pips() -> void:
	var found := 0
	for file: String in DirAccess.get_files_at(ENDINGS):
		if not file.ends_with(".gd"): continue
		var props: Dictionary = load(ENDINGS + file).get_script_constant_map().get("DATA", {}).get("props", {})
		for id: String in props:
			var spec: Dictionary = props[id]
			if str(spec.get("spec", {}).get("kind", "")) != "ink_circle" or not spec.has("on") or str(spec.get("stays", "")) not in EndingScene.ROLES: continue
			var pip := SpiritVisual.new()
			root.add_child(pip)
			var ring := Node3D.new()
			pip.upper_body.add_child(ring)
			ring.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(spec.on[0], spec.on[1], spec.on[2]))
			InkCircle.build(ring, spec.spec)
			var share := InkCircle.stamp(ring, pip.upper_body)
			_check(share >= WHOLE, "%s %s is wholly on the pip (%.2f)" % [file, id, share])
			found += 1
			pip.free()
	_check(found >= 2, "The films have prints on pips (%d)" % found)

## A character's own print is laid on its part the first time it is asked for: ink and the patch under it, all of both on the part, in its
## shape, and it goes and comes with the part.
func _on_characters() -> void:
	var found := 0
	for file: String in DirAccess.get_files_at(Talker.FOLDER):
		if not file.ends_with(".json"): continue
		var prints: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Talker.FOLDER + file)).get("prints", {})
		if prints.is_empty(): continue
		var talker := Talker.new()
		talker.setup(file.get_basename(), 0.0)
		root.add_child(talker)
		for part: String in prints:
			_check(not talker.shows(part), "%s has no %s until it is asked for" % [file, part])
			talker.show_parts({part: true})
			var holder := talker.find_child(part, true, false) as Node3D
			_check(holder.get_parent().name == str(prints[part].on), "%s: %s goes along with its part" % [file, part])
			var laid: Array = holder.get_children()
			_check(laid.size() == (2 if prints[part].has("pad") else 1), "%s: %s has its ink and its patch (%d)" % [file, part, laid.size()])
			for mark: MeshInstance3D in laid:
				var share: float = InkCircle.lay(mark, holder.get_parent(), true).share
				_check(share >= WHOLE, "%s: %s is wholly on its part (%.2f)" % [file, part, share])
			talker.show_parts({part: false})
			_check(not talker.shows(part), "%s: %s goes again" % [file, part])
			talker.show_parts({part: true})
			_check(talker.shows(part) and holder.get_children() == laid, "%s: %s comes back as it was" % [file, part])
			found += 1
		talker.free()
	_check(found >= 1, "A character has a print of its own (%d)" % found)
