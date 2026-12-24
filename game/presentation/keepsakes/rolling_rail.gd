extends "res://presentation/keepsakes/keepsake_builder.gd"
## The Rolling Home keepsake: a small rollercoaster. Walking up to the boarding
## stair beside the car sets the pip climbing it and hopping into the seat, and
## it rides happy down the drop to the far end and hops off; its Explore action
## pressed from anywhere else first hops the pip round to the stair's foot
## (ride_start()). A tap sends the car along empty. Hard: a full loop, part of
## the track, and the car goes over it upside down with the pip still in its
## seat. Together: a mint catch cup past the end that the pip hops into.
## Together Hard: a gold bell over the way out rings as the pip passes under.
##
## The car runs on Track's points, the ones the rails are modelled along
## (rail_curve.gd, written by models/keepsake_rail.py), with an axle either side
## of its middle on the line, so its wheels stay on the rails at any slope.
const P = preload("res://presentation/keepsakes/keepsake_parts.gd")
const Bell = preload("res://presentation/kit/pieces/bell.gd")
const Models = preload("res://presentation/kit/models.gd")
const Track = preload("res://presentation/keepsakes/rail_curve.gd")
## The two tracks, stair and car (models/keepsake_rail.py).
const MODEL := "res://assets/models/keepsake_rail.glb"
const LOOK := {"timber": P.WOOD, "timber_light": P.WOOD_LIGHT, "tie": Color("b08a62"), "stone": P.STONE, "iron": P.SLATE_DARK, "tread": P.STEP,
	"body": P.PEACH, "trim": P.CREAM, "cushion": P.MINT}
## The upgrades (models/keepsake_rail_up.py): the loop's post, the Together cup, the bell post.
const UP_MODEL := "res://assets/models/keepsake_rail_up.glb"
const UP_LOOK := {"timber": P.WOOD, "timber_light": P.WOOD_LIGHT, "tie": Color("b08a62"), "stone": P.STONE, "iron": P.SLATE_DARK, "slate_dark": P.SLATE_DARK,
	"slate": P.SLATE, "snow": P.SNOW, "mint": P.MINT, "mint_deep": P.MINT_DEEP, "cushion": P.CREAM, "gold": P.GOLD}
const CUP := Vector3(1.75, 0, 0.2)
## Where the gold bell's beam holds it, over the way out.
const BELL := Vector3(1.48, 2.5, 0.22)
## The pip's face from landing in the seat until it is down (keepsake_anim.gd ride_face).
const RIDE_FACE := &"joy"
## Where the pip sits in the car, from the car's origin on the rails: its body
## on the bench's cushion, clear of the backrest and the lap bar.
const SEAT := Vector3(0, 0.365, 0)
## Which way the seated pip looks, in the car's frame: ahead, turned enough
## toward the Home camera to show its face.
const LOOK_AHEAD := Vector3(0.64, 0, 0.77)
## Half the distance between the car's axles.
const AXLE := 0.22
## How far along the track the car waits at the stair, and how far short of its end it stops.
const REST_AT := 0.47
const STOP_SHORT := 0.5
## The stair's treads, climbing to the car's side, and the hop over that side into the seat.
const STEPS: Array[Vector3] = [Vector3(-1.53, 0.28, 0.22), Vector3(-1.29, 0.56, 0.22), Vector3(-1.05, 0.84, 0.22), Vector3(-0.81, 1.12, 0.22)]
const STEP_TIME := 0.13
const CLIMB_HEIGHT := 0.16
const BOARD_TIME := 0.26
const BOARD_HEIGHT := 0.5
## Out of the car over its nose and down.
const OFF_TIME := 0.35
const OFF_HEIGHT := 0.55
## The ride's and the roll home's lengths, on the base track and round the loop.
const RIDE_TIME := [1.15, 2.4]
const HOME_TIME := [0.5, 0.7]
## The car speeds up with the drop below this height and slows as it climbs toward it.
const RUN_HEIGHT := 2.7
const TIME_STEPS := 96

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

