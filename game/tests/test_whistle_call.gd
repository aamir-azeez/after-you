extends SceneTree
## The whistle that calls Elder Cane (presentation/whistle/whistle_call.gd): one call ends in ready_to_talk and
## leaves the pip as it found it, a second call is the short version, a skip ends it, and Reduce motion keeps the
## pip still. Time is stepped by hand.
const Call = preload("res://presentation/whistle/whistle_call.gd")
const Spirit = preload("res://presentation/spirit_visual.gd")
const Models = preload("res://presentation/kit/models.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")

var checks := 0
var failures := 0
var ready_count := 0
var coming_count := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)

func _until_ready(scene: CanvasLayer) -> float:
	var spent := 0.0
	while scene.playing() and spent < 10.0:
		scene.advance(0.05)
		spent += 0.05
	return spent

func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var pip := Spirit.new()
	stage.add_child(pip)
	pip.facing.rotation.y = 1.0
	var rest: Vector3 = pip.upper_body.scale
	var parts: int = pip.upper_body.get_child_count()
	var scene := Call.new()
	root.add_child(scene)
	scene.set_process(false)
	scene.ready_to_talk.connect(func() -> void: ready_count += 1)
	scene.elder_coming.connect(func() -> void: coming_count += 1)

	scene.play(pip, false)
	scene.set_process(false)
	_check(scene.playing() and pip.upper_body.get_child_count() == parts + 1, "the whistle comes out on the pip")
	var full := _until_ready(scene)
	_check(full > 2.0 and full < 3.1, "the first call takes 2 to 3 seconds (%.2f)" % full)
	_check(ready_count == 1 and coming_count == 1, "it says once that he is coming and once that he is ready")
	_check(pip.upper_body.get_child_count() == parts and pip.upper_body.scale.is_equal_approx(rest) and is_equal_approx(pip.facing.rotation.y, 1.0), "the pip is as it was")

	scene.play(pip, false)
	scene.set_process(false)
	var again := _until_ready(scene)
	_check(again < 1.0 and ready_count == 2, "a repeat takes under a second (%.2f)" % again)

	scene.uses = 0
	scene.play(pip, false)
	scene.set_process(false)
	scene.advance(0.4)
	scene.hold(true)
	_check(not scene.visible and scene.playing(), "a pause holds him where he is, unseen")
	scene.hold(false)
	scene.set_process(false)
	scene.skip()
	scene.skip()
	_check(not scene.playing() and ready_count == 3 and coming_count == 3, "a tap skips to the end, once")
	_check(pip.upper_body.get_child_count() == parts and pip.upper_body.scale.is_equal_approx(rest), "a skip puts the pip back")

	scene.uses = 0
	scene.play(pip, true)
	scene.set_process(false)
	scene.advance(0.2)
	_check(pip.upper_body.get_child_count() == parts + 1 and pip.upper_body.scale.is_equal_approx(rest) and is_equal_approx(pip.facing.rotation.y, 1.0), "Reduce motion shows the whistle and keeps the pip still")
	var still := _until_ready(scene)
	_check(still < 0.6 and ready_count == 4, "Reduce motion: Elder is there at once")

	scene.play(pip, false)
	scene.close()
	_check(not scene.playing() and pip.upper_body.get_child_count() == parts, "closing mid way puts the pip back")
	_in_a_talk(scene, pip, parts)
	scene.free()
	stage.free()
	Models.release_cached()
	SessionRelease.release_all()
	print("RESULT %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

## In a talk the whistle stays out by the pip's side once it was blown, and nobody comes for it.
func _in_a_talk(scene: CanvasLayer, pip: Node3D, parts: int) -> void:
	var said: Array = []
	var there := [false]
	scene.tooted.connect(func() -> void: said.append("toot"))
	scene.answered.connect(func() -> void: said.append("answer"))
	scene.there = func() -> bool: return there[0]
	scene.uses = 0
	for way: String in ["blown", "hangs"]:
		for reduced: bool in [false, true]:
			said.clear()
			there[0] = false
			scene.call_out(pip, way, 1.2, reduced)
			scene.set_process(false)
			scene._process(5.0)
			_check(said.is_empty() and scene.playing() and not scene._whistle.visible, "%s: it waits for the camera" % way)
			there[0] = true
			scene._process(float(scene.cue.blow) + 0.01)
			_check(said == ["toot"], "%s: it sounds first" % way)
			_until_ready(scene)
			_check(said == ["toot", "answer"] and scene.out() and absf(scene.time - float(scene.cue.blow) - 1.2) < 0.06, "%s: then the talk begins, once what the call shows was seen (%.2f)" % [way, scene.time])
			_check(is_equal_approx(pip.facing.rotation.y, 1.0), "%s: the pip is as it was" % way)
			scene.advance(1.0)
			_check(scene.out() and ready_count == 4 and coming_count == 4, "%s: the whistle stays out, and nobody comes over" % way)
			scene.close()
			_check(not scene.out() and pip.upper_body.get_child_count() == parts, "%s: and is put away after the talk" % way)
	# One size and one way: nothing about it jumps between two frames, blown the long way and the short one.
	for uses: int in [0, 1]:
		scene.uses = uses
		scene.call_out(pip, "blown", 1.2, false)
		scene.set_process(false)
		var frame := 1.0 / 60.0
		var most := 0.0
		var least := INF
		var farthest := 0.0
		var size: float = scene._whistle.basis.get_scale().x
		var at: Vector3 = scene._whistle.position
		while scene.time < 3.0:
			scene.advance(frame)
			var now: float = scene._whistle.basis.get_scale().x
			# Up to "pull" it is still coming out from behind the pip, growing as it comes.
			if scene.time > float(scene.cue.pull) + frame: most = maxf(most, absf(now - size))
			farthest = maxf(farthest, scene._whistle.position.distance_to(at))
			if scene.time > float(scene.cue.pull): least = minf(least, now)
			size = now
			at = scene._whistle.position
		_check(most < scene.WHISTLE_SIZE * 0.1 and farthest < 0.16, "blown (%d before): no jump between two frames (%.3f of size, %.3f m)" % [uses, most, farthest])
		_check(least > scene.HANG_SIZE * 0.97, "blown (%d before): and it never shrinks away once it is out (%.3f)" % [uses, least])
		var notes: Array = scene.cue.notes
		_check(range(2, notes.size()).all(func(i: int) -> bool: return is_equal_approx(notes[i] - notes[i - 1], notes[1] - notes[0])) and notes[-1] < float(scene.cue.ready), "blown (%d before): its notes come in one even run while it is blown" % uses)
		scene.close()
	scene.call_out(pip, "blown", 1.2, false)
	scene.set_process(false)
	scene.advance(0.01)
	scene._across = -1.0
	scene.advance(0.4)
	_check(scene._whistle.basis.determinant() < 0.0 and scene._whistle.basis.x.x < 0.0, "By the edge of the screen it sticks out to the other side")
	scene.close()
	said.clear()
	scene.call_out(pip, "blown", 1.2, false)
	scene.set_process(false)
	scene.skip()
	_check(said == ["toot", "answer"], "A tap skips to the talk, and what it calls up is there")
	scene.call_out(pip, "off", 0.0, false)
	scene.set_process(false)
	scene.skip()
	scene.pop(2.0)
	scene.advance(1.5)
	_check(scene.out() and scene._whistle.visible, "One that is switched off is held up while that is said")
	_check(scene._whistle.position.y - 0.12 > scene.Look.HEAD_CENTER.y + scene.Look.HEAD_HALF.y, "over the head, so the face is seen")
	scene.pop()
	scene.advance(0.01)
	scene.advance(scene.POP_TIME)
	_check(not scene._whistle.visible and said.count("toot") == 1, "and is gone with a pop, without a toot")
	scene.close()
