extends RefCounted
## Space level 5, How to Put Up a Tent: a tent as long as a street, still lying about in bays of canvas. The bays are the stairs.
##
##   yard (0)   back (264)   shoulder (896)   far side (896)   neck (1344)   head (1704)
##   1 the-tail       yard to back        one bay
##   2 the-dance      back to shoulder    three bays in a row, each with a pole of its own
##   3 change-sides   shoulder to neck    four bays between two sides; the poles cross, so each side's lift the other side's
##   4 the-pearl      neck to head        three bays level enough to walk, for whoever carries the heavy pole cap ("pearl")
##
## A bay goes up while somebody stands on its pole's foot and sags once they leave. A jump rises 100 cm and a pip's head is
## 84 up, so every step here is over 100 (or 184) until the right bay is up. The guy ropes at the top of a climb ("reins")
## lift the same bays, two at once, so whoever got up first does the poles' work for the other.
## The two high bays of stage 3 stand 354 up: a sure jump from the one that sags beside them, and on to the neck.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "How to Put Up a Tent"
const SUMMARY := "One of you runs underneath with the poles. The other runs along the roof."
const COMPLETION := "There's always one bit left over."
const STAGES := {
	"the-tail": {"title": "This End Up", "hint_a": "Stand on a pole's foot and the canvas goes up.", "hint_b": "Step off and it sags again."},
	"the-dance": {"title": "Three Poles, Two People", "hint_a": "Run from pole to pole so your friend can get up.", "hint_b": "The ropes up top pull the same canvas."},
	"change-sides": {"title": "Crossed Poles", "hint_a": "The poles cross over. Your side holds up the other side.", "hint_b": "Somebody has to go over first."},
	"the-pearl": {"title": "The Heavy Bit", "hint_a": "No jumping with the cap. Walk across when the canvas is level.", "hint_b": "You could always go up and get the ropes first."},
}
const PIECES := {"claw": "pedestal", "cushion": "none", "pearl": "05_cap", "tail": "canvas", "one": "canvas", "two": "canvas", "three": "canvas", "near-low": "canvas", "near-high": "canvas",
	"far-high": "canvas", "far-low": "canvas", "first": "canvas", "second": "canvas", "third": "canvas"}
## Up off a friend's head on a cool box, over the first bay of a climb: the other plan of most stages (ALSO).
const BOOSTS := {
	"back": "Off the cool box, the other plan of the stage.",
	"two": "Straight to the second bay off the cool box, the other plan of the stage. The friend still lifts the next one.",
	"three": "Off a friend on the bay before. Getting onto the shoulder still takes a pole.",
	"near-high": "How the first pip gets over to the far side.",
	"far-high": "From the far side, or as it rises from the near one: the other plan of the stage.",
	"first": "Empty hands only: the pole cap still has to be walked over level canvas.",
	"second": "Empty hands only: the pole cap still has to be walked over level canvas.",
	"third": "Empty hands only: the pole cap still has to be walked over level canvas.",
	"shoulder": "From a bay that hangs low. The friend still has to be lifted from up there.",
	"neck": "From a bay that hangs low. The friend still has to be lifted from up there.",
	"head": "Empty hands only: the pole cap still has to be walked over level canvas.",
	"far-side": "Skill: From the shoulder with no pole up. The friend still has to be lifted over.",
	"far-low": "Skill: From the shoulder with no pole up. The friend still has to be lifted over.",
}
const BACK := 264
const SHOULDER := 896
const NECK := 1344
const HEAD := 1704
## Every bay ("hump"): where it lies, how high it sags and how high it stands (cm), and the floors it lies between.
const HUMPS := {
	"tail": [[500, -180, 680, 0], 60, 180, "yard", "back"],
	"one": [[860, -620, 1040, -440], BACK + 60, BACK + 180, "back", "shoulder"],
	"two": [[1160, -620, 1340, -440], BACK + 260, BACK + 360, "back", "shoulder"],
	"three": [[1460, -620, 1640, -440], BACK + 446, BACK + 546, "back", "shoulder"],
	"near-low": [[2280, -1040, 2460, -860], SHOULDER + 60, SHOULDER + 180, "shoulder", "neck"],
	"near-high": [[2560, -1000, 2740, -820], SHOULDER + 260, SHOULDER + 354, "shoulder", "neck"],
	"far-high": [[2780, -1000, 2960, -820], SHOULDER + 260, SHOULDER + 354, "far-side", "neck"],
	"far-low": [[3060, -1040, 3240, -860], SHOULDER + 60, SHOULDER + 180, "far-side", "neck"],
	"first": [[3040, -1460, 3220, -1300], NECK, NECK + 120, "neck", "head"],
	"second": [[3220, -1460, 3400, -1300], NECK + 120, NECK + 240, "neck", "head"],
	"third": [[3400, -1460, 3580, -1300], NECK + 240, NECK + 360, "neck", "head"],
}

