extends "res://presentation/keepsakes/keepsake_builder.gd"
## The Sleeping Lighthouse keepsake: a tall lighthouse on a jetty that runs out
## past the island's edge. Walking out to the end of the jetty (or a tap) wakes
## the lamp: its beam reaches out and starts a slow turn across every Home
## island, and stays on, turning, until it is pressed again, when the beam
## fades back into the lamp and it sleeps. The tower, lens and beam are the
## lighthouse the level and its ending stand (assets/models/lighthouse_keep.glb,
## lighthouse_beam.glb), shrunk to sit in Home. Together: a mint boat on its own
## pond whose lamp blinks back each time the beam passes. Hard: a gallery rail
## and a bell on a slate plinth, and a second, faster sweep that eases back
## into the slow turn. Together Hard: a gold weathervane on the roof, and the
## beam turns gold.
const P = preload("res://presentation/keepsakes/keepsake_parts.gd")
const Bell = preload("res://presentation/kit/pieces/bell.gd")
const Models = preload("res://presentation/kit/models.gd")
## One full turn of the beam, in seconds, once it is on.
const SWEEP := 10.0
const KEEP := "res://assets/models/lighthouse_keep.glb"
const BEAM_MODEL := "res://assets/models/lighthouse_beam.glb"
## The keep model's size in Home (the level stands it at 1.0), and its lens height in the model.
const KEEP_SCALE := 0.7
const LENS_Y := 2.7
## The model's finial tip and the underside of its gallery deck, in model metres.
const TIP_Y := 4.36
const GALLERY_Y := 2.0
## The stone's level-only landing starts past this x (the round deck ends at 1.1, the landing's tip is 1.28).
const LANDING_X := 1.12
const KEEP_COLORS := {"stone": P.STONE, "plaster": P.CREAM, "stripe": P.CORAL, "rail": P.WOOD, "roof": P.CORAL, "door": P.WOOD, "brass": Color("b8914f"), "glass": P.LAMP_OFF}
## The beam model is 14 m long; it is drawn at this size to reach across Home.
const BEAM_SCALE := 0.34
## Pressing it again while it is on: SWITCH fades it off (a lamp switched off);
## REPLAY would put it out and wake it again from the start.
const PRESS_AGAIN := SWITCH
const OFF_TIME := 0.8
## The beam's look, see-through, and the steps it fades through going off.
const BEAM_ALPHA := 0.42
const FADES := [0.28, 0.14]
## A beam reaching out of the lamp starts this thin and short.
const REACH_FROM := Vector3(0.02, 0.3, 0.3)
const HARD_LIFT := P.PLINTH_TOP
## The keep model's round stone base (radius in the keep's own frame, scaled), so the pip stops at its wall, not inside it.
const FOOT := 0.77
## The keep's front porch and steps (door side, +z), measured in the model (porch deck x +-1.0, to z 1.36; steps x +-0.6, to z 1.55), scaled.
## The round foot alone leaves them open, so the pip walked into the door frame beside them.
const PORCH_HALF := 1.0 * KEEP_SCALE
const PORCH_OUT := 1.36 * KEEP_SCALE
const STEPS_HALF := 0.6 * KEEP_SCALE
const STEPS_OUT := 1.55 * KEEP_SCALE
## Hard's square plinth, wide enough to carry the keep's round foot.
const PLINTH := 1.56
const PLINTH_HALF := PLINTH * 0.5
## How far the round foot's solid reaches along an axis (round_solid's flats).
const FOOT_REACH := FOOT * 0.924
const POND := Vector3(1.25, 0, 0.95)
const BEAM := Color("fff3b8")
const BEAM_GOLD := Color("ffc93c")
const JETTY_END := -2.45
const JETTY_HALF := 0.31

static func _y0(state: Dictionary) -> float:
	return HARD_LIFT if state.get("hard", false) else 0.0

## Where the lens and the beam's pivot sit.
static func _lens_y(state: Dictionary) -> float:
	return _y0(state) + LENS_Y * KEEP_SCALE

