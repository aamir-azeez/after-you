extends RefCounted
## World kit: small things that live beside the path and notice a pip walking by (show only: nothing here reaches a
## simulation, a recording or a puzzle). A prop's moving node carries the meta "lively", a dictionary that says how it
## moves; the world gathers those nodes as it dresses a stage (island_world.gd _dressed_prop) and calls advance() with its
## own clock. Under Reduce motion each keeps its rest pose.
##   "move"   "sway"   swings round "axis" ("x", "y" or "z") by "angle" (radians): a bag on a hook, a line of flags
##            "spin"   turns round z by "rate" (radians a second): a pinwheel
##            "flit"   a butterfly: wanders "reach" m round its spot, its children WingL and WingR beating
##            "hop"    a chick: pecks now and then, and hops "reach" m off along x when a pip comes close
##            "drift"  sails from "from" to "to" (x, m) once every "period" seconds, for good: a boat far out
##   "squash" a mushroom cap: breathes a little, and squashes and springs back by "angle" (a share of its height) as a pip passes
##   "duck"   a mouse in its hole: peeps up and down by "reach" m, and drops out of sight for a while when a pip comes close
##   "turn"   looks round by itself by "angle" (radians) about y, and turns that far towards a pip that comes close
##   "slide"  slips "reach" m out along its own z as a pip comes close, stays a while and slips back (a drawer, which never quite shuts by itself)
##   "bob"    rides up and down by "reach" m and leans by "angle"; a pip close by sets it swinging
##   "pop"    a soap bubble: hangs swaying by "reach" m, bursts when a pip comes close and blows up again a while later
##   "twirl"  spins flat on the floor "turns" times round when a pip bumps it, and settles: a dish
##   "skate"  a slippery thing: slides "reach" m off along x away from a pip that comes close, turning as it goes, and drifts back
##   "raise"  held still, then lifted "reach" m for a while, now and then and for a pip that comes close, or for as long as hold() says
##   "hat"    drops off its peg onto the head of a pip that walks by, rides along askew, slides off and hops back up;
##            one of a stand's hats at a time
##   "near"   m: a pip this close sets it off, "again" seconds apart at least (0 or none: it takes no notice)
##   "sound"  a cue (services/sound_cues.gd) it makes as a pip sets it off
##   "phase"  seconds its clock runs ahead, so two of a kind never move together
const META := &"lively"
## When a pip last set it off (its own clock), and the side the pip was on (x).
const WOKEN := &"lively_woken"
const SIDE := &"lively_side"
const REST := &"lively_rest"
## Since when hold() keeps it up (the caller's clock).
const HELD := &"lively_held"
const LONG_AGO := -1000.0
## A hopper stays off its spot this long (s) before it hops back.
const HOP_STAY := 2.4
const HOP_TIME := 0.55
## A mouse stays down this long (s).
const DUCK_STAY := 2.6
## A drawer stays out this long (s).
const SLIDE_STAY := 2.0
## A burst bubble is gone this long (s), then blows up again over BLOW.
const BURST := 0.09
const GONE := 2.2
const BLOW := 1.3
## A hat's way (s): down onto the head, along for the ride, off to the floor, lying there, back up to its peg. A head is this high (m).
const HAT := [0.32, 2.6, 0.45, 0.9, 0.55]
const HAT_HEAD := 0.78
const HAT_OUT := &"lively_hat_out"
const HAT_AT := &"lively_hat_at"
const WHO := &"lively_who"

## Marks `node` as lively in the way `how` says, at its present pose.
static func mark(node: Node3D, how: Dictionary) -> void:
	node.set_meta(META, how)
	node.set_meta(REST, node.transform)

## Every lively node of a built prop.
static func found(prop: Node3D) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for node: Node in prop.find_children("*", "Node3D", true, false):
		if node.has_meta(META): result.append(node as Node3D)
	return result

