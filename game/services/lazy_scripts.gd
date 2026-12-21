extends RefCounted
## The one loader: every script, scene or other resource the game loads by
## path once it runs goes through here, on any thread, and at most one load
## runs at a time.
##
## Why: in Godot 4.7.2 two threads that load overlapping scripts or scenes not
## loaded yet can wait on each other for good (one holds a script compile while
## it waits for a scene the other loads, which waits for that compile).
## startup-trace.ps1 -Threads stalled 2 of 2. Godot compiles one script at a
## time anyway, so one load at a time costs no parallel loading.
##
## How: one slot (the load in flight) says whose turn it is. fetch() loads on
## its own thread once the slot is free; queued loads (request) run one after
## another as the engine's threaded loads, from one pool task. A queued load
## can need the main thread (a scene's shapes and materials wait for the
## servers the main loop runs), so the main thread never just blocks on one:
## it waits through the engine's own load_threaded_get, which keeps those
## servers going. A load asked for inside a load (a script's static setup
## loading another) runs on that thread as part of it.
## test_shared_paths.gd (ai) keeps load() and the threaded loading calls out of
## every other game script; test_lazy_scripts.gd drives overlapping loads.
##
## - fetch(path): the resource now, loaded in turn when it is not loaded yet.
##   A resource that is loaded already comes back at once, with no wait.
## - request(path) queues a background load, started at once when the slot is
##   free; status(path) tells WAITING, LOADED or
##   FAILED; take(path) hands the result over (loading it now when it has not
##   started) and stops holding it; drop(path) says it is not wanted. Until
##   taken or dropped the loader holds what it loaded ahead, so a script loaded
##   ahead stays loaded.
## - arrive(path) (await it, main thread) requests and waits frame by frame,
##   so the frame keeps drawing while it loads.
## - Screens and pages that open only on a tap are loaded then, not preloaded
##   with the flow that shows them: a preload loads at boot, before Home, with
##   every script the screen brings (claude startup trace). A flow keeps the
##   path as a const, makes the screen with fetch(PATH).new() and asks is_a()
##   where it used `is`.
## - At exit (SessionRelease) the queue is cleared, the load in flight waited
##   for and the results let go: a load still compiling while the engine stops
##   fails.
const SCRIPT_PATH := "res://services/lazy_scripts.gd"
const SESSION_RELEASE := "res://presentation/kit/session_release.gd"

enum {NONE, WAITING, LOADED, FAILED}

## Guards everything below; never held while waiting for a load.
static var _lock := Mutex.new()
## The load in flight ("" for none) and the thread that started it (0 for a
## queued load).
static var _inflight := ""
static var _starter := 0
## Main thread joins of the load in flight not finished yet: its starter waits
## for them before it frees the slot, so a join never starts a second load.
static var _joiners := 0
## Counts the queued loads started, and the last one the main thread joined: it
## joins each once. Once its join returns the load is done and only the
## runner's bookkeeping is left, so joining again would only keep _joiners up
## and the slot taken (startup-trace: 800 to 1300 rejoins, 2 to 3 s, before Home).
static var _started := 0
static var _joined := -1
## Paths queued by request(), first first.
static var _queue: Array[String] = []
## What a queued load brought and nobody took yet, by path (null: it failed).
static var _done: Dictionary = {}
## Queued paths dropped or taken while in flight: their result is let go.
static var _unwanted: Dictionary = {}
## The pool task that runs the queue (-1: none left to wait for) and whether
## it still runs.
static var _runner := -1
static var _running := false
## Threads waiting in the engine for a load, by id (depth). The engine may run
## a load's work on a thread that waits for it: a load asked for there is part
## of that work, never a new turn.
static var _waiting_in_engine: Dictionary = {}

## Whether value is a live object whose script is the one at path, or extends
## it (what `value is Script` says), without loading that script.
static func is_a(value: Variant, path: String) -> bool:
	if not is_instance_valid(value) or not value is Object: return false
	var script: Variant = (value as Object).get_script()
	while script is Script:
		if (script as Script).resource_path == path: return true
		script = (script as Script).get_base_script()
	return false

