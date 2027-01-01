extends RefCounted
## A short film of Pip School (services/ending_scene.gd): two small props.
## Points are metres from the schoolhouse.
const PipWhistle = preload("res://presentation/whistle/whistle_call.gd")
const SIZE := PipWhistle.WHISTLE_SIZE
## One that only floats there is smaller, as a call hangs one.
const HANG := PipWhistle.HANG_SIZE
## Where one floats by a pip once given, from its feet, z toward Elder (HUNG_TOWARD, degrees round the scene): in front of
## its body on that side and under its face, so it reads as that pip's own. This is its mouthpiece, by the pip; the round
## end is out and a little lower, as of a thing you would put to your mouth.
const HUNG_TOWARD := -60.0
const BEFORE := [0.08, 0.36, 0.36]
## The same way in the scene's own turns, for the two that fly to them.
const FLIES := [0, -150, -20]
## How a blown one is turned ahead of the mouth (pip_school_film_3.gd), and how one lies while it floats, mouthpiece to its
## pip, both counted from the pip's back.
const TURNED := [0, 144.5, -11.5]
const HUNG := [0, 90, -20]
const LEFT := [1.0, -0.14, 5.5]
const RIGHT := [2.26, -0.14, 5.5]
## The same places on the ground's own points.
const BY_LEFT := [0.73, 0.22, 5.75]
const BY_RIGHT := [1.99, 0.22, 5.75]
## Where they come from, and where they lie to be seen: low, and apart.
const BASKET := [-0.95, 0.4, 6.1]
const SEEN_LEFT := [0.62, 0.2, 6.75]
const SEEN_RIGHT := [1.07, 0.2, 6.45]
const DATA := {
	"film": true,
	"cast": {"holds": "", "fallback": "p0"},
	"origin": "school",
	"props": {
		"elder": {"shape": "placed", "talker": "elder", "stays": true},
		"one": {"shape": "model", "model": PipWhistle.MODEL, "part": "whistle", "colors": PipWhistle.COLORS, "shown": false, "scale": 0.2, "rot": FLIES, "at": BASKET},
		"two": {"shape": "model", "model": PipWhistle.MODEL, "part": "whistle", "colors": PipWhistle.COLORS, "shown": false, "scale": 0.2, "rot": FLIES, "at": BASKET},
		"whistle_1": {"shape": "model", "model": PipWhistle.MODEL, "part": "whistle", "colors": PipWhistle.COLORS, "shown": false, "scale": HANG, "rot": HUNG, "stays": "carrier", "on": BEFORE, "hung": HUNG_TOWARD},
		"whistle_2": {"shape": "model", "model": PipWhistle.MODEL, "part": "whistle", "colors": PipWhistle.COLORS, "shown": false, "scale": HANG, "rot": HUNG, "stays": "other", "on": BEFORE, "hung": HUNG_TOWARD},
	},
	"steps": [
		{"do": "move", "who": "carrier", "to": LEFT, "time": 0.0, "carried": true},
		{"do": "move", "who": "other", "to": RIGHT, "time": 0.0, "carried": true},
		{"do": "face", "who": "carrier", "toward": [0.1, 0.0, 6.25]},
		{"do": "face", "who": "other", "toward": [0.1, 0.0, 6.25]},
		{"do": "camera", "at": [0.75, 0.42, 5.9], "size": 2.5, "time": 0.0},
		{"do": "wait", "time": 0.5},
		# In view.
		{"do": "actor", "id": "elder", "clip": "point", "for": 1.75, "together": true},
		{"do": "wait", "time": 0.5},
		{"do": "sound", "cue": "ending_lift"},
		{"do": "prop", "id": "one", "show": true, "scale": HANG, "to": SEEN_LEFT, "time": 0.45, "arc": 0.3, "bend": [0.0, 0.0, 0.85]},
		{"do": "wait", "time": 0.2},
		{"do": "prop", "id": "two", "show": true, "scale": HANG, "to": SEEN_RIGHT, "time": 0.45, "arc": 0.3, "bend": [0.0, 0.0, 1.0]},
		{"do": "pose", "who": "carrier", "face": "curious", "for": 0.9},
		{"do": "pose", "who": "other", "face": "curious", "for": 0.9},
		{"do": "wait", "time": 0.85},
		# One each.
		{"do": "sound", "cue": "ending_lift", "variant": 1},
		{"do": "prop", "id": "one", "to": BY_LEFT, "time": 0.5, "arc": 0.35, "bend": [0.45, 0.0, 0.0]},
		{"do": "wait", "time": 0.25},
		{"do": "prop", "id": "two", "to": BY_RIGHT, "time": 0.6, "arc": 0.45},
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
		# Back to where they were, on their own feet.
		{"do": "walk", "who": "other", "to": "home", "speed": 1.8, "together": true},
		{"do": "wait", "time": 0.5},
		{"do": "walk", "who": "carrier", "to": "home", "speed": 1.8},
		{"do": "wait", "time": 0.35},
	],
}
