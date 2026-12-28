extends RefCounted
## Space level 9, Wet Paint: a painters' wheel beside the one silo nobody painted. Three stages, each a storey higher.
##
##   stage 1  ground (0)  | wheel one  |  terrace (260)
##   stage 2  terrace     | two wheels that turn opposite ways |  plaza (520)
##   stage 3  plaza       | the big wheel, with the top platform (1120) behind its top and the shed's roof (850) behind that
##
## A wheel turns only while somebody winds it: a crank on the lower floor, and the goal's own plate on the higher one. It
## stops a moment at every quarter. So whoever goes first winds the other up, and is wound up from above. Both cranks pull
## the lowest cradle toward them that wind. A crank stands too far off for one pip to wind it and catch the cradle it moves.
##   1 Stand at the crank and end the turn there: the wheel keeps going for your friend.
##   2 The two wheels touch halfway up: change over there. Wound from the far side they turn the other way, and the wheels
##     carry you apart: ride to the very top and fly to the other wheel's lowest cradle.
##     Both in the blue wheel's lowest cradle with nobody winding: the low raft below the pier is the way back.
##   3 The roller is on a roof nobody can climb to, only fall to, from the top. Hands that carry can't jump, so it rides up.
const Kit = preload("res://content/space/kit.gd")
const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const TITLE := "Wet Paint"
const SUMMARY := "Ride a wheel of paint pots to the top. Jump off with the roller."
const COMPLETION := "Missed a bit."
const ENDING := "wet_paint"
const STAGES := {
	"first-coat": {"title": "First Coat", "hint_a": "The wheel only turns while somebody winds it.", "hint_b": "You can end your turn at the crank."},
	"second-coat": {"title": "Second Coat", "hint_a": "The two wheels meet halfway up.", "hint_b": "Missed it? Stay on, or fly from the top."},
	"top-coat": {"title": "Top Coat", "hint_a": "You can't climb onto the shed. You can fall onto it.", "hint_b": "Nobody can jump with the roller. It can still ride."},
}
const PIECES := {"goal-1-winder": "plate_crank", "goal-2-winder": "plate_crank", "goal-3-winder": "plate_crank"}
const BOOSTS := {
	"terrace": "Off the paint crate. The friend still has to be wound up from there.",
	"one": "Off a friend in another cabin of the same wheel, so somebody has wound it already.",
	"blue": "Off a friend in another cabin of the same wheel, so somebody has wound it already.",
	"big": "Off a friend in another cabin of the same wheel, so somebody has wound it already.",
	"red": "From the crank's roof into a cabin half way up. It goes nowhere until the friend winds it.",
	"plaza": "Skill: Out of a low cabin. The friend still has to be wound up from there.",
	"shed": "Skill: Off the crate. The roller still has to ride up.",
	"top": "Skill: From the shed. The roller still has to ride up.",
}
const TERRACE := 260
const PLAZA := 520
const TOP := PLAZA + 600
const SHED := PLAZA + 330
## Too low to jump to the blue wheel from, near enough to jump down to from its lowest cradle, with a crate to climb back.
const RAFT := TERRACE - 180
const RADIUS := 300

## A wheel of four cabins over `floor_id`, its lowest at `height`; `winds`: {pad id: way}.
static func _wheel(id: String, x: int, height: int, winds: Dictionary, from: String, to: String) -> Dictionary:
	return StageBlocks.big_wheel({"id": id, "centre": [x, 0], "height": height + RADIUS, "radius": RADIUS, "size": [160, 160], "count": 4, "first": 270,
		"winds": winds.keys().map(func(pad: String) -> Dictionary: return {"when": {"pad_id": pad}, "turn": winds[pad]}), "from": from, "to": to})

static func _crank(id: String, at: Array, surface: String, height: int, radius: int = 34) -> Dictionary:
	return {"block": "pad", "id": id, "at": at, "surface": surface, "owner": "p0", "height": height, "radius": radius}

## The goal, whose own plate winds the wheel for whoever is still down there.
static func _goal(id: String, at: Array, surface: String, height: int, more: Dictionary = {}) -> Array:
	return [_crank(id + "-winder", at, surface, height, 60), {"block": "ring_bell", "id": id, "at": at, "surface": surface, "owner": "p1", "height": height, "radius": 60, "plate": true}.merged(more)]

