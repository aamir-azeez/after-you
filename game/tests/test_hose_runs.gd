extends SceneTree
## Fog Marsh's hint pipes (kit/hose_run.gd, the dressing's "hose" runs): decoration
## only, so they must keep clear of every floor and crossing the pips use and of the
## ending's rocket landing, every run must build, and the clue must grow stage by
## stage (more runs, stronger glow, more steam).
const Catalog = preload("res://core/journey/fog_marsh_catalog.gd")
const Dressing = preload("res://content/dressing/fog_marsh.gd")
const HoseRun = preload("res://presentation/kit/hose_run.gd")
const PipeOddity = preload("res://presentation/kit/pipe_oddity.gd")
const Props = preload("res://presentation/kit/props.gd")
const FogCover = preload("res://presentation/kit/fog_cover.gd")
const Look = preload("res://presentation/kit/look.gd")
const World = preload("res://presentation/fog_marsh_world.gd")
const STAGES := ["where-the-stream-went", "catch-the-pipsport", "carry-it-home"]
## How far (cm) a pipe above the water keeps from any floor or crossing.
const ROOM := 120.0
## The ending's rocket landing (content/endings/fog_marsh.gd): the desk's spot plus RX, radius of its pad, and the room kept round it.
const DESK := Vector2(11160, 540)
const LANDING := Vector2(11160 + 720, 540 - 520)
const LANDING_RADIUS := 325.0
const LANDING_ROOM := 200.0
## The most nodes one run adds (its root, the pipe, the glow and the steam).
const MOST_NODES := 5
## The marsh water's surface (m; content/water/fog_marsh.gd "still").
const WATER := -0.10
## How far (cm) an oddity keeps from a floor or crossing, from a control or goal, and from a pipe.
const ODDITY_FLOOR := 120.0
const ODDITY_CONTROL := 200.0
const ODDITY_PIPE := 100.0
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var definition: Dictionary = Catalog.definition()
	var props: Dictionary = Dressing.DATA.props
	var floors: Array = []
	for list: String in ["islands", "bridges"]:
		for piece: Dictionary in definition.get(list, []): floors.append(Rect2(Vector2(piece.rect_cm[0], piece.rect_cm[1]), Vector2(piece.rect_cm[2] - piece.rect_cm[0], piece.rect_cm[3] - piece.rect_cm[1])))
	var every: Array = (props.get("*", []) as Array).filter(func(spec: Dictionary) -> bool: return spec.get("style", "") == "hose")
	var all: Array = every.filter(func(spec: Dictionary) -> bool: return not spec.get("link", false))
	_check_links(every.filter(func(spec: Dictionary) -> bool: return spec.get("link", false)), definition)
	_check(not all.is_empty(), "Fog Marsh has hint pipes")
	for spec: Dictionary in all: _check_run(spec, floors)
	var counts: Array[int] = []
	var steam: Array[float] = []
	for number in range(1, STAGES.size() + 1):
		var shown := all.filter(func(spec: Dictionary) -> bool: return int(spec.stage) <= number)
		var vents := 0.0
		for spec: Dictionary in shown:
			for vent: Dictionary in spec.get("vents", []): vents += float(vent.steam)
		counts.append(shown.size())
		steam.append(vents * float(World.GAIN[number - 1]))
	_check(counts[0] > 0 and counts[0] < counts[1] and counts[1] < counts[2], "More runs each stage: %s" % [counts])
	_check(steam[0] > 0.0 and steam[0] < steam[1] and steam[1] < steam[2], "More steam each stage: %s" % [steam])
	_check(World.GAIN[0] < World.GAIN[1] and World.GAIN[1] < World.GAIN[2] and World.GAIN.size() == STAGES.size() and World.STAGES == STAGES, "The glow grows each stage: %s" % [World.GAIN])
	_check_oddities(props, floors, all)
	_check_world_kinds()
	print("HOSE RUNS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A control's link run (laid): it builds in few nodes, starts at a lever's foot and ends at the post of a
## crossing that lever opens, and shows on its own stage only.
func _check_links(links: Array, definition: Dictionary) -> void:
	var levers := {}
	var posts := {}
	for stage: Dictionary in definition.stages:
		for control: Dictionary in stage.get("controls", []) + stage.get("levers", []): levers[Vector2(control.position_cm[0], control.position_cm[1])] = stage.id
	for bridge: Dictionary in definition.bridges: posts[Vector2(bridge.rect_cm[0] + 5, bridge.rect_cm[3] + 15)] = bridge.id
	_check(links.size() == 3, "Three levers the chooser cannot link have a hand-laid link each: %d" % links.size())
	for spec: Dictionary in links:
		var holder := Node3D.new()
		var root := Props.build(_as_built(spec.merged({"kind": "hose_run"})), holder, 0.0, true)
		_check(root != null and root.find_children("*", "MeshInstance3D", true, false).size() <= MOST_NODES - 1, "link at %s builds in few nodes" % [spec.at])
		holder.free()
		var first := Vector2(spec.at[0], spec.at[1])
		var last := first + Vector2(spec.pts.back()[0], spec.pts.back()[1])
		_check(levers.keys().any(func(at: Vector2) -> bool: return at.distance_to(first + Vector2(spec.pts[0][0], spec.pts[0][1])) < 1.0), "link at %s starts at a control's foot" % [spec.at])
		_check(posts.keys().any(func(at: Vector2) -> bool: return at.distance_to(last) < 15.0), "link at %s ends at a crossing's post" % [spec.at])
		_check(World._shows(spec, "hose_run", int(spec.stage)) and not World._shows(spec, "hose_run", int(spec.stage) + 1), "link at %s shows on its own stage only" % [spec.at])

## One run: it builds under a bare node in few nodes, and wherever it rides above the water it keeps ROOM from every floor and crossing and the landing.
func _check_run(spec: Dictionary, floors: Array) -> void:
	var holder := Node3D.new()
	var root := Props.build(_as_built(spec.merged({"kind": "hose_run"})), holder, 0.0, true)
	_check_fogged(root, "run at %s" % [spec.at])
	_check(root != null and root.find_children("*", "MeshInstance3D", true, false).size() <= MOST_NODES - 1, "run at %s builds in few nodes" % [spec.at])
	holder.free()
	var at := Vector2(spec.at[0], spec.at[1])
	var line := HoseRun.line(spec)
	var reach := float(spec.get("radius", HoseRun.RADIUS))
	for end: Vector3 in [line[0], line[line.size() - 1]]:
		_check(end.y + reach / 100.0 <= WATER, "run at %s has no loose end: each goes under the water (top at %.2f m)" % [spec.at, end.y + reach / 100.0])
	var worst := INF
	for point: Vector3 in line:
		if point.y * 100.0 < -reach * 0.5: continue
		var spot := at + Vector2(point.x, point.z) * 100.0
		for rect: Rect2 in floors:
			var inside := rect.grow(ROOM)
			if inside.has_point(spot): _check(false, "run at %s comes within %d cm of a floor at %s" % [spec.at, ROOM, spot])
			worst = minf(worst, _distance(spot, rect))
		_check(spot.distance_to(LANDING) > LANDING_RADIUS + LANDING_ROOM, "run at %s keeps off the rocket landing at %s" % [spec.at, spot])
	_check(worst >= ROOM, "run at %s keeps %d cm from the floors (%d)" % [spec.at, ROOM, worst])

## One oddity a stage, each decoration only: clear of every floor and crossing, every control and goal of its stage, the pipes and the ending's landing; it builds with one moving part that poses at any clock.
func _check_oddities(props: Dictionary, floors: Array, runs: Array) -> void:
	var oddities: Array = (props.get("*", []) as Array).filter(func(spec: Dictionary) -> bool: return spec.get("style", "") in ["valve", "gauge", "junction"])
	var stages: Array = oddities.map(func(spec: Dictionary) -> int: return int(spec.stage))
	stages.sort()
	_check(stages == [1, 2, 3], "One oddity on each stage: %s" % [stages])
	var controls: Array = []
	_points(Catalog.definition(), controls)
	for spec: Dictionary in oddities:
		var at := Vector2(spec.at[0], spec.at[1])
		var reach := (PipeOddity.half(spec.merged({"type": spec.style})) as Vector2).length() * 100.0
		var depth := (PipeOddity.half(spec.merged({"type": spec.style})) as Vector2).y * 100.0
		for rect: Rect2 in floors: _check(_distance(at, rect.grow(depth)) >= ODDITY_FLOOR, "oddity at %s keeps off the floor %s" % [spec.at, rect])
		for point: Vector2 in controls: _check(at.distance_to(point) >= ODDITY_CONTROL, "oddity at %s keeps %d cm from the control at %s" % [spec.at, ODDITY_CONTROL, point])
		for run: Dictionary in runs:
			for point: Vector3 in HoseRun.line(run):
				_check(at.distance_to(Vector2(run.at[0], run.at[1]) + Vector2(point.x, point.z) * 100.0) >= ODDITY_PIPE + reach * 0.5, "oddity at %s keeps off the pipe at %s" % [spec.at, run.at])
		_check(at.distance_to(LANDING) > LANDING_RADIUS + LANDING_ROOM, "oddity at %s keeps off the rocket landing" % [spec.at])
		var holder := Node3D.new()
		var root := Props.build(_as_built(spec.merged({"kind": "pipe_oddity", "type": spec.style})), holder, 0.0, true)
		_check_fogged(root, "oddity at %s" % [spec.at])
		var movers := PipeOddity.movers(root)
		_check(movers.size() == 1, "oddity at %s has one moving part" % [spec.at])
		for clock: float in [0.0, 0.7, 2.3, 41.9]:
			for mover: Node3D in movers: PipeOddity.pose(mover, clock)
		_check(spec.style != "junction" or root.get_node_or_null("Steam") != null, "the junction box lets off steam")
		holder.free()

## A spec as the world builds it: with its look's "glow_order" (island_world.gd _build_dressing).
static func _as_built(spec: Dictionary) -> Dictionary:
	return spec.merged({"glow_order": Look.preset(str(Dressing.DATA.look)).glow_order}, true)

## The fog cover lies over every part of it, as over the piers (FogCover.lies_over).
func _check_fogged(root: Node3D, what: String) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var materials: Array[Material] = [mesh.material_override]
		for index in range(mesh.mesh.get_surface_count() if mesh.mesh != null else 0): materials.append(mesh.get_active_material(index))
		for material: Material in materials:
			if material != null: _check(FogCover.lies_over(material), "%s: the fog lies over its %s" % [what, node.name])

## Every [x, z] under a key that names a spot (cm) in the definition, whatever depth.
func _points(value: Variant, found: Array) -> void:
	if value is Dictionary:
		for key: Variant in value:
			var inner: Variant = value[key]
			if key in ["position_cm", "at", "receiver_route_cm"] and inner is Array and inner.size() == 2 and (inner[0] is float or inner[0] is int): found.append(Vector2(inner[0], inner[1]))
			else: _points(inner, found)
	elif value is Array:
		for inner: Variant in value: _points(inner, found)

static func _distance(spot: Vector2, rect: Rect2) -> float:
	var near := Vector2(clampf(spot.x, rect.position.x, rect.end.x), clampf(spot.y, rect.position.y, rect.end.y))
	return spot.distance_to(near)

## The kind is set into the world, never settled or linted against the floors.
func _check_world_kinds() -> void:
	_check("hose_run" in Props.FIXTURES, "A hose run stands where it is put")
	var extent := Props.extent({"kind": "hose_run", "at": [100, 200], "pts": [[0, 0, 10], [300, 40, 10]]})
	_check(extent.rect.position.x < 1.0 and extent.rect.end.x > 3.9 and not extent.flat, "Its extent is the box of its points: %s" % [extent])

func _check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	print("FAIL: %s" % what)
