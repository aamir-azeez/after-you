extends RefCounted
## Writes a small file on a worker, for what changes on a tap or in play: the whole write and read-back would hold that frame
## (6 to 10 ms on a desktop). One worker at a time writes a file, always the newest text, and until it is written whoever reads
## the file asks waiting() first. Without a worker it is written at once.
const AtomicFile = preload("res://services/atomic_file.gd")
const Reaper = preload("res://services/worker_reaper.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")

## Text not written yet, by its path, and the paths a worker is writing. Shared with the workers: only under _lock.
static var _soon: Dictionary = {}
static var _writing: Dictionary = {}
static var _lock := Mutex.new()

static func write(file: String, text: String) -> void:
	_lock.lock()
	_soon[file] = text
	var start := not _writing.has(file)
	if start: _writing[file] = true
	_lock.unlock()
	# A worker still running writes this text before it ends.
	if not start: return
	Reaper.ensure()
	var thread := Thread.new()
	# Fetched, not preloaded: a script cannot preload itself.
	if thread.start(Callable(LazyScripts.fetch("res://services/later_write.gd"), "_run").bind(file)) == OK:
		Reaper.adopt(thread)
	else:
		_run(file)

## The text of `file` that is not on disk yet, or null when the file is up to date.
static func waiting(file: String) -> Variant:
	_lock.lock()
	var text: Variant = _soon.get(file)
	_lock.unlock()
	return text

## Whether anything of `file` is still waiting to be written.
static func busy(file: String) -> bool:
	_lock.lock()
	var found := _writing.has(file) or _soon.has(file)
	_lock.unlock()
	return found

## The worker: writes the newest waiting text of `file` until none is left.
static func _run(file: String) -> void:
	while true:
		_lock.lock()
		var text: Variant = _soon.get(file)
		if not text is String:
			_writing.erase(file)
			_lock.unlock()
			return
		_lock.unlock()
		AtomicFile.write_text(file, text)
		_lock.lock()
		# Newer text handed over meanwhile stays waiting for the next pass.
		if _soon.get(file) == text: _soon.erase(file)
		_lock.unlock()
