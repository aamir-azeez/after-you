extends RefCounted
## Which sound cue each tick of a registry chapter plays, and who caused it
## (the cue's identity, so its pitch is the same live, as the memory, on a
## retry and in a replay). Shared by the chapter screens, shared replays and
## the memory wait. Presentation only: it reads snapshots, never the engines.
##
## Cues come from the tick's events and from what changed since the previous
## tick. `seen` is the caller's per-turn memory of the snapshot: start it with
## remember() wherever the simulation resets. A changed lever, switch, mirror,
## water level or hand-off is named by its object, which is how the memory
## spirit's own actions in the second turn sound: its engine replays them into
## the snapshot without their events. With no memory yet (or a snapshot that
## lacks the field) the events alone decide, as before.
## Cue names and their sounds are services/sound_cues.gd.

const LazyScripts = preload("res://services/lazy_scripts.gd")
const Registry = preload("res://services/chapter_registry.gd")
## A chapter's own cues and water levels are in its descriptor
## (content/chapters/index.gd).
const Index = preload("res://content/chapters/index.gd")
const Soundscape = preload("res://services/soundscape.gd")
## A control drawn as a machine (its piece style, content/dressing/piece_styles.gd)
## plays its style's cue.
const SoundCues = preload("res://services/sound_cues.gd")
## A goal style's own cues (its "cue" for both pips, "one" for a pip alone), and
## when a pip has stepped onto its half (the drawn goal asks the same).
const GoalStyles = preload("res://content/dressing/goal_styles.gd")
const GoalStep = preload("res://services/goal_step.gd")
const PieceStyles = preload("res://content/dressing/piece_styles.gd")
const PropStyles = preload("res://content/dressing/prop_styles.gd")
const DressingCatalog = preload("res://content/dressing/catalog.gd")
## Read for its walking step only: a tick walks at most MOVE_PER_TICK 1 cm
## steps, and the engine calls a fall of more than 2 cm in one step a drop.
const Runtime = preload("res://core/physical/runtime.gd")
const DROP_FALL_CM := 2 * Runtime.MOVE_PER_TICK
## Which crossings a world with moving water shows as ramps, and whether each
## lies down: heard as the crossing's own cues when it is seen to move.
const RampRules = preload("res://presentation/kit/ramp_rules.gd")
const BigChange = preload("res://presentation/kit/big_change.gd")
## The refusal kinds (a teeter at a drop sounds unlike a barrier's rattle).
const RouteBarriers = preload("res://presentation/kit/route_barriers.gd")

## Cues for the physical and journey chapters' own events.
const PHYSICAL := {
	"stage_complete": "flourish_stage",
	"lever": "lever_pulled",
	# A drop through a hatch or a well mouth lands with the same soft thud.
	"drop": "seed_landed",
	"bell": "bell_rung",
	"handoff_offer": "handoff_offered",
	"handoff_claim": "seed_caught",
}
## Cues for a thrown item (core/journey/simulation.gd "item_thrown:<id>"):
## the seed's throw, catch and landing, named as the seed's, so every throw
## sounds alike live, as the memory, on a retry and in a replay.
const ITEM_THROWS := {"item_thrown": "seed_thrown", "item_caught": "seed_caught", "item_landed": "seed_landed"}
## Cues for the journey engine's world events, keyed by the event's name before
## its colon (core/journey/simulation.gd, core/physical/runtime.gd): an item
## handed over, a platform setting off with a rider, a stone going
## under, a swing's knock, two pips bonking, a pip off a friend in the air (the swap's sparkle) or landing on a head, a wheel car tipping and a pip stepped back from a
## drop (the same reaction pop as a teeter). item_taken and item_put are _item_cue's.
const WORLD_EVENTS := {"item_given": "item_given", "rode": "platform_rode", "sank": "stone_sank",
	"knocked": "spirit_knocked", "item_bonked": "spirit_knocked", "bonk": "pips_bonk", "boosted": "swap_sparkle", "on_head": "head_boing", "tipping": "spirit_teeter", "stepped_back": "spirit_teeter"}
