extends RefCounted
## Space level 5, The Paper Dragon: a dragon asleep on its poles, as long as four floors. Its humps are the stairs.
##
##   yard (0)   back (264)   shoulder (896)   far side (896)   neck (1344)   head (1704)
##   1 The Tail       yard to back        one hump
##   2 The Dance      back to shoulder    three humps in a row, each with a pole of its own
##   3 Change Sides   shoulder to neck    four humps between two sides; each side's poles lift the other side's
##   4 The Pearl      neck to head        three humps level enough to walk, for whoever carries
##
## A hump goes up while somebody stands at its pole and sinks once they leave. A jump rises 100 cm and a pip's head is
## 84 up, so every step here is over 100 (or 184) until the right hump is up. The reins at the top of a climb lift the
## same humps, two at once, so whoever got up first dances for the other.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "The Paper Dragon"
const SUMMARY := "One of you dances underneath. The other runs along its back."
const COMPLETION := "The dragon is awake, and it likes you."
const STAGES := {
	"the-tail": {"title": "The Tail", "hint_a": "Stand at the pole and look up.", "hint_b": "Jump when the tail is highest."},
	"the-dance": {"title": "The Dance", "hint_a": "Run from pole to pole. Your friend is up there.", "hint_b": "Every hump sinks when you leave its pole."},
	"change-sides": {"title": "Change Sides", "hint_a": "The poles cross over. You lift the far side.", "hint_b": "Someone has to go over first."},
	"the-pearl": {"title": "The Pearl", "hint_a": "The pearl can't be jumped with. Walk when two humps are level.", "hint_b": "The two reins do what the poles do."},
}
const PIECES := {"claw": "pedestal", "cushion": "pedestal"}
## Up off a friend's head on a drum: past the tail, past the first hump, over to the far side.
const BOOSTS := ["back", "shoulder", "neck"]
const BACK := 264
const SHOULDER := 896
const NECK := 1344
const HEAD := 1704
## Every hump: where it lies, how high asleep and how high on its pole (cm), and the floors it lies between.
const HUMPS := {
	"tail": [[500, -180, 680, 0], 60, 180, "yard", "back"],
	"one": [[860, -620, 1040, -440], BACK + 60, BACK + 180, "back", "shoulder"],
	"two": [[1160, -620, 1340, -440], BACK + 260, BACK + 360, "back", "shoulder"],
	"three": [[1460, -620, 1640, -440], BACK + 446, BACK + 546, "back", "shoulder"],
	"near-low": [[2280, -1040, 2460, -860], SHOULDER + 60, SHOULDER + 180, "shoulder", "neck"],
	"near-high": [[2560, -1000, 2740, -820], SHOULDER + 260, SHOULDER + 360, "shoulder", "neck"],
	"far-high": [[2780, -1000, 2960, -820], SHOULDER + 260, SHOULDER + 360, "far-side", "neck"],
	"far-low": [[3060, -1040, 3240, -860], SHOULDER + 60, SHOULDER + 180, "far-side", "neck"],
	"first": [[3040, -1460, 3220, -1300], NECK, NECK + 120, "neck", "head"],
	"second": [[3220, -1460, 3400, -1300], NECK + 120, NECK + 240, "neck", "head"],
	"third": [[3400, -1460, 3580, -1300], NECK + 240, NECK + 360, "neck", "head"],
}

static func _floor(id: String, rect: Array, height: int, stages: Array) -> Dictionary:
	return {"id": id, "rect_cm": rect, "height_cm": height, "stages": stages}

static func _decks() -> Array:
	var found: Array = []
	for id: String in HUMPS:
		for up: int in 2: found.append({"id": id + ("-up" if up else "-low"), "rect_cm": HUMPS[id][0], "from_surface": HUMPS[id][3], "to_surface": HUMPS[id][4], "height_cm": HUMPS[id][1 + up]})
	return found

static func _board(id: String, x: int, z: int, surface: String, height: int) -> Dictionary:
	return {"block": "pad", "id": id, "at": [x, z], "surface": surface, "owner": "p0", "height": height}

## Hump `id`, up while anyone stands on one of `boards`.
static func _hump(id: String, boards: Array) -> Dictionary:
	var held := {"any": boards.map(func(board: String) -> Dictionary: return {"pad_id": board})}
	return {"block": "platform", "id": id, "stops": {id + "-low": {"not": held}, id + "-up": held}}

static func _goal(id: String, x: int, z: int, surface: String, height: int, more: Dictionary = {}) -> Dictionary:
	return {"block": "ring_bell", "id": id, "at": [x, z], "surface": surface, "owner": "p1", "height": height, "radius": 60, "plate": true}.merged(more)