static func source() -> Dictionary:
	var one := _wheel("one", 0, 0, {"crank-1": 1, "goal-1-winder": 1}, "ground", "terrace")
	var red := _wheel("red", 1000, TERRACE, {"crank-2": 1, "goal-2-winder": -1}, "terrace", "plaza")
	var blue := _wheel("blue", 1760, TERRACE, {"crank-2": -1, "goal-2-winder": 1}, "terrace", "plaza")
	var big := _wheel("big", 2840, PLAZA, {"crank-3": 1, "goal-3-winder": 1}, "plaza", "top")
	return {
		"starts": {"p0": {"position_cm": [-300, 330], "height_cm": 0, "surface_id": "ground"}, "p1": {"position_cm": [-110, 330], "height_cm": 0, "surface_id": "ground"}},
		"items": [{"id": "roller", "at": "roller-rest"}],
		"item_spots": [{"id": "roller-rest", "surface_id": "shed", "position_cm": [3260, -740], "height_cm": SHED}],
		"islands": [
			{"id": "ground", "rect_cm": [-620, 80, 390, 440], "height_cm": 0}, {"id": "wing", "rect_cm": [-620, -220, -400, 80], "height_cm": 0},
			{"id": "terrace", "rect_cm": [390, -260, 750, 440], "height_cm": TERRACE}, {"id": "pier", "rect_cm": [750, 80, 1180, 440], "height_cm": TERRACE},
			{"id": "raft", "rect_cm": [1180, 120, 1340, 440], "height_cm": RAFT},
			{"id": "booth", "rect_cm": [430, -430, 690, -260], "height_cm": TERRACE + 160},
			{"id": "plaza", "rect_cm": [2150, -260, 2550, 440], "height_cm": PLAZA}, {"id": "front", "rect_cm": [2550, 80, 3640, 440], "height_cm": PLAZA}, {"id": "yard", "rect_cm": [3240, -590, 3640, 80], "height_cm": PLAZA},
			{"id": "perch", "rect_cm": [2190, -640, 2520, -260], "height_cm": PLAZA + 40},
			{"id": "top", "rect_cm": [2520, -290, 2920, -80], "height_cm": TOP}, {"id": "shed", "rect_cm": [3090, -850, 3430, -590], "height_cm": SHED}],
		"bridges": one.bridges + red.bridges + blue.bridges + big.bridges,
		"stages": [
			{"id": "first-coat", "floors": ["ground", "wing", "terrace"], "item_starts": {"roller": "away"}, "blocks": [_crank("crank-1", [-490, -110], "wing", 0)] + one.blocks + _goal("goal-1", [540, -130], "terrace", TERRACE)},
			{"id": "second-coat", "floors": ["terrace", "pier", "raft", "booth", "plaza"], "item_starts": {"roller": "away"}, "blocks": [_crank("crank-2", [500, -345], "booth", TERRACE + 160)] + red.blocks + blue.blocks + _goal("goal-2", [2320, -130], "plaza", PLAZA)},
			{"id": "top-coat", "floors": ["plaza", "front", "yard", "perch", "top", "shed"], "item_starts": {"roller": "roller-rest"}, "blocks": [_crank("crank-3", [2250, -530], "perch", PLAZA + 40)] + big.blocks
				+ _goal("goal-3", [2660, -190], "top", TOP, {"when": {"item_id": "roller", "carried": true}, "pedestal": [2550, -200]})},
		]}

