extends "res://presentation/keepsakes/keepsake_builder.gd"
## Fog Marsh's keepsake: the ending's striped rocket at take-off, leaning over
## its orange fire and standing on one fat cloud of smoke on a plank landing,
## with a little boiler tank and its pressure gauge, and the frog on the smoke.
## Walking up to the landing (or a tap) sets it off: the needle swings into the
## red and the rocket and the frog hop on the cloud. Together: a paper bag with
## the snail in it. Hard: fat purple lumps in the smoke. Together Hard: a gold
## nose. Models: tools/blender/models/keepsake_post_rocket.py.
const P = preload("res://presentation/keepsakes/keepsake_parts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Props = preload("res://presentation/kit/props.gd")
const StoryBits = preload("res://presentation/kit/story_bits.gd")
const Ending = preload("res://content/endings/fog_marsh.gd")
const MODEL := "res://assets/models/keepsake_post_rocket.glb"
const FROG_MODEL := "res://assets/models/frog.glb"
const BITS := "res://assets/models/story_bits.glb"
## The rocket's own metres (the model's) to the keepsake's.
const S := 0.22
const DECK := 0.18
## Where its nozzle hangs over the cloud; it leans about that (LEAN, radians).
const NOZZLE := Vector3(-0.04, 1.04, 0.0)
const NOZZLE_Y := 0.2
const LEAN := 0.21
const FROG_AT := Vector3(-0.47, 0.45, 0.24)
const BAG_AT := Vector3(-0.88, DECK, 0.66)
const BAG_SIZE := 0.95
const SPOT := Vector3(0.22, 0, 1.25)
## The needle at rest in the green and swung into the red (radians from straight up).
const CALM := 1.05
const RED := -1.65
const COLORS := {"plank": Color("9a8460"), "plank_dark": Color("7a6648"), "post": Color("4d3f2f"), "tin": Color("93988f"), "iron": Color("3e4447"), "gold": Color("b08a48"),
	"face": Color("fbf6e8"), "green": Color("5fae6a"), "amber": Color("f0b63f"), "red": Color("d8513f"), "needle": Color("2f2a28"),
	"smoke": Color("efece4"), "smoke_shade": Color("d3d0c8"), "purple": Color("b496dc")}
const FIRE := {"fire": {"color": Color("f4802c"), "glow": Color("ff6a2c"), "energy": 0.7}, "fire_core": {"color": Color("ffd25a"), "glow": Color("ffb347"), "energy": 1.0}}
## The lantern room is plain window glass here: never a light.
const WINDOW := Color("6f8f96")

## The ending's own colours for the tower (content/endings/fog_marsh.gd).
static func _tower_colors() -> Dictionary:
	var colors := {}
	for slot: String in Ending.COLORS: colors[slot] = Color(str(Ending.COLORS[slot]))
	colors["beacon"] = WINDOW
	return colors

func build(root: Node3D, state: Dictionary) -> Dictionary:
	Models.still(MODEL, "post_deck", COLORS, root)
	Models.still(MODEL, "post_cloud", COLORS, root)
	Models.still(MODEL, "post_tank", COLORS, root)
	var rocket := P.pivot(root, NOZZLE, "Rocket")
	rocket.rotation.z = LEAN
	var scaled := P.pivot(rocket, Vector3(0, -NOZZLE_Y * S, 0), "Scaled")
	scaled.scale = Vector3.ONE * S
	var colors := _tower_colors()
	for part: String in ["post_tower", "post_fins"]: Models.still(MODEL, part, colors, scaled)
	# Wider than the nozzle, so the fire is seen under the tower from any side.
	Models.still(MODEL, "post_flame", FIRE, scaled).scale = Vector3(1.3, 1.0, 1.3)
	var needle := Models.still(MODEL, "post_needle", COLORS, root)
	needle.rotation.z = CALM
	var frog := P.pivot(root, FROG_AT, "Frog")
	var body := Models.still(FROG_MODEL, "frog", Props.BIT_COLORS, frog)
	body.scale = Vector3.ONE * 1.35
	body.rotation.y = 0.2
	var parts := {"rocket": rocket, "needle": needle, "frog": frog}
	if state.get("together", false):
		var bag := P.pivot(root, BAG_AT, "Bag")
		Models.still(BITS, "paper_bag", StoryBits.COLORS, bag).scale = Vector3.ONE * BAG_SIZE
		var snail := P.pivot(bag, Vector3(0.02, 0.27, 0.03), "Snail")
		snail.rotation.y = 0.25
		snail.scale = Vector3.ONE * StoryBits.SNAIL_SIZE * 1.5
		for part: String in ["snail", "snail_eye_l", "snail_eye_r"]: Models.still(BITS, part, StoryBits.COLORS, snail)
		parts.bag = bag
	if state.get("hard", false):
		# The purple smoke is what Hard's rocket stands on too.
		var smoke := P.pivot(root, Vector3.ZERO, "Footing")
		Models.still(MODEL, "post_smoke", COLORS, smoke)
		parts.smoke = smoke
	if state.get("top", false):
		parts.gold = Models.still(MODEL, "post_nose", {"gold": P.GOLD_SLOT}, scaled)
	return parts

func base_time() -> float:
	return 2.4

func upgrade_time(_beat: String) -> float:
	return 0.55

static func _hop(anim: RefCounted, node: Node3D, height: float, at: float, time: float) -> void:
	var rest := node.position
	# Reduce motion holds the hop at its top.
	anim.path(node, func(u: float) -> Vector3: return rest + Vector3(0, sin(u * PI) * height, 0), at, time, 0.5)

func play(beat: String, anim: RefCounted, parts: Dictionary, state: Dictionary) -> void:
	var sounds: Dictionary = state.get("sounds", {})
	match beat:
		"base":
			anim.walk_to(anim.rider_from, SPOT, 0.0, 0.4)
			anim.carry(func(_t: float) -> Vector3: return SPOT, 0.4, 0.82)
			# The pip jumps with them.
			anim.carry(func(t: float) -> Vector3: return SPOT + Vector3(0, sin(t * PI) * 0.38, 0), 1.22, 0.45)
			anim.carry(func(_t: float) -> Vector3: return SPOT, 1.67, 0.73)
			anim.rider_call(&"set_ride_facing", [anim.rider_frame.basis * Vector3(0.6, 0, -0.45)], 0.41)
			for swing: Array in [[0.45, RED], [0.72, -0.4], [0.92, RED - 0.15], [1.12, RED]]:
				anim.move(parts.needle, "rotation:z", swing[1], swing[0], 0.2)
			_hop(anim, parts.rocket, 0.3, 1.1, 0.65)
			_hop(anim, parts.frog, 0.32, 1.22, 0.5)
			anim.ride_face(&"wow", 1.15)
			anim.sound(str(sounds.get("base", "")), 1.1)
		"together":
			_hop(anim, parts.bag, 0.14, 0.0, 0.4)
			anim.sound(str(sounds.get("together", "")), 0.0)
		"hard":
			_hop(anim, parts.smoke, 0.14, 0.0, 0.5)
			anim.sound(str(sounds.get("hard", "")), 0.0)
		"top":
			brighten(anim, parts.gold, 0.0)
			anim.sound(str(sounds.get("top", "")), 0.0)

## Walking up to the landing's front.
func trigger() -> Dictionary:
	return {"area": Rect2(-0.05, 1.08, 0.55, 0.36)}

func ride_start(_state: Dictionary, from: Vector3) -> Variant:
	return start_in(trigger().area, from)

func solids(_state: Dictionary) -> Array[Rect2]:
	return [Rect2(-1.27, -0.96, 2.54, 1.92)]

func footprint() -> Rect2:
	return Rect2(-1.35, -1.05, 2.7, 2.55)
