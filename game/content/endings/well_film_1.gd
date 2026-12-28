extends RefCounted
## A close view by the bed.
const DATA := {
	"film": true,
	"origin": "veg_bed",
	"cast": {"fallback": "p0"},
	"steps": [
		{"do": "camera", "at": [0.4, 0.25, -0.1], "size": 1.7, "time": 1.1},
		{"do": "wait", "time": 2.6},
	],
}