## Poses `nodes` at `time` (s) for pips standing at `pips` (world space, m), and answers the cues of those just set off.
static func advance(nodes: Array[Node3D], time: float, pips: PackedVector3Array) -> PackedStringArray:
	var sounds := PackedStringArray()
	for node: Node3D in nodes:
		if not is_instance_valid(node): continue
		var how: Dictionary = node.get_meta(META)
		var clock := time + float(how.get("phase", 0.0))
		if str(how.move) != "hat" or time >= float(node.get_parent().get_meta(HAT_OUT, LONG_AGO)):
			if _notice(node, how, clock, pips) and how.has("sound"): sounds.append(str(how.sound))
		var since := clock - float(node.get_meta(WOKEN, LONG_AGO))
		var rest: Transform3D = node.get_meta(REST)
		match str(how.move):
			"sway":
				var turn := float(how.get("angle", 0.08)) * (sin(clock * float(how.get("rate", 1.7))) + 5.0 * exp(-1.7 * since) * sin(since * 7.0))
				node.transform = rest * Transform3D(Basis(_axis(str(how.get("axis", "z"))), turn), Vector3.ZERO)
			"spin":
				# The extra turns a gust gives it settle for good, so it never jumps back.
				var turned := clock * float(how.get("rate", 1.2)) + (14.0 * (1.0 - exp(-0.9 * since)) if since < 60.0 else 0.0)
				node.transform = rest * Transform3D(Basis(Vector3.BACK, turned), Vector3.ZERO)
			"flit": _flit(node, how, rest, clock, since)
			"hop": _hop(node, how, rest, clock, since)
			"hat": node.transform = _hat(node, rest, time, clock - float(node.get_meta(WOKEN, LONG_AGO)), pips)
			"squash":
				var press := float(how.get("angle", 0.22)) * exp(-4.2 * since) * cos(since * 15.0) + 0.018 * sin(clock * 1.6)
				node.transform = rest * Transform3D(Basis.from_scale(Vector3(1.0 + press * 0.55, 1.0 - press, 1.0 + press * 0.55)), Vector3.ZERO)
			"duck":
				var peep := 0.5 + 0.5 * sin(clock * 0.8) * sin(clock * 0.31 + 1.0)
				if since < DUCK_STAY: peep = minf(peep, maxf(1.0 - since * 7.0, 0.0))
				elif since < DUCK_STAY + 1.0: peep *= since - DUCK_STAY
				node.transform = Transform3D(rest.basis * Basis(Vector3.UP, 0.5 * sin(clock * 0.47)), rest.origin + Vector3(0, float(how.get("reach", 0.12)) * (peep - 1.0), 0))
			"turn":
				var to_pip := smoothstep(0.0, 0.6, since) * (1.0 - smoothstep(3.0, 4.2, since))
				var look := float(how.get("angle", 0.6)) * lerpf(sin(clock * float(how.get("rate", 0.4))), -float(node.get_meta(SIDE, 1.0)), to_pip)
				node.transform = rest * Transform3D(Basis(Vector3.UP, look), Vector3.ZERO)
			"slide":
				var out := maxf(smoothstep(0.0, 0.35, since) * (1.0 - smoothstep(SLIDE_STAY, SLIDE_STAY + 0.5, since)), 0.12 * maxf(0.0, sin(clock * 0.9)))
				node.transform = Transform3D(rest.basis, rest.origin + rest.basis.z * float(how.get("reach", 0.2)) * out)
			"bob":
				var swing := float(how.get("angle", 0.05)) * (sin(clock * float(how.get("rate", 0.9))) + 4.0 * exp(-1.2 * since) * sin(since * 4.0))
				node.transform = Transform3D(rest.basis * Basis(_axis(str(how.get("axis", "z"))), swing), rest.origin + Vector3(0, float(how.get("reach", 0.05)) * sin(clock * float(how.get("rate", 0.9)) * 0.83 + 1.0), 0))
			"pop":
				var size := 1.0 + 0.04 * sin(clock * 3.1)
				if since < BURST: size += 0.5 * since / BURST
				elif since < GONE: size = 0.001
				elif since < GONE + BLOW: size *= smoothstep(0.0, 1.0, (since - GONE) / BLOW)
				var sway := float(how.get("reach", 0.08))
				node.transform = Transform3D(rest.basis.scaled(Vector3.ONE * maxf(size, 0.001)), rest.origin + Vector3(sway * sin(clock * 0.7), sway * sin(clock * 1.1 + 1.0), 0))
			"twirl":
				var round := float(how.get("turns", 3.0)) * TAU * (1.0 - exp(-1.6 * since)) if since < 30.0 else 0.0
				var tip := 0.13 * exp(-1.6 * since) * sin(since * 13.0) + 0.012 * sin(clock * 0.9)
				node.transform = rest * Transform3D(Basis(Vector3.RIGHT, tip) * Basis(Vector3.UP, round * -float(node.get_meta(SIDE, 1.0))), Vector3.ZERO)
			"skate":
				var off := (1.0 - exp(-5.0 * since)) * (1.0 - smoothstep(2.2, 3.4, since)) if since < 3.4 else 0.0
				var slid := float(node.get_meta(SIDE, 1.0)) * off
				var shiver := 0.12 * sin(clock * 9.0) * pow(maxf(sin(clock * 0.9), 0.0), 8.0)
				node.transform = Transform3D(rest.basis * Basis(Vector3.UP, slid * 4.0 + shiver), rest.origin + Vector3(slid * float(how.get("reach", 0.7)), 0, 0))
			"raise": node.transform = Transform3D(rest.basis, rest.origin + Vector3(0, float(how.get("reach", 0.3)) * maxf(_raise(clock, since), smoothstep(0.0, 0.3, time - float(node.get_meta(HELD, INF)))), 0))
			"drift":
				var share := fposmod(clock / float(how.period), 1.0)
				node.position = Vector3(lerpf(float(how.from), float(how.to), share), rest.origin.y + 0.025 * sin(clock * 1.1), rest.origin.z)
				node.basis = rest.basis * Basis(Vector3.BACK, 0.03 * sin(clock * 0.8))
	return sounds

