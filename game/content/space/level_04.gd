extends RefCounted
## Space level 4, The Night Train: one railway line from west to east, and the train on it is the stairs.
##
##   platform (0)          quay one (265)      signal box (270)     quay two (265)      low quay (0)  ring post (265)
##   ==home==>  ........... ==one==> ........... ==box==|barrier ..... ==two==> ......... ==ring==>
##
## The train runs east while anyone stands on a signal and rolls back west when nobody does. Its wagons go up like
## steps: flat wagon 0, van 90, coach 180. A jump rises 100, so only the coach's roof reaches a quay.
##   1 One pip holds the signal, the other climbs the wagons and jumps off the roof, then sends the train for the first.
##   2 A barrier stops the train under the signal box. Its lever lets the train go, without whoever pulled it, so they
##     drop onto it as it goes by again.
##   3 Hands that carry can't jump, so the mail sack is thrown: over to the low quay, then up to the high one. The
##     train is the way up after it, for as long as the friend stands on the signal.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "The Night Train"
const SUMMARY := "The last train of the night, and you are the crew."
const COMPLETION := "The night train is running again."
const STAGES := {
	"all-aboard": {"title": "All Aboard", "hint_a": "The train goes while someone stands on the signal.", "hint_b": "Only the tallest roof is high enough for the quay."},
	"hop-off": {"title": "Hop Off Between Stops", "hint_a": "The train stops at the barrier. The lever is up in the signal box.", "hint_b": "A train that went past once will come past again."},
	"the-mail": {"title": "The Mail", "hint_a": "No jumping with the sack. Throw it.", "hint_b": "The train is your stairs, as long as it stays."},
}
const PIECES := {}
## Off a friend's head on the tug's bonnet the first dock is in reach: no hint says so.
const BOOSTS := ["quay-one"]
const QUAY := 265
const BOX := 270
## The train, tail to nose: each car's length, height and how far its tail is from the train's (cm).
const CARS := {"flat": [190, 0, 0], "van": [190, 90, 200], "coach": [190, 180, 400], "cab": [90, 180, 600], "boiler": [160, 110, 700]}
const TRACK := [-200, -40]
## Where the train's tail stands at each stop.
const STOPS := {"home": 0, "one": 720, "box": 1630, "two": 2640, "ring": 4230}
## As fast as a pip walks.
const PACE := 240

## The train on a stage: every car a platform with the same stops, {stop: when}.
static func _train(stops: Dictionary) -> Array:
	var blocks: Array = []
	for car: String in CARS:
		var at: Dictionary = {}
		for stop: String in stops: at["%s-%s" % [car, stop]] = stops[stop]
		blocks.append({"block": "platform", "id": car, "stops": at, "pace_cm": PACE})
	return blocks

static func _decks() -> Array:
	var ends := {"home": ["platform", "quay-one"], "one": ["platform", "quay-one"], "box": ["quay-one", "signal-box"], "two": ["quay-one", "quay-two"], "ring": ["low-quay", "ring-post"]}
	var found: Array = []
	for car: String in CARS:
		for stop: String in STOPS:
			var tail: int = STOPS[stop] + CARS[car][2]
			found.append({"id": "%s-%s" % [car, stop], "rect_cm": [tail, TRACK[0], tail + CARS[car][0], TRACK[1]], "from_surface": ends[stop][0], "to_surface": ends[stop][1], "height_cm": CARS[car][1]})
	return found

static func _signal(id: String, at: Array, surface: String) -> Dictionary:
	return {"block": "pad", "id": id, "at": at, "surface": surface, "owner": "p0", "height": 0 if surface == "platform" else QUAY}

