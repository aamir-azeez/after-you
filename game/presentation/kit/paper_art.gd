extends RefCounted
## Small things cut out of paper for a pop-up book's pages (a "paper" part of a kit/space_set.gd row): each is a picture
## (kit/paper.gd cut_out) standing on its foot, slotted across a second one so it is never seen edge on.
const Paper = preload("res://presentation/kit/paper.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const CREAM := Color("fff4e0")
const CORAL := Color("e8705c")
const TEAL := Color("2f8f8a")
const GUM := Color("f2a0a8")
const YELLOW := Color("f4bd4a")
const INK := Color("33303a")

## Builds picture `name` under `parent`; `tint` is its main colour, `across` slots a second one through it. A picture called
## `name`_back is printed on its far side.
static func build(name: String, tint: Color, across: bool, parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = name.to_pascal_case()
	parent.add_child(root)
	for turn in range(2 if across else 1):
		var paper := Paper.new()
		paper.cut_out(shapes(name, tint), 0.0, 0.028)
		if across:
			# The far side of each sheet is printed too.
			var back := Paper.new()
			back.cut_out(shapes(name, tint), 0.006, 0.0)
			back.done(root, "Paper").rotation.y = PI + PI * 0.5 * float(turn)
		paper.done(root, "Paper").rotation.y = PI * 0.5 * float(turn)
	var behind := shapes(name + "_back", tint)
	if not behind.is_empty():
		var print := Paper.new()
		print.cut_out(behind, 0.006, 0.0)
		print.done(root, "Back").rotation.y = PI
	return root

static func shapes(name: String, tint: Color) -> Array:
	if name.begins_with("croc_"): return LazyScripts.fetch("res://presentation/kit/paper_croc.gd").part(name)
	match name:
		# Seen far off: false teeth, open.
		"dentures":
			var set: Array = []
			for side: float in [-1.0, 1.0]:
				set.append([tint, Paper.points([-1.5, side * 0.42, 1.5, side * 0.42, 1.55, side * 0.75, 1.2, side * 1.12, 0.6, side * 1.28, -0.6, side * 1.28, -1.2, side * 1.12, -1.55, side * 0.75] if side > 0.0 else [-1.55, -0.75, -1.2, -1.12, -0.6, -1.28, 0.6, -1.28, 1.2, -1.12, 1.55, -0.75, 1.5, -0.42, -1.5, -0.42])])
				for index in range(6):
					var x := -1.2 + 0.48 * float(index)
					set.append([Color("fffaf0"), Paper.points([x - 0.21, side * 0.70, x - 0.20, side * 0.28, x - 0.10, side * 0.18, x + 0.10, side * 0.18, x + 0.20, side * 0.28, x + 0.21, side * 0.70, x, side * 0.80])])
			return set
		"cloud": return [[tint, Paper.oval(-0.42, 0.20, 0.34, 0.20)], [tint, Paper.oval(0.44, 0.20, 0.36, 0.20)], [tint, Paper.oval(-0.02, 0.32, 0.42, 0.32)], [tint, Paper.card(-0.74, 0.0, 0.78, 0.26, 0.12)]]
		"lolly_stick": return [[CREAM, Paper.card(-0.035, 0.03, 0.035, 0.95, 0.02)]]
		"lolly_head":
			# Rings round the middle, with a bite of light.
			return [[tint, Paper.oval(0, 0, 0.34, 0.34, 0.0, 24)], [CREAM, Paper.oval(0.03, 0, 0.25, 0.25, 0.0, 20), true], [tint, Paper.oval(0.0, 0.02, 0.18, 0.18, 0.0, 18), true], [CREAM, Paper.oval(0.02, 0.0, 0.10, 0.10, 0.0, 14), true], [CREAM, Paper.oval(-0.20, 0.17, 0.05, 0.09, -40.0, 10), true]]
		"sweet":
			return [[tint, Paper.points([-0.16, 0.16, -0.36, 0.30, -0.33, 0.16, -0.36, 0.02])], [tint, Paper.points([0.16, 0.16, 0.36, 0.02, 0.33, 0.16, 0.36, 0.30])], [tint, Paper.oval(0, 0.16, 0.19, 0.16, 0.0, 18)],
				[CREAM, Paper.points([-0.10, 0.04, -0.02, 0.01, 0.04, 0.31, -0.04, 0.31]), true], [CREAM, Paper.points([0.07, 0.03, 0.12, 0.06, 0.14, 0.24, 0.10, 0.28]), true]]
		"mouthwash":
			return [[GUM, Paper.points([-0.22, 0.0, 0.22, 0.0, 0.24, 0.10, 0.24, 0.56, 0.10, 0.72, -0.10, 0.72, -0.24, 0.56, -0.24, 0.10])], [TEAL, Paper.card(-0.13, 0.70, 0.13, 0.90, 0.03)], [CREAM, Paper.card(-0.17, 0.16, 0.17, 0.46, 0.05), true],
				[CORAL, Paper.oval(-0.06, 0.31, 0.055, 0.07), true], [CORAL, Paper.oval(0.06, 0.31, 0.055, 0.07), true], [Color("fbd0d2"), Paper.card(-0.19, 0.50, -0.15, 0.60, 0.02), true]]
		"apple_core":
			return [[Color("fff1c9"), Paper.points([-0.10, 0.06, 0.10, 0.06, 0.07, 0.22, 0.10, 0.36, -0.10, 0.36, -0.07, 0.22])], [CORAL, Paper.oval(0, 0.06, 0.20, 0.07, 0.0, 16)], [CORAL, Paper.oval(0, 0.38, 0.21, 0.08, 0.0, 16)], [Color("7a5c43"), Paper.card(-0.02, 0.42, 0.02, 0.56, 0.01)],
				[Color("86c37a"), Paper.oval(0.10, 0.52, 0.09, 0.045, 25.0, 12)], [Color("7a5c43"), Paper.oval(0.0, 0.21, 0.02, 0.035), true]]
		"no_biting":
			# A round sign: a biscuit, crossed out.
			return [[TEAL, Paper.card(-0.035, 0.03, 0.035, 0.80, 0.0)], [CORAL, Paper.oval(0, 0.98, 0.32, 0.32, 0.0, 24)], [CREAM, Paper.oval(0, 0.98, 0.24, 0.24, 0.0, 24), true], [Color("c99462"), Paper.oval(0, 0.98, 0.15, 0.15, 0.0, 16), true], [Color("7a5c43"), Paper.oval(-0.05, 1.02, 0.025, 0.025, 0.0, 8), true], [Color("7a5c43"), Paper.oval(0.06, 0.96, 0.025, 0.025, 0.0, 8), true],
				[Color("7a5c43"), Paper.oval(-0.02, 0.92, 0.02, 0.02, 0.0, 8), true], [CORAL, Paper.points([-0.20, 1.14, -0.16, 1.18, 0.20, 0.82, 0.16, 0.78]), true]]
		"loose_tooth":
			# A dark line round it and a long pink root, so it still reads small, by a pip's head.
			return [[INK, Paper.points([-0.21, 0.54, -0.23, 0.36, -0.18, 0.20, -0.16, -0.01, -0.06, -0.03, 0.0, 0.11, 0.06, -0.03, 0.16, -0.01, 0.18, 0.20, 0.23, 0.36, 0.21, 0.54, 0.09, 0.58, 0.0, 0.55, -0.09, 0.58])],
				[Color("fffaf0"), Paper.points([-0.17, 0.51, -0.19, 0.36, -0.14, 0.22, 0.14, 0.22, 0.19, 0.36, 0.17, 0.51, 0.08, 0.54, 0.0, 0.51, -0.08, 0.54]), true], [GUM, Paper.points([-0.14, 0.24, -0.12, 0.02, -0.07, 0.01, 0.0, 0.16, 0.07, 0.01, 0.12, 0.02, 0.14, 0.24]), true],
				[Color("e6dcc6"), Paper.card(-0.13, 0.33, -0.09, 0.48, 0.02), true], [INK, Paper.oval(-0.05, 0.39, 0.022, 0.03, 0.0, 8), true], [INK, Paper.oval(0.06, 0.39, 0.022, 0.03, 0.0, 8), true]]
		"gum": return [[GUM, Paper.points([-0.40, 0.0, 0.40, 0.0, 0.38, 0.09, 0.27, 0.15, 0.18, 0.05, -0.18, 0.05, -0.27, 0.15, -0.38, 0.09])]]
		"tube":
			return [[TEAL, Paper.points([-0.58, 0.02, 0.16, 0.0, 0.28, 0.09, 0.28, 0.25, 0.16, 0.34, -0.58, 0.30])], [CORAL, Paper.card(-0.62, 0.0, -0.52, 0.32, 0.02)], [CREAM, Paper.points([-0.36, 0.01, -0.16, 0.01, -0.02, 0.33, -0.22, 0.32]), true], [CREAM, Paper.card(0.27, 0.10, 0.40, 0.24, 0.02)]]
		"paste": return [[Color("fffaf0"), Paper.points([-0.06, 0.06, 0.02, 0.0, 0.12, 0.03, 0.15, 0.12, 0.08, 0.19, 0.10, 0.11, 0.04, 0.08, 0.0, 0.14])], [CORAL, Paper.points([-0.02, 0.06, 0.03, 0.03, 0.09, 0.06, 0.11, 0.11, 0.07, 0.07, 0.03, 0.055, 0.0, 0.09]), true]]
		"cup": return [[tint, Paper.points([-0.15, 0.0, 0.15, 0.0, 0.20, 0.36, -0.20, 0.36])], [CREAM, Paper.points([-0.165, 0.12, 0.165, 0.12, 0.175, 0.20, -0.175, 0.20]), true]]
		"brush_a", "brush_b":
			var own := Color("f0913a") if name == "brush_a" else Color("2fa39a")
			return [[own, Paper.points([-0.03, 0.0, 0.03, 0.0, 0.035, 0.50, 0.05, 0.54, 0.05, 0.80, -0.03, 0.80, -0.03, 0.54])], [CREAM, Paper.points([0.05, 0.56, 0.14, 0.56, 0.14, 0.78, 0.05, 0.78])], [Color("bfe0f2"), Paper.points([0.05, 0.63, 0.14, 0.63, 0.14, 0.70, 0.05, 0.70]), true]]
	return []
