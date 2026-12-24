extends RefCounted
## Space level 6, The Star Clock: down is a long slow fall, up again needs a friend.
##
##   hall (540)     ====================================   the lanterns' floor, along the back
##   loft, gallery, nook (270)    ==A==    ==B==    ==C==  one under each works
##   pit, cellar (0)                       ==B==    ==C==
##
## Two weights hang from one chain: when one goes up the other comes down. A foot step holds them swapped, letting go
## swaps them back. Empty hands jump up the steps from floor to floor, full hands can't, so what is lost rides the weights.
##   1 One pair: a friend on the step lifts you.
##   2 Two pairs on one chain, one over the other: the first goes up as the step is held, the second as it is let go.
##   3 Two chains, each worked from its far end: the friend holds the top step, falls all the way down and holds the other.
##     Two things to bring up, and a weight carries what lies on it as well as who stands on it.
## Every works runs on every stage, so nobody is ever stuck in one.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "The Star Clock"
const SUMMARY := "Falling to the bottom is easy. Coming back up takes a friend."
const COMPLETION := "The clock is going again."
const STAGES := {
	"the-key-fell-down": {"title": "The Key Fell Down", "hint_a": "Step off. You fall slowly here.", "hint_b": "One weight goes up, the other comes down."},
	"hold-let-go": {"title": "Hold, Let Go", "hint_a": "Hold the step, then let go.", "hint_b": "Change to the weight that just came down."},
	"two-chains": {"title": "Two Chains", "hint_a": "Each chain is worked from its far end.", "hint_b": "Empty hands can jump all the way up."},
}
const PIECES := {}
## Empty hands get up here by jumping, on purpose: only what they carry needs the weights.
const CLIMBS := ["hall", "loft", "gallery", "nook"]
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
		"items": [{"id": "first", "at": "first-lost"}, {"id": "second", "at": "second-lost"}, {"id": "third", "at": "third-lost"}, {"id": "fourth", "at": "fourth-lost"}],
		"item_spots": [{"id": "first-lost", "surface_id": "loft", "position_cm": [A + 200, -50], "height_cm": FLOOR}, {"id": "second-lost", "surface_id": "pit", "position_cm": [B + 260, 250], "height_cm": 0},
			{"id": "third-lost", "surface_id": "cellar", "position_cm": [C - 190, 250], "height_cm": 0}, {"id": "fourth-lost", "surface_id": "cellar", "position_cm": [C - 340, 210], "height_cm": 0}],
		"islands": [{"id": "hall", "rect_cm": [-1480, -700, 1480, -340], "height_cm": TOP},
			{"id": "loft", "rect_cm": _box(A, -280, -340, 280, 0), "height_cm": FLOOR}, {"id": "gallery", "rect_cm": _box(B, -280, -340, 280, 0), "height_cm": FLOOR}, {"id": "nook", "rect_cm": _box(C, -280, -340, 280, 0), "height_cm": FLOOR},
			{"id": "pit", "rect_cm": _box(B, -430, 0, 430, 320), "height_cm": 0}, {"id": "cellar", "rect_cm": _box(C, -430, 0, 430, 320), "height_cm": 0}],
		"bridges": decks,
		"stages": [
			{"id": "the-key-fell-down", "blocks": _works() + [_goal("first-goal", A, ["first"])]},
			{"id": "hold-let-go", "blocks": _works() + [_goal("second-goal", B, ["second"])]},
			{"id": "two-chains", "blocks": _works() + [_goal("third-goal", C, ["third", "fourth"])]},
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
		[["walk", [850, -430]], ["jump", [850, -200], "nook"], ["walk", [900, -40]], ["walk", [900, 80]], ["walk", [820, 238]], ["wait", 20], ["tap"], ["walk", [660, 100]], ["walk", [610, -75]], ["tap"], ["walk", [640, 60]], ["walk", [660, 190]], ["tap"], ["walk", [680, -75]], ["wait", 5]],
		[["before_end", 60], ["walk", [1000, -450]], ["wait", 210], ["walk", [930, -400]], ["jump", [930, -200], "nook"], ["walk", [950, 80]], ["walk", [1000, 170]], ["wait", 110]],
		[["until_height", 270], ["walk", [770, -75]], ["tap"], ["walk", [640, -75]], ["tap"], ["walk", [770, -170]], ["walk", [770, -265]], ["walk", [610, -265]], ["tap"], ["walk", [770, -265]], ["walk", [770, -110]], ["tap"], ["walk", [770, -265]], ["walk", [680, -265]], ["until_height", 540], ["walk", [690, -415]], ["tap"], ["walk", [622, -280]], ["tap"], ["walk", [720, -470]], ["walk", [830, -575]], ["tap"], ["walk", [715, -430]], ["tap"], ["walk", [820, -510]], ["walk", [1000, -530]], ["walk", [1072, -580]], ["tap"], ["walk", [1000, -530]], ["walk", [968, -610]]],
		[["wait", 90], ["walk", [1130, 250]], ["jump", [1130, 170], "crate"], ["jump", [1130, 50], "crate"], ["jump", [1040, -80], "nook"], ["walk", [1130, -80]], ["jump", [1130, -170], "crate"], ["jump", [1130, -290], "crate"], ["jump", [1090, -420], "hall"], ["walk", [1032, -610]]],
	]},
}

