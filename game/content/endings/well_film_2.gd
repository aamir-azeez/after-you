extends RefCounted
## A short film by the bed.
const DATA := {
	"film": true,
	"origin": "veg_bed",
	"cast": {"fallback": "p0"},
	"props": {"crab": {"shape": "placed", "talker": "crab", "stays": true}},
	"steps": [
		{"do": "camera", "at": [1.2, 0.3, 0.55], "size": 2.3, "time": 0.9},
		{"do": "wait", "time": 0.8},
		{"do": "actor", "id": "crab", "to": [0.35, 0.045, 0.88], "speed": 0.9, "steps": "grass"},
		{"do": "actor", "id": "crab", "toward": [0.8, 0, 6], "clip": "idle", "for": 0.4},
		{"do": "wait", "time": 0.7},
	],
}