## The resource at path, loaded in turn if it is not loaded yet; null for ""
## or a path that does not load.
static func fetch(path: String) -> Variant:
	if path.is_empty(): return null
	var held := _complete(path)
	if held != null: return held
	# Inside a load (a static setup), here or on a pool task of the queued load in flight: part of
	# that load's work. Any other pool task takes its turn like a thread.
	if _in_engine() or (WorkerThreadPool.get_caller_task_id() != -1 and _queued_in_flight()): return ResourceLoader.load(path)
	var id := OS.get_thread_caller_id()
	while true:
		_lock.lock()
		# The slot is free, or this thread holds it already (a load inside its own load).
		if _inflight.is_empty() or _starter == id:
			var own := _inflight.is_empty()
			if own:
				_inflight = path
				_starter = id
			_lock.unlock()
			var result := ResourceLoader.load(path)
			if own: _end_own()
			return result
		_lock.unlock()
		_wait_turn()
		held = _complete(path)
		if held != null: return held
	return null

## One step of waiting for the load in flight, outside the lock: the main
## thread joins a queued load through the engine, so what it needs keeps
## running; otherwise this thread waits a moment (a load another thread runs
## itself is a script's, which needs nothing of the main thread).
static func _wait_turn() -> void:
	_lock.lock()
	var other := _inflight
	if not other.is_empty() and _starter == 0 and _on_main() and _joined != _started:
		_joined = _started
		_joiners += 1
		_lock.unlock()
		ResourceLoader.load_threaded_request(other, "", false)
		_engine_get(other)
		_lock.lock()
		_joiners -= 1
		_lock.unlock()
		return
	_lock.unlock()
	if not other.is_empty(): OS.delay_usec(100 if _on_main() else 300)

## Whether the resource at path is loaded and complete.
static func loaded(path: String) -> bool:
	return _complete(path) != null

## Queues path for a background load, unless it is queued or held already;
## the queue's pool task starts at once when none runs.
static func request(path: String) -> void:
	if path.is_empty(): return
	var run := Callable(fetch(SCRIPT_PATH), "_run_queue")
	_lock.lock()
	_unwanted.erase(path)
	if not _done.has(path) and not _queue.has(path) and _inflight != path: _queue.append(path)
	var start := not _running and not _queue.is_empty()
	if start: _running = true
	_lock.unlock()
	if not start: return
	# Before the task holds the slot: this fetch would wait for its load.
	_release_at_exit()
	_lock.lock()
	# A runner that ended has only its return left, so this wait is short.
	if _runner != -1: WorkerThreadPool.wait_for_task_completion(_runner)
	_runner = WorkerThreadPool.add_task(run, false, "Load ahead")
	_lock.unlock()

## WAITING while queued or loading, LOADED or FAILED once loaded ahead (until
## taken), else NONE.
static func status(path: String) -> int:
	_lock.lock()
	var result := NONE
	if _queue.has(path) or (_inflight == path and _starter == 0): result = WAITING
	elif _done.has(path): result = LOADED if _done[path] != null else FAILED
	_lock.unlock()
	return result

## The requested resource at path (loaded now when it has not started); the
## loader stops holding it.
static func take(path: String) -> Variant:
	while true:
		_lock.lock()
		if _done.has(path):
			var result: Variant = _done[path]
			_done.erase(path)
			_lock.unlock()
			return result
		_queue.erase(path)
		var loading := _inflight == path and _starter == 0
		_lock.unlock()
		if not loading: break
		_wait_turn()
		# Joined through the engine: it is loaded, so the queued result can go.
		var now := _complete(path)
		if now != null:
			drop(path)
			return now
	return fetch(path)

