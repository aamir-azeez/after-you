extends SceneTree
## Golden G2: every pinned chapter's committed fixture chain, re-simulated
## through the engine the registry names. Each stage replays every recorded
## turn in order (a from the stage's checkpoint, each later turn over the one
## before it with the stage's earlier turns as its chain, tests/chapter_chain.gd)
## and derives the stage's checkpoint from them. Pins recording, state and
## checkpoint hashes, outcomes, the final snapshot digest and the per-tick event
## log of every turn, and checks each recording and checkpoint re-exports
## byte-for-byte in canonical form.
## The chapters are split over three suites (SUITES) to stay well inside CI's
## 120 s limit; each suite has its own golden, tests/fixtures/golden/<suite>.json.
## See tests/golden_support.gd to regenerate after an intended change.
const Golden = preload("res://tests/golden_support.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const ChapterChain = preload("res://tests/chapter_chain.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
## Every pinned chapter runs in exactly one suite; a newly pinned chapter must
## be added to one of them (this suite checks the split).
const SUITES := {
	"replay_golden": ["first-steps@2", "first-steps@3", "relay-isles@3", "relay-isles@4", "sleeping-lighthouse@3", "sleeping-lighthouse@4"],
	"replay_golden_physical": ["high-and-low@2", "high-and-low@3", "rolling-home@2", "rolling-home@3", "a-house-for-two@2", "a-house-for-two@3", "the-wishing-well@2", "the-wishing-well@3", "the-falls@1", "the-falls@2"],
	"replay_golden_journey": ["conservatory@2", "conservatory@3", "long-way-home@3", "long-way-home@4", "turn-of-the-tide@3", "turn-of-the-tide@4", "fog-marsh@1", "fog-marsh@2"],
}
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _suite() -> String:
	return "replay_golden"

func _run() -> void:
	var started := Time.get_ticks_msec()
	var suite := _suite()
	if suite == "replay_golden": _check_split()
	var chapters: Dictionary = {}
	for key: String in SUITES.get(suite, []):
		var chapter_started := Time.get_ticks_msec()
		if _check(key in Golden.GOLDEN_KEYS, "Replay golden suites list only pinned chapters: " + key): chapters[key] = _chapter(key)
		print("%s %s %d ms" % [suite, key, Time.get_ticks_msec() - chapter_started])
	var golden := suite + ".json"
	var result := Golden.check(golden, {"chapters": chapters})
	for message: String in result.messages:
		push_error(message)
	_check(result.ok, "Replay chains match golden " + golden)
	print("%s time %d ms" % [suite, Time.get_ticks_msec() - started])
	print("%s: %d checks, %d failures" % [suite.to_upper().replace("_", " "), checks, failures])
	quit(1 if failures else 0)

func _check_split() -> void:
	var counted: Dictionary = {}
	for suite: String in SUITES:
		for key: String in SUITES[suite]:
			counted[key] = int(counted.get(key, 0)) + 1
	for key: String in Golden.GOLDEN_KEYS:
		_check(counted.get(key, 0) == 1, "Pinned chapter %s runs in exactly one replay golden suite (SUITES in tests/test_replay_golden.gd)" % key)
	for key: String in counted:
		_check(key in Golden.GOLDEN_KEYS, "Replay golden suites list only pinned chapters: " + key)

## {"engine", "chains": {"rules<N>": {...}}, "events"}: the chapter's one
## recorded chain, named by the rules its turns play by.
func _chapter(key: String) -> Dictionary:
	var engine: Script = Registry.simulation_script(key)
	var result := {"engine": engine.resource_path, "chains": {}, "events": []}
	var chain := _read_chain(key)
	if chain.is_empty(): return result
	var level: Dictionary = chain.definition
	var seen: Dictionary = {}
	var start: Dictionary = chain.checkpoints[0]
	var checkpoint := start
	var stages: Array = []
	for index in range(chain.pairs.size()):
		var stage_id := str(level.stages[index].id)
		var turns: Array = chain.pairs[index].turns
		var label := "%s stage %s" % [key, stage_id]
		var replays: Dictionary = {}
		for turn in range(turns.size()):
			var record: Dictionary = turns[turn]
			var prior: Dictionary = turns[turn - 1] if turn > 0 else {}
			var earlier: Array = turns.slice(0, turn - 1) if turn > 1 else []
			var letter: String = OpenTurns.LETTERS[turn]
			# The static verifier runs on the first stage's later turns; derive_checkpoint verifies every turn.
			replays[letter] = _replay(key, level, engine, stage_id, checkpoint, record, prior, earlier, "%s %s" % [label, letter], seen, index == 0 and turn > 0)
		var passes: Array = turns.slice(1, turns.size() - 1)
		var derived: Dictionary = engine.derive_checkpoint(level, checkpoint, turns[0], turns[-1], passes)
		if not _check(derived.get("valid", false), "Turns derive their checkpoint: " + label + " " + str(derived.get("error", ""))): break
		var next: Dictionary = derived.checkpoint
		var expected: Dictionary = chain.checkpoints[index + 1]
		var matches := not expected.is_empty() and _canonical_text(next) == _canonical_text(expected)
		_check(matches, "Derived checkpoint re-exports the fixture byte-for-byte: " + label)
		_check(Canonical.same(Registry.previous_checkpoint(key, next), checkpoint), "Registry names the proof's previous checkpoint: " + label)
		stages.append({"stage_id": stage_id, "turns": replays, "checkpoint_hash": str(next.checkpoint_hash),
			"checkpoint_stage_index": next.stage_index, "next_stage_id": str(next.get("next_stage_id", "")),
			"next_first_slot": str(next.get(OpenTurns.NEXT_FIRST_SLOT, "")), "checkpoint_matches_fixture": matches})
		checkpoint = next
	_check(not chain.final.is_empty() and _canonical_text(checkpoint) == _canonical_text(chain.final), "Chain ends on the published final checkpoint: " + key)
	var rules := "rules%d" % int(chain.pairs[0].a.get("simulation_version", Registry.preferred_rules(key)))
	result.chains[rules] = {"initial_checkpoint_hash": str(start.get("checkpoint_hash", "")), "stages": stages,
		"final_checkpoint_hash": str(checkpoint.get("checkpoint_hash", "")), "final_typed_digest": Golden.typed_digest(checkpoint)}
	var names := seen.keys()
	names.sort()
	result.events = names
	return result

## tests/chapter_chain.gd's read plus the published final checkpoint, or {}
## when a fixture is missing.
func _read_chain(key: String) -> Dictionary:
	var level := Registry.definition(key)
	var names := Golden.fixture_prefixes(key)
	if not _check(not level.is_empty() and not names.is_empty(), "Pinned chapter is registered with a fixture folder: " + key): return {}
	# Every stage needs a first turn and a later one before the chain reader indexes them.
	for stage: Dictionary in level.stages:
		var prefix: String = names.stages + str(stage.id) + "-"
		if not _check(not Golden.fixture(prefix + "a.json").is_empty() and not Golden.fixture(prefix + "b.json").is_empty(), "Stage has recorded turns: %s %s" % [key, stage.id]): return {}
	var chain := ChapterChain.read(key)
	chain.final = Golden.fixture(names.chapter + "final-checkpoint.json")
	var registry_start := Registry.initial_checkpoint(key)
	if not _check(not chain.checkpoints[0].is_empty() and _canonical_text(chain.checkpoints[0]) == _canonical_text(registry_start), "Fixture chain starts at the registry's initial checkpoint: " + key): return {}
	_check(chain.checkpoints.all(func(item: Dictionary) -> bool: return not item.is_empty()), "Every stage has its fixture checkpoint: " + key)
	return chain

func _replay(key: String, level: Dictionary, engine: Script, stage_id: String, checkpoint: Dictionary, record: Dictionary, prior: Dictionary, earlier: Array, label: String, seen: Dictionary, verify: bool) -> Dictionary:
	if verify:
		var verified: Dictionary = engine.verify_recording(level, record, checkpoint, prior, earlier)
		_check(verified.get("valid", false), "Fixture recording verifies through the registry engine: %s %s" % [label, verified.get("error", "")])
	_check(str(record.get("stage_id", "")) == stage_id, "Fixture turn belongs to its stage: " + label)
	var sim: RefCounted = engine.new()
	sim.catch_assistance = bool(record.get("catch_assistance", true))
	var role := "a" if prior.is_empty() else "b"
	var reset := Registry.reset_simulation(sim, key, level, stage_id, checkpoint, prior, role, record, earlier)
	if not _check(reset, "Registry reset accepts the fixture: %s %s" % [label, sim.get("error")]): return {"reset": false}
	return _drive(sim, engine.expand_recording_inputs(record), record, label, seen)

## Steps the inputs, pinning intermediate hashes, events and the export.
func _drive(sim: RefCounted, frames: Array, record: Dictionary, label: String, seen: Dictionary) -> Dictionary:
	var expected_checks: Dictionary = {}
	for item: Dictionary in record.get("replay_checks", []):
		expected_checks[int(item.tick)] = str(item.state_hash)
	var matched := 0
	var mismatched := 0
	var event_log: Array = []
	var counts: Dictionary = {}
	for frame: Dictionary in frames:
		var state: Dictionary = sim.step(frame)
		var tick := int(sim.tick)
		if expected_checks.has(tick):
			if sim.state_hash() == expected_checks[tick]: matched += 1
			else: mismatched += 1
		var events: Array = state.get("events", [])
		if events.is_empty(): continue
		event_log.append([int(state.get("tick", tick)), events.duplicate()])
		for event: Variant in events:
			counts[str(event)] = int(counts.get(str(event), 0)) + 1
			seen[str(event)] = true
	_check(mismatched == 0 and matched == expected_checks.size(), "Every recorded intermediate state hash replays: " + label)
	var exported: Dictionary = sim.export_recording()
	var exact := _canonical_text(exported) == _canonical_text(record)
	_check(exact, "Replay re-exports the fixture byte-for-byte in canonical form: " + label)
	var round_trip: Variant = JSON.parse_string(JSON.stringify(exported))
	_check(round_trip is Dictionary and _canonical_text(round_trip) == _canonical_text(exported), "Exported recording survives serialise and parse unchanged: " + label)
	var snapshot: Dictionary = sim.snapshot()
	_check(str(sim.error).is_empty(), "Replay ends without an engine error: " + label)
	return {"recording_hash": str(exported.get("recording_hash", "")), "fixture_recording_hash": str(record.get("recording_hash", "")),
		"final_state_hash": str(sim.state_hash()), "simulation_version": exported.get("simulation_version", null),
		"duration_ticks": int(sim.tick), "completed": bool(sim.complete), "finished": bool(sim.finished), "passed": bool(sim.get("passed")),
		"can_commit": bool(snapshot.get("can_commit", false)), "outcome": exported.get("outcome", null),
		"replay_checks": expected_checks.size(), "exact_reexport": exact,
		"final_snapshot_digest": Canonical.digest(snapshot), "final_snapshot_typed_digest": Golden.typed_digest(snapshot),
		"events_digest": Canonical.digest(event_log), "event_counts": counts}

func _canonical_text(value: Variant) -> String:
	return JSON.stringify(Canonical.normalized(value))
