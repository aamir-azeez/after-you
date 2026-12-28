extends RefCounted
## A small prop move on the table.
const DATA := {
	"film": true,
	"origin": "house_table",
	"cast": {"fallback": "p0"},
	"props": {"cup": {"shape": "placed", "node": "StoryCup", "stays": "talk"}},
	"steps": [
		{"do": "camera", "at": [0, 0.52, 0], "size": 1.0, "time": 0.9},
		{"do": "wait", "time": 0.9},
		{"do": "prop", "id": "cup", "to": [0, 0.2, 0], "tilt": [-38, 0], "time": 0.6, "ease": "back"},
		{"do": "wait", "time": 1.2},
	],
}
