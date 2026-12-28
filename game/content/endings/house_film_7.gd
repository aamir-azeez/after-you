extends RefCounted
## A close view in the house.
const DATA := {
	"film": true,
	"origin": "house_model",
	"cast": {"fallback": "p0"},
	"steps": [
		{"do": "camera", "at": [0, 0.6, 0], "size": 1.5, "time": 1.1},
		{"do": "wait", "time": 2.4},
	],
}
