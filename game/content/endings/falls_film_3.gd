extends RefCounted
## A short film of The Falls (services/ending_scene.gd): the view goes over the pool to the far platform.
## Points are metres from the pool (the dressing's "falls_pool" anchor).
const DATA := {
	"film": true,
	"origin": "falls_pool",
	"cast": {"fallback": "p0"},
	"props": {"keeper": {"shape": "placed", "talker": "keeper"}},
	"steps": [
		{"do": "prop", "id": "keeper", "act": "work", "for": 7.0},
		{"do": "camera", "at": [-2.9, 0.5, 4.5], "size": 5.8, "time": 1.7},
		{"do": "wait", "time": 2.0},
		{"do": "camera", "at": [2.15, 0.62, 4.45], "size": 1.75, "time": 1.3},
		{"do": "wait", "time": 5.0},
	],
}
