extends RefCounted





















const MainKit = preload("res://_capture/presets/_main.gd")
const Home = preload("res://_capture/presets/home.gd")

func run(cap: Object, shot: Dictionary) -> void:
	var app: Node = await MainKit.open(cap, shot)
	app.set_process(false)
	var state: Dictionary = shot.get("state", {})
	await Home.look(cap, app, str(state.get("look", "full")))
	var stage: Control = app.home_stage_view
	stage.set_process(false)
	var layer: Node3D = stage._keepsake_layer
	var id := str(shot.id)
	if shot.has("clip"):
		state = state.duplicate()
		state.moment = 0.0
	if state.has("moment"): _moment(app, layer, id, state)
	var sat := {}
	if state.has("sit"):
		sat = await _sit(cap, app, stage, layer, id, state.sit)

		if state.sit.has("also"): await _sit(cap, app, stage, layer, id, state.sit.also)
	if shot.get("hide_pip", false): app.world.actors.a.visible = false
	var at: Vector3 = layer.point_of(id)

	if not sat.is_empty() and shot.get("camera", {}).get("on_seat", false):
		at = sat.top
		shot.camera.lift = float(sat.top.y) + float(shot.camera.get("lift", 0.1))
	var home: Camera3D = app.world.camera
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = home.near
	camera.far = home.far
	camera.size = float(shot.get("camera", {}).get("size", 6.0))
	camera.environment = home.environment
	camera.cull_mask = home.cull_mask
	app.world.add_child(camera)
	var basis := Basis(Vector3.UP, deg_to_rad(float(shot.get("camera", {}).get("yaw", 0.0)))) * home.global_basis
	var forward := -basis.z
	var pan: Array = shot.get("camera", {}).get("pan", [0.0, 0.0])
	var aim := Vector3(at.x, float(shot.get("camera", {}).get("lift", 1.3)), at.z) + home.global_basis.x * float(pan[0]) + home.global_basis.y * float(pan[1])
	camera.global_transform = Transform3D(basis, aim - forward * 40.0)
	camera.make_current()
	for child: Node in app.overlay.get_children():
		if child is CanvasItem: (child as CanvasItem).modulate.a = 0.0
	stage.modulate.a = 0.0
	if not shot.has("clip"):
		await cap.save(str(shot.name), 6)
		return
	var clock := [0.0]
	var step := func(t: float) -> void:
		if layer.playing():
			var tween: Tween = layer._play.tween
			while clock[0] < t - 0.0001:
				tween.custom_step(minf(t - clock[0], 1.0 / 60.0))
				clock[0] += 1.0 / 60.0


				var rider: Node3D = app.world.actors.a
				if layer.riding(): rider.advance_carried(1.0 / 60.0, false)
				else: rider.advance_motion(Vector3.ZERO, 1.0 / 60.0, false)
	await cap.clip(str(shot.name), cap.clip_times(shot.clip, 4.0), step)

static func _moment(app: Node, layer: Node3D, id: String, state: Dictionary) -> void:
	var actor: Node3D = app.world.actors.a
	actor.visible = true

	if layer.playing(): layer.stop_play()

	app.world.set("reduced_motion", false)
	var placed: Transform3D = layer.slot_transform(id)
	var how: Variant = state.get("from", "area")
	if how is String and how == "line":
		actor.position = placed * Vector3(0, 0, 0.7)
		layer.walked(placed * Vector3(0, 0, -0.7), actor.position, actor)
	elif how is String:
		var inside: Vector3 = layer.trigger_point(id)
		actor.position = inside
		layer.walked(inside + Vector3(0, 0, 4.0), inside, actor)
	else:
		actor.position = placed * Vector3(float(how[0]), float(how[1]), float(how[2]))
		layer.walked(actor.position + Vector3(0, 0, 4.0), actor.position, actor)
		if not layer.playing(): layer.play(id, actor)
	if not layer.riding(): actor.position.y = layer.ground_height(actor.position)
	if layer.playing():
		var tween: Tween = layer._play.tween
		tween.pause()

		var left := float(state.moment)
		while left > 0.0:
			tween.custom_step(minf(left, 1.0 / 60.0))
			left -= 1.0 / 60.0
	var toward := placed.origin - actor.position
	if toward.length() > 0.1 and not layer.riding(): actor.rotation.y = atan2(toward.x, toward.z)
	print("NOTE moment %s playing=%s" % [id, layer.playing()])


