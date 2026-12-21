extends SceneTree
## Home's keepsake builders load on a worker from Main's start
## (presentation/home_keepsake_layer.gd prefetch_builders): headless runs skip
## it unless asked, the worker loads every builder a chapter names, the layer's
## first configure() joins it before it loads any builder itself, and a second
## join finds nothing left to wait for. The worker must only ever load the
## builders themselves: every script a builder preloads or extends is loaded
## once main.gd is, or listed in the layer's PREFETCH_FIRST.
const Main = preload("res://main.gd")
const Layer = preload("res://presentation/home_keepsake_layer.gd")
const Index = preload("res://content/chapters/index.gd")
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

func _builder_paths() -> Array[String]:
	var paths: Array[String] = []
	for key: String in Index.keys():
		var path := str(Index.data(key).home_keepsake.get("builder", ""))
		if not path.is_empty() and not paths.has(path): paths.append(path)
	return paths

func _run() -> void:
	var paths := _builder_paths()
	_check(paths.size() >= 10, "every chapter's keepsake names a builder: %d" % paths.size())
	for path: String in paths: _check(not ResourceLoader.has_cached(path), "nothing has loaded %s before the prefetch" % path)
	# What the worker would load besides the builders: nothing main.gd and PREFETCH_FIRST leave out.
	var preload_re := RegEx.create_from_string("(?m)(?:preload\\(\\s*|^extends\\s+)\"(res://[^\"]+)\"")
	for path: String in paths:
		for found: RegExMatch in preload_re.search_all(FileAccess.get_file_as_string(path)):
			var dep := found.get_string(1)
			_check(paths.has(dep) or dep in Layer.PREFETCH_FIRST or ResourceLoader.has_cached(dep),
				"%s preloads %s, which main.gd does not load: add it to PREFETCH_FIRST" % [path, dep])
	# A headless run (tests, tools) starts no worker unless it asks.
	Layer.prefetch_builders()
	_check(not Layer.finish_prefetch(), "headless: no worker by default")
	for path: String in paths: _check(not ResourceLoader.has_cached(path), "headless: %s still not loaded" % path)
	# Asked: the worker loads every builder, and the first configure() joins it.
	Layer.prefetch_builders(true)
	var world := World.new()
	root.add_child(world)
	world.load_level(HomeLayout.LEVEL)
	world.set_process(false)
	var layer := Layer.new()
	world.terrain.add_child(layer)
	layer.configure(world, [], {}, false)
	_check(not Layer.finish_prefetch(), "configure() joined the worker")
	for path: String in Layer.PREFETCH_FIRST: _check(ResourceLoader.has_cached(path), "loaded before the worker: %s" % path)
	for path: String in paths: _check(ResourceLoader.has_cached(path), "the worker loaded %s" % path)
	_check(layer.keepsake_ids().size() > 0, "the layer built its keepsakes from the loaded builders")
	# Everything is loaded now: a later call starts nothing.
	Layer.prefetch_builders(true)
	_check(not Layer.finish_prefetch(), "nothing left to load: no worker")
	world.queue_free()
	await process_frame
	print("keepsake_prefetch: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
