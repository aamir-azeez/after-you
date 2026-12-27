extends RefCounted
## Space level 4, Lost Luggage: an airport's luggage train runs on one line from west to east, and it is the stairs.
##
##   platform (0)          quay one (265)      signal box (270)     quay two (265)      low quay (0)  ring post (265)
##   ==home==>  ........... ==one==> ........... ==box==|barrier ..... ==two==> ......... ==ring==>
##
## The train runs east while anyone stands on a paddle board and rolls back west when nobody does. Its cars go up like
## steps: flat cart 0, cage cart 90, tall box 180. A jump rises 100, so only the box's roof reaches a dock.
##   1 One pip stands on the board, the other climbs the carts and jumps off the roof, then sends the train for the first.
##   2 A striped arm stops the train at the booth. Its lever lets the train go, without whoever pulled it, so they
##     drop onto it as it goes by again.
##   3 Hands that carry can't jump, so the yellow suitcase is thrown: over to the low dock, then up to the high one. The
##     gap by the second dock keeps full hands off the train there, so the throw is the only way over for the case. The
##     train is the way up after it, for as long as the friend stands on the board.
##     The low dock has a board too, so two pips down there can still call the train.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "Lost Luggage"
const SUMMARY := "One yellow suitcase missed its plane. Go and get it."
const COMPLETION := "Nothing to declare."
const STAGES := {
	"all-aboard": {"title": "Ride on the Luggage", "hint_a": "The train goes while somebody stands on the square by a paddle post.", "hint_b": "Only the tall box is high enough for the dock."},
	"hop-off": {"title": "Off at the Barrier", "hint_a": "The lever for the striped arm is up by the booth.", "hint_b": "Missed the train? It will be back."},
	"the-mail": {"title": "The Yellow Suitcase", "hint_a": "You can't jump with a suitcase. You can throw it.", "hint_b": "The box is your way up, while somebody stands on the square by a post."},
}
const PIECES := {"flat": "04_cart_flat", "van": "04_cart_cage", "coach": "04_cart_box", "cab": "04_tug_cab", "boiler": "04_tug_nose",
	"signal-home": "04_paddle_post", "signal-one": "04_paddle_post", "signal-two": "04_paddle_post", "signal-ring": "04_paddle_post", "signal-low": "04_paddle_post", "barrier": "04_barrier", "sack": "04_suitcase_sock", "lamp-ring-pedestal": "04_trolley", "low-net": "04_net", "high-net": "04_net"}
const ENDING := "lost_luggage"
const BOOSTS := {
	"quay-one": "Off the tug's bonnet. The friend left behind still needs the train sent back.",
	"signal-box": "Skill: Over the shut barrier. The friend left behind still needs the train and the signal.",
	"quay-two": "Skill: On from the signal box. The friend left behind still needs the train and the signal.",
	"low-quay": "Skill: Over the water with no train. The sack still has to ride it.",
	"ring-post": "Skill: Up from the low quay. The sack still has to ride the train.",
}
const CLIMBS := {
	"signal-box": "Step off the board and hop on as the train comes back past. The striped arm still stops it there.",
	"low-quay": "Step off the board and hop on as the train comes back past. The case still has to be thrown up.",
}
## The case waits in a net until it is picked up.
const RESTS := ["throw-over", "throw-up"]
const QUAY := 265
const BOX := 270
## The train, tail to nose: each car's length, height and how far its tail is from the train's (cm).
const CARS := {"flat": [190, 0, 0], "van": [190, 90, 200], "coach": [190, 180, 400], "cab": [90, 180, 600], "boiler": [160, 110, 700]}
const TRACK := [-200, -40]
## Where the train's tail stands at each stop.
const STOPS := {"home": 0, "one": 720, "box": 1630, "two": 2640, "ring": 4230}
## A little faster than a pip walks.
const PACE := 300

## The train on a stage: every car a platform with the same stops, {stop: when}.
static func _train(stops: Dictionary) -> Array:
	var blocks: Array = []
	for car: String in CARS:
		var at: Dictionary = {}
		for stop: String in stops: at["%s-%s" % [car, stop]] = stops[stop]
		blocks.append({"block": "platform", "id": car, "stops": at, "pace_cm": PACE})
	return blocks

