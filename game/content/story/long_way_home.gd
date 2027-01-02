extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.
## The islet off the south of the first court.
const ISLET := [
	{"kind": "bank", "rect": [-752, 160, -490, 580], "height": 12},
	{"kind": "story_bit", "model": "story_bits", "part": "rocket_nose", "at": [-620, 330], "y": 12, "size": 1.3, "anchor": "longway_islet"},
	{"kind": "hedge", "from": [-694, 405], "to": [-546, 405], "y": 12, "size": 1.8},
	{"kind": "hedge", "from": [-694, 473], "to": [-546, 473], "y": 12, "size": 1.8},
]
## A prop on a bench.
const LEAVES := {"kind": "story_bit", "model": "story_bits", "part": "two_leaves", "at": [-404, 904], "surface": "partner-bank", "y": 38, "rot": 90, "as_put": true}

## Far off past the left end of the house, in open sky, hidden until a line is about its place (one model, content/space/set_40.gd).
const FAR_SHORE := [
	{"kind": "40_far_view", "at": [1587, -838], "y": -64, "size": 0.2, "rot": 128, "as_put": true, "until": "far_shore"},
]
## What stays bright in the dark air.
const LIT := ["goal", "pips", {"at": [1360, -64], "up": 82, "wide": 120}, {"at": [1547, -838], "up": 0, "wide": 150, "clear": 0.6}]

const DATA := {
	"opening": "longway_film_2",
	"props": {
		"the-path-you-leave": ISLET + [LEAVES],
		"a-place-beside-you": ISLET + [LEAVES] + FAR_SHORE,
	},
	"places": {
		"longway_1": {"on": "selector:hall-lamp"},
		# Where the pips stand for a talk: clear of the window behind them, and a step on from the hedge in front.
		"stage_done:the-path-you-leave": {"on": "stage_done", "stage": "the-path-you-leave", "walk": {"orange": [560, 238], "blue": [726, 238]}},
		"done": {"on": "done", "walk": {"orange": [1362, 42], "blue": [1432, 122]}},
	},
	"airs": {
		"done": [{"tint": "0b1030", "alpha": 0.58, "lit": LIT}, {"from": "m1", "alpha": 0.0}, {"from": "m2", "tint": "0b1030", "alpha": 0.58, "lit": LIT}],
	},
	"pictures": {
		"done": [{"kind": "film", "look": "longway_film_1", "mark": "m1"}],
	},
	"calls": {
		"open": {"whistle": "blown", "looks": [{"look": "call_8", "from": "m3"}], "to": "m4"},
		"stage_done:the-path-you-leave": {"whistle": "hangs", "looks": [{"look": "call_8"}]},
		"done": {"whistle": "blown", "looks": [{"look": "call_9"}, {"look": "call_10", "from": "m5"}], "to": "m6", "small": true},
	},
}
