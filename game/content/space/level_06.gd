extends RefCounted
## Space level 6, Front Half, Back Half: backstage, a minute before the show, the pantomime horse has fallen down the trapdoor in
## bits. Down is a long slow fall, up again needs a friend on the ropes.
##
##   hall (540)     ====================================   the back of the stage, along the curtain
##   loft, gallery, nook (270)    ==A==    ==B==    ==C==  a shelf under each works
##   pit, cellar (0)                       ==B==    ==C==
##
## Two sandbags with flat tops hang from one rope: when one goes up the other comes down. A foot board holds them swapped, letting
## go swaps them back. Empty hands jump up the trunks from floor to floor, full hands can't, so the horse's bits ride the bags.
##   1 One pair: a friend on the board lifts you.
##   2 Two pairs on one rope, one over the other: the first goes up as the board is held, the second as it is let go.
##   3 Two ropes, each worked from its far end: the friend holds the top board, falls all the way down and holds the other.
##     Two things to bring up, and a bag carries what lies on it as well as who stands on it.
## Every works runs on every stage, so nobody is ever stuck in one.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "Front Half, Back Half"
const SUMMARY := "The horse fell through the trapdoor in bits, and the show starts in a minute."
const COMPLETION := "Best horse in the show. Only horse in the show."
const ENDING := "space_06"
const STAGES := {
	"the-key-fell-down": {"title": "The Tail End", "hint_a": "Step off. You fall slowly here.", "hint_b": "One bag goes up, the other comes down."},
	"hold-let-go": {"title": "Legs in the Cellar", "hint_a": "Hold the board, then let go.", "hint_b": "Change to the bag that just came down."},
	"two-chains": {"title": "Keep Your Head", "hint_a": "Each rope is worked from its far end.", "hint_b": "Empty hands can jump all the way up."},
}
const PIECES := {"a-left": "06_bag", "a-right": "06_bag", "b1-left": "06_bag", "b1-right": "06_bag", "b2-left": "06_bag", "b2-right": "06_bag", "c1-left": "06_bag", "c1-right": "06_bag", "c2-left": "06_bag", "c2-right": "06_bag",
	"a-top": "crank", "a-foot": "crank", "b-top": "crank", "b-foot": "crank", "c-top": "crank", "c-foot": "crank",
	"first": "06_tail", "second": "06_back_legs", "third": "06_head", "fourth": "06_front_legs", "first-goal": "06_rack", "second-goal": "06_rack", "third-goal": "06_rack"}
const CLIMBS := {
	"hall": "Empty hands jump up the trunks, on purpose. What they carry needs the bags.",
	"loft": "Empty hands jump up the trunks, on purpose. What they carry needs the bags.",
	"gallery": "Empty hands jump up the trunks, on purpose. What they carry needs the bags.",
	"nook": "Empty hands jump up the trunks, on purpose. What they carry needs the bags.",
}
const FLOOR := 270
const TOP := 540
## Each works' middle, along x.
const A := -1000
const B := 0
const C := 1000

static func _box(x: int, left: int, near: int, right: int, far: int) -> Array: return [x + left, near, x + right, far]

## The two stops of a weight on side -1 or 1 of the works at `x`: the upper pair hangs between a middle floor and the
## hall, the lower pair (`low`) between the ground and that floor.
static func _stops(id: String, x: int, side: int, below: String, above: String, low: bool) -> Array:
	var rect := _box(x, 280 if side > 0 else -430, -150 if low else -340, 430 if side > 0 else -280, 0 if low else -190)
	var foot := 0 if low else FLOOR
	return [{"id": id + "-low", "rect_cm": rect, "from_surface": below, "to_surface": above, "height_cm": foot}, {"id": id + "-high", "rect_cm": rect, "from_surface": below, "to_surface": above, "height_cm": foot + FLOOR}]

## A pair on one chain: `id`-left is up while `pull` holds, `id`-right while it does not.
static func _pair(id: String, pull: Dictionary) -> Array:
	return [{"block": "platform", "id": id + "-left", "stops": {id + "-left-low": {"not": pull}, id + "-left-high": pull}}, {"block": "platform", "id": id + "-right", "stops": {id + "-right-low": pull, id + "-right-high": {"not": pull}}}]