static func _decks() -> Array:
	# A stop is there on every stage that has both its floors.
	var ends := {"home": ["platform", "quay-one"], "one": ["quay-one", "quay-one"], "box": ["quay-one", "signal-box"], "two": ["quay-two", "quay-two"], "ring": ["low-quay", "ring-post"]}
	var found: Array = []
	for car: String in CARS:
		for stop: String in STOPS:
			var tail: int = STOPS[stop] + CARS[car][2]
			found.append({"id": "%s-%s" % [car, stop], "rect_cm": [tail, TRACK[0], tail + CARS[car][0], TRACK[1]], "from_surface": ends[stop][0], "to_surface": ends[stop][1], "height_cm": CARS[car][1]})
	return found

static func _signal(id: String, at: Array, surface: String) -> Dictionary:
	return {"block": "pad", "id": id, "at": at, "surface": surface, "owner": "p0", "height": 0 if surface in ["platform", "low-quay"] else QUAY}

static func source() -> Dictionary:
	var one := {"any": [{"pad_id": "signal-home"}, {"pad_id": "signal-one"}]}
	var two := {"any": [{"pad_id": "signal-one"}, {"pad_id": "signal-two"}]}
	var ring := {"any": [{"pad_id": "signal-two"}, {"pad_id": "signal-low"}, {"pad_id": "signal-ring"}]}
	return {
		"turn_limits": {"a_ticks": 3600, "b_ticks": 3600},
		"starts": {"p0": {"position_cm": [120, 150], "height_cm": 0, "surface_id": "platform"}, "p1": {"position_cm": [310, 60], "height_cm": 0, "surface_id": "platform"}},
		"items": [{"id": "sack", "at": "sack-rest"}],
		"item_spots": [{"id": "sack-rest", "surface_id": "quay-two", "position_cm": [3300, -440], "height_cm": QUAY, "radius_cm": 70}, {"id": "low-net", "surface_id": "low-quay", "position_cm": [4400, 200], "height_cm": 0, "radius_cm": 70},
			{"id": "high-net", "surface_id": "ring-post", "position_cm": [4760, -400], "height_cm": QUAY, "radius_cm": 70}],
		"islands": [{"id": "platform", "rect_cm": [-260, -40, 860, 330], "height_cm": 0}, {"id": "quay-one", "rect_cm": [1010, -560, 1570, -200], "height_cm": QUAY},
			{"id": "signal-box", "rect_cm": [2060, -440, 2560, -200], "height_cm": BOX}, {"id": "quay-two", "rect_cm": [3080, -560, 3580, -230], "height_cm": QUAY},
			{"id": "low-quay", "rect_cm": [4220, -40, 4860, 320], "height_cm": 0}, {"id": "ring-post", "rect_cm": [4560, -560, 5280, -200], "height_cm": QUAY}],
		"bridges": _decks(),
		"stages": [
			{"id": "all-aboard", "floors": ["platform", "quay-one"], "blocks": [_signal("signal-home", [-150, 40], "platform"), _signal("signal-one", [1420, -260], "quay-one")] + _train({"home": {"not": one}, "one": one}) + [
				{"block": "ring_bell", "id": "lamp-one", "at": [1290, -440], "surface": "quay-one", "owner": "p1", "height": QUAY, "radius": 60, "plate": true}]},
			{"id": "hop-off", "floors": ["quay-one", "signal-box", "quay-two"], "blocks": [_signal("signal-one", [1420, -260], "quay-one"), _signal("signal-two", [3510, -260], "quay-two"),
				{"block": "lever", "id": "barrier", "at": [2480, -290], "surface": "signal-box", "owner": "p0", "height": BOX}]
				+ _train({"one": {"not": two}, "box": {"all": [two, {"not": {"lever_id": "barrier"}}]}, "two": {"all": [two, {"lever_id": "barrier"}]}}) + [
				{"block": "ring_bell", "id": "lamp-two", "at": [3140, -440], "surface": "quay-two", "owner": "p0", "height": QUAY, "radius": 60, "plate": true}]},
			{"id": "the-mail", "floors": ["quay-two", "low-quay", "ring-post"], "item_starts": {"sack": "sack-rest"},
				"throws": [{"id": "throw-over", "mark": {"position_cm": [3420, -400], "surface_id": "quay-two", "height_cm": QUAY, "radius_cm": 34}, "to": "low-net", "flight_ticks": 70, "catch_cm": 90},
					{"id": "throw-up", "mark": {"position_cm": [4680, 230], "surface_id": "low-quay", "height_cm": 0, "radius_cm": 34}, "to": "high-net", "flight_ticks": 70, "catch_cm": 90}],
				"blocks": [_signal("signal-two", [3510, -260], "quay-two"), _signal("signal-low", [4262, 285], "low-quay"), _signal("signal-ring", [5210, -260], "ring-post")] + _train({"two": {"not": ring}, "ring": ring}) + [
				{"block": "ring_bell", "id": "lamp-ring", "at": [5040, -440], "surface": "ring-post", "owner": "p1", "height": QUAY, "radius": 60, "plate": true, "when": {"item_id": "sack", "carried": true}}]},
		]}