## The keep's stone without the gallery landing (the triangles reaching past
## LANDING_X, model metres), made once and kept until the session ends (the
## cache lives in keepsake_parts.gd: a subclass script keeps no static var).
static func _without_landing(source: Mesh) -> Mesh:
	var cached := P.trimmed(source)
	if cached != null: return cached
	var arrays := source.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: Variant = arrays[Mesh.ARRAY_COLOR]
	var index: Variant = arrays[Mesh.ARRAY_INDEX]
	var order := PackedInt32Array(index) if index != null else PackedInt32Array(range(verts.size()))
	var kept_verts := PackedVector3Array()
	var kept_normals := PackedVector3Array()
	var kept_colors := PackedColorArray()
	for tri in range(0, order.size(), 3):
		if maxf(maxf(verts[order[tri]].x, verts[order[tri + 1]].x), verts[order[tri + 2]].x) > LANDING_X: continue
		for corner in range(3):
			kept_verts.append(verts[order[tri + corner]])
			kept_normals.append(normals[order[tri + corner]])
			if colors != null and not (colors as PackedColorArray).is_empty(): kept_colors.append((colors as PackedColorArray)[order[tri + corner]])
	var kept := []
	kept.resize(Mesh.ARRAY_MAX)
	kept[Mesh.ARRAY_VERTEX] = kept_verts
	kept[Mesh.ARRAY_NORMAL] = kept_normals
	if not kept_colors.is_empty(): kept[Mesh.ARRAY_COLOR] = kept_colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, kept)
	P.remember_trimmed(source, mesh)
	return mesh

func build(root: Node3D, state: Dictionary) -> Dictionary:
	var hard: bool = state.get("hard", false)
	var y0 := _y0(state)
	if hard: P.plinth(root, PLINTH, PLINTH)
	var keep := Node3D.new()
	keep.position.y = y0
	keep.scale = Vector3.ONE * KEEP_SCALE
	root.add_child(keep)
	for part: String in ["keep", "door", "lens"]:
		var still := Models.still(KEEP, part, KEEP_COLORS, keep)
		# The model's stone has a flat landing out of the gallery that only the level uses.
		var stone := still.get_node_or_null("stone") as MeshInstance3D
		if part == "keep" and stone != null: stone.mesh = _without_landing(stone.mesh)
	var lamp := Models.moving(KEEP, "lantern_glass", KEEP_COLORS, keep)
	lamp.name = "Lamp"
	# The jetty runs out past the island's edge; its last plank wakes the lamp.
	for index in range(7): P.box(root, Vector3(0.24, 0.06, 0.62), P.PLANK, Vector3(-0.72 - index * 0.27, 0.03, 0))
	for side: int in [-1, 1]:
		P.cyl(root, 0.05, 0.6, P.POST, Vector3(-2.3, -0.05, side * 0.34))
		P.cyl(root, 0.05, 0.6, P.POST, Vector3(-1.2, -0.05, side * 0.34))
	var parts := {"lamp": lamp}
	if state.get("together", false):
		var at := POND
		P.cyl(root, 0.52, 0.03, P.WATER, at + Vector3(0, 0.015, 0))
		P.ring(root, 0.52, 0.07, P.STONE_LIGHT, at + Vector3(0, 0.03, 0))
		Models.moving("res://assets/models/sailboat.glb", "sailboat", {"hull": P.MINT, "deck": P.MINT_DEEP, "rim": P.SNOW, "mast": P.WOOD, "sail": P.SNOW}, root).position = at + Vector3(0, 0.08, 0)
		var boat_lamp := P.sph(root, 0.07, P.LAMP_OFF, at + Vector3(0, 0.68, 0))
		boat_lamp.name = "BoatLamp"
		parts.boat_lamp = boat_lamp
	if hard:
		# A short wooden bracket runs out under the deck's edge; the bell hangs from its end.
		var under := y0 + GALLERY_Y * KEEP_SCALE
		var out := Vector2(0.82, 0.53)
		P.box(root, Vector3(0.36, 0.04, 0.05), P.WOOD, Vector3(out.x * 0.8, under - 0.03, out.y * 0.8), Vector3(0, -out.angle(), 0))
		var bell := P.pivot(root, Vector3(out.x, under - 0.05, out.y), "Bell")
		Bell.hold(parts, "bell", Bell.build(bell, Vector3.ZERO, Vector2(0.4, 0.28), "loop", P.GOLD, null, true, true))
	if state.get("top", false):
		var tip := y0 + TIP_Y * KEEP_SCALE
		P.cyl(root, 0.02, 0.3, P.WOOD, Vector3(0, tip + 0.1, 0))
		var vane := P.pivot(root, Vector3(0, tip + 0.28, 0), "Weathervane")
		vane.rotation.y = 0.6
		P.node(vane, P.Primitives.shared_mesh("box", 0.46, 0.04, 0.04), P.gold(), Vector3.ZERO)
		P.gold_ball(vane, Vector3(0, 0.15, 0), 0.09)
		parts.vane = vane
	return parts

