extends RefCounted
## Patchwork (body): broad softly curved colour fields, cream up top right,
## mint low left and plum low right of the head on a warm clay base; the body
## and feet split mint and plum with a small cream field at the top.
## A recipe for the skin pattern kit (kit/skin_pattern.gd), in the board's
## surface coordinates and palette.
const SkinPattern = preload("res://presentation/kit/skin_pattern.gd")

const CLAY := Color("dbab91")
const CREAM := Color("eee5d2")
const MINT := Color("f0cfa0")
const PLUM := Color("9a7478")
const RECIPE := {
	"id": "patchwork",
	"head": {
		"base": CLAY,
		"fields": [
			{"points": [Vector2(0.42, -0.62), Vector2(0.42, -0.1), Vector2(0.65, 0.34), Vector2(1.4, 0.45), Vector2(1.4, -0.7)], "color": CREAM, "wander": 0.02},
			{"points": [Vector2(-0.4, 0.43), Vector2(0.22, 0.48), Vector2(0.49, 0.77), Vector2(0.48, 1.4), Vector2(-0.4, 1.4)], "color": MINT, "wander": 0.02},
			{"points": [Vector2(0.59, 0.64), Vector2(1.4, 0.42), Vector2(1.4, 1.4), Vector2(0.47, 1.4)], "color": PLUM, "wander": 0.02},
			# The top's back half, so the top reads as patchwork (clay, cream, plum) from the chapters' high cameras.
			{"points": [Vector2(-0.4, -1.4), Vector2(1.4, -1.4), Vector2(1.4, -0.45), Vector2(0.42, -0.4), Vector2(-0.4, -0.33)], "color": PLUM, "wander": 0.02},
		],
	},
	"body": {
		"base": CLAY,
		"fields": [
			{"points": [Vector2(-0.4, -0.4), Vector2(0.5, -0.4), Vector2(0.53, 1.4), Vector2(-0.4, 1.4)], "color": MINT, "wander": 0.02},
			{"points": [Vector2(0.5, -0.4), Vector2(1.4, -0.4), Vector2(1.4, 1.4), Vector2(0.53, 1.4)], "color": PLUM, "wander": 0.02},
			{"points": [Vector2(0.32, -0.4), Vector2(0.7, -0.4), Vector2(0.62, 0.3), Vector2(0.4, 0.34)], "color": CREAM, "wander": 0.015},
		],
	},
	"feet": [MINT, PLUM],
	"friend": {
		"dbab91": "a9d2c2",
		"f0cfa0": "7fb8a6",
		"9a7478": "6f9a94",
	},
}

static func wear(look: RefCounted) -> void:
	SkinPattern.wear(look, RECIPE)