## A goal's pedestal item spot is named "<goal id>-pedestal" (core/blocks/stage_blocks.gd).
const PEDESTAL := "-pedestal"
## No chapter cues or water levels: shared and never written.
const NO_TABLE := {}
## A tick with no cue, and a diff with no change: shared and never written.
const NO_CUES := {"cues": [], "sources": []}
const NONE := []
## A field whose ids appear only once set: an id missing so far had this value
## (an engine adds a lever the first time it is pulled).
const UNSET := {"levers": false}
const NO_TURNS := [[], []]

## A fresh per-turn memory from the snapshot at tick zero. With the chapter's
## key it also remembers how its ramps lie, so a ramp that moves on the first
## tick sounds; without one the ramps are learned on the first tick.
static func remember(state: Dictionary, chapter_key: String = "") -> Dictionary:
	var seen := {}
	_track(seen, state)
	if not chapter_key.is_empty():
		seen["ramps"] = _ramp_poses(chapter_key, state)
		_shared_pieces(chapter_key, state)
		_stepped_on(_goal(chapter_key, seen, state), seen, state)
	return seen

## {cues, sources} for one tick; unmapped events pass through and stay silent
## unless the soundscape has a cue of that name. Updates `seen` in place.
static func cues(chapter_key: String, state: Dictionary, seen: Dictionary = {}) -> Dictionary:
	var role := str(state.get("role", ""))
	var cooperative := Registry.is_cooperative(chapter_key)
	var journey := Registry.is_journey(chapter_key)
	# Known before this tick, in a chapter that diffs it: then the change, not
	# the event, names the cue. (remember() tracks every field it sees.)
	var levers_known := cooperative and seen.has("levers")
	var controls_known := journey and seen.has("controls")
	# Who carried each item before this tick (a throw is the carrier's).
	var carriers: Dictionary = seen.get("carriers", NO_TABLE)
	seen["carriers"] = _carriers(state)
	var levers := _changed(seen, "levers", state) if cooperative else NONE
	var controls := _changed(seen, "controls", state) if journey else NONE
	var props := _changed(seen, "props", state) if cooperative else NONE
	var closed: Array = _bridge_changes(seen, state)[1]
	var pads := _changed(seen, "hold_pads", state)
	var goal_lit := _goal_lit(seen, state)
	var goal := _goal(chapter_key, seen, state)
	var stepped := _stepped_on(goal, seen, state)
	var rang := _rang(goal, seen, state)
	var ghost_drop := _ghost_dropped(chapter_key, seen, state) if cooperative else false
	var ramps := _ramp_changes(chapter_key, seen, state)
	var events: Array = state.get("events", [])
	# Pushes into a barrier and controls a pip may not work, as the screen's
	# refusal finder (presentation/barrier_refusals.gd) put them in the snapshot.
	var refused: Array = state.get("refused", NONE)
	var locked: Array = state.get("locked", NONE)
	if events.is_empty() and levers.is_empty() and controls.is_empty() and props.is_empty() and closed.is_empty() and not ghost_drop and pads.is_empty() and not goal_lit and not rang and stepped.is_empty() and refused.is_empty() and locked.is_empty() and ramps == NO_TURNS: return NO_CUES
	var chapter := Index.data(chapter_key)
	var overrides: Dictionary = chapter.get("sound_cues", NO_TABLE)
	var dressing := DressingCatalog.for_key(chapter_key)
	var out := {"cues": [], "sources": []}
	# A goal's noise leads its tick: the stage's flourish waits for it (soundscape).
	if rang: _add(out, goal.cue, "goal:%s|ring" % goal.id)
	for event: String in events:
		# Lever and switch cues come from the change itself, named by the object.
		if event == "lever" and levers_known: continue
		if event.begins_with("selector:") and controls_known: continue
		# A noise goal's own cue stands in for a published level's bell button.
		if event == "bell" and goal.has("cue"):
			# Pressed before both pips are there: its small sound, once.
			if not rang and stepped.is_empty() and goal.has("one"): _add(out, goal.one, "goal:%s|press" % goal.id)
			continue
		var cue := event
		if overrides.has(event): cue = overrides[event]
		elif event.begins_with("bridge_opened:"):
			cue = _bridge_cue(chapter, dressing, event.get_slice(":", 1))
			if seen.has("slack"): seen.slack.erase(event.get_slice(":", 1))
		# A crossing letting go (it starts to close, or is shut at once) goes
		# slack, once: its shutting a moment later is the same sound already heard.
		elif event.begins_with("closing:"):
			var slacking := event.get_slice(":", 1)
			if not seen.has("slack"): seen["slack"] = {}
			seen.slack[slacking] = true
			_add(out, _bridge_cue(chapter, dressing, slacking, true), Soundscape.event_source(event, role))
			continue
		# Tide rules: a spirit caught on a crossing as it shuts; a spirit falling off a stone left high
		# lands in the water with the well's plunk, and one falling away into
		# the sky (a chapter with no water) goes in a soft pop.
		elif event.begins_with("drowned:"): cue = "spirit_drowned"
		elif event.begins_with("fell:"): cue = "well_plunk" if not str(chapter.get("water", "")).is_empty() else "spirit_fell_away"
		# The pieces rules: a carrier on a crossing needing both hands lets its item go, which lands with a thud.
		elif event.begins_with("dropped:"): cue = "seed_landed"
		# The abilities: a Sleep doze, a Swap's sparkle, a Lifesaver's pop, a thrown item lost.
		elif event.begins_with("ability:sleep:"): cue = "ability_sleep"
		elif event == "swapped": cue = "swap_sparkle"
		elif event.begins_with("lifesaved:"): cue = "lifesaver_pop"
		elif event.begins_with("item_lost:"): cue = "item_lost"
		# Squirter, Fishing rod and Yo-yo: the nearest cues there are, until they get their own.
		elif event.begins_with("ability:squirter:") or event.begins_with("ability:fishingrod:"): cue = "seed_thrown"
		elif event.begins_with("splashed:"): cue = "item_lost"
		elif event.begins_with("caught:"): cue = "swap_sparkle"
		elif event.begins_with("yoyoed:"): cue = "lifesaver_pop"
		elif event.begins_with("item_put:"): cue = _put_cue(chapter, dressing, seen, state, event.get_slice(":", 1))
		elif event.begins_with("item_taken:"): cue = _item_cue(chapter, dressing, seen, event.get_slice(":", 1), true)
		elif event.contains(":") and WORLD_EVENTS.has(event.get_slice(":", 0)): cue = WORLD_EVENTS[event.get_slice(":", 0)]
		# A swing (core/physical/swings.gd) creaks on its rope as it draws back
		# (the winch's pawl, low) and swishes across its lane (a throw's swish).
		elif event.begins_with("swing_creak:"): cue = "winch_unwound"
		elif event.begins_with("swing:"): cue = "seed_thrown"
		elif event == "relay_filled": cue = "garden_opened"
		elif event == "garden_bloomed": cue = "island_bloomed"
		elif journey and ITEM_THROWS.has(event.get_slice(":", 0)):
			cue = ITEM_THROWS[event.get_slice(":", 0)]
			var source := Soundscape.event_source(cue, role)
			# Either spirit may throw: a throw is named by the turn of its
			# thrower (the friend's replay is the other turn), so the second
			# spirit's own throw is not taken for the first spirit's.
			if event.begins_with("item_thrown:") and carriers.has(event.get_slice(":", 1)) and role in ["a", "b"]:
				var live_thrower := not _is_ghost(state, str(carriers[event.get_slice(":", 1)]))
				source = "%s|%s" % [role if live_thrower else ("b" if role == "a" else "a"), cue]
			_add(out, cue, source)
			continue
		elif cooperative and PHYSICAL.has(event): cue = PHYSICAL[event]
		elif cooperative and event.begins_with("selector:"): cue = SoundCues.look_cue(PieceStyles.style("selector", event.trim_prefix("selector:"), chapter, dressing), "switch_set")
		_add(out, cue, Soundscape.event_source(event, role))
	for id: String in levers:
		var released := not bool(state.levers[id])
		_add(out, SoundCues.look_cue(PieceStyles.style("lever", id, chapter, dressing), "lever_pulled", released), "lever:%s|lever:%s" % [id, id])
	var water_moved := false
	var joined: Dictionary = NO_TABLE if controls.is_empty() else _shared_pieces(chapter_key, state).joined
	var set_off := {}
	for id: String in controls:
		# Joined controls (a cart's pulls) all change with the one that was worked: one sound, named by what they share.
		var name := str(joined.get(id, id))
		if not set_off.has(name): _add(out, SoundCues.look_cue(PieceStyles.style("selector", id, chapter, dressing), "switch_set"), "selector:%s|selector:%s" % [name, name])
		set_off[name] = true
		var levels: Array = chapter.get("water_levels", NO_TABLE).get(id, NONE)
		if not levels.is_empty():
			var rising := levels.find(str(state.controls[id])) > levels.find(str(seen.previous_controls.get(id, "")))
			_add(out, "water_rise" if rising else "water_fall", "water:%s|water" % id)
			water_moved = true
	# A pressure pad pressed or let go, named by the pad (either pip's press sounds alike).
	for id: String in pads:
		var pressed := bool(state.hold_pads[id])
		_add(out, "pad_pressed" if pressed else "pad_released", "pad:%s|pad:%s" % [id, id])
	# The goal lighting is the change itself, once per turn; a bell rung on that
	# tick already sounds it. A goal with a noise of its own has no sparkle.
	if goal_lit and not events.has("bell") and not goal.has("cue"): _add(out, "goal_lit", "goal:lit|goal_lit")
	if not rang:
		for slot: String in stepped: _add(out, goal.one, "goal:%s|half:%s" % [goal.id, slot])
	for id: String in props:
		var status := str(state.props[id].get("status", ""))
		# The memory's offer replays without its event in the second turn.
		if status == "offered" and not events.has("handoff_offer"): _add(out, "handoff_offered", "a|handoff_offer")
		elif status == "fitted" and overrides.has("prop_fitted"): _add(out, overrides.prop_fitted, "b|prop_fitted")
	if ghost_drop: _add(out, overrides.get("drop", PHYSICAL.drop), "a|drop")
	# Named by the barrier or control and by the turn of the pip that pushed
	# (a or b), so the memory's pushes keep the pitches of its own turn.
	var first := str(state.get("first_player_slot", ""))
	for event: Variant in refused:
		if not event is Dictionary: continue
		var turn := "a" if str(event.get("slot", "")) == first else "b"
		if event.get("kind") == RouteBarriers.EDGE: _add(out, "spirit_teeter", "teeter:%s:%s|teeter" % [str(event.get("id", "")), turn])
		elif event.get("kind") in [RouteBarriers.PULL, RouteBarriers.THROW]: _add(out, "control_locked", "locked:%s:%s|locked" % [str(event.get("id", "")), turn])
		else: _add(out, "barrier_rattle", "rattle:%s:%s|rattle" % [str(event.get("id", "")), turn])
	for event: Variant in locked:
		if event is Dictionary: _add(out, "control_locked", "locked:%s:%s|locked" % [str(event.get("id", "")), "a" if str(event.get("slot", "")) == first else "b"])
	# Crossings the water just covered go under with the water's own sound.
	if not water_moved:
		for id: String in closed: _add_slack(out, seen, chapter, dressing, id)
	# A ramp is a big change (presentation/kit/big_change.gd): seen lowering or
	# rising, even as the water moves it, it sounds as its crossing opening or
	# closing, named the same, unless its crossing's own cue already did.
	for id: String in ramps[0]:
		if not events.has("bridge_opened:" + id): _add(out, _bridge_cue(chapter, dressing, id), Soundscape.event_source("bridge_opened:" + id, role))
	for id: String in ramps[1]:
		if water_moved or not closed.has(id): _add_slack(out, seen, chapter, dressing, id)
	return out

