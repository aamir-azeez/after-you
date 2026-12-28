extends SceneTree
## Low gravity where bodies meet edges and each other (core/physical/low_gravity.gd), on the first space level with bare
## floors and crates set down beside it: a top is a landing or a wall, never something a pip sinks through.
const Play = preload("res://tests/space/play.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")
const Abilities = preload("res://core/physical/abilities.gd")
const Catalog = preload("res://services/ability_catalog.gd")
const Simulation = preload("res://core/journey/simulation.gd")
const KEY := "space-01@1"
## Where the bare floors begin, far from the level's own.
const X := 4000
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Registry.new_runs_bonk = true # A level of now, not a recorded one (tests/recorded_rules.gd).
	_ledges()
	_crates()
	_gaps()
	_bodies()
	_flown_into()
	_along_a_wall()
	_same_again()
	_let_go_again()
	_bumped_again()
	_any_way_again()
	_swapped()
	_full_hands()
	_off_a_friend()
	_mashed()
	_twice_in_a_row()
	_boosted_in_time()
	_no_end_in_the_air()
	_lower_down()
	_lifesaved()
	_thrown_at_a_wall()
	_thrown_from_the_foot_of_a_wall()
	print("LOW GRAVITY EDGES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A ledge as high as a jump, taken off for from every distance: on it, or down in front of it.
func _ledges() -> void:
	var furthest := 0
	for up: int in [100, 99, 98, 60]:
		for away in range(80, 290, 3):
			var play := _on([_floor("low", 0, 600, 0), _floor("ledge", 600, 900, up)], {"p0": _at(600 - away, "low")})
			play.give({"jump": true, "move_x": 1.0})
			var landed := _across(play, "a ledge %d cm up, from %d cm" % [up, away])
			_check(landed in ["low", "ledge"], "It lands before or on the ledge %d cm up from %d cm: '%s'" % [up, away, landed])
			if landed == "ledge" and up == 100: furthest = maxi(furthest, away)
	_check(furthest >= 200, "A ledge a metre up is reached from two metres away (%d cm)" % furthest)
	var over := _on([_floor("low", 0, 600, 0), _floor("ledge", 600, 900, 101)], {"p0": _at(450, "low")})
	over.give({"jump": true, "move_x": 1.0})
	_check(_across(over, "a ledge over a metre up") == "low", "A ledge a centimetre over the jump stays out of reach")

## Walking off a crate toward another as high: over to it, or down between them.
func _crates() -> void:
	var reached := 0
	for gap in range(8, 90, 2):
		var play := _on([_floor("ground", 0, 900, 0)], {"p0": _at(170, "on:one", 60)}, [_crate("one", 120, 220), _crate("two", 220 + gap, 320 + gap)])
		var landed := ""
		for _tick in range(20):
			play.give({"move_x": 1.0})
			if play.me().has("air") or str(play.me().surface_id) == "on:two": break
		landed = _across(play, "two crates %d cm apart" % gap)
		_check(landed in ["ground", "on:two"], "From crate to crate over %d cm it comes down on something: '%s'" % [gap, landed])
		if landed == "on:two": reached = maxi(reached, gap)
	_check(reached >= 30, "A gap of 30 cm between crates is walked off and over (%d cm)" % reached)

## Walking off a floor with a lower one in the gap: over to the far floor, or down into the gap.
func _gaps() -> void:
	for gap in range(18, 120, 2):
		for way: float in [1.0, 0.7]:
			var play := _on([_floor("near", 0, 300, 100), _floor("far", 300 + gap, 700, 100), _floor("ditch", 0, 700, 0)], {"p0": _at(250, "near", 100)})
			for _tick in range(20):
				play.give({"move_x": way, "move_z": 1.0 - way})
				if play.me().has("air"): break
			var landed := _across(play, "a gap of %d cm" % gap)
			_check(landed == "far" if gap <= 40 else landed in ["far", "ditch"], "Over a gap of %d cm it comes down on '%s'" % [gap, landed])

## Jumping at a friend from every distance: onto its head, or past it and clear of it, with no bonk and never back, however near
## they stood; what is still over it once down is eased out of it, never pushed off its feet.
func _bodies() -> void:
	var ends: Dictionary = {}
	for away in range(28, 420, 4):
		var play := _on([_floor("low", 0, 1200, 0)], {"p0": _at(500 - away, "low"), "p1": _at(500, "low")})
		play.give({"jump": true, "move_x": 1.0})
		var bonked := false
		var back := false
		var before := int(play.me().x)
		for tick in range(240):
			play.give({"move_x": 1.0} if play.me().has("air") else {})
			bonked = bonked or play.sim.snapshot().events.any(func(event: String) -> bool: return event.begins_with("bonk"))
			var now := int(play.me().x)
			back = back or now < before
			before = now
			if not play.me().has("air") or play.sim.finished: break
		_check(not back, "From %d cm nothing on its way turns it back" % away)
		var down := str(play.me().surface_id)
		for _tick in range(20):
			var clear := not LowGravity.passing(play.sim)
			play.idle(1)
			# Once it stands clear of its friend, walking on into it is a bonk like any other.
			bonked = bonked or not clear and play.sim.snapshot().events.any(func(event: String) -> bool: return event.begins_with("bonk"))
		_check(not bonked, "And there is no bonk from %d cm" % away)
		var apart := absi(int(play.me().x) - X - 500)
		_check(str(play.me().surface_id) == down and (down == "on:p1" or down == "low" and apart >= PipContact.BODY_CM), "From %d cm it comes down on its friend's head or clear of it: '%s' at %d" % [away, down, apart])
		ends["head" if down == "on:p1" else "before" if before < X + 500 else "after"] = true
	_check(ends.has("head") and ends.size() >= 2, "Some jumps end on a friend's head, some beside it: %s" % [ends.keys()])

## The friend's replay flies on wherever the live pip is, in the air too, and the live pip is out of its way after.
func _flown_into() -> void:
	var floors := [_floor("ground", 0, 1200, 0)]
	var crates := [_crate("one", 440, 520)]
	var pips := {"p0": _at(200, "ground"), "p1": _at(480, "ground", 0, 350)}
	var first := _on(floors, pips, crates)
	first.idle(200)
	first.give({"jump": true, "move_x": 0.8})
	for _tick in range(110): first.give({"move_x": 0.8} if first.me().has("air") else {})
	var one: Dictionary = first.sim.export_recording()
	for at: int in [330, 420, 480, 590]:
		for hops: bool in [false, true]:
			# The live pip stands (or hops on the spot) where its friend comes by.
			var play := _on(floors, pips, crates, [one])
			if at == 480: play.jump(Vector2(X + at, 200))
			else:
				play.go(Vector2(X + at, 350))
				play.go(Vector2(X + at, 200))
			_check(absi(int(play.me().x) - X - at) < 12 and absi(int(play.me().z) - 200) < 12 and play.sim.tick < 190, "It stands in the way at %d: %s" % [at, play.me()])
			play.until(190)
			for tick in range(122): play.give({"jump": true} if hops and tick % 70 == 5 else {})
			_check(int(play.friend().x) == int(first.me().x) and str(play.friend().surface_id) == str(first.me().surface_id), "Its replay flies on past a pip at %d: %s, played %s" % [at, play.friend(), first.me()])
			_check(not play.sim.finished and (not LowGravity.abreast(play.sim) or not PipContact.near(play.me(), play.friend(), PipContact.BODY_CM)), "And the live pip is out of its way: %s, %s" % [play.me(), play.friend()])

## Met in the air by the live pip while it slides along a wall, the friend's replay still flies exactly as it was played, and nobody bonks.
func _along_a_wall() -> void:
	var floors := [_floor("low", 0, 1200, 0), {"id": "wall", "rect_cm": [X, 300, X + 1200, 400], "height_cm": 300}]
	var pips := {"p0": _at(420, "low", 0, 280), "p1": _at(800, "low", 0, 280)}
	var first := _on(floors, pips)
	first.idle(5)
	var one: Dictionary = first.sim.export_recording()
	# Turn 2's pip jumps along the wall, pressed against it all the way.
	var second := _on(floors, pips, [], [one])
	second.until(20)
	var went: Dictionary = {}
	for tick in range(90):
		second.give({"jump": true, "move_x": -0.7, "move_z": 0.7} if tick == 0 else {"move_x": -0.7, "move_z": 0.7} if second.me().has("air") else {})
		went[int(second.sim.tick)] = _place(second.me())
	var two: Dictionary = second.sim.export_recording()
	# Turn 3's pip, the one that moves first, jumps at it, early or late.
	for late in range(12):
		var third := _on(floors, pips, [], [one, two])
		_check(third.sim.active_slot == "p0" and str(third.friend().surface_id) == "low", "Turn 3 is the first pip's again")
		third.until(20 - int(third.sim.handoff_tick) + late)
		var strayed := ""
		var bonked := false
		for tick in range(80 - late):
			third.give({"jump": true, "move_x": 1.0} if tick == 0 else {"move_x": 1.0})
			bonked = bonked or LowGravity.flying(third.me()) and third.sim.snapshot().events.any(func(event: String) -> bool: return event.begins_with("bonk"))
			var at: int = third.sim.handoff_tick + third.sim.tick
			if strayed.is_empty() and _place(third.friend()) != went[at]: strayed = "at %d %s, played %s" % [at, _place(third.friend()), went[at]]
		_check(strayed.is_empty() and not bonked, "Met %d ticks after it, the friend flies on as it was played: %s" % [late, strayed])

static func _place(pip: Dictionary) -> Array:
	return [int(pip.x), int(pip.height), int(pip.z), str(pip.surface_id)]

## A jump goes down to a lower floor too: refused, and says so, with less time left than that landing takes. A jump that
## can only come back to its own floor needs no more than that.
func _lower_down() -> void:
	var needs := int(LowGravity.plan(Registry.definition(KEY), {}, []).ticks)
	var ditch := [_floor("high", 0, 200, 100), _floor("low", 0, 1200, 0)]
	var pips := {"p0": _at(180, "high", 100), "p1": _at(900, "low")}
	var free := _on(ditch, pips)
	free.give({"jump": true, "move_x": 1.0})
	var takes := 1 # The press's own tick.
	while free.me().has("air") and takes < 240:
		free.give({"move_x": 1.0})
		takes += 1
	_check(str(free.me().surface_id) == "low" and takes == LowGravity.longest_ticks(_on(ditch, pips).sim, "p0") and takes > needs + 6, "The jump down takes %d ticks, on its own floor %d" % [takes, needs])
	for left in range(needs, takes + 3):
		var play := _on(ditch, pips)
		play.until(int(play.sim.duration_limit()) - left)
		var late := LowGravity.jump_late(play.sim, "p0")
		play.give({"jump": true, "move_x": 1.0})
		_check(late == (left <= takes) and play.me().has("air") != late and ("jump_late:p0" in play.sim.snapshot().events) == late, "With %d ticks left a jump down is %s" % [left, "refused, and says so" if left <= takes else "taken"])
		for _tick in range(left - 1): play.give({} if late else {"move_x": 1.0})
		_check(play.sim.finished and play.sim.snapshot().drowned.is_empty() and str(play.me().surface_id) == ("high" if late else "low"), "And with %d the turn ends on the ground: %s" % [left, play.me()])
	# The lower floor too far away, or only under its own.
	for floors: Array in [[_floor("high", 0, 1200, 100), _floor("low", 1200, 1500, 0)], [_floor("high", 0, 1200, 100), _floor("low", 100, 1100, 0)]]:
		var near := _on(floors, {"p0": _at(300, "high", 100), "p1": _at(900, "high", 100)})
		near.until(int(near.sim.duration_limit()) - needs - 1)
		near.give({"jump": true, "move_x": 1.0})
		_check(near.me().has("air"), "A jump with no lower floor to reach is taken")
		for _tick in range(needs): near.give({"move_x": 1.0})
		_check(near.sim.finished and near.sim.snapshot().drowned.is_empty() and str(near.me().surface_id) == "high", "And lands in time: %s" % [near.me()])
	# Turn 2's refused press is refused as turn 3 plays it back, though not because of the clock alone.
	var first := _on(ditch, {"p0": _at(1100, "low"), "p1": _at(180, "high", 100)})
	first.idle(5)
	var one: Dictionary = first.sim.export_recording()
	var second := _on(ditch, {"p0": _at(1100, "low"), "p1": _at(180, "high", 100)}, [], [one])
	second.until(int(second.sim.duration_limit()) - needs - 5)
	second.give({"jump": true})
	_check(not second.me().has("air"), "Turn 2's press comes too late")
	second.idle(needs + 4)
	var third := _on(ditch, {"p0": _at(1100, "low"), "p1": _at(180, "high", 100)}, [], [one, second.sim.export_recording()])
	var hopped := false
	while not third.sim.finished and third.sim.tick < third.sim.replay_ticks():
		third.give({})
		hopped = hopped or third.friend().has("air")
	_check(not hopped, "And its replay stays down as well")

## A jump at its friend, drawn to its head or past it, goes just as far when it is played back, its friend gone from there.
func _same_again() -> void:
	for away: int in [70, 150, 300, 340, 370]:
		var pips := {"p0": _at(500 - away, "low"), "p1": _at(500, "low")}
		var first := _on([_floor("low", 0, 1200, 0)], pips)
		first.give({"jump": true, "move_x": 1.0})
		for _tick in range(120): first.give({"move_x": 1.0} if first.me().has("air") else {})
		var ended: Dictionary = first.me()
		if str(ended.surface_id) == "on:p1": continue
		# Turn 2 stands still until turn 1 is over and goes off; turn 3 plays turn 2 back.
		var second := _on([_floor("low", 0, 1200, 0)], pips, [], [first.sim.export_recording()])
		for _tick in range(125): second.give({"move_z": -1.0})
		_check(int(second.friend().x) == int(ended.x) and int(second.friend().height) == int(ended.height), "Played back from %d cm it ends at %s: %s" % [away, ended, second.friend()])

## A jump at its friend with the stick let go as it is pressed, or just before, or pressed just before a landing: every tick of it is
## the same played back, whether its friend still stands there or is gone.
func _let_go_again() -> void:
	for away in range(120, 261, 20):
		for side: int in [0, 15, 30]:
			for early: int in [0, 1, 2]:
				# Ten ticks' run is 76 cm, and a running jump comes down 376 cm on.
				for buffered: bool in [false, true]:
					var held: Array = _held(43 if buffered else 10, {"move_x": 1.0}) + _held(early, {}) + [{"jump": true}] + _held(60, {})
					if buffered: held[0] = {"jump": true, "move_x": 1.0}
					var pips := {"p0": _at(800 - away - (376 if buffered else 76), "low"), "p1": _at(800, "low", 0, 200 + side)}
					_plays_back([_floor("low", 0, 1200, 0)], pips, [], held, "%s %d cm off, %d to the side, let go %d ticks before" % ["Buffered" if buffered else "Pressed", away, side, early])

## Walking into its friend up on a crate, and on from there: the same played back.
func _bumped_again() -> void:
	var floors := [{"id": "ground", "rect_cm": [X - 1200, -1800, X + 2600, 2200], "height_cm": 0}]
	var crates := [_crate("one", 300, 700)]
	var pips := {"p0": _at(400, "on:one", 60), "p1": _at(560, "on:one", 60)}
	for pushes in range(10, 34, 3):
		for then: Dictionary in [{}, {"move_z": 1.0}, {"move_x": -1.0}, {"move_x": 0.6, "move_z": -0.8}]:
			_plays_back(floors, pips, crates, _held(pushes, {"move_x": 1.0}) + _held(40, then), "Pushed %d ticks into its friend on a crate, then %s" % [pushes, then])

## A pip running, jumping and stopping anyhow round its friend, on the floor and on crates: the same played back.
func _any_way_again() -> void:
	var dice := RandomNumberGenerator.new()
	var floors := [{"id": "ground", "rect_cm": [X - 1200, -1800, X + 2600, 2200], "height_cm": 0}]
	var crates := [_crate("one", 300, 460), _crate("two", 500, 800)]
	for turn in range(40):
		dice.seed = turn
		var up := turn % 2 == 1
		var pips := {"p0": _at(560, "on:two", 60) if up else _at(620, "ground", 0, 520), "p1": _at(690, "on:two", 60) if up else _at(780, "ground", 0, 520)}
		var held: Array = []
		while held.size() < 240:
			var way := Vector2.RIGHT.rotated(dice.randi_range(-1, 1) * PI / 5.0 + (PI if held.size() % 3 == 0 else 0.0)) if dice.randf() < 0.75 else Vector2.ZERO
			var stick := _held(dice.randi_range(1, 16), {"move_x": snappedf(way.x, 0.01), "move_z": snappedf(way.y, 0.01)})
			if dice.randf() < 0.45: stick[0] = stick[0].merged({"jump": true})
			held.append_array(stick)
		_plays_back(floors, pips, crates, held, "Anyhow, %d" % turn)

static func _held(ticks: int, input: Dictionary) -> Array:
	var held: Array = []
	for _tick in range(ticks): held.append(input)
	return held

## Plays `inputs` after a wait, and plays that turn back twice, its friend still there and gone by then: each tick is as it was played,
## up to where it gets on a head that isn't there, or the live pip gives way to it.
func _plays_back(floors: Array, pips: Dictionary, crates: Array, inputs: Array, label: String) -> void:
	const WAIT := 20
	var first := _on(floors, pips, crates)
	first.idle(WAIT)
	var played: Array = []
	var head := -1
	# A turn never ends in the air.
	while (played.size() < inputs.size() or first.me().has("air")) and not first.sim.finished:
		first.give(inputs[played.size()] if played.size() < inputs.size() else {})
		if head < 0 and "on_head:p0" in first.sim._events: head = played.size()
		played.append(_place(first.me()))
	_check(not first.sim.finished, "%s: the turn is played to its end" % label)
	var turn: Dictionary = first.sim.export_recording()
	for gone: bool in [false, true]:
		var second := _on(floors, pips, crates, [turn])
		var stood := _place(second.me())
		for tick in range(WAIT): second.give({"move_z": -1.0} if gone else {})
		for tick in range(played.size()):
			second.give({"move_z": -1.0} if gone else {})
			if gone and tick == head or not gone and _place(second.me()) != stood: break
			var now := _place(second.friend())
			if now == played[tick]: continue
			_check(false, "%s, its friend %s: %d ticks in it is at %s, played %s" % [label, "gone" if gone else "there", tick, now, played[tick]])
			break
		_check(not second.sim.finished, "%s: it is played back to its end" % label)

## A swap with one pip on the other's head: it stands on the other's head after it too.
func _swapped() -> void:
	var pips := {"p0": _at(300, "low"), "p1": _at(360, "low")}
	var floors := [_floor("low", 0, 1200, 0)]
	var first := _on(floors, pips)
	first.give({Abilities.WORN: {"id": Catalog.SWAP, "level": 3}})
	first.give({Abilities.USE: []})
	_check(bool(first.sim._abilities.p0.armed), "The first pip arms a swap")
	first.idle(100)
	var second := _on(floors, pips, [], [first.sim.export_recording()])
	_check(second.jump(Vector2(X + 300, 200)) == "on:p0", "The second gets on its head: %s" % [second.me()])
	second.until(second.sim.replay_ticks())
	_check("swapped" in second.sim.snapshot().events, "The swap fires at the hand-off")
	second.idle(1)
	_check(str(second.friend().surface_id) == "on:p1" and int(second.friend().height) == LowGravity.HEAD_CM and int(second.me().height) == 0, "Now the first stands on the second's head: %s on %s" % [second.friend(), second.me()])
	second.give({"move_x": 1.0})
	second.give({"move_x": 1.0})
	_check(int(second.friend().x) - int(second.me().x) == int(second.friend().off[0]), "And is carried along")

## Stepping off a floor onto the friend's head: empty hands land there and ride the friend's jump, full hands slip down
## beside it, live and played back.
func _full_hands() -> void:
	var floors := [_floor("low", 0, 1200, 0), _floor("high", 0, 200, 100)]
	var rides := 0
	for x in range(230, 420, 6):
		var pips := {"p0": _at(170, "high", 100), "p1": _at(x, "low")}
		var empty := _off_the_edge(_on(floors, pips), false)
		if str(empty.me().surface_id) != "on:p1": continue
		rides += 1
		var full := _off_the_edge(_on(floors, pips), true)
		_check(full.sim.holds_item("p0") and str(full.me().surface_id) == "low" and not full.me().has("air"), "With full hands it comes down to the floor, not on the friend at %d: %s" % [x, full.me()])
		_check(_between_cm(full) >= PipContact.BODY_CM, "And beside its friend at %d, not in it: %d cm" % [x, _between_cm(full)])
		# Played back onto a friend that waits there: a live pip in the way of full hands steps aside.
		for carrying: bool in [false, true]:
			var turn: Dictionary = (full if carrying else empty).sim.export_recording()
			var again := _on(floors, pips, [], [turn])
			if carrying: _give_parcel(again)
			again.idle(int(turn.duration_ticks))
			if carrying:
				_check(str(again.friend().surface_id) == "low" and not again.friend().has("air") and _between_cm(again) >= PipContact.BODY_CM, "Played back at %d it stays off its friend's head: %s by %s" % [x, again.friend(), again.me()])
			else:
				_check(str(again.friend().surface_id) == "on:p1", "Played back, empty hands ride at %d: %s" % [x, again.friend()])
				again.jump(Vector2(X + x + 120, 200))
				_check(str(again.friend().surface_id) == "on:p1" and int(again.friend().height) == int(again.me().height) + LowGravity.HEAD_CM, "And ride its jump at %d: %s on %s" % [x, again.friend(), again.me()])
	_check(rides > 0, "Some friends stand where a step off the edge comes down on their head")

func _off_the_edge(play: RefCounted, carrying: bool) -> RefCounted:
	if carrying: _give_parcel(play)
	for _tick in range(150):
		play.give({"move_x": 1.0} if str(play.me().surface_id) == "high" else {})
	return play

static func _give_parcel(play: RefCounted) -> void:
	play.sim._mechanisms.items.parcel = {"holder": "p0", "spot": "", "x": 0, "z": 0, "height": 0, "surface_id": ""}

static func _between_cm(play: RefCounted) -> int:
	var a := LowGravity.actual(play.sim, "p0")
	var b := LowGravity.actual(play.sim, "p1")
	return int(Vector2(a.x - b.x, a.z - b.z).length())

## A friend who stands is a step; one in the air is a step only at the top of its flight: 9 ticks of its 47. Pressed any other time
## the pip rides on, whether it is played or played back, whichever pip it is.
func _off_a_friend() -> void:
	var low := [_floor("low", 0, 1200, 0)]
	var head := LowGravity.HEAD_CM + 100
	for rider_plays: bool in [true, false]:
		var rider := "p1" if rider_plays else "p0"
		var pips := _on_top(rider)
		var boosted: Array = []
		for late: int in [-8, 0, 1, 8, 16] + range(18, 31) + [36, 45, 52, 60]:
			var first := _on(low, pips)
			first.idle(20 if rider_plays else 20 + late)
			first.jump(Vector2(X + 400, 200))
			first.idle(60)
			var play := _on(low, pips, [], [first.sim.export_recording()])
			play.idle(20 + late if rider_plays else 20)
			play.give({"jump": true})
			var highest := 0
			for _tick in range(170):
				play.give({})
				highest = maxi(highest, int(play.sim._players[rider].height))
			if highest > head: boosted.append(late)
			_check(highest <= head + 100, "Pressed %d ticks after its friend, the one on top (%s) gets %d cm up" % [late, "live" if rider_plays else "played back", highest])
			if late <= 0 or late > 50: _check(highest == head, "Off a friend who stands it jumps as ever, %d ticks after: %d" % [late, highest])
		var top := int(LowGravity.plan(Registry.definition(KEY), {}, []).up)
		_check(boosted == range(top - LowGravity.TOP_TICKS, top + LowGravity.TOP_TICKS + 1), "Only at the top of the friend's flight is a flying head a step: %s" % [boosted])
		_check(boosted.size() == 9, "For 0.3 seconds")

## A button held or mashed never does it: a press counts only with a second of quiet before it.
func _mashed() -> void:
	var one := _hopping(1)
	for every: int in [1, 6, 10, 16, LowGravity.CLEAN_TICKS - 1]:
		for begins in range(1, 19, 3):
			var play := _on([_floor("low", 0, 1200, 0)], _on_top("p1"), [], [one])
			play.idle(20)
			var boosted := false
			for tick in range(66):
				play.give({"jump": true} if tick >= begins and (tick - begins) % every == 0 else {})
				boosted = boosted or "boosted:p1" in play.sim.snapshot().events
			_check(not boosted, "A press every %d ticks from tick %d on does nothing" % [every, begins])

## Twice in a row, a third press does nothing, and coming down on something that stands (the floor, or the friend once it is
## down) starts the count again. Played back and checked: test_low_gravity.gd _boosted.
func _twice_in_a_row() -> void:
	var floors := [_floor("low", 0, 1200, 0)]
	var play := _on(floors, _on_top("p1"), [], [_hopping(7)])
	var did := _at_every_top(play, 6)
	_check(did.map(func(top: Array) -> bool: return top[0]) == [true, true, false, true, true, false], "Two, not a third, then two again: %s" % [did])
	_check(did.all(func(top: Array) -> bool: return int(top[1]) == (LowGravity.HEAD_CM + 200 if top[0] else LowGravity.HEAD_CM + 100) or top[0] and int(top[1]) > LowGravity.HEAD_CM + 194), "The second goes as high as the first: %s" % [did])
	# Down on the floor beside its friend and back on its head.
	var off := _on(floors, _on_top("p1"), [], [_hopping(9)])
	_at_every_top(off, 2)
	for _tick in range(200):
		if str(off.me().surface_id) == "low": break
		off.give({"move_x": 1.0})
	_check(str(off.me().surface_id) == "low" and not off.me().has("boosts"), "The floor starts the count again: %s" % [off.me()])

## Presses at the top of each of the next `tops` flights of the friend, once `play`'s pip is on its head: [[whether it leapt, how high it got], ...].
func _at_every_top(play: RefCounted, tops: int) -> Array:
	var did: Array = []
	for _tick in range(tops * 90):
		var friend: Dictionary = play.friend()
		var top: bool = friend.has("air") and int(friend.air[0]) == int(play.sim._low.up) and str(play.me().surface_id) == "on:p0"
		if top and did.size() == tops: break
		play.give({"jump": true} if top else {})
		if top: did.append(["boosted:p1" in play.sim.snapshot().events, 0])
		if not did.is_empty(): did.back()[1] = maxi(did.back()[1], int(play.me().height))
	return did

## A press at the top as the clock runs down is taken only when its landing still fits.
func _boosted_in_time() -> void:
	var taken := 0
	var refused := 0
	var floors := [_floor("low", 0, 1200, 0)]
	var limit := int(_on(floors, _on_top("p1")).sim.duration_limit())
	for left: int in range(64, 100, 4):
		var first := _on(floors, _on_top("p1"))
		first.until(limit - left - 24)
		first.jump(Vector2(X + 400, 200))
		var play := _on(floors, _on_top("p1"), [], [first.sim.export_recording()])
		play.until(limit - left)
		play.give({"jump": true})
		var leapt: bool = "boosted:p1" in play.sim.snapshot().events
		taken += int(leapt)
		refused += int(not leapt)
		for _tick in range(left - 1): play.give({"move_x": 1.0} if leapt else {})
		_check(play.sim.finished and play.sim.snapshot().drowned.is_empty() and not play.me().has("air"), "With %d ticks left the turn ends on its feet: %s" % [left, play.me()])
	_check(taken > 0 and refused > 0, "Some fit and some don't: %d, %d" % [taken, refused])

static func _on_top(rider: String) -> Dictionary:
	var under := "p0" if rider == "p1" else "p1"
	return {under: _at(400, "low"), rider: _at(400, "on:" + under, LowGravity.HEAD_CM).merged({"off": [0, 0]})}

## Turn 1: waits, then jumps so many times where it stands, again as soon as it is down.
func _hopping(times: int) -> Dictionary:
	var play := _on([_floor("low", 0, 1200, 0)], _on_top("p1"))
	play.idle(20)
	for _time in range(times): play.jump(Vector2(X + 400, 200))
	play.idle(40)
	return play.sim.export_recording()

## No turn ends in flight: Finish waits for the landing, a jump that would outlast the clock is refused, and a flight the
## clock ends all the same is a fall.
func _no_end_in_the_air() -> void:
	var pips := {"p0": _at(100, "low"), "p1": _at(900, "low")}
	var floors := [_floor("low", 0, 1200, 0), _floor("high", 0, 200, 100)]
	var first := _on([floors[0]], pips)
	first.give({"jump": true})
	first.idle(20)
	var state: Dictionary = first.sim.snapshot()
	_check(not state.can_commit and state.lands_first and str(state.commit_reason) == "Wait until you land.", "A first turn does not end in the air: %s" % state.commit_reason)
	first.idle(60)
	_check(first.sim.can_commit() and not first.sim.snapshot().lands_first, "It ends once it is down")
	var second := _on([floors[0]], pips, [], [first.sim.export_recording()])
	second.give({"jump": true})
	second.idle(20)
	_check(not second.sim.can_end_early(), "A later turn does not stop in the air either")
	second.until(int(first.sim.tick) + 5)
	second.give({"jump": true})
	second.idle(20)
	_check(second.sim.tick >= second.sim.replay_ticks() and not second.sim.can_pass(), "Nor pass there")
	second.idle(60)
	_check(second.sim.can_pass(), "It passes once it is down")
	var needs := int(first.sim._low.ticks)
	for left: int in [needs, needs + 1]:
		var late := _on([floors[0]], pips)
		late.until(int(late.sim.duration_limit()) - left)
		late.give({"jump": true})
		_check(late.me().has("air") == (left > needs) and ("jump_late:p0" in late.sim.snapshot().events) == (left <= needs), "With %d ticks left a jump is %s" % [left, "taken" if left > needs else "refused, and says so"])
		late.idle(left)
		_check(late.sim.finished and late.sim.snapshot().drowned.is_empty() and not late.me().has("air") and late.sim.can_commit(), "And the turn ends on the ground: %s" % [late.me()])
	# Off a floor with nothing around it to come down on.
	var over := _on([floors[1]], {"p0": _at(180, "high", 100), "p1": _at(60, "high", 100)})
	over.until(int(over.sim.duration_limit()) - needs - 4)
	over.jump(Vector2(X + 500, 200))
	_check(over.sim.finished and over.sim.snapshot().drowned.has("fell") and not over.sim.can_commit(), "A flight the clock ends is a fall: %s" % [over.sim.snapshot().drowned])
	var edge := _on(floors, {"p0": _at(170, "high", 100), "p1": _at(900, "low")})
	edge.until(int(edge.sim.duration_limit()) - 20)
	edge.idle(1)
	for _tick in range(19): edge.give({"move_x": 1.0})
	_check(edge.sim.finished and str(edge.me().surface_id) == "high" and edge.sim.can_commit(), "With no time to come down the edge holds: %s" % [edge.me()])

## Saved from a fall after a jump, the pip stands where it jumped from and stays there with the stick still held.
func _lifesaved() -> void:
	var play := _on([_floor("low", 0, 300, 0)], {"p0": _at(280, "low"), "p1": _at(60, "low")})
	play.give({Abilities.WORN: {"id": Catalog.LIFESAVER, "level": 1}})
	play.give({"jump": true, "move_x": 1.0})
	var saved := false
	for _tick in range(240):
		play.give({"move_x": 1.0})
		if "lifesaved:p0" in play.sim.snapshot().events:
			saved = true
			break
	_check(saved and str(play.me().surface_id) == "low" and not play.me().has("air"), "The Lifesaver puts it back standing: %s" % [play.me()])
	for _tick in range(60): play.give({"move_x": 1.0})
	_check(not play.sim.finished and str(play.me().surface_id) == "low", "And it does not jump again by itself: %s" % [play.me()])

## A thrown thing comes down only on a floor its arc was above: at a higher one's side it drops at the foot, never into a
## spot up there either, and under a crossing it flies on. With the ground's gravity it lands as it always has.
func _thrown_at_a_wall() -> void:
	# Off a loft at 270 toward a hall that begins 270 cm away: level 6's own throw, power 80 toward 290 degrees.
	var from := {"x": X + 380, "z": -70, "height": 270, "surface_id": "loft"}
	var target := Abilities.throw_target(from.x, from.z, 80, 290)
	var steps := maxi(absi(target.x - int(from.x)), absi(target.y - int(from.z)))
	var enters := 0
	while _along(from, target, enters, steps).y > -340: enters += 1
	var edge: int = Simulation.throw_arc(270, enters - 1, steps)
	_check(edge > 400 and edge < 430, "The arc is at %d cm where the hall begins" % edge)
	for top: int in [540, edge + 1, edge, edge - 1, 300]:
		for low: bool in [true, false]:
			var sim: RefCounted = _hall(top, low, from).sim
			var plan: Dictionary = sim._throw_outcome(from, 80, 290)
			var up := top < edge or not low
			_check(str(plan.rest.surface_id) == ("hall" if up else "loft") and bool(plan.bonk) != up, "At %d cm the hall %s, low gravity %s: %s" % [top, "catches it" if up else "is a wall", low, plan])
			if up: continue
			_check(int(plan.rest.z) >= -340 + Simulation.THROW_ITEM_CM and int(plan.rest.z) < -300 and int(plan.rest.height) == 270 and str(plan.rest.spot).is_empty(), "It drops at the hall's foot: %s" % [plan.rest])
	# The throw itself, tick by tick, ends there too, and played back as well.
	var play := _hall(540, true, from)
	play.sim._mechanisms.items.parcel = {"holder": "p0", "spot": "", "x": from.x, "z": from.z, "height": 270, "surface_id": ""}
	var path: Dictionary = play.sim.throw_path("p0", 80, 290)
	play.give({Abilities.WORN: {"id": Catalog.THROW, "level": 3}})
	play.give({Abilities.USE: [80, 290]})
	_check(not play.sim.holds_item("p0"), "It is thrown")
	play.idle(path.points.size() + 2)
	var parcel: Dictionary = play.sim._mechanisms.items.parcel
	_check(str(parcel.surface_id) == "loft" and int(parcel.z) == int(path.rest.z) and not play.sim.finished, "The parcel lies at the foot, where the aim showed it: %s" % [parcel])
	# An open crossing over the way is no wall and no floor from below.
	var under := _hall(-1, true, from, true)
	var plan: Dictionary = under.sim._throw_outcome(from, 80, 290)
	_check(str(plan.rest.get("surface_id", "")) == "yard-below" and not plan.bonk, "It flies on under a crossing to the floor below: %s" % [plan])

## From the foot of the shelf in the level itself, on the way up: every reach that meets the face under its top drops there.
func _thrown_from_the_foot_of_a_wall() -> void:
	for away: int in [15, 60]:
		var from := {"x": 0, "z": 60 + away, "height": 0, "surface_id": "yard"}
		var sim: RefCounted = Play.turn(KEY, "", [], {}, {"p0": from}).sim
		var cleared := 0
		for power in range(20, 101):
			var target := Abilities.throw_target(from.x, from.z, power, 270)
			var edge: int = Simulation.throw_arc(0, away, from.z - target.y) # The face itself is the shelf already.
			var plan: Dictionary = sim._throw_outcome(from, power, 270)
			if edge > 175:
				cleared += 1
				_check(str(plan.rest.get("surface_id", "")) != "yard" and not plan.bonk, "From %d cm, %d cm up at the face, it clears the shelf: %s" % [away, edge, plan])
			else:
				_check(str(plan.rest.get("surface_id", "")) == "yard" and int(plan.rest.z) > 60 and bool(plan.bonk), "From %d cm, %d cm up at the face, it drops at the shelf's foot: %s" % [away, edge, plan])
		_check(cleared == 0 if away == 15 else cleared > 0 and cleared < 81, "From %d cm, %d reaches clear the face" % [away, cleared])

static func _along(from: Dictionary, target: Vector2i, step: int, steps: int) -> Vector2i:
	return Simulation._along(Vector2i(int(from.x), int(from.z)), target, step, steps)

## The loft, and past it the hall at `top` with a holder by its edge; or a crossing over a lower floor in its place.
func _hall(top: int, low: bool, from: Dictionary, crossing: bool = false) -> RefCounted:
	var level: Dictionary = Registry.definition(KEY).duplicate(true)
	if not low: level.erase(LowGravity.KEY)
	level.islands.append({"id": "loft", "rect_cm": [X + 200, -340, X + 760, 0], "height_cm": 270})
	if crossing:
		level.islands.append({"id": "yard-below", "rect_cm": [X, -900, X + 2960, -340], "height_cm": 0})
		level.bridges.append({"id": "over", "rect_cm": [X, -900, X + 2960, -340], "from_surface": "loft", "to_surface": "yard-below", "height_cm": 540})
	else:
		level.islands.append({"id": "hall", "rect_cm": [X, -700, X + 2960, -340], "height_cm": top})
		if low: level.item_spots.append({"id": "rack", "surface_id": "hall", "position_cm": [X + 480, -370], "height_cm": top})
	var play := Play.turn(KEY, "", [], {}, {"p0": from, "p1": {"x": X + 700, "z": -50, "height": 270, "surface_id": "loft"}}, level)
	if crossing: play.sim._routes["over"] = true
	return play

## Holds the stick right until the pip is down: where. It is never inside a floor or a crate under its top.
func _across(play: RefCounted, label: String) -> String:
	for _tick in range(240):
		var me: Dictionary = play.me()
		if not me.has("air") or play.sim.finished: break
		for solid: Dictionary in play.sim._low.floors + play.sim._low.boxes:
			if int(solid.top) > int(me.height) + LowGravity.STEP and LowGravity._apart(Vector2i(int(me.x), int(me.z)), solid.rect) == 0 and int(me.air[0]) > 0 and not (solid.id == "near" and int(me.air[7]) > 0):
				_check(false, "It sinks through '%s': %s, %s" % [solid.id, label, me])
				return "inside"
		play.give({"move_x": 1.0})
	return str(play.me().surface_id)

func _on(floors: Array, players: Dictionary, crates: Array = [], turns: Array = []) -> RefCounted:
	var level: Dictionary = Registry.definition(KEY).duplicate(true)
	level.islands.append_array(floors)
	level.obstacles.append_array(crates)
	level.turn_limits = {"a_ticks": 900, "b_ticks": 900} # Half a minute, for the checks that wait for the end of it.
	return Play.turn(KEY, "", turns, {}, players, level)

static func _floor(id: String, from: int, to: int, height: int) -> Dictionary:
	return {"id": id, "rect_cm": [X + from, 0, X + to, 400], "height_cm": height}

static func _crate(id: String, from: int, to: int) -> Dictionary:
	return {"id": id, "surface_id": "ground", "rect_cm": [X + from, 100, X + to, 300], "top_cm": 60}

static func _at(x: int, surface: String, height: int = 0, z: int = 200) -> Dictionary:
	return {"x": X + x, "z": z, "height": height, "surface_id": surface}

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
		print("FAIL: " + label)
