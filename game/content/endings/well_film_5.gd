extends RefCounted
## A walk that goes on while lines are said.
const DATA := {
	"film": true,
	"origin": "veg_bed",
	"cast": {"fallback": "p0"},
	"keeps": true,
	"props": {"crab": {"shape": "placed", "talker": "crab", "stays": true}},
	# Out to the edge of the soil, then marched to and fro for as long as the lines go on.
	"walks": {"crab": [[4.7, 0.045, -0.1], 0.8, [3.7, 0.045, -0.1]]},
	"steps": [
		{"do": "camera", "at": [4.2, 0.3, 0.0], "size": 2.5, "tilt": 30, "time": 0.9},
		{"do": "wait", "time": 0.9},
	],
}
