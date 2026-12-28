extends RefCounted
## A talk's close view by the post.
const DATA := {
	"film": true,
	"origin": "rolling_post",
	"cast": {"fallback": "friend"},
	"perch": {"carrier": ""},
	"props": {"ring": {"shape": "kit", "spec": {"kind": "ink_circle", "radius": 9, "tilt": 90, "variant": 1}, "shown": false, "stays": "carrier", "on": [0, 0.255, -0.236]}},
	"steps": [
		{"do": "camera", "at": [0, 0.34, 0.2], "size": 2.4, "time": 0.9},
		{"do": "wait", "time": 1.0},
		{"do": "move", "who": "carrier", "to": [-0.55, -0.12, 0.68], "time": 0.55, "arc": 0.25, "carried": true},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 0.8},
		{"do": "face", "who": "carrier", "toward": [0, 0, -6]},
		{"do": "prop", "id": "ring", "show": true},
		{"do": "camera", "at": [-0.85, 0.34, 0.55], "size": 1.3, "tilt": 26, "time": 0.9},
		{"do": "wait", "time": 2.6},
	],
}
