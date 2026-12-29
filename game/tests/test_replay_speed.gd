extends "res://tests/test_talk_replay.gd"
## A replay held on Fast-forward, skipped or paused, and a view that is dragged and zoomed (presentation/playback_pace.gd): the
## characters' lines, the pips' reactions, and the shake, dust and walks of the world. The chapter screen's own steppers, driven
## tick by tick.
const EndReactions = preload("res://presentation/end_reactions.gd")
const ChatBubble = preload("res://presentation/chat_bubble.gd")
const RunStore = preload("res://services/run_reaction_store.gd")
const PlaybackPace = preload("res://presentation/playback_pace.gd")
const Track = preload("res://services/run_reaction_track.gd")
const LINES := [[30, "one"], [60, "two"], [90, "three"], [200, "four"]]
const FACES := [{"tick": 40, "id": "happy"}, {"tick": 130, "id": "sad"}, {"tick": 220, "id": "heart"}]
const DELTA := 1.0 / 30.0
const FAST := 4
var screen: Node

func _run() -> void:
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	for name: String in FakeApi.TURNS[0]: fixtures[name] = FakeApi.fixture(name)
	DirAccess.make_dir_recursive_absolute(directory)
	var file := FileAccess.open(directory.path_join("relay_isles.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"id": "relay-isles", "cues": {}, "scenes": LINES.map(func(entry: Array) -> Dictionary: return {"trigger": entry[1], "lines": [{"speaker": "pip", "place": "bubble", "text": "Placeholder %s." % entry[1]}]})}))
	file.close()
	TalkScript.folder = directory + "/"
	screen = await _solo_screen(2)
	screen.settings.reduced_motion = false
	screen.world.reduced_motion = false
	screen.world.big_change_shake = true
	for name: String in FakeApi.TURNS[0].slice(0, 2):
		screen.level_talk.notes.keep(_hashes[name], {"tempers": {"p0": "calm", "p1": "calm"}, "me": "p0", "said": LINES})
		RunStore.new().keep(_hashes[name], FACES)
	_fast()
	_skip()
	_pause_holds()
	_view()
	await _effects()
	await _close(screen)
	TalkScript.folder = TalkScript.FOLDER
	for player: String in [HOST, GUEST]: OpenTurnStore.erase_owner(player)
	for filename: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	print("REPLAY SPEED: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _replay() -> void:
	screen._start_replay(screen.journey.prior_recording(), screen.journey.checkpoint(), screen.journey.memory_chain()[-1])

## One physics tick and one frame of the screen and what hangs on it.
func _frame() -> void:
	screen.controls.fast_forward_button._mouse = false
	_step(false)

func _step(held: bool) -> void:
	screen.controls.fast_forward_button._mouse = held
	screen._physics_process(DELTA)
	_draw(DELTA)

func _draw(delta: float) -> void:
	screen.level_talk.bubbles.advance(delta)
	for bubble: Node in _bubbles(): bubble._process(delta)

func _bubbles() -> Array:
	return screen.hud.get_children().filter(func(node: Node) -> bool: return node is EndReactions.Bubble and not node.is_queued_for_deletion())

func _fast() -> void:
	_replay()
	var up: Array = []
	var text := ""
	var most := 0
	var gone := -1
	while screen.mode == "replay":
		_step(true)
		var tick := int(screen.sim.tick)
		var now: String = screen.level_talk.bubbles.text()
		if now != text and not now.is_empty(): up.append([now, tick])
		text = now
		most = maxi(most, _bubbles().size())
		if gone < 0 and tick > 50 and _bubbles().is_empty(): gone = tick
	_same(up.map(func(entry: Array) -> String: return entry[0]), ["Placeholder one."], "Held fast, a line is read to its end, and one that would come after its moment is not said")
	_check(int(up[0][1]) - 30 <= FAST, "and it comes on its own tick (%s)" % [up])
	_check(most <= 2, "Held fast, each pip has one reaction over it at most (%d)" % most)
	var life := int(ceilf((Track.BUBBLE_SECONDS + 0.3) * 30.0))
	_check(gone > 0 and gone <= 40 + life + FAST * 2, "A reaction lives as many of the turn's ticks as at its own pace (gone on %d, %d of them)" % [gone, life])

func _skip() -> void:
	_replay()
	_same([_bubbles().size(), screen.level_talk.bubbles.busy()], [0, false], "Played again, the replay starts with nothing left up")
	while int(screen.sim.tick) < 50: _frame()
	_check(_bubbles().size() == 2 and screen.level_talk.bubbles.busy(), "A line and a reaction on each pip are up at the skip")
	screen._skip_memory_wait()
	screen._physics_process(DELTA)
	_same([_bubbles().size(), screen.level_talk.bubbles.busy()], [0, false], "Skip takes the line and the reactions with it at once")
	while screen.mode == "replay": screen._physics_process(DELTA)
	_same([_bubbles().size(), screen.level_talk.bubbles.busy()], [0, false], "and nothing of the skipped ticks is said or shown at the end")

func _pause_holds() -> void:
	_replay()
	while int(screen.sim.tick) < 45: _frame()
	var line: String = screen.level_talk.bubbles.text()
	var age: float = screen.level_talk.bubbles._up.age
	screen._pause()
	screen._process(DELTA)
	_check(screen.world.pace.now() == 0.0, "A pause holds the turn's clock")
	for _index in 200: for bubble: Node in _bubbles(): bubble._process(DELTA)
	screen._resume_replay()
	_check(_bubbles().size() == 2 and _bubbles().all(func(bubble: Control) -> bool: return bubble.modulate.a == 1.0), "A pause keeps the reactions as they were")
	_same([screen.level_talk.bubbles.text(), screen.level_talk.bubbles._up.age], [line, age], "and the line")
	screen._process(DELTA)
	_check(screen.world.pace.now() > 0.0, "Resume goes on with it")

## The view goes, the pips stand: every tail stays on its pip in the same frame.
func _view() -> void:
	var rig: Node = screen.world.camera_exploration
	var talk: Control = screen.level_talk.bubbles._up.bubble
	for bubble: Control in _bubbles() + [talk]: bubble._process(DELTA)
	for step in 30: talk._process(DELTA)
	var stood: Vector2 = talk.stands
	var worst := 0.0
	var tail := 0.0
	for index in 40:
		if index < 20: rig.pan_pixels(Vector2(9, 3))
		else: rig.zoom(0.98)
		rig._process(DELTA)
		for bubble: Control in _bubbles():
			bubble._process(0.0)
			worst = maxf(worst, _off(bubble))
		talk._process(DELTA)
		tail = maxf(tail, talk._tip.distance_to(talk.follow.call()))
	_check(worst < 1.0, "Dragged and zoomed, a reaction's tail stays on its pip on every frame (%.1f px off)" % worst)
	_check(tail < 1.0, "and so does a line's (%.1f px off)" % tail)
	_check(talk.stands == stood, "while the line itself stands still to be read")
	# Dragged until the pips are out of the picture, and under a button.
	for index in 60: rig.pan_pixels(Vector2(30, -20))
	rig._process(DELTA)
	var picture := Rect2(Vector2.ZERO, screen.hud.size)
	for bubble: Control in _bubbles():
		bubble._process(0.0)
		_check(picture.encloses(Rect2(bubble.position, bubble.size)), "A reaction stays on the screen when its pip is dragged off it (%s)" % bubble.position)
	var free: Control = _bubbles()[0]
	var body := Rect2(free.position, free.size)
	free.avoid = func() -> Array: return [body]
	free._process(0.0)
	_check(not Rect2(free.position, free.size).intersects(body) and picture.encloses(Rect2(free.position, free.size)), "and clear of a button")
	# A pip behind the camera and back.
	var chat: Control = ChatBubble.pop(screen.hud, Vector2(400, 300), "Placeholder.", "peach", {}, 3.0, func() -> Variant: return null)
	chat._process(DELTA)
	var hidden := not chat.visible
	chat.follow = func() -> Variant: return Vector2(400, 300)
	chat._process(DELTA)
	_check(hidden and chat.visible, "A chat line comes back with its pip")
	chat.free()
	rig.reset_view()

func _off(bubble: Control) -> float:
	return (bubble.position + Vector2(bubble.size.x * 0.5, bubble.size.y) + bubble._lean).distance_to(bubble.follow.call())

func _effects() -> void:
	var world: Node3D = screen.world
	var rig: Node = world.camera_exploration
	rig.settle()
	# A thud at the turn's own pace, and one at Fast-forward.
	var lengths: Array = []
	var gains: Array = []
	for ticks: int in [1, FAST]:
		world.pace.shown(ticks)
		var slot: int = rig._kick_next
		world.impacts.play(&"thud", world.actors.values()[0].global_position)
		world.impacts.advance(0.0)
		lengths.append(rig._kick_seconds[slot])
		gains.append(rig._kick_gain[slot])
	_check(lengths[0] > 0.0 and is_equal_approx(lengths[1] * FAST, lengths[0]), "At speed the shake settles as many ticks after its thud (%s s)" % [lengths])
	_check(is_equal_approx(gains[0], gains[1]), "and is no stronger (%s)" % [gains])
	var puffs: Array = world.impacts._puffs.filter(func(puff: RefCounted) -> bool: return puff.busy)
	_check(puffs.size() == 2, "Each thud leaves its dust")
	var spots: Array = puffs.map(func(puff: RefCounted) -> Vector3: return puff.root.global_position)
	var ages: Array = puffs.map(func(puff: RefCounted) -> float: return puff._age)
	world.pace.shown(FAST)
	world._process(0.05)
	_check(range(2).all(func(index: int) -> bool: return is_equal_approx(puffs[index]._age - ages[index], 0.05 * FAST)), "Dust fades on the replay's clock")
	rig.pan_pixels(Vector2(60, 20))
	rig._process(DELTA)
	_check(range(2).all(func(index: int) -> bool: return puffs[index].root.global_position.is_equal_approx(spots[index])), "and stays where it came up as the view goes")
	# The shake adds to a dragged view and gives it back.
	rig.settle()
	rig._process(0.0)
	var still: Vector3 = rig.camera.position
	world.pace.shown(1)
	world.impacts.play(&"thud", world.actors.values()[0].global_position)
	world.impacts.advance(0.0)
	rig._process(0.04)
	_check(not rig.camera.position.is_equal_approx(still), "A thud sways the dragged view")
	rig.settle()
	_check(rig.camera.position.is_equal_approx(still), "and a pause in the middle of it leaves the view where it was")
	# A jump in the turn takes what landed before it away.
	world.impacts.play(&"thud", world.actors.values()[0].global_position)
	world.impacts.advance(0.0)
	world.impacts.begin(true)
	_check(not rig.shaking() and not world.impacts._puffs.any(func(puff: RefCounted) -> bool: return puff.busy), "A skip leaves no shake and no dust")
	# Said for one physics tick only: a finger lifted is felt at once.
	world.pace.shown(FAST)
	_check(world.pace.hurried(), "Held, the turn goes quicker")
	await physics_frame
	await physics_frame
	_check(PlaybackPace.of(world) == 1.0, "Let go, it goes at its own pace")
