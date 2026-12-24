extends RefCounted
## Space level 2, Up to the Moon: the neighbours piled up all they own to reach the moon, whose light went out. The pips
## climb the pile with one heavy lantern, which nobody can jump with.
##
##   1 The Big Pile     yard (0), porch (60, the lantern), balcony (265)
##   2 Throw First      balcony (265, the pan), landing (205), ledge (435), roof (545)
##   3 The Moon's Doorstep   roof (545), jetty (485), the moon (555), its doorstep (645)
##
## A jump rises 100 cm and a pip's head is 84 cm up.
##   1 Weight in the pan lifts the basket part way, a jump below the balcony; the crank winds it all the way.
##   2 The pan is too far from the basket to run it, so the lantern is thrown there; and from the basket the roof is only
##     within a jump off the head of a friend in it.
##   3 The boat stops short of the moon while a crank is held, so the lantern is thrown over and the pips jump the last bit.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "Up to the Moon"
const SUMMARY := "The moon's light went out. The neighbours built a pile to reach it."
const COMPLETION := "The moon is awake."
const STAGES := {
	"the-big-pile": {"title": "The Big Pile", "hint_a": "A heavy pan lifts the basket half way.", "hint_b": "Your friend's head makes a good step."},
	"throw-first": {"title": "Throw First", "hint_a": "The lantern flies slowly. You have time to get in.", "hint_b": "Leave room in the basket for two."},
	"the-moons-doorstep": {"title": "The Moon's Doorstep", "hint_a": "The boat comes home when nobody holds a crank.", "hint_b": "Throw the lantern over before you jump."},
}
const PIECES := {"pan": "pan", "crank": "crank", "basket": "rope_tower", "far-pan": "pan", "roof-crank": "crank", "tall-basket": "rope_tower",
	"jetty-crank": "crank", "moon-crank": "crank", "hook": "pedestal", "doorstep-stand": "pedestal"}
## Up off a friend's head: the trunks below the balcony, and the basket or the ledge below the roof.
const BOOSTS := ["balcony", "roof"]
const PILE := "the-big-pile"
const THROW := "throw-first"
const MOON := "the-moons-doorstep"
const PORCH := 60
const BALCONY := 265
const LANDING := 205
const LEDGE := 435
const ROOF := 545
const JETTY := 485
const MOON_TOP := 555
const STEP := 645
## How far a weight in the pan lifts a basket.
const HALF := 175
const BASKET := [400, 60, 560, 220]
const TALL := [1940, -60, 2100, 100]

