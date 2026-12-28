extends RefCounted
## A close view by the bed.
const DATA := {
	"film": true,
	"origin": "veg_bed",
	"cast": {"fallback": "p0"},
	"steps": [
		{"do": "camera", "at": [0.9, 0.3, 0.35], "size": 2.2, "time": 1.1},
		{"do": "wait", "time": 2.6},
	],
}