## Back to every rest pose (Reduce motion).
static func still(nodes: Array[Node3D]) -> void:
	for node: Node3D in nodes:
		if is_instance_valid(node) and node.transform != node.get_meta(REST): node.transform = node.get_meta(REST)

## Keeps a "raise" up from `time` on, or lets it go again.
static func hold(node: Node3D, up: bool, time: float) -> void:
	if up == node.has_meta(HELD): return
	if up: node.set_meta(HELD, time)
	else: node.remove_meta(HELD)

static func _raise(clock: float, since: float) -> float:
	var now_and_then := fposmod(clock, 9.0)
	var asked := smoothstep(0.0, 0.25, since) * (1.0 - smoothstep(1.8, 2.3, since))
	return maxf(asked, smoothstep(0.0, 0.4, now_and_then) * (1.0 - smoothstep(1.4, 1.9, now_and_then)))

static func _axis(axis: String) -> Vector3:
	return Vector3.RIGHT if axis == "x" else Vector3.UP if axis == "y" else Vector3.BACK

static func _notice(node: Node3D, how: Dictionary, clock: float, pips: PackedVector3Array) -> bool:
	var near := float(how.get("near", 0.0))
	if near <= 0.0 or clock - float(node.get_meta(WOKEN, LONG_AGO)) < float(how.get("again", 4.0)): return false
	var at := node.global_position
	for index in range(pips.size()):
		var pip := pips[index]
		if Vector2(pip.x - at.x, pip.z - at.z).length() > near: continue
		node.set_meta(WOKEN, clock)
		node.set_meta(WHO, index)
		node.set_meta(SIDE, -1.0 if pip.x > at.x else 1.0)
		return true
	return false

## Where a butterfly is round its spot, and the way it flies: `reach` m out, `up` (0 to 1) of the way up and off.
static func wander(clock: float, reach: float, up: float) -> Transform3D:
	var at := Vector3(sin(clock * 0.9) * reach, 0.1 * sin(clock * 2.3) + 0.75 * up, sin(clock * 1.33 + 0.8) * reach * 0.6)
	var ahead := Vector3(cos(clock * 0.9) * 0.9, 0, cos(clock * 1.33 + 0.8) * 1.33 * 0.6)
	return Transform3D(Basis(Vector3.UP, atan2(ahead.x, ahead.z)), at)

