extends SceneTree
## Every level on offer, and every one still to come that has routes here, played through where
## pips bonk, by its routes in tests/routes/bonk/ (each names its rules): a first one a stage
## and its other designed ways. The levels are dealt over the test_pip_bonk_routes_* suites.
const Registry = preload("res://services/chapter_registry.gd")
const Witness = preload("res://tests/chapter_witness.gd")
const SUITES := 4
var checks := 0
var failures := 0

## Which suite this is, from 0.
func _part() -> int:
	return 0

static func of(key: String) -> Dictionary:
	return Witness._json(JSON.parse_string(FileAccess.get_file_as_string("res://tests/routes/bonk/%s.json" % key)))

func _initialize() -> void:
	# Bonk routes are two players' turns: a solo only level has its own suite.
	var keys := Registry.shared_keys()
	keys.append_array(Registry.UNRELEASED.filter(func(key: String) -> bool: return not Registry.solo_only(key) and FileAccess.file_exists("res://tests/routes/bonk/%s.json" % key)))
	for index in range(keys.size()):
		if index % SUITES == _part(): _level(keys[index])
	print("PIP BONK ROUTES %d: %d checks, %d failures" % [_part() + 1, checks, failures])
	quit(1 if failures else 0)

func _level(key: String) -> void:
	var routes := of(key)
	var played: Dictionary = Witness.play(key, routes)
	_check(played.error.is_empty(), "%s plays through where pips bonk (%s)" % [key, played.error])
	if not played.error.is_empty(): return
	var level := Registry.definition(key)
	for index in range(level.stages.size()):
		for way: Dictionary in routes.get("solutions", {}).get(level.stages[index].id, []):
			var error: String = Witness._stage(key, level, str(level.stages[index].id), played.checkpoints[index], way).error
			_check(error.is_empty(), "%s: %s still works (%s)" % [key, way.get("name", "another way"), error])

func _check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)
	print("FAIL: " + message)
