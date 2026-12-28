extends RefCounted
## World kit: the stamp keeper's low desk with his ink pad and papers, as the prop kind "keeper_desk" (kit/props.gd). The prop's
## spot is where he stands behind it, facing the prop's +z; he is a character of the level ("talkers") or a film, never part of
## this. "loose": the sheets lying round him, too.
const Models = preload("res://presentation/kit/models.gd")
const InkCircle = preload("res://presentation/kit/ink_circle.gd")
const MODEL := "res://assets/models/keeper_desk.glb"
const COLORS := {"desk": Color("a9754a"), "desk_leg": Color("855a39"), "tin": Color("8d9aa0"), "ink": InkCircle.INK, "paper": Color("f4ecd8")}
## His own size ("scale" in assets/characters/keeper.json): everything here is in his model's units.
const UNIT := 0.25
## How high what lies on the floor lies: over boards that stand proud of it (kit/surfaces.gd PLANK_TOP), and its circle over that.
const ON_FLOOR := 0.056
const ON_SHEET := 0.084
## [part, x, y, z, turn in degrees].
const SET := [["desk", 0.0, 0.0, 1.18, 0.0], ["inkpad", 0.66, 0.3, 1.14, -6.0], ["pile", -0.7, 0.3, 1.16, 0.0], ["sheet", 0.02, 0.3, 1.2, 4.0]]
const LOOSE := [["sheet", -1.95, ON_FLOOR, 0.25, 24.0], ["sheet", 1.46, ON_FLOOR, 0.75, -18.0], ["sheet", -1.3, ON_FLOOR, -0.75, 61.0]]
## The circles he has already made, one to a sheet: [x, y, z, radius, variant].
const PRINTED := [[0.02, 0.32, 1.2, 0.22, 1], [-0.7, 0.489, 1.16, 0.2, 2]]
const LOOSE_PRINTED := [[-1.95, ON_SHEET, 0.25, 0.2, 4], [1.46, ON_SHEET, 0.75, 0.2, 5], [-1.3, ON_SHEET, -0.75, 0.2, 6]]

static func build(root: Node3D, spec: Dictionary) -> void:
	var loose := bool(spec.get("loose", false))
	for item: Array in SET + (LOOSE if loose else []):
		var part := Models.still(MODEL, str(item[0]), COLORS, root, false)
		part.position = Vector3(item[1], item[2], item[3]) * UNIT
		part.rotation.y = deg_to_rad(float(item[4]))
	for print_spec: Array in PRINTED + (LOOSE_PRINTED if loose else []):
		var mark := InkCircle.build(root, {"radius": float(print_spec[3]) * UNIT * 100.0, "variant": print_spec[4]})
		mark.position = Vector3(print_spec[0], print_spec[1], print_spec[2]) * UNIT
		InkCircle.lay(mark, root)