const ROUTE := {
	"first-coat": {"turns": [
		[["walk", [-480, 60]], ["walk", [-490, -110]], ["wait", 20]],
		[["walk", [0, 130]], ["walk", [0, 0]], ["walk", [50, 0]], ["until_height", 295], ["walk", [470, 0]], ["walk", [570, -130]], ["wait", 20]],
		[["wait", 60], ["walk", [-440, 130]], ["walk", [0, 130]], ["walk", [0, 0]], ["walk", [50, 0]], ["until_height", 295], ["walk", [470, 0]], ["walk", [510, -130]], ["wait", 30]],
	]},
	"second-coat": {"turns": [
		[["walk", [640, -100]], ["jump", [664, -215], "09_crate"], ["jump", [600, -330], "booth"], ["walk", [500, -345]], ["wait", 20]],
		[["walk", [760, 200]], ["walk", [1000, 130]], ["walk", [1000, 0]], ["walk", [1060, 0]], ["until_height", 558], ["walk", [1460, 0]], ["until_height", 858], ["walk", [1830, 0]], ["jump", [2240, 0], "plaza"], ["walk", [2290, -130]], ["wait", 20]],
		[["wait", 330], ["walk", [720, -200]], ["walk", [760, 200]], ["walk", [1000, 130]], ["wait", 40], ["walk", [1000, 0]], ["until_height", 858], ["walk", [1068, 0]], ["wait", 35], ["jump", [1760, 0]], ["until_height", 555], ["walk", [2230, 0]], ["walk", [2352, -130]], ["wait", 20]],
	]},
	"top-coat": {"turns": [
		[["walk", [2350, -200]], ["wait", 20], ["jump", [2400, -520], "perch"], ["walk", [2250, -530]], ["wait", 20]],
		[["walk", [2555, 105]], ["walk", [2800, 75]], ["walk", [2840, 0]], ["until_height", 1118], ["walk", [2840, -120]], ["walk", [2692, -190]], ["wait", 20]],
		[["wait", 115], ["walk", [2400, -480]], ["jump", [2350, -200], "plaza"], ["walk", [2550, 200]], ["walk", [2840, 130]], ["wait", 40], ["walk", [2840, 0]], ["until_height", 1118], ["walk", [2890, -270]], ["jump", [3160, -625], "shed"], ["walk", [3280, -714]], ["tap"], ["walk", [3340, -610]], ["walk", [3340, -490]],
			["walk", [3270, 110]], ["walk", [2840, 130]], ["wait", 40], ["walk", [2840, 0]], ["until_height", 1118], ["walk", [2840, -110]], ["walk", [2550, -146]], ["tap"], ["walk", [2628, -190]], ["wait", 20]],
	]},
}

## Both in the blue wheel's lowest cabin with nobody left to wind, and the roller left on the perch.
const STUCK := {
	"second-coat": {"from": {"players": {"p0": [1740, -50, "blue-0-0"], "p1": [1780, 50, "blue-0-0"]}}, "out": "pier", "turns": [
		[["walk", [1695, 0]], ["jump", [1300, 200], "raft"], ["walk", [1300, 380]], ["jump", [1230, 385], "09_crate"], ["jump", [1140, 380], "pier"], ["walk", [1000, 300]], ["wait", 10]],
		[["before_end", 0], ["walk", [1695, 0]], ["jump", [1300, 200], "raft"], ["walk", [1300, 380]], ["jump", [1230, 385], "09_crate"], ["jump", [1140, 380], "pier"], ["wait", 10]],
	]},
	"top-coat": {"from": {"players": {"p0": [2350, -150, "plaza"], "p1": [2450, -150, "plaza"]}, "items": {"roller": [2360, -480, "perch"]}}, "out": "plaza", "turns": [
		[["walk", [2350, -200]], ["jump", [2360, -420], "perch"], ["walk", [2360, -453]], ["tap"], ["until_held"], ["walk", [2350, -200]], ["until_held"], ["wait", 10]],
		[["walk", [2450, -50]], ["wait", 10]],
	]},
}

