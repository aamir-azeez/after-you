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
	{"kind": "crate", "at": [-286, 300], "surface": "south", "stack": true, "size": 1.0, "rot": -10},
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
	{"kind": "lantern", "at": [-142, -168], "surface": "court"},
	{"kind": "pot", "at": [50, -166], "surface": "court"},
	# A yard on the court's back banks: a crate stack and a barrel, a bench.
	{"kind": "crate", "at": [-160, -172], "surface": "court", "stack": true, "size": 1.0, "rot": 12},
	{"kind": "barrel", "at": [-130, -150], "surface": "court", "size": 1.0},
	{"kind": "bench", "at": [140, -165], "surface": "court", "size": 1.1, "rot": 90},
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
			# The harbour's front and left quay banks, kept low and plain.
			{"slot": "bank", "floor": "harbour", "edge": "front", "span": [0.0, 0.975], "depth": 46, "height": 6},
			{"slot": "bank", "floor": "harbour", "edge": "left", "span": [0.083, 0.917], "gap": 28, "depth": 28, "height": 12},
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
	{"kind": "rope_coil", "lean": true, "at": [-860, -352], "surface": "harbour", "size": 1.2},
	{"kind": "crate", "at": [-840, -462], "surface": "harbour", "size": 0.7, "rot": 20},
	{"kind": "lobster_pot", "at": [-735, -455], "surface": "harbour", "size": 0.6, "rot": 40},
	{"kind": "flowers", "at": [-645, -352], "surface": "harbour", "size": 0.5},
	{"kind": "flowers", "at": [-420, -352], "surface": "harbour", "size": 0.5},
	{"kind": "bush", "at": [-395, -468], "surface": "harbour", "size": 0.7},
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
	{"slot": "bank", "floor": "tower", "edge": "front", "span": [0.1, 0.9], "gap": 24, "depth": 28, "height": 12},
	{"slot": "trim", "style": "flowers", "floor": "tower", "edge": "front", "span": [0.1, 0.9], "spacing": 110, "size": 0.45},
]

## More bigger things at the floors' edges, large enough to read from the play
## camera (the court's and the south isle's yards are with their banks above):
## lamp posts and a bench. Each is placed by a floor's edge (content/dressing/placement.gd), on the back or side
## banks (the front edge stays low), so the lint's own rules keep it off the
## walking floors, the pieces and the crossings.
const LIVED_IN := [
	{"kind": "lamp_post", "floor": "court", "edge": "left", "along": 0.75, "size": 0.8},
	{"kind": "lamp_post", "floor": "rest-rock", "edge": "back", "along": 0.5, "size": 0.8},
	{"kind": "bench", "floor": "tower", "edge": "back", "along": 0.22, "size": 1.2},
]

## The shore, in the roomy floors' own cm: a sandy cove west of the harbour
## with a dock, boats on the water and a little life on the sand, and a few
## shore bits on the banks behind the other isles. Nothing sits in the water
## between floors, where the control links run (presentation/kit/control_links.gd
## keeps clear of every prop). Every prop stands on a bank (never on a walking
## floor), and the fireflies drift near the grass and tide pools too.
const SEASIDE := [
	# The cove: a sand bank, the water on it, the dock and the boats.
	{"slot": "bank", "style": "sand", "rect": [-1400, -330, -1002, 330], "surface": "harbour", "height": 5},
	{"kind": "rug", "at": [-1185, -30], "surface": "harbour", "width": 230, "depth": 330, "color": "5f9fb0"},
	{"kind": "dock", "at": [-1135, -110], "surface": "harbour", "rot": 0},
	{"kind": "boat", "at": [-1150, -30], "surface": "harbour", "rot": 6, "bob": true},
	{"kind": "buoy", "at": [-1372, -248], "surface": "harbour", "size": 0.9},
	{"kind": "barrel", "at": [-1330, -272], "surface": "harbour", "size": 0.8},
	{"kind": "crate", "at": [-1295, -292], "surface": "harbour", "size": 0.6, "rot": 14},
	{"kind": "driftwood", "at": [-1340, 245], "surface": "harbour", "rot": 30},
	{"kind": "shells", "size": 2.6, "at": [-1295, 232], "surface": "harbour"},
	{"kind": "gull", "at": [-1262, 262], "surface": "harbour", "rot": -50, "size": 1.8},
	{"kind": "beach_grass", "at": [-1380, -300], "surface": "harbour"},
	{"kind": "beach_grass", "at": [-1390, 290], "surface": "harbour", "size": 1.1},
	# The harbour's back bank and its front quay.
	{"kind": "washing_line", "at": [-790, -405], "surface": "harbour", "size": 0.9},
	{"kind": "net_rack", "at": [-560, -400], "surface": "harbour", "size": 0.9},
	{"kind": "beach_grass", "at": [-1000, -480], "surface": "harbour"},
	{"kind": "buoy", "at": [-905, 346], "surface": "harbour", "size": 0.85},
	{"kind": "driftwood", "at": [-480, 346], "surface": "harbour", "rot": 8},
	# North isle's back bank.
	{"kind": "tide_pool", "at": [215, -955], "surface": "north"},
	{"kind": "beach_grass", "at": [300, -985], "surface": "north", "size": 0.85},
	{"kind": "driftwood", "at": [400, -935], "surface": "north", "rot": 15},
	# The tower isle: the keeper's cottage, nets and washing behind.
	{"kind": "cottage", "at": [1480, -500], "surface": "tower", "width": 150, "depth": 100},
	{"kind": "net_rack", "at": [1600, -420], "surface": "tower", "size": 0.9},
	{"kind": "washing_line", "at": [1500, -580], "surface": "tower", "size": 0.9},
	{"kind": "beach_grass", "at": [1960, -590], "surface": "tower", "size": 0.9},
	{"kind": "buoy", "at": [1700, -400], "surface": "tower", "size": 0.8},
	# The south isle's far side.
	{"kind": "beach_grass", "at": [-200, 600], "surface": "south"},
]

