extends RefCounted
## The Sleeping Lighthouse on the shared journey world: its golden hour, with every isle
## dressed on every stage (the journey keeps all six isles in view from the
## start) and the camera following the live pip across the isles and in depth.


## Laid at the first isle sizes; DATA spreads them to the roomy floors
## (core/journey/sleeping_lighthouse_v3_catalog.gd room()).
const NORTH := [
	{"kind": "bank", "rect": [-260, -590, 155, -500], "surface": "north", "height": 12, "top": "8fa56c"},
	{"kind": "pine", "at": [-190, -555], "surface": "north", "size": 0.85},
	{"kind": "lantern", "at": [-60, -540], "surface": "north"},
	{"kind": "pine", "at": [90, -548], "surface": "north", "size": 0.75},
]
const SOUTH := [
	{"kind": "bank", "rect": [-320, 240, -250, 500], "surface": "south", "height": 12, "top": "8fa56c"},
	{"kind": "bank", "rect": [-250, 500, -40, 530], "surface": "south", "height": 6, "top": "8fa56c"},
	{"kind": "bench", "at": [-288, 380], "surface": "south", "rot": 90},
	{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [-215, 520], "to": [-75, 520], "count": 2, "surface": "south", "y": 6},
]
const TOWER := [
	{"kind": "bank", "rect": [440, -340, 860, -180], "surface": "tower", "height": 12, "top": "8fa56c"},
	{"kind": "bank", "rect": [850, -180, 930, 180], "surface": "tower", "height": 12, "top": "8fa56c"},
	{"kind": "tower", "at": [760, -275], "surface": "tower", "size": 0.85},
	{"kind": "lantern", "at": [520, -222], "surface": "tower"},
	{"kind": "rock", "at": [620, -225], "surface": "tower"},
	{"kind": "crate", "at": [905, 40], "surface": "tower", "stack": true},
]

const COURT_BACK := [
	{"kind": "bank", "rect": [-260, -200, -118, -130], "surface": "court", "height": 10, "top": "8fa56c"},
	{"kind": "bank", "rect": [12, -200, 155, -130], "surface": "court", "height": 10, "top": "8fa56c"},
	{"kind": "bush", "at": [-205, -172], "surface": "court", "size": 0.8},
	{"kind": "lantern", "at": [-142, -168], "surface": "court"},
	{"kind": "pot", "at": [50, -166], "surface": "court"},
	{"kind": "bush", "at": [115, -172], "surface": "court", "size": 0.75},
]

const BASE := {
	"look": "golden",
	"ground": {"*": "harbour"},
	"bridges": "timber",
	"fireflies": 44,
	# Mossy banks, and the court's front lip grown along its edge
	# (content/dressing/placement.gd).
	"picks": {"bank": "moss"},
	"edging": {"front": [{"slot": "bank", "depth": 28, "height": 6}, {"slot": "trim", "spacing": 65, "size": 0.45}]},
	"edged": {"court": ["front"]},
	"props": {
		"*": [
			# The harbour: a quay bank behind (the cove's water, dock and boats are SEASIDE's).
			{"kind": "bank", "rect": [-860, -270, -615, -180], "surface": "harbour", "height": 12, "top": "8fa56c"},
			{"kind": "bank", "rect": [-505, -270, -440, -180], "surface": "harbour", "height": 12, "top": "8fa56c"},
			{"kind": "lantern", "at": [-800, -228], "surface": "harbour"},
			{"kind": "crate", "at": [-720, -232], "surface": "harbour", "stack": true},
			{"kind": "pot", "at": [-655, -226], "surface": "harbour"},
			{"kind": "lamp_post", "at": [-478, -228], "surface": "harbour", "size": 0.8},
			# A working quay: bollards along the harbour's front lip, lobster
			# pots and a crate on a quay edge by the boats, on its top.
			{"slot": "bank", "floor": "harbour", "edge": "front", "span": [0.0, 0.975], "depth": 46, "height": 6},
			{"slot": "trim", "style": "bollards", "floor": "harbour", "edge": "front", "span": [0.0, 0.975], "spacing": 78, "size": 0.55},
			{"slot": "bank", "floor": "harbour", "edge": "left", "span": [0.083, 0.917], "gap": 28, "depth": 28, "height": 12},
			{"kind": "lobster_pot", "floor": "harbour", "edge": "left", "along": 0.306, "size": 0.55, "rot": 70},
			{"kind": "lobster_pot", "floor": "harbour", "edge": "left", "along": 0.528, "size": 0.5, "rot": 105},
			{"kind": "crate", "floor": "harbour", "edge": "left", "along": 0.764, "size": 0.6, "rot": 12},
			# The court: a flower lip in front, cut around the south crossing on
			# the stages that have it.
		],
		# Until the north island appears, the court has planting along its back.
		"borrowed-light": COURT_BACK,
		"missing-piece": NORTH,
		"two-promises": NORTH + SOUTH,
		"what-carried-you": NORTH + SOUTH + TOWER,
		"after-the-first-bell": NORTH + SOUTH + TOWER,
		"a-welcome-left-on": NORTH + SOUTH + TOWER,
	},
}

