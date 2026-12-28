extends SceneTree
## The space jump as the main thing a player does (core/physical/low_gravity.gd): a sloppy player lands on what it aims at (tests/space/
## feel.gd), a press leaves the ground at once, the arc and the speed ease, sides never take the jump over, the pips go through each
## other in the air with no bonk, and the screen marks where a jump comes down (presentation/kit/low_hops.gd).
const Play = preload("res://tests/space/play.gd")
const Feel = preload("res://tests/space/feel.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")
const LowHops = preload("res://presentation/kit/low_hops.gd")
const Kit = preload("res://content/space/kit.gd")
const SpaceWorld = preload("res://presentation/space_world.gd")
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
const KEY := Feel.KEY
const X := Feel.X
const SPEED_CM := LowGravity.SPEED / 10
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	Registry.new_runs_bonk = true # A level of now, not a recorded one (tests/recorded_rules.gd).
	_lands()
	_arc()
	_speed()
	_wall()
	_corner()
	_late_and_early()
	_holds_on()
	_lets_go()
	_never_back()
	_passes_decor()
	_dome()
	_tree()
	_through()
	_eased_aside()
	_eased_in_the_air()
	_bonks_on_foot()
	_marked()
	_marked_on_floor()
	_drawn()
	print("SPACE JUMP: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## Every fourth of the bench's 50 sloppy tries at each thing; all but one at most land and stay.
func _lands() -> void:
	_check(Feel.lift_off() == 0, "The feet leave the ground on the tick of the press")
	for name: String in Feel.CASES:
		var rate := Feel.rate(name, 4)
		print("  %s: %d of %d %s" % [name, rate[0], rate[1], rate[2]])
		_check(int(rate[0]) >= int(rate[1]) - 1, "A sloppy player lands on the %s and stays: %d of %d" % [name, rate[0], rate[1]])

## Up fast, slower and slower, a hang, then down faster and faster; never as fast as it left.
func _arc() -> void:
	var low := LowGravity.plan(Registry.definition(KEY), {}, [])
	var steps: Array = range(1, int(low.ticks) + 1).map(func(tick: int) -> int: return LowGravity.rise(low, tick) - LowGravity.rise(low, tick - 1))
	var up: Array = steps.slice(0, low.up)
	var down: Array = steps.slice(low.up)
	_check(range(1, up.size()).all(func(at: int) -> bool: return up[at] <= up[at - 1] + 1) and up[0] >= 10 and up[-1] <= 1, "It shoots up and slows to the top: %s" % [up])
	_check(range(1, down.size()).all(func(at: int) -> bool: return down[at] <= down[at - 1] + 1) and down[-1] <= -7, "It tips over and falls faster and faster: %s" % [down])
	var hang := range(int(low.ticks)).filter(func(tick: int) -> bool: return LowGravity.rise(low, tick) >= 90).size()
	_check(hang >= 16 and hang <= 24, "It hangs near the top for over half a second: %d ticks" % hang)

## The walk and the flight ease in and out, and a jump keeps the speed it was run at.
func _speed() -> void:
	var play := _on([_floor("low", 0, 1800, 0)], _at(200))
	var walk: Array = _steps(play, 8, {"move_x": 1.0})
	_check(walk[0] < SPEED_CM and walk[0] >= 4 and walk[-1] == SPEED_CM and walk.size() == 8, "A walk gets up to speed in a few ticks: %s" % [walk])
	var flown: Array = _steps(play, 6, {"move_x": 1.0}, true)
	_check(flown.all(func(step: int) -> bool: return step == SPEED_CM), "The press takes none of it: %s" % [flown])
	var drift: Array = _steps(play, 10, {})
	_check(drift[0] > drift[-1] and drift[-1] <= 1 and drift[0] >= SPEED_CM - 2, "Let go in the air it slows, over a few ticks: %s" % [drift])
	var turned: Array = _steps(play, 14, {"move_x": -1.0})
	_check(turned.min() <= -SPEED_CM + 1 and range(1, 7).all(func(at: int) -> bool: return turned[at] <= turned[at - 1]), "And the stick turns it round in the air: %s" % [turned])

## Along a wall too high to land on, stick held half into it: the speed along it stays, and nothing turns the pip.
func _wall() -> void:
	for jumps: bool in [false, true]:
		var play := _on([_floor("low", 0, 1800, 0), {"id": "wall", "rect_cm": [X, 400, X + 1800, 500], "height_cm": 300}], _at(200, 0, 370))
		_steps(play, 10, {"move_x": 0.7, "move_z": 0.7})
		var along: Array = _steps(play, 30, {"move_x": 0.7, "move_z": 0.7}, jumps)
		_check(along.all(func(step: int) -> bool: return step >= 5 and step <= 6), "It slides along the wall at the stick's own speed%s: %s" % [" in the air" if jumps else "", along])
		_check(int(play.me().z) <= 400 - LowGravity.BODY and int(play.me().z) >= 400 - LowGravity.BODY - 3, "Against it: %s" % [play.me()])

## From the foot of a ledge, stick held at it: up the side and onto the top the moment the feet clear it.
func _corner() -> void:
	for up: int in [30, 60, 90, 100]:
		for away: int in [12, 14, 40, 90]:
			var play := _on([_floor("low", 0, 600, 0), _floor("ledge", 600, 1200, up)], _at(600 - away))
			_steps(play, 1, {"move_x": 1.0}, true)
			for _tick in range(80):
				if not play.me().has("air"): break
				play.give({"move_x": 1.0})
			_check(str(play.me().surface_id) == "ledge", "From %d cm off a ledge %d cm up it lands on top: %s" % [away, up, play.me()])

## A press a little before a landing jumps again at once, one a little after an edge still jumps, and neither gets further than a jump.
func _late_and_early() -> void:
	var low := LowGravity.plan(Registry.definition(KEY), {}, [])
	for early in range(1, LowGravity.BUFFER_TICKS + 3):
		var play := _on([_floor("low", 0, 1800, 0)], _at(200))
		play.give({"jump": true})
		play.idle(int(low.ticks) - early - 1)
		play.give({"jump": true})
		play.idle(early + 1)
		_check(play.me().has("air") == (early <= LowGravity.BUFFER_TICKS), "Pressed %d ticks before the landing: %s" % [early, play.me()])
	var ditch := [_floor("high", 0, 300, 100), _floor("ditch", 0, 1800, 0)]
	var jumped: Array = []
	for late in range(0, 14):
		var play := _on(ditch, _at(270, 100, 200, "high"))
		for _tick in range(40):
			if play.me().has("air"): break
			play.give({"move_x": 1.0})
		for _tick in range(late): play.give({"move_x": 1.0})
		play.give({"move_x": 1.0, "jump": true})
		var top := int(play.me().height)
		for _tick in range(30):
			play.give({"move_x": 1.0})
			top = maxi(top, int(play.me().height))
		if top > 150: jumped.append(late)
		_check(top <= 100 + int(low.rise), "It gets no higher than off the edge: %d" % top)
	_check(jumped.size() >= 4 and jumped == range(jumped.size()), "A press up to %d ticks after the edge still jumps: %s" % [jumped.size() - 1, jumped])

## The stick kept pushed too long after a landing on a small top: it stops at the edge first, and only then goes over.
func _holds_on() -> void:
	# Each from as far off as a run-up jump goes to that height.
	var from := {"friend, from a run": 240.0, "crate": 290.0}
	for name: String in from:
		var row: Dictionary = Feel.CASES[name]
		var way := Vector2.RIGHT
		var play := Feel.scene(row, Feel.MID - way * float(from[name]), way)
		play.give({"jump": true, "move_x": 1.0})
		for _tick in range(80):
			if not play.me().has("air"): break
			play.give({"move_x": 1.0})
		var on := str(play.me().surface_id)
		_check(on.begins_with("on:"), "It lands on the %s: %s" % [name, on])
		var held := 0
		for _tick in range(60):
			play.give({"move_x": 1.0})
			if str(play.me().surface_id) != on: break
			held += 1
		_check(held >= 12 and held < 40, "It stands there %d ticks with the stick held, then walks off" % held)

## From right beside a friend: straight up is straight up; with the stick held at it, for a tick or all the way, the jump comes down on its
## head and never goes past it. Steered away it goes where the stick says.
func _lets_go() -> void:
	for held in [0, 1, 2, 4, 8, 12, 16, 24, 32, 60]:
		var play := Feel.scene({"target": "friend"}, Feel.MID + Vector2(58, 0), Vector2.RIGHT)
		var past := 0
		for tick in range(60):
			play.give({"move_x": -1.0 if tick < held else 0.0, "jump": tick == 0})
			if not play.me().has("air"): break
			past = maxi(past, int(Feel.MID.x) - int(play.me().x))
		_check(str(play.me().surface_id) == ("on:p0" if held > 0 else "ground") and (held > 0 or int(play.me().x) == int(Feel.MID.x) + 58), "Beside a friend, the stick held %d ticks: %s" % [held, play.me()])
		_check(past <= 2, "And never past the middle of it: %d cm" % past)
		# The stick let go a moment late doesn't walk it off the middle either.
		if held == 0: continue
		for tick in range(5):
			play.give({"move_x": -1.0})
			_check(tick < 1 or absi(int(play.me().x) - int(Feel.MID.x)) <= 2, "It stays where it came down: %s" % [play.me()])
	for turns: int in [1, 6, 12]:
		var play := Feel.scene({"target": "friend"}, Feel.MID + Vector2(58, 0), Vector2.RIGHT)
		for tick in range(60):
			play.give({"jump": true, "move_x": -1.0} if tick == 0 else {"move_x": -1.0} if tick < turns else {"move_z": 1.0})
			if not play.me().has("air"): break
		_check(str(play.me().surface_id) == "ground" and int(play.me().z) > int(Feel.MID.y) + 80, "Steered away after %d ticks it goes there: %s" % [turns, play.me()])

## Let go anywhere, a jump at a friend or a crate never comes back against its own flight.
func _never_back() -> void:
	for target: String in ["friend", "crate"]:
		for from in range(46, 300, 22):
			for held: int in [2, 6, 10, 14, 20, 28]:
				var play := Feel.scene({"target": target}, Feel.MID + Vector2(from, 14), Vector2.RIGHT)
				var back := 0
				for tick in range(80):
					var was := int(play.me().x)
					play.give({"move_x": -1.0 if tick < held else 0.0, "jump": tick == 0})
					if not play.me().has("air"): break
					back = maxi(back, int(play.me().x) - was)
				_check(back == 0, "Toward the %s from %d cm, let go after %d ticks: %d cm back in a tick" % [target, from, held, back])

## A pot draws no jump: by it, a jump goes as if it were not there.
func _passes_decor() -> void:
	for beside in range(24, 60, 6):
		for held: int in [8, 14, 20]:
			var ends: Array = []
			for pot: bool in [false, true]:
				var play := _on([_floor("low", 0, 1800, 0)], _at(200))
				if pot:
					var rect := [X + 480 - 11, 200 + beside - 11, X + 480 + 11, 200 + beside + 11]
					LowGravity.add_drums(play.sim._low, [{"id": "pot", "rect": rect, "x": X + 480, "z": 200 + beside, "radius": 11, "canopy": false, "top": 20}])
				for tick in range(80):
					play.give({"move_x": 1.0 if tick < held + 12 else 0.0, "jump": tick == 0})
					if not play.me().has("air"): break
				ends.append([play.me().x, play.me().z])
			_check(ends[0] == ends[1], "A pot %d cm beside the way draws nothing: %s" % [beside, ends])

## The glass dome is stood on where it is drawn, all the way down it.
func _dome() -> void:
	var world := SpaceWorld.new()
	var holder := Node3D.new()
	root.add_child(holder)
	world._build_glasshouse(holder)
	var glass: MeshInstance3D
	for node: Node in holder.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).mesh is SphereMesh and (node as MeshInstance3D).mesh.is_hemisphere: glass = node
	var shape := glass.mesh as SphereMesh
	var circles := Kit.solid({"kind": "glasshouse"})
	for out in range(0, int(shape.radius * 100.0) + 6, 3):
		var given := 0
		for circle: Array in circles: if out <= int(circle[2]) + LowGravity.TOP_GRIP_CM: given = maxi(given, int(circle[3]))
		# Under the inner foot.
		var foot := maxf(0.0, out - Kit.FOOT) / 100.0
		var drawn := (glass.position.y + shape.height * sqrt(maxf(0.0, 1.0 - pow(foot / shape.radius, 2.0)))) * 100.0
		_check(absf(given - drawn) <= 6.0, "%d cm from the middle of the dome a pip stands %d cm up, the glass is at %.0f" % [out, given, drawn])
	holder.free()
	world.free()