static func _floor(id: String, rect: Array, height: int) -> Dictionary:
	return {"id": id, "rect_cm": rect, "height_cm": height}

static func _decks() -> Array:
	var found: Array = []
	for id: String in HUMPS:
		for up: int in 2: found.append({"id": id + ("-up" if up else "-low"), "rect_cm": HUMPS[id][0], "from_surface": HUMPS[id][3], "to_surface": HUMPS[id][4], "height_cm": HUMPS[id][1 + up]})
	return found

static func _board(id: String, x: int, z: int, surface: String, height: int) -> Dictionary:
	return {"block": "pad", "id": id, "at": [x, z], "surface": surface, "owner": "p0", "height": height}

## Bay `id`, up while anyone stands on one of `boards`.
static func _hump(id: String, boards: Array) -> Dictionary:
	var held := {"any": boards.map(func(board: String) -> Dictionary: return {"pad_id": board})}
	return {"block": "platform", "id": id, "stops": {id + "-low": {"not": held}, id + "-up": held}}

static func _goal(id: String, x: int, z: int, surface: String, height: int, more: Dictionary = {}) -> Dictionary:
	return {"block": "ring_bell", "id": id, "at": [x, z], "surface": surface, "owner": "p1", "height": height, "radius": 60, "plate": true}.merged(more)

static func source() -> Dictionary:
	return {
		"turn_limits": {"a_ticks": 3000, "b_ticks": 3000},
		"starts": {"p0": {"position_cm": [700, 260], "height_cm": 0, "surface_id": "yard"}, "p1": {"position_cm": [470, 200], "height_cm": 0, "surface_id": "yard"}},
		"items": [{"id": "pearl", "at": "cushion"}],
		"item_spots": [{"id": "cushion", "surface_id": "neck", "position_cm": [2570, -1370], "height_cm": NECK, "radius_cm": 45}, {"id": "claw", "surface_id": "head", "position_cm": [3880, -1500], "height_cm": HEAD, "radius_cm": 45}],
		"islands": [_floor("yard", [0, 0, 900, 440], 0), _floor("back", [680, -420, 1740, -60], BACK),
			_floor("shoulder", [1720, -860, 2460, -440], SHOULDER), _floor("far-side", [3060, -860, 3560, -440], SHOULDER),
			_floor("neck", [2480, -1460, 3040, -1020], NECK), _floor("lane", [3040, -1260, 3700, -1020], NECK),
			_floor("head", [3580, -1820, 4240, -1300], HEAD)],
		"bridges": _decks(),
		"stages": [
			{"id": "the-tail", "floors": ["yard", "back"], "blocks": [_board("tail-pole", 590, 160, "yard", 0), _board("tail-rein", 790, -340, "back", BACK), _hump("tail", ["tail-pole", "tail-rein"]), _goal("tail-lamp", 920, -200, "back", BACK)]},
			{"id": "the-dance", "floors": ["back", "shoulder"], "blocks": [_board("pole-one", 950, -250, "back", BACK), _board("pole-two", 1250, -250, "back", BACK), _board("pole-three", 1550, -250, "back", BACK),
				_board("odd-rein", 1840, -800, "shoulder", SHOULDER), _board("even-rein", 1840, -670, "shoulder", SHOULDER),
				_hump("one", ["pole-one", "odd-rein"]), _hump("two", ["pole-two", "even-rein"]), _hump("three", ["pole-three", "odd-rein"]), _goal("shoulder-lamp", 2060, -680, "shoulder", SHOULDER)]},
			{"id": "change-sides", "floors": ["shoulder", "far-side", "neck"], "blocks": [_board("west-low", 2385, -640, "shoulder", SHOULDER), _board("west-high", 2385, -500, "shoulder", SHOULDER), _board("east-low", 3135, -640, "far-side", SHOULDER), _board("east-high", 3135, -500, "far-side", SHOULDER),
				_board("low-rein", 2600, -1150, "neck", NECK), _board("high-rein", 2760, -1075, "neck", NECK),
				_hump("near-low", ["east-low", "low-rein"]), _hump("near-high", ["east-high", "high-rein"]), _hump("far-high", ["west-high", "high-rein"]), _hump("far-low", ["west-low", "low-rein"]), _goal("neck-lamp", 2760, -1260, "neck", NECK)]},
			{"id": "the-pearl", "floors": ["neck", "lane", "head"], "item_starts": {"pearl": "cushion"}, "blocks": [_board("first-pole", 3130, -1120, "lane", NECK), _board("second-pole", 3310, -1120, "lane", NECK), _board("third-pole", 3490, -1120, "lane", NECK),
				_board("outer-rein", 3690, -1560, "head", HEAD), _board("middle-rein", 3690, -1710, "head", HEAD),
				_hump("first", ["first-pole", "outer-rein"]), _hump("second", ["second-pole", "middle-rein"]), _hump("third", ["third-pole", "outer-rein"]),
				_goal("claw-lamp", 3980, -1500, "head", HEAD, {"when": {"item_id": "pearl", "spot_id": "claw"}})]},
		]}