## The taut or slack cue of crossing `id`: its sound set is its "bridge_sound"
## style (content/dressing/piece_styles.gd, like any piece's look); a level with
## water under its crossings (a descriptor "water") sounds "water" unless a pin
## says otherwise. One rule for every crossing and every level.
static func _bridge_cue(chapter: Dictionary, dressing: Dictionary, id: String, slack: bool = false) -> String:
	var set := PieceStyles.style("bridge_sound", id, chapter, dressing)
	if set == "rope" and not str(chapter.get("water", "")).is_empty(): set = "water"
	return SoundCues.bridge_cue(set, slack)

## A crossing gone slack, unless its closing already sounded it (a crossing
## shut after its grace is the slack heard when it began to close).
static func _add_slack(out: Dictionary, seen: Dictionary, chapter: Dictionary, dressing: Dictionary, id: String) -> void:
	if seen.get("slack", NO_TABLE).has(id):
		seen.slack.erase(id)
		return
	_add(out, _bridge_cue(chapter, dressing, id, true), "bridge_opened:%s|bridge_closed" % id)

## The cue of item `id` put down: set on a goal's pedestal (the snapshot's item
## now rests at a spot named for one) it is placed, anywhere else it sounds as what it is made of.
static func _put_cue(chapter: Dictionary, dressing: Dictionary, seen: Dictionary, state: Dictionary, id: String) -> String:
	var items: Variant = state.get("mechanisms", NO_TABLE).get("items")
	var item: Variant = items.get(id) if items is Dictionary else null
	if item is Dictionary and str(item.get("spot", "")).contains(PEDESTAL): return "item_placed"
	return _item_cue(chapter, dressing, seen, id, false)