## At a tree from the ground, however long the stick is held: never on the trunk, in among the leaves; the crown sends it round.
## From high enough it stands on top of the leaves.
func _tree() -> void:
	for held in range(6, 34, 3):
		for from: Array in [[190, 0], [340, 0], [400, 0], [250, 84]]:
			var play := Play.turn(KEY, "", [], {}, {"p0": {"x": -640, "z": int(from[0]), "height": 0, "surface_id": "yard"}})
			var tree: Array = play.sim._low.drums.filter(func(drum: Dictionary) -> bool: return drum.id == "scenery-tree--640-440-1")
			if int(from[1]) > 0:
				play.sim._players.p0.merge({"height": int(from[1]), "surface_id": "", "through": 1, "air": [0, int(from[1]), 80, 0, 0, 0, 0, 0, 0]}, true)
				play.sim._players.p0.air[2] = 0
			var on := ""
			var inside := 0
			for tick in range(80):
				if play.sim.finished: break
				play.sim.step({"move_z": 1.0 if tick < held else 0.0, "jump": tick == 0 and int(from[1]) == 0})
				var me: Dictionary = play.sim._players.p0
				var feet := int(me.get("height", 0))
				if feet > int(tree[0].under) and feet < int(tree[0].top) - LowGravity.STEP and int(from[0]) < 380 and Vector2(me.x - tree[0].x, me.z - tree[0].z).length() < float(tree[0].radius): inside += 1
				if on.is_empty() and str(me.surface_id).begins_with("on:"): on = str(me.surface_id)
			_check(on in ["", "on:" + str(tree[0].id)] and inside == 0 and (on.is_empty() or int(from[1]) > 0), "At a tree from %s, the stick held %d ticks: on %s, %d ticks in the leaves" % [from, held, on, inside])

