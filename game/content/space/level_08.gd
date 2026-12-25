extends RefCounted
## Space level 8, It Hasn't Come Down Yet: a pancake race in two stages, in one line, run left to right.
##
##   moss (0) --240--> bank (50) --200--> wing (135)      stage 1, Catch
##   wing (135) | shoulder (311) --150--> back (385) --180--> tail (305)      stage 2, Over Her Back
##
## The pancake is the item "egg". Hands that carry can't jump, so it crosses every gap by a throw, and a throw is slow enough to run after.
##   1 A short throw (near-throw, up-throw) can be outrun: throw it, jump after it, catch it yourself.
##   2 A long one (far-throw, over-throw) can't: a friend has to be standing there. FRIEND names those,
##     and the checks time the quickest run to them.
##   3 Every landing is a frying pan on a spring: a pancake nobody catches is flipped back to where it was thrown from.
## The shoulder is 176 up: off a friend's head, or by the picnic table its lever lets down for the second pip.
## Far off, the pancake somebody tossed on Tuesday still turns in the sky, a little nearer each stage.
const Kit = preload("res://content/space/kit.gd")
const Race = preload("res://content/space/set_08.gd")
const TITLE := "It Hasn't Come Down Yet"
const SUMMARY := "Somebody tossed a pancake on Tuesday. The race starts anyway."
const COMPLETION := "It came down."
const ENDING := "space_08"
const STAGES := {
	"catch": {"title": "Flip and Run", "hint_a": "Nobody jumps with a pancake. Throw it, then run after it.", "hint_b": "The long throw is too fast to chase. Put a friend in the pan."},
	"over-her-back": {"title": "Over the Hill", "hint_a": "Your friend's head is a good first step.", "hint_b": "Be in the pan before the pancake is."},
}
const PIECES := {"egg": "08_pancake", "found": "08_griddle", "wing-goal-pedestal": "08_plate", "nest-goal-pedestal": "08_plate",
	"bank-ring": "08_pan", "shoulder-ring": "08_pan", "step": "08_table"}
const BOOSTS := {
	"shoulder": "The way up there. The friend comes after by the table.",
	"back": "Skill: Off the flag on her wing, past her shoulder. The pancake still has to be thrown over.",
	"tail": "Skill: Off the flag on her wing, past her shoulder. The pancake still has to be thrown over.",
}
const FRIEND := ["far-throw", "over-throw"]
const BANK := 50
const WING := 135
const STEP := 223
const SHOULDER := 311
const BACK := 385
const TAIL := 305

