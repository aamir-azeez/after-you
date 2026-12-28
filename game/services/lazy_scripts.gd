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
## How: one slot (the load in flight) says whose turn it is. fetch() on the
## main thread loads there once the slot is free; on any other thread it queues
## the load first and waits. Queued loads (request) run one after another as
## the engine's threaded loads, from one pool task that polls each. A load can
## need the main thread (a scene's shapes and materials, a script's setup, wait
## for the servers the main loop runs), so the main thread never just blocks on
## one: waiting for a queued load, it collects it through the engine's own
## load_threaded_get, which keeps those servers going, and hands it over.
## Exactly one thread requests and one collects each queued load: the engine
## keeps one user token per path, and a second request and get took the other
## waiter's result or left it hanging for good (4.7.2, test_chapter_loading_card).
## Only the main thread ever collects: on any other thread load_threaded_get
## waits for the main loop's next deferred calls when the load connected
## resources to each other (a scene's materials, 4.7.2 _load_complete_inner),
## and a main thread waiting here runs none, so both hung for good
## (test_lazy_scripts _connected). A load that ends with nobody collecting is
## handed over from the cache and its token collected later (_settle).
## A load asked for inside a load (a script's static setup loading another)
## runs on that thread as part of it.
##
## The engine's cache is no proof that a resource is loaded: the binary loader
## (every imported model, sound and font, every scene and resource of an
## exported game) puts a resource there before it sets its values
## (ResourceLoaderBinary::load, 4.7.2). So while another load runs, only what
## was made before it began counts as loaded (_whole); anything newer waits for
## that load like a cold path.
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
## - Waiting for a load on the main thread runs the engine's deferred calls
##   right there, inside whatever asked, even a _ready while the tree is busy
##   adding nodes: a deferred add_child then fails and its node is lost. So a
##   node joins the tree later only through add_later().
## - At exit (SessionRelease) the reaper's workers are let finish, the queue
##   is cleared, the load in flight waited for and the results let go: a load
##   still compiling while the engine stops fails.
const SCRIPT_PATH := "res://services/lazy_scripts.gd"
const SESSION_RELEASE := "res://presentation/kit/session_release.gd"
const REAPER := "res://services/worker_reaper.gd"

enum {NONE, WAITING, LOADED, FAILED}

## Guards everything below; never held while waiting for a load.
static var _lock := Mutex.new()
## The load in flight ("" for none) and the thread that started it (0 for a
## queued load).
static var _inflight := ""
static var _starter := 0
## Loads running now (the slot's, and any inside or beside it) and how old a
## resource is that was made just before the first of them began (_age).
static var _loads := 0
static var _mark := 0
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
## a load's work on the thread that waits for it: a load asked for there is
## part of that work, never a new turn.
static var _waiting_in_engine: Dictionary = {}
## How many loads the main thread is inside the engine for, and the adds that
## came due meanwhile (add_later). Main thread only.
static var _main_in_engine := 0
static var _adds: Array[Callable] = []
## The queued load in flight is requested (its engine token exists), who
## finishes it (0 nobody yet, 1 the runner, 2 the main thread) and what the main
## thread collected for the runner.
static var _requested := false
static var _collector := 0
static var _collected: Variant = null
static var _collected_ready := false
## Ended loads whose engine token the main thread has yet to collect, and how many.
static var _owed: Array[String] = []
static var _owing := 0

## Whether value is a live object whose script is the one at path, or extends
## it (what `value is Script` says), without loading that script.
static func is_a(value: Variant, path: String) -> bool:
	if not is_instance_valid(value) or not value is Object: return false
	var script: Variant = (value as Object).get_script()
	while script is Script:
		if (script as Script).resource_path == path: return true
		script = (script as Script).get_base_script()
	return false

## parent.add_child(child) once the current call is over, as add_child.call_deferred
## does, but never from inside a load the main thread is waiting for (see above):
## one that comes due then waits for the next frame. Main thread.
static func add_later(parent: Node, child: Node, internal: Node.InternalMode = Node.INTERNAL_MODE_DISABLED) -> void:
	Callable(fetch(SCRIPT_PATH), "_add").call_deferred(parent, child, internal)

