extends RefCounted
## The hats and leaves made with the Blender kit (content/cosmetics/model_looks.gd names each item's
## model part, colours and fit; models/hats_v2.py and leaves_v2.py draw them). One art script serves
## every such item: a hat part is drawn in head space on the pip's head; a leaf part replaces the pip's
## leaf mesh (its origin the stalk) and so sways, turns, hides and is raised with it.
## A part with a glowing slot is drawn as plain leaves (Models.still), any other as one mesh.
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
	if slot == "leaf" and bool(spec.get("add", false)):
		look.mesh(look.leaf(), Models.painted(path, part, colors), _material())
	elif slot == "leaf":
		look.swap_mesh(look.leaf(), Models.painted(path, part, colors))
		look.set_material(look.leaf(), _material())
		if spec.has("seed_with_leaf"): look.lift_seed(float(spec.seed_with_leaf), true)
	else:
		if _glows(colors):
			# The plain slots are one mesh, the glowing slots their own plain leaves (a glow cannot ride on vertex colours).
			var plain := colors.duplicate()
			var holder := Node3D.new()
			holder.name = "Wear"
			Models.still(path, part, colors, holder)
			var made := holder.get_child(0)
			for child: Node in made.get_children():
				if colors[child.name] is Dictionary:
					plain[child.name] = null
				else:
					made.remove_child(child)
					child.free()
			look.mesh(look.head(), Models.painted(path, part, plain), _material())
			look.attach(look.head(), holder)
		else:
			look.mesh(look.head(), Models.painted(path, part, colors), _material())
		if bool(spec.get("hide_leaf", false)) and not look.outfit.has("leaf"): look.hide_leaf()
		if spec.has("seed_lift"): look.lift_seed(float(spec.seed_lift))
	if spec.has("effect"): (load(str(spec.effect)) as Script).call("add_effect", look)

static func _material() -> StandardMaterial3D:
	return Primitives.palette_material(Primitives.shared_material(Color.WHITE))

static func _glows(colors: Dictionary) -> bool:
	for value: Variant in colors.values():
		if value is Dictionary: return true
	return false

## {slot: "hex"} or {slot: {"color": hex, "glow": hex, "energy": n}} as Colors.
static func _colors(table: Dictionary) -> Dictionary:
	var made: Dictionary = {}
	for slot: String in table:
		var value: Variant = table[slot]
		if value is Dictionary:
			var row: Dictionary = (value as Dictionary).duplicate()
			row["color"] = Color(str(row.color))
			if row.has("glow"): row["glow"] = Color(str(row.glow))
			made[slot] = row
		else:
			made[slot] = Color(str(value))
	return made
