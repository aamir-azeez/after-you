extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.

## Where the clerk works across the pool, on his platform.
const CLERK := [14237, -70]

## The otter on the island, with her face to the wall.
const ISLE := {"at": [1700, 430], "surface": "isle", "yaw": 180}
const WRAPS := {"item": "pipsport", "part": "Parcel"}

const DATA := {
	"ending": "falls_film_7",
	"talkers": {
		"otter": {
			"foot-of-the-falls": [
				{"at": [1520, -290], "surface": "ledge", "yaw": -70, "until": "open", "parts": {"Parcel": true}, "wraps": WRAPS},
				{"at": ISLE.at, "surface": ISLE.surface, "yaw": ISLE.yaw, "unless": "falls_1", "items": {"pipsport": "post"}, "parts": {"Parcel": true}, "wraps": WRAPS},
				{"at": ISLE.at, "surface": ISLE.surface, "yaw": ISLE.yaw, "parts": {"Parcel": false}, "gives": "give"},
			],
			"the-last-stones": {"at": [13210, -305], "surface": "far", "yaw": -55},
		},
		"keeper": {"the-last-stones": {"at": CLERK, "y": 926, "yaw": -28, "does": "work", "sound": "stamp_keeper"}},
	},
	# The far side of the pool, scenery only, a wide stretch of open water past the last stepping stone: his platform, railed on
	# the pool side, and its walkway off to the next shore, which goes on past every camera's right edge, over the grass, with a
	# hut, a fence and bushes the frame cuts off.
	"props": {"the-last-stones": [
		{"kind": "pier", "at": [14220, -50], "y": 926, "length": 150, "width": 140, "rail": true},
		{"kind": "pier", "at": [14440, -70], "y": 926, "length": 290, "width": 70},
		{"kind": "boat", "at": [14425, 32], "y": 898, "rot": 8, "size": 0.9},
		{"kind": "pier", "at": [14990, -70], "y": 926, "length": 810, "width": 70, "deep": 10},
		{"kind": "cottage", "at": [14645, -335], "y": 920, "size": 0.72, "width": 150, "depth": 100},
		{"kind": "fence", "from": [14640, -140], "to": [15000, -140], "y": 920},
		{"kind": "bush", "at": [14735, 90], "y": 920, "size": 1.0, "flowers": false},
		{"kind": "bush", "at": [14665, 235], "y": 920, "size": 1.35, "flowers": true},
		{"kind": "reeds", "at": [14520, -330], "y": 880, "size": 1.1},
		{"kind": "bank", "rect": [14555, -440, 15310, 795], "y": 900, "height": 20, "deep": 500, "side": "7d7460", "top": "8fa56c"},
		{"kind": "bank", "rect": [14690, -905, 15310, -150], "y": 900, "height": 52, "deep": 500, "side": "7d7460", "top": "8fa56c"},
		{"kind": "bank", "rect": [14490, 130, 14640, 420], "y": 900, "height": 14, "deep": 86, "side": "7d7460", "top": "8fa56c"},
		{"kind": "bank", "rect": [14525, 420, 14640, 640], "y": 900, "height": 9, "deep": 86, "side": "7d7460", "top": "8fa56c"},
		{"kind": "tree", "at": [14760, -260], "y": 953, "size": 1.5},
		{"kind": "tree", "at": [15030, 560], "y": 921, "size": 1.3, "variant": 2},
		{"kind": "lantern", "at": [14590, -175], "y": 921, "size": 1.6},
		{"kind": "fern", "pot": false, "at": [14725, -185], "y": 953, "size": 1.2},
		{"kind": "fern", "pot": false, "at": [14590, 20], "y": 921, "size": 1.15},
		{"kind": "fern", "pot": false, "at": [14570, 385], "y": 915, "size": 1.2},
		{"kind": "fern", "pot": false, "at": [14640, 330], "y": 921, "size": 1.0},
		{"kind": "rock", "moss": true, "at": [14552, -250], "y": 893, "size": 1.5},
		{"kind": "rock", "moss": true, "at": [14500, 118], "y": 893, "size": 1.2},
		{"kind": "rock", "moss": true, "at": [14478, 300], "y": 893, "size": 1.7},
		{"kind": "rock", "moss": true, "at": [14520, 455], "y": 893, "size": 1.35},
		{"kind": "reeds", "at": [14530, 70], "y": 880, "size": 1.15},
		{"kind": "reeds", "at": [14480, 195], "y": 880, "size": 1.15},
		{"kind": "reeds", "at": [14500, 560], "y": 880, "size": 1.2},
		# The ending's own raft stands for this one, and leaves from here and comes back to here.
		{"kind": "raft", "at": [13770, -65], "y": 902, "rot": -15, "as_put": true, "stands_for": "raft",
			"tied": [[0.726, 0.105, 0.0], [0.88, 0.06, 0.05], [1.1, 0.12, 0.11], [1.32, 0.31, 0.17], [1.5, 0.553, 0.22]]},
		{"kind": "keeper_desk", "at": CLERK, "y": 926, "rot": -28, "loose": true},
		{"kind": "ink_circle", "at": [14172, -25], "y": 927.2, "radius": 7.5, "variant": 3},
		{"kind": "ink_circle", "at": [14385, -68], "y": 927.2, "radius": 7.5, "variant": 5},
	]},
	"places": {
		"falls_1": {"on": "spot", "at": [1700, 430], "near": 170, "surface": "isle", "stage": "foot-of-the-falls", "items": {"pipsport": "post"}, "either": true},
		"falls_2": {"on": "rode:wheel", "surface": ["wheel-low", "wheel-high"], "louder": 4.0},
		"falls_3": {"on": "spot", "at": [7380, 0], "near": 620, "both": true, "stage": "behind-the-falls", "louder": 6.0},
	},
	"pictures": {
		"open": [{"kind": "film", "look": "falls_film_1", "mark": "m1"}],
		"falls_1": [{"kind": "film", "look": "falls_film_2", "mark": "m2"}],
		"before_ending": [{"kind": "film", "look": "falls_film_3", "mark": "m4"}, {"kind": "film", "look": "falls_film_4", "mark": "m5"}, {"kind": "film", "look": "falls_film_4", "mark": "m6"}],
		"done": [{"kind": "film", "look": "falls_film_5", "mark": "m7"}, {"kind": "film", "look": "falls_film_6", "mark": "m8"}],
	},
}
