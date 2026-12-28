extends RefCounted
## A short film of The Falls (services/ending_scene.gd): the view goes over the pool to the far platform.
## Points are metres from the pool (the dressing's "falls_pool" anchor).
const DATA := {
	"film": true,
	"origin": "falls_pool",
	"cast": {"fallback": "p0"},
	"props": {
		"keeper": {"shape": "placed", "talker": "keeper"},
		# On the paper in front of him.
		"ring": {"shape": "kit", "spec": {"kind": "ink_circle", "radius": 5.5, "variant": 2}, "at": [2.129, 0.345, 4.565], "shown": false, "stays": true},
	},
	"steps": [
		{"do": "camera", "at": [-2.9, 0.5, 4.5], "size": 5.8, "time": 1.7},
		{"do": "wait", "time": 1.9},
		{"do": "camera", "at": [2.15, 0.7, 4.45], "size": 1.45, "time": 1.3},
		{"do": "wait", "time": 1.2},
		{"do": "prop", "id": "keeper", "act": "ink", "for": 2.0},
		{"do": "wait", "time": 0.64},
		{"do": "sound", "cue": "keeper_dip"},
		{"do": "wait", "time": 0.63},
		{"do": "sound", "cue": "keeper_dip"},
		{"do": "wait", "time": 0.73},
		{"do": "prop", "id": "keeper", "act": "stamp_thump", "for": 2.1},
		{"do": "wait", "time": 0.76},
		{"do": "prop", "id": "ring", "show": true},
		{"do": "sound", "cue": "keeper_thump"},
		{"do": "shake", "amount": 0.3, "for": 0.3},
		{"do": "wait", "time": 1.3},
	],
}
