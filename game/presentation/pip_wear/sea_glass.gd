extends RefCounted
## Sea glass (body): mint all over with one broad blue current flowing
## round the head through the eyes' height and a pale field up top left. The
## current flows round the head and on round its sides and back, a wave's
## length every 30 s, with the pip's own clock (never a jump: every whole wave
## looks alike); Reduce motion holds it still. Matte, no see-through or shine.
## A recipe for the skin pattern kit (kit/skin_pattern.gd), in the board's
## surface coordinates and palette.
const SkinPattern = preload("res://presentation/kit/skin_pattern.gd")

const MINT := Color("f1c2a0")
const CURRENT := Color("dd9a80")
const PALE := Color("f8e1cf")
const RECIPE := {
	"id": "sea_glass",
	"head": {
		"base": MINT,
		"fields": [{"points": [Vector2(-0.4, 0.0), Vector2(0.3, 0.0), Vector2(0.5, 0.05), Vector2(0.62, 0.12), Vector2(0.48, 0.18), Vector2(0.22, 0.27), Vector2(-0.4, 0.3)], "color": PALE, "wander": 0.03}],
		"bands": [
			{"from": 0.30, "to": 0.65, "kind": "wave", "period": 0.90, "amplitude": 0.08, "color": CURRENT},
			# The current runs on over the crown, for the chapters' high cameras.
			{"from": -0.40, "to": -0.20, "kind": "wave", "period": 0.90, "amplitude": 0.04, "color": CURRENT},
		],
	},
	"body": {
		"base": MINT,
		# The same current on the torso, one wave and phase with the head's, plain at the neck.
		"bands": [{"from": 0.45, "to": 0.85, "kind": "wave", "period": 0.90, "amplitude": 0.08, "color": CURRENT}],
	},
	"feet": [MINT, MINT],
	"flow": 30.0,
	"friend": {
		"f1c2a0": "9fd1c1",
		"dd9a80": "7eb4c5",
		"f8e1cf": "d1e5d8",
	},
}

static func wear(look: RefCounted) -> void:
	SkinPattern.wear(look, RECIPE)
