extends RefCounted
## A short film of The Falls (services/ending_scene.gd): the far platform across the pool. Points are metres from the pool (the
## dressing's "falls_pool" anchor).
const DATA := {
	"film": true,
	"origin": "falls_pool",
	"cast": {"fallback": "p0"},
	"props": {"keeper": {"shape": "placed", "talker": "keeper"}},
	"steps": [
		{"do": "camera", "at": [2.15, 0.7, 4.45], "size": 1.45, "time": 1.2},
		{"do": "wait", "time": 1.0},
		{"do": "prop", "id": "keeper", "act": "feet_and_sky", "for": 4.2},
		{"do": "wait", "time": 4.2},
		{"do": "prop", "id": "keeper", "act": "stamp_thump", "for": 1.9},
		{"do": "wait", "time": 0.76},
		{"do": "sound", "cue": "keeper_thump"},
		{"do": "shake", "amount": 0.3, "for": 0.3},
		{"do": "wait", "time": 1.1},
	],
}
