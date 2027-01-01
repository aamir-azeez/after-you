extends "res://tests/test_film_props.gd"
## What a film has to show stands whole on the screen between the letterbox bars, on a phone-shaped, a wide and a 4:3 screen:
## each pip from feet to leaf and the named points, from where the pips stand as the film's talk places them.
const EndingScene = preload("res://services/ending_scene.gd")
## Film to its level, stage, talk and points to see (metres from the film's origin).
const SHOWN := {"rolling_film_2": {"key": "rolling-home@2", "talk": "done", "story": "res://content/story/rolling_home.gd", "points": [[0, 0, 0], [0, 1.3, 0]]}}
const SCREENS: Array[Vector2i] = [Vector2i(2340, 1080), Vector2i(1920, 1080), Vector2i(1440, 1080)]

func _run() -> void:
	# The door is the story's: the film is shown only with it on.
	OS.set_environment(Index.STORY_ENV, "1")
	for film: String in SHOWN: await _framed(film, SHOWN[film])
	print("FILM FRAMES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _framed(film: String, wanted: Dictionary) -> void:
	var chain := ChapterChain.read(wanted.key)
	var index: int = chain.definition.stages.size() - 1
	var finished: Dictionary = chain.checkpoints[index + 1]
	var walk: Dictionary = load(wanted.story).DATA.walks[wanted.talk]
	for screen: Vector2i in SCREENS:
		root.size = screen
		var world := await _world(wanted.key, index)
		var snapshot: Dictionary = _started(wanted.key, index).snapshot()
		snapshot.mechanisms.merge(finished.mechanisms, true)
		world.present(snapshot, true)
		for slot: String in world.actors:
			var spot: Array = walk["orange" if slot == "p0" else "blue"]
			var stood := Vector3(spot[0] / 100.0, float(finished.players[slot].get("height", 0)) / 100.0, spot[1] / 100.0)
			world.actors[slot].position = stood
			world.actor_targets[slot] = stood
		var player := EndingPlayer.new()
		world.add_child(player)
		player.set_process(false)
		_check(world.ending_anchor("rolling_door") is Vector3, "the door the film is about stands there")
		_check(player.start(world, load(ENDINGS + film + ".gd").DATA, snapshot), "%s starts" % film)
		var size := root.get_visible_rect().size
		# Once the first camera move is over, and as the film ends.
		for at: float in [2.0, float(player.compiled.duration) - 0.9]:
			player._see(EndingScene.state(player.compiled, at).camera)
			var seen_at: Array[Vector3] = []
			for role: String in EndingScene.ROLES:
				var feet: Vector3 = EndingScene.position_of(player.compiled, role, at)
				seen_at.append_array([feet, feet + Vector3.UP * EndingScene.FOLLOW_LIFT])
			var origin: Vector3 = player._at.origin
			for point: Array in wanted.points: seen_at.append(origin + Vector3(point[0], point[1], point[2]))
			var camera: Camera3D = world.camera
			for point: Vector3 in seen_at:
				var on := camera.unproject_position(world.to_global(point)) / size
				_check(Rect2(0.0, EndingPlayer.BAR_SHARE, 1.0, 1.0 - EndingPlayer.BAR_SHARE * 2.0).has_point(on), "%s at %s, %.1f s: %s is at %s of the screen" % [film, screen, at, point, on])
		player.free()
		world.free()
