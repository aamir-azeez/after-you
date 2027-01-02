extends RefCounted
## A short film of Level Next (services/ending_scene.gd): the level's opening, with its talk. Points are metres from the level's zero.
const CART := "res://assets/models/deck_cart.glb"
const NIGHT := "0c1636"
const DAWN := "f2a65a"
const DECK := [4.6, 2.4, 0.0]
const TOP := [4.63, 3.74, 0.01]
const OVER := [4.3, 5.1, 0.2]
const DOWN := [5.5, -0.42, 2.3]
const PERCH := [4.24, 2.3, -0.34]
const NEAR := [4.4, 0.0, -3.0]
const FAR := [3.7, 0.0, -4.0]
const BEHIND := {"do": "camera", "at": [2.4, 1.0, -6.3], "size": 8.7, "orbit": -98, "tilt": 28, "time": 0.0}
const TAIL := [0.5, 0.0, 0.0]
const FRONT := {"do": "camera", "at": [2.9, 1.35, -0.4], "size": 6.7, "orbit": 50, "tilt": 32, "time": 0.0}

const DATA := {
	"film": true,
	"origin": "level",
	"cast": {"fallback": "p0"},
	"hides": ["CartSleeper"],
	"props": {
		"cover": {"shape": "model", "model": CART, "part": "cover", "colors": {"canvas": "cfc6ae"}, "at": DECK},
		"gull": {"shape": "kit", "spec": {"kind": "gull", "size": 2.7, "does": "sleep"}, "at": TOP, "rot": [0, 150, 0]},
		"hatch": {"shape": "placed", "node": "CartHatch"},
	},
	"touches": [["gull", "cover"], ["cover", "CartDeck/deck"], ["gull", "CartDeck/deck"]],
	"steps": [
		{"do": "tint", "color": "000000", "alpha": 1.0, "time": 0.0},
		{"do": "move", "who": "carrier", "to": NEAR, "time": 0.0, "carried": true},
		{"do": "move", "who": "other", "to": FAR, "time": 0.0, "carried": true},
		{"do": "face", "who": "carrier", "toward": DECK},
		{"do": "face", "who": "other", "toward": DECK},
		BEHIND,
		{"do": "wait", "time": 0.2},
		{"do": "tint", "color": NIGHT, "alpha": 0.28, "time": 1.2},
		{"do": "wait", "time": 2.0},
		{"do": "face", "who": "carrier", "toward": TAIL},
		{"do": "face", "who": "other", "toward": TAIL},
		{"do": "pose", "who": "other", "face": "surprised", "hop": 0.12, "for": 0.8},
		{"do": "wait", "time": 0.9},
		{"do": "talk", "id": "open", "keeps": true},
		{"do": "camera", "at": [3.4, 2.1, 0.2], "size": 6.3, "time": 0.5},
		{"do": "wait", "time": 0.5},
		{"do": "sound", "cue": "cart_far"},
		{"do": "shake", "amount": 0.5, "for": 1.5, "hold": 0.5},
		{"do": "wait", "time": 0.35},
		{"do": "pose", "who": "carrier", "face": "surprised", "wobble": {"amp": 0.08, "rate": 9.0, "for": 1.2}, "for": 1.6},
		{"do": "pose", "who": "other", "face": "surprised", "wobble": {"amp": 0.08, "rate": 9.0, "for": 1.2}, "for": 1.6},
		{"do": "prop", "id": "gull", "act": "panic"},
		{"do": "prop", "id": "gull", "to": OVER, "time": 0.35, "ease": "out"},
		{"do": "prop", "id": "cover", "to": [4.5, 2.95, 0.05], "tilt": [0, 8], "time": 0.35, "ease": "out"},
		{"do": "wait", "time": 0.5},
		FRONT,
		{"do": "prop", "id": "cover", "to": [4.5, 3.1, 1.5], "tilt": [62, 6], "time": 0.4, "ease": "in"},
		{"do": "wait", "time": 0.4},
		{"do": "prop", "id": "gull", "to": DOWN, "time": 0.8, "arc": 0.5, "ease": "in"},
		{"do": "prop", "id": "cover", "to": [4.2, -0.12, 2.7], "tilt": [94, 14], "time": 0.55, "ease": "in"},
		{"do": "wait", "time": 0.8},
		{"do": "sound", "cue": "ending_set"},
		{"do": "prop", "id": "gull", "act": ""},
		{"do": "wait", "time": 1.9},
		{"do": "talk_on", "keeps": true},
		{"do": "camera", "at": [0.5, 0.35, -0.3], "size": 2.6, "orbit": -50, "tilt": 44, "time": 0.0},
		{"do": "wait", "time": 1.3},
		{"do": "sound", "cue": "ending_hatch"},
		{"do": "prop", "id": "hatch", "tilt": [0, -78], "time": 0.55, "ease": "bounce"},
		{"do": "wait", "time": 2.2},
		{"do": "camera", "at": [1.7, 0.8, -4.6], "size": 6.2, "tilt": 34, "time": 0.7},
		{"do": "wait", "time": 0.8},
		{"do": "talk_on", "keeps": true},
		{"do": "camera", "at": [2.6, 1.6, -0.9], "size": 6.8, "time": 0.8},
		{"do": "prop", "id": "hatch", "tilt": [0, 0], "time": 0.5, "ease": "in"},
		{"do": "tint", "color": DAWN, "alpha": 0.16, "time": 1.6},
		{"do": "prop", "id": "gull", "act": "fly", "to": [3.2, 3.9, 0.6], "time": 0.9, "ease": "out"},
		{"do": "walk", "who": "carrier", "to": "home", "together": true},
		{"do": "walk", "who": "other", "to": "home", "together": true},
		{"do": "wait", "time": 0.9},
		{"do": "prop", "id": "gull", "to": PERCH, "time": 0.8, "ease": "inout"},
		{"do": "wait", "time": 0.8},
		{"do": "prop", "id": "gull", "act": "sleep"},
		{"do": "camera", "home": true, "time": 1.6},
		{"do": "tint", "color": DAWN, "alpha": 0.0, "time": 1.6},
		{"do": "wait", "time": 2.0},
	],
}
