extends RefCounted
## A short film of Sleeping Lighthouse (services/ending_scene.gd). Points are metres from the keep's foot (the dressing's "lighthouse_foot" anchor).
## On the roof, its legs down to the slope.
const PERCH := [-0.1, 3.85, 0.38]
const UP := [-0.05, 6.0, 0.5]
const PAST_ROOF := [1.7, 4.5, 1.0]
const WATER := [2.35, -0.47, 1.1]

const DATA := {
	"film": true,
	"origin": "lighthouse_foot",
	"cast": {"fallback": "p0"},
	"props": {
		"gull": {"shape": "kit", "spec": {"kind": "gull", "size": 1.6}, "at": PERCH, "rot": [0, -30, 0], "stays": true},
	},
	"touches": [["elder", "story_bit"], ["gull", "lighthouse"]],
	"steps": [
		{"do": "camera", "at": [0.3, 4.25, 0.5], "size": 4.8, "time": 0.0},
		{"do": "wait", "time": 1.4},
		{"do": "sound", "cue": "foghorn_burp"},
		{"do": "shake", "amount": 0.5, "for": 1.0, "hold": 0.5},
		{"do": "prop", "id": "gull", "act": "panic"},
		{"do": "prop", "id": "gull", "to": UP, "time": 0.4, "ease": "out"},
		{"do": "wait", "time": 0.4},
		{"do": "prop", "id": "gull", "to": [0.2, 5.75, 0.65], "time": 0.3, "ease": "inout"},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "gull", "to": [0.4, 6.05, 0.75], "time": 0.3, "ease": "inout"},
		{"do": "wait", "time": 0.3},
		{"do": "sound", "cue": "gull_fall"},
		{"do": "prop", "id": "gull", "to": PAST_ROOF, "time": 0.4, "ease": "in"},
		{"do": "wait", "time": 0.4},
		{"do": "prop", "id": "gull", "to": WATER, "time": 0.75, "ease": "in"},
		{"do": "camera", "at": [2.15, -0.05, 1.1], "size": 2.4, "tilt": 32, "time": 0.95},
		{"do": "wait", "time": 0.75},
		{"do": "splash", "at": [WATER[0], -0.34, WATER[2]], "size": 0.5},
		{"do": "sound", "cue": "drip"},
		{"do": "prop", "id": "gull", "act": "sulk"},
		{"do": "wait", "time": 2.6},
	],
}
