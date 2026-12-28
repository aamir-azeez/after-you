extends RefCounted
## A walk that goes on while lines are said.
const DATA := {
	"film": true,
	"origin": "veg_bed",
	"cast": {"fallback": "p0"},
	"keeps": true,
	"props": {"crab": {"shape": "placed", "talker": "crab", "stays": true}},
	"walks": {"crab": [[4.85, 0.045, -0.1], 0.8]},
	"steps": [
		{"do": "camera", "at": [4.2, 0.3, 0.0], "size": 2.5, "tilt": 30, "time": 0.9},
		{"do": "wait", "time": 0.9},
	],
}