## In the air the pips go through each other's bodies, past a friend's side: no bonk, no lost speed, whichever way they come; the friend standing, walking or in the air.
func _through() -> void:
	for walks: int in [0, 1, -1]:
		for from in range(30, 330, 20):
			var play := Feel.scene({"target": "friend", "walks": walks}, Feel.MID + Vector2(float(from), 48.0), Vector2.RIGHT)
			play.give({"move_x": -1.0, "jump": true})
			var bonked := false
			var least := 99
			for tick in range(100):
				var was := int(play.me().x)
				if not play.me().has("air"): break
				play.give({"move_x": -1.0})
				bonked = bonked or _bonk(play)
				if tick > 4 and tick < 10: least = mini(least, was - int(play.me().x))
			_check(not bonked and least >= SPEED_CM - 2, "Jumped from %d cm at a friend that walks %d: no bonk, and %d cm a tick" % [from, walks, least])

## Down beside or in a friend, the live pip is eased out: a little a tick, on what it stands on, never through a wall or over an edge.
func _eased_aside() -> void:
	var room := [_floor("low", 0, 200, 0), {"id": "wall", "rect_cm": [X, 400, X + 200, 460], "height_cm": 300}]
	for x: int in [12, 40, 100, 160, 188]:
		for z: int in [12, 60, 200, 388]:
			for off: Vector2i in [Vector2i(20, 0), Vector2i(-20, 0), Vector2i(0, 20), Vector2i(0, -20), Vector2i.ZERO]:
				var at := Vector2i(clampi(x + off.x, 12, 188), clampi(z + off.y, 12, 388))
				var level := _level(room)
				var pips := {"p0": _spot(at.x, 0, at.y), "p1": _spot(x, 0, z)}
				pips.p0["through"] = 1
				var play := Play.turn(KEY, "", [], {}, pips, level)
				var went := 0
				var bonked := false
				for _tick in range(40):
					var was := Vector2i(int(play.me().x), int(play.me().z))
					play.idle(1)
					went = maxi(went, roundi(Vector2(Vector2i(int(play.me().x), int(play.me().z)) - was).length()))
					bonked = bonked or _bonk(play)
				var me: Dictionary = play.me()
				_check(went <= LowGravity.EASE_CM + 1 and not bonked and str(me.surface_id) == "low", "Eased by at most %d cm a tick, on its floor: %s" % [went, me])
				_check(int(me.x) >= X + 12 and int(me.x) <= X + 188 and int(me.z) >= 12 and int(me.z) <= 388, "Never through the wall or off the edge: %s" % [me])
				_check(PipContact.near(me, play.friend(), PipContact.BODY_CM) == me.has("through"), "And it is done once it stands clear: %s by %s" % [me, play.friend()])