const ROUTE := {
	# Turn 1 holds the pole, then gets on the canvas. Turn 2 rides up and stands at the rope. Turn 3 rides up on that.
	"the-tail": {"turns": [
		[["wait", 25], ["walk", [590, 160]], ["wait", 100], ["walk", [640, 70]], ["jump", [620, -90], "tail-low"], ["wait", 5]],
		[["walk", [520, 70]], ["jump", [570, -100], "tail-up"], ["until_height", 180], ["jump", [790, -150], "back"], ["walk", [800, -250]], ["before_end", 0], ["walk", [790, -340]], ["wait", 70], ["walk", [948, -200]]],
		[["until_height", 180], ["jump", [790, -150], "back"], ["walk", [892, -200]]],
	]},
	# Turn 1 runs from pole to pole and back onto the first bay. Turn 2 goes bay to bay over it, then pulls the ropes.
	# Turn 3 goes up on that.
	"the-dance": {"turns": [
		[["walk", [945, -170]], ["wait", 55], ["walk", [950, -250]], ["wait", 85], ["walk", [1250, -250]], ["wait", 50], ["walk", [1550, -250]], ["wait", 65], ["walk", [1200, -200]], ["walk", [980, -300]], ["walk", [980, -390]], ["jump", [950, -530], "one-low"], ["wait", 5]],
		[["walk", [900, -390]], ["wait", 10], ["jump", [950, -530], "one-up"], ["until_height", 444], ["jump", [1230, -530], "two-low"], ["until_height", 624], ["jump", [1530, -530], "three-low"], ["walk", [1600, -540]], ["until_height", 810], ["jump", [1790, -600], "shoulder"], ["walk", [1840, -735]], ["before_end", 0], ["walk", [1840, -800]], ["wait", 80], ["walk", [1840, -670]], ["wait", 75], ["walk", [1840, -800]], ["wait", 60], ["walk", [2032, -680]]],
		[["until_height", 444], ["jump", [1230, -530], "two-low"], ["until_height", 624], ["jump", [1530, -530], "three-low"], ["walk", [1600, -540]], ["until_height", 810], ["jump", [1790, -600], "shoulder"], ["walk", [2000, -600]], ["walk", [2088, -600]], ["walk", [2088, -660]]],
	]},
	# Turn 1 is a step on the cool box, then gets on the near bay. Turn 2 goes over its head to the far side, lifts the near
	# bays and gets on the far one. Turn 3 rides up and lifts the far bays by the ropes. Turn 4 rides those.
	"change-sides": {"turns": [
		[["walk", [2320, -780]], ["jump", [2435, -800], "05_cool_box"], ["wait", 85], ["walk", [2370, -760]], ["jump", [2370, -950], "near-low-low"], ["wait", 5]],
		[["walk", [2300, -800]], ["wait", 20], ["jump", [2375, -800], "05_cool_box"], ["jump", [2435, -800], "on:p0"], ["jump", [2620, -900], "near-high-low"], ["jump", [2850, -900], "far-high-low"], ["jump", [3230, -740], "far-side"], ["walk", [3135, -640]], ["wait", 80], ["walk", [3135, -500]], ["wait", 80], ["walk", [3210, -640]], ["walk", [3230, -800]], ["jump", [3200, -950], "far-low-low"], ["wait", 5]],
		[["until_height", 1076], ["jump", [2650, -900], "near-high-low"], ["until_height", 1250], ["jump", [2650, -1080], "neck"], ["wait", 90], ["walk", [2600, -1150]], ["wait", 80], ["walk", [2760, -1075]], ["wait", 60], ["walk", [2732, -1260]]],
		[["until_height", 1076], ["jump", [2870, -900], "far-high-low"], ["until_height", 1250], ["jump", [2850, -1080], "neck"], ["walk", [2788, -1260]]],
	]},
	# Turn 1 works the poles slowly enough to walk over. Turn 2 carries the cap up and pulls the ropes. Turn 3 walks up.
	"the-pearl": {"turns": [
		[["walk", [2770, -1165]], ["walk", [3130, -1200]], ["wait", 45], ["walk", [3130, -1120]], ["wait", 85], ["walk", [3310, -1120]], ["wait", 80], ["walk", [3490, -1120]], ["wait", 80], ["walk", [3130, -1220]], ["jump", [3130, -1380], "first-low"], ["wait", 5]],
		[["walk", [2790, -1350]], ["walk", [2600, -1346]], ["tap"], ["walk", [3000, -1380]], ["walk", [3130, -1380]], ["until_height", 1464], ["walk", [3310, -1380]], ["until_height", 1584], ["walk", [3490, -1380]], ["until_height", 1704], ["walk", [3650, -1420]], ["walk", [3866, -1478]], ["tap"], ["walk", [3770, -1540]], ["before_end", 0], ["walk", [3690, -1560]], ["wait", 85], ["walk", [3690, -1710]], ["wait", 80], ["walk", [3690, -1560]], ["wait", 80], ["walk", [3860, -1560]], ["walk", [4008, -1540]], ["walk", [4008, -1500]]],
		[["until_height", 1464], ["walk", [3310, -1380]], ["until_height", 1584], ["walk", [3490, -1380]], ["until_height", 1704], ["walk", [3700, -1400]], ["walk", [3900, -1400]], ["walk", [3952, -1500]]],
	]},
}

