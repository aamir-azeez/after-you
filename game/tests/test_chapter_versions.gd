extends SceneTree
## A published level's new version takes over from the one before it ("version_of",
## content/chapters/index.gd): every surface offers only the new one, everything a
## player made on the old one still counts and still plays, and the two differ only
## in the rules that let crossings go (core/physical/open_turns.gd let_go) and that
## make pips bonk (core/physical/pip_contact.gd).
const Index = preload("res://content/chapters/index.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")
const Catalog = preload("res://services/home_keepsake_catalog.gd")
const HardMode = preload("res://services/hard_mode.gd")
const Unlocks = preload("res://services/chapter_unlocks.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const SoloRunWaiting = preload("res://services/solo_run_waiting.gd")
const VERSIONS := {"high-and-low@2": "high-and-low@3", "conservatory@2": "conservatory@3", "long-way-home@3": "long-way-home@4",
	"first-steps@2": "first-steps@3", "relay-isles@3": "relay-isles@4", "rolling-home@2": "rolling-home@3", "a-house-for-two@2": "a-house-for-two@3",
	"the-wishing-well@2": "the-wishing-well@3", "sleeping-lighthouse@3": "sleeping-lighthouse@4", "turn-of-the-tide@3": "turn-of-the-tide@4", "the-falls@1": "the-falls@2", "fog-marsh@1": "fog-marsh@2"}
## The versions that also let their crossings go.
const LETS_GO := ["high-and-low@3", "conservatory@3", "long-way-home@4"]
## What a new version's descriptor may say differently from the old one's.
const OWN := ["key", "version_of", "released", "definition", "scene", "local_path", "server", "home_keepsake", "block_source"]
var checks := 0
var failures := 0

func _initialize() -> void:
	for old: String in VERSIONS:
		_offered(old, VERSIONS[old])
		_same_level(old, VERSIONS[old])
		_kept(old, VERSIONS[old])
		_waiting_run(old, VERSIONS[old])
	for key: String in [Registry.RELAY, Registry.FIRST_STEPS, Registry.LIGHTHOUSE]: _check(Registry.latest_key(key) == key, "The registry names the version on offer (%s)" % key)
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
	_check(int(now.get(OpenTurns.LET_GO, 0)) == (OpenTurns.LET_GO_TICKS if new in LETS_GO else 0) and not was.has(OpenTurns.LET_GO), "Only %s may let crossings go" % new)
	_check(PipContact.pinned(now) and not PipContact.pinned(was), "Pips bonk on %s and pass through each other on %s" % [new, old])
	for level: Dictionary in [was, now]:
		level.erase("version")
		level.erase(OpenTurns.LET_GO)
		level.erase(PipContact.FIELD)
		for stage: Dictionary in level.stages:
			stage.erase("entry_latch_routes")
			stage.gates = stage.gates.filter(func(gate: Dictionary) -> bool: return gate.route_id != "balcony-hatch")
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
		_write(paths[old], Registry.definition(old).stages.size())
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