## Straight up near an edge over nothing while the friend's replay walks at it, or with a side by it: the pip in the air is eased out of the
## friend too, and never off the floor it comes down on nor through the side.
func _eased_in_the_air() -> void:
	var moved := 0
	for side: String in ["nothing", "wall"]:
		var floors := [_floor("low", 0, 700, 0)]
		if side == "wall": floors.append(_floor("wall", 700, 900, 300))
		for inside: int in [12, 20, 30, 40]:
			for away in range(180, 480, 12):
				var level := _level(floors)
				# Nobody stood there when the friend walked.
				var pips := {"p0": _spot(700 - inside - away, 0, 206), "p1": _spot(100, 0, 40)}
				var first := Play.turn(KEY, "", [], {}, pips, level)
				for _tick in range(100): first.give({"move_x": 1.0})
				var play := Play.turn(KEY, "", [first.sim.export_recording()], {}, pips, level)
				play.sim._players.p1 = _spot(700 - inside, 0, 200)
				play.give({"jump": true})
				for _tick in range(80):
					if play.sim.finished or not play.me().has("air"): break
					play.idle(1)
					if play.me().has("air") and int(play.me().x) != X + 700 - inside: moved += 1
				_check(not play.sim.finished and str(play.me().surface_id) in ["low", "on:p0"] and int(play.me().x) <= X + 700 - LowGravity.BODY, "Straight up %d cm in from %s, a friend walking up from %d cm: %s" % [inside, side, away, play.me()])
	_check(moved > 20, "And it was eased in the air: %d ticks" % moved)