## Catch on your own: throw it, run under it, catch it. Over Her Back: the one who threw it hops off the other's head and catches it.
const ALSO := {
	"catch": [{"name": "catching your own throw", "turns": [
		[["walk", [290, 160]], ["tap"], ["walk", [530, 210]], ["tap"], ["walk", [600, 190]], ["jump", [900, 90], "bank"], ["walk", [1080, 210]], ["until_held"]],
		[["walk", [590, 250]], ["jump", [900, 230], "bank"], ["walk", [1230, 20]], ["jump", [1500, -60], "wing"], ["walk", [2030, -185]]],
		[["walk", [910, 360]], ["tap"], ["walk", [1230, 100]], ["jump", [1500, 0], "wing"], ["walk", [1800, -80]]],
		[["until_held"], ["walk", [1886, 16]], ["tap"], ["walk", [1850, -60]]],
	]}],
	"over-her-back": [{"name": "the thrower going up", "turns": [
		[["walk", [1816, -160]], ["walk", [1920, -160]], ["walk", [2134, -60]]],
		[["walk", [1910, -90]], ["walk", [1892, 20]], ["tap"], ["walk", [1990, 80]], ["tap"], ["walk", [2040, -30]], ["jump", [2134, -60], "on:p0"], ["wait", 2], ["jump", [2220, -70], "shoulder"], ["walk", [2320, -110]], ["until_held"], ["walk", [2245, -30]], ["tap"], ["walk", [2330, 10]]],
		[["before_end", 20], ["walk", [2130, 110]], ["jump", [2215, 110], "step"], ["wait", 2], ["jump", [2240, 20], "shoulder"], ["walk", [2272, -56]], ["walk", [2420, -120]], ["walk", [2580, -150]], ["jump", [2800, -200], "back"], ["walk", [3040, -200]], ["jump", [3290, -150], "tail"], ["walk", [3690, 100]]],
		[["before_end", 120], ["tap"], ["walk", [2580, -150]], ["jump", [2800, -200], "back"], ["walk", [3040, -200]], ["jump", [3290, -150], "tail"], ["walk", [3460, -80]]],
		[["until_held"], ["walk", [3474, 40]], ["tap"], ["walk", [3412, -28]], ["walk", [3384, -62]]],
	]}],
}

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
		[["before_end", 20], ["walk", [2130, 110]], ["jump", [2215, 110], "step"], ["wait", 2], ["jump", [2240, 20], "shoulder"], ["walk", [2272, -56]], ["walk", [2420, -120]], ["walk", [2580, -150]], ["jump", [2800, -200], "back"], ["walk", [3040, -200]], ["jump", [3290, -150], "tail"], ["walk", [3690, 100]]],
		[["before_end", 120], ["tap"], ["walk", [2580, -150]], ["jump", [2800, -200], "back"], ["walk", [3040, -200]], ["jump", [3290, -150], "tail"], ["walk", [3460, -80]]],
		[["until_held"], ["walk", [3474, 40]], ["tap"], ["walk", [3412, -28]], ["walk", [3384, -62]]],
	]},
}