## The silo (x, its roof's edge, z in m), the bands it already has as [m under the roof, how wide], and this stage's.
const FIRST := [13.4, 2.1]
const SECOND := [9.7, 2.1]
const THIRD := [6.3, 2.1]
static var DATA := Kit.dressing({
	"look": "ringed_giant", "goal": "09_rack", "rim": "09_wheel", "pad": "crank", "carried_item": "09_roller", "fireflies": 0,
	"ground": {"*": "moon_dock", "ground": "moon_moss"},
	"space": {"anchors": {"silo": [22.9, 12.0, -9.9]}, "sights": {
		"first-coat": [{"kind": "wet_paint", "silo": [-4.4, 12.0, -9.9], "band": FIRST, "done": [], "pigeon": 12.0, "legs": [[3.9, -2.6, 7.5, 4.4, 2.35, -2.6]]}],
		"second-coat": [{"kind": "wet_paint", "silo": [13.8, 12.0, -9.9], "band": SECOND, "done": [FIRST], "pigeon": 8.0,
			"legs": [[3.9, -2.6, 7.5, 4.4, 2.35, -1.6], [7.5, 0.8, 11.8, 4.4, 2.35, -1.6], [11.8, 1.2, 13.4, 4.4, 0.55, -1.6], [4.3, -4.3, 6.9, -2.6, 3.95, -1.6], [21.5, -2.6, 25.5, 4.4, 4.95, 0.6]]}],
		"top-coat": [{"kind": "wet_paint", "silo": [22.9, 12.0, -9.9], "band": THIRD, "done": [FIRST, SECOND], "pigeon": 4.0, "shed": [32.6, 8.32, -7.2],
			"legs": [[21.5, -2.6, 25.5, 4.4, 4.95, 0.6], [25.5, 0.8, 36.4, 4.4, 4.95, 0.6], [21.9, -6.4, 25.2, -2.6, 5.35, 0.6], [25.2, -2.9, 29.2, -1.6, 10.95, 0.6]]}],
	}},
	"props": {
		"first-coat": [
			{"kind": "09_crate", "at": [320, 200], "surface": "ground"},
			{"kind": "09_steps", "at": [-570, 200], "surface": "ground"},
			{"kind": "09_tins", "at": [-560, 385], "surface": "ground"},
			{"kind": "09_tin", "at": [-210, 390], "surface": "ground", "color": "ef6b56"},
			{"kind": "09_tin", "at": [170, 380], "surface": "ground", "color": "ff85b6"},
			{"kind": "09_splat", "at": [-60, 235], "surface": "ground", "color": "35b9b2"},
			{"kind": "09_splat", "at": [230, 330], "surface": "ground", "color": "f7c844", "rot": 60},
			{"kind": "09_brush", "at": [-590, -190], "surface": "wing", "color": "35b9b2"},
			{"kind": "09_tins", "at": [690, 390], "surface": "terrace"},
			{"kind": "09_crate", "at": [664, -215], "surface": "terrace"},
			{"kind": "09_splat", "at": [560, 180], "surface": "terrace", "color": "ff85b6"},
		],
		"second-coat": [
			{"kind": "09_crate", "at": [664, -215], "surface": "terrace"},
			{"kind": "09_tins", "at": [690, 390], "surface": "terrace"},
			{"kind": "09_splat", "at": [560, 180], "surface": "terrace", "color": "ff85b6"},
			{"kind": "09_tin", "at": [880, 400], "surface": "pier", "color": "ef6b56"},
			{"kind": "09_brush", "at": [1130, 395], "surface": "pier", "color": "f7c844"},
			{"kind": "09_crate", "at": [1230, 385], "surface": "raft"},
			{"kind": "09_tin", "at": [650, -390], "surface": "booth", "color": "35b9b2"},
			{"kind": "09_steps", "at": [2490, 380], "surface": "plaza"},
			{"kind": "09_splat", "at": [2450, 10], "surface": "plaza", "color": "35b9b2"},
			{"kind": "09_tin", "at": [2220, 400], "surface": "plaza", "color": "f7c844"},
		],
		"top-coat": [
			{"kind": "09_steps", "at": [2490, 380], "surface": "plaza"},
			{"kind": "09_splat", "at": [2450, 10], "surface": "plaza", "color": "35b9b2"},
			{"kind": "09_tin", "at": [2220, 400], "surface": "plaza", "color": "f7c844"},
			{"kind": "09_tins", "at": [3060, 400], "surface": "front"},
			{"kind": "09_splat", "at": [2980, 220], "surface": "front", "color": "ef6b56"},
			{"kind": "09_tin", "at": [3580, 390], "surface": "front", "color": "ff85b6"},
			{"kind": "09_crate", "at": [3560, -120], "surface": "yard"},
			{"kind": "09_brush", "at": [3600, -430], "surface": "yard", "color": "ef6b56"},
			{"kind": "09_splat", "at": [3310, -200], "surface": "yard", "color": "ff85b6", "rot": 40},
		],
	},
})
