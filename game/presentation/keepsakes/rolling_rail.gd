extends "res://presentation/keepsakes/keepsake_builder.gd"
## The Rolling Home keepsake: a small rollercoaster. Walking up to the boarding
## stair beside the car sets the pip climbing it and hopping into the seat, and
## it rides happy down the drop to the far end, where the car runs into its end
## stop and the pip tips on out of the seat; its Explore action
## pressed from anywhere else first hops the pip round to the stair's foot
## (ride_start()). A tap sends the car along empty. Hard: a full loop, part of
## the track, and the car goes over it upside down with the pip still in its
## seat. Together: a deep mint catch cup past the end that the pip drops into and hops
## out of.
## Together Hard: the level's own wheelbarrow in gold by the track gives one
## push and a squeak as the pip comes off.
##
## The car runs on Track's points, the ones the rails are modelled along
## (rail_curve.gd, written by models/keepsake_rail.py), with both axles on the
## line, so its wheels stay on the rails at any slope. Its speed comes from the
## height alone (_run()), the same for every upgrade: the drop speeds it, the
## climb and a little friction slow it, and brakes take off what is left before
## the end stop. Hard's loop is higher than the station, so there the chain
## along the track throws the car down the drop, just hard enough for the loop.
const P = preload("res://presentation/keepsakes/keepsake_parts.gd")
const GoalStyles = preload("res://content/dressing/goal_styles.gd")
const Models = preload("res://presentation/kit/models.gd")
const Pulley = preload("res://presentation/kit/pieces/pulley.gd")
const Track = preload("res://presentation/keepsakes/rail_curve.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
## The two tracks, stair and car (models/keepsake_rail.py).
const MODEL := "res://assets/models/keepsake_rail.glb"
const LOOK := {"timber": P.WOOD, "timber_light": P.WOOD_LIGHT, "tie": Color("b08a62"), "stone": P.STONE, "iron": P.SLATE_DARK,
	"body": Pulley.RED, "trim": P.CREAM, "cushion": P.MINT}
## The upgrades (models/keepsake_rail_up.py): the loop's post, the Together cup.
const UP_MODEL := "res://assets/models/keepsake_rail_up.glb"
const UP_LOOK := {"timber": P.WOOD, "timber_light": P.WOOD_LIGHT, "tie": Color("b08a62"), "stone": P.STONE, "iron": P.SLATE_DARK, "slate_dark": P.SLATE_DARK,
	"slate": P.SLATE, "snow": P.SNOW, "mint": P.MINT, "mint_deep": P.MINT_DEEP, "cushion": P.CREAM}
const CUP := Vector3(1.75, 0, 0.2)
## Where the pip sits in the cup: on its cushion, the rim up round its body.
const CUP_SEAT := Vector3(1.75, 0.12, 0.2)
## Where it hops out to, over the rim toward Home's camera.
const CUP_OUT := Vector3(1.75, 0, 1.08)
## The gold wheelbarrow: the goal's own model (goal_styles.gd), smaller, its wheel the way the car goes, in front of the track where a pip
## needs no way out from under it; how far its push rolls it.
const BARROW_AT := Transform3D(Vector3(0, 0, 0.6), Vector3(0, 0.6, 0), Vector3(-0.6, 0, 0), Vector3(-0.02, 0, 0.74))
const BARROW_LOOK := {"tray": P.GOLD, "wood": P.GOLD_DEEP, "iron": P.GOLD_DEEP, "tyre": P.GOLD_DEEP, "turnip": P.CREAM, "crown": P.GOLD, "leaf": P.MINT_DEEP}
const BARROW_SOLID := Rect2(-0.45, 0.52, 0.91, 0.44)
const BARROW_ROLLS := 0.1
## The shade lines' measures, as modelled (models/keepsake_rail.py and _up.py):
## each rail's offset, the ties, and the top of the loop's post.
const GAUGE := 0.14
const TIE_EVERY := 0.24
const TIE_HALF := 0.21
const HOOP := Vector3(1.09, 2.26, -0.96)
## A tread about its step point, and the tops of the stair's back leg, post and
## the foot of its near side board
## (models/keepsake_rail.py).
const TREAD_PLATE := AABB(Vector3(-0.135, -0.05, -0.24), Vector3(0.27, 0.05, 0.48))
const STAIR_LEG := Vector3(-0.725, 1.07, 0.04)
const STAIR_POST := Vector3(-0.705, 1.34, 0.475)
const STAIR_FOOT := Vector3(-1.57, 0.23, 0.39)
## The car's floor plan, which casts its shadow.
const CAR_PLATE := AABB(Vector3(-0.42, 0.28, -0.29), Vector3(0.84, 0.04, 0.58))
## The pip's face from landing in the seat until it is down (keepsake_anim.gd ride_face).
const RIDE_FACE := &"joy"
## Where the pip sits in the car, from the car's origin on the rails: its body
## on the bench's cushion, clear of the backrest and the lap bar.
const SEAT := Vector3(0, 0.365, 0)
## Which way the seated pip looks, in the car's frame: ahead, turned enough
## toward the Home camera to show its face.
const LOOK_AHEAD := Vector3(0.83, 0, 0.56)
## Half the distance between the car's axles.
const AXLE := 0.22
## How far along the track the car waits at the stair, and how far short of its end it stops.
const REST_AT := 0.47
const STOP_SHORT := 0.5
## The stair's treads, climbing to the car's side, and the hop over that side into the seat.
## On the grass at the stair's low end, where it turns to face up the stair.
const FOOT := Vector3(-1.84, 0, 0.24)
const FIRST_TURN := 0.1
const FOOT_TURN := 0.13
const STEPS: Array[Vector3] = [Vector3(-1.53, 0.28, 0.22), Vector3(-1.29, 0.56, 0.22), Vector3(-1.05, 0.84, 0.22), Vector3(-0.81, 1.12, 0.22)]
const STEP_TIME := 0.13
const CLIMB_HEIGHT := 0.16
const BOARD_TIME := 0.26
const BOARD_HEIGHT := 0.5
## The toy's gravity (m/s2) and rolling friction (speed squared lost a metre,
## halved), for the car and the pip's jump alike.
const GRAVITY := 8.0
const FRICTION := 0.5
## The push off from the station: just enough to tip slowly over the brow.
const START_SPEED := 0.35
## Hard: speed squared at the loop's top, over GRAVITY x its radius (1 is where
## a car would leave the rails).
const TOP_SPARE := 1.3
## The brake strips before the end stop (models/keepsake_rail.py).
const BRAKE_ZONE := 0.65
## The knock into the end stop: how far the car bounces back, and how long for.
const JOLT := 0.035
const JOLT_TIME := 0.16
## The pip's speed upward as the car hits the stop: what the track gave it, and
## the bounce off its seat.
const POP := 1.9
## How far it tips head first on the way (radians).
const TIP := 0.5
## The chain pulls the empty car home at this steady speed (faster on the long
## loop track, to be home in HOME_MAX), taking HOME_EASE to start and to stop.
const PULL := 2.2
const HOME_MAX := 1.7
const HOME_EASE := 0.15
## The lap bar's hinge in the car, and how far it swings forward to let the pip go.
const BAR_PIVOT := Vector3(0.3, 0.43, 0)
const BAR_OPEN := -1.75
## How far the pip leans back (-) or forward a m/s2 the car speeds up, at most,
## and how much further forward it is thrown as the car hits the stop.
const LEAN_PER_ACCEL := 0.05
const LEAN_MOST := 0.32
const LEAN_KNOCK := 0.2
## The chain's links: how far apart, and every how many carries a raised dog.
const LINK := 0.1
const DOG_EVERY := 7
const SPEED_STEPS := 320

static func _points(hard: bool) -> Array:
	return Track.LOOP if hard else Track.BASE

static func _length(points: Array) -> float:
	var total := 0.0
	for index in range(1, points.size()): total += (points[index - 1] as Vector3).distance_to(points[index])
	return total

## The point `s` metres along the track.
static func _at(points: Array, s: float) -> Vector3:
	var left := maxf(s, 0.0)
	for index in range(1, points.size()):
		var from: Vector3 = points[index - 1]
		var span := from.distance_to(points[index])
		if left <= span: return from.lerp(points[index], left / maxf(span, 0.0001))
		left -= span
	return points[points.size() - 1]

## The track's own frame for a heading: x along it, y its own up (into the loop,
## so head down at its top).
static func _frame(ahead: Vector3, origin: Vector3) -> Transform3D:
	var up := Vector3(-ahead.y, ahead.x, 0).normalized()
	up = (up - ahead * up.dot(ahead)).normalized()
	return Transform3D(Basis(ahead, up, ahead.cross(up)), origin)

## How the car stands `s` metres along: on the line between its two axles, both
## on the track and 2 x AXLE apart, so no wheel cuts a corner or floats.
static func _pose(points: Array, s: float) -> Transform3D:
	var half := AXLE
	for turn in range(4): half *= 2.0 * AXLE / maxf(0.05, _at(points, s - half).distance_to(_at(points, s + half)))
	var back := _at(points, s - half)
	var front := _at(points, s + half)
	return _frame((front - back).normalized(), (back + front) * 0.5)

## How long the pip is in the air, from the stop to `below` metres under it.
static func _fall_time(below: float) -> float:
	return (POP + sqrt(POP * POP + 2.0 * GRAVITY * below)) / GRAVITY

## The run from the station to the end stop: `times`[i] is when the car is `i`
## steps along, `squared`[i] its speed squared over step i; `bump` the speed it
## still has at the stop, which the pip flies on with. Worked out once each (the
## cache lives in keepsake_parts.gd: a subclass script keeps no static var).
static func _run(hard: bool) -> Dictionary:
	if P.rail_runs.has(hard): return P.rail_runs[hard]
	var points := _points(hard)
	var to := _length(points) - STOP_SHORT
	var step := (to - REST_AT) / SPEED_STEPS
	var height := _pose(points, REST_AT).origin.y
	var coast: Array[float] = []
	for index in range(SPEED_STEPS):
		var s := REST_AT + (index + 0.5) * step
		coast.append(START_SPEED * START_SPEED + 2.0 * GRAVITY * (height - _pose(points, s).origin.y) - 2.0 * FRICTION * (s - REST_AT))
	# Hard: what the chain must add down the drop for the loop's top.
	var launch := 0.0
	var entry := REST_AT
	if hard:
		var travelled := 0.0
		for index in range(1, points.size()):
			travelled += (points[index - 1] as Vector3).distance_to(points[index])
			if (points[index] as Vector3).x >= Track.LOOP_CENTER.x:
				entry = travelled
				break
		var lowest := INF
		for index in range(SPEED_STEPS):
			if REST_AT + (index + 0.5) * step > entry: lowest = minf(lowest, coast[index])
		launch = maxf(0.0, TOP_SPARE * GRAVITY * Track.LOOP_RADIUS - lowest)
	# The speed that drops the pip into the cup, used on every run.
	var last := _pose(points, to)
	var seat := last * SEAT
	var bump := (CUP_SEAT.x - seat.x) / _fall_time(seat.y - CUP_SEAT.y) / last.basis.x.x
	var squared: Array[float] = []
	var times: Array[float] = [0.0]
	var braking := 0.0
	for index in range(SPEED_STEPS):
		var s := REST_AT + (index + 0.5) * step
		var value: float = coast[index] + (launch * smoothstep(REST_AT + 0.3, entry, s) if hard else 0.0)
		if s > to - BRAKE_ZONE:
			if braking == 0.0: braking = value
			value = minf(value, lerpf(bump * bump, braking, (to - s) / BRAKE_ZONE))
		squared.append(maxf(value, START_SPEED * START_SPEED))
		times.append(times[index] + step / sqrt(squared[index]))
	P.rail_runs[hard] = {"points": points, "to": to, "step": step, "times": times, "squared": squared, "bump": bump, "entry": entry}
	return P.rail_runs[hard]

static func _ride_time(hard: bool) -> float:
	var times: Array = _run(hard).times
	return times[SPEED_STEPS]

## How far along the track the car is `at` seconds into the run.
static func _along(hard: bool, at: float) -> float:
	var run := _run(hard)
	var times: Array[float] = run.times
	var index := clampi(times.bsearch(at), 1, SPEED_STEPS)
	var share := (at - times[index - 1]) / maxf(0.0001, times[index] - times[index - 1])
	return REST_AT + (index - 1 + clampf(share, 0.0, 1.0)) * float(run.step)

## How hard the car is speeding up (m/s2, under 0 slowing) `s` metres along.
static func _accel(hard: bool, s: float) -> float:
	var run := _run(hard)
	var squared: Array[float] = run.squared
	var from := clampi(int((s - 0.2 - REST_AT) / float(run.step)), 0, SPEED_STEPS - 2)
	var to := clampi(int((s + 0.2 - REST_AT) / float(run.step)), from + 1, SPEED_STEPS - 1)
	return (squared[to] - squared[from]) / (2.0 * (to - from) * float(run.step))

static func _home_time(hard: bool) -> float:
	return minf(HOME_MAX, (float(_run(hard).to) - REST_AT) / PULL + HOME_EASE)

## The share of the way home `t` (0 to 1) of the pull: a steady speed, with a
## short start and stop.
static func _pulled(t: float, ease_share: float) -> float:
	var speed := 1.0 / (1.0 - ease_share)
	if t < ease_share: return speed * t * t / (2.0 * ease_share)
	if t > 1.0 - ease_share: return 1.0 - speed * (1.0 - t) * (1.0 - t) / (2.0 * ease_share)
	return speed * (t - ease_share * 0.5)

## The pip's flight from the seat as the car stops: the car's own speed ahead,
## a real parabola under GRAVITY, into the cup or past the end onto the grass.
## {"time", "from", "velocity", "to"}.
static func _flight(state: Dictionary) -> Dictionary:
	var run := _run(state.get("hard", false))
	var last := _pose(run.points, run.to)
	var from := last * SEAT
	var velocity := Vector3(last.basis.x.x * float(run.bump), POP, 0.0)
	var height: float = CUP_SEAT.y if state.get("together", false) else 0.0
	var time := _fall_time(from.y - height)
	return {"time": time, "from": from, "velocity": velocity, "to": Vector3(from.x + velocity.x * time, height, from.z)}

static func _fly(flight: Dictionary, at: float) -> Vector3:
	var t := clampf(at, 0.0, flight.time)
	var from: Vector3 = flight.from
	var velocity: Vector3 = flight.velocity
	return from + velocity * t + Vector3(0, -GRAVITY * t * t * 0.5, 0)

## The chain along the track's middle, `offset` metres round: links turn about,
## and every few one carries a dog that hauls the car.
static func _run_chain(chain: MultiMeshInstance3D, points: Array, offset: float) -> void:
	var links := chain.multimesh.instance_count
	for index in range(links):
		var s := fposmod(index * LINK + offset, links * LINK)
		var frame := _frame((_at(points, s + 0.03) - _at(points, s - 0.03)).normalized(), _at(points, s))
		var size := Vector3(1, 1, 1) if index % 2 == 0 else Vector3(1, 2.4, 0.35)
		if index % DOG_EVERY == 0: size = Vector3(0.6, 4.0, 1.4)
		chain.multimesh.set_instance_transform(index, Transform3D(frame.basis * Basis.from_scale(size), frame.origin))

## A hop that rises first and then crosses, over a side of the car.
static func _over(from: Vector3, to: Vector3, height: float) -> Callable:
	return func(t: float) -> Vector3: return from.lerp(to, t) + Vector3(0, sin(sqrt(clampf(t, 0.0, 1.0)) * PI) * height, 0)

func build(root: Node3D, state: Dictionary) -> Dictionary:
	var hard: bool = state.get("hard", false)
	# The track's sun shadow is laid line by line (_shade), never its box's.
	_open(Models.still(MODEL, "rail_track_hard" if hard else "rail_track", LOOK, root))
	_open(Models.still(MODEL, "rail_stand", LOOK, root))
	_stair_shade(root)
	var cart := P.pivot(root, Vector3.ZERO, "Cart")
	cart.transform = _pose(_points(hard), REST_AT)
	_open(Models.moving(MODEL, "rail_cart", LOOK, cart, false))
	ContactShadows.raised_plate(cart, CAR_PLATE)
	var bar := P.pivot(cart, BAR_PIVOT, "LapBar")
	_open(Models.moving(MODEL, "rail_bar", LOOK, bar, false))
	var chain := MultiMeshInstance3D.new()
	chain.name = "Chain"
	chain.multimesh = MultiMesh.new()
	chain.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var link := BoxMesh.new()
	link.size = Vector3(0.085, 0.016, 0.04)
	chain.multimesh.mesh = link
	chain.multimesh.instance_count = int(_length(_points(hard)) / LINK)
	chain.material_override = P.mat(P.SLATE)
	chain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(chain)
	_run_chain(chain, _points(hard), 0.0)
	var parts := {"cart": cart, "bar": bar, "chain": chain}
	if state.get("together", false):
		var cup := P.pivot(root, CUP, "Cup")
		Models.moving(UP_MODEL, "rail_cup", UP_LOOK, cup, false)
		parts["cup"] = cup
	_shade(root, hard)
	if hard:
		var hoop := Models.still(UP_MODEL, "rail_hoop", UP_LOOK, root)
		hoop.name = "Footing"
		_open(hoop)
		_post_shade(root, HOOP, 0.1, [Vector3(Track.LOOP_CENTER.x, HOOP.y, 0)])
	if state.get("top", false):
		var model := str(GoalStyles.ROWS.wheelbarrow.model)
		var barrow := P.pivot(root, Vector3.ZERO, "GoldBarrow")
		barrow.transform = BARROW_AT * GoalStyles.BARROW_STANDS.affine_inverse()
		for part: String in ["barrow", "heap"]: Models.moving(model, part, BARROW_LOOK, barrow)
		parts["barrow"] = barrow
		parts["wheel"] = Models.moving(model, "rim", BARROW_LOOK, barrow)
	return parts

## Thin and open parts take no shadow from their box: they are shaded by the
## shared rope and post shadows (kit/contact_shadows.gd), under the same sun.
static func _open(node: Node) -> void:
	for found: Node in ([node] if node is MeshInstance3D else []) + node.find_children("*", "MeshInstance3D", true, false):
		(found as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _post_shade(root: Node3D, top: Vector3, radius: float, arm: Array) -> void:
	ContactShadows.post(root, Vector3(top.x, 0, top.z), radius, top.y)
	ContactShadows.rope(root, PackedVector3Array([top] + arm))

## The open stair: each tread casts its own shadow, and the back leg and the
## post by the top tread and the side board's foot stand on round feet (models/keepsake_rail.py).
static func _stair_shade(root: Node3D) -> void:
	for step: Vector3 in STEPS:
		ContactShadows.raised_plate(P.pivot(root, step, "TreadShade"), TREAD_PLATE)
	for foot: Vector3 in [STAIR_LEG, STAIR_POST, STAIR_FOOT]:
		ContactShadows.post(root, Vector3(foot.x, 0, foot.z), 0.045, foot.y)

## The rails, their ties and their posts.
static func _shade(root: Node3D, hard: bool) -> void:
	var points := _points(hard)
	for side: float in [-GAUGE, GAUGE]:
		var line := PackedVector3Array()
		for point: Vector3 in points: line.append(point + Vector3(0, 0, side))
		ContactShadows.rope(root, line)
	var length := _length(points)
	var ties := int(length / TIE_EVERY)
	for index in range(ties):
		var under := _at(points, (index + 0.5) * length / ties) + Vector3(0, -0.045, 0)
		ContactShadows.rope(root, PackedVector3Array([under - Vector3(0, 0, TIE_HALF), under + Vector3(0, 0, TIE_HALF)]))
	for top: Vector3 in (Track.LOOP_POSTS if hard else Track.BASE_POSTS):
		ContactShadows.post(root, Vector3(top.x, 0, top.z), 0.07, top.y - 0.09)

## To the stair's foot, up it and into the seat.
const BOARDING_TIME := FIRST_TURN + STEP_TIME * 5 + FOOT_TURN + BOARD_TIME
## The upgrades' own beats, which the car's pull home runs on into.
const UPGRADE_TIMES := {"together": 0.7, "hard": 0.4, "top": 0.55}

## The base beat lasts the climb in, the ride, and then the longer of the pip's
## flight and what of the car's pull home the upgrades' beats do not cover.
func beats(state: Dictionary) -> Array:
	var hard: bool = state.get("hard", false)
	var later := 0.0
	for beat: String in UPGRADES:
		if state.get(beat, false): later += float(UPGRADE_TIMES[beat])
	var after := maxf(float(_flight(state).time) / Anim.HOP_CONTACT, JOLT_TIME + 0.05 + _home_time(hard) - later)
	var result: Array = [{"beat": "base", "time": ceilf((BOARDING_TIME + _ride_time(hard) + after) * 20.0) / 20.0}]
	for beat: String in UPGRADES:
		if state.get(beat, false): result.append({"beat": beat, "time": UPGRADE_TIMES[beat]})
	return result

func play(beat: String, anim: RefCounted, parts: Dictionary, state: Dictionary) -> void:
	var sounds: Dictionary = state.get("sounds", {})
	var hard: bool = state.get("hard", false)
	var cart: Node3D = parts.cart
	match beat:
		"base":
			var run := _run(hard)
			var points: Array = run.points
			var chain: MultiMeshInstance3D = parts.chain
			var time := _ride_time(hard)
			var ride := func(t: float) -> Transform3D: return _pose(points, _along(hard, clampf(t, 0.0, 1.0) * time))
			var seat: Vector3 = (ride.call(0.0) as Transform3D) * SEAT
			# Round to the stair's foot, turn, up it facing the way it climbs, and
			# over the car's side into the seat, coming round to look down the track.
			anim.turn_to(FOOT - anim.rider_from, 0.0, FIRST_TURN)
			var t: float = anim.hops([anim.rider_from, FOOT], FIRST_TURN, STEP_TIME, CLIMB_HEIGHT)
			anim.turn_to(Vector3.RIGHT, t, FOOT_TURN)
			t = anim.hops([FOOT] + STEPS, t + FOOT_TURN, STEP_TIME, CLIMB_HEIGHT)
			anim.turn_to(Vector3(LOOK_AHEAD.x, 0, -LOOK_AHEAD.z), t, BOARD_TIME * 0.6)
			anim.turn_to(LOOK_AHEAD, t + BOARD_TIME * 0.6, BOARD_TIME * 0.4)
			# Happy from the hop into the car until it is down.
			anim.ride_face(RIDE_FACE, t + Anim.FACE_LEAD)
			anim.rider_call(&"play_hop", [BOARD_TIME, 1.0], t)
			anim.carry(_over(STEPS[STEPS.size() - 1], seat, BOARD_HEIGHT), t, BOARD_TIME)
			var boarding := t
			t = t + BOARD_TIME if anim.rider != null else 0.3
			var seated := t
			anim.ride_seat(ride, SEAT, LOOK_AHEAD, t, time)
			_lean(anim, hard, t)
			# On Hard the chain throws the car down the drop, and runs with it to the loop.
			anim.path_pose(cart, func(u: float) -> Transform3D:
				if hard and is_instance_valid(chain): _run_chain(chain, points, minf(_along(hard, u * time), run.entry) - REST_AT)
				return ride.call(u), t, time)
			anim.sound(str(sounds.get("base", "")), t)
			for index in range(3):
				var s := 1.0 + index * 0.55
				var times: Array[float] = run.times
				anim.halo(anim.fx, _at(points, s) + Vector3(0, 0.25, 0), 0.05, P.SNOW, t + times[mini(int((s - REST_AT) / float(run.step)), SPEED_STEPS)], 0.35, 0.5)
			t += time
			# Into the end stop: the bar swings down, the car knocks back and the
			# pip flies on with the car's speed.
			anim.move(parts.bar, "rotation:z", BAR_OPEN, t - 0.06, 0.08)
			anim.path_pose(cart, func(u: float) -> Transform3D: return _pose(points, run.to - JOLT * sin(u * PI)), t, JOLT_TIME)
			_jump_out(anim, state, t)
			var down := t + float(_flight(state).time)
			anim.cheer(down)
			if state.get("together", false): _catch(anim, parts.cup, down)
			# The chain pulls the empty car home, steadily.
			var home := _home_time(hard)
			anim.path_pose(cart, func(u: float) -> Transform3D:
				var s := lerpf(run.to, REST_AT, _pulled(u, HOME_EASE / home))
				if is_instance_valid(chain): _run_chain(chain, points, s - REST_AT)
				return _pose(points, s), t + JOLT_TIME + 0.05, home)
			# The pip's shadow: on what it climbs and lands on, none of its own
			# while it sits in the car, which casts one for both.
			var stop := t
			var whole := float(beats(state)[0].time)
			anim.ride_ground(func(here: Vector3, u: float) -> float:
				var at := u * whole
				if (at >= seated and at <= stop) or (at >= boarding and at < seated and here.z < 0.0): return INF
				return _floor_under(here, state), 0.0, whole)
		"together":
			# A look the way out, then over the rim onto the grass.
			anim.turn_to(CUP_OUT - CUP_SEAT, 0.0, 0.2)
			var out := UPGRADE_TIMES.together - 0.2
			anim.sit(1.0, 0.0, 0.1, 0.12)
			anim.rider_call(&"play_hop", [out, Anim.HOP_CONTACT], 0.2)
			anim.carry(_out_of_cup(_flight(state).to), 0.2, out)
			anim.halo(anim.fx, CUP + Vector3(0, 0.55, 0), 0.4, P.MINT, 0.2, 0.25, 0.2)
			anim.ride_ground(func(here: Vector3, _u: float) -> float: return _floor_under(here, state), 0.0, UPGRADE_TIMES.together)
			anim.sound(str(sounds.get("together", "")), 0.0)
		"hard":
			anim.burst(anim.fx, Track.LOOP_CENTER, 8, Track.LOOP_RADIUS, 0.0, 0.4)
			anim.sound(str(sounds.get("hard", "")), 0.0)
		"top":
			# One push out and back; the wheel turns as far as it rolls.
			var barrow: Node3D = parts.barrow
			var wheel: Node3D = parts.wheel
			var rests := barrow.transform
			var still := wheel.transform
			var rolled := func(u: float) -> float: return sin(u * PI) * BARROW_ROLLS if u < 1.0 else 0.0
			anim.path_pose(barrow, func(u: float) -> Transform3D: return rests.translated(Vector3(rolled.call(u), 0, 0)), 0.0, UPGRADE_TIMES.top)
			anim.path_pose(wheel, func(u: float) -> Transform3D:
				return Transform3D(Basis(GoalStyles.AXLE, rolled.call(u) / (GoalStyles.WHEEL * BARROW_AT.basis.x.length())) * still.basis, still.origin), 0.0, UPGRADE_TIMES.top)
			anim.sound(str(sounds.get("top", "")), 0.0)

## The floor under a pip carried about this keepsake: a stair tread, the cup's
## cushion, or the grass.
static func _floor_under(here: Vector3, state: Dictionary) -> float:
	for step: Vector3 in STEPS:
		if absf(here.x - step.x) <= 0.12 and absf(here.z - step.z) < 0.24 and here.y > step.y - 0.35: return step.y
	if state.get("together", false) and Vector2(here.x - CUP.x, here.z - CUP.z).length() < 0.45 and here.y > CUP_SEAT.y - 0.1: return CUP_SEAT.y
	return 0.0

## Over the cup's rim from where it landed: up first, then across, down onto the grass.
static func _out_of_cup(from: Vector3) -> Callable:
	var over := _over(from, CUP_OUT, 1.0)
	return func(t: float) -> Vector3: return over.call(minf(t / Anim.HOP_CONTACT, 1.0))

## The cup takes the pip: it gives, rocks and settles, and puffs.
func _catch(anim: RefCounted, cup: Node3D, at: float) -> void:
	anim.sit(0.0, 1.0, at, 0.12)
	anim.move(cup, "scale", Vector3(1.03, 0.9, 1.03), at, 0.07, Tween.TRANS_SINE, Tween.EASE_OUT)
	anim.move(cup, "scale", Vector3.ONE, at + 0.07, 0.2, Tween.TRANS_BACK, Tween.EASE_OUT)
	var swing := [0.06, -0.04, 0.02, 0.0]
	for index in range(swing.size()): anim.move(cup, "rotation:z", -float(swing[index]), at + index * 0.11, 0.11)
	for index in range(8):
		var angle := index * TAU / 8
		var out := Vector3(cos(angle), 0, sin(angle))
		var puff: MeshInstance3D = anim.spawn(anim.fx, P.low_sphere(0.085), P.clear(P.CREAM, 0.85), CUP + out * 0.46 + Vector3(0, 0.65, 0), Vector3.ZERO, Vector3.ONE * 0.2)
		anim.set_at(puff, "visible", true, at)
		anim.move(puff, "position", CUP + out * 0.74 + Vector3(0, 0.82, 0), at, 0.32, Tween.TRANS_QUAD, Tween.EASE_OUT)
		anim.move(puff, "scale", Vector3.ONE, at, 0.1)
		anim.move(puff, "scale", Vector3.ONE * 0.1, at + 0.1, 0.24, Tween.TRANS_QUAD, Tween.EASE_IN)
		anim.set_at(puff, "visible", false, at + 0.34)

## The seated pip's lean: back as the car speeds up, forward as it brakes, and
## further forward into the stop.
func _lean(anim: RefCounted, hard: bool, at: float) -> void:
	var pip: Node3D = anim.rider
	if anim.reduced or anim.tween == null or pip == null or not pip.has_method(&"set_ride_pose"): return
	var time := _ride_time(hard)
	var lean := func(u: float) -> void:
		if is_instance_valid(pip): pip.set_ride_pose(1.0, Vector3(_lean_at(hard, u * time), 0, 0))
	var from := minf(0.15, time)
	anim.tween.tween_method(lean, from / time, 1.0, time - from).set_delay(anim.start + at + from)

static func _lean_at(hard: bool, at: float) -> float:
	var push := clampf(-_accel(hard, _along(hard, at)) * LEAN_PER_ACCEL, -LEAN_MOST, LEAN_MOST)
	return push + LEAN_KNOCK * smoothstep(_ride_time(hard) - 0.15, _ride_time(hard), at)

## Tipped out of the seat with the car's speed, head first over the top of the
## arc and feet first again by the time it is down, with a squash.
func _jump_out(anim: RefCounted, state: Dictionary, at: float) -> void:
	var hard: bool = state.get("hard", false)
	var flight := _flight(state)
	var time: float = flight.time
	var whole := time / Anim.HOP_CONTACT
	var ahead := _pose(_points(hard), _run(hard).to).basis.x
	var tilt := atan2(ahead.y, ahead.x)
	anim.turn_to(Vector3.RIGHT, at, 0.2)
	anim.rider_call(&"play_hop", [whole, Anim.HOP_CONTACT], at)
	anim.carry(func(u: float) -> Vector3: return _fly(flight, u * whole), at, whole,
		func(u: float) -> Basis:
			var share := u * whole / time
			var angle := lerpf(tilt, -TIP, smoothstep(0.0, 0.4, share)) if share < 0.45 else lerpf(-TIP, 0.0, smoothstep(0.45, 0.85, share))
			return Basis(Vector3.BACK, angle))
	var pip: Node3D = anim.rider
	if anim.reduced or anim.tween == null or pip == null or not pip.has_method(&"set_ride_pose"): return
	var from := _lean_at(hard, _ride_time(hard))
	var rise := func(u: float) -> void:
		if is_instance_valid(pip): pip.set_ride_pose(1.0 - u, Vector3(from * (1.0 - u), 0, 0))
	anim.tween.tween_method(rise, 0.0, 1.0, time * 0.5).set_delay(anim.start + at)

## Walking up to the front of the boarding stair.
func trigger() -> Dictionary:
	return {"area": Rect2(-1.75, 0.67, 1.05, 0.45)}

## In front of the stair's foot: the first hop from here clears the taller steps.
const BOARDING := Rect2(-1.75, 0.67, 0.35, 0.45)

## Set off from anywhere else (beside or behind the stair, under the rails, or
## the far end of the walk-up), the pip hops round to the stair's foot first.
func ride_start(_state: Dictionary, from: Vector3) -> Variant:
	return start_in(BOARDING, from)

## Where the pip's head would meet the track: under all of it from the station
## to its end, a head's half width either side. The hops round to the stair, and
## the pip walking, go past its ends instead.
func ride_overhead(_state: Dictionary) -> Array[Rect2]:
	return [Rect2(-1.38, -0.65, 2.95, 1.3)]

func solids(state: Dictionary) -> Array[Rect2]:
	var hard: bool = state.get("hard", false)
	var result: Array[Rect2] = [Rect2(-1.66, -0.02, 1.0, 0.54)]
	for post: Vector3 in (Track.LOOP_POSTS if hard else Track.BASE_POSTS): result.append(Rect2(post.x - 0.09, post.z - 0.09, 0.18, 0.18))
	if state.get("together", false): result.append_array(round_solid(Vector2(CUP.x, CUP.z), 0.55))
	if hard: result.append(Rect2(0.95, -1.1, 0.28, 0.28))
	if state.get("top", false): result.append(BARROW_SOLID)
	return result

func footprint() -> Rect2:
	return Rect2(-1.8, -1.1, 4.1, 2.25)
