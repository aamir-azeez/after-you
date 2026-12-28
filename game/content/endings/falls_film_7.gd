extends RefCounted
## The Falls' ending with the story on (services/ending_scene.gd has the format): the plain one (the_falls.gd), but for one stretch.
const Falls = preload("res://content/endings/the_falls.gd")
## Where the pipsport rests afloat.
const ON := Falls.AFLOAT
const FELL := [-2.6, ON, 5.0]

const DATA := {
	"cast": Falls.DATA.cast,
	"origin": Falls.DATA.origin,
	"hops": Falls.DATA.hops,
	"props": {
		"pipsport": {"shape": "item", "style": "pipsport", "at": [-4.5, 1.22, 4.40], "rot": [0, -15, 0], "floats": "pipsport", "tilt": 6.0},
	},
	# As the play ends, held up under the bell.
	"touches": [["pipsport", "BellSwing/BellBody"]],
	"steps": [
		{"do": "scene", "of": "the_falls", "from": {"do": "prop", "id": "pipsport", "follow": "carrier"}, "until": {"do": "prop", "id": "pipsport", "to": [-2.6, -0.17, 5.0], "time": 0.13, "ease": "out"}},
		{"do": "prop", "id": "pipsport", "to": [-2.6, -0.14, 5.0], "time": 0.13, "ease": "out"},
		{"do": "camera", "at": [-2.6, 0.5, 4.6], "size": 3.1, "time": 0.7},
		{"do": "wait", "time": 0.13},
		{"do": "tint", "color": "ffffff", "alpha": 0.0, "time": 0.5, "ease": "out"},
		{"do": "prop", "id": "pipsport", "afloat": true},
		{"do": "prop", "id": "pipsport", "to": [-2.6, 0.13, 5.0], "time": 0.26, "ease": "out"},
		{"do": "wait", "time": 0.26},
		{"do": "prop", "id": "pipsport", "to": FELL, "time": 0.24, "ease": "in"},
		{"do": "wait", "time": 0.24},
		{"do": "sound", "cue": "drip"},
		{"do": "prop", "id": "pipsport", "afloat": true, "spin": 10.0},
		{"do": "face", "who": "carrier", "toward": FELL},
		{"do": "face", "who": "other", "toward": FELL},
		{"do": "pose", "who": "carrier", "face": "gasp", "for": 2.2},
		{"do": "pose", "who": "other", "face": "huh", "for": 2.2},
		{"do": "wait", "time": 1.2},
		{"do": "prop", "id": "pipsport", "to": [-2.3, ON, 6.2], "time": 1.8, "ease": "in"},
		{"do": "camera", "at": [-2.4, 0.45, 5.3], "size": 4.0, "time": 1.8},
		{"do": "wait", "time": 1.8},
		{"do": "prop", "id": "pipsport", "to": [-1.7, ON, 8.8], "time": 3.6, "ease": "linear"},
		{"do": "face", "who": "carrier", "toward": [-1.7, 0.16, 8.50]},
		{"do": "face", "who": "other", "toward": [-1.7, 0.16, 8.50]},
		{"do": "pose", "who": "carrier", "face": "sad", "for": 60.0, "rest": "slump"},
		{"do": "pose", "who": "other", "face": "sad", "for": 60.0, "rest": "slump"},
		{"do": "camera", "frame": ["carrier", "other", [-1.7, 0.1, 8.8]], "margin": 0.4, "time": 1.6},
		{"do": "tint", "color": "dfe9ea", "alpha": 0.3, "time": 2.0},
		{"do": "wait", "time": 3.6},
		{"do": "prop", "id": "pipsport", "to": [-1.45, ON, 9.9], "time": 1.6, "ease": "linear"},
		{"do": "prop", "id": "pipsport", "alpha": 0.0, "time": 1.6, "ease": "in"},
		{"do": "camera", "frame": ["carrier", "other"], "margin": 0.4, "time": 1.4},
		{"do": "wait", "time": 1.8},
		{"do": "scene", "of": "the_falls", "from": {"do": "camera", "frame": [[-7.2, 0.3, 4.30], [-1.2, 0.3, 6.30]], "margin": 1.0, "time": 2.6, "orbit": -8}},
	],
}
