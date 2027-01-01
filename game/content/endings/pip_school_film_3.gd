extends RefCounted
## A short film of Pip School (services/ending_scene.gd), from where pip_school_film_2.gd leaves off.
## Points are metres from the schoolhouse.
const Given = preload("res://content/endings/pip_school_film_2.gd")
const PipWhistle = Given.PipWhistle
## Under the eyes, and how it is turned on a pip from the way that faces ("on" counts from its back).
const MOUTH := [0.02, 0.41, 0.29]
const AHEAD := [Given.TURNED[0], Given.TURNED[1] - 180.0, Given.TURNED[2]]
## Where the blown one comes from and goes back to: under the mouth. It points ahead, so from as far out as one floats
## (Given.BEFORE) it would reach into Elder.
const UNDER := [MOUTH[0], 0.3, MOUTH[2]]
## The nearer place, where its face shows.
const CLOSE := [1.02, -0.14, 5.72]
const DATA := {
	"film": true,
	"cast": {"holds": "", "fallback": "p0"},
	"origin": "school",
	"props": {
		"elder": {"shape": "placed", "talker": "elder", "stays": true},
		"whistle_1": {"shape": "model", "model": PipWhistle.MODEL, "part": "whistle", "colors": PipWhistle.COLORS, "scale": Given.HANG, "rot": Given.HUNG, "stays": "carrier", "on": Given.BEFORE, "hung": Given.HUNG_TOWARD},
		"blown": {"shape": "model", "model": PipWhistle.MODEL, "part": "whistle", "colors": PipWhistle.COLORS, "scale": Given.SIZE, "rot": AHEAD, "at": CLOSE, "shown": false},
	},
	"steps": [
		{"do": "move", "who": "carrier", "to": Given.LEFT, "time": 0.0, "carried": true},
		{"do": "move", "who": "other", "to": Given.RIGHT, "time": 0.0, "carried": true},
		{"do": "face", "who": "carrier", "toward": [0.1, 0.0, 6.25]},
		{"do": "face", "who": "other", "toward": [0.1, 0.0, 6.25]},
		{"do": "camera", "at": [0.78, 0.42, 6.1], "size": 2.3, "time": 0.0},
		{"do": "wait", "time": 0.45},
		{"do": "walk", "who": "carrier", "to": CLOSE, "hop": 0.1, "stride": 0.25, "speed": 1.2},
		{"do": "face", "who": "carrier", "toward": [0.1, 0.0, 6.25]},
		{"do": "wait", "time": 0.2},
		{"do": "prop", "id": "blown", "follow": "carrier", "hold": UNDER, "time": 0.0},
		{"do": "prop", "id": "whistle_1", "show": false},
		{"do": "prop", "id": "blown", "show": true},
		{"do": "prop", "id": "blown", "follow": "carrier", "hold": MOUTH, "time": 0.2},
		{"do": "wait", "time": 0.2},
		# In.
		{"do": "pose", "who": "carrier", "face": "squeeze", "for": 0.7},
		{"do": "prop", "id": "blown", "scale": 1.45, "time": 0.6, "ease": "out"},
		{"do": "wait", "time": 0.7},
		# And out.
		{"do": "sound", "cue": "whistle_toot"},
		{"do": "shake", "amount": 0.4, "for": 0.4},
		{"do": "prop", "id": "blown", "scale": 2.1, "time": 0.12, "ease": "out"},
		{"do": "pose", "who": "carrier", "face": "happy", "hop": 0.25, "for": 2.0},
		{"do": "pose", "who": "other", "face": "surprised", "hop": 0.2, "for": 1.8},
		{"do": "actor", "id": "elder", "clip": "startle", "for": 2.0, "together": true},
		{"do": "wait", "time": 0.12},
		{"do": "prop", "id": "blown", "scale": Given.SIZE, "time": 0.4, "ease": "back"},
		{"do": "wait", "time": 1.2},
		{"do": "prop", "id": "blown", "follow": "carrier", "hold": UNDER, "time": 0.3},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "blown", "show": false},
		{"do": "prop", "id": "whistle_1", "show": true},
		{"do": "wait", "time": 0.2},
		# Back to where they were, on their own feet.
		{"do": "walk", "who": "other", "to": "home", "speed": 1.8, "together": true},
		{"do": "walk", "who": "carrier", "to": "home", "speed": 1.8},
		{"do": "wait", "time": 0.35},
	],
}
