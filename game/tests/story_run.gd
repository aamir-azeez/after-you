extends SceneTree
## Runs suites again with the story on (content/chapters/index.gd STORY_ENV), each in a game of its own, because the switch is
## read once as a game starts. A suite names the scripts it runs, without .gd, in _suites().
const Index = preload("res://content/chapters/index.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const Dressing = preload("res://content/dressing/catalog.gd")
const EndingSeen = preload("res://services/ending_seen.gd")
const EndingFlow = preload("res://presentation/ending_flow.gd")
var checks := 0
var failures := 0

func _suites() -> Array[String]:
	return []

func _initialize() -> void:
	OS.set_environment(Index.STORY_ENV, "1")
	for suite: String in _suites():
		var said: Array = []
		var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/%s.gd" % suite], said, true)
		var log := "".join(said)
		print(log)
		_check(code == 0 and not log.contains("SCRIPT ERROR") and not log.contains("Parse Error"), "%s passes with the story on" % suite)
		_ran(suite, log)
	print("WITH THE STORY ON: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## `log`: what `suite` printed.
func _ran(_suite: String, _log: String) -> void:
	pass

func _check(okay: bool, label: String) -> void:
	checks += 1
	if okay: return
	failures += 1
	push_error(label)
	print("FAIL: " + label)

## The states a suite can put the game in: off and on, or on alone once the story ships (STORY).
static func states() -> Array[bool]:
	var found: Array[bool] = [true]
	if not Index.STORY: found.push_front(false)
	return found

## Every level's opening film counts as watched on this phone, so a suite about something else gets the level's own screen
## first, whether the story is on or not.
static func openings_seen() -> void:
	var seen := EndingSeen.new()
	for key: String in Registry.keys(): seen.mark(key.get_slice("@", 0) + EndingFlow.OPENING)

## Whether this is a suite's second run, for the story alone (_initialize()). Its own run covers the rest, also once the story
## ships (STORY) and is on in both.
static func again() -> bool:
	return OS.get_environment(Index.STORY_ENV) == "1"

## Whether a lint or budget suite has this stage to look at: every stage, but in its run for the story only one whose
## scenery the story adds to.
static func checks_stage(key: String, stage_id: String) -> bool:
	if not again(): return true
	var story: Dictionary = Dressing.STORIES.get(key, {})
	var props: Dictionary = story.get("props", {})
	if props.has("*") or props.has(stage_id): return true
	return story.get("talkers", {}).values().any(func(spots: Dictionary) -> bool: return spots.has("*") or spots.has(stage_id))

## One line for each stage as the rules know it: what a stage plays by and the level it belongs to.
static func rules() -> PackedStringArray:
	var lines := PackedStringArray()
	for key: String in Registry.keys():
		var level := Registry.definition(key)
		for stage: Dictionary in level.stages: lines.append("RULES|%s|%s|%s|%s" % [key, stage.id, Canonical.digest(level), Canonical.digest(stage)])
	return lines