## The crowd along the ropes, the lane and what is left lying about: [kind, x, z, turn, size, and what else].
const PROPS := {
	"moss": [["08_start", 430, 230, 90, 1.0], ["08_dash", 505, 128, 0, 1.0], ["08_dash", 580, 132, 4, 1.0], ["08_dash", 505, 334, -3, 1.0], ["08_dash", 580, 330, 2, 1.0], ["08_dash", 200, 262, 0, 1.0], ["08_dash", 290, 258, 3, 1.0],
		["08_snail", 86, 72, -62, 1.0], ["08_snail", 176, 78, -92, 1.15, {"color": "7fb0c9"}], ["08_snail", 262, 70, -115, 0.9, {"color": "e3b04f"}],
		["moon_tree", 42, 190, 0, 0.95], ["08_flour", 60, 330, 20, 1.0], ["08_flour", 122, 380, -25, 0.8], ["08_jug", 52, 400, 150, 0.9], ["08_stack", 436, 56, 0, 1.0],
		["08_flag", 556, 60, 0, 1.0], ["08_flag", 556, 404, 0, 1.0, {"color": "6f9fd0"}], ["08_butter", 400, 118, 20, 1.0], ["08_butter", 392, 398, -30, 1.1], ["08_butter", 478, 372, 15, 0.8],
		["star_flowers", 300, 416, 0, 1.0], ["tuft", 220, 400, 0, 1.0], ["tuft", 510, 410, 0, 1.0], ["shrooms", 226, 372, 0, 0.7]],
	"bank": [["08_flag", 920, 4, 0, 1.0], ["08_flag", 1196, 400, 0, 1.0, {"color": "e3b04f"}], ["08_snail", 1110, 354, 112, 1.0, {"color": "7fae6a"}], ["08_snail", 1030, 360, 80, 0.9], ["08_stack", 1212, 268, 30, 0.85],
		["08_butter", 990, 118, -20, 1.0], ["08_butter", 1180, 330, 40, 0.9], ["08_dash", 955, 262, -8, 1.0], ["08_dash", 960, 150, 6, 1.0], ["08_dash", 1185, 110, 0, 1.0],
		["moss_puff", 1020, 14, 0, 0.8], ["star_flowers", 1140, 8, 0, 1.0], ["star_flowers", 890, 300, 0, 0.8], ["tuft", 940, 404, 0, 1.0], ["tuft", 1232, 180, 0, 0.9]],
	"wing": [["08_snail", 1560, -236, -70, 1.0], ["08_snail", 1652, -222, -92, 1.15, {"color": "7fb0c9"}], ["08_snail", 1744, -236, -112, 0.95, {"color": "7fae6a"}], ["moon_tree", 1526, -150, 0, 1.0, {"variant": 1}],
		["08_flag", 1522, 182, 0, 1.0], ["08_flag", 2096, 182, 0, 1.0, {"color": "6f9fd0"}], ["08_stack", 1600, 128, 0, 1.1], ["08_flour", 1690, 162, 30, 0.9], ["08_jug", 1512, 92, 160, 1.0],
		["08_butter", 1660, -60, 15, 1.0], ["08_butter", 1890, -220, -25, 1.0], ["08_butter", 1780, 128, 50, 0.9], ["08_dash", 1560, -112, 0, 1.0], ["08_dash", 1650, -118, 3, 1.0], ["08_dash", 1560, 24, 0, 1.0], ["08_dash", 1650, 28, -4, 1.0],
		["star_flowers", 1960, -272, 0, 1.0], ["star_flowers", 1820, 176, 0, 0.9], ["tuft", 1720, -160, 0, 1.0], ["tuft", 1990, 180, 0, 1.0], ["shrooms", 1886, -268, 0, 0.8]],
	"shoulder": [["08_snail", 2232, -272, -80, 1.0, {"color": "e3b04f"}], ["08_snail", 2336, -270, -96, 1.05], ["moon_tree", 2534, -276, 0, 0.9], ["08_flag", 2540, 42, 0, 1.0], 
		["08_butter", 2486, -70, 20, 1.0], ["08_butter", 2440, -236, -40, 0.9], ["08_dash", 2470, -120, 0, 1.0], ["star_flowers", 2574, -20, 0, 0.9], ["tuft", 2580, -60, 0, 1.0]],
	"back": [["08_snail", 2836, -352, -80, 0.95, {"color": "7fb0c9"}], ["08_snail", 2926, -346, -98, 1.1, {"color": "7fae6a"}], ["08_flag", 3000, -400, 0, 1.0], ["08_stack", 3016, -300, 0, 0.8], ["08_butter", 2900, -262, 25, 1.0],
		["08_dash", 2880, -160, 0, 1.0], ["08_dash", 2970, -164, 3, 1.0], ["star_flowers", 2776, -290, 0, 0.9]],
	"tail": [["08_snail", 3552, -244, -72, 1.0], ["08_snail", 3642, -222, -94, 1.2, {"color": "e3b04f"}], ["08_snail", 3734, -222, -116, 0.95, {"color": "7fb0c9"}], ["08_flag", 3298, 182, 0, 1.0], ["08_flag", 3590, 182, 0, 1.0, {"color": "e3b04f"}],
		["08_box", 3590, -70, 0, 1.0, {"anchor": "winners"}], ["08_stack", 3742, -140, 0, 1.2], ["08_stack", 3300, 110, 20, 0.9], ["08_jug", 3764, -30, 200, 1.0], ["08_flour", 3500, 166, 0, 0.9], ["08_butter", 3520, 110, 15, 1.0], ["08_butter", 3600, 90, -30, 1.0],
		["08_dash", 3300, -44, 60, 1.0], ["star_flowers", 3300, -270, 0, 1.0], ["star_flowers", 3420, 170, 0, 1.0], ["tuft", 3640, 170, 0, 1.0]],
}
## The ropes the crowd stands behind, along each hill's far edge: [its middle x, z].
const ROPES := {"moss": [182, 22], "wing": [1650, -284], "shoulder": [2330, -324], "tail": [3630, -284]}
## Still on lap one.
const TORTOISE := {"catch": ["moss", 340, 330], "over-her-back": ["wing", 1690, 60]}

## The hills dressed on both stages, and those only one of them comes near.
const DRESSED := {"*": ["bank", "wing", "shoulder"], "catch": ["moss"], "over-her-back": ["back", "tail"]}