const Catalog = preload("res://core/journey/sleeping_lighthouse_v3_catalog.gd")

## The roomy floors have three times the area they had, so they are dressed
## fuller. Every prop below is in the roomy floors' own cm, on a bank behind or
## beside a floor (never on the walking floor) or placed by a floor's edge.
const ROOMY := [
	# The harbour quay: barrels, coils and creels along the back bank.
	{"kind": "barrel", "at": [-968, -352], "surface": "harbour", "size": 0.9},
	{"kind": "barrel", "at": [-940, -452], "surface": "harbour"},
	{"kind": "rope_coil", "at": [-860, -352], "surface": "harbour", "size": 1.2},
	{"kind": "crate", "at": [-840, -462], "surface": "harbour", "size": 0.7, "rot": 20},
	{"kind": "lobster_pot", "at": [-735, -455], "surface": "harbour", "size": 0.6, "rot": 40},
	{"kind": "flowers", "at": [-645, -352], "surface": "harbour", "size": 0.5},
	{"kind": "flowers", "at": [-420, -352], "surface": "harbour", "size": 0.5},
	{"kind": "bush", "at": [-395, -468], "surface": "harbour", "size": 0.7},
	{"kind": "bollard", "floor": "harbour", "edge": "front", "along": 0.5, "size": 0.8},
	{"kind": "rope_coil", "floor": "harbour", "edge": "front", "along": 0.22, "size": 1.0},
	{"kind": "barrel", "floor": "harbour", "edge": "front", "along": 0.72, "size": 0.8},
	# Banks with flowers along the sides that face a neighbour, cut around every bridge.
	{"slot": "bank", "floor": "court", "edge": "left", "span": [0.08, 0.92], "gap": 24, "depth": 28, "height": 6},
	{"slot": "trim", "style": "flowers", "floor": "court", "edge": "left", "span": [0.08, 0.92], "spacing": 80, "size": 0.45},
	{"slot": "bank", "floor": "court", "edge": "right", "span": [0.08, 0.92], "gap": 24, "depth": 28, "height": 6},
	{"slot": "trim", "style": "flowers", "floor": "court", "edge": "right", "span": [0.08, 0.92], "spacing": 80, "size": 0.45},
	{"slot": "bank", "floor": "tower", "edge": "left", "span": [0.08, 0.92], "gap": 24, "depth": 28, "height": 12},
	{"slot": "trim", "style": "flowers", "floor": "tower", "edge": "left", "span": [0.08, 0.92], "spacing": 100, "size": 0.45},
	{"slot": "bank", "floor": "harbour", "edge": "right", "span": [0.08, 0.92], "gap": 24, "depth": 28, "height": 12},
	{"slot": "trim", "style": "flowers", "floor": "harbour", "edge": "right", "span": [0.08, 0.92], "spacing": 100, "size": 0.45},
	{"kind": "lantern", "floor": "harbour", "edge": "left", "along": 0.1},
	{"kind": "barrel", "floor": "harbour", "edge": "left", "along": 0.9, "size": 0.85},
	{"kind": "lantern", "floor": "north", "edge": "left", "along": 0.3},
	{"kind": "pot", "floor": "north", "edge": "left", "along": 0.75},
	{"kind": "lamp_post", "floor": "tower", "edge": "left", "along": 0.15, "size": 0.8},
	{"kind": "pot", "floor": "tower", "edge": "front", "along": 0.2},
	{"kind": "bench", "floor": "south", "edge": "front", "along": 0.35},
	{"kind": "fern", "floor": "south", "edge": "front", "along": 0.8},
	# The court: a fern at each side.
	{"kind": "fern", "floor": "court", "edge": "left", "along": 0.2, "out": 20},
	{"kind": "fern", "floor": "court", "edge": "right", "along": 0.85, "out": 20},
	# The north isle: a garden along its back bank and a hedge down each side.
	{"kind": "bush", "at": [-110, -948], "surface": "north", "size": 0.8},
	{"kind": "flowers", "at": [60, -950], "surface": "north", "size": 0.5},
	{"kind": "bush", "at": [290, -952], "surface": "north", "size": 0.75},
	{"kind": "rock", "at": [345, -944], "surface": "north", "size": 0.7},
	{"kind": "flowers", "at": [520, -944], "surface": "north", "size": 0.5},
	{"slot": "bank", "floor": "north", "edge": "left", "span": [0.1, 0.9], "gap": 24, "depth": 28, "height": 12},
	{"slot": "trim", "style": "flowers", "floor": "north", "edge": "left", "span": [0.1, 0.9], "spacing": 90, "size": 0.45},
	{"slot": "bank", "floor": "north", "edge": "right", "span": [0.1, 0.9], "gap": 24, "depth": 28, "height": 12},
	{"kind": "bench", "floor": "north", "edge": "right", "along": 0.5, "rot": 270},
	# The south isle: its left bank kept as a little garden, flowers along the far side.
	{"kind": "bush", "at": [-198, 520], "surface": "south", "size": 0.7},
	{"kind": "lantern", "at": [-196, 800], "surface": "south"},
	{"kind": "flowers", "at": [-197, 860], "surface": "south", "size": 0.45},
	{"kind": "bush", "at": [-60, 918], "surface": "south", "size": 0.7},
	{"slot": "bank", "floor": "south", "edge": "right", "span": [0.1, 0.9], "gap": 24, "depth": 28, "height": 12},
	{"kind": "pot", "floor": "south", "edge": "right", "along": 0.3},
	{"kind": "lantern", "floor": "south", "edge": "right", "along": 0.75},
	# Rest Rock: a few stones and shells, nothing to climb over.
	{"kind": "rock", "floor": "rest-rock", "edge": "back", "along": 0.3, "size": 0.8, "moss": true},
	{"kind": "tuft", "floor": "rest-rock", "edge": "front", "along": 0.25},
	# The tower isle: pines and a garden on the big bank behind it, creels by the right bank.
	{"kind": "pine", "at": [1340, -560], "surface": "tower", "size": 0.9},
	{"kind": "pine", "at": [1960, -575], "surface": "tower", "size": 0.75},
	{"kind": "bush", "at": [1620, -560], "surface": "tower", "size": 0.8},
	{"kind": "flowers", "at": [1470, -480], "surface": "tower", "size": 0.5},
	{"kind": "flowers", "at": [1700, -470], "surface": "tower", "size": 0.5},
	{"kind": "signpost", "at": [1300, -370], "surface": "tower", "size": 0.8, "rot": 20},
	{"kind": "barrel", "at": [2020, -140], "surface": "tower", "size": 0.9},
	{"kind": "rope_coil", "at": [2030, -250], "surface": "tower", "size": 1.1},
	{"kind": "lobster_pot", "at": [2028, 210], "surface": "tower", "size": 0.6, "rot": 100},
	{"slot": "bank", "floor": "tower", "edge": "front", "span": [0.1, 0.9], "gap": 24, "depth": 28, "height": 12},
	{"slot": "trim", "style": "flowers", "floor": "tower", "edge": "front", "span": [0.1, 0.9], "spacing": 110, "size": 0.45},
]

