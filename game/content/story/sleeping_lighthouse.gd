extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.

## Open water under the whole level, too wide for any view to reach its edge, and a strip of sand.
const SEA := {"kind": "sea", "at": [250, 0], "width": 60000, "depth": 60000, "y": -22, "surface": "harbour",
	"shores": [[-1760, -30, -1390, 190]], "rings": []}
const SAND := {"kind": "bank", "rect": [-1760, -30, -1390, 190], "surface": "harbour", "height": 3, "top": "f2dc9a", "side": "d9b977"}
const STEPS := {"kind": "story_bit", "model": "story_bits", "part": "stone_steps", "at": [-1700, 62], "y": 3, "surface": "harbour", "rot": 65, "size": 1.3}
const ROCK := {"kind": "rock", "at": [-1558, 128], "y": 3, "surface": "harbour", "size": 0.55}
## Where the keep's foot stands (cm; the dressing's "lighthouse_foot" anchor), and the gull: on its roof, on the side the camera sees,
## until the horn, then in the water where the film leaves it.
const KEEP := [1818, 13.5, -596]
const Horn = preload("res://content/endings/lighthouse_film_1.gd")
const PERCH := Horn.PERCH
const WATER := Horn.WATER
const GULL := {"kind": "gull", "at": [KEEP[0] + PERCH[0] * 100, KEEP[2] + PERCH[2] * 100], "y": KEEP[1] + PERCH[1] * 100, "surface": "tower", "rot": -30, "size": 1.6, "as_put": true, "holds": ["*"], "stands_for": "gull"}
const WET_GULL := {"kind": "gull", "does": "sulk", "at": [KEEP[0] + WATER[0] * 100, KEEP[2] + WATER[2] * 100], "y": KEEP[1] + WATER[1] * 100, "surface": "tower", "rot": -30, "size": 1.6, "as_put": true, "holds": ["*"], "stands_for": "gull"}
const ELDER := {"at": [-1624, 98], "y": 3, "surface": "harbour", "yaw": 50}

const DATA := {
	"opening": "lighthouse_film_3", "ending": "lighthouse_film_2",
	"talkers": {"elder": {"*": ELDER}},
	"props": {"*": [SEA, SAND, STEPS, ROCK], "borrowed-light": [GULL], "missing-piece": [WET_GULL], "two-promises": [WET_GULL],
		"after-the-first-bell": [WET_GULL], "what-carried-you": [WET_GULL], "a-welcome-left-on": [WET_GULL]},
	"places": {
		"lighthouse_1": {"on": "pad:bellows"},
	},
	"airs": {"open": [{"tint": "0c1636", "alpha": 0.42, "lit": ["pips", "elder"]}]},
	"pictures": {
		"open": [{"kind": "film", "look": "lighthouse_film_1", "mark": "m1"}, {"kind": "window", "look": "window_keep", "at": "m2"}],
		"done": [{"mark": "m3"}, {"mark": "m4"}, {"mark": "m5"}],
	},
	# He is in view across the water, so no round picture: only the blow, before the pips call to him.
	"calls": {"open": {"whistle": "blown", "from": "m6"}},
}
