extends "res://presentation/keepsakes/keepsake_builder.gd"
## Level-next's keepsake: a small copy of the cart on a short track (assets/models/level_next_keepsake.glb, in the big one's own
## metres). Walking up to the track (or a tap) pulls it along: it rolls back to the far stop with its arm going down and the piece on
## the arm staying level, then home again with the arm coming up. Together: a mint band round the arm, shaken. Hard: a gull on
## top that hops round, all of it on the slate footing. Together Hard: a gold front and gold axle ends.
const P = preload("res://presentation/keepsakes/keepsake_parts.gd")
const Props = preload("res://presentation/kit/props.gd")
const Models = preload("res://presentation/kit/models.gd")
const MODEL := "res://assets/models/level_next_keepsake.glb"
const COLORS := {"white": Color("e9e0cb"), "white_low": Color("d9ccae"), "blue": Color("3d6688"), "deck": Color("dcc9a0"), "side": Color("d79a36"),
	"front": Color("e2702a"), "dot": Color("26282c"), "light": Color("efe4c8"), "dark": Color("3f2b22"), "metal": Color("6d7680"),
	"band": P.MINT, "band_light": P.SNOW, "wood": Color("9b7653"), "wood_light": Color("c39a68"), "red": Color("cc4f3a")}
## The model's size in Home, and how high its middle stands: the sleepers' undersides are on the grass.
const SIZE := 0.27
const LIFT := 1.33 * SIZE
## The Hard footing under the track.
const FOOTING := Vector2(1.72, 0.6)
const FOOTING_AT := Vector3(0.09, 0, 0)
## The gold axle: how thick, and how long, to show past the wheels on both sides.
const AXLE := Vector2(0.24, 1.58)
## In model metres from here on. Where the cart waits, and how far it rolls: half a turn of its wheels.
const HOME_X := 1.27
const WHEEL := 0.68
const ROLL := PI * WHEEL
const AXLES: Array[Vector3] = [Vector3(-1.05, -0.3, 0), Vector3(0.65, -0.3, 0)]
## The arm's bolt on the cart, the top piece's place at its end, and how far the arm leans, up and down.
const BOLT := Vector3(0.92, 0.154, 0)
const TOP := Vector3(0, 1.75, 0)
const UP := 0.26
const DOWN := 1.32
## Where the gull stands on the top piece, and its size there.
const PERCH := Vector3(-0.08, 0.74, 0)
const GULL_SIZE := 3.2
const GULL_MODEL := "res://assets/models/seaside_bits.glb"
const GULL_PARTS: Array[String] = ["gull", "gull_feet", "gull_wing_l", "gull_wing_r"]
## One way along the track, and the wait at the far stop.
const LEG := 0.95
const WAIT := 0.2

func build(root: Node3D, state: Dictionary) -> Dictionary:
	var hard: bool = state.get("hard", false)
	if hard: P.plinth(root, FOOTING.x, FOOTING.y, FOOTING_AT)
	var track := P.pivot(root, Vector3(0, LIFT + (P.PLINTH_TOP if hard else 0.0), 0), "Track")
	track.scale = Vector3.ONE * SIZE
	Models.still(MODEL, "keep_base", COLORS, track)
	var cart := P.pivot(track, Vector3(HOME_X, 0, 0), "Cart")
	Models.still(MODEL, "keep_body", COLORS, cart)
	var parts := {"cart": cart}
	for index: int in AXLES.size():
		var wheels := Models.moving(MODEL, "keep_wheels", COLORS, cart)
		wheels.position = AXLES[index]
		parts["wheels_%d" % index] = wheels
		if state.get("top", false): _gold_axle(wheels)
	var arm := P.pivot(cart, BOLT, "Arm")
	Models.still(MODEL, "keep_arm", COLORS, arm)
	if state.get("together", false): Models.still(MODEL, "keep_band", COLORS, arm)
	parts.arm = arm
	var top := P.pivot(arm, TOP, "Top")
	Models.still(MODEL, "keep_top", COLORS, top)
	parts.top = top
	arm.rotation.z = -UP
	top.rotation.z = UP
	if state.get("top", false):
		var front := P.pivot(top, Vector3.ZERO, "GoldFront")
		P.node(front, Models.painted(MODEL, "keep_front", COLORS), P.gold(), Vector3.ZERO)
		parts.front = front
	else: Models.still(MODEL, "keep_front", COLORS, top)
	if hard: parts.gull = _gull(top)
	return parts

static func _gold_axle(wheels: Node3D) -> void:
	var axle := P.cyl(wheels, AXLE.x, AXLE.y, P.GOLD_DEEP, Vector3.ZERO)
	axle.rotation.x = PI * 0.5
	axle.material_override = P.gold()

## The gull faces the way the cart does.
func _gull(top: Node3D) -> Node3D:
	var gull := P.pivot(top, PERCH, "Gull")
	gull.rotation.y = PI * 0.5
	gull.scale = Vector3.ONE * GULL_SIZE
	for part: String in GULL_PARTS: Models.still(GULL_MODEL, part, Props.SEASIDE_COLORS, gull)
	var face := Models.still(GULL_MODEL, "gull_head", Props.SEASIDE_COLORS, gull)
	Models.still(GULL_MODEL, "gull_frown", Props.SEASIDE_COLORS, face, false)
	return gull

func base_time() -> float:
	return LEG * 2.0 + WAIT

func play(beat: String, anim: RefCounted, parts: Dictionary, state: Dictionary) -> void:
	var sounds: Dictionary = state.get("sounds", {})
	match beat:
		"base":
			_roll(anim, parts, HOME_X - ROLL, PI, DOWN, 0.0)
			_roll(anim, parts, HOME_X, 0.0, UP, LEG + WAIT)
		"together":
			var arm: Node3D = parts.arm
			for index: int in 3: anim.move(arm, "rotation:x", [0.16, -0.16, 0.0][index], index * 0.18, 0.18)
		"hard":
			var gull: Node3D = parts.gull
			anim.move(gull, "position:y", PERCH.y + 0.45, 0.0, 0.22, Tween.TRANS_QUAD, Tween.EASE_OUT)
			anim.move(gull, "rotation:y", PI * 2.5, 0.0, 0.44)
			anim.move(gull, "position:y", PERCH.y, 0.22, 0.22, Tween.TRANS_QUAD, Tween.EASE_IN)
		"top":
			for part: String in ["front", "wheels_0", "wheels_1"]: brighten(anim, parts[part], 0.0)
	anim.sound(str(sounds.get(beat, "")), 0.0)

## One way along the track: the cart, its wheels and the arm go together, the top piece giving back what the arm leans.
func _roll(anim: RefCounted, parts: Dictionary, x: float, turn: float, lean: float, at: float) -> void:
	anim.move(parts.cart, "position:x", x, at, LEG)
	for index: int in AXLES.size(): anim.move(parts["wheels_%d" % index], "rotation:z", turn, at, LEG)
	anim.move(parts.arm, "rotation:z", -lean, at, LEG)
	anim.move(parts.top, "rotation:z", lean, at, LEG)

## Walking up to the track's front sets it off.
func trigger() -> Dictionary:
	return {"area": Rect2(-0.6, 0.3, 1.2, 0.42)}

## The track, and the cart's front that reaches past its end when it is home.
func solids(_state: Dictionary) -> Array[Rect2]:
	return [Rect2(-0.77, -0.28, 1.72, 0.56)]

func footprint() -> Rect2:
	return Rect2(-0.77, -0.28, 1.86, 1.0)
