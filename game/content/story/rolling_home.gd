extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.

## The post at the back of the first shore, and its bank's top.
const POST := [-536, -234]
const BANK := 13.8

const DATA := {
	"before": "fog-marsh",
	"props": {"*": [
		{"kind": "story_bit", "model": "story_bits", "part": "gate_post", "name": "GatePost", "at": POST, "surface": "shore", "y": 12, "anchor": "rolling_post"},
		{"kind": "fence", "from": [-512, -234], "to": [-430, -234], "surface": "shore", "y": 12},
		# A low hill behind the back edge, on ground of its own, and the steps going over it.
		{"kind": "bank", "rect": [-640, -640, -300, -300], "surface": "shore", "height": 12},
		{"kind": "story_bit", "model": "story_bits", "part": "low_hill", "at": [-456, -470], "surface": "shore", "y": 12, "anchor": "rolling_hill"},
		{"kind": "ink_steps", "points": [[-380, -216], [-436, -262], [-446, -332]], "surface": "shore", "y": BANK},
		{"kind": "ink_steps", "points": [[-448, -360], [-452, -396]], "surface": "shore", "y": 41, "wall": true},
		{"kind": "ink_steps", "points": [[-454, -430], [-456, -480]], "surface": "shore", "y": 71, "wall": true},
		{"kind": "cottage", "opens": true, "at": [1400, -330], "surface": "home", "y": 12, "width": 180, "depth": 120, "instead": true},
		{"kind": "ink_steps", "points": [[1124, -188], [1250, -182], [1380, -190], [1516, -184]], "surface": "home", "y": 0.8, "at": [1400, -330], "anchor": "rolling_door"},
	]},
	"riders": {
		"post_ring": {"on": "GatePost", "spec": {"kind": "ink_circle", "radius": 9, "variant": 2}, "at": [0, 0.56, 0]},
	},
	"places": {
		"rolling_1": {"on": "ball:rolled"},
		"rolling_2": {"on": "pad:heavy-pad"},
	},
	"pictures": {
		"open": [{"kind": "film", "look": "rolling_film_0", "at": "m1"}, {"kind": "film", "look": "rolling_film_1", "mark": "m2"}, {"kind": "film", "look": "rolling_film_3", "at": "m3"}],
		"done": [{"kind": "film", "look": "rolling_film_2", "at": "m4"}],
	},
	# One each side of the ball in its cradle, which they would stand in front of from the bell.
	"walks": {"done": {"orange": [1215, -10], "blue": [1505, 75]}},
	"calls": {
		"stage_done:weight-of-a-friend": {"whistle": "hangs", "looks": [{"look": "window_1", "variant": 2}]},
	},
}
