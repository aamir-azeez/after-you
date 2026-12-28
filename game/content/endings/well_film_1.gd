extends RefCounted
## A close view by the bed.
const DATA := {
	"film": true,
	"origin": "veg_bed",
	"cast": {"fallback": "p0"},
	"steps": [
		{"do": "camera", "at": [0.45, 0.35, 0.0], "size": 2.4, "tilt": 32, "time": 1.1},
		{"do": "wait", "time": 2.6},
	],
}
