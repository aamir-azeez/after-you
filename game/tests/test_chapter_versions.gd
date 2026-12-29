extends SceneTree
## A published level's new version takes over from the one before it ("version_of",
## content/chapters/index.gd): every surface offers only the new one, everything a
## player made on the old one still counts and still plays, and the two differ only
## in the rules that let crossings go (core/physical/open_turns.gd let_go), and in
## long-way-home@4 the solid front bed, which its partner walks behind.
const Index = preload("res://content/chapters/index.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const Catalog = preload("res://services/home_keepsake_catalog.gd")
const HardMode = preload("res://services/hard_mode.gd")
const Unlocks = preload("res://services/chapter_unlocks.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const LongWayHomeV4 = preload("res://core/journey/long_way_home_v4_catalog.gd")
const SoloRunWaiting = preload("res://services/solo_run_waiting.gd")
const VERSIONS := {"high-and-low@2": "high-and-low@3", "conservatory@2": "conservatory@3", "long-way-home@3": "long-way-home@4", "the-wishing-well@2": "the-wishing-well@3"}
## What a new version's descriptor may say differently from the old one's.
const OWN := ["key", "version_of", "released", "definition", "block_source", "scene", "local_path", "server", "home_keepsake"]
var checks := 0
var failures := 0

func _initialize() -> void:
	for old: String in VERSIONS:
		_offered(old, VERSIONS[old])
		_same_level(old, VERSIONS[old])
		_kept(old, VERSIONS[old])
		_waiting_run(old, VERSIONS[old])
	print("CHAPTER VERSIONS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)
	print("FAIL: " + message)

func _offered(old: String, new: String) -> void:
	_check(new in Registry.offered_keys() and not old in Registry.offered_keys() and old in Registry.keys(), "%s is offered in %s's place, which stays playable" % [new, old])
	_check(Registry.latest_key(old) == new and Registry.latest_key(new) == new and Index.newest(old) == new, "%s's level is now %s" % [old, new])
	_check(new in Unlocks.chain() and not old in Unlocks.chain() and Unlocks.chain_key(old) == new, "The level order holds %s once" % new)
	_check(new in HardMode.eligible_keys() and not old in HardMode.eligible_keys(), "Hard is offered on %s" % new)
	_check(new in Catalog.CHAPTERS and not old in Catalog.CHAPTERS and old in Catalog.SOURCES, "%s's keepsake is the level's one" % new)

func _same_level(old: String, new: String) -> void:
	var before := Index.data(old)
	var after := Index.data(new)
	for field: String in after:
		if field not in OWN: _check(Canonical.same(after[field], before.get(field)), "%s changes no %s" % [new, field])
	var was := Registry.definition(old).duplicate(true)
	var now := Registry.definition(new).duplicate(true)
	if new == "the-wishing-well@3": now = _well_as_before(now)
	else: _check(int(now.get(OpenTurns.LET_GO, 0)) == OpenTurns.LET_GO_TICKS and not was.has(OpenTurns.LET_GO), "Only %s lets crossings go" % new)
	for level: Dictionary in [was, now]:
		level.erase("version")
		level.erase(OpenTurns.LET_GO)
		for stage: Dictionary in level.stages:
			stage.erase("entry_latch_routes")
			stage.gates = stage.gates.filter(func(gate: Dictionary) -> bool: return gate.route_id != "balcony-hatch")
	if new == "long-way-home@4":
		_check(not was.has("obstacles") and Canonical.same(now.obstacles, [LongWayHomeV4.FRONT_BED]), "%s adds only the front bed" % new)
		now.erase("obstacles")
		for point: Array in was.stages[1].receiver_route_cm:
			if int(point[1]) == 272: point[1] = 224
	_check(Canonical.same(was, now), "%s is %s in every other way" % [new, old])

## What the old version earned is the level's: places, the hard gate, its board and its journal.
func _kept(old: String, new: String) -> void:
	var places := Catalog.chapter_places(old)
	_check(not places.is_empty() and places == Catalog.chapter_places(new), "%s's stages earn the places of %s" % [old, new])
	for key: String in [old, new]: _check(HardMode.unlocked({new: {"solo": true, "friend": false}}, key), "A level finished on either version opens Hard on %s" % key)
	var hard := HardMode.new("user://chapter-versions-%s.json" % old)
	hard.adopt({old: {"solo": true, "together": false}})
	_check(hard.completed(new, HardMode.SOLO) and hard.completed(old, HardMode.SOLO) and hard.marks().keys() == [new], "A Hard mark won on %s is %s's" % [old, new])
	_check(Runs.chapter_of(Runs.board_key(old)) == old and Runs.chapter_of(Runs.board_key(new)) == new and Runs.board_key(old) != Runs.board_key(new), "%s has its own board beside %s's" % [new, old])

## A run under way on the old version is opened from the level's card until it is
## finished or the new version has a journal of its own.
func _waiting_run(old: String, new: String) -> void:
	for mode: String in [SoloRunWaiting.NORMAL, SoloRunWaiting.HARD]:
		var paths := {}
		for key: String in [old, new]: paths[key] = HardMode.journal_path(key) if mode == SoloRunWaiting.HARD else Registry.local_path(key)
		_check(paths[old] != paths[new] and SoloRunWaiting.version_of_run(new, mode) == new, "%s opens itself with no run waiting (%s)" % [new, mode])
		_write(paths[old], 1)
		_check(SoloRunWaiting.version_of_run(new, mode) == old, "A run waiting on %s is the one the card opens (%s)" % [old, mode])
		if mode == SoloRunWaiting.NORMAL: _check(Unlocks.touched().has(new), "A journal of %s keeps its level open" % old)
		_write(paths[old], 2)
		_check(SoloRunWaiting.version_of_run(new, mode) == new, "Once %s is finished the card opens %s (%s)" % [old, new, mode])
		_write(paths[old], 1)
		_write(paths[new], 0)
		_check(SoloRunWaiting.version_of_run(new, mode) == new, "Once started, %s is the one the card opens (%s)" % [new, mode])
		for key: String in paths: DirAccess.remove_absolute(paths[key])

func _write(path: String, stages: int) -> void:
	var pairs: Array = []
	for index in range(stages): pairs.append({"stage": index})
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"relay": {"pairs": pairs, "a": {}, "draft": {}}}))
	file.close()

## the-wishing-well@3 with @2's one way more out of the well: the only rule it changes is what holds the bridge.
func _well_as_before(now: Dictionary) -> Dictionary:
	var bridge: Array = now.stages[0].gates.filter(func(gate: Dictionary) -> bool: return gate.route_id == "well-ladder")
	var walk: Array = now.stages[0].gates.filter(func(gate: Dictionary) -> bool: return gate.route_id == "rope-walk")
	_check(bridge.size() == 1 and walk.size() == 1 and Canonical.same(bridge[0].when, walk[0].when) and not bridge[0].when.is_empty(), "The bridge out of the well comes down with the rope-walk")
	now.stages[0].gates.erase(bridge[0])
	now.stages[0].gates.append({"route_id": "well-ladder"})
	return now
