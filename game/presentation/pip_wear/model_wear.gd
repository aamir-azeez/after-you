extends RefCounted
## The hats and leaves made with the Blender kit (content/cosmetics/model_looks.gd names each item's
## model part, colours and fit; models/hats_v2.py and leaves_v2.py draw them). One art script serves
## every such item: a hat part is drawn in head space on the pip's head; a leaf part replaces the pip's
## leaf mesh (its origin the stalk) and so sways, turns, hides and is raised with it.
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const ModelLooks = preload("res://content/cosmetics/model_looks.gd")

static func wear(look: RefCounted) -> void:
	var slot: String = look.slot()
	var id := str(look.outfit.get(slot, ""))
	var spec: Dictionary = ModelLooks.LOOKS.get(id, {})
	if spec.is_empty(): return
	var path := str(spec.model)
	var part := str(spec.part)
	var colors := _colors(spec.colors)
	if slot == "leaf":
		look.swap_mesh(look.leaf(), Models.painted(path, part, colors))
		look.set_material(look.leaf(), _material())
		if spec.has("seed_with_leaf"): look.lift_seed(float(spec.seed_with_leaf), true)
	else:
		look.mesh(look.head(), Models.painted(path, part, colors), _material())
		if spec.has("seed_lift"): look.lift_seed(float(spec.seed_lift))

static func _material() -> StandardMaterial3D:
	return Primitives.palette_material(Primitives.shared_material(Color.WHITE))

## {slot: "hex"} as {slot: Color}.
static func _colors(table: Dictionary) -> Dictionary:
	var made: Dictionary = {}
	for slot: String in table: made[slot] = Color(str(table[slot]))
	return made
