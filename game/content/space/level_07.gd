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
const Set = preload("res://content/space/set_07.gd")
const TITLE := "Bath Day"
const SUMMARY := "She rolled in something. You have soap."
const COMPLETION := "She's clean. You're not."
const ENDING := "bath_day"
const RINSE := "just-a-rinse"
const EARS := "behind-the-ears"
const STAGES := {
	RINSE: {"title": "Just a Rinse", "hint_a": "Soap floats. So do you, if you sit on it.", "hint_b": "Stand on the brush and the can tips."},
	EARS: {"title": "Behind the Ears", "hint_a": "The brush doesn't mind what is heavy. A bone will do.", "hint_b": "Throw the bone up first, then jump."},
}
const PIECES := {"dish": "pedestal", "shelf-goal-pedestal": "pedestal", "soap": "07_soap", "tall-soap": "07_soap", "brush": "07_brush", "tall-brush": "07_brush", "bone": "07_bone",
	"chain": "winch", "tall-chain": "winch", "stool-goal": "07_rail", "shelf-goal": "07_hook"}
## The crate by the tall tub is also the way up again when the chain is left pulled and both are down.
const BOOSTS := {
	"stool": "Off the treat box. The friend still needs the water, and the chain that keeps it up.",
	"towels": "Off the crate, with empty hands. The bone still has to float up while a friend pours.",
	"tall-soap": "Off the crate while it floats high, with empty hands. The bone still has to float up while a friend pours.",
	"shelf": "Skill: Up past the soap. The bone still has to float up while a friend pours.",
}
const CLIMBS := {
	"towels": "Throw the bone on the brush and float up: the idea of the stage. The bone still has to come up after you.",
	"shelf": "Throw the bone on the brush and float up: the idea of the stage. The bone still has to come up after you.",
}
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
				{"block": "pad", "id": "brush", "at": [80, 270], "surface": "lawn", "owner": "p0", "height": 0, "radius": 45},
				{"block": "lever", "id": "chain", "at": [790, -260], "surface": "stool", "owner": "p0", "height": STOOL},
				_tub("soap", "soap", {"any": [{"pad_id": "brush"}, {"lever_id": "chain"}]}),
				{"block": "ring_bell", "id": "stool-goal", "at": [1330, -190], "surface": "stool", "owner": "p1", "height": STOOL, "radius": 60, "plate": true}]},
			{"id": EARS, "floors": ["stool", "towels", "shelf"], "item_starts": {"bone": "dish"},
				"throws": [
					{"id": "brush-throw", "mark": {"position_cm": [1430, -120], "surface_id": "stool", "height_cm": STOOL, "radius_cm": 34}, "to": "tall-brush", "flight_ticks": 50, "catch_cm": 40},
					{"id": "shelf-throw", "mark": {"position_cm": [1790, -110], "surface_id": "towels", "height_cm": TOWELS, "radius_cm": 34}, "to": "shelf-spot", "flight_ticks": 36, "catch_cm": 90}],
				"blocks": [
				{"block": "pad", "id": "tall-brush", "at": [800, -350], "surface": "stool", "owner": "p0", "height": STOOL, "radius": 45},
				{"block": "lever", "id": "tall-chain", "at": [1745, -225], "surface": "towels", "owner": "p0", "height": TOWELS},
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
		[["until_height", 225], ["jump", [830, -120], "stool"], ["walk", [802, -222]], ["before_end", 0], ["tap"], ["walk", [1298, -190]]],
		[["until_height", 225], ["jump", [830, -120], "stool"], ["walk", [1345, -95]], ["walk", [1362, -190]]],
	]},
	# The bone pours for whoever threw it; the friend brings it up when the chain is pulled.
	EARS: {"turns": [
		[["walk", [1258, -108]], ["tap"], ["walk", [1430, -120]], ["tap"], ["walk", [1590, -170]], ["until_height", 550], ["walk", [1760, -150]]],
		[["walk", [960, -290]], ["before_end", 0], ["walk", [818, -342]], ["tap"], ["walk", [1400, -170]], ["walk", [1590, -170]]],
		[["walk", [1756, -186]], ["before_end", 0], ["tap"], ["jump", [1850, -320], "shelf"], ["walk", [2048, -470]]],
		[["until_height", 550], ["walk", [1790, -110]], ["tap"], ["jump", [1850, -380], "shelf"], ["wait", 40], ["walk", [2040, -390]], ["tap"], ["walk", [2112, -470]]],
	]},
}