## Other ways through: send the first thing up alone; the right side, which wants one more change of the step.
const ALSO := {
	"the-key-fell-down": [{"name": "sending it up alone", "turns": [
		[["jump", [-1100, -200], "loft"], ["walk", [-1080, -100]], ["walk", [-1000, -20]], ["walk", [-820, -50]], ["tap"], ["walk", [-1000, -20]], ["walk", [-1240, -240]], ["walk", [-1340, -290]], ["tap"], ["walk", [-1240, -240]], ["walk", [-1000, -100]], ["walk", [-870, -80]],
			["jump", [-870, -170], "crate"], ["jump", [-870, -290], "crate"], ["jump", [-930, -430], "hall"], ["walk", [-1000, -450]], ["wait", 5]],
		[["before_end", 5], ["wait", 80], ["walk", [-1000, -560]], ["walk", [-1200, -500]], ["walk", [-1340, -400]], ["walk", [-1340, -300]], ["tap"], ["walk", [-1340, -420]], ["walk", [-1170, -575]], ["tap"], ["walk", [-1120, -510]], ["walk", [-970, -540]], ["walk", [-968, -610]]],
		[["wait", 170], ["walk", [-1040, -520]], ["walk", [-1032, -610]]],
	]}],
	"hold-let-go": [{"name": "the right side", "turns": [
		[["walk", [0, -450]], ["wait", 300], ["walk", [60, -540]], ["wait", 180], ["walk", [0, -450]], ["wait", 115], ["walk", [32, -610]], ["wait", 5]],
		[["walk", [-150, -430]], ["jump", [-150, -200], "gallery"], ["walk", [-60, -40]], ["walk", [-60, 80]], ["wait", 25], ["walk", [60, 262]], ["walk", [235, 262]], ["tap"], ["walk", [330, 100]], ["walk", [355, -75]], ["until_height", 270], ["walk", [240, -75]], ["walk", [240, -265]], ["walk", [355, -265]], ["until_height", 540],
			["walk", [340, -420]], ["walk", [120, -500]], ["walk", [-60, -520]], ["walk", [-84, -558]], ["tap"], ["walk", [-32, -610]]],
	]}],
}

## The two steps up from a floor to the next, 90 cm each.
static func _climb(x: int, floor: String, near: int) -> Array:
	return [{"kind": "crate", "at": [x + 130, near + 170], "surface": floor, "size": 2.8}, {"kind": "crate", "at": [x + 130, near + 50], "surface": floor, "size": 3.1, "stack": true, "solid": [[0, 0, 48, 180]]}]

static var DATA := Kit.dressing({
	"look": "lantern_night", "ground": {"*": "moon_dock"},
	"props": {"*": _climb(A, "loft", -340) + _climb(B, "gallery", -340) + _climb(C, "nook", -340) + _climb(B, "pit", 0) + _climb(C, "cellar", 0)},
})
