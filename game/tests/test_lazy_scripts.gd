extends SceneTree
## services/lazy_scripts.gd is the one loader: two threads that load
## overlapping scripts or scenes not loaded yet can wait on each other for good
## in Godot 4.7.2, so every load the game starts holds its one lock.
## - A load in flight holds the one slot: a script whose setup is held open
##   mid-load (a gate in its _static_init) keeps every other thread's load out
##   until it ends.
## - Queued loads run one at a time: status, take, drop, arrive and release
##   behave as they say, with a load held at a known point.
## - What a tap opens goes ahead of everything only loaded ahead: it waits for
##   the load in flight and no other.
## - A chapter scene loading ahead, which needs the main loop while it loads,
##   is waited for by the main thread without a stall.
## - A resource the engine shows before its values are in (every imported model,
##   sound and font, held open here mid load) is never handed over half loaded.
## - A queued load that connects resources to each other ends while the main
##   thread waits for it and draws no frame, and its connections are made.
## - A node added to the tree for later (add_later, and SafeArea's turn timer
##   through it) still joins when the main thread waits for a load while the
##   root is busy, as in Main._ready at boot: the engine runs deferred calls
##   inside that wait.
## - Overlapping cold scripts and scenes loaded at once on six threads, the
##   queue and the main thread all finish.
## test_shared_paths.gd (ai) keeps every other load out of the game's scripts.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const GATE_META := "lazy_scripts_gate"
## How long the overlapping loads may take before the run counts as stuck.
const STUCK_MS := 120000

