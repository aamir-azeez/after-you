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
	# They sit in the boat and lean on it; the elder comes down the steps in the bank.
	"touches": [["crab", "boat"], ["keeper", "boat"], ["otter", "boat"], ["elder", "story_bit"], ["elder", "bank"]],
	"steps": [
		{"do": "camera", "at": [23.5, 0.35, 0.9], "size": 3.6, "time": 0.9},
		{"do": "wait", "time": 0.5},
		{"do": "actor", "id": "elder", "path": [[24.9, 0.18, 1.96], [24.62, 0.05, 1.96], [24.33, -0.08, 1.96], [23.9, SAND, 1.9], [22.8, SAND, 1.4], [22.52, SAND, 0.3]], "speed": 1.0, "steps": "sand", "toward": [23.52, SAND, 0.4]},
		{"do": "sound", "cue": "cane_tap"},
		{"do": "actor", "id": "elder", "clip": "thinking", "for": 1.8, "together": true},
		{"do": "wait", "time": 1.8},
	],
}