## The other plan of each stage, played from the same start.
const ALSO := {
	# A tower of two on the cool box instead of the pole.
	"the-tail": [{"name": "a tower of two on the cool box instead of the pole", "turns": [
		[["walk", [720, 150]], ["jump", [800, 45], "05_cool_box"], ["wait", 95], ["walk", [745, 90]], ["walk", [690, 160]], ["walk", [640, 70]], ["jump", [620, -90], "tail-low"], ["wait", 5]],
		[["walk", [690, 160]], ["wait", 10], ["jump", [748, 60], "05_cool_box"], ["jump", [800, 45], "on:p0"], ["jump", [860, -110], "back"], ["walk", [800, -250]], ["before_end", 0], ["walk", [790, -340]], ["wait", 70], ["walk", [948, -200]]],
		[["until_height", 180], ["jump", [790, -150], "back"], ["walk", [892, -200]]],
	]}],
	# The step first, then only the second and third poles.
	"the-dance": [{"name": "the step first, then only the second and third poles", "turns": [
		[["walk", [1000, -330]], ["jump", [1122, -380], "05_cool_box"], ["wait", 100], ["walk", [1150, -330]], ["walk", [1250, -250]], ["wait", 75], ["walk", [1550, -250]], ["wait", 65], ["walk", [1200, -200]], ["walk", [980, -300]], ["walk", [980, -390]], ["jump", [950, -530], "one-low"], ["wait", 5]],
		[["walk", [980, -340]], ["wait", 35], ["jump", [1070, -380], "05_cool_box"], ["jump", [1098, -371], "on:p1"], ["jump", [1230, -530], "two-low"], ["until_height", 624], ["jump", [1530, -530], "three-low"], ["walk", [1600, -540]], ["until_height", 810], ["jump", [1790, -600], "shoulder"], ["walk", [1840, -735]], ["before_end", 0], ["walk", [1840, -800]], ["wait", 80], ["walk", [1840, -670]], ["wait", 75], ["walk", [1840, -800]], ["wait", 60], ["walk", [2032, -680]]],
		[["until_height", 444], ["jump", [1230, -530], "two-low"], ["until_height", 624], ["jump", [1530, -530], "three-low"], ["walk", [1600, -540]], ["until_height", 810], ["jump", [1790, -600], "shoulder"], ["walk", [2000, -600]], ["walk", [2088, -600]], ["walk", [2088, -660]]],
	]}],
	# Nobody goes down the far side: the near side's own pole lifts the bay the friend stopped on.
	"change-sides": [{"name": "nobody goes down the far side: the near side's own pole lifts the bay the friend stopped on", "turns": [
		[["walk", [2320, -780]], ["jump", [2435, -800], "05_cool_box"], ["wait", 85], ["walk", [2385, -720]], ["walk", [2385, -500]], ["wait", 110], ["walk", [2310, -640]], ["walk", [2310, -800]], ["jump", [2350, -950], "near-low-low"], ["wait", 5]],
		[["walk", [2300, -800]], ["wait", 20], ["jump", [2375, -800], "05_cool_box"], ["jump", [2435, -800], "on:p0"], ["jump", [2620, -900], "near-high-low"], ["jump", [2850, -900], "far-high-up"], ["until_height", 1250], ["jump", [2850, -1080], "neck"], ["walk", [2700, -1120]], ["before_end", 0], ["walk", [2600, -1150]], ["wait", 80], ["walk", [2760, -1075]], ["wait", 60], ["walk", [2788, -1260]]],
		[["until_height", 1076], ["jump", [2650, -900], "near-high-low"], ["until_height", 1250], ["jump", [2650, -1080], "neck"], ["walk", [2732, -1260]]],
	]}],
	# Up with empty hands first; the heavy thing goes up on the reins.
	"the-pearl": [{"name": "up with empty hands first; the heavy thing goes up on the reins", "turns": [
		[["walk", [2770, -1165]], ["walk", [3130, -1200]], ["wait", 10], ["walk", [3130, -1120]], ["wait", 85], ["walk", [3310, -1120]], ["wait", 80], ["walk", [3490, -1120]], ["wait", 80], ["walk", [3000, -1200]], ["walk", [2600, -1346]], ["tap"], ["walk", [3000, -1380]], ["walk", [3130, -1380]], ["wait", 5]],
		[["walk", [2800, -1360]], ["walk", [3000, -1380]], ["walk", [3130, -1380]], ["until_height", 1464], ["walk", [3310, -1380]], ["until_height", 1584], ["walk", [3490, -1380]], ["until_height", 1704], ["walk", [3650, -1420]], ["walk", [3770, -1540]], ["before_end", 0], ["walk", [3690, -1560]], ["wait", 85], ["walk", [3690, -1710]], ["wait", 80], ["walk", [3690, -1560]], ["wait", 80], ["walk", [3860, -1560]], ["walk", [4008, -1540]], ["walk", [4008, -1500]]],
		[["until_height", 1464], ["walk", [3310, -1380]], ["until_height", 1584], ["walk", [3490, -1380]], ["until_height", 1704], ["walk", [3700, -1420]], ["walk", [3862, -1478]], ["tap"], ["walk", [3900, -1400]], ["walk", [3952, -1500]]],
	]}],
}

