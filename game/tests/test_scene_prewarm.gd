extends SceneTree
## services/scene_prewarm.gd loads, while Home is idle, the scene of a chapter
## whose screen script is not loaded yet, so the chapter's first open finds it
## loaded.
## - Never while not idle, while a finger rests on the screen, or while the
##   app is in the background.
## - One scene load a visit, the first of chapters() still cold: every chapter
##   screen shares one screen script, so the scene it loads leaves every other
##   chapter's scene warm and the next visit loads nothing.
## - An open of a held scene gets it.
## - Then the cold screens() (main.gd LAZY_SCREENS), held the same way.
## - Its held scenes and screens go with SessionRelease's release.
const ScenePrewarm = preload("res://services/scene_prewarm.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Reaper = preload("res://services/worker_reaper.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const FIRST := "first-steps@2"
const WELL := "the-wishing-well@2"
const SCREEN_SCRIPT := "res://cooperative_preview.gd"

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var first_scene := Registry.solo_scene(FIRST)
	var well_scene := Registry.solo_scene(WELL)
	var both: Array[String] = [FIRST, WELL]
	_check(not ResourceLoader.has_cached(SCREEN_SCRIPT), "The screen script is not loaded at the start")
	_check(ScenePrewarm.cold(first_scene) and ScenePrewarm.cold(well_scene), "Both scenes are cold")
	var home := Node.new()
	root.add_child(home)
	# Not idle, then idle with a finger resting: nothing loads.
	var idle := [false]
	var visit := _prewarm(func() -> bool: return idle[0], both)
	home.add_child(visit)
	var started := false
	for i in range(60):
		await process_frame
		started = started or visit.running()
	_check(not started and ScenePrewarm.held().is_empty(), "Nothing loads while Home is not idle")
	idle[0] = true
	_press(true)
	for i in range(60):
		await process_frame
		started = started or visit.running()
	_check(not started and ScenePrewarm.held().is_empty(), "Nothing loads while a finger rests on the screen")
	_press(false)
	visit.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	for i in range(60):
		await process_frame
		started = started or visit.running()
	_check(not started and ScenePrewarm.held().is_empty(), "Nothing loads while the app is in the background")
	visit.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	# One load this visit: the first chapter's scene, and nothing more.
	await _until(func() -> bool: return ScenePrewarm.held().has(first_scene))
	var after_first := false
	for i in range(120):
		await process_frame
		after_first = after_first or visit.running()
	_check(ScenePrewarm.held() == [first_scene] and not after_first, "One idle visit loads the most likely chapter's scene only (%s)" % [ScenePrewarm.held()])
	_check(ResourceLoader.has_cached(SCREEN_SCRIPT), "...which loads its screen script")
	_check(not ScenePrewarm.cold(first_scene) and not ScenePrewarm.cold(well_scene), "Its scene is warm now, and so is the other chapter's: they share the screen script")
	_check(ResourceLoader.load_threaded_request(first_scene) == OK, "An open of the held scene asks for it")
	var status := ResourceLoader.THREAD_LOAD_IN_PROGRESS
	var guard := 0
	while guard < 3000 and status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await process_frame
		guard += 1
		status = ResourceLoader.load_threaded_get_status(first_scene)
	var opened := ResourceLoader.load_threaded_get(first_scene) as PackedScene
	_check(opened != null and opened.can_instantiate(), "...and gets it (%d frames)" % guard)
	visit.queue_free()
	await process_frame
	guard = 0
	while guard < 600 and Reaper.pending_count() > 0:
		await process_frame
		guard += 1
	_check(Reaper.pending_count() == 0 and ScenePrewarm.held() == [first_scene], "No worker is left behind and the scene stays held (%d frames)" % guard)
	# Everything warm: a visit loads nothing.
	var home2 := Node.new()
	root.add_child(home2)
	var warm := _prewarm(func() -> bool: return true, both)
	home2.add_child(warm)
	var any := false
	for i in range(90):
		await process_frame
		any = any or warm.running()
	_check(not any and ScenePrewarm.held() == [first_scene], "With every scene warm a visit loads nothing")
	# A lazy screen (main.gd LAZY_SCREENS): loaded on the worker after the scenes, held, and told apart unloaded.
	var screen := "res://presentation/pollen_purchases_view.gd"
	_check(not ResourceLoader.has_cached(screen) and not LazyScripts.is_a(RefCounted.new(), screen) and not LazyScripts.is_a(null, screen), "The lazy screen is not loaded at the start, and is_a loads nothing")
	var with_screens := _prewarm(func() -> bool: return true, both)
	with_screens.screens = [screen, screen]
	home2.add_child(with_screens)
	await _until(func() -> bool: return ScenePrewarm.held_screens().has(screen) and not with_screens.running())
	_check(ScenePrewarm.held_screens() == [screen] and ResourceLoader.has_cached(screen) and ScenePrewarm.held() == [first_scene], "A visit with every scene warm loads the cold screen once (%s)" % [ScenePrewarm.held_screens()])
	_check(LazyScripts.is_a(load(screen).new(), screen) and not LazyScripts.is_a(load(screen).new(), SCREEN_SCRIPT), "is_a knows a lazy screen by its path")
	home2.queue_free()
	ScenePrewarm.release()
	_check(ScenePrewarm.held().is_empty() and ScenePrewarm.held_screens().is_empty(), "release() lets every held scene and screen go")
	opened = null
	await process_frame
	await process_frame
	print("SCENE PREWARM: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _prewarm(idle: Callable, keys: Array[String]) -> Node:
	var prewarm: Node = ScenePrewarm.new()
	prewarm.enabled = true
	prewarm.idle_seconds = 0.0
	prewarm.idle = idle
	prewarm.chapters = func() -> Array[String]: return keys
	return prewarm

func _until(done: Callable) -> void:
	var guard := 0
	while guard < 3000 and not done.call():
		await process_frame
		guard += 1

func _press(pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = Vector2(200, 400)
	touch.pressed = pressed
	root.push_input(touch)

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: " + message)
	return value
