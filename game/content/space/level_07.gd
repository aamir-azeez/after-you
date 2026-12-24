extends RefCounted
## Space level 7, Bath Day: a dog the size of a shed, brown with mud, and two pips with a bar of soap. Bathwater lifts
## whatever floats on it.
##
##   1 Just a Rinse      lawn (0), the soap in the tub (0 up to 225), stool (310)
##   2 Behind the Ears   stool (310), the soap in the tall tub (310 up to 550), towels (550), shelf (640)
##
## A jump rises 100 cm and a pip's head is 84 cm up.
##   1 Weight on the brush tips the watering can, and the water lifts the soap until the brush is let go. The chain on the
##     stool ties the can over, so the water stays up. From the treat box the stool is within a jump off a friend's head.
##   2 The bone is weight too: thrown onto the brush it pours for whoever threw it. But it has to come up as well, and
##     hands that carry can't jump, so somebody else pours for the pip that brings it.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "Bath Day"
const SUMMARY := "She rolled in something. You have soap."
const COMPLETION := "She's clean. You're not."
const RINSE := "just-a-rinse"
const EARS := "behind-the-ears"
const STAGES := {
	RINSE: {"title": "Just a Rinse", "hint_a": "Soap floats. So do you, if you sit on it.", "hint_b": "Stand on the brush and the can tips."},
	EARS: {"title": "Behind the Ears", "hint_a": "The brush doesn't mind what is heavy. A bone will do.", "hint_b": "Throw the bone up first, then jump."},
}
const PIECES := {"dish": "pedestal", "shelf-goal-pedestal": "pedestal"}
## Up off a friend's head from the treat box.
const BOOSTS := ["stool"]
const STOOL := 310
const TOWELS := 550
const SHELF := 640
const TUB := [560, -160, 720, 0]
const TALL := [1500, -260, 1680, -80]

static func source() -> Dictionary:
	return {
		"starts": {"p0": {"position_cm": [470, 200], "height_cm": 0, "surface_id": "lawn"}, "p1": {"position_cm": [430, 330], "height_cm": 0, "surface_id": "lawn"}},
		"items": [{"id": "bone", "at": "dish"}],
		"item_spots": [
			{"id": "dish", "surface_id": "stool", "position_cm": [1240, -80], "height_cm": STOOL},
			{"id": "tall-brush", "surface_id": "stool", "position_cm": [800, -350], "height_cm": STOOL},
			{"id": "shelf-spot", "surface_id": "shelf", "position_cm": [1850, -390], "height_cm": SHELF}],
		"islands": [
			{"id": "lawn", "rect_cm": [0, 0, 720, 420], "height_cm": 0}, {"id": "stool", "rect_cm": [720, -440, 1500, -20], "height_cm": STOOL},
			{"id": "towels", "rect_cm": [1680, -260, 2260, -20], "height_cm": TOWELS}, {"id": "shelf", "rect_cm": [1680, -560, 2260, -260], "height_cm": SHELF}],
		"bridges": [
			_stop("soap-low", TUB, "lawn", "stool", 0), _stop("soap-high", TUB, "lawn", "stool", 225),
			_stop("tall-low", TALL, "stool", "towels", STOOL), _stop("tall-high", TALL, "stool", "towels", TOWELS)],
		"obstacles": [
			{"id": "treats", "rect_cm": [350, 24, 420, 90], "surface_id": "lawn", "top_cm": 85},
			{"id": "treat-box", "rect_cm": [424, 20, 550, 94], "surface_id": "lawn", "top_cm": 170}],
		"stages": [
			{"id": RINSE, "floors": ["lawn", "stool"], "blocks": [
				{"block": "pad", "id": "brush", "at": [80, 270], "surface": "lawn", "owner": "p0", "height": 0},
				{"block": "lever", "id": "chain", "at": [1110, -370], "surface": "stool", "owner": "p0", "height": STOOL},
				_tub("soap", "soap", {"any": [{"pad_id": "brush"}, {"lever_id": "chain"}]}),
				{"block": "ring_bell", "id": "stool-goal", "at": [1330, -190], "surface": "stool", "owner": "p1", "height": STOOL, "radius": 60, "plate": true}]},
			{"id": EARS, "floors": ["stool", "towels", "shelf"], "item_starts": {"bone": "dish"},
				"throws": [
					{"id": "brush-throw", "mark": {"position_cm": [1430, -120], "surface_id": "stool", "height_cm": STOOL, "radius_cm": 34}, "to": "tall-brush", "flight_ticks": 50, "catch_cm": 40},
					{"id": "shelf-throw", "mark": {"position_cm": [1790, -110], "surface_id": "towels", "height_cm": TOWELS, "radius_cm": 34}, "to": "shelf-spot", "flight_ticks": 36, "catch_cm": 90}],
				"blocks": [
				{"block": "pad", "id": "tall-brush", "at": [800, -350], "surface": "stool", "owner": "p0", "height": STOOL},
				{"block": "lever", "id": "tall-chain", "at": [2140, -110], "surface": "towels", "owner": "p0", "height": TOWELS},
				_tub("tall-soap", "tall", {"any": [{"pad_id": "tall-brush"}, {"item_id": "bone", "spot_id": "tall-brush"}, {"lever_id": "tall-chain"}]}),
				{"block": "ring_bell", "id": "shelf-goal", "at": [2080, -480], "surface": "shelf", "owner": "p1", "height": SHELF, "radius": 60, "plate": true, "when": {"item_id": "bone", "carried": true}}]}]}