## Both pips on the far side with nobody left to lift a bay, and the way back: the far side's cool box and a head on it.
## "at": the turn after which both stand on "on"; after the last both stand on "out", as the stage began.
const STUCK := {"change-sides": {"at": 3, "on": "far-side", "out": "shoulder", "turns": [
	[["walk", [2320, -780]], ["jump", [2435, -800], "05_cool_box"], ["wait", 85], ["walk", [2370, -760]], ["jump", [2370, -950], "near-low-low"], ["wait", 5]],
	# Over to the far side, and stays on its first board.
	[["walk", [2300, -800]], ["wait", 20], ["jump", [2375, -800], "05_cool_box"], ["jump", [2435, -800], "on:p0"], ["jump", [2620, -900], "near-high-low"], ["jump", [2850, -900], "far-high-low"], ["jump", [3230, -740], "far-side"], ["walk", [3135, -640]], ["wait", 5]],
	[["until_height", 1076], ["jump", [2650, -900], "near-high-low"], ["jump", [2870, -900], "far-high-low"], ["jump", [3300, -600], "far-side"], ["before_end", 0]],
	[["before_end", 0], ["walk", [3125, -640]], ["jump", [3125, -760], "05_cool_box"], ["wait", 5]],
	[["before_end", 0], ["walk", [3250, -800]], ["jump", [3190, -760], "05_cool_box"], ["jump", [3125, -760], "on:p1"], ["jump", [2870, -900], "far-high-low"], ["jump", [2650, -900], "near-high-low"], ["jump", [2370, -950], "near-low-low"], ["jump", [2310, -700], "shoulder"], ["walk", [2385, -640]], ["wait", 5]],
	[["before_end", 0], ["jump", [3150, -950], "far-low-up"], ["jump", [2870, -900], "far-high-low"], ["jump", [2650, -900], "near-high-low"], ["jump", [2370, -950], "near-low-low"], ["jump", [2300, -760], "shoulder"]],
]}}

static func _cool_box(at: Array, surface: String, turn := 0) -> Dictionary:
	return {"kind": "05_cool_box", "at": at, "surface": surface, "size": 1.41, "rot": turn}

static func _tent(model: String, size: float, at: Array, haze: float) -> Dictionary:
	return {"kind": model, "size": size, "at": at, "haze": haze}