const ROUTE := {
	"all-aboard": {"turns": [
		[["walk", [400, 215]], ["wait", 55], ["walk", [-150, 40]], ["wait", 140], ["walk", [-90, 160]], ["wait", 10]],
		[["walk", [150, 0]], ["walk", [150, -120]], ["jump", [260, -120], "van-home"], ["jump", [470, -120], "coach-home"], ["until_x", 1130], ["jump", [1200, -300], "quay-one"], ["walk", [1420, -260]], ["wait", 330], ["walk", [1318, -440]], ["wait", 10]],
		[["walk", [780, 100]], ["walk", [780, -120]], ["jump", [980, -120], "van-one"], ["jump", [1190, -120], "coach-one"], ["jump", [1240, -300], "quay-one"], ["walk", [1265, -440]], ["wait", 60]],
	]},
	"hop-off": {"turns": [
		[["walk", [1320, -240]], ["wait", 60], ["walk", [1420, -260]], ["wait", 150], ["walk", [1320, -240]], ["wait", 100], ["walk", [1420, -260]], ["wait", 230], ["walk", [1320, -240]], ["wait", 10]],
		[["walk", [1250, -225]], ["walk", [1250, -120]], ["until_x", 2140], ["jump", [2180, -300], "signal-box"], ["walk", [2435, -290]], ["tap"], ["walk", [2300, -225]], ["until_deck", "flat", 1000], ["until_deck", "coach", 1800], ["walk", [2300, -120]], ["until_deck", "flat", 2620], ["wait", 10], ["jump", [3150, -300], "quay-two"],
			["walk", [3420, -258]], ["until_deck", "flat", 725], ["wait", 45], ["walk", [3510, -260]], ["wait", 300], ["walk", [3115, -440]], ["wait", 10]],
		[["walk", [1250, -225]], ["until_deck", "flat", 740], ["wait", 10], ["walk", [1250, -120]], ["until_deck", "flat", 2620], ["wait", 10], ["jump", [3150, -300], "quay-two"], ["walk", [3168, -440]], ["wait", 60]],
	]},
	"the-mail": {"turns": [
		[["walk", [3110, -330]], ["walk", [3300, -412]], ["tap"], ["walk", [3420, -400]], ["tap"], ["wait", 30], ["walk", [3510, -260]], ["wait", 440], ["walk", [3420, -258]], ["wait", 10]],
		[["walk", [3140, -250]], ["jump", [3140, -120], "coach-two"], ["until_deck", "flat", 4210], ["wait", 10], ["walk", [4700, 60]], ["walk", [4400, 185]], ["tap"], ["walk", [4680, 230]], ["tap"], ["walk", [4600, 0]], ["jump", [4560, -120], "van-ring"], ["jump", [4680, -120], "coach-ring"], ["jump", [4700, -300], "ring-post"], ["walk", [4760, -385]], ["tap"], ["walk", [4992, -330]], ["tap"], ["walk", [4960, -250]], ["until_deck", "flat", 2660], ["wait", 80], ["walk", [5210, -260]], ["wait", 200], ["walk", [5068, -440]], ["wait", 10]],
		[["walk", [3140, -250]], ["until_deck", "flat", 2660], ["wait", 10], ["jump", [3140, -120], "coach-two"], ["until_deck", "flat", 4210], ["wait", 10], ["jump", [4700, -300], "ring-post"], ["walk", [5015, -440]], ["wait", 60]],
	]},
}