## Other ways through, each played from the same start as its stage's ROUTE.
const ALSO := {
	# No water until a pip is up.
	RINSE: [{"name": "off the treat box", "turns": [
		[["walk", [385, 130]], ["jump", [385, 57], "on:treats"], ["jump", [525, 57], "on:treat-box"]],
		[["walk", [385, 130]], ["jump", [385, 57], "on:treats"], ["jump", [460, 57], "on:treat-box"], ["jump", [525, 57], "on:p0"], ["jump", [810, -70], "stool"], ["walk", [802, -222]], ["tap"], ["walk", [1362, -190]]],
		[["before_end", 0], ["wait", 50], ["jump", [640, -70], "soap-high"], ["jump", [830, -120], "stool"], ["walk", [1298, -190]]],
	]}],
	# The friend pours for the bone and is fetched up after it.
	EARS: [{"name": "the bone goes first", "turns": [
		[["walk", [1258, -108]], ["tap"], ["walk", [1400, -90]], ["walk", [1590, -170]]],
		[["walk", [800, -350]], ["wait", 150], ["walk", [1400, -170]], ["walk", [1530, -170]]],
		[["until_height", 550], ["walk", [1790, -110]], ["tap"], ["jump", [1850, -380], "shelf"], ["wait", 40], ["walk", [2040, -390]], ["tap"], ["walk", [2000, -290]], ["walk", [1900, -200]], ["walk", [1775, -192]], ["before_end", 0], ["tap"], ["jump", [1850, -320], "shelf"], ["walk", [2048, -470]]],
		[["until_height", 550], ["jump", [1760, -330], "shelf"], ["walk", [2060, -290]], ["walk", [2160, -380]], ["walk", [2112, -470]]],
	]},
	# The chain left pulled with both down on the stool: the soap stays up, so one stands on the crate, the other goes
	# up off that head and lets the chain go.
	{"name": "out again with the chain left pulled", "turns": [
		[["walk", [1258, -108]], ["tap"], ["walk", [1430, -120]], ["tap"], ["walk", [1590, -170]], ["until_height", 550], ["walk", [1760, -150]]],
		[["walk", [960, -290]], ["before_end", 0], ["walk", [818, -342]], ["tap"], ["walk", [1100, -200]]],
		[["walk", [1756, -186]], ["before_end", 0], ["tap"], ["jump", [1450, -150], "stool"], ["jump", [1368, -310], "crate"]],
		[["tap"], ["before_end", 0], ["expect", {"open": "tall-high", "mine": "stool", "friend": "on:scenery-crate"}], ["walk", [1250, -200]], ["walk", [1480, -200]], ["walk", [1488, -305]], ["jump", [1432, -310], "crate"], ["jump", [1368, -310], "on:p0"], ["jump", [1580, -170], "tall-high"], ["walk", [1756, -186]], ["tap"], ["expect", {"open": "tall-low"}]],
		[["before_end", 0], ["walk", [1100, -200]], ["tap"], ["walk", [1400, -170]], ["walk", [1590, -170]]],
		[["before_end", 0], ["tap"], ["jump", [1850, -320], "shelf"], ["walk", [2112, -470]]],
		[["until_height", 550], ["walk", [1790, -110]], ["tap"], ["jump", [1850, -380], "shelf"], ["wait", 40], ["walk", [2040, -390]], ["tap"], ["walk", [2048, -470]]],
	]}],
}

## The dog, far off over the side of her bath: her eyes follow the bone, and each stage leaves her a little cleaner.
const DOG := ["bath", "dog", "dog_paw_l", "dog_paw_r"]
const HER_EARS := [{"parts": ["dog_pupils"], "how": "watch", "reach": 0.085}, {"parts": ["dog_ear_l"], "how": "sway", "at": [-0.88, 1.6, 0], "angle": 5.0, "rate": 0.9}]
const HER_EAR := {"parts": ["dog_ear_r"], "how": "sway", "at": [0.88, 1.6, 0], "angle": -5.0, "rate": 0.9}