static func _step(id: String, x: int, z: int, floor: String, height: int) -> Dictionary:
	return {"block": "pad", "id": id, "at": [x, z], "surface": floor, "owner": "p0", "height": height}

static func _works() -> Array:
	var a := {"any": [{"pad_id": "a-top"}, {"pad_id": "a-foot"}]}
	var b := {"any": [{"pad_id": "b-top"}, {"pad_id": "b-foot"}]}
	return [_step("a-top", A, -450, "hall", TOP), _step("a-foot", A, -60, "loft", FLOOR), _step("b-top", B, -450, "hall", TOP), _step("b-foot", B, 170, "pit", 0),
		_step("c-top", C, -450, "hall", TOP), _step("c-foot", C, 170, "cellar", 0)] \
		+ _pair("a", a) + _pair("b1", b) + _pair("b2", {"not": b}) + _pair("c1", {"pad_id": "c-top"}) + _pair("c2", {"pad_id": "c-foot"})

## The goal at the back of the hall: each of `items` rests on a pedestal of its own.
static func _goal(id: String, x: int, items: Array) -> Dictionary:
	return {"block": "ring_bell", "id": id, "at": [x, -610], "surface": "hall", "owner": "p1", "height": TOP, "radius": 60, "plate": true, "when": {"all": items.map(func(item: String) -> Dictionary: return {"item_id": item, "carried": true})}, "pedestal": [[x - 120, -600], [x + 120, -600]].slice(0, items.size())}

static func source() -> Dictionary:
	var decks: Array = []
	for side: int in [-1, 1]:
		var hand := "left" if side < 0 else "right"
		decks += _stops("a-" + hand, A, side, "loft", "hall", false) + _stops("b1-" + hand, B, side, "pit", "gallery", true) + _stops("b2-" + hand, B, side, "gallery", "hall", false)
		decks += _stops("c1-" + hand, C, side, "cellar", "nook", true) + _stops("c2-" + hand, C, side, "nook", "hall", false)
	return {
		"starts": {"p0": {"position_cm": [-1100, -480], "height_cm": TOP, "surface_id": "hall"}, "p1": {"position_cm": [-900, -520], "height_cm": TOP, "surface_id": "hall"}},
		# A later stage's bits are not down here until that stage, so nobody fills its pedestals early.
		"items": [{"id": "first", "at": "first-lost"}, {"id": "second", "at": "away"}, {"id": "third", "at": "away"}, {"id": "fourth", "at": "away"}],
		"item_spots": [{"id": "first-lost", "surface_id": "loft", "position_cm": [A + 200, -50], "height_cm": FLOOR}, {"id": "second-lost", "surface_id": "pit", "position_cm": [B + 260, 250], "height_cm": 0},
			{"id": "third-lost", "surface_id": "cellar", "position_cm": [C - 190, 250], "height_cm": 0}, {"id": "fourth-lost", "surface_id": "cellar", "position_cm": [C - 340, 210], "height_cm": 0}],
		"islands": [{"id": "hall", "rect_cm": [-1480, -700, 1480, -340], "height_cm": TOP},
			{"id": "loft", "rect_cm": _box(A, -280, -340, 280, 0), "height_cm": FLOOR}, {"id": "gallery", "rect_cm": _box(B, -280, -340, 280, 0), "height_cm": FLOOR}, {"id": "nook", "rect_cm": _box(C, -280, -340, 280, 0), "height_cm": FLOOR},
			{"id": "pit", "rect_cm": _box(B, -430, 0, 430, 320), "height_cm": 0}, {"id": "cellar", "rect_cm": _box(C, -430, 0, 430, 320), "height_cm": 0}],
		"bridges": decks,
		"stages": [
			{"id": "the-key-fell-down", "blocks": _works() + [_goal("first-goal", A, ["first"])]},
			{"id": "hold-let-go", "item_starts": {"second": "second-lost"}, "blocks": _works() + [_goal("second-goal", B, ["second"])]},
			{"id": "two-chains", "item_starts": {"third": "third-lost", "fourth": "fourth-lost"}, "blocks": _works() + [_goal("third-goal", C, ["third", "fourth"])]},
		]}

