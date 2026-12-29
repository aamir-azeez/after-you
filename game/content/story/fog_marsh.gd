extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.
const DATA := {
	"ending": "marsh_film_1",
	"looks": {"carried_item": "pipsport_wet"},
	"talkers": {"otter": {"where-the-stream-went": {"at": [762, -342], "y": -30, "yaw": 25}}, "crab": {
		"where-the-stream-went": {"at": [552, -340], "y": 4, "yaw": -35, "parts": {"MarkWet": true}},
		"carry-it-home": {"at": [11135, -195], "surface": "jetty-3", "yaw": 40, "parts": {"MarkWet": true}},
	}},
	"props": {
		"where-the-stream-went": [
			{"kind": "bank", "rect": [462, -412, 613, -268], "y": -10, "height": 14, "deep": 40, "side": "6d6a4c", "top": "6f8f52"},
			{"kind": "windmill", "at": [3700, -700], "y": -100, "rot": 18, "size": 0.55},
			{"kind": "story_bit", "model": "story_bits", "part": "sock_toe", "at": [540, -306], "y": 4, "rot": 20, "size": 0.6},
		],
		"carry-it-home": [
			{"kind": "stamp_desk", "at": [11160, 540], "surface": "office", "y": 0, "anchor": "stamp_desk", "clerk": true},
			{"kind": "ink_steps", "points": [[11070, 240], [11066, 380], [11068, 478]], "surface": "office", "y": 0.8},
			{"kind": "ink_circle", "at": [11069, 520], "surface": "office", "y": 0.8, "radius": 8.5, "variant": 2},
		],
	},
	"places": {
		"marsh_1": {"on": "spot", "at": [3600, -520], "near": 170, "stage": "where-the-stream-went"},
		"marsh_2": {"on": "spot", "at": [11272, -120], "near": 200, "stage": "carry-it-home"},
	},
	"pictures": {
		"before_ending": [{"kind": "window", "look": "window_9", "mark": "m1"}, {"mark": "m2"}],
	},
	# He is on the phone, so no whistle: his window opens by itself and stays through the talk. From the mark m11 his food is gone.
	"calls": {
		"done": {"looks": [{"look": "window_10", "from": "m9"}, {"look": "call_1", "from": "m11"}, {"look": "window_11", "from": "m5"}, {"look": "call_1", "from": "m6"}], "to": "m10"},
	},
	"airs": {
		"open": [{"tint": "cfd8d6", "alpha": 0.98}],
		"done": [{"from": "m7", "quiet": true}, {"from": "m8"}],
	},
}
