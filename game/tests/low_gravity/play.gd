extends RefCounted
## Plays the low gravity test level by hand: walking, jumping and pressing through the engine, as a player's stick and
## buttons do, and the whole witness route turn by turn. Shared by the suite, the search and the capture rig.
const Simulation = preload("res://core/journey/simulation.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const Level = preload("res://tests/low_gravity/level.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const RULES := 20

var sim: Simulation
## Every input given, for the capture rig.
var inputs: Array = []

static func turn(level: Dictionary, turns: Array = [], players: Dictionary = {}) -> RefCounted:
	var play: RefCounted = load("res://tests/low_gravity/play.gd").new()
	var checkpoint := Catalog.initial_checkpoint(level)
	for slot: String in players: checkpoint.players[slot] = players[slot]
	play.sim = Simulation.new()
	play.sim.simulation_version = RULES
	play.sim.packed_recordings = true
	play.sim._reset_trusted(level, Level.STAGE, checkpoint, {} if turns.is_empty() else turns.back(), "a" if turns.is_empty() else "b", turns.slice(0, maxi(0, turns.size() - 1)))
	return play

func me() -> Dictionary: return sim._players[sim.active_slot]
func friend() -> Dictionary: return sim._players[sim.memory_slot]

func give(input: Dictionary) -> void:
	inputs.append(input)
	sim.step(input)

func idle(ticks: int) -> void:
	for _tick in range(ticks): give({})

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
func go(to: Vector2, near: float = 5.0, limit: int = 400) -> bool:
	for _tick in range(limit):
		if _off(to) <= near or sim.finished: break
		give(_aim(to, 24.0))
	return _off(to) <= near

## Presses Jump and steers to come down at `to`: the surface it lands on ("" if it never does).
func jump(to: Vector2, late: int = 0) -> String:
	give({"jump": true}.merged(_aim(to, 60.0)))
	for tick in range(240):
		if not me().has("air") or sim.finished: break
		give(_aim(to, 60.0) if tick >= late else {})
	return str(me().surface_id)

## The witness: turn 1 the first pip fetches the parcel and stands at the cliff's foot; turn 2 the second jumps up off its
## head, gives it time to get on the rock and winds it up; turn 3 the first rides up, throws the parcel, jumps after it and
## catches it, and the second is over there with it. {turns: the records, plays: one player per turn, ok, note}.
static func witness(level: Dictionary) -> Dictionary:
	var notes: Array = []
	var a := turn(level)
	a.go(Vector2(-600, 290))
	notes.append("crate " + a.jump(Vector2(-540, 380)))
	notes.append("tree " + a.jump(Vector2(-640, 440)))
	notes.append("down " + a.jump(Vector2(-470, 230)))
	a.go(Vector2(-440, 175))
	a.press()
	notes.append("a holds %s" % a.sim.holds_item(a.sim.active_slot))
	a.go(Vector2(-60, 100))
	a.idle(200)
	var one: Dictionary = a.sim.export_recording()
	var b := turn(level, [one])
	notes.append("porch " + b.jump(Vector2(-720, 20)))
	b.go(Vector2(-700, 130))
	b.go(Vector2(-160, 230))
	b.until(int(one.duration_ticks) - 170)
	notes.append("head " + b.jump(Vector2(-60, 100)))
	b.idle(4)
	notes.append("shelf " + b.jump(Vector2(-60, 5)))
	b.idle(120)
	b.go(Vector2(0, -50))
	b.idle(230)
	b.go(Vector2(210, -60))
	b.idle(4)
	notes.append("over " + b.jump(Vector2(600, -100)))
	b.go(Vector2(Level.GOAL[0] + 30, Level.GOAL[1]))
	b.idle(10)
	var two: Dictionary = b.sim.export_recording()
	var c := turn(level, [one, two])
	c.go(Vector2(40, 140))
	c.go(Vector2(180, 140))
	notes.append("c on " + str(c.me().surface_id))
	for _tick in range(500):
		if int(LowGravity.actual(c.sim, c.sim.active_slot).y) >= Level.SHELF: break
		c.idle(1)
	c.go(Vector2(215, 10))
	c.press()
	notes.append("c over " + c.jump(Vector2(570, 40)))
	c.idle(120)
	notes.append("c holds %s" % c.sim.holds_item(c.sim.active_slot))
	var stand := Vector2.ZERO
	for spot: Dictionary in level.item_spots:
		if str(spot.id) == "lookout-goal-pedestal": stand = Vector2(spot.position_cm[0], spot.position_cm[1])
	c.go(stand + Vector2(-46, 0))
	c.press()
	c.go(Vector2(Level.GOAL[0] - 30, Level.GOAL[1]))
	c.idle(20)
	return {"turns": [one, two, c.sim.export_recording()], "plays": [a, b, c], "notes": notes}
