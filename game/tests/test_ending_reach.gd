extends SceneTree
## Ending reach: an ending is compiled at runtime from where the pips really
## finished (services/ending_scene.gd never refuses one for its length), so this
## sweeps every place a pip can finish a chapter's last stage, each pip over its
## own half of the goal's plate (core/goal_plate.gd), for either pip carrying,
## and asserts the compiled scene lasts at most EndingScene.LONGEST with finite
## walk paths. The same finishing places compile to the same scene every time.
const EndingScene = preload("res://services/ending_scene.gd")
const GoalPlate = preload("res://core/goal_plate.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Index = preload("res://content/chapters/index.gd")
## The sweep's step across the plate (cm).
const STEP_CM := 10
## How many finishing places are compiled twice for the same-scene check.
const SAME_SAMPLES := 8

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for key: String in Registry.keys():
		var name := str(Index.data(key).get("ending", ""))
		if not name.is_empty(): _chapter(key, load("res://content/endings/%s.gd" % name).DATA)
	print("ENDING REACH: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## One chapter: its world is built once, then every finishing place is compiled.
func _chapter(key: String, data: Dictionary) -> void:
	var level := Registry.definition(key)
	var world: Node3D = Registry.world_script(key).new()
	root.add_child(world)
	world.reduced_motion = true
	world.load_level(level)
	var last: Dictionary = level.stages[-1]
	world.show_stage(last)
	var goal: Dictionary = last.goal
	var anchor := str(data.get("origin", "pips"))
	var origin: Variant = world.ending_anchor(anchor) if anchor not in ["pips", "level"] else Vector3.ZERO
	_check(origin is Vector3, "%s: the ending's origin %s is there in the world" % [key, anchor])
	if not origin is Vector3:
		world.free()
		return
	var centre := Vector2i(int(goal.position_cm[0]), int(goal.position_cm[1]))
	var plate: bool = goal.get("plate", false)
	var half := Vector2i(int(goal.plate_cm[0]), int(goal.plate_cm[1])) if plate else Vector2i.ONE * int(goal.radius_cm)
	var cells := {}
	for slot: String in ["p0", "p1"]: cells[slot] = _cells(slot, centre, half, plate, int(goal.radius_cm))
	var surface := str(goal.surface_id)
	var place := func(cell: Vector2i) -> Vector3: return world._floor_point([cell.x, cell.y], surface)
	var longest := 0.0
	var worst := ""
	var runs := 0
	var over := 0
	var broken := 0
	for carrier_slot: String in ["p0", "p1"]:
		var other_slot := "p1" if carrier_slot == "p0" else "p0"
		var carrier_cells: Array = cells[carrier_slot]
		var other_cells: Array = cells[other_slot]
		# One pip's walk and the other's follow each other, so each pip is swept over its
		# whole half while the other stands at the probes: its half's middle and edges.
		for carrier_swept: bool in [true, false]:
			var swept: Array = carrier_cells if carrier_swept else other_cells
			var probes := _probes(other_cells if carrier_swept else carrier_cells)
			for cell: Vector2i in swept:
				for probe: Vector2i in probes:
					var carrier_at: Vector2i = cell if carrier_swept else probe
					var other_at: Vector2i = probe if carrier_swept else cell
					var compiled := EndingScene.compile(data, _at(place.call(carrier_at), place.call(other_at), origin))
					runs += 1
					var duration := float(compiled.duration)
					if duration > EndingScene.LONGEST: over += 1
					if not _valid(compiled): broken += 1
					if duration > longest:
						longest = duration
						worst = "%s carries, carrier at %s, other at %s" % [carrier_slot, carrier_at, other_at]
	_check(over == 0, "%s: no finishing place makes the ending last over %d s (%d of %d did)" % [key, int(EndingScene.LONGEST), over, runs])
	_check(broken == 0, "%s: every finishing place gives finite walk paths (%d of %d did not)" % [key, broken, runs])
	print("ENDING REACH %s (%s): %d compiles, longest %.2f s, %s" % [key, anchor, runs, longest, worst])
	# The same inputs compile to the same scene, every time.
	var same := true
	for index in range(SAME_SAMPLES):
		var carrier_at: Vector3 = place.call((cells.p0 as Array)[index * 7 % (cells.p0 as Array).size()])
		var other_at: Vector3 = place.call((cells.p1 as Array)[index * 5 % (cells.p1 as Array).size()])
		same = same and EndingScene.compile(data, _at(carrier_at, other_at, origin)) == EndingScene.compile(data, _at(carrier_at, other_at, origin))
	_check(same, "%s: the same finishing places compile to the same scene" % key)
	world.free()

## `at` for EndingScene.compile as the player works it out (the camera never changes a length).
func _at(carrier: Vector3, other: Vector3, origin: Vector3) -> Dictionary:
	return {"carrier": carrier, "other": other, "origin": origin, "camera": origin, "camera_size": 12.0}

## The cells (cm) a pip of `slot` can stand on at the goal: its half of the plate, or the radius circle.
func _cells(slot: String, centre: Vector2i, half: Vector2i, plate: bool, radius: int) -> Array:
	var found: Array = []
	for dx in range(-half.x, half.x + 1, STEP_CM):
		for dz in range(-half.y, half.y + 1, STEP_CM):
			var cell := centre + Vector2i(dx, dz)
			if plate:
				if GoalPlate.on_half(slot, centre, half, cell): found.append(cell)
			elif dx * dx + dz * dz <= radius * radius: found.append(cell)
	return found

## A half's middle cell and its farthest cells in each direction.
func _probes(cells: Array) -> Array:
	var probes: Array = []
	var mean := Vector2.ZERO
	for cell: Vector2i in cells: mean += Vector2(cell)
	mean /= float(cells.size())
	var middle: Vector2i = cells[0]
	for cell: Vector2i in cells:
		if Vector2(cell).distance_to(mean) < Vector2(middle).distance_to(mean): middle = cell
	probes.append(middle)
	for axis: int in [0, 1]:
		for direction: int in [-1, 1]:
			var pick: Vector2i = cells[0]
			for cell: Vector2i in cells:
				if cell[axis] * direction > pick[axis] * direction: pick = cell
			if pick not in probes: probes.append(pick)
	return probes

## Every walk's places are finite and every pip's moves go forward in time.
func _valid(compiled: Dictionary) -> bool:
	var duration := float(compiled.duration)
	if not is_finite(duration) or duration <= 0.0: return false
	for role: String in EndingScene.ROLES:
		var before := 0.0
		for move: Dictionary in compiled.actors[role].moves:
			var to: Vector3 = move.to
			if not (is_finite(to.x) and is_finite(to.y) and is_finite(to.z)): return false
			if float(move.time) < 0.0 or float(move.at) + 1e-6 < before: return false
			before = float(move.at)
	return true

func _check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)
	return condition
