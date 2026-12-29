extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.

const BED := [-430, 552]
## The second row, between his back and the fence.
const BACK_BED := [-430, 330]
## Behind the end of the bed, turned so that only his legs stick out past it; the open ground round its end, where he is once he has come out; and a spot farther on.
const HIDING := [-388, 456]
const OUT := [-265, 567]
const PAST := [-62, 547]

const DATA := {
	"talkers": {"crab": {"*": [{"at": HIDING, "surface": "garden", "y": 4.5, "yaw": -35, "until": "open", "hides": true, "does": "hide", "parts": {"MarkClaw": true}},
			{"at": OUT, "surface": "garden", "y": 4.5, "yaw": 0, "parts": {"MarkClaw": true}}],
		"back-for-you": {"at": PAST, "surface": "garden", "y": 4.5, "yaw": 0, "parts": {"MarkClaw": true}}}},
	"props": {"*": [
		# A vegetable bed off the front of the path, on a patch of ground of its own, a step from where the pips start.
		{"kind": "bank", "rect": [-510, 292, 110, 618], "surface": "garden", "y": -12, "height": 15, "deep": 12, "side": "7d6a55", "top": "6b5240", "earth": true},
		{"kind": "story_bit", "model": "story_bits", "part": "veg_bed", "name": "VegBed", "at": BED, "surface": "garden", "size": 1.1, "anchor": "veg_bed"},
		{"kind": "story_bit", "model": "story_bits", "part": "veg_bed", "name": "BackBed", "at": BACK_BED, "surface": "garden", "size": 1.1},
		{"kind": "ink_steps", "points": [[-190, 262], [-270, 256], [-344, 266]], "surface": "garden", "y": 0.8},
		{"kind": "ink_steps", "points": [[-338, 324], [-326, 388], [-338, 460]], "surface": "garden", "y": 6.3},
		# The stream: off a spout built onto the platform's edge and over the lip (presentation/kit/story_stream.gd).
		{"kind": "stream", "at": [2881, 10], "surface": "tower", "y": 20, "anchor": "stream", "site": {"z": -0.55, "floor": 1.6, "edge": 23.36, "bank": "blocks", "rim": "bcae90", "top": "c4b89d", "rock": [[0.44, 0.98, "9a8d76"], [0.465, 0.98, "6d6656"], [0.84, 0.95, "9a8d76"], [0.865, 0.95, "6d6656"]], "deep": [3.05, 1.35, 0.72, "9a8d76"], "tuck": 0.2}},
	]},
	"riders": {
		"cabbage_ringed": {"on": "VegBed", "spec": {"kind": "story_bit", "model": "story_bits", "part": "cabbage", "name": "RingedCabbage", "size": 0.955}, "at": [0, 0.109, 0]},
		"cabbage_ring": {"on": "RingedCabbage", "spec": {"kind": "ink_circle", "radius": 8.5, "variant": 2}, "at": [0, 0.42, 0.03]},
		"cabbage_left": {"on": "VegBed", "spec": {"kind": "story_bit", "model": "story_bits", "part": "cabbage", "size": 0.82}, "at": [-0.51, 0.109, 0]},
		"cabbage_right": {"on": "VegBed", "spec": {"kind": "story_bit", "model": "story_bits", "part": "cabbage", "size": 0.864}, "at": [0.51, 0.109, 0]},
		"cabbage_back": {"on": "BackBed", "spec": {"kind": "story_bit", "model": "story_bits", "part": "cabbage", "size": 0.8}, "at": [-0.02, 0.109, 0]},
		"cabbage_back_left": {"on": "BackBed", "spec": {"kind": "story_bit", "model": "story_bits", "part": "cabbage", "size": 0.88}, "at": [-0.52, 0.109, 0]},
		"cabbage_back_right": {"on": "BackBed", "spec": {"kind": "story_bit", "model": "story_bits", "part": "cabbage", "size": 0.84}, "at": [0.49, 0.109, 0]},
		"frog": {"on": "motion:bucket", "spec": {"kind": "story_bit", "model": "story_bits", "part": "frog", "name": "WellFrog", "size": 1.25, "lively": {"move": "turn", "angle": 0.4, "rate": 0.5, "near": 1.2, "again": 5.0}}, "at": [-0.3, 0.2, 0.22]},
	},
	"places": {
		"well_1": {"on": "pad:bucket-rope"},
	},
	"pictures": {
		"open": [{"kind": "film", "look": "well_film_1", "mark": "m1"}, {"kind": "film", "look": "well_film_2", "at": "m2"}],
		"stage_done:go-on-ahead": [{"kind": "window", "look": "window_7"}],
		"done": [{"kind": "film", "look": "well_film_4", "at": "m3"},
			{"kind": "film", "look": "well_film_3", "at": "m4"}, {"kind": "film", "look": "well_film_3", "at": "m5"},
			{"kind": "film", "look": "well_film_3", "at": "m6"}, {"kind": "film", "look": "well_film_3", "at": "m7"},
			{"kind": "film", "look": "well_film_4", "at": "m8"}, {"kind": "film", "look": "well_film_5", "at": "m9"}],
	},
	# At the bell both pips are ringing, so the whistle hangs at the ringer's side.
	"calls": {"stage_done:go-on-ahead": {"whistle": "hangs"}},
}
