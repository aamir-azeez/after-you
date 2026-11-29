extends RefCounted
## The Sleeping Lighthouse, version 3, on the shared journey world: version
## 1's golden hour (content/dressing/sleeping_lighthouse.gd), with every isle
## dressed on every stage (the journey keeps all six isles in view from the
## start) and the camera following the live pip across the isles and in depth.

const V1 = preload("res://content/dressing/sleeping_lighthouse.gd")

## The isles moved out (core/journey/sleeping_lighthouse_v3_catalog.gd ISLES):
## north 80 cm north, south 80 cm south and the tower 180 cm east, so the
## props that stand on them moved with them. Versions 1 and 2 keep V1's.
const NORTH := [
	{"kind": "bank", "rect": [-260, -670, 160, -580], "surface": "north", "height": 12, "top": "8fa56c"},
	{"kind": "pine", "at": [-190, -635], "surface": "north", "size": 0.85},
	{"kind": "lantern", "at": [-60, -620], "surface": "north"},
	{"kind": "pine", "at": [90, -628], "surface": "north", "size": 0.75},
]
const SOUTH := [
	{"kind": "bank", "rect": [-320, 320, -250, 580], "surface": "south", "height": 12, "top": "8fa56c"},
	{"kind": "bank", "rect": [-250, 580, -40, 610], "surface": "south", "height": 6, "top": "8fa56c"},
	{"kind": "bench", "at": [-288, 460], "surface": "south", "rot": 90},
	{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [-215, 600], "to": [-75, 600], "count": 2, "surface": "south", "y": 6},
]
const TOWER := [
	{"kind": "bank", "rect": [620, -340, 1040, -180], "surface": "tower", "height": 12, "top": "8fa56c"},
	{"kind": "bank", "rect": [1030, -180, 1110, 180], "surface": "tower", "height": 12, "top": "8fa56c"},
	{"kind": "tower", "at": [940, -275], "surface": "tower", "size": 0.85},
	{"kind": "lantern", "at": [700, -222], "surface": "tower"},
	{"kind": "rock", "at": [800, -225], "surface": "tower"},
	{"kind": "crate", "at": [1085, 40], "surface": "tower", "stack": true},
]

const DATA := {
	"look": V1.DATA.look,
	"ground": V1.DATA.ground,
	"bridges": V1.DATA.bridges,
	"fireflies": V1.DATA.fireflies,
	"picks": V1.DATA.picks,
	"edging": V1.DATA.edging,
	"edged": V1.DATA.edged,
	"camera": {"follow": {"size": 5.8, "axes": "xz", "lift": 1.0, "inset": [5.0, 1.6], "zoom": [0.75, 1.6], "pan": [1.0, 0.7], "from": [6.0, 12.0, 20.0]}},
	"props": {"*": V1.DATA.props["*"] + NORTH + SOUTH + TOWER},
}
