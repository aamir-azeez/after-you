extends RefCounted
## A short film of The Falls (services/ending_scene.gd): the water past the last island. Points are
## metres from the pool (the dressing's "falls_pool" anchor).
const DATA := {
	"film": true,
	"origin": "falls_pool",
	"cast": {"fallback": "p0"},
	"props": {
		"crab": {"shape": "actor", "character": "crab", "at": [-4.5, 0.065, 1.6], "rot": [0, 25, 0], "floats": "flat", "afloat": true, "hull": ["Shell", "Head", ["ClawL", "ThumbL"], ["ClawR", "ThumbR"]], "stays": true, "does": "float"},
	},
	"steps": [
		{"do": "actor", "id": "crab", "parts": {"MarkWet": true, "MarkOld": false}, "together": true},
		{"do": "prop", "id": "crab", "to": [-5.2, 0.065, 2.6], "time": 6.0, "ease": "out", "turn": 40},
		{"do": "camera", "at": [-4.8, 0.25, 2.2], "size": 2.3, "time": 1.3},
		{"do": "wait", "time": 1.6},
		{"do": "sound", "cue": "snooze"},
		{"do": "wait", "time": 2.4},
		{"do": "sound", "cue": "snooze"},
		{"do": "wait", "time": 2.2},
	],
}
