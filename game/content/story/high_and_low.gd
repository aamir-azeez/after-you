extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.
const DATA := {
	"places": {
		"high_1": {"on": "floor:loft"},
		"high_2": {"on": "drop"},
	},
	"calls": {
		"open": {"whistle": "blown", "looks": [{"look": "call_1"}]},
		"stage_done:upper-path": {"whistle": "hangs", "looks": [{"look": "window_1"}]},
		"stage_done:down-and-around": {"whistle": "hangs", "looks": [{"look": "window_1", "variant": 1}]},
		"done": {"whistle": "blown", "looks": [{"look": "call_1"}], "small": true},
	},
}
