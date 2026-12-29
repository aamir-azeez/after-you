extends SceneTree
## Talks in a real level (presentation/level_talk.gd on relay_preview.gd), with the placeholder words of tests/fixtures/talk:
## First Steps played from its opening talk to its closing one. A talk that holds the level takes no tick of the turn, a bubble
## holds nothing, each is heard once, a pause holds it, leaving plays it from the top, and a replay shows a turn's own bubbles.
const Preview = preload("res://relay_preview.gd")
const Journey = preload("res://services/relay_journey.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const TalkScript = preload("res://services/talk_script.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const StoryLayer = preload("res://content/story/layer.gd")
const AudioMix = preload("res://services/audio_mix.gd")
const TalkView = preload("res://presentation/talk/talk_view.gd")
const TalkSticker = preload("res://presentation/talk/talk_sticker.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const Room = preload("res://presentation/talk/talk_room.gd")
const TalkShot = preload("res://presentation/talk/talk_shot.gd")
const TalkCamera = preload("res://presentation/talk/talk_camera.gd")
const Witness = preload("res://tests/first_steps_v2_witness.gd")
const AccessTests = preload("res://tests/test_chapter_access.gd")
const EndingFlow = preload("res://presentation/ending_flow.gd")
const TalkCurtain = preload("res://presentation/talk/talk_curtain.gd")
const SoloTally = preload("res://services/solo_tally.gd")
const KEY := "first-steps@2"
const PAID := "rolling-home@2"
var checks := 0
var failures := 0
var directory := "user://talk-level-%s" % Crypto.new().generate_random_bytes(8).hex_encode()

## A short film every level here has.
class Flow extends EndingFlow:
	var film := ""
	func opens() -> bool:
		host.chapter = host.chapter.merged({"opening": film}, true)
		return super()
	func _read(name: String) -> Dictionary: return {"cast": {"holds": "", "fallback": "p0"}, "props": {}, "steps": [{"do": "wait", "time": 2.0}], "film": true, "bars": false} if name == "film" else super(name)

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1600, 720)
	DirAccess.make_dir_recursive_absolute(directory)
	TalkScript.folder = "res://tests/fixtures/talk/"
	_speakers_change()
	await _left_and_paused()
	await _paused_to_lobby()
	await _film_to_lobby()
	await _put_away_in_a_film()
	await _film_in_talk()
	var evidence: Dictionary = Witness.new().chapter()
	_check(str(evidence.error).is_empty(), "The level plays through: %s" % evidence.error)
	if str(evidence.error).is_empty():
		await _played(evidence)
		await _goes_on(evidence.pairs[0].turns)
		await _left_in_a_turn(evidence.pairs[0].turns)
		await _left_between_stages(evidence.pairs[0].turns)
		await _finale(evidence)
	await _put_away_as_it_ends()
	await _long_list()
	await _beside_chat()
	await _beside_elder()
	await _one_talks()
	await _one_spot()
	await _does_things()
	await _pictures()
	await _calls()
	await _access_checked()
	TalkScript.folder = TalkScript.FOLDER
	await _quiet()
	await _lets_go()
	for filename: String in DirAccess.get_files_at(directory): DirAccess.remove_absolute(directory.path_join(filename))
	DirAccess.remove_absolute(directory)
	print("TALK LEVEL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _open(name: String, reduced := true, store: Node = null, opening := "") -> Node:
	var key := KEY if store == null else PAID
	var screen: Node = Preview.new() if store == null else load(Registry.solo_scene(key)).instantiate()
	screen.chapter_key = key
	screen.journey = Journey.new(directory.path_join(name + ".json"), null, key)
	screen.settings = {"haptics": false, "reduced_motion": reduced, "assistance": true, "left_handed": false}
	screen.level_talk.run.seen.path = directory.path_join(name + "-seen.json")
	screen.level_talk.notes.path = directory.path_join(name + "-notes.json")
	screen.ending_flow.seen.path = directory.path_join(name + "-ending.json")
	if not opening.is_empty():
		screen.ending_flow = Flow.new(screen)
		screen.ending_flow.film = opening
		screen.ending_flow.seen.path = directory.path_join(name + "-ending.json")
	if store != null: screen.purchase_service_factory = func() -> Node: return store
	root.add_child(screen)
	if store != null: store.answer(store.requests[-1], true)
	screen.set_physics_process(false)
	screen.set_process(false)
	for _frame in 600:
		if screen.mode != "loading": break
		await process_frame
		screen._poll_journal_load()
	_no_calls(screen.level_talk)
	return screen

## The level's own calls (_calls() has them) put a whistle before a talk: what is looked at here is the talk.
func _no_calls(talk: RefCounted) -> void:
	talk._calls = {}
	if not talk._waits.is_empty(): talk.whistle().skip()

func _close(screen: Node) -> void:
	root.remove_child(screen)
	screen.free()
	await process_frame

## The talk's own clock, by hand, until `until` holds.
func _run_until(screen: Node, until: Callable, tap := true) -> void:
	for _step in 4000:
		if until.call(): return
		var talk: RefCounted = screen.level_talk
		if talk.view != null:
			if talk.view._out and not talk.run.replies().is_empty():
				var row: Array = (talk.view.moment if talk.view.moment.shown() else talk.view.panel).answers.buttons()
				if not row.is_empty(): (row[0] as Button).pressed.emit()
			elif tap: _tap(talk.view)
			if talk.view != null: talk.view._process(0.1)
		_camera(talk)
	_check(false, "The talk goes on")

## One step of the camera's own clock, none while it is held.
func _camera(talk: RefCounted) -> void:
	if is_instance_valid(talk.shot) and talk.shot.is_processing(): talk.shot._process(0.1)
	# Its lens too, or a line never sees it arrive.
	if is_instance_valid(talk.shot) and is_instance_valid(talk.shot._lens) and talk.shot._lens.is_processing(): talk.shot._lens._process(0.1)

func _tap(view: Control) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	view._gui_input(press)

func _left_and_paused() -> void:
	var screen: Node = await _open("left")
	var talk: RefCounted = screen.level_talk
	_check(talk.talking() and screen.mode == LevelTalk.MODE and not screen.overlay.visible and not screen.running, "The level opens with its talk instead of a card")
	_check(screen.world.talkers.has("elder"), "The talk's own character stands in the level")
	var first := str(talk.run.line().id)
	talk.view._process(0.4)
	talk.view._process(0.3)
	var some: int = talk.view.panel.words.visible_characters
	_check(some > 0 and some < talk.view.panel.words.text.length(), "The letters come up one after another (%d)" % some)
	_tap(talk.view)
	_check(talk.view.panel.words.visible_characters == -1 and str(talk.run.line().id) == first, "A tap shows the rest of them")
	_tap(talk.view)
	_same(talk.run.line().id, "open.0.2", "The next goes on")
	await _close(screen)
	screen = await _open("left")
	talk = screen.level_talk
	_same([talk.talking(), talk.run.line().id], [true, first], "Left in the middle, it plays from the top")
	_seats(talk)
	_tap(talk.view)
	_tap(talk.view)
	var held := str(talk.run.line().id)
	screen._pause()
	_check(screen.mode == "paused" and screen.overlay.visible and not talk.view.visible, "A talk can be paused")
	_tap(talk.view)
	_same(talk.run.line().id, held, "and waits there")
	talk.resume()
	_same([screen.mode, talk.run.line().id, talk.view.visible], [LevelTalk.MODE, held, true], "Resume goes on from the same line")
	(talk.view.get_node("TalkSkip") as Button).pressed.emit()
	_check(not talk.run.running and not talk.run.due("first-steps:open"), "Skip ends all of it at once")
	await _run_until(screen, func() -> bool: return talk.view == null, false)
	_same([screen.mode, screen.running, int(screen.sim.tick)], ["play", true, 0], "and the turn starts, none of its time gone")
	await _close(screen)
	Snapshots.release_cached()
	screen = await _open("left")
	_same(screen.mode, "ready", "A skipped talk stays skipped")
	_check(Snapshots.cached_count() + Snapshots.pending() >= 2, "Both pips are drawn for their stickers as the level loads, with no talk open")
	await _close(screen)

## The pause card's Back over the opening talk reaches the lobby and stays there: the talk
## plays from the top once Play is tapped, then the turn starts.
func _paused_to_lobby() -> void:
	var screen: Node = await _open("lobby")
	var talk: RefCounted = screen.level_talk
	screen._pause()
	screen._back_out()
	_same([screen.mode, talk.talking(), screen.running], ["ready", false, false], "Back reaches the lobby, with no talk started by itself")
	screen._show_ready()
	_same([screen.mode, talk.talking()], ["ready", false], "A redraw of the lobby starts none either")
	screen._run_turn_tap("record")
	_same([screen.mode, talk.talking()], [LevelTalk.MODE, true], "Play brings the talk back first")
	(talk.view.get_node("TalkSkip") as Button).pressed.emit()
	await _run_until(screen, func() -> bool: return talk.view == null, false)
	_same([screen.mode, screen.running, int(screen.sim.tick)], ["play", true, 0], "and then the turn starts")
	await _close(screen)

## The same over a film the level opens with: it neither comes round again by itself nor is lost.
func _film_to_lobby() -> void:
	var screen: Node = await _open("film-lobby", true, null, "film")
	var talk: RefCounted = screen.level_talk
	var flow: RefCounted = screen.ending_flow
	_same([screen.mode, flow.playing(), talk.talking()], [EndingFlow.MODE, true, false], "The level opens with its film")
	screen._pause()
	_same(screen.mode, "paused", "Back over it is the pause card")
	screen._back_out()
	screen._show_ready()
	_same([screen.mode, flow.playing(), talk.talking(), screen.overlay.visible], ["ready", false, false, true], "and Back again the lobby, drawn once more with no film and no talk")
	screen._run_turn_tap("record")
	_same([screen.mode, flow.playing()], [EndingFlow.MODE, true], "Play brings the film")
	flow._player.skip()
	_same([screen.mode, flow.playing(), talk.talking()], [LevelTalk.MODE, false, true], "then the talk")
	screen._pause()
	screen._back_out()
	_same([screen.mode, flow.playing(), talk.talking()], ["ready", false, false], "Back out of the talk after it is the lobby too")
	screen._run_turn_tap("record")
	flow._player.skip()
	await _skip_talk(screen)
	_same([screen.mode, screen.running, int(screen.sim.tick), flow.opens()], ["play", true, 0, false], "Had to its end, the turn starts and it is over for good")
	await _close(screen)

## The app put away over a film, which no pause card holds: the time played so far is kept at once.
func _put_away_in_a_film() -> void:
	var tally := SoloTally.new(directory.path_join("tally.json"))
	SoloTally.use_shared(tally)
	var screen: Node = await _open("film-time", true, null, "film")
	for _tick in 10: screen._physics_process(1.0 / 30.0)
	screen.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_same([screen.mode, int(SoloTally.new(tally.path)._open.ticks)], [EndingFlow.MODE, 10], "The film's time is written down as the app is put away")
	screen.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _close(screen)
	SoloTally.use_shared(null)

## The app is put away, or Back is tapped, as the screen goes black for a film in a talk; and nothing is typed under the black.
func _film_in_talk() -> void:
	var screen: Node = await _open("film-talk", false, null, "none")
	var talk: RefCounted = screen.level_talk
	var flow: RefCounted = screen.ending_flow
	await _skip_talk(screen)
	talk.cues.setup(TalkCues.of(StoryLayer.told({"scenes": [{"trigger": "done", "lines": [{"speaker": "elder", "text": "One."}, {"picture": "a"}, {"speaker": "elder", "text": "Two."}]}]}, {"pictures": {"done": [{"kind": "film", "look": "film"}]}})))
	var over: Array = []
	talk.tell("done", func() -> void: over.append(true))
	for each: String in ["put away", "Back"]:
		await _run_until(screen, func() -> bool: return is_instance_valid(flow._curtain))
		flow._curtain.advance(TalkCurtain.SHUT * 0.5)
		if each == "Back": screen._pause()
		else:
			screen.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
			screen.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		_same([screen.mode, screen.overlay.visible, is_instance_valid(flow._curtain) and not flow._curtain.is_queued_for_deletion(), flow.playing(), talk.screened], ["paused", true, false, false, false], "%s as it goes black: the card, with no black and no film behind it" % each)
		talk.resume()
	await _run_until(screen, func() -> bool: return is_instance_valid(flow._curtain))
	flow._curtain.advance(TalkCurtain.SHUT + 0.1)
	_check(flow.playing() and flow._player != null, "Resumed, the film comes")
	flow._curtain.advance(TalkCurtain.LIFT + 0.1)
	flow._player.skip()
	flow._curtain.advance(TalkCurtain.SHUT + 0.1)
	_same([screen.mode, flow.playing(), str(talk.run.line().id)], [LevelTalk.MODE, false, "done.2"], "then the talk goes on")
	for _step in 40:
		talk.view._process(0.1)
		_camera(talk)
	_check(talk.screened and talk.view._label.visible_characters == 0, "with not a letter under the black")
	flow._curtain.advance(TalkCurtain.LIFT + 0.1)
	await _run_until(screen, func() -> bool: return talk.view._label.visible_characters != 0, false)
	_check(not talk.screened, "and all of them in the light")
	await _run_until(screen, func() -> bool: return talk.view == null)
	_same(over, [true], "to its end")
	await _close(screen)

## Whoever speaks next, the name, the face and the words change on the same step, by hand so the steps are always the same.
func _speakers_change() -> void:
	var view: Control = TalkView.new()
	root.add_child(view)
	view.open(func() -> Control: return TalkSticker.new(), Button.new(), Button.new())
	var step := func() -> void:
		view._process(0.05)
		view.panel._process(0.05)
		view.sticker._process(0.05)
	var said := {}
	var together := func() -> bool:
		var face := str(view.sticker.who)
		return view.panel._tab_text.text == Cast.who(face).name and view.panel.words.text == said.get(face)
	var last := ""
	for turn: Array in [["p0", "panel"], ["elder", "panel"], ["otter", "panel"], ["p1", "panel"], ["elder", "bubble"], ["keeper", "panel"], ["elder", "moment"], ["p0", "panel"]]:
		var id := str(turn[0])
		var place := str(turn[1])
		var text := "Placeholder words for %s, long enough to still be coming." % id
		view.say({"place": place}, id, text, 1.0, Callable())
		if place != "panel":
			last = ""
			for _step in 20: step.call()
			continue
		said[id] = text
		_check(view.sticker.who == id and together.call(), "%s to %s: name, face and words change at once" % [last, id])
		step.call()
		_check(view.sticker._pictures.all(func(picture: TextureRect) -> bool: return is_equal_approx(view.sticker.modulate.a, 1.0) and is_equal_approx(picture.modulate.a, 1.0)), "and no sticker is ever half there")
		for _step in 8: step.call()
		_check(view.panel.words.visible_characters > 0, "and %s's first words come with the face" % id)
		last = id
	# A big moment's words wait for the camera, and are gone the moment the next speaker's panel is up.
	var arrived := [false]
	view.there = func() -> bool: return arrived[0]
	view.say({"place": "moment"}, "elder", "Placeholder, a big moment.", 1.0, Callable())
	for _step in 6: step.call()
	view.moment._process(0.1)
	_check(not view.panel.shown() and view.moment.shade.visible and view.moment._amount > 0.0, "The panel and its sticker go, and the other side goes dark")
	_check(not view.moment.words.visible and not view.moment._name.visible and view.moment.words.visible_characters == 0, "No name and no words while the camera is on its way")
	view.tapped()
	_check(not view.moment.words.visible, "A tap on the way shows nothing early")
	arrived[0] = true
	step.call()
	_check(view.moment.words.visible and view.moment._name.visible and view.moment.words.visible_characters == -1, "and brings all of them as it arrives")
	# The next words on the other side: the dark never jumps over there, it goes first and then comes up.
	arrived[0] = false
	for _step in 20: view.moment._process(0.1)
	view.say({"place": "moment"}, "elder", "Placeholder, another one.", -1.0, Callable())
	var jumped := 0
	var side := func() -> float: return view.moment.shade.material.get_shader_parameter("side")
	var was: float = side.call()
	for _step in 60:
		var dark: float = view.moment._amount
		view.moment._process(1.0 / 60.0)
		if side.call() != was and dark > 0.1: jumped += 1
		was = side.call()
	_check(jumped == 0 and was == -1.0 and is_equal_approx(view.moment._amount, 1.0), "The dark clears before it comes up on the other side (%d jumps, %s)" % [jumped, view.moment._amount])
	arrived[0] = true
	view.say({"place": "moment"}, "elder", "Placeholder, after a cut.", 1.0, Callable())
	_check(side.call() == 1.0, "and with a cut it is over there at once")
	view.say({"place": "panel"}, "p0", "Placeholder next.", 1.0, Callable())
	_check(not view.moment.words.visible and not view.moment._name.visible, "The big words are gone before the next panel comes up")
	root.remove_child(view)
	view.free()

## Whoever holds the phone is "orange" and gets the answers, in the blue pip too, unless a picture says which pip it was.
func _seats(talk: RefCounted) -> void:
	var asked := func() -> Array: return talk._spoken(talk.cues.talk("open")).filter(func(line: Dictionary) -> bool: return line.has("replies")).map(func(line: Dictionary) -> String: return str(line.by))
	_same([talk.who("orange"), talk.who("blue"), asked.call()], ["p0", "p1", ["orange"]], "The orange pip's player is orange")
	talk._me = "p1"
	_same([talk.who("orange"), talk.who("blue"), asked.call()], ["p1", "p0", ["orange"]], "The blue pip's player has the same answers to give")
	talk._fixed = true
	_same([talk.who("orange"), talk.who("blue"), asked.call()], ["p0", "p1", ["blue"]], "In a fixed talk each pip is the one in the picture")
	talk._me = "p0"
	talk._fixed = false

## Whoever speaks is in the picture as it does, however far from the others: metres along the screen from where the level looks.
func _far_apart(world: Node3D) -> void:
	for each: Array in [[{"p0": -4.0, "p1": 4.0}, 0], [{"p0": -20.0, "p1": 20.0}, 2], [{"p0": 0.0, "elder": 1.2, "p1": 20.0}, 1]]:
		var own: Dictionary = TalkCamera.of_ortho(world.get_viewport().get_camera_3d())
		var figures := {}
		for id: String in each[0]:
			figures[id] = Node3D.new()
			world.add_child(figures[id])
			figures[id].global_position = Vector3(own.aim.x, 0, own.aim.z) + Vector3(cos(own.yaw), 0, -sin(own.yaw)) * float(each[0][id])
		var shot := TalkShot.new()
		shot.reduced = true
		world.add_child(shot)
		shot.open(world, figures, true)
		_same(shot._elsewhere.size(), each[1], "%s: how many have a view of their own" % [each[0]])
		for id: String in figures:
			var view: Dictionary = shot._elsewhere.get(id, shot._wide if not shot._wide.is_empty() else own)
			var seen: Rect2 = shot._on_screen(view, shot._spot(id), shot._tall(id), shot._aspect())
			_check(Rect2(-1.0, 2.0 * TalkShot.UNDER_PANEL - 1.02, 2.0, 2.0 - 2.0 * TalkShot.UNDER_PANEL).encloses(seen), "%s: %s is in the picture as it speaks (%s)" % [each[0], id, seen])
		_same(shot.show_doing("p1"), each[1] == 1, "%s: the view goes to who does something only from others together" % [each[0]])
		shot.drop()
		shot.free()
		for figure: Node3D in figures.values(): figure.free()

## A pip who says nothing, and who would be half in the picture beside two far apart, is whole in it and clear of the panel.
func _standing_by(world: Node3D) -> void:
	var own: Dictionary = TalkCamera.of_ortho(world.get_viewport().get_camera_3d())
	var was: Vector3 = world.actors.p1.global_position
	var at := func(across: float) -> Vector3: return Vector3(own.aim.x, 0, own.aim.z) + Vector3(cos(own.yaw), 0, -sin(own.yaw)) * across
	var wide: float = own.tall * world.get_viewport().get_visible_rect().size.aspect()
	var figures := {"p0": Node3D.new(), "elder": Node3D.new()}
	for id: String in figures: world.add_child(figures[id])
	figures.p0.global_position = at.call(-wide * 0.3)
	figures.elder.global_position = at.call(wide * 0.5)
	world.actors.p1.global_position = at.call(-wide * 0.4)
	var shot := TalkShot.new()
	shot.reduced = true
	world.add_child(shot)
	shot.open(world, figures, true)
	_check(shot._round.is_empty() and not shot._wide.is_empty(), "The level's own view moves over for the two")
	for id: String in ["p0", "p1", "elder"]:
		var seen: Rect2 = shot._on_screen(shot._wide, shot._spot(id), shot._tall(id), shot._aspect())
		_check(Rect2(-1.0, 2.0 * TalkShot.UNDER_PANEL - 1.02, 2.0, 2.0 - 2.0 * TalkShot.UNDER_PANEL).encloses(seen), "%s is whole in it (%s)" % [id, seen])
	shot.drop()
	shot.free()
	for figure: Node3D in figures.values(): figure.free()
	world.actors.p1.global_position = was

func _played(evidence: Dictionary) -> void:
	var screen: Node = await _open("played")
	var talk: RefCounted = screen.level_talk
	_check(talk.stock.gathered == 1 and not talk.stock._things.is_empty(), "What stands about is looked up as the level opens (%d)" % talk.stock._things.size())
	_same(talk.stock._pictures.size() + talk.stock._asked.size(), 17, "and the drawings of its looks are on their way, a pip's marks too")
	var one: Control = talk._sticker()
	var other: Control = talk._sticker()
	_check(one._drawn("elder", "joy", 0) != null and one.stock == other.stock and one.stock.edge(one.RIM, 0.026) == other.stock.edge(other.RIM, 0.026), "Every sticker draws from the same ones")
	one.free()
	other.free()
	var said: Array = []
	# Lines of the live turns: a friend's replay says its own again each time.
	talk.line_due.connect(func(line: Dictionary) -> void: if not talk.bubbles.replayed: said.append(str(line.id)))
	var free := func() -> bool: return talk.view == null
	var floored: String = screen.sim.state_hash()
	var targets: Dictionary = screen.world.actor_targets.duplicate()
	await _run_until(screen, func() -> bool: return talk.view.panel._more.visible)
	_check(talk.shot.there(), "Whoever stepped aside, and the camera, have arrived before the first words are out")
	var looked: Dictionary = talk.shot._wide
	var stands := {}
	for id: String in talk.shot._all: stands[id] = [talk.shot._spot(id), talk.shot._tall(id)]
	_same(Room.hidden(stands, looked.yaw, looked.pitch), [], "Nobody hides anybody in the talk's picture")
	# The panel is up (no frame runs in here), so the arrow can be seen: unseen it would stand still either way.
	talk.view.panel._process(1.0)
	_check(talk.view.panel._more.is_visible_in_tree(), "The arrow is on screen")
	talk.view.panel._more._process(0.1)
	_same(talk.view.panel._more._time, 0.0, "Reduce motion: the arrow stands still")
	talk.view.panel._more.reduced = false
	talk.view.panel._more._process(0.1)
	_check(talk.view.panel._more._time > 0.0, "and bobs without it")
	talk.view.panel._more.reduced = true
	await _run_until(screen, free)
	_same([screen.world.actor_targets, screen.sim.state_hash()], [targets, floored], "Stepping aside is only for show: everyone is back and the turn is untouched")
	_far_apart(screen.world)
	_standing_by(screen.world)
	_same(screen.mode, "play", "The talk over, the first turn is on")
	_same(talk.stock.gathered, 1, "A big moment looks nothing up")
	_check("open.2.0.0" in said and "open.2.1" not in said, "The answer picked is the one that is followed: %s" % [said])
	var hashes: Array[String] = []
	for pair: Dictionary in evidence.pairs:
		for recorded: Dictionary in pair.turns:
			await _to_turn(screen)
			for frame: Dictionary in Registry.simulation_script(KEY).expand_recording_inputs(recorded):
				if screen.mode != "play": break
				var before: int = Journey.tick_of(screen.sim)
				screen.advance_input(frame)
				talk.bubbles.advance(1.0 / 30.0)
				if Journey.tick_of(screen.sim) != before + 1 and screen.mode == "play": _check(false, "A tick was held back by a bubble")
			await _end_turn(screen)
			if screen.mode == "review":
				_same(str(screen.review.recording_hash), str(recorded.recording_hash), "Talking changes nothing in the recording")
				hashes.append(str(screen.review.recording_hash))
				screen._accept()
			for _frame in 60:
				if screen.mode != "review": break
				await process_frame
			if screen.mode == LevelTalk.MODE: await _run_until(screen, free)
	for _frame in 3000:
		if not screen.ending_flow.playing(): break
		screen.ending_flow._player.advance(1.0 / 30.0)
	_check(screen.journey.chapter_complete(), "Played to its end (%s)" % screen.mode)
	await _run_until(screen, free)
	_check(screen.mode == "complete" and screen.overlay.visible, "The end card follows the closing talk (%s)" % screen.mode)
	for id: String in ["first_near_the_plate.0", "first_near_the_plate.1", "stage_done:a-little-lift.0", "turn:a-place-to-grow.0", "item_taken:seed.0", "done.1"]: _same(said.count(id), 1, "%s is said once: %s" % [id, said])
	var noted := hashes.filter(func(recording: String) -> bool: return not talk.notes.of(recording).is_empty())
	_check(noted.size() >= 2, "The turns that were talked over have a note (%d)" % noted.size())
	var first: Dictionary = talk.notes.of(noted[0])
	_same([first.said[0][1], first.tempers.p0, first.tempers.p1], ["first_near_the_plate", "cheery", "curious"], "with how each pip talks")
	var replay: Array = []
	var follow := func(line: Dictionary) -> void: replay.append(str(line.id))
	talk.line_due.connect(follow)
	talk.replaying({"recording_hash": noted[0]})
	talk.replay_step(int(first.said[0][0]) - 1)
	_same(replay, [], "A replay is quiet until then")
	talk.replay_step(int(first.said[0][0]))
	_same(replay, ["first_near_the_plate.0", "first_near_the_plate.1"], "and says them on their tick")
	talk.line_due.disconnect(follow)
	talk.clear()
	# Played back ahead of your own turn, its lines are said whether you have heard them or not.
	var again: Array = []
	var hear := func(line: Dictionary) -> void: again.append(str(line.id))
	talk.line_due.connect(hear)
	talk.watch_began(screen.journey.stage_id(), {"recording_hash": noted[0]}, screen.sim.snapshot())
	talk.replay_step(int(first.said[0][0]))
	_check(again.has("first_near_the_plate.0"), "A playback before your turn says what you have heard too (%s)" % [again])
	talk.line_due.disconnect(hear)
	talk.watch_over()
	said.clear()
	talk.replaying({"recording_hash": "0".repeat(64)})
	talk.replay_step(9999)
	_same(said, [], "An old recording plays as it always did")
	talk.tell("done", Callable())
	_check(talk.talking() and screen.mode == LevelTalk.MODE, "Asked for, a talk plays again")
	await _run_until(screen, free)
	_same(screen.mode, "complete", "and hands the screen back")
	await _close(screen)

## Past the friend's turn and whatever is said before it, into this one.
func _to_turn(screen: Node) -> void:
	if screen.mode == "ready": screen._begin()
	for _tick in 4000:
		if screen.mode == LevelTalk.MODE: await _run_until(screen, func() -> bool: return screen.level_talk.view == null)
		# A stage's last words are read before the next one.
		if screen.mode == LevelTalk.TAIL_MODE:
			screen.level_talk.bubbles.advance(1.0 / 30.0)
			continue
		if screen.mode != "watch": break
		screen.advance_input({"move_x": 0.0, "move_z": 0.0, "interact": false})
	_check(screen.mode == "play", "The turn starts (%s)" % screen.mode)

func _end_turn(screen: Node) -> void:
	if screen.mode == "play": screen._finish()
	for _frame in 900:
		if screen.mode in ["review", "complete", "ready", LevelTalk.MODE]: break
		screen._process(0.1)
		await process_frame

## The pause card's Back over each talk of the finale, then Continue, or leaving and opening the level again: the finale
## goes on to the finished card and is owed no more. And a turn resumed from the lobby finishes the level by itself.
func _finale(evidence: Dictionary) -> void:
	var turns: Array = []
	for pair: Dictionary in evidence.pairs: turns.append_array(pair.turns)
	# The same words with a talk as the last stage ends and one before the ending.
	var script: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/talk/first_steps.json"))
	var closing: Dictionary = script.scenes.filter(func(scene: Dictionary) -> bool: return scene.trigger == "done")[0]
	var last := "stage_done:" + str(turns[-1].stage_id)
	for trigger: String in [last, "before_ending"]:
		var more := closing.duplicate(true)
		more.trigger = trigger
		script.scenes.append(more)
	var file := FileAccess.open(directory.path_join("first_steps.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(script))
	file.close()
	TalkScript.folder = directory + "/"
	await _finale_case("resumed", turns, "", false)
	for part: String in [last, "before_ending", "done"]:
		await _finale_case("on-" + part.get_slice(":", 0), turns, part, false)
		await _finale_case("left-" + part.get_slice(":", 0), turns, part, true)
	TalkScript.folder = "res://tests/fixtures/talk/"

## `part`: the finale's talk to back out of ("" pauses the last turn and resumes it from the lobby instead).
func _finale_case(name: String, turns: Array, part: String, leave: bool) -> void:
	var journal := Journey.new(directory.path_join(name + ".json"), null, KEY)
	for recorded: Dictionary in turns.slice(0, -1): _check(journal.accept_recording(recorded), name + ": an earlier turn is kept (%s)" % journal.last_error)
	var screen: Node = await _open(name)
	await _to_turn(screen)
	var frames: Array = Registry.simulation_script(KEY).expand_recording_inputs(turns[-1])
	for frame: Dictionary in frames.slice(0, 10): screen.advance_input(frame)
	if part.is_empty():
		screen._pause()
		screen._back_out()
		_same(screen.mode, "ready", name + ": the last turn waits in the lobby")
		screen._run_turn_tap("resume")
		_same(screen.mode, "play", name + ": and goes on")
	for frame: Dictionary in frames.slice(10):
		if screen.mode != "play": break
		screen.advance_input(frame)
	await _end_turn(screen)
	_same(screen.mode, "review", name + ": the last turn ends")
	screen._accept()
	for _frame in 120:
		if screen.mode != "review": break
		await process_frame
	if not part.is_empty():
		_check(await _finale_until(screen, part), name + ": the finale reaches the talk")
		screen._pause()
		screen._back_out()
		var talk: RefCounted = screen.level_talk
		_same([screen.mode, talk.talking(), screen.ending_flow.playing(), screen.ending_flow.owed()], ["complete", false, false, true], name + ": Back reaches a still card, the finale owed")
		var go_on := _visible_button(screen.overlay, "Continue")
		_check(go_on != null, name + ": the card offers Continue")
		if leave:
			await _close(screen)
			screen = await _open(name)
			await _past_wait(screen)
			_check(screen.level_talk.talking() or screen.ending_flow.playing(), name + ": opening the level again plays it (%s)" % screen.mode)
		elif go_on != null:
			go_on.pressed.emit()
			_check(await _finale_until(screen, part), name + ": Continue goes on from that talk")
	else:
		_check(screen.level_talk.talking() or screen.ending_flow.playing(), name + ": the finale starts by itself (%s)" % screen.mode)
	await _finale_until(screen, "")
	_same([screen.mode, screen.ending_flow.owed()], ["complete", false], name + ": it ends on the finished card, owed no more")
	_check(_visible_button(screen.overlay, "Continue") == null, name + ": with no Continue")
	if leave:
		await _close(screen)
		screen = await _open(name)
		await _past_wait(screen)
		_same([screen.mode, screen.level_talk.talking(), screen.ending_flow.playing()], ["complete", false, false], name + ": and it plays only once")
	await _close(screen)

## A finished level reopened builds its last scene behind the wait card, which the screen's own frames run.
func _past_wait(screen: Node) -> void:
	for _frame in 900:
		if screen.mode != "turn_wait": return
		screen._process(0.1)
		await process_frame

## Runs the finale, skipping its talks and running its scene, until the talk `part` is up (true), or to the card.
func _finale_until(screen: Node, part: String) -> bool:
	var talk: RefCounted = screen.level_talk
	for _step in 6000:
		if talk.view != null:
			if talk.run.running:
				if not part.is_empty() and str(talk.run._id).ends_with(part): return true
				(talk.view.get_node("TalkSkip") as Button).pressed.emit()
			if talk.view != null: talk.view._process(0.1)
			_camera(talk)
		elif screen.ending_flow.playing(): screen.ending_flow._player.advance(1.0 / 30.0)
		elif screen.mode == "complete" and part.is_empty(): return true
		elif screen.mode == "turn_wait": await _past_wait(screen)
		else: await process_frame
	return false

func _visible_button(node: Node, text: String) -> Button:
	for button: Button in node.find_children("*", "Button", true, false):
		if button.text == text and button.is_visible_in_tree() and not button.is_queued_for_deletion(): return button
	return null

func _skip_talk(screen: Node) -> void:
	(screen.level_talk.view.get_node("TalkSkip") as Button).pressed.emit()
	await _run_until(screen, func() -> bool: return screen.level_talk.view == null, false)

## A turn left in the middle and gone on with in a new screen: whose turn it is, its stage and what stands where are known.
func _goes_on(turns: Array) -> void:
	var frames := func(turn: Dictionary) -> Array: return Registry.simulation_script(KEY).expand_recording_inputs(turn)
	var screen: Node = await _open("goes-on")
	await _skip_talk(screen)
	for frame: Dictionary in frames.call(turns[0]):
		if screen.mode == "play": screen.advance_input(frame)
	await _end_turn(screen)
	screen._accept()
	for _frame in 60:
		if screen.mode != "review": break
		await process_frame
	await _to_turn(screen)
	for frame: Dictionary in frames.call(turns[1]).slice(0, 20): screen.advance_input(frame)
	screen.level_talk._due(screen.level_talk.cues.talk("item_taken:seed")[0])
	_check(screen.mode == "play" and screen._persist_draft(), "The blue pip's turn is left in the middle")
	await _close(screen)
	screen = await _open("goes-on")
	_same(screen.mode, "ready", "Back in the level")
	screen._resume_draft()
	var talk: RefCounted = screen.level_talk
	var state: Dictionary = screen.sim.snapshot()
	_same([screen.mode, int(state.tick)], ["play", 20], "The turn goes on")
	_same(talk.said().map(func(entry: Array) -> String: return str(entry[1])), ["item_taken:seed"], "What was said before leaving stays with the turn")
	_same([talk.cues._stage, talk._live, talk.who("pip"), talk._tempers.p1], [str(state.stage_id), "p1", "p1", "curious"], "with its stage and the pip whose turn it is")
	var resting := {}
	for id: Variant in state.mechanisms.items: resting[id] = str(state.mechanisms.items[id].get("spot", ""))
	_same(talk.cues._rests, resting, "What already lies there is not news")
	var said: Array = []
	talk.line_due.connect(func(line: Dictionary) -> void: said.append(str(line.id)))
	var there: Dictionary = state.duplicate(true)
	there.players.p1.merge({"x": -300, "z": -130}, true)
	_check(not talk.run.due("first-steps:first_near_the_plate"), "A bubble still up as its turn ended was read out before the card, so it counts as heard")
	talk.run.seen = talk.run.Seen.new(directory.path_join("goes-on-unheard.json"), 0)
	talk.cues.step(there)
	_same(said, ["first_near_the_plate.0", "first_near_the_plate.1"], "A bubble of this stage comes up")
	_same(talk.bubbles._queue.map(func(line: Dictionary) -> String: return line.who), ["p1"], "said by the pip that is playing")
	said.clear()
	screen._pause()
	screen._start_play()
	_check(talk.bubbles.busy(), "A pause leaves the bubbles up")
	await _close(screen)

## A talk in the middle of a turn that is left for the lobby, or for good, comes back as the turn goes on.
func _left_in_a_turn(turns: Array) -> void:
	var screen: Node = await _open("in-turn")
	await _skip_talk(screen)
	for frame: Dictionary in Registry.simulation_script(KEY).expand_recording_inputs(turns[0]).slice(0, 10): screen.advance_input(frame)
	var talk: RefCounted = screen.level_talk
	var held := "stage_done:" + str(screen.sim.snapshot().stage_id)
	talk._talk_due(held)
	_same([screen.mode, talk.in_turn()], [LevelTalk.MODE, true], "A talk holds the turn")
	for leave: bool in [false, true]:
		screen._pause()
		screen._back_out()
		_same([screen.mode, talk.talking()], ["ready", false], "Back reaches the lobby")
		if leave:
			await _close(screen)
			screen = await _open("in-turn")
			talk = screen.level_talk
			_same([screen.mode, talk.talking()], ["ready", false], "Opened again, it waits there")
		screen._run_turn_tap("resume")
		_same([screen.mode, talk.talking(), talk.in_turn(), int(screen.sim.tick)], [LevelTalk.MODE, true, true, 10], "Resume brings the talk back, the turn as it was")
	await _skip_talk(screen)
	_same([screen.mode, screen.running, int(screen.sim.tick), talk.in_turn()], ["play", true, 10, false], "Had, the turn goes on")
	screen._pause()
	screen._back_out()
	screen._run_turn_tap("resume")
	_same([screen.mode, talk.talking()], ["play", false], "and it is not had twice")
	# The last bubbles of a turn that is over.
	talk._say({"speaker": "orange", "text": "Some words that take a little while.", "mood": "normal"})
	screen._finish()
	for _frame in 900:
		if screen.mode != "turn_wait" and screen.mode != "play": break
		screen._process(0.1)
		await process_frame
	_same(screen.mode, LevelTalk.TAIL_MODE, "The turn over, its last bubble is still being read")
	screen._pause()
	_check(screen.mode == "paused" and screen.overlay.visible and not screen.hud.visible, "Back pauses it")
	(_visible_button(screen.overlay, "Resume") as Button).pressed.emit()
	_same([screen.mode, screen.overlay.visible, screen.hud.visible, talk.bubbles.busy()], [LevelTalk.TAIL_MODE, false, true, true], "Resume goes on reading")
	for _step in 200: talk.bubbles.advance(0.1)
	_same(screen.mode, "review", "and then comes the turn's card")
	await _close(screen)

## Between two stages the talk about the first one comes back with Play, in its own stage, and the next one starts after it.
func _left_between_stages(turns: Array) -> void:
	var screen: Node = await _open("between")
	var talk: RefCounted = screen.level_talk
	await _skip_talk(screen)
	for recorded: Dictionary in turns:
		await _to_turn(screen)
		for frame: Dictionary in Registry.simulation_script(KEY).expand_recording_inputs(recorded):
			if screen.mode == "play": screen.advance_input(frame)
		await _end_turn(screen)
		screen._accept()
		for _frame in 60:
			if screen.mode != "review": break
			await process_frame
	var line := str(talk.run.line().get("id", ""))
	_check(screen.mode == LevelTalk.MODE and line.begins_with("stage_done:"), "The stage over, it is talked about (%s, %s)" % [screen.mode, line])
	var there: Dictionary = screen.sim.snapshot().duplicate(true)
	screen._pause()
	screen._back_out()
	screen._show_ready()
	_same([screen.mode, talk.talking()], ["ready", false], "Back reaches the lobby, and it stays there")
	screen._run_turn_tap("record")
	_same([screen.mode, str(talk.run.line().get("id", "")), str(screen.sim.snapshot().stage_id)], [LevelTalk.MODE, line, str(there.stage_id)], "Play brings it back where it was")
	# Left for good from that lobby, or the app closed over the talk: opening the level again keeps it owed.
	screen._pause()
	screen._back_out()
	await _close(screen)
	screen = await _open("between")
	talk = screen.level_talk
	_same([screen.mode, talk.talking()], ["ready", false], "Opened again, it waits in the lobby")
	screen._run_turn_tap("record")
	_same([screen.mode, str(talk.run.line().get("id", "")), str(screen.sim.snapshot().stage_id)], [LevelTalk.MODE, line, str(there.stage_id)], "Play brings it from the top, in its own stage")
	await _to_turn(screen)
	_check(str(screen.sim.snapshot().stage_id) != str(there.stage_id) and int(screen.sim.tick) == 0, "then the next stage starts")
	await _close(screen)

## The last line said, the camera is on its way back: a pause holds it there, and nothing runs under the card.
func _put_away_as_it_ends() -> void:
	var screen: Node = await _open("glide", false)
	var talk: RefCounted = screen.level_talk
	(talk.view.get_node("TalkSkip") as Button).pressed.emit()
	_camera(talk)
	_check(talk.view != null and not talk.run.running, "The camera is still on its way")
	screen.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	screen.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	for _step in 30: _camera(talk)
	await process_frame
	_same([screen.mode, screen.running, screen.overlay.visible, talk.view != null, int(screen.sim.tick)], ["paused", false, true, true, 0], "The pause card stays, and no time goes")
	talk.resume()
	await _run_until(screen, func() -> bool: return talk.view == null, false)
	_same([screen.mode, screen.running, screen.overlay.visible], ["play", true, false], "Resume, and the turn starts")
	await _close(screen)

## The whole script fits the list of what was heard, and more.
func _long_list() -> void:
	var ids: Array = ["first-steps:open"]
	for index in 300: ids.append("placeholder:%d" % index)
	var file := FileAccess.open(directory.path_join("long-seen.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"levels": ids}))
	file.close()
	var screen: Node = await _open("long")
	_same(screen.mode, "ready", "Heard long ago is still heard")
	screen._begin()
	screen.level_talk._bubbles_over("first_near_the_plate")
	await _close(screen)
	screen = await _open("long")
	_same([screen.mode, screen.level_talk.due("first_near_the_plate"), screen.level_talk.run.seen.levels().size()], ["ready", false, 302], "and one more forgets none of them")
	await _close(screen)

## In a room with quick chat, the bubbles' Skip stands beside Chat and the bubble off both.
func _beside_chat() -> void:
	var screen: Node = await _open("chat")
	await _skip_talk(screen)
	var talk: RefCounted = screen.level_talk
	screen.controls.show_chat(true, false)
	talk._say(talk.cues.talk("first_near_the_plate")[0])
	await process_frame
	var skip: Button = screen.hud.get_node("TalkBubbleSkip")
	var over := func() -> Array: return screen.hud.find_children("*", "Button", true, false).filter(func(each: Button) -> bool: return each != skip and each.is_visible_in_tree() and each.get_global_rect().intersects(skip.get_global_rect())).map(func(each: Button) -> String: return str(each.name))
	_same(over.call(), [], "Skip covers no other button")
	var beside := skip.get_global_rect()
	_check(screen.controls.chat_button.is_visible_in_tree() and beside.end.x <= screen.controls.chat_button.get_global_rect().position.x, "It stands left of Chat")
	_check(talk.bubbles._taken().has(Rect2(skip.position, skip.size)), "and the bubble keeps off it")
	screen.controls.show_chat(false, false)
	talk.bubbles.advance(0.0)
	_check(skip.get_global_rect().position.x > beside.position.x and over.call().is_empty(), "Without Chat it stands beside Pause")
	skip.pressed.emit()
	_check(not talk.bubbles.busy(), "and it still skips")
	await _close(screen)

## Skip and Ask Elder stand side by side on the narrowest and widest screens, with Chat and without.
func _beside_elder() -> void:
	var was := root.size
	for size: Vector2i in [Vector2i(1024, 768), Vector2i(568, 320), Vector2i(2400, 1080)]:
		root.size = size
		var screen: Node = await _open("elder-%d" % size.x)
		await _skip_talk(screen)
		var talk: RefCounted = screen.level_talk
		screen.controls.show_elder(true, 3, 0, 8, func() -> void: pass)
		talk._say(talk.cues.talk("first_near_the_plate")[0])
		for chat: bool in [false, true, false]:
			screen.controls.show_chat(chat, false)
			await process_frame
			talk.bubbles.advance(0.0)
			var skip: Button = screen.hud.get_node("TalkBubbleSkip")
			var row: Array[Button] = [skip, screen.controls.elder_button, screen.controls.pause_button]
			if chat: row.insert(2, screen.controls.chat_button)
			for at in row.size() - 1:
				_check(row[at].is_visible_in_tree() and row[at].get_global_rect().end.x <= row[at + 1].get_global_rect().position.x, "%s stands left of %s at %s, chat %s" % [row[at].name, row[at + 1].name, size, chat])
			_check(skip.get_global_rect().position.x >= 0.0, "Skip stays on screen at %s" % size)
		await _close(screen)
	root.size = was

## Where only one pip has a line, or nobody here has, both are in the talk: they share its view and turn to each other, as far
## round as shows their faces.
func _one_talks() -> void:
	var screen: Node = await _open("one-talks", false)
	await _skip_talk(screen)
	var talk: RefCounted = screen.level_talk
	var world: Node3D = screen.world
	for slots: Array in [["p0"], []]:
		var cast := {}
		for slot: String in slots: cast[slot] = world.actors[slot]
		world.actors.p1.global_position = world.actors.p0.global_position + Vector3(1.0, 0, 0)
		_same([talk._silent(cast), cast.size()], [[], 2], "The one who says nothing is in it (%s talks)" % [slots])
		world.actors.p1.global_position = world.actors.p0.global_position + Vector3(TalkShot.TOGETHER + 1.0, 0, 0)
		cast = {}
		for slot: String in slots: cast[slot] = world.actors[slot]
		_same([talk._silent(cast).size(), cast.size()], [2 - slots.size(), slots.size()], "far off it only listens (%s talks)" % [slots])
	world.actors.p1.global_position = world.actors.p0.global_position + Vector3(1.0, 0, 0)
	world.actor_targets.p1 = world.actors.p1.global_position
	for figures: Dictionary in [{"p0": world.actors.p0, "p1": world.actors.p1}, {"p0": world.actors.p0}, {}]:
		var shot := TalkShot.new()
		root.add_child(shot)
		for slot: String in world.actors:
			world.actors[slot].facing_target = PI
			if not figures.has(slot): shot.listeners.append(slot)
		shot.open(world, figures, false)
		shot._face()
		for slot: String in world.actors:
			_check(absf(wrapf(world.actors[slot].facing_target - shot._ahead, -PI, PI)) <= TalkShot.TURN + 0.001, "%s shows its face with %s in the talk" % [slot, figures.keys()])
		shot.free()
	await _close(screen)

class Scene extends Node:
	var playing := true
	func barred() -> float: return 0.0

## Both pips on one spot as a talk starts: the live one steps aside for the picture, and the turn never knows.
func _one_spot() -> void:
	var screen: Node = await _open("one-spot", false)
	await _skip_talk(screen)
	var talk: RefCounted = screen.level_talk
	var world: Node3D = screen.world
	var home: Vector3 = world.actor_targets.p0
	world.actor_targets.p1 = home
	world.actors.p1.global_position = world.actors.p0.global_position
	var floored: String = screen.sim.state_hash()
	talk.tell("done", Callable())
	_check(not talk.shot.there(), "The pip is still on its way, so the first line waits")
	_same(talk.view.panel.words.visible_characters, 0, "with no words yet")
	await _run_until(screen, func() -> bool: return talk.view.panel._more.visible)
	var live := str(screen.sim.get("active_slot"))
	var other := "p1" if live == "p0" else "p0"
	_check(world.actor_targets[live].distance_to(home) > 0.3 and world.actor_targets[other].is_equal_approx(home), "The live pip stepped aside and only it (%s)" % [world.actor_targets])
	_check(screen.sim.walkable_at(roundi(world.actor_targets[live].x * 100.0), roundi(world.actor_targets[live].z * 100.0), live), "onto floor it can stand on")
	await _run_until(screen, func() -> bool: return talk.view == null)
	_same([world.actor_targets[live], screen.sim.state_hash()], [home, floored], "and is back, with the turn as it was")
	# With the stage over nobody plays on from there: they stay apart, also in what an ending is given.
	talk.closing(Callable())
	await _skip_talk(screen)
	_check(world.actor_targets[live].distance_to(home) > 0.3 and world.actor_targets[other].is_equal_approx(home), "The turn over, they stay apart after the talk (%s)" % [world.actor_targets])
	var here := {"x": roundi(home.x * 100.0), "z": roundi(home.z * 100.0)}
	var shown: Dictionary = talk.parted({"players": {"p0": here, "p1": here}}).players
	_check(Vector2(shown[live].x - here.x, shown[live].z - here.z).length() > 30.0 and shown[other] == here and shown[live] != here, "and an ending starts from there (%s)" % shown)
	# In a scene that plays on behind the talk nobody walks off to there.
	var scene := Scene.new()
	screen.ending_flow._player = scene
	talk._beside = {}
	world.actor_targets.merge({"p0": home, "p1": home}, true)
	talk.tell("done", Callable())
	_check(talk._beside.is_empty(), "In a scene both stay where it put them (%s)" % [talk._beside])
	screen.ending_flow._player = null
	scene.free()
	await _close(screen)

## The tags of a line move whoever stands here as its letters come, whatever a pause, a tap or Skip does to it, and the turn
## never knows.
func _does_things() -> void:
	var screen: Node = await _open("does", false)
	var talk: RefCounted = screen.level_talk
	var elder: Node3D = talk.figure("elder")
	var before := [screen.sim.state_hash(), int(screen.sim.tick), var_to_str(screen.journey.draft())]
	for _step in 200:
		if talk.shot.there(): break
		_camera(talk)
	_check(talk.shot.there() and not elder.acting(), "Nobody does anything before the words")
	for _step in 100:
		if elder.acting(): break
		talk.view._process(0.05)
	var letters: int = talk.view.panel.words.visible_characters
	_check(elder.acting() and letters < 17, "Elder lifts his cane before his line gets there (%d letters)" % letters)
	var lands: float = elder._doing.hit[0]
	for _step in 100:
		if elder._did >= lands: break
		talk.view._process(0.02)
		elder.advance(0.02, PackedVector3Array(), false)
	letters = talk.view.panel.words.visible_characters
	_check(elder._did >= lands and letters >= 17 and letters < 22, "so it lands on the word after the tag (%d letters)" % letters)
	_check(not talk.view.panel.words.text.contains("<"), "and the plank never shows the tag")
	screen._pause()
	var did: float = elder._did
	talk.view._process(0.5)
	_check(not screen.world.is_processing() or screen.mode == "paused", "A pause holds the world")
	_same(elder._did, did, "and what he does with it")
	talk.resume()
	_tap(talk.view)
	_tap(talk.view)
	_same(talk.run.line().id, "open.0.2", "The next page is up")
	_tap(talk.view)
	_check(not elder.acting() or elder._did >= elder._long(), "Tapped through, his point is over at once, not played after the words")
	talk._line_up({"id": "open.0", "speaker": "elder", "mood": "sad", "place": "panel", "text": "Placeholder.", "beat": 0.9}, [])
	_check(talk.view._at <= -0.9, "He is quiet for the beat a line asks for (%.2f)" % talk.view._at)
	(talk.view.get_node("TalkSkip") as Button).pressed.emit()
	_check(not elder.acting() and talk.acts._left.is_empty() and talk.shot.looks.is_empty(), "Skip puts everyone back")
	await _run_until(screen, func() -> bool: return talk.view == null, false)
	_same([screen.sim.state_hash(), int(screen.sim.tick), var_to_str(screen.journey.draft())], before, "with the turn untouched")
	talk._say(talk.cues.talk("first_near_the_plate")[0])
	talk.bubbles.advance(60.0)
	_same(talk.bubbles.text(), "Placeholder, oh!", "A bubble has no tag in it")
	talk.bubbles.advance(60.0)
	_check(talk.figure(talk._live).acting(), "and its pip hops")
	talk.clear()
	_check(not talk.figure(talk._live).acting(), "until a new turn clears it")
	await _close(screen)

## What a story file adds to a talk: a window over it, and a tint and no music under it. The talk goes on by itself once the
## window was seen, it stays while somebody who isn't here speaks, and all of it is gone with the talk.
func _pictures() -> void:
	var screen: Node = await _open("pictures", false)
	await _skip_talk(screen)
	var talk: RefCounted = screen.level_talk
	var level := StoryLayer.told({"scenes": [{"trigger": "done", "lines": [{"speaker": "elder", "text": "One."}, {"picture": "a"}, {"speaker": "keeper", "text": "Two."}, {"speaker": "elder", "text": "Three."}]}]},
		{"pictures": {"done": [{"kind": "window", "look": "window_1"}]}, "airs": {"done": [{"tint": "c9d4d6", "alpha": 0.9}, {"from": 2, "tint": "101820", "alpha": 0.4, "quiet": true}]}})
	talk.cues.setup(TalkCues.of(level))
	talk._airs = level.airs
	var over: Array = []
	var planks: Array = []
	var picture := func(_look: Dictionary, _done: Callable, _taken: Array) -> void: planks.append(talk.view.panel._open)
	talk.picture_due.connect(picture)
	talk.tell("done", func() -> void: over.append(true))
	var air: ColorRect = talk._air
	_check(air.get_parent() == talk.view.get_parent() and air.get_index() < talk.view.get_index() and air.color.a <= 0.0, "The air lies under the talk and starts clear")
	air._process(air.EASE)
	_check(is_equal_approx(air.color.a, 0.9) and not AudioMix.quiet(), "and thickens")
	await _run_until(screen, func() -> bool: return is_instance_valid(talk._window))
	var window: Control = talk._window
	_same(planks, [false], "The plank is on its way down before any picture covers it")
	talk.picture_due.disconnect(picture)
	for _step in 100:
		if talk.shot.there(): break
		_camera(talk)
	window._process(0.1)
	_check(window.visible and not talk.view.panel._open and not talk._figure_rects(talk.view).any(func(rect: Rect2) -> bool: return rect.intersection(window._window).get_area() > 0.0), "The window is up, no plank under it and nobody behind it")
	window._process(9.0)
	_same([talk.run.line().id, window._shut], ["done.2", -1.0], "Once it was seen the talk goes on, and it stays up for who is in it")
	air._process(air.EASE)
	_check(is_equal_approx(air.color.a, 0.4) and AudioMix.quiet(), "The air changes with the line")
	await _run_until(screen, func() -> bool: return str(talk.run.line().get("id", "")) == "done.3")
	_check(window._shut >= 0.0 and talk._window == null, "Somebody here speaks, and it shuts")
	await _run_until(screen, func() -> bool: return talk.view == null)
	air._process(air.EASE)
	_check(over.size() == 1 and air.is_queued_for_deletion() and air.color.a <= 0.0 and not AudioMix.quiet(), "The talk over, the air clears and the music is back")
	await _close(screen)

## A talk with somebody far away: the whistle first, then the window, which stays up while those here answer.
func _calls() -> void:
	var screen: Node = await _open("calls", false)
	await _skip_talk(screen)
	var talk: RefCounted = screen.level_talk
	var level := StoryLayer.told({"scenes": [{"trigger": "done", "lines": [{"speaker": "orange", "text": "One."}, {"speaker": "elder", "place": "moment", "text": "Two."}, {"picture": "a"}, {"picture": "b"}, {"speaker": "blue", "text": "Three."}, {"speaker": "orange", "text": "Four."}]}]},
		{"pictures": {"done": [{"kind": "window", "look": "window_2"}]}, "calls": {"done": {"whistle": "blown", "looks": [{"look": "window_1"}, {"look": "call_1", "from": 1}], "to": 4}}})
	talk.cues.setup(TalkCues.of(level))
	talk._calls = level.calls
	var over: Array = []
	talk.tell("done", func() -> void: over.append(true))
	var whistle: CanvasLayer = talk.whistle()
	whistle.set_process(false)
	_check(whistle.playing() and talk._window == null and not talk.view.panel._open and talk.run.line().id == "done.0", "The whistle is out before a word is said")
	var beside: Dictionary = talk.shot._beside.duplicate()
	_check(not beside.is_empty(), "and the camera makes room for the window first")
	screen._pause()
	_check(not whistle.visible, "A pause holds it")
	talk.resume()
	whistle.set_process(false)
	_check(whistle.playing() and not talk.view.panel._open, "and it goes on after, with the talk still waiting")
	_tap(talk.view)
	var window: Control = talk._window
	_check(not whistle.playing() and whistle.out() and window != null and window.shows({"kind": "window", "look": "window_1"}) and talk.view.panel._open, "A tap brings what is called up and the first line")
	_same(talk.shot._beside, beside, "and the camera is where it was going")
	for _step in 100:
		if talk.shot.there(): break
		_camera(talk)
	window._process(1.0)
	_check(window.place().has_area() and talk._kept_clear().has(window.place()) and not talk._figure_rects(talk.view).any(func(rect: Rect2) -> bool: return rect.intersection(window.place()).get_area() > 0.0), "It is over nobody, and a bubble keeps off it")
	await _run_until(screen, func() -> bool: return str(talk.run.line().get("id", "")) == "done.1")
	_check(talk._window == window and window.shows({"kind": "window", "look": "call_1", "from": 1}) and window._shut < 0.0 and talk.view.panel._open, "The same window shows the next look, and nobody is gone close to")
	await _run_until(screen, func() -> bool: return str(talk.run.line().get("id", "")) == "done.2")
	_check(talk._window == window and window._look.look == "window_2" and not talk.view.panel._open, "A picture of the script is shown in it")
	window._process(9.0)
	_same([talk.run.line().id, talk._window == window, window._look.look], ["done.4", true, "call_1"], "Once that was seen the talk goes on past one nobody draws, and the window stays while somebody here speaks")
	await _run_until(screen, func() -> bool: return str(talk.run.line().get("id", "")) == "done.5")
	_check(window._shut >= 0.0 and talk._window == null and whistle.out(), "After its last line it shuts, and the whistle is still out")
	await _run_until(screen, func() -> bool: return talk.view == null)
	_check(over.size() == 1 and not whistle.out(), "The talk over, the whistle is put away")
	talk._calls = {"done": {"whistle": "hangs", "looks": [{"look": "window_1"}]}}
	talk.tell("done", func() -> void: over.append(true))
	talk.skip()
	await _run_until(screen, func() -> bool: return talk.view == null)
	_check(over.size() == 2 and not whistle.out() and not whistle.playing(), "Skipped as it sounds, nothing of it is left")
	talk._calls = {"done": {"whistle": "hangs", "looks": [{"look": "window_1", "from": 1}]}}
	talk.tell("done", func() -> void: over.append(true))
	_check(whistle.playing() and talk._window == null, "A whistle at a side toots at the first line also when its look comes later")
	await _run_until(screen, func() -> bool: return str(talk.run.line().get("id", "")) == "done.1")
	_check(talk._window != null and talk._window.shows({"kind": "window", "look": "window_1", "from": 1}), "and the window opens at that line")
	_check(talk._window.shows({"kind": "window", "look": "window_1", "at": "m4"}) and not talk._window.shows({"kind": "window", "look": "window_1", "tiny": true}), "The same drawing at another line is the same window, another size is not")
	talk.skip()
	await _run_until(screen, func() -> bool: return talk.view == null)
	await _close(screen)

## A Full Journey level put away in a talk checks its access again: the talk waits under that card and goes on to what follows it.
func _access_checked() -> void:
	var words := directory.path_join("words/")
	DirAccess.make_dir_recursive_absolute(words)
	var file := FileAccess.open(TalkScript.path(KEY), FileAccess.READ)
	var level: Dictionary = JSON.parse_string(file.get_as_text())
	level.erase("cast")
	level.erase("cues")
	var folder := TalkScript.folder
	TalkScript.folder = words
	var copy := FileAccess.open(TalkScript.path(PAID), FileAccess.WRITE)
	copy.store_string(JSON.stringify(level))
	copy.close()
	var store := AccessTests.Store.new()
	store._configuration = {"purchase_mode": "google_play", "entitlement_id": "full_journey_play"}
	var screen: Node = await _open("paid", true, store)
	var talk: RefCounted = screen.level_talk
	_check(talk.talking() and screen.mode == LevelTalk.MODE, "A Full Journey level opens with its talk (%s)" % screen.mode)
	_tap(talk.view)
	_tap(talk.view)
	# A film of the story may be playing inside the talk; it is seen out first.
	for _step in 600:
		if not screen.ending_flow.playing() and screen.mode == LevelTalk.MODE: break
		_camera(talk)
		var black: Control = screen.ending_flow._curtain
		if is_instance_valid(black) and black.is_processing(): black.advance(0.1)
		var film: Node = screen.ending_flow._player
		if is_instance_valid(film) and film.playing: film.advance(0.1)
		await process_frame
	var line := str(talk.run.line().id)
	await _put_away(screen, store)
	_same([screen.mode, talk.talking(), talk.view.visible], ["paused", true, false], "Back with access, the talk waits on the pause card")
	_check(screen.controls.modal_stack.find_children("*", "Button", true, false).any(func(each: Button) -> bool: return each.text == "Resume"), "which has Resume")
	talk.resume()
	_same([screen.mode, str(talk.run.line().id)], [LevelTalk.MODE, line], "Resume goes on from the same line")
	await _skip_talk(screen)
	_same([screen.mode, screen.running], ["play", true], "and the first turn follows")
	# A later talk: what was to come after it still does.
	var followed := [0]
	talk.closing(func() -> void: followed[0] += 1)
	await _put_away(screen, store)
	talk.resume()
	await _skip_talk(screen)
	_same(followed[0], 1, "A later talk is followed by what follows it")
	await _close(screen)
	TalkScript.folder = folder
	for filename: String in DirAccess.get_files_at(words): DirAccess.remove_absolute(words.path_join(filename))
	DirAccess.remove_absolute(words)

func _put_away(screen: Node, store: Node) -> void:
	var asked: int = store.requests.size()
	screen.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await process_frame
	screen.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await process_frame
	_check(store.requests.size() > asked and screen.mode == "access", "The access is checked again (%s)" % screen.mode)
	store.answer(store.requests[-1], true)
	await process_frame

## Off, a level is what it was.
func _quiet() -> void:
	var screen: Node = await _open("quiet")
	_check(screen.mode == "ready" and not screen.level_talk.cues.active() and screen.world.talkers.is_empty(), "With talks off the level opens on its card")
	await _close(screen)

## A closed level takes its talk with it, with talks off (every level has one) and with one still going.
func _lets_go() -> void:
	for on: bool in [false, true]:
		TalkScript.folder = "res://tests/fixtures/talk/" if on else TalkScript.FOLDER
		var screen: Node = await _open("let-go-%s" % on)
		_same(screen.level_talk.talking(), on, "Talks on: %s" % on)
		var kept: Array = [screen.level_talk, screen.level_talk.cues, screen.level_talk.run, screen.level_talk.notes, screen.level_talk.bubbles].map(func(each: RefCounted) -> WeakRef: return weakref(each))
		await _close(screen)
		await process_frame
		_same(kept.map(func(each: WeakRef) -> bool: return each.get_ref() == null), [true, true, true, true, true], "Nothing of the talk is left behind")
	TalkScript.folder = TalkScript.FOLDER

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