## Untyped: either node may be freed by the time it comes due.
static func _add(parent: Variant, child: Variant, internal: int) -> void:
	if _main_in_engine > 0:
		var tree := Engine.get_main_loop() as SceneTree
		if _adds.is_empty(): tree.process_frame.connect(Callable(fetch(SCRIPT_PATH), "_add_waiting"), CONNECT_ONE_SHOT)
		_adds.append(Callable(fetch(SCRIPT_PATH), "_add").bind(parent, child, internal))
		return
	if is_instance_valid(parent) and is_instance_valid(child) and (child as Node).get_parent() == null:
		(parent as Node).add_child(child, false, internal)

static func _add_waiting() -> void:
	var due := _adds
	_adds = []
	for add: Callable in due: add.call()

## The resource at path, loaded in turn if it is not loaded yet; null for ""
## or a path that does not load.
static func fetch(path: String) -> Variant:
	if path.is_empty(): return null
	var held := _complete(path)
	if held != null: return _settled(held)
	# Inside a load (a static setup), here or on a pool task of the queued load in flight: part
	# of that load's work. Any other pool task takes its turn like a thread.
	if _in_engine() or (WorkerThreadPool.get_caller_task_id() != -1 and _queued_in_flight()): return _load_inside(path)
	# Any other thread loads through the queue, never on its own: its load can need the main
	# thread (a script's setup making shapes), and the main thread may be waiting for its turn
	# (test_chapter_loading_card hung so). The main thread collects queued loads in the engine.
	if not _on_main(): return _fetch_queued(path)
	var id := OS.get_thread_caller_id()
	# The queue takes its next load a few instructions after the last, before this thread
	# could: a tap waits for the load in flight only, first in the queue from then on.
	_lock.lock()
	var ahead := not _inflight.is_empty() and _starter != id
	var asked := _held_or_queued(path)
	_lock.unlock()
	if ahead: _enqueue(path, true)
	while true:
		_lock.lock()
		# Its turn came and went: loaded and held for the queue's askers, or not a path that loads.
		if ahead and _done.has(path):
			var loaded_ahead: Variant = _done[path]
			if not asked: _done.erase(path)
			_lock.unlock()
			return _settled(loaded_ahead)
		# The slot is free, or this thread holds it already (a load inside its own load).
		if _inflight.is_empty() or _starter == id:
			var own := _inflight.is_empty()
			if own:
				_inflight = path
				_starter = id
				_begin_load()
			if ahead and not asked: _queue.erase(path)
			_lock.unlock()
			_settled(null) # A token of path left from before would answer for it.
			_main_in_engine += 1
			var result := ResourceLoader.load(path)
			_main_in_engine -= 1
			if own: _end_own()
			return result
		_lock.unlock()
		_wait_turn()
		held = _complete(path)
		if held != null:
			if not asked: drop(path)
			return _settled(held)
	return null

## The queue has path for an asker already. Under the lock.
static func _held_or_queued(path: String) -> bool:
	return _done.has(path) or _queue.has(path) or _inflight == path

## One step of waiting for the load in flight, outside the lock. The main
## thread collects a queued load the runner has not collected yet through the
## engine's own load_threaded_get, which keeps the servers the load needs
## going, and hands it to the runner; otherwise this thread waits a moment.
static func _wait_turn() -> void:
	_lock.lock()
	var other := _inflight
	var main := _on_main()
	var claim := not other.is_empty() and _starter == 0 and main and _requested and _collector == 0
	if claim: _collector = 2
	_lock.unlock()
	if claim:
		var result: Variant = _engine_get(other)
		_lock.lock()
		_collected = result
		_collected_ready = true
		_lock.unlock()
		return
	if not other.is_empty(): OS.delay_usec(100 if main else 300)

## Whether the resource at path is loaded and complete.
static func loaded(path: String) -> bool:
	return _complete(path) != null

