extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.
const DATA := {
	"before": "fog-marsh",
	"places": {
		"house_1": {"on": "turn", "stage": "open-the-house"},
	},
	"pictures": {
		"open": [{"kind": "film", "look": "house_film_1"}],
		"stage_done:open-the-house": [{"kind": "window", "look": "window_5"}],
		"stage_done:the-room-below": [{"kind": "window", "look": "window_6"}],
		"done": [{"kind": "film", "look": "house_film_2"}],
	},
}
