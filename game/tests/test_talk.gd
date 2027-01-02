extends SceneTree
## A talk as data, with no screen: a story script's level read as it is (services/talk_script.gd), the words each personality
## says, when its cues come up (services/talk_cues.gd), one long talk walked and skipped (services/talk_run.gd), the voice that
## goes with the letters (services/talk_voice.gd) and what a recorded turn keeps of it (services/talk_notes.gd).
const TalkScript = preload("res://services/talk_script.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const TalkRun = preload("res://services/talk_run.gd")
const Room = preload("res://presentation/talk/talk_room.gd")
const TalkShot = preload("res://presentation/talk/talk_shot.gd")
const EndingPlayer = preload("res://presentation/ending_player.gd")
const TalkCamera = preload("res://presentation/talk/talk_camera.gd")
const GoOn = preload("res://presentation/talk/talk_go_on.gd")
const TalkWindow = preload("res://presentation/talk/talk_window.gd")
const TalkVoice = preload("res://services/talk_voice.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const TalkNotes = preload("res://services/talk_notes.gd")
const Personality = preload("res://services/personality.gd")
const CastNames = preload("res://services/cast_names.gd")
const ChapterControls = preload("res://presentation/chapter_controls.gd")
const DisplayNames = preload("res://services/display_names.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const Index = preload("res://content/chapters/index.gd")
const Bubble = preload("res://presentation/talk/talk_bubble.gd")
const TalkView = preload("res://presentation/talk/talk_view.gd")
const Sticker = preload("res://presentation/talk/talk_sticker.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PostCard = preload("res://presentation/talk/post_card.gd")
const Talker = preload("res://presentation/kit/talker.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const FIXTURES := "res://tests/fixtures/talk/"
var checks := 0
var failures := 0
var file := "user://talk-test-%s" % Crypto.new().generate_random_bytes(8).hex_encode()

func _initialize() -> void:
	# From the first frame on: before it the root is not in the tree yet.
	await process_frame
	_script()
	_spoken()
	_pairs()
	_cues()
	_long()
	_card()
	_voice()
	_notes()
	_noises()
	_taps()
	_holder()
	_names()
	_walker()
	_looks()
	_room()
	_framing()
	_shipped()
	_windows()
	_window_pips()
	_cut_away()
	for end: String in ["-seen.json", "-notes.json", "-names.json"]:
		if FileAccess.file_exists(file + end): DirAccess.remove_absolute(file + end)
	# What was let go is gone before the engine is.
	for _frame in 2: await process_frame
	print("TALK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Every window drawn so far has its drawings and their times, and opens over nobody.
func _windows() -> void:
	_finds_its_place()
	for name: String in ResourceLoader.list_directory(TalkWindow.FOLDER):
		if name.get_extension() != "webp": continue
		var look := {"look": name.get_basename()}
		var rows := TalkWindow.rows(look)
		var sheet: Texture2D = load(TalkWindow.sheet(look))
		_check(sheet.get_width() == sheet.get_height() * rows.holds.size() and int(rows.get("rang", 0)) < rows.holds.size(), "%s has a time for each drawing" % name)
		_check(TalkWindow.drawing(rows, 0.0, false) == 0 and TalkWindow.drawing(rows, 0.0, true) == rows.holds.size() - 1, "%s starts with the first, and shows the last under Reduce motion" % name)
		var held := TalkWindow.held(rows)
		var scenes: Array = rows.get("scenes", [0]) + [rows.holds.size()]
		for index in scenes.size() - 1:
			var from := int(scenes[index])
			var to := int(scenes[index + 1])
			_check(rows.get("loop", false) or rows.get("shuts", false) or TalkWindow.length({"holds": held.holds.slice(from, to)}) >= TalkWindow.FULL + (TalkWindow._grown_at(rows) if from == 0 else 0.0) - 0.001 and held.holds.slice(from, to - 1) == rows.holds.slice(from, to - 1), "%s is seen at its full size long enough, a scene's last drawing the longest" % name)
	_check(TalkWindow.drawing({"holds": [1.0, 1.0]}, 9.0, false) == 1 and TalkWindow.drawing({"holds": [1.0, 1.0], "loop": true}, 9.5, false) == 1 and TalkWindow.drawing({"holds": [1.0, 1.0], "loop": true}, 8.5, false) == 0, "One goes round, the other stays")
	var gone := {"holds": [1.0, 1.0], "shuts": true}
	_check(TalkWindow.held(gone) == gone and is_equal_approx(TalkWindow.arrives(gone, false), 2.0 + TalkWindow.SHUT), "One that shuts is gone after its last drawing, and the words wait for that")
	_check(is_equal_approx(TalkWindow.arrives(gone, true), 2.0) and TalkWindow.arrives({"holds": [1.0, 1.0]}, true) == 0.0, "With Reduce motion the words still wait for one that shuts, and for no other")
	_check(TalkWindow.sheet({"look": "window_1", "variant": 9}) == TalkWindow.sheet({"look": "window_1"}) and TalkWindow.sheet({"look": "nobody"}).is_empty(), "A variant nobody drew is the plain one, a look nobody drew is none")
	var safe := Rect2(40, 0, 1200, 720)
	var bell := Rect2(700, 260, 90, 120)
	for taken: Array in [[], [Rect2(500, 200, 160, 200)], [Rect2(500, 200, 160, 200), Rect2(820, 200, 160, 200)]]:
		var here := TalkWindow.spot(bell, safe, taken)
		_check(safe.encloses(here) and not here.intersects(bell) and not taken.any(func(rect: Rect2) -> bool: return rect.intersects(here)), "A window opens beside the bell and over nobody: %s" % here)
	_same([TalkWindow.leaves(Vector2(100, 100), Vector2(500, 100), [Rect2(50, 50, 200, 100)]), TalkWindow.leaves(Vector2(100, 100), Vector2(500, 100), [Rect2(50, 150, 200, 100)])], [148.0, 0.0], "The bell's rings set off where nobody stands on their way")
	var free := TalkWindow.spot(Rect2(), safe, [])
	_check(free.size.y >= TalkWindow.SIDES[0] * safe.size.y - 0.1 and free.get_center().distance_to(safe.get_center()) < safe.size.y * TalkWindow.LOOK, "With nobody in its way it is big, and in the middle: %s" % free)

## One that stays up over a new view goes to where it is clear in that, and waits while the camera is on its way.
func _finds_its_place() -> void:
	var window := TalkWindow.new()
	window.reduced = true
	root.add_child(window)
	var there := [true]
	var taken: Array = [Rect2()]
	window.there = func() -> bool: return there[0]
	window.around = func() -> Array: return [Rect2(), taken]
	window.open({"look": "window_1"})
	window._process(0.0)
	var first := window.place()
	taken[0] = Rect2(first.position, first.size * Vector2(0.25, 1.0))
	window._process(0.0)
	_same(window.place(), first, "A window stays where it opened")
	window.place_again()
	there[0] = false
	window._process(0.0)
	_same(window.place(), Rect2(), "It is away until the new view is there")
	there[0] = true
	window._process(0.0)
	_check(window.place().has_area() and not window.place().intersects(taken[0]), "and then clear of what is there now: %s, from %s" % [window.place(), first])
	window.free()

class StillPip extends Node3D:
	func outfit() -> Dictionary:
		return {}

## A window draws every frame, and asks for each pip's picture only once while it waits.
func _window_pips() -> void:
	Snapshots.release_cached()
	var window := TalkWindow.new()
	var pip := StillPip.new()
	window.pips = func(_slot: String) -> Node3D: return pip
	for _frame in 3:
		for slot: String in ["p0", "p1"]: window._pip(slot)
	_same(Snapshots._waiters.values().map(func(waiting: Array) -> int: return waiting.size()), [1, 1], "A window asks for each pip's picture once")
	Snapshots.release_cached()
	if Snapshots.renderer() != null: Snapshots.renderer().queue_free()
	window.free()
	pip.free()

## As the camera jumps, what was closing over the shot before is gone with it; what is up stays.
func _cut_away() -> void:
	var view := TalkView.new()
	root.add_child(view)
	view.panel = TalkView.Panel_.new(Sticker.new())
	view.moment = TalkView.Moment.new()
	for look: Control in [view.panel, view.moment]: view.add_child(look)
	var bubbles: Array = []
	var windows: Array = []
	for each in 2:
		bubbles.append(Bubble.new("nobody", "Hm.", "normal", Control.new()))
		windows.append(TalkWindow.new())
		for look: Control in [bubbles[each], windows[each]]:
			view.add_child(look)
			look.visible = true
	bubbles[0].close()
	windows[0].close()
	for open: bool in [true, false]:
		view.panel._open = open
		view.panel._up = 0.9
		view.moment._open = not open
		view.moment._amount = 0.9
		view._leave_shot()
		_same([view.panel._up, view.moment._amount], [0.9, 0.0] if open else [0.0, 0.9], "The plank and the big words go at once only while they close (%s)" % open)
	_same((bubbles + windows).map(func(look: Control) -> Array: return [look.visible, look.is_queued_for_deletion()]), [[false, true], [true, false], [false, true], [true, false]], "and so do a bubble and a window")
	view.moment.shade.free()
	view.free()

func _level() -> Dictionary:
	return TalkScript.read(FIXTURES + "first_steps.json")

## The crab's feet are keyed to a ground speed of their own: it walks at that, and hurries on the clip its file names, feet and ground together.
func _walker() -> void:
	var crab := Talker.new()
	crab.setup("crab", 0.0)
	root.add_child(crab)
	for hurry: float in [1.0, 2.0]:
		crab.walk_to(Vector3(5, 0, 0), Talker.WALK * hurry)
		var clip := "walk" if hurry == 1.0 else "scuttle"
		var own := float(crab._meta.clips[clip].speed)
		_check(crab._clip == clip and is_equal_approx(crab._speed, own * hurry) and is_equal_approx(crab._pace, hurry), "The crab covers the ground its feet do, hurried %.0f times" % hurry)
	# From above, eyes squashed flat are streaks round the head: nearly shut they are short plain lids at their full height.
	# Sidelong it goes with the side that shows its face, whoever looks from where.
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(camera)
	for from: float in [1.0, -1.0]:
		camera.look_at_from_position(Vector3(0, 6, 6 * from), Vector3.ZERO)
		for along: float in [1.0, -1.0]:
			crab.position = Vector3.ZERO
			crab.walk_to(Vector3(50 * along, 0, 0))
			for _step in 60:
				crab.advance(1.0 / 60.0, PackedVector3Array(), false)
				crab.face_to(camera)
			var ahead: Vector3 = (crab._body.find_child("Head", true, false) as Node3D).global_basis.z.normalized()
			_check(ahead.z * from > 0.5 and crab._clip == "walk", "Walking past it shows its face (%.0f, %.0f: %.2f)" % [from, along, ahead.z])
	# A film sent it off and the talk goes on: whatever it says or hears its legs go on walking, and it never spins, setting out or
	# arriving; there it stands as its face looked, and goes on with what it says.
	crab.position = Vector3.ZERO
	crab.rotation.y = 0.0
	crab._yaw = 0.0
	crab._to = Vector3.INF
	crab._play("idle")
	camera.look_at_from_position(Vector3(0, 6, 6), Vector3.ZERO)
	var least := [1.0]
	var on := func(steps: int) -> void:
		for _step in steps:
			crab.advance(1.0 / 60.0, PackedVector3Array(), false)
			crab.face_to(camera)
			least[0] = minf(least[0], (crab._body.find_child("Head", true, false) as Node3D).global_basis.z.normalized().z)
	on.call(30)
	crab.walk_to(Vector3(0.6, 0, 0))
	crab.attend = Vector3(-4, 0, 0)
	on.call(6)
	crab.feel("normal", 9.0, true)
	on.call(20)
	_check(crab._clip == "walk" and is_equal_approx(crab._pace, 1.0) and crab.position.x > 0.05, "It walks on its legs as it speaks (%s)" % crab._clip)
	crab.feel("mad", 1.0, false)
	on.call(6)
	_check(crab._clip == "walk", "and as it hears something (%s)" % crab._clip)
	crab.feel("normal", 9.0, true)
	while crab.walking(): on.call(1)
	crab.attend = Vector3.INF
	on.call(60)
	_check(crab._clip == "talk" and least[0] > 0.6, "It never shows its back or side on the way, and talks on where it stops (%s, %.2f)" % [crab._clip, least[0]])
	# Marched: there and back and there again, until it is sent somewhere else.
	crab.position = Vector3.ZERO
	crab.walk_to(Vector3(0.4, 0, 0), Talker.WALK, Vector3(-0.4, 0, 0))
	var ends := [0.0, 0.0]
	for _step in 600:
		crab.advance(1.0 / 60.0, PackedVector3Array(), false)
		ends = [minf(ends[0], crab.position.x), maxf(ends[1], crab.position.x)]
	_check(crab.walking() and absf(ends[0] + 0.4) < 0.05 and absf(ends[1] - 0.4) < 0.05, "Marched, it keeps going between the two spots (%s)" % [ends])
	crab.walk_to(Vector3.ZERO)
	for _step in 120: crab.advance(1.0 / 60.0, PackedVector3Array(), false)
	_check(not crab.walking() and crab.position.length() < 0.05, "and sent elsewhere it stops there")
	# The talk over, it marches no more: walked to the march's other end, or there at once when nobody watched it go.
	for skipped: bool in [false, true]:
		crab.position = Vector3.ZERO
		crab.walk_to(Vector3(0.4, 0, 0), Talker.WALK, Vector3(-0.4, 0, 0))
		EndingPlayer.restore_talk_left(self, Callable() if skipped else func(_slot: String, _home: Vector3) -> void: pass)
		_check(crab.walking() != skipped, "The talk closed, it walks to the end; skipped or left, it is there (%s)" % skipped)
		for _step in 120: crab.advance(1.0 / 60.0, PackedVector3Array(), false)
		_check(not crab.walking() and crab.position.distance_to(Vector3(-0.4, 0, 0)) < 0.05, "and stands where the march led back to (%s)" % crab.position)
	# On the way back it still ends where it was sent with as its "back", and until it is there it can still be settled.
	var walks := func(_slot: String, _home: Vector3) -> void: pass
	for settled: bool in [false, true]:
		crab.position = Vector3.ZERO
		crab.walk_to(Vector3(0.4, 0, 0), Talker.WALK, Vector3(-0.4, 0, 0))
		for far: bool in [true, false]:
			for _step in 600:
				if (crab.position.x > 0.3) == far: break
				crab.advance(1.0 / 60.0, PackedVector3Array(), false)
		EndingPlayer.restore_talk_left(self, walks)
		if settled:
			crab.advance(1.0 / 60.0, PackedVector3Array(), false)
			EndingPlayer.restore_talk_left(self)
		else:
			for _step in 120: crab.advance(1.0 / 60.0, PackedVector3Array(), false)
		_check(not crab.walking() and crab.position.distance_to(Vector3(-0.4, 0, 0)) < 0.05 and not crab.is_in_group(Talker.MARCHING), "Ended on its way back, it stands at the march's end (%s, settled %s)" % [crab.position, settled])
	# Sent off as the last line is over it runs there out of its march; skipped or left, it is there already.
	for heard: bool in [true, false]:
		crab.position = Vector3.ZERO
		crab.walk_to(Vector3(0.4, 0, 0), Talker.WALK, Vector3(-0.4, 0, 0))
		crab.will_run_off(Vector3(-1.5, 0, 0), Talker.WALK * 3.0)
		_check(crab._back != Vector3.INF, "Until then it marches on")
		if heard:
			crab.run_off()
			_check(crab._clip.begins_with("scuttle"), "It runs (%s)" % crab._clip)
			for _step in 6: crab.advance(1.0 / 60.0, PackedVector3Array(), false)
		EndingPlayer.restore_talk_left(self, walks if heard else Callable())
		_check(crab.walking() == heard and not crab.is_in_group(Talker.RUNS_OFF), "The talk closes (%s)" % heard)
		for _step in 240: crab.advance(1.0 / 60.0, PackedVector3Array(), false)
		_check(crab.position.distance_to(Vector3(-1.5, 0, 0)) < 0.05, "and it is where it ran to (%s)" % crab.position)
	# A wide low face is lost to the camera sooner than a pip's, so its file says how far it turns to somebody at most.
	var shot := TalkShot.new()
	var turned := func(most: float) -> float: return rad_to_deg(Vector3(0, 0, 1).signed_angle_to(shot.seen_from("crab", Vector3.ZERO, Vector3(9, 0, 0), most), Vector3.UP))
	_check(is_equal_approx(turned.call(crab.open_to()), float(crab._meta.open)) and turned.call(TalkShot.TURN) > 60.0, "It keeps its face to the camera (%.0f)" % turned.call(crab.open_to()))
	shot.free()
	crab.position = Vector3.ZERO
	crab.rotation.y = 0.0
	crab._yaw = 0.0
	crab._to = Vector3.INF
	crab._play("idle")
	var face: RefCounted = crab._face
	var drawn := func(share: float) -> Array:
		for eye: Node3D in crab._eyes: eye.scale.y = share
		face.place_eyes(crab._eyes, Vector2.ZERO)
		var from: Vector4 = face.material.get_shader_parameter("stroke")[0]
		var end: Vector4 = face.material.get_shader_parameter("stroke_end")[0]
		# Level and straight: an arc would smile, whatever the mood.
		return [end.w == 1.0 and from.y == from.w and from.w == end.y, face.material.get_shader_parameter("eye_squash").x]
	_same([drawn.call(1.0), drawn.call(0.1), drawn.call(1.0)], [[false, 1.0], [true, 1.0], [false, 1.0]], "A character's eyes close in plain lids and open again")
	# A change of mood closes them too, into the same plain lid.
	for mood: StringName in [&"mad", &"annoyed", &"normal", &"sad"]:
		face.request(mood, false)
		face.advance(0.07)
		for eye: Node3D in crab._eyes: eye.scale.y = face.openness()
		face.place_eyes(crab._eyes, Vector2.ZERO)
		var shut := drawn.call(face.openness()) as Array
		face.advance(1.0)
		_same(shut, [true, 1.0], "Turning %s it shuts its eyes without a smile" % mood)
	face.request(&"normal", true)
	# Its widest eyes stay within the flat of its face, as high as the everyday ones and no higher.
	for look: StringName in [&"normal", &"surprised", &"startled"]:
		face.request(look, true)
		drawn.call(1.0)
		var outer: Vector4 = face.material.get_shader_parameter("outer")[0]
		var top: float = (outer.y + outer.w) * face.material.get_shader_parameter("eye_squash").x + face.material.get_shader_parameter("eye_xy").y - crab._eyes[0].position.y
		_check(top < 0.0981, "Its %s eyes end below the dome of its head (%.3f)" % [look, top])
	# Startled lifts the brows: his stop under his shell.
	crab.feel("startled", 2.0, true)
	for _step in 30: crab.advance(1.0 / 60.0, PackedVector3Array(), false)
	_same(crab._pose().brow_lift, crab._meta.brow_room, "Its brows stay out of its shell")
	crab.feel("joy", 2.0, true)
	for _step in 30: crab.advance(1.0 / 60.0, PackedVector3Array(), false)
	_check(crab._pose().brow < -14.0, "Its brows, made cross, are up for a happy line")
	face.request(&"knocked_out", true)
	drawn.call(1.0)
	_check(face._fit.y < 1.0 and face._fit.x > 0.0, "Its knocked-out crosses are fitted under the dome too")
	# It snaps right at whoever it is given: how far round that may be is the view's to say (talk_shot.gd aimed_at()).
	crab.position = Vector3.ZERO
	crab._to = Vector3.INF
	camera.look_at_from_position(Vector3(0, 6, 6), Vector3.ZERO)
	crab.do_action(crab._meta.actions.claw_snap.merged({"clip": "claw_snap"}), Vector3(1, 0, -4), Callable(), false)
	for _step in 40:
		crab.advance(1.0 / 60.0, PackedVector3Array(), false)
		crab.face_to(camera)
	_check(absf(rad_to_deg(wrapf(crab.rotation.y - atan2(1.0, -4.0), -PI, PI))) < 3.0, "It turns all the way to it (%.0f)" % rad_to_deg(crab.rotation.y))
	crab.end_action()
	camera.free()
	crab.free()

func _script() -> void:
	var lines: Array = TalkCues.of(_level())
	var cues := TalkCues.new()
	cues.setup(lines)
	_same(TalkScript.cue("open"), {"on": "open"}, "open is the level's")
	_same(TalkScript.cue("open:two"), {"on": "stage_open", "stage": "two"}, "open:<stage> is a stage's")
	_same(TalkScript.cue("item_placed:pot"), {"on": "rests:pot"}, "item_placed is the item at rest there")
	_same(TalkScript.cue("item_taken:seed"), {"on": "item_taken:seed"}, "Any event of the simulation is a trigger by its own name")
	_same(cues.held("open"), ["open"] as Array[String], "The opening holds the level")
	_same(cues.held("stage_done", "a-little-lift"), ["stage_done:a-little-lift"] as Array[String], "So does the end of a stage")
	_same(cues.held("stage_done", "a-place-to-grow"), [] as Array[String], "of that stage alone")
	var spot: Dictionary = cues.talk("first_near_the_plate")[0]
	_same([spot.on, spot.at, spot.then.size(), TalkCues.full(spot)], ["spot", [-300.0, -130.0], 1, false], "The level's file says where a script's own trigger is, and its other bubble follows")
	var opening: Array = cues.talk("open")
	_check(opening.all(func(line: Dictionary) -> bool: return TalkCues.full(line)), "Every line of a held talk is part of it")
	_same(opening[1].replies.size(), 3, "The answers stand by the line they answer")
	_check(opening.any(func(line: Dictionary) -> bool: return line.has("picture")), "A picture is a beat between lines")
	var drawn := TalkScript.lines({"scenes": [{"trigger": "open", "lines": [{"picture": "He runs.", "kind": "film", "look": "run"}, {"picture": "Nobody draws it yet."}]}]})
	_same(drawn.map(func(line: Dictionary) -> Dictionary: return line.picture), [{"kind": "film", "look": "run"}, {"kind": "", "look": ""}], "It says who draws it and which one it is, never its words")

func _spoken() -> void:
	var cues := TalkCues.new()
	cues.setup(TalkCues.of(_level()))
	var raw: Array = cues.talk("open")
	var said := func(orange: String, blue: String) -> Array: return TalkCues.pages(TalkScript.spoken(raw, {"orange": orange, "blue": blue}))
	var lines: Array = said.call("calm", "curious")
	_same(lines[1].text, "Placeholder two, a second page.", "A page is a tap")
	var replies: Array = lines[2].replies
	_same([replies[0].text, replies[2].text], ["Placeholder left", "Placeholder fine"], "The buttons are in the player's own way of talking")
	_same(replies[0].then.map(func(line: Dictionary) -> String: return line.text), ["Placeholder left", "Placeholder. Why left?"], "What was picked is said, then what it leads to, in the other's way")
	var picked := func(list: Array) -> Array: return list.filter(func(line: Dictionary) -> bool: return line.get("picked", false)).map(func(line: Dictionary) -> String: return line.text)
	_same([picked.call(said.call("calm", "cheery")), picked.call(said.call("calm", "grumbly"))], [["Placeholder A"], ["Placeholder D"]], "The other pip picks its own answer, one for each personality")
	_check(said.call("calm", "").size() == lines.size(), "A friend whose personality is not known still talks")
	var asked := TalkScript.spoken([{"speaker": "orange", "text": ["Placeholder?"]}, {"speaker": "blue", "mood": "joy", "text": "Placeholder?"}, {"speaker": "elder", "mood": "normal", "text": "Placeholder?"}, {"speaker": "blue", "text": ["Placeholder? <hop>"]}], {})
	_same(asked.map(func(line: Dictionary) -> String: return line.get("mood", "normal")), ["thinking", "joy", "normal", "thinking"], "A pip's plain question is asked curiously, any other feeling kept")
	var own := [{"speaker": "blue", "mood": "sad", "moods": {"cheery": "joy"}, "variants": {"cheery": "Placeholder!", "calm": "Placeholder."}}]
	_same(["cheery", "calm"].map(func(temper: String) -> String: return TalkScript.spoken(own, {"blue": temper})[0].mood), ["joy", "sad"], "A personality may have a face of its own for its words, the rest the line's")
	_same(var_to_str(said.call("calm", "curious")), var_to_str(lines), "The same talk always comes out the same")
	_same(var_to_str(raw), var_to_str(cues.talk("open")), "Saying it changes nothing in the script")
	_same([Personality.own({}), Personality.own({"personality": "grumbly"}), Personality.own({"personality": "x"})], ["cheery", "grumbly", "cheery"], "The player's own personality is a setting")

## An answer goes by both pips: first how the other one is, then the speaker, whichever two they are.
func _pairs() -> void:
	var words := {}
	for first: String in Personality.LIST:
		words[first] = {}
		for own: String in Personality.LIST: words[first][own] = ["%s heard." % first, "%s says <hop> this." % own]
	var source := func(speaker: String) -> Array: return TalkScript.lines({"scenes": [{"trigger": "open", "lines": [{"speaker": speaker, "place": "panel", "pairs": words}]}]})
	var said := func(speaker: String, tempers: Dictionary) -> Array:
		return TalkCues.pages(TalkScript.spoken(source.call(speaker), tempers)).map(func(line: Dictionary) -> String: return line.text)
	for first: String in Personality.LIST:
		for own: String in Personality.LIST:
			_same(said.call("blue", {"orange": first, "blue": own}), ["%s heard." % first, "%s says this." % own], "Blue, %s, answers a %s orange" % [own, first])
			_same(said.call("pip", {"pip": own, "friend": first}), ["%s heard." % first, "%s says this." % own], "and so does whoever's turn it is")
	_same(said.call("orange", {"orange": "cheery", "blue": ""}), ["calm heard.", "cheery says this."], "One nobody knows, in an old turn's note, is calm as ever")
	_same(said.call("orange", Personality.solo({"personality": "grumbly"})), ["curious heard.", "grumbly says this."], "In solo the other one is curious")
	var raw: Array = source.call("blue")
	TalkScript.spoken(raw, {})
	_check(raw[0].has("pairs") and not raw[0].has("variants"), "Saying it changes nothing in the script")
	_same(["calm", "", null, 7, "Calm"].map(Personality.of_friend), ["calm", "curious", "curious", "curious", "curious"], "A friend's own is what the server says, or curious")

func _state(more: Dictionary = {}) -> Dictionary:
	return {"stage_id": "a-little-lift", "turn_number": 1, "active_slot": "p0", "players": {"p0": {"x": 0, "z": 0, "surface_id": "near"}}, "events": []}.merged(more, true)

func _cues() -> void:
	var cues := TalkCues.new()
	var up: Array = []
	cues.line_due.connect(func(line: Dictionary) -> void: up.append(line.talk))
	cues.talk_due.connect(func(id: String) -> void: up.append("held " + id))
	cues.setup(TalkCues.of(_level()) + [{"id": "hint", "on": "walked", "text": "x"}] + TalkScript.lines({"scenes": [{"trigger": "item_taken:lamp", "lines": [{"speaker": "elder", "place": "panel", "text": ["a", "b"]}, {"speaker": "elder", "place": "panel", "text": ["c"]}]}]}))
	cues.story_only = true
	cues.turn_began(_state())
	cues.step(_state())
	cues.step(_state({"players": {"p0": {"x": -200, "z": -130, "surface_id": "near"}}}))
	_same(up, [], "Nothing comes up on the way, and a hint not while the friend's turn is watched")
	cues.step(_state({"players": {"p0": {"x": -240, "z": -130, "surface_id": "near"}}}))
	cues.step(_state({"players": {"p0": {"x": -240, "z": -130, "surface_id": "near"}}}))
	_same(up, ["first_near_the_plate"], "A place speaks once, as the pip comes near")
	cues.again("first_near_the_plate")
	cues.step(_state({"players": {"p0": {"x": -300, "z": -130, "surface_id": "near"}}}))
	_same(up.size(), 2, "A retried turn meets it again")
	cues.step(_state({"events": ["item_taken:lamp"]}))
	cues.step(_state({"events": ["item_taken:lamp"]}))
	_same(up.slice(2), ["held item_taken:lamp"], "A talk that holds the level is due once, whole")
	cues.turn_began(_state({"stage_id": "a-place-to-grow"}))
	_same(up.slice(3), ["turn:a-place-to-grow"], "A stage's first turn speaks")
	var hint := [{"id": "late", "on": "still", "after": 0.1, "before": "walked", "talk": "late", "text": "x"}]
	cues.setup(hint)
	cues.turn_began(_state())
	cues.step(_state())
	cues.step(_state({"players": {"p0": {"x": 100, "z": 0, "surface_id": "near"}}}))
	var did: Array = cues.waited_seen()
	_same(did, ["walked"], "What makes a hint pointless is known")
	cues.setup(hint)
	cues._seen = {}
	cues.goes_on(_state(), did)
	up.clear()
	for _tick in 10: cues.step(_state())
	_same(up, [], "and no such hint comes up when the turn is gone on with")

## The longest talks are about fifty lines.
func _long() -> void:
	var lines: Array = []
	for index in 60: lines.append({"speaker": "elder", "mood": "normal", "place": "panel", "text": ["Placeholder number %d, about as long as a line gets to be." % index]})
	lines.insert(30, {"choice": "orange", "options": [{"text": "One", "leads_to": [{"speaker": "blue", "mood": "joy", "place": "panel", "text": ["Fine."]}]}, {"text": "Two", "leads_to": []}]})
	var talk: Array = TalkCues.pages(TalkScript.spoken(TalkScript.lines({"scenes": [{"trigger": "done", "lines": lines}]}), {"orange": "calm", "blue": "curious"}))
	var run := TalkRun.new()
	run.seen.path = file + "-seen.json"
	var up: Array = []
	var over: Array = []
	run.line_up.connect(func(line: Dictionary, _replies: Array) -> void: up.append(line.text))
	run.ended.connect(func(_leaves: bool, _answers: Dictionary) -> void: over.append(1))
	run.start("long", talk)
	for _tap in 200:
		if not run.running: break
		if run.replies().is_empty(): run.go_on()
		else: run.reply(0)
	_same([up.size(), over.size(), run.due("long")], [62, 1, false], "Sixty lines and a question play to the end")
	run.start("skipped", talk)
	run.go_on()
	run.skip()
	_same([over.size(), run.running, run.due("skipped")], [2, false, false], "One tap skips all of it")
	run.start("left", talk)
	run.go_on()
	run.abandon()
	_check(run.due("left"), "Left in the middle it is still to come")
	run.start("asked", talk, true)
	run.skip()
	_check(run.due("asked"), "Asked for again, nothing is written")

## What is on a card is read a page a line, and the view shows it in place of the panel, without a voice.
func _card() -> void:
	var words := [{"speaker": "card", "text": ["PLACEHOLDER", "Placeholder. One."]}, {"speaker": "card", "text": ["Placeholder."]}, {"speaker": "elder", "mood": "normal", "text": ["Placeholder one.", "Placeholder two."]}]
	var pages: Array = TalkCues.pages(TalkScript.spoken(TalkScript.lines({"scenes": [{"trigger": "done", "lines": words}]}), {}))
	_same(pages.map(func(page: Dictionary) -> String: return page.text), ["PLACEHOLDER\nPlaceholder. One.", "Placeholder.", "Placeholder one.", "Placeholder two."], "Each line of a card is one page of it")
	var card: Control = PostCard.new()
	card.reduced = true
	root.add_child(card)
	_check(not card.visible and not card.back.visible, "Nothing shows before a page is up")
	card.say(pages[0].text)
	for _step in 3: card._process(0.1)
	_check(card.visible and is_equal_approx(card.back.modulate.a, 1.0), "A page fills the screen")
	card.say(pages[1].text)
	card._process(0.1)
	_check(card.words.text == pages[1].text and not card._pages[0].visible and card._pages[1].visible, "The next one takes its place")
	card.close()
	for _step in 3: card._process(0.1)
	_check(not card.visible, "and it goes when it is over")
	card.free()

func _voice() -> void:
	var text := "Placeholder three. Which way is it?"
	var plan := TalkVoice.plan("elder", text)
	_same(var_to_str(plan), var_to_str(TalkVoice.plan("elder", text)), "A line always sounds the same")
	# Nobody waits for the words: each voice keeps ahead of a reader (22 letters a second), at a pace of its own, and in no buzz.
	var sentence := "The little boat went round the island and came back with a very wet hat"
	var rates := {}
	for who: String in TalkVoice.VOICES:
		var said := TalkVoice.plan(who, sentence)
		rates[who] = sentence.length() / float(said.length)
		var hits: Array = said.blips.filter(func(blip: Array) -> bool: return blip[3] > float(TalkVoice.VOICES[who].db) + TalkVoice.HISS_DB)
		var close := range(1, hits.size() - 1).filter(func(at: int) -> bool: return hits[at][0] - hits[at - 1][0] < TalkVoice.APART * 0.8)
		_check(rates[who] > 22.0 and close.is_empty() and hits.size() > 6, "%s says %.1f letters a second in %d clear hits" % [who, rates[who], hits.size()])
	_check(rates.elder < rates.keeper and rates.keeper < rates.orange and rates.orange < rates.otter, "The old one talks slowest and the otter quickest (%s)" % [rates])
	_same(plan.marks.size(), 6, "Every word has its start")
	var before := -1.0
	var rising := true
	for blip: Array in plan.blips:
		rising = rising and float(blip[0]) > before and int(blip[1]) < 10
		before = blip[0]
	_check(rising and plan.blips.size() > 6 and before < plan.length, "Its hits come one after another inside its length")
	_check(plan.blips[-1][2] > TalkVoice.plan("elder", text.replace("?", ".")).blips[-1][2], "A question ends higher")
	var letters := 0
	var steady := true
	for tick in range(0, 400):
		var now := TalkVoice.shown(plan, text, tick / 60.0)
		steady = steady and now >= letters and now <= text.length()
		letters = now
	_check(steady and letters == text.length() and TalkVoice.shown(plan, text, 0.0) == 0, "The letters come up with the words and never go back")
	_same([TalkVoice.speech("ship", {}), TalkVoice.speech("oh", {"oh": "23"})], [["sh", "ih", "p"] as Array[String], ["ow"] as Array[String]], "A word can bring its own sounds")
	_check(TalkVoice.plan("card", "Placeholder.").blips.is_empty() and TalkVoice.plan("card", "Placeholder.").length > 0.0, "Without a voice the letters still come up")
	for who: String in TalkVoice.VOICES:
		_check(range(int(TalkVoice.VOICES[who].hits)).all(func(index: int) -> bool: return ResourceLoader.exists(TalkVoice.clip_path(who, index))), "%s has every hit" % who)

func _notes() -> void:
	var notes := TalkNotes.new(file + "-notes.json")
	var hash_ := "ab".repeat(32)
	var note := {"tempers": {"p0": "", "p1": "calm"}, "me": "p1", "said": [[12, "item_taken:seed"]]}
	_same(notes.of(hash_), {}, "An old recording has no note")
	notes.keep(hash_, note)
	notes.keep(hash_, {"tempers": {"p0": "cheery"}, "me": "p0", "said": [[1, "x"]]})
	var kept := TalkNotes.new(file + "-notes.json").of(hash_)
	_same([kept.me, kept.tempers.p1, int(kept.said[0][0])], ["p1", "calm", 12], "A turn keeps the way it talked")
	notes.keep("cd".repeat(32), {"tempers": {}, "me": "p0", "said": []})
	_same(notes.of("cd".repeat(32)), {}, "A turn nobody talked over keeps nothing")

func _noises() -> void:
	var level := {"scenes": [{"trigger": "open", "lines": [{"speaker": "elder", "mood": "normal", "place": "panel", "text": ["*CLONK*"]}, {"speaker": "elder", "place": "panel", "text": ["Hm.", "Hm!"], "cue": "tick"}, {"speaker": "elder", "place": "panel", "text": ["A *star* in it."]}]}]}
	var lines := TalkCues.pages(TalkScript.spoken(TalkScript.lines(level), {}))
	_same(lines.map(func(line: Dictionary) -> String: return str(line.get("cue", ""))), ["talk_clonk", "tick", "", ""], "A line can be a sound")
	_check(TalkVoice.silent().blips.is_empty() and TalkVoice.silent().length == 0.0, "with no voice over it")
	_same([Sticker.look_for("elder", "joy", "talk_crunch"), Sticker.look_for("elder", "joy", "talk_clonk"), Sticker.look_for("orange", "joy", "talk_crunch"), Sticker.look_for("elder", "joy", "tick"), Sticker.look_for("elder", "joy", "")], ["crunch", "joy", "joy", "joy", "joy"], "A noise somebody has a drawing of is shown with it")

## Elder Cane's cane is heard on each tap of his foot as he thinks, on a short line too, and never with the taps held still.
func _taps() -> void:
	var elder := Talker.new()
	elder.setup("elder", 0.0)
	var heard: Array = []
	elder.tapped.connect(func(cue: String) -> void: heard.append([cue, snappedf(elder._age / elder._stretch(elder._clip), 0.1)]))
	var act := func(mood: String, reduced: bool) -> Array:
		heard.clear()
		elder.feel(mood, 0.4, true)
		for _tick in 150: elder.advance(1.0 / 30.0, PackedVector3Array(), reduced)
		return heard.duplicate(true)
	_same(act.call("thinking", false), [["think_tap", 1.5], ["think_tap", 2.0], ["think_tap", 2.5]], "Three taps, each as the foot lands")
	_same(act.call("thinking", true), [], "None under Reduce motion")
	_same(act.call("sad", false), [], "None in another mood")
	_check(SoundCues.CUES.has("think_tap"), "The tap has a sound")
	elder.act(["raise"], 5.0)
	var clips: Array = []
	for _tick in 180:
		elder.advance(1.0 / 30.0, PackedVector3Array(), false)
		if clips.is_empty() or clips.back() != elder._clip: clips.append(elder._clip)
		if _tick == 140: _same(elder._clip, "raise", "In a scene he holds a clip's last pose for as long as the scene asks")
	_same(clips, ["raise", "idle"], "and stands easy after it")
	# A model exported at another frame rate than its file lists plays its clips out whole.
	elder.feel("surprised", 0.1, false)
	for _tick in int(30.0 * float(elder._meta.clips.surprised.length)) + 3: elder.advance(1.0 / 30.0, PackedVector3Array(), false)
	_check(elder._clip == "surprised", "A one-off clip is not cut at its listed length when the model runs longer (%s)" % elder._clip)
	elder.free()

## A screen as far as who is who goes: the phone of the player with `slot`, in a room.
class Phone extends Node:
	var online_session: Variant = {}
	var journey: RefCounted
	var world: Variant = null
	var settings := {"personality": Personality.GRUMBLY}
	var sim: RefCounted = RefCounted.new()
	var pollen_scope := func() -> Dictionary: return {"server": "https://names.example.test", "owner": "aaaaaaaaaaaaaaaaaaaaaa"}
	var friend := ""
	var mode := "play"
	func _waiting_partner_name(_room: Dictionary) -> String: return friend
	func _partner_personality() -> Variant: return journey.get("partner_personality")
## A talk that draws nothing: what it says is read from line_due.
class QuietTalk extends "res://presentation/level_talk.gd":
	func _show_bubbles() -> void: pass
	func _listen() -> void: pass
class Turn extends RefCounted:
	var active_slot := ""
class Turns extends RefCounted:
	var slot := ""
	var partner_personality: Variant = null
	var copies := 0
	func open_turns() -> Dictionary: return {"player_slot": slot}
	func snapshot() -> Dictionary:
		copies += 1
		return {"player_slot": slot}
## A solo journey: the pip its turn steers, "" with no turn to play.
class Solo extends RefCounted:
	var slot := ""
	func player_slot() -> String: return slot

## Whoever holds the phone says the script's orange lines, in their own personality, and picks its answers, in either pip;
## in a talk whose picture fixes who is who the pips keep their own, and an answer that is the other's is picked by itself.
func _holder() -> void:
	var source := TalkScript.lines({"scenes": [{"trigger": "open", "lines": [{"speaker": "orange", "place": "panel", "variants": {"grumbly": ["Hmph."], "calm": ["Hm."]}}, {"choice": "orange", "options": [{"text": "A"}, {"text": "B"}]}, {"speaker": "blue", "place": "panel", "text": ["Oh."]}]}]})
	for slot: String in ["p0", "p1"]:
		var phone := Phone.new()
		phone.journey = Turns.new()
		phone.journey.slot = slot
		var talk := QuietTalk.new(phone)
		var other := "p1" if slot == "p0" else "p0"
		var told := func() -> Array: return talk._spoken(source).map(func(line: Dictionary) -> Array: return [talk.who(line.speaker), line.text, line.has("replies")])
		talk._cast()
		_same(told.call(), [[slot, "Hmph.", true], [other, "Oh.", false]], "On %s's phone they are orange and answer" % slot)
		talk._fixed = true
		var fixed: Array = told.call()
		_same([fixed[0], fixed.back()], [["p0", "Hmph." if slot == "p0" else "Hm.", slot == "p0"], ["p1", "Oh.", false]], "In a fixed talk on %s's phone orange is the orange pip" % slot)
		_same(fixed.size(), 2 if slot == "p0" else 3, "and its answer is asked only on its own phone")
		phone.journey.partner_personality = "calm"
		_same(talk._tempers[other], "curious", "A personality that comes during a talk waits for the next")
		talk._cast()
		_same(talk._tempers, {slot: "grumbly", other: "calm"}, "Each pip talks as its own player set it")
		talk.notes = TalkNotes.new(file + "-notes.json")
		var old := (slot + "a").sha256_text()
		# The old turn was played from the other phone: its pip is `other`, the one in a cheery mood is `slot`.
		talk.notes.keep(old, {"tempers": {slot: "cheery", other: ""}, "me": other, "said": [[1, "open"]]})
		var today := [talk._tempers.duplicate(), talk._me]
		talk._replay(old)
		_same([talk._tempers, talk._me], today, "Playing an old turn again leaves today's personalities alone")
		var then := TalkScript.lines({"scenes": [{"trigger": "open", "lines": [{"speaker": "orange", "place": "panel", "text": ["Plain."], "variants": {"cheery": ["Yay."], "grumbly": ["Hmph."]}}, {"speaker": "blue", "place": "panel", "text": ["Hey."], "variants": {"cheery": ["Wow."], "calm": ["Oh."]}}]}]})
		var heard: Array = []
		talk.line_due.connect(func(line: Dictionary) -> void: heard.append([talk.who(str(line.speaker)), line.text]))
		talk._say_replayed(then[0])
		talk._say_replayed(then[1])
		_same(heard, [[other, "Plain."], [slot, "Wow."]], "A replayed line is said with the old turn's personalities and its own pip")
		_same([talk._tempers, talk._me], today, "and today's come straight back after")
		heard.clear()
		talk._say(then[0])
		_same(heard, [[slot, "Hmph."]], "A live line beside a replay keeps today's personality")
		phone.free()

## The pips go by their players' names as this phone shows them, in a talk, in what is read outside one and in a line that stands.
func _names() -> void:
	var store := DisplayNames.new(file + "-names.json")
	DisplayNames.use_shared(store)
	var own: Dictionary = CastNames.called()
	var line := "{orange_name}, {blue_name}"
	var phone := Phone.new()
	phone.journey = Turns.new()
	phone.journey.slot = "p0"
	var talk := LevelTalk.new(phone)
	var called := func() -> String:
		talk._cast()
		return CastNames.put(line, talk.called())
	phone.friend = "Robin"
	phone.online_session = null
	_same(called.call(), "%s, %s" % [own.orange_name, own.blue_name], "Solo with no name both go by the list's")
	store.confirm_name("https://names.example.test", "aaaaaaaaaaaaaaaaaaaaaa", "Maya")
	_same(called.call(), "Maya, %s" % own.blue_name, "and with one the player's pip has it")
	phone.online_session = {}
	_same(called.call(), "Maya, Robin", "In a room the friend's has theirs")
	phone.journey.slot = "p1"
	_same(called.call(), "Maya, Robin", "Orange is whoever holds the phone, in the blue pip too")
	talk._fixed = true
	_same([called.call(), CastNames.put(line, talk.called_here())], ["Robin, Maya", "Maya, Robin"], "In a fixed talk each pip has its own player's, and a letter is still to whoever reads it")
	talk._fixed = false
	for nobody: String in ["", "a friend", "A player"]:
		phone.friend = nobody
		phone.journey.slot = "p0"
		_same(called.call(), "Maya, %s" % own.blue_name, "A friend shown as \"%s\" goes by the list's" % nobody)
		phone.journey.slot = "p1"
		_same(called.call(), "Maya, %s" % own.orange_name, "which is the orange pip's on the blue one's phone")
	# A letter from the other pip, on each phone, with and without names.
	var letter := func() -> Array:
		var shown: Dictionary = ChapterControls.with_names({"hello": "{orange_name}!", "signoff": "Bye, {blue_name}"}, {"called": talk.called_here()})
		return [shown.hello, shown.signoff]
	_same(letter.call(), ["Maya!", "Bye, " + own.orange_name], "To the blue pip it is from the orange one")
	phone.friend = "Robin"
	_same(letter.call(), ["Maya!", "Bye, Robin"], "by the players' names when they have them")
	# The tag over a pip's words goes by the pip, not by whom the words call orange.
	var tags := func(slot: String, seats_fixed: bool) -> Dictionary:
		phone.journey.slot = slot
		talk._fixed = seats_fixed
		talk._cast()
		return talk.tags()
	_same([tags.call("p0", false), tags.call("p1", false), tags.call("p1", true)], [{"p0": "Maya", "p1": "Robin"}, {"p0": "Robin", "p1": "Maya"}, {"p0": "Robin", "p1": "Maya"}], "Each pip's tag is its own player's name")
	phone.friend = ""
	_same([tags.call("p0", false), tags.call("p1", false)], [{"p0": "Maya", "p1": own.blue_name}, {"p0": own.orange_name, "p1": "Maya"}], "and the list's while it has none")
	phone.friend = "Robin"
	tags.call("p1", false)
	phone.friend = ""
	phone.pollen_scope = func() -> Dictionary: return {}
	_same(letter.call(), [own.blue_name + "!", "Bye, " + own.orange_name], "With no names at all the blue pip is still the one it is to")
	phone.journey.slot = "p0"
	_same(letter.call(), [own.orange_name + "!", "Bye, " + own.blue_name], "and the orange one on the other phone")
	phone.friend = "W".repeat(32)
	_same(talk.called_here().blue_name, "W".repeat(17) + "…", "A long nickname is cut as on every name line")
	_same(talk.standing("By the well"), "By the well", "A line with nobody in it stands as it is")
	_same(talk.standing("By {blue_name}"), "By " + "W".repeat(17) + "…", "A line that stands has the names")
	phone.friend = "Robin"
	_same(talk.standing("By {blue_name}").length(), 21, "They are read once a turn")
	phone.sim = RefCounted.new()
	_same(talk.standing("By {blue_name}"), "By Robin", "and again in the next")
	# Solo lines name the pip not being played (CastNames.OTHER), whichever that is.
	var room: Turns = phone.journey
	phone.online_session = null
	phone.journey = Solo.new()
	phone.pollen_scope = func() -> Dictionary: return {"server": "https://names.example.test", "owner": "aaaaaaaaaaaaaaaaaaaaaa"}
	var orange := Turn.new()
	orange.active_slot = "p0"
	var blue := Turn.new()
	blue.active_slot = "p1"
	for named: bool in [true, false]:
		var names := DisplayNames.new(file + ("-other-%s.json" % named))
		if named: names.confirm_name("https://names.example.test", "aaaaaaaaaaaaaaaaaaaaaa", "Maya")
		DisplayNames.use_shared(names)
		var mine: String = "Maya" if named else own.orange_name
		var line_of := func() -> String: return talk.standing("Wait for {other_name}, {played_name}.")
		# Turns 1 to 4, whichever pip plays first: the turn itself, and with the turn before it on show.
		for first: String in ["p0", "p1"]:
			for turn in range(1, 5):
				phone.journey.slot = OpenTurns.slot(first, turn)
				var steered: bool = phone.journey.slot == "p0"
				var wanted := "Wait for %s, %s." % ([own.blue_name, mine] if steered else [mine, own.blue_name])
				var said: Array = []
				for shown: Array in [["watch", blue if steered else orange], ["play", orange if steered else blue], ["paused", orange if steered else blue]]:
					phone.mode = shown[0]
					phone.sim = shown[1]
					said.append(line_of.call())
				_same(said, [wanted, wanted, wanted], "Turn %d, %s first, watched and played, player named: %s" % [turn, first, named])
		# A replay, and a level with no turn left, go by the pip shown.
		for shown: Array in [["replay", "p0"], ["ready", ""]]:
			phone.mode = shown[0]
			phone.journey.slot = shown[1]
			phone.sim = blue
			_same([line_of.call(), talk.name_of("p0"), talk.name_of("p1")], ["Wait for %s, %s." % [mine, own.blue_name], mine, own.blue_name], "With no turn to play (%s), player named: %s" % [shown[0], named])
	phone.journey = room
	phone.mode = "play"
	# In a room it is the friend, in either pip, and "your friend" while there is no name to show.
	DisplayNames.use_shared(null)
	phone.online_session = {}
	var hint := "{other_name}'s turn. Send {other_name} up! \"{other_name},\" I said."
	var named_hint := "Robin's turn. Send Robin up! \"Robin,\" I said."
	var unnamed := "Your friend's turn. Send your friend up! \"Your friend,\" I said."
	for slot: String in ["p0", "p1"]:
		phone.journey.slot = slot
		for shown: String in ["Robin", "", "a friend", "A player"]:
			phone.friend = shown
			talk.read_names_again()
			_same(talk.standing(hint), named_hint if shown == "Robin" else unnamed, "In a room on %s's phone, the friend shown as \"%s\"" % [slot, shown])
	phone.friend = "Robin"
	_same(talk.standing("{other_name}"), "Your friend", "A friend who joins within the turn is not read yet")
	talk.read_names_again()
	_same(talk.standing("{other_name}"), "Robin", "and is as the hint is opened again")
	var copies := room.copies
	for _tick in 30: talk.standing(hint)
	_same(room.copies, copies, "A hint that stands never copies the room")
	phone.free()

func _looks() -> void:
	var inside := Rect2(10, 10, 1580, 700)
	var spot := Rect2(700, 60, 200, 60)
	var head := Vector2(800, 130)
	_same(Bubble._clear(spot, [Rect2(0, 0, 100, 50)], inside, head), spot, "A bubble with nothing in its way stays over its speaker")
	var taken := [Rect2(600, 0, 400, 100), Rect2(650, 100, 300, 40)]
	var moved: Rect2 = Bubble._clear(spot, taken, inside, head)
	_check(inside.encloses(moved) and not taken.any(func(each: Rect2) -> bool: return each.intersects(moved)), "It steps off the clock and a friend's chat (%s)" % moved)
	_same(Bubble._clear(spot, [Rect2(0, 0, 1600, 720)], inside, head), spot, "With no room anywhere it stays on its speaker")
	# High on the screen, with just enough room over the name: there, not beside them.
	var high := Bubble._clear(Rect2(255, 84, 290, 171), [Rect2(36, 28, 134, 58), Rect2(640, 30, 320, 96), Rect2(353, 190, 93, 26), Rect2(355, 262, 90, 125)], Rect2(18, 18, 1564, 684), Vector2(400, 255))
	_check(high.end.y <= 190.0 and high.position.y >= 18.0, "It fits in over the name before it stands beside its speaker (%s)" % high)
	_settles()

## A bubble stays where it came up until its line is over, whoever walks and wherever the view goes.
func _settles() -> void:
	var over := Control.new()
	over.size = Vector2(1600, 720)
	root.add_child(over)
	var around: Array = []
	var bubble := Bubble.new("nobody", "Hm.", "normal", Control.new())
	bubble.set_process(false)
	bubble.avoid = func() -> Array: return around
	over.add_child(bubble)
	var head := Vector2(800, 400)
	around.append(Rect2(700, 300, 200, 90))
	bubble.place(head)
	var first := bubble.position
	around[0] = Rect2(0, 0, 10, 10)
	bubble.place(head, 0.1)
	_check(bubble.position.distance_to(first) < 1.0, "It stays where it came up though its speaker's own place is free")
	around[0] = Rect2(first, bubble.size)
	for _frame in 180: bubble.place(head, 1.0 / 60.0)
	_check(bubble.position.distance_to(first) < 1.0, "Nor does anything that comes under it, ever")
	_keeps_its_place(over)
	# A speaker at the screen's edge, head just past it, has the line there by them, not out in the middle over somebody else.
	var edge := Bubble.new("nobody", "Hm.", "normal", Control.new())
	edge.set_process(false)
	over.add_child(edge)
	edge.place(Vector2(1700, 400))
	_check(edge.stands.x + edge.size.x > 1500.0, "A speaker just past the edge: the line at %s" % edge.stands)
	edge.free()
	# No room over the speaker or on one side, and somebody on the other: under the speaker, never under the other.
	var low := Vector2(250, 60)
	var under := Bubble._clear(Rect2(100, 18, 300, 90), [Rect2(170, 70, 160, 220), Rect2(370, 60, 160, 220)], Rect2(18, 18, 1564, 684), low)
	_check(under.position.y >= 290.0 and absf(under.get_center().x - low.x) < 150.0, "With no room above it stands under its speaker (%s)" % under)
	over.free()

## The view goes along with somebody who runs, turns away from the speaker and loses them: the line stays in its one place, and
## the next one of the talk comes up there too, or as near as is free.
func _keeps_its_place(over: Control) -> void:
	var others: Array = []
	var make := func(words: String) -> Control:
		var made := Bubble.new("nobody", words, "normal", Control.new())
		made.set_process(false)
		made.avoid = func() -> Array: return others
		over.add_child(made)
		return made
	var bubble: Control = make.call("One whole line of words to read.")
	var head := [Vector2(1300, 330)]
	bubble.follow = func() -> Variant: return head[0]
	bubble._process(0.5)
	var first := bubble.position
	var most := 0.0
	var gone := 0
	for frame in 240:
		head[0] = null if frame > 200 else Vector2(1300 - frame * 9.0, 330 - absf(sin(frame * 0.3)) * 60.0 + frame)
		others.assign([Rect2(1300 - frame * 9.0, 340 + frame, 120, 200)])
		bubble._process(1.0 / 60.0)
		most = maxf(most, bubble.position.distance_to(first))
		if not bubble.visible: gone += 1
	_check(most < 0.01 and gone == 0, "A line keeps one place while the view and its speaker move (%.1f px, away %d frames)" % [most, gone])
	others.clear()
	var next: Control = make.call("Another.")
	next.after = bubble.stands
	next.place(Vector2(200, 600))
	_check(next.stands.distance_to(bubble.stands) < 1.0, "The talk's next line comes up where the last one stood")
	var third: Control = make.call("One more.")
	others.append(Rect2(next.stands, Vector2(60, 60)))
	third.after = next.stands
	third.place(Vector2(200, 600))
	_check(not Rect2(third.stands, third.size).intersects(others[0]) and third.stands.distance_to(next.stands) < 260.0, "or right beside that when somebody is there now (%s)" % third.stands)
	others.clear()
	var far: Control = make.call("Out here.")
	far.place(Vector2(-400, 1200))
	_check(absf(far.position.x + far.size.x * 0.5 - 800.0) < 200.0 and far.position.y < 360.0, "Somebody out of the picture is read in the middle of it, not in a corner (%s)" % far.position)
	# Its line over, it fades where it is, though who said it is off to the next stage.
	bubble.follow = func() -> Vector2: return Vector2(18000.0, 200.0)
	bubble.close()
	bubble._process(1.0 / 60.0)
	_check(bubble.visible and bubble.position.distance_to(first) < 0.01, "A bubble that fades goes nowhere")
	for made: Control in [bubble, next, third, far]: made.free()

## Nobody hides anybody as a talk starts: who steps aside and where, or how far round the camera goes.
func _room() -> void:
	var yaw := 0.0
	var pitch := deg_to_rad(14.0)
	var floored := func(_id: String, _spot: Vector3) -> bool: return true
	var apart := {"p0": [Vector3.ZERO, 1.0], "p1": [Vector3(1.0, 0, 0), 1.0]}
	_same([Room.hidden(apart, yaw, pitch), Room.steps(apart, ["p0", "p1"], yaw, pitch, floored)], [[], {}], "Two side by side stay put")
	for behind: Array in [["p1", Vector3(0.52, 0, -0.25), 1.0], ["p1", Vector3.ZERO, 1.0], ["p1", Vector3(0.1, 0, -1.2), 1.0], ["elder", Vector3(0.1, 0, -0.8), 1.8]]:
		var stands := {"p0": [Vector3.ZERO, 1.0], str(behind[0]): [behind[1], behind[2]]}
		_same(Room.hidden(stands, yaw, pitch).size(), 1, "%s at %s hides or is hidden" % [behind[0], behind[1]])
		var moved := Room.steps(stands, ["p0", "p1"], yaw, pitch, floored)
		_same(moved.keys(), ["p0"], "The live pip steps, and only it")
		stands.p0 = [moved.get("p0", Vector3.ZERO), 1.0]
		_same(Room.hidden(stands, yaw, pitch), [], "and nobody is hidden then")
	var pair := {"p0": [Vector3.ZERO, 1.0], "p1": [Vector3.ZERO, 1.0]}
	var left := Room.steps(pair, ["p0", "p1"], yaw, pitch, func(_id: String, spot: Vector3) -> bool: return spot.x <= 0.0 and absf(spot.z) < 0.01)
	_check(left.has("p0") and left.p0.x < 0.0 and is_zero_approx(left.p0.z), "It steps only where there is floor (%s)" % [left])
	_same(Room.steps(pair, ["p0", "p1"], yaw, pitch, func(_id: String, spot: Vector3) -> bool: return absf(spot.x) > 0.3), {}, "and never across a gap")
	var inside := {"p0": [Vector3.ZERO, 1.0], "p1": [Vector3(0.01, 0, 0), 1.0]}
	var parted := Room.parted(inside, ["p1", "p0"], yaw, pitch, floored)
	_check(parted.keys() == ["p1"] and Room.hidden({"p0": inside.p0, "p1": [parted.p1, 1.0]}, yaw, pitch).is_empty(), "Two in one spot are parted, the live one a step aside (%s)" % parted)
	_same(Room.parted(inside, ["p1", "p0"], yaw, pitch, func(id: String, _spot: Vector3) -> bool: return id == "p0").keys(), ["p0"], "the other one when only it has room")
	_same([Room.parted(apart, ["p0", "p1"], yaw, pitch, floored), Room.parted(inside, ["p0", "p1"], yaw, pitch, func(_id: String, _spot: Vector3) -> bool: return false)], [{}, {}], "and nobody where they stand apart or there is no floor")
	var clear := func(id: String, spot: Vector3) -> bool: return id != "p1" or spot.distance_to(apart.p1[0]) > 0.5
	_same(Room.steps(apart, ["p0", "p1"], yaw, pitch, floored, clear), {}, "Nobody steps for a post unless asked")
	var posted := Room.steps(apart, ["p0", "p1"], yaw, pitch, floored, clear, ["p1"])
	_check(posted.keys() == ["p1"] and posted.p1.distance_to(apart.p1[0]) > 0.5, "One behind a post steps out from behind it")
	_same(Room.steps(apart, ["p0", "p1"], yaw, pitch, floored, func(_id: String, _spot: Vector3) -> bool: return false, ["p1"]), {}, "and stays put when there is nowhere it would be seen")
	# Something stands in p1 up to half a metre to its left.
	var free := func(id: String, spot: Vector3) -> bool: return id != "p1" or spot.x > 1.0
	var out := Room.steps(apart, ["p0", "p1"], yaw, pitch, floored, Callable(), [], free)
	_check(out.keys() == ["p1"] and out.p1.x > 1.0, "One with a prop in it steps out of it, and nobody else (%s)" % out)
	_same(Room.steps(apart, ["p0", "p1"], yaw, pitch, floored, func(_id: String, _spot: Vector3) -> bool: return false, [], free), {}, "never to where its face is lost")
	var far := Room.steps({"p0": [Vector3.ZERO, 1.0], "p1": [Vector3(0.68, 0, 0), 1.0]}, ["p1"], yaw, pitch, floored, Callable(), [], func(_id: String, spot: Vector3) -> bool: return spot.x < 0.0)
	_same(far, {}, "and never through somebody")
	# The two of them, when one after the other will not do.
	var close := {"p0": [Vector3.ZERO, 1.0], "p1": [Vector3(0.69, 0, 0), 1.0]}
	var both := Room.together(close, ["p0", "p1"], yaw, pitch, floored, func(_id: String, spot: Vector3) -> bool: return spot.z > 0.3, func(_id: String, spot: Vector3) -> bool: return spot.z > 0.1, func(_to: Dictionary) -> bool: return true)
	_check(both.size() == 2 and both.p0.x < both.p1.x and Room.hidden({"p0": [both.p0, 1.0], "p1": [both.p1, 1.0]}, yaw, pitch).is_empty(), "Both step at once, neither past the other (%s)" % both)
	_same(Room.together(close, ["p0", "p1"], yaw, pitch, floored, clear, Callable(), func(_to: Dictionary) -> bool: return false), {}, "and stay where no two spots show both")
	var line := {"p0": [Vector3.ZERO, 1.0], "p1": [Vector3(0, 0, -1.0), 1.0]}
	var round_ := Room.turned(line, yaw, pitch)
	_check(not is_equal_approx(round_, yaw) and Room.hidden(line, round_, pitch).is_empty(), "With nowhere to step the camera goes round (%.0f)" % rad_to_deg(round_))
	_same(Room.turned(apart, yaw, pitch), yaw, "and stays where nobody is hidden")
	_same(Room.turned(line.merged({"alone": [Vector3(40, 0, 0), 1.0]}), yaw, pitch, Callable(), ["alone"]), yaw, "nor in the view of somebody who stands far from two who hide each other")
	var post := func(to: float) -> int: return 1 if absf(to - yaw) < deg_to_rad(30.0) else 0
	round_ = Room.turned(apart, yaw, pitch, post)
	_check(post.call(round_) == 0 and Room.hidden(apart, round_, pitch).is_empty(), "With a post before a face it goes round until the face is clear, and hides nobody for it (%.0f)" % rad_to_deg(round_))
	_same(Room.turned(apart, yaw, pitch, func(_to: float) -> int: return 1), yaw, "and stays where nothing is better")
	# Two side by side as the camera sees them, a post before one face: going round the post would put one behind the other.
	var beside := {"p0": [Vector3.ZERO, 1.0], "p1": [Vector3(cos(yaw), 0, -sin(yaw)) * 0.73, 1.0]}
	_same(Room.turned(beside, yaw, pitch, post), yaw, "A post before a face is better than one who talks buried behind the other")

## A big moment keeps its speaker's head under Skip and Pause and counts what stands in front of it; the small hint is no smaller
## than a turn's.
func _framing() -> void:
	var high: float = TalkShot.MOMENT_HIGHS[0]
	_check((high * 0.5 - (1.2 - TalkShot.MOMENT_AIM)) / high * 720.0 >= 70.0, "A head with its hat is under the buttons")
	var view := TalkCamera.view(Vector3(0, 0.6, 0), 0.0, 6.0, 1.5)
	var piece := func(at: Vector3, size: Vector3) -> Array: return [AABB(at, size), Transform3D.IDENTITY, AABB(at, size)]
	var taken := func(pieces: Array) -> float: return TalkShot._in_front(pieces, view, 1.0, Vector3.ZERO, 2.2)
	_check(taken.call([piece.call(Vector3(-0.8, 0, 0.8), Vector3(0.1, 2.0, 0.1))]) > 0.0, "A post in front of the speaker's side counts")
	_same(taken.call([piece.call(Vector3(-0.8, 0, -1.5), Vector3(0.1, 2.0, 0.1)), piece.call(Vector3(-2, -0.2, -2), Vector3(4, 0.2, 4)), piece.call(Vector3(1.2, 0, 0.8), Vector3(0.1, 2.0, 0.1))]), 0.0, "One behind it, the floor and one on the words' side do not")
	_check(GoOn.SIZE >= 26, "Tap to continue can be read on a small phone")
	var short := Bubble.new("crab", "Zz.", "normal", Sticker.new(), true)
	var said := short.words.get_theme_font("font").get_string_size(PlayerCopy.TALK_GO_ON, HORIZONTAL_ALIGNMENT_LEFT, -1, GoOn.SIZE).x
	_check(short.size.x - 46.0 - said >= short.words.position.x, "A short line's plank is wide enough to keep Tap to continue off the face")
	short.free()

## No level's words are in the game's files: they are private, and a build that has them gets them as it is made.
func _shipped() -> void:
	_same(Index.story_on(), Index.STORY or OS.get_environment(Index.STORY_ENV) == "1", "The story is off unless the switch or a run turns it on")
	var talking: Array = Registry.keys().filter(func(key: String) -> bool: return not Registry.talk(key).is_empty())
	_same([talking, Array(DirAccess.get_files_at(TalkScript.FOLDER)) if DirAccess.dir_exists_absolute(TalkScript.FOLDER) else []], [[], []], "The levels that talk, and the words there are")

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
