extends RefCounted
## A short film of Pip School (services/ending_scene.gd): two small props.
## Points are metres from the schoolhouse.
const PipWhistle = preload("res://presentation/whistle/whistle_call.gd")
const SIZE := PipWhistle.WHISTLE_SIZE
## Where they float beside a pip, and how they are turned there.
const BESIDE := [0.3, 0.26, 0.33]
const TURNED := [0, 144.5, -11.5]
const LEFT := [1.0, -0.14, 5.5]
const RIGHT := [1.85, -0.14, 5.5]
## The same places on the ground's own points.
const BY_LEFT := [0.95, 0.12, 5.94]
const BY_RIGHT := [1.67, 0.12, 5.91]
const DATA := {
	"film": true,
	"touches": [["elder", "one"], ["elder", "two"]],
	"cast": {"holds": "", "fallback": "p0"},
	"origin": "school",
	"props": {
		"elder": {"shape": "placed", "talker": "elder", "stays": true},
		"one": {"shape": "model", "model": PipWhistle.MODEL, "part": "whistle", "colors": PipWhistle.COLORS, "shown": false, "scale": 0.2, "rot": [0, 30, -20], "at": BY_LEFT,
			"hand": {"part": "ArmL", "at": [-0.5, -0.2, 0.36]}},
		"two": {"shape": "model", "model": PipWhistle.MODEL, "part": "whistle", "colors": PipWhistle.COLORS, "shown": false, "scale": 0.2, "rot": [0, -20, 10], "at": BY_RIGHT,
			"hand": {"part": "ArmL", "at": [-0.45, 0.1, 0.3]}},
		"whistle_1": {"shape": "model", "model": PipWhistle.MODEL, "part": "whistle", "colors": PipWhistle.COLORS, "shown": false, "scale": SIZE, "rot": TURNED, "stays": "carrier", "on": BESIDE},
		"whistle_2": {"shape": "model", "model": PipWhistle.MODEL, "part": "whistle", "colors": PipWhistle.COLORS, "shown": false, "scale": SIZE, "rot": TURNED, "stays": "other", "on": BESIDE},
	},
	"steps": [
		{"do": "move", "who": "carrier", "to": LEFT, "time": 0.0, "carried": true},
		{"do": "move", "who": "other", "to": RIGHT, "time": 0.0, "carried": true},
		{"do": "face", "who": "carrier", "toward": [0.1, 0.0, 6.25]},
		{"do": "face", "who": "other", "toward": [0.1, 0.0, 6.25]},
		{"do": "camera", "at": [0.75, 0.42, 5.9], "size": 2.5, "time": 0.0},
		{"do": "prop", "id": "one", "follow": "elder", "hold": [-0.4, 0.5, 0.4], "time": 0.0},
		{"do": "prop", "id": "two", "follow": "elder", "hold": [-0.4, 0.5, 0.4], "time": 0.0},
		{"do": "wait", "time": 0.5},
		# In view.
		{"do": "actor", "id": "elder", "clip": "raise", "for": 1.75, "together": true},
		{"do": "wait", "time": 0.5},
		{"do": "sound", "cue": "ending_lift"},
		{"do": "prop", "id": "one", "show": true, "scale": SIZE, "time": 0.25, "ease": "back"},
		{"do": "wait", "time": 0.12},
		{"do": "prop", "id": "two", "show": true, "scale": SIZE, "time": 0.25, "ease": "back"},
		{"do": "pose", "who": "carrier", "face": "curious", "for": 0.9},
		{"do": "pose", "who": "other", "face": "curious", "for": 0.9},
		{"do": "wait", "time": 0.85},
		# One each.
		{"do": "sound", "cue": "ending_lift", "variant": 1},
		{"do": "prop", "id": "one", "follow": "", "to": BY_LEFT, "time": 0.5, "arc": 0.35},
		{"do": "wait", "time": 0.25},
		{"do": "prop", "id": "two", "follow": "", "to": BY_RIGHT, "time": 0.6, "arc": 0.45},
		{"do": "wait", "time": 0.25},
		{"do": "sound", "cue": "ending_set"},
		{"do": "prop", "id": "one", "show": false},
		{"do": "prop", "id": "whistle_1", "show": true},
		{"do": "pose", "who": "carrier", "face": "happy", "hop": 0.3, "for": 1.6},
		{"do": "wait", "time": 0.35},
		{"do": "sound", "cue": "ending_set", "variant": 1},
		{"do": "prop", "id": "two", "show": false},
		{"do": "prop", "id": "whistle_2", "show": true},
		{"do": "pose", "who": "other", "face": "happy", "hop": 0.3, "for": 1.4},
		{"do": "wait", "time": 1.3},
		{"do": "move", "who": "carrier", "to": "home", "time": 0.0, "carried": true},
		{"do": "move", "who": "other", "to": "home", "time": 0.0, "carried": true},
	],
}
