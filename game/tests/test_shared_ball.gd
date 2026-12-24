extends SceneTree
## The shared ball (core/physical/runtime.gd _shared_ball, rules 21): one ball
## in the one world that both pips push.
## - 21 is 18 with the ball: a level with a ball pins it, one without keeps 18,
##   and the ball plays only on its own rules;
## - the friend's replay pushes the ball as it pushed it in its own turn: with
##   the live pip idle the ball takes the same path, tick by tick;
## - a third turn starts with the ball where the second left it, and the first
##   turn's pushes never act again;
## - on a tick both push, p0's push lands first and p1 pushes from there;
## - the ball fits its cradle in any turn, and a ball home stage ends only with
##   it in and both pips on the cradle's floor;
## - every holder (each ball pad, A House for Two's too, and the cradle) catches
##   a ball pushed close and eases it to its centre, the pip pushing it in is
##   stopped against it, and a fresh push rolls it off and clear;
## - a crossing that shuts under the ball rolls it off to a bank, and a stage's
##   end keeps no crossing for the ball;
## - a turn plays the same from its kept start world and from the turn before
##   played again.
const Registry = preload("res://services/chapter_registry.gd")
const Cooperative = preload("res://core/cooperative/simulation.gd")
const Catalog = preload("res://core/cooperative/stage_catalog.gd")
const OpenControls = preload("res://core/physical/open_controls.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const Canonical = preload("res://core/v2/canonical.gd")
const KEY := "rolling-home@2"
const BALL := "round-ball"
const EAST := {"move_x": 1.0, "move_z": 0.0}
const SOUTH := {"move_x": 0.0, "move_z": -1.0}
const IDLE := {}
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_numbers()
	_replay_pushes_as_it_pushed()
	_carried_over()
	_same_tick()
	_ball_home()
	_pad_snap_and_push_off()
	_cradle_snap_and_push_off()
	_caught_on_the_way_in()
	_house_pads_hold()
	_rolls_off_a_shut_crossing()
	_nothing_kept_for_the_ball()
	_kept_or_played()
	print("SHARED BALL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
		print("FAIL: " + message)
	return ok

func _numbers() -> void:
	var level := Registry.definition(KEY)
	_check(OpenControls.SHARED_BALL_RULES == [21, 26] and 21 in OpenControls.OPEN_TURNS_RULES and 21 not in OpenControls.TIDE_RULES and OpenTurns.rules(21), "21, and 26 where pips bonk, is open turns with the shared ball, without the tide")
	_check(int(level.simulation_version) == 21 and int(Registry.definition("a-house-for-two@2").simulation_version) == 21 and int(Registry.definition("high-and-low@2").simulation_version) == 18, "A level with a ball pins 21 on open turns, one without keeps 18")
	_check(not Cooperative.rules_allowed(level, 18), "The shared ball plays only on its own rules")
	_check(Cooperative._record_version({"simulation_version": 21.0}) == 21, "A record names the shared ball rules, JSON floats included")

## The first stage's opening with the pips and the ball placed for a test.
## Turns played from it are checked by the engine itself (_reset_trusted).
func _placed(players: Dictionary, ball: Array, stage_index: int = 0, key: String = KEY) -> Dictionary:
	var level := Registry.definition(key)
	var checkpoint: Dictionary = Catalog.initial_checkpoint(level)
	checkpoint.stage_index = stage_index
	checkpoint.next_stage_id = level.stages[stage_index].id
	for slot: String in players:
		checkpoint.players[slot] = {"x": players[slot][0], "z": players[slot][1], "height": 0, "surface_id": players[slot][2]}
	checkpoint.mechanisms.props[str(level.props[0].id)].merge({"x": ball[0], "z": ball[1], "surface_id": ball[2]}, true)
	checkpoint.checkpoint_hash = Catalog.checkpoint_hash(checkpoint)
	return checkpoint

## One turn from `checkpoint` playing `inputs`, over `memory` (a turn) and
## `chain` (the turns before it); returns {sim, path (the ball each tick), record}.
func _turn(checkpoint: Dictionary, inputs: Array, memory: Dictionary = {}, chain: Array = [], key: String = KEY) -> Dictionary:
	var level := Registry.definition(key)
	var id := str(level.props[0].id)
	var sim := Cooperative.new()
	sim.simulation_version = 21
	var stage_id := str(checkpoint.next_stage_id)
	sim._reset_trusted(level, stage_id, checkpoint, memory, "a" if memory.is_empty() else "b", chain)
	var path: Array = []
	for input: Dictionary in inputs:
		sim._tick(input)
		var ball: Dictionary = sim._mechanisms.props[id]
		path.append([int(ball.x), int(ball.z), str(ball.status), str(ball.surface_id)])
	return {"sim": sim, "path": path, "record": sim.export_recording()}

func _repeat(input: Dictionary, count: int) -> Array:
	var result: Array = []
	for _i in range(count): result.append(input)
	return result

## With the live pip standing still, the friend's replay pushes the ball
## exactly as it did when it was the live pip.
func _replay_pushes_as_it_pushed() -> void:
	var opening := _placed({"p0": [-540, 0, "shore"], "p1": [-528, 160, "shore"]}, [-500, 0, "shore"])
	var first := _turn(opening, _repeat(EAST, 20) + _repeat(IDLE, 5))
	var moved: Array = first.path
	_check(int(moved[-1][0]) > -500 + 100, "The first turn rolled the ball east (%s)" % [moved[-1]])
	var second := _turn(opening, _repeat(IDLE, 25), first.record)
	_check(Canonical.same(second.path, moved), "With the live pip still, the replay rolls the ball on the same path, tick by tick")
	_check(Vector2i(second.sim._players.p0.x, second.sim._players.p0.z) == Vector2i(first.sim._players.p0.x, first.sim._players.p0.z), "The replay walks where it walked")

## A third turn takes over where the first ended, in the second turn's world:
## the ball stays where the first turn's replay rolled it, and with both
## turns as long the replay is over, so nobody pushes it again.
func _carried_over() -> void:
	var opening := _placed({"p0": [-540, 0, "shore"], "p1": [-528, 160, "shore"]}, [-500, 0, "shore"])
	var first := _turn(opening, _repeat(EAST, 20))
	var second := _turn(opening, _repeat(IDLE, 20), first.record)
	var third := _turn(opening, _repeat(IDLE, 20), second.record, [first.record])
	var rolled: Array = second.path[-1]
	_check(int(rolled[0]) > -500, "In the second turn the first turn's replay rolls the ball")
	_check(third.sim.handoff_tick == 20 and third.sim.replay_ticks() == 0 and third.path.all(func(at: Array) -> bool: return Canonical.same(at, rolled)), "The third turn starts with the ball where the second left it, and nobody pushes it again")

## Both push on one tick: p0 (the friend's replay here) rolls the ball east
## first, into p1's reach, and p1 (live) then pushes it south from there. Had
## p1 gone first it would not have touched the ball (32 cm off to the east).
func _same_tick() -> void:
	var opening := _placed({"p0": [-433, 0, "shore"], "p1": [-368, 26, "shore"]}, [-400, 0, "shore"])
	var first := _turn(opening, [EAST])
	_check(Canonical.same(first.path[0], [-393, 0, "free", "shore"]), "p0 alone rolls the ball 7 cm east (%s)" % [first.path[0]])
	var alone := _turn(opening, [SOUTH], _turn(opening, [IDLE]).record)
	_check(Canonical.same(alone.path[0], [-400, 0, "free", "shore"]), "The live pip alone, 32 cm east of it, does not touch the ball")
	var both := _turn(opening, [SOUTH], first.record)
	_check(Canonical.same(both.path[0], [-393, -2, "free", "shore"]), "On one tick p0's push lands first and p1 pushes from there (%s)" % [both.path[0]])

## Bring It Home: the ball fits its cradle in a first turn too, and the stage
## ends only with it in and both pips on the cradle's floor.
func _ball_home() -> void:
	var level := Registry.definition(KEY)
	var cradle: Dictionary = level.stages[1].goal
	var at := int(cradle.position_cm[0])
	# The cradle has a bell beside it: each pip ends on its half of the bell's plate (p0 west of its middle, p1 east).
	var bell: Dictionary = level.stages[1].bell
	var bell_x := int(bell.position_cm[0])
	var bell_z := int(bell.position_cm[1])
	var near := _placed({"p0": [at - 100, 0, "home"], "p1": [bell_x + 16, bell_z, "home"]}, [at - 60, 0, "home"], 1)
	# p0 rolls the ball in (the cradle catches it and eases it to its centre while p0 pushes on against it), then walks back west and north onto its half of the plate.
	var to_bell := _repeat(EAST, 4) + _repeat({"move_x": -1.0, "move_z": 0.0}, ceili(float(at - 68 - bell_x) / 8.0)) + _repeat({"move_x": 0.0, "move_z": 1.0}, bell_z / 8)
	var first := _turn(near, to_bell)
	_check(str(first.path[-1][2]) == "fitted" and int(first.path[-1][0]) == at and not first.sim._objective and not first.sim.complete, "A first turn rolls the ball into its cradle, where it snaps in, and cannot end the stage")
	var second := _turn(near, _repeat(IDLE, to_bell.size() + 2), first.record)
	_check(second.sim.complete and str(second.sim._mechanisms.props[BALL].socket_id) == str(cradle.id), "The next turn ends the stage: the ball is in and both pips are home")
	var away := near.duplicate(true)
	away.players.p1 = {"x": 900, "z": 160, "height": 0, "surface_id": "far-bank"}
	away.checkpoint_hash = Catalog.checkpoint_hash(away)
	var lone := _turn(away, _repeat(EAST, 4))
	var waiting := _turn(away, _repeat(IDLE, 20), lone.record)
	_check(str(waiting.path[-1][2]) == "fitted" and not waiting.sim.complete, "With one pip off the cradle's floor the ball home does not end the stage (%s)" % [waiting.path[-1]])

## A ball pad settles a ball rolled onto it to its centre, and the pad counts
## as pressed; a pip can then push the ball off again, and the pad lets go.
func _pad_snap_and_push_off() -> void:
	var level := Registry.definition(KEY)
	var pad: Dictionary = level.stages[0].ball_pads[0]
	var centre := Vector2i(int(pad.position_cm[0]), int(pad.position_cm[1]))
	var north := {"move_x": 0.0, "move_z": 1.0}
	# The ball starts 20 cm off the centre with nobody near: it settles to the centre.
	var opening := _placed({"p0": [-540, 0, "shore"], "p1": [-528, 160, "shore"]}, [centre.x, centre.y + 20, "middle"])
	var rest := _turn(opening, _repeat(IDLE, 10))
	_check(Vector2i(int(rest.path[-1][0]), int(rest.path[-1][1])) == centre and rest.sim._ball_at(pad, BALL), "A ball left on a ball pad settles to its centre and the pad is pressed (%s)" % [rest.path[-1]])
	# A pip walks into the settled ball from the south and keeps pushing north: the ball leaves the pad.
	var pushed := _placed({"p0": [centre.x, centre.y - 70, "middle"], "p1": [-528, 160, "shore"]}, [centre.x, centre.y, "middle"])
	var off := _turn(pushed, _repeat(north, 30))
	var gone: Array = off.path[-1]
	_check(Vector2i(int(gone[0]), int(gone[1])).distance_to(centre) > float(pad.radius_cm) and not off.sim._ball_at(pad, BALL), "A pip pushes a settled ball off its pad and the pad releases (%s)" % [gone])
	# A pip that stops pushing before the ball is clear lets it settle back.
	var back := _turn(pushed, _repeat(north, 8) + _repeat({"move_x": 0.0, "move_z": -1.0}, 8) + _repeat(IDLE, 20))
	_check(Vector2i(int(back.path[-1][0]), int(back.path[-1][1])) == centre, "A ball pushed only partway off settles back on the pad (%s)" % [back.path[-1]])

## The same for the cradle, a ball pad too: the ball snaps in (fitted) and a pip pushes it out again.
func _cradle_snap_and_push_off() -> void:
	var level := Registry.definition(KEY)
	var cradle: Dictionary = level.stages[1].goal
	var at := Vector2i(int(cradle.position_cm[0]), int(cradle.position_cm[1]))
	var north := {"move_x": 0.0, "move_z": 1.0}
	var start := _placed({"p0": [at.x, at.y - 70, "home"], "p1": [at.x + 100, 150, "home"]}, [at.x + 20, at.y, "home"], 1)
	var in_it := _turn(start, _repeat(IDLE, 6))
	_check(str(in_it.path[-1][2]) == "fitted" and Vector2i(int(in_it.path[-1][0]), int(in_it.path[-1][1])) == at, "A ball rolled onto the cradle snaps to its centre (%s)" % [in_it.path[-1]])
	var out := _turn(start, _repeat(IDLE, 6) + _repeat(north, 30))
	_check(str(out.path[-1][2]) == "free" and not out.sim._ball_at(cradle, BALL) and out.sim._mechanisms.props[BALL].socket_id == "", "A pip pushes the snapped ball out of the cradle: it is free and the cradle empty (%s)" % [out.path[-1]])

## A pip pushing the ball east at the heavy pad keeps pushing: the pad catches the
## ball, eases it to its centre and the pip stops against it. Let go, push again,
## and the ball rolls off the pad and on east, clear of it, with no snap back.
func _caught_on_the_way_in() -> void:
	var pad: Dictionary = Registry.definition(KEY).stages[0].ball_pads[0]
	var centre := Vector2i(int(pad.position_cm[0]), int(pad.position_cm[1]))
	# The ball on the shore bridge's middle end, the pip behind it; the bridge is open while p1 holds the shore step.
	var step: Dictionary = Registry.definition(KEY).stages[0].pressure_pads[0]
	var opening := _placed({"p0": [-150, 0, "shore-middle"], "p1": [int(step.position_cm[0]), int(step.position_cm[1]), "shore"]}, [-118, 0, "shore-middle"])
	var pushing := _turn(opening, _repeat(EAST, 40))
	var sim: RefCounted = pushing.sim
	var held: Array = pushing.path[-1]
	_check(Vector2i(int(held[0]), int(held[1])) == centre and sim._ball_at(pad, BALL), "A ball pushed onto the heavy pad is caught and eases to its centre while the pip pushes on (%s)" % [held])
	_check(int(sim._players.p0.x) < centre.x - 20, "The pip pushing it in stops against the caught ball (%s)" % [sim._players.p0.x])
	# The same from the south: caught on the way in, then a fresh push north rolls it off and clear.
	var north := {"move_x": 0.0, "move_z": 1.0}
	var below := _placed({"p0": [centre.x, centre.y - 112, "middle"], "p1": [-528, 160, "shore"]}, [centre.x, centre.y - 80, "middle"])
	var caught := _turn(below, _repeat(north, 30))
	_check(Vector2i(int(caught.path[-1][0]), int(caught.path[-1][1])) == centre, "Pushed in from the south, the pad catches the ball at its centre (%s)" % [caught.path[-1]])
	var again := _turn(below, _repeat(north, 30) + _repeat(IDLE, 2) + _repeat(north, 20) + _repeat(IDLE, 20))
	var off: Array = again.path[-1]
	_check(int(off[1]) > centre.y + 56 and not again.sim._ball_at(pad, BALL), "A fresh push rolls the ball off the pad and clear of it, and it does not snap back (%s)" % [off])

## A House for Two's ball pads hold the ball the same way: there is no per-level switch.
func _house_pads_hold() -> void:
	var house := "a-house-for-two@2"
	var pad: Dictionary = Registry.definition(house).stages[0].ball_pads[0]
	var centre := Vector2i(int(pad.position_cm[0]), int(pad.position_cm[1]))
	var opening := _placed({"p0": [-528, -112, "foyer"], "p1": [-528, -200, "foyer"]}, [centre.x - 30, centre.y, "foyer"], 0, house)
	var rest := _turn(opening, _repeat(IDLE, 12), {}, [], house)
	_check(Vector2i(int(rest.path[-1][0]), int(rest.path[-1][1])) == centre, "A House for Two's entry weight eases a ball left close by to its centre (%s)" % [rest.path[-1]])

## The shore bridge shuts under the ball (nobody holds its step or pad): the ball rolls off to the nearer bank.
func _rolls_off_a_shut_crossing() -> void:
	var opening := _placed({"p0": [-540, 0, "shore"], "p1": [-528, 160, "shore"]}, [-200, 0, "shore-middle"])
	var shut := _turn(opening, _repeat(IDLE, 2))
	_check(str(shut.path[0][3]) == "shore" and int(shut.path[0][0]) <= -240 - 20, "A ball on a crossing that shut rolls off onto the nearer bank (%s)" % [shut.path[0]])

## A stage's end keeps only the crossings its gates hold then: none for the ball.
func _nothing_kept_for_the_ball() -> void:
	var bell: Dictionary = Registry.definition(KEY).stages[0].goal
	var at: Array = [int(bell.position_cm[0]), int(bell.position_cm[1]), "far-bank"]
	var opening := _placed({"p0": at, "p1": at}, [-160, 0, "shore-middle"])
	var first := _turn(opening, _repeat(IDLE, 3))
	var closing := _turn(opening, _repeat(IDLE, 5), first.record)
	var kept: Array = closing.sim._mechanisms.latched_bridges
	var ball: Dictionary = closing.sim._mechanisms.props[BALL]
	_check(closing.sim.complete and kept.is_empty() and str(ball.surface_id) in ["shore", "middle"], "The stage ends with no crossing kept for the ball, which rolled off its shut bridge (%s, %s)" % [kept, ball])

## A later turn plays the same from the start world kept when the turn
## before it was checked as from that turn played again.
func _kept_or_played() -> void:
	var opening := _placed({"p0": [-540, 0, "shore"], "p1": [-528, 150, "shore"]}, [-500, 0, "shore"])
	var first := _turn(opening, _repeat(EAST, 15) + _repeat(SOUTH, 5))
	MemoryTrace.clear()
	var proof: RefCounted = Cooperative._proof(21)
	var start: Dictionary = proof.turn_start(Registry.definition(KEY), opening, first.record, [])
	_check(not start.is_empty() and int(start.handoff_tick) == 0, "The first turn hands the second its start world")
	# The live pip comes down beside the ball's path and pushes it on east.
	var live := _repeat(SOUTH, 16) + _repeat(EAST, 20)
	var kept := _turn(opening, live, first.record)
	MemoryTrace.enabled = false
	var played := _turn(opening, live, first.record)
	MemoryTrace.enabled = true
	_check(int(kept.path[-1][0]) > int(first.path[-1][0]), "The live pip pushed the ball on after the replay did")
	_check(Canonical.same(kept.record, played.record) and Canonical.same(kept.path, played.path), "A turn plays the same from its kept start world and from the turn before played again")