var checks := 0
var failures := 0
var _dir := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_dir = "user://lazy_scripts_test_%s" % Crypto.new().generate_random_bytes(4).hex_encode()
	DirAccess.make_dir_recursive_absolute(_dir)
	_lock_held_while_loading()
	await _worker_queue()
	await _tapped_first()
	await _scene_ahead()
	await _half_loaded()
	await _connected()
	await _added_later()
	await _overlapping_loads()
	LazyScripts.release()
	_remove_dir()
	print("LAZY SCRIPTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A script that, while it loads, logs its entry, lets the test know and waits
## for the test's release before it logs its exit.
func _gated_script(name: String) -> String:
	return _write(name + ".gd", """extends RefCounted
static func _static_init() -> void:
	var gate: Dictionary = Engine.get_meta("%s")
	gate.mutex.lock()
	gate.log.append("%s in")
	gate.mutex.unlock()
	gate.entered.post()
	gate.release.wait()
	gate.mutex.lock()
	gate.log.append("%s out")
	gate.mutex.unlock()
""" % [GATE_META, name, name])

## A script that logs its entry when it loads.
func _logged_script(name: String) -> String:
	return _write(name + ".gd", """extends RefCounted
static func _static_init() -> void:
	var gate: Dictionary = Engine.get_meta("%s")
	gate.mutex.lock()
	gate.log.append("%s in")
	gate.mutex.unlock()
""" % [GATE_META, name])

func _new_gate() -> Dictionary:
	var gate := {"mutex": Mutex.new(), "log": [], "entered": Semaphore.new(), "release": Semaphore.new()}
	Engine.set_meta(GATE_META, gate)
	return gate

func _log(gate: Dictionary) -> Array:
	gate.mutex.lock()
	var result: Array = gate.log.duplicate()
	gate.mutex.unlock()
	return result

static func _fetch(path: String) -> Variant:
	return LazyScripts.fetch(path)

func _lock_held_while_loading() -> void:
	var gate := _new_gate()
	var held := _gated_script("held")
	var next := _logged_script("next")
	var first := Thread.new()
	first.start(_fetch.bind(held))
	# The first thread is inside held's load now, and stays there until released.
	gate.entered.wait()
	_check(LazyScripts._inflight == held, "A load in progress holds the one slot, so no other thread's load can start")
	var second := Thread.new()
	second.start(_fetch.bind(next))
	OS.delay_msec(50)
	_check(not ResourceLoader.has_cached(next), "Another thread's load waits for its turn")
	gate.release.post()
	var held_script: Variant = first.wait_to_finish()
	var next_script: Variant = second.wait_to_finish()
	_check(held_script is Script and next_script is Script and LazyScripts.loaded(held) and LazyScripts.loaded(next), "Both loads finish")
	_check(_log(gate) == ["held in", "held out", "next in"], "The second load starts only once the first has ended: %s" % [_log(gate)])
	_check(LazyScripts.fetch(held) == held_script and LazyScripts._inflight.is_empty(), "A loaded script comes back at once, and the slot is free again")
	_check(LazyScripts.fetch("") == null, "An empty path loads nothing")

func _worker_queue() -> void:
	var gate := _new_gate()
	var parked := _gated_script("parked")
	var dropped := _logged_script("dropped")
	var later := _logged_script("later")
	LazyScripts.request(parked)
	LazyScripts.request(dropped)
	LazyScripts.request(later)
	LazyScripts.request(later)
	_check(LazyScripts.status(parked) == LazyScripts.WAITING, "A request waits in the queue until its load has run")
	await process_frame
	# Parked's load is in flight now, held inside its setup.
	gate.entered.wait()
	_check(LazyScripts.busy() and LazyScripts.status(parked) == LazyScripts.WAITING and LazyScripts.status(later) == LazyScripts.WAITING, "Requests wait while the first loads")
	LazyScripts.drop(dropped)
	_check(LazyScripts.status(dropped) == LazyScripts.NONE, "A dropped request leaves the queue")
	gate.release.post()
	await _until(func() -> bool: return not LazyScripts.busy())
	_check(_log(gate) == ["parked in", "parked out", "later in"], "The queue loads one at a time, in order, without the dropped one: %s" % [_log(gate)])
	_check(not ResourceLoader.has_cached(dropped), "A dropped request is never loaded")
	_check(LazyScripts.status(parked) == LazyScripts.LOADED and LazyScripts.status(later) == LazyScripts.LOADED, "The loader holds what it loaded ahead")
	var taken: Variant = LazyScripts.take(parked)
	_check(taken is Script and LazyScripts.status(parked) == LazyScripts.NONE, "take() hands it over and the loader stops holding it")
	var missing := _dir.path_join("missing.gd")
	LazyScripts.request(missing)
	await _until(func() -> bool: return LazyScripts.status(missing) != LazyScripts.WAITING)
	_check(LazyScripts.status(missing) == LazyScripts.FAILED and LazyScripts.take(missing) == null, "A path that does not load fails")
	var arrived: Variant = await LazyScripts.arrive(_logged_script("arrived"))
	_check(arrived is Script and (arrived as Script).can_instantiate(), "arrive() waits frame by frame and hands the script over")
	var unrequested := _logged_script("unrequested")
	_check(LazyScripts.take(unrequested) is Script, "take() of a path never requested loads it here")
	LazyScripts.release()
	_check(LazyScripts.status(later) == LazyScripts.NONE and not LazyScripts.busy(), "release() lets everything go")

## Lets the load in flight go once `path` heads the queue (or after 5 s, so a wrong order fails instead of hanging).
static func _release_once_next(gate: Dictionary, path: String) -> void:
	for attempt in range(5000):
		LazyScripts._lock.lock()
		var next: bool = not LazyScripts._queue.is_empty() and LazyScripts._queue[0] == path
		LazyScripts._lock.unlock()
		if next: break
		OS.delay_msec(1)
	gate.release.post()

func _tapped_first() -> void:
	var gate := _new_gate()
	var ahead: Array[String] = []
	LazyScripts.request(_gated_script("slow"))
	for index in range(4):
		ahead.append(_logged_script("ahead_%d" % index))
		LazyScripts.request(ahead[index])
	await process_frame
	gate.entered.wait()
	var tapped := _logged_script("tapped")
	var releaser := Thread.new()
	releaser.start(_release_once_next.bind(gate, tapped))
	_check(LazyScripts.fetch(tapped) is Script, "A tapped screen's script comes")
	releaser.wait_to_finish()
	await _until(func() -> bool: return not LazyScripts.busy())
	_check(_log(gate) == ["slow in", "slow out", "tapped in", "ahead_0 in", "ahead_1 in", "ahead_2 in", "ahead_3 in"], "It loads right after the one in flight, before all that loads ahead: %s" % [_log(gate)])
	_check(LazyScripts.status(tapped) == LazyScripts.NONE, "The loader does not keep what nobody asked it to hold")
	# The same for one a tap waits for frame by frame, and for one already in the queue.
	gate = _new_gate()
	LazyScripts.request(_gated_script("slow_again"))
	LazyScripts.request(_logged_script("later_0"))
	var shown := _logged_script("shown")
	LazyScripts.request(shown)
	await process_frame
	gate.entered.wait()
	releaser = Thread.new()
	releaser.start(_release_once_next.bind(gate, shown))
	_check(await LazyScripts.arrive(shown) is Script, "arrive() hands over what was already queued")
	releaser.wait_to_finish()
	await _until(func() -> bool: return not LazyScripts.busy())
	_check(_log(gate) == ["slow_again in", "slow_again out", "shown in", "later_0 in"], "arrive() goes first too: %s" % [_log(gate)])
	LazyScripts.release()

## First Steps' scene loads ahead; the main thread then takes it at once, and
## its wait keeps the main loop's servers going (a blocked main thread stalled
## the load for good: its shapes wait for the physics server).
func _scene_ahead() -> void:
	var scene := "res://first_steps_v2.tscn"
	_check(not ResourceLoader.has_cached("res://relay_preview.gd"), "The chapter screen is cold at the start")
	LazyScripts.request(scene)
	await process_frame
	_check(LazyScripts._inflight == scene, "The scene loads ahead")
	var packed := LazyScripts.take(scene) as PackedScene
	_check(packed != null and packed.can_instantiate() and LazyScripts.status(scene) == LazyScripts.NONE, "The main thread takes it mid load and gets it whole")
	# A load ahead dropped while it runs, then the loader released (as at exit).
	LazyScripts.request("res://the_falls.tscn")
	await process_frame
	LazyScripts.drop("res://the_falls.tscn")
	LazyScripts.release()
	_check(not LazyScripts.busy() and LazyScripts.status("res://the_falls.tscn") == LazyScripts.NONE, "release() waits for a dropped load and holds nothing")

## A binary resource (what every imported model, sound and font is) that stops
## between its two values while it loads and `hold` is set.
func _half_resource(name: String, kind: Script) -> String:
	var resource: Resource = kind.new()
	resource.first = 1
	resource.second = 2
	var path := _dir.path_join(name + ".res")
	ResourceSaver.save(resource, path)
	return path

## Lets the held load go once the main thread waits for it, or has its (wrong) answer already.
static func _release_once_waited(gate: Dictionary) -> void:
	while true:
		LazyScripts._lock.lock()
		var waited: bool = LazyScripts._collector == 2
		LazyScripts._lock.unlock()
		gate.mutex.lock()
		waited = waited or gate.has("returned")
		gate.mutex.unlock()
		if waited: break
		OS.delay_msec(1)
	gate.release.post()

## The engine puts a binary resource in its cache before it sets the values
## (ResourceLoaderBinary::load, 4.7.2): a model asked for just then came back
## with no nodes and the level built without it.
func _half_loaded() -> void:
	var gate := _new_gate()
	var kind := LazyScripts.fetch(_write("halves.gd", """extends Resource
@export var first := 0:
	set(value):
		first = value
		var gate: Dictionary = Engine.get_meta("%s")
		if not gate.has("hold"): return
		gate.entered.post()
		gate.release.wait()
@export var second := 0
""" % GATE_META)) as Script
	var itself := _half_resource("itself", kind)
	var inside := _half_resource("inside", kind)
	var before := _half_resource("before", kind)
	var whole: Resource = LazyScripts.fetch(before)
	var around := _write("around.tres", """[gd_resource type="Resource" load_steps=2 format=3]

[ext_resource type="Resource" path="%s" id="1"]

[resource]
metadata/part = ExtResource("1")
""" % inside)
	# In flight itself, then as a part of the resource in flight.
	for pair: Array in [[itself, itself], [around, inside]]:
		var wanted: String = pair[1]
		gate = _new_gate()
		gate.hold = true
		LazyScripts.request(pair[0])
		gate.entered.wait()
		var shown := ResourceLoader.get_cached_ref(wanted)
		_check(shown != null and int(shown.get("second")) == 0, "The engine shows %s half loaded" % wanted.get_file())
		_check(not LazyScripts.loaded(wanted), "%s does not count as loaded yet" % wanted.get_file())
		_check(whole != null and LazyScripts.loaded(before), "One loaded before still comes at once")
		var releaser := Thread.new()
		releaser.start(_release_once_waited.bind(gate))
		var got: Resource = LazyScripts.fetch(wanted)
		var second := int(got.get("second")) if got != null else -1
		gate.mutex.lock()
		gate.returned = true
		gate.mutex.unlock()
		releaser.wait_to_finish()
		_check(second == 2, "fetch() hands %s over whole (its last value is %d)" % [wanted.get_file(), second])
		await _until(func() -> bool: return not LazyScripts.busy())
		_check(LazyScripts.loaded(wanted) and LazyScripts.take(pair[0]) != null, "It counts as loaded after")
	LazyScripts.release()

## Scripts and scenes that preload each other in overlapping trees, none
## loaded yet, loaded all at once from every side.
## The engine makes connections between resources loaded on a pool thread on the main thread's next
## deferred calls, and its load_threaded_get on any other thread waits for that. A main thread waiting
## for the load runs none, so the queue must end without them. The main thread never claims the load
## here (status() only looks), as when the queue sees it end first.
func _connected() -> void:
	var paths: Array[String] = []
	for index in 3:
		paths.append(_write("connected_%d.tres" % index, """[gd_resource type="GradientTexture1D" load_steps=2 format=3]

[sub_resource type="Gradient" id="1"]

[resource]
gradient = SubResource("1")
"""))
		LazyScripts.request(paths[index])
	var until := Time.get_ticks_msec() + 5000
	while LazyScripts.busy() and Time.get_ticks_msec() < until: OS.delay_usec(200)
	var ended := not LazyScripts.busy()
	_check(ended, "Loads that connect their resources end with no frame drawn")
	# Stuck without the fix: frames let it go, so the run ends and says so.
	while LazyScripts.busy(): await process_frame
	if not ended: return
	for path: String in paths:
		var texture := LazyScripts.take(path) as GradientTexture1D
		_check(texture != null and texture.gradient.changed.get_connections().size() == 1, "A taken texture hears its gradient change")
	_check(LazyScripts._owing == 0, "Nothing is left to collect")
	# Loaded again after it was let go: the engine kept no old token of it.
	LazyScripts.request(paths[0])
	while LazyScripts.busy() and Time.get_ticks_msec() < until + 5000: OS.delay_usec(200)
	_check(LazyScripts.fetch(paths[0]) is GradientTexture1D and LazyScripts.take(paths[0]) is GradientTexture1D, "It loads again the same way")

## Asks for two nodes and then waits for a load, all while the root walks its
## children (propagate_call), which keeps it busy as at boot.
class BusyRoot extends Node:
	var work: Callable

	func ay_busy() -> void:
		work.call()

func _added_later() -> void:
	var gate := _new_gate()
	var held := _gated_script("adds_held")
	var other := _write("adds_other.gd", "extends RefCounted\n")
	for old: Node in root.find_children("SafeAreaTurns", "Timer", false, false): old.free()
	root.remove_meta(SafeArea.TURNS_META)
	var node := Node.new()
	LazyScripts.request(held)
	gate.entered.wait()
	await _until(func() -> bool: return LazyScripts._requested)
	var adds := BusyRoot.new()
	adds.work = func() -> void:
		SafeArea.follow_turns(self)
		LazyScripts.add_later(root, node)
		# The held load ends only once a deferred call runs, so the engine is
		# sure to run them inside this wait.
		gate.release.post.call_deferred()
		LazyScripts.fetch(other)
		_check(_log(gate).has("adds_held out"), "The engine ran deferred calls inside the wait")
	root.add_child(adds)
	root.propagate_call(&"ay_busy")
	for frame in 3: await process_frame
	_check(node.get_parent() == root, "A node asked for while the root is busy joins it")
	_check(root.find_children("SafeAreaTurns", "Timer", false, false).size() == 1, "The turn timer joins the root")
	LazyScripts.drop(held)
	adds.free()
	node.free()

func _overlapping_loads() -> void:
	var leaves: Array[String] = []
	for index in range(12): leaves.append(_write("leaf_%d.gd" % index, _body("extends Node\n", index)))
	var scenes: Array[String] = []
	for index in range(12):
		var script := leaves[index]
		var other := leaves[(index * 5 + 3) % leaves.size()]
		scenes.append(_write("scene_%d.tscn" % index, """[gd_scene load_steps=3 format=3]

[ext_resource type="Script" path="%s" id="1"]
[ext_resource type="Script" path="%s" id="2"]

[node name="Scene%d" type="Node"]
script = ExtResource("1")

[node name="Child" type="Node" parent="."]
script = ExtResource("2")
""" % [script, other, index]))
	var tops: Array[String] = []
	for index in range(8):
		var head := "extends RefCounted\n"
		for step in range(6):
			var pick := (index * 7 + step * 5) % 12
			head += "const S%d = preload(\"%s\")\nconst L%d = preload(\"%s\")\n" % [step, scenes[pick], step, leaves[(pick + index) % 12]]
		tops.append(_write("top_%d.gd" % index, _body(head, index)))
	for path: String in tops + scenes + leaves: _check(not ResourceLoader.has_cached(path), "Cold at the start: %s" % path.get_file())
	var threads: Array[Thread] = []
	for index in range(6):
		var order: Array = tops.duplicate()
		if index % 2 == 0: order.reverse()
		else: order.shuffle()
		order.append_array(scenes)
		var thread := Thread.new()
		thread.start(_fetch_all.bind(order))
		threads.append(thread)
	for path: String in scenes + tops: LazyScripts.request(path)
	var started := Time.get_ticks_msec()
	while threads.any(func(thread: Thread) -> bool: return thread.is_alive()) or LazyScripts.busy():
		if Time.get_ticks_msec() - started > STUCK_MS:
			# Stuck threads can never be joined: end the run as failed.
			printerr("FAIL: overlapping loads are stuck after %d ms" % STUCK_MS)
			print("LAZY SCRIPTS: stuck")
			OS.kill(OS.get_process_id())
		LazyScripts.fetch(tops[(Time.get_ticks_msec() / 7) % tops.size()])
		await process_frame
	var all_loaded := true
	for thread: Thread in threads: all_loaded = all_loaded and bool(thread.wait_to_finish())
	_check(all_loaded, "Six threads, the worker and the main thread load overlapping cold trees and all finish")
	for path: String in tops: _check(LazyScripts.take(path) is Script and (LazyScripts.fetch(path) as Script).can_instantiate(), "Loaded whole: %s" % path.get_file())
	for path: String in scenes:
		var scene := LazyScripts.take(path) as PackedScene
		var node := scene.instantiate() if scene != null else null
		_check(node != null and node.get_script() != null and node.get_child(0).get_script() != null, "A scene loaded beside the others builds with its scripts: %s" % path.get_file())
		if node != null: node.free()

static func _fetch_all(paths: Array) -> bool:
	var ok := true
	for path: String in paths: ok = LazyScripts.fetch(path) != null and ok
	return ok

## A script body with enough functions that loading it takes a while.
static func _body(head: String, seed_value: int) -> String:
	var text := head
	for index in range(120):
		text += "static func f%d(x: int) -> int:\n\tvar total := x\n\tfor i in range(%d): total += i * %d\n\treturn total\n" % [index, index % 9 + 1, seed_value + index]
	return text

func _write(name: String, text: String) -> String:
	var path := _dir.path_join(name)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return path

func _remove_dir() -> void:
	for name: String in DirAccess.get_files_at(_dir): DirAccess.remove_absolute(_dir.path_join(name))
	DirAccess.remove_absolute(_dir)

func _until(done: Callable) -> void:
	var guard := 0
	while guard < 3000 and not done.call():
		await process_frame
		guard += 1

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		print("FAIL: " + message)
