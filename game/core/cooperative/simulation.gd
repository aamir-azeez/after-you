class_name AfterYouCooperativeSimulation
extends "res://core/physical/runtime.gd"
## Published simulation6 facade. Catalog, version, errors and serialized state
## remain pinned here while the implementation is shared with later facades.
const Catalog = preload("res://core/cooperative/stage_catalog.gd")
const Proof = preload("res://core/physical/two_pair_proof.gd")
const CURRENT_SIMULATION_VERSION := 6
const COMFORT_VERSION := 8
## Comfort rules under a new number. A chapter opts in through its pinned
## definition ("simulation_version": 9); it then accepts no other rules, and no
## earlier chapter accepts them. Older clients never advertised 9, so the server
## refuses them before they take a seat in such a room.
const COMFORT_ALIAS_VERSION := 9
## Open controls (runtime.gd OPEN_RULES_VERSION, 12): the comfort rules with a
## pad held by either pip and every lever worked by either. Only a definition
## that pins 12 plays them. A stage then completes only with every one of its
## levers on, as the server's checkpoint asks of every cooperative stage.
## Open turns (18) ask no such thing: both pips at the goal is the whole
## finish (core/physical/open_turns.gd), on the server too. 21 is 18 with the
## shared ball (runtime.gd _shared_ball), for a level with a ball.

func _open_controls() -> bool:
	return simulation_version in [OPEN_RULES_VERSION, OpenControls.OPEN_TURNS_RULES_VERSION, OpenControls.SHARED_BALL_RULES_VERSION, OpenControls.BONK_TURNS_RULES_VERSION, OpenControls.BONK_BALL_RULES_VERSION]

func _may_complete() -> bool:
	if not _open_controls() or _open_turns(): return true
	for lever: Dictionary in stage.get("levers", []):
		if not bool(_mechanisms.levers.get(lever.id, false)): return false
	return true

## Open turns (18): a stage keeps open past its end only the crossings its
## gates hold on the end state, not one the closing pip merely stood on (a
## comfort entry): either pip may play the closing turn, so what it happened
## to walk last must not open the next stage. Earlier rules keep them all.
## The shared ball (21) carries none into the next stage but a crossing its ball
## must still come over there (stage_catalog.gd carried_crossings).
func _kept_open(route_id: String) -> bool:
	if not _open_turns(): return super._kept_open(route_id)
	if _shared_ball() and str(stage.id) != str(level.stages[-1].id):
		var floors: Array = Catalog.carried_crossings(level, str(stage.id)).get(route_id, [])
		return level.props.any(func(prop: Dictionary) -> bool: return str(_mechanisms.props[prop.id].surface_id) in floors)
	for gate: Dictionary in stage.get("gates", []):
		if str(gate.route_id) == route_id and _gate_open(gate): return true
	return false

## A level whose crossings let go (_lets_go) does it as every journey level on open
## turns does: a warning, a grace, then shut. High and Low@2 plays as published.
func _closes_slowly() -> bool:
	return _lets_go()

func reset(definition: Dictionary, stage_id: String, checkpoint: Dictionary, prior_a: Dictionary = {}, current_role: String = "a", rules_version: int = 0, chain: Array = []) -> bool:
	if rules_version == 0:
		rules_version = _record_version(prior_a) if current_role == "b" else _checkpoint_version(checkpoint, definition)
	if not rules_allowed(definition, rules_version):
		error = "Unsupported recording version."
		return false
	simulation_version = rules_version
	if current_role == "b" and prior_a.get("simulation_version") != rules_version:
		error = "Unsupported recording version."
		return false
	return super.reset(definition, stage_id, checkpoint, prior_a, current_role, rules_version, chain)

func _new_simulation() -> RefCounted:
	return AfterYouCooperativeSimulation.new()

func _proof_engine() -> RefCounted:
	return _proof(simulation_version)

static func _proof(version: int = CURRENT_SIMULATION_VERSION) -> RefCounted:
	return Proof.new(Catalog, AfterYouCooperativeSimulation, version, CURRENT_SIMULATION_VERSION)

## The only rules this definition may replay: its own pin, or the published 6/8.
static func rules_allowed(definition: Dictionary, rules_version: int) -> bool:
	var pinned := pinned_rules(definition)
	return (rules_version in OpenControls.played(pinned) if pinned > 0 else rules_version in [CURRENT_SIMULATION_VERSION, COMFORT_VERSION]) and turn_limits_valid(definition, rules_version)