## On foot everything keeps the bonk, also right after a jump once it stands clear.
func _bonks_on_foot() -> void:
	for jumps: bool in [false, true]:
		var play := Feel.scene({"target": "friend"}, Feel.MID + Vector2(200, 0), Vector2.RIGHT)
		if jumps:
			play.give({"jump": true})
			play.idle(60)
		var bonked := false
		for _tick in range(40):
			play.give({"move_x": -1.0})
			bonked = bonked or _bonk(play)
		_check(bonked and not PipContact.near(play.me(), play.friend(), PipContact.BODY_CM - 2), "Walked into, a friend is still a bonk%s: %s" % [" after a jump" if jumps else "", play.me()])

## What is marked is what is right under the pip: in the air and on its feet, on a head, a tree or a crate, never ahead of it.
func _marked() -> void:
	for name: String in ["friend, from a run", "friend walking toward", "tree", "crate"]:
		var row: Dictionary = Feel.CASES[name]
		var play := Feel.scene(row, Feel.MID + Vector2(200, 0), Vector2.RIGHT)
		play.give({"jump": true, "move_x": -1.0})
		var astray := []
		for _tick in range(80):
			if not play.me().has("air"): break
			var gap: float = (Feel.target(play, row) - Vector2(int(play.me().x), int(play.me().z))).x
			play.give({"move_x": -1.0 if gap < -20.0 else 0.0})
			var under: Dictionary = LowGravity.landing(play.sim, "p1").under
			if under.is_empty() or int(under.top) > int(play.me().height) or Vector2(int(under.x) - int(play.me().x), int(under.z) - int(play.me().z)).length() > LowGravity.HEAD_CATCH_CM: astray.append([play.me(), under])
		_check(astray.is_empty(), "All the way to the %s the mark is under the pip: %s" % [name, astray.slice(0, 3)])
		var on := str(play.me().surface_id)
		var down: Dictionary = LowGravity.landing(play.sim, "p1").under
		_check(on.begins_with("on:") and down.get("on", "") == on and int(down.top) == int(play.me().height), "Down on the %s, that is what is marked: %s on %s" % [name, down, on])
	var bare := Feel.scene({"target": "crate"}, Feel.MID + Vector2(500, 0), Vector2.RIGHT)
	bare.give({"jump": true})
	bare.idle(10)
	_check(not str(LowGravity.landing(bare.sim, "p1").under.on).begins_with("on:"), "Over a floor it is the floor, whatever lies ahead")

