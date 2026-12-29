extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.

const DATA := {
	"before": "fog-marsh",
	"ending": "conservatory_film_1",
	"props": {"*": [
		{"kind": "story_bit", "model": "garden_pots", "part": "fern", "colors": {"pot": "b97b5a", "soil": "6b5240"}, "at": [-340, -494], "surface": "court", "y": 14, "size": 1.15, "name": "MarkedPot", "anchor": "marked_fern", "instead": true},
		{"kind": "ink_steps", "points": [[-292, -456], [-296, -508], [-340, -526], [-386, -506], [-382, -462], [-322, -454]], "surface": "court", "y": 14.8, "as_put": true},
		{"kind": "story_bit", "model": "story_bits", "part": "cactus", "at": [-184, -478], "surface": "court", "y": 14},
		# The stream: off a spout built onto the platform's edge and over the lip (presentation/kit/story_stream.gd).
		{"kind": "stream", "at": [1077, -350], "surface": "gallery", "y": 20, "anchor": "stream", "site": {"z": -3.55, "floor": 1.6, "edge": 6.72, "bank": "edging", "rim": "b97b5a", "top": "6b5240", "rock": [[0.3, 0.97, "b07a55"], [0.95, 0.9, "9e8868"]], "deep": [1.75, 1.4, 0.52, "907b5e"], "tuck": 1.1}},
	]},
	"riders": {
		"fern_fronds": {"on": "MarkedPot", "spec": {"kind": "story_bit", "model": "garden_pots", "part": "fern_fronds", "colors": {"leaf": "7fa36a", "leaf_dark": "5f8a5a"}, "name": "MarkedFern"}, "at": [0, 0, 0]},
		"fern_ring": {"on": "MarkedPot", "spec": {"kind": "ink_circle", "radius": 8, "tilt": 90, "variant": 2}, "at": [0, 0.088, 0.17]},
	},
	"places": {
		"conservatory_1": {"on": "selector:*"},
	},
	"pictures": {
		"open": [{"kind": "film", "look": "conservatory_film_2", "at": "m1"}],
		# The first is only heard; the ending draws the second itself.
		"done": [{"kind": "sound", "look": "raspberry_1", "mark": "m2"}, {"at": "m3"}],
	},
	"airs": {"done": [{"from": 0, "quiet": true}, {"from": "m4"}]},
	"calls": {"done": {"whistle": "blown", "looks": [{"look": "call_1", "from": "m5"}]}},
}
