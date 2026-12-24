extends RefCounted
## World kit: the scenery of the space levels (the private Blender kit's models/space_bits.py), built for kit/props.gd, which
## hands every kind named here on. KINDS is the whole list: a kind is parts of one model stood on the prop's foot, so a new
## one is a row here. Still parts fold with the scenery; a part with "how" is a node of its own that kit/lively.gd moves, and
## with "near" in it notices a pip walking by. "kids" are parts that move with it, "glass" marks a pane. "color" on a prop recolours its main slot, "variant" picks one of "variants", "whole" builds each part as one mesh (for what drifts and never folds).
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Lively = preload("res://presentation/kit/lively.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const BITS := "res://assets/models/space_bits.glb"
## Furniture and the beetle (models/pile_bits.py): a kind of another model names it in "model".
const PILE := "res://assets/models/pile_bits.glb"

const LAMP := {"color": Color("ffe3a0"), "glow": Color("f2a94e"), "energy": 0.9}
## Every slot of the space models (space_bits.glb, space_far.glb) and its usual colour.
const COLORS := {
	"brine": Color("c9d47a"), "pickle": Color("6f9a4a"), "pickle_light": Color("8fb85c"), "lid": Color("d0503f"), "lid_dark": Color("a83a34"), "wood_light": Color("d0a878"),
	"sofa": Color("d98a4e"), "sofa_dark": Color("b0653a"), "brass": Color("e3b04f"), "ivory": Color("fff6e2"), "ink": Color("3b3330"), "steel": Color("aab3c2"), "steel_dark": Color("7f889b"),
	"shell": Color("5b4a86"), "shell_dark": Color("3f3463"), "shell_light": Color("8c78b8"), "belt": Color("d0503f"), "rug": Color("63b0a8"),
	"rock": Color("bfb2d2"), "rock_dark": Color("8f80ad"), "rock_light": Color("dbd0e6"), "moss": Color("86c79c"), "moss_light": Color("aedfae"),
	"cheese": Color("f4d487"), "cheese_dark": Color("d7a456"), "cheese_light": Color("fbe7b0"), "wood": Color("b08a62"), "wood_dark": Color("7a5c43"), "rope": Color("e3cf9f"),
	"lamp": LAMP, "cream": Color("fdeed2"), "red": Color("d96f5c"), "teal": Color("63b0a8"), "navy": Color("56628f"), "pink": Color("f2a6b4"), "gold": Color("e3b04f"),
	"leaf": Color("79c2a4"), "leaf_light": Color("a6dfbe"), "fruit": Color("ffd27a"), "stem": Color("f4e6d0"), "cap": Color("e98f86"), "spot": Color("fff1d6"), "petal": Color("f9cadb"),
	"iron": Color("6c6a7d"), "dark": Color("4a4060"), "eye": Color("3b3330"), "soil": Color("7d6079"), "puff": Color("fff6e6"), "fur": Color("cdb9d8"), "glass": Color("c5ecf0"),
}

## kind -> "half": half its footprint (x, z) and its height, m at size 1; "parts": [{"part", "at" [x, y, z], "size", "rot", "how"}]
## (a plain string is a still part at the foot); "tint": the slot "color" paints; "foot": the share of the footprint on the floor.
const KINDS := {
	"moon_lamp": {"half": Vector3(0.45, 0.18, 1.62), "parts": ["moon_lamp", {"part": "moon_lamp_light"}]},
	"star_lamp": {"half": Vector3(0.12, 0.12, 0.9), "parts": ["star_lamp", {"part": "star_lamp_light"}]},
	"moon_tree": {"half": Vector3(0.58, 0.55, 1.62), "tint": "leaf", "variants": [["moon_tree_a"], ["moon_tree_b"]]},
	"moss_puff": {"half": Vector3(0.42, 0.3, 0.52), "tint": "pink", "parts": ["moss_puff"]},
	"star_flowers": {"half": Vector3(0.32, 0.22, 0.15), "tint": "petal", "parts": ["star_flowers"]},
	"cheese_rock": {"half": Vector3(0.44, 0.36, 0.5), "parts": ["cheese_rock"]},
	"moon_rock": {"half": Vector3(0.46, 0.34, 0.45), "parts": ["moon_rock"]},
	"crater": {"half": Vector3(0.62, 0.62, 0.12), "parts": ["crater"]},
	"shrooms": {"half": Vector3(0.44, 0.34, 0.5), "tint": "cap", "parts": [
		{"part": "shroom", "at": [-0.05, 0, -0.06], "size": 1.15, "how": {"move": "squash", "near": 0.95, "again": 1.2}},
		{"part": "shroom", "at": [0.24, 0, 0.1], "size": 0.75, "rot": 40, "how": {"move": "squash", "near": 0.95, "again": 1.2, "phase": 0.12}},
		{"part": "shroom", "at": [-0.27, 0, 0.13], "size": 0.55, "rot": -30, "how": {"move": "squash", "near": 0.95, "again": 1.2, "phase": 0.24}}]},
	"patch_rocket": {"half": Vector3(0.8, 0.8, 2.36), "tint": "red", "parts": ["patch_rocket", {"part": "patch_rocket_window"}]},
	"mouse_hole": {"half": Vector3(0.4, 0.38, 0.5), "parts": ["mouse_burrow", {"part": "moon_mouse", "at": [0, 0.13, 0], "how": {"move": "duck", "reach": 0.44, "near": 1.0, "again": 3.6}}]},
	"moon_hen": {"half": Vector3(0.18, 0.24, 0.48), "tint": "teal", "parts": [{"part": "moon_hen", "how": {"move": "hop", "reach": 0.42, "near": 0.8, "again": 4.0}, "kids": {"Bubble": {"part": "bubble", "glass": true}}}]},
	"moth": {"half": Vector3(0.24, 0.16, 0.9), "tint": "fruit", "parts": [{"part": "moth_body", "at": [0, 0.75, 0], "how": {"move": "flit", "reach": 0.34, "near": 0.9, "again": 5.0},
		"kids": {"WingR": {"part": "moth_wing", "at": [0.02, 0.01, 0]}, "WingL": {"part": "moth_wing", "at": [-0.02, 0.01, 0], "flip": true}}}]},
	"glass_garden": {"half": Vector3(0.56, 0.56, 0.95), "tint": "leaf", "parts": ["glass_garden", {"part": "glass_garden_dome", "glass": true}]},
	"wash_line": {"half": Vector3(1.13, 0.16, 1.45), "tint": "pink", "parts": ["wash_line",
		{"part": "wash_quilt", "at": [-0.5, 1.255, 0], "how": {"move": "sway", "axis": "x", "angle": 0.09, "rate": 1.3, "near": 0.8, "again": 2.5}},
		{"part": "wash_sheet", "at": [0.17, 1.24, 0], "how": {"move": "sway", "axis": "x", "angle": 0.11, "rate": 1.5, "phase": 1.1, "near": 0.8, "again": 2.5}},
		{"part": "wash_sock", "at": [0.56, 1.25, 0], "how": {"move": "sway", "axis": "x", "angle": 0.16, "rate": 2.1, "phase": 0.4, "near": 0.7, "again": 2.0}}]},
	"telescope": {"half": Vector3(0.36, 0.36, 1.05), "tint": "teal", "parts": ["scope_legs", {"part": "scope_tube", "at": [0, 0.7, 0], "how": {"move": "turn", "angle": 0.75, "rate": 0.35, "near": 1.7, "again": 4.5}}]},
	"quilt_basket": {"half": Vector3(0.36, 0.36, 0.6), "tint": "pink", "parts": ["quilt_basket"]},
	"balloon": {"half": Vector3(0.34, 0.34, 1.98), "tint": "pink", "parts": ["balloon_stone", {"part": "balloon", "at": [0, 0.21, 0], "how": {"move": "bob", "reach": 0.0, "angle": 0.06, "rate": 0.8, "near": 0.8, "again": 3.0}}]},
	"whirligig": {"half": Vector3(0.4, 0.16, 1.45), "tint": "red", "parts": ["whirl_post", {"part": "whirl_spoons", "at": [0, 1.05, 0.1], "how": {"move": "spin", "rate": 0.9, "near": 0.9, "again": 2.0}}]},
	"moon_cottage": {"half": Vector3(0.9, 0.9, 1.56), "tint": "cap", "parts": ["moon_cottage", {"part": "moon_cottage_window"}]},
	"moon_bench": {"half": Vector3(0.7, 0.28, 0.72), "tint": "cheese", "parts": ["moon_bench"]},
	"lantern_string": {"half": Vector3(0.92, 0.1, 0.0), "hangs": 0.5, "parts": ["lantern_string", {"part": "lantern_string_light"}]},
	"teapot": {"half": Vector3(0.36, 0.23, 0.62), "tint": "teal", "parts": ["teapot"]},
	"paper_plane": {"half": Vector3(0.21, 0.3, 0.1), "tint": "puff", "parts": ["paper_plane"]},
	"float_rock": {"half": Vector3(0.36, 0.3, 0.36), "hangs": 0.25, "tint": "moss", "parts": ["float_rock"]},
	"cloud": {"half": Vector3(0.6, 0.27, 0.35), "tint": "puff", "parts": ["cloud_puff"]},
	"parasol": {"half": Vector3(0.88, 0.88, 1.84), "tint": "red", "parts": ["parasol"]},
	"sunflower": {"half": Vector3(0.28, 0.2, 1.1), "tint": "gold", "parts": ["sunflower_stem", {"part": "sunflower_head", "at": [0, 0.82, 0.0], "how": {"move": "turn", "angle": 0.7, "rate": 0.25, "near": 1.9, "again": 4.5}}]},
	"cogs": {"half": Vector3(0.52, 0.2, 1.1), "tint": "gold", "parts": ["cog_post", {"part": "cog_big", "at": [0, 0.62, 0], "how": {"move": "spin", "rate": 0.5, "near": 0.9, "again": 3.0}},
		{"part": "cog_small", "at": [0.42, 0.88, 0], "how": {"move": "spin", "rate": -0.857}}]},
	"star_jar": {"half": Vector3(0.19, 0.19, 0.6), "parts": ["star_jar", {"part": "star_jar_light"}, {"part": "star_jar_glass", "glass": true}]},
	"sofa": {"model": PILE, "half": Vector3(0.86, 0.45, 0.86), "tint": "sofa", "parts": ["sofa"]},
	"cushions": {"model": PILE, "half": Vector3(0.45, 0.4, 0.1), "tint": "sofa", "parts": ["cushions"]},
	"piano": {"model": PILE, "half": Vector3(0.56, 0.34, 0.91), "parts": ["piano"]},
	"drawers": {"model": PILE, "half": Vector3(0.44, 0.33, 0.77), "tint": "teal", "parts": ["drawers", {"part": "drawer", "at": [0, 0.375, 0.265], "how": {"move": "slide", "reach": 0.24, "near": 1.0, "again": 3.5}}]},
	"wardrobe": {"model": PILE, "half": Vector3(0.49, 0.28, 1.6), "parts": ["wardrobe"]},
	"side_table": {"model": PILE, "half": Vector3(0.285, 0.285, 0.69), "parts": ["side_table"]},
	"shed": {"model": PILE, "half": Vector3(0.68, 0.56, 1.68), "tint": "teal", "parts": ["shed"]},
	"dented_door": {"model": PILE, "half": Vector3(0.4, 0.15, 1.4), "tint": "teal", "parts": ["dented_door"]},
	"bent_spoon": {"model": PILE, "half": Vector3(0.6, 0.12, 0.98), "parts": [{"part": "bent_spoon", "how": {"move": "sway", "angle": 0.02, "rate": 1.1, "near": 0.9, "again": 1.5}}]},
	"flat_hammer": {"model": PILE, "half": Vector3(0.68, 0.31, 0.22), "parts": ["flat_hammer"]},
	"strong_beetle": {"model": PILE, "half": Vector3(0.84, 0.8, 2.75), "tint": "shell", "parts": ["beetle_body", {"part": "beetle_head", "how": {"move": "turn", "angle": 0.28, "rate": 0.5, "near": 2.6, "again": 5.0}}]},
	"beetle_lifting": {"model": PILE, "half": Vector3(0.9, 0.8, 4.22), "tint": "shell", "parts": ["beetle_body", {"part": "beetle_head", "how": {"move": "turn", "angle": 0.28, "rate": 0.5, "near": 2.6, "again": 5.0}, "kids": {"Shed": {"part": "shed", "at": [0, 1.1, 0.02]}}}]},
	"leaf_bough": {"half": Vector3(1.45, 0.35, 0.45), "hangs": 0.65, "tint": "leaf", "parts": ["leaf_bough", {"part": "hung_lantern", "at": [0.62, 0.04, 0.16], "how": {"move": "sway", "angle": 0.09, "rate": 1.2}, "kids": {"Light": {"part": "hung_lantern_light"}}}]},
}
## Drawn along "from" to "to" (cm): "section" [part, its length, m], and "end" the last post.
const LINES := {"star_fence": {"section": ["star_fence", 0.5], "end": "star_post", "tint": "gold"}}

static func has(kind: String) -> bool:
	return KINDS.has(kind) or LINES.has(kind)

## Half its footprint (x, z) and its height, at size `s`.
static func size(spec: Dictionary, s: float) -> Vector3:
	return (KINDS[str(spec.kind)].half as Vector3) * s

## How far kind `kind` hangs under the height it is placed at, m at size 1.
static func hangs(kind: String) -> float:
	return float(KINDS[kind].get("hangs", 0.0)) if KINDS.has(kind) else 0.0

static func build(root: Node3D, spec: Dictionary, s: float, lit: bool) -> void:
	var line: bool = LINES.has(str(spec.kind))
	var row: Dictionary = LINES[str(spec.kind)] if line else KINDS[str(spec.kind)]
	var salt := absf(float(spec.get("at", [0, 0])[0]) * 0.7 + float(spec.get("at", [0, 0])[1]) * 0.31)
	var colors := COLORS.duplicate()
	if not lit: colors["lamp"] = (LAMP.color as Color).darkened(0.25)
	if spec.has("color") and row.has("tint"): colors[str(row.tint)] = Color(str(spec.color))
	for slot: String in spec.get("colors", {}): colors[slot] = Color(str(spec.colors[slot]))
	if line:
		_line(root, row, Vector2(spec.from[0], spec.from[1]) / 100.0, Vector2(spec.to[0], spec.to[1]) / 100.0, colors, s)
		return
	var parts: Array = row.parts if row.has("parts") else row.variants[posmod(int(spec.get("variant", int(salt))), row.variants.size())]
	for entry: Variant in parts: _part(root, entry if entry is Dictionary else {"part": entry}, colors, s, salt, spec.has("whole"), str(row.get("model", BITS)))

## Whole sections from `from` to `to`, each stretched a touch so the last ends on its post.
static func _line(root: Node3D, row: Dictionary, from: Vector2, to: Vector2, colors: Dictionary, s: float) -> void:
	var step := (to - from).length()
	var count := maxi(1, roundi(step / (float(row.section[1]) * s)))
	var stretch := step / count / float(row.section[1])
	var turn := Basis(Vector3.UP, -(to - from).angle())
	for index in range(count + 1):
		var at := from.lerp(to, float(index) / count)
		var node := Models.still(BITS, str(row.end if index == count else row.section[0]), colors, root)
		node.transform = Transform3D(turn * Basis.from_scale(Vector3(stretch, s, s)), Vector3(at.x, 0, at.y))

static func _part(root: Node3D, entry: Dictionary, colors: Dictionary, s: float, salt: float, own_node := false, model := BITS) -> Node3D:
	var how: Dictionary = entry.get("how", {})
	# A part that moves is one painted mesh; one with a glow or under glass keeps its own look, so it stays a still part in a node of its own.
	var glows := entry.has("glass") or Models.slots(model, str(entry.part)).any(func(slot: String) -> bool: return colors[slot] is Dictionary)
	var node: Node3D = Models.still(model, str(entry.part), colors, root) if glows or not (own_node or not how.is_empty()) else Models.moving(model, str(entry.part), colors, root)
	if entry.has("glass"):
		for leaf: MeshInstance3D in node.get_children(): leaf.material_override = _glass()
	var at: Array = entry.get("at", [0, 0, 0])
	var k := s * float(entry.get("size", 1.0))
	node.position = Vector3(at[0], at[1], at[2]) * s + node.position * k
	node.rotation.y = deg_to_rad(float(entry.get("rot", 0)))
	node.scale = Vector3(-k if entry.has("flip") else k, k, k)
	for name: String in entry.get("kids", {}):
		var kid: Node3D = _part(node, entry.kids[name], colors, 1.0, salt, true, model)
		kid.name = name
	if not how.is_empty():
		var kept := how.duplicate()
		kept["phase"] = float(how.get("phase", 0.0)) + fmod(salt, 9.0)
		Lively.mark(node, kept)
	return node

static func _glass() -> StandardMaterial3D:
	if _pane == null:
		_pane = Primitives.fresh_material(Color(0.78, 0.93, 0.95, 0.24), 0.1)
		_pane.rim_enabled = true
		_pane.rim = 0.9
		SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/kit/space_set.gd"), "release_cached"))
	return _pane

static var _pane: StandardMaterial3D

static func release_cached() -> void:
	_pane = null