## On a floor the mark lies whole on the one right under the pip, kept off its edge and the side of a higher one; over a gap there is none.
func _marked_on_floor() -> void:
	for flight: Array in [[-1.0, 0.0, "step"], [1.0, 0.0, "far"], [1.0, 1.0, "far"], [0.0, 1.0, "low"], [0.6, -0.8, "low"], [0.0, -1.0, "low"]]:
		for from: int in [420, 500, 560]:
			var play := _on([_floor("step", 0, 300, 150), _floor("low", 300, 600, 0), _floor("far", 800, 1400, 0)], _at(from))
			for tick in range(80):
				play.give({"move_x": flight[0], "move_z": flight[1], "jump": tick == 0})
				if play.sim.finished or not play.me().has("air"): break
				var under: Dictionary = LowGravity.landing(play.sim, "p0").under
				var pip := Vector2(int(play.me().x) - X, int(play.me().z))
				if under.is_empty():
					_check(pip.x > 600 - LowGravity.BODY or pip.x < 300 + LowGravity.BODY or pip.y < 0 or pip.y > 400, "Nothing marked only off the floors: %s" % [pip])
					continue
				var spot := Vector2(int(under.x) - X, int(under.z))
				var on: Array = {"step": [0, 300], "low": [300, 600], "far": [800, 1400]}[str(under.on)]
				var room := int(minf(minf(spot.x - on[0], on[1] - spot.x), minf(spot.y, 400 - spot.y)))
				_check(spot.distance_to(pip) <= LowGravity.BODY + LowGravity.MARK_IN_CM + 1, "It is under the pip: %s, pip at %s" % [under, pip])
				_check(room >= LowGravity.MARK_IN_CM and int(under.room) >= LowGravity.MARK_IN_CM and int(under.top) <= int(play.me().height), "And whole on its floor: %s" % [under])