## Not wanted any more: leaves the queue, or its result is let go.
static func drop(path: String) -> void:
	_lock.lock()
	_queue.erase(path)
	_done.erase(path)
	if _inflight == path: _unwanted[path] = true
	_lock.unlock()

## Await on the main thread: requests path, lets frames draw while it loads,
## then takes it.
static func arrive(path: String) -> Variant:
	request(path)
	var tree := Engine.get_main_loop() as SceneTree
	while tree != null and status(path) == WAITING: await tree.process_frame
	return take(path)

## True while a queued load waits or runs.
static func busy() -> bool:
	_lock.lock()
	var result := _running or not _queue.is_empty()
	_lock.unlock()
	return result

## Clears the queue, waits for a queued load in flight and lets every result
## go (SessionRelease at exit; tests). Main thread.
static func release() -> void:
	_lock.lock()
	_queue.clear()
	var runner := _runner
	_runner = -1
	_lock.unlock()
	# Joins the load in flight through the engine first, so one that needs the
	# main thread ends; then the task has only its bookkeeping left.
	_wait_turn()
	if runner != -1: WorkerThreadPool.wait_for_task_completion(runner)
	_lock.lock()
	_done.clear()
	_unwanted.clear()
	_lock.unlock()

## The queue's pool task: each queued path in turn, as the load in flight.
static func _run_queue() -> void:
	while true:
		_lock.lock()
		if _queue.is_empty():
			_running = false
			_lock.unlock()
			return
		if not _inflight.is_empty():
			# Another thread's own load holds the slot: wait for it.
			_lock.unlock()
			OS.delay_usec(300)
			continue
		var path: String = _queue.pop_front()
		_inflight = path
		_starter = 0
		_started += 1
		_lock.unlock()
		var result: Variant = null
		if ResourceLoader.load_threaded_request(path, "", false) == OK: result = _engine_get(path)
		_lock.lock()
		if not _unwanted.has(path): _done[path] = result
		_unwanted.erase(path)
		_lock.unlock()
		_end_own()

## Frees the slot this thread's own load held, once main thread joins are done.
static func _end_own() -> void:
	_lock.lock()
	while _joiners > 0:
		_lock.unlock()
		OS.delay_usec(100)
		_lock.lock()
	_inflight = ""
	_starter = 0
	_lock.unlock()

## The resource at path when it is loaded and complete, else null. A script
## still being set up is not complete.
static func _complete(path: String) -> Resource:
	var held := ResourceLoader.get_cached_ref(path)
	if held is Script and not (held as Script).can_instantiate(): return null
	return held

## load_threaded_get, marking this thread as waiting in the engine meanwhile.
static func _engine_get(path: String) -> Variant:
	var id := OS.get_thread_caller_id()
	_lock.lock()
	_waiting_in_engine[id] = int(_waiting_in_engine.get(id, 0)) + 1
	_lock.unlock()
	var result: Variant = ResourceLoader.load_threaded_get(path)
	_lock.lock()
	_waiting_in_engine[id] = int(_waiting_in_engine[id]) - 1
	if int(_waiting_in_engine[id]) <= 0: _waiting_in_engine.erase(id)
	_lock.unlock()
	return result

## Whether this thread waits in the engine for a load (so it runs that load's work now).
static func _in_engine() -> bool:
	_lock.lock()
	var result := _waiting_in_engine.has(OS.get_thread_caller_id())
	_lock.unlock()
	return result

## Whether a queued load (the engine's, on pool tasks) holds the slot.
static func _queued_in_flight() -> bool:
	_lock.lock()
	var result := not _inflight.is_empty() and _starter == 0
	_lock.unlock()
	return result

static func _on_main() -> bool:
	return OS.get_thread_caller_id() == OS.get_main_thread_id()

static func _release_at_exit() -> void:
	if Engine.get_main_loop() == null: return
	var session_release: Variant = fetch(SESSION_RELEASE)
	if session_release != null: session_release.on_exit(Callable(fetch(SCRIPT_PATH), "release"))
