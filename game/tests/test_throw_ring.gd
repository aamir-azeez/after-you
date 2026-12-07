extends "res://tests/ability_witness.gd"
## The Throw's ground cue (presentation/kit/throw_ring.gd, kit/ability_fx.gd throw_rings):
## - the wind-up is read only from the recorded throw (Abilities.wind_at): none before
##   it, a filling ring (up to the recorded power) while it charges, then the recorded
##   aim, and none from the tick it is thrown;
## - the friend's pip beside a live turn (runtime friend_wind) shows exactly that, tick
##   for tick, and the live aim (presentation/throw_aim.gd wind) has the same shape;
## - the cue under a pip is a ring while it charges, the arrow pointing at the aim
##   (turned with the world), and nothing after release; Reduce motion swaps at once.
const Spirit = preload("res://presentation/spirit_visual.gd")
const Look = preload("res://presentation/spirit_look.gd")
const Aim = preload("res://presentation/throw_aim.gd")
const ThrowRing = preload("res://presentation/kit/throw_ring.gd")

func _suite() -> String:
	return "throw_ring"

func _throw_ring() -> void:
	_recorded()
	_live_aim()
	_cue()

func _recorded() -> void:
	var sim := _sim(level)
	_wear(sim, Catalog.THROW, 1)
	_fetch(sim)
	_go(sim, [-150, 60])
	var thrown_at := int(sim.tick)
	var power := 80
	var dir := 2
	_check(_use(sim, [power, dir]), "The throw is made")
	_still(sim, 10)
	var record := _export(sim)
	var frames: Array = Runtime.expand_recording_inputs(record)
	var total := Abilities.WIND_CHARGE_TICKS + Abilities.WIND_AIM_TICKS
	_check(Abilities.wind_at(frames, thrown_at - total).is_empty(), "No wind-up before its window")
	_check(Abilities.wind_at(frames, thrown_at + 1).is_empty(), "No wind-up once it is thrown")
	var first := Abilities.wind_at(frames, thrown_at - total + 1)
	_check(first.phase == "charge" and is_zero_approx(float(first.fill)), "The ring starts empty")
	var last_charge := Abilities.wind_at(frames, thrown_at - Abilities.WIND_AIM_TICKS)
	_check(last_charge.phase == "charge" and is_equal_approx(float(last_charge.fill), float(power) / 100.0), "The ring fills to the recorded power")
	var aim := Abilities.wind_at(frames, thrown_at - Abilities.WIND_AIM_TICKS + 1)
	_check(aim.phase == "aim" and int(aim.dir) == dir and int(aim.power) == power, "Then the arrow takes the recorded aim")
	_check(Abilities.wind_at(frames, thrown_at).phase == "aim", "It stays up until the throw's own tick")
	# The friend's pip beside turn two shows the same, tick for tick.
	var two := _sim(level, record)
	var seen := 0
	var fills: Array = []
	var matches := true
	for tick in range(thrown_at + 3):
		var wind: Dictionary = two.friend_wind()
		if wind != Abilities.wind_at(frames, tick): matches = false
		if not wind.is_empty():
			seen += 1
			if wind.phase == "charge": fills.append(float(wind.fill))
		if two.finished: break
		two.step({})
	_check(matches and seen == total, "The friend's pip shows the recorded wind-up tick for tick (%d of %d)" % [seen, total])
	var rising := true
	for index in range(1, fills.size()):
		if fills[index] < fills[index - 1]: rising = false
	_check(rising and fills.size() == Abilities.WIND_CHARGE_TICKS, "The ring only ever fills, over its charge ticks")
	_check(sim.friend_wind().is_empty(), "A first turn has no friend wind-up")