func base_time() -> float:
	return 2.3

func upgrade_time(beat: String) -> float:
	return 0.65 if beat == "hard" else 0.55

func press_again() -> String:
	return PRESS_AGAIN

func off_time() -> float:
	return OFF_TIME

## The beam: a pivot at the lamp that turns slowly ("turn", kept turning while
## the lamp is on), an arm on it that reaches the beam out of the lamp and on
## Hard sweeps it once round faster ("arm"), and the long see-through cone
## ("cone"). Made in the first beat, kept while the lamp is on.
func _beam(anim: RefCounted, state: Dictionary) -> Dictionary:
	if anim.made.has("beam"): return anim.made.beam
	var turn: Node3D = anim.spawn_pivot(anim.fx, Vector3(0, _lens_y(state), 0))
	var arm: Node3D = anim.spawn_pivot(turn, Vector3.ZERO)
	arm.scale = REACH_FROM
	var cone: MeshInstance3D = anim.spawn(arm, Models.painted(BEAM_MODEL, "beam_soft", {"beam_soft": BEAM}), P.clear(BEAM, BEAM_ALPHA, 1.2), Vector3.ZERO, Vector3.ZERO, Vector3.ONE * BEAM_SCALE)
	anim.made.beam = {"turn": turn, "arm": arm, "cone": cone}
	return anim.made.beam