## Drawn: the ring is under the jumping pip with its shadow in the middle, closes in as it falls and is gone once it is down on a floor;
## on a head it stays; over nothing there is none; with Reduce motion it is there as well.
func _drawn() -> void:
	for reduced: bool in [false, true]:
		var world := Node3D.new()
		root.add_child(world)
		var actors := {"p0": SpiritVisual.new(), "p1": SpiritVisual.new(Color.TEAL)}
		for slot: String in actors: world.add_child(actors[slot])
		var hops := LowHops.new()
		var floor_play := Feel.scene({"target": "friend"}, Feel.MID + Vector2(400, 0), Vector2.RIGHT)
		_show(hops, actors, floor_play, reduced, true)
		_check(hops.mark_of("p1") == null, "Nothing is marked for a pip on a floor")
		floor_play.give({"jump": true})
		var widest := 0.0
		var last := 0.0
		var lifted := 0
		for tick in range(46):
			_show(hops, actors, floor_play, reduced)
			if tick == 0 and actors.p1.hop_lift > 0.02: lifted += 1
			last = hops.mark_of("p1").size()
			widest = maxf(widest, last)
			var ring: Vector3 = hops.mark_of("p1").root.position
			var shadow: Vector3 = actors.p1.ground_shadow.global_position
			_check(Vector2(ring.x - actors.p1.position.x, ring.z - actors.p1.position.z).length() < 0.01 and Vector2(ring.x - shadow.x, ring.z - shadow.z).length() < 0.01, "In the open the ring and the shadow are right under the pip: %s, %s, %s" % [ring, shadow, actors.p1.position])
			_check(tick < 6 or hops.mark_of("p1").shown() > 0.9 and not actors.p1.ground_ring.visible and actors.p1.ground_shadow.visible, "It is marked all the way, by one ring")
			floor_play.idle(1)
		_check(lifted == 1, "The drawn pip is up within a tick of the press")
		_check(widest > last + 0.08, "The ring closes in as it comes down: %.2f to %.2f" % [widest, last])
		for _tick in range(8):
			floor_play.idle(1)
			_show(hops, actors, floor_play, reduced)
		_check(hops.mark_of("p1").shown() == 0.0 and actors.p1.ground_ring.visible and actors.p1.hop_lift == 0.0, "Down on the floor its own ring is back")
		# Onto the friend's head, where it stays marked.
		var play := Feel.scene({"target": "friend"}, Feel.MID + Vector2(150, 0), Vector2.RIGHT)
		hops.clear()
		_show(hops, actors, play, reduced, true)
		play.give({"jump": true, "move_x": -1.0})
		for _tick in range(70):
			_show(hops, actors, play, reduced)
			play.give({"move_x": -1.0} if int(play.me().x) > Feel.MID.x + 20.0 else {})
		var mark: RefCounted = hops.mark_of("p1")
		var head: Vector3 = actors.p0.position + Vector3(0, LowGravity.HEAD_CM / 100.0, 0)
		_check(str(play.me().surface_id) == "on:p0" and mark.shown() > 0.4 and absf(mark.root.position.y - head.y) < 0.12 and Vector2(mark.root.position.x - actors.p1.position.x, mark.root.position.z - actors.p1.position.z).length() < 0.25, "The friend's head is ringed while it is stood on: %s, head at %s" % [mark.root.position, head])
		_check(actors.p0.topped and not actors.p1.topped, "And that friend's name is put away under the feet on it")
		# Straight up right beside it, that name is out of the way until the pip is down.
		var beside := Feel.scene({"target": "friend"}, Feel.MID + Vector2(60, 0), Vector2.RIGHT)
		hops.clear()
		_show(hops, actors, beside, reduced, true)
		for tick in range(70):
			beside.give({"jump": tick == 0})
			_show(hops, actors, beside, reduced)
			if tick == 20: _check(actors.p0.topped and not actors.p1.topped, "A name close by a jumping pip is put away")
		_check(str(beside.me().surface_id) == "ground" and not actors.p0.topped, "And back once it is down")
		hops.clear()
		_show(hops, actors, play, reduced, true)
		# Nobody plays on: nothing stays marked.
		for _frame in range(60):
			hops.apply(actors.p1, "p1", actors.p1.position, 0.3, 1.0 / 60.0)
			hops.mark(actors, 1.0 / 60.0, reduced)
		_check(hops.mark_of("p1").shown() == 0.0, "With no more ticks the mark is gone")
		# Off the head with nothing to land on, no mark stays behind on it.
		play.sim._low.floors = play.sim._low.floors.filter(func(floor: Dictionary) -> bool: return str(floor.id) != "ground")
		_show(hops, actors, play, reduced)
		for tick in range(12):
			play.give({"move_x": 1.0, "jump": tick == 0})
			_show(hops, actors, play, reduced)
		_check(play.me().has("air") and not hops.mark_of("p1").root.visible, "Off the head over nothing, nothing is marked: %s" % [play.me()])
		# Over nothing.
		hops.clear()
		var player: Dictionary = {"x": 0, "z": 0, "height": 80, "air": [10], "surface_id": "", "under": {}}
		hops.take("p1", player)
		hops.apply(actors.p1, "p1", Vector3(0, 0.8, 0), 0.3, 1.0 / 60.0)
		hops.mark(actors, 1.0 / 60.0, reduced)
		_check(hops.mark_of("p1") == null and not actors.p1.ground_shadow.visible, "Over nothing there is nothing to come down on")
		# A higher or lower top is marked at once, at its own height; what goes over nothing is gone at once; a flip back waits.
		var tops := [{"on": "low", "x": 0, "z": 0, "top": 0, "room": 60}, {"on": "on:crate", "x": 0, "z": 0, "top": 50, "room": 34}]
		for step: Array in [[tops[0], 0.0], [tops[1], 0.5], [tops[0], 0.5], [tops[0], 0.5], [tops[0], 0.0], [{}, -1.0]]:
			player.under = step[0]
			hops.take("p1", player)
			hops.apply(actors.p1, "p1", Vector3(0, 0.8, 0), 0.3, 1.0 / 60.0)
			hops.mark(actors, 1.0 / 60.0, reduced)
			var mark_now: RefCounted = hops.mark_of("p1")
			if float(step[1]) < 0.0: _check(not mark_now.root.visible, "Over nothing the mark is gone at once")
			else: _check(absf(mark_now.root.position.y - float(step[1]) - LowHops.OVER) < 0.01, "The mark is on %s at once or not at all: %s" % [step, mark_now.root.position])
		world.free()

