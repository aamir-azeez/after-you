extends "res://presentation/keepsakes/keepsake_builder.gd"
## The Conservatory keepsake, on a paved slab: a torch laid on a block shines
## into a mirror on its post. Walking up to it (or a tap) steps the pip in and
## the mirror swings the light into its face. Together: a second mirror passes
## the light on. Hard: a round hatch in the floor with its glass lid open.
## Together Hard: gold mirrors, the first with gold rays round it. Models:
## tools/blender/models/keepsake_in_your_eye.py; the torch is the garden lamp's.
const P = preload("res://presentation/keepsakes/keepsake_parts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Props = preload("res://presentation/kit/props.gd")
const MODEL := "res://assets/models/keepsake_in_your_eye.glb"
const LAMPS := "res://assets/models/theme_lamps.glb"
const COLORS := {"stone": Color("cbbfa8"), "stone_dark": Color("a99d8b"), "wood": Color("a17d60"), "wood_dark": Color("6f5440"),
	"iron": Color("56655f"), "dark": Color("26323a"), "gold": Color("d9a756")}
const MIRROR_COLORS := {"wood": Color("a17d60"), "brass": Color("d9a756"), "frame": Color("d9a756"), "mirror": Color("a8dce8"), "shine": Color("f4fbff")}
const GLASS := Color("a8e4dc")
const LIGHT := Color("ffdb59")
const FLOOR := 0.08
## The paved slab (eye_floor), which the pip stands on.
const SLAB := Rect2(-1.4, -0.86, 2.8, 1.72)
## The mirrors and their stands are modelled for an axis 1.2 up and drawn this much smaller.
const K := 0.7
const AXIS := 1.2
const AXIS_Y := FLOOR + AXIS * K
const M1 := Vector3(-0.56, 0, -0.08)
const M2 := Vector3(1.08, 0, -0.45)
const TORCH := Vector3(-0.92, 0, 0.66)
const SPOT := Vector3(0.34, FLOOR, 0.5)
const EYE := Vector3(0.34, FLOOR + 0.6, 0.5)
const HATCH := Vector3(0.22, FLOOR, -0.46)
## The lid's hinge from the hatch's middle, and how far it stands open (radians).
const HINGE := Vector3(0, 0.085, -0.34)
const OPEN := -0.72

static func _at(spot: Vector3) -> Vector3:
	return Vector3(spot.x, AXIS_Y, spot.z)

## The yaw a mirror takes to pass light from `from` on to `to`.
static func _yaw(mirror: Vector3, from: Vector3, to: Vector3) -> float:
	var a := Vector3(from.x - mirror.x, 0, from.z - mirror.z).normalized()
	var b := Vector3(to.x - mirror.x, 0, to.z - mirror.z).normalized()
	var normal := (a + b).normalized()
	return atan2(normal.x, normal.z)

func _beam(root: Node3D, from: Vector3, to: Vector3) -> MeshInstance3D:
	var way := to - from
	var beam := P.node(root, P.Primitives.shared_mesh("cylinder", 0.035, snappedf(way.length(), 0.001), 0.035), P.clear(LIGHT, 0.7, 1.0), (from + to) * 0.5)
	beam.basis = Basis(Quaternion(Vector3.UP, way.normalized()))
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return beam

func _mirror(root: Node3D, at: Vector3, yaw: float, gold: bool) -> Node3D:
	var holder := P.pivot(root, at + Vector3(0, FLOOR, 0), "Holder")
	holder.scale = Vector3.ONE * K
	var colors := MIRROR_COLORS.duplicate()
	if gold:
		for slot: String in ["frame", "brass", "wood"]: colors[slot] = P.GOLD_SLOT
	Models.still(MODEL, "eye_stand", colors, holder)
	var pivot := P.pivot(holder, Vector3(0, AXIS, 0), "Turn")
	Models.still(MODEL, "eye_mirror", colors, pivot, false)
	pivot.rotation.y = yaw
	return pivot

func build(root: Node3D, state: Dictionary) -> Dictionary:
	Models.still(MODEL, "eye_floor", COLORS, root)
	var aim := Vector3(M1.x - TORCH.x, 0, M1.z - TORCH.z).normalized()
	Models.still(MODEL, "eye_rest", COLORS, root).position = TORCH + Vector3(0, FLOOR, 0)
	var torch := P.pivot(root, _at(TORCH) - aim * 0.28, "Torch")
	torch.basis = Basis(Quaternion(Vector3.UP, aim))
	Models.still(LAMPS, "torch", Props.TORCH_COLORS, torch)
	Models.still(LAMPS, "torch_lens", {"lens": {"color": Color("fff0c2"), "glow": Color("ffd27a"), "energy": 1.4}}, torch)
	var gold: bool = state.get("top", false)
	_beam(root, _at(TORCH) + aim * 0.34, _at(M1))
	var parts := {}
	var two: bool = state.get("together", false)
	parts.m1 = _mirror(root, M1, _yaw(M1, TORCH, M2) if two else _yaw(M1, TORCH, TORCH + Vector3(0.5, 0, 0)), gold)
	if not two:
		parts.hit = _beam(root, _at(M1), EYE + (_at(M1) - EYE).normalized() * 0.3)
		parts.hit.visible = false
	else:
		parts.m2 = _mirror(root, M2, _yaw(M2, M1, M1 + Vector3(0, 0, 0.4)), gold)
		_beam(root, _at(M1), _at(M2))
		parts.hit = _beam(root, _at(M2), EYE + (_at(M2) - EYE).normalized() * 0.3)
		parts.hit.visible = false
	if gold:
		parts.rays = Models.still(MODEL, "eye_sunburst", {"gold": P.GOLD_SLOT}, parts.m1, false)
	if state.get("hard", false):
		Models.still(MODEL, "eye_hatch", COLORS, root).name = "Footing"
		(root.get_node("Footing") as Node3D).position = HATCH
		var lid := P.pivot(root, HATCH + HINGE, "Lid")
		Models.still(MODEL, "eye_hatch_lid", {"iron": COLORS.iron, "gold": P.GOLD}, lid).position = Vector3.ZERO
		var pane := Models.still(MODEL, "eye_glass", {"glass": GLASS}, lid)
		pane.position = Vector3.ZERO
		(pane.get_child(0) as MeshInstance3D).material_override = P.clear(GLASS, 0.45)
		lid.rotation.x = OPEN
		parts.lid = lid
	return parts

func base_time() -> float:
	return 2.4

func upgrade_time(_beat: String) -> float:
	return 0.55

func play(beat: String, anim: RefCounted, parts: Dictionary, state: Dictionary) -> void:
	var sounds: Dictionary = state.get("sounds", {})
	var two: bool = state.get("together", false)
	match beat:
		"base":
			# Up onto the slab at its front edge, then over it.
			var edge := Vector3(SPOT.x, FLOOR, SLAB.end.y)
			anim.walk_to(anim.rider_from, edge, 0.0, 0.2)
			anim.walk_to(edge, SPOT, 0.2, 0.2)
			anim.carry(func(_t: float) -> Vector3: return SPOT, 0.4, 2.0)
			# The pip faces the mirror that catches it, turned far enough round to be seen.
			var mirror := M2 if two else M1
			var facing := Vector3(mirror.x - SPOT.x, 0, mirror.z - SPOT.z).normalized() + Vector3(0, 0, 1.15)
			anim.rider_call(&"set_ride_facing", [anim.rider_frame.basis * facing], 0.41)
			var turn: Node3D = parts.m2 if two else parts.m1
			anim.move(turn, "rotation:y", _yaw(M2, M1, SPOT) if two else _yaw(M1, TORCH, SPOT), 0.8, 0.45, Tween.TRANS_BACK, Tween.EASE_OUT)
			anim.set_at(parts.hit, "visible", true, 1.2)
			anim.ride_face(&"squeeze", 1.35)
			anim.sound(str(sounds.get("base", "")), 1.2)
		"together":
			anim.move(parts.m2, "position:y", AXIS + 0.12, 0.0, 0.22)
			anim.move(parts.m2, "position:y", AXIS, 0.25, 0.22)
			anim.sound(str(sounds.get("together", "")), 0.0)
		"hard":
			# The lid flies further open, claps nearly shut and settles open (Reduce
			# motion holds the first: open).
			anim.move(parts.lid, "rotation:x", OPEN - 0.35, 0.0, 0.12)
			anim.move(parts.lid, "rotation:x", -0.12, 0.12, 0.18)
			anim.move(parts.lid, "rotation:x", OPEN, 0.32, 0.23, Tween.TRANS_BACK, Tween.EASE_OUT)
			anim.sound(str(sounds.get("hard", "")), 0.0)
		"top":
			brighten(anim, parts.rays, 0.0)
			anim.move(parts.rays, "rotation:z", TAU / 6.0, 0.0, 0.5)
			anim.sound(str(sounds.get("top", "")), 0.0)

## Walking up to the slab's front.
func trigger() -> Dictionary:
	return {"area": Rect2(0.1, 0.95, 0.5, 0.4)}

func ride_start(_state: Dictionary, from: Vector3) -> Variant:
	return start_in(trigger().area, from)

func stay() -> Rect2:
	return SLAB

func floor(_state: Dictionary, _at: Vector2) -> float:
	return FLOOR

## The mirrors' and the hatch's row at the back, the torch on its block and the
## first mirror's own stand.
func solids(_state: Dictionary) -> Array[Rect2]:
	return [Rect2(-1.42, -0.9, 2.84, 1.05), Rect2(-1.26, 0.42, 0.72, 0.48), Rect2(-0.84, -0.3, 0.55, 0.5)]

func footprint() -> Rect2:
	return Rect2(-1.5, -0.95, 3.0, 2.35)
