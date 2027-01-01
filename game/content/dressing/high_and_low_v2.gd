extends RefCounted
## High and Low's meadow, with the shore's hedge ending
## short of the signpost, so the two no longer stand in each other.


const SHORE_BACK := [
	# Shore: a planted bank behind and to the left, flowers along the front.
	{"kind": "bank", "rect": [-700, -330, -240, -240], "surface": "shore", "height": 12},
	{"kind": "bank", "rect": [-730, -240, -640, 260], "surface": "shore", "height": 12},
	{"kind": "bank", "rect": [-640, 240, -240, 272], "surface": "shore", "height": 6},
	{"kind": "tree", "at": [-600, -292], "surface": "shore", "y": 12, "size": 0.95},
	{"kind": "bench", "at": [-480, -288], "surface": "shore", "y": 12},
	{"kind": "lantern", "at": [-405, -282], "surface": "shore", "y": 12},
	{"kind": "bush", "at": [-345, -295], "surface": "shore", "y": 12, "size": 0.9},
	{"kind": "tree", "at": [-280, -296], "surface": "shore", "y": 12, "size": 0.8, "variant": 1},
]
const SHORE_HEDGE := {"kind": "hedge", "from": [-690, -200], "to": [-690, 220], "surface": "shore", "y": 12}
const REST := [
	{"kind": "signpost", "at": [-700, 230], "surface": "shore", "y": 12, "size": 0.8, "rot": -20},
	{"kind": "row", "of": {"kind": "flowers", "size": 0.6}, "from": [-610, 262], "to": [-270, 262], "count": 5, "surface": "shore", "y": 6, "vary": true},
	{"kind": "row", "of": {"kind": "tuft", "detail": true}, "from": [-610, -220], "to": [-280, -220], "count": 6, "surface": "shore", "vary": true},
	# The loft deck: a rail along its back, two posts down to the ledge's back.
	{"kind": "fence", "from": [-74, -256], "to": [314, -256], "surface": "loft"},
	{"kind": "post", "at": [150, -115], "y": -30, "height": 170},
	{"kind": "post", "at": [300, -115], "y": -30, "height": 170},
	# Lower ledge: a bank of planting behind its open end, flowers in front.
	{"kind": "bank", "rect": [128, 192, 336, 222], "surface": "lower-ledge", "height": 6},
	{"kind": "bush", "at": [300, -70], "surface": "lower-ledge", "y": 10, "size": 0.8},
	{"kind": "lantern", "at": [335, -130], "surface": "lower-ledge", "y": 10},
	{"kind": "flowers", "at": [180, -150], "surface": "lower-ledge", "y": 10, "size": 0.7},
	{"kind": "row", "of": {"kind": "flowers", "size": 0.5}, "from": [160, 212], "to": [320, 212], "count": 3, "surface": "lower-ledge", "y": 6, "vary": true},
	# Garden: trees and a bank behind, a hedge to the right, flowers in front.
	{"kind": "bank", "rect": [736, -270, 1088, -176], "surface": "garden", "height": 12},
	{"kind": "bank", "rect": [1088, -270, 1180, 200], "surface": "garden", "height": 12},
	{"kind": "bank", "rect": [736, 176, 1088, 206], "surface": "garden", "height": 6},
	{"kind": "tree", "at": [790, -228], "surface": "garden", "y": 12, "size": 0.9, "variant": 1},
	{"kind": "lantern", "at": [870, -215], "surface": "garden", "y": 12},
	{"kind": "bush", "at": [950, -220], "surface": "garden", "y": 12},
	{"kind": "tree", "at": [1040, -232], "surface": "garden", "y": 12, "size": 1.0},
	{"kind": "hedge", "from": [1140, -150], "to": [1140, 160], "surface": "garden", "y": 12},
	{"kind": "row", "of": {"kind": "flowers", "size": 0.5}, "from": [765, 194], "to": [1060, 194], "count": 4, "surface": "garden", "y": 6, "vary": true},
]

const BASE := {
	"look": "meadow",
	"tag": "painted_tile",
	"barrier": "rope",
	"ground": {"*": "grass", "loft": "deck"},
	"stairs": "timber",
	"cables": "floor",
	# Plain pieces (content/dressing/piece_styles.gd).
	"lever": "plain",
	"selector": "plain",
	"pad": "board",
	"ball_pad": "stone_ring",
	"goal": "trampoline",
	"lift": "plain",
	"deck": "plank",
	"bridge_sound": "rope",
	"raft": "logs",
	"ladder": "rope",
	"ladder_pull": "none",
	"leap": "ladder",
	"fog": "mist",
	"spillway": "trickle",
	"carried_item": "parcel",
	"current": "ripples",
	"pulley": "lantern_hook",
	"seabed": "sand",
	"item_spot": "none",
	"swing": "crane_bucket",
	"bridges": "timber",
	"props": {"*": SHORE_BACK + [SHORE_HEDGE] + REST},
}

const DATA := {
	"look": BASE.look,
	"tag": BASE.tag,
	"barrier": BASE.barrier,
	"ground": BASE.ground,
	"stairs": BASE.stairs,
	"cables": BASE.cables,
	"lever": BASE.lever,
	"selector": BASE.selector,
	"pad": BASE.pad,
	"ball_pad": BASE.ball_pad,
	"goal": BASE.goal,
	"lift": BASE.lift,
	"deck": BASE.deck,
	"bridge_sound": BASE.bridge_sound,
	"raft": BASE.raft,
	"ladder": BASE.ladder,
	"ladder_pull": BASE.ladder_pull,
	"leap": BASE.leap,
	"fog": BASE.fog,
	"spillway": BASE.spillway,
	"carried_item": BASE.carried_item,
	"current": BASE.current,
	"seabed": BASE.seabed,
	"bridges": BASE.bridges,
	"props": {"*": SHORE_BACK + [{"kind": "hedge", "from": [-690, -200], "to": [-690, 170], "surface": "shore", "y": 12}] + REST},
}
