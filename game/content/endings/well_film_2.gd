extends RefCounted
## A short film by the bed.
const DATA := {
	"film": true,
	"origin": "veg_bed",
	"cast": {"fallback": "p0"},
	"props": {"crab": {"shape": "placed", "talker": "crab", "stays": true}},
	"steps": [
		{"do": "camera", "at": [0.45, 0.25, -0.1], "size": 2.0, "time": 0.9},
		{"do": "wait", "time": 0.9},
		{"do": "actor", "id": "crab", "path": [[0.45, 0.04, -0.4], [1.34, 0.0, -0.06]], "speed": 0.8},
		{"do": "actor", "id": "crab", "toward": [0.2, 0, 4], "clip": "idle", "for": 0.4},
		{"do": "wait", "time": 0.7},
	],
}
