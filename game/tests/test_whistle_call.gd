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
	scene.free()
	stage.free()
	Models.release_cached()
	SessionRelease.release_all()
	print("RESULT %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