static func source() -> Dictionary:
	return {
		"turn_limits": {"a_ticks": 3000, "b_ticks": 3000},
		"starts": {"p0": {"position_cm": [-40, 170], "height_cm": 0, "surface_id": "yard"}, "p1": {"position_cm": [90, 230], "height_cm": 0, "surface_id": "yard"}},
		"items": [{"id": "lantern", "at": "hook"}],
		"item_spots": [
			{"id": "hook", "surface_id": "porch", "position_cm": [-270, -90], "height_cm": PORCH},
			{"id": "pan", "surface_id": "yard", "position_cm": [-60, 330], "height_cm": 0},
			{"id": "far-pan", "surface_id": "balcony", "position_cm": [1050, 170], "height_cm": BALCONY},
			{"id": "net", "surface_id": "moon", "position_cm": [4230, -250], "height_cm": MOON_TOP},
			{"id": "doorstep-stand", "surface_id": "moon", "position_cm": [4420, -390], "height_cm": MOON_TOP}],
		"islands": [
			_floor("yard", [-640, 40, 400, 460], 0, [PILE]), _floor("apron", [400, 260, 1080, 460], 0, [PILE]), _floor("porch", [-640, -320, -200, 40], PORCH, [PILE]),
			_floor("balcony", [560, -300, 1140, 260], BALCONY, [PILE, THROW]),
			_floor("landing", [1140, -160, 1940, 260], LANDING, [THROW]), _floor("ledge", [2160, 200, 2420, 420], LEDGE, [THROW]),
			_floor("roof", [2100, -460, 2800, 100], ROOF, [THROW, MOON]),
			_floor("jetty", [2800, -460, 3560, -40], JETTY, [MOON]), _floor("moon", [4080, -460, 4700, -20], MOON_TOP, [MOON]), _floor("step", [4300, -800, 4700, -460], STEP, [MOON])],
		"bridges": [
			_stop("basket-low", BASKET, "yard", "balcony", 0), _stop("basket-half", BASKET, "yard", "balcony", HALF), _stop("basket-top", BASKET, "yard", "balcony", BALCONY),
			_stop("tall-low", TALL, "landing", "roof", LANDING), _stop("tall-half", TALL, "landing", "roof", LANDING + HALF), _stop("tall-top", TALL, "landing", "roof", ROOF),
			_stop("boat-home", [3560, -340, 3740, -180], "jetty", "moon", JETTY), _stop("boat-out", [3780, -340, 3960, -180], "jetty", "moon", JETTY)],
		"stages": [
			{"id": PILE, "item_starts": {"lantern": "hook"}, "blocks": [
				{"block": "pad", "id": "pan", "at": [-60, 330], "surface": "yard", "owner": "p0", "height": 0},
				{"block": "pad", "id": "crank", "at": [800, 170], "surface": "balcony", "owner": "p0", "height": BALCONY, "style": "crank"},
				_basket("basket", "basket", "pan", "crank"),
				{"block": "ring_bell", "id": "balcony-lamp", "at": [1000, -130], "surface": "balcony", "owner": "p1", "height": BALCONY, "radius": 60, "plate": true, "when": {"item_id": "lantern", "carried": true}}]},
			{"id": THROW,
				"throws": [{"id": "lantern-throw", "mark": {"position_cm": [1840, 170], "surface_id": "landing", "height_cm": LANDING, "radius_cm": 34}, "to": "far-pan", "flight_ticks": 80, "catch_cm": 60}],
				"blocks": [
				{"block": "pad", "id": "far-pan", "at": [1050, 170], "surface": "balcony", "owner": "p0", "height": BALCONY},
				{"block": "pad", "id": "roof-crank", "at": [2220, 30], "surface": "roof", "owner": "p0", "height": ROOF, "style": "crank"},
				_basket("tall-basket", "tall", "far-pan", "roof-crank"),
				{"block": "ring_bell", "id": "roof-lamp", "at": [2600, -260], "surface": "roof", "owner": "p1", "height": ROOF, "radius": 60, "plate": true, "when": {"item_id": "lantern", "carried": true}}]},
			{"id": MOON,
				"throws": [{"id": "moon-throw", "mark": {"position_cm": [3440, -120], "surface_id": "jetty", "height_cm": JETTY, "radius_cm": 34}, "to": "net", "flight_ticks": 80, "catch_cm": 90}],
				"blocks": [
				{"block": "pad", "id": "jetty-crank", "at": [3470, -400], "surface": "jetty", "owner": "p0", "height": JETTY, "style": "crank"},
				{"block": "pad", "id": "moon-crank", "at": [4170, -390], "surface": "moon", "owner": "p1", "height": MOON_TOP, "style": "crank"},
				{"block": "platform", "id": "boat", "stops": {"boat-home": {"not": {"any": [{"pad_id": "jetty-crank"}, {"pad_id": "moon-crank"}]}}, "boat-out": {"any": [{"pad_id": "jetty-crank"}, {"pad_id": "moon-crank"}]}}},
				{"block": "ring_bell", "id": "doorstep", "at": [4500, -600], "surface": "step", "owner": "p1", "height": STEP, "radius": 60, "plate": true, "when": {"item_id": "lantern", "spot_id": "doorstep-stand"}}]}]}

static func _floor(id: String, rect: Array, height: int, stages: Array) -> Dictionary:
	return {"id": id, "rect_cm": rect, "height_cm": height, "stages": stages}

static func _stop(id: String, rect: Array, from: String, to: String, height: int) -> Dictionary:
	return {"id": id, "rect_cm": rect, "from_surface": from, "to_surface": to, "height_cm": height}

## A basket on its rope: low, part way up while something heavy is in `pan`, all the way while `crank` is held.
static func _basket(id: String, stops: String, pan: String, crank: String) -> Dictionary:
	var heavy := {"any": [{"pad_id": pan}, {"item_id": "lantern", "spot_id": pan}]}
	var wound := {"pad_id": crank}
	return {"block": "platform", "id": id, "stops": {stops + "-low": {"all": [{"not": heavy}, {"not": wound}]}, stops + "-half": {"all": [heavy, {"not": wound}]}, stops + "-top": wound}}