static func _stop(id: String, rect: Array, from: String, to: String, height: int) -> Dictionary:
	return {"id": id, "rect_cm": rect, "from_surface": from, "to_surface": to, "height_cm": height}

## The soap up while its can pours.
static func _tub(id: String, stops: String, pours: Dictionary) -> Dictionary:
	return {"block": "platform", "id": id, "stops": {stops + "-low": {"not": pours}, stops + "-high": pours}}

const ROUTE := {
	# One sits on the soap, the other pours, gets on in turn, and the first ties the can over from the stool.
	RINSE: {"turns": [
		[["walk", [600, 116]], ["walk", [660, -80]]],
		[["walk", [80, 270]], ["wait", 100], ["walk", [380, 200]], ["walk", [590, 116]], ["walk", [600, -60]]],
		[["until_height", 225], ["jump", [830, -120], "stool"], ["walk", [1105, -335]], ["before_end", 0], ["tap"], ["walk", [1298, -190]]],
		[["until_height", 225], ["jump", [830, -120], "stool"], ["walk", [1362, -190]]],
	]},
	# The bone pours for whoever threw it; the friend brings it up when the chain is pulled.
	EARS: {"turns": [
		[["walk", [1258, -108]], ["tap"], ["walk", [1430, -120]], ["tap"], ["walk", [1590, -170]], ["until_height", 550], ["walk", [1760, -150]]],
		[["walk", [960, -290]], ["before_end", 0], ["walk", [818, -342]], ["tap"], ["walk", [1400, -170]], ["walk", [1590, -170]]],
		[["walk", [2110, -130]], ["before_end", 0], ["tap"], ["jump", [2000, -300], "shelf"], ["walk", [2048, -470]]],
		[["until_height", 550], ["walk", [1790, -110]], ["tap"], ["jump", [1850, -380], "shelf"], ["wait", 40], ["walk", [2040, -390]], ["tap"], ["walk", [2112, -470]]],
	]},
}

## Other ways through, each played from the same start as its stage's ROUTE.
const ALSO := {
	# No water until a pip is up.
	RINSE: [{"name": "off the treat box", "turns": [
		[["walk", [385, 130]], ["jump", [385, 57], "on:treats"], ["jump", [525, 57], "on:treat-box"]],
		[["walk", [385, 130]], ["jump", [385, 57], "on:treats"], ["jump", [460, 57], "on:treat-box"], ["jump", [525, 57], "on:p0"], ["jump", [810, -70], "stool"], ["walk", [1105, -335]], ["tap"], ["walk", [1362, -190]]],
		[["before_end", 0], ["wait", 50], ["jump", [640, -70], "soap-high"], ["jump", [830, -120], "stool"], ["walk", [1298, -190]]],
	]}],
	# The friend pours for the bone and is fetched up after it.
	EARS: [{"name": "the bone goes first", "turns": [
		[["walk", [1258, -108]], ["tap"], ["walk", [1400, -170]], ["walk", [1590, -170]]],
		[["walk", [800, -350]], ["wait", 150], ["walk", [1400, -170]], ["walk", [1590, -170]]],
		[["until_height", 550], ["walk", [1790, -110]], ["tap"], ["jump", [1850, -380], "shelf"], ["wait", 40], ["walk", [2040, -390]], ["tap"], ["walk", [2000, -290]], ["walk", [2110, -230]], ["before_end", 0], ["walk", [2120, -140]], ["tap"], ["jump", [2000, -300], "shelf"], ["walk", [2048, -470]]],
		[["until_height", 550], ["jump", [1760, -330], "shelf"], ["walk", [2112, -470]]],
	]}],
}

static var DATA := Kit.dressing({})
