extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.

## The sand east of the rock, cm: it lies lower than every floor, a drop of its own height below the rock's beach.
const SAND := -21
## Just over a bank's top layer.
const ON_SAND := -19.2
const DRY := "ead7a6"
const WET := "bfa67f"
const SIDE := "b08c66"
const GRASS := "8fae6c"
const BITS := "story_bits"
const WICKER := {"wicker": "c99a5f", "dark": "9a6f40", "cloth": "d9574a", "check": "fff4dc"}
## A carried prop, set down on his free side: clear of the cane at rest and as he leans on it.
const LUNCH := {"Lunch": [{"kind": "story_bit", "model": "school_bits", "part": "lunch_basket", "colors": WICKER, "size": 1.3, "at": [-30, 42], "rot": -40},
	{"kind": "story_bit", "model": "school_bits", "part": "lunch_basket_lid", "colors": WICKER, "size": 1.3, "at": [-30, 42], "y": 23.1, "rot": -40}]}
## The same, from the top step: set on the bank by him, a little lower than the step, and near enough to come down the steps with him.
const LUNCH_BANK := {"Lunch": [{"kind": "story_bit", "model": "school_bits", "part": "lunch_basket", "colors": WICKER, "size": 1.3, "at": [42, -46], "y": -2, "rot": -40},
	{"kind": "story_bit", "model": "school_bits", "part": "lunch_basket_lid", "colors": WICKER, "size": 1.3, "at": [42, -46], "y": 21.1, "rot": -40}]}
## The colour of the prints.
const PRINT := "8d74a4"

## What the picture end of the stamp prints, and that picture on it, a hair off its plate.
const PRINTS := {"kind": "stamp_print", "stamp": "crab", "width": 14.8}
const PICTURE := {"kind": "stamp_print", "stamp": "crab", "width": 14.8, "y": 0.4}
const DATA := {
	"opening": "tide_film_2",
	"ending": "tide_film_1",
	"talkers": {
		"elder": {
			"set-the-tide": {"at": [2489, 180], "y": 18, "yaw": -50, "carries": LUNCH_BANK},
			# Clear of the buttons in the corner of the screen as the pips look across.
			"slack-water": [
				{"turn": 1, "at": [2252, 30], "y": SAND, "yaw": 70, "does": "thinking", "carries": LUNCH},
				{"turn": 2, "at": [2196, 20], "y": SAND, "yaw": -50, "carries": LUNCH},
				{"turn": 3, "at": [2136, 24], "y": SAND, "yaw": -50, "carries": LUNCH},
				{"at": [2084, 28], "y": SAND, "yaw": -50, "carries": LUNCH},
			],
		},
		# As wide as it is tall and half again: it stands on open sand, a claw's reach from everything.
		"crab": {
			"set-the-tide": {"at": [2372, 505], "y": SAND, "yaw": -25},
			"slack-water": [
				{"turn": 1, "at": [2372, 505], "y": SAND, "yaw": -25},
				{"turn": 2, "at": [2110, 135], "y": SAND, "yaw": 0},
				{"at": [2080, 150], "y": SAND, "yaw": 0},
			],
		},
		"keeper": {"*": {"at": [2150, 512], "y": -8, "yaw": -20, "carries": {"StampPicture": [PICTURE]}}},
		"otter": {"*": {"at": [2052, 538], "y": SAND, "yaw": 80}},
	},
	"props": {"*": [
		# A spot past the rock: the beach runs on past every camera's right edge.
		{"kind": "bank", "rect": [1986, -480, 2500, 480], "y": -51, "height": 30, "deep": 60, "side": SIDE, "top": WET},
		{"kind": "bank", "rect": [2000, 440, 2500, 640], "y": -51, "height": 30, "deep": 60, "side": SIDE, "top": WET},
		{"kind": "bank", "rect": [2500, -480, 3300, 640], "y": -51, "height": 67, "deep": 60, "side": SIDE, "top": DRY},
		{"kind": "bank", "rect": [2060, -480, 3300, -130], "y": -51, "height": 95, "deep": 60, "side": SIDE, "top": GRASS},
		{"kind": "story_bit", "model": BITS, "part": "stone_steps", "at": [2462, 196], "y": SAND, "rot": -90, "size": 1.0},
		{"kind": "story_bit", "model": BITS, "part": "big_shell", "at": [2352, 40], "y": SAND, "rot": -24, "size": 1.9},
		# Props on the sand.
		{"kind": "boat", "at": [2170, 515], "y": SAND, "rot": 8, "size": 1.9, "pushed": "boat"},
		{"kind": "ink_circle", "at": [2090, 424], "y": ON_SAND, "radius": 14, "variant": 2, "color": PRINT},
		{"kind": "ink_circle", "at": [2150, 436], "y": ON_SAND, "radius": 14, "variant": 5, "color": PRINT},
		{"kind": "ink_circle", "at": [2076, 600], "y": ON_SAND, "radius": 14, "variant": 7, "color": PRINT},
		# Prints of its other end.
		{"kind": "stamp_print", "at": [2216, 420], "y": ON_SAND, "stamp": "turn-of-the-tide", "width": 32, "rot": -12},
		{"kind": "stamp_print", "at": [2292, 452], "y": ON_SAND, "stamp": "turn-of-the-tide", "width": 32, "rot": 20},
		# What a beach has on it.
		{"kind": "bush", "at": [2140, -200], "y": 44, "size": 1.0, "flowers": false},
		{"kind": "tree", "at": [2330, -300], "y": 44, "size": 1.1, "variant": 2},
		{"kind": "bush", "at": [2470, -190], "y": 44, "size": 1.2},
		{"kind": "driftwood", "at": [2330, 400], "y": SAND, "rot": 30, "size": 1.4},
		{"kind": "driftwood", "at": [2300, -70], "y": SAND, "rot": -20, "size": 1.6},
		{"kind": "beach_grass", "at": [2482, 80], "y": SAND, "size": 1.0},
		{"kind": "beach_grass", "at": [2440, -110], "y": SAND, "size": 1.1},
		{"kind": "beach_grass", "at": [2110, -112], "y": SAND, "size": 0.9},
		{"kind": "starfish", "at": [2400, 290], "y": ON_SAND, "rot": 15, "size": 1.3},
		{"kind": "shells", "at": [2420, 420], "y": ON_SAND, "size": 1.0},
		{"kind": "lantern", "at": [2650, 110], "y": 16, "size": 1.3},
		{"kind": "light_pool", "at": [2634, 170], "y": 18, "radius": 80},
	]},
	"places": {
		"tide_1": {"on": "selector:tide"},
		"tide_2": {"on": "spot", "at": [1722, 0], "near": 460, "turn": 1, "stage": "slack-water"},
		"tide_3": {"on": "spot", "at": [1722, 0], "near": 460, "from_turn": 2, "stage": "slack-water"},
	},
	"pictures": {
		"open": [{"mark": "m1"}],
		"stage_done:set-the-tide": [{"kind": "film", "look": "tide_film_3"}],
		"done": [{"mark": "m2"}, {"mark": "m3"}, {"mark": "m4"}, {"mark": "m5"}, {"mark": "m6"}],
	},
}
