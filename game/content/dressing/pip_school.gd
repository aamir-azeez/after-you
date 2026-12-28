extends RefCounted
## Pip School: lessons outdoors along a pond, on the way to the little schoolhouse. Four grassy banks stand in the water,
## each with its teaching things on the path behind it. The schoolhouse shows across the water from the first stage, on a
## hill of the far shore, bigger every stage (a small copy of it), until the last stage stands at its door.
## Chalk on the ground, a chalkboard, bags on hooks, a lunch table under the trees.

## The trodden grass right behind the floors.
const PATH_GRASS := "8bab6a"

const DATA := {
	"theme": "garden",
	"seabed": "sand",
	"camera": {"follow": {"size": 6.8, "done": 8.6, "rise": 1.0, "axes": "xz", "lift": 1.0, "inset": [5.0, 1.6], "zoom": [0.75, 1.6], "pan": [1.0, 0.7], "from": [6.0, 12.0, 20.0]}},
	"carried_item": "basket",
	# The banks run up beside the stepping stones, under a pip at a bank's corner (kit/walk_reach.gd).
	"banks_to_stones": true,
	# Whoever carries it over sees the bench from the start of the way there.
	"keep_carried": {"the-school-bell": [3800, 130]},
	# Every stage opens on the whole of it, with the schoolhouse in the picture (cooperative_world.gd open_wide).
	"opening": {
		"first-walk": {"at": [0, -230], "size": 11.0},
		"hold-the-plank": {"at": [560, -200], "size": 12.0},
		"hands-full": {"at": [1720, -200], "size": 13.0},
		"the-school-bell": {"at": [3300, -230], "size": 13.0},
	},
	# The rings are flower planters: the only bell in the level is the school's.
	"goal": "planter",
	"talkers": {"elder": {
		"first-walk": {"at": [-330, -345], "y": 14, "yaw": 25},
		"hold-the-plank": {"at": [200, -345], "y": 14, "yaw": 15},
		"hands-full": {"at": [1080, -350], "y": 14, "yaw": 10},
		"the-school-bell": {"at": [3730, 40], "y": 0, "yaw": 20},
	}},
	"picks": {"bench": "bench", "clutter": "rock"},
	"edged": {"*": ["front"], "meadow": ["front", "left"], "school": ["front", "right"]},
	"props": {
	"*": [
		# The grass path behind the lessons, where the teaching things stand.
		{"slot": "bank", "rect": [-760, -404, 470, -284], "height": 14, "top": PATH_GRASS},
		{"slot": "bank", "rect": [630, -404, 1590, -284], "height": 14, "top": PATH_GRASS},
		{"slot": "bank", "rect": [2030, -404, 2990, -284], "height": 14, "top": PATH_GRASS},
		{"slot": "bank", "rect": [3150, -900, 4680, -304], "height": 14, "top": PATH_GRASS},
		# Across the water, the far shore.
		{"kind": "far_hill", "style": "b", "at": [-1050, -620], "y": -30, "haze": 0.3},
		{"kind": "far_hill", "style": "c", "at": [-560, -590], "y": -30, "haze": 0.2},
		{"kind": "far_hill", "style": "c", "at": [600, -600], "y": -30, "haze": 0.2},
		{"kind": "far_hill", "style": "b", "at": [1880, -640], "y": -30, "haze": 0.3},
		{"kind": "far_hill", "style": "c", "at": [2480, -580], "y": -30, "haze": 0.2},
		# The meadow, the first lesson: the chalkboard, the coat hooks and somebody's books, chalk on the grass.
		{"kind": "chalkboard", "at": [-168, -350], "y": 14, "rot": 6},
		{"kind": "coat_rail", "at": [-560, -350], "y": 14},
		{"kind": "book_pile", "at": [-72, -340], "y": 14},
		{"slot": "bench", "at": [60, -365], "y": 14},
		{"slot": "tree", "at": [-700, -345], "y": 14, "size": 1.1},
		{"kind": "pinwheel", "at": [330, -345], "y": 14},
		{"kind": "chalk", "style": "hopscotch", "at": [-300, 150], "rot": -90, "surface": "meadow"},
		{"kind": "chalk", "style": "sun", "at": [60, 200], "surface": "meadow"},
		{"kind": "chalk", "style": "flower", "at": [-630, 190], "surface": "meadow"},
		{"kind": "chick", "at": [190, -375], "y": 14},
		{"kind": "chick", "at": [250, -360], "y": 14, "size": 0.85},
		{"kind": "butterfly", "at": [-360, -400], "y": 14},
		{"kind": "path", "at": [-250, 20], "surface": "meadow", "width": 330, "depth": 60},
		{"kind": "path", "at": [320, 40], "surface": "meadow", "width": 170, "depth": 60},
		# The yard: a table under the tree, flags over it.
		{"kind": "lunch_table", "at": [890, -345], "y": 14},
		{"slot": "tree", "at": [700, -345], "y": 14, "size": 1.15},
		{"kind": "pinwheel", "at": [1520, -345], "y": 14},
		{"kind": "chalk", "style": "flower", "at": [740, 190], "surface": "yard"},
		{"kind": "chalk", "style": "sun", "at": [1240, 190], "surface": "yard", "size": 0.8},
		{"kind": "butterfly", "at": [1120, -380], "y": 14},
		{"kind": "path", "at": [850, 40], "surface": "yard", "width": 280, "depth": 60},
		{"kind": "path", "at": [1420, -60], "surface": "yard", "width": 200, "depth": 60},
		# The far bank and the school yard.
		{"slot": "bench", "at": [2250, -365], "y": 14},
		{"kind": "pinwheel", "at": [2130, -345], "y": 14},
		{"kind": "bunting", "at": [2720, -370], "y": 14},
		{"kind": "chalk", "style": "hopscotch", "at": [2600, 160], "rot": 90, "surface": "far"},
		{"kind": "chick", "at": [2480, -360], "y": 14},
		{"kind": "chalk", "style": "sun", "at": [3560, 200], "surface": "school"},
		{"kind": "chalkboard", "at": [3300, -390], "y": 14, "rot": 10},
		{"slot": "landmark", "style": "school", "at": [3920, -470], "y": 14, "anchor": "school"},
		{"slot": "tree", "at": [3300, -600], "y": 14, "size": 1.6},
		{"slot": "tree", "at": [4460, -560], "y": 14, "size": 1.7},
		# The school's own yard: a flower bed at each corner, a bench, hooks for the bags and a fence round the side.
		{"kind": "planter", "at": [3784, -352], "y": 14, "size": 0.62},
		{"kind": "planter", "at": [4056, -352], "y": 14, "size": 0.62},
		{"kind": "coat_rail", "at": [4250, -420], "y": 14, "rot": -8},
		{"kind": "fence", "from": [4350, -340], "to": [4560, -340], "y": 14},
		{"kind": "bunting", "at": [3560, -560], "y": 14, "rot": 4},
		{"kind": "pinwheel", "at": [3420, -350], "y": 14},
		{"kind": "book_pile", "at": [3390, -380], "y": 14},
		{"kind": "chick", "at": [3660, -350], "y": 14},
		{"kind": "chick", "at": [3610, -365], "y": 14, "size": 0.85},
		{"kind": "butterfly", "at": [4060, -370], "y": 14},
		{"kind": "chalk", "style": "hopscotch", "at": [3870, -160], "rot": -102, "surface": "school"},
		{"kind": "flowers", "at": [3480, -420], "y": 14, "size": 1.3},
		{"kind": "flowers", "at": [4330, -420], "y": 14, "size": 1.4},
		{"kind": "bush", "at": [3700, -640], "y": 14, "size": 1.2},
		{"kind": "bush", "at": [4180, -640], "y": 14, "size": 1.2},
		# A flower bed along each path.
		{"kind": "planter", "at": [-440, -352], "y": 14, "size": 1.1},
		{"kind": "flowers", "at": [420, -360], "y": 14, "size": 1.3},
		{"kind": "planter", "at": [1300, -352], "y": 14, "size": 1.1},
		{"kind": "flowers", "at": [1210, -365], "y": 14, "size": 1.2},
		{"kind": "planter", "at": [2390, -352], "y": 14, "size": 1.1},
		{"kind": "flowers", "at": [2900, -360], "y": 14, "size": 1.3},
		{"kind": "path", "at": [2230, -80], "surface": "far", "width": 260, "depth": 60},
		{"kind": "path", "at": [2800, 0], "surface": "far", "width": 240, "depth": 60},
		{"kind": "path", "at": [3420, 0], "surface": "school", "width": 340, "depth": 60},
		# Close by, out in the water: reeds the picture's edge cuts off.
		{"kind": "row", "of": {"kind": "reeds", "size": 1.5}, "from": [-700, 470], "to": [-380, 520], "count": 5, "y": -36},
		{"kind": "row", "of": {"kind": "reeds", "size": 1.6}, "from": [340, 480], "to": [620, 430], "count": 5, "y": -36},
		{"kind": "row", "of": {"kind": "reeds", "size": 1.5}, "from": [1500, 470], "to": [1760, 420], "count": 5, "y": -36},
		{"kind": "row", "of": {"kind": "reeds", "size": 1.6}, "from": [2900, 480], "to": [3120, 430], "count": 5, "y": -36},
		{"kind": "row", "of": {"kind": "reeds", "size": 1.5}, "from": [4100, 480], "to": [4420, 500], "count": 5, "y": -36},
		{"kind": "sail", "at": [0, 700], "y": -30, "from_x": -900, "to_x": 5000, "period": 150, "size": 1.6},
	],
	# The school far off, nearer each stage.
	"first-walk": [
		{"kind": "far_hill", "at": [60, -560], "y": -30, "haze": 0.3, "house": 0.27},
	],
	"hold-the-plank": [
		{"kind": "far_hill", "at": [330, -580], "y": -30, "haze": 0.22, "size": 1.1, "house": 0.31},
	],
	"hands-full": [
		{"kind": "far_hill", "at": [1180, -600], "y": -30, "haze": 0.12, "size": 1.2, "house": 0.36},
	],
	},
}
