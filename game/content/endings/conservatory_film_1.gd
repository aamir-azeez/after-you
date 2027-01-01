extends RefCounted
## The Conservatory's end with its talk in it (services/ending_scene.gd).
## Points are metres from the stream.
const DATA := {
	"origin": "stream",
	"cast": {"fallback": "p0"},
	"keeps": true,
	"props": {"stream": {"shape": "placed", "node": "Stream"}},
	"steps": [
		{"do": "face", "who": "carrier", "toward": [-3, 0, 6]},
		{"do": "face", "who": "other", "toward": [-3, 0, 6]},
		{"do": "pose", "who": "carrier", "rest": "sit", "for": 900},
		{"do": "pose", "who": "other", "rest": "sit", "for": 900},
		{"do": "camera", "frame": ["carrier", "other"], "margin": 1.3, "orbit": 30, "time": 1.2},
		{"do": "wait", "time": 1.6},
		{"do": "talk", "id": "done"},
		## Round past them, where they sit side by side and both faces show.
		{"do": "camera", "frame": ["carrier", "other", [-0.6, 0, 1.6]], "margin": 1.4, "orbit": -130, "time": 1.8},
		{"do": "wait", "time": 0.4},
		{"do": "prop", "id": "stream", "act": "book", "for": 3},
		{"do": "sound", "cue": "slosh"},
		{"do": "wait", "time": 1.6},
		{"do": "talk_on"},
		{"do": "wait", "time": 1.0},
	],
}
