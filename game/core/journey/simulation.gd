class_name AfterYouJourneySimulation
extends "res://core/physical/runtime.gd"
## A separate sealed ruleset. Published simulation6 never selects this facade.
const Catalog = preload("res://core/journey/stage_catalog.gd")
const Proof = preload("res://core/physical/two_pair_proof.gd")
const Seven = preload("res://core/journey/seven_mechanisms.gd")
const LightPieces = preload("res://core/physical/light_pieces.gd")
const BeamField = preload("res://core/beam_field.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
const Swings = preload("res://core/physical/swings.gd")
const CURRENT_SIMULATION_VERSION := 7
const COMFORT_VERSION := 8
## Comfort rules under a new number, as in the cooperative ruleset. Only a
## definition that declares it ("simulation_version": 9) plays it, and it then
## plays nothing else; 7 and 8 stay exactly as published.
const COMFORT_ALIAS_VERSION := 9
## Tide rules: comfort rules (8 and 9) where nothing stays open because it once
## was. A crossing whose gate stops holding stays walkable for the
## definition's "closing_ticks", then shuts; a spirit standing on a shut
## crossing then drowns and the turn ends there. A completed stage keeps no
## routes for the next one. Only a definition that pins 10 plays them.
## A stepping stone its water leaves standing too tall (stage_catalog.gd
## tall_stones) drowns no one: a spirit on it as it shuts stays up there, one
## that walks off it or onto it falls, and the turn ends as a drowning does.
const TIDE_RULES_VERSION := 10
## Open controls (core/physical/open_controls.gd): the comfort rules (9) with
## open controls are 12, the tide rules (10) with open controls 13. Only a
## definition that pins one plays it; every other number keeps owner rules
## exactly as published.
const OPEN_TIDE_RULES_VERSION := OpenControls.OPEN_TIDE_RULES_VERSION
const TIDE_RULES := OpenControls.TIDE_RULES
const OPEN_RULES := OpenControls.OPEN_RULES
## What a drowned, fallen or dropped turn says is runtime.gd's DROWNED_YOU,
## DROWNED_FRIEND, FELL_YOU, FELL_FRIEND, DROPPED_YOU, DROPPED_FRIEND and FLOATED.
## A turn that would end with a spirit left high on a stone.
const LEFT_HIGH := "A pip is stuck up on the stones."
const IN_FLIGHT := "Wait until you land."
var _entry_latches: Dictionary = {}
## Tide rules: slot -> where that spirit stood, left high on a stone, as the
## last tick ended. (Who drowned or fell is runtime.gd's _drowned, with
## "fell": true when it fell off a stone left high instead.)
var _high: Dictionary = {}
var _ready_branch := ""
## The pieces rules' carried items and currents (core/physical/carried_items.gd),
## set at reset: whether they play, the items in order, the crossings that
## need both hands and each item's last leg ("control=value": it takes no
## other leg on that wheel value until the wheel turns or a pip handles it).
var _carrying := false
var _item_order: Array = []
var _hands: Dictionary = {}
var _legs_taken: Dictionary = {}
## The pieces rules' throws (carried_items.gd), set at reset: the stage's throws by
## id, and each item in flight: {"throw": its id, "from": {x, z, height},
## "left": ticks}.
var _throws: Dictionary = {}
var _flights: Dictionary = {}
## Each wound leg's carrier (a bucket or sack lift) by its start spot: how far
## along its path it is, in ticks, from 0 at the start to _hoist_ticks at the
## end (CarriedItems.hoist_ticks, set at reset).
var _hoists: Dictionary = {}
var _hoist_ticks: Dictionary = {}
var _optics: Dictionary = {"segments":[],"signals":{}}
## The overrides _optics was traced with (null: none yet); BeamField is pure, so
## the beams are only traced again when they change.
var _optics_overrides: Variant = null
## Fixed once a reset sets the level and stage (_reset_mechanics): every
## bridge and stair in order, and each gate's route with its condition (null
## when it has none, which always holds). _refresh_routes runs three times a
## tick, so it reads these instead of building them again.
var _route_defs: Array = []
var _gate_plan: Array = []
## The pieces rules (core/physical/pieces_rules.gd), fixed at reset: the stage's
## platforms as [platform, [stop bridges], whether it is a lift], every stop id
## with its platform's place in that list, the sinking stones, and each pip's
## surface as the tick began (who stepped onto a stone last).
var _platforms: Array = []
var _stops: Dictionary = {}
## The pieces rules: each deck still on its way to the stop its platform
## stands at, by platform id: {"from": [x, z, height] cm where it set off,
## "done": ticks travelled, "ticks": the whole way} (PiecesRules.deck_ticks).
## A deck at its stop has none. A cabin on a wheel's rim keeps its ride round it instead (PiecesRules.rim_ride).
var _decks: Dictionary = {}
## The pieces rules' wheel ride cars (PiecesRules, a platform's "tips"), by
## platform id, each {"stay": ticks a pip has stood on the car at rest at its
## top, "over": ticks the wheel has carried it on over the top}. A car with
## nobody on it at the top has none (world state).
var _tips: Dictionary = {}
var _sinking: Array = []
var _surfaces_before: Dictionary = {}
## The pieces rules' swings (core/physical/swings.gd), set at reset: the
## stage's swings in order, each one's beat counter by id (world state), and
## whether its brake held this tick (for the screen).
var _swing_plan: Array = []
var _swing_counts: Dictionary = {}
var _swing_braked: Dictionary = {}
## Low gravity: how high each pip was as the tick began.
var _low_was: Dictionary = {}
var _low_bumped := false

func _init() -> void:
	simulation_version = CURRENT_SIMULATION_VERSION

func reset(definition: Dictionary, stage_id: String, checkpoint: Dictionary, prior_a: Dictionary = {}, current_role: String = "a", rules_version: int = 0, chain: Array = []) -> bool:
	if rules_version == 0:
		rules_version = _record_version(prior_a) if current_role == "b" else _checkpoint_version(checkpoint, definition)
	if not rules_allowed(definition, rules_version) or (current_role == "b" and prior_a.get("simulation_version") != rules_version):
		error = "Unsupported recording version."
		return false
	simulation_version = rules_version
	return super.reset(definition, stage_id, checkpoint, prior_a, current_role, rules_version, chain)

func _schema_version() -> int:
	return CURRENT_SIMULATION_VERSION

func _new_simulation() -> RefCounted:
	return AfterYouJourneySimulation.new()

func _proof_engine() -> RefCounted:
	return _proof(simulation_version)

static func _proof(version: int = CURRENT_SIMULATION_VERSION) -> RefCounted:
	return Proof.new(Catalog, AfterYouJourneySimulation, version, CURRENT_SIMULATION_VERSION)

static func rules_allowed(definition: Dictionary, rules_version: int) -> bool:
	var pinned := pinned_rules(definition)
	return (rules_version in OpenControls.played(pinned) if pinned > 0 else rules_version in [CURRENT_SIMULATION_VERSION, COMFORT_VERSION]) and turn_limits_valid(definition, rules_version)

static func pinned_rules(definition: Dictionary) -> int:
	var declared: Variant = definition.get("simulation_version")
	return int(declared) if (declared is int or declared is float) and int(declared) >= COMFORT_ALIAS_VERSION else 0

static func _record_version(record: Dictionary) -> int:
	# JSON numbers arrive as floats.
	var declared: Variant = record.get("simulation_version")
	if declared is int or declared is float:
		if int(declared) in OpenControls.BONK_RULES: return int(declared)
		if declared == COMFORT_VERSION: return COMFORT_VERSION
		if declared == COMFORT_ALIAS_VERSION: return COMFORT_ALIAS_VERSION
		if declared == TIDE_RULES_VERSION: return TIDE_RULES_VERSION
		if declared == OPEN_RULES_VERSION: return OPEN_RULES_VERSION
		if declared == OPEN_TIDE_RULES_VERSION: return OPEN_TIDE_RULES_VERSION
		if declared == OpenControls.OPEN_TURNS_RULES_VERSION: return OpenControls.OPEN_TURNS_RULES_VERSION
		if declared == OpenControls.OPEN_TURNS_TIDE_RULES_VERSION: return OpenControls.OPEN_TURNS_TIDE_RULES_VERSION
		if declared == OpenControls.PIECES_RULES_VERSION: return OpenControls.PIECES_RULES_VERSION
	return CURRENT_SIMULATION_VERSION

static func _checkpoint_version(checkpoint: Dictionary, definition: Dictionary = {}) -> int:
	var proof: Variant = checkpoint.get("proof", {})
	if proof is Dictionary and proof.get("a", {}) is Dictionary and not proof.get("a", {}).is_empty(): return _record_version(proof.a)
	# Open turns nest a stage's turns as a list (open_turns.gd).
	if proof is Dictionary and proof.get("turns") is Array and not proof.turns.is_empty() and proof.turns[0] is Dictionary: return _record_version(proof.turns[0])
	var pinned := pinned_rules(definition)
	return pinned if pinned > 0 else CURRENT_SIMULATION_VERSION

func _reset_mechanics() -> void:
	_reset_items()
	_route_defs = level.get("bridges", []) + level.get("stairs", [])
	_gate_plan = []
	for gate: Dictionary in stage.get("gates", []):
		var when: Dictionary = gate.get("when", {})
		_gate_plan.append([gate.route_id, null if when.is_empty() else when])
		# A gate may name a drop too (cooperative/navigation.gd drop_open).
		_route_defs.append_array(level.get("drops", []).filter(func(drop: Dictionary) -> bool: return drop.id == gate.route_id))
	_entry_latches = {}
	_drowned = {}
	_high = {}
	_ready_branch = ""
	_optics = {"segments":[],"signals":{}}
	_optics_overrides = null
	_platforms = []
	_stops = {}
	_decks = {}
	_tips = {}
	_sinking = []
	_surfaces_before = {}
	_swing_plan = []
	_swing_counts = {}
	_swing_braked = {}
	if _pieces_rules():
		_swing_plan = stage.get("swings", [])
		for swing: Dictionary in _swing_plan: _swing_counts[str(swing.id)] = 0
		var bridges: Dictionary = {}
		for bridge: Dictionary in level.get("bridges", []): bridges[bridge.id] = bridge
		for platform: Dictionary in stage.get("platforms", []):
			var stops: Array = []
			for id: Variant in platform.stops:
				stops.append(bridges[str(id)])
				_stops[str(id)] = _platforms.size()
			_platforms.append([platform, stops, stops.all(func(stop: Dictionary) -> bool: return stop.rect_cm == stops[0].rect_cm)])
		for id: Variant in stage.get("sinking", []): _sinking.append(str(id))

## The pieces rules: each pip's surface as the tick began (who stepped onto a
## stone last), and each travelling deck a tick further along.
func _before_moves() -> void:
	if not _low.is_empty(): _low_was = LowGravity.places(self)
	_low_bumped = false
	if not _pieces_rules(): return
	_surfaces_before = {"p0": str(_players.p0.surface_id), "p1": str(_players.p1.surface_id)}
	for id: String in _decks.keys():
		_decks[id].done = int(_decks[id].done) + 1
		if int(_decks[id].done) >= int(_decks[id].ticks) + int(_decks[id].get("rest", 0)): _decks.erase(id)

func _advance_source() -> void:
	super._advance_source()
	# A evolves independently. Copy only its declared controls, never B's local
	# selector, shutter, entry latches, or future changed source ownership.
	# Open controls: copy a control only on a tick the memory turned it.
	var open := _open_controls()
	for control: Dictionary in stage.get("controls", []):
		if open:
			if _source_toggles.controls.has(control.id): _mechanisms.controls[control.id] = _source._mechanisms.controls[control.id]
		elif control.owner_slot == first_player_slot:
			_mechanisms.controls[control.id] = _source._mechanisms.controls[control.id]
	_ready_branch = _source._ready_branch

func _refresh_routes() -> void:
	_refresh_optics()
	var was: Dictionary = _routes.duplicate() if _closes_slowly() else {}
	for route: Dictionary in _route_defs:
		_routes[route.id] = route.id in _mechanisms.latched_bridges or bool(_entry_latches.get(route.id, false))
	var open := _open_controls()
	for gate: Array in _gate_plan:
		_routes[gate[0]] = bool(_routes.get(gate[0], false)) or gate[1] == null or Seven.predicate(gate[1], stage, _players, _mechanisms, _optics.signals, open)
	if not _platforms.is_empty(): _move_platforms(was)
	if _closes_slowly(): _close_slowly(was)

## The pieces rules: each platform stands at the one stop whose gate holds,
## or where it stood when none or several do (its first stop at the start).
## When it moves, every pip on the old stop rides along to the same spot on
## the new one, both pips alike, and so does every item put down on it, while
## the deck sets off from wherever it is (_decks). A swing span ("pivot_cm")
## turns them about its post instead, and its deck takes the turn's time. A cabin ("rim") goes round its wheel.
func _move_platforms(was: Dictionary) -> void:
	for entry: Array in _platforms:
		var stops: Array = entry[1]
		var holding: Array = stops.filter(func(stop: Dictionary) -> bool: return bool(_routes.get(stop.id, false)))
		var before: Dictionary = {}
		for stop: Dictionary in stops:
			if bool(was.get(stop.id, false)): before = stop
		var at: Dictionary = holding[0] if holding.size() == 1 else before if not before.is_empty() else holding[0] if not holding.is_empty() else stops[0]
		var turn_way := int(entry[0].get("rim", {}).get("turn", 0))
		if entry[0].get("rim", {}).has("winds"):
			turn_way = _wound(entry)
			at = stops[0] if before.is_empty() else stops[posmod(stops.find(before) + turn_way, stops.size())]
		for stop: Dictionary in stops: _routes[stop.id] = stop.id == at.id
		if before.is_empty() or before.id == at.id: continue
		var id := str(entry[0].id)
		var from := _deck_now(entry, before)
		var pivot: Array = entry[0].get("pivot_cm", [])
		var turn := PiecesRules.quarters(pivot, before.rect_cm, at.rect_cm) if not pivot.is_empty() else 0
		var ticks := PiecesRules.swing_ticks(turn) if not pivot.is_empty() else PiecesRules.deck_ticks(from, _corner(at), bool(entry[2]), int(entry[0].get("pace_cm", 0)))
		if entry[0].has("rim"): _decks[id] = PiecesRules.rim_ride(entry[0].rim, before, at, _decks.get(id, {}), turn_way)
		elif ticks > 0: _decks[id] = {"from": from, "done": 0, "ticks": ticks}
		else: _decks.erase(id)
		var rode := false
		for slot: String in ["p0", "p1"]:
			if str(_players[slot].surface_id) != str(before.id): continue
			_players[slot] = _shifted(_players[slot], before, at, pivot, turn)
			rode = true
		for item_id: String in _item_order:
			var item: Dictionary = _mechanisms.items[item_id]
			if not str(item.holder).is_empty() or str(item.surface_id) != str(before.id): continue
			_mechanisms.items[item_id] = _shifted(item, before, at, pivot, turn)
			rode = true
		if rode: _events.append("rode:" + id)

## Which way a wound wheel takes its cabin `entry` on this tick: 1 to its next stop, -1 to the one before, 0 while it is
## on its way, waits, or nobody winds it (PiecesRules, "winds").
func _wound(entry: Array) -> int:
	if _decks.has(str(entry[0].id)): return 0
	var way := 0
	for wind: Dictionary in entry[0].rim.winds:
		if Seven.predicate(wind.when, stage, _players, _mechanisms, _optics.signals, _open_controls()): way += int(wind.turn)
	return signi(way)

## Where the deck of platform `entry` stands now, [x, z, height] cm of its
## corner: on its way to stop `at` (the stop it stands at), or there.
func _deck_now(entry: Array, at: Dictionary) -> Array:
	var deck: Dictionary = _decks.get(str(entry[0].id), {})
	if entry[0].has("rim") and not deck.is_empty(): return PiecesRules.rim_deck(entry[0].rim, at, deck)
	return _corner(at) if deck.is_empty() else PiecesRules.deck_at(deck.from, _corner(at), int(deck.done), int(deck.ticks))

static func _corner(stop: Dictionary) -> Array:
	return [int(stop.rect_cm[0]), int(stop.rect_cm[1]), int(stop.height_cm)]

## The pieces rules: a pip steps between a platform's stop and anything else
## only while the deck stands within a step (Navigation.STEP_CM, as at any
## ledge) of the stop and of the floor it steps from or to, measured from
## where the deck is this tick. So riders stay on until it gets there, and no
## pip boards a deck still on its way, the live pip and the friend's replay
## alike.
func _may_step(previous: Dictionary, position: Dictionary) -> bool:
	var left := str(previous.surface_id)
	var reached := str(position.surface_id)
	if _platforms.is_empty() or left == reached: return true
	return _deck_meets(left, int(position.height)) and _deck_meets(reached, int(previous.height))

## Whether `surface`, when it is a platform's stop, has its deck there, within a
## step of `height`.
func _deck_meets(surface: String, height: int) -> bool:
	if not _stops.has(surface): return true
	var entry: Array = _platforms[int(_stops[surface])]
	# A car the wheel is carrying over the top is out of reach.
	if int(_tips.get(str(entry[0].id), {}).get("over", 0)) > 0: return false
	var stop: Dictionary = entry[1].filter(func(each: Dictionary) -> bool: return str(each.id) == surface)[0]
	# A swing span meets its floors only once it has turned all the way.
	if entry[0].has("pivot_cm"): return not _decks.has(str(entry[0].id)) and absi(int(stop.height_cm) - height) <= Navigation.STEP_CM
	var deck := _deck_now(entry, stop)
	var corner := _corner(stop)
	return absi(int(deck[0]) - int(corner[0])) <= Navigation.STEP_CM and absi(int(deck[1]) - int(corner[1])) <= Navigation.STEP_CM and absi(int(deck[2]) - height) <= Navigation.STEP_CM

## Pips bonk: the platforms carry pips, so nobody is knocked off one.
func _rides(surface: String) -> bool:
	return _stops.has(surface)

## Low gravity: a pip in the air or on a prop meets the other's body wherever they are at one height.
func _level_with(a: Dictionary, b: Dictionary) -> bool:
	if not _low.is_empty() and (LowGravity.aloft(a) or LowGravity.aloft(b)): return LowGravity.abreast(self)
	return super._level_with(a, b)

## There the live pip slips aside by itself (LowGravity.settle).
func _give_way(heading: Vector2i) -> void:
	if _low.is_empty() or not LowGravity.aloft(_players[active_slot]): super._give_way(heading)

func _make_room(frames: Dictionary) -> void:
	if _low.is_empty() or not (LowGravity.aloft(_players[active_slot]) or LowGravity.aloft(_players[memory_slot])): super._make_room(frames)

func _rides_apart(a: Dictionary, b: Dictionary) -> bool:
	if _decks.is_empty() or str(a.surface_id) == str(b.surface_id): return false
	return [a, b].any(func(pip: Dictionary) -> bool: return _stops.has(str(pip.surface_id)) and _decks.has(str(_platforms[int(_stops[str(pip.surface_id)])][0].id)))

## Pips bonk: a pip is never moved into a swing's lane.
func _safe_spot(spot: Dictionary) -> bool:
	return not _swing_plan.any(func(swing: Dictionary) -> bool: return Swings.in_lane(swing, spot))

## `player` (a pip, or an item resting loose) moved from platform stop `from`
## to the same spot on stop `to`: turned `turn` quarters about `pivot` on a
## swing span, else carried straight across.
static func _shifted(player: Dictionary, from: Dictionary, to: Dictionary, pivot: Array = [], turn: int = 0) -> Dictionary:
	var moved := player.duplicate()
	if pivot.is_empty():
		moved.x = int(player.x) - int(from.rect_cm[0]) + int(to.rect_cm[0])
		moved.z = int(player.z) - int(from.rect_cm[1]) + int(to.rect_cm[1])
	else:
		var spot := PiecesRules.turned_point(Vector2i(int(player.x), int(player.z)), pivot, turn)
		moved.x = spot.x
		moved.z = spot.y
	moved.height = int(to.height_cm)
	moved.surface_id = str(to.id)
	return moved

func _tide_rules() -> bool:
	return simulation_version in TIDE_RULES

func _open_controls() -> bool:
	return simulation_version in OPEN_RULES

func _pieces_rules() -> bool:
	return PiecesRules.on(simulation_version)

## Whether a crossing whose gate lets go keeps its floor a while first: the
## tide rules, and every open turns level (runtime.gd CLOSING_GRACE_TICKS).
func _closes_slowly() -> bool:
	return _tide_rules() or _open_turns()

## How long a closing crossing keeps its floor: under open turns the shared
## grace (runtime.gd), else the definition's "closing_ticks".
func _grace_ticks() -> int:
	return super._grace_ticks() if _open_turns() else int(level.get("closing_ticks", 0))

## The pieces rules: a platform's stop is wherever the platform stands, at once.
func _grace_of(id: String) -> int:
	return 0 if _stops.has(id) else super._grace_of(id)

## Tide rules: a spirit standing on a crossing that is now shut drowns, the
## player's own or the memory's, and the turn ends. On a stone left high it
## stays up there; walking off it, or onto it, it falls where it stood, and
## the turn ends the same way. The pieces rules first: a carrier on a
## both-hands crossing drops its item (_drop_on_hands).
func _check_hazards() -> void:
	if not _swing_plan.is_empty(): _advance_swings()
	if _tips_plan() and _drowned.is_empty(): _advance_tips()
	if _carrying and not _hands.is_empty() and _drowned.is_empty(): _drop_on_hands()
	# Low gravity: a turn whose time runs out in the air ends in a fall, never in a saved flight.
	if not _low.is_empty() and _drowned.is_empty() and tick + 1 >= duration_limit() and LowGravity.flying(_players[active_slot]): _lose_footing(active_slot, "")
	if not _tide_rules() or not _drowned.is_empty(): return
	for slot: String in ["p0", "p1"]:
		var surface := str(_players[slot].surface_id)
		var stood: Dictionary = _high.get(slot, {})
		if not _walked(slot) or not (_left_high(surface) or (not stood.is_empty() and _left_high(str(stood.surface_id)))): continue
		if not stood.is_empty(): _players[slot] = stood
		_drowned = {"slot": slot, "route": str(_players[slot].surface_id), "tick": tick, "fell": true}
		finished = true
		_events.append("fell:" + slot)
		return
	_high = {}
	for slot: String in ["p0", "p1"]:
		var surface := str(_players[slot].surface_id)
		if _left_high(surface):
			_high[slot] = _players[slot].duplicate()
		elif _routes.has(surface) and not bool(_routes[surface]):
			_drowned = {"slot": slot, "route": surface, "tick": tick}
			finished = true
			_events.append("drowned:" + slot)
			return
	# The pieces rules: a sinking stone holds one pip. The one that stepped on last
	# pushes it under (the live pip when both stepped on this tick).
	var stone := str(_players.p0.surface_id)
	if stone in _sinking and stone == str(_players.p1.surface_id):
		var slot := active_slot
		if str(_surfaces_before.get(active_slot, "")) == stone and str(_surfaces_before.get(memory_slot, "")) != stone: slot = memory_slot
		_drowned = {"slot": slot, "route": stone, "tick": tick}
		finished = true
		_events.append("sank:" + stone)
		_events.append("drowned:" + slot)
		return
	# The pieces rules: a swing across its lane knocks off a pip where it is
	# passing, p0 first, into the water or the sky (knocked_off).
	for swing: Dictionary in _swing_plan:
		var count := int(_swing_counts[str(swing.id)])
		if not Swings.sweeping(swing, count): continue
		for slot: String in ["p0", "p1"]:
			if not Swings.struck(swing, count, _players[slot]): continue
			_drowned = knocked_off({"slot": slot, "route": str(swing.lane.surface_id), "tick": tick, "swing": str(swing.id)})
			finished = true
			_events.append("knocked:" + str(swing.id))
			_events.append(("fell:" if _drowned.has("fell") else "drowned:") + slot)
			return

## The pieces rules: whether the stage has a wheel ride car that tips.
func _tips_plan() -> bool:
	return _pieces_rules() and _platforms.any(func(entry: Array) -> bool: return entry[0].has("tips"))

## The pieces rules: a wheel ride car at rest at its top (the stop its platform
## "tips" at, no deck on its way, the stop open) with a pip on it counts that
## pip's stay; PiecesRules.WHEEL_STAY_TICKS on, the wheel carries it over the
## top, which counts "over" (no pip steps off the car meanwhile, _deck_meets)
## until PiecesRules.wheel_tip_ticks, when the first pip on it (p0 first) tips
## off into the water and the turn ends as a drowning does (knocked_off). A car
## with nobody on it, on its way, or turned back (the stop no longer open) starts
## again. Ticks alone, so the live pip and a replay tip at the same tick.
func _advance_tips() -> void:
	for entry: Array in _platforms:
		var platform: Dictionary = entry[0]
		if not platform.has("tips"): continue
		var id := str(platform.id)
		var top := str(platform.tips)
		var riders: Array = ["p0", "p1"].filter(func(slot: String) -> bool: return str(_players[slot].surface_id) == top)
		if riders.is_empty() or _decks.has(id) or not bool(_routes.get(top, false)):
			_tips.erase(id)
			continue
		var tip: Dictionary = _tips.get(id, {"stay": 0, "over": 0})
		if int(tip.stay) < PiecesRules.WHEEL_STAY_TICKS: tip.stay = int(tip.stay) + 1
		else: tip.over = int(tip.over) + 1
		_tips[id] = tip
		if int(tip.over) == 1: _events.append("tipping:" + id)
		if int(tip.over) < PiecesRules.wheel_tip_ticks(): continue
		_drowned = knocked_off({"slot": str(riders[0]), "route": top, "tick": tick, "tipped": id})
		finished = true
		_events.append("tipped:" + id)
		_events.append(("fell:" if _drowned.has("fell") else "drowned:") + str(riders[0]))
		return

## The pieces rules: each swing's beat moves on a tick, unless its brake holds
## while it hangs back (core/physical/swings.gd). Says when one starts to creak
## and when it swings.
func _advance_swings() -> void:
	for swing: Dictionary in _swing_plan:
		var id := str(swing.id)
		var braked: bool = swing.has("brake") and Seven.predicate(swing.brake, stage, _players, _mechanisms, _optics.signals, _open_controls())
		var count := int(_swing_counts[id])
		var next := Swings.next_count(swing, count, braked)
		_swing_counts[id] = next
		_swing_braked[id] = braked
		if next == count: continue
		var at := Swings.phase(swing, next)
		var sweep_from := int(swing.period_ticks) - int(swing.sweep_ticks)
		if at == sweep_from: _events.append("swing:" + id)
		elif int(swing.warn_ticks) > 0 and at == sweep_from - int(swing.warn_ticks): _events.append("swing_creak:" + id)

## Tide rules: whether crossing `id` is a stepping stone shut and left standing
## too tall by its water.
func _left_high(id: String) -> bool:
	return _routes.has(id) and not bool(_routes[id]) and Catalog.left_high(level, id, _mechanisms.controls)

## Open turns: a pip on a stepping stone its water left standing too tall
## stays up there as the stone shuts (_check_hazards decides what follows),
## instead of stepping back or falling (runtime.gd _keep_footing).
func _stands_fast(slot: String) -> bool:
	return _tide_rules() and _left_high(str(_players[slot].surface_id))

## Low gravity (core/physical/low_gravity.gd): a level that has it moves its pips there; a press is kept on the
## record as it comes, presses closer than PRESS_GAP_TICKS as one.
func _move(frame: Dictionary, slot: String = "") -> void:
	if slot.is_empty(): slot = active_slot
	if _low.is_empty():
		super._move(frame, slot)
		return
	if slot == active_slot and frame.has(LowGravity.PRESS):
		if not _jumps.is_empty() and tick < int(_jumps[-1]) + LowGravity.PRESS_GAP_TICKS:
			frame = frame.duplicate()
			frame.erase(LowGravity.PRESS)
		else: _jumps.append(tick)
	LowGravity.move(self, frame, slot)

## Whether `slot` walks this tick: the live pip by its input, the friend's by
## its recorded one (a step _move would take): on open turns the friend's
## replay from the hand-off, before them the memory's own turn.
func _walked(slot: String) -> bool:
	var frame: Variant = null
	if slot == active_slot: frame = _actions.back() if not _actions.is_empty() else null
	elif role == "b" and _open_turns(): frame = _friend_frame()
	elif role == "b" and tick < _prior_frames.size(): frame = quantize_input(_prior_frames[tick])
	if not frame is Dictionary: return false
	var direction := Vector2(float(frame.x), float(frame.z)).limit_length(100.0)
	return Vector2i(roundi(direction.x * MOVE_PER_TICK / 100.0), roundi(direction.y * MOVE_PER_TICK / 100.0)) != Vector2i.ZERO

func _keeps_routes_at_completion() -> bool:
	return not _tide_rules()

func _may_complete() -> bool:
	# The pieces rules: never while an item flies, so a checkpoint never holds one.
	return not _on_closing() and _high.is_empty() and _source_holds() and _flights.is_empty()

## Open turns: a turn never passes with a spirit on a closing crossing, left
## high, in flight or drowned.
func _may_pass() -> bool:
	return not _on_closing() and _high.is_empty() and _drowned.is_empty() and not LowGravity.flying(_players[active_slot])

func can_end_early() -> bool:
	return super.can_end_early() and not LowGravity.flying(_players[active_slot])

## Open turns: the goal holds for a pip only while the goal's light holds.
func _at_goal(slot: String) -> bool:
	return super._at_goal(slot) and Seven.predicate(stage.goal_policy.get("when", {}), stage, _players, _mechanisms, _optics.signals, _open_controls())

## Open controls: the live pip may undo the first turn's part (a selector its
## readiness needs, the pad its choice stands on), so a stage completes only
## while that part still holds on the live state, as the server's checkpoint
## asks. Owner rules copy the memory's controls, so it always holds there.
## Open turns have no such part: both pips at the goal is the finish.
func _source_holds() -> bool:
	if not _open_controls() or _open_turns(): return true
	var policy: Dictionary = stage.source_policy
	if policy.kind == "choice_pad": return not Seven.choice(stage, _players, true).is_empty()
	if policy.kind in ["route_endpoint", "signal_route"]:
		return Seven.predicate(policy.get("when", {}), stage, _players, _mechanisms, _optics.signals, true) and (not policy.has("endpoint") or Seven.near(_players[first_player_slot], policy.endpoint))
	return true

func _refresh_optics() -> void:
	if not stage.has("optical_field"):
		_optics={"segments":[],"signals":{}}
		return
	# Light pieces (core/physical/light_pieces.gd): mirrors, selectors that
	# steer light and lamps lit only while their lit_when holds.
	var overrides := LightPieces.overrides(stage,_players,_mechanisms,_open_controls())
	if _optics_overrides == null or not _optics_overrides == overrides:
		_optics=BeamField.evaluate(stage.optical_field,overrides)
		_optics_overrides=overrides
	if not _optics.valid: error=str(_optics.error)

## `slot`: the pip that walked; open turns latch for either pip in every turn.
func _after_move(slot: String = "") -> void:
	if slot.is_empty(): slot = active_slot
	if not _low.is_empty(): LowGravity.settle(self, slot, _low_was)
	if role != "b" and not _open_turns(): return
	var player: Dictionary = _players[slot]
	var point := Vector2i(player.x, player.z)
	var diagonal := int(ceil(float(PLAYER_RADIUS)*0.707107))
	var samples := [Vector2i.ZERO,Vector2i(PLAYER_RADIUS,0),Vector2i(-PLAYER_RADIUS,0),Vector2i(0,PLAYER_RADIUS),Vector2i(0,-PLAYER_RADIUS),Vector2i(diagonal,diagonal),Vector2i(-diagonal,diagonal),Vector2i(diagonal,-diagonal),Vector2i(-diagonal,-diagonal)]
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		if route.id not in stage.get("entry_latch_routes", []) or not bool(_routes.get(route.id, false)) or not Navigation._owns(route, slot): continue
		for offset: Vector2i in samples:
			var sample := point+offset
			if not Navigation.inside(sample,route.rect_cm): continue
			var height: int = Navigation.stair_height(route,sample) if route.has("axis") else int(route.height_cm)
			if absi(height-int(player.height)) <= PLAYER_RADIUS+1:
				_entry_latches[route.id] = true
				break

func _context_for(slot: String) -> Dictionary:
	if level.is_empty(): return _action("", "", false, "")
	for control: Dictionary in stage.get("controls", []):
		if (_open_controls() or control.owner_slot == slot) and Seven.near(_players[slot],control):
			return _action("selector", "Turn mirror" if control.kind=="mirror" else "Turn "+str(control.get("word","switch")), true, control.id)
	var inherited := super._context_for(slot)
	if inherited.id == "ring" and not Seven.predicate(stage.goal_policy.get("when", {}),stage,_players,_mechanisms,_optics.signals,_open_controls()):
		inherited.enabled = false
	if _carrying and str(inherited.id).is_empty(): return _item_action(slot)
	return inherited

func _objective_display() -> Dictionary:
	var value := super._objective_display()
	if role == "b" and level.id == "long-way-home": value.label = "Window"
	if role == "b" and level.id == "conservatory": value.label = "Garden light"
	if role == "b" and level.id == "turn-of-the-tide" and stage.id == "slack-water": value.label = "Lantern"
	# Open turns have no bell to ring: a bell goal shows no card, and its beacon marks the place.
	if role == "b" and _open_turns() and value.get("label") == "Bell": return {}
	return value

## Snapshot text only. A harbour hold that began too late to leave the partner
## their budget says so, instead of the generic "keep the crossing ready".
func commit_reason() -> String:
	var lost := _lost_reason()
	if not lost.is_empty(): return lost
	if _on_closing(): return ON_CLOSING
	if not _high.is_empty(): return LEFT_HIGH
	if not _low.is_empty() and LowGravity.flying(_players[active_slot]): return IN_FLIGHT
	if level.get("id", "") == "turn-of-the-tide" and error.is_empty() and role == "a" and not can_commit() and not _ready_branch.is_empty() and _hold_start >= 0 and _hold_start + source_budget_ticks() >= receiver_deadline():
		return "Try again with more time left for your partner."
	return super.commit_reason()

func _interact(slot: String = "") -> void:
	if slot.is_empty(): slot = active_slot
	var action := _context_for(slot)
	if _carrying and action.id in CarriedItems.ACTS:
		_item_act(action, slot)
		return
	if action.id != "selector":
		super._interact(slot)
		return
	if not action.enabled: return
	var control := _entity(stage.controls, str(action.target_id))
	var values: Array = control.values
	var index := values.find(_mechanisms.controls[control.id])
	_mechanisms.controls[control.id] = values[(index+1)%values.size()]
	if control.has("joined"):
		for other: Dictionary in stage.controls:
			if str(other.get("joined", "")) == str(control.joined): _mechanisms.controls[other.id] = _mechanisms.controls[control.id]
	_events.append("selector:"+control.id)

func _update_source_readiness() -> void:
	var policy: Dictionary=stage.source_policy
	var branch := ""
	if policy.kind in ["route_endpoint","signal_route"]:
		var endpoint_ok:=not policy.has("endpoint") or Seven.near(_players[first_player_slot],policy.endpoint)
		if Seven.predicate(policy.when,stage,_players,_mechanisms,_optics.signals,_open_controls()) and endpoint_ok: branch="endpoint"
	elif policy.kind == "choice_pad":
		var selected := Seven.choice(stage,_players,_open_controls())
		if not selected.is_empty(): branch=str(selected.id)
	if branch.is_empty():
		_hold_start=-1
		_hold_ticks=0
	elif _ready_branch != branch or _hold_start<0:
		_hold_start=tick
		_hold_ticks=1
	else:
		_hold_ticks+=1
	_ready_branch=branch

func source_budget_ticks() -> int:
	if level.is_empty(): return MAX_TICKS
	var selected: Dictionary=stage
	if stage.source_policy.kind=="choice_pad":
		selected=Seven.choice(stage,_players,_open_controls())
		if selected.is_empty(): return MAX_TICKS
	var point:=Vector2i(_checkpoint.players[_other(first_player_slot)].x,_checkpoint.players[_other(first_player_slot)].z)
	var budget:=int(selected.get("receiver_action_ticks",0))+40+(90 if _comfort_rules() else 0)
	for coords: Array in selected.receiver_route_cm:
		var next:=Vector2i(coords[0],coords[1])
		budget+=ceili(float(absi(next.x-point.x))/MOVE_PER_TICK)+ceili(float(absi(next.y-point.y))/MOVE_PER_TICK)
		point=next
	return budget

func can_commit() -> bool:
	if level.is_empty() or not error.is_empty() or tick==0 or not _drowned.is_empty() or _on_closing() or not _high.is_empty() or LowGravity.flying(_players[active_slot]): return false
	if role=="b": return complete
	# Open turns: a first turn may end at any time (runtime.gd can_commit).
	return _open_turns() or _source_ready()

func _source_ready() -> bool:
	return not _ready_branch.is_empty() and _hold_start>=0 and _hold_start+source_budget_ticks()<receiver_deadline()

func snapshot() -> Dictionary:
	var value:=super.snapshot()
	if not level.is_empty():
		value["controls"]=_mechanisms.controls.duplicate()
		value.route_progress["entered_routes"]=_sorted_latches()
		value["source_branch"]=_ready_branch
		value["optics"]=_optics.duplicate(true)
		if _closes_slowly():
			value["drowned"]=_drowned.duplicate()
		# The pieces rules: where each swing is in its beat.
		if not _swing_plan.is_empty():
			var swings: Dictionary = {}
			for swing: Dictionary in _swing_plan: swings[str(swing.id)] = Swings.view(swing, int(_swing_counts[str(swing.id)]), bool(_swing_braked.get(str(swing.id), false)))
			value["swings"]=swings
		# The pieces rules: each cabin still on its way round its wheel, so the screen hangs it where it is.
		if _platforms.any(func(entry: Array) -> bool: return entry[0].has("rim")):
			value["rims"]={}
			for entry: Array in _platforms:
				if entry[0].has("rim") and _decks.has(str(entry[0].id)): value.rims[str(entry[0].id)]=_decks[str(entry[0].id)].duplicate()
		# The pieces rules: how far each wheel ride car has gone over its top.
		if _tips_plan(): value["tips"]=_tips.duplicate(true)
		# The pieces rules: where each wound carrier is along its path.
		if not _hoists.is_empty(): value["hoists"]=_hoists.duplicate()
		# The pieces rules: what each pip carries on its back.
		if _carrying:
			for slot: String in value.players: value.players[slot]["carrying"]=CarriedItems.held_by(_mechanisms.items,slot)
		# Low gravity: what each pip would come down on (null over nothing), for its landing shadow.
		if not _low.is_empty():
			for slot: String in value.players: value.players[slot]["ground"]=LowGravity.ground(self,slot)
			# Finish says to land first, where the turn could end but for the flight.
			value["lands_first"]=LowGravity.flying(_players[active_slot]) and not finished and (role=="a" or tick<replay_ticks() or pass_allowed)
	return value

func _state_body() -> Dictionary:
	var value:=super._state_body()
	value["entered_routes"]=_sorted_latches()
	value["source_branch"]=_ready_branch
	if _tide_rules():
		value["closing"]=_closing.duplicate()
		value["drowned"]=_drowned.duplicate()
	# The pieces rules: a stage with throws hashes what is in flight, and one
	# with a deck on its way hashes the deck.
	# An ability throw (abilities.gd) hashes its flight on any stage, only while it flies.
	if not _throws.is_empty() or not _flights.is_empty(): value["flights"]=_flights.duplicate(true)
	# The pieces rules: a stage with swings hashes each beat counter.
	if not _swing_plan.is_empty(): value["swings"]=_swing_counts.duplicate()
	if not _decks.is_empty(): value["decks"]=_decks.duplicate(true)
	if not _tips.is_empty(): value["tips"]=_tips.duplicate(true)
	# Only a stage with a wound carrier, so other hashes stay.
	if not _hoists.is_empty(): value["hoists"]=_hoists.duplicate()
	return value

## Open turns: the journey's own world values (runtime.gd save_world): entry
## latches, the closing crossings as ticks left, who drowned or fell, who
## stands left high on a stone (tide rules only), each item's last leg, what
## flies, each deck on its way (none while every deck stands at its stop,
## as before decks travelled) and each wound carrier's place along its path
## (only a stage with one). The ready branch, holds and surfaces are a
## first turn's own part or a tick's, so they stay out.
func _save_extra(world: Dictionary) -> void:
	world["entry_latches"] = _sorted_latches()
	world["closing"] = _closing_left()
	world["drowned"] = _drowned.duplicate()
	if _tide_rules(): world["high"] = _high.duplicate(true)
	world["legs_taken"] = _legs_taken.duplicate()
	world["flights"] = _flights.duplicate(true)
	# Only a stage with swings, so every other world hashes as before.
	if not _swing_plan.is_empty(): world["swings"] = _swing_counts.duplicate()
	if not _decks.is_empty(): world["decks"] = _decks.duplicate(true)
	if not _tips.is_empty(): world["tips"] = _tips.duplicate(true)
	if not _hoists.is_empty(): world["hoists"] = _hoists.duplicate()

func _load_extra(world: Dictionary) -> void:
	_entry_latches = {}
	for id: Variant in world.entry_latches: _entry_latches[str(id)] = true
	_drowned = world.drowned.duplicate()
	_high = world.get("high", {}).duplicate(true)
	_legs_taken = world.legs_taken.duplicate()
	_flights = world.flights.duplicate(true)
	for id: Variant in world.get("swings", {}): _swing_counts[str(id)] = int(world.swings[id])
	_decks = world.get("decks", {}).duplicate(true)
	_tips = world.get("tips", {}).duplicate(true)
	for id: Variant in world.get("hoists", {}): _hoists[str(id)] = int(world.hoists[id])

func _sorted_latches() -> Array:
	var result:=_entry_latches.keys()
	result.sort()
	return result

## `chain`: open turns only, the stage's turns before `prior_a`, oldest first.
static func verify_recording(definition: Dictionary, record: Dictionary, checkpoint: Dictionary, prior_a: Dictionary = {}, chain: Array = []) -> Dictionary:
	return _proof(_record_version(record)).verify_recording(definition,record,checkpoint,prior_a,chain)

static func recording_error(definition: Dictionary, record: Dictionary, checkpoint: Dictionary) -> String:
	return _proof(_record_version(record)).recording_error(definition,record,checkpoint)

static func verify_checkpoint(definition: Dictionary, checkpoint: Dictionary) -> Dictionary:
	return _proof(_checkpoint_version(checkpoint,definition)).verify_checkpoint(definition,checkpoint)

## `passes`: open turns only, the stage's turns between `first` and `second`.
static func derive_checkpoint(definition: Dictionary, previous: Dictionary, first: Dictionary, second: Dictionary, passes: Array = []) -> Dictionary:
	return _proof(_record_version(first)).derive_checkpoint(definition,previous,first,second,passes)

# --- The pieces rules: carried items and currents (core/physical/carried_items.gd) ---

## Sets the items up for this stage: its item_starts over the checkpoint's.
func _reset_items() -> void:
	_carrying = CarriedItems.on(simulation_version) and CarriedItems.declared(level)
	_item_order = []
	_hands = {}
	_legs_taken = {}
	_throws = {}
	_flights = {}
	_hoists = {}
	_hoist_ticks = {}
	if not _carrying: return
	for thrown: Dictionary in stage.get("throws", []): _throws[str(thrown.id)] = thrown
	# Each wound carrier starts the stage at its start.
	for leg: Dictionary in stage.get("current_legs", []):
		if not CarriedItems.wound(leg): continue
		_hoists[str(leg.from)] = 0
		_hoist_ticks[str(leg.from)] = CarriedItems.hoist_ticks(level, leg)
	if not _mechanisms.get("items") is Dictionary: _mechanisms["items"] = CarriedItems.initial(level)
	var starts: Dictionary = stage.get("item_starts", {})
	for id: Variant in starts: _mechanisms.items[str(id)] = CarriedItems.placed(level, str(starts[id]))
	_item_order = _mechanisms.items.keys()
	_item_order.sort()
	_hands = CarriedItems.hands_routes(level)

## The pieces rules: a pip that steps onto a crossing needing both hands
## while it carries an item drops it, and the turn ends ("dropped" on the
## drowned record: the item's id), the live pip or the friend's replay, p0
## first. The item lands at the crossing's foot it stepped on from, loose on
## that floor (CarriedItems.dropped_at). Decided here, so live play, the
## friend's replay, memories and replays all agree.
func _drop_on_hands() -> void:
	for slot: String in ["p0", "p1"]:
		var route := str(_players[slot].surface_id)
		if not _hands.has(route): continue
		var id := CarriedItems.held_by(_mechanisms.items, slot)
		if id.is_empty(): continue
		_mechanisms.items[id] = CarriedItems.dropped_at(level, route, _players[slot], str(_surfaces_before.get(slot, "")))
		_drowned = {"slot": slot, "route": route, "tick": tick, "dropped": id}
		finished = true
		_events.append("dropped:" + slot)
		return

## What an item offers `slot`'s pip here: hand over, put down or pick up.
func _item_action(slot: String) -> Dictionary:
	var player: Dictionary = _players[slot]
	var other := _other(slot)
	var items: Dictionary = _mechanisms.items
	var mine := CarriedItems.held_by(items, slot)
	if not mine.is_empty():
		if not _throws.is_empty() and not CarriedItems.throw_at(stage, player).is_empty(): return _action("throw", CarriedItems.LABELS.throw, true, mine)
		# Standing in an item spot's ring the item goes to the spot, even with the partner near
		# (a goal's pedestal is never missed for a hand over).
		var rest := _lay(player)
		if not str(rest.get("spot", "")).is_empty(): return _action("put", CarriedItems.put_label(level, rest), true, mine)
		if CarriedItems.held_by(items, other).is_empty() and CarriedItems.can_hand(level, _hands, player, _players[other], _routes): return _action("give", CarriedItems.LABELS.give, true, mine)
		if not rest.is_empty(): return _action("put", CarriedItems.LABELS.put, true, mine)
		return _action("", "", false, "")
	if _hands.has(str(player.surface_id)): return _action("", "", false, "")
	for id: String in _item_order:
		if CarriedItems.carriable(CarriedItems.item(level, id)) and not _riding(items[id]) and CarriedItems.can_pick(player, items[id], level): return _action("take", CarriedItems.LABELS.take, true, id)
	return _action("", "", false, "")

## `slot`'s press on an item, the live pip's or the friend's replay's.
func _item_act(action: Dictionary, slot: String) -> void:
	var id := str(action.target_id)
	match str(action.id):
		"take": _take(id, slot)
		"put": _put(id, _players[slot])
		"give": _give(id, _other(slot))
		"throw": _throw(id, slot)

func _take(id: String, slot: String) -> void:
	_mechanisms.items[id] = CarriedItems.held(slot)
	_legs_taken.erase(id)
	_events.append("item_taken:" + id)

func _give(id: String, slot: String) -> void:
	_mechanisms.items[id] = CarriedItems.held(slot)
	_legs_taken.erase(id)
	_events.append("item_given:" + id)

## Throws item `id` from `slot`'s hands, from the throw whose mark it stands in.
func _throw(id: String, slot: String) -> bool:
	var thrown := CarriedItems.throw_at(stage, _players[slot])
	if thrown.is_empty(): return false
	var from := {"x": int(_players[slot].x), "z": int(_players[slot].z), "height": int(_players[slot].height) + CarriedItems.THROW_LIFT_CM}
	_flights[id] = {"throw": str(thrown.id), "from": from, "left": LowGravity.slowed(level, int(thrown.flight_ticks))}
	_mechanisms.items[id] = CarriedItems.flying(from, from, 0, 1)
	_legs_taken.erase(id)
	_events.append("item_thrown:" + id)
	return true

## A pip that fell through a drop this tick takes the item its stage's
## "fall_takes" names for that drop, if its hands are empty and the item rests
## loose on the floor it landed on (carried_items.gd), p0 first, the live pip
## and the friend's replay alike.
func _take_on_fall() -> void:
	for slot: String in SLOTS:
		var drop := CarriedItems.fallen_through(level, str(_surfaces_before.get(slot, "")), _players[slot])
		if drop.is_empty() or not CarriedItems.held_by(_mechanisms.items, slot).is_empty(): continue
		var found := CarriedItems.fall_take(stage, str(drop.id))
		if found.is_empty(): continue
		var id := str(found.item_id)
		var state: Dictionary = _mechanisms.items.get(id, {})
		if state.is_empty() or not str(state.holder).is_empty() or str(state.surface_id) != str(_players[slot].surface_id): continue
		_take(id, slot)

## Each item in flight moves a tick along its arc; in its last ticks a pip
## with empty hands at the landing catches it (p0 first, so a catch is the
## same live or replayed), and at the end it lands at the landing spot.
func _advance_flights() -> void:
	for id: String in _item_order:
		if not _flights.has(id): continue
		var flight: Dictionary = _flights[id]
		if flight.has("to"):
			_advance_ability_throw(id, flight)
			continue
		var thrown: Dictionary = _throws[flight.throw]
		var landing := CarriedItems.spot(level, str(thrown.to))
		var duration := LowGravity.slowed(level, int(thrown.flight_ticks))
		flight.left = int(flight.left) - 1
		var to := {"x": int(landing.position_cm[0]), "z": int(landing.position_cm[1]), "height": int(landing.get("height_cm", 0))}
		_mechanisms.items[id] = CarriedItems.flying(flight.from, to, duration - int(flight.left), duration)
		if int(flight.left) <= CarriedItems.CATCH_WINDOW_TICKS:
			var catcher := ""
			for slot: String in SLOTS:
				if catcher.is_empty() and CarriedItems.held_by(_mechanisms.items, slot).is_empty() and CarriedItems.can_catch(_players[slot], landing, int(thrown.catch_cm)): catcher = slot
			if not catcher.is_empty():
				_mechanisms.items[id] = CarriedItems.held(catcher)
				_flights.erase(id)
				_events.append("item_caught:" + id)
				continue
		if int(flight.left) <= 0:
			_mechanisms.items[id] = CarriedItems.at_spot(landing)
			_flights.erase(id)
			_events.append("item_landed:" + id)

# --- Open turns: the abilities' items (core/physical/abilities.gd) ---

## Whether `slot`'s pip holds an item now (the ability button's item check).
func holds_item(slot: String) -> bool:
	return _carrying and not CarriedItems.held_by(_mechanisms.items, slot).is_empty()

## Throw: `slot`'s pip throws what it holds, `power` 0 to 100 toward whole
## degrees `dir`; it flies throw_arc toward Abilities.throw_target and comes
## down where that arc meets the world (_throw_plan), resting by _throw_rest.
## A throw a 0.9.0 build recorded (`published`: abilities.gd PUBLISHED_FLIGHT, its record
## naming Throw by the catalog's own code, never THROW_ARC_CODE) flies that build's flight (_published_flight), so its
## turn replays, hands off and proves exactly as it was played.
func _ability_throw(slot: String, power: int, dir: int, published: bool = false) -> bool:
	if not _carrying: return false
	var id := CarriedItems.held_by(_mechanisms.items, slot)
	if id.is_empty(): return false
	# The flight the aim showed (throw_path), fixed now: the arc flies to where it comes
	# down, slides on to its rest, and rests there ("rest", {} when lost) unless its floor
	# or holder goes meanwhile.
	var flight := _published_flight(slot, power, dir) if published else _throw_flight(slot, power, dir)
	_flights[id] = flight
	_mechanisms.items[id] = CarriedItems.flying(flight.from, flight.from, 0, 1)
	_legs_taken.erase(id)
	_events.append("item_thrown:" + id)
	return true

## Throw: how far (cm a tick) a thrown item slides from where its arc comes down to where
## it rests, when the two differ (a crossing's end, a holder's ring, the island's edge, or
## down from where it met a wall or a prop to the floor at its foot).
const THROW_SLIDE_CM_A_TICK := 12

## Throw: the whole flight of `slot`'s throw (power, dir) in the world as it stands now,
## the one dictionary the throw flies by (_ability_throw, _advance_ability_throw) and the
## aim draws (throw_path). It flies throw_arc along the aimed line ("aim", "steps" to the
## aimed reach, "feet" the pip's floor height, "pace" ticks to the aimed reach) for "ticks",
## ending at "touch" where the arc comes down (or meets a wall or a prop); when its rest
## ("to", the water's face when lost) is elsewhere it slides there for "slide" ticks.
func _throw_flight(slot: String, power: int, dir: int) -> Dictionary:
	var player: Dictionary = _players[slot]
	var outcome := _throw_outcome(player, power, dir)
	var at: Vector2i = outcome.at
	var target: Vector2i = outcome.target
	var steps := int(outcome.steps)
	var pace := LowGravity.slowed(level, Abilities.throw_ticks(power))
	var ticks := maxi(1, (int(outcome.step) * pace + steps - 1) / steps)
	var feet := int(player.height)
	var from := {"x": int(player.x), "z": int(player.z), "height": feet + CarriedItems.THROW_LIFT_CM}
	var touch := {"x": at.x, "z": at.y, "height": int(outcome.touch)}
	var to := {"x": int(outcome.x), "z": int(outcome.z), "height": int(outcome.height)}
	var flight := {"by": slot, "at": [at.x, at.y], "from": from, "aim": [target.x, target.y], "steps": steps, "pace": pace, "feet": feet, "ticks": ticks, "touch": touch, "to": to, "left": ticks, "bonk": bool(outcome.bonk), "rest": (outcome.rest as Dictionary).duplicate()}
	if touch != to:
		var slide := maxi(1, ceili(Vector3(to.x - touch.x, to.height - touch.height, to.z - touch.z).length() / float(THROW_SLIDE_CM_A_TICK)))
		flight.merge({"slide": slide, "left": ticks + slide}, true)
	return flight

## Throw, as 0.9.0 flew it, for the turns that build recorded (_ability_throw `published`):
## the arc from over the pip's head to where _published_outcome says it comes down, shaped
## to that landing's height, in the dictionary flight_at plays as it is ("to", no "aim").
## Kept exactly as published; never drawn by the aim.
func _published_flight(slot: String, power: int, dir: int) -> Dictionary:
	var player: Dictionary = _players[slot]
	var from := {"x": int(player.x), "z": int(player.z), "height": int(player.height) + CarriedItems.THROW_LIFT_CM}
	var outcome := _published_outcome(player, power, dir)
	var at: Vector2i = outcome.at
	var ticks := Abilities.throw_ticks(power)
	return {"by": slot, "at": [at.x, at.y], "from": from, "to": {"x": int(outcome.x), "z": int(outcome.z), "height": int(outcome.height)}, "ticks": ticks, "left": ticks, "bonk": bool(outcome.bonk), "rest": (outcome.rest as Dictionary).duplicate()}

func _published_outcome(player: Dictionary, power: int, dir: int) -> Dictionary:
	var plan := _published_plan(player, power, dir)
	var at: Vector2i = plan.at
	return _throw_landing_at(at, Vector2i(int(player.x), int(player.z))).merged({"at": at, "bonk": bool(plan.bonk)})

func _published_plan(player: Dictionary, power: int, dir: int) -> Dictionary:
	var start := Vector2i(int(player.x), int(player.z))
	var target := Abilities.throw_target(start.x, start.y, power, dir)
	var props: Array = []
	for prop: Dictionary in Solid.solids(stage.get("scenery", [])):
		props.append({"at": Vector2i(int(prop.position_cm[0]), int(prop.position_cm[1])), "keep": int(prop.solid.radius_cm) + THROW_ITEM_CM, "top": _floor_height(str(prop.get("surface_id", ""))) + Solid.top_cm(prop)})
	var from_height := int(player.height) + CarriedItems.THROW_LIFT_CM
	var to_height := int(_throw_landing_at(target, start).height)
	var floors := _published_floors(start, target, to_height)
	if props.is_empty() and floors.is_empty(): return {"at": target, "bonk": false}
	var steps := maxi(absi(target.x - start.x), absi(target.y - start.y))
	for step in range(steps + 1):
		var point := _along(start, target, step, steps)
		var height := from_height + (to_height - from_height) * step / maxi(1, steps) + 4 * CarriedItems.THROW_ARC_CM * step * (steps - step) / maxi(1, steps * steps)
		if step * 8 * CarriedItems.THROW_ARC_CM > steps * (4 * CarriedItems.THROW_ARC_CM + to_height - from_height):
			for floor: Dictionary in floors:
				if height <= int(floor.height) and Navigation.inside(point, floor.rect): return {"at": point, "bonk": false}
		for prop: Dictionary in props:
			if point.distance_squared_to(prop.at) >= prop.keep * prop.keep or height >= int(prop.top): continue
			for back in range(step, -1, -1):
				var foot := _along(start, target, back, steps)
				if props.all(func(other: Dictionary) -> bool: return foot.distance_squared_to(other.at) >= (other.keep + THROW_BONK_GAP_CM) * (other.keep + THROW_BONK_GAP_CM)): return {"at": foot, "bonk": true}
			return {"at": start, "bonk": true}
	return {"at": target, "bonk": false}

func _published_floors(start: Vector2i, target: Vector2i, to_height: int) -> Array:
	var box := [mini(start.x, target.x), mini(start.y, target.y), maxi(start.x, target.x), maxi(start.y, target.y)]
	var floors: Array = []
	var candidates: Array = level.get("islands", []).map(func(island: Dictionary) -> Dictionary: return {"rect": island.rect_cm, "height": int(island.height_cm)})
	for bridge: Dictionary in level.get("bridges", []):
		var id := str(bridge.id)
		if bool(_routes.get(id, false)) and not _stops.has(id): candidates.append({"rect": bridge.rect_cm, "height": int(bridge.get("height_cm", 0))})
	for floor: Dictionary in candidates:
		var rect: Array = floor.rect
		if int(floor.height) > to_height and int(rect[0]) <= int(box[2]) and int(rect[2]) >= int(box[0]) and int(rect[1]) <= int(box[3]) and int(rect[3]) >= int(box[1]) and not Navigation.inside(target, rect): floors.append(floor)
	return floors

## Throw: the one arc every ability throw flies, whatever it then meets. Along the line from
## the pip toward its aim, `step` whole cm (the larger axis) of `steps` to the aimed reach,
## it leaves CarriedItems.THROW_LIFT_CM over the pip's floor height `feet`, rises
## THROW_ARC_CM over that chord, is back at `feet` at the aimed reach and keeps falling past
## it (`step` past `steps`): off a ledge it flies on down, onto a higher floor it comes down
## sooner. Its shape never hangs on what it comes down on, so more power never lands nearer.
static func throw_arc(feet: int, step: int, steps: int) -> int:
	var span := maxi(1, steps)
	return feet + CarriedItems.THROW_LIFT_CM - CarriedItems.THROW_LIFT_CM * step / span + 4 * CarriedItems.THROW_ARC_CM * step * (span - step) / (span * span)

## Where a flight (_throw_flight) has its item `elapsed` ticks after the throw: on throw_arc
## at the flight's pace until it touches down, then sliding straight on to "to". A flight
## saved before throw_arc (no "aim") flies its old arc to "to".
static func flight_at(flight: Dictionary, elapsed: int) -> Dictionary:
	var ticks := int(flight.ticks)
	if not flight.has("aim"): return CarriedItems.flying(flight.from, flight.to, mini(elapsed, ticks), ticks)
	if elapsed >= ticks:
		if elapsed == ticks or not flight.has("slide"): return CarriedItems.sliding(flight.touch, flight.touch, 0, 1)
		return CarriedItems.sliding(flight.touch, flight.to, elapsed - ticks, int(flight.slide))
	var steps := int(flight.steps)
	var step := steps * elapsed / int(flight.pace)
	var point := _along(Vector2i(int(flight.from.x), int(flight.from.z)), Vector2i(int(flight.aim[0]), int(flight.aim[1])), step, steps)
	return {"holder": "", "spot": "", "x": point.x, "z": point.y, "height": throw_arc(int(flight.feet), step, steps), "surface_id": ""}

## Throw: the flight `slot`'s throw (power, dir) would make now, as the aim draws it, by
## the very dictionary the throw itself flies by (_throw_flight): "points", the item's
## place on each tick from the throw (0, over the pip's head) to its last tick in the air;
## "touch", the index of the point where the arc comes down (the rest are its slide);
## "rest", the item state it then rests in ({} when lost); "lost"; "bonk"; "item", the
## held item's id; "feet", where the pip stands now ({x, z, height}), where the aim's cone opens.
func throw_path(slot: String, power: int, dir: int) -> Dictionary:
	var flight := _throw_flight(slot, power, dir)
	var total := int(flight.left)
	var points: Array = []
	for elapsed in range(total + 1): points.append(flight_at(flight, elapsed))
	var rest: Dictionary = flight.rest
	var player: Dictionary = _players[slot]
	return {"points": points, "touch": int(flight.ticks), "rest": rest, "lost": rest.is_empty(), "bonk": bool(flight.bonk), "item": CarriedItems.held_by(_mechanisms.items, slot) if _carrying else "", "feet": {"x": int(player.x), "z": int(player.z), "height": int(player.height)}}

## Throw: an ability throw a tick along its arc (and its slide); at its end it rests where
## the throw was aimed to (the flight's "rest", the aim's marker), or is lost (water, or
## off the world) and the turn ends with the thrower's retry card ("thrown" on the
## drowned record). Only when what it was to rest on went while it flew (a deck left
## its stop, a holder filled or rode off: _rest_holds) does it come down by the world
## as it is then, as any item would.
func _advance_ability_throw(id: String, flight: Dictionary) -> void:
	flight.left = int(flight.left) - 1
	var total := int(flight.ticks) + int(flight.get("slide", 0))
	_mechanisms.items[id] = flight_at(flight, total - int(flight.left))
	if int(flight.left) > 0: return
	_flights.erase(id)
	var rest: Dictionary = flight.get("rest", {})
	if not flight.has("rest") or not _rest_holds(rest): rest = _throw_landing_at(Vector2i(int(flight.at[0]), int(flight.at[1])), Vector2i(int(flight.from.x), int(flight.from.z)), int(flight.get("touch", flight.to).height)).rest
	if not rest.is_empty():
		_mechanisms.items[id] = rest.duplicate()
		_events.append("item_landed:" + id)
		if bool(flight.get("bonk", false)): _events.append("item_bonked:" + id)
		return
	_mechanisms.items[id] = CarriedItems.away()
	_events.append("item_lost:" + id)
	if not _drowned.is_empty(): return
	_drowned = {"slot": str(flight.by), "route": "", "tick": tick, "thrown": id}
	finished = true

## Throw: whether item rest `rest` (a throw's, fixed as it was thrown) still holds as it
## lands: a lost one ({}) always; a spot's while it is free and its carrier stands; a
## platform stop's while its deck is there.
func _rest_holds(rest: Dictionary) -> bool:
	if rest.is_empty(): return true
	var spot_id := str(rest.get("spot", ""))
	if not spot_id.is_empty() and (_spot_taken(spot_id) or _carriers_away().has(spot_id)): return false
	var surface := str(rest.get("surface_id", ""))
	return not _stops.has(surface) or _standing_stops(true).has(surface)

## Throw: how far (cm) a thrown item stops short of a tall prop or a wall it meets, and
## the item's own radius.
const THROW_BONK_GAP_CM := 8
const THROW_ITEM_CM := 12
## Throw: how far (cm) in from an island's edge an item rests on open ground, so it never
## sits half over the edge or against the fence drawn there.
const THROW_EDGE_CM := 20
## Throw: no floor under a point of the arc (_throw_floor_under).
const THROW_NO_FLOOR := -1000000
## Throw: higher than any floor.
const THROW_ANY_FLOOR := 1000000

## Where the throw of `player` (power, dir) comes down, by throw_arc along the aimed line,
## whole centimetres, the same every time: {"at", "step" (of "steps" to the aimed reach
## "target"), "touch" (its height there), "bonk"}. Past the arc's top it comes down on the
## first floor it is no higher than (an island, an open crossing or slope, a deck at its
## stop; an open drop lets it on down to the floor below), however high or low: a throw
## off a ledge flies on down past the aimed reach, one from the well floor that comes down
## over the cliff top lands on the cliff top. Going up it passes any floor, so a throw up
## onto a ledge lands where it comes down. A tall prop it meets lower than its top
## (Solid.top_cm) stops it, and it drops at the prop's foot on the thrower's side
## ("bonk"). Over no floor it is lost once it falls to the water (_water_height).
## Low gravity: it comes down only on a floor it was above the step before. Lower than an island's top, going up too,
## it meets the island's side and drops at its foot ("bonk"); lower than a crossing or a deck it flies on under it.
func _throw_plan(player: Dictionary, power: int, dir: int) -> Dictionary:
	var start := Vector2i(int(player.x), int(player.z))
	var feet := int(player.height)
	var target := Abilities.throw_target(start.x, start.y, power, dir)
	var steps := maxi(1, maxi(absi(target.x - start.x), absi(target.y - start.y)))
	var low := _water_height()
	var last := steps
	while throw_arc(feet, last, steps) > low: last += maxi(1, steps / 16)
	var end := _along(start, target, last, steps)
	var box := [mini(start.x, end.x), mini(start.y, end.y), maxi(start.x, end.x), maxi(start.y, end.y)]
	var floors := _throw_floors(box)
	var props: Array = []
	for prop: Dictionary in Solid.solids(stage.get("scenery", [])):
		var keep := int(prop.solid.radius_cm) + THROW_ITEM_CM
		var at := Vector2i(int(prop.position_cm[0]), int(prop.position_cm[1]))
		if _overlaps([at.x - keep, at.y - keep, at.x + keep, at.y + keep], box): props.append({"at": at, "keep": keep, "top": _floor_height(str(prop.get("surface_id", ""))) + Solid.top_cm(prop)})
	var plan := {"target": target, "steps": steps, "bonk": false}
	var light := LowGravity.on(level)
	var walls: Array = floors.filter(func(floor: Dictionary) -> bool: return floor.island) if light else []
	for step in range(1, last + 1):
		var point := _along(start, target, step, steps)
		var height := throw_arc(feet, step, steps)
		for prop: Dictionary in props:
			if point.distance_squared_to(prop.at) < prop.keep * prop.keep and height < int(prop.top): return plan.merged(_throw_bonk(start, target, step, steps, feet, props, walls), true)
		# Up to the arc's top (its exact step, in whole numbers, so cm rounding never reads as falling).
		var rising := step * 8 * CarriedItems.THROW_ARC_CM <= steps * (4 * CarriedItems.THROW_ARC_CM - CarriedItems.THROW_LIFT_CM)
		var was := throw_arc(feet, step - 1, steps) if light else THROW_ANY_FLOOR
		# A wall (low gravity only) is met under its top: on the way up by where it is now, down by where it was.
		if _throw_floor_under(point, walls) >= (height if rising else was): return plan.merged(_throw_bonk(start, target, step, steps, feet, props, walls), true)
		if rising: continue
		var floor := _throw_floor_under(point, floors, was)
		if floor != THROW_NO_FLOOR and height <= floor: return plan.merged({"at": point, "step": step, "touch": floor}, true)
		if floor == THROW_NO_FLOOR and height <= low: return plan.merged({"at": point, "step": step, "touch": low}, true)
	return plan.merged({"at": end, "step": last, "touch": low}, true)

## Throw: a throw that met a prop at `step` stops at the first point back along its line
## clear of every prop by a gap, in the air at its arc's height there. `walls` (low gravity): the islands it must be as clear
## of, the one it met and any it is no higher than; it is under the top of the one it met.
static func _throw_bonk(start: Vector2i, target: Vector2i, step: int, steps: int, feet: int, props: Array, walls: Array) -> Dictionary:
	var met: Array = walls.filter(func(wall: Dictionary) -> bool: return int(wall.height) >= throw_arc(feet, step - 1, steps) and Navigation.inside(_along(start, target, step, steps), wall.rect))
	var most := THROW_ANY_FLOOR
	for wall: Dictionary in met: most = mini(most, int(wall.height) - 1)
	for back in range(step, -1, -1):
		var foot := _along(start, target, back, steps)
		if walls.any(func(wall: Dictionary) -> bool: return (wall in met or int(wall.height) >= throw_arc(feet, back, steps)) and Navigation._circle_rect(foot, THROW_ITEM_CM + THROW_BONK_GAP_CM, wall.rect)): continue
		if props.all(func(other: Dictionary) -> bool: return foot.distance_squared_to(other.at) >= (other.keep + THROW_BONK_GAP_CM) * (other.keep + THROW_BONK_GAP_CM)): return {"at": foot, "step": back, "touch": mini(most, throw_arc(feet, back, steps)), "bonk": true}
	return {"at": start, "step": 0, "touch": mini(most, throw_arc(feet, 0, steps)), "bonk": true}

## Throw: the floors under plan box `box` a throw can come down on now ({rect, height, route
## (a slope's, else {}), island (whether it is one), drops (its open drops)}): every island, every open crossing or slope
## that is not a deck away from its stop, and every deck at its stop.
func _throw_floors(box: Array) -> Array:
	var standing := _standing_stops(true)
	var floors: Array = []
	for island: Dictionary in level.get("islands", []):
		if _overlaps(island.rect_cm, box): floors.append({"id": str(island.id), "rect": island.rect_cm, "height": int(island.height_cm), "route": {}, "island": true})
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		var id := str(route.id)
		if not bool(_routes.get(id, false)) or (_stops.has(id) and not standing.has(id)) or not _overlaps(route.rect_cm, box): continue
		floors.append({"id": id, "rect": route.rect_cm, "height": int(route.get("height_cm", 0)), "route": route if route.has("axis") else {}, "island": false})
	for floor: Dictionary in floors:
		floor["drops"] = level.get("drops", []).filter(func(drop: Dictionary) -> bool: return str(drop.surface_id) == str(floor.id) and Navigation.drop_open(drop, _routes, _mechanisms.levers))
	return floors

## Throw: the height (cm) of the highest of `floors` (_throw_floors) under `point`, an open
## drop there taking it down to the drop's floor; THROW_NO_FLOOR over none. Only those lower than `under`, and slopes.
static func _throw_floor_under(point: Vector2i, floors: Array, under: int = THROW_ANY_FLOOR) -> int:
	var top := THROW_NO_FLOOR
	for floor: Dictionary in floors:
		if not Navigation.inside(point, floor.rect): continue
		var height := Navigation.stair_height(floor.route, point) if not (floor.route as Dictionary).is_empty() else int(floor.height)
		for drop: Dictionary in floor.drops:
			if Navigation.inside(point, drop.rect_cm):
				height = int(drop.height_cm)
				break
		if height < under or not (floor.route as Dictionary).is_empty(): top = maxi(top, height)
	return top

static func _overlaps(rect: Array, box: Array) -> bool:
	return mini(int(rect[0]), int(rect[2])) <= int(box[2]) and maxi(int(rect[0]), int(rect[2])) >= int(box[0]) and mini(int(rect[1]), int(rect[3])) <= int(box[3]) and maxi(int(rect[1]), int(rect[3])) >= int(box[1])

static func _along(from: Vector2i, to: Vector2i, step: int, steps: int) -> Vector2i:
	return from if steps == 0 else Vector2i(from.x + (to.x - from.x) * step / steps, from.y + (to.y - from.y) * step / steps)

func _floor_height(surface: String) -> int:
	for list: String in ["islands", "bridges", "stairs"]:
		for floor: Dictionary in level.get(list, []):
			if str(floor.id) == surface: return int(floor.get("height_cm", 0))
	return 0

## Where `slot`'s throw (power, dir) would come down now, as the aim shows it:
## {"x", "z", "height" (cm, the floor it rests on, or the water's face), "lost" (water
## or off the world)}: the rest of _throw_outcome, the one the throw itself lands by.
func throw_landing(slot: String, power: int, dir: int) -> Dictionary:
	var outcome := _throw_outcome(_players[slot], power, dir)
	return {"x": int(outcome.x), "z": int(outcome.z), "height": int(outcome.height), "lost": bool(outcome.lost)}

## Throw: the whole throw of `player` (power, dir) in the world as it stands now, the
## one calculation the aim (throw_path), the flight (_throw_flight) and the landing
## (_advance_ability_throw, through _throw_landing_at) share, live, replayed and checked
## alike: _throw_plan ("at" where the arc comes down, "touch" its height there, "step",
## "steps", "target", "bonk") and _throw_landing_at's rest from there.
func _throw_outcome(player: Dictionary, power: int, dir: int) -> Dictionary:
	var plan := _throw_plan(player, power, dir)
	return _throw_landing_at(plan.at, Vector2i(int(player.x), int(player.z)), int(plan.touch)).merged(plan)

## Throw: where an item coming down at `at`, thrown from `from`, ends up now: {"rest" (its
## item state, {} when lost), "x", "z", "height", "lost"}. A lost item comes down at `at`
## on the water's face (_water_height), never at the thrower's own height, so the marker
## and the flight end where the splash is. `touch`: its height as it comes down there.
func _throw_landing_at(at: Vector2i, from: Vector2i, touch: int = THROW_ANY_FLOOR) -> Dictionary:
	var rest := _throw_rest(at, from, touch if LowGravity.on(level) else THROW_ANY_FLOOR)
	if rest.is_empty(): return {"rest": rest, "x": at.x, "z": at.y, "height": _water_height(), "lost": true}
	return {"rest": rest, "x": int(rest.x), "z": int(rest.z), "height": int(rest.height), "lost": false}

## The height (cm) of the water round the level: its lowest floor, never above 0.
func _water_height() -> int:
	var low := 0
	for island: Dictionary in level.get("islands", []): low = mini(low, int(island.height_cm))
	return low

## Where a thrown item coming down at `at` rests now, or {} when it is lost: in
## a free item spot (a holder or a goal's pedestal) whose ring it comes down in,
## the nearest, with Abilities.THROW_SPOT_SLACK_CM to spare; else on the
## highest island there, or a platform at its stop; else on an open crossing,
## at its nearest end, on that end's floor (CarriedItems.dropped_at); else nowhere.
## On open ground it never rests inside a solid prop or a level obstacle (the rocks
## and beds pips walk round): it settles on the nearest free floor spot along its
## arc, stepping back from `at` toward `from` (the throw's start). One that settles
## in an open drop (a hole, like the well's mouth) falls through it to the floor
## below, as a pip would (Navigation.at). Nothing higher than `most` holds it (low gravity: it never goes up a wall).
func _throw_rest(at: Vector2i, from: Vector2i, most: int) -> Dictionary:
	var stops := _standing_stops(true)
	var gone := _carriers_away()
	var best: Dictionary = {}
	var best_away := 0
	for found: Dictionary in level.get("item_spots", []):
		var surface := str(found.get("surface_id", ""))
		if gone.has(str(found.id)) or not (_island(surface) or stops.has(surface)) or _spot_taken(str(found.id)) or _floor_height(surface) > most: continue
		var reach := int(found.get("radius_cm", CarriedItems.SPOT_RADIUS_CM)) + Abilities.THROW_SPOT_SLACK_CM
		var away := at.distance_squared_to(Vector2i(int(found.position_cm[0]), int(found.position_cm[1])))
		if away > reach * reach or (not best.is_empty() and away >= best_away): continue
		best = found
		best_away = away
	if not best.is_empty(): return CarriedItems.at_spot(best)
	var ground: Dictionary = {}
	for island: Dictionary in level.get("islands", []):
		if int(island.height_cm) <= most and Navigation.inside(at, island.rect_cm) and (ground.is_empty() or int(island.height_cm) > int(ground.height)): ground = {"surface_id": str(island.id), "height": int(island.height_cm), "rect": island.rect_cm}
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		var id := str(route.id)
		if not ground.is_empty() or not bool(_routes.get(id, false)) or not Navigation.inside(at, route.rect_cm) or (int(route.get("height_cm", 0)) > most and not route.has("axis")): continue
		if stops.has(id): ground = {"surface_id": id, "height": int(route.get("height_cm", 0)), "rect": route.rect_cm}
		# A stop whose deck is still on its way holds nothing yet: open air.
		elif not _stops.has(id): return CarriedItems.dropped_at(level, id, {"x": at.x, "z": at.y, "height": 0, "surface_id": id}, "")
	if ground.is_empty(): return {}
	var spot := _free_along_arc(_inset(at, ground.rect), from, ground)
	var below := _drop_under(spot, str(ground.surface_id))
	if not below.is_empty(): ground = below
	return {"holder": "", "spot": "", "x": spot.x, "z": spot.y, "height": int(ground.height), "surface_id": str(ground.surface_id)}

## The floor an open drop on `surface` at `point` lets a thrown item fall to
## ({surface_id, height}), as Navigation.at drops a pip; {} off every drop.
func _drop_under(point: Vector2i, surface: String) -> Dictionary:
	for drop: Dictionary in level.get("drops", []):
		if Navigation.drop_open(drop, _routes, _mechanisms.levers) and str(drop.surface_id) == surface and Navigation.inside(point, drop.rect_cm): return {"surface_id": str(drop.destination_surface), "height": int(drop.height_cm)}
	return {}

## Whether a thrown item at `point` on `surface` would sit in one of the level's
## obstacles (navigation.gd keeps pips out of them the same way).
func _in_obstacle(point: Vector2i, surface: String) -> bool:
	for obstacle: Dictionary in level.get("obstacles", []):
		if str(obstacle.surface_id) == surface and Navigation._circle_rect(point, THROW_ITEM_CM, obstacle.rect_cm): return true
	return false

## The nearest point to `at` on the line back to `from`, on `ground` (its island's
## rect) and off every solid and obstacle. Whole-centimetre steps, so it is the same every time;
## `at` itself when the whole line is blocked.
func _free_along_arc(at: Vector2i, from: Vector2i, ground: Dictionary) -> Vector2i:
	var steps := maxi(absi(from.x - at.x), absi(from.y - at.y))
	for step in range(steps + 1):
		var point := at if steps == 0 else Vector2i(at.x + (from.x - at.x) * step / steps, at.y + (from.y - at.y) * step / steps)
		if Navigation.inside(point, ground.rect) and not _in_solid({"x": point.x, "z": point.y, "surface_id": str(ground.surface_id)}) and not _in_obstacle(point, str(ground.surface_id)): return point
	return at

## `at` pulled THROW_EDGE_CM in from the edge of `rect` ([x0, z0, x1, z1]).
func _inset(at: Vector2i, rect: Array) -> Vector2i:
	var x0 := mini(int(rect[0]), int(rect[2])) + THROW_EDGE_CM
	var z0 := mini(int(rect[1]), int(rect[3])) + THROW_EDGE_CM
	var x1 := maxi(int(rect[0]), int(rect[2])) - THROW_EDGE_CM
	var z1 := maxi(int(rect[1]), int(rect[3])) - THROW_EDGE_CM
	return Vector2i(clampi(at.x, x0, maxi(x0, x1)), clampi(at.y, z0, maxi(z0, z1)))

func _island(surface: String) -> bool:
	return level.get("islands", []).any(func(island: Dictionary) -> bool: return str(island.id) == surface)

## Whether an item rests in item spot `spot_id` now.
func _spot_taken(spot_id: String) -> bool:
	for id: String in _item_order:
		var state: Dictionary = _mechanisms.items[id]
		if str(state.holder).is_empty() and str(state.spot) == spot_id: return true
	return false

## Swap: each pip puts down what it holds where it stands, as a put would,
## or at its crossing's nearest end on a crossing.
func _drop_for_swap() -> void:
	if not _carrying: return
	for slot: String in SLOTS:
		var id := CarriedItems.held_by(_mechanisms.items, slot)
		if id.is_empty(): continue
		var rest := _lay(_players[slot])
		if rest.is_empty(): rest = CarriedItems.dropped_at(level, str(_players[slot].surface_id), _players[slot], "")
		_mechanisms.items[id] = rest
		_legs_taken.erase(id)
		_events.append("item_put:" + id)

## Swap: a pip left high on a stone (tide rules) is the other slot now.
func _swap_extra() -> void:
	var high: Dictionary = {}
	for slot: String in _high: high[_other(slot)] = _high[slot]
	_high = high
	# Whoever stood on the other's head still does.
	for slot: String in SLOTS:
		if str(_players[slot].surface_id) == LowGravity.ON + slot: _players[slot].surface_id = LowGravity.ON + _other(slot)

## Lifesaver: a saved pip is no longer left high on a stone.
func _after_lifesaved(slot: String) -> void:
	_high.erase(slot)

## Puts item `id` down where `at` (a player) stands; false off an island or
## a platform's standing stop.
func _put(id: String, at: Dictionary) -> bool:
	var rest := _lay(at)
	if rest.is_empty(): return false
	_mechanisms.items[id] = rest
	_legs_taken.erase(id)
	_events.append("item_put:" + id)
	return true

## Where an item put down by `player` rests in the world as it is now: on a
## platform only at the stop it stands at, and never in a carrier that is away.
func _lay(player: Dictionary) -> Dictionary:
	return CarriedItems.lay(level, player, _standing_stops(), _carriers_away())

## The item spots whose carrier is away now: the start of each wound leg (no
## wheel: a bucket or sack lift) whose bucket is anywhere but its start (up the
## line, at its end, or on its way back down). An item put down in that ring,
## the live pip's or the friend's replay's, finds no bucket and rests at the
## pip's feet; the bucket comes back empty (carried_items.gd lay).
func _carriers_away() -> Dictionary:
	var away: Dictionary = {}
	for id: String in _hoists:
		if int(_hoists[id]) > 0: away[id] = true
	return away

## Whether item `state` rides in a wound carrier that is off its start, out of
## reach until it gets to the end (or back down to the start).
func _riding(state: Dictionary) -> bool:
	return str(state.holder).is_empty() and int(_hoists.get(str(state.spot), 0)) > 0

## Each wound carrier a tick along its path: up while its leg may go, back down
## otherwise; the world draws it there (kit/pieces/current.gd).
func _wind(legs: Array) -> void:
	for leg: Dictionary in legs:
		if not CarriedItems.wound(leg): continue
		var id := str(leg.from)
		_hoists[id] = mini(int(_hoists[id]) + 1, int(_hoist_ticks[id])) if _leg_may_go(leg) else maxi(int(_hoists[id]) - 1, 0)

## Whether leg `leg`'s `when` holds and its `stop` does not, now.
func _leg_may_go(leg: Dictionary) -> bool:
	if leg.has("when") and not Seven.predicate(leg.when, stage, _players, _mechanisms, _optics.signals, _open_controls()): return false
	return not (leg.has("stop") and Seven.predicate(leg.stop, stage, _players, _mechanisms, _optics.signals, _open_controls()))

## The stops the stage's platforms stand at now, by id (an item may rest there).
## `arrived`: only those whose deck has got there (_deck_meets), for a throw: the
## stop a deck sets off for holds nothing thrown until the deck is under it.
func _standing_stops(arrived: bool = false) -> Dictionary:
	var standing: Dictionary = {}
	for id: String in _stops:
		if not bool(_routes.get(id, false)): continue
		if arrived:
			var stop: Array = (_platforms[int(_stops[id])][1] as Array).filter(func(each: Dictionary) -> bool: return str(each.id) == id)
			if not _deck_meets(id, int(stop[0].height_cm)): continue
		standing[id] = true
	return standing

## The current: an item resting at a leg's start moves along it while its
## wheel shows the leg's value, `when` holds and `stop` does not; then it
## takes no other leg on that wheel value until the wheel turns or a pip
## handles it, so it moves one leg per turn of the wheel and never two a tick.
## A wound leg's item rides its carrier and reaches the end with it.
func _after_interact() -> void:
	if not _carrying: return
	if not stage.get("fall_takes", []).is_empty(): _take_on_fall()
	if not _flights.is_empty(): _advance_flights()
	var legs: Array = stage.get("current_legs", [])
	if not _hoists.is_empty(): _wind(legs)
	for id: String in _item_order:
		var state: Dictionary = _mechanisms.items[id]
		if _legs_taken.has(id):
			var taken: PackedStringArray = str(_legs_taken[id]).split("=", true, 1)
			if str(_mechanisms.controls.get(taken[0], "")) != taken[1]: _legs_taken.erase(id)
		if legs.is_empty() or not str(state.holder).is_empty() or str(state.spot).is_empty(): continue
		for leg: Dictionary in legs:
			if str(leg.from) != str(state.spot): continue
			# A leg with no wheel goes while its `when` holds (a winding board).
			var turned := "%s=%s" % [leg.control_id, leg.value] if leg.has("control_id") else ""
			if not turned.is_empty() and (str(_mechanisms.controls.get(str(leg.control_id), "")) != str(leg.value) or str(_legs_taken.get(id, "")) == turned): continue
			if CarriedItems.wound(leg):
				if int(_hoists[str(leg.from)]) < int(_hoist_ticks[str(leg.from)]): continue
			elif not _leg_may_go(leg): continue
			_mechanisms.items[id] = CarriedItems.at_spot(CarriedItems.spot(level, str(leg.to)))
			if not turned.is_empty(): _legs_taken[id] = turned
			_events.append("item_drifted:" + id)
			# A leg that loses its item ends the turn on the spot, whoever's turn it is.
			if bool(leg.get("loses", false)) and _drowned.is_empty():
				_drowned = {"slot": active_slot, "route": str(leg.to), "tick": tick, "floated": id}
				finished = true
				_events.append("item_floated:" + id)
			break