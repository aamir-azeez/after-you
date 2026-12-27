extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.
const DATA := {
	"places": {
		"falls_1": {"on": "spot", "at": [1700, 430], "near": 170, "surface": "isle", "stage": "foot-of-the-falls", "before": "item_taken:pipsport"},
		"falls_2": {"on": "rode:wheel"},
		"falls_3": {"on": "spot", "at": [7380, 0], "near": 620, "both": true, "stage": "behind-the-falls"},
	},
	"pictures": {
		"open": [{"kind": "film", "look": "falls_film_1"}],
		"falls_1": [{"kind": "film", "look": "falls_film_2"}],
		"before_ending": [{"kind": "film", "look": "falls_film_3"}, {"kind": "film", "look": "falls_film_4"}],
		"done": [{"kind": "film", "look": "falls_film_5"}, {"kind": "film", "look": "falls_film_6"}],
	},
}
