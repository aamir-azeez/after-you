extends RefCounted
## Space level 9, The Big Wheel: three stages, each one storey higher than the last.
##
##   stage 1  ground (0)  | wheel one  |  terrace (260)
##   stage 2  terrace     | two wheels that turn opposite ways |  plaza (520)
##   stage 3  plaza       | the big wheel, with the nest (1120) behind its top and the shelf (850) behind that
##
## A wheel turns only while somebody winds it: a crank on the lower floor, and the goal's own plate on the higher one. It
## stops a moment at every quarter. So whoever goes first winds the other up, and is wound up from above.
##   1 Stand at the crank and end the turn there: the wheel keeps going for your friend.
##   2 The two wheels touch halfway up: change over there. Wound from the far side they turn the other way, and the wheels
##     carry you apart: ride to the very top and fly to the other wheel's lowest cabin.
##   3 The star is on a shelf nobody can climb to, only fall to, from the top. Hands that carry can't jump, so it rides up.
const Kit = preload("res://content/space/kit.gd")
const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const TITLE := "The Big Wheel"
const SUMMARY := "Wind it for your friend. Then ride to the top and jump off."
const COMPLETION := "Every light in the fair is on."
const STAGES := {
	"first-coat": {"title": "First Ride", "hint_a": "The wheel turns while somebody winds it.", "hint_b": "You can end your turn at the crank."},
	"second-coat": {"title": "Two Wheels", "hint_a": "The wheels touch halfway up.", "hint_b": "Too far apart? Try from higher up."},
	"top-coat": {"title": "The Top", "hint_a": "You can't climb to the shelf. You can fall to it.", "hint_b": "The star won't jump, but it will ride."},
}
const PIECES := {}
## Off a friend's head on the ticket box, by design.
const BOOSTS := ["terrace"]
const TERRACE := 260
const PLAZA := 520
const TOP := PLAZA + 600
const SHED := PLAZA + 330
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
		"item_spots": [{"id": "roller-rest", "surface_id": "shed", "position_cm": [3260, -690], "height_cm": SHED}],
		"islands": [
			{"id": "ground", "rect_cm": [-620, 80, 390, 440], "height_cm": 0},
			{"id": "terrace", "rect_cm": [390, -260, 750, 440], "height_cm": TERRACE}, {"id": "pier", "rect_cm": [750, 80, 1180, 440], "height_cm": TERRACE},
			{"id": "booth", "rect_cm": [430, -430, 690, -260], "height_cm": TERRACE + 160},
			{"id": "plaza", "rect_cm": [2150, -260, 2550, 440], "height_cm": PLAZA}, {"id": "front", "rect_cm": [2550, 80, 3640, 440], "height_cm": PLAZA}, {"id": "yard", "rect_cm": [3240, -540, 3640, 80], "height_cm": PLAZA},
			{"id": "perch", "rect_cm": [2260, -640, 2440, -470], "height_cm": PLAZA + 40},
			{"id": "top", "rect_cm": [2520, -290, 2920, -80], "height_cm": TOP}, {"id": "shed", "rect_cm": [3090, -800, 3430, -540], "height_cm": SHED}],
		"bridges": one.bridges + red.bridges + blue.bridges + big.bridges,
		"stages": [
			{"id": "first-coat", "item_starts": {"roller": "away"}, "blocks": [_crank("crank-1", [-420, 240], "ground", 0)] + one.blocks + _goal("goal-1", [590, -40], "terrace", TERRACE)},
			{"id": "second-coat", "item_starts": {"roller": "away"}, "blocks": [_crank("crank-2", [500, -345], "booth", TERRACE + 160)] + red.blocks + blue.blocks + _goal("goal-2", [2350, -40], "plaza", PLAZA)},
			{"id": "top-coat", "item_starts": {"roller": "roller-rest"}, "blocks": [_crank("crank-3", [2350, -560], "perch", PLAZA + 40)] + big.blocks
				+ _goal("goal-3", [2620, -190], "top", TOP, {"when": {"item_id": "roller", "carried": true}, "pedestal": [2760, -200]})},
		]}

const ROUTE := {
	"first-coat": {"turns": [
		[["walk", [-420, 250]], ["wait", 20]],
		[["walk", [0, 130]], ["wait", 30], ["walk", [0, 0]], ["walk", [50, 0]], ["until_height", 295], ["walk", [480, 0]], ["walk", [620, -40]], ["wait", 20]],
		[["wait", 100], ["walk", [0, 130]], ["walk", [0, 0]], ["walk", [50, 0]], ["until_height", 295], ["walk", [480, 0]], ["walk", [560, -40]], ["wait", 30]],
	]},
	"second-coat": {"turns": [
		[["walk", [640, -100]], ["jump", [640, -215], "crate"], ["jump", [600, -330], "booth"], ["walk", [500, -345]], ["wait", 20]],
		[["walk", [760, 200]], ["walk", [1000, 130]], ["walk", [1000, 0]], ["walk", [1060, 0]], ["until_height", 558], ["walk", [1460, 0]], ["until_height", 858], ["walk", [1830, 0]], ["jump", [2240, 0], "plaza"], ["walk", [2320, -40]], ["wait", 20]],
		[["wait", 170], ["walk", [720, -200]], ["walk", [760, 200]], ["walk", [1000, 130]], ["wait", 40], ["walk", [1000, 0]], ["until_height", 858], ["walk", [1068, 0]], ["wait", 30], ["jump", [1760, 0]], ["until_height", 555], ["walk", [2230, 0]], ["walk", [2380, -40]], ["wait", 20]],
	]},
	"top-coat": {"turns": [
		[["walk", [2350, -200]], ["jump", [2350, -520], "perch"], ["walk", [2350, -560]], ["wait", 20]],
		[["walk", [2555, 105]], ["walk", [2800, 75]], ["walk", [2840, 0]], ["until_height", 1118], ["walk", [2840, -120]], ["walk", [2650, -190]], ["wait", 20]],
		[["wait", 115], ["walk", [2350, -480]], ["jump", [2350, -200], "plaza"], ["walk", [2550, 200]], ["walk", [2840, 130]], ["wait", 40], ["walk", [2840, 0]], ["until_height", 1118], ["walk", [2890, -270]], ["jump", [3190, -600], "shed"], ["walk", [3280, -664]], ["tap"], ["walk", [3340, -560]], ["walk", [3340, -440]],
			["walk", [3270, 110]], ["walk", [2840, 130]], ["wait", 40], ["walk", [2840, 0]], ["until_height", 1118], ["walk", [2840, -130]], ["walk", [2760, -148]], ["tap"], ["walk", [2590, -190]], ["wait", 20]],
	]},
}

static var DATA := Kit.dressing({
	"props": {"*": [
		{"kind": "crate", "at": [320, 200], "surface": "ground", "size": 1.4, "stack": true},
		{"kind": "crate", "at": [640, -215], "surface": "terrace", "size": 2.3},
	]},
})
