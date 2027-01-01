extends SceneTree
## Talks and films together on a real level's screen (presentation/ending_flow.gd with presentation/level_talk.gd): a short film
## as a picture inside the opening talk, and an ending that stops for the level's talks, with the words of its own talk file.
const Preview = preload("res://relay_preview.gd")
const Journey = preload("res://services/relay_journey.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const TalkScript = preload("res://services/talk_script.gd")
const EndingFlow = preload("res://presentation/ending_flow.gd")
const EndingPlayer = preload("res://presentation/ending_player.gd")
const EndingScene = preload("res://services/ending_scene.gd")
const EndingSeen = preload("res://services/ending_seen.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const TalkActions = preload("res://services/talk_actions.gd")
const KEY := "first-steps@2"
const FRAME := 1.0 / 30.0
const CAST := {"holds": "", "fallback": "p0"}
const ELDER := {"elder": {"shape": "placed", "talker": "elder"}}
const WAVE := {"cast": CAST, "film": true, "props": ELDER, "steps": [{"do": "camera", "who": "other", "size": 3.0, "time": 0.4}, {"do": "actor", "id": "elder", "clip": "joy", "for": 0.8}, {"do": "wait", "time": 0.8}]}
const GOES_ON := {"cast": CAST, "film": true, "goes_on": true, "keeps": true, "origin": "level", "props": ELDER, "walks": {"elder": [[0.5, 0, 0], 1.0, [0, 0, 0]]}, "runs_off": {"elder": [[1.0, 0, 0], 2.0]}, "steps": [{"do": "wait", "time": 0.4}]}
const ENDING := {"cast": CAST, "props": ELDER, "steps": [{"do": "talk", "id": "before_ending"}, {"do": "wait", "time": 0.4}, {"do": "talk", "id": "desk"}, {"do": "hurrah", "who": "both"}, {"do": "wait", "time": 1.7}]}
const WORDS := {"id": "first-steps", "cast": {"elder": {"*": {"at": [-350, -175], "yaw": 17}}}, "scenes": [
	{"trigger": "open", "lines": [{"speaker": "elder", "mood": "joy", "place": "panel", "text": ["One."]}, {"picture": "A wave.", "kind": "film", "look": "wave"}, {"speaker": "elder", "mood": "joy", "place": "panel", "text": ["Two."]}]},
	{"trigger": "desk", "lines": [{"speaker": "elder", "mood": "joy", "place": "moment", "text": ["Desk."]}]},
	{"trigger": "before_ending", "lines": [{"speaker": "elder", "mood": "joy", "place": "panel", "text": ["Before."]}]},
	{"trigger": "done", "lines": [{"speaker": "elder", "mood": "joy", "place": "panel", "text": ["After."]}]}]}
var checks := 0
var failures := 0
var directory := "user://film-talk-%s" % Crypto.new().generate_random_bytes(8).hex_encode()

## The flow with its films from here.
class Flow extends EndingFlow:
	var films := {}
	func _read(name: String) -> Dictionary: return films.get(name, {})

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1600, 720)
	DirAccess.make_dir_recursive_absolute(directory)
	TalkScript.folder = directory.path_join("")
	var file := FileAccess.open(TalkScript.path(KEY), FileAccess.WRITE)
	file.store_string(JSON.stringify(WORDS))
	file.close()
	for reduced: bool in [false, true]: await _level(reduced)
	TalkScript.folder = TalkScript.FOLDER
	for filename: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	print("FILM TALK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _open(reduced: bool) -> Node:
	var name := "reduced" if reduced else "moving"
	var screen: Node = Preview.new()
	screen.chapter_key = KEY
	screen.journey = Journey.new(directory.path_join(name + ".json"), null, KEY)
	screen.settings = {"haptics": false, "reduced_motion": reduced, "assistance": true, "left_handed": false}
	screen.level_talk.run.seen.path = directory.path_join(name + "-seen.json")
	screen.level_talk.notes.path = directory.path_join(name + "-notes.json")
	var flow := Flow.new(screen)
	flow.seen = EndingSeen.new(directory.path_join(name + "-watched.json"))
	flow.films = {"wave": WAVE, "end": ENDING}
	screen.ending_flow = flow
	root.add_child(screen)
	screen.set_process(false)
	for _frame in 600:
		if screen.mode != "loading": break
		await process_frame
		screen._poll_journal_load()
	return screen

func _level(reduced: bool) -> void:
	_check(EndingScene.check(WAVE).is_empty() and EndingScene.check(ENDING).is_empty(), "Good scenes: %s %s" % [EndingScene.check(WAVE), EndingScene.check(ENDING)])
	var screen: Node = await _open(reduced)
	var talk: RefCounted = screen.level_talk
	var flow: RefCounted = screen.ending_flow
	var camera: Camera3D = screen.world.camera
	var stood := [camera.transform, camera.size]
	_check(talk.talking() and str(talk.run.line().get("id", "")) == "open.0", "It opens with its talk")
	_check(not EndingPlayer.go_on(screen.world, GOES_ON), "With no view kept, a film that goes on from one is played")
	_out_from_a_kept_view(screen, talk)
	_from_behind_a_far_aim(screen, talk)
	var kept := Camera3D.new()
	screen.world.add_child(kept)
	kept.set_meta("lens", kept)
	kept.add_to_group(EndingPlayer.STILL)
	var elder: Node3D = screen.world.talkers.elder
	var elder_at := elder.transform
	_check(EndingPlayer.go_on(screen.world, GOES_ON) and elder.walking() and elder.is_in_group(EndingPlayer.Talker.RUNS_OFF), "with one, only its characters set off")
	EndingPlayer.restore_talk_left(self)
	_check(not elder.walking() and get_nodes_in_group(EndingPlayer.STILL).is_empty(), "until the talk is over")
	elder.transform = elder_at
	elder.stand()
	_talk_until(talk, func() -> bool: return flow.playing())
	_film_until(flow, func() -> bool: return true)
	var lens: Camera3D = talk.shot.camera if talk.shot.get("camera") is Camera3D else null
	_check(flow.playing() and talk.talking() and not talk.view.visible and screen.mode == EndingFlow.MODE, "The picture is the film, the talk's words put by")
	_film_until(flow, func() -> bool: return flow._player.t > 0.5)
	_check(camera.current and not is_equal_approx(camera.size, stood[1]), "The film has the level's camera")
	_film_until(flow, func() -> bool: return false)
	_check(not flow.playing() and screen.mode == LevelTalk.MODE and talk.view.visible and str(talk.run.line().get("id", "")) == "open.2", "Then the talk goes on where it was (%s, %s)" % [screen.mode, talk.run.line().get("id", "")])
	_check(not camera.current and (lens == null or lens.current) and camera.transform.is_equal_approx(stood[0]) and is_equal_approx(camera.size, stood[1]), "through its own camera, the level's back in its place")
	_talk_until(talk, func() -> bool: return talk.shot.staying())
	_check(talk.talking() and not talk.run.running and not talk.view.panel._open and screen.mode == LevelTalk.MODE and not camera.current, "The last words gone, the view stays a moment")
	talk.pause()
	_check(not talk.shot.is_processing(), "A pause holds that too")
	talk.resume()
	_talk_until(talk, func() -> bool: return not talk.shot.staying())
	_check(talk.talking() and talk.shot._leaving >= 0.0, "A tap cuts it short, and the camera goes back")
	_talk_until(talk, func() -> bool: return not talk.talking())
	_check(screen.mode == "play" and camera.current, "The talk over, the turn starts (%s)" % screen.mode)
	screen.chapter = screen.chapter.duplicate()
	screen.chapter.ending = "end"
	screen.mode = "complete"
	var over: Array = []
	_check(flow.play(func() -> void: over.append(true)), "The ending plays")
	_film_until(flow, func() -> bool: return talk.talking())
	_check(talk.run.line().get("id", "") == "before_ending.0" and screen.mode == LevelTalk.MODE and talk.view.visible and not flow.back() and flow.playing(), "It stops for the talk before it")
	_check(flow._player._layer.get_index() < talk.view.get_index() and flow._player._layer.get_parent() == talk.view.get_parent(), "The scene's bars lie under the talk's words")
	var held: float = flow._player.t
	for _frame in 10: flow._player.advance(FRAME)
	_check(is_equal_approx(flow._player.t, held), "Its clock stands still meanwhile")
	flow._player.set_process(true)
	var heard: Array = _sound_picture(screen)
	_check(heard[0].call(), "A sound picture sounds")
	screen._pause()
	_check(screen.mode == "paused" and screen.overlay.visible, "The talk can be paused in it")
	_check(not heard[0].call(), "Paused, the sound picture is silent")
	var pip: Node3D = screen.world.actors.p0
	pip.do_action(TalkActions.row("p0", "squash"), Vector3.INF, Callable(), false)
	var acted: float = pip._did
	for _frame in 5: await process_frame
	_check(pip.acting() and pip._did == acted, "and whoever is acting in the scene waits too (%.2f)" % (pip._did - acted))
	talk.resume()
	_check(flow._player.is_processing(), "Resumed, the scene goes on")
	flow._player.set_process(false)
	pip.end_action()
	_talk_until(talk, func() -> bool: return not talk.talking())
	_check(screen.mode == EndingFlow.MODE and screen.overlay.visible and not screen.hud.visible and not talk.due("before_ending"), "The talk over, the scene is back (%s)" % screen.mode)
	_film_until(flow, func() -> bool: return talk.talking())
	_check(talk.run.line().get("id", "") == "desk.0", "The next talk comes where the scene has it")
	var sounding: Array = _sound_picture(screen)
	talk.skip()
	_check(not sounding[0].call(), "Skipped, the sound picture is silent")
	_talk_until(talk, func() -> bool: return not talk.talking())
	_film_until(flow, func() -> bool: return flow._player.t > held + 1.0)
	_check(flow.playing() and screen.world.actors.p0.hurrahing() and screen.world.actors.p1.hurrahing(), "Skipped, the scene goes on with what comes after it")
	_film_until(flow, func() -> bool: return false)
	_check(over == [true] and screen.mode == "complete" and camera.current and talk.due("done"), "It ends once, with the closing talk still to come")
	# Report closed over the pause of a talk in the scene: the room is drawn again, and the held scene is not left behind.
	screen.mode = "complete"
	_check(flow.play(func() -> void: pass), "The ending plays again")
	_film_until(flow, func() -> bool: return talk.talking())
	screen._pause()
	screen._close_report()
	_check(not talk.talking() and not flow.playing(), "Nothing is left waiting behind the closed report")
	root.remove_child(screen)
	screen.free()
	await process_frame

## A film left its view where no pip is; somebody there points at one (talk_shot.gd _out_to()).
func _out_from_a_kept_view(screen: Node, talk: RefCounted) -> void:
	var shot: Node = talk.shot
	var pip: Node3D = screen.world.actors.p0
	var elder: Node3D = screen.world.talkers.elder
	var still := Camera3D.new()
	screen.world.add_child(still)
	still.global_transform = screen.world.camera.global_transform
	still.projection = Camera3D.PROJECTION_ORTHOGONAL
	still.size = 2.5
	still.global_position += still.global_basis.x * 14.0
	still.current = true
	var whole := func(view: Dictionary) -> bool: return [pip, elder].all(func(each: Node3D) -> bool: return Rect2(-1, -1, 2, 2).encloses(shot._on_screen(view, each.global_position, 1.0, shot._aspect())))
	_check(not whole.call(shot._lens.of_ortho(still)), "The view a film left shows neither")
	shot.aim_at([{"id": "elder", "ids": ["p0"], "each": [pip.global_position]}], {"elder": elder})
	shot.speak("elder", false, "p0")
	_check(shot._lens.current and whole.call(shot._view), "An action aimed at a pip it leaves out takes the view out to both")
	shot.aim_at([], {})
	shot.speak("elder", false, "p0")
	for _step in 40:
		shot._process(0.1)
		shot._lens._process(0.1)
	_check(still.current, "and the next line has the film's view again")
	screen.world.camera.current = true
	shot._lens.current = true
	still.free()

## Somebody aims at a pip far off, over a view a film left and in the middle of play: seen from just behind and above them,
## big in front, pointing right at the pip (talk_shot.gd _from_behind()).
func _from_behind_a_far_aim(screen: Node, talk: RefCounted) -> void:
	_check(["claw_snap", "claw_shake"].all(func(action: String) -> bool: return TalkActions.row("crab", action).get("behind", false)), "The crab's claw at somebody far off is seen from behind it")
	var shot: Node = talk.shot
	var pip: Node3D = screen.world.actors.p0
	var elder: Node3D = screen.world.talkers.elder
	var stood := pip.global_position
	# Past the level's edge, where nothing stands between.
	pip.global_position = elder.global_position + Vector3(0, 0, 14.0)
	var still := Camera3D.new()
	screen.world.add_child(still)
	still.global_transform = screen.world.camera.global_transform
	still.projection = Camera3D.PROJECTION_ORTHOGONAL
	still.size = 2.5
	for filmed: bool in [true, false]:
		var where := "Over a film's view" if filmed else "In play"
		if filmed: still.current = true
		else:
			screen.world.camera.current = true
			shot._lens.current = true
		var before: Dictionary = shot._view
		shot.aim_at([{"id": "elder", "behind": true, "ids": ["p0"], "each": [pip.global_position]}], {"elder": elder})
		shot.speak("elder", not filmed, "p0")
		var view: Dictionary = shot._view
		var eye: Vector3 = shot._lens.stands(view)
		var line := pip.global_position - elder.global_position
		var behind := (eye - elder.global_position).dot(line.normalized())
		_check(behind < -1.0 and behind > -8.0 and eye.y > elder.global_position.y + float(shot._tall("elder")), "%s: the camera is just behind and above who aims (%.1f m, %.1f up)" % [where, -behind, eye.y - elder.global_position.y])
		var near: Rect2 = shot._on_screen(view, elder.global_position, shot._tall("elder"), shot._aspect())
		var far_: Rect2 = shot._on_screen(view, pip.global_position, 1.0, shot._aspect())
		_check(Rect2(-1, -1, 2, 2).encloses(near) and Rect2(-1, -1, 2, 2).encloses(far_) and near.size.y > far_.size.y * 2.0 and not near.intersects(far_), "%s: big in front, the pip whole beyond (%s, %s)" % [where, near, far_])
		_check(shot.aimed_at(elder.global_position, pip.global_position) == pip.global_position, "%s: and it points right at the pip" % where)
		shot.aim_at([], {})
		shot.speak("elder", false, "p0")
		for _step in 40:
			shot._process(0.1)
			shot._lens._process(0.1)
		_check(still.current if filmed else shot._view != view, "%s: the next line has its own view again (%s)" % [where, before.is_empty()])
	_parts_two(screen, shot)
	# An action that does not ask for it keeps the views there were.
	screen.world.camera.current = true
	shot._lens.current = true
	shot.aim_at([{"id": "elder", "ids": ["p0"], "each": [pip.global_position]}], {"elder": elder})
	shot.speak("elder", false, "p0")
	_check(shot._behind_view.is_empty(), "Only an action that asks for it is seen from behind")
	shot.aim_at([], {})
	screen.world.camera.current = true
	shot._lens.current = true
	pip.global_position = stood
	still.free()

## Two aimed at with one behind the other: one steps aside, so both are seen, and goes back after the talk.
func _parts_two(screen: Node, shot: Node) -> void:
	var at: Vector3 = screen.world.actor_targets.p0
	var doer := "elder"
	var from: Vector3 = screen.world.talkers.elder.global_position
	var line := Vector3(at.x - from.x, 0.0, at.z - from.z).normalized()
	var stood: Dictionary = screen.world.actor_targets.duplicate()
	var pips := [screen.world.actors.p0.position, screen.world.actors.p1.position]
	screen.world.actors.p1.position = at + line * 0.8
	screen.world.actor_targets.p1 = screen.world.actors.p1.position
	shot._part(doer, ["p0", "p1"])
	var across := line.cross(Vector3.UP)
	_check(absf((shot._spot("p1") - shot._spot("p0")).dot(across)) > shot.PART * 0.7, "One hidden behind the other steps aside (%s, %s)" % [shot._spot("p0"), shot._spot("p1")])
	_check(shot._homes.has("p0") or shot._homes.has("p1"), "and goes back after the talk")
	shot._walks.clear()
	shot._homes.clear()
	screen.world.actor_targets.merge(stood, true)
	screen.world.actors.p0.position = pips[0]
	screen.world.actors.p1.position = pips[1]

## Asks for a sound picture as a talk's line does: [whether it is being heard].
func _sound_picture(screen: Node) -> Array:
	screen.level_talk.picture_due.emit({"kind": "sound", "look": "raspberry_1"}, func() -> void: pass, [false])
	var clip := SoundCues.clip(SoundCues.CUES.raspberry_1)
	var voices: Array = screen.soundscape.voices + [screen.soundscape.long_voice]
	return [func() -> bool: return voices.any(func(voice: AudioStreamPlayer) -> bool: return voice.playing and voice.stream == clip)]

func _film_until(flow: RefCounted, until: Callable) -> void:
	for _frame in 900:
		_black(flow)
		if not flow.playing(): return
		if flow._player == null: continue
		if until.call(): return
		flow._player.set_process(false)
		flow._player.advance(FRAME)
	_check(false, "The film goes on")

## The black before and after a film in a talk, by hand too.
func _black(flow: RefCounted) -> void:
	if not is_instance_valid(flow._curtain): return
	flow._curtain.set_process(false)
	flow._curtain.advance(FRAME)

func _talk_until(talk: RefCounted, until: Callable) -> void:
	for _step in 900:
		if until.call(): return
		_black(talk.host.ending_flow)
		if talk.view != null:
			var press := InputEventMouseButton.new()
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = true
			talk.view._gui_input(press)
			if until.call(): return
			if talk.view != null: talk.view._process(0.1)
		if is_instance_valid(talk.shot): talk.shot._process(0.1)
		# Its lens too, or a line never sees it arrive.
		if is_instance_valid(talk.shot) and is_instance_valid(talk.shot._lens) and talk.shot._lens.is_processing(): talk.shot._lens._process(0.1)
	_check(false, "The talk goes on")

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