## One tick of `play` drawn in two frames.
func _show(hops: RefCounted, actors: Dictionary, play: RefCounted, reduced: bool, immediate: bool = false) -> void:
	var players: Dictionary = play.sim.snapshot().players
	for slot: String in actors:
		var target := Vector3(float(players[slot].x), float(players[slot].get("height", 0)), float(players[slot].z)) / 100.0
		if immediate: actors[slot].position = target
		hops.take(slot, players[slot], immediate)
	for _frame in range(2):
		for slot: String in actors:
			var target := Vector3(float(players[slot].x), float(players[slot].get("height", 0)), float(players[slot].z)) / 100.0
			if not hops.apply(actors[slot], slot, target, 0.25, 1.0 / 60.0): actors[slot].position = actors[slot].position.lerp(target, 0.25)
		hops.mark(actors, 1.0 / 60.0, reduced)

## How far along x each of `ticks` ticks goes.
func _steps(play: RefCounted, ticks: int, input: Dictionary, jump: bool = false) -> Array:
	var went: Array = []
	for tick in range(ticks):
		var was := int(play.me().x)
		play.give(input.merged({"jump": true}) if jump and tick == 0 else input)
		went.append(int(play.me().x) - was)
	return went

static func _bonk(play: RefCounted) -> bool:
	return play.sim.snapshot().events.any(func(event: String) -> bool: return event.begins_with("bonk"))

static func _level(floors: Array) -> Dictionary:
	var level: Dictionary = Registry.definition(KEY).duplicate(true)
	level.islands.append_array(floors)
	level.turn_limits = {"a_ticks": 900, "b_ticks": 900}
	return level

func _on(floors: Array, pip: Dictionary) -> RefCounted:
	return Play.turn(KEY, "", [], {}, {"p0": pip}, _level(floors))

static func _floor(id: String, from: int, to: int, height: int) -> Dictionary:
	return {"id": id, "rect_cm": [X + from, 0, X + to, 400], "height_cm": height}

static func _at(x: int, height: int = 0, z: int = 200, surface: String = "low") -> Dictionary: return _spot(x, height, z, surface)

static func _spot(x: int, height: int, z: int, surface: String = "low") -> Dictionary:
	return {"x": X + x, "z": z, "height": height, "surface_id": surface}

func _check(okay: bool, label: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(label)
		print("FAIL: " + label)