## The cue of item `id` taken (`up`) or put down, by its style's material (prop_styles.gd "carried_item";
## SoundCues.item_cue). Its takes rotate in the order the turn sounds them: the memory starts each turn
## afresh, so a take is the same live, as the memory, on a retry and in a replay.
static func _item_cue(chapter: Dictionary, dressing: Dictionary, seen: Dictionary, id: String, up: bool) -> String:
	var spec := PropStyles.style("carried_item", PieceStyles.style("carried_item", id, chapter, dressing))
	var sound := str(spec.get("sound", spec.get("material", "")))
	var key := "%s:%s" % [sound, up]
	var heard: Dictionary = seen.get_or_add("item_sounds", {})
	var take := int(heard.get(key, 0))
	heard[key] = take + 1
	return SoundCues.item_cue(sound, up, take)

## Whether the goal lit since the last tick (the snapshot's objective_done turned
## on): once, so a pip leaving the goal and coming back stays quiet. The first
## snapshot seen is only remembered.
static func _goal_lit(seen: Dictionary, state: Dictionary) -> bool:
	var done := bool(state.get("objective_done", false))
	if not seen.has("goal_lit"):
		seen["goal_lit"] = done
		return false
	if not done or bool(seen.goal_lit): return false
	seen["goal_lit"] = true
	return true

