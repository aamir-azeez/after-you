extends SceneTree
## Seats at Home (keepsakes/keepsake_builder.gd seats(), home_keepsake_layer.gd
## seats() and seat_near(), home_stage.gd _sit/_stand/_arrive): the Little
## House has two chairs inside and a porch rocker (a second with Together).
## - The explorer that stops on a seat's spot sits (the sit pose, facing the way
##   the seat looks) and stands the moment it walks.
## - An inside chair counts only while the pip is in the house.
## - A wandering pip (the friend's) that reaches a seat goal sits, stays sat, and
##   stands to pick its next goal; a seat taken is not offered to another.
## - Every outside seat is clear of the keepsake's solids, so a wandering pip can walk to it.
const World = preload("res://presentation/island_world.gd")
const Stage = preload("res://presentation/home_stage.gd")
const Catalog = preload("res://services/home_keepsake_catalog.gd")
const HardMode = preload("res://services/hard_mode.gd")
const House = preload("res://presentation/keepsakes/little_house.gd")
const HomeLayout = preload("res://presentation/home_layout.gd")
const SpiritIdle = preload("res://presentation/spirit_idle.gd")
const Main = preload("res://main.gd")
const HOUSE_ID := "a-house-for-two"
## A pip's half width: a path keeps this far from every solid.
const PIP_HALF := 0.2

var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