const ROUTE := {
	"the-key-fell-down": {"turns": [
		[["jump", [-1100, -200], "loft"], ["walk", [-1080, -100]], ["walk", [-1000, -20]], ["walk", [-820, -50]], ["tap"], ["walk", [-1000, -20]], ["walk", [-1240, -240]], ["walk", [-1355, -265]], ["wait", 5]],
		[["before_end", 5], ["walk", [-1000, -450]], ["wait", 130], ["walk", [-968, -610]], ["wait", 5]],
		[["until_height", 540], ["walk", [-1340, -420]], ["walk", [-1170, -575]], ["tap"], ["walk", [-1120, -500]], ["walk", [-1032, -610]]],
	]},
	"hold-let-go": {"turns": [
		[["walk", [-150, -430]], ["jump", [-150, -200], "gallery"], ["walk", [-100, -40]], ["walk", [-100, 80]], ["walk", [100, 270]], ["walk", [235, 262]], ["tap"], ["walk", [-330, 100]], ["walk", [-355, -75]], ["wait", 5]],
		[["before_end", 60], ["walk", [0, -450]], ["wait", 180], ["walk", [-32, -610]], ["wait", 10]],
		[["until_height", 270], ["walk", [-240, -75]], ["walk", [-240, -265]], ["walk", [-355, -265]], ["until_height", 540], ["walk", [-340, -420]], ["walk", [-170, -575]], ["tap"], ["walk", [-120, -510]], ["walk", [40, -540]], ["walk", [32, -610]]],
	]},
	"two-chains": {"turns": [
		[["walk", [-40, -470]], ["walk", [850, -430]], ["jump", [850, -200], "nook"], ["walk", [900, -40]], ["walk", [900, 80]], ["walk", [820, 238]], ["wait", 20], ["tap"], ["walk", [660, 100]], ["walk", [610, -75]], ["tap"], ["walk", [640, 60]], ["walk", [660, 190]], ["tap"], ["walk", [680, -75]], ["wait", 5]],
		[["before_end", 60], ["walk", [1000, -450]], ["wait", 210], ["walk", [930, -400]], ["jump", [930, -200], "nook"], ["walk", [950, 80]], ["walk", [1000, 170]], ["wait", 110]],
		[["until_height", 270], ["walk", [770, -75]], ["tap"], ["walk", [640, -75]], ["tap"], ["walk", [770, -170]], ["walk", [770, -265]], ["walk", [610, -265]], ["tap"], ["walk", [770, -265]], ["walk", [770, -110]], ["tap"], ["walk", [770, -265]], ["walk", [680, -265]], ["until_height", 540], ["walk", [690, -415]], ["tap"], ["walk", [622, -280]], ["tap"], ["walk", [720, -470]], ["walk", [830, -575]], ["tap"], ["walk", [715, -430]], ["tap"], ["walk", [820, -510]], ["walk", [1000, -530]], ["walk", [1072, -580]], ["tap"], ["walk", [1000, -530]], ["walk", [968, -610]]],
		[["wait", 90], ["walk", [1130, 250]], ["jump", [1130, 170], "06_trunk"], ["jump", [1130, 50], "06_trunk_tall"], ["jump", [1040, -80], "nook"], ["walk", [1130, -80]], ["jump", [1130, -170], "06_trunk"], ["jump", [1130, -290], "06_trunk_tall"], ["jump", [1090, -420], "hall"], ["walk", [1032, -610]]],
	]},
}