## The stage's goal, when its style has cues of its own (goal_of). Worked out
## once a stage.
static func _goal(chapter_key: String, seen: Dictionary, state: Dictionary) -> Dictionary:
	var stage_id := str(state.get("stage_id", ""))
	var known: Dictionary = seen.get("goal", NO_TABLE)
	if not known.is_empty() and known.stage == stage_id: return known
	known = {"stage": stage_id}
	if not stage_id.is_empty():
		for stage: Dictionary in Registry.definition(chapter_key).get("stages", NONE):
			if str(stage.get("id", "")) != stage_id: continue
			known = goal_of(stage, Index.data(chapter_key), DressingCatalog.for_key(chapter_key))
			break
	seen["goal"] = known
	return known

## `stage`'s goal in the style its level picks: {stage, id, cue, one, surface,
## centre, half} when the style has cues of its own; else {stage}.
static func goal_of(stage: Dictionary, descriptor: Dictionary, dressing: Dictionary) -> Dictionary:
	var found := {"stage": str(stage.get("id", ""))}
	var spot := GoalStep.spot(stage)
	if spot.is_empty(): return found
	var row: Dictionary = GoalStyles.ROWS.get(PieceStyles.style("goal", spot.id, descriptor, dressing), NO_TABLE)
	if not row.has("cue"): return found
	found.merge(spot)
	found.merge({"cue": row.cue, "one": row.one})
	return found

