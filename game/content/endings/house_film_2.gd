extends RefCounted
## Staging for a talk in the house.
const DATA := {
	"film": true,
	"cast": {"fallback": "p0"},
	"steps": [
		{"do": "camera", "frame": ["carrier", "other"], "margin": 0.7, "time": 1.2},
		{"do": "wait", "time": 1.4},
		{"do": "face", "who": "carrier", "toward": [0, 0, 40]},
		{"do": "face", "who": "other", "toward": [0, 0, 40]},
		{"do": "wait", "time": 2.4},
	],
}
