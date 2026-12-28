extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.
## The islet off the south of the first court.
const ISLET := [
	{"kind": "bank", "rect": [-752, 160, -490, 580], "height": 12},
	{"kind": "story_bit", "model": "story_bits", "part": "rocket_nose", "at": [-620, 330], "y": 12, "size": 1.3, "anchor": "longway_islet"},
	{"kind": "hedge", "from": [-694, 405], "to": [-546, 405], "y": 12, "size": 1.8},
	{"kind": "hedge", "from": [-694, 473], "to": [-546, 473], "y": 12, "size": 1.8},
]
## On the friend's bench.
const LEAVES := {"kind": "story_bit", "model": "story_bits", "part": "two_leaves", "at": [-404, 904], "surface": "partner-bank", "y": 36, "rot": 90}

## Far off past the garden, low over the dark: a striped tower.
const FAR_SHORE := [
	{"kind": "lighthouse", "at": [1750, -600], "y": -200, "size": 0.4},
]

const DATA := {
	"opening": "longway_film_2",
	"props": {
		"the-path-you-leave": ISLET + [LEAVES],
		"a-place-beside-you": ISLET + [LEAVES] + FAR_SHORE,
	},
	"places": {
		"longway_1": {"on": "selector:hall-lamp"},
	},
	"airs": {
		# Dark outside for the last talk, but for its picture, which brings its own night.
		"done": [{"tint": "0b1030", "alpha": 0.58, "lit": ["goal", "pips"]}, {"from": 7, "alpha": 0.0}, {"from": 8, "tint": "0b1030", "alpha": 0.58, "lit": ["goal", "pips"]}],
	},
	"pictures": {
		"stage_done:the-path-you-leave": [{"kind": "window", "look": "window_1"}],
		"done": [{"kind": "film", "look": "longway_film_1"}],
	},
}