## The slots whose pip has just stepped onto its half of a goal that answers one
## pip (services/goal_step.gd).
static func _stepped_on(goal: Dictionary, seen: Dictionary, state: Dictionary) -> Array:
	return GoalStep.stepped(goal, seen, state) if goal.has("one") else NONE

## Whether the goal shows lit for the first time this turn (kit/pieces/goal.gd
## lit(): done, with both pips there), for a goal with a cue of its own.
static func _rang(goal: Dictionary, seen: Dictionary, state: Dictionary) -> bool:
	if not goal.has("cue"): return false
	var done := bool(state.get("objective_done", false))
	var lit := done and bool(state.get("complete", done))
	if not seen.has("rang"):
		seen["rang"] = lit
		return false
	if not lit or bool(seen.rang): return false
	seen["rang"] = true
	return true

static func _add(out: Dictionary, cue: String, source: String) -> void:
	out.cues.append(cue)
	out.sources.append(source)

## Starts remembering every field a diff reads.
static func _track(seen: Dictionary, state: Dictionary) -> void:
	seen["goal_lit"] = bool(state.get("objective_done", false))
	for field: String in ["levers", "controls", "mirrors", "selectors", "props", "bridges", "hold_pads"]:
		if state.get(field) is Dictionary: _track_field(seen, field, state[field])
	var stood := {}
	var players: Variant = state.get("players")
	if players is Dictionary:
		for slot: Variant in players:
			if _ghost(players[slot]): stood[slot] = [int(players[slot].get("height", 0)), str(players[slot].get("surface_id", ""))]
	seen["ghost_stood"] = stood

static func _track_field(seen: Dictionary, field: String, now: Dictionary) -> void:
	if field == "props":
		var statuses := {}
		for id: Variant in now: statuses[id] = _status(now[id])
		seen[field] = statuses
	else: seen[field] = now.duplicate()

## Ids whose value changed since the last tick, in snapshot order; `seen` is
## updated in place. A field seen for the first time is only remembered.
static func _changed(seen: Dictionary, field: String, state: Dictionary) -> Array:
	var now: Variant = state.get(field)
	if not now is Dictionary: return NONE
	if not seen.has(field):
		_track_field(seen, field, now)
		return NONE
	var before: Dictionary = seen[field]
	var changed: Array = NONE
	var unset: Variant = UNSET.get(field)
	for id: Variant in now:
		var value: Variant = _status(now[id]) if field == "props" else now[id]
		var was: Variant = before.get(id, unset)
		if was == value: continue
		if was != null:
			if changed.is_read_only(): changed = []
			changed.append(str(id))
			if field == "controls":
				# The water cue compares the new level with the one before.
				if not seen.has("previous_controls"): seen["previous_controls"] = {}
				seen.previous_controls[str(id)] = was
		before[id] = value
	return changed

## {item id: slot} for what each pip carries now (journey chapters only).
static func _carriers(state: Dictionary) -> Dictionary:
	var held := {}
	var players: Variant = state.get("players")
	if not players is Dictionary: return held
	for slot: Variant in players:
		var player: Variant = players[slot]
		if player is Dictionary and not str(player.get("carrying", "")).is_empty(): held[str(player.carrying)] = str(slot)
	return held

static func _status(prop: Variant) -> String:
	return str(prop.get("status", "")) if prop is Dictionary else str(prop)

## [opened, closed]: bridge ids that opened and closed since the last tick.
## A bridge missing from the memory counts as closed. Updates `seen`.
static func _bridge_changes(seen: Dictionary, state: Dictionary) -> Array:
	var bridges: Variant = state.get("bridges")
	if not bridges is Dictionary: return NO_TURNS
	if not seen.has("bridges"): seen["bridges"] = {}
	var before: Dictionary = seen.bridges
	var opened: Array = NONE
	var closed: Array = NONE
	for id: Variant in bridges:
		var open := bool(bridges[id])
		if open == bool(before.get(id, false)):
			before[id] = open
			continue
		if open:
			if opened.is_read_only(): opened = []
			opened.append(str(id))
		elif before.has(id):
			if closed.is_read_only(): closed = []
			closed.append(str(id))
		before[id] = open
	return NO_TURNS if opened.is_empty() and closed.is_empty() else [opened, closed]