## Big things set on the walking floors themselves, each in a dead corner no
## route, piece or pip needs (prop spec "nook": true, presentation/kit/prop_rules.gd
## nook_fits(): on its own floor, in a corner, NOOK_CLEAR from every crossing,
## control, goal and start on every stage it is dressed for). They are in the
## floors' own cm, and read at the play camera: a beached boat, a rope coil
## and lobster pots, a crate stack and barrel, a pot and a fern in the court.
const NOOKS := [
	# The harbour's front corner by the bridge: a beached boat and a pot.
	{"kind": "boat", "at": [-440, 282], "surface": "harbour", "rot": -8, "size": 1.2, "nook": true},
	{"kind": "lobster_pot", "at": [-392, 236], "surface": "harbour", "rot": 35, "size": 1.3, "nook": true},
	# The north isle's front corner: fishing gear.
	{"kind": "crate", "at": [505, -475], "surface": "north", "size": 1.8, "rot": 20, "nook": true},
	{"kind": "lobster_pot", "at": [440, -480], "surface": "north", "rot": 80, "size": 1.3, "nook": true},
	{"kind": "lobster_pot", "at": [520, -530], "surface": "north", "rot": 12, "size": 1.3, "nook": true},
	# The south isle's back corner: a stack of crates and a barrel.
	{"kind": "crate", "at": [510, 480], "surface": "south", "stack": true, "size": 1.5, "rot": 10, "nook": true},
	{"kind": "barrel", "at": [455, 500], "surface": "south", "size": 1.7, "nook": true},
	# The tower isle's front corner: a beached boat, a pot and a heap of shells.
	{"kind": "boat", "at": [1385, 262], "surface": "tower", "rot": 8, "size": 1.25, "nook": true},
	{"kind": "lobster_pot", "at": [1300, 214], "surface": "tower", "rot": 70, "size": 1.2, "nook": true},
	{"kind": "shells", "at": [1425, 195], "surface": "tower", "size": 4.0},
]

## The court's back corner: a big pot and a flowering bush. On the stage with
## the goal by the back wall it takes the other corner.
const COURT_LEFT := [
	{"kind": "pot", "at": [-115, -195], "surface": "court", "size": 2.4, "nook": true},
	{"kind": "fern", "at": [-45, -185], "surface": "court", "size": 2.0, "nook": true},
]
const COURT_RIGHT := [
	{"kind": "pot", "at": [545, -195], "surface": "court", "size": 2.4, "nook": true},
	{"kind": "fern", "at": [475, -185], "surface": "court", "size": 2.0, "nook": true},
]

## The tower isle's back corner, on the stages whose pieces leave it free.
const TOWER_BACK := [
	{"kind": "crate", "at": [1320, -280], "surface": "tower", "size": 1.8, "rot": 14, "nook": true},
]

static var DATA: Dictionary = {
	"look": BASE.look,
	"ground": BASE.ground,
	"bridges": BASE.bridges,
	"fireflies": BASE.fireflies,
	# Lamp-high lights hung over the floors people play on (island_world.gd _build_fireflies), three each.
	"firefly_air": [
		{"surface": "harbour", "at": [-700, 60], "y": 125},
		{"surface": "court", "at": [260, -40], "y": 125},
		{"surface": "north", "at": [220, -650], "y": 125},
		{"surface": "south", "at": [200, 690], "y": 125},
		{"surface": "rest-rock", "at": [910, 0], "y": 125},
		{"surface": "tower", "at": [1600, 90], "y": 125},
	],
	"picks": {"bank": "moss", "mirror": "stone_pillar"},
	# Chest high: the lamps, mirrors and receivers stand a little over a pip, so the holders stay low.
	"beam_height": 1.2,
	"edging": BASE.edging,
	"edged": BASE.edged,
	"camera": {"follow": {"size": 7.6, "axes": "xz", "lift": 1.0, "inset": [5.0, 1.6], "zoom": [0.75, 1.6], "pan": [1.0, 0.7]}},
	"props": {
		"*": Catalog.room(BASE.props["*"] + NORTH + SOUTH + TOWER + COURT_BACK) + ROOMY + LIVED_IN + SEASIDE + NOOKS,
		"borrowed-light": COURT_LEFT,
		"missing-piece": COURT_RIGHT,
		"two-promises": COURT_LEFT,
		"after-the-first-bell": COURT_LEFT,
		"what-carried-you": COURT_LEFT + TOWER_BACK,
		"a-welcome-left-on": COURT_LEFT + TOWER_BACK,
	},
}
