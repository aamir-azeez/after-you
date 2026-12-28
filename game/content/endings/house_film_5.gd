extends RefCounted
## A small prop move on the wall.
const DATA := {
	"film": true,
	"origin": "house_hill",
	"cast": {"fallback": "p0"},
	"props": {"picture": {"shape": "placed", "node": "HillPicture", "stays": "talk"}},
	"steps": [
		{"do": "camera", "at": [0, 0, 0.3], "size": 1.5, "time": 0.9},
		{"do": "wait", "time": 0.9},
		{"do": "prop", "id": "picture", "tilt": [0, 180], "time": 0.9, "ease": "back"},
		{"do": "wait", "time": 1.3},
	],
}
