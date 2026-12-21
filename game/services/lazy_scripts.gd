extends RefCounted
## The one loader: every script, scene or other resource the game loads by
## path once it runs goes through here, on any thread, and background loads
## run on its one worker, one path at a time.
##
## Why: in Godot 4.7.2 two threads that load overlapping scripts or scenes not
## loaded yet can wait on each other for good (one holds a script compile while
## it waits for a scene the other loads, which waits for that compile).
## startup-trace.ps1 -Threads stalled 2 of 2. So every load the game starts
## holds one lock (fetch), and no two threads ever load at once. Godot compiles
## one script at a time anyway, so the lock costs no parallel loading.
## test_shared_paths.gd (ai) keeps load() and the threaded loading calls out of
## every other game script; test_lazy_scripts.gd drives overlapping loads.
##
## - fetch(path): the resource now, loaded on this thread under the lock when it
##   is not loaded yet. A resource that is loaded already comes back at once,
##   without the lock, so the main thread never waits on a background load for
##   something it has.
## - request(path) queues a background load; status(path) tells WAITING,
##   LOADED or FAILED; take(path) hands the result over (loading it here, under
##   the lock, when the worker has not got to it) and stops holding it;
##   drop(path) says it is not wanted. Until taken or dropped the loader holds
##   what its worker loaded, so a script loaded ahead stays loaded.
## - arrive(path) (await it, main thread) requests and waits frame by frame,
##   so the frame keeps drawing while the worker loads.
## - Screens and pages that open only on a tap are loaded then, not preloaded
##   with the flow that shows them: a preload loads at boot, before Home, with
##   every script the screen brings (claude startup trace). A flow keeps the
##   path as a const, makes the screen with fetch(PATH).new() and asks is_a()
##   where it used `is`.
## - At exit (SessionRelease) the queue is cleared, the worker joined and the
##   results let go: a load still compiling while the engine stops fails.
const SCRIPT_PATH := "res://services/lazy_scripts.gd"
const SESSION_RELEASE := "res://presentation/kit/session_release.gd"

enum {NONE, WAITING, LOADED, FAILED}

## Held for every load the game starts, on any thread. Recursive: a script
## whose static setup loads another loads it under the same hold.
static var _load_lock := Mutex.new()
## Guards the queue below; never held during a load.
static var _queue_lock := Mutex.new()
## Paths waiting for the worker, first first.
static var _queue: Array[String] = []
## The path the worker loads now, or "".
static var _loading := ""
## What the worker loaded and nobody took yet, by path (null: it failed).
static var _done: Dictionary = {}
## Paths taken or dropped while the worker loaded them: their result is let go.
static var _unwanted: Dictionary = {}
static var _worker: Thread
static var _running := false

## Whether value is a live object whose script is the one at path, or extends
## it (what `value is Script` says), without loading that script.
static func is_a(value: Variant, path: String) -> bool:
	if not is_instance_valid(value) or not value is Object: return false
	var script: Variant = (value as Object).get_script()
	while script is Script:
		if (script as Script).resource_path == path: return true
		script = (script as Script).get_base_script()
	return false

## The resource at path, loaded on this thread under the one lock if it is not
## loaded yet; null for "" or a path that does not load.
static func fetch(path: String) -> Variant:
	if path.is_empty(): return null
	var held := _complete(path)
	if held != null: return held
	_load_lock.lock()
	var result := ResourceLoader.load(path)
	_load_lock.unlock()
	return result

## Whether the resource at path is loaded and complete.
static func loaded(path: String) -> bool:
	return _complete(path) != null

## The resource at path when it is loaded and complete, else null. A script
## another thread is still compiling is not complete.
static func _complete(path: String) -> Resource:
	var held := ResourceLoader.get_cached_ref(path)
	if held is Script and not (held as Script).can_instantiate(): return null
	return held

## Queues path for the worker, unless it is queued or held already. Main thread.
static func request(path: String) -> void:
	if path.is_empty(): return
	_queue_lock.lock()
	_unwanted.erase(path)
	var start := false
	if not _done.has(path) and not _queue.has(path) and _loading != path:
		_queue.append(path)
		start = not _running
		if start: _running = true
	if start:
		# A worker that ended has only its return left: joining it is quick.
		if _worker != null: _worker.wait_to_finish()
		_worker = Thread.new()
		if _worker.start(Callable(fetch(SCRIPT_PATH), "_work")) != OK:
			# Nothing queued then: take() loads it here.
			_queue.erase(path)
			_worker = null
			_running = false
	_queue_lock.unlock()
	if start: _release_at_exit()

## WAITING while queued or loading, LOADED or FAILED once the worker has it
## (until taken), else NONE.
static func status(path: String) -> int:
	_queue_lock.lock()
	var result := NONE
	if _loading == path or _queue.has(path): result = WAITING
	elif _done.has(path): result = LOADED if _done[path] != null else FAILED
	_queue_lock.unlock()
	return result

## The requested resource at path, loaded here under the lock if the worker
## has not done it yet; the loader stops holding it.
static func take(path: String) -> Variant:
	_queue_lock.lock()
	if _done.has(path):
		var result: Variant = _done[path]
		_done.erase(path)
		_queue_lock.unlock()
		return result
	_queue.erase(path)
	if _loading == path: _unwanted[path] = true
	_queue_lock.unlock()
	# A load the worker runs now holds the lock: this waits for it and finds it loaded.
	return fetch(path)

## Not wanted any more: leaves the queue, or its result is let go.
static func drop(path: String) -> void:
	_queue_lock.lock()
	_queue.erase(path)
	_done.erase(path)
	if _loading == path: _unwanted[path] = true
	_queue_lock.unlock()

## Await on the main thread: requests path, lets frames draw while the worker
## loads it, then takes it.
static func arrive(path: String) -> Variant:
	request(path)
	var tree := Engine.get_main_loop() as SceneTree
	while tree != null and status(path) == WAITING: await tree.process_frame
	return take(path)

## True while the worker has something queued or loading.
static func busy() -> bool:
	_queue_lock.lock()
	var result := _running
	_queue_lock.unlock()
	return result

## Clears the queue, waits for the load the worker runs and lets every result
## go (SessionRelease at exit; tests).
static func release() -> void:
	_queue_lock.lock()
	_queue.clear()
	var worker := _worker
	_worker = null
	_queue_lock.unlock()
	if worker != null: worker.wait_to_finish()
	_queue_lock.lock()
	_done.clear()
	_unwanted.clear()
	_queue_lock.unlock()

## Runs on the worker: each queued path in turn, under the one lock.
static func _work() -> void:
	while true:
		_queue_lock.lock()
		if _queue.is_empty():
			_running = false
			_queue_lock.unlock()
			return
		var path: String = _queue.pop_front()
		_loading = path
		_queue_lock.unlock()
		var result: Variant = fetch(path)
		_queue_lock.lock()
		if not _unwanted.has(path): _done[path] = result
		_unwanted.erase(path)
		_loading = ""
		_queue_lock.unlock()

static func _release_at_exit() -> void:
	if Engine.get_main_loop() == null: return
	var session_release: Variant = fetch(SESSION_RELEASE)
	if session_release != null: session_release.on_exit(Callable(fetch(SCRIPT_PATH), "release"))
