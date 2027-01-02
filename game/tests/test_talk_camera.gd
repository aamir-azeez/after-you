extends SceneTree
## Whom everybody looks at in a talk (presentation/talk/talk_acts.gd talks_to(), talk_shot.gd), and the camera's one rule for a
## talk that goes on (talk_shot.gd _look_round()). Every clock here is moved by hand.
const TalkShot = preload("res://presentation/talk/talk_shot.gd")
const TalkActs = preload("res://presentation/talk/talk_acts.gd")
const TalkCamera = preload("res://presentation/talk/talk_camera.gd")
const TalkCues = preload("res://services/talk_cues.gd")
const TalkScript = preload("res://services/talk_script.gd")
const TalkRun = preload("res://services/talk_run.gd")
const LevelTalk = preload("res://presentation/level_talk.gd")
const VoiceBox = preload("res://presentation/kit/voice_box.gd")
const TalkAir = preload("res://presentation/talk/talk_air.gd")
const Stock = preload("res://presentation/talk/talk_stock.gd")
## Talked to face to face by both pips, who stand side by side.
const STANDS := {"p0": Vector3(-1.2, 0, 0.5), "p1": Vector3(0.3, 0, 0.6), "keeper": Vector3(1.3, 0, 0.2)}
const CALM := 9

var checks := 0
var failures := 0

class World extends Node3D:
	var actors := {}
	var actor_targets := {}
	var talkers := {}
	var quiet := 0
	func set_ending_quiet(on: bool, all := false) -> void: quiet += (1 if on else -1) * (1 if all else 100)

class Figure extends Node3D:
	var hides := false
	func hiding() -> bool: return hides
	var busy := false
	func acting() -> bool: return busy
	func height() -> float: return 1.0
	var wide := 0.0
	func arms() -> float: return wide

