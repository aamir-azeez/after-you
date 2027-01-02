extends RefCounted
## One fixed-tick ruleset for authored switches, stairs, drops and rolling props.
## Published rules: the earlier turn runs in its own simulation, so later
## controls cannot rewrite it. Open turns (open_turns.gd) play one world with
## two input tracks: the live pip's, and the rest of the friend's latest turn,
## which moves, presses, grabs, throws, rides and drowns by its recorded
## inputs through the same code as the live pip.
const Navigation = preload("res://core/cooperative/navigation.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const StageFloors = preload("res://core/stage_floors.gd")
const RecordingPrimitives = preload("res://core/physical/recording_primitives.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const RecordingCodec = preload("res://core/v2/recording_codec.gd")
const Solid = preload("res://core/solid_footprint.gd")
const GoalPlate = preload("res://core/goal_plate.gd")
const HopPath = preload("res://core/physical/hop_path.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")
const Abilities = preload("res://core/physical/abilities.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
const ChatLines = preload("res://core/physical/chat_lines.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const TICK_RATE := 30
const MAX_TICKS := 900
const MOVE_PER_TICK := 8
const PLAYER_RADIUS := 12
## How far a shared ball eases a tick to the centre of the holder it rests in (_settle_balls).
const SETTLE_CM := 4
const COMFORT_SIMULATION_VERSION := 8
const RECEIVER_GRACE_TICKS := 300
## From these rules on a pinned definition may set its own turn lengths:
## "turn_limits": {"a_ticks": ..., "b_ticks": ...}. The definition hash covers
## it, so a packet cannot change it. Without it the published caps apply.
const FIRST_TURN_LIMITS_VERSION := 9
const MAX_DECLARED_TURN_TICKS := 9000
## Open turns (open_turns.gd) take turns up to ten minutes. Every
## open turn goes packed (core/v2/recording_codec.gd): the widest one this long
## is about 82,000 packed characters, under RecordingCodec.MAX_PACKED_CHARS
## (131,072) with room to spare, and its check replays about a sixth of its own
## length on a slow phone. The server's mirror is open-turns.ts MAX_OPEN_TURN_TICKS.
const MAX_OPEN_TURN_TICKS := 18000
## Open controls (a facade's _open_controls()): a pad holds for either pip, and
## either pip works any lever, switch or selector, so the controls carry no
## owner_slot. In the second turn the memory's toggles replay as toggles: a
## control takes the memory's value only on a tick where the memory changed it,
## and keeps the live pip's otherwise. On a tick where both change it, the
## memory's lands first and the live pip's press then turns it from there.
## The numbers live in open_controls.gd; this one both facades share.
const OPEN_RULES_VERSION := OpenControls.OPEN_RULES_VERSION
## The shared ball (open_controls.gd SHARED_BALL_RULES: open turns with a
## ball). The one world has one ball, and both pips push it as they walk, the
## friend's replay by its inputs as the live pip by the stick, p0 first on a
## tick both push; a ball a pip cannot move stops that pip. There is no offer
## or claim. Every ball pad and a ball home goal's cradle catch it when it comes
## close, ease it to their centre and let a fresh push roll it off (_ball_holders).
## A ball home stage ends when the ball is in its cradle and both pips stand on
## the cradle's floor (_at_goal).
const SHARED_BALL_RULES := OpenControls.SHARED_BALL_RULES
## Open turns: a pip keeps its footing. When a crossing under it stops being
## walkable (a held bridge or rope bridge let go, a crank bridge wound in, a
## lift or raft leaving, a stone sinking), a pip that still touches floor at
## its height (its centre, or its walk radius, over a bank) steps onto the
## nearest spot it may stand and walks on; one that touches none falls. Over
## water it drowns; anywhere else it falls into the sky ("fell" and "sky" on
## the drowned record). Either ends the turn. Decided here, so live play, the
## friend's replay, memories and replays all agree (_keep_footing).
## Open turns: the friend's replay walks off where its floor went. A step of
## the replay onto a spot that had floor in the friend's own world (this turn
## played again from its start with the live pip standing still, which is the
## world the friend played in) but has none here, because the live pip moved a
## lift or raft away or let a deck or bridge shut, takes the replay there and
## it falls (or drowns over water) as above, ending the turn. Anywhere else the
## replay keeps to its floor as the live pip does at an edge (_floor_went).
## The chapters whose crossings span water (their worlds draw it: a chapter
## descriptor's "water"). Beside the definition, like stage_catalog.gd
## tall_stones, so no definition hash moves; test_footing checks it against
## the descriptors.
const WATER_CHAPTERS := ["turn-of-the-tide", "the-falls", "fog-marsh", "pip-school"]
## Open turns: how long (ticks) a crossing whose gate lets go keeps its floor
## before it shuts, the same for every crossing in every level without a ball
## (_close_slowly; the worlds flash its edges meanwhile, kit/closing_warning.gd):
## 25 ticks, five sixths of a second, a little over half Turn of the Tide's old
## 45 (the owner found that too forgiving). No pip stepping off a pad reaches
## the far side of the crossing it holds in that time (test_footing). Then a
## pip still on it steps off or falls (_keep_footing).
const CLOSING_GRACE_TICKS := 25
## The same grace in a level with the shared ball. Its steps stand nearer the far
## bank and its ball lets crossings go as well, so in the 25 a pip could let go and
## outrun the crossing it held, which strands both pips on the side with no step.
## In 18 none can (tests/test_crossings_let_go.gd _nobody_outruns). A level whose
## crossings all let go (OpenTurns.let_go) says the same number itself.
const BALL_GRACE_TICKS := OpenTurns.LET_GO_TICKS
## What ending a turn says while a pip stands on a closing crossing.
const ON_CLOSING := "Step off the crossing before it shuts."
## How far (cm) a pip whose floor went steps back onto floor it touches: the
## nearest spot whose whole footprint stands, at most two walk radii away.
const FOOTING_REACH := PLAYER_RADIUS * 2 + 1
## What a turn ended by a drowning or a fall says (snapshot text; PlayerCopy
## shows the editable lines): the player's own pip, or the friend's (the
## memory, or under open turns the friend's replay, which fails the turn the
## same way).
const DROWNED_YOU := "Oh no, you drowned! Try again?"
const DROWNED_FRIEND := "Oh no, your friend drowned! Try again?"
const FELL_YOU := "Your pip fell! Try again?"
const FELL_FRIEND := "Your friend fell! Try again?"
## A carrier that stepped onto a crossing needing both hands dropped its item
## (the pieces rules, core/journey/simulation.gd _drop_on_hands): the item's id
## and the crossing's kind ("ladder" for a stair, "rope bridge" for a bridge).
## The card names both in the world's own words (presentation/turn_endings.gd).
const DROPPED_YOU := "You dropped the %s. It's hard to hold onto it on a %s."
const DROPPED_FRIEND := "Your friend dropped the %s. It's hard to hold onto it on a %s."
## A current leg that loses its item floated it away (the pieces rules,
## core/journey/simulation.gd _after_interact): the item's id fills the line,
## whoever's turn it was.
const FLOATED := "The %s floated away in the current."
## A throw (abilities.gd) that came down in water or off the world lost its
## item ("thrown" on the drowned record: the item's id), whoever threw it.
const THROWN := "The %s flew too far and was lost."
const RECORD_KEYS := RecordingPrimitives.RECORD_KEYS
const OUTCOME_KEYS := ["source_ready", "objective_complete"]
const CHECKPOINT_KEYS := ["schema_version", "level_id", "level_version", "definition_hash", "stage_index", "completed_stage_id", "next_stage_id", "players", "mechanisms", "previous_checkpoint_hash", "a_recording_hash", "b_recording_hash", "checkpoint_hash", "proof"]

var simulation_version := 6
var level: Dictionary = {}
var stage: Dictionary = {}
var role := "a"
var active_slot := "p0"
var first_player_slot := "p0"
var tick := 0
var finished := false
var complete := false
## {"slot", "route", "tick"} once a pip has drowned (the journey's tide rules,
## or under open turns a pip whose floor went from under it over water), with
## "fell": true when it fell instead, and "sky": true when that fall was into
## the sky; "dropped": the item's id when a carrier dropped it on a crossing
## needing both hands, or "floated": the item's id when a current leg carried
## it away (the slot is then the live pip's), or "thrown": the item's id when
## an ability throw lost it (abilities.gd; the slot is the thrower's). {} while nobody has; a turn with one is never kept
## (keeps_draft).
var _drowned: Dictionary = {}
var error := ""
var catch_assistance := true
## Open turns (open_turns.gd): this turn's number in its stage (1 for a first
## turn), the slot its friend's replay plays (the memory), and whether this
## turn may pass once that replay is over (the caller clears it when the room
## says the turn must finish the stage). `passed` once it did.
var turn_number := 1
var memory_slot := "p0"
var pass_allowed := true
var passed := false
## Open turns: H, the tick of the friend's turn this one took over at; the
## friend's replay plays its inputs from there (open_turns.gd handoff_tick).
var handoff_tick := 0
## Export the packed form (core/v2/recording_codec.gd): set for a live turn in a
## packed room, and from the record itself whenever one is replayed. Open turns
## (open_turns.gd) always export packed, in rooms and solo alike: the server
## takes no other form there, and a stage of many long turns stays small.
var packed_recordings := false
var _checkpoint: Dictionary = {}
var _prior: Dictionary = {}
var _players: Dictionary = {}
var _mechanisms: Dictionary = {}
var _routes: Dictionary = {}
var _actions: Array = []
var _checks: Array = []
var _events: Array = []
var _source: RefCounted
var _prior_frames: Array = []
var _held := false
var _hold_ticks := 0
var _hold_start := -1
var _offer_tick := -1
var _claimed := false
var _objective := false
var _comfort_entries: Dictionary = {}
## Crossing id -> the tick it shuts, for each one let go and still keeping its floor (_close_slowly).
var _closing: Dictionary = {}
## Open controls on the published rules, second turn: the lever and control
## ids the memory changed this tick ({"levers": {id: true}, "controls": {id: true}}).
var _source_toggles: Dictionary = {"levers": {}, "controls": {}}
## Open turns: whether the friend's replay held its button last tick (the
## live pip's is _held), the world hash at this turn's start, and the world at
## its tick M (replay_ticks()), which is the next turn's start, with its hash.
var _friend_held := false
var _start_hash := ""
var _handoff_world: Dictionary = {}
var _handoff_hash := ""
## Open turns, a later turn: the world it started from (load_world, read only),
## whether the live pip has done anything yet (until then this world is the
## friend's own), and the friend's own world (_friend_floor), made only when
## the replay first meets an edge after that. Not world state: it follows from
## the start and the inputs, so a turn played again from its record agrees.
var _start_world: Dictionary = {}
var _live_moved := false
var _friend_world: RefCounted = null
## Set on a friend's own world: its replay keeps to its floor as the friend did
## live, and each tick keeps the floor it walked on (_move_floor: the replay's
## routes and the levers as the pips moved).
var _plays_friend_world := false
var _move_floor: Dictionary = {}
## The digest of `level`, worked out on first use after a reset (level is set
## only by a reset, to its own deep copy, and never changed after): the state
## hash, the recording and the navigation index read it instead of digesting
## the whole definition again. "" until first used.
var _definition_hash := ""
## The level's hop rows (_hop_rows), looked up on first use.
var _hop_cache: Array = []
## The shared ball's pushes going on (_ball_holders): {ball id: {"slot": the pip
## pushing it, "dir": [dx, dz] its walk when the push began, "left": the holder
## it began in or "", "caught": whether a holder caught it on this push}}. A
## push lasts while that pip keeps walking the same way. Part of the world.
var _ball_runs: Dictionary = {}
## Each pip's walk this tick ([dx, dz] in cm), set before it steps: what keeps a push going.
var _walk_dirs: Dictionary = {}
var _hop_ready := false
## The level's item spots and the stage's hand controls that are solid
## (core/solid_footprint.gd), set at reset: a pip walks round them. [] on a
## definition without one.
var _solids: Array = []
## Open turns: each pip's ability state by slot (core/physical/abilities.gd),
## world state; {} while nobody wears one. The live pip's worn ability and its
## uses this turn ([tick, args...]) are the record's (Abilities.RECORD_KEY).
var _abilities: Dictionary = {}
var _ability_worn: Dictionary = {}
var _ability_uses: Array = []
## The set of abilities this turn may wear (AbilityCatalog.set_of): a room's is the lower of its two apps', solo is every one.
var ability_set := AbilityCatalog.BACK_ITEMS_SET
## Pips bonk (pip_contact.gd), all fixed at reset but the last four: whether this
## level plays it, its slopes, the friend's turn's cuts (walk_cuts), this turn's own,
## whether the pips still touch since their last bonk (world state), whether they met
## this tick, and the friend's walk that met the live pip.
var _bonks := false
var _slopes: Dictionary = {}
var _friend_cuts: Dictionary = {}
var _cuts: Dictionary = {}
## How many spots this turn has tried for a bank (_bank_near), for the tests.
var bank_tries := 0
var _touching := false
var _met := false
var _friend_met := Vector2i.ZERO
## Squeezing past (_squeeze): whether the pips are on their way through each other now and the way (both
## world state), and whether the live pip has stirred: walked by its own stick, or given way to its friend.
var _squeezing := false
var _squeeze_way := Vector2i.ZERO
var _stirred := false
## _room_past's last answer and all it was worked out from (_room_key), so a stick held against a friend asks
## once; and how often this turn has asked, for the tests.
var _room_asked: Array = []
var room_asks := 0
## Quick chat (chat_lines.gd): whether this room records lines (every member's app reads them), and the live pip's lines this turn as [tick, id(, step)].
var chat_enabled := false
var _chat_uses: Array = []
## Low gravity (low_gravity.gd): this level's flights and tops ({} on every other level), and the live pip's presses this turn.
var _low: Dictionary = {}
var _jumps: Array = []

## `chain`: open turns only, the stage's turns before `prior_a` (the friend's
## latest turn), oldest first. The turn starts from prior_a's hand-off world
## (kept when prior_a was played or checked, else worked out by playing the
## stage's turns once each), with the rest of prior_a replaying beside it.
func reset(definition: Dictionary, stage_id: String, checkpoint: Dictionary, prior_a: Dictionary = {}, current_role: String = "a", _rules_version: int = 0, chain: Array = []) -> bool:
	level = {}
	_definition_hash = ""
	_hop_ready = false
	stage = {}
	error = ""
	var checked: Dictionary = _proof_engine().verify_checkpoint(definition, checkpoint)
	if not checked.valid:
		error = checked.error
		return false
	if current_role not in ["a", "b"] or stage_id.is_empty() or stage_id != checkpoint.next_stage_id:
		error = "This turn does not follow the checkpoint."
		return false
	if current_role == "a" and not prior_a.is_empty():
		error = "The first turn cannot contain a partner recording."
		return false
	if current_role == "a" and not chain.is_empty():
		error = "The first turn cannot contain a partner recording."
		return false
	var start: Dictionary = {}
	if current_role == "b":
		var proof: RefCounted = _proof_engine()
		var prior_check: Dictionary = proof._verify_raw(definition, prior_a, checkpoint, chain.back() if not chain.is_empty() else {}, chain.slice(0, maxi(0, chain.size() - 1)))
		if not prior_check.valid or prior_a.get("role") != ("a" if chain.is_empty() else "b") or not prior_check.get("ready", prior_check.get("snapshot", {}).get("can_commit", false)):
			error = "The partner recording is not ready."
			return false
		if _open_turns():
			start = proof.turn_start(definition, checkpoint, prior_a, chain)
			if start.is_empty():
				error = "The partner recording is not ready."
				return false
	_reset_trusted(definition, stage_id, checkpoint, prior_a, current_role, chain, start)
	return true

## `start`: open turns only, {"world", "handoff_tick"}: the world this turn
## starts from and H. A later turn given none works it out (two_pair_proof.gd
## turn_start); a first turn starts from the checkpoint.
func _reset_trusted(definition: Dictionary, stage_id: String, checkpoint: Dictionary, prior_a: Dictionary, current_role: String, chain: Array = [], start: Dictionary = {}) -> void:
	level = definition.duplicate(true)
	_definition_hash = ""
	_hop_ready = false
	stage = stage_by_id(level, stage_id)
	var solid: Array = level.get("item_spots", []) + stage.get("levers", []) + stage.get("controls", []) + stage.get("scenery", [])
	_solids = Solid.solids(solid)
	if stage.has("floors"):
		_level_digest()
		StageFloors.keep(level, stage)
	_low = LowGravity.plan(level, stage, Solid.tops(solid))
	_jumps = []
	role = current_role
	# Open turns: the stage's first pip comes from the checkpoint (the host's on a first stage).
	first_player_slot = OpenTurns.first_slot(checkpoint) if _open_turns() else stage.first_player_slot
	# Odd turns are the first pip's, even turns the other's: before open turns, a then b.
	turn_number = 1 if role == "a" else chain.size() + 2
	active_slot = OpenTurns.slot(first_player_slot, turn_number)
	memory_slot = _other(active_slot)
	# The cap's turn must finish the stage, in Solo as in a room (which may also end it sooner).
	pass_allowed = not OpenTurns.must_finish(stage, turn_number)
	passed = false
	_checkpoint = checkpoint.duplicate(true)
	_prior = prior_a.duplicate(true)
	_players = checkpoint.players.duplicate(true)
	_mechanisms = checkpoint.mechanisms.duplicate(true)
	_routes = {}
	_actions = []
	_checks = []
	_events = []
	_held = false
	_hold_ticks = 0
	_hold_start = -1
	_offer_tick = -1
	_claimed = false
	_objective = false
	_comfort_entries = {}
	_closing = {}
	_drowned = {}
	_source_toggles = {"levers": {}, "controls": {}}
	_friend_held = false
	handoff_tick = 0
	_start_hash = ""
	_handoff_world = {}
	_handoff_hash = ""
	_start_world = {}
	_live_moved = false
	_friend_world = null
	_move_floor = {}
	_abilities = {}
	_ability_worn = {}
	_ability_uses = []
	_chat_uses = []
	_ball_runs = {}
	_walk_dirs = {}
	_bonks = PipContact.on(simulation_version)
	_slopes = PipContact.slopes(level) if _bonks else {}
	_friend_cuts = {}
	_cuts = {}
	bank_tries = 0
	_touching = false
	_squeezing = false
	_squeeze_way = Vector2i.ZERO
	_stirred = false
	_room_asked = []
	room_asks = 0
	tick = 0
	finished = false
	complete = false
	error = ""
	_prior_frames = expand_recording_inputs(prior_a)
	_source = null
	_reset_mechanics()
	if role == "b" and not _open_turns():
		# Published rules: the memory replays in its own world.
		_source = _new_simulation()
		_source.simulation_version = simulation_version
		_source.catch_assistance = bool(prior_a.catch_assistance)
		_source._reset_trusted(definition, stage_id, checkpoint, {}, "a")
	_refresh_routes()
	if not _open_turns(): return
	if role == "b":
		if start.is_empty(): start = _proof_engine().turn_start(definition, checkpoint, prior_a, chain)
		if start.is_empty(): start = _played_start(definition, stage_id, checkpoint, prior_a, chain)
		if start.world.is_empty():
			error = "The partner recording is not ready."
			return
		load_world(start.world, int(start.handoff_tick))
		_friend_cuts = start.get("cuts", {})
	elif _bonks: _part_at_start()
	_start_hash = world_hash()
	if replay_ticks() == 0:
		_fire_swap()
		_keep_handoff()

func step(input: Dictionary = {}) -> Dictionary:
	_tick(input)
	return snapshot()

## One tick without building a snapshot: what a memory and a check play.
func _tick(input: Dictionary = {}) -> void:
	if finished or not error.is_empty() or level.is_empty(): return
	if not RecordingPrimitives.valid_input(input):
		error = "Unsupported control input."
		return
	_events = []
	_walk_dirs = {}
	var previous_routes := _routes.duplicate()
	var frame := quantize_input(input)
	_append_frame(frame)
	if int(frame.x) != 0 or int(frame.z) != 0 or bool(frame.action) or frame.has(LowGravity.PRESS): _live_moved = true
	if _open_turns(): _play_both(frame)
	else:
		if role == "b": _advance_source()
		_refresh_routes()
		if not _objective: _move(frame)
		_after_move()
		_refresh_routes()
		if not _objective and bool(frame.action) and not _held: _interact()
		_after_interact()
		_held = bool(frame.action)
		_refresh_routes()
	for route_id: String in _routes:
		if _routes[route_id] and not bool(previous_routes.get(route_id, false)): _events.append("bridge_opened:" + route_id)
	if _open_turns(): _keep_footing(previous_routes)
	if _shared_ball(): _roll_off_shut()
	_check_hazards()
	if not _abilities.is_empty(): _ability_hazards(previous_routes)
	if role == "a": _update_source_readiness()
	if _shared_ball():
		_end_pushes()
		_settle_balls()
		_fit_ball()
	elif role == "b" and stage.goal_policy.kind == "ball_home": _check_ball_home()
	# Open turns: the goal holds while both pips stand at it (open_turns.gd), a ball home goal with its ball in.
	if role == "b" and _open_turns(): _objective = _at_goal(active_slot) and _at_goal(memory_slot) and _goal_filled()
	tick += 1
	# Only a hazard (_check_hazards) can have ended the turn before this point.
	# Open turns finish the moment both pips are at the lit goal; the rest of the friend's replay is dropped.
	if role == "b" and _objective and (_open_turns() or tick >= int(_prior.duration_ticks)) and not finished and _may_complete():
		complete = true
		finished = true
		if _keeps_routes_at_completion():
			if _shared_ball(): _roll_off_at_the_end()
			for route_id: String in _routes:
				if route_id not in _mechanisms.latched_bridges and _kept_open(route_id): _mechanisms.latched_bridges.append(route_id)
		_mechanisms.latched_bridges.sort()
		_events.append("stage_complete")
	if tick >= duration_limit():
		finished = true
		_events.append("turn_finished")
	if _open_turns() and tick == replay_ticks():
		_fire_swap()
		_keep_handoff()
	if (tick % TICK_RATE == 0 or finished) and not _plays_friend_world: _checks.append({"tick":tick,"state_hash":state_hash()})

const SLOTS := ["p0", "p1"]
const STILL := {"x": 0, "z": 0, "action": false}

## Open turns: one tick of the one world. Each pip walks by its own input,
## the live pip by `frame` and the other by the friend's replay (standing once
## it is over, and in a first turn), then each presses; p0 goes first both
## times, so a pip does the same live or replayed, and the world differs from
## the friend's turn only by what the live pip does differently.
func _play_both(frame: Dictionary) -> void:
	var frames := {active_slot: frame, memory_slot: _friend_frame()}
	_ready_abilities(frames)
	_before_moves()
	_refresh_routes()
	if _plays_friend_world: _move_floor = {"routes": _routes.duplicate(), "levers": _mechanisms.levers.duplicate()}
	# An ability may hold a pip back; bonks and plain moves walk the same frames.
	var walking := frames
	if not _abilities.is_empty():
		walking = frames.duplicate()
		for slot: String in SLOTS:
			if _abilities.has(slot): walking[slot] = Abilities.held_back(_abilities[slot], frames[slot])
	if _bonks: _move_bodies(walking)
	else:
		for slot: String in SLOTS: _move(walking[slot], slot)
	for slot: String in SLOTS: _after_move(slot)
	_refresh_routes()
	var held := {active_slot: _held, memory_slot: _friend_held}
	for slot: String in SLOTS:
		if bool(frames[slot].action) and not bool(held[slot]) and _drowned.is_empty(): _interact(slot)
	for slot: String in SLOTS:
		if frames[slot].has(Abilities.USE): _use_ability(slot, frames[slot][Abilities.USE])
	for slot: String in SLOTS:
		if frames[slot].has(ChatLines.USE): _say(slot, frames[slot][ChatLines.USE])
	_after_interact()
	if not _abilities.is_empty(): _advance_abilities()
	_held = bool(frame.action)
	_friend_held = bool(frames[memory_slot].action)
	_refresh_routes()

# --- Pips bonk (core/physical/pip_contact.gd): levels whose definition asks for it ---

## Open turns: the steps each of this turn's bonks cut, {tick: steps walked before the
## live pip met its friend}. The next turn's replay of this one walks just as far
## (_friend_reach), wherever its live pip stands by then.
func walk_cuts() -> Dictionary:
	return _cuts.duplicate()

## Both pips move, p0 first; right after the friend's replay has moved, the live
## pip gives way to it.
func _move_bodies(frames: Dictionary) -> void:
	_met = false
	for slot: String in SLOTS:
		if slot == active_slot:
			_move_you(frames[slot])
			continue
		if role != "b":
			_move(frames[slot], slot)
			continue
		_friend_met = Vector2i.ZERO
		var yours := _own_stone()
		var there := _comes_onto(yours)
		_move(frames[slot], slot)
		var on: Variant = _friend_cuts.get(_squeeze_key(handoff_tick + tick))
		if on is Array and _drowned.is_empty(): _on_foot({"x": int(on[0]), "z": int(on[1])}, slot)
		if not _drowned.is_empty(): return
		var stood := PipContact.at(_players[active_slot])
		if not there and not _squeezing and not _lets_by(active_slot) and _comes_onto(yours):
			if not _knock_off(_friend_heading()): _bonk("aside", active_slot)
		elif _friend_met != Vector2i.ZERO: _give_way(_friend_met)
		# At rest it stood there in the friend's own turn too, which walked by as near as this.
		elif not _squeezing and not _rests(active_slot) and _overlapped(): _make_room(frames)
		if PipContact.at(_players[active_slot]) != stood: _stirred = true
	# A hop held toward a friend's stone keeps meeting them from a stone away.
	if _touching and not _met and not PipContact.near(_players.p0, _players.p1, PipContact.PART_CM): _touching = false
	if _squeezing and _clear_of_each_other(): _squeezing = false

# Squeezing past: a pip at rest (its turn over, or not begun to move) that stands where
# there is no room to go round it lets the other through. A turn and its replay ask the same
# questions at the same steps (_stops_at_friend), so past a pip at rest it plays back as walked.

## Whether `slot`'s pip is at rest: the friend once its turn has played out, the live pip
## until it first stirs (a lift may carry it meanwhile, as it did in the friend's turn).
func _rests(slot: String) -> bool:
	var pip: Dictionary = _players[slot]
	if pip.has("hop") or LowGravity.aloft(pip): return false
	if slot == active_slot: return not _stirred
	return role != "b" or handoff_tick + tick >= _prior_frames.size()

## Whether `slot`'s pip would let the other one by: at rest, and not on a piece that holds one pip.
func _lets_by(slot: String) -> bool:
	return _rests(slot) and not _holds_one(str(_players[slot].surface_id))

## `slot`'s pip starts through the other one, walking `way`: neither is in the other's way
## until they stand clear, whatever they do meanwhile.
func _squeeze(slot: String, way: Vector2i) -> void:
	_squeezing = true
	_squeeze_way = way
	_events.append("squeeze:" + slot)

func _clear_of_each_other() -> bool:
	if _players.p0.has("hop") or _players.p1.has("hop"): return false
	var stones: Array = SLOTS.map(func(slot: String) -> String: return _stone_under(PipContact.at(_players[slot])))
	return stones[0] != stones[1] if stones != ["", ""] else not _overlapped()

## The live pip's move. Stopped halfway past a friend at rest it walks on by itself until
## it is clear, as a hop is finished, so nobody rests inside the other. The turn keeps those
## steps with its cuts, and its replay takes them too.
func _move_you(frame: Dictionary) -> void:
	var before := PipContact.at(_players[active_slot])
	if int(frame.x) != 0 or int(frame.z) != 0: _stirred = true
	_move(frame, active_slot)
	var you: Dictionary = _players[active_slot]
	var after := PipContact.at(you)
	if _squeezing and _drowned.is_empty() and not you.has("hop"):
		if after != before: _squeeze_way = after - before
		elif not bool(frame.action) and _rests(memory_slot) and not _in_goal(you, active_slot): _squeeze_on()

static func _squeeze_key(at: int) -> String:
	return "squeeze:%d" % at

## One step on the way out of the friend: on the way it was going, else back, else aside.
func _squeeze_on() -> void:
	var here := PipContact.at(_players[active_slot])
	var gap := PipContact.at(_players[memory_slot]) - here
	var way := _squeeze_way if _squeeze_way != Vector2i.ZERO else -gap
	var on := Vector2i(1 if way.x >= 0 else -1, 0) if absi(way.x) >= absi(way.y) else Vector2i(0, signi(way.y))
	for each: Vector2i in [on, -on, Vector2i(on.y, on.x), -Vector2i(on.y, on.x)]:
		var axis := 0 if each.x != 0 else 1
		var far := gap[axis] * each[axis] + PipContact.BODY_CM
		if int(_straight(active_slot, _players[active_slot], axis, each[axis], far, true)[1]) < far: continue
		_squeeze_way = each
		_cuts[_squeeze_key(tick)] = [each.x * 100, each.y * 100]
		_on_foot({"x": each.x * 100, "z": each.y * 100}, active_slot)
		return

## Whether `slot`'s pip, met by the other, has room to go round it. Along the line between
## them: it looks how far on it would get walking straight through (up to a shoulder past the
## other), then whether it gets as far a shoulder to either side, stepping out from where it is
## and back in behind. No room is when neither side does: a narrow crossing, a doorway, the
## mouth of either, the end of a narrow way.
func _room_past(slot: String) -> bool:
	var pip: Dictionary = _players[slot]
	var here := PipContact.at(pip)
	var there := PipContact.at(_players[_other(slot)])
	var gap := there - here
	var axis := 0 if absi(gap.x) >= absi(gap.y) else 1
	var way := 1 if gap[axis] >= 0 else -1
	# Behind it with a step to spare, or only a pip on the very centimetre would fit.
	var past := absi(gap[axis]) + PipContact.SHOULDER_CM + MOVE_PER_TICK
	var through: int = _straight(slot, pip, axis, way, past)[1]
	for side: int in [-1, 1]:
		var out := gap[1 - axis] + side * PipContact.SHOULDER_CM
		var beside := _straight(slot, pip, 1 - axis, signi(out), absi(out))
		if int(beside[1]) < absi(out): continue
		var behind := _straight(slot, beside[0], axis, way, through)
		if int(behind[1]) < through: continue
		if through < past or int(_straight(slot, behind[0], 1 - axis, -signi(out), absi(out))[1]) >= absi(out): return true
	return false

## How far `slot`'s pip gets walking straight from `from` along `axis` toward `way`, up to
## `far` cm: [where it ends, cm]. A footing at a time, and cm by cm where that fails (onto a
## slope, up to an edge).
func _straight(slot: String, from: Dictionary, axis: int, way: int, far: int, unasked: bool = false) -> Array:
	var gone := 0
	var fine := 0
	while gone < far:
		var stride := 1 if fine > 0 else mini(PLAYER_RADIUS, far - gone)
		var to := PipContact.at(from)
		to[axis] += way * stride
		var spot := _footing_at(slot, from, to, unasked)
		if spot.is_empty():
			if stride == 1: break
			fine = stride
			continue
		from = spot
		gone += stride
		fine = maxi(0, fine - 1)
	return [from, gone]

## Where `slot`'s pip stands having walked from `from` straight to `to`, a footing away at most, or {}.
## `unasked`: a step nobody made, so never onto another crossing (it may take both hands, or be
## shutting), through a hatch, against a ball or into a swing's lane.
func _footing_at(slot: String, from: Dictionary, to: Vector2i, unasked: bool) -> Dictionary:
	var stair: Dictionary = _slopes.get(str(from.surface_id), {})
	var level_there := from
	if not stair.is_empty():
		level_there = from.duplicate()
		level_there.height = Navigation.stair_height(stair, to)
		if stair.has("one_way") and int(level_there.height) < int(from.height): return {}
	var spot := Navigation.at(level, _routes, _mechanisms.levers, level_there, to.x, to.y, slot, PLAYER_RADIUS, unasked, _navigation_cells())
	if spot.is_empty() or _in_solid(spot, from) or not _may_step(level_there, spot): return {}
	if not unasked: return spot
	var surface := str(spot.surface_id)
	if surface != str(from.surface_id) and _routes.has(surface) and (_stone_row(from).is_empty() or _stone_row(spot).is_empty()): return {}
	if _closing.has(surface) and not _closing.has(str(from.surface_id)): return {}
	if absi(int(spot.height) - int(level_there.height)) > Navigation.STEP_CM or not _safe_spot(spot): return {}
	return {} if _pushes(from, to.x, to.y, int(spot.height), Vector2i.ZERO, slot, false, _navigation_cells()) == null else spot

func _stone_row(pip: Dictionary) -> Dictionary:
	return HopPath.row_at(_hop_cache, int(pip.x), int(pip.z))

func _overlapped() -> bool:
	return PipContact.near(_players.p0, _players.p1, PipContact.BODY_CM) and PipContact.level_with(_players.p0, _players.p1, _slopes)

## A stage opens where the last one ended. Pips that ended inside each other (a finish
## from before this rule, or a squeeze) stand apart before the first tick, so every
## phone, replay and check starts from the same two spots.
func _part_at_start() -> void:
	if not _overlapped(): return
	for slot: String in ["p1", "p0"]:
		var spot := _clear_spot(slot, PipContact.PART_CM)
		if spot.is_empty(): continue
		_players[slot] = spot
		return

## The nearest spot on `slot`'s own floor, `apart` cm from the other pip, that it can walk
## straight to ({} for none), its own side of a goal first. `quick` looks no further along a
## way than its first spot that far, and `keep`s the pip on its pad or goal (_aside_at).
func _clear_spot(slot: String, apart: int, quick: bool = false, keep: bool = false) -> Dictionary:
	var here := PipContact.at(_players[slot])
	var other := PipContact.at(_players[_other(slot)])
	var side := 1 if slot == "p1" else -1
	var tried: Dictionary = {}
	for reach in range(PipContact.WAYS_STEP_CM, PipContact.WAYS_OUT_CM + 1, PipContact.WAYS_STEP_CM):
		for way: Vector2i in PipContact.WAYS:
			var to := here + Vector2i(way.x * side, way.y) * reach / 16
			if tried.has(way) or to.distance_squared_to(other) < apart * apart: continue
			if quick: tried[way] = true
			var spot := _aside_at(slot, to, keep)
			if spot.is_empty() or str(spot.surface_id) != str(_players[slot].surface_id): continue
			var open := true
			for step in range(PipContact.ASIDE_CM, reach, PipContact.ASIDE_CM):
				if _aside_at(slot, here + (to - here) * step / reach, keep).is_empty():
					open = false
					break
			if open: return spot
	return {}

## How many of a walk's `steps` this tick the friend's replay takes: those its own turn took.
func _friend_reach(slot: String, steps: int) -> int:
	if slot != memory_slot or role != "b": return steps
	# A bonk in the air keeps a list (low_gravity.gd), for a pip in the air.
	var kept: Variant = _friend_cuts.get(handoff_tick + tick)
	var cut: int = kept if kept is int else steps
	# The friend bonked here in its own turn: it shows while the live pip still stands there.
	if cut < steps and PipContact.near(_players[slot], _players[active_slot], PipContact.BODY_CM + MOVE_PER_TICK): _bonk("into", slot)
	return cut

## The one question a walking pip asks before a step `unit` on its way `heading`, live or replayed:
## whether it stops there, `walked` steps into this tick, at its friend. Only the live pip does; the
## replay notes that the live pip is in its way (_give_way).
func _stops_at_friend(slot: String, unit: Vector2i, heading: Vector2i, walked: int) -> bool:
	if not _walks_into(slot, unit, heading): return false
	if slot == active_slot:
		_cuts[tick] = walked
		_bonk("into", active_slot)
		return true
	if _friend_met == Vector2i.ZERO: _friend_met = heading
	return false

## Whether `slot`'s pip, walking `heading`, meets the other pip with this step `unit`, or
## with the hop it would take off on. One that lets it by, with no room to go round it, is squeezed past.
func _walks_into(slot: String, unit: Vector2i, heading: Vector2i) -> bool:
	if unit == Vector2i.ZERO or _squeezing: return false
	var pip: Dictionary = _players[slot]
	var other: Dictionary = _players[_other(slot)]
	var from := PipContact.at(pip)
	var hops := not _hop_cache.is_empty() and _hops_into(from + unit, unit, pip, other)
	if not hops and not (PipContact.meets(from, from + unit, heading, PipContact.at(other)) and _level_with(pip, other) and not _rides_apart(pip, other)): return false
	if not _lets_by(_other(slot)): return true
	if not hops:
		# Along a row of stones it walks up to the rim; it meets the other where the hop lands.
		var row := _stone_row(pip) if not _stone_row(pip).is_empty() else _stone_row(other)
		if not row.is_empty(): return absi(heading[int(row.axis)]) < absi(heading[1 - int(row.axis)])
		var asked := _room_key(slot).hash()
		if _room_asked.is_empty() or _room_asked[0] != asked:
			room_asks += 1
			_room_asked = [asked, _room_past(slot)]
		if _room_asked[1]: return true
	_squeeze(slot, heading)
	return false

## Whether a step to `to` leaves a stone (or the bank) on a hop whose landing the other pip
## stands on or hops to, or that it comes the other way along.
func _hops_into(to: Vector2i, unit: Vector2i, pip: Dictionary, other: Dictionary) -> bool:
	var row := HopPath.row_at(_hop_cache, to.x, to.y)
	if row.is_empty() or not bool(_routes.get(row.id, false)): return false
	var axis := int(row.axis)
	if unit[axis] == 0 or HopPath.on_stone(row, to[axis]): return false
	var land := to
	land[axis] = HopPath.landing(_hop_cache, row, to[axis], signi(unit[axis]))
	var end := _hop_end(other)
	var stone := _stone_under(land)
	if not stone.is_empty() and (stone == _stone_under(end) or (other.has("hop") and stone == _stone_under(PipContact.at(other)))): return true
	var here := _stone_under(PipContact.at(pip))
	if other.has("hop") and not here.is_empty() and here == _stone_under(end): return true
	return stone.is_empty() and land.distance_squared_to(end) < PipContact.BODY_CM * PipContact.BODY_CM

func _stone_under(point: Vector2i) -> String:
	return HopPath.stone_at(_hop_cache, point.x, point.y)

## Where `pip` stands, or lands once its hop is over.
func _hop_end(pip: Dictionary) -> Vector2i:
	var end := PipContact.at(pip)
	if pip.has("hop"): end[0 if int(pip.hop[0]) != 0 else 1] = int(pip.hop[4])
	return end

func _is_on(slot: String, stone: String) -> bool:
	return not stone.is_empty() and stone == _stone_under(PipContact.at(_players[slot]))

## The stone the live pip is on, or springs back to; "" off the stones and while it hops on.
func _own_stone() -> String:
	if _hop_rows().is_empty(): return ""
	var you: Dictionary = _players[active_slot]
	return "" if you.has("hop") and you.hop.size() <= 5 else _stone_under(_hop_end(you))

## Whether the friend is on stone `yours`, or in the air to it and already touching the live pip.
func _comes_onto(yours: String) -> bool:
	if yours.is_empty(): return false
	var friend: Dictionary = _players[memory_slot]
	return _is_on(memory_slot, yours) or (friend.has("hop") and yours == _stone_under(_hop_end(friend)) and PipContact.near(friend, _players[active_slot], PipContact.BODY_CM))

func _friend_heading() -> Vector2i:
	var hop: Array = _players[memory_slot].get("hop", [])
	if not hop.is_empty(): return Vector2i(int(hop[0]), int(hop[1]))
	if _friend_met != Vector2i.ZERO: return _friend_met
	var gap := PipContact.at(_players[active_slot]) - PipContact.at(_players[memory_slot])
	return gap if gap != Vector2i.ZERO else Vector2i(1, 0)

## One bonk as the pips meet; the next only once they have parted (PART_CM). `how`:
## "into" (`slot` walked into the other), "aside" or "off" (it gives way).
func _bonk(how: String, slot: String) -> void:
	if not _touching or how == "off": _events.append("bonk:%s:%s" % [how, slot])
	_touching = true
	_met = true

## The friend's replay, walking `heading`, met the live pip: along a place with no room
## for two (PipContact.spans) it knocks it off, anywhere else, or where every side there is
## closed in, the live pip steps aside or is squeezed past.
func _give_way(heading: Vector2i) -> void:
	var you: Dictionary = _players[active_slot]
	if you.has("hop") or not HopPath.row_at(_hop_cache, int(you.x), int(you.z)).is_empty(): return
	var narrow := false
	var along := false
	if not _rides(str(you.surface_id)):
		var spans := PipContact.spans(level, _routes, you, active_slot)
		for across in range(2):
			if not PipContact.is_narrow(spans[across]): continue
			narrow = true
			along = along or absi(heading[1 - across]) >= absi(heading[across])
	if along and _knock_off(heading): return
	# Its friend comes from the side of a narrow place: there is room along it, or none at all.
	if not _step_aside(heading) and narrow and not along and str(_players[memory_slot].surface_id) == str(you.surface_id) and _knock_off(heading): return
	_bonk("aside", active_slot)

## The live pip stands inside its friend, who walks past it or stopped there: left alone (no
## stick, nothing held, not at the goal) it steps a body clear where the floor has room. Only
## while the friend's turn still plays: the next turn's replay walks this one from there on by
## its inputs, so a step nobody made would send it elsewhere.
func _make_room(frames: Dictionary) -> void:
	var yours: Dictionary = frames[active_slot]
	if handoff_tick + tick >= _prior_frames.size() or int(yours.x) != 0 or int(yours.z) != 0 or bool(yours.action): return
	var you: Dictionary = _players[active_slot]
	var friend: Dictionary = _players[memory_slot]
	if you.has("hop") or friend.has("hop") or _rides_apart(you, friend) or _in_goal(you, active_slot) or not HopPath.row_at(_hop_cache, int(you.x), int(you.z)).is_empty(): return
	var here := PipContact.at(you)
	var heading := Vector2i(int(frames[memory_slot].x), int(frames[memory_slot].z))
	if heading == Vector2i.ZERO:
		var spot := _clear_spot(active_slot, PipContact.BODY_CM, true, true)
		if not spot.is_empty(): _step_to(PipContact.at(spot))
		return
	var gap := here - PipContact.at(friend)
	if gap.x * heading.x + gap.y * heading.y <= 0: return
	var aside := PipContact.across(PipContact.at(friend), heading, here)
	var step := PipContact.clear_step(heading, aside, -1 if aside < 0 else 1, PipContact.BODY_CM)
	if not _aside_at(active_slot, here + step).is_empty(): _step_to(here + step)

## The live pip, met by its friend walking `heading`, loses its place on a stone or
## where the floor is narrow: it steps back onto the bank it still touches, else it falls
## or drowns as when a crossing goes from under it. The record's "bonked" is the point
## (cm) past the floor's side it goes over, for the screen. False where every side is
## closed in: it keeps its place.
func _knock_off(heading: Vector2i) -> bool:
	var you: Dictionary = _players[active_slot]
	var bank := _bank_near(you)
	if not bank.is_empty():
		_bonk("off", active_slot)
		_players[active_slot] = bank
		_events.append("stepped_back:" + active_slot)
		return true
	var over := PipContact.way_over(level, PipContact.spans(level, _routes, you, active_slot), PipContact.at(you), heading)
	if over.is_empty(): return false
	_bonk("off", active_slot)
	_lose_footing(active_slot, str(you.surface_id))
	_drowned["bonked"] = over
	return true

## The bank `you`, knocked off its floor, steps back onto: off a crossing, the nearest
## island it touches; off a narrow island, another one with room for two. Only each
## island's nearest point a footing in from its edges is tried (on every narrow floor on
## offer that is the spot a search of the whole reach finds, at a fraction of its time).
func _bank_near(you: Dictionary) -> Dictionary:
	if _routes.has(str(you.surface_id)): return _footing_near(you, active_slot, _navigation_cells(), {})
	var here := PipContact.at(you)
	var found: Dictionary = {}
	var nearest := FOOTING_REACH * FOOTING_REACH + 1
	var inset := Vector2i(PLAYER_RADIUS, PLAYER_RADIUS)
	for rect: Array in PipContact.banks(level, you, FOOTING_REACH):
		var point := here.clamp(Vector2i(int(rect[0]), int(rect[1])) + inset, Vector2i(int(rect[2]), int(rect[3])) - inset)
		# Of two banks as near, the level's first.
		if here.distance_squared_to(point) >= nearest: continue
		bank_tries += 1
		var spot := Navigation.at(level, {}, _mechanisms.levers, you, point.x, point.y, active_slot, PLAYER_RADIUS, false, _navigation_cells())
		if spot.is_empty() or str(spot.surface_id) == str(you.surface_id) or _in_solid(spot): continue
		if PipContact.spans(level, _routes, spot, active_slot).any(PipContact.is_narrow): continue
		found = spot
		nearest = here.distance_squared_to(point)
	return found

## The live pip steps out of its friend's way: to the side it is already on when it
## can walk clear there, else to the other, a whole body where there is room and just out of
## its way where there isn't; where nothing is free it stays (false). From the middle of the way
## a whole body to the other side comes first.
func _step_aside(heading: Vector2i) -> bool:
	var friend := PipContact.at(_players[memory_slot])
	var here := PipContact.at(_players[active_slot])
	var aside := PipContact.across(friend, heading, here)
	var side := -1 if aside < 0 else 1
	var ways := [[side, PipContact.BODY_CM], [side, PipContact.SHOULDER_CM], [-side, PipContact.BODY_CM], [-side, PipContact.SHOULDER_CM]]
	if 4 * aside * aside <= PipContact.SHOULDER_CM * PipContact.SHOULDER_CM * heading.length_squared(): ways = [ways[0], ways[2], ways[1], ways[3]]
	for way: Array in ways:
		var step := PipContact.clear_step(heading, aside, way[0], way[1])
		# The whole way there, not just its end: something slim in between would stop it short for good.
		var stood: Dictionary = _players[active_slot]
		var clear := _step_to(here + step, PipContact.WAYS_OUT_CM)
		_players[active_slot] = stood
		if not clear: continue
		_step_to(here + step)
		return true
	return false

## Moves the live pip toward `to`, cm by cm, as far as `far` (one tick gives way ASIDE_CM);
## false where something stops it first.
func _step_to(to: Vector2i, far: int = PipContact.ASIDE_CM) -> bool:
	var here := PipContact.at(_players[active_slot])
	var step := to - here
	var count := maxi(absi(step.x), absi(step.y))
	for index in range(1, mini(count, far) + 1):
		var spot := _aside_at(active_slot, here + Vector2i(roundi(float(step.x * index) / count), roundi(float(step.y * index) / count)))
		if spot.is_empty(): return false
		for key: String in LowGravity.KEPT:
			if _players[active_slot].has(key): spot[key] = _players[active_slot][key]
		_players[active_slot] = spot
	return true

## Where `slot`'s pip stands if it steps aside to `to`, or {} where it may not: only its
## own floor or an island level with it, never a drop, a solid, a ball, a crossing
## that is closing or a swing's lane, and (`keep`) never off the pad or goal it stands on.
func _aside_at(slot: String, to: Vector2i, keep: bool = true) -> Dictionary:
	var you: Dictionary = _players[slot]
	var spot := Navigation.at(level, _routes, _mechanisms.levers, you, to.x, to.y, slot, PLAYER_RADIUS, true, _navigation_cells())
	if spot.is_empty() or _in_solid(spot, you) or not _may_step(you, spot) or not _safe_spot(spot): return {}
	var surface := str(spot.surface_id)
	if surface != str(you.surface_id) and (_routes.has(surface) or absi(int(spot.height) - int(you.height)) > Navigation.STEP_CM): return {}
	if _closing.has(surface) and not _closing.has(str(you.surface_id)): return {}
	if _pushes(you, to.x, to.y, int(spot.height), Vector2i.ZERO, slot, false, _navigation_cells()) == null: return {}
	if not keep: return spot
	for pad: Dictionary in stage.get("pressure_pads", []):
		if _near_entity(you, pad) and not _near_entity(spot, pad): return {}
	if _in_goal(you, slot) and not _in_goal(spot, slot): return {}
	return spot

## A facade's own floors that carry pips (a lift, a raft, a wheel car, a turning
## bridge): nobody is knocked off one. None here.
func _rides(_surface: String) -> bool:
	return false

## Whether a facade's crossing `surface` holds one pip only (a sinking stone). None here.
func _holds_one(_surface: String) -> bool:
	return false

## All that _room_past's answer hangs on: both pips, the crossings open, the levers that open hatches
## (no other lever, and no ball: a look past the other pip reads neither) and a facade's floors on their way.
func _room_key(slot: String) -> Array:
	var hatches: Array = level.get("drops", []).map(func(drop: Dictionary) -> bool: return bool(_mechanisms.levers.get(str(drop.get("requires_lever", "")), false)))
	return [slot, _players[slot], _players[_other(slot)], _routes, hatches, _moving_floors()]

## Where a facade's floors that move stand now, as far as a pip could step onto or off them. None here.
func _moving_floors() -> Array:
	return []

## Whether two pips stand at one height, so their bodies meet.
func _level_with(a: Dictionary, b: Dictionary) -> bool:
	return PipContact.level_with(a, b, _slopes)

## Whether one of two pips is on a deck still on its way, out of the other's reach.
func _rides_apart(_a: Dictionary, _b: Dictionary) -> bool:
	return false

## Whether a pip may be moved to `_spot` (a facade's own dangers there). Always, here.
func _safe_spot(_spot: Dictionary) -> bool:
	return true

# --- Open turns: quick chat (core/physical/chat_lines.gd) ---

## `slot` says a line: an event for the screens to show over its pip, and, for the live pip, a
## line of this turn's record. Never reaches the world or its hash. The live pip's lines are kept
## only when this room reads them (chat_enabled), at most MAX_LINES a turn and COOLDOWN_TICKS apart,
## so a replay of the record says exactly what was said; the friend's replay shows what it holds.
func _say(slot: String, args: Variant) -> void:
	if not ChatLines.valid_use(args): return
	if slot == active_slot:
		if not chat_enabled or _chat_uses.size() >= ChatLines.MAX_LINES: return
		if not _chat_uses.is_empty() and tick < int(_chat_uses[-1][0]) + ChatLines.COOLDOWN_TICKS: return
		_chat_uses.append([tick] + args.map(func(value: Variant) -> int: return int(value)))
	_events.append("chat:%s:%s" % [slot, ChatLines.code_of(args)])

## Ticks until the live pip may say another line (0: now), or -1 when this turn's lines are used up.
func chat_wait() -> int:
	if _chat_uses.size() >= ChatLines.MAX_LINES: return -1
	if _chat_uses.is_empty(): return 0
	return maxi(0, int(_chat_uses[-1][0]) + ChatLines.COOLDOWN_TICKS - tick)

# --- Open turns: abilities (core/physical/abilities.gd) ---

## Before the pips move: every seconds rest a tick shorter; at tick 0 a pip
## puts on the ability its frame wears (the live pip's, and in a second turn
## the friend's, whose replay starts at its own tick 0); the live pip's worn
## goes on its record.
func _ready_abilities(frames: Dictionary) -> void:
	for slot: String in _abilities:
		if int(_abilities[slot].cool) > 0: _abilities[slot].cool = int(_abilities[slot].cool) - 1
	if tick != 0: return
	for slot: String in SLOTS:
		var worn: Variant = frames[slot].get(Abilities.WORN)
		if worn is Dictionary:
			_abilities[slot] = Abilities.wear(_abilities.get(slot, {}), str(worn.id), int(worn.level), _players[slot])
			if slot == active_slot: _ability_worn = {"id": str(worn.id), "level": int(worn.level)}.merged({Abilities.FLIGHT: worn[Abilities.FLIGHT]} if worn.has(Abilities.FLIGHT) else {})
		# A live pip wearing nothing this turn takes its ability off.
		elif slot == active_slot: _abilities.erase(slot)

## The pip's own turn number: this turn for the live pip, the turn before for
## the friend's replay (it plays the friend's own turn), so a rest by turns
## counts the same live and replayed.
func _own_turn(slot: String) -> int:
	return turn_number if slot == active_slot else turn_number - 1

## `slot`'s pip uses its ability with `args` (Abilities.valid_use), if it is
## ready: sleep only rests (the doze is the screen's), swap waits for the
## hand-over (_fire_swap), throw throws what it holds (_ability_throw),
## squirter and the fishing rod only show something (_advance_abilities), and
## lifesaver and yo-yo are never used by hand (_ability_hazards).
## The live pip's accepted uses go on its record, and only while it wears its
## ability this turn.
func _use_ability(slot: String, args: Array) -> void:
	var state: Dictionary = _abilities.get(slot, {})
	var own := _own_turn(slot)
	if not _drowned.is_empty() or not Abilities.ready(state, own) or (slot == active_slot and _ability_worn.is_empty()): return
	var id := str(state.id)
	match id:
		AbilityCatalog.SLEEP, AbilityCatalog.SWAP:
			if not args.is_empty(): return
			if id == AbilityCatalog.SWAP: state.armed = true
		AbilityCatalog.THROW:
			# [] is the aim backed out of: the item stays in hand and the rest starts as for a throw.
			if not args.is_empty() and (args.size() < 2 or not _ability_throw(slot, int(args[0]), int(args[1]), args.size() == 3)): return
		AbilityCatalog.SQUIRTER:
			if not args.is_empty():
				var shot := _ability_squirt(slot, int(args[0]), int(args[1])) if args.size() == 2 else {}
				if shot.is_empty(): return
				state.shot = shot
		AbilityCatalog.FISHING_ROD:
			var line := _ability_cast(slot) if args.is_empty() and not holds_item(slot) else {}
			if line.is_empty(): return
			state.cast = line.merged({"left": Abilities.REEL_TICKS, "catch": Abilities.catch_of(str(_checkpoint.checkpoint_hash), slot, tick if slot == active_slot else handoff_tick + tick)})
		_: return
	Abilities.spend(state, own)
	_events.append("ability:%s%s:%s" % [id, "_cancel" if AbilityCatalog.aims(id) and args.is_empty() else "", slot])
	if slot == active_slot:
		_ability_uses.append([tick] + Abilities.use_args(args))
		# The others change nothing in the world, so the two worlds stay one.
		if AbilityCatalog.changes_world(id): _live_moved = true

## A tick of what an ability has going, p0 first, after everything else moved: a squirter's water comes down and soaks
## the other pip if it is near (it moves and stops nobody, and touches no piece), and a fishing line reels in its catch.
func _advance_abilities() -> void:
	for slot: String in SLOTS:
		var state: Dictionary = _abilities.get(slot, {})
		if state.has("shot"):
			state.shot.left = int(state.shot.left) - 1
			if int(state.shot.left) <= 0:
				var touch: Dictionary = state.shot.touch
				state.erase("shot")
				_events.append("splashed:%s:%d:%d:%d" % [slot, int(touch.x), int(touch.z), int(touch.height)])
				if Abilities.splashes(touch, _players[_other(slot)]): _events.append("soaked:" + _other(slot))
		if state.has("cast"):
			state.cast.left = int(state.cast.left) - 1
			if int(state.cast.left) <= 0:
				_events.append("caught:%s:%d" % [slot, int(state.cast.catch)])
				_events.append("hurrah:" + slot)
				state.erase("cast")

## Open turns, at the hand-over (tick M, when the friend's replay is over, so
## both pips' parts of the friend's turn are done): a swap the friend armed in
## that turn swaps the two pips, each first putting down what it holds
## (_drop_for_swap), before the world is kept for the next turn.
func _fire_swap() -> void:
	var state: Dictionary = _abilities.get(memory_slot, {})
	if state.is_empty() or not bool(state.armed): return
	state.armed = false
	_drop_for_swap()
	var first: Dictionary = _players.p0
	_players.p0 = _players.p1
	_players.p1 = first
	_swap_extra()
	# A yo-yo never pulls its pip back to where it stood before a swap: that could be further on.
	for slot: String in _abilities:
		if str(_abilities[slot].id) == AbilityCatalog.YOYO: _abilities[slot].safe = Abilities.safe_spot(level, _players[slot])
	_events.append("swapped")

## After the hazards: a pip that fell or drowned with a ready lifesaver pops
## back on the last safe ground it stood on, still holding its item, and the
## turn goes on (a dropped, floated or lost item still ends it); a ready yo-yo
## brings back its pip's dropped or floated item (_yoyo_saves); then each wearer
## of either standing on safe ground keeps it as its spot.
func _ability_hazards(previous_routes: Dictionary) -> void:
	for _again in range(2):
		if _drowned.is_empty() or not (_lifesaver_saves() or _yoyo_saves()): break
		_keep_footing(previous_routes)
	if not _drowned.is_empty(): return
	for slot: String in _abilities:
		var state: Dictionary = _abilities[slot]
		if not AbilityCatalog.automatic(str(state.id)): continue
		var spot := Abilities.safe_spot(level, _players[slot])
		if not spot.is_empty(): state.safe = spot
		if str(state.id) == AbilityCatalog.YOYO: _yoyo_watch(slot, state)

## Yo-yo: the last item its pip held and the safe ground it stood on then, forgotten once the other pip takes that item.
func _yoyo_watch(slot: String, state: Dictionary) -> void:
	var held := _held_item(slot)
	if not held.is_empty():
		if not Abilities.safe_spot(level, state.safe).is_empty(): state.item = {"id": held, "x": int(state.safe.x), "z": int(state.safe.z), "height": int(state.safe.height), "surface_id": str(state.safe.surface_id)}
	elif not state.item.is_empty() and _held_item(_other(slot)) == str(state.item.id): state.item = {}

## Yo-yo: a pip that dropped its item on a crossing needing both hands is pulled back, item and all, to the island it
## stepped off; an item it was the last to hold that floated away comes back to where it held it. Either way it is
## where it was before, never further on, and the turn goes on. A thrown item, a fall and the friend's own item stay lost.
func _yoyo_saves() -> bool:
	for slot: String in SLOTS:
		var state: Dictionary = _abilities.get(slot, {})
		var own := _own_turn(slot)
		if state.is_empty() or str(state.id) != AbilityCatalog.YOYO or Abilities.safe_spot(level, state.safe).is_empty() or not Abilities.ready(state, own): continue
		var dropped: bool = _drowned.has("dropped") and str(_drowned.slot) == slot
		if not dropped and not (_drowned.has("floated") and str(state.item.get("id", "")) == str(_drowned.floated)): continue
		var id := str(_drowned.dropped if dropped else _drowned.floated)
		if dropped:
			_players[slot] = state.safe.duplicate(true)
			var walked: Dictionary = _actions.back() if slot == active_slot else _friend_frame()
			state.hold = [int(walked.x), int(walked.z)] if int(walked.x) != 0 or int(walked.z) != 0 else []
			_after_lifesaved(slot)
		_item_back(id, slot, {} if dropped else state.item)
		Abilities.spend(state, own)
		_drowned = {}
		finished = false
		_events = _events.filter(func(event: String) -> bool: return event != "dropped:" + slot and event != "item_floated:" + id)
		_events.append("yoyoed:" + slot)
		return true
	return false

func _lifesaver_saves() -> bool:
	var slot := str(_drowned.get("slot", ""))
	var state: Dictionary = _abilities.get(slot, {})
	if state.is_empty() or str(state.id) != AbilityCatalog.LIFESAVER or state.safe.is_empty(): return false
	for kind: String in ["dropped", "floated", "thrown"]:
		if _drowned.has(kind): return false
	var own := _own_turn(slot)
	if not Abilities.ready(state, own): return false
	Abilities.spend(state, own)
	_players[slot] = state.safe.duplicate(true)
	_drowned = {}
	finished = false
	_events = _events.filter(func(event: String) -> bool: return not ((event.begins_with("fell:") or event.begins_with("drowned:")) and event.ends_with(":" + slot)))
	_events.append("lifesaved:" + slot)
	_after_lifesaved(slot)
	return true

## A facade's throw of the item `slot` holds, `power` 0 to 100 toward whole
## degrees `dir` (core/physical/abilities.gd); false when it has none.
func _ability_throw(_slot: String, _power: int, _dir: int, _published: bool = false) -> bool:
	return false

# --- The abilities' shared flight: a throw, a squirt and a cast in any world with floors ---

## Squirter: water flies a throw's own arc (_arc_flight) and is gone where it comes down.
func _ability_squirt(slot: String, power: int, dir: int) -> Dictionary:
	return _arc_flight(_players[slot], power, _throw_plan(_players[slot], power, dir))

## Where a squirt in the air is now, {x, z, height}, how much of its flight is behind it ("flown", thousandths) and
## the way it was aimed ("way", x and z).
func _shot_at(shot: Dictionary) -> Dictionary:
	var at := flight_at(shot, int(shot.ticks) - int(shot.left))
	return {"x": int(at.x), "z": int(at.z), "height": int(at.height), "flown": 1000 * (int(shot.ticks) - int(shot.left)) / int(shot.ticks), "way": [int(shot.aim[0]) - int(shot.from.x), int(shot.aim[1]) - int(shot.from.z)]}

## Squirter: the flight the aim draws, in throw_path's own form with no slide and nothing to lose.
func squirt_path(slot: String, power: int, dir: int) -> Dictionary:
	var shot := _ability_squirt(slot, power, dir)
	var player: Dictionary = _players[slot]
	var points: Array = range(int(shot.ticks) + 1).map(func(elapsed: int) -> Dictionary: return flight_at(shot, elapsed))
	return {"points": points, "touch": int(shot.ticks), "rest": {}, "lost": false, "bonk": false, "item": "", "feet": {"x": int(player.x), "z": int(player.z), "height": int(player.height)}}

## Fishing rod: the first of eight ways round, from +x, with no floor CAST_CM out, for a pip standing on an island.
func _ability_cast(slot: String) -> Dictionary:
	var player: Dictionary = _players[slot]
	if Abilities.safe_spot(level, player).is_empty(): return {}
	var x := int(player.x)
	var z := int(player.z)
	var reach := Abilities.CAST_CM
	var floors := _throw_floors([x - reach, z - reach, x + reach, z + reach])
	for dir in range(0, 360, 45):
		var at := Vector2i(x + reach * Abilities.cos_milli(dir) / 1000, z + reach * Abilities.sin_milli(dir) / 1000)
		if _throw_floor_under(at, floors) == THROW_NO_FLOOR: return {"x": at.x, "z": at.y}
	return {}

## Ticks an arc of `power` takes to its aimed reach.
func _flight_pace(power: int) -> int:
	return Abilities.throw_ticks(power)

## The flight along throw_arc that `plan` (_throw_plan) gives `player`: "from" over its head, the aimed line ("aim", "steps",
## "pace" ticks to the aimed reach), "feet" its floor, and "ticks" to "touch", where the arc comes down. A throw adds its rest.
func _arc_flight(player: Dictionary, power: int, plan: Dictionary) -> Dictionary:
	var steps := int(plan.steps)
	var pace := _flight_pace(power)
	var ticks := maxi(1, (int(plan.step) * pace + steps - 1) / steps)
	var feet := int(player.height)
	var from := {"x": int(player.x), "z": int(player.z), "height": feet + CarriedItems.THROW_LIFT_CM}
	return {"from": from, "aim": [int(plan.target.x), int(plan.target.y)], "steps": steps, "pace": pace, "feet": feet, "ticks": ticks, "touch": {"x": int(plan.at.x), "z": int(plan.at.y), "height": int(plan.touch)}, "left": ticks}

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

## Throw: how far (cm) a thrown item stops short of a tall prop or a wall it meets, and
## the item's own radius.
const THROW_BONK_GAP_CM := 8
const THROW_ITEM_CM := 12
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
	for prop: Dictionary in Solid.struck(stage.get("scenery", [])):
		var keep := int(prop.solid.radius_cm) + THROW_ITEM_CM
		var at := Vector2i(int(prop.position_cm[0]), int(prop.position_cm[1]))
		if _overlaps([at.x - keep, at.y - keep, at.x + keep, at.y + keep], box): props.append({"at": at, "keep": keep, "top": _floor_height(str(prop.get("surface_id", ""))) + Solid.top_cm(prop), "under": int(prop.solid.under_cm) + LowGravity.HEAD_CM if prop.solid.has("under_cm") else THROW_NO_FLOOR})
	var plan := {"target": target, "steps": steps, "bonk": false}
	var light := LowGravity.on(level)
	var walls: Array = floors.filter(func(floor: Dictionary) -> bool: return floor.island) if light else []
	for step in range(1, last + 1):
		var point := _along(start, target, step, steps)
		var height := throw_arc(feet, step, steps)
		for prop: Dictionary in props:
			if point.distance_squared_to(prop.at) < prop.keep * prop.keep and height < int(prop.top) and height > int(prop.under): return plan.merged(_throw_bonk(start, target, step, steps, feet, props, walls), true)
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
	var away := _decks_away()
	var floors: Array = []
	for island: Dictionary in level.get("islands", []):
		if _overlaps(island.rect_cm, box): floors.append({"id": str(island.id), "rect": island.rect_cm, "height": int(island.height_cm), "route": {}, "island": true})
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		var id := str(route.id)
		if not bool(_routes.get(id, false)) or away.has(id) or not _overlaps(route.rect_cm, box): continue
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

## The ids of a facade's moving decks that are away from their stops now, no floor to come down on.
func _decks_away() -> Dictionary:
	return {}

## The height (cm) of the water round the level: its lowest floor, never above 0.
func _water_height() -> int:
	var low := 0
	for island: Dictionary in level.get("islands", []): low = mini(low, int(island.height_cm))
	return low

## The item `slot`'s pip holds, or "" (a facade with items).
func _held_item(_slot: String) -> String:
	return ""

## Whether `slot`'s pip holds an item now.
func holds_item(slot: String) -> bool:
	return not _held_item(slot).is_empty()

## A facade puts item `id` back: in `slot`'s hands, or loose `at` {x, z, height, surface_id}.
func _item_back(_id: String, _slot: String, _at: Dictionary) -> void:
	pass

## A facade puts down what each pip holds before a swap.
func _drop_for_swap() -> void:
	pass

## A facade swaps its own per-slot values with the pips.
func _swap_extra() -> void:
	pass

## A facade forgets its own hazard state for a pip a lifesaver saved.
func _after_lifesaved(_slot: String) -> void:
	pass

## Open turns: each pip's ability as the screen shows it, by slot: {"id",
## "level", "resting" (0 ready to 1 just used), "armed"}, with "shot" (where a squirter's water is now) and
## "cast" (where a line is in the water and what is on it) while one is going.
func ability_view() -> Dictionary:
	var view: Dictionary = {}
	for slot: String in _abilities:
		var state: Dictionary = _abilities[slot]
		view[slot] = {"id": str(state.id), "level": int(state.level), "resting": Abilities.resting(state, _own_turn(slot)), "armed": bool(state.armed)}
		if state.has("shot"): view[slot]["shot"] = _shot_at(state.shot)
		if state.has("cast"): view[slot]["cast"] = {"x": int(state.cast.x), "z": int(state.cast.z), "left": int(state.cast.left), "catch": int(state.cast.catch)}
	return view

## The record's ability key as the live pip has played so far ({} when it wears none).
func ability_record() -> Dictionary:
	return {Abilities.RECORD_KEY: Abilities.header(_ability_worn, _ability_uses)} if _open_turns() and not _ability_worn.is_empty() else {}

## Whether this turn's live pip may wear an ability (open turns only).
func wears_abilities() -> bool:
	return _open_turns()

## Whether the live pip's worn ability would take a use now (the screen's button).
func ability_ready() -> bool:
	return _drowned.is_empty() and not finished and not _ability_worn.is_empty() and Abilities.ready(_abilities.get(active_slot, {}), _own_turn(active_slot))

## Why the live pip's ability would turn down a tap now (Abilities.RESTING and the rest), or &"" when it would not. The one
## place that says it: the screen has words for each (ability_turn.gd).
func ability_refusal() -> StringName:
	var state: Dictionary = _abilities.get(active_slot, {})
	if state.is_empty(): return &""
	var id := str(state.id)
	if AbilityCatalog.automatic(id): return Abilities.AUTOMATIC
	if bool(state.armed): return Abilities.ARMED
	if not Abilities.ready(state, _own_turn(active_slot)): return Abilities.RESTING
	if AbilityCatalog.needs_item(id) and not holds_item(active_slot): return Abilities.HANDS_EMPTY
	if id == AbilityCatalog.FISHING_ROD:
		if holds_item(active_slot): return Abilities.HANDS_FULL
		if _ability_cast(active_slot).is_empty(): return Abilities.NO_EDGE
	return &""

## Open turns: the friend's input this tick, its turn's from H on, then standing still.
func _friend_frame() -> Dictionary:
	var index := handoff_tick + tick
	return quantize_input(_prior_frames[index]) if role == "b" and index < _prior_frames.size() else STILL

## Open turns: the friend's Throw wind-up now (Abilities.wind_at), read from its recorded turn.
func friend_wind() -> Dictionary:
	return Abilities.wind_at(_prior_frames, handoff_tick + tick) if role == "b" and _open_turns() else {}

## Open turns: whether the friend's pip dozes from its Sleep now (Abilities.dozing_at), read from its recorded turn.
func friend_dozing() -> bool:
	return Abilities.dozing_at(_prior_frames, handoff_tick + tick) if role == "b" and _open_turns() else false

## Open turns: M, how long the friend's replay plays beside this turn: the
## rest of the friend's turn after the hand-off (0 for a first turn).
func replay_ticks() -> int:
	return maxi(0, int(_prior.get("duration_ticks", 0)) - handoff_tick) if role == "b" and _open_turns() else 0

## Open turns: keeps the world at tick M, the next turn's start.
func _keep_handoff() -> void:
	_handoff_world = save_world()
	_handoff_hash = Canonical.digest(_handoff_world)

## Open turns, a trusted turn whose start no proof gave (an unregistered
## level, or kept worlds off): `prior` played again over the turns before it,
## once each from the checkpoint, to its hand-off.
func _played_start(definition: Dictionary, stage_id: String, checkpoint: Dictionary, prior: Dictionary, chain: Array) -> Dictionary:
	var again: RefCounted = _new_simulation()
	again.simulation_version = simulation_version
	again.catch_assistance = bool(prior.get("catch_assistance", true))
	var first := chain.is_empty()
	again._reset_trusted(definition, stage_id, checkpoint, {} if first else chain.back(), "a" if first else "b", chain.slice(0, maxi(0, chain.size() - 1)))
	for input: Dictionary in expand_recording_inputs(prior): again._tick(input)
	var lengths: Array = (chain + [prior]).map(func(each: Dictionary) -> int: return int(each.get("duration_ticks", 0)))
	return {"world": again.handoff_world(), "handoff_tick": OpenTurns.handoff_tick(lengths, chain.size() + 2), "cuts": again.walk_cuts()}

## Open turns: the world at tick M, the next turn's start ({} before then).
func handoff_world() -> Dictionary:
	return _handoff_world.duplicate(true)

## Open turns: the whole world as it stands, every value a later tick reads:
## both pips, what each holds and whether it holds its button, the mechanisms
## (levers, controls, props, items), the routes and a facade's own
## (_save_extra: timers as ticks left, latches, the water). The same at a
## turn's start as at the tick of the turn before it hands off on, so its hash
## (world_hash) proves a hand-off. Never the tick, the role or the turns.
func save_world() -> Dictionary:
	var entries := _comfort_entries.keys()
	entries.sort()
	var world := {"players": _players.duplicate(true), "mechanisms": _mechanisms.duplicate(true), "routes": _routes.duplicate(),
		"held": {active_slot: _held, memory_slot: _friend_held}, "entered_routes": entries}
	if not _drowned.is_empty(): world["drowned"] = _drowned.duplicate()
	# Only once someone wears an ability, so every other world hashes as before.
	if not _abilities.is_empty(): world["abilities"] = _abilities.duplicate(true)
	# Only while a pip pushes the shared ball, likewise.
	if not _ball_runs.is_empty(): world["ball_pushes"] = _ball_runs.duplicate(true)
	# Only while something closes, likewise.
	if not _closing.is_empty(): world["closing"] = _closing_left()
	# Only while the pips touch, likewise.
	if _touching: world["touching"] = true
	if _squeezing: world["squeezing"] = [_squeeze_way.x, _squeeze_way.y]
	# Only the friend's replay asks whether the live pip has stirred; the next turn starts it afresh.
	if _bonks and _stirred and tick < replay_ticks(): world["stirred"] = true
	_save_extra(world)
	return world

func world_hash() -> String:
	return Canonical.digest(save_world())

## Open turns: takes over `world` (save_world) at this turn's tick 0, with the
## friend's replay from tick `handoff` of its turn on.
func load_world(world: Dictionary, handoff: int) -> void:
	handoff_tick = handoff
	_players = world.players.duplicate(true)
	_mechanisms = world.mechanisms.duplicate(true)
	_routes = world.routes.duplicate()
	_held = bool(world.held.get(active_slot, false))
	_friend_held = bool(world.held.get(memory_slot, false))
	_comfort_entries = {}
	for id: Variant in world.entered_routes: _comfort_entries[str(id)] = true
	_drowned = world.get("drowned", {}).duplicate()
	_abilities = world.get("abilities", {}).duplicate(true)
	_ball_runs = world.get("ball_pushes", {}).duplicate(true)
	_touching = bool(world.get("touching", false))
	_squeezing = world.has("squeezing")
	_squeeze_way = Vector2i(int(world.squeezing[0]), int(world.squeezing[1])) if _squeezing else Vector2i.ZERO
	_stirred = world.has("stirred")
	_closing = {}
	for id: Variant in world.get("closing", {}): _closing[str(id)] = int(world.closing[id]) + tick
	_load_extra(world)
	# The friend's own world starts here too, until the live pip does anything.
	_start_world = world
	_live_moved = false
	_friend_world = null

func _advance_source() -> void:
	var open := _open_controls()
	var before: Dictionary = _source_values() if open else {}
	if tick < _prior_frames.size(): _source._tick(_prior_frames[tick])
	_players[memory_slot] = _source._players[memory_slot].duplicate(true)
	if open: _source_toggles = _changed_since(before)
	for lever: Dictionary in stage.get("levers", []):
		if open:
			if _source_toggles.levers.has(lever.id): _mechanisms.levers[lever.id] = _source._mechanisms.levers[lever.id]
		elif lever.owner_slot == first_player_slot and _source._mechanisms.levers.has(lever.id):
			_mechanisms.levers[lever.id] = _source._mechanisms.levers[lever.id]
	if not _claimed:
		_mechanisms.props = _source._mechanisms.props.duplicate(true)
	_offer_tick = _source._offer_tick
	_hold_ticks = _source._hold_ticks
	_hold_start = _source._hold_start

## Open controls: the memory's lever and control values before its tick.
func _source_values() -> Dictionary:
	return {"levers": _source._mechanisms.get("levers", {}).duplicate(), "controls": _source._mechanisms.get("controls", {}).duplicate()}

## Open controls: the ids whose value the memory changed since `before`.
func _changed_since(before: Dictionary) -> Dictionary:
	var changed: Dictionary = {"levers": {}, "controls": {}}
	for kind: String in changed:
		var now: Dictionary = _source._mechanisms.get(kind, {})
		for id: Variant in now:
			if not before[kind].has(id) or before[kind][id] != now[id]: changed[kind][id] = true
	return changed

## `slot`: the live pip unless named (open turns walk the friend's replay too).
func _move(frame: Dictionary, slot: String = "") -> void:
	_on_foot(frame, slot if not slot.is_empty() else active_slot)

func _on_foot(frame: Dictionary, slot: String) -> void:
	var rows := _hop_rows()
	if rows.is_empty():
		_walk_frame(frame, slot)
		return
	# A pip in a hop finishes it, whatever the input does (core/physical/hop_path.gd).
	if _players[slot].has("hop"):
		_hop_fly(rows, slot)
		return
	var before := Vector2i(int(_players[slot].x), int(_players[slot].z))
	_walk_frame(frame, slot)
	_hop_start(rows, slot, before)

## This definition's hop rows (core/physical/hop_path.gd), looked up once: [] for a level with none, which then pays nothing.
func _hop_rows() -> Array:
	if not _hop_ready:
		_hop_cache = HopPath.rows_for(level, _level_digest())
		_hop_ready = true
	return _hop_cache

## After a walking move: a pip that walked off a stone (or its bank) over the water between stones takes off. It
## steps back to the rim it left and the hop is laid out whole there: "hop" [dx, dz, tick, from, to(, 1 springing
## back)], from and to cm along the row (HopPath.flight). A pip found over the water any other way (a checkpoint)
## heads for the nearer stone from where it is.
func _hop_start(rows: Array, slot: String, before: Vector2i) -> void:
	var player: Dictionary = _players[slot]
	var row := HopPath.row_at(rows, int(player.x), int(player.z))
	if row.is_empty() or str(player.surface_id) != str(row.id): return
	var axis := int(row.axis)
	var now := Vector2i(int(player.x), int(player.z))
	var along := now[axis]
	if HopPath.on_stone(row, along): return
	var heading := signi(along - before[axis])
	var gap := HopPath.gap_at(row, along)
	var from := along
	if heading != 0:
		var rim: int = gap[0] if heading > 0 else gap[1]
		# It walked in from the rim behind it: it takes off from that rim.
		if (before[axis] - rim) * heading <= 0: from = rim
	else:
		heading = HopPath.toward(row, along)
		if heading == 0: return
	var to := HopPath.landing(rows, row, along, heading)
	# A move lays a fresh state (Navigation.at), so the hop goes on after it.
	if not _hop_to(slot, axis, from) or not _drowned.is_empty(): return
	_players[slot]["hop"] = [heading, 0, 0, from, to] if axis == 0 else [0, heading, 0, from, to]

## One tick of a hop: the pip crouches on the rim, then flies from `from` to `to` in HopPath.air_ticks, the
## same ticks on every device and in every replay. Blocked in the air (the stone ahead is shut or sunk) it
## springs back to where it took off; with nowhere to land either way it falls like any pip that loses its
## floor. (A friend's replay that had floor there falls at once, _floor_went.)
func _hop_fly(rows: Array, slot: String) -> void:
	var hop: Array = _players[slot].hop.duplicate()
	var axis := 0 if int(hop[0]) != 0 else 1
	var tick := int(hop[2]) + 1
	var from := int(hop[3])
	var to := int(hop[4])
	var back := hop.size() > 5
	hop[2] = tick
	var target := HopPath.flight(from, to, tick, back)
	# The other got to the stone ahead first: it lets this one by, or the live pip bonks and springs back.
	var taken := _bonks and not back and not _squeezing and _is_on(_other(slot), _stone_under(_hop_end(_players[slot])))
	if taken and _lets_by(_other(slot)):
		_squeeze(slot, Vector2i(int(hop[0]), int(hop[1])))
		taken = false
	taken = taken and slot == active_slot
	if taken: _bonk("into", slot)
	if taken or not _hop_to(slot, axis, target):
		if not _drowned.is_empty(): return
		var at := int(_players[slot].x if axis == 0 else _players[slot].z)
		var row := HopPath.row_at(rows, int(_players[slot].x), int(_players[slot].z))
		if back or row.is_empty(): _lose_footing(slot, str(row.get("id", "")))
		else: _players[slot]["hop"] = [-int(hop[0]), -int(hop[1]), 0, at, from, 1]
		if _squeezing and slot == active_slot: _squeeze_way = -_squeeze_way
		return
	if tick < HopPath.total_ticks(from, to, back): _players[slot]["hop"] = hop
	else: _players[slot].erase("hop")

## Moves the pip of `slot` along `axis` to `along` one cm at a time through the floor (a hop never steers
## across): whether it got there.
func _hop_to(slot: String, axis: int, along: int) -> bool:
	var cells := _navigation_cells()
	var guard := 0
	while _drowned.is_empty() and guard < 64:
		var at := int(_players[slot].x if axis == 0 else _players[slot].z)
		if at == along: return true
		var unit := Vector2i(signi(along - at), 0) if axis == 0 else Vector2i(0, signi(along - at))
		if not _try_move(unit, cells, _routes, slot): return false
		guard += 1
	return false

## How far one tick's quantized input `frame` asks a pip to walk, cm.
static func walk_step(frame: Dictionary) -> Vector2i:
	var direction := Vector2(float(frame.x), float(frame.z)).limit_length(100.0)
	return Vector2i(roundi(direction.x * MOVE_PER_TICK / 100.0), roundi(direction.y * MOVE_PER_TICK / 100.0))

func _walk_frame(frame: Dictionary, slot: String) -> void:
	var delta := walk_step(frame)
	if delta == Vector2i.ZERO: return
	_walk_dirs[slot] = delta
	var steps := maxi(absi(delta.x), absi(delta.y))
	var walked := Vector2i.ZERO
	var cells := _navigation_cells()
	var routes := _routes
	var reach := _friend_reach(slot, steps) if _bonks else steps
	var close := _bonks and (not _hop_cache.is_empty() or PipContact.near(_players.p0, _players.p1, PipContact.BODY_CM + 2 * MOVE_PER_TICK))
	for index in range(1, reach + 1):
		if not _drowned.is_empty(): return
		var next := Vector2i(roundi(float(delta.x * index) / steps), roundi(float(delta.y * index) / steps))
		var unit := next - walked
		walked = next
		if close and _stops_at_friend(slot, unit, delta, index - 1): return
		if _try_move(unit, cells, routes, slot): continue
		if close and (_stops_at_friend(slot, Vector2i(unit.x, 0), Vector2i(unit.x, 0), index - 1) or _stops_at_friend(slot, Vector2i(0, unit.y), Vector2i(0, unit.y), index - 1)): return
		if unit.x != 0: _try_move(Vector2i(unit.x, 0), cells, routes, slot)
		if unit.y != 0: _try_move(Vector2i(0, unit.y), cells, routes, slot)

## cells: this definition's floor index (_navigation_cells()), fetched once per move.
## routes: the crossings the walker may step on (the open ones), likewise.
## The live pip pushes a prop here, and under the shared ball either pip.
func _try_move(delta: Vector2i, cells: Dictionary, routes: Dictionary, slot: String = "") -> bool:
	if slot.is_empty(): slot = active_slot
	var previous: Dictionary = _players[slot]
	var x := int(previous.x) + delta.x
	var z := int(previous.z) + delta.y
	var position := Navigation.at(level, routes, _mechanisms.levers, previous, x, z, slot, PLAYER_RADIUS, true, cells)
	if position.is_empty():
		var gone := _floor_went(previous, x, z, slot, cells)
		if gone.is_empty(): return false
		# The friend's replay steps out where its floor was, and falls.
		_players[slot] = gone.at
		_lose_footing(slot, str(gone.route))
		return true
	if _in_solid(position, previous) or not _may_step(previous, position): return false
	var pushed: Variant = _pushes(previous, x, z, int(position.height), delta, slot, slot == active_slot or _shared_ball(), cells)
	if pushed == null: return false
	for id: String in pushed:
		if _shared_ball(): _pushed(id, slot, _mechanisms.props[id], pushed[id])
		_mechanisms.props[id] = pushed[id]
	_players[slot] = position
	if slot == active_slot and int(previous.height) > int(position.height) + 2: _events.append("drop")
	return true

## The props a pip of `slot` pushes stepping by `delta` from `previous` to
## (x, z) at `height`: {prop id: its state after the push}, or null when one
## it meets will not move. `pusher`: whether this pip may push at all (the
## live pip, or under the shared ball either pip).
func _pushes(previous: Dictionary, x: int, z: int, height: int, delta: Vector2i, slot: String, pusher: bool, cells: Dictionary) -> Variant:
	var pushed: Dictionary = {}
	for prop: Dictionary in level.get("props", []):
		var ball: Dictionary = _mechanisms.props[prop.id]
		var separation := PLAYER_RADIUS + int(prop.radius_cm)
		if height != int(ball.height) or Vector2i(x,z).distance_squared_to(Vector2i(ball.x,ball.z)) >= separation * separation: continue
		# A recorded prop may arrive inside B. Escape moves only the live player,
		# outward through legal floor; it never rewrites A or pushes through a wall.
		if _comfort_rules():
			var old_distance := Vector2i(previous.x,previous.z).distance_squared_to(Vector2i(ball.x,ball.z))
			var new_distance := Vector2i(x,z).distance_squared_to(Vector2i(ball.x,ball.z))
			if old_distance < separation * separation and new_distance > old_distance: continue
		if not pusher or not _can_push(ball): return null
		# A ball a holder caught on this push holds still against the pip still pushing it.
		if _shared_ball() and bool(_run_of(prop.id, slot).get("caught", false)): return null
		var moved := Navigation.at(level, _ball_routes(ball) if _shared_ball() else _routes, _mechanisms.levers, ball, int(ball.x) + delta.x, int(ball.z) + delta.y, slot, int(prop.radius_cm), false, cells)
		if moved.is_empty(): return null
		var replacement := ball.duplicate(true)
		replacement.merge(moved, true)
		pushed[prop.id] = replacement
	return pushed

## Whether rules `simulation_version` play the shared ball (SHARED_BALL_RULES).
func _shared_ball() -> bool:
	return simulation_version in SHARED_BALL_RULES

## Whether a pip may step from `previous` to `position` (a facade's own
## floors that move: the journey's platforms). Always, here.
func _may_step(_previous: Dictionary, _position: Dictionary) -> bool:
	return true

## Whether `position` stands in a solid spot on its own floor. With `from`
## (the step's start), a step that leaves a footprint it already stands in
## (a pip a checkpoint, a start or a ride left there) is let through.
func _in_solid(position: Dictionary, from: Dictionary = {}) -> bool:
	if _solids.is_empty(): return false
	var floor := str(position.surface_id)
	var here := _solids.filter(func(spot: Dictionary) -> bool: return str(spot.get("surface_id", "")) == floor)
	var to := Vector2i(int(position.x), int(position.z))
	if from.is_empty() or str(from.get("surface_id", "")) != floor: return Solid.blocked(here, to, PLAYER_RADIUS)
	return Solid.blocks_step(here, Vector2i(int(from.x), int(from.z)), to, PLAYER_RADIUS)

func _can_push(ball: Dictionary) -> bool:
	if _shared_ball(): return true
	if ball.status == "fitted" or ball.status == "offered": return false
	if role == "a": return ball.status == "free"
	return _claimed and ball.status == "claimed" and ball.holder_slot == active_slot

func _refresh_routes() -> void:
	var was: Dictionary = _routes.duplicate() if _closes_slowly() else {}
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		_routes[route.id] = route.id in _mechanisms.latched_bridges or bool(_comfort_entries.get(route.id, false))
	for gate: Dictionary in stage.get("gates", []):
		_routes[gate.route_id] = bool(_routes.get(gate.route_id, false)) or _gate_open(gate)
	if _closes_slowly(): _close_slowly(was)

## Whether a crossing whose gate lets go keeps its floor a while first. A facade's
## own rule; published rules shut it at once.
func _closes_slowly() -> bool:
	return false

## Whether every crossing is open only while its control holds it, however a pip has
## walked it: the shared ball's levels, and one pinned by OpenTurns.let_go.
func _lets_go() -> bool:
	return _shared_ball() or level.has(OpenTurns.LET_GO)

## How long (ticks) a closing crossing keeps its floor.
func _grace_ticks() -> int:
	return int(level.get(OpenTurns.LET_GO, BALL_GRACE_TICKS if _shared_ball() else CLOSING_GRACE_TICKS))

## Crossing `id`'s grace: its own "grace_ticks" (a crossing whose floor must
## not outlast a pip's walk from its pad), else _grace_ticks(). A drop a gate names has
## none: it shuts at once, or a pip could unlight it and still jump.
func _grace_of(id: String) -> int:
	for drop: Dictionary in level.get("drops", []):
		if str(drop.id) == id: return 0
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		if str(route.id) == id and route.has("grace_ticks"): return int(route.grace_ticks)
	return _grace_ticks()

## A crossing that was open and whose gate no longer holds keeps its floor
## until _grace_of() after the tick it started closing, then shuts; the
## worlds flash its edges meanwhile (kit/closing_warning.gd, from the
## snapshot's route_progress.closing). Holding again in the meantime, it
## simply stays open.
func _close_slowly(was: Dictionary) -> void:
	for id: String in _routes:
		if _routes[id]:
			_closing.erase(id)
		elif _closing.has(id):
			if tick < int(_closing[id]): _routes[id] = true
			else: _closing.erase(id)
		elif bool(was.get(id, false)) and _grace_of(id) > 0:
			_closing[id] = tick + _grace_of(id)
			_routes[id] = true
			_events.append("closing:" + id)

## Each closing crossing's ticks left before it shuts.
func _closing_left() -> Dictionary:
	var left: Dictionary = {}
	for id: String in _closing: left[id] = int(_closing[id]) - tick
	return left

## Whether a pip stands on a crossing that is closing: no turn ends then, so every
## saved end has both pips on open floor.
func _on_closing() -> bool:
	return _closing.has(str(_players.p0.surface_id)) or _closing.has(str(_players.p1.surface_id))

## Whether `gate` holds now: each lever it names on, its pad held, its ball on its pad.
func _gate_open(gate: Dictionary) -> bool:
	var enabled := true
	for key: String in ["lever_id", "second_lever_id"]:
		if not str(gate.get(key, "")).is_empty(): enabled = enabled and bool(_mechanisms.levers.get(gate[key], false))
	if not str(gate.get("pad_id", "")).is_empty(): enabled = enabled and _pad_active(_entity(stage.pressure_pads, gate.pad_id))
	if not str(gate.get("ball_pad_id", "")).is_empty():
		enabled = enabled and _ball_at(_entity(stage.ball_pads, gate.ball_pad_id), str(stage.source_policy.get("prop_id", "")))
	return enabled

func _pad_active(pad: Dictionary) -> bool:
	if pad.is_empty(): return false
	if _open_controls(): return _near_entity(_players.p0, pad) or _near_entity(_players.p1, pad)
	return _near_entity(_players[pad.owner_slot], pad)

func _ball_at(target: Dictionary, prop_id: String) -> bool:
	if target.is_empty() or not _mechanisms.props.has(prop_id): return false
	var prop := _entity(level.props, prop_id)
	var ball: Dictionary = _mechanisms.props[prop_id]
	var radius := int(target.radius_cm) if _comfort_rules() else maxi(0, int(target.radius_cm) - int(prop.radius_cm))
	return _near_entity(ball, target, radius)

func _update_source_readiness() -> void:
	var policy: Dictionary = stage.source_policy
	var ready := false
	if policy.kind == "hold_switch": ready = _pad_active(_entity(stage.pressure_pads, policy.pad_id))
	elif policy.kind == "weight_switch": ready = _ball_at(_entity(stage.ball_pads, policy.ball_pad_id), policy.prop_id)
	else: return
	if not str(policy.get("lever_id", "")).is_empty(): ready = ready and bool(_mechanisms.levers.get(policy.lever_id, false))
	if ready:
		if _hold_start < 0: _hold_start = tick
		_hold_ticks += 1
	elif not _comfort_rules():
		_hold_start = -1
		_hold_ticks = 0

## `slot`: the pip that pressed, the live one unless named.
func _interact(slot: String = "") -> void:
	var action := _context_for(active_slot if slot.is_empty() else slot)
	if not bool(action.enabled): return
	match str(action.id):
		"lever":
			_mechanisms.levers[action.target_id] = not bool(_mechanisms.levers.get(action.target_id, false))
			_events.append("lever")
		"ring":
			_objective = true
			_events.append("bell")
		"offer":
			var ball: Dictionary = _mechanisms.props[stage.source_policy.prop_id]
			if _comfort_rules() and not _snap_ball(stage.handoff, stage.source_policy.prop_id): return
			ball.status = "offered"
			ball.holder_slot = ""
			ball.socket_id = stage.handoff.id
			_offer_tick = tick
			_events.append("handoff_offer")
		"claim":
			var ball: Dictionary = _mechanisms.props[stage.source_policy.prop_id]
			ball.status = "claimed"
			ball.holder_slot = active_slot
			ball.socket_id = ""
			_claimed = true
			_events.append("handoff_claim")

## What the live pip's button does here.
func context_action() -> Dictionary:
	return _context_for(active_slot)

## What `slot`'s button does here (open turns press for the friend's replay too).
func _context_for(slot: String) -> Dictionary:
	if level.is_empty(): return _action("", "", false, "")
	var player: Dictionary = _players[slot]
	for lever: Dictionary in stage.get("levers", []):
		if (_open_controls() or lever.owner_slot == slot) and _near_entity(player, lever):
			# A lever worked only once shows no button, and a press there does nothing.
			if bool(lever.get("once", false)) and bool(_mechanisms.levers.get(lever.id, false)): return _action("lever", "", false, lever.id)
			return _action("lever", "Pull lever", true, lever.id)
	# Open turns: no bell; both pips standing at the goal finish the stage.
	if role == "b" and stage.goal_policy.kind == "ring" and not _open_turns() and _near_goal(player, slot):
		return _action("ring", "Ring bell", true, stage.goal.id)
	if stage.source_policy.kind == "offer_ball" and not _shared_ball() and slot == active_slot:
		var ball: Dictionary = _mechanisms.props[stage.source_policy.prop_id]
		if int(player.height) == int(ball.height) and Vector2i(player.x,player.z).distance_squared_to(Vector2i(ball.x,ball.z)) <= 64 * 64:
			if role == "a" and ball.status == "free" and _ball_at(stage.handoff, stage.source_policy.prop_id):
				return _action("offer", "Leave ball", _comfort_rules() or bool(_mechanisms.levers.get(stage.source_policy.lever_id, false)), stage.source_policy.prop_id)
			if role == "b" and ball.status == "offered": return _action("claim", "Take over", true, stage.source_policy.prop_id)
	return _action("", "", false, "")

## Published rules: the receiver's claimed ball fits its cradle (the shared ball: _fit_ball).
func _check_ball_home() -> void:
	if not _claimed or not _ball_at(stage.goal, stage.goal_policy.prop_id): return
	var ball: Dictionary = _mechanisms.props[stage.goal_policy.prop_id]
	if _comfort_rules() and not _snap_ball(stage.goal, stage.goal_policy.prop_id): return
	ball.status = "fitted"
	ball.holder_slot = ""
	ball.socket_id = stage.goal_policy.socket_id
	_objective = true

func source_budget_ticks() -> int:
	if level.is_empty(): return MAX_TICKS
	var route: Array = stage.receiver_route_cm
	var point := Vector2i(_checkpoint.players[_other(first_player_slot)].x, _checkpoint.players[_other(first_player_slot)].z)
	# The receiver may approach an offered prop while the source records its route.
	if stage.source_policy.kind == "offer_ball": point = Vector2i(route[0][0], route[0][1])
	# Turning a ball also needs room to walk around it; the route lists its
	# centreline, so reserve those approach steps as well as button presses.
	var budget := int(stage.get("receiver_action_ticks", 0)) + 40 + (90 if _comfort_rules() else 0)
	for coords: Array in route:
		var next := Vector2i(coords[0],coords[1])
		budget += ceili(float(absi(next.x - point.x)) / MOVE_PER_TICK) + ceili(float(absi(next.y - point.y)) / MOVE_PER_TICK)
		point = next
	return budget

func can_commit() -> bool:
	if level.is_empty() or not error.is_empty() or tick == 0 or not _drowned.is_empty() or _on_closing(): return false
	if role == "b": return complete
	# Open turns: a first turn may end at any time, its own part done or not
	# (owner, 2026-11-16); its outcome still says whether it was (_source_ready).
	return _open_turns() or _source_ready()

## A first turn's own part is done, with time left for the turn after it: what
## a first turn needs before it may be saved, except under open turns.
func _source_ready() -> bool:
	if stage.source_policy.kind == "offer_ball":
		return _offer_tick >= 0 and maxi(_offer_tick, tick if _comfort_rules() else _offer_tick) + source_budget_ticks() < receiver_deadline() and bool(_mechanisms.levers.get(stage.source_policy.lever_id, false))
	if _comfort_rules():
		var policy: Dictionary = stage.source_policy
		var ready := _pad_active(_entity(stage.pressure_pads, policy.pad_id)) if policy.kind == "hold_switch" else _ball_at(_entity(stage.ball_pads, policy.ball_pad_id), policy.prop_id)
		ready = ready and (str(policy.get("lever_id", "")).is_empty() or bool(_mechanisms.levers.get(policy.lever_id, false)))
		return ready and _hold_ticks >= int(policy.minimum_hold_ticks) and _hold_ticks + receiver_deadline() - tick > source_budget_ticks()
	return _hold_ticks >= int(stage.source_policy.minimum_hold_ticks) and _hold_start >= 0 and _hold_start + source_budget_ticks() < MAX_TICKS

func receiver_deadline() -> int:
	return turn_ticks(level, simulation_version, "b")

## Open turns: every turn has the second turn's limit.
func duration_limit() -> int:
	return turn_ticks(level, simulation_version, "b" if _open_turns() else role)

## Open turns: whether the live pip may pass now. The friend's replay is over,
## the stage is not done, the room lets this turn pass (pass_allowed) and the
## facade's rules agree (_may_pass).
func can_pass() -> bool:
	return _open_turns() and role == "b" and pass_allowed and error.is_empty() and not finished and not complete and tick >= replay_ticks() and _may_pass()

## Open turns: whether the live pip may end this turn now, while the friend's
## replay still plays. The screen then plays the rest of the replay with the
## pip standing still (still ticks, recorded as any other), so the turn is the
## one a pip standing there would record; the stage completes the moment the
## replay brings the friend to the goal, or the turn passes once it is over.
func can_end_early() -> bool:
	return _open_turns() and role == "b" and error.is_empty() and not finished and not complete and tick < replay_ticks()

## Open turns: ends this turn as a pass. The recording is the turn so far,
## unfinished; play goes to the other pip.
func pass_turn() -> Dictionary:
	if not can_pass(): return snapshot()
	passed = true
	finished = true
	_events = ["turn_passed"]
	return snapshot()

## Open turns: whether `slot`'s pip stands at the goal now, where it holds:
## by the bell, or under the shared ball on a ball home cradle's floor.
func _at_goal(slot: String) -> bool:
	if stage.goal_policy.kind == "ball_home" and _shared_ball():
		# A cradle with a bell beside it (the stage's "bell", a plated goal marker) asks each pip on
		# its half of the bell's plate; without one, any spot on the cradle's floor.
		return _in_goal(_players[slot], slot)
	return stage.goal_policy.kind == "ring" and _in_goal(_players[slot], slot)

## Whether `player` stands where the stage asks `slot`'s pip to end, lit or not.
func _in_goal(player: Dictionary, slot: String) -> bool:
	if stage.goal_policy.kind == "ball_home" and _shared_ball():
		return _near_goal(player, slot, stage.bell) if stage.has("bell") else str(player.surface_id) == str(stage.goal.surface_id)
	return _near_goal(player, slot)

## The snapshot's objective_done: the objective, or under open turns in a
## later turn whether the live pip stands at the lit goal with the goal's own
## part holding (it dozes there while the friend's replay plays on); the
## stage itself is done ("complete") once both pips are there.
func _objective_done() -> bool:
	if role == "b" and _open_turns(): return _at_goal(active_slot) and _goal_filled()
	return _objective

## Whether the live pip stands at the lit goal.
func stands_at_goal() -> bool:
	return _at_goal(active_slot)

## Open turns: whether the goal's own part holds: a ball home goal's ball in
## its cradle. A bell has none.
func _goal_filled() -> bool:
	if stage.goal_policy.kind != "ball_home": return true
	return str(_mechanisms.props.get(str(stage.goal_policy.prop_id), {}).get("status", "")) == "fitted"

## The longest turn `turn_role` may record under `version` in `definition`.
## Published: 900 ticks, and 1,200 for a comfort receiver. A definition that
## declares turn_limits badly is refused by rules_allowed and the proof; its
## turns keep the published lengths here.
static func turn_ticks(definition: Dictionary, version: int, turn_role: String) -> int:
	var published := MAX_TICKS + RECEIVER_GRACE_TICKS if version >= COMFORT_SIMULATION_VERSION and turn_role == "b" else MAX_TICKS
	if version < FIRST_TURN_LIMITS_VERSION or not definition.has("turn_limits"): return published
	return int(_declared_turns(definition.turn_limits, version).get(turn_role if turn_role == "b" else "a", published))

## False only when rules `version` read a turn_limits field that breaks the
## backend's turnLimits rules: a_ticks and b_ticks both whole numbers with
## 1 <= a < b <= 9,000 (the receiver waits out the first turn). On open turns
## (open_controls.gd OPEN_TURNS_RULES) every turn plays alongside its memory
## and has the same limit, so a may equal b there, and turns go up to
## MAX_OPEN_TURN_TICKS: 1 <= a <= b <= 18,000.
static func turn_limits_valid(definition: Dictionary, version: int) -> bool:
	if version < FIRST_TURN_LIMITS_VERSION or not definition.has("turn_limits"): return true
	return not _declared_turns(definition.turn_limits, version).is_empty()

static func _declared_turns(limits: Variant, version: int) -> Dictionary:
	if not limits is Dictionary: return {}
	var a: Variant = limits.get("a_ticks")
	var b: Variant = limits.get("b_ticks")
	var ceiling := MAX_OPEN_TURN_TICKS if version in OpenControls.OPEN_TURNS_RULES else MAX_DECLARED_TURN_TICKS
	if not _whole_ticks(a) or not _whole_ticks(b) or a < 1 or b > ceiling: return {}
	if b < a or (b == a and version not in OpenControls.OPEN_TURNS_RULES): return {}
	return {"a": int(a), "b": int(b)}

static func _whole_ticks(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floor(value) and absf(value) <= 9007199254740991.0)

# --- The shared ball and its holders ---
# Every ball pad of the stage and a ball home stage's cradle hold the ball the
# same way, live, as a memory, on retry and in the checks:
# - a ball that comes within a holder's reach (its radius plus the ball's, so
#   the ball touches its ring) on its floor is caught: it eases SETTLE_CM a tick
#   to the holder's centre, and the pip pushing it in is stopped against it
#   until that push ends (the pip lets go or turns away);
# - a new push rolls it off: the holder it began in neither catches nor eases
#   it while that push lasts, so a push leaving the holder carries it clear;
#   another holder it meets on the way catches it;
# - a ball nobody pushes inside a holder's reach eases to its centre;
# - the cradle holds it (fitted) while it sits at its centre (_fit_ball);
# - a crossing that shuts under the ball rolls it off to the nearer end (_roll_off_shut);
# - the ball never rolls onto a crossing only its own weight holds, or one closing (_ball_routes).

## The holders of ball `id` on this stage: its ball pads and, on a ball home stage, the cradle.
func _ball_holders(id: String) -> Array:
	var holders: Array = stage.get("ball_pads", []).filter(func(pad: Dictionary) -> bool: return str(pad.get("prop_id", "")) == id)
	if stage.goal_policy.kind == "ball_home" and str(stage.goal_policy.prop_id) == id: holders.append(stage.goal)
	return holders

## The holder whose reach ball `state` (of prop `id`) is in, or {}: the first in _ball_holders order.
func _holder_in(id: String, state: Dictionary) -> Dictionary:
	var reach_extra := int(_entity(level.props, id).radius_cm)
	var here := Vector2i(int(state.x), int(state.z))
	for holder: Dictionary in _ball_holders(id):
		if str(state.surface_id) != str(holder.surface_id): continue
		var reach := int(holder.radius_cm) + reach_extra
		if here.distance_squared_to(Vector2i(int(holder.position_cm[0]), int(holder.position_cm[1]))) <= reach * reach: return holder
	return {}

## The push of ball `id` by `slot` going on this tick, or {}: it began on an
## earlier tick and the pip still walks within 45 degrees of the way it began.
func _run_of(id: String, slot: String) -> Dictionary:
	var run: Dictionary = _ball_runs.get(id, {})
	if run.is_empty() or str(run.slot) != slot: return {}
	return run if _same_way(run.dir, _walk_dirs.get(slot, Vector2i.ZERO)) else {}

static func _same_way(began: Array, now: Vector2i) -> bool:
	var was := Vector2i(int(began[0]), int(began[1]))
	var dot := was.x * now.x + was.y * now.y
	return now != Vector2i.ZERO and dot > 0 and dot * dot * 2 > was.length_squared() * now.length_squared()

## `slot`'s pip moved ball `id` from `before` to `after` by one cm step.
func _pushed(id: String, slot: String, before: Dictionary, after: Dictionary) -> void:
	var run := _run_of(id, slot)
	if run.is_empty():
		var dir: Vector2i = _walk_dirs.get(slot, Vector2i.ZERO)
		run = {"slot": slot, "dir": [dir.x, dir.y], "left": str(_holder_in(id, before).get("id", "")), "caught": false}
	var into := str(_holder_in(id, after).get("id", ""))
	if not into.is_empty() and into != str(run.left): run.caught = true
	_ball_runs[id] = run

## A push ends when its pip no longer walks the way it began (still, or turned away).
func _end_pushes() -> void:
	for id: String in _ball_runs.keys():
		if _run_of(id, str(_ball_runs[id].slot)).is_empty(): _ball_runs.erase(id)

## Each ball inside a holder's reach eases to its centre, unless a push is carrying it.
func _settle_balls() -> void:
	for prop: Dictionary in level.get("props", []):
		var id := str(prop.id)
		var run: Dictionary = _ball_runs.get(id, {})
		if not run.is_empty() and not bool(run.caught): continue
		var ball: Dictionary = _mechanisms.props[id]
		var holder := _holder_in(id, ball)
		if holder.is_empty(): continue
		var centre := Vector2i(int(holder.position_cm[0]), int(holder.position_cm[1]))
		var here := Vector2i(int(ball.x), int(ball.z))
		var gap := centre - here
		if gap == Vector2i.ZERO: continue
		var step := Vector2(gap).limit_length(float(SETTLE_CM))
		var to := here + Vector2i(roundi(step.x), roundi(step.y))
		var radius := int(prop.radius_cm)
		var blocked := false
		for slot: String in SLOTS:
			var pip: Dictionary = _players[slot]
			if int(pip.height) == int(ball.height) and Vector2i(int(pip.x), int(pip.z)).distance_squared_to(to) < (PLAYER_RADIUS + radius) ** 2: blocked = true
		if blocked: continue
		var moved := Navigation.at(level, _routes, _mechanisms.levers, ball, to.x, to.y, active_slot, radius, false, _navigation_cells())
		if moved.is_empty(): continue
		ball.merge(moved, true)

## A ball home stage's ball is in its cradle (fitted) while it sits at the cradle's centre, and free once pushed off it.
func _fit_ball() -> void:
	if stage.goal_policy.kind != "ball_home": return
	var id := str(stage.goal_policy.prop_id)
	if not _mechanisms.props.has(id): return
	var ball: Dictionary = _mechanisms.props[id]
	var centred := str(ball.surface_id) == str(stage.goal.surface_id) and int(ball.x) == int(stage.goal.position_cm[0]) and int(ball.z) == int(stage.goal.position_cm[1])
	if centred == (str(ball.status) == "fitted"): return
	ball.status = "fitted" if centred else "free"
	ball.holder_slot = ""
	ball.socket_id = str(stage.goal_policy.socket_id) if centred else ""

## The crossings `ball` may roll onto now: those open by something other than
## its own weight. Rolling off its pad would let such a crossing go, so it stops at
## the bank, as at one that is closing; the crossing it is already on carries it on.
func _ball_routes(ball: Dictionary) -> Dictionary:
	var open := _routes.duplicate()
	for id: String in open:
		if not open[id] or id == str(ball.surface_id) or id in _mechanisms.latched_bridges: continue
		open[id] = stage.get("gates", []).any(func(gate: Dictionary) -> bool: return str(gate.route_id) == id and str(gate.get("ball_pad_id", "")).is_empty() and _gate_open(gate))
	return open

## Each ball loses the crossings that shut or are closing from under it (_seat_ball); on one
## that is closing it stays until that shuts.
func _roll_off_shut() -> void:
	for prop: Dictionary in level.get("props", []):
		var on := str(_mechanisms.props[prop.id].surface_id)
		if _closing.is_empty() and bool(_routes.get(on, true)): continue
		var floors := _routes.duplicate()
		for id: String in _closing: floors[id] = id == on
		_seat_ball(prop, floors)

## A stage's end: no ball stays on a crossing the next stage does not start with, so no
## checkpoint leaves one where there is no floor.
func _roll_off_at_the_end() -> void:
	for prop: Dictionary in level.get("props", []):
		var floors: Dictionary = {}
		for id: String in _routes: floors[id] = id in _mechanisms.latched_bridges or _kept_open(id)
		_seat_ball(prop, floors)

## Keeps the ball `prop` whole on floor, with only the crossings `floors` holds true to stand
## on; it never falls. On a bridge that goes it rolls off to the nearer end that has room for
## it (only bridges carry the ball, never a stair). On a bank with its rim over one that goes
## it moves back onto the bank, or no pip could push it once the bridge is gone.
func _seat_ball(prop: Dictionary, floors: Dictionary) -> void:
	var ball: Dictionary = _mechanisms.props[prop.id]
	var here := Vector2i(int(ball.x), int(ball.z))
	var radius := int(prop.radius_cm)
	var spots: Array = []
	var route := _entity(level.get("bridges", []), str(ball.surface_id))
	if not route.is_empty() and not bool(floors.get(route.id, false)):
		var rect: Array = route.rect_cm
		var axis := 0 if int(rect[2]) - int(rect[0]) >= int(rect[3]) - int(rect[1]) else 1
		var ends: Array = [int(rect[axis]) - radius - 1, int(rect[axis + 2]) + radius + 1]
		if absi(here[axis] - int(ends[1])) < absi(here[axis] - int(ends[0])): ends.reverse()
		for out: int in range(0, 65, 8):
			for end: int in ends:
				var to := here
				to[axis] = end - out if end < here[axis] else end + out
				spots.append(to)
	else:
		for offset: Vector2i in Navigation.offsets_by_distance(radius + 1): spots.append(here + offset)
	for to: Vector2i in spots:
		var moved := Navigation.at(level, floors, _mechanisms.levers, ball, to.x, to.y, active_slot, radius, false, _navigation_cells())
		if moved.is_empty(): continue
		ball.merge(moved, true)
		return

func _snap_ball(target: Dictionary, prop_id: String) -> bool:
	# Only the explicit current handoff/finale target can snap. Check every cm
	# with the full ball footprint and current route authority before moving it.
	var ball: Dictionary = _mechanisms.props[prop_id]
	var prop := _entity(level.props, prop_id)
	var origin := Vector2i(ball.x, ball.z)
	var delta := Vector2i(target.position_cm[0], target.position_cm[1]) - origin
	var count := maxi(absi(delta.x), absi(delta.y))
	var cursor := ball.duplicate(true)
	var cells := _navigation_cells()
	for index in range(0, count + 1):
		var point := origin + Vector2i(roundi(float(delta.x * index) / maxi(1,count)), roundi(float(delta.y * index) / maxi(1,count)))
		var position := Navigation.at(level, _routes, _mechanisms.levers, cursor, point.x, point.y, active_slot, int(prop.radius_cm), false, cells)
		if position.is_empty() or position.surface_id != target.surface_id or int(position.height) != int(ball.height): return false
		cursor.merge(position, true)
	ball.merge(cursor, true)
	return true

func commit_reason() -> String:
	if not error.is_empty(): return error
	var lost := _lost_reason()
	if not lost.is_empty(): return lost
	if can_commit(): return ""
	if level.is_empty(): return "Choose a chapter."
	if _on_closing(): return ON_CLOSING
	if role == "b": return "Finish the route with your partner."
	if _comfort_rules():
		if stage.source_policy.kind == "offer_ball":
			if _offer_tick < 0: return "Leave the ball where your partner can take over."
			if not bool(_mechanisms.levers.get(stage.source_policy.lever_id, false)): return "Pull lever"
			return "Try again with more time left for your partner."
		return "Keep the crossing ready for your partner."
	var ready_tick := _offer_tick if stage.source_policy.kind == "offer_ball" else _hold_start
	if ready_tick >= 0 and ready_tick + source_budget_ticks() >= MAX_TICKS: return "Try again with more time left for your partner."
	if stage.source_policy.kind == "offer_ball": return "Leave the ball where your partner can take over."
	return "Keep the crossing ready for your partner."

## What a turn a pip drowned, fell or dropped its item in says, or "" when none did.
func _lost_reason() -> String:
	if _drowned.is_empty(): return ""
	var yours := str(_drowned.get("slot", "")) == active_slot
	if _drowned.has("floated"): return FLOATED % str(_drowned.floated)
	if _drowned.has("thrown"): return THROWN % str(_drowned.thrown)
	if _drowned.has("dropped"):
		var kind := "rope bridge" if level.get("bridges", []).any(func(route: Dictionary) -> bool: return str(route.id) == str(_drowned.route)) else "ladder"
		return (DROPPED_YOU if yours else DROPPED_FRIEND) % [str(_drowned.dropped), kind]
	if _drowned.has("fell"): return FELL_YOU if yours else FELL_FRIEND
	return DROWNED_YOU if yours else DROWNED_FRIEND

## Whether this turn may be kept anywhere: a draft, a replay or an upload. A
## turn a pip drowned or fell in is not, whoever it was; the screen still holds
## it for Preview.
func keeps_draft() -> bool:
	return _drowned.is_empty()

func snapshot() -> Dictionary:
	if level.is_empty(): return {"error":error,"can_commit":false,"finished":false,"complete":false}
	var players := _players.duplicate(true)
	for slot: String in players: players[slot].merge({"ghost":role == "b" and slot == memory_slot,"holding":false})
	var pads: Dictionary = {}
	for pad: Dictionary in stage.get("pressure_pads", []): pads[pad.id] = _pad_active(pad)
	for pad: Dictionary in stage.get("ball_pads", []): pads[pad.id] = _ball_at(pad, pad.prop_id)
	var displayed_props: Dictionary = _mechanisms.props.duplicate(true)
	# Display only: checkpoint construction uses the untouched mechanisms below.
	for id: String in displayed_props:
		var ball: Dictionary = displayed_props[id]
		var controller := first_player_slot if ball.status == "free" else str(ball.holder_slot) if ball.status == "claimed" else ""
		# The shared ball shows the colour of a pip touching it, the live one first.
		if _shared_ball() and ball.status == "free":
			controller = ""
			for slot: String in ([active_slot, memory_slot] if role == "b" else [active_slot]):
				var touching: Dictionary = _players[slot]
				var reach := PLAYER_RADIUS + int(_entity(level.props,id).radius_cm) + 2
				if int(touching.height) == int(ball.height) and Vector2i(touching.x,touching.z).distance_squared_to(Vector2i(ball.x,ball.z)) <= reach * reach:
					controller = slot
					break
		if not controller.is_empty():
			var actor: Dictionary = _players[controller]
			var radius := PLAYER_RADIUS + int(_entity(level.props,id).radius_cm) + 2
			if int(actor.height) != int(ball.height) or Vector2i(actor.x,actor.z).distance_squared_to(Vector2i(ball.x,ball.z)) > radius * radius: controller = ""
		ball["controller_slot"] = controller
	var state := {"schema_version":_schema_version(),"stage_id":stage.id,"role":role,"active_slot":active_slot,"first_player_slot":first_player_slot,
		"tick":tick,"time_seconds":float(tick)/TICK_RATE,"duration_ticks":duration_limit(),"complete":complete,"finished":finished,"can_commit":can_commit(),
		"commit_reason":commit_reason(),"error":error,"message":str(stage.get("hint_"+role,"")),"players":players,"mechanisms":_mechanisms.duplicate(true),
		"bridges":_routes.duplicate(),"props":displayed_props,"levers":_mechanisms.levers.duplicate(),"hold_pads":pads,
		"objective_done":_objective_done(),"route_progress":{"kept_bridges":_mechanisms.latched_bridges.duplicate()},"source_hold_ticks":_hold_ticks,"offer_tick":_offer_tick,
		"outcome":_outcome(),"events":_events.duplicate(),"context_action":context_action(),"objective_display":_objective_display(),"optics":{"segments":[],"signals":{}},"beacon":_objective}
	# Open turns only, so a published chapter's snapshot stays byte for byte as it was.
	if _open_turns(): state.merge({"drowned":_drowned.duplicate(),"turn_number":turn_number,"can_pass":can_pass(),"can_end_early":can_end_early(),"passed":passed,"must_finish":not pass_allowed,"handoff_tick":handoff_tick,"replay_ticks":replay_ticks()})
	if not _abilities.is_empty(): state["abilities"] = ability_view()
	if _closes_slowly(): state.route_progress["closing"] = _closing_left()
	return state

func _objective_display() -> Dictionary:
	# Open turns: a first turn shows no count of its own part, so nothing tells
	# the pip when its part is done (owner, 2026-11-16).
	if role == "a" and _open_turns(): return {}
	if role == "a":
		if stage.source_policy.kind == "offer_ball":
			return {"label":"Ball handoff","current":1 if _part_done() else 0,"required":1}
		if _comfort_rules() and stage.source_policy.has("minimum_hold_ticks"):
			return {"label":"Hold","current":float(_hold_ticks)/TICK_RATE,"required":float(stage.source_policy.minimum_hold_ticks)/TICK_RATE,"unit":"seconds","detail":commit_reason()}
		return {"label":"Crossing ready","current":1 if _part_done() else 0,"required":1}
	return {"label":"Ball home" if stage.goal_policy.kind == "ball_home" else "Bell","current":1 if _objective else 0,"required":1}

func _outcome() -> Dictionary:
	return {"source_ready":_part_done() if role == "a" else bool(_prior.get("outcome", {}).get("source_ready", false)),"objective_complete":complete}

## A first turn may be saved and its own part is done: before open turns, the
## same as can_commit.
func _part_done() -> bool:
	return can_commit() and _source_ready()

func walkable_at(x: int, z: int, slot: String = "") -> bool:
	var selected := active_slot if slot.is_empty() else slot
	var found := Navigation.at(level, _routes, _mechanisms.levers, _players[selected], x, z, selected, PLAYER_RADIUS, true, _navigation_cells())
	return not found.is_empty() and not _in_solid(found)

func export_recording() -> Dictionary:
	if tick == 0 or level.is_empty(): return {}
	var checks := _checks.duplicate(true)
	if checks.is_empty() or int(checks[-1].tick) != tick: checks.append({"tick":tick,"state_hash":state_hash()})
	var record := {"schema_version":_schema_version(),"simulation_version":simulation_version,"level_id":level.id,"level_version":level.version,"definition_hash":_level_digest(),
		"stage_id":stage.id,"stage_version":stage.version,"checkpoint_hash":_checkpoint.checkpoint_hash,"role":role,"player_slot":active_slot,"tick_rate":TICK_RATE,
		"duration_ticks":tick,"catch_assistance":catch_assistance,"actions":_actions.duplicate(true),"replay_checks":checks,"final_state_hash":state_hash(),
		"completed":complete,"outcome":_outcome(),"source_recording_hash":str(_prior.get("recording_hash", "")) if role == "b" else ""}
	# Open turns: H, the world at the start and at tick M (the next turn's start; "" before then).
	if _open_turns(): record.merge({OpenTurns.HANDOFF_TICK: handoff_tick, OpenTurns.START_HASH: _start_hash, OpenTurns.HANDOFF_HASH: _handoff_hash})
	# Open turns: the live pip's ability and its uses, only when it wore one.
	record.merge(ability_record())
	# Open turns: the live pip's quick chat lines, only when it said any.
	# Low gravity: the live pip's jump presses, only when it pressed.
	if not _jumps.is_empty(): record[LowGravity.RECORD_KEY] = LowGravity.header(_jumps)
	if _open_turns() and not _chat_uses.is_empty(): record[ChatLines.RECORD_KEY] = ChatLines.header(_chat_uses)
	if packed_recordings or _open_turns(): record = RecordingCodec.packed_form(record)
	record["recording_hash"] = recording_hash(record)
	return record

func state_hash() -> String:
	return Canonical.digest(_state_body())

## This definition's floor index (core/cooperative/navigation.gd), shared by
## every engine on the same definition.
func _navigation_cells() -> Dictionary:
	return Navigation.index_for(level, _level_digest() + (str(stage.id) if stage.has("floors") else ""))

func _level_digest() -> String:
	if _definition_hash.is_empty(): _definition_hash = Canonical.digest(level)
	return _definition_hash

func _state_body() -> Dictionary:
	var value := {"simulation_version":simulation_version,"definition_hash":_level_digest(),"stage_id":stage.id,"checkpoint_hash":_checkpoint.checkpoint_hash,
		"role":role,"tick":tick,"players":_players,"mechanisms":_mechanisms,"routes":_routes,"held":_held,"hold_ticks":_hold_ticks,"hold_start":_hold_start,
		"offer_tick":_offer_tick,"claimed":_claimed,"objective":_objective,"complete":complete,"outcome":_outcome(),"source_recording_hash":str(_prior.get("recording_hash", ""))}
	if _open_turns(): value["friend_held"] = _friend_held
	# Only once someone drowned or fell, so every other hash stays as it was.
	if not _drowned.is_empty(): value["drowned"] = _drowned.duplicate()
	# Only once someone wears an ability, likewise.
	if not _abilities.is_empty(): value["abilities"] = _abilities.duplicate(true)
	if not _ball_runs.is_empty(): value["ball_pushes"] = _ball_runs.duplicate(true)
	# Only while something closes, likewise.
	if not _closing.is_empty(): value["closing"] = _closing.duplicate()
	if _touching: value["touching"] = true
	if _squeezing: value["squeezing"] = [_squeeze_way.x, _squeeze_way.y]
	if _comfort_rules():
		var entries := _comfort_entries.keys()
		entries.sort()
		value["entered_routes"] = entries
	return value

func _append_frame(frame: Dictionary) -> void:
	if not _actions.is_empty():
		var last: Dictionary = _actions[-1]
		if last.x == frame.x and last.z == frame.z and last.action == frame.action:
			last.ticks += 1
			return
	_actions.append({"ticks":1,"x":frame.x,"z":frame.z,"action":frame.action})

static func stage_by_id(definition: Dictionary, stage_id: String) -> Dictionary:
	return _entity(definition.get("stages", []), stage_id).duplicate(true)

static func quantize_input(input: Dictionary) -> Dictionary:
	return RecordingPrimitives.quantize_input(input)

static func expand_recording_inputs(recording: Dictionary) -> Array:
	return RecordingPrimitives.expand_recording_inputs(recording)

static func recording_hash(recording: Dictionary) -> String:
	return RecordingPrimitives.recording_hash(recording)

static func _entity(entities: Array, id: String) -> Dictionary:
	for item: Dictionary in entities:
		if item.id == id: return item
	return {}

static func _other(slot: String) -> String:
	return "p1" if slot == "p0" else "p0"

## Whether `player` is at `target` on its floor: within `radius`, or else
## within its reach (Solid.within_reach: a solid control's reach beside its
## footprint, any other spot's radius_cm).
## Whether `slot`'s pip is at the stage's goal: inside its radius, or on its own
## half of the plate when the goal counts one (core/goal_plate.gd).
func _near_goal(player: Dictionary, slot: String, marker: Dictionary = {}) -> bool:
	var goal: Dictionary = stage.goal if marker.is_empty() else marker
	if not goal.get("plate", false): return _near_entity(player, goal)
	return player.surface_id == goal.surface_id and GoalPlate.on_half(slot, Vector2i(int(goal.position_cm[0]), int(goal.position_cm[1])), Vector2i(goal.plate_cm[0], goal.plate_cm[1]), Vector2i(int(player.x), int(player.z)))

static func _near_entity(player: Dictionary, target: Dictionary, radius: int = -1) -> bool:
	if player.surface_id != target.surface_id: return false
	if radius < 0: return Solid.within_reach(target, Vector2i(player.x,player.z), PLAYER_RADIUS)
	return Vector2i(player.x,player.z).distance_squared_to(Vector2i(target.position_cm[0],target.position_cm[1])) <= radius ** 2

static func _action(id: String, label: String, enabled: bool, target: String) -> Dictionary:
	return {"id":id,"label":label,"enabled":enabled,"target_id":target}


## Comfort (8) and every later alias of it (9: the same rules, advertised under
## a new number so older clients cannot take a seat they could never play).
func _comfort_rules() -> bool:
	return simulation_version >= COMFORT_SIMULATION_VERSION

# Facades bind these to trusted code, never to values from a checkpoint.
func _schema_version() -> int:
	return 6

func _new_simulation() -> RefCounted:
	assert(false, "A physical simulation needs its sealed facade factory.")
	return null

func _proof_engine() -> RefCounted:
	assert(false, "A physical simulation needs its sealed proof adapter.")
	return null

func _reset_mechanics() -> void:
	pass

## Open turns: a facade's own world values into `world` (save_world), and
## back (load_world, at tick 0). Published rules have none.
func _save_extra(_world: Dictionary) -> void:
	pass

func _load_extra(_world: Dictionary) -> void:
	pass

## Open turns: at the start of each tick, before either pip moves.
func _before_moves() -> void:
	pass

## After the live pip's press, before the routes are worked out again: a
## facade whose things move on a press (the pieces rules' current) moves them here.
## Published rules have none.
func _after_interact() -> void:
	pass

## After a tick's routes are final, before readiness and completion: a facade
## whose rules can end a turn early (a spirit caught on a shut crossing) sets
## `finished` here. Published rules have none.
func _check_hazards() -> void:
	pass

## A pip knocked off its floor (`record`: the drowned record): into the water
## in a chapter with water under its floors (WATER_CHAPTERS), else a fall into
## the sky ("fell" and "sky"). The one rule for every knock-off.
func knocked_off(record: Dictionary) -> Dictionary:
	if str(level.get("id", "")) not in WATER_CHAPTERS: record.merge({"fell": true, "sky": true})
	return record

## Open turns, once a tick's routes are final: each pip whose floor went from
## under it this tick keeps its footing (the rule by WATER_CHAPTERS above).
## Only a crossing that stood at the tick's start and is shut now (`was`: the
## routes then) can take a pip's floor, since every step a pip takes is onto
## floor, so no other tick looks. p0 first; the first that falls ends the turn.
## A facade may keep a pip up on its shut crossing (_stands_fast).
func _keep_footing(was: Dictionary) -> void:
	if not _drowned.is_empty(): return
	var went := false
	for id: String in _routes:
		if not _routes[id] and bool(was.get(id, false)): went = true
	if not went: return
	var cells := _navigation_cells()
	for slot: String in SLOTS:
		var player: Dictionary = _players[slot]
		if not _low.is_empty() and LowGravity.aloft(player): continue
		var surface := str(player.surface_id)
		var shut := _routes.has(surface) and not bool(_routes[surface])
		var here := Navigation.at(level, _routes, _mechanisms.levers, player, int(player.x), int(player.z), slot, PLAYER_RADIUS, false, cells)
		if (not shut and not here.is_empty()) or _stands_fast(slot): continue
		var spot := _footing_near(player, slot, cells)
		if not spot.is_empty():
			_players[slot] = spot
			_events.append("stepped_back:" + slot)
			continue
		_lose_footing(slot, surface)
		return

## Open turns: `slot`'s pip lost its floor `surface` and falls into the sky,
## or drowns in a water chapter; the turn ends there.
func _lose_footing(slot: String, surface: String) -> void:
	_drowned = knocked_off({"slot": slot, "route": surface, "tick": tick})
	finished = true
	_events.append(("fell:" if _drowned.has("fell") else "drowned:") + slot)

## Open turns: {"at": where the friend's replay stands, "route": the crossing
## whose floor went} once its step from `previous` to (x, z), refused here,
## goes there because the friend's own world had floor there (_friend_floor)
## and nothing stands there here, even with both hands free (a crossing shut,
## a lift or raft gone); else {} and it keeps to its floor. Only once the live
## pip has done anything, since until then the two worlds are one.
func _floor_went(previous: Dictionary, x: int, z: int, slot: String, cells: Dictionary) -> Dictionary:
	if role != "b" or slot != memory_slot or _plays_friend_world or not _live_moved or tick >= replay_ticks() or not _open_turns(): return {}
	if not _floor_may_differ(x, z): return {}
	if not Navigation.at(level, _routes, _mechanisms.levers, previous, x, z, slot, PLAYER_RADIUS, true, cells).is_empty(): return {}
	var floor := _friend_floor()
	if floor.is_empty(): return {}
	var there := Navigation.at(level, floor.routes, floor.levers, previous, x, z, slot, PLAYER_RADIUS, true, cells)
	if there.is_empty() or _in_solid(there, previous): return {}
	# The crossing under its footprint that held there and is shut here (a centre still over a bank names the crossing).
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		if bool(floor.routes.get(route.id, false)) and not bool(_routes.get(route.id, false)) and Navigation._circle_rect(Vector2i(x, z), PLAYER_RADIUS, route.rect_cm):
			return {"at": there, "route": str(route.id)}
	return {"at": there, "route": str(there.surface_id)}

## Whether a floor at (x, z) can differ between this world and the friend's own
## (_friend_floor): a floor test reads only which crossings are open and, for a
## drop, its lever, so only a crossing shut here whose footprint the walker's
## circle (and its edge samples) reaches, or a drop under the point that a
## lever works, can. Anywhere else the friend's world has no floor where this
## one has none, so its own world is never built for a wall or an edge.
func _floor_may_differ(x: int, z: int) -> bool:
	var point := Vector2i(x, z)
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		if not bool(_routes.get(route.id, false)) and Navigation._circle_rect(point, PLAYER_RADIUS + 2, route.rect_cm): return true
	for drop: Dictionary in level.get("drops", []):
		if not str(drop.get("requires_lever", "")).is_empty() and Navigation.inside(point, drop.rect_cm): return true
	return false

## The floor the friend's replay walked on at this tick in the friend's own
## world: this turn played from its start with the live pip standing still,
## made the first time it is asked for and played on as far as each ask needs.
## {} once that world has ended.
func _friend_floor() -> Dictionary:
	if _friend_world == null:
		_friend_world = _new_simulation()
		_friend_world.simulation_version = simulation_version
		_friend_world.catch_assistance = catch_assistance
		_friend_world._plays_friend_world = true
		# Only the chain's length is read (this turn's number) once the start is given.
		var chain: Array = []
		chain.resize(turn_number - 2)
		_friend_world._reset_trusted(level, str(stage.id), _checkpoint, _prior, role, chain, {"world": _start_world, "handoff_tick": handoff_tick, "cuts": _friend_cuts})
	while _friend_world.tick <= tick and not _friend_world.finished and _friend_world.error.is_empty(): _friend_world._tick({})
	return _friend_world._move_floor if _friend_world.tick == tick + 1 else {}

## The nearest spot within FOOTING_REACH a pip at `player` may stand on (its
## whole footprint on floor at its height, off every solid), when its walk
## radius still touches floor; else {}: nothing holds it. `routes`: the crossings
## that may hold it (the open ones).
func _footing_near(player: Dictionary, slot: String, cells: Dictionary, routes: Dictionary = _routes) -> Dictionary:
	if not Navigation.touches(level, routes, player, slot, PLAYER_RADIUS, cells): return {}
	for offset: Vector2i in Navigation.offsets_by_distance(FOOTING_REACH):
		var spot := Navigation.at(level, routes, _mechanisms.levers, player, int(player.x) + offset.x, int(player.z) + offset.y, slot, PLAYER_RADIUS, false, cells)
		if not spot.is_empty() and not _in_solid(spot): return spot
	return {}

## Whether `slot`'s pip stays where it stands though its crossing shut (a
## facade's own rule: the tide's stone left high). None here.
func _stands_fast(_slot: String) -> bool:
	return false

## Whether this facade plays open controls (OPEN_RULES_VERSION). Published
## rules never do.
func _open_controls() -> bool:
	return false

## Whether these rules play open turns (open_turns.gd).
func _open_turns() -> bool:
	return simulation_version in OpenTurns.RULES

## Whether the facade's rules let a turn pass now: never with a pip on a closing
## crossing. Published rules have no passes.
func _may_pass() -> bool:
	return not _on_closing()

## Whether the stage may complete this tick. Published rules always may.
func _may_complete() -> bool:
	return true

## Whether a completed stage keeps every route open at its end for the stages
## after it (latched_bridges). Published rules do.
func _keeps_routes_at_completion() -> bool:
	return true

## Whether a route stays open after a stage's end, when the facade keeps
## routes at all. Published rules keep every open one.
func _kept_open(route_id: String) -> bool:
	return bool(_routes[route_id])

## `slot`: the pip that walked, the live one unless named. Open turns latch
## for either pip in every turn; published rules for the second turn's live pip.
## Where crossings let go (_lets_go) nothing latches: a pip shut in is its
## players' to free in later turns.
func _after_move(slot: String = "") -> void:
	if slot.is_empty(): slot = active_slot
	if not _comfort_rules() or _lets_go() or (role != "b" and not _open_turns()): return
	var player: Dictionary = _players[slot]
	var point := Vector2i(player.x, player.z)
	var diagonal := int(ceil(float(PLAYER_RADIUS)*0.707107))
	for route: Dictionary in level.get("bridges", []) + level.get("stairs", []):
		if not bool(_routes.get(route.id, false)) or not Navigation._owns(route, slot): continue
		for offset: Vector2i in [Vector2i.ZERO,Vector2i(PLAYER_RADIUS,0),Vector2i(-PLAYER_RADIUS,0),Vector2i(0,PLAYER_RADIUS),Vector2i(0,-PLAYER_RADIUS),Vector2i(diagonal,diagonal),Vector2i(-diagonal,diagonal),Vector2i(diagonal,-diagonal),Vector2i(-diagonal,-diagonal)]:
			var sample := point + offset
			if not Navigation.inside(sample, route.rect_cm): continue
			var height: int = Navigation.stair_height(route,sample) if route.has("axis") else int(route.height_cm)
			if absi(height-int(player.height)) <= PLAYER_RADIUS+1:
				_comfort_entries[route.id] = true
				break
