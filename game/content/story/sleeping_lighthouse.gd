extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.

## Open water under the whole level, too wide for any view to reach its edge, and a strip of sand.
const SEA := {"kind": "sea", "at": [250, 0], "width": 60000, "depth": 60000, "y": -22, "surface": "harbour",
	"shores": [[-1760, -30, -1390, 190]], "rings": []}
const SAND := {"kind": "bank", "rect": [-1760, -30, -1390, 190], "surface": "harbour", "height": 3, "top": "f2dc9a", "side": "d9b977"}
const STEPS := {"kind": "story_bit", "model": "story_bits", "part": "stone_steps", "at": [-1700, 62], "y": 3, "surface": "harbour", "rot": 65, "size": 1.3}
const ROCK := {"kind": "rock", "at": [-1558, 128], "y": 3, "surface": "harbour", "size": 0.55}
## On the keep's roof, on the side the camera sees.
const GULL := {"kind": "gull", "at": [1808, -558], "y": 376, "surface": "tower", "rot": -30, "size": 1.6, "wall": true, "holds": ["*"], "stands_for": "gull"}
const ELDER := {"at": [-1624, 98], "y": 3, "surface": "harbour", "yaw": 50}

const DATA := {
	"opening": "lighthouse_film_3", "ending": "lighthouse_film_2",
	"talkers": {"elder": {"*": ELDER}},
	"props": {"*": [SEA, SAND, STEPS, ROCK, GULL]},
	"places": {
		"lighthouse_1": {"on": "pad:bellows"},
	},
	"airs": {"open": [{"tint": "0c1636", "alpha": 0.42, "lit": ["pips", "elder"]}]},
	"pictures": {
		"open": [{"kind": "film", "look": "lighthouse_film_1"}, {"kind": "window", "look": "window_keep", "at": 2}],
		"stage_done:borrowed-light": [{"kind": "window", "look": "window_3"}],
		"stage_done:after-the-first-bell": [{"kind": "window", "look": "window_4"}],
		"done": [{}, {}, {}],
	},
}
