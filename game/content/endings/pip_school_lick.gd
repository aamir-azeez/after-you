extends RefCounted
## The picture in the middle of Pip School's closing talk (services/ending_scene.gd, a film): Elder Cane is telling orange a long
## story, so blue slips off, goes up the bell rope to the ledge, and gives the school bell one lick. Then it is somewhere else
## entirely. He asks about it as soon as the talk goes on.
const DATA := {
	"film": true,
	"cast": {"holds": "", "fallback": "p0"},
	"origin": "school",
	"props": {
		"bell": {"shape": "placed", "node": "SchoolBell"},
		"rope_l": {"shape": "placed", "node": "SchoolRopeL"},
		"elder": {"shape": "placed", "talker": "elder", "stays": true},
	},
	"steps": [
		# He is well into it, and orange is listening.
		{"do": "camera", "at": [-0.2, 1.1, 3.2], "size": 8.4, "time": 0.9},
		{"do": "prop", "id": "elder", "act": "talk", "for": 11.0},
		{"do": "face", "who": "carrier", "toward": [-1.9, 0.3, 5.6]},
		{"do": "wait", "time": 0.5},
		{"do": "walk", "who": "other", "to": [-0.42, 0.085, 1.16], "via": [[0.1, -0.14, 2.5]], "speed": 3.0},
		{"do": "face", "who": "other", "toward": [-0.33, 0.4, 0.4]},
		{"do": "camera", "at": [-0.3, 2.0, 0.4], "size": 3.8, "tilt": 30, "time": 1.2},
		{"do": "sound", "cue": "rope_creak"},
		{"do": "prop", "id": "rope_l", "sway": {"amp": 3, "rate": 2.2, "for": 1.6, "peak": 0.3}},
		{"do": "pose", "who": "other", "wobble": {"amp": 0.09, "rate": 2.6, "for": 1.1}},
		{"do": "move", "who": "other", "to": [-0.3, 2.22, 0.98], "time": 1.2, "ease": "inout", "carried": true},
		{"do": "wait", "time": 1.2},
		{"do": "move", "who": "other", "to": [-0.75, 2.21, 0.12], "time": 0.36, "arc": 0.24, "ease": "linear", "carried": true},
		{"do": "camera", "at": [-0.35, 2.75, 0.2], "orbit": 34, "tilt": 38, "size": 1.8, "time": 0.8},
		{"do": "wait", "time": 0.36},
		# One lick.
		{"do": "face", "who": "other", "toward": [0.0, 2.21, 0.2]},
		{"do": "pose", "who": "other", "face": "curious", "for": 0.9},
		{"do": "wait", "time": 0.75},
		{"do": "lick", "who": "other", "for": 1.4},
		{"do": "wait", "time": 0.44},
		{"do": "sound", "cue": "lick"},
		{"do": "wait", "time": 0.2},
		{"do": "sound", "cue": "bell_ting"},
		{"do": "prop", "id": "bell", "sway": {"amp": 7, "rate": 1.7, "for": 1.8, "peak": 0.08}},
		{"do": "wait", "time": 0.8},
		# Nobody did anything.
		{"do": "face", "who": "other", "toward": [-1.6, 2.21, 3.0]},
		{"do": "wait", "time": 1.2},
		{"do": "camera", "home": true, "time": 1.3},
		{"do": "move", "who": "other", "to": [-0.95, -0.14, 2.3], "time": 0.7, "arc": 0.5, "ease": "in", "carried": true},
		{"do": "wait", "time": 0.7},
		{"do": "walk", "who": "other", "to": "home", "speed": 3.0},
		{"do": "face", "who": "other", "toward": [-1.9, 0.3, 5.6]},
		{"do": "face", "who": "carrier", "toward": [-1.9, 0.3, 5.6]},
		{"do": "wait", "time": 0.2},
	],
}
