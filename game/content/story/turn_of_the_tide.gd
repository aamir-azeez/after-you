extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.
const DATA := {
	"places": {
		"tide_1": {"on": "selector:tide"},
		"tide_2": {"on": "still", "at": [-1024, 352], "near": 400, "turn": 1, "stage": "slack-water"},
		"tide_3": {"on": "still", "at": [-1024, 352], "near": 400, "from_turn": 3, "stage": "slack-water"},
	},
	"pictures": {
		"stage_done:set-the-tide": [{"kind": "window", "look": "window_8"}],
		"done": [{"kind": "film", "look": "tide_film_1"}, {"kind": "film", "look": "tide_film_2"}, {"kind": "film", "look": "tide_film_3"}, {"kind": "film", "look": "tide_film_4"}, {"kind": "film", "look": "tide_film_5"}],
	},
}
