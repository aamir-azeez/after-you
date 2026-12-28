extends RefCounted
## A second look at the same spot.
const DATA := {
	"film": true,
	"origin": "rolling_post",
	"cast": {"fallback": "friend"},
	"perch": {"carrier": ""},
	"steps": [
		{"do": "camera", "at": [-0.85, 0.34, 0.55], "size": 1.3, "tilt": 26, "time": 0.8},
		{"do": "face", "who": "carrier", "toward": [0, 0, -6]},
		{"do": "wait", "time": 2.6},
	],
}