func _run() -> void:
	var builder := House.new()
	_check(builder.seats({}).size() == 3, "Base: two chairs inside and one rocker")
	_check(builder.seats({"together": true}).size() == 4, "Together adds the second rocker")
	var outside := 0
	for seat: Dictionary in builder.seats({"together": true}):
		if not bool(seat.get("inside", false)): outside += 1
	_check(outside == 2, "The rockers are outside")
	var hard := {}
	for key: String in HardMode.eligible_keys(): hard[key] = {"solo": true, "together": true}
	var home := await _home(hard)
	var stage: Control = home.stage
	var layer: Node3D = home.layer
	var world: Node3D = home.world
	var spirit: Node3D = world.actors.a
	var friend: Node3D = world.actors.b
	var seats: Array = layer.seats()
	_check(seats.size() == 2, "Away from the house only the rockers count: %d" % seats.size())
	for seat: Dictionary in seats:
		_check(not layer.blocks(seat.stand, 0.4), "A wandering pip may stand at %s (clear of the solids)" % seat.key)
	stage._explore_button.pressed.emit()
	# The explorer stops on the first rocker's spot and sits, facing the way it looks.
	var rocker: Dictionary = seats[0]
	spirit.position = rocker.stand + Vector3(0.06, 0, 0.0)
	stage._explore_last = spirit.position
	stage._stick.value = Vector2.ZERO
	for frame in range(4): stage._process(1.0 / 30.0)
	_check(stage._sitting.get("a") == rocker.key, "A pip that stops on a rocker's spot sits on it")
	_check(spirit.pose() == SpiritIdle.SIT, "in the sit pose")
	_check(is_equal_approx(spirit.facing_target, float(rocker.face)), "facing the way the rocker looks")
	_check(layer.seat_near(friend.position, stage._sitting.values()).get("key", "") != rocker.key, "A taken seat is not offered again")
	# Walking stands it up.
	stage._stick.value = Vector2(0, -1)
	for frame in range(3): stage._process(1.0 / 30.0)
	stage._stick.value = Vector2.ZERO
	_check(not stage._sitting.has("a") and spirit.pose() != SpiritIdle.SIT, "A pip that walks on stands up")
	# A chair inside counts only while the pip is in the house.
	var placed: Transform3D = layer.slot_transform(HOUSE_ID)
	spirit.position = placed * (Vector3(House.TABLE.x - House.CHAIR_GAP, 0, House.TABLE.z) * House.SIZE)
	_check(layer.seat_near(spirit.position).is_empty() or layer.staying() != HOUSE_ID, "Outside the stay an inside chair is not offered")
	layer.walked(spirit.position + Vector3(0, 0, 2.0), spirit.position, spirit)
	_check(layer.staying() == HOUSE_ID, "Walking in makes the stay")
	var chair: Dictionary = layer.seat_near(spirit.position)
	_check(chair.get("inside", false), "In the house the chair at the table is a seat")
	layer.leave_stay()
	_check(layer.seats().size() == 2, "and goes when the pip leaves")
	# The friend: walks a seat's path in, sits there for a while, then walks it back out.
	stage.set_exploring(false)
	var path: Array = seats[1].path
	_check(path.size() >= 2 and Vector2(path[path.size() - 1].x, path[path.size() - 1].z).distance_to(Vector2(seats[1].stand.x, seats[1].stand.z)) < 0.01, "A seat's path ends at the seat")
	stage._seat_goal.b = seats[1]
	stage._walk_seat_path("b", path.duplicate(), true)
	friend.position = path[0]
	var legs := 0
	while not stage._sitting.has("b") and legs < 20:
		friend.position = stage._goals.b
		stage._arrive("b")
		legs += 1
	_check(stage._sitting.get("b") == seats[1].key and friend.pose() == SpiritIdle.SIT, "The friend's pip sits when it has walked the path in (%d legs)" % legs)
	_check(legs == path.size(), "after every waypoint, in order")
	_check(float(stage._rests.b) >= stage.SIT_MIN, "and stays sat a while")
	_check(layer._rocking.has(seats[1].key) == not str(seats[1].rock).is_empty(), "A seat that rocks rocks while it is taken")
	stage._arrive("b")
	_check(not stage._sitting.has("b") and friend.pose() != SpiritIdle.SIT, "then stands")
	_check(not layer._rocking.has(seats[1].key), "and the seat stops rocking")
	_check(stage._seat_walk.has("b") and stage._goals.b.is_equal_approx(path[path.size() - 2]), "and walks the path back out, the way it came")
	legs = 0
	while stage._seat_walk.has("b") and legs < 20:
		friend.position = stage._goals.b
		stage._arrive("b")
		legs += 1
	_check(not stage._seat_walk.has("b") and not stage._seat_goal.has("b") and legs == path.size() - 1, "then picks its next goal at the path's start")
	# The friend leaves its own island: over the keepsake isle's bridge to the rocker, step by step, and back.
	friend.position = Vector3(stage._floor.get_center().x, 0.0, stage._floor.get_center().y)
	_check(layer.seat_route(seats[1], stage._floor, stage.SPIRIT_CLEARANCE).is_empty(), "A shut bridge is no way to a seat on the isle")
	for crossing: Dictionary in layer._crossings: layer._pull(crossing.piece, true, true)
	var route: Array[Vector3] = layer.seat_route(seats[1], stage._floor, stage.SPIRIT_CLEARANCE)
	_check(not route.is_empty() and route.size() > seats[1].path.size() and stage._floor.has_point(Vector2(route[0].x, route[0].z)), "A seat on an isle has a route that starts on the friend's island")
	_check(not route.is_empty() and route[route.size() - 1].is_equal_approx(seats[1].path[seats[1].path.size() - 1]), "and ends at the seat")
	stage._seat_walk.b = {"ahead": [], "going_in": true}
	friend.position = route[0] if not route.is_empty() else friend.position
	var blocked := 0
	for leg in range(maxi(route.size() - 1, 0)):
		var span: float = route[leg].distance_to(route[leg + 1])
		for step in range(1, int(span / 0.05) + 2):
			var next: Vector3 = route[leg].lerp(route[leg + 1], minf(1.0, step * 0.05 / maxf(span, 0.001)))
			if stage._step_clear("b", next): friend.position = next
			else: blocked += 1
	_check(not route.is_empty() and blocked == 0 and friend.position.distance_to(route[route.size() - 1]) < 0.01, "The friend walks the whole route to the isle's seat (%d steps refused)" % blocked)
	stage._seat_walk.erase("b")
	friend.position = Vector3(stage._floor.get_center().x, 0.0, stage._floor.get_center().y)
	var offered := 0
	for attempt in range(60):
		if not stage._seat_for("b").is_empty(): offered += 1
	_check(offered > 0, "A wandering friend is offered the isle's rocker (%d of 60)" % offered)
	stage._seat_goal.erase("b")
	layer.shut_bridges(true)
	# Every keepsake's seats come with a path to them that is clear of its solids.
	for id: String in layer._builders:
		var made: RefCounted = layer._builders[id]
		var state: Dictionary = made.full_state()
		var solids: Array = made.solids(state)
		for seat: Dictionary in made.seats(state):
			var way: Array = seat.get("path", [])
			_check(way.size() >= 2, "%s: every seat has a path" % id)
			if way.size() < 2: continue
			var end: Vector3 = way[way.size() - 1]
			_check(Vector2(end.x, end.z).distance_to(Vector2(seat.at.x, seat.at.z)) < 0.01, "%s: a seat's path ends at the seat" % id)
			var worst := INF
			for leg in range(way.size() - 1):
				var span: float = Vector2(way[leg].x, way[leg].z).distance_to(Vector2(way[leg + 1].x, way[leg + 1].z))
				for step in range(int(span / 0.05) + 1):
					var at: Vector3 = way[leg].lerp(way[leg + 1], minf(1.0, step * 0.05 / maxf(span, 0.001)))
					for solid: Rect2 in solids: worst = minf(worst, _away(solid, Vector2(at.x, at.z)))
			_check(worst >= PIP_HALF, "%s: a seat's path stays %.2f m clear of its solids (%.2f)" % [id, PIP_HALF, worst])
			if bool(seat.get("inside", false)):
				var start: Vector3 = way[0]
				_check(not made.stay().has_point(Vector2(start.x, start.z)), "%s: an inside seat's path starts outside the stay, so it goes in through the door" % id)
	await _close(home)
	await _check_ride_facing(hard)
	print("KEEPSAKE SEATS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A carried pip faces the way it hops and never snaps round. The Rolling
## Rail's climb, flight and hop out of the cup are checked frame by frame, any
## other ride for walking on backwards; a turn may trail for a few frames. (In
## the rail's car it looks down the track, whichever way the track takes it.)
func _check_ride_facing(hard: Dictionary) -> void:
	var home := await _home(hard)
	var layer: Node3D = home.layer
	var spirit: Node3D = home.world.actors.a
	home.stage._explore_button.pressed.emit()
	for id: String in layer._builders:
		var area: Rect2 = layer._builders[id].trigger().get("area", Rect2())
		if area.size == Vector2.ZERO or not layer.current_props().has(id): continue
		var placed: Transform3D = layer.slot_transform(id)
		spirit.position = placed * Vector3(area.get_center().x, 0, area.get_center().y)
		spirit.reset_motion()
		layer.select_id(id)
		if not layer.play(id, spirit): continue
		var rail := id == "rolling-home"
		var tween: Tween = layer._play.tween
		var back: Transform3D = (layer._play.anim.rider_frame as Transform3D).affine_inverse()
		var last := spirit.position
		var yaw := INF
		var snap := 0.0
		var run := 0
		var longest := 0
		var checked := 0
		var frames := 0
		while layer.riding() and frames < 900:
			frames += 1
			tween.custom_step(1.0 / 60.0)
			if not layer.riding(): break
			spirit.advance_carried(1.0 / 60.0, false)
			var head: Vector3 = spirit.ride_heading()
			if yaw != INF: snap = maxf(snap, absf(angle_difference(yaw, atan2(head.x, head.z))))
			yaw = atan2(head.x, head.z)
			var moved := Vector2(spirit.position.x - last.x, spirit.position.z - last.z)
			last = spirit.position
			var local := back * spirit.position
			# Off the car: on the stair's side, past the track's reach, or out of the cup.
			if moved.length() < 0.012 or (rail and local.x > -0.85 and local.x < 1.2): continue
			checked += 1
			var away := absf(rad_to_deg(moved.angle_to(Vector2(head.x, head.z))))
			run = run + 1 if away > (50.0 if rail else 95.0) else 0
			longest = maxi(longest, run)
		if rail:
			_check(checked > 40 and longest <= 4, "%s: the pip faces the way it hops, up the stair, off the car and out of the cup (%d frames, %d astray)" % [id, checked, longest])
			_check(snap < deg_to_rad(30.0), "%s: and turns smoothly (%.0f degrees at most in a frame)" % [id, rad_to_deg(snap)])
		else: _check(longest <= 5, "%s: the pip never hops on backwards (%d frames astray)" % [id, longest])
		layer.stop_play()
	await _close(home)

func _home(hard: Dictionary) -> Dictionary:
	Stage._retained_view.clear()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1560, 720)
	root.add_child(viewport)
	var world := World.new()
	viewport.add_child(world)
	world.load_level(HomeLayout.LEVEL)
	world.set_process(false)
	var stage := Stage.new()
	var theme_source := Main.new()
	theme_source._build_theme()
	stage.theme = theme_source.ui_theme
	theme_source.free()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var items: Array[Dictionary] = []
	for item: Dictionary in Catalog.all():
		var earned := item.duplicate(true)
		earned.solo = true
		earned.friend = true
		items.append(earned)
	stage.configure(world, func() -> bool: return true, items, false)
	stage.set_hard(hard, true)
	viewport.add_child(stage)
	stage.set_process(false)
	for frame in range(6):
		await process_frame
		stage._process(0)
	var layer: Node3D = stage._keepsake_layer
	var until := Time.get_ticks_msec() + 8000
	while layer.settling() and Time.get_ticks_msec() < until: await process_frame
	return {"viewport": viewport, "world": world, "stage": stage, "layer": layer}

func _close(home: Dictionary) -> void:
	home.stage.free()
	home.viewport.free()
	await process_frame

## How far `at` is outside `area` (0 inside).
func _away(area: Rect2, at: Vector2) -> float:
	return at.distance_to(Vector2(clampf(at.x, area.position.x, area.end.x), clampf(at.y, area.position.y, area.end.y)))