static func source() -> Dictionary:
	return {
		"turn_limits": {"a_ticks": 3000, "b_ticks": 3000},
		"starts": {"p0": {"position_cm": [330, 250], "height_cm": 0, "surface_id": "yard"}, "p1": {"position_cm": [540, 180], "height_cm": 0, "surface_id": "yard"}},
		"items": [{"id": "pearl", "at": "cushion"}],
		"item_spots": [{"id": "cushion", "surface_id": "neck", "position_cm": [2580, -1240], "height_cm": NECK}, {"id": "claw", "surface_id": "head", "position_cm": [3880, -1500], "height_cm": HEAD}],
		"islands": [_floor("yard", [0, 0, 900, 440], 0, ["the-tail"]), _floor("back", [680, -420, 1740, -60], BACK, ["the-tail", "the-dance"]),
			_floor("shoulder", [1720, -860, 2460, -440], SHOULDER, ["the-dance", "change-sides"]), _floor("far-side", [3060, -860, 3760, -440], SHOULDER, ["change-sides"]),
			_floor("neck", [2480, -1460, 3040, -1020], NECK, ["change-sides", "the-pearl"]), _floor("lane", [3040, -1260, 3700, -1020], NECK, ["the-pearl"]),
			_floor("head", [3580, -1820, 4240, -1300], HEAD, ["the-pearl"])],
		"bridges": _decks(),
		"stages": [
			{"id": "the-tail", "blocks": [_board("tail-pole", 120, 300, "yard", 0), _board("tail-rein", 1140, -280, "back", BACK), _hump("tail", ["tail-pole", "tail-rein"]), _goal("tail-lamp", 920, -200, "back", BACK)]},
			{"id": "the-dance", "blocks": [_board("pole-one", 950, -250, "back", BACK), _board("pole-two", 1250, -250, "back", BACK), _board("pole-three", 1550, -250, "back", BACK),
				_board("odd-rein", 1850, -780, "shoulder", SHOULDER), _board("even-rein", 1850, -560, "shoulder", SHOULDER),
				_hump("one", ["pole-one", "odd-rein"]), _hump("two", ["pole-two", "even-rein"]), _hump("three", ["pole-three", "odd-rein"]), _goal("shoulder-lamp", 2060, -680, "shoulder", SHOULDER)]},
			{"id": "change-sides", "blocks": [_board("west-low", 1880, -620, "shoulder", SHOULDER), _board("west-high", 2180, -620, "shoulder", SHOULDER), _board("east-low", 3640, -620, "far-side", SHOULDER), _board("east-high", 3340, -620, "far-side", SHOULDER),
				_board("low-rein", 2640, -1400, "neck", NECK), _board("high-rein", 2880, -1400, "neck", NECK),
				_hump("near-low", ["east-low", "low-rein"]), _hump("near-high", ["east-high", "high-rein"]), _hump("far-high", ["west-high", "high-rein"]), _hump("far-low", ["west-low", "low-rein"]), _goal("neck-lamp", 2760, -1180, "neck", NECK)]},
			{"id": "the-pearl", "item_starts": {"pearl": "cushion"}, "blocks": [_board("first-pole", 3130, -1120, "lane", NECK), _board("second-pole", 3310, -1120, "lane", NECK), _board("third-pole", 3490, -1120, "lane", NECK),
				_board("outer-rein", 3660, -1700, "head", HEAD), _board("middle-rein", 3860, -1700, "head", HEAD),
				_hump("first", ["first-pole", "outer-rein"]), _hump("second", ["second-pole", "middle-rein"]), _hump("third", ["third-pole", "outer-rein"]),
				_goal("claw-lamp", 3980, -1500, "head", HEAD, {"when": {"item_id": "pearl", "spot_id": "claw"}})]},
		]}

