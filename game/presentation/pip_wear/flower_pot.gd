extends RefCounted
## The Flower pot (hat): a turned shape (kit Parts.lathe) from its outline, sat
## on the head's top toward the side away from the leaf and leaning away from
## it, so the leaf grows clear beside it ("pokes_through"). It stands upside
## down, a pale rim on the head and a dark matte opening under it. One baked
## mesh, one draw call.
const Kit = preload("res://presentation/kit/pip_wear_kit.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")

const POT := Color("c68160")
const POT_RIM := Color("e7b58c")
const INK := UiTokens.INK

## Its outline from bottom to top ([radius, height, colour], kit Parts.lathe).
const PROFILE := [[0.0, 0.004, INK], [0.135, 0.0, POT_RIM], [0.176, 0.0, POT_RIM], [0.18, 0.052, POT_RIM], [0.152, 0.056, POT], [0.118, 0.215, POT], [0.0, 0.222, POT]]
const SIDES := 10
## Where its bottom sits on the head, its turn (head space) and size.
const AT := Vector3(0.15, 0.228, -0.02)
const TURN := Vector3(0.0, 0.25, -0.3)
const SCALE := 1.15
## The metres a carried seed sits higher while it is worn, just clear of the
## pot (pip_outfit.gd lift_seed).
const SEED_LIFT := 0.135

static func wear(look: RefCounted) -> void:
	look.mesh(look.head(), Kit.cached_mesh("flower_pot", _build), Kit.vertex_material())
	look.lift_seed(SEED_LIFT)

static func _build() -> Mesh:
	var parts := Kit.Parts.new()
	parts.push(Kit.Parts.place(AT, TURN, Vector3.ONE * SCALE))
	parts.lathe(PROFILE, SIDES)
	parts.pop()
	return parts.commit()
