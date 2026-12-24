extends RefCounted
## Space level 7, Tea with a Giant: a tea table, and two pips the size of its sugar. Tea lifts whatever floats on it.
##
##   1 Pour Me One         cloth (0), a biscuit in the cup (0 up to 225), stand (310)
##   2 The Cherry on Top   stand (310), a biscuit in the tall cup (310 up to 550), cake (550), icing (640)
##
## A jump rises 100 cm and a pip's head is 84 cm up.
##   1 Weight on the spoon tips the pot, and the tea lifts the biscuit until the spoon is let go. The string on the
##     stand ties the pot over, so the tea stays up. From the sugar box the stand is within a jump off a friend's head.
##   2 The cherry is weight too: thrown onto the spoon it pours for whoever threw it. But it has to come up as well, and
##     hands that carry can't jump, so somebody else pours for the pip that brings it.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "Tea with a Giant"
const SUMMARY := "He put his chin down for a minute. That was a while ago."
const COMPLETION := "Best tea he's ever had."
const POUR := "pour-me-one"
const CHERRY := "the-cherry-on-top"
const STAGES := {
	POUR: {"title": "Pour Me One", "hint_a": "Tea lifts a biscuit. A biscuit lifts you.", "hint_b": "Stand on the spoon and the teapot pours."},
	CHERRY: {"title": "The Cherry on Top", "hint_a": "The spoon only wants something heavy.", "hint_b": "Throw it up to the icing, then go after it."},
}
const PIECES := {"spoon": "pan", "tall-spoon": "pan", "bowl": "pedestal", "cherry-goal-pedestal": "pedestal"}
## Up off a friend's head from the sugar box.
const BOOSTS := ["stand"]
const STAND := 310
const CAKE := 550
const ICING := 640
const CUP := [560, -160, 720, 0]
const TALL := [1500, -260, 1680, -80]

static func source() -> Dictionary:
	return {
		"starts": {"p0": {"position_cm": [470, 200], "height_cm": 0, "surface_id": "cloth"}, "p1": {"position_cm": [430, 330], "height_cm": 0, "surface_id": "cloth"}},
		"items": [{"id": "cherry", "at": "bowl"}],
		"item_spots": [
			{"id": "bowl", "surface_id": "stand", "position_cm": [1240, -80], "height_cm": STAND},
			{"id": "tall-spoon", "surface_id": "stand", "position_cm": [800, -350], "height_cm": STAND},
			{"id": "icing-spot", "surface_id": "icing", "position_cm": [1850, -390], "height_cm": ICING}],
		"islands": [
			{"id": "cloth", "rect_cm": [0, 0, 720, 420], "height_cm": 0}, {"id": "stand", "rect_cm": [720, -440, 1500, -20], "height_cm": STAND},
			{"id": "cake", "rect_cm": [1680, -260, 2260, -20], "height_cm": CAKE}, {"id": "icing", "rect_cm": [1680, -560, 2260, -260], "height_cm": ICING}],
		"bridges": [
			_stop("biscuit-low", CUP, "cloth", "stand", 0), _stop("biscuit-high", CUP, "cloth", "stand", 225),
			_stop("tall-low", TALL, "stand", "cake", STAND), _stop("tall-high", TALL, "stand", "cake", CAKE)],
		"obstacles": [
			{"id": "sugar", "rect_cm": [350, 24, 420, 90], "surface_id": "cloth", "top_cm": 85},
			{"id": "sugar-box", "rect_cm": [424, 20, 550, 94], "surface_id": "cloth", "top_cm": 170}],
		"stages": [
			{"id": POUR, "blocks": [
				{"block": "pad", "id": "spoon", "at": [80, 270], "surface": "cloth", "owner": "p0", "height": 0},
				{"block": "lever", "id": "string", "at": [1110, -370], "surface": "stand", "owner": "p0", "height": STAND},
				_cup("biscuit", "biscuit", {"any": [{"pad_id": "spoon"}, {"lever_id": "string"}]}),
				{"block": "ring_bell", "id": "stand-goal", "at": [1330, -190], "surface": "stand", "owner": "p1", "height": STAND, "radius": 60, "plate": true}]},
			{"id": CHERRY, "item_starts": {"cherry": "bowl"},
				"throws": [
					{"id": "spoon-throw", "mark": {"position_cm": [1430, -120], "surface_id": "stand", "height_cm": STAND, "radius_cm": 34}, "to": "tall-spoon", "flight_ticks": 50, "catch_cm": 60},
					{"id": "icing-throw", "mark": {"position_cm": [1790, -110], "surface_id": "cake", "height_cm": CAKE, "radius_cm": 34}, "to": "icing-spot", "flight_ticks": 50, "catch_cm": 90}],
				"blocks": [
				# The first pot stays tied over, so whoever drops to the cloth climbs the sugar and is back up.
				_cup("biscuit", "biscuit", {"all": []}),
				{"block": "pad", "id": "tall-spoon", "at": [800, -350], "surface": "stand", "owner": "p0", "height": STAND},
				{"block": "lever", "id": "tall-string", "at": [2140, -110], "surface": "cake", "owner": "p0", "height": CAKE},
				_cup("tall-biscuit", "tall", {"any": [{"pad_id": "tall-spoon"}, {"item_id": "cherry", "spot_id": "tall-spoon"}, {"lever_id": "tall-string"}]}),
				{"block": "ring_bell", "id": "cherry-goal", "at": [2080, -480], "surface": "icing", "owner": "p1", "height": ICING, "radius": 60, "plate": true, "when": {"item_id": "cherry", "carried": true}}]}]}