## What stands about: `pieces`, however they are asked for.
class Things extends Stock:
	var pieces: Array = []
	var asked := 0
	var pipe := PackedVector3Array()
	func runs(_spot: Vector3, _far: float) -> PackedVector3Array: return pipe
	func near(_room: AABB) -> Array:
		asked += 1
		return pieces

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1600, 720)
	_facing()
	_turned_round()
	_named()
	_looks()
	_moves()
	_rests()
	_stays()
	_first()
	_stands_before()
	_absent()
	_aside()
	_beside()
	_with_a_thing()
	_after_black()
	_big()
	_far()
	_points()
	_aimed_at()
	_big_aimed()
	_bar_and_pipe()
	_calm()
	_last_beat()
	_lit()
	print("TALK CAMERA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A speaker talks to the last other one who spoke, unless the line names somebody.
func _facing() -> void:
	var here := {"p0": Node3D.new(), "p1": Node3D.new(), "both": null, "keeper": Node3D.new(), "crab": Node3D.new()}
	here.both = here.p0
	var acts := TalkActs.new()
	acts.figure = func(id: String) -> Node3D: return here.get(id)
	var said: Array = []
	for line: Array in [["keeper"], ["crab"], ["keeper"], ["keeper", "both"], ["p0"], ["both"], ["p1"], ["keeper"], ["elder"], ["p1"], ["p0", "crab"], ["p0"]]:
		said.append(acts.talks_to(line[0], line[1] if line.size() > 1 else ""))
		acts.line([], line[0], {}, "", Callable(), line[1] if line.size() > 1 else "")
	_same(said, ["", "keeper", "crab", "both", "keeper", "keeper", "p0", "p1", "keeper", "keeper", "crab", "p1"], "Everybody talks to the last other one here who spoke, or whom the line names")
	acts.stop()
	_same(acts.talks_to("crab"), "", "A talk over, the next one starts afresh")
	for id: String in ["p0", "p1", "keeper", "crab"]: here[id].free()

## "to" on a line and on an answer goes all the way from the script to the talk.
func _named() -> void:
	var lines := TalkCues.pages(TalkScript.spoken(TalkScript.lines({"scenes": [{"trigger": "done", "lines": [{"speaker": "keeper", "text": ["a", "b"], "to": "both"}, {"choice": "orange", "options": [{"text": "x", "to": "crab"}, {"text": "y"}]}]}]}), {}, []))
	_same(lines.map(func(line: Dictionary) -> String: return line.get("to", "")), ["both", "both"], "Every page of a line is said to whom it names")
	_same(lines[-1].replies.map(func(reply: Dictionary) -> String: return reply.then[0].get("to", "")), ["crab", ""], "and so is an answer")

## Everybody looks at the speaker and that one at whoever it talks to; what a line is about gets every eye.
func _looks() -> void:
	var shot := _open()
	shot.speak("keeper", false, "p0")
	_same([shot._looks_at("keeper"), shot._looks_at("p0"), shot._looks_at("p1")], [STANDS.p0, STANDS.keeper, STANDS.keeper], "One speaks to another, and the rest look at it")
	shot.speak("keeper", false, "both")
	_same(shot._looks_at("keeper"), (STANDS.p0 + STANDS.p1) * 0.5, "to both, between them")
	shot.speak("both", false, "keeper")
	_same([shot._looks_at("p0"), shot._looks_at("p1"), shot._looks_at("keeper")], [STANDS.keeper, STANDS.keeper, (STANDS.p0 + STANDS.p1) * 0.5], "Both speak to a third")
	shot.speak("keeper", false)
	_same(shot._looks_at("keeper"), STANDS.p1, "With nobody named it is whoever stands nearest")
	var spot := Vector3(5, 0, 1)
	shot.speak("p0", false, "keeper", spot)
	_same([shot._looks_at("p0"), shot._looks_at("p1"), shot._looks_at("keeper")], [STANDS.keeper, spot, spot], "What is pointed at gets every eye but the speaker's own")
	shot.speak("p0", false, "", spot)
	_same(shot._looks_at("p0"), spot, "and that one's too when the line is about it")
	shot.speak("p1", false, "p0")
	_same(shot._looks_at("keeper"), STANDS.p1, "until the next line")
	# Who isn't here is heard out of a thing: that gets every eye, from whoever speaks to them too.
	var thing := Node3D.new()
	shot.world.add_child(thing)
	var voice := VoiceBox.new()
	shot.world.add_child(voice)
	voice.global_position = Vector3(3, 0, 2)
	voice.setup("elder", thing, Vector3.ZERO)
	shot.speak("elder", false)
	_same([shot._looks_at("p0"), shot._looks_at("p1")], [voice.global_position, voice.global_position], "What a voice comes out of is looked at")
	shot.speak("p0", false, "elder")
	_same([shot._looks_at("p0"), shot._looks_at("p1")], [voice.global_position, STANDS.p0], "and spoken into")
	_close(shot)

## After three lines or ten seconds the next change of speaker goes nearer once, with everybody whole, and the words do not wait.
func _moves() -> void:
	var shot := _open()
	var shared: Dictionary = shot._wide
	_same([shot.world.quiet, shot._view], [1, shared], "Every label is away, and everybody is in the picture")
	for id: String in ["keeper", "p0", "keeper"]:
		shot.speak(id, false, "p1", Vector3.INF, CALM)
		_wait(shot, 2.0)
	shot.speak("p0", false, "keeper", Vector3.INF, CALM)
	_same(shot._view, shared, "Three lines in six seconds are no reason yet: a view has its rest")
	_wait(shot, 2.5)
	shot.speak("p0", false, "keeper", Vector3.INF, CALM)
	_same(shot._view, shared, "Nobody else spoke, so nothing moves")
	var asked: int = shot.stock.asked
	shot.speak("keeper", false, "p0", Vector3.INF, CALM)
	var near: Dictionary = shot._view
	var share := float(near.tall) / float(shared.tall)
	_check(near != shared and share >= 0.79 and share <= 0.91, "The next one who speaks is seen from nearer: %.2f" % share)
	_check(absf(rad_to_deg(near.yaw - shared.yaw)) <= TalkShot.SWING + 0.01 and near.pitch == shared.pitch, "turned a little at most: %.1f degrees" % rad_to_deg(near.yaw - shared.yaw))
	_check(_all_whole(shot, near), "with everybody whole, over the panel and with room to jump")
	_same(shot.stock.asked - asked, 1, "What stands about is looked up once for it")
	_check(shot.there() and not shot._lens.arrived(), "The words go on as it glides")
	_wait(shot, TalkShot.CLOSE_IN + 0.1)
	_check(shot._lens.arrived() and _near(shot._lens.now, near), "for as long as every glide")
	shot.close(true, Callable())
	_close(shot)
	_same(shot_world_quiet, 0, "The labels are back after it")

## Where it went it stays for its rest, then goes back to everybody; a question, a picture or something big has it back at once.
func _rests() -> void:
	for back: String in ["change", "early", "question", "picture", "moment"]:
		var shot := _gone_near()
		var shared: Dictionary = shot._wide
		var near: Dictionary = shot._view
		match back:
			"change":
				for index in 5:
					shot.speak("p0" if index % 2 == 0 else "keeper", false, "p1", Vector3.INF, CALM)
					_wait(shot, 1.4)
				_same(shot._view, near, "It rests for its eight seconds, however many lines")
				_wait(shot, 2.0)
				shot.speak("p1", false, "keeper", Vector3.INF, CALM)
				_check(shot._view == shared and shot.there(), "Then it is back with everybody, and no word waits")
			"early":
				_wait(shot, TalkShot.REST + 1.0)
				shot.speak("p0", false, "keeper", Vector3.INF, 1)
				_same(shot._view, shared, "Rested, it is back a line before everybody is wanted")
			"question":
				shot.speak("p0", false, "keeper", Vector3.INF, 0)
				_check(shot._view == shared and not shot.there(), "For a question it is back at once, and the words wait for it")
			"picture":
				shot.share()
				_check(shot._view == shared and not shot.there(), "and for a picture")
			"moment":
				shot.speak("p0", true, "keeper", Vector3.INF, CALM)
				_wait(shot, 20.0)
				shot.speak("keeper", false, "p0", Vector3.INF, CALM)
				_same(shot._view, shared, "A big moment over, everybody is back in the picture")
		_close(shot)

## It stays where it is with too few lines to come, with a face hidden from every nearer view, and with Reduce motion.
func _stays() -> void:
	var shot := _gone_near(TalkShot.CALM - 1)
	_same(shot._view, shot._wide, "It does not go for a line or two")
	_close(shot)
	var wall := AABB(Vector3(-20, 0.2, 2.2), Vector3(40, 3, 0.1))
	shot = _gone_near(CALM, false, [[wall, Transform3D.IDENTITY, wall]])
	_same(shot._view, shot._wide, "Nor to where something stands before a face")
	_close(shot)
	# Before their feet, in every view but the shared one.
	shot = _open()
	shot.speak("keeper", false, "p0")
	var near: Dictionary = shot._nearer()
	shot._all.p1.hides = true
	_check(not near.is_empty() and shot._nearer().is_empty(), "nor while somebody hides, whose legs may show in the shared view alone")
	shot._all.p1.hides = false
	var eye := TalkCamera.stands(near)
	var at := eye.lerp(TalkShot._on(STANDS.p1, 1.0, near.yaw, [0.0, 0.08]), 0.8)
	var post := AABB(at - Vector3.ONE * 0.04, Vector3.ONE * 0.08)
	shot.stock.pieces = [[post, Transform3D.IDENTITY, post]]
	_check(shot._behind(shot._wide, ["p1"], shot.stock.pieces, TalkShot.BODY).is_empty() and shot._nearer() != near, "nor before a body")
	# One with its back in a wall stands before it.
	var behind := AABB(STANDS.p1 + Vector3(-2, 0, -0.5), Vector3(4, 3, 0.55))
	shot.stock.pieces = [[behind, Transform3D.IDENTITY, behind]]
	_same(shot.covered(), [], "A wall somebody leans on hides nobody")
	# Somebody who only listens counts too, as long as it is in the picture.
	shot._round = ["p0", "keeper"]
	var post_by := AABB(TalkShot._on(STANDS.p1, 1.0, shot._wide.yaw, [0.0, 0.64]).lerp(TalkCamera.stands(shot._wide), 0.1) - Vector3.ONE * 0.05, Vector3.ONE * 0.1)
	shot.stock.pieces = [[post_by, Transform3D.IDENTITY, post_by]]
	_same(shot.covered(), ["p1"], "A post before the face of one who stands by is before a face")
	_close(shot)

## The view a talk starts with goes round a post before a face, and what no turn gets round is stepped out from behind.
func _first() -> void:
	var plain := _open()
	var eye := TalkCamera.stands(plain._wide)
	var at := TalkShot._on(STANDS.p1, 1.0, plain._wide.yaw, [0.0, 0.64])
	var post := AABB(eye.lerp(at, 0.8) - Vector3(0.05, 3, 0.05), Vector3(0.1, 6, 0.1))
	var shot := _open(false, [[post, Transform3D.IDENTITY, post]], 0.0, PackedVector3Array(), func(_id: String, _to: Vector3) -> bool: return true)
	_check(shot._wide.yaw != plain._wide.yaw and shot.covered().is_empty() and shot._homes.is_empty(), "The first view goes round a post")
	_check(shot.stock.asked <= 3, "with what stands about looked up three times at most, however many views it tries (%d)" % shot.stock.asked)
	_close(shot)
	shot = _open(false, [[post, Transform3D.IDENTITY, post]], 0.0, PackedVector3Array(), Callable(), "p1")
	_check(shot._wide.yaw == plain._wide.yaw and shot.covered().is_empty(), "but not round what somebody hides behind on purpose")
	_check(not shot._stands().has("p1"), "nor does it count as in anybody's way there")
	shot._all.p1.hides = false
	_same(shot.covered(), ["p1"], "and once it has come out, a post before its face is one again")
	_close(shot)
	# On three sides of it, as high as its face: no view gets past.
	var screens: Array = [AABB(Vector3(-0.5, 0, 0.45), Vector3(1.0, 1.0, 0.05)), AABB(Vector3(-0.5, 0, -0.5), Vector3(0.05, 1.0, 1.0)), AABB(Vector3(0.45, 0, -0.5), Vector3(0.05, 1.0, 1.0))].map(func(box: AABB) -> Array:
		var stands := AABB(box.position + STANDS.p1, box.size)
		return [stands, Transform3D.IDENTITY, stands])
	shot = _open(false, screens, 0.0, PackedVector3Array(), func(_id: String, _to: Vector3) -> bool: return true)
	# This world walks nobody.
	shot.world.actors.p1.position = shot.world.actor_targets.p1
	_check(shot.covered().is_empty() and shot._homes.keys() == ["p1"], "and one hidden from every side steps out")
	_close(shot)
	_close(plain)
	shot = _gone_near(CALM, true)
	_same(shot._view, shot._wide, "Nor with Reduce motion")
	_close(shot)

## What hides a face: something solid between it and the camera, and one it stands inside of only where that is really drawn.
func _stands_before() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.8
	ring.outer_radius = 1.0
	var pane := BoxMesh.new()
	pane.size = Vector3(4, 4, 0.1)
	for each: Array in [[ring, BaseMaterial3D.TRANSPARENCY_DISABLED, Vector3.ZERO], [pane, BaseMaterial3D.TRANSPARENCY_ALPHA, Vector3(0, 0, 2)]]:
		var thing := MeshInstance3D.new()
		thing.mesh = each[0]
		thing.material_override = StandardMaterial3D.new()
		thing.material_override.transparency = each[1]
		world.add_child(thing)
		thing.position = each[2]
	var stock := Stock.new()
	# A character on its way out leaves nothing of itself where it stood.
	var gone := Stock.Talker.new()
	world.add_child(gone)
	gone.add_child(world.get_child(0).duplicate())
	stock.look_about(world, "one", [])
	gone.free()
	var pieces: Array = stock.near(AABB(Vector3.ONE * -9.0, Vector3.ONE * 18.0))
	_same([pieces.size(), Stock.between(pieces, Vector3(0, 3, 5), Vector3.ZERO), Stock.between(pieces, Vector3(0, 0, 5), Vector3.ZERO)], [1, false, true], "One in a ring is hidden by the ring alone, not by what is empty in it nor by a pane of glass")
	_same([Vector3(0, -0.3, 0), Vector3(0.9, -0.3, 0), Vector3(0.6, -0.3, 0), Vector3(0, -0.3, 2), Vector3(0.9, 0, 0)].map(stock.clear), [true, false, false, true, true], "A pip has room in the ring and in the pane, none in its rim, and stands on what is low")
	world.free()

## Somebody who is not here has no face to go to: the one who listens has.
func _absent() -> void:
	var shot := _open()
	shot.speak("p1", false, "p0", Vector3.INF, CALM)
	_wait(shot, TalkShot.HELD)
	shot.speak("elder", false, "p0", Vector3.INF, CALM)
	_same(shot._view, shot._wide, "A voice from elsewhere moves nothing: there is nobody to go to")
	shot.speak("keeper", false, "p0", Vector3.INF, CALM, true)
	_same(shot._view, shot._wide, "nor does somebody who only looks")
	shot.speak("p0", false, "keeper", Vector3.INF, CALM)
	_check(shot._view != shot._wide, "The next one who says something does")
	_close(shot)

## Whoever is gone near to comes nearer to the middle, or is no farther to the side than it may be.
func _aside() -> void:
	for id: String in STANDS:
		var shot := _open()
		shot.speak("p1" if id == "p0" else "p0", false, id, Vector3.INF, CALM)
		_wait(shot, TalkShot.HELD)
		shot.speak(id, false, "", Vector3.INF, CALM)
		var was: float = shot._off_middle(shot._wide, id)
		var now: float = shot._off_middle(shot._view, id)
		_check(now <= maxf(was, TalkShot.ASIDE), "%s is not pushed to the side: %.2f, from %.2f" % [id, now, was])
		_close(shot)

## Everybody moves over for a window, whole and off its place, until it shuts.
func _beside() -> void:
	for part: float in [0.64, 0.82]:
		var shot := _open()
		shot.speak("p0", false, "", Vector3.INF, CALM)
		shot.clear_side(part)
		var free := 2.0
		for id: String in STANDS: free = minf(free, 1.0 + TalkShot._on_screen(shot._view, STANDS[id], 1.0, shot._aspect()).position.x)
		_check(shot._view != shot._wide and free >= 2.0 * part / shot._aspect() - 0.01 and _all_whole(shot, shot._view), "The left is free for a window: %.2f" % free)
		shot.speak("nobody", false, "", Vector3.INF, CALM)
		_same(shot._view, shot._beside, "It stays so while the window is up")
		shot.clear_side(0.0)
		shot.speak("p1", false, "", Vector3.INF, CALM)
		_same(shot._view, shot._wide, "and is the shared view again after")
		_close(shot)

## What a call is about is in the picture with everybody while its window is up, clear of the window and the panel; one too big for that changes nothing.
func _with_a_thing() -> void:
	var box := AABB(Vector3(1.0, -1.5, 2.5), Vector3(1.6, 1.4, 1.2))
	for thing: AABB in [box, AABB(Vector3(-60, 0, 0), Vector3(120, 1, 1))]:
		var shot := _open()
		shot.speak("p0", false, "", Vector3.INF, CALM)
		shot.clear_side(0.5)
		var without: Dictionary = shot._view
		shot.clear_side(0.5, [], [thing])
		if thing != box:
			_same(shot._view, without, "A thing that fits in no view is left out")
			_close(shot)
			continue
		var seen := range(8).map(func(index: int) -> Rect2: return TalkShot._on_screen(shot._view, thing.get_endpoint(index), 0.0, shot._aspect(), 0.0))
		_check(seen.all(func(at: Rect2) -> bool: return Rect2(-1.0 + 2.0 * 0.5 / shot._aspect(), -1.0 + 2.0 * TalkShot.UNDER_PANEL, 2.0 - 2.0 * 0.5 / shot._aspect(), 2.0 - 2.0 * TalkShot.UNDER_PANEL).has_point(at.position)), "All of it is beside the window and over the panel: %s" % [seen])
		_check(_all_whole(shot, shot._view) and STANDS.keys().all(func(id: String) -> bool: return TalkShot._on_screen(shot._view, STANDS[id], 1.0, shot._aspect()).position.x >= -1.0 + 2.0 * 0.5 / shot._aspect() - 0.01), "and so is everybody")
		_close(shot)

## A line marked as a big moment has the camera go in on whoever says it, to one side of the screen; unmarked it does not.
func _big() -> void:
	for id: String in STANDS:
		var shot := _open()
		_same([shot.speak(id, false, "", Vector3.INF, CALM), shot._view], [0.0, shot._wide], "%s says it like any other line" % id)
		var side := shot.speak(id, true, "", Vector3.INF, CALM)
		var seen := TalkShot._on_screen(shot._view, STANDS[id], 1.0, shot._aspect())
		_check(side != 0.0 and float(shot._view.tall) < float(shot._wide.tall) * 0.7 and signf(seen.get_center().x) == -side, "%s's big moment: %.2f m high, from %.2f, at %.2f with the words on the other side" % [id, shot._view.tall, shot._wide.tall, seen.get_center().x])
		_check(not shot.there(), "Its words wait for the camera")
		_wait(shot, TalkShot.CLOSE_IN + 0.1)
		_check(shot.there(), "until it is there")
		_close(shot)
	# One whose arms go far out is whole too, claws and all.
	var shot := _open()
	shot._figures.p0.wide = 1.3
	shot.speak("p0", true, "", Vector3.INF, CALM)
	var seen := TalkShot._on_screen(shot._view, STANDS.p0, 1.0, shot._aspect(), 1.3)
	_check(seen.position.x > -1.01 and seen.end.x < 1.01, "Wide arms are in the picture: %s" % seen)
	_close(shot)
	# What both pips say together takes them both in, well past where the speaker alone would leave somebody out.
	shot = _open()
	shot._figures.p1.position = STANDS.p0 + Vector3(2.6, 0, 0)
	var both := shot.speak("both", true, "", Vector3.INF, CALM)
	_check(both != 0.0 and shot._has_both(shot._view, ["p0", "p1"], both), "Both pips' big moment, 2.6 m apart, each whole and lit")
	# One behind the other, as the level sees them: the view comes round so that neither hides the other.
	for apart: Vector3 in [Vector3(0.5, 0, -1.0), Vector3(-0.5, 0, -1.0), Vector3(0.9, 0, 0.9)]:
		shot._figures.p1.position = STANDS.p0 + apart
		var round := shot.speak("both", true, "", Vector3.INF, CALM)
		_check(round != 0.0 and shot._has_both(shot._view, ["p0", "p1"], round), "Both pips, %s apart: side by side in the picture" % apart)
	shot._figures.p1.position = STANDS.p0 + Vector3(TalkShot.TOGETHER + 1.0, 0, 0)
	_same(shot.speak("both", true, "", Vector3.INF, CALM), 0.0, "Farther than one view holds, the panel says it")
	_close(shot)

## Back from black a view has its whole rest before it may go, however long the one before was held.
func _after_black() -> void:
	var shot := _open()
	shot.speak("p0", false, "keeper", Vector3.INF, CALM)
	_wait(shot, TalkShot.HELD)
	shot.settle()
	for id: String in ["keeper", "p0", "keeper"]:
		shot.speak(id, false, "p1", Vector3.INF, CALM)
		_same(shot._view, shot._wide, "Still as the light comes back")
		_wait(shot, TalkShot.REST / 3.0 - 0.1)
	_wait(shot, 0.5)
	shot.speak("p0", false, "p1", Vector3.INF, CALM)
	_check(shot._view != shot._wide, "Then it goes on as ever")
	# A film leaves somebody lower in the picture than it was.
	shot.share()
	var was: Dictionary = shot._wide
	shot.settle()
	_same(shot._wide, was, "The view stays when nobody has moved")
	shot._figures.keeper.position += Vector3(0.4, 0, 2.0)
	shot.settle()
	_check(shot._view == shot._wide and shot._wide != was and not shot._holding(shot._wide, shot._wide.aim, [[shot._spot("keeper"), 1.0]], true).is_empty(), "and holds one a film has left elsewhere")
	_close(shot)

## Somebody close by is glided to; somebody a screen away is cut to, with nothing of the empty level between, and cut back from.
func _far() -> void:
	var shot := _open()
	var shared: Dictionary = shot._wide
	var across := Vector3(cos(shared.yaw), 0, -sin(shared.yaw))
	for way: Array in [[across * 1.5, false], [across * 30.0, true], [Vector3(0, 9, 0), true]]:
		shot.share()
		_wait(shot, 2.0)
		var there := shared.merged({"aim": shared.aim + way[0]}, true)
		shot._elsewhere = {"keeper": there}
		shot.speak("keeper", false, "p0", Vector3.INF, CALM)
		_same([shot._view, shot._lens.arrived()], [there, way[1]], "Whoever speaks from elsewhere is gone to, at once when far")
		_wait(shot, 2.0)
		shot.speak("p0", false, "keeper", Vector3.INF, CALM)
		_same([shot._view, shot._lens.arrived()], [shared, way[1]], "and the way back is the same")
	_close(shot)

## A line about something takes it into the picture with everybody whole, and leaves it be when that cannot be.
func _points() -> void:
	var shot := _open()
	var shared: Dictionary = shot._wide
	var spot := Vector3(-3.2, 0, -1.5)
	_check(not _whole_in(shot, shared, spot, TalkShot.SPOT_TALL), "(it is not in the shared view)")
	shot.speak("p0", false, "keeper", spot, CALM)
	_check(shot._view != shared and _whole_in(shot, shot._view, spot, TalkShot.SPOT_TALL) and _all_whole(shot, shot._view), "What a line points at is in the picture, and so is everybody")
	_check(not shot.there(), "The words wait until it is seen")
	_wait(shot, 2.0)
	shot.speak("keeper", false, "p0", Vector3.INF, CALM)
	_check(shot._view != shared, "It is no reason to turn back for the next line")
	shot.speak("keeper", false, "p0", Vector3(60, 0, 0), 0)
	_same(shot._view, shared, "Nobody is left out for something far off")
	_close(shot)

## How far (degrees) somebody turned to `to` for an aimed action misses it, and how far round from the camera that is.
func _aim(shot: TalkShot, id: String, to: String) -> Array:
	var from: Vector3 = shot._spot(id)
	var away: Vector3 = shot.aimed_at(from, shot._spot(to)) - from
	var straight: Vector3 = shot._spot(to) - from
	var eye: Vector3 = TalkCamera.stands(shot._view) - from
	return [rad_to_deg(absf(wrapf(atan2(away.x, away.z) - atan2(straight.x, straight.z), -PI, PI))), rad_to_deg(absf(wrapf(atan2(away.x, away.z) - atan2(eye.x, eye.z), -PI, PI)))]

func _aims_at(shot: TalkShot, id: String, to: String) -> void:
	shot.aim_at([{"id": id, "ids": [to], "each": [shot._spot(to)]}], {id: shot._all[id]})

## An action is aimed right at whom it is at, however far behind that one stands: the camera comes round, once, and back only as
## it may after any other view. A line with nothing aimed moves nothing.
func _aimed_at() -> void:
	# The keeper has them side by side with it: the shared view shows that already.
	var shot := _open()
	_aims_at(shot, "keeper", "p1")
	shot.speak("keeper", false, "p1", Vector3.INF, 0)
	_same(shot._view, shot._wide, "No move for what the shared view shows")
	_check(_aim(shot, "keeper", "p1")[0] <= 12.5, "It points at it from there: %s" % [_aim(shot, "keeper", "p1")])
	_close(shot)
	for back: Vector3 in [Vector3(0.2, 0, -1.6), Vector3(-0.8, 0, -1.4), Vector3(-0.3, 0, -1.7)]:
		shot = _open()
		shot._figures.keeper.position = STANDS.p1 + Vector3(0.9, 0, 1.0)
		shot._figures.p0.position = shot._figures.keeper.position + back
		shot.world.actor_targets.p0 = shot._figures.p0.position
		shot.settle()
		var shared: Dictionary = shot._wide
		shot.speak("keeper", false, "p0", Vector3.INF, 0)
		_same(shot._view, shared, "(nothing aimed: the shared view)")
		_check(rad_to_deg(absf(wrapf(atan2(back.x, back.z) - shared.yaw, -PI, PI))) > 87.0, "(it is behind it in the shared view)")
		_aims_at(shot, "keeper", "p0")
		shot.speak("keeper", false, "p0", Vector3.INF, 0)
		var aim := _aim(shot, "keeper", "p0")
		_check(shot._view != shared and aim[0] <= 12.5 and aim[1] <= 90.5, "Aimed behind it, %v: %.0f off its target, %.0f round from the camera" % [back, aim[0], aim[1]])
		_check(STANDS.keys().all(func(id: String) -> bool: return _whole_in(shot, shot._view, shot._spot(id), 1.0 + TalkShot.OVER_HEAD)), "with everybody in the picture")
		_check(not shot.there(), "Its words wait until the camera is there")
		var came: Dictionary = shot._view
		shot.speak("keeper", false, "p0", Vector3.INF, 0)
		_same(shot._view, came, "It stays for the next one aimed the same way")
		shot.aim_at([], {})
		_wait(shot, 1.0)
		shot.speak("p1", false, "keeper", Vector3.INF, CALM)
		_same(shot._view, came, "and is not back at once for a line with nothing aimed")
		shot.speak("p1", false, "keeper", Vector3.INF, 0)
		_same(shot._view, shared, "Everybody wanted, it is the shared view again")
		# A film has left them all elsewhere, and the line began behind its black.
		_aims_at(shot, "keeper", "p0")
		shot.speak("keeper", false, "p0", Vector3.INF, 0)
		for id: String in STANDS: shot._figures[id].position += Vector3(0.1, 0, 0.5)
		for id: String in shot.world.actor_targets: shot.world.actor_targets[id] = shot._figures[id].position
		shot.settle()
		_check(shot._view == shot._toward(Vector3.INF) and _aim(shot, "keeper", "p0")[0] <= 12.5, "and an aimed one is taken from where they stand now: %s" % [_aim(shot, "keeper", "p0")])
		_close(shot)
	# With Reduce motion the view stays, and whoever aims turns as far as shows its face.
	shot = _open(true)
	var before: Dictionary = shot._view
	shot._figures.p0.position = STANDS.keeper + Vector3(0.1, 0, -2)
	_aims_at(shot, "keeper", "p0")
	shot.speak("keeper", false, "p0", Vector3.INF, 0)
	_same(shot._view, before, "Reduce motion: no other view")
	_check(_aim(shot, "keeper", "p0")[1] <= 90.5, "and it turns no farther than its side")
	_close(shot)

## In a big moment whom it is aimed at is in the picture too, whole and lit.
func _big_aimed() -> void:
	for back: Vector3 in [Vector3(0.3, 0, -1.6), Vector3(-1.5, 0, -0.6), Vector3(-1.2, 0, 1.2), Vector3(1.6, 0, -0.9)]:
		var shot := _open()
		shot._figures.p0.position = STANDS.keeper + back
		shot._figures.p1.position = STANDS.keeper + Vector3(-3.4, 0, 1.4)
		var plain := shot.speak("keeper", true, "p0", Vector3.INF, 0)
		var close: Dictionary = shot._view
		_check(plain != 0.0, "(a big moment)")
		_aims_at(shot, "keeper", "p0")
		var side := shot.speak("keeper", true, "p0", Vector3.INF, 0)
		var aim := _aim(shot, "keeper", "p0")
		_check(side != 0.0 and aim[0] <= 12.5 and aim[1] <= 90.5, "A big moment aimed at %v: %.0f off its target, %.0f round from the camera" % [back, aim[0], aim[1]])
		_check(shot._has_both(shot._view, ["keeper", "p0"], side), "Both are whole and lit")
		shot.aim_at([], {})
		shot.speak("keeper", true, "p0", Vector3.INF, 0)
		_same(shot._view, close, "and with nothing aimed it is as close as ever")
		_close(shot)
	var far := _open()
	far._figures.p0.position = STANDS.keeper + Vector3(14.0, 0, -2.0)
	_aims_at(far, "keeper", "p0")
	_check(far.speak("keeper", true, "p0", Vector3.INF, 0) != 0.0, "(a big moment)")
	var lean := _aim(far, "keeper", "p0")
	_check(lean[1] <= 40.5, "Aimed out of the picture, it only leans that way: %.0f round from the camera" % lean[1])
	_close(far)

## How many lines a level's talk says there are before everybody is wanted.
func _calm() -> void:
	var talk := LevelTalk.new(null)
	for each: Array in [
		[[{"text": "a"}, {"text": "b"}, {"text": "c", "replies": [{}]}], 2, "a question"],
		[[{"text": "a"}, {"text": "", "picture": {}}], 1, "a picture"],
		[[{"text": "a", "window": {}}], 0, "a window over its own line"],
		[[{"text": "a"}, {"text": "b", "acts": [{"who": "", "do": "stamp_thump", "to": "", "at": 0}]}], 1, "something that shakes the view"],
		[[{"text": "a", "acts": [{"who": "crab", "do": "claw_snap", "to": "", "at": 0}]}], 0, "somebody else's"],
		[[{"text": "a", "acts": [{"who": "", "do": "nod", "to": "", "at": 0}]}, {"text": "b"}], 2, "no small gesture"],
	]:
		var lines: Array = each[0].map(func(line: Dictionary) -> Dictionary: return line.merged({"speaker": "keeper"}))
		talk.run._left = lines.slice(1)
		_same(talk._calm(lines[0]), each[1], "Everybody is wanted for %s" % each[2])

## The dark of a talk has a soft hole where the light is, wherever the camera looks from.
func _last_beat() -> void:
	for reduced: bool in [false, true]:
		var shot := _open(reduced)
		var over: Array = []
		var held: Dictionary = shot._view
		shot.speak("keeper", false, "p0", Vector3.INF, CALM)
		shot.stay(TalkShot.STAYS_OVER, func() -> void: over.append("gone"))
		_wait(shot, TalkShot.STAYS_OVER - 0.1)
		_same([over, shot.staying(), shot._view], [[], true, held], "After the last words the view stays (%s)" % reduced)
		_wait(shot, 0.2)
		_same([over, shot.staying()], [["gone"], false], "then the talk goes on to its end, once (%s)" % reduced)
		over.clear()
		shot._all.keeper.busy = true
		shot.stay(TalkShot.STAYS, func() -> void: over.append("gone"))
		_wait(shot, TalkShot.STAYS + 0.2)
		_same(over, [], "Whoever is in the middle of something finishes it")
		shot._all.keeper.busy = false
		_wait(shot, 0.05)
		_same(over, ["gone"], "and it is over as they do")
		over.clear()
		shot._all.keeper.busy = true
		shot.stay(TalkShot.STAYS, func() -> void: over.append("gone"))
		_wait(shot, TalkShot.STAYS + TalkShot.STAYS_FOR_ACT + 0.1)
		_same(over, ["gone"], "but nobody is waited for for ever")
		over.clear()
		shot.stay(TalkShot.STAYS_OVER, func() -> void: over.append("gone"))
		shot.end_stay()
		shot.end_stay()
		_same([over, shot.staying()], [["gone"], false], "A tap ends it at once, and only once")
		# From a view the level's own has nothing of it glides too, and only a skipped talk is back at once.
		for skipped: bool in [false, true]:
			var far := TalkCamera.of_ortho(shot._own)
			shot._lens.cut(far.merged({"aim": far.aim + Vector3(40, 0, 0), "tall": 2.0}, true))
			shot._view = {}
			shot.close(skipped, func() -> void: over.append("home"))
			_same(shot._lens.arrived(), reduced or skipped, "Far off, the way back is a glide (%s, skipped %s)" % [reduced, skipped])
			shot._leaving = -1.0
		_close(shot)

func _lit() -> void:
	var world := _world()
	var air := TalkAir.new()
	root.add_child(air)
	var lamp := Vector3(1.0, 1.0, 0.0)
	air.lights = func(thing: Variant) -> Array: return [[lamp, 0.5, 1.0]] if thing == "lamp" else [[Vector3.ZERO, 0.5, 0.6], [Vector3.RIGHT, 0.5, 0.6]]
	air.open([{"tint": "101820", "alpha": 0.5, "lit": ["lamp", "pips"]}, {"from": 2, "alpha": 0.0}, {"from": 3, "tint": "101820", "alpha": 0.5}], true)
	var look: ShaderMaterial = air.material
	var camera := root.get_camera_3d()
	var hole: Vector4 = look.get_shader_parameter("holes")[0]
	_check(look.get_shader_parameter("count") == 3 and Vector2(hole.x, hole.y).distance_to(camera.unproject_position(lamp)) < 1.0 and hole.w == 1.0, "One for each light, where it is on the screen")
	_check(is_equal_approx(hole.z, 0.5 * 720.0 / camera.size), "as wide as its light goes")
	air.line(2)
	air._process(TalkAir.EASE * 0.5)
	_check(air.color.a < 0.5 and look.get_shader_parameter("count") == 3, "The holes stay in a dark that goes")
	air.line(3)
	air.settle()
	_check(is_equal_approx(air.color.a, 0.5) and look.get_shader_parameter("count") == 0, "A dark with nothing lit in it has none, and is there at once when nobody sees it come")
	air.free()
	world.free()

# --- What it is all tried on ------------------------------------------------

var shot_world_quiet := 0

func _world() -> World:
	var world := World.new()
	root.add_child(world)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 9.0
	world.add_child(camera)
	camera.look_at_from_position(Vector3(0, 9, 12), Vector3.ZERO)
	camera.current = true
	return world

## A pip turned all the way round for an action stays so for as long as that lasts, on the same line too.
func _turned_round() -> void:
	var shot := _open()
	var pip: Figure = shot.world.actors.p0
	shot.speak("p0", false)
	pip.busy = true
	shot.looks.p0 = Vector3(-1.2, 0, -5)
	shot.turned_round.p0 = true
	_wait(shot, 0.1)
	_check(shot.turned_round.has("p0") and shot.looks.has("p0"), "Turned round while it acts")
	pip.busy = false
	_wait(shot, 0.1)
	_check(not shot.turned_round.has("p0") and not shot.looks.has("p0"), "and back as it is over")
	_close(shot)

func _open(reduced := false, pieces: Array = [], bar := 0.0, pipe := PackedVector3Array(), floor_at := Callable(), hider := "") -> TalkShot:
	var world := _world()
	var figures := {}
	for id: String in STANDS:
		figures[id] = Figure.new()
		world.add_child(figures[id])
		figures[id].position = STANDS[id]
		figures[id].hides = id == hider
		if id == "keeper": world.talkers[id] = figures[id]
		else:
			world.actors[id] = figures[id]
			world.actor_targets[id] = STANDS[id]
	var shot := TalkShot.new()
	shot.reduced = reduced
	shot.under_bar = bar
	shot.stock = Things.new()
	shot.stock.pipe = pipe
	shot.stock.pieces = pieces
	world.add_child(shot)
	shot.open(world, figures, true, {}, floor_at)
	_wait(shot, TalkShot.GLIDE + 0.1)
	return shot

## Behind the bar of a scene everybody stays whole too, and no pipe comes out of a face when the camera can look past it.
func _bar_and_pipe() -> void:
	var shot := _open()
	var plain: Dictionary = shot._wide
	_close(shot)
	shot = _open(false, [], 0.1)
	var tops: Array = STANDS.values().map(func(at: Vector3) -> float: return TalkShot._on_screen(shot._wide, at, 1.0 + TalkShot.OVER_HEAD, shot._aspect()).end.y)
	_check(tops.max() < 0.83, "The bar of a scene hides no head, jumping or not: %s" % [tops])
	var behind: Vector3 = STANDS.p0 + Vector3(0, TalkShot.FACE_AT, 0)
	behind += (behind - TalkCamera.stands(shot._wide)).normalized() * 4.0
	var pipe := PackedVector3Array()
	for step in 40: pipe.append(behind + Vector3.LEFT * step * 0.12)
	_same(shot._crossed(shot._wide, pipe), 1, "A pipe far behind ends at one face")
	_close(shot)
	shot = _open(false, [], 0.0, pipe)
	_check(shot._wide.yaw != plain.yaw and shot._crossed(shot._wide, pipe) == 0, "so the talk is seen from where it does not")
	_close(shot)

## Three lines and more than its rest later, somebody else speaks with `calm` lines to come.
func _gone_near(calm := CALM, reduced := false, pieces: Array = []) -> TalkShot:
	var shot := _open(reduced, pieces)
	shot.speak("p0", false, "keeper", Vector3.INF, CALM)
	_wait(shot, TalkShot.HELD)
	shot.speak("keeper", false, "p0", Vector3.INF, calm)
	if calm == CALM and not reduced and pieces.is_empty():
		_check(shot._view != shot._wide, "Ten seconds are a reason too")
		_wait(shot, TalkShot.CLOSE_IN)
	return shot

func _close(shot: TalkShot) -> void:
	var world: World = shot.world
	shot.drop()
	shot_world_quiet = world.quiet
	world.free()

func _wait(shot: TalkShot, seconds: float) -> void:
	for _step in roundi(seconds * 20.0):
		shot._process(0.05)
		if shot._lens != null: shot._lens._process(0.05)

func _all_whole(shot: TalkShot, view: Dictionary) -> bool:
	return STANDS.keys().all(func(id: String) -> bool: return _whole_in(shot, view, STANDS[id], 1.0 + TalkShot.OVER_HEAD))

func _whole_in(shot: TalkShot, view: Dictionary, at: Vector3, tall: float) -> bool:
	var shown := Rect2(-1.001, 2.0 * TalkShot.UNDER_PANEL - 1.001, 2.002, 2.002 - 2.0 * TalkShot.UNDER_PANEL)
	var feet := TalkShot._on_screen(view, at, 1.0, shot._aspect())
	return shown.encloses(feet) and shown.end.y >= TalkShot._on_screen(view, at, tall, shot._aspect()).end.y

func _near(one: Dictionary, other: Dictionary) -> bool:
	return (one.aim as Vector3).is_equal_approx(other.aim) and is_equal_approx(one.tall, other.tall) and is_equal_approx(one.yaw, other.yaw)

func _same(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s: %s, not %s" % [label, actual, expected])

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		print("FAIL: " + label)
