extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.
const DATA := {
	# On the west bench's seat, towards one end (metres from the bench's own foot).
	"riders": {
		"splinter": {"on": "Prop_bench", "spec": {"kind": "story_bit", "model": "story_bits", "part": "splinter", "size": 0.7}, "at": [0.23, 0.268, 0.04]},
	},
	"places": {
		"relay_1": {"on": "floor:relay-east", "stage": "garden"},
	},
	"pictures": {
		"stage_done:relay": [{"kind": "window", "look": "window_2", "mark": "m1"}],
		"done": [{"kind": "window", "look": "call_6", "mark": "m2"}],
	},
	"calls": {
		"open": {"whistle": "off"},
		"done": {"whistle": "blown", "looks": [{"look": "call_4"}, {"look": "call_5", "from": 4}]},
	},
}