## How the car stands `s` metres along: on the line between its two axles, x
## the way it goes and y the track's own up (into the loop, so head down at its top).
static func _pose(points: Array, s: float) -> Transform3D:
	var back := _at(points, s - AXLE)
	var front := _at(points, s + AXLE)
	var ahead := (front - back).normalized()
	var up := Vector3(-ahead.y, ahead.x, 0).normalized()
	up = (up - ahead * up.dot(ahead)).normalized()
	return Transform3D(Basis(ahead, up, ahead.cross(up)), (back + front) * 0.5)

## The car's ride, as (t from 0 to 1) -> its pose: from the stair to near the
## end, setting off gently, fast at the foot of the drop, slower over the loop's
## top and easing to a stop.
static func _ride(hard: bool) -> Callable:
	var points := _points(hard)
	var from := REST_AT
	var to := _length(points) - STOP_SHORT
	var times: Array[float] = [0.0]
	var step := (to - from) / TIME_STEPS
	for index in range(TIME_STEPS):
		var s := from + (index + 0.5) * step
		var speed := sqrt(maxf(0.25, RUN_HEIGHT - _at(points, s).y))
		speed *= sqrt(clampf((s - from + 0.06) / 0.7, 0.0, 1.0)) * sqrt(clampf((to - s + 0.06) / 0.6, 0.0, 1.0))
		times.append(times[index] + step / speed)
	var total: float = times[TIME_STEPS]
	return func(t: float) -> Transform3D:
		var at := clampf(t, 0.0, 1.0) * total
		var index := clampi(times.bsearch(at), 1, TIME_STEPS)
		var share := (at - times[index - 1]) / maxf(0.0001, times[index] - times[index - 1])
		return _pose(points, from + (index - 1 + clampf(share, 0.0, 1.0)) * step)

## The empty car rolling back to the stair, the way it came.
static func _roll_home(hard: bool) -> Callable:
	var points := _points(hard)
	var to := _length(points) - STOP_SHORT
	return func(t: float) -> Transform3D: return _pose(points, lerpf(to, REST_AT, smoothstep(0.0, 1.0, t)))

## A hop that rises first and then crosses, over a side of the car or its nose.
static func _over(from: Vector3, to: Vector3, height: float) -> Callable:
	return func(t: float) -> Vector3: return from.lerp(to, t) + Vector3(0, sin(sqrt(clampf(t, 0.0, 1.0)) * PI) * height, 0)

func build(root: Node3D, state: Dictionary) -> Dictionary:
	var hard: bool = state.get("hard", false)
	Models.still(MODEL, "rail_track_hard" if hard else "rail_track", LOOK, root)
	Models.still(MODEL, "rail_stand", LOOK, root)
	var cart := P.pivot(root, Vector3.ZERO, "Cart")
	cart.transform = _pose(_points(hard), REST_AT)
	Models.moving(MODEL, "rail_cart", LOOK, cart, false)
	var parts := {"cart": cart}
	if hard: Models.still(UP_MODEL, "rail_hoop", UP_LOOK, root).name = "Footing"
	if state.get("together", false): Models.still(UP_MODEL, "rail_cup", UP_LOOK, root)
	if state.get("top", false):
		Models.still(UP_MODEL, "rail_top", UP_LOOK, root)
		var bell := P.pivot(root, BELL, "GoldBell")
		Bell.hold(parts, "bell", Bell.build(bell, Vector3(0, -0.03, 0), Vector2(0.6, 0.38), "loop", P.GOLD_DEEP, P.gold(), true, true))
	return parts

## Where the pip ends: in the mint cup with Together, else on the grass past the end.
static func _off(state: Dictionary) -> Vector3:
	return CUP + Vector3(0, 0.2, 0) if state.get("together", false) else Vector3(1.6, 0, 0.75)

