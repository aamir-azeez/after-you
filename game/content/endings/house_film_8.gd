extends RefCounted
## A small prop move on the table.
const DATA := {
	"film": true,
	"origin": "house_model",
	"cast": {"fallback": "p0"},
	"props": {"ball": {"shape": "placed", "node": "ModelBall", "stays": "talk"}},
	"steps": [
		{"do": "camera", "at": [-0.1, 0.5, 0.15], "size": 0.75, "time": 0.9},
		{"do": "wait", "time": 1.0},
		{"do": "prop", "id": "ball", "to": [-0.19, -0.03, -0.11], "time": 1.1, "ease": "out"},
		{"do": "wait", "time": 1.7},
	],
}