const ROUTE := {
	# Turn 1 takes the lantern to the pan, which lifts a friend who isn't there yet, then waits in the basket. Turn 2 is
	# that friend: up, over, and on the crank. Turn 3 is wound up with the lantern.
	"the-big-pile": {"turns": [
		[["walk", [-150, 110]], ["jump", [-235, -20], "porch"], ["walk", [-252, -62]], ["tap"], ["walk", [-235, 20]], ["walk", [-200, 160]], ["walk", [-60, 330]], ["wait", 120], ["walk", [280, 250]], ["wait", 60], ["walk", [330, 160]], ["walk", [470, 150]], ["wait", 15]],
		[["walk", [480, 140]], ["until_height", 175], ["jump", [640, 130], "balcony"], ["walk", [730, 90]], ["before_end", 0], ["walk", [800, 170]], ["wait", 190], ["walk", [900, 20]], ["walk", [975, -165]]],
		[["until_height", 265], ["walk", [640, 110]], ["walk", [900, 20]], ["walk", [945, -25]], ["tap"], ["walk", [930, -80]], ["walk", [1010, -95]]],
	]},
	# Turn 1 throws the lantern at the far pan and is in the basket before it lands. Turn 2 gets in too, jumps to the roof
	# off that friend's head, and winds. Turn 3 fetches the lantern and is wound up with it.
	"throw-first": {"turns": [
		[["walk", [945, -30]], ["tap"], ["walk", [1090, 60]], ["walk", [1250, 100]], ["walk", [1840, 170]], ["tap"], ["walk", [1900, 40]], ["walk", [1985, -15]], ["wait", 200]],
		[["walk", [1100, 20]], ["walk", [1250, 40]], ["walk", [1890, 50]], ["walk", [2055, 55]], ["until_height", 380], ["jump", [1985, -15], "on:p1"], ["wait", 4], ["jump", [2150, -40], "roof"], ["before_end", -420], ["walk", [2220, 30]], ["wait", 260], ["walk", [2300, -180]], ["walk", [2575, -295]]],
		[["walk", [1800, 20]], ["walk", [1250, 60]], ["jump", [1110, 100], "balcony"], ["walk", [1075, 140]], ["tap"], ["walk", [1110, 100]], ["walk", [1250, 60]], ["walk", [1890, 20]], ["walk", [2020, 20]], ["until_height", 545], ["walk", [2140, -20]], ["walk", [2545, -150]], ["tap"], ["walk", [2530, -210]], ["walk", [2610, -225]]],
	]},
	# Turn 1 holds the crank for an empty boat, then waits in it. Turn 2 throws the lantern over, rides, jumps after it and
	# catches it, then winds the boat out. Turn 3 is pulled over by that.
	"the-moons-doorstep": {"turns": [
		[["walk", [2780, -250]], ["walk", [2950, -300]], ["walk", [3380, -400]], ["wait", 60], ["walk", [3470, -400]], ["wait", 70], ["walk", [3490, -270]], ["wait", 45], ["walk", [3650, -260]], ["wait", 10]],
		[["walk", [2545, -150]], ["tap"], ["walk", [2780, -120]], ["walk", [2950, -120]], ["walk", [3440, -120]], ["tap"], ["walk", [3500, -260]], ["walk", [3700, -260]], ["wait", 60], ["jump", [4210, -250], "moon"], ["wait", 60], ["walk", [4365, -370]], ["tap"], ["walk", [4170, -300]], ["before_end", 0], ["walk", [4170, -390]], ["wait", 70], ["walk", [4300, -300]], ["walk", [4540, -390]], ["jump", [4460, -600], "step"]],
		[["wait", 45], ["jump", [4140, -260], "moon"], ["walk", [4540, -390]], ["jump", [4540, -600], "step"]],
	]},
}

static var DATA := Kit.dressing({
	"look": "ringed_giant",
	"props": {
		"the-big-pile": [
			{"kind": "crate", "at": [1025, 325], "surface": "apron", "size": 2.4, "rot": 6},
			{"kind": "crate", "at": [945, 330], "surface": "apron", "size": 2.8, "rot": -5},
		],
	},
})
