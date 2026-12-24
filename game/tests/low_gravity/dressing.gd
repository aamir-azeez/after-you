extends RefCounted
## The low gravity test level's scenery: a garden on floating rocks, its cottage and orchard on the left, a rocket on the
## lookout. Every solid prop gives its circles as [dx, dz, radius, top] cm (a fifth 1: a canopy, stood on from above
## only), the one place the simulation reads how tall it is (core/solid_footprint.gd).

## The cottage's roof, walked like a stair: its ridge runs back to front, 20 cm lower every 20 cm out.
static func _roof(ridge: int) -> Array:
	var found: Array = []
	for column in range(-3, 4):
		for row in range(-1, 2): found.append([column * 21, row * 36 + 2, 20, ridge - absi(column) * 18])
	return found

static var PROPS := [
	# The playground: the cottage on its porch, the climb to its roof, the trees and the lamp.
	{"kind": "cottage", "at": [-860, -110], "surface": "porch", "width": 160, "depth": 110, "size": 0.85, "solid": _roof(166)},
	{"kind": "barrel", "at": [-1040, 10], "surface": "porch", "size": 1.5, "solid": [[0, 0, 21, 44]]},
	{"kind": "lamp_post", "at": [-1050, 130], "surface": "yard", "solid": [[0, 0, 9, 146]]},
	{"kind": "tree", "at": [-1040, 420], "surface": "yard", "size": 0.95, "solid": [[0, 0, 8, 70], [0, 0, 36, 150, 1]]},
	{"kind": "tree", "at": [-640, 440], "surface": "yard", "size": 0.9, "variant": 1, "solid": [[0, 0, 8, 70], [0, 0, 34, 142, 1]]},
	{"kind": "crate", "at": [-540, 380], "surface": "yard", "size": 1.4, "rot": 12, "solid": [[0, 0, 24, 45]]},
	{"kind": "bush", "at": [-1070, 235], "surface": "yard", "size": 1.0, "solid": [[0, 0, 26, 40]]},
	{"kind": "rock", "at": [-745, 462], "surface": "yard", "size": 0.8, "moss": true, "solid": [[0, 0, 20, 15]]},
	# Near the cliff everything is low.
	{"kind": "bench", "at": [-330, 95], "surface": "yard", "solid": [[-28, 0, 14, 27], [0, 0, 14, 27], [28, 0, 14, 27]]},
	{"kind": "rock", "at": [-250, 420], "surface": "yard", "size": 1.4, "moss": true, "solid": [[0, 0, 36, 26]]},
	{"kind": "bush", "at": [-385, 446], "surface": "yard", "size": 0.9, "solid": [[0, 0, 24, 36]]},
	{"kind": "pot", "at": [-215, 88], "surface": "yard", "size": 1.3, "solid": [[0, 0, 14, 26]]},
	{"kind": "pot", "at": [62, 445], "surface": "yard", "size": 1.4, "solid": [[0, 0, 15, 28]]},
	{"kind": "crate", "at": [30, -215], "surface": "shelf", "size": 1.2, "rot": 20, "solid": [[0, 0, 21, 38]]},
	{"kind": "bush", "at": [-105, -225], "surface": "shelf", "size": 0.9, "solid": [[0, 0, 24, 36]]},
	{"kind": "rock", "at": [226, -222], "surface": "shelf", "size": 1.1, "moss": true, "solid": [[0, 0, 28, 20]]},
	{"kind": "lamp_post", "at": [540, -225], "surface": "lookout", "solid": [[0, 0, 9, 146]]},
	{"kind": "barrel", "at": [870, -225], "surface": "lookout", "size": 1.3, "solid": [[0, 0, 19, 38]]},
	{"kind": "crate", "at": [600, -215], "surface": "lookout", "size": 1.3, "rot": -14, "solid": [[0, 0, 22, 42]]},
	{"kind": "bush", "at": [1084, 60], "surface": "lookout", "size": 1.0, "solid": [[0, 0, 26, 40]]},
	{"kind": "rock", "at": [700, 122], "surface": "lookout", "size": 1.0, "moss": true, "solid": [[0, 0, 26, 18]]},
	# On the ground, walked over.
	{"kind": "path", "at": [-860, 30], "surface": "porch", "width": 70, "depth": 56},
	{"kind": "path", "at": [-700, 200], "surface": "yard", "width": 240, "depth": 80},
	{"kind": "path", "at": [-400, 215], "surface": "yard", "width": 240, "depth": 80},
	{"kind": "path", "at": [-60, 170], "surface": "yard", "width": 230, "depth": 84},
	{"kind": "path", "at": [130, -110], "surface": "shelf", "width": 180, "depth": 80},
	{"kind": "path", "at": [680, -40], "surface": "lookout", "width": 170, "depth": 90},
	{"kind": "path", "at": [920, -40], "surface": "lookout", "width": 150, "depth": 70},
	{"kind": "flowers", "at": [-960, 90], "surface": "yard", "size": 0.9},
	{"kind": "flowers", "at": [-480, 450], "surface": "yard", "size": 1.0},
	{"kind": "flowers", "at": [-30, 440], "surface": "yard", "size": 1.0},
	{"kind": "flowers", "at": [-150, 85], "surface": "yard", "size": 0.8},
	{"kind": "flowers", "at": [-1015, 335], "surface": "yard", "size": 0.8},
	{"kind": "flowers", "at": [-880, 455], "surface": "yard", "size": 0.9},
	{"kind": "flowers", "at": [-590, 82], "surface": "yard", "size": 0.9},
	{"kind": "flowers", "at": [-420, 85], "surface": "yard", "size": 0.7},
	{"kind": "flowers", "at": [-310, 455], "surface": "yard", "size": 0.8},
	{"kind": "flowers", "at": [-120, 455], "surface": "yard", "size": 0.8},
	{"kind": "flowers", "at": [78, 330], "surface": "yard", "size": 0.8},
	{"kind": "flowers", "at": [-1070, -60], "surface": "porch", "size": 0.8},
	{"kind": "flowers", "at": [-760, -180], "surface": "porch", "size": 0.8},
	{"kind": "flowers", "at": [-655, -30], "surface": "porch", "size": 0.7},
	{"kind": "flowers", "at": [-115, 20], "surface": "shelf", "size": 0.8},
	{"kind": "flowers", "at": [-40, -238], "surface": "shelf", "size": 0.9},
	{"kind": "flowers", "at": [120, -232], "surface": "shelf", "size": 0.8},
	{"kind": "flowers", "at": [236, -130], "surface": "shelf", "size": 0.8},
	{"kind": "flowers", "at": [1080, 120], "surface": "lookout", "size": 0.9},
	{"kind": "flowers", "at": [520, 130], "surface": "lookout", "size": 0.8},
	{"kind": "flowers", "at": [690, -235], "surface": "lookout", "size": 0.9},
	{"kind": "flowers", "at": [960, 125], "surface": "lookout", "size": 0.8},
	{"kind": "flowers", "at": [1095, -225], "surface": "lookout", "size": 0.9},
	{"kind": "flowers", "at": [820, 130], "surface": "lookout", "size": 0.7},
	{"kind": "tuft", "at": [-830, 440], "surface": "yard"},
	{"kind": "tuft", "at": [-400, 330], "surface": "yard"},
	{"kind": "tuft", "at": [-160, 330], "surface": "yard"},
	{"kind": "tuft", "at": [-560, 110], "surface": "yard"},
	{"kind": "tuft", "at": [-700, 340], "surface": "yard"},
	{"kind": "tuft", "at": [70, 300], "surface": "yard"},
	{"kind": "tuft", "at": [-940, 200], "surface": "yard"},
	{"kind": "tuft", "at": [-290, 300], "surface": "yard"},
	{"kind": "tuft", "at": [130, -200], "surface": "shelf"},
	{"kind": "tuft", "at": [-90, -110], "surface": "shelf"},
	{"kind": "tuft", "at": [880, 110], "surface": "lookout"},
	{"kind": "tuft", "at": [560, 120], "surface": "lookout"},
	{"kind": "tuft", "at": [850, 20], "surface": "lookout"},
	{"kind": "tuft", "at": [620, -120], "surface": "lookout"},
]
## Every floor: a jump level's scenery stands where pips walk, which the placer else keeps clear (kit/prop_rules.gd "holds").
const FLOORS := ["yard", "porch", "shelf", "lookout", "rock-low", "rock-high"]
## Built by the level's own world (world.gd): the rocket, and the little glass garden nobody can get into.
static var OWN := [
	{"kind": "rocket", "at": [1010, -130], "surface": "lookout", "solid": [[0, 0, 44, 160], [0, 0, 29, 200], [0, 0, 15, 240], [-54, 32, 12, 40], [54, 32, 12, 40]]},
	{"kind": "rock_post", "at": [79, 44], "surface": "shelf", "solid": [[0, 0, 6, 121]]},
	{"kind": "glasshouse", "at": [-700, -110], "surface": "porch", "solid": [[0, 0, 52, 34], [0, 0, 40, 54], [0, 0, 24, 66], [0, 0, 10, 70]]},
]
static var DATA := {
	"theme": "garden", "look": "orbit", "ground": {"*": "grass"},
	"camera": {"follow": {"size": 6.2, "axes": "xz", "lift": 1.1, "inset": [5.0, 1.6], "zoom": [0.75, 1.6], "pan": [1.0, 0.7], "from": [6.0, 12.0, 20.0]}},
	"fireflies": 24,
	"props": {"*": PROPS.map(func(spec: Dictionary) -> Dictionary: return spec.merged({"holds": FLOORS}))},
}