static func pinned_rules(definition: Dictionary) -> int:
	var declared: Variant = definition.get("simulation_version")
	return int(declared) if (declared is int or declared is float) and int(declared) >= COMFORT_ALIAS_VERSION else 0

static func _record_version(record: Dictionary) -> int:
	# JSON numbers arrive as floats; Array membership would not match them.
	var declared: Variant = record.get("simulation_version")
	if declared is int or declared is float:
		if int(declared) in OpenControls.BONK_RULES: return int(declared)
		if declared == COMFORT_VERSION: return COMFORT_VERSION
		if declared == COMFORT_ALIAS_VERSION: return COMFORT_ALIAS_VERSION
		if declared == OPEN_RULES_VERSION: return OPEN_RULES_VERSION
		if declared == OpenControls.OPEN_TURNS_RULES_VERSION: return OpenControls.OPEN_TURNS_RULES_VERSION
		if declared == OpenControls.SHARED_BALL_RULES_VERSION: return OpenControls.SHARED_BALL_RULES_VERSION
	return CURRENT_SIMULATION_VERSION

static func _checkpoint_version(checkpoint: Dictionary, definition: Dictionary = {}) -> int:
	var proof: Variant = checkpoint.get("proof", {})
	if proof is Dictionary and proof.get("a", {}) is Dictionary and not proof.get("a", {}).is_empty(): return _record_version(proof.a)
	# Open turns nest a stage's turns as a list (core/physical/open_turns.gd).
	if proof is Dictionary and proof.get("turns") is Array and not proof.turns.is_empty() and proof.turns[0] is Dictionary: return _record_version(proof.turns[0])
	var pinned := pinned_rules(definition)
	return pinned if pinned > 0 else CURRENT_SIMULATION_VERSION

## `chain`: open turns only, the stage's turns before `prior_a`, oldest first.
static func verify_recording(definition: Dictionary, record: Dictionary, checkpoint: Dictionary, prior_a: Dictionary = {}, chain: Array = []) -> Dictionary:
	return _proof(_record_version(record)).verify_recording(definition, record, checkpoint, prior_a, chain)

static func _verify_raw(definition: Dictionary, record: Dictionary, checkpoint: Dictionary, prior_a: Dictionary) -> Dictionary:
	return _proof(_record_version(record))._verify_raw(definition, record, checkpoint, prior_a)

static func recording_error(definition: Dictionary, record: Dictionary, checkpoint: Dictionary) -> String:
	return _proof(_record_version(record)).recording_error(definition, record, checkpoint)

static func verify_checkpoint(definition: Dictionary, checkpoint: Dictionary) -> Dictionary:
	return _proof(_checkpoint_version(checkpoint, definition)).verify_checkpoint(definition, checkpoint)

static func _verify_checkpoint(definition: Dictionary, checkpoint: Dictionary, depth: int) -> Dictionary:
	return _proof(_checkpoint_version(checkpoint, definition))._verify_checkpoint(definition, checkpoint, depth)

## `passes`: open turns only, the stage's turns between `first` and `second`.
static func derive_checkpoint(definition: Dictionary, previous: Dictionary, first: Dictionary, second: Dictionary, passes: Array = []) -> Dictionary:
	return _proof(_record_version(first)).derive_checkpoint(definition, previous, first, second, passes)

static func _verify_pair(definition: Dictionary, previous: Dictionary, first: Dictionary, second: Dictionary) -> Dictionary:
	return _proof(_record_version(first))._verify_pair(definition, previous, first, second)

static func _build_checkpoint(definition: Dictionary, previous: Dictionary, first: Dictionary, second: Dictionary, state: Dictionary) -> Dictionary:
	return _proof(_record_version(first))._build_checkpoint(definition, previous, first, second, state)

static func _exact_keys(value: Dictionary, expected: Array) -> bool:
	return _proof()._exact_keys(value, expected)

static func _integer(value: Variant) -> bool:
	return _proof()._integer(value)

static func _hash(value: Variant) -> bool:
	return _proof()._hash(value)

static func _invalid(reason: String) -> Dictionary:
	return _proof()._invalid(reason)
