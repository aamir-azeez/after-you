extends RefCounted
## Space level 8, The Lost Egg: two stages in one line, played left to right.
##
##   moss (0) --240--> bank (50) --200--> wing (135)      stage 1, Catch
##   wing (135) | shoulder (311) --150--> back (385) --180--> tail (305)      stage 2, Over Her Back
##
## Hands that carry can't jump, so the egg crosses every gap by a throw, and a throw is slow enough to run after.
##   1 A short throw (near-throw, up-throw) can be outrun: throw it, jump after it, catch it yourself.
##   2 A long one (far-throw, over-throw) can't: a friend has to be standing there. FRIEND names those,
##     and the checks time the quickest run to them.
##   3 An egg nobody catches bounces back to where it was thrown from.
## The shoulder is 176 up: off a friend's head, or by the step its lever lets down for the second pip.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "The Lost Egg"
const SUMMARY := "One of her eggs rolled away. Bring it home before she wakes."
const COMPLETION := "All three are home."
const STAGES := {
	"catch": {"title": "Catch", "hint_a": "Nobody jumps with the egg. Throw it, then run after it.", "hint_b": "The long throw is too far to run. Someone has to be there."},
	"over-her-back": {"title": "Over Her Back", "hint_a": "Your friend's head is a good first step.", "hint_b": "Be there before the egg is."},
}
const PIECES := {"bank-ring": "bounce", "shoulder-ring": "bounce"}
const BOOSTS := ["shoulder"]
const FRIEND := ["far-throw", "over-throw"]
const BANK := 50
const WING := 135
const STEP := 223
const SHOULDER := 311
const BACK := 385
const TAIL := 305

static func _throw(id: String, at: Array, floor_id: String, height: int, to: String, ticks: int) -> Dictionary:
	return {"id": id, "mark": {"position_cm": at, "surface_id": floor_id, "height_cm": height, "radius_cm": 40}, "to": to, "flight_ticks": ticks, "catch_cm": 90}

static func _back(from: String, to: String) -> Dictionary:
	return {"from": from, "to": to, "when": {"item_id": "egg", "spot_id": from}}

static func source() -> Dictionary:
	return {
		"starts": {"p0": {"position_cm": [250, 320], "height_cm": 0, "surface_id": "moss"}, "p1": {"position_cm": [150, 200], "height_cm": 0, "surface_id": "moss"}},
		"items": [{"id": "egg", "at": "found"}],
		"item_spots": [
			{"id": "found", "surface_id": "moss", "position_cm": [320, 150], "height_cm": 0},
			{"id": "bank-ring", "surface_id": "bank", "position_cm": [1080, 200], "height_cm": BANK},
			{"id": "bank-rest", "surface_id": "bank", "position_cm": [980, 330], "height_cm": BANK},
			{"id": "wing-ring", "surface_id": "wing", "position_cm": [2040, -190], "height_cm": WING},
			{"id": "wing-rest", "surface_id": "wing", "position_cm": [1900, 120], "height_cm": WING},
			{"id": "shoulder-ring", "surface_id": "shoulder", "position_cm": [2340, -140], "height_cm": SHOULDER},
			{"id": "shoulder-rest", "surface_id": "shoulder", "position_cm": [2420, 20], "height_cm": SHOULDER},
			{"id": "tail-ring", "surface_id": "tail", "position_cm": [3690, 110], "height_cm": TAIL},
		],
		"islands": [
			{"id": "moss", "rect_cm": [0, 0, 620, 440], "height_cm": 0}, {"id": "bank", "rect_cm": [860, -20, 1260, 420], "height_cm": BANK},
			{"id": "wing", "rect_cm": [1460, -300, 2160, 200], "height_cm": WING}, {"id": "shoulder", "rect_cm": [2160, -340, 2600, 60], "height_cm": SHOULDER},
			{"id": "back", "rect_cm": [2750, -420, 3060, -140], "height_cm": BACK}, {"id": "tail", "rect_cm": [3240, -300, 3800, 200], "height_cm": TAIL},
		],
		"bridges": [{"id": "step", "rect_cm": [2160, 60, 2280, 160], "from_surface": "wing", "to_surface": "shoulder", "height_cm": STEP}],
		"stages": [
			{"id": "catch",
				"throws": [_throw("near-throw", [530, 210], "moss", 0, "bank-ring", 50), _throw("far-throw", [910, 360], "bank", BANK, "wing-ring", 50)],
				"current_legs": [_back("bank-ring", "found"), _back("wing-ring", "bank-rest")],
				"blocks": [
					{"block": "raw", "gates": [{"route_id": "step", "when": {"any": []}}]},
					{"block": "ring_bell", "id": "wing-goal", "at": [1840, -70], "surface": "wing", "owner": "p0", "height": WING, "radius": 60, "plate": true, "when": {"item_id": "egg", "carried": true}}]},
			{"id": "over-her-back",
				"throws": [_throw("up-throw", [1990, 80], "wing", WING, "shoulder-ring", 80), _throw("over-throw", [2330, 10], "shoulder", SHOULDER, "tail-ring", 72)],
				"current_legs": [_back("shoulder-ring", "wing-rest"), _back("tail-ring", "shoulder-rest")],
				"blocks": [
					{"block": "relay_lever", "lever": {"id": "step-lever", "at": [2215, -10], "surface": "shoulder", "owner": "p0", "height": SHOULDER}, "routes": ["step"]},
					{"block": "ring_bell", "id": "nest-goal", "at": [3420, -60], "surface": "tail", "owner": "p1", "height": TAIL, "radius": 60, "plate": true, "when": {"item_id": "egg", "carried": true}}]},
		]}

