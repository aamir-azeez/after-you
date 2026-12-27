extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.
const DATA := {
	# The stamp desk in use, footprints over the boards to it, and one print.
	"props": {"carry-it-home": [
		{"kind": "stamp_desk", "at": [11160, 540], "surface": "office", "y": 0, "anchor": "stamp_desk", "clerk": true},
		{"kind": "ink_steps", "points": [[11070, 240], [11066, 380], [11068, 478]], "surface": "office", "y": 0.8},
		{"kind": "ink_circle", "at": [11069, 520], "surface": "office", "y": 0.8, "radius": 8.5, "variant": 2},
	]},
	"places": {
		"marsh_1": {"on": "spot", "at": [[3000, -520], [3000, -70]], "near": 300, "stage": "where-the-stream-went"},
		"marsh_2": {"on": "spot", "at": [11272, -120], "near": 200, "stage": "carry-it-home"},
	},
	"pictures": {
		"before_ending": [{"kind": "window", "look": "window_9"}, {}],
		"done": [{"kind": "window", "look": "window_10"}],
	},
}
