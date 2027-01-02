extends "res://tests/test_film_clipping.gd"
## A view a film keeps for a talk ("keeps" on a "talk" or a "talk_on"), in a level's opening and in its ending: the rest of the talk is told over that view of the
## film's own, so it shows both pips, whole on a phone's screen, their faces turned enough to be seen, above the panel and
## neither face, out to its eyes, behind the other pip. Where the pips stand is where the level was finished (tests/test_film_clipping.gd stands them). The film is only
## compiled, never played. Every other view of a talk is the talk camera's (presentation/talk/talk_shot.gd).
const Kit = preload("res://presentation/kit/view_fit.gd")
const PHONE := Vector2i(1600, 720)
## A pip, in metres: how tall, how far to a side, how high its eyes are and how far its face stands out in front of it.
const TALL := 1.0
const HALF := 0.4
const EYES := 0.64
const FACE_OUT := 0.3
## How far an eye is to a side of the face's middle, and how far round from the camera (degrees) a face still shows both.
const EYE_ASIDE := 0.18
const SEEN := 65.0
## Half an eye's width.
const EYE := 0.1
## The share of the screen the panel and its name plate cover, from the foot.
const PANEL := 0.3

func _run() -> void:
	root.size = PHONE
	StaticBatch.enabled = false
	var only := OS.get_environment("AY_FILM_KEYS")
	var views := 0
	for key: String in Registry.keys():
		if not only.is_empty() and key not in only.split(","): continue
		for film: String in [str(Dressing.STORIES.get(key, {}).get("opening", "")), str(Index.data(key).get("ending", ""))]:
			if film.is_empty(): continue
			var data: Dictionary = load(ENDINGS + film + ".gd").DATA
			if not EndingScene.whole(data).steps.any(func(step: Dictionary) -> bool: return step.get("keeps", false) or step.get("do") == "talk_on" and data.get("keeps", false)): continue
			views += await _film(key, film, data, film == str(Index.data(key).get("ending", "")))
	_check(views > 0 or not Index.story_on(), "no kept view of a talk was looked at")
	print("ENDING TALK VIEWS: %d views, %d checks, %d failures" % [views, checks, failures])
	quit(1 if failures else 0)

func _film(key: String, film: String, data: Dictionary, ends: bool) -> int:
	var level := Registry.definition(key)
	var index: int = level.stages.size() - 1 if ends else 0
	var world := await _world(key, index)
	var snapshot: Dictionary = _started(key, index).snapshot()
	var finished: Dictionary = ChapterChain.read(key).checkpoints[index + 1] if ends else {"players": {}}
	if ends: snapshot.mechanisms.merge(finished.mechanisms, true)
	world.present(snapshot, true)
	var views := 0
	# Players finish where they like: also with each on the other's spot.
	for swapped: bool in [false, true] if ends else [false]:
		var where: Dictionary = finished.players if not swapped else {"p0": finished.players.p1, "p1": finished.players.p0}
		_stand(world, {}, where)
		var player := EndingPlayer.new()
		world.add_child(player)
		player.set_process(false)
		_check(player.start(world, data, snapshot), "%s: %s starts" % [key, film])
		var compiled: Dictionary = player.compiled
		for at: float in compiled.keeps:
			var found := faults(EndingScene.state(compiled, at), Kit.camera_from(Dressing.STORIES.get(key, {}).merged(world.get("dressing") if world.get("dressing") is Dictionary else {})))
			_check(found.is_empty(), "%s, %s at %.1f s%s: %s" % [key, film, at, " (spots swapped)" if swapped else "", ", ".join(found)])
			views += 1
		player.stop()
		player.free()
	world.free()
	return views

## What is wrong with the pips in the view of `state` (EndingScene.state), seen from `from`.
static func faults(state: Dictionary, from: Vector3) -> Array[String]:
	var back := EndingScene.view_from(from, float(state.camera.orbit), float(state.camera.tilt)).normalized()
	var right := Vector3.UP.cross(back).normalized()
	var up := back.cross(right)
	var half := Vector2(float(PHONE.x) / PHONE.y, 1.0) * float(state.camera.size) * 0.5
	var at := func(point: Vector3) -> Vector3:
		var away: Vector3 = point - state.camera.center
		return Vector3(away.dot(right), away.dot(up), away.dot(back))
	var found: Array[String] = []
	for role: String in EndingScene.ROLES:
		var pip: Dictionary = state.actors[role]
		if pip.hidden or pip.alpha < 0.5: continue
		var feet: Vector3 = at.call(pip.position)
		var head: Vector3 = at.call(pip.position + Vector3.UP * TALL)
		if absf(feet.x) + HALF > half.x or head.y > half.y: found.append("%s is cut off" % role)
		var heading := float(pip.heading)
		var face: Vector3 = at.call(pip.position + Vector3.UP * TALL * EYES + Vector3(sin(heading), 0.0, cos(heading)) * FACE_OUT)
		if face.y < -half.y + PANEL * 2.0 * half.y: found.append("%s's face is behind the panel" % role)
		var turned := rad_to_deg(absf(angle_difference(heading, atan2(back.x, back.z))))
		if turned > SEEN: found.append("%s's face is turned %d degrees away" % [role, roundi(turned)])
		var aside := Vector3(cos(heading), 0.0, -sin(heading)) * EYE_ASIDE
		var eyes: Array = [face, at.call(pip.position + Vector3.UP * TALL * EYES + Vector3(sin(heading), 0.0, cos(heading)) * FACE_OUT + aside), at.call(pip.position + Vector3.UP * TALL * EYES + Vector3(sin(heading), 0.0, cos(heading)) * FACE_OUT - aside)]
		for other: String in EndingScene.ROLES:
			if other == role or state.actors[other].hidden: continue
			var base: Vector3 = at.call(state.actors[other].position)
			var top: Vector3 = at.call(state.actors[other].position + Vector3.UP * (TALL - HALF))
			if top.z <= face.z: continue
			# Its silhouette: a capsule from HALF over its feet to HALF under its crown.
			var low: Vector3 = at.call(state.actors[other].position + Vector3.UP * HALF)
			if eyes.any(func(eye: Vector3) -> bool: return Geometry2D.get_closest_point_to_segment(Vector2(eye.x, eye.y), Vector2(low.x, low.y), Vector2(top.x, top.y)).distance_to(Vector2(eye.x, eye.y)) < HALF + EYE): found.append("%s's face is behind %s" % [role, other])
	return found
