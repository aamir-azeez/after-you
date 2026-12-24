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
##   "near"   m: a pip this close sets it off, "again" seconds apart at least (0 or none: it takes no notice)
##   "phase"  seconds its clock runs ahead, so two of a kind never move together
const META := &"lively"
## When a pip last set it off (its own clock), and the side the pip was on (x).
const WOKEN := &"lively_woken"
const SIDE := &"lively_side"
const REST := &"lively_rest"
const LONG_AGO := -1000.0
## A hopper stays off its spot this long (s) before it hops back.
const HOP_STAY := 2.4
const HOP_TIME := 0.55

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

## Poses `nodes` at `time` (s) for pips standing at `pips` (world space, m).
static func advance(nodes: Array[Node3D], time: float, pips: PackedVector3Array) -> void:
	for node: Node3D in nodes:
		if not is_instance_valid(node): continue
		var how: Dictionary = node.get_meta(META)
		var clock := time + float(how.get("phase", 0.0))
		_notice(node, how, clock, pips)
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
			"drift":
				var share := fposmod(clock / float(how.period), 1.0)
				node.position = Vector3(lerpf(float(how.from), float(how.to), share), rest.origin.y + 0.025 * sin(clock * 1.1), rest.origin.z)
				node.basis = rest.basis * Basis(Vector3.BACK, 0.03 * sin(clock * 0.8))

## Back to every rest pose (Reduce motion).
static func still(nodes: Array[Node3D]) -> void:
	for node: Node3D in nodes:
		if is_instance_valid(node) and node.transform != node.get_meta(REST): node.transform = node.get_meta(REST)

static func _axis(axis: String) -> Vector3:
	return Vector3.RIGHT if axis == "x" else Vector3.UP if axis == "y" else Vector3.BACK

static func _notice(node: Node3D, how: Dictionary, clock: float, pips: PackedVector3Array) -> void:
	var near := float(how.get("near", 0.0))
	if near <= 0.0 or clock - float(node.get_meta(WOKEN, LONG_AGO)) < float(how.get("again", 4.0)): return
	var at := node.global_position
	for pip: Vector3 in pips:
		if Vector2(pip.x - at.x, pip.z - at.z).length() > near: continue
		node.set_meta(WOKEN, clock)
		node.set_meta(SIDE, -1.0 if pip.x > at.x else 1.0)
		return

static func _flit(node: Node3D, how: Dictionary, rest: Transform3D, clock: float, since: float) -> void:
	var reach := float(how.get("reach", 0.35))
	var up := 0.0
	if since < 3.4:
		up = sin(PI * since / 3.4)
		reach *= 1.0 + 1.6 * up
	var at := Vector3(sin(clock * 0.9) * reach, 0.1 * sin(clock * 2.3) + 0.75 * up, sin(clock * 1.33 + 0.8) * reach * 0.6)
	var ahead := Vector3(cos(clock * 0.9) * 0.9, 0, cos(clock * 1.33 + 0.8) * 1.33 * 0.6)
	node.transform = Transform3D(Basis(Vector3.UP, atan2(ahead.x, ahead.z)).scaled(rest.basis.get_scale()), rest.origin + at)
	var beat := 0.55 + 0.75 * sin(clock * (15.0 + 8.0 * up))
	(node.get_node("WingR") as Node3D).rotation.z = beat
	(node.get_node("WingL") as Node3D).rotation.z = beat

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