## Other ways through: send the first thing up alone; the right side, which wants one more change of the step.
const ALSO := {
	"the-key-fell-down": [{"name": "sending it up alone", "turns": [
		[["jump", [-1100, -200], "loft"], ["walk", [-1080, -100]], ["walk", [-1000, -20]], ["walk", [-820, -50]], ["tap"], ["walk", [-1000, -20]], ["walk", [-1240, -240]], ["walk", [-1340, -290]], ["tap"], ["walk", [-1240, -240]], ["walk", [-1000, -100]], ["walk", [-870, -80]],
			["jump", [-870, -170], "06_trunk"], ["jump", [-870, -290], "06_trunk_tall"], ["jump", [-930, -430], "hall"], ["walk", [-1000, -450]], ["wait", 5]],
		[["before_end", 5], ["wait", 80], ["walk", [-1000, -560]], ["walk", [-1200, -500]], ["walk", [-1340, -400]], ["walk", [-1340, -300]], ["tap"], ["walk", [-1340, -420]], ["walk", [-1170, -575]], ["tap"], ["walk", [-1120, -510]], ["walk", [-970, -540]], ["walk", [-968, -610]]],
		[["wait", 170], ["walk", [-1040, -520]], ["walk", [-1032, -610]]],
	]}],
	"hold-let-go": [{"name": "the right side", "turns": [
		[["walk", [0, -450]], ["wait", 300], ["walk", [60, -540]], ["wait", 180], ["walk", [0, -450]], ["wait", 115], ["walk", [32, -610]], ["wait", 5]],
		[["walk", [-150, -430]], ["jump", [-150, -200], "gallery"], ["walk", [-60, -40]], ["walk", [-60, 80]], ["wait", 25], ["walk", [60, 262]], ["walk", [235, 262]], ["tap"], ["walk", [330, 100]], ["walk", [355, -75]], ["until_height", 270], ["walk", [240, -75]], ["walk", [240, -265]], ["walk", [355, -265]], ["until_height", 540],
			["walk", [340, -420]], ["walk", [120, -500]], ["walk", [-60, -520]], ["walk", [-84, -558]], ["tap"], ["walk", [-32, -610]]],
	]}],
	"two-chains": [{"name": "the right side", "turns": [
		[["walk", [-40, -470]], ["walk", [1000, -450]], ["wait", 640], ["walk", [930, -400]], ["jump", [930, -200], "nook"], ["walk", [950, 80]], ["walk", [1000, 170]], ["wait", 560], ["walk", [1130, 250]], ["jump", [1130, 170], "06_trunk"], ["jump", [1130, 50], "06_trunk_tall"], ["jump", [1040, -80], "nook"], ["walk", [1130, -80]],
			["jump", [1130, -170], "06_trunk"], ["jump", [1130, -290], "06_trunk_tall"], ["jump", [1090, -420], "hall"], ["walk", [968, -610]], ["wait", 5]],
		[["walk", [850, -430]], ["jump", [850, -200], "nook"], ["walk", [900, -40]], ["walk", [900, 80]], ["walk", [820, 238]], ["wait", 20], ["tap"], ["walk", [1000, 290]], ["walk", [1250, 250]], ["walk", [1340, 60]], ["walk", [1390, -75]], ["tap"], ["walk", [1340, 60]], ["walk", [1250, 250]], ["walk", [1000, 290]], ["walk", [660, 190]], ["tap"],
			["walk", [1000, 290]], ["walk", [1250, 250]], ["walk", [1330, 60]], ["walk", [1330, -75]], ["until_height", 270], ["walk", [1230, -75]], ["tap"], ["walk", [1360, -75]], ["tap"], ["walk", [1230, -170]], ["walk", [1230, -265]], ["wait", 60], ["walk", [1390, -265]], ["tap"], ["walk", [1230, -265]], ["walk", [1230, -110]], ["tap"], ["walk", [1230, -265]], ["walk", [1320, -265]],
			["until_height", 540], ["walk", [1310, -415]], ["walk", [1280, -470]], ["walk", [1170, -575]], ["tap"], ["walk", [1310, -415]], ["walk", [1378, -280]], ["tap"], ["walk", [1310, -415]], ["walk", [1180, -510]], ["walk", [1000, -520]], ["walk", [928, -580]], ["tap"], ["walk", [850, -500]], ["wait", 70], ["walk", [1010, -500]], ["walk", [1032, -610]]],
	]}],
}

