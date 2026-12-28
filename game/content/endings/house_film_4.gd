extends RefCounted
## A small prop move in the house.
const DATA := {
	"film": true,
	"origin": "house_chair",
	"cast": {"fallback": "p0"},
	"props": {"chair": {"shape": "placed", "node": "StoryChair"}},
	"steps": [
		{"do": "camera", "at": [0, 0.4, 0], "size": 1.8, "time": 0.9},
		{"do": "wait", "time": 0.9},
		{"do": "prop", "id": "chair", "sway": {"amp": 11, "rate": 1.7, "for": 1.6}},
		{"do": "wait", "time": 1.8},
	],
}
