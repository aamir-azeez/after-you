extends SceneTree
## The hop from stepping stone to stone (kit/stone_hops.gd). A world's pip hops only
## when the simulation does: fly() takes the pip's "hop" from each snapshot and the
## body follows the arc by how far the drawn pip has come from take-off to landing,
## so the drawn leap lasts the flight's ticks, squats on the rim through the squat
## ticks, lands once, and a pip walking anywhere (a stone's edge included) is never
## lifted. An ending's walk hops over its own landings by where it is drawn. The lift
## moves only the body, never the root, and Reduce motion draws less.
const StoneHops = preload("res://presentation/kit/stone_hops.gd")
const HopPath = preload("res://core/physical/hop_path.gd")
const Spirit = preload("res://presentation/spirit_visual.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_arc()
	_flight()
	_body()
	print("STONE HOPS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## An ending's row (services/ending_scene.gd hop_rows): three stones 0.8 m wide 1.2 m apart and both banks.
func _row(across_x: bool) -> StoneHops:
	var hops := StoneHops.new()
	var spots: Array = [{"at": Vector2(-2.0, 0.0), "radius": 0.0}]
	for along: float in [-1.2, 0.0, 1.2]: spots.append({"at": Vector2(along, 0.0), "radius": 0.4})
	spots.append({"at": Vector2(2.0, 0.0), "radius": 0.0})
	for spot: Dictionary in spots: spot.at = Vector2(10, 4) + (spot.at as Vector2 if across_x else Vector2(0.0, (spot.at as Vector2).x))
	hops.rows = [{"kind": "stone", "spots": spots}]
	return hops

func _lift(hops: StoneHops, at: Vector2) -> float:
	return hops.apply_probe(at).x

func _arc() -> void:
	for across_x: bool in [true, false]:
		var hops := _row(across_x)
		var at := func(along: float, aside: float = 0.0) -> Vector2: return Vector2(10 + along, 4 + aside) if across_x else Vector2(10 + aside, 4 + along)
		_check(_lift(hops, at.call(0.0)) == 0.0 and _lift(hops, at.call(1.2)) == 0.0 and _lift(hops, at.call(-1.2)) == 0.0, "An ending's pip on a stone's middle is not lifted")
		var peak: float = _lift(hops, at.call(0.6))
		_check(is_equal_approx(peak, StoneHops.FEEL.height.stone), "Half way between two stones is the top of the hop")
		_check(_lift(hops, at.call(0.5)) > 0.0 and _lift(hops, at.call(0.5)) < peak and _lift(hops, at.call(0.7)) < peak, "The hop rises and falls either side of the top")
		_check(_lift(hops, at.call(0.39)) == 0.0 and _lift(hops, at.call(0.81)) == 0.0, "On a stone's top, rim included, an ending's pip rests")
		_check(_lift(hops, at.call(-2.5)) == 0.0 and _lift(hops, at.call(0.6, 1.0)) == 0.0, "On the banks and far beside the row there is no hop")
	# The arc: a parabola at no hang, flatter at the top as the hang grows, always 0 at the ends and the height at the middle.
	_check(StoneHops.arc(0.0, 0.3) == 0.0 and StoneHops.arc(1.0, 0.3) == 0.0 and is_equal_approx(StoneHops.arc(0.5, 0.3), 0.3), "The arc starts and ends on the stones and tops out at its height")
	_check(StoneHops.arc(0.25, 0.3) > 0.3 * 0.75 - 0.001, "The top hangs: a quarter of the way it is at least as high as a plain parabola")

## A world's pip, fed snapshots of a real simulated hop: the body is lifted exactly while the drawn pip is
## between take-off and landing, crouches through the squat ticks, lands once; walking is never lifted.
func _flight() -> void:
	var spirit := Spirit.new()
	root.add_child(spirit)
	var landed := [0]
	spirit.hop_landed.connect(func(_kind: String) -> void: landed[0] += 1)
	var hops := StoneHops.new()
	var from := 100
	var to := 148
	var total := HopPath.total_ticks(from, to)
	var drawn := Vector2(1.0, 0.3)
	var lifted_frames := 0
	var squat_frames := 0
	var walked_lift := 0.0
	# A walk up to the rim: never lifted, never squatting.
	for tick in range(6):
		var player := {"x": 60 + tick * 8, "z": 30}
		hops.fly("p0", player)
		drawn = drawn.lerp(Vector2(player.x, player.z) * 0.01, 0.5)
		hops.apply(spirit, drawn, "p0")
		walked_lift = maxf(walked_lift, spirit.hop_lift + spirit.hop_crouch)
	for tick in range(total + 24):
		var player := {"x": HopPath.flight(from, to, tick), "z": 30}
		if tick < total: player["hop"] = [1, 0, tick, from, to]
		hops.fly("p0", player)
		# Two drawn frames a tick, the drawn pip easing after the simulation's as the world's does.
		for frame in range(2):
			drawn = drawn.lerp(Vector2(player.x, player.z) * 0.01, 0.23)
			hops.apply(spirit, drawn, "p0")
			if spirit.hop_lift > 0.01: lifted_frames += 1
			if spirit.hop_squat: squat_frames += 1
	var air := HopPath.air_ticks(from, to)
	_check(walked_lift == 0.0, "Walking to the rim is never lifted or crouched")
	# The drawn pip eases a few frames behind the simulation's (island_world _process), so its leap ends a little later.
	_check(lifted_frames >= air * 2 - 4 and lifted_frames <= air * 2 + 12, "The drawn leap lasts the flight: %d frames lifted over 1 cm for %d air ticks" % [lifted_frames, air])
	_check(squat_frames >= HopPath.SQUAT_TICKS * 2 - 2, "The pip squats on the rim through the squat ticks: %d frames" % squat_frames)
	_check(landed[0] == 1 and spirit.hop_lift == 0.0 and not hops.flights.has("p0"), "The hop lands once and is done")
	# A hop that ends anywhere but its landing (a fall, a new start) is dropped at once.
	hops.fly("p0", {"x": 120, "z": 30, "hop": [1, 0, HopPath.SQUAT_TICKS + 3, from, to]})
	hops.fly("p0", {"x": 0, "z": 0})
	_check(not hops.flights.has("p0"), "A hop cut short leaves nothing in the air")
	# Landing and walking straight on (then the next hop): the drawn pip, a little behind, still comes
	# all the way down, never dropped from the air in one frame.
	landed[0] = 0
	drawn = Vector2(float(from), 30.0) * 0.01
	var last := 0.0
	var drop := 0.0
	var next_from := to + 40
	var next_to := next_from + 48
	var walk := (next_from - to) / 8
	for tick in range(total + walk + total + 12):
		var player := {"x": HopPath.flight(from, to, tick), "z": 30}
		if tick < total: player["hop"] = [1, 0, tick, from, to]
		elif tick < total + walk: player.x = mini(to + (tick - total) * 8, next_from)
		else:
			var into := tick - total - walk
			player.x = HopPath.flight(next_from, next_to, into)
			if into < total: player["hop"] = [1, 0, into, next_from, next_to]
		hops.fly("p0", player)
		for frame in range(2):
			drawn = drawn.lerp(Vector2(player.x, player.z) * 0.01, 0.23)
			hops.apply(spirit, drawn, "p0")
			drop = maxf(drop, last - spirit.hop_lift)
			last = spirit.hop_lift
	_check(drop < 0.06 and landed[0] == 2 and not hops.flights.has("p0"), "Walking on from a landing the drawn pip still comes down smoothly: largest drop %.3f m a frame, %d landings" % [drop, landed[0]])
	spirit.free()

func _body() -> void:
	var spirit := Spirit.new()
	root.add_child(spirit)
	spirit.position = Vector3(3, 1, 2)
	var placed := spirit.transform
	var shadow := spirit.ground_shadow.transform
	spirit.hop_lift = 0.1
	spirit.advance_motion(Vector3.ZERO, 1.0 / 60.0, false)
	_check(is_equal_approx(spirit.facing.position.y, 0.1), "The body lifts by the hop")
	_check(spirit.transform == placed and spirit.ground_shadow.transform == shadow, "The root and the shadow never move")
	spirit.advance_motion(Vector3.ZERO, 1.0 / 60.0, true)
	_check(spirit.facing.position.y > 0.0 and spirit.facing.position.y < 0.1, "Reduce motion keeps a tiny lift")
	spirit.hop_lift = 0.0
	spirit.hop_crouch = 1.0
	spirit.hop_squat = true
	spirit.motion_blend = 0.0
	spirit.advance_motion(Vector3.ZERO, 1.0 / 60.0, false)
	var crouched: float = spirit.upper_body.scale.y
	spirit.hop_crouch = 0.0
	spirit.hop_squat = false
	spirit.advance_motion(Vector3.ZERO, 1.0 / 60.0, false)
	_check(crouched < spirit.upper_body.scale.y, "A pip squatting on the rim (standing still) is squashed down before it springs")
	spirit.reset_motion()
	_check(spirit.hop_lift == 0.0 and spirit.facing.position.y == 0.0 and not spirit.hop_squat, "A reset lands the pip")
	spirit.free()

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