static var DATA := Kit.dressing({
	"look": "golden_sun", "goal": "05_pole_tips", "fireflies": 0,
	"ground": {"*": "moon_moss", "shoulder": "cheese_rock", "far-side": "cheese_rock", "neck": "moon_dust", "lane": "moon_dust", "head": "moon_dock"},
	"far": {"leave_out": ["far_kite"], "landmark": {"kind": "05_tent_heap", "at": [-0.32, 0.2], "size": 0.09, "haze": 0.35, "stages": {
		"the-dance": _tent("05_tent_half", 0.1, [-0.32, 0.2], 0.28), "change-sides": _tent("05_tent_half", 0.12, [-0.32, 0.2], 0.2), "the-pearl": _tent("05_tent", 0.14, [-0.32, 0.18], 0.12)}}},
	"space": {
		# The street of tent beside each climb: two lengths of it go up for good at every finish.
		"sights": {
			"the-tail": [{"kind": "tent_row", "at": [1.5, -0.9, -2.9], "way": -1, "size": 1.6, "lengths": 3, "up": 0, "after": {"up": 2}, "thrown": true}],
			"the-dance": [{"kind": "tent_row", "at": [3.0, 0.5, -10.0], "size": 1.6, "lengths": 3, "up": 1, "after": {"up": 3}}],
			"change-sides": [{"kind": "tent_row", "at": [20.0, 5.5, -11.0], "size": 1.6, "lengths": 3, "up": 1, "after": {"up": 3}}],
			"the-pearl": [{"kind": "tent_row", "anchor": "street", "at": [24.5, 11.0, -21.5], "rise": 1.03, "size": 1.6, "lengths": 3, "up": 1, "after": {"up": 3, "late": 5.0}}],
		},
		"drift": [
			{"props": [{"kind": "05_mallet"}], "at": [12.0, 5.5, -1.0], "bob": 0.3, "turn": 0.25, "tilt": 0.9},
			{"props": [{"kind": "05_pole"}], "at": [27.0, 8.0, -3.0], "bob": 0.35, "turn": 0.3},
			{"props": [{"kind": "05_cool_box"}], "at": [33.0, 16.0, -14.0], "bob": 0.3, "turn": 0.15},
			{"props": [{"kind": "cloud"}], "at": [6.0, -2.5, 6.5], "bob": 0.15, "slide": [0.05, 0]},
			{"props": [{"kind": "cloud"}], "at": [22.0, 4.5, 0.0], "bob": 0.15, "slide": [0.06, 0]},
			{"props": [{"kind": "cloud"}], "at": [40.0, 12.0, -7.0], "bob": 0.15, "slide": [-0.05, 0]},
		]},
	"props": {
		"the-tail": [_cool_box([780, 62], "yard"),
			{"kind": "05_sheet", "at": [330, 90], "surface": "yard", "rot": 12},
			{"kind": "05_chair", "at": [200, 170], "surface": "yard", "rot": 35},
			{"kind": "05_mallet", "at": [420, 380], "surface": "yard", "rot": 60, "solid": []},
			{"kind": "05_sheep", "at": [110, 340], "surface": "yard", "rot": 40},
		],
		"the-dance": [_cool_box([1100, -360], "back"),
			{"kind": "05_chair", "at": [740, -110], "surface": "back", "rot": 60}, {"kind": "05_sheet", "at": [770, -370], "surface": "back", "rot": 6}],
		"change-sides": [_cool_box([2400, -770], "shoulder", 90), _cool_box([3160, -750], "far-side", 90),
			{"kind": "05_chair", "at": [1790, -510], "surface": "shoulder", "rot": 50}],
		"the-pearl": [{"kind": "05_cap_bag", "at": [2545, -1235], "surface": "neck", "solid": []},
			{"kind": "05_mallet", "at": [3830, -1660], "surface": "head", "rot": 20, "solid": [], "anchor": "mallet-west"}, {"kind": "05_mallet", "at": [4130, -1640], "surface": "head", "rot": -20, "solid": [], "anchor": "mallet-east"},
			{"kind": "05_pole", "at": [4080, -1760], "surface": "head", "anchor": "spare"}],
	},
})

