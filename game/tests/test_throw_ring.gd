extends "res://tests/ability_witness.gd"
## The Throw's ground cue (presentation/kit/throw_ring.gd, kit/ability_fx.gd throw_rings):
## - the wind-up is read only from the recorded throw (Abilities.wind_at): none before
##   it, a filling ring (up to the recorded power) while it charges, then the recorded
##   aim, and none from the tick it is thrown;
## - the friend's pip beside a live turn (runtime friend_wind) shows exactly that, tick
##   for tick, and the live aim (presentation/throw_aim.gd wind) has the same shape; the
##   aim's marker reads a lost landing, the cone, bands and marker stay on the world while the camera moves, and cancel() closes the aim with no throw; one
##   phone touch is one tap, a pause freezes the aim, and Pause keeps its own taps;
## - the cue under a pip is a ring while it charges, the arrow pointing at the aim
##   (turned with the world), and nothing after release; Reduce motion swaps at once.
const TapReach = preload("res://presentation/kit/tap_reach.gd")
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
	# The marker is the last point of the simulation's flight (simulation.gd throw_path, where the
	# world draws it), lost or not, seen by the camera from 5 m back; the cone opens from where the
	# pip stands in the rules ("feet"), never its drawn body.
	pip.position = Vector3(0, 0, -5)
	var feet := Vector3(0.3, 0.0, -5.0)
	var flight := PackedVector3Array([feet + Vector3(0, 0.75, 0), feet + Vector3(0.5, 1.6, 0), feet + Vector3(1.0, 1.6, 0)])
	aim.path_of = func(_power: int, _dir: int) -> Dictionary: return {"points": PackedVector3Array([feet, feet + Vector3(3, -1, 0)]), "feet": feet, "touch": 1, "lost": true}
	_check(bool(aim.landing(50, 90).lost), "A lost landing reaches the marker")
	aim.path_of = func(_power: int, _dir: int) -> Dictionary: return {"points": flight, "feet": feet, "touch": 2, "lost": false}
	_check(not bool(aim.landing(50, 90).lost), "A dry landing does not")
	aim._process(0.0)
	# The camera follows the pip mid-aim (the owner's, 2026-12-14): the cone, its bands and the
	# marker are seen through the camera again every frame, so they stay on the world.
	var far_before: PackedVector2Array = aim._band_points(100, aim._feet())
	var mark_before: Vector2 = aim.landing(50, 90).point
	camera.position += Vector3(2.0, 0.5, 0.0)
	var lift := Vector3(0, Aim.LIFT, 0)
	var edge := deg_to_rad(float(90 - Abilities.THROW_CONE_DEG))
	var reach := float(Abilities.throw_reach(100)) / 100.0
	var far_after: PackedVector2Array = aim._band_points(100, aim._feet())
	var far_end := camera.unproject_position(feet + Vector3(cos(edge) * reach, 0.0, sin(edge) * reach) + lift)
	var mark_after: Vector2 = aim.landing(50, 90).point
	var mark_end := camera.unproject_position(feet + Vector3(1.0, 1.6, 0.0) + lift)
	_check(far_before[0].distance_to(far_after[0]) > 20.0 and far_after[0].distance_to(far_end) < 0.5, "Moved mid-aim, the camera sees the cone's far band where it lies in the world, flat on the pip's floor (%s, wanted %s)" % [str(far_after[0]), str(far_end)])
	_check(mark_before.distance_to(mark_after) > 20.0 and mark_after.distance_to(mark_end) < 0.5 and aim._seen(aim._feet()).distance_to(camera.unproject_position(feet + lift)) < 0.5, "and the arc still runs from the pip's feet in the rules to the landing (%s, wanted %s)" % [str(mark_after), str(mark_end)])
	# The second tap throws along the sweep, and closes the aim.
	var thrown: Array = []
	aim.aimed.connect(func(power: int, dir: int) -> void: thrown.append([power, dir]))
	var locked: int = aim._power
	aim._gui_input(tap)
	_check(aim.wind().is_empty() and thrown == [[locked, 90 - Abilities.THROW_CONE_DEG]], "The second tap throws along the aim and closes it (%s)" % str(thrown))
	# Cancel closes the aim in either stage with no throw (the ring fades: wind is {}).
	var cancels := [0]
	aim.cancelled.connect(func() -> void: cancels[0] += 1)
	var sent := thrown.size()
	for phase: String in ["power", "aim"]:
		aim.start(world, camera, pip, 0)
		aim._phase = phase
		aim.cancel()
		_check(not aim.aiming() and aim.wind().is_empty() and thrown.size() == sent, "Cancel in the %s stage closes the aim with no throw" % phase)
	aim.cancel()
	_check(cancels[0] == 2, "and tells the screen once each, never when no aim is open")
	# The turn's last tick throws an aim still charging, toward where the pip faces.
	aim.start(world, camera, pip, 30)
	aim._clock = 0.3
	aim._process(0.0)
	var charged: int = aim._power
	aim.release()
	_check(aim.wind().is_empty() and thrown.back() == [charged, 30], "A release while charging throws at the sweep's power where the pip faces (%s)" % str(thrown))
	# One finger on a phone arrives as a touch and the mouse press Godot makes from it: one
	# tap, so it locks the power and the aim sweep shows; it never throws at once.
	aim.start(world, camera, pip, 0)
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	var echo := InputEventMouseButton.new()
	echo.button_index = MOUSE_BUTTON_LEFT
	echo.pressed = true
	echo.device = InputEvent.DEVICE_ID_EMULATION
	var before := thrown.size()
	aim._gui_input(touch)
	aim._gui_input(echo)
	_check(aim.aiming() and aim._phase == "aim" and thrown.size() == before, "One touch locks the power only; its mouse copy is not a second tap")
	# A pause freezes the aim and gives the same one back.
	aim._clock = 0.2
	aim._process(0.0)
	var offset: int = aim._offset
	aim.hold(true)
	aim._process(1.0)
	aim._gui_input(touch)
	_check(aim.aiming() and not aim.visible and aim._offset == offset and is_equal_approx(aim._clock, 0.2) and thrown.size() == before, "Paused, the aim stands still and takes no tap")
	aim.hold(false)
	_check(aim.visible and aim._phase == "aim" and aim._offset == offset, "Resumed, it is the same aim")
	# The HUD's own buttons (Pause, the greyed Put down and Finish) keep their taps.
	aim.size = Vector2(400, 400)
	var pause := Button.new()
	root.add_child(pause)
	pause.global_position = aim.global_position + Vector2(10, 10)
	pause.size = Vector2(50, 50)
	aim.pass_through = [pause]
	_check(not aim._has_point(Vector2(30, 30)) and aim._has_point(Vector2(300, 300)), "A tap on Pause is Pause's; anywhere else it is the aim's")
	# A small phone: the margin of Pause's reach is Pause's too.
	pause.size = Vector2(30, 30)
	TapReach.simulate(0.8)
	_check(not aim._has_point(Vector2(44, 25)) and aim._has_point(Vector2(60, 25)), "A tap just beside Pause, inside its reach, throws nothing")
	TapReach.simulate(0.0)
	aim._gui_input(touch)
	_check(thrown.size() == before + 1 and not aim.aiming(), "and the next tap throws")
	pause.free()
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
