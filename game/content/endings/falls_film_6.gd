extends RefCounted
## A short film of The Falls (services/ending_scene.gd): the water past the last island. Points are
## metres from the pool (the dressing's "falls_pool" anchor).
const DATA := {
	"film": true,
	"origin": "falls_pool",
	"cast": {"fallback": "p0"},
	"props": {
		"crab": {"shape": "actor", "character": "crab", "at": [-4.0, 0.0, -0.1], "rot": [0, 25, 0], "floats": "flat", "stays": true, "does": "float"},
	},
	"steps": [
		{"do": "actor", "id": "crab", "parts": {"MarkWet": true, "MarkOld": false}, "together": true},
		{"do": "prop", "id": "crab", "to": [-7.1, 0.0, 2.85], "time": 6.0, "ease": "out", "turn": 40},
		{"do": "camera", "at": [-6.4, 0.25, 2.45], "size": 2.3, "time": 1.3},
		{"do": "wait", "time": 1.6},
		{"do": "sound", "cue": "snooze"},
		{"do": "wait", "time": 2.4},
		{"do": "sound", "cue": "snooze"},
		{"do": "wait", "time": 2.2},
	],
}