static func source() -> Dictionary:
	var one := {"any": [{"pad_id": "signal-home"}, {"pad_id": "signal-one"}]}
	var two := {"any": [{"pad_id": "signal-one"}, {"pad_id": "signal-two"}]}
	var ring := {"any": [{"pad_id": "signal-two"}, {"pad_id": "signal-ring"}]}
	return {
		"turn_limits": {"a_ticks": 3600, "b_ticks": 3600},
		"starts": {"p0": {"position_cm": [120, 150], "height_cm": 0, "surface_id": "platform"}, "p1": {"position_cm": [240, 210], "height_cm": 0, "surface_id": "platform"}},
		"items": [{"id": "sack", "at": "sack-rest"}],
		"item_spots": [{"id": "sack-rest", "surface_id": "quay-two", "position_cm": [3300, -440], "height_cm": QUAY}, {"id": "low-net", "surface_id": "low-quay", "position_cm": [4400, 200], "height_cm": 0},
			{"id": "high-net", "surface_id": "ring-post", "position_cm": [4760, -400], "height_cm": QUAY}],
		"islands": [{"id": "platform", "rect_cm": [-260, -40, 860, 330], "height_cm": 0}, {"id": "quay-one", "rect_cm": [1010, -560, 1570, -200], "height_cm": QUAY},
			{"id": "signal-box", "rect_cm": [2045, -440, 2560, -200], "height_cm": BOX}, {"id": "quay-two", "rect_cm": [3045, -560, 3580, -200], "height_cm": QUAY},
			{"id": "low-quay", "rect_cm": [4220, -40, 4860, 320], "height_cm": 0}, {"id": "ring-post", "rect_cm": [4560, -560, 5280, -200], "height_cm": QUAY}],
		"bridges": _decks(),
		"stages": [
			{"id": "all-aboard", "blocks": [_signal("signal-home", [-150, 40], "platform"), _signal("signal-one", [1500, -260], "quay-one")] + _train({"home": {"not": one}, "one": one}) + [
				{"block": "ring_bell", "id": "lamp-one", "at": [1290, -440], "surface": "quay-one", "owner": "p1", "height": QUAY, "radius": 60, "plate": true}]},
			{"id": "hop-off", "blocks": [_signal("signal-one", [1500, -260], "quay-one"), _signal("signal-two", [3510, -260], "quay-two"),
				{"block": "lever", "id": "barrier", "at": [2480, -290], "surface": "signal-box", "owner": "p0", "height": BOX}]
				+ _train({"one": {"not": two}, "box": {"all": [two, {"not": {"lever_id": "barrier"}}]}, "two": {"all": [two, {"lever_id": "barrier"}]}}) + [
				{"block": "ring_bell", "id": "lamp-two", "at": [3140, -440], "surface": "quay-two", "owner": "p0", "height": QUAY, "radius": 60, "plate": true}]},
			{"id": "the-mail", "item_starts": {"sack": "sack-rest"},
				"throws": [{"id": "throw-over", "mark": {"position_cm": [3530, -400], "surface_id": "quay-two", "height_cm": QUAY, "radius_cm": 34}, "to": "low-net", "flight_ticks": 70, "catch_cm": 90},
					{"id": "throw-up", "mark": {"position_cm": [4680, 230], "surface_id": "low-quay", "height_cm": 0, "radius_cm": 34}, "to": "high-net", "flight_ticks": 70, "catch_cm": 90}],
				"blocks": [_signal("signal-two", [3510, -260], "quay-two"), _signal("signal-ring", [5210, -260], "ring-post")] + _train({"two": {"not": ring}, "ring": ring}) + [
				{"block": "ring_bell", "id": "lamp-ring", "at": [5040, -440], "surface": "ring-post", "owner": "p1", "height": QUAY, "radius": 60, "plate": true, "when": {"item_id": "sack", "carried": true}}]},
		]}

const ROUTE := {
	"all-aboard": {"turns": [
		[["walk", [560, 200]], ["wait", 60], ["walk", [-150, 40]], ["wait", 200], ["walk", [-90, 160]], ["wait", 10]],
		[["walk", [150, 0]], ["walk", [150, -120]], ["jump", [260, -120], "van-home"], ["jump", [470, -120], "coach-home"], ["until_x", 1130], ["jump", [1200, -300], "quay-one"], ["walk", [1500, -260]], ["wait", 370], ["walk", [1318, -440]], ["wait", 10]],
		[["walk", [780, 100]], ["wait", 20], ["walk", [780, -120]], ["jump", [980, -120], "van-one"], ["jump", [1190, -120], "coach-one"], ["jump", [1240, -300], "quay-one"], ["walk", [1265, -440]]],
	]},
	"hop-off": {"turns": [
		[["walk", [1440, -330]], ["wait", 60], ["walk", [1500, -260]], ["wait", 210], ["walk", [1440, -330]], ["wait", 130], ["walk", [1500, -260]], ["wait", 290], ["walk", [1440, -330]], ["wait", 10]],
		[["walk", [1250, -225]], ["walk", [1250, -120]], ["until_x", 2140], ["jump", [2180, -300], "signal-box"], ["walk", [2435, -290]], ["tap"], ["walk", [2300, -225]], ["until_deck", "flat", 1000], ["until_deck", "coach", 1800], ["walk", [2300, -120]], ["until_deck", "flat", 2620], ["wait", 10], ["jump", [3150, -300], "quay-two"],
			["walk", [3420, -330]], ["until_deck", "flat", 725], ["wait", 45], ["walk", [3510, -260]], ["wait", 290], ["walk", [3115, -440]], ["wait", 10]],
		[["walk", [1250, -225]], ["until_deck", "flat", 740], ["wait", 10], ["walk", [1250, -120]], ["until_deck", "flat", 2620], ["wait", 10], ["jump", [3150, -300], "quay-two"], ["walk", [3168, -440]], ["wait", 60]],
	]},
	"the-mail": {"turns": [
		[["walk", [3300, -400]], ["tap"], ["walk", [3530, -400]], ["tap"], ["wait", 30], ["walk", [3510, -260]], ["wait", 540], ["walk", [3440, -330]], ["wait", 10]],
		[["walk", [3140, -225]], ["walk", [3140, -120]], ["until_deck", "flat", 4210], ["wait", 10], ["walk", [4700, 60]], ["walk", [4400, 185]], ["tap"], ["walk", [4680, 230]], ["tap"], ["walk", [4600, 0]], ["jump", [4560, -120], "van-ring"], ["jump", [4680, -120], "coach-ring"], ["jump", [4700, -300], "ring-post"], ["walk", [4760, -385]], ["tap"], ["walk", [4992, -330]], ["tap"], ["walk", [4960, -250]], ["until_deck", "flat", 2660], ["wait", 45], ["walk", [5210, -260]], ["wait", 270], ["walk", [5068, -440]], ["wait", 10]],
		[["walk", [3140, -225]], ["until_deck", "flat", 2660], ["wait", 10], ["walk", [3140, -120]], ["until_deck", "flat", 4210], ["wait", 10], ["jump", [4700, -300], "ring-post"], ["walk", [5015, -440]], ["wait", 60]],
	]},
}

static var DATA := Kit.dressing({
	"look": "ringed_giant", "ground": {"*": "moon_dock"},
	"props": {"*": []},
})