## Both down on the low dock with the train gone back: its own board calls it.
const STUCK := {"the-mail": {"from": {"players": {"p0": [4300, 150, "low-quay"], "p1": [4500, 60, "low-quay"]}}, "out": "ring-post", "turns": [
	[["walk", [4262, 285]], ["wait", 60]],
	[["until_deck", "flat", 4225], ["wait", 10], ["walk", [4600, 0]], ["jump", [4560, -120], "van-ring"], ["jump", [4680, -120], "coach-ring"], ["jump", [4700, -300], "ring-post"], ["walk", [5210, -260]], ["wait", 20]],
	[["before_end", 0], ["walk", [4262, 190]], ["walk", [4600, 0]], ["jump", [4560, -120], "van-ring"], ["jump", [4680, -120], "coach-ring"], ["jump", [4700, -300], "ring-post"], ["wait", 10]],
]}}

## What stands on each floor: a stage dresses only the floors it has.
const ON_PLATFORM := [
	# The check-in floor: cases nobody has come for, and the board that says so.
	{"kind": "04_arrivals", "at": [-190, 180], "surface": "platform", "rot": 62}, {"kind": "04_bags", "at": [20, 280], "surface": "platform"}, {"kind": "04_bag", "at": [130, 285], "surface": "platform", "variant": 1, "color": "63b0a8"},
	{"kind": "04_goose", "at": [420, 270], "surface": "platform", "rot": -30}, {"kind": "04_bags", "at": [560, 285], "surface": "platform", "color": "7fa3b8", "rot": 8}, {"kind": "04_cone", "at": [820, 20], "surface": "platform"}, {"kind": "04_cone", "at": [820, 290], "surface": "platform"}]
const ON_QUAY_ONE := [{"kind": "04_bags", "at": [1080, -500], "surface": "quay-one"}, {"kind": "04_cone", "at": [1050, -240], "surface": "quay-one"}, {"kind": "04_bag", "at": [1480, -510], "surface": "quay-one", "variant": 2, "color": "d96f5c"}]
const ON_BOX := [{"kind": "04_booth", "at": [2300, -380], "surface": "signal-box", "size": 0.8}, {"kind": "04_bag", "at": [2110, -400], "surface": "signal-box", "variant": 0}, {"kind": "04_goose", "at": [2420, -400], "surface": "signal-box", "rot": 20}]
const ON_QUAY_TWO := [{"kind": "04_bags", "at": [3440, -515], "surface": "quay-two", "color": "63b0a8"}, {"kind": "04_cone", "at": [3548, -538], "surface": "quay-two"}]
const ON_RING := [{"kind": "04_bags", "at": [4540, 285], "surface": "low-quay"}, {"kind": "04_goose", "at": [4800, 60], "surface": "low-quay", "rot": -60}, {"kind": "04_cone", "at": [4810, 280], "surface": "low-quay"},
	{"kind": "04_bags", "at": [4620, -510], "surface": "ring-post", "color": "7fa3b8"}, {"kind": "04_cone", "at": [5240, -500], "surface": "ring-post"}]

static var DATA := Kit.dressing({
	"look": "aurora", "keep_line": [-40, -45], "ground": {"*": "moon_dock", "platform": "hall_tile", "low-quay": "hall_tile"}, "goal": "04_scale",
	"props": {"all-aboard": ON_PLATFORM + ON_QUAY_ONE, "hop-off": ON_QUAY_ONE + ON_BOX + ON_QUAY_TWO, "the-mail": ON_QUAY_TWO + ON_RING},
	"space": {"drift": [
		{"props": [{"kind": "04_track", "at": [0, 0]}], "at": [26.4, -0.55, -1.2], "bob": 0.0, "turn": 0.0, "tilt": 0.0},
		{"props": [{"kind": "04_bag", "at": [0, 0], "variant": 0}], "at": [9.4, 1.4, 1.4]}, {"props": [{"kind": "04_bag", "at": [0, 0], "variant": 2, "color": "63b0a8"}], "at": [18.0, 0.8, 0.6]},
		{"props": [{"kind": "04_ring", "at": [0, 0]}], "at": [27.6, 1.2, 0.4]}, {"props": [{"kind": "04_bag", "at": [0, 0], "variant": 1, "color": "d96f5c"}], "at": [38.6, 1.6, 0.6]},
	]},
	"far": {"leave_out": ["far_kite"], "landmark": {"kind": "04_plane", "at": [0.42, 0.2], "size": 0.16, "haze": 0.45, "stages": {"hop-off": {"size": 0.26, "haze": 0.3}, "the-mail": {"size": 0.36, "at": [0.7, 0.2], "haze": 0.18}}}},
})
