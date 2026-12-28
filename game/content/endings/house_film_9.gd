extends RefCounted
## A close view in the house.
const DATA := {
	"film": true,
	"origin": "house_model",
	"cast": {"fallback": "p0"},
	"steps": [
		{"do": "camera", "at": [-0.12, 0.56, 0.1], "size": 0.75, "time": 0.9},
		{"do": "wait", "time": 2.2},
	],
}