## The cap goes on, both of them knock it home, and the whole street of tent goes up. Then somebody finds a pole.
const SET := "res://assets/models/space/05/set.glb"
const PAINT := {"canvas": "f0914a", "canvas_blue": "4f86b5", "pole": "d9b27c", "pole_dark": "a67a4c", "steel": "c9ced8", "red": "d8604c", "dark": "3b3550", "wool": "f8f0e0", "sheep": "6a5a66", "pink": "e79aa5", "eye": "2f2a3d", "puff": "fff6e8", "rope": "e8d8b4"}
const ENDING := {
	"cast": {"holds": "pearl", "fallback": "p0"},
	"origin": "head",
	"hides": ["street", "mallet-west", "mallet-east", "spare"],
	"props": {
		"cap": {"shape": "item", "style": "05_cap", "at": [-0.3, 0.45, 0.6]},
		"mallet_a": {"shape": "model", "model": SET, "part": "mallet", "colors": PAINT, "at": [-0.8, 0.0, -1.0]},
		"mallet_b": {"shape": "model", "model": SET, "part": "mallet", "colors": PAINT, "at": [2.2, 0.0, -0.8]},
		"spare": {"shape": "model", "model": SET, "part": "pole", "colors": PAINT, "at": [1.7, 0.0, -2.0]},
		"first": {"shape": "model", "model": SET, "part": "tent_length", "colors": PAINT, "scale": 1.6, "at": [-14.6, -6.04, -5.9]},
		"heap_b": {"shape": "model", "model": SET, "part": "tent_heap", "colors": PAINT, "scale": 1.6, "at": [-5.0, -4.39, -5.9]},
		"heap_c": {"shape": "model", "model": SET, "part": "tent_heap", "colors": PAINT, "scale": 1.6, "at": [4.6, -2.74, -5.9]},
		"second": {"shape": "model", "model": SET, "part": "tent_length", "colors": PAINT, "scale": 1.6, "shown": false, "at": [-5.0, -4.39, -5.9]},
		"third": {"shape": "model", "model": SET, "part": "tent_up", "colors": PAINT, "scale": 1.6, "shown": false, "at": [4.6, -2.74, -5.9]},
		"sheep": {"shape": "model", "model": SET, "part": "sheep", "colors": PAINT, "shown": false, "rot": [0, 90, 0], "at": [8.4, -2.74, -5.9]},
		"sheep_head": {"shape": "model", "model": SET, "part": "sheep_head", "colors": PAINT, "shown": false, "rot": [0, 90, 0], "at": [8.6, -2.22, -5.9], "ride": "sheep"},
	},
	"steps": [
		{"do": "camera", "frame": ["carrier", "other", [0.7, 1.9, 0.0]], "margin": 0.7, "time": 1.0},
		{"do": "face", "who": "carrier", "toward": [0.7, 1.4, -0.1]},
		{"do": "face", "who": "other", "toward": [0.7, 1.4, -0.1]},
		{"do": "wait", "time": 0.5},
		# The cap floats up onto the tips.
		{"do": "sound", "cue": "ending_puff"},
		{"do": "prop", "id": "cap", "to": [0.7, 1.42, -0.12], "arc": 0.8, "time": 1.0},
		{"do": "walk", "who": "carrier", "to": [-0.45, 0.0, 0.1], "together": true},
		{"do": "walk", "who": "other", "to": [1.85, 0.0, 0.1], "together": true},
		{"do": "wait", "time": 1.0},
		{"do": "sound", "cue": "ending_stamp"},
		{"do": "wait", "time": 0.3},
		# A mallet each, one on either side.
		{"do": "prop", "id": "mallet_a", "to": [-0.05, 1.0, 0.0], "arc": 0.4, "time": 0.7},
		{"do": "prop", "id": "mallet_b", "to": [1.45, 1.0, 0.0], "arc": 0.4, "time": 0.7},
		{"do": "face", "who": "carrier", "toward": [0.7, 1.4, 0.0]},
		{"do": "face", "who": "other", "toward": [0.7, 1.4, 0.0]},
		{"do": "wait", "time": 0.8},
		{"do": "prop", "id": "mallet_a", "tilt": [0, 25], "time": 0.25},
		{"do": "wait", "time": 0.25},
		{"do": "prop", "id": "mallet_a", "tilt": [0, -35], "time": 0.1, "ease": "in"},
		{"do": "pose", "who": "carrier", "bump": true},
		{"do": "wait", "time": 0.1},
		{"do": "sound", "cue": "ending_stamp"},
		{"do": "prop", "id": "cap", "to": [0.7, 1.37, -0.12], "time": 0.1},
		{"do": "prop", "id": "mallet_a", "tilt": [0, 0], "time": 0.3},
		{"do": "prop", "id": "mallet_b", "tilt": [0, -25], "time": 0.25},
		{"do": "wait", "time": 0.25},
		{"do": "prop", "id": "mallet_b", "tilt": [0, 35], "time": 0.1, "ease": "in"},
		{"do": "pose", "who": "other", "bump": true},
		{"do": "wait", "time": 0.1},
		{"do": "sound", "cue": "ending_stamp"},
		{"do": "prop", "id": "cap", "to": [0.7, 1.32, -0.12], "time": 0.1},
		{"do": "prop", "id": "mallet_b", "tilt": [0, 0], "time": 0.3},
		{"do": "wait", "time": 0.35},
		# And one together.
		{"do": "camera", "frame": [[-13.0, -6.0, -5.9], [9.5, 0.6, -5.9], "carrier", "other"], "margin": 0.6, "time": 1.4},
		{"do": "prop", "id": "mallet_a", "tilt": [0, 50], "time": 0.5},
		{"do": "prop", "id": "mallet_b", "tilt": [0, -50], "time": 0.5},
		{"do": "wait", "time": 0.7},
		{"do": "prop", "id": "mallet_a", "tilt": [0, -35], "time": 0.1, "ease": "in"},
		{"do": "prop", "id": "mallet_b", "tilt": [0, 35], "time": 0.1, "ease": "in"},
		{"do": "wait", "time": 0.1},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "shake", "amount": 0.5, "for": 0.4},
		{"do": "prop", "id": "cap", "to": [0.7, 1.25, -0.12], "time": 0.1},
		{"do": "pose", "who": "carrier", "bump": true},
		{"do": "pose", "who": "other", "bump": true},
		{"do": "wait", "time": 0.35},
		# End to end, one length after another.
		{"do": "sound", "cue": "rope_creak"},
		{"do": "face", "who": "carrier", "toward": [-5.0, -2.0, -5.9]},
		{"do": "face", "who": "other", "toward": [4.6, -2.0, -5.9]},
		{"do": "prop", "id": "mallet_a", "to": [-0.05, 0.0, -0.7], "tilt": [0, 0], "time": 0.5, "ease": "in"},
		{"do": "prop", "id": "mallet_b", "to": [1.45, 0.0, -0.7], "tilt": [0, 0], "time": 0.5, "ease": "in"},
		{"do": "prop", "id": "first", "level": 0.86, "time": 0.3},
		{"do": "wait", "time": 0.3},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "prop", "id": "first", "level": 1.0, "time": 0.7, "ease": "back"},
		{"do": "prop", "id": "heap_b", "show": false},
		{"do": "prop", "id": "second", "level": 0.18},
		{"do": "prop", "id": "second", "show": true},
		{"do": "prop", "id": "second", "level": 1.0, "time": 1.1, "ease": "back"},
		{"do": "pose", "who": "carrier", "face": "wow", "for": 2.0},
		{"do": "wait", "time": 0.6},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "prop", "id": "heap_c", "show": false},
		{"do": "prop", "id": "third", "level": 0.18},
		{"do": "prop", "id": "third", "show": true},
		{"do": "prop", "id": "third", "level": 1.0, "time": 1.1, "ease": "back"},
		{"do": "pose", "who": "other", "face": "wow", "for": 1.4},
		{"do": "wait", "time": 1.1},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "shake", "amount": 0.35, "for": 0.4},
		{"do": "pose", "who": "carrier", "cheer": true},
		{"do": "pose", "who": "other", "cheer": true},
		{"do": "wait", "time": 1.3},
		# One pole left over, and it comes to rest on a head.
		{"do": "camera", "frame": ["carrier", "other", [0.7, 1.9, 0.0]], "margin": 0.6, "time": 1.0},
		{"do": "face", "who": "carrier", "toward": [1.85, 1.0, 0.1]},
		{"do": "face", "who": "other", "toward": [1.85, 0.6, 3.0]},
		{"do": "prop", "id": "spare", "to": [2.45, 1.06, 0.1], "tilt": [0, 90], "scale": 0.65, "arc": 0.6, "time": 1.0},
		{"do": "wait", "time": 1.1},
		{"do": "sound", "cue": "ending_burp"},
		{"do": "pose", "who": "other", "face": "huh", "for": 1.6},
		{"do": "pose", "who": "carrier", "face": "wow", "for": 1.6},
		{"do": "face", "who": "other", "toward": [3.6, 1.0, 0.6]},
		{"do": "wait", "time": 0.8},
		{"do": "face", "who": "other", "toward": "carrier"},
		{"do": "wait", "time": 0.8},
		# Behind its back, ends showing, and nobody has seen any pole.
		{"do": "prop", "id": "spare", "to": [2.45, 0.34, -0.36], "time": 0.45},
		{"do": "face", "who": "other", "toward": [1.85, 0.5, 4.0]},
		{"do": "wait", "time": 0.5},
		{"do": "pose", "who": "other", "face": "happy", "for": 2.0},
		{"do": "face", "who": "carrier", "toward": "other"},
		{"do": "wait", "time": 1.1},
		# The tent leans. So do they.
		{"do": "camera", "frame": [[-13.0, -6.0, -5.9], [10.5, 0.6, -5.9], "carrier", "other"], "margin": 0.6, "time": 1.2},
		{"do": "wait", "time": 0.7},
		{"do": "sound", "cue": "rope_creak"},
		{"do": "prop", "id": "first", "tilt": [0, -4], "time": 1.4},
		{"do": "prop", "id": "second", "tilt": [0, -4], "time": 1.4},
		{"do": "prop", "id": "third", "tilt": [0, -4], "time": 1.4},
		{"do": "pose", "who": "carrier", "wobble": {"amp": 0.16, "rate": 0.35, "for": 1.6}},
		{"do": "pose", "who": "other", "wobble": {"amp": 0.16, "rate": 0.35, "for": 1.6}},
		{"do": "wait", "time": 1.3},
		# And out of the front door comes the sheep.
		{"do": "prop", "id": "sheep", "show": true},
		{"do": "prop", "id": "sheep_head", "show": true},
		{"do": "prop", "id": "sheep", "to": [10.1, -2.9, -5.4], "arc": 0.12, "time": 1.8, "ease": "linear"},
		{"do": "wait", "time": 2.0},
		{"do": "prop", "id": "sheep", "squash": 0.9, "time": 0.2},
		{"do": "sound", "cue": "ending_puff"},
		{"do": "wait", "time": 0.2},
		{"do": "prop", "id": "sheep", "squash": 1.0, "time": 0.3, "ease": "back"},
		{"do": "wait", "time": 1.2},
	],
}
