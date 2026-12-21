extends Node
## Loads a chapter screen's scene on a worker while the player is idle at
## Home, so that the first open in a session finds the screen's script loaded.
## Every chapter but First Steps and Relay opens on cooperative_preview.gd, a
## script Home never loads, and the open loaded it behind its card first
## (chapter_loading_card.gd prepare()): about a quarter of a second of the
## first open of each session on a desktop, none on later opens.
##
## - At most one scene load a visit to Home (this node lives as long as Home):
##   the scene of the first of chapters() (the one most likely opened next
##   first) that still needs something loaded (cold()). Scenes whose scripts
##   are loaded already cost nothing and are passed over, so once the shared
##   script is loaded every later visit does nothing.
## - Starts once idle() has held with no touch, click or key for IDLE_SECONDS,
##   and never while the app is in the background. A load already started
##   runs to its end on the worker; it is the visit's one load either way.
## - The loads run on the one loader's worker (services/lazy_scripts.gd), so
##   they never overlap another load. The loaded scene is held for the session
##   (released through SessionRelease), so its script stays loaded until the
##   chapter opens. Leaving Home while the worker still loads drops the loads
##   and holds nothing; an open of the same scene meanwhile waits on the same
##   load. A later idle Home loads it again if it is still needed.
## - Then the screens() Home opens on a tap but no longer preloads (main.gd
##   LAZY_SCREENS) that are still cold load the same way, so a first tap finds
##   its screen loaded; they are held the same way (held_screens()).
## - Presentation only: nothing it loads is changed or run. Headless runs
##   (tests, tools) never load unless a test enables it.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Registry = preload("res://services/chapter_registry.gd")
const HeldPresses = preload("res://services/held_presses.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const StartupTrace = preload("res://services/startup_trace.gd")
const SCRIPT_PATH := "res://services/scene_prewarm.gd"
const IDLE_SECONDS := 1.5

## Scenes loaded this session, by path.
static var _held: Dictionary = {}
## Screen scripts loaded this session, by path.
static var _held_screens: Dictionary = {}

## True while the player is idle at Home; set by the owner.
var idle: Callable
## The registry keys the player can open now, most likely first; set by the owner.
var chapters: Callable
## Screen script paths to load after the scene, most likely first; set by the owner.
var screens: Array = []
var enabled := DisplayServer.get_name() != "headless"
var idle_seconds := IDLE_SECONDS

var _idle_for := 0.0
var _presses := HeldPresses.new()
var _backgrounded := false
## The scene ("" for none) and the screens asked of the loader this visit.
var _scene := ""
var _asked: Array = []
var _visit_done := false

## Whether a resource the scene at path names (its screen script) is not
## loaded yet, so an open of it would load that first. The scene file itself
## is a quick read and does not count.
static func cold(path: String) -> bool:
	if path.is_empty() or _held.has(path) or not ResourceLoader.exists(path): return false
	for dependency: String in ResourceLoader.get_dependencies(path):
		# An entry may carry its uid and type before the path ("...::path").
		var parts := dependency.split("::")
		if not ResourceLoader.has_cached(parts[parts.size() - 1]): return true
	return false

## The scenes held this session, for tests.
static func held() -> Array:
	return _held.keys()

## The screen scripts held this session, for tests.
static func held_screens() -> Array:
	return _held_screens.keys()

## Lets go of every held scene and screen (SessionRelease at shutdown; tests).
static func release() -> void:
	_held.clear()
	_held_screens.clear()

## True while the loader still loads what this visit asked for.
func running() -> bool:
	return not _asked.is_empty()

## Pauses now; a later idle frame goes on.
func stop() -> void:
	_idle_for = 0.0

## Any touch, click or key: the player is not idle.
func _input(event: InputEvent) -> void:
	_presses.track(event)
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask == 0: return
	_idle_for = 0.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_backgrounded = true
		_presses.clear()
		stop()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_backgrounded = false

func _exit_tree() -> void:
	# Never wait here: the loader lets go of what it still loads.
	for path: String in _asked: LazyScripts.drop(path)
	_asked.clear()

func _process(delta: float) -> void:
	if not _asked.is_empty():
		if _asked.all(func(path: String) -> bool: return LazyScripts.status(path) != LazyScripts.WAITING): _take()
		return
	if not enabled or _visit_done or _backgrounded or _presses.any() or not idle.is_valid() or not idle.call():
		_idle_for = 0.0
		return
	_idle_for += delta
	if _idle_for < idle_seconds: return
	_visit_done = true
	var scene := _next_scene()
	var cold_screens := _cold_screens()
	if scene.is_empty() and cold_screens.is_empty(): return
	StartupTrace.note("scene_prewarm.load")
	_scene = scene
	if not scene.is_empty(): _asked.append(scene)
	_asked.append_array(cold_screens)
	for path: String in _asked: LazyScripts.request(path)

## The scene of the first chapter offered that is still cold, or "".
func _next_scene() -> String:
	if not chapters.is_valid(): return ""
	for key: String in chapters.call():
		var scene := Registry.solo_scene(key)
		if cold(scene): return scene
	return ""

## The screens() whose script is not loaded yet.
func _cold_screens() -> Array:
	var result: Array = []
	for path: Variant in screens:
		if path is String and not _held_screens.has(path) and not result.has(path) and ResourceLoader.exists(path) and not ResourceLoader.has_cached(path): result.append(path)
	return result

## Takes what the loader loaded and holds it.
func _take() -> void:
	StartupTrace.note("scene_prewarm.take")
	for path: String in _asked:
		var loaded: Variant = LazyScripts.take(path)
		if path == _scene:
			if loaded is PackedScene: _held[path] = loaded
		elif loaded != null: _held_screens[path] = loaded
	_asked.clear()
	_scene = ""
	if not _held.is_empty() or not _held_screens.is_empty():
		SessionRelease.on_exit(Callable(LazyScripts.fetch(SCRIPT_PATH), "release"))