## The shore, in the roomy floors' own cm: a sandy cove west of the harbour
## with a dock, boats on the water and a little life on the sand; beach strips
## on Rest Rock and below the tower's isle; shells, grass, gulls and crabs on
## the banks. The beach banks stop within 5 cm of their floor's edge (so they are
## not stretched out to it, which would put their faces in the quay bank's). Every prop stands on a bank (never on a walking floor), and the
## fireflies drift near the grass and tide pools too.
const SEASIDE := [
	# The cove: a sand bank, the water on it, the dock and the boats.
	{"slot": "bank", "style": "sand", "rect": [-1400, -330, -1002, 330], "surface": "harbour", "height": 5},
	{"kind": "rug", "at": [-1230, 0], "surface": "harbour", "width": 220, "depth": 360, "color": "5f9fb0"},
	{"kind": "dock", "at": [-1175, -70], "surface": "harbour", "rot": 0},
	{"kind": "boat", "at": [-1195, 80], "surface": "harbour", "rot": 6, "bob": true},
	{"kind": "boat", "at": [-1275, -150], "surface": "harbour", "rot": -14, "size": 0.8, "bob": true},
	{"kind": "boat", "at": [-1165, -265], "surface": "harbour", "rot": 28, "size": 0.85},
	{"kind": "buoy", "at": [-1372, -248], "surface": "harbour", "size": 0.9},
	{"kind": "buoy", "at": [-1128, 232], "surface": "harbour"},
	{"kind": "buoy", "at": [-1355, 210], "surface": "harbour", "size": 0.8},
	{"kind": "net_rack", "at": [-1378, 40], "surface": "harbour", "rot": 90, "size": 0.9},
	{"kind": "net_rack", "at": [-1085, -280], "surface": "harbour", "rot": 0, "size": 0.9},
	{"kind": "lobster_pot", "at": [-1385, 130], "surface": "harbour", "size": 0.6, "rot": 20},
	{"kind": "lobster_pot", "at": [-1385, 262], "surface": "harbour", "size": 0.55, "rot": 75},
	{"kind": "barrel", "at": [-1330, -272], "surface": "harbour", "size": 0.8},
	{"kind": "crate", "at": [-1295, -292], "surface": "harbour", "size": 0.6, "rot": 14},
	{"kind": "rope_coil", "at": [-1098, 198], "surface": "harbour", "size": 1.1},
	{"kind": "fishing_rod", "at": [-1150, 215], "surface": "harbour", "rot": 0, "size": 0.9},
	{"kind": "driftwood", "at": [-1340, 245], "surface": "harbour", "rot": 30},
	{"kind": "driftwood", "at": [-1135, -298], "surface": "harbour", "rot": -22, "size": 0.9},
	{"kind": "driftwood", "at": [-1384, -40], "surface": "harbour", "rot": 100, "size": 0.8},
	{"kind": "shells", "size": 2.6, "at": [-1295, 232], "surface": "harbour"},
	{"kind": "shells", "size": 2.6, "at": [-1190, 262], "surface": "harbour"},
	{"kind": "shells", "size": 2.6, "at": [-1372, -217], "surface": "harbour"},
	{"kind": "shells", "size": 2.6, "at": [-1093, 158], "surface": "harbour"},
	{"kind": "starfish", "at": [-1322, 205], "surface": "harbour"},
	{"kind": "starfish", "at": [-1104, -178], "surface": "harbour", "rot": 40},
	{"kind": "starfish", "at": [-1380, 190], "surface": "harbour", "rot": 15, "size": 0.8},
	{"kind": "crab", "at": [-1352, 150], "surface": "harbour", "rot": 200},
	{"kind": "crab", "at": [-1120, -243], "surface": "harbour", "rot": 60, "size": 0.9},
	{"kind": "gull", "at": [-1388, -232], "surface": "harbour", "rot": 30},
	{"kind": "gull", "at": [-1262, 262], "surface": "harbour", "rot": -50, "size": 0.9},
	{"kind": "tide_pool", "at": [-1245, -282], "surface": "harbour"},
	{"kind": "tide_pool", "at": [-1255, 295], "surface": "harbour", "size": 0.85},
	{"kind": "beach_grass", "at": [-1380, -300], "surface": "harbour"},
	{"kind": "beach_grass", "at": [-1388, 90], "surface": "harbour", "size": 0.85},
	{"kind": "beach_grass", "at": [-1390, 290], "surface": "harbour", "size": 1.1},
	{"kind": "beach_grass", "at": [-1075, 300], "surface": "harbour", "size": 0.9},
	{"kind": "beach_grass", "at": [-1070, -230], "surface": "harbour"},
	# The harbour's back bank and its front quay.
	{"kind": "washing_line", "at": [-790, -405], "surface": "harbour", "size": 0.9},
	{"kind": "buoy", "at": [-905, -412], "surface": "harbour", "size": 0.9},
	{"kind": "net_rack", "at": [-560, -400], "surface": "harbour", "size": 0.9},
	{"kind": "gull", "at": [-700, -350], "surface": "harbour", "rot": 200},
	{"kind": "beach_grass", "at": [-1000, -480], "surface": "harbour"},
	{"kind": "beach_grass", "at": [-600, -470], "surface": "harbour", "size": 0.9},
	{"kind": "gull", "at": [-760, 348], "surface": "harbour", "rot": 120},
	{"kind": "buoy", "at": [-905, 346], "surface": "harbour", "size": 0.85},
	{"kind": "shells", "size": 2.6, "at": [-620, 346], "surface": "harbour"},
	{"kind": "beach_grass", "at": [-1020, 350], "surface": "harbour"},
	{"kind": "driftwood", "at": [-480, 346], "surface": "harbour", "rot": 8},
	# North isle's back bank.
	{"kind": "tide_pool", "at": [215, -955], "surface": "north"},
	{"kind": "starfish", "at": [262, -940], "surface": "north", "rot": 30},
	{"kind": "crab", "at": [80, -925], "surface": "north", "rot": 250, "size": 0.9},
	{"kind": "gull", "at": [430, -960], "surface": "north", "rot": 210},
	{"kind": "beach_grass", "at": [-20, -975], "surface": "north"},
	{"kind": "beach_grass", "at": [300, -985], "surface": "north", "size": 0.85},
	{"kind": "beach_grass", "at": [525, -985], "surface": "north"},
	{"kind": "driftwood", "at": [400, -935], "surface": "north", "rot": 15},
	{"kind": "buoy", "at": [-130, -985], "surface": "north", "size": 0.85},
	# Rest Rock: a beach strip front and back, a tide pool and a few stones.
	{"slot": "bank", "style": "sand", "rect": [760, 220, 1060, 310], "surface": "rest-rock", "height": 6},
	{"slot": "bank", "style": "sand", "rect": [760, -310, 1060, -220], "surface": "rest-rock", "height": 6},
	{"kind": "tide_pool", "at": [900, 270], "surface": "rest-rock"},
	{"kind": "starfish", "at": [960, 250], "surface": "rest-rock", "rot": 20},
	{"kind": "crab", "at": [838, 260], "surface": "rest-rock", "rot": 150},
	{"kind": "shells", "size": 2.6, "at": [1010, 285], "surface": "rest-rock"},
	{"kind": "buoy", "at": [790, 295], "surface": "rest-rock", "size": 0.8},
	{"kind": "gull", "at": [880, -275], "surface": "rest-rock", "rot": 190},
	{"kind": "rock", "at": [980, -280], "surface": "rest-rock", "size": 0.8},
	{"kind": "rock", "at": [1030, -255], "surface": "rest-rock", "size": 0.55},
	{"kind": "beach_grass", "at": [780, -285], "surface": "rest-rock"},
	{"kind": "driftwood", "at": [800, 245], "surface": "rest-rock", "rot": -15, "size": 0.8},
	# The tower isle: a beach below it, and the keeper's cottage, nets and washing behind.
	{"slot": "bank", "style": "sand", "rect": [1260, 326, 1980, 480], "surface": "tower", "height": 6},
	{"kind": "boat", "at": [1500, 430], "surface": "tower", "rot": 175, "size": 0.9},
	{"kind": "net_rack", "at": [1700, 420], "surface": "tower", "size": 0.9},
	{"kind": "barrel", "at": [1760, 450], "surface": "tower", "size": 0.8},
	{"kind": "buoy", "at": [1420, 452], "surface": "tower", "size": 0.9},
	{"kind": "buoy", "at": [1880, 445], "surface": "tower"},
	{"kind": "shells", "size": 2.6, "at": [1600, 410], "surface": "tower"},
	{"kind": "shells", "size": 2.6, "at": [1820, 405], "surface": "tower"},
	{"kind": "starfish", "at": [1350, 410], "surface": "tower", "rot": 33},
	{"kind": "crab", "at": [1640, 455], "surface": "tower", "rot": 80},
	{"kind": "gull", "at": [1560, 455], "surface": "tower", "rot": 170},
	{"kind": "gull", "at": [1940, 420], "surface": "tower", "rot": 200, "size": 0.9},
	{"kind": "tide_pool", "at": [1960, 440], "surface": "tower", "size": 0.8},
	{"kind": "driftwood", "at": [1300, 440], "surface": "tower", "rot": 20},
	{"kind": "beach_grass", "at": [1275, 465], "surface": "tower"},
	{"kind": "beach_grass", "at": [1960, 395], "surface": "tower", "size": 0.9},
	{"kind": "cottage", "at": [1480, -500], "surface": "tower", "width": 150, "depth": 100},
	{"kind": "net_rack", "at": [1600, -420], "surface": "tower", "size": 0.9},
	{"kind": "washing_line", "at": [1500, -580], "surface": "tower", "size": 0.9},
	{"kind": "gull", "at": [1880, -430], "surface": "tower", "rot": 190},
	{"kind": "beach_grass", "at": [1260, -590], "surface": "tower"},
	{"kind": "beach_grass", "at": [1960, -590], "surface": "tower", "size": 0.9},
	{"kind": "buoy", "at": [1700, -400], "surface": "tower", "size": 0.8},
	# The south isle's far side.
	{"kind": "beach_grass", "at": [-200, 600], "surface": "south"},
	{"kind": "gull", "at": [-195, 700], "surface": "south", "rot": 90},
	{"kind": "shells", "size": 2.6, "at": [60, 915], "surface": "south"},
	{"kind": "buoy", "at": [150, 915], "surface": "south", "size": 0.8},
]