func _live_aim() -> void:
	var aim := Aim.new()
	var world := Node3D.new()
	var camera := Camera3D.new()
	var pip := Node3D.new()
	for node: Node in [world, camera, pip, aim]: root.add_child(node)
	_check(aim.wind().is_empty(), "A closed aim has no ring")
	aim.start(world, camera, pip, 90)
	var charge: Dictionary = aim.wind()
	_check(charge.phase == "charge" and int(charge.dir) == 90 and is_zero_approx(float(charge.fill)), "The aim opens as a charging ring")
	aim._clock = 0.55
	aim._process(0.0)
	_check(is_equal_approx(float(aim.wind().fill), float(aim._power) / 100.0) and float(aim.wind().fill) > 0.0, "The ring follows the power sweep")
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	aim._gui_input(tap)
	aim._clock = 0.0
	aim._process(0.0)
	var arrow: Dictionary = aim.wind()
	_check(arrow.phase == "aim" and int(arrow.dir) == 90 - Abilities.THROW_CONE_DEG, "A tap locks the power and the ring becomes the arrow at the sweep (%s)" % str(arrow))
	aim.cancel()
	_check(aim.wind().is_empty(), "A cancel closes it")
	for node: Node in [world, camera, pip, aim]: node.free()

func _cue() -> void:
	var spirit: Node3D = Spirit.new(Look.PEACH)
	root.add_child(spirit)
	var rings := {}
	var actors := {"p0": spirit}
	var ground: Color = (spirit.ground_ring.material_override as StandardMaterial3D).albedo_color
	Fx.throw_rings(rings, {"p0": {"phase": "charge", "power": 60, "dir": 0, "fill": 0.5}}, actors, Basis.IDENTITY, false)
	var cue: RefCounted = rings.get("p0")
	_check(cue != null and cue.root.get_parent() == spirit, "Charging puts a ring under the pip")
	for _frame in range(30): Fx.advance_rings(rings, 1.0 / 60.0)
	_check(cue.shown().ring and not cue.shown().arrow, "A charging pip shows the ring and no arrow")
	_check(is_equal_approx(cue.fill_share(), lerpf(ThrowRing.FILL_FROM, 1.0, 0.5)), "The ring has filled halfway")
	var look := (cue.root.get_node("ThrowRingTrack") as MeshInstance3D).material_override as StandardMaterial3D
	_check(Color(look.albedo_color, 1.0) == Color(ground, 1.0), "It is drawn in the pip's own ground ring colour")
	# The sweep: the ring turns into the arrow pointing at the recorded aim, in the world's turn.
	var turned := Basis(Vector3.UP, PI / 2.0)
	Fx.throw_rings(rings, {"p0": {"phase": "aim", "power": 60, "dir": 135, "fill": 1.0}}, actors, turned, false)
	for _frame in range(30): Fx.advance_rings(rings, 1.0 / 60.0)
	_check(rings.get("p0") == cue and cue.shown().arrow and not cue.shown().ring, "The ring turns into the arrow")
	var points: Vector3 = Basis(Vector3.UP, cue.arrow_heading()) * Vector3.RIGHT
	var want: Vector3 = turned * Vector3(cos(deg_to_rad(135.0)), 0.0, sin(deg_to_rad(135.0)))
	_check(points.distance_to(want) < 0.001, "The arrow points where the throw goes (%s, wanted %s)" % [str(points), str(want)])
	# Release: it fades out and the cue is let go.
	Fx.throw_rings(rings, {}, actors, turned, false)
	_check(rings.has("p0") and cue.shown().arrow, "It is still fading just after the release")
	for _frame in range(30): Fx.advance_rings(rings, 1.0 / 60.0)
	_check(rings.is_empty() and cue.root.is_queued_for_deletion(), "It is gone after the release")
	# Reduce motion swaps at once.
	var still := {}
	Fx.throw_rings(still, {"p0": {"phase": "charge", "power": 60, "dir": 0, "fill": 1.0}}, actors, Basis.IDENTITY, true)
	_check((still.p0 as RefCounted).shown().ring, "Reduce motion shows the ring at once")
	Fx.throw_rings(still, {"p0": {"phase": "aim", "power": 60, "dir": 0, "fill": 1.0}}, actors, Basis.IDENTITY, true)
	_check((still.p0 as RefCounted).shown().arrow and not (still.p0 as RefCounted).shown().ring, "and the arrow at once")
	(still.p0 as RefCounted).release()
	spirit.free()