func play(beat: String, anim: RefCounted, parts: Dictionary, state: Dictionary) -> void:
	var sounds: Dictionary = state.get("sounds", {})
	var lamp: MeshInstance3D = parts.lamp
	match beat:
		"base":
			# The lamp wakes, the beam reaches out and starts a slow turn round
			# every island, gathering speed until it turns once every SWEEP
			# seconds as the tap ends; from there the layer keeps it turning.
			anim.set_at(lamp, "material_override", P.glow(P.LAMP, 2.0), 0.0)
			anim.keep(lamp)
			anim.halo(anim.fx, Vector3(0, _lens_y(state), 0), 0.38, P.LAMP, 0.0, 2.3)
			var beam := _beam(anim, state)
			var turn: Node3D = beam.turn
			anim.set_at(turn, "visible", true, 0.15)
			anim.set_at(beam.arm, "visible", true, 0.15)
			anim.set_at(beam.cone, "visible", true, 0.15)
			anim.move(beam.arm, "scale", Vector3.ONE, 0.15, 0.9, Tween.TRANS_SINE, Tween.EASE_OUT)
			anim.keep(beam.arm)
			anim.keep(beam.cone)
			var total := 0.0
			for each: Dictionary in beats(state): total += float(each.time)
			# An ease in from still ends at PI / 2 times its mean speed: at SWEEP's.
			var rate := TAU / SWEEP
			var reach := total - 0.15
			anim.move(turn, "rotation:y", rate * reach * 2.0 / PI, 0.15, reach, Tween.TRANS_SINE, Tween.EASE_IN)
			var answers: Array = []
			if parts.has("boat_lamp"): answers.append([parts.boat_lamp, atan2(-POND.z, POND.x), P.glow(P.LAMP, 2.0), P.mat(P.LAMP_OFF)])
			anim.spin(turn, rate, answers)
			anim.sound(str(sounds.get("base", "")), 0.0)
		"together":
			# The boat's lamp blinks back as the beam passes.
			var boat_lamp: MeshInstance3D = parts.boat_lamp
			for at: float in [0.0, 0.28]:
				anim.set_at(boat_lamp, "material_override", P.glow(P.LAMP, 2.0), at)
				anim.set_at(boat_lamp, "material_override", P.mat(P.LAMP_OFF), at + 0.15)
			anim.halo(anim.fx, POND + Vector3(0, 0.68, 0), 0.2, P.LAMP, 0.0, 0.43)
			anim.sound(str(sounds.get("together", "")), 0.0)
		"hard":
			# A second, faster sweep: the beam goes once round on top of its slow
			# turn and eases back into it (a whole turn, so it ends where it would
			# have been), and the gallery bell rings.
			anim.move(_beam(anim, state).arm, "rotation:y", TAU, 0.0, 0.6, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
			var bell: Node3D = parts.bell
			anim.sound(str(sounds.get("hard", "")), Bell.ring(anim, bell, 0.0))
		"top":
			# The beam turns gold and the weathervane spins.
			anim.set_at(_beam(anim, state).cone, "material_override", P.clear(BEAM_GOLD, BEAM_ALPHA, 1.2), 0.0)
			anim.move(parts.vane, "rotation:y", 0.6 + TAU, 0.0, 0.5, Tween.TRANS_SINE, Tween.EASE_OUT)
			brighten(anim, parts.vane, 0.0)
			anim.sound(str(sounds.get("top", "")), 0.0)
		"off":
			# Pressed again while on: the beam fades back into the lamp as it
			# turns, the lamp dims, and the layer puts it all back to sleep.
			var beam := _beam(anim, state)
			var color := BEAM_GOLD if state.get("top", false) else BEAM
			anim.move(beam.arm, "scale", REACH_FROM, 0.0, OFF_TIME - 0.05, Tween.TRANS_SINE, Tween.EASE_IN)
			for step in range(FADES.size()): anim.set_at(beam.cone, "material_override", P.clear(color, float(FADES[step]), 1.2), 0.2 + step * 0.25)
			anim.set_at(lamp, "material_override", P.glow(P.LAMP, 1.0), 0.3)

## Walking out to the end of the jetty.
func trigger() -> Dictionary:
	return {"area": Rect2(JETTY_END, -JETTY_HALF, 0.5, JETTY_HALF * 2.0)}

func walkways() -> Array[Rect2]:
	return [Rect2(JETTY_END, -JETTY_HALF, -0.55 - JETTY_END, JETTY_HALF * 2.0)]

## The round stone foot with its porch and steps, or Hard's square plinth, and the mint boat's pond. The
## plinth stops at the foot's reach on the jetty side, so the jetty's neck keeps
## the room the pip needs to walk out along it.
func solids(state: Dictionary) -> Array[Rect2]:
	var result: Array[Rect2] = round_solid(Vector2.ZERO, FOOT)
	if state.get("hard", false): result = [Rect2(-FOOT_REACH, -PLINTH_HALF, FOOT_REACH + PLINTH_HALF, PLINTH)]
	result.append(Rect2(-PORCH_HALF, 0.0, PORCH_HALF * 2.0, PORCH_OUT))
	result.append(Rect2(-STEPS_HALF, 0.0, STEPS_HALF * 2.0, STEPS_OUT))
	if state.get("together", false): result.append_array(round_solid(Vector2(POND.x, POND.z), 0.56))
	return result

func footprint() -> Rect2:
	return Rect2(JETTY_END, -0.8, 1.85 - JETTY_END, 2.35)