static var DATA := Kit.dressing({
	"look": "bubble_bath", "obstacles": "props", "ground": {"lawn": "moon_moss", "stool": "moon_dock", "towels": "towel", "shelf": "moon_dock"},
	"far": {"leave_out": ["far_kite"], "landmark": {"model": Set.MODEL, "colors": Set.COLORS, "parts": DOG, "moves": HER_EARS + [HER_EAR], "at": [0.30, 0.175], "size": 0.67, "share": 0.05, "haze": 0.06, "tilt": [10, -8, 0],
		"stages": {
			RINSE: {"won": {"parts": DOG + ["dog_stripe"]}},
			EARS: {"parts": DOG + ["dog_stripe"], "at": [-0.30, 0.13], "size": 0.86, "tilt": [10, 10, 0], "won": {"moves": HER_EARS + [{"parts": ["dog_ear_clean"], "how": "sway", "at": [0.88, 1.6, 0], "angle": -5.0, "rate": 0.9}], "ducks": true}}}}},
	"props": {
		"*": [
			{"kind": "07_shampoo", "at": [1030, -396], "surface": "stool", "rot": -14},
			{"kind": "07_dish", "at": [1040, -80], "surface": "stool"},
			{"kind": "07_suds", "at": [930, -52], "surface": "stool", "size": 0.8},
			{"kind": "07_bubbles", "at": [1150, -330], "surface": "stool"}],
		RINSE: [
			{"kind": "07_treat_tin", "at": [385, 57], "surface": "lawn"}, {"kind": "07_treat_box", "at": [487, 57], "surface": "lawn"},
			{"kind": "07_biscuits", "at": [285, 66], "surface": "lawn"}, {"kind": "07_lead_post", "at": [44, 60], "surface": "lawn"},
			{"kind": "07_puddle", "at": [330, 250], "surface": "lawn"}, {"kind": "07_print", "at": [238, 262], "surface": "lawn", "rot": 80}, {"kind": "07_print", "at": [172, 300], "surface": "lawn", "rot": 105},
			{"kind": "07_print", "at": [420, 205], "surface": "lawn", "rot": 60}, {"kind": "07_sponge", "at": [655, 356], "surface": "lawn", "rot": -20}, {"kind": "07_duck", "at": [640, 226], "surface": "lawn", "rot": -30},
			{"kind": "07_suds", "at": [566, 34], "surface": "lawn", "size": 0.7}, {"kind": "07_bubbles", "at": [250, 160], "surface": "lawn"}, {"kind": "07_bubbles", "at": [560, 300], "surface": "lawn"}],
		EARS: [
			{"kind": "07_duck", "at": [2180, -70], "surface": "towels", "rot": -40},
			{"kind": "07_bubbles", "at": [2000, -80], "surface": "towels"}, {"kind": "07_shampoo", "at": [1730, -508], "surface": "shelf", "size": 0.7, "color": "f08f86", "rot": 12},
			{"kind": "07_suds", "at": [2206, -310], "surface": "shelf"}, {"kind": "07_sponge", "at": [1330, -396], "surface": "stool", "rot": 24},
			{"kind": "crate", "at": [1400, -310], "surface": "stool", "size": 2.5}]},
	"space": {"builds": [{"kind": "07_stool", "at": [1110, -230], "surface": "stool"}, {"kind": "07_towels", "at": [1970, -140], "surface": "towels"}, {"kind": "07_stool", "at": [1970, -410], "surface": "shelf", "size": 0.73}], "drift": [
		{"props": [{"kind": "07_bubbles", "at": [0, 0], "size": 2.6}], "at": [-1.6, 0.4, 3.0], "bob": 0.3, "slide": [0.05, 0]},
		{"props": [{"kind": "07_bubbles", "at": [0, 0], "size": 3.4}], "at": [9.6, 0.2, 2.6], "bob": 0.35, "slide": [0.04, 0]},
		{"props": [{"kind": "07_duck", "at": [0, 0], "size": 1.4}], "at": [5.0, -1.2, 5.6], "bob": 0.16, "turn": 0.3},
		{"props": [{"kind": "07_bubbles", "at": [0, 0], "size": 2.2}], "at": [13.6, 3.4, 1.4], "bob": 0.3}]},
})
