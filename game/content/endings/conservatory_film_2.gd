extends RefCounted
## A small prop move by the ferns (services/ending_scene.gd).
const DATA := {
	"film": true,
	"origin": "marked_fern",
	"cast": {"fallback": "p0"},
	"props": {"fern": {"shape": "placed", "node": "MarkedFern"}, "leaf": {"shape": "kit", "spec": {"kind": "story_bit", "model": "story_bits", "part": "fern_leaf", "size": 1.4}, "at": [0.16, 0.5, 0.14], "shown": false, "stays": true}},
	"steps": [
		{"do": "camera", "at": [0.1, 0.3, 0.2], "size": 1.7, "time": 0.9},
		{"do": "wait", "time": 1.0},
		{"do": "prop", "id": "fern", "shiver": {"amp": 0.08, "rate": 9, "for": 1.4}},
		{"do": "wait", "time": 1.0},
		{"do": "prop", "id": "leaf", "show": true},
		{"do": "prop", "id": "leaf", "to": [0.42, 0.01, 0.34], "time": 1.1, "arc": 0.08, "ease": "in"},
		{"do": "wait", "time": 1.9},
	],
}