## [lowered, raised]: ramps (kit/ramp_rules.gd) that lay down or stood up
## since the last tick. Ramps first seen are only remembered. Updates `seen`.
static func _ramp_changes(chapter_key: String, seen: Dictionary, state: Dictionary) -> Array:
	var now := _ramp_poses(chapter_key, state)
	if now.is_empty(): return NO_TURNS
	if not seen.has("ramps"):
		seen["ramps"] = now
		return NO_TURNS
	var before: Dictionary = seen.ramps
	var lowered: Array = NONE
	var raised: Array = NONE
	for id: String in now:
		if not before.has(id) or bool(before[id]) == bool(now[id]): continue
		if now[id]:
			if lowered.is_read_only(): lowered = []
			lowered.append(id)
		else:
			if raised.is_read_only(): raised = []
			raised.append(id)
	seen["ramps"] = now
	return NO_TURNS if lowered.is_empty() and raised.is_empty() else [lowered, raised]

## How the chapter's ramps lie in `state`; {} for a chapter with none or
## where ramps are no big change (kit/big_change.gd). The chapter's
## definition and water are read once per key.
static func _ramp_poses(chapter_key: String, state: Dictionary) -> Dictionary:
	if not RampRules.knows(chapter_key):
		var chapter := Index.data(chapter_key)
		var path := str(chapter.get("water", "")) if BigChange.is_big("ramp", chapter_key) else ""
		if path.is_empty(): RampRules.learn(chapter_key, NO_TABLE, NO_TABLE)
		else: RampRules.learn(chapter_key, Registry.definition(chapter_key), LazyScripts.fetch(path).DATA)
	return RampRules.poses(chapter_key, state)

## Chapter -> stage -> {"joined": {control: what it shares with the others that change with it}, "decks": {stop: its platform}}.
static var _shared: Dictionary = {}

## What the pieces of the snapshot's stage share, read from the definition once per chapter.
static func _shared_pieces(chapter_key: String, state: Dictionary) -> Dictionary:
	if not _shared.has(chapter_key):
		var stages := {}
		for stage: Dictionary in Registry.definition(chapter_key).get("stages", []):
			var found := {"joined": {}, "decks": {}}
			for control: Dictionary in stage.get("controls", []):
				if control.has("joined"): found.joined[str(control.id)] = str(control.joined)
			for platform: Dictionary in stage.get("platforms", []):
				for stop: Variant in platform.stops: found.decks[str(stop)] = str(platform.id)
			stages[str(stage.id)] = found
		_shared[chapter_key] = stages
	return _shared[chapter_key].get(str(state.get("stage_id", "")), {"joined": NO_TABLE, "decks": NO_TABLE})

## The memory spirit fell further since the last tick than any walk can
## (DROP_FALL_CM): the drop its engine plays only for the live spirit. Going
## down with a platform is a ride, no drop.
static func _ghost_dropped(chapter_key: String, seen: Dictionary, state: Dictionary) -> bool:
	var players: Variant = state.get("players")
	if not players is Dictionary: return false
	if not seen.has("ghost_stood"): seen["ghost_stood"] = {}
	var before: Dictionary = seen.ghost_stood
	var dropped := false
	for slot: Variant in players:
		var player: Variant = players[slot]
		if not _ghost(player): continue
		var height := int(player.get("height", 0))
		var floor_id := str(player.get("surface_id", ""))
		if before.has(slot) and int(before[slot][0]) > height + DROP_FALL_CM:
			var decks: Dictionary = _shared_pieces(chapter_key, state).decks
			dropped = dropped or not decks.has(floor_id) or decks[floor_id] != decks.get(before[slot][1])
		before[slot] = [height, floor_id]
	return dropped

static func _ghost(player: Variant) -> bool:
	return player is Dictionary and bool(player.get("ghost", false))

static func _is_ghost(state: Dictionary, slot: String) -> bool:
	return _ghost(state.get("players", {}).get(slot))