## Queues path for a background load, unless it is queued or held already;
## the queue's pool task starts at once when none runs. `front`: a tap waits
## for it, so it goes ahead of everything only loaded ahead.
static func request(path: String, front: bool = false) -> void:
	_enqueue(path, front)

## request(), first in the queue when front (a thread that waits for it).
static func _enqueue(path: String, front: bool) -> void:
	if path.is_empty(): return
	var run := Callable(fetch(SCRIPT_PATH), "_run_queue")
	_lock.lock()
	_unwanted.erase(path)
	if front and _queue.has(path): _queue.erase(path)
	if not _done.has(path) and not _queue.has(path) and _inflight != path:
		if front: _queue.push_front(path)
		else: _queue.append(path)
	var start := not _running and not _queue.is_empty()
	if start: _running = true
	_lock.unlock()
	if not start: return
	# Before the task holds the slot: this fetch would wait for its load. SessionRelease
	# adds a node, so a worker thread leaves that to the main thread.
	if _on_main(): _release_at_exit()
	else: Callable(fetch(SCRIPT_PATH), "_release_at_exit").call_deferred()
	_lock.lock()
	# A runner that ended has only its return left, so this wait is short.
	if _runner != -1: WorkerThreadPool.wait_for_task_completion(_runner)
	# High priority: its polling never holds a low priority slot a load's own task needs.
	_runner = WorkerThreadPool.add_task(run, true, "Load ahead")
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
			return _settled(result)
		_queue.erase(path)
		_unwanted.erase(path)
		var loading := _inflight == path and _starter == 0
		_lock.unlock()
		if not loading: break
		_wait_turn()
	return fetch(path)

## fetch() on a thread other than the main one: queued first and waited for.
## What the queue held for another asker stays held for it.
static func _fetch_queued(path: String) -> Variant:
	for attempt in range(2):
		_lock.lock()
		var asked := _held_or_queued(path)
		_lock.unlock()
		_enqueue(path, true)
		while true:
			_lock.lock()
			if _done.has(path):
				var result: Variant = _done[path]
				if not asked: _done.erase(path)
				_lock.unlock()
				return result
			var waiting := _queue.has(path) or _inflight == path
			_lock.unlock()
			if not waiting: break
			OS.delay_usec(300)
		# Dropped by its other asker while it loaded: it may be loaded all the same.
		var held := _complete(path)
		if held != null: return held
	return null

## Not wanted any more: leaves the queue, or its result is let go.
static func drop(path: String) -> void:
	_lock.lock()
	_queue.erase(path)
	_done.erase(path)
	if _inflight == path: _unwanted[path] = true
	_lock.unlock()

## Await on the main thread: requests path first in the queue, lets frames draw
## while it loads, then takes it.
static func arrive(path: String) -> Variant:
	request(path, true)
	var tree := Engine.get_main_loop() as SceneTree
	while tree != null and status(path) == WAITING: await tree.process_frame
	return take(path)

## True while a queued load waits or runs.
static func busy() -> bool:
	_lock.lock()
	var result := _running or not _queue.is_empty()
	_lock.unlock()
	return result

## Lets the reaper's workers end (a dropped card may still be priming its
## chapter, and would queue a load after this), serving their loads meanwhile;
## then clears the queue, waits for a queued load in flight and lets every
## result go (SessionRelease at exit; tests). Main thread.
static func release() -> void:
	# Never loaded here: with no reaper script there is no worker to wait for.
	var reaper: Variant = _complete(REAPER)
	while reaper != null and reaper.working():
		_wait_turn()
		OS.delay_usec(100)
	_lock.lock()
	_queue.clear()
	var runner := _runner
	_runner = -1
	_lock.unlock()
	# Waits out the load in flight here first, keeping the servers it may need
	# going; then the task has only its return left.
	while _queued_in_flight(): _wait_turn()
	if runner != -1: WorkerThreadPool.wait_for_task_completion(runner)
	_settle()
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
			# The main thread's own load holds the slot: wait for it.
			_lock.unlock()
			OS.delay_usec(300)
			continue
		var path: String = _queue.pop_front()
		_inflight = path
		_starter = 0
		_begin_load()
		_requested = false
		_collector = 0
		_collected = null
		_collected_ready = false
		_lock.unlock()
		var result: Variant = null
		if ResourceLoader.load_threaded_request(path, "", false) == OK: result = _collect(path)
		# Held and the slot freed at once, so whoever sees the result sees the slot free.
		_lock.lock()
		if not _unwanted.has(path): _done[path] = result
		_unwanted.erase(path)
		_inflight = ""
		_loads -= 1
		_lock.unlock()

