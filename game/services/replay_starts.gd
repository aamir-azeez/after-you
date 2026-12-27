extends RefCounted
## Where each stage of a run starts: the checkpoint the stages before it leave. Working one out plays every
## earlier turn again, so a worker does them all while the replay plays, and going to a stage waits only for
## what is not worked out yet. The same answers start the next stage when the one before it ends.
const CheckpointPairs = preload("res://services/checkpoint_pairs.gd")
const Reaper = preload("res://services/worker_reaper.gd")
const Registry = preload("res://services/chapter_registry.gd")

var _mutex := Mutex.new()
var _chapter_key := ""
var _definition: Dictionary = {}
var _simulation: Script
var _pairs: Array = []
var _starts: Array = []
var _error := ""
var _cancelled := false

## `known`: the starts someone already worked out for these pairs, from the first stage on.
func _init(chapter_key: String, definition: Dictionary, simulation: Script, pairs: Array, known: Array = []) -> void:
	_chapter_key = chapter_key
	_definition = definition
	_simulation = simulation
	_pairs = pairs.duplicate(true)
	_starts = known.slice(0, pairs.size())
	if _starts.is_empty(): _starts.append(Registry.initial_checkpoint(chapter_key))

## Works out the rest off the main thread. The reaper joins the worker, whoever lets go of this first.
func begin() -> void:
	if _starts.size() >= _pairs.size(): return
	Reaper.ensure()
	var thread := Thread.new()
	if thread.start(_work) == OK: Reaper.adopt(thread)

## How many stages these are the starts of.
func count() -> int:
	return _pairs.size()

func cancel() -> void:
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()

## Whether going to `stage` needs no wait: its start is known, or it never will be.
func ready(stage: int) -> bool:
	_mutex.lock()
	var known := stage < _starts.size() or not _error.is_empty() or _own(stage)
	_mutex.unlock()
	return known

## {"start"} or {"error"} for `stage`. One not worked out yet is worked out here.
func start(stage: int) -> Dictionary:
	# A pair may carry its own start (a kept Hard run's slip).
	if _own(stage): return {"start": _pairs[stage].start}
	while true:
		_mutex.lock()
		var known: Dictionary = _starts[stage] if stage < _starts.size() else {}
		var error := _error
		_mutex.unlock()
		if not known.is_empty(): return {"start": known}
		if not error.is_empty() or not _step(): return {"error": _error}
	return {}

func _own(stage: int) -> bool:
	return stage >= 0 and stage < _pairs.size() and _pairs[stage].get("start") is Dictionary

func _work() -> void:
	while _step(): pass

## Works out the next start. False once there is none left, or none to be had.
func _step() -> bool:
	_mutex.lock()
	var at := _starts.size()
	var before: Dictionary = _starts[at - 1]
	var over := _cancelled or not _error.is_empty() or at >= _pairs.size()
	_mutex.unlock()
	if over: return false
	var derived: Dictionary = CheckpointPairs.derive(_simulation, _definition, before, _pairs[at - 1])
	_mutex.lock()
	if not derived.get("valid", false): _error = str(derived.get("error", "invalid"))
	# The worker and a tap that would not wait may both have worked this one out.
	elif _starts.size() == at: _starts.append(derived.checkpoint)
	_mutex.unlock()
	return true
