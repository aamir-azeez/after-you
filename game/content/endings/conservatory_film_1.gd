extends RefCounted
## The Conservatory's end with its talk in it (services/ending_scene.gd).
## Points are metres from the stream.
const DATA := {
	"origin": "stream",
	"cast": {"fallback": "p0"},
	"keeps": true,
	"props": {"stream": {"shape": "placed", "node": "Stream"}},
	"steps": [
		# From wherever they finished to two spots side by side, so the talks that are told here show both faces.
		{"do": "walk", "who": "carrier", "to": [-1.72, 0, 4.55], "together": true},
		{"do": "walk", "who": "other", "to": [-2.52, 0, 4.15]},
		{"do": "face", "who": "carrier", "toward": [-3.9, 0, 8.6]},
		{"do": "face", "who": "other", "toward": [-4.7, 0, 8.2]},
		{"do": "pose", "who": "carrier", "rest": "sit", "for": 900},
		{"do": "pose", "who": "other", "rest": "sit", "for": 900},
		{"do": "camera", "frame": ["carrier", "other"], "margin": 1.3, "orbit": -30, "time": 1.2},
		{"do": "wait", "time": 1.6},
		{"do": "talk", "id": "done"},
		{"do": "camera", "frame": ["carrier", "other", [0.6, 0, 1.0], [-2.6, 0, 5.0]], "margin": 1.4, "time": 1.1},
		{"do": "wait", "time": 1.1},
		{"do": "prop", "id": "stream", "act": "book", "for": 3},
		{"do": "sound", "cue": "slosh"},
		{"do": "wait", "time": 1.6},
		{"do": "talk_on"},
		{"do": "wait", "time": 1.0},
	],
}
