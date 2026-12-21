extends RefCounted
## Orchard skin (body): soft pink blossom petals resting on the pip, as the
## Orchard board draws it (Fruits board 4a), and petals falling round it like
## leaves from a tree. The pip keeps its own colour.
##
## The resting petals lie on the top of the head (kit on_head), where the
## surface faces up, clear of the eyes, and move with the head.
##
## The falling petals are the kit's falling effect (kit/fall_effect.gd) with
## the petal shape in the resting petals' two pinks; its other numbers are the
## kit's defaults, which are this skin's fall. Draw calls: the head petals, the falling
## petals.
const Kit = preload("res://presentation/kit/pip_wear_kit.gd")
const FallEffect = preload("res://presentation/kit/fall_effect.gd")

const PETAL := Color("f5b8c9")
const PETAL_DEEP := Color("ee9fb6")
## A resting petal's half sizes: long, thick, wide. Big enough to read as a
## petal on a shop card.
const PETAL_SIZE := Vector3(0.072, 0.009, 0.046)
const PETAL_SEGMENTS := 8
const GAP := 0.003
## Resting petals: [direction from the head's centre, turn (radians) of the
## petal's long side]. They lie flat on the top of the head only, where the
## surface faces up (within MAX_TILT of straight up), as real petals would
## rest; none on the sides, front or back. They keep clear of the middle of
## the top, where a carried seed rests, and of the leaf's corner; a few
## overlap.
const MAX_TILT := 0.61 # 35 degrees
const HEAD_PETALS := [
	[Vector3(-0.02, 0.3, -0.18), 0.5],
	[Vector3(0.11, 0.3, -0.16), -0.4],
	[Vector3(0.21, 0.3, -0.03), 1.2],
	[Vector3(0.08, 0.3, 0.2), 0.2],
	[Vector3(-0.1, 0.3, 0.18), -0.6],
	[Vector3(-0.15, 0.3, 0.07), 0.9],
]

## The falling petals: the kit's all-round fall (kit/fall_effect.gd DEFAULTS).
const FALL := {"id": "orchard_skin", "shape": &"petal", "colors": [PETAL, PETAL_DEEP]}

static func wear(look: RefCounted) -> void:
	look.mesh(look.head(), Kit.cached_mesh("orchard_skin:head", _head), Kit.vertex_material())
	FallEffect.wear(look, FALL)

static func _head() -> Mesh:
	var parts := Kit.Parts.new()
	for index in range(HEAD_PETALS.size()):
		var petal: Array = HEAD_PETALS[index]
		parts.blob_at(_colour(index), Kit.on_head(petal[0], _toward(petal[1]), PETAL_SIZE, GAP), PETAL_SEGMENTS, 2)
	return parts.commit()

static func _colour(index: int) -> Color:
	return PETAL if index % 2 == 0 else PETAL_DEEP

## The petal's long side, turned `turn` from level, before it is laid on the surface.
static func _toward(turn: float) -> Vector3:
	return Vector3(cos(turn), sin(turn), 0.0)
