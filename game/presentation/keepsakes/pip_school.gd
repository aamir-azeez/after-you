extends "res://presentation/keepsakes/keepsake_builder.gd"
## Pip School's keepsake on Home: the little school bell on its post, and the basket at its foot. A tap (or
## walking up to the rope) pulls the rope down, the bell swings and rings, and the basket hops at the sound. It has no
## upgrades: the school is played alone and has no Hard mode (the descriptor's solo_only).
const P = preload("res://presentation/keepsakes/keepsake_parts.gd")
const Models = preload("res://presentation/kit/models.gd")
const SchoolSet = preload("res://presentation/kit/school_set.gd")
## The school's bell, rope and basket made again with far fewer triangles, and their post.
const MODEL := "res://assets/models/school_keepsake.glb"
const STAND := {"stone": P.STONE, "wood": P.WOOD, "light": P.WOOD_LIGHT, "roof": P.ROOF}
## The bell's hanging point under the stand's arm and its size against the schoolhouse's.
const HANG := Vector3(0.3, 1.13, 0.0)
const BELL_SIZE := 0.48
## The rope's own top beside the bell and how far one pull draws it down (m).
const ROPE_TOP := Vector3(0.52, 1.13, 0.0)
const ROPE_SIZE := 0.36
const PULL := 0.13
const BASKET := Vector3(-0.5, 0.0, 0.24)

func build(root: Node3D, _state: Dictionary) -> Dictionary:
	Models.still(MODEL, "bell_stand", STAND, root)
	var bell := P.pivot(root, HANG, "Bell")
	Models.moving(MODEL, "school_bell", SchoolSet.BELL_COLORS, bell).scale = Vector3.ONE * BELL_SIZE
	var rope := P.pivot(root, ROPE_TOP, "Rope")
	Models.moving(MODEL, "school_rope", SchoolSet.ROPE_COLORS, rope).scale = Vector3.ONE * ROPE_SIZE
	var basket := P.pivot(root, BASKET, "Basket")
	Models.moving(MODEL, "lunch_basket", SchoolSet.BASKET_COLORS, basket)
	return {"bell": bell, "rope": rope, "basket": basket}

func base_time() -> float:
	return 1.9

func play(_beat: String, anim: RefCounted, parts: Dictionary, state: Dictionary) -> void:
	var rope: Node3D = parts.rope
	var bell: Node3D = parts.bell
	var basket: Node3D = parts.basket
	anim.move(rope, "position:y", ROPE_TOP.y - PULL, 0.0, 0.2, Tween.TRANS_QUAD, Tween.EASE_OUT)
	anim.move(rope, "position:y", ROPE_TOP.y, 0.22, 0.5, Tween.TRANS_BACK, Tween.EASE_OUT)
	# The bell answers the pull and swings down, a little less each way.
	var from := 0.18
	for swing: float in [0.62, -0.5, 0.36, -0.22, 0.1, 0.0]:
		anim.move(bell, "rotation:z", swing, from, 0.26)
		from += 0.26
	anim.sound(str((state.get("sounds", {}) as Dictionary).get("base", "")), 0.3)
	anim.move(basket, "position:y", 0.16, 0.42, 0.16, Tween.TRANS_QUAD, Tween.EASE_OUT)
	anim.move(basket, "position:y", 0.0, 0.58, 0.2, Tween.TRANS_BOUNCE, Tween.EASE_OUT)

## Walking up to the bell's front sets it off.
func trigger() -> Dictionary:
	return {"area": Rect2(-0.1, 0.32, 0.8, 0.4)}

func solids(_state: Dictionary) -> Array[Rect2]:
	return [Rect2(-0.3, -0.3, 0.6, 0.6), Rect2(BASKET.x - 0.18, BASKET.z - 0.18, 0.36, 0.36)]

func footprint() -> Rect2:
	return Rect2(-0.7, -0.34, 1.44, 1.08)
