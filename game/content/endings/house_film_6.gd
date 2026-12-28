extends RefCounted
## A small prop move in the house.
const DATA := {
	"film": true,
	"origin": "house_hill",
	"cast": {"fallback": "friend"},
	"props": {"picture": {"shape": "placed", "node": "HillPicture", "stays": "talk"}},
	"steps": [
		{"do": "camera", "at": [0.4, -0.2, 1.0], "size": 3.2, "time": 0.9},
		{"do": "wait", "time": 0.9},
		{"do": "prop", "id": "picture", "follow": "carrier", "hold": [0, 0.62, 0.3], "time": 1.3, "arc": 0.25},
		{"do": "wait", "time": 1.9},
	],
}
