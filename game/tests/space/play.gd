extends RefCounted
## Plays a space level (content/space/levels.gd) through the engine as a stick and two buttons do. A level's ROUTE is a
## list of steps a turn:
##   ["walk", [x, z]]                     straight there
##   ["jump", [x, z], "what it lands on"] presses Jump and steers down onto the spot; the last part is checked: a floor's id,
##                                        "on:p0" or "on:p1", or a prop's kind
##   ["tap"]                              the action button (pick up, put down, throw, pull)
##   ["wait", ticks]                      30 a second
##   ["before_end", ticks]                waits until that long before the turn played back is over
##   ["until_held"]                       waits until it holds something (a catch)
##   ["until_height", cm]                 waits until it stands that high (a ride)
##   ["until_x", cm]                      waits until it is carried past that x, whichever way it is going
##   ["until_deck", platform id, cm]      waits until that platform's west edge passes that x
## Used by the witness (tests/chapter_witness.gd), the checks and the capture rig.
const LowGravity = preload("res://core/physical/low_gravity.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Space = preload("res://content/space/levels.gd")

var sim: RefCounted

## A turn on `stage_id` from `checkpoint` ({}: the level's start), over `turns`; `players` puts pips elsewhere,
## `level` is the level with something changed.
static func turn(key: String, stage_id: String = "", turns: Array = [], checkpoint: Dictionary = {}, players: Dictionary = {}, level: Dictionary = {}) -> RefCounted:
	if level.is_empty(): level = Registry.definition(key)
	if checkpoint.is_empty(): checkpoint = Registry.initial_checkpoint(key)
	for slot: String in players: checkpoint.players[slot] = players[slot]
	var play: RefCounted = load("res://tests/space/play.gd").new()
	play.sim = Registry.simulation_script(key).new()
	play.sim.packed_recordings = true
	play.sim.simulation_version = Registry.preferred_rules(key)
	play.sim._reset_trusted(level, stage_id if not stage_id.is_empty() else str(level.stages[0].id), checkpoint, {} if turns.is_empty() else turns.back(), "a" if turns.is_empty() else "b", turns.slice(0, maxi(0, turns.size() - 1)))
	return play

## Plays `list` on `on`; why a step could not be played, or "".
static func steps(on: RefCounted, list: Array) -> String:
	var play: RefCounted = load("res://tests/space/play.gd").new()
	play.sim = on
	return play.follow(list)

func follow(list: Array) -> String:
	for index in range(list.size()):
		var step: Array = list[index]
		if sim.finished: return ""
		var problem := ""
		match str(step[0]):
			"walk":
				if not go(_point(step[1])): problem = "stopped"
			"jump":
				var landed: String = jump(_point(step[1]))
				var wanted := str(step[2]) if step.size() > 2 else landed
				if landed != wanted and not landed.begins_with("on:scenery-%s-" % wanted): problem = "came down on '%s'" % landed
			"tap": press()
			"wait": idle(int(step[1]))
			"before_end": until(int(sim._prior.get("duration_ticks", 0)) - int(step[1]))
			"until_height":
				for _tick in range(900):
					if int(LowGravity.actual(sim, sim.active_slot).y) >= int(step[1]) or sim.finished: break
					idle(1)
				if not sim.finished and int(LowGravity.actual(sim, sim.active_slot).y) < int(step[1]): problem = "never got that high"
			"until_x":
				var side := signi(int(LowGravity.actual(sim, sim.active_slot).x) - int(step[1]))
				if not wait_for(func() -> bool: return signi(int(LowGravity.actual(sim, sim.active_slot).x) - int(step[1])) != side): problem = "was never carried there"
			"until_deck":
				var side := signi(deck_x(str(step[1])) - int(step[2]))
				if not wait_for(func() -> bool: return signi(deck_x(str(step[1])) - int(step[2])) != side): problem = "never came by"
			"until_held":
				for _tick in range(900):
					if sim.holds_item(sim.active_slot) or sim.finished: break
					idle(1)
				if not sim.finished and not sim.holds_item(sim.active_slot): problem = "never caught it"
			"expect":
				var wanted: Dictionary = step[1]
				if wanted.has("open") and not bool(sim._routes.get(str(wanted.open), false)): problem = "is not so: the crossing is shut"
				if wanted.has("mine") and not str(me().surface_id).begins_with(str(wanted.mine)): problem = "is not so"
				if wanted.has("friend") and not str(friend().surface_id).begins_with(str(wanted.friend)): problem = "is not so: the friend is on '%s'" % friend().surface_id
			_: problem = "is no step"
		if not problem.is_empty(): return "step %d %s %s, at %s on '%s'" % [index + 1, JSON.stringify(step), problem, LowGravity.actual(sim, sim.active_slot), me().surface_id]
	return ""

static func _point(at: Array) -> Vector2: return Vector2(float(at[0]), float(at[1]))

func me() -> Dictionary: return sim._players[sim.active_slot]
func friend() -> Dictionary: return sim._players[sim.memory_slot]
func give(input: Dictionary) -> void: sim.step(input)

func idle(ticks: int) -> void:
	for _tick in range(ticks): give({})

## Stands still until `there` says so: whether it did in half a minute.
func wait_for(there: Callable) -> bool:
	for _tick in range(900):
		if there.call() or sim.finished: return true
		give({})
	return false

## Where platform `id`'s west edge is this tick (cm).
func deck_x(id: String) -> int:
	for entry: Array in sim._platforms:
		if str(entry[0].id) != id: continue
		for stop: Dictionary in entry[1]:
			if bool(sim._routes.get(str(stop.id), false)): return int(sim._deck_now(entry, stop)[0])
	return 0

func until(tick: int) -> void: idle(tick - int(sim.tick))

func press() -> void:
	give({"interact": true})
	give({})

func _aim(to: Vector2, reach: float) -> Dictionary:
	var at := LowGravity.actual(sim, sim.active_slot)
	var way := ((to - Vector2(at.x, at.z)) / reach).limit_length(1.0)
	return {"move_x": snappedf(way.x, 0.01), "move_z": snappedf(way.y, 0.01)}

func _off(to: Vector2) -> float:
	var at := LowGravity.actual(sim, sim.active_slot)
	return Vector2(at.x, at.z).distance_to(to)

## Walks straight to `to`: whether it got there.
func go(to: Vector2, near: float = 5.0, limit: int = 500) -> bool:
	for _tick in range(limit):
		if _off(to) <= near or sim.finished: break
		give(_aim(to, 24.0))
	return _off(to) <= near or sim.finished

## Presses Jump and steers to come down at `to`: the surface it lands on ("" if it never does).
func jump(to: Vector2, late: int = 0) -> String:
	give({"jump": true}.merged(_aim(to, 60.0)))
	for tick in range(240):
		if not me().has("air") or sim.finished: break
		give(_aim(to, 60.0) if tick >= late else {})
	return str(me().surface_id)