static func _sit(cap: Object, app: Node, stage: Control, layer: Node3D, id: String, spec: Dictionary) -> Dictionary:
	app.world.set("reduced_motion", false)
	var role := str(spec.get("who", "a"))
	var actor: Node3D = app.world.actors[role]
	actor.visible = true
	var placed: Transform3D = layer.slot_transform(id)
	var inside: bool = bool(spec.get("inside", false))
	if inside:

		var door: Vector3 = placed * Vector3(0.0, 0.0, 0.2)
		var walker: Node3D = app.world.actors.a
		walker.position = door
		layer.walked(door + Vector3(0, 0, 3.0), door, walker)
		if role != "a": walker.visible = false
	var seats: Array = []
	for seat: Dictionary in layer.seats():
		if seat.id == id and seat.inside == inside: seats.append(seat)
	if seats.is_empty():
		print("NOTE sit: no seat")
		return {}
	var seat: Dictionary = seats[int(spec.get("seat", 0)) % seats.size()]
	var gap := float(spec.get("gap", 0.0))


	if spec.has("route_at"):
		for crossing: Dictionary in layer._crossings: layer._pull(crossing.piece, true, true)
		var route: Array = layer.seat_route(seat, stage._floor, 0.4)
		if route.is_empty():
			print("NOTE no route")
			return {}
		var total := 0.0
		for i in range(route.size() - 1): total += route[i].distance_to(route[i + 1])
		var left: float = float(spec.route_at) * total
		var index := 0
		while index < route.size() - 2 and left > route[index].distance_to(route[index + 1]):
			left -= route[index].distance_to(route[index + 1])
			index += 1
		var leg: Vector3 = route[index + 1] - route[index]
		actor.position = route[index].lerp(route[index + 1], clampf(left / maxf(leg.length(), 0.001), 0.0, 1.0))
		actor.position.y = layer.ground_height(actor.position)
		actor.facing.rotation.y = atan2(-leg.x, -leg.z)
		actor.facing_target = actor.facing.rotation.y
		await cap.frames(int(spec.get("wait", 20)))
		return {"top": actor.position}
	if spec.has("path_at"):
		var at_path: int = clampi(int(spec.path_at), 0, seat.path.size() - 1)
		var next_i: int = mini(at_path + 1, seat.path.size() - 1)
		var heading: Vector3 = seat.path[next_i] - seat.path[at_path]
		actor.position = seat.path[at_path]
		actor.position.y = layer.ground_height(actor.position)
		actor.facing.rotation.y = atan2(-heading.x, -heading.z)
		actor.facing_target = actor.facing.rotation.y
		await cap.frames(int(spec.get("wait", 30)))
		return {"top": actor.position}
	var toward := Vector3(sin(float(seat.face)), 0.0, cos(float(seat.face)))
	var from: Vector3 = actor.position
	actor.position = seat.stand + toward * gap
	if inside and role == "a": layer.walked(from, actor.position, actor)
	actor.position.y = layer.ground_height(actor.position)
	if gap > 0.0:
		actor.facing.rotation.y = atan2(-toward.x, -toward.z)
		actor.facing_target = actor.facing.rotation.y
	else:
		stage._sit(role, seat)
	await cap.frames(int(spec.get("wait", 30)))

	for frame in range(90):
		actor.advance_motion(Vector3.ZERO, 1.0 / 60.0, false)
		await cap.frames(1)
	if gap == 0.0:

		var body: Node3D = actor.get("upper_body")
		var feet: Array = actor.get("feet")
		print("NOTE sit %s: seat top %s, actor %s, body %s, head %s, feet %s" % [role, seat.top, actor.global_position, body.global_position if body else "-", actor.get("head").global_position, feet[0].global_position])
	return seat