## How far its wings are up as they beat (radians).
static func beat(clock: float, up: float) -> float:
	return 0.55 + 0.75 * sin(clock * (15.0 + 8.0 * up))

static func wings(node: Node3D, up: float) -> void:
	(node.get_node("WingR") as Node3D).rotation.z = up
	(node.get_node("WingL") as Node3D).rotation.z = up

static func _flit(node: Node3D, how: Dictionary, rest: Transform3D, clock: float, since: float) -> void:
	var reach := float(how.get("reach", 0.35))
	var up := 0.0
	if since < 3.4:
		up = sin(PI * since / 3.4)
		reach *= 1.0 + 1.6 * up
	var air := wander(clock, reach, up)
	node.transform = Transform3D(air.basis.scaled(rest.basis.get_scale()), rest.origin + air.origin)
	wings(node, beat(clock, up))

static func _hop(node: Node3D, how: Dictionary, rest: Transform3D, clock: float, since: float) -> void:
	var off := 0.0
	var lift := 0.0
	var side := float(node.get_meta(SIDE, 1.0))
	if since < HOP_TIME:
		off = since / HOP_TIME
		lift = absf(sin(off * PI * 2.0)) * 0.11
	elif since < HOP_TIME + HOP_STAY: off = 1.0
	elif since < HOP_TIME * 2.0 + HOP_STAY:
		off = 1.0 - (since - HOP_TIME - HOP_STAY) / HOP_TIME
		lift = absf(sin(off * PI * 2.0)) * 0.08
	var basis := rest.basis
	# It turns the way it goes, and looks back round when it is home.
	if off > 0.0: basis = Basis(Vector3.UP, PI / 2.0 * side * (1.0 if since < HOP_TIME + HOP_STAY else -1.0)).scaled(rest.basis.get_scale())
	# A peck every few seconds: three quick dips.
	var cycle := fposmod(clock, 4.6)
	if off == 0.0 and cycle < 1.2: basis = basis * Basis(Vector3.RIGHT, 0.55 * maxf(sin(cycle / 0.4 * TAU), 0.0))
	node.transform = Transform3D(basis, rest.origin + Vector3(side * off * float(how.get("reach", 0.4)), lift, 0))

static func _hat(node: Node3D, rest: Transform3D, time: float, since: float, pips: PackedVector3Array) -> Transform3D:
	var step := 0
	var left := since
	while step < HAT.size() and left >= float(HAT[step]):
		left -= float(HAT[step])
		step += 1
	if step >= HAT.size(): return rest * Transform3D(Basis(Vector3.BACK, 0.05 * sin(time * 1.3 + rest.origin.x * 4.0)), Vector3.ZERO)
	var share := left / float(HAT[step])
	var stand := node.get_parent() as Node3D
	if step < HAT.size() - 1: stand.set_meta(HAT_OUT, time + 1.0)
	var who := int(node.get_meta(WHO, 0))
	var side := float(node.get_meta(SIDE, 1.0))
	if step < 2 and who < pips.size(): node.set_meta(HAT_AT, stand.to_local(pips[who]) + Vector3(0, HAT_HEAD, 0))
	var head: Vector3 = node.get_meta(HAT_AT, rest.origin)
	var lies := Vector3(head.x + side * 0.5, head.y - HAT_HEAD + 0.02, head.z + 0.1)
	match step:
		0: return Transform3D(rest.basis, rest.origin.lerp(head, share * share))
		1: return Transform3D(rest.basis * Basis(Vector3.BACK, 0.12 + 0.16 * sin(time * 7.0)), head)
		2: return Transform3D(rest.basis * Basis(Vector3.BACK, -side * 1.2 * share), Vector3(lerpf(head.x, lies.x, share), lerpf(head.y, lies.y, share * share), lerpf(head.z, lies.z, share)))
		3: return Transform3D(rest.basis * Basis(Vector3.BACK, -side * 1.2 * (1.0 - share)), lies)
	return Transform3D(rest.basis, lies.lerp(rest.origin, smoothstep(0.0, 1.0, share)) + Vector3(0, sin(share * PI) * 0.35, 0))
