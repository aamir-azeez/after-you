extends RefCounted
## A short film of Turn of the Tide (services/ending_scene.gd): a walk between two stages' spots.
## Points are the level's own, in metres.
const SAND := -0.21
const DATA := {
	"film": true,
	"origin": "level",
	"cast": {"fallback": "p0"},
	"props": {
		"elder": {"shape": "placed", "talker": "elder", "stays": true},
	},
	"steps": [
		{"do": "camera", "at": [23.5, 0.35, 0.9], "size": 3.6, "time": 0.9},
		{"do": "wait", "time": 0.5},
		{"do": "actor", "id": "elder", "path": [[24.62, -0.02, 1.9], [24.2, SAND, 1.7], [23.5, SAND, 1.25], [22.62, SAND, 0.3]], "speed": 1.0, "steps": "sand", "toward": [23.52, SAND, 0.4]},
		{"do": "sound", "cue": "cane_tap"},
		{"do": "actor", "id": "elder", "clip": "thinking", "for": 1.8, "together": true},
		{"do": "wait", "time": 1.8},
	],
}