static func _props(stage: String) -> Array:
	var found: Array = [] if stage == "*" else [{"kind": "08_tortoise", "surface": TORTOISE[stage][0], "at": [TORTOISE[stage][1], TORTOISE[stage][2]]}]
	for surface: String in DRESSED[stage]:
		for row: Array in PROPS[surface]:
			var spec := {"kind": row[0], "surface": surface, "at": [row[1], row[2]], "rot": row[3], "size": row[4]}
			if row.size() > 5: spec.merge(row[5])
			found.append(spec)
		if ROPES.has(surface): found.append({"kind": "08_rope", "surface": surface, "at": ROPES[surface]})
	return found

## The hills each stage is played on.
const PLAYED := {"catch": ["moss", "bank", "wing"], "over-her-back": ["wing", "shoulder", "back", "tail"]}
const BIG := {"batter": "f6dda6", "golden": "dc9a45", "brown": "b9702c"}

## The one that is still up there: its shadow comes over the finish as a stage ends.
static func _shade(stage: String, spec: Dictionary) -> Dictionary:
	var floors: Array = source().islands.filter(func(island: Dictionary) -> bool: return str(island.id) in PLAYED[stage])
	return spec.merged({"kind": "passing_shade", "floors": floors.map(func(island: Dictionary) -> Array: return island.rect_cm + [island.height_cm])})

static var DATA := Kit.dressing({
	"goal": "08_finish", "look": "moon_dawn", "ground": {"*": "moon_moss"},
	"far": {"leave_out": ["moon_crater"], "landmark": {"model": Race.MODEL, "parts": ["pancake"], "colors": BIG,
		"at": [0.5, 0.16], "size": 0.058, "lands": true, "haze": 0.2, "tilt": [62, 0, 14], "spin": 7.0, "won": {"at": [0.4, 0.17], "size": 0.088}, "stages": {"over-her-back": {"parts": ["pancake_bitten"], "at": [0.42, 0.14], "size": 0.088, "haze": 0.06, "won": {"at": [0.26, 0.17], "size": 0.125}}}}},
	"space": {"whole": PLAYED, "sights": {
		"catch": [_shade("catch", {"from": [31.0, -13.0], "to": [18.5, -0.5], "radius": 3.3, "tossed": {"model": Race.MODEL, "part": "pancake", "colors": BIG, "at": [3.2, 0.14, 1.5], "size": 1.3, "cue": "seed_thrown"}})],
		"over-her-back": [_shade("over-her-back", {"from": [46.0, -13.0], "to": [34.6, -0.5], "radius": 3.2, "bite": true})],
	}, "drift": [
		{"props": [{"kind": "cloud", "at": [0, 0], "size": 2.2}], "at": [7.4, -1.6, 1.0], "turn": 0.0, "bob": 0.1},
		{"props": [{"kind": "cloud", "at": [0, 0], "size": 1.8}], "at": [13.6, -0.9, 0.6], "turn": 0.0, "bob": 0.12},
		{"props": [{"kind": "cloud", "at": [0, 0], "size": 2.0}], "at": [26.8, 1.4, -1.0], "turn": 0.0, "bob": 0.1},
		{"props": [{"kind": "cloud", "at": [0, 0], "size": 1.9}], "at": [31.5, 1.2, -1.2], "turn": 0.0, "bob": 0.12},
		{"props": [{"kind": "float_rock", "at": [0, 0], "size": 1.3}, {"kind": "08_flag", "at": [0, 0], "size": 0.7}], "at": [7.3, 1.7, -2.6], "bob": 0.12},
		{"props": [{"kind": "float_rock", "at": [0, 0], "size": 1.2}, {"kind": "08_snail", "at": [0, 0], "size": 0.8}], "at": [26.7, 4.6, -4.6], "bob": 0.12, "turn": 0.02},
	]},
	"props": {"*": _props("*"), "catch": _props("catch"), "over-her-back": _props("over-her-back")},
})
