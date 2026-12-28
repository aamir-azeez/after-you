extends RefCounted
## A short film by the bed.
const DATA := {
	"film": true,
	"origin": "veg_bed",
	"cast": {"fallback": "p0"},
	"props": {"crab": {"shape": "placed", "talker": "crab", "stays": true}},
	"steps": [
		{"do": "camera", "at": [0.85, 0.35, 0.0], "size": 2.5, "tilt": 32, "time": 0.9},
		{"do": "wait", "time": 0.8},
		{"do": "actor", "id": "crab", "path": [[1.05, 0.045, -0.75], [1.65, 0.045, 0.15]], "gait": "run", "speed": 1.0, "steps": "grass"},
		{"do": "actor", "id": "crab", "toward": [1.9, 0, 6], "clip": "idle", "for": 0.4},
		{"do": "wait", "time": 0.7},
	],
}
