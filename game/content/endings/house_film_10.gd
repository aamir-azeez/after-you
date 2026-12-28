extends RefCounted
## A small prop move in the house.
const DATA := {
	"film": true,
	"origin": "house_table",
	"cast": {"fallback": "p0"},
	"props": {"cup": {"shape": "placed", "node": "StoryCup", "stays": "talk"}},
	"steps": [
		{"do": "camera", "at": [0, 0.5, 0], "size": 1.4, "time": 0.7},
		{"do": "wait", "time": 0.7},
		{"do": "prop", "id": "cup", "to": [0, -0.2, 0], "time": 0.6, "ease": "in"},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 1.0},
	],
}