## The runner's side of a queued load: polls it, never waiting in the engine (a
## load that needs the main thread would hold the main thread up if it waited
## for this task). Once it ends its result comes from the cache, where the
## engine keeps it until its token is collected, unless the main thread
## collected it meanwhile (_wait_turn).
static func _collect(path: String) -> Variant:
	_lock.lock()
	_requested = true
	_lock.unlock()
	while true:
		var running := ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS
		_lock.lock()
		if _collector == 0 and not running: _collector = 1
		var mine := _collector == 1
		var handed := _collector == 2 and _collected_ready
		var result: Variant = _collected
		if handed: _collected = null
		_lock.unlock()
		if handed: return result
		if mine:
			result = ResourceLoader.get_cached_ref(path)
			_lock.lock()
			_owed.append(path)
			_owing += 1
			_lock.unlock()
			Callable(fetch(SCRIPT_PATH), "_settle").call_deferred()
			return result
		OS.delay_usec(500)
	return null

## value, once the connections of what the queue loaded are made (main thread).
static func _settled(value: Variant) -> Variant:
	if _owing > 0 and _on_main(): _settle()
	return value

## Collects the tokens of ended loads, which also makes the connections between
## their resources. Main thread; never waits.
static func _settle() -> void:
	_lock.lock()
	var owed := _owed
	_owed = []
	_owing = 0
	_lock.unlock()
	for path: String in owed: _engine_get(path)

## Frees the slot this thread's own load held.
static func _end_own() -> void:
	_lock.lock()
	_inflight = ""
	_starter = 0
	_loads -= 1
	_lock.unlock()

## A load inside a load, or beside it on another pool task: the engine waits
## there for whatever part of it another thread is loading.
static func _load_inside(path: String) -> Variant:
	_lock.lock()
	_begin_load()
	_lock.unlock()
	if _on_main(): _main_in_engine += 1
	var result := ResourceLoader.load(path)
	if _on_main(): _main_in_engine -= 1
	_lock.lock()
	_loads -= 1
	_lock.unlock()
	return result

## Counts a load that starts now. Under the lock.
static func _begin_load() -> void:
	if _loads == 0: _mark = _age(RefCounted.new())
	_loads += 1

## The resource at path when it is loaded and complete, else null. A script
## still being set up is not complete (it is cached only once compiled).
static func _complete(path: String) -> Resource:
	var held := ResourceLoader.get_cached_ref(path)
	if held == null: return null
	if held is Script: return held if (held as Script).can_instantiate() else null
	return held if _whole(held) else null

## Whether a resource taken from the cache just now has all its values: no
## other thread loads anything, or it was made before those loads began.
static func _whole(held: Resource) -> bool:
	_lock.lock()
	var others := _loads - (1 if _starter == OS.get_thread_caller_id() else 0)
	var result := others == 0 or _age(held) < _mark
	_lock.unlock()
	return result

## When an object was made, as a count that only grows: the engine numbers
## every object in turn, in the 39 bits of its id above the 24 of its slot
## (ObjectDB::add_instance).
static func _age(object: Object) -> int:
	return (object.get_instance_id() >> 24) & 0x7FFFFFFFFF

## load_threaded_get, marking this thread as waiting in the engine meanwhile.
static func _engine_get(path: String) -> Variant:
	var id := OS.get_thread_caller_id()
	_lock.lock()
	_waiting_in_engine[id] = int(_waiting_in_engine.get(id, 0)) + 1
	_lock.unlock()
	if _on_main(): _main_in_engine += 1
	var result: Variant = ResourceLoader.load_threaded_get(path)
	if _on_main(): _main_in_engine -= 1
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