## Catch: one runs ahead to the near ring, the other throws and runs on to the far one, the first catches and throws the
## long one. Over Her Back: the first throws it up and runs to be a step, the second is up and under it in time.
const ROUTE := {
	"catch": {"turns": [
		[["walk", [590, 250]], ["jump", [900, 230], "bank"], ["walk", [1080, 210]]],
		[["walk", [290, 160]], ["tap"], ["walk", [530, 210]], ["tap"], ["walk", [600, 190]], ["jump", [900, 90], "bank"], ["walk", [1230, 20]], ["jump", [1500, -60], "wing"], ["walk", [2030, -185]]],
		[["until_held"], ["walk", [910, 360]], ["tap"], ["walk", [1230, 100]], ["jump", [1500, 0], "wing"], ["walk", [1800, -80]]],
		[["until_held"], ["walk", [1886, 16]], ["tap"], ["walk", [1850, -60]]],
	]},
	"over-her-back": {"turns": [
		[["walk", [1910, -90]], ["walk", [1892, 20]], ["tap"], ["walk", [1990, 80]], ["tap"], ["walk", [2134, -60]]],
		[["walk", [2040, -110]], ["before_end", 1], ["jump", [2134, -60], "on:p0"], ["wait", 2], ["jump", [2220, -70], "shoulder"], ["walk", [2320, -110]], ["until_held"], ["walk", [2245, -30]], ["tap"], ["walk", [2330, 10]]],
		[["wait", 162], ["walk", [2130, 110]], ["jump", [2215, 110], "step"], ["wait", 2], ["jump", [2240, 20], "shoulder"], ["walk", [2580, -150]], ["jump", [2800, -200], "back"], ["walk", [3040, -200]], ["jump", [3290, -150], "tail"], ["walk", [3690, 100]]],
		[["wait", 215], ["tap"], ["walk", [2580, -150]], ["jump", [2800, -200], "back"], ["walk", [3040, -200]], ["jump", [3290, -150], "tail"], ["walk", [3460, -80]]],
		[["until_held"], ["walk", [3474, 40]], ["tap"], ["walk", [3412, -28]], ["walk", [3384, -62]]],
	]},
}

static var DATA := Kit.dressing({"props": {"*": []}})
