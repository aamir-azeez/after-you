extends SceneTree
## Home's keepsake builders load on the one loader's worker from Main's start
## (presentation/home_keepsake_layer.gd prefetch_builders): headless runs skip
## it unless asked, the loader takes every builder a chapter names, and the
## layer's first configure() takes them (loading any the worker has not
## reached) and lets the loader hold none. The one loader keeps the worker's
## loads apart from the main thread's (test_lazy_scripts.gd).
const Main = preload("res://main.gd")
const Layer = preload("res://presentation/home_keepsake_layer.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const World = preload("res://presentation/island_world.gd")
const HomeLayout = preload("res://presentation/home_layout.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	var paths := Layer.builder_paths()
	_check(paths.size() >= 10, "every chapter's keepsake names a builder: %d" % paths.size())
	for path: String in paths: _check(not ResourceLoader.has_cached(path), "nothing has loaded %s before the prefetch" % path)
	# A headless run (tests, tools) asks for nothing unless it says so.
	Layer.prefetch_builders()
	_check(not LazyScripts.busy(), "headless: nothing asked of the loader by default")
	for path: String in paths: _check(LazyScripts.status(path) == LazyScripts.NONE and not ResourceLoader.has_cached(path), "headless: %s still not loaded" % path)
	# Asked: the loader takes every builder, and the first configure() takes them.
	Layer.prefetch_builders(true)
	_check(paths.all(func(path: String) -> bool: return LazyScripts.status(path) != LazyScripts.NONE), "every builder is asked of the loader")
	var world := World.new()
	root.add_child(world)
	world.load_level(HomeLayout.LEVEL)
	world.set_process(false)
	var layer := Layer.new()
	world.terrain.add_child(layer)
	layer.configure(world, [], {}, false)
	for path: String in paths: _check(ResourceLoader.has_cached(path), "%s is loaded by the first configure()" % path)
	_check(paths.all(func(path: String) -> bool: return LazyScripts.status(path) != LazyScripts.LOADED), "configure() leaves the loader holding no builder")
	_check(layer.keepsake_ids().size() > 0, "the layer built its keepsakes from the loaded builders")
	# Everything is loaded now: a later call asks for nothing.
	LazyScripts.release()
	Layer.prefetch_builders(true)
	_check(not LazyScripts.busy() and paths.all(func(path: String) -> bool: return LazyScripts.status(path) == LazyScripts.NONE), "nothing left to load: nothing asked")
	world.queue_free()
	await process_frame
	print("keepsake_prefetch: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