func beats(state: Dictionary) -> Array:
	var result: Array = [{"beat": "base", "time": 3.95 if state.get("hard", false) else 2.5}]
	for beat: String in UPGRADES:
		if state.get(beat, false): result.append({"beat": beat, "time": 0.55 if beat == "top" else 0.4})
	return result

func play(beat: String, anim: RefCounted, parts: Dictionary, state: Dictionary) -> void:
	var sounds: Dictionary = state.get("sounds", {})
	var hard: bool = state.get("hard", false)
	var cart: Node3D = parts.cart
	match beat:
		"base":
			var ride := _ride(hard)
			var rest: Transform3D = ride.call(0.0)
			var seat: Vector3 = rest * SEAT
			# Up the stair and over the car's side into the seat.
			var t: float = anim.hops([anim.rider_from] + STEPS, 0.0, STEP_TIME, CLIMB_HEIGHT)
			anim.rider_call(&"play_hop", [BOARD_TIME, 1.0], t)
			anim.carry(_over(STEPS[STEPS.size() - 1], seat, BOARD_HEIGHT), t, BOARD_TIME)
			t = t + BOARD_TIME if anim.rider != null else 0.3
			# Sat in the car, happy until it is down.
			anim.ride_face(RIDE_FACE, t)
			anim.ride_seat(ride, SEAT, LOOK_AHEAD, t, RIDE_TIME[int(hard)])
			anim.path_pose(cart, ride, t, RIDE_TIME[int(hard)])
			anim.sound(str(sounds.get("base", "")), t)
			var points := _points(hard)
			for index in range(4): anim.halo(anim.fx, _at(points, 1.0 + index * 0.6) + Vector3(0, 0.25, 0), 0.05, P.SNOW, t + RIDE_TIME[int(hard)] * (0.2 + index * 0.18), 0.35, 0.5)
			t += RIDE_TIME[int(hard)]
			anim.cheer(t + OFF_TIME)
			# Off at the end, and the car rolls home along the rails.
			var last: Transform3D = ride.call(1.0)
			var out := _over(last * SEAT, _off(state), OFF_HEIGHT)
			var tilt := last.basis.get_rotation_quaternion()
			anim.carry(out, t, OFF_TIME, func(u: float) -> Basis: return Basis(tilt.slerp(Quaternion.IDENTITY, u)))
			anim.path_pose(cart, _roll_home(hard), t + 0.05, HOME_TIME[int(hard)])
		"together":
			# Out of the mint cup and onto the grass.
			anim.carry(anim.arc(_off(state), CUP + Vector3(0, 0, 0.75), 0.4), 0.0, 0.35)
			anim.halo(anim.fx, CUP + Vector3(0, 0.35, 0), 0.4, P.MINT, 0.0, 0.3, 0.25)
			anim.sound(str(sounds.get("together", "")), 0.0)
		"hard":
			anim.burst(anim.fx, Track.LOOP_CENTER, 8, Track.LOOP_RADIUS, 0.0, 0.4)
			anim.sound(str(sounds.get("hard", "")), 0.0)
		"top":
			var bell: Node3D = parts.bell
			brighten(anim, bell, 0.0)
			anim.sound(str(sounds.get("top", "")), Bell.ring(anim, bell, 0.0))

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
	var result: Array[Rect2] = [Rect2(-1.66, -0.02, 0.98, 0.48)]
	for post: Vector3 in (Track.LOOP_POSTS if hard else Track.BASE_POSTS): result.append(Rect2(post.x - 0.09, post.z - 0.09, 0.18, 0.18))
	if state.get("together", false): result.append_array(round_solid(Vector2(CUP.x, CUP.z), 0.48))
	if hard: result.append(Rect2(0.91, -1.1, 0.36, 0.36))
	if state.get("top", false): result.append(Rect2(BELL.x - 0.1, -0.96, 0.2, 0.2))
	return result

func footprint() -> Rect2:
	return Rect2(-1.8, -1.1, 4.1, 2.25)
