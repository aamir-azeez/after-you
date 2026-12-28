extends RefCounted
## A short film of Sleeping Lighthouse (services/ending_scene.gd). Points are metres from the keep's foot (the dressing's "lighthouse_foot" anchor).
## On the roof, its legs down to the slope.
const PERCH := [-0.1, 3.85, 0.38]
const EDGE := [0.75, 3.6, 0.85]
const WATER := [2.35, -0.2, 1.1]

const DATA := {
	"film": true,
	"origin": "lighthouse_foot",
	"cast": {"fallback": "p0"},
	"props": {
		"gull": {"shape": "kit", "spec": {"kind": "gull", "size": 1.6}, "at": PERCH, "rot": [0, -30, 0]},
	},
	"touches": [["elder", "story_bit"], ["gull", "lighthouse"]],
	"steps": [
		{"do": "camera", "at": [0.6, 1.9, 0.6], "size": 6.0, "time": 0.0},
		{"do": "wait", "time": 1.4},
		{"do": "sound", "cue": "foghorn_burp"},
		{"do": "shake", "amount": 0.5, "for": 1.0, "hold": 0.5},
		{"do": "prop", "id": "gull", "shiver": {"amp": 0.05, "rate": 18.0, "for": 1.0}},
		{"do": "wait", "time": 0.9},
		{"do": "sound", "cue": "gull_fall"},
		{"do": "prop", "id": "gull", "to": EDGE, "time": 0.3, "arc": 0.25},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "gull", "to": WATER, "time": 0.8, "ease": "in", "spin": 620},
		{"do": "wait", "time": 0.8},
		{"do": "splash", "at": [2.35, -0.2, 1.1], "size": 0.5},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 0.7},
		{"do": "prop", "id": "gull", "spin": 0},
		{"do": "prop", "id": "gull", "to": [1.6, 4.3, 0.9], "time": 0.9, "ease": "out", "arc": 0.3},
		{"do": "wait", "time": 0.9},
		{"do": "prop", "id": "gull", "to": PERCH, "time": 0.7, "arc": 0.15},
		{"do": "wait", "time": 1.2},
	],
}
