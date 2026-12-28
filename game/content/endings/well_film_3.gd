extends RefCounted
## A view held on the water while lines are said. Points are metres from the stream.
const DATA := {
	"film": true,
	"origin": "stream",
	"cast": {"fallback": "p0"},
	"keeps": true,
	"props": {"stream": {"shape": "placed", "node": "Stream"}},
	"steps": [
		{"do": "camera", "at": [-1.4, -0.4, 0.5], "size": 4.4, "time": 1.0},
		{"do": "wait", "time": 1.0},
		{"do": "prop", "id": "stream", "act": "book", "for": 3},
		{"do": "sound", "cue": "slosh"},
		{"do": "wait", "time": 1.6},
	],
}
