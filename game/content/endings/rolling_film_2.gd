extends RefCounted
## A small prop move at the cottage. Points are metres from it.
const DATA := {
	"film": true,
	"origin": "rolling_door",
	"cast": {"fallback": "p0"},
	"props": {
		"door": {"shape": "placed", "node": "CottageDoor", "stays": true},
		"ball": {"shape": "placed", "ball": "round-ball", "stays": true},
	},
	"steps": [
		{"do": "camera", "at": [-0.3, 0.3, 1.5], "size": 3.6, "time": 1.2},
		{"do": "wait", "time": 1.3},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "sound", "cue": "rope_creak"},
		{"do": "prop", "id": "door", "turn": -112, "time": 0.9},
		{"do": "wait", "time": 1.2},
		{"do": "prop", "id": "ball", "to": [-0.08, 0, -1.5], "time": 1.1, "ease": "in"},
		{"do": "wait", "time": 1.1},
		{"do": "prop", "id": "ball", "to": [-0.08, 0.14, -2.72], "time": 0.9, "ease": "linear"},
		{"do": "wait", "time": 0.7},
		{"do": "prop", "id": "ball", "scale": 0.01, "time": 0.35},
		{"do": "sound", "cue": "bowl_plop"},
		{"do": "wait", "time": 1.3},
	],
}
