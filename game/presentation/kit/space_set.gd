extends RefCounted
## World kit: the scenery of the space levels (the private Blender kit's models/space_bits.py), built for kit/props.gd, which
## hands every kind named here on. KINDS is the whole list: a kind is parts of one model stood on the prop's foot, so a new
## one is a row here. Still parts fold with the scenery; a part with "how" is a node of its own that kit/lively.gd moves, and
## with "near" in it notices a pip walking by. "color" on a prop recolours its main slot, "variant" picks one of "variants".
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Lively = preload("res://presentation/kit/lively.gd")
const BITS := "res://assets/models/space_bits.glb"

const LAMP := {"color": Color("ffe3a0"), "glow": Color("f2a94e"), "energy": 0.9}
## Every slot of the space models (space_bits.glb, space_far.glb) and its usual colour.
const COLORS := {
	"rock": Color("bfb2d2"), "rock_dark": Color("8f80ad"), "rock_light": Color("dbd0e6"), "moss": Color("86c79c"), "moss_light": Color("aedfae"),
	"cheese": Color("f4d487"), "cheese_dark": Color("d7a456"), "cheese_light": Color("fbe7b0"), "wood": Color("b08a62"), "wood_dark": Color("7a5c43"), "rope": Color("e3cf9f"),
	"lamp": LAMP, "cream": Color("fdeed2"), "red": Color("d96f5c"), "teal": Color("63b0a8"), "navy": Color("56628f"), "pink": Color("f2a6b4"), "gold": Color("e3b04f"),
	"leaf": Color("79c2a4"), "leaf_light": Color("a6dfbe"), "fruit": Color("ffd27a"), "stem": Color("f4e6d0"), "cap": Color("e98f86"), "spot": Color("fff1d6"), "petal": Color("f9cadb"),
	"iron": Color("6c6a7d"), "dark": Color("4a4060"), "eye": Color("3b3330"), "soil": Color("7d6079"), "puff": Color("fff6e6"), "glass": Color("c5ecf0"),
}

## kind -> "half": half its footprint (x, z) and its height, m at size 1; "parts": [{"part", "at" [x, y, z], "size", "rot", "how"}]
## (a plain string is a still part at the foot); "tint": the slot "color" paints; "foot": the share of the footprint on the floor.
const KINDS := {
	"moon_lamp": {"half": Vector3(0.2, 0.2, 1.62), "parts": ["moon_lamp", {"part": "moon_lamp_light"}]},
	"star_lamp": {"half": Vector3(0.12, 0.12, 0.9), "parts": ["star_lamp", {"part": "star_lamp_light"}]},
	"moon_tree": {"half": Vector3(0.52, 0.45, 1.62), "foot": 0.3, "tint": "leaf", "variants": [["moon_tree_a"], ["moon_tree_b"]]},
	"moss_puff": {"half": Vector3(0.42, 0.3, 0.52), "foot": 0.85, "tint": "pink", "parts": ["moss_puff"]},
	"star_flowers": {"half": Vector3(0.32, 0.22, 0.15), "tint": "petal", "parts": ["star_flowers"]},
	"cheese_rock": {"half": Vector3(0.44, 0.36, 0.5), "parts": ["cheese_rock"]},
	"moon_rock": {"half": Vector3(0.46, 0.34, 0.45), "parts": ["moon_rock"]},
	"crater": {"half": Vector3(0.62, 0.62, 0.12), "parts": ["crater"]},
	"shrooms": {"half": Vector3(0.44, 0.34, 0.5), "foot": 0.6, "tint": "cap", "parts": [
		{"part": "shroom", "at": [-0.05, 0, -0.06], "size": 1.15, "how": {"move": "squash", "near": 0.95, "again": 1.2}},
		{"part": "shroom", "at": [0.24, 0, 0.1], "size": 0.75, "rot": 40, "how": {"move": "squash", "near": 0.95, "again": 1.2, "phase": 0.12}},
		{"part": "shroom", "at": [-0.27, 0, 0.13], "size": 0.55, "rot": -30, "how": {"move": "squash", "near": 0.95, "again": 1.2, "phase": 0.24}}]},
	"patch_rocket": {"half": Vector3(0.8, 0.8, 2.36), "foot": 0.7, "tint": "red", "parts": ["patch_rocket", {"part": "patch_rocket_window"}]},
}

static func has(kind: String) -> bool:
	return KINDS.has(kind)

## Half its footprint (x, z) and its height, at size `s`.
static func size(spec: Dictionary, s: float) -> Vector3:
	return (KINDS[str(spec.kind)].half as Vector3) * s

## The share of the footprint that rests on the floor.
static func foot(kind: String) -> float:
	return float(KINDS[kind].get("foot", 1.0))

static func build(root: Node3D, spec: Dictionary, s: float, lit: bool) -> void:
	var row: Dictionary = KINDS[str(spec.kind)]
	var salt := absf(float(spec.get("at", [0, 0])[0]) * 0.7 + float(spec.get("at", [0, 0])[1]) * 0.31)
	var colors := COLORS.duplicate()
	if not lit: colors["lamp"] = (LAMP.color as Color).darkened(0.25)
	if spec.has("color") and row.has("tint"): colors[str(row.tint)] = Color(str(spec.color))
	for slot: String in spec.get("colors", {}): colors[slot] = Color(str(spec.colors[slot]))
	var parts: Array = row.parts if row.has("parts") else row.variants[posmod(int(spec.get("variant", int(salt))), row.variants.size())]
	for entry: Variant in parts: _part(root, entry if entry is Dictionary else {"part": entry}, colors, s, salt)

static func _part(root: Node3D, entry: Dictionary, colors: Dictionary, s: float, salt: float) -> void:
	var how: Dictionary = entry.get("how", {})
	# A part that moves is one painted mesh; one with a glow keeps its own look, so it stays a still part in a node of its own.
	var glows := Models.slots(BITS, str(entry.part)).any(func(slot: String) -> bool: return colors[slot] is Dictionary)
	var node: Node3D = Models.still(BITS, str(entry.part), colors, root) if how.is_empty() or glows else Models.moving(BITS, str(entry.part), colors, root)
	var at: Array = entry.get("at", [0, 0, 0])
	var k := s * float(entry.get("size", 1.0))
	node.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(entry.get("rot", 0)))).scaled(Vector3.ONE * k), Vector3(at[0], at[1], at[2]) * s + node.position * k)
	if not how.is_empty():
		var kept := how.duplicate()
		kept["phase"] = float(how.get("phase", 0.0)) + fmod(salt, 9.0)
		Lively.mark(node, kept)
