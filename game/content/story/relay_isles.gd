extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.
const DATA := {
	"places": {
		"relay_1": {"on": "floor:relay-east", "stage": "garden"},
	},
	"pictures": {
		"stage_done:relay": [{"kind": "window", "look": "window_2", "mark": "m1"}],
		"done": [{"kind": "window", "look": "call_6", "at": [21, 1, 0]}],
	},
	"calls": {
		"open": {"whistle": "off"},
		"done": {"whistle": "blown", "looks": [{"look": "call_4"}, {"look": "call_5", "from": 4}]},
	},
}