## Light touches on the walking floors themselves: low bits (tufts, shells,
## starfish) laid just inside each floor's edges, off the walking lines and the
## pieces by the dressing lint's own rules (content/dressing/placement.gd,
## prop slot "scatter"). To change the look, swap the style; to add or drop a
## floor, edit FLOORS.
const FLOORS := ["harbour", "court", "north", "south", "rest-rock", "tower"]
static func _inside() -> Array:
	var laid: Array = []
	for floor_id: String in FLOORS:
		laid.append_array([
			{"slot": "scatter", "style": "tufts", "floor": floor_id, "edge": "back", "out": -16, "span": [0.04, 0.96], "spacing": 120, "vary": true},
			{"slot": "scatter", "style": "tufts", "floor": floor_id, "edge": "left", "out": -16, "span": [0.04, 0.96], "spacing": 150, "vary": true},
			{"slot": "scatter", "style": "shells", "floor": floor_id, "edge": "front", "out": -20, "span": [0.2, 0.8], "spacing": 220, "vary": true},
			{"slot": "scatter", "style": "starfish", "floor": floor_id, "edge": "right", "out": -30, "span": [0.2, 0.8], "spacing": 330, "vary": true},
		])
	return laid

static var DATA: Dictionary = {
	"look": BASE.look,
	"ground": BASE.ground,
	"bridges": BASE.bridges,
	"fireflies": BASE.fireflies,
	"picks": {"bank": "moss", "mirror": "stone_pillar"},
	# Chest high: the lamps, mirrors and receivers stand a little over a pip, so the holders stay low.
	"beam_height": 1.2,
	"edging": BASE.edging,
	"edged": BASE.edged,
	"camera": {"follow": {"size": 7.6, "axes": "xz", "lift": 1.0, "inset": [5.0, 1.6], "zoom": [0.75, 1.6], "pan": [1.0, 0.7]}},
	"props": {"*": Catalog.room(BASE.props["*"] + NORTH + SOUTH + TOWER + COURT_BACK) + ROOMY + SEASIDE + _inside()},
}