const ROUTE := {
	# Turn 1 holds the pole, then gets on the tail. Turn 2 rides up and stands on the rein. Turn 3 rides up on that.
	"the-tail": {"turns": [
		[["wait", 25], ["walk", [120, 300]], ["wait", 85], ["walk", [500, 90]], ["jump", [570, -90], "tail-low"], ["wait", 5]],
		[["jump", [590, -90], "tail-up"], ["until_height", 180], ["jump", [800, -150], "back"], ["walk", [1100, -200]], ["before_end", 0], ["walk", [1140, -280]], ["wait", 70], ["walk", [948, -200]]],
		[["until_height", 180], ["jump", [800, -150], "back"], ["walk", [892, -200]]],
	]},
	# Turn 1 dances: pole one, two, three, and back onto the first hump. Turn 2 goes hump to hump over it, then dances on
	# the reins. Turn 3 goes up on that.
	"the-dance": {"turns": [
		[["wait", 60], ["walk", [950, -250]], ["wait", 85], ["walk", [1250, -250]], ["wait", 50], ["walk", [1550, -250]], ["wait", 65], ["walk", [1200, -200]], ["walk", [980, -300]], ["walk", [980, -390]], ["jump", [950, -530], "one-low"], ["wait", 5]],
		[["walk", [900, -390]], ["jump", [950, -530], "one-up"], ["until_height", 444], ["jump", [1230, -530], "two-low"], ["until_height", 624], ["jump", [1530, -530], "three-low"], ["walk", [1600, -540]], ["until_height", 810], ["jump", [1790, -600], "shoulder"], ["walk", [1850, -700]], ["before_end", 0], ["walk", [1850, -780]], ["wait", 80], ["walk", [1850, -560]], ["wait", 50], ["walk", [1850, -780]], ["wait", 60], ["walk", [2032, -680]]],
		[["until_height", 444], ["jump", [1230, -530], "two-low"], ["until_height", 624], ["jump", [1530, -530], "three-up"], ["walk", [1600, -540]], ["until_height", 810], ["jump", [1790, -600], "shoulder"], ["walk", [2088, -680]]],
	]},
	# Turn 1 is a step on the drum, then gets on the near hump. Turn 2 goes over its head to the far side, lifts the near
	# humps and gets on the far one. Turn 3 rides up to the neck and lifts the far humps. Turn 4 rides those.
	"change-sides": {"turns": [
		[["walk", [2320, -780]], ["jump", [2435, -800], "crate"], ["wait", 160], ["walk", [2370, -760]], ["jump", [2370, -950], "near-low-low"], ["wait", 5]],
		[["walk", [2300, -800]], ["before_end", 170], ["jump", [2385, -800], "crate"], ["jump", [2435, -800], "on:p0"], ["jump", [2620, -900], "near-high-low"], ["jump", [2850, -900], "far-high-low"], ["jump", [3120, -700], "far-side"], ["walk", [3640, -620]], ["wait", 80], ["walk", [3340, -620]], ["wait", 60], ["walk", [3150, -800]], ["jump", [3150, -950], "far-low-low"], ["wait", 5]],
		[["until_height", 1076], ["jump", [2650, -900], "near-high-low"], ["until_height", 1256], ["jump", [2650, -1080], "neck"], ["walk", [2640, -1340]], ["before_end", 0], ["walk", [2640, -1400]], ["wait", 80], ["walk", [2880, -1400]], ["wait", 60], ["walk", [2732, -1180]]],
		[["until_height", 1076], ["jump", [2870, -900], "far-high-low"], ["until_height", 1256], ["jump", [2870, -1080], "neck"], ["walk", [2788, -1180]]],
	]},
	# Turn 1 dances slowly enough to walk over. Turn 2 carries the pearl up and dances on the reins. Turn 3 walks up.
	"the-pearl": {"turns": [
		[["walk", [3130, -1200]], ["wait", 45], ["walk", [3130, -1120]], ["wait", 85], ["walk", [3310, -1120]], ["wait", 80], ["walk", [3490, -1120]], ["wait", 80], ["walk", [3130, -1240]], ["walk", [3130, -1380]], ["wait", 5]],
		[["walk", [2620, -1240]], ["tap"], ["walk", [3000, -1380]], ["walk", [3130, -1380]], ["until_height", 1464], ["walk", [3310, -1380]], ["until_height", 1584], ["walk", [3490, -1380]], ["until_height", 1704], ["walk", [3650, -1420]], ["walk", [3850, -1500]], ["tap"], ["walk", [3700, -1640]], ["before_end", 0], ["walk", [3660, -1700]], ["wait", 85], ["walk", [3860, -1700]], ["wait", 80], ["walk", [3660, -1700]], ["wait", 80], ["walk", [3952, -1500]]],
		[["until_height", 1464], ["walk", [3310, -1380]], ["until_height", 1584], ["walk", [3490, -1380]], ["until_height", 1704], ["walk", [3650, -1420]], ["walk", [4008, -1500]]],
	]},
}

static var DATA := Kit.dressing({
	"look": "lantern_night", "ground": {"*": "moon_dock"},
	"props": {"*": [
		{"kind": "crate", "at": [780, 50], "surface": "yard", "size": 2.82},
		{"kind": "crate", "at": [1100, -385], "surface": "back", "size": 2.82},
		{"kind": "crate", "at": [2410, -800], "surface": "shoulder", "size": 2.82},
	]},
})