static func _stop(id: String, rect: Array, from: String, to: String, height: int) -> Dictionary:
	return {"id": id, "rect_cm": rect, "from_surface": from, "to_surface": to, "height_cm": height}

## A biscuit up while its pot pours.
static func _cup(id: String, stops: String, pours: Dictionary) -> Dictionary:
	return {"block": "platform", "id": id, "stops": {stops + "-low": {"not": pours}, stops + "-high": pours}}

const ROUTE := {
	# One sits on the biscuit, the other pours, gets on in turn, and the first ties the pot over from the stand.
	POUR: {"turns": [
		[["walk", [600, 116]], ["walk", [660, -80]]],
		[["walk", [80, 270]], ["wait", 100], ["walk", [380, 200]], ["walk", [590, 116]], ["walk", [600, -60]]],
		[["until_height", 225], ["jump", [830, -120], "stand"], ["walk", [1105, -335]], ["before_end", 0], ["tap"], ["walk", [1298, -190]]],
		[["until_height", 225], ["jump", [830, -120], "stand"], ["walk", [1362, -190]]],
	]},
	# The cherry pours for whoever threw it; the friend brings it up when the string is pulled.
	CHERRY: {"turns": [
		[["walk", [1258, -108]], ["tap"], ["walk", [1430, -120]], ["tap"], ["walk", [1590, -170]], ["until_height", 550], ["walk", [1760, -150]]],
		[["walk", [840, -330]], ["before_end", 0], ["tap"], ["walk", [1400, -170]], ["walk", [1590, -170]]],
		[["walk", [2110, -130]], ["before_end", 0], ["tap"], ["jump", [2000, -300], "icing"], ["walk", [2048, -470]]],
		[["until_height", 550], ["walk", [1790, -110]], ["tap"], ["jump", [1850, -380], "icing"], ["wait", 30], ["walk", [2040, -390]], ["tap"], ["walk", [2112, -470]]],
	]},
}

## Other ways through, each played from the same start as its stage's ROUTE.
const ALSO := {
	# The sugar tower: no tea until a pip is up.
	POUR: [{"name": "the sugar tower", "turns": [
		[["walk", [385, 130]], ["jump", [385, 57], "on:sugar"], ["jump", [525, 57], "on:sugar-box"]],
		[["walk", [385, 130]], ["jump", [385, 57], "on:sugar"], ["jump", [460, 57], "on:sugar-box"], ["jump", [525, 57], "on:p0"], ["jump", [810, -70], "stand"], ["walk", [1105, -335]], ["tap"], ["walk", [1362, -190]]],
		[["before_end", 0], ["wait", 50], ["jump", [640, -70], "biscuit-high"], ["jump", [830, -120], "stand"], ["walk", [1298, -190]]],
	]}],
	# The friend pours for the cherry and is fetched up after it.
	CHERRY: [{"name": "the cherry goes first", "turns": [
		[["walk", [1258, -108]], ["tap"], ["walk", [1400, -170]], ["walk", [1590, -170]]],
		[["walk", [800, -350]], ["wait", 150], ["walk", [1400, -170]], ["walk", [1590, -170]]],
		[["until_height", 550], ["walk", [1790, -110]], ["tap"], ["jump", [1850, -380], "icing"], ["wait", 30], ["walk", [2040, -390]], ["tap"], ["walk", [2000, -290]], ["walk", [2110, -230]], ["before_end", 0], ["walk", [2120, -140]], ["tap"], ["jump", [2000, -300], "icing"], ["walk", [2048, -470]]],
		[["until_height", 550], ["jump", [1760, -330], "icing"], ["walk", [2112, -470]]],
	]}],
}

static var DATA := Kit.dressing({})