## The two steps up from a floor to the next, 90 cm each.
static func _climb(x: int, floor: String, near: int) -> Array:
	return [{"kind": "06_trunk", "at": [x + 130, near + 170], "surface": floor}, {"kind": "06_trunk_tall", "at": [x + 130, near + 50], "surface": floor}]

## The posts of a pair on `floor`, whose bags hang 93 cm in front of `z`.
static func _posts(x: int, floor: String, z: int) -> Array:
	return [{"kind": "06_davit_left", "at": [x - 274, z], "surface": floor}, {"kind": "06_davit", "at": [x + 274, z], "surface": floor}]

static func _house() -> Array:
	var built: Array = [{"kind": "06_curtain", "at": [0, -795], "surface": "hall"}, {"kind": "06_curtain_end", "at": [0, -795], "surface": "hall", "lifts": "two-chains"}, {"kind": "06_stalls", "at": [1290, -960], "surface": "hall", "y": -40}, {"kind": "06_stalls_back", "at": [1290, -960], "surface": "hall", "y": -40},
		{"kind": "06_hills", "at": [A, -735], "surface": "hall", "drops": "the-key-fell-down"}, {"kind": "06_sea", "at": [B - 20, -735], "surface": "hall", "drops": "hold-let-go"}, {"kind": "06_palace", "at": [540, -735], "surface": "hall", "drops": "two-chains"},
		{"kind": "06_ropes_a", "at": [A, -345], "surface": "hall"}, {"kind": "06_ropes_b", "at": [B, -345], "surface": "hall"}, {"kind": "06_ropes_c", "at": [C, -345], "surface": "hall", "id": "c-ropes"},
		{"kind": "06_lights", "at": [A, -8], "surface": "loft"}, {"kind": "06_lights_wide", "at": [B, 311], "surface": "pit"}, {"kind": "06_lights_wide", "at": [C, 311], "surface": "cellar"}]
	for x: int in [A, B, C]: built += _posts(x, "hall", -358)
	built[-2]["id"] = "c-rig-left"
	built[-1]["id"] = "c-rig-right"
	return built + _posts(B, "gallery", -168) + _posts(C, "nook", -168)

static var DATA := Kit.dressing({
	"look": "lantern_night", "ground": {"*": "moon_dock"},
	# Which way each winch faces, as the works' model draws its ropes from them ("rig_*"): the top ones turned aside, so they
	# don't stand between the camera and whoever is on the board.
	"crank_aims": {"a-top": [A - 220, -265], "a-foot": [A, -265], "b-top": [B - 220, -265], "b-foot": [B, -75], "c-top": [C - 220, -265], "c-foot": [C - 5, -265]},
	"space": {"builds": _house(), "drift": [], "rocks": [[-6.2, -1.4, 1.2, 1.5], [5.1, -1.9, 1.6, 1.8], [-14.6, 0.4, 0.8, 1.6], [15.8, 1.2, 0.4, 1.7]]},
	"props": {"*": _climb(A, "loft", -340) + _climb(B, "gallery", -340) + _climb(C, "nook", -340) + _climb(B, "pit", 0) + _climb(C, "cellar", 0) + [
		{"kind": "06_rail", "at": [-500, -354], "surface": "hall"}, {"kind": "06_rail", "at": [500, -354], "surface": "hall", "anchor": "wings"},
		{"kind": "06_mirror", "at": [-1400, -655], "surface": "hall"}, {"kind": "06_hats", "at": [-700, -640], "surface": "hall"}, {"kind": "06_penguin", "at": [-560, -600], "surface": "hall", "solid": []},
		{"kind": "06_trunk_open", "at": [330, -640], "surface": "hall"}, {"kind": "06_thunder", "at": [680, -640], "surface": "hall"}, {"kind": "06_penguin", "at": [1370, -610], "surface": "hall", "solid": []},
		{"kind": "06_trunk_open", "at": [-350, 250], "surface": "pit"}, {"kind": "06_hats", "at": [1330, 255], "surface": "cellar"}]},
})
