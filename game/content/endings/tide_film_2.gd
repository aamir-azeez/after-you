extends RefCounted
## A short film of Turn of the Tide (services/ending_scene.gd): the level's opening. The view goes along the harbour and back
## for the opening talk. Points are the level's own, in metres.
## Along the harbour, and enough toward the lens to show their faces.
const FAR := [24.6, 0.0, 16.0]

const DATA := {
	"film": true,
	"origin": "level",
	"cast": {"fallback": "p0"},
	"props": {
		"elder": {"shape": "placed", "talker": "elder"},
	},
	# They sit in the boat and lean on it.
	"touches": [["crab", "boat"], ["keeper", "boat"], ["otter", "boat"]],
	"steps": [
		# Side by side, so neither stands in front of the other all through the talk.
		{"do": "camera", "at": [-3.2, 0.5, 3.5], "size": 3.2, "time": 0.9},
		{"do": "sound", "cue": "rope_creak"},
		{"do": "walk", "who": "carrier", "to": [-3.8, 0.0, 3.35], "together": true},
		{"do": "walk", "who": "other", "to": [-2.7, 0.0, 3.6]},
		{"do": "face", "who": "carrier", "toward": FAR},
		{"do": "face", "who": "other", "toward": FAR},
		{"do": "wait", "time": 0.8},
		{"do": "pose", "who": "carrier", "face": "surprised", "hop": 0.12, "for": 0.6},
		{"do": "pose", "who": "other", "face": "surprised", "hop": 0.12, "for": 0.6},
		{"do": "wait", "time": 0.5},
		{"do": "camera", "at": [22.7, 0.2, 3.5], "size": 5.2, "time": 3.6},
		{"do": "wait", "time": 4.8},
		{"do": "camera", "at": [24.9, 0.5, 1.7], "size": 3.2, "time": 1.3},
		{"do": "prop", "id": "elder", "act": "wave", "for": 2.3},
		{"do": "wait", "time": 2.9},
		{"do": "camera", "at": [-3.2, 0.5, 3.5], "size": 3.2, "time": 0.0},
		{"do": "wait", "time": 0.3},
		{"do": "talk", "id": "open"},
		{"do": "camera", "at": [24.59, 0.52, 2.1], "size": 1.9, "time": 0.0},
		{"do": "actor", "id": "elder", "toward": [15.0, 0.0, 9.0], "clip": "thinking", "for": 2.2, "together": true},
		{"do": "wait", "time": 2.4},
		{"do": "talk_on"},
		{"do": "camera", "at": [-3.2, 0.5, 3.5], "size": 3.2, "time": 0.0},
		{"do": "walk", "who": "carrier", "to": "home", "together": true},
		{"do": "walk", "who": "other", "to": "home", "together": true},
		{"do": "wait", "time": 0.6},
	],
}
