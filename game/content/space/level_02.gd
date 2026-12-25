extends RefCounted
## Space level 2, Who Can Open This?: nobody on Garden Hill can open one jar of pickles, so they piled up all they own to
## reach the strongest neighbour, a rhinoceros beetle on a rock above the roofs. The jar is heavy: nobody can jump with it.
##
##   1 Everything We Own   yard (0), porch (60, the jar), balcony (265)
##   2 Mind the Piano      balcony (265, the pan), landing (205), ledge (435), roof (545)
##   3 Ask Nicely          roof (545), jetty (485), her rock "moon" (555), her front step (645)
##
## A jump rises 100 cm and a pip's head is 84 cm up.
##   1 Weight in the pan lifts the basket part way, a jump below the balcony; the crank winds it all the way.
##   2 The pan is too far from the basket to run it, so the jar is thrown there; and from the basket the roof is only
##     within a jump off the head of a friend in it. With the jar left on the roof and both down again, its weight
##     holds the basket half way: one gets in off a head and the other in the pan lifts it the rest.
##   3 The sofa stops short of her rock while a crank is held, so the jar is thrown over and the pips jump the last bit.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "Who Can Open This?"
const SUMMARY := "Nobody can open the pickles. So the whole hill piled up its furniture to go and ask someone stronger."
const COMPLETION := "It was only a bit stiff."
const STAGES := {
	"the-big-pile": {"title": "Everything We Own", "hint_a": "The jar is heavy. A pan knows what to do with that.", "hint_b": "Your friend's head makes a good step."},
	"throw-first": {"title": "Mind the Piano", "hint_a": "The jar flies slowly. You have time to get in.", "hint_b": "Leave room in the basket for two."},
	"the-moons-doorstep": {"title": "Ask Nicely", "hint_a": "The sofa comes home when nobody holds a crank.", "hint_b": "Throw the jar over before you jump."},
}
const PIECES := {"pan": "pan", "crank": "crank", "basket": "rope_tower", "far-pan": "pan", "roof-crank": "crank", "tall-basket": "rope_tower",
	"jetty-crank": "crank", "moon-crank": "crank", "boat": "02_sofa_ride", "lantern": "02_jar", "balcony-lamp": "02_door", "roof-lamp": "02_piano", "hook": "pedestal", "doorstep-stand": "desk"}
const BOOSTS := {
	"balcony": "Off the drawers or the piano. The jar still needs the basket.",
	"roof": "The only way up there, off a friend in the basket or on the ledge.",
	"tall-basket": "Off the landing while it hangs half way, for getting back up. The friend below still has to lift it.",
	"ledge": "Skill: Straight up beside the basket. The roof still takes the basket or a friend's head, and the jar the pan.",
	"moon": "Skill: Over the gap with no boat, by a hair. The jar still has to be thrown and the friend still needs the boat.",
}
const CLIMBS := {
	"ledge": "Throw the jar on the pan and ride the basket: the idea of the stage. The roof above it still takes two.",
}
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
const TALL := [1740, -60, 1900, 100]

static func source() -> Dictionary:
	return {
		"turn_limits": {"a_ticks": 3000, "b_ticks": 3000},
		"starts": {"p0": {"position_cm": [-150, 150], "height_cm": 0, "surface_id": "yard"}, "p1": {"position_cm": [90, 230], "height_cm": 0, "surface_id": "yard"}},
		"items": [{"id": "lantern", "at": "hook"}],
		# The jar's stands (a goal's "pedestal") are beside the pips, not in front of them as a stage opens.
		"item_spots": [
			{"id": "hook", "surface_id": "porch", "position_cm": [-270, -90], "height_cm": PORCH},
			{"id": "pan", "surface_id": "yard", "position_cm": [-60, 330], "height_cm": 0},
			{"id": "far-pan", "surface_id": "balcony", "position_cm": [1050, 170], "height_cm": BALCONY},
			{"id": "net", "surface_id": "moon", "position_cm": [3820, -250], "height_cm": MOON_TOP},
			{"id": "doorstep-stand", "surface_id": "moon", "position_cm": [4010, -390], "height_cm": MOON_TOP, "radius_cm": 36, "solid": {"radius_cm": 28, "reach_cm": 20}}],
		"islands": [
			_floor("yard", [-640, 40, 400, 460], 0), _floor("apron", [400, 260, 1080, 460], 0), _floor("porch", [-640, -320, -200, 40], PORCH),
			_floor("balcony", [560, -300, 1140, 260], BALCONY),
			_floor("landing", [1140, -160, 1740, 260], LANDING), _floor("ledge", [1960, 200, 2220, 420], LEDGE),
			_floor("roof", [1900, -460, 2600, 100], ROOF),
			_floor("jetty", [2600, -460, 3040, -40], JETTY), _floor("moon", [3670, -460, 4290, -20], MOON_TOP), _floor("step", [3890, -1060, 4290, -460], STEP)],
		"bridges": [
			_stop("basket-low", BASKET, "yard", "balcony", 0), _stop("basket-half", BASKET, "yard", "balcony", HALF), _stop("basket-top", BASKET, "yard", "balcony", BALCONY),
			_stop("tall-low", TALL, "landing", "roof", LANDING), _stop("tall-half", TALL, "landing", "roof", LANDING + HALF), _stop("tall-top", TALL, "landing", "roof", ROOF),
			_stop("boat-home", [3040, -340, 3220, -180], "jetty", "moon", JETTY), _stop("boat-out", [3260, -340, 3440, -180], "jetty", "moon", JETTY)],
		"stages": [
			{"id": PILE, "floors": ["yard", "apron", "porch", "balcony"], "item_starts": {"lantern": "hook"}, "blocks": [
				{"block": "pad", "id": "pan", "at": [-60, 330], "surface": "yard", "owner": "p0", "height": 0},
				{"block": "pad", "id": "crank", "at": [800, 170], "surface": "balcony", "owner": "p0", "height": BALCONY, "style": "crank"},
				_basket("basket", "basket", "pan", "crank"),
				{"block": "ring_bell", "id": "balcony-lamp", "at": [1000, -130], "surface": "balcony", "owner": "p1", "height": BALCONY, "radius": 60, "plate": true, "pedestal": [895, -85], "when": {"item_id": "lantern", "carried": true}}]},
			{"id": THROW, "floors": ["balcony", "landing", "ledge", "roof"],
				"throws": [{"id": "lantern-throw", "mark": {"position_cm": [1640, 170], "surface_id": "landing", "height_cm": LANDING, "radius_cm": 34}, "to": "far-pan", "flight_ticks": 55, "catch_cm": 60}],
				"blocks": [
				{"block": "pad", "id": "far-pan", "at": [1050, 170], "surface": "balcony", "owner": "p0", "height": BALCONY},
				{"block": "pad", "id": "roof-crank", "at": [2020, 30], "surface": "roof", "owner": "p0", "height": ROOF, "style": "crank"},
				_basket("tall-basket", "tall", "far-pan", "roof-crank", "roof"),
				{"block": "ring_bell", "id": "roof-lamp", "at": [2400, -260], "surface": "roof", "owner": "p1", "height": ROOF, "radius": 60, "plate": true, "pedestal": [2295, -215], "when": {"item_id": "lantern", "carried": true}}]},
			{"id": MOON, "floors": ["roof", "jetty", "moon", "step"],
				"throws": [{"id": "moon-throw", "mark": {"position_cm": [2920, -120], "surface_id": "jetty", "height_cm": JETTY, "radius_cm": 34}, "to": "net", "flight_ticks": 86, "catch_cm": 90}],
				"blocks": [
				{"block": "pad", "id": "jetty-crank", "at": [2950, -340], "surface": "jetty", "owner": "p0", "height": JETTY, "style": "crank"},
				{"block": "pad", "id": "moon-crank", "at": [3760, -340], "surface": "moon", "owner": "p1", "height": MOON_TOP, "style": "crank"},
				{"block": "platform", "id": "boat", "stops": {"boat-home": {"not": {"any": [{"pad_id": "jetty-crank"}, {"pad_id": "moon-crank"}]}}, "boat-out": {"any": [{"pad_id": "jetty-crank"}, {"pad_id": "moon-crank"}]}}},
				{"block": "ring_bell", "id": "doorstep", "at": [4090, -600], "surface": "step", "owner": "p1", "height": STEP, "radius": 60, "plate": true, "when": {"item_id": "lantern", "spot_id": "doorstep-stand"}}]}]}

static func _floor(id: String, rect: Array, height: int) -> Dictionary:
	return {"id": id, "rect_cm": rect, "height_cm": height}

static func _stop(id: String, rect: Array, from: String, to: String, height: int) -> Dictionary:
	return {"id": id, "rect_cm": rect, "from_surface": from, "to_surface": to, "height_cm": height}

## A basket on its rope: low, part way up while something heavy is in `pan`, all the way while `crank` is held. The jar
## set down on floor `over` is as heavy as in the pan, and both at once lift it all the way.
static func _basket(id: String, stops: String, pan: String, crank: String, over: String = "") -> Dictionary:
	var heavy := {"any": [{"pad_id": pan}, {"item_id": "lantern", "spot_id": pan}]}
	var wound := {"pad_id": crank}
	if over.is_empty(): return {"block": "platform", "id": id, "stops": {stops + "-low": {"all": [{"not": heavy}, {"not": wound}]}, stops + "-half": {"all": [heavy, {"not": wound}]}, stops + "-top": wound}}
	var up := {"item_id": "lantern", "surface_id": over}
	return {"block": "platform", "id": id, "stops": {stops + "-low": {"all": [{"not": heavy}, {"not": up}, {"not": wound}]},
		stops + "-half": {"all": [{"any": [heavy, up]}, {"not": {"all": [heavy, up]}}, {"not": wound}]}, stops + "-top": {"any": [wound, {"all": [heavy, up]}]}}}

const ROUTE := {
	# Turn 1 takes the lantern to the pan, which lifts a friend who isn't there yet, then waits in the basket. Turn 2 is
	# that friend: up, over, and on the crank. Turn 3 is wound up with the lantern.
	"the-big-pile": {"turns": [
		[["walk", [-150, 110]], ["jump", [-235, -20], "porch"], ["walk", [-252, -62]], ["tap"], ["walk", [-235, 20]], ["walk", [-200, 160]], ["walk", [-60, 330]], ["wait", 120], ["walk", [280, 250]], ["wait", 60], ["walk", [330, 160]], ["walk", [470, 150]], ["wait", 15]],
		[["walk", [480, 140]], ["until_height", 175], ["jump", [640, 130], "balcony"], ["walk", [730, 90]], ["before_end", 0], ["walk", [800, 170]], ["wait", 190], ["walk", [900, 20]], ["walk", [1030, -130]]],
		[["until_height", 265], ["walk", [640, 110]], ["walk", [900, 20]], ["walk", [896, -36]], ["tap"], ["walk", [950, -60]], ["walk", [970, -130]]],
	]},
	# Turn 1 throws the lantern at the far pan and is in the basket before it lands. Turn 2 gets in too, jumps to the roof
	# off that friend's head, and winds. Turn 3 fetches the lantern and is wound up with it.
	"throw-first": {"turns": [
		[["walk", [945, -30]], ["walk", [896, -36]], ["tap"], ["walk", [945, 40]], ["walk", [1090, 60]], ["walk", [1250, 100]], ["walk", [1640, 170]], ["tap"], ["walk", [1700, 40]], ["walk", [1785, -15]], ["wait", 150]],
		[["walk", [1100, 20]], ["walk", [1250, 40]], ["walk", [1690, 50]], ["walk", [1855, 55]], ["until_height", 380], ["jump", [1785, -15], "on:p1"], ["wait", 4], ["jump", [1950, -40], "roof"], ["before_end", -420], ["walk", [2020, 30]], ["wait", 260], ["walk", [2100, -180]], ["walk", [2250, -290]], ["walk", [2370, -260]]],
		[["wait", 60], ["walk", [1600, 20]], ["walk", [1250, 60]], ["jump", [1110, 100], "balcony"], ["walk", [1066, 146]], ["tap"], ["walk", [1110, 100]], ["walk", [1250, 60]], ["walk", [1690, 20]], ["walk", [1820, 20]], ["until_height", 545], ["walk", [1940, -20]], ["walk", [2296, -166]], ["tap"], ["walk", [2360, -180]], ["walk", [2430, -200]], ["walk", [2430, -260]]],
	]},
	# Turn 1 holds the crank for an empty boat, then waits in it. Turn 2 throws the lantern over, rides, jumps after it and
	# catches it, then winds the boat out. Turn 3 is pulled over by that.
	"the-moons-doorstep": {"turns": [
		[["walk", [2370, -340]], ["walk", [2500, -340]], ["walk", [2750, -300]], ["walk", [2860, -340]], ["wait", 75], ["walk", [2950, -340]], ["wait", 90], ["walk", [2970, -270]], ["wait", 45], ["walk", [3130, -260]], ["wait", 10]],
		[["walk", [2430, -190]], ["walk", [2360, -160]], ["walk", [2296, -166]], ["tap"], ["walk", [2480, -80]], ["walk", [2580, -80]], ["walk", [2750, -100]], ["walk", [2920, -120]], ["tap"], ["walk", [2980, -260]], ["walk", [3180, -260]], ["wait", 34], ["walk", [3415, -260]], ["wait", 6], ["jump", [3720, -255], "moon"], ["walk", [3810, -250]], ["wait", 22], ["walk", [3962, -375]], ["tap"], ["walk", [3760, -340]], ["wait", 150], ["walk", [3890, -300]], ["walk", [4130, -390]], ["jump", [4120, -580], "step"], ["walk", [4120, -600]]],
		[["wait", 60], ["walk", [3415, -260]], ["wait", 8], ["jump", [3710, -260], "moon"], ["walk", [3940, -300]], ["walk", [4080, -340]], ["walk", [4080, -420]], ["jump", [4060, -580], "step"], ["walk", [4060, -600]]],
	]},
}

## The jar left on the roof and both down on the landing: its weight holds the basket half way, a head's step up.
const STUCK := {"throw-first": {"from": {"players": {"p0": [1450, 60, "landing"], "p1": [1600, 60, "landing"]}, "items": {"lantern": [2300, -100, "roof"]}}, "out": "roof", "turns": [
	[["walk", [1690, 60]], ["wait", 30]],
	[["wait", 45], ["walk", [1600, 60]], ["jump", [1690, 60], "on:p1"], ["jump", [1785, 10], "tall-half"], ["wait", 10]],
	# In the pan, which lifts it the rest of the way.
	[["before_end", 0], ["walk", [1250, 60]], ["jump", [1110, 100], "balcony"], ["walk", [1050, 170]], ["wait", 150]],
	# With the jar in its hands the basket goes down for the one below.
	[["until_height", 545], ["walk", [1940, -20]], ["walk", [2275, -80]], ["tap"], ["until_held"], ["wait", 20]],
	[["before_end", 0], ["walk", [1110, 100]], ["walk", [1250, 60]], ["walk", [1690, 20]], ["wait", 120], ["walk", [1785, 10]], ["wait", 10]],
	[["before_end", 0], ["tap"], ["walk", [2020, 30]], ["wait", 150]],
	[["until_height", 545], ["walk", [1940, -20]], ["wait", 20]],
]}}

const PILE_MODEL := "res://assets/models/space/02/pile.glb"

const SHELL := {"shell": "3f9468", "shell_dark": "2c6b57", "shell_light": "b5d68c", "belt": "d0503f", "brass": "e3b04f", "puff": "ffffff", "ink": "3b3330"}
const JAR := {"brine": "c9d47a", "pickle": "6f9a4a", "pickle_light": "8fb85c", "cream": "fff1d6", "lid": "d0503f", "lid_dark": "a83a34"}
const SHED := {"teal": "63b0a8", "wood": "b08a62", "wood_dark": "7a5c43", "cream": "fff1d6", "lid_dark": "a83a34", "brass": "e3b04f"}
## The last scene (services/ending_scene.gd), in metres from the beetle's foot: she puts the shed down, takes the jar, strains
## at it and shakes all over, looks round to see who saw, and quietly puts it back. The pips climb on the lid, jump together,
## and off it comes.
const ENDING := {
	"cast": {"holds": "lantern", "fallback": "p0"},
	"origin": "beetle",
	"hides": ["beetle"],
	"props": {
		"body": {"shape": "model", "model": PILE_MODEL, "part": "beetle_body", "colors": SHELL, "at": [0.0, 0.0, 0.0]},
		"head": {"shape": "model", "model": PILE_MODEL, "part": "beetle_head", "colors": SHELL, "at": [0.0, 1.42, 0.12], "ride": "body"},
		"arms": {"shape": "model", "model": PILE_MODEL, "part": "beetle_arms", "colors": SHELL, "at": [0.0, 1.12, 0.16], "ride": "body", "scale": 0.01},
		"shed": {"shape": "model", "model": PILE_MODEL, "part": "shed", "colors": SHED, "at": [0.0, 2.52, 0.14]},
		"jar": {"shape": "model", "model": PILE_MODEL, "part": "jar_body", "colors": JAR, "scale": 1.25, "at": [-0.8, -0.21, 5.1]},
		"lid": {"shape": "model", "model": PILE_MODEL, "part": "jar_lid", "colors": JAR, "scale": 1.25, "at": [-0.8, 0.37, 5.1]},
		"pickle_0": {"shape": "model", "model": PILE_MODEL, "part": "pickle", "colors": JAR, "shown": false, "scale": 0.7, "rot": [-30, 0, -40], "at": [0.0, 0.5, 1.95]},
		"pickle_1": {"shape": "model", "model": PILE_MODEL, "part": "pickle", "colors": JAR, "shown": false, "scale": 0.7, "rot": [7, 71, 13], "at": [0.0, 0.5, 1.95]},
		"pickle_2": {"shape": "model", "model": PILE_MODEL, "part": "pickle", "colors": JAR, "shown": false, "scale": 0.7, "rot": [-16, 142, -14], "at": [0.0, 0.5, 1.95]},
		"pickle_3": {"shape": "model", "model": PILE_MODEL, "part": "pickle", "colors": JAR, "shown": false, "scale": 0.7, "rot": [21, 33, 39], "at": [0.0, 0.5, 1.95]},
		"pickle_4": {"shape": "model", "model": PILE_MODEL, "part": "pickle", "colors": JAR, "shown": false, "scale": 0.7, "rot": [-2, 104, 12], "at": [0.0, 0.5, 1.95]},
		"pickle_5": {"shape": "model", "model": PILE_MODEL, "part": "pickle", "colors": JAR, "shown": false, "scale": 0.7, "rot": [-25, 175, -15], "at": [0.0, 0.5, 1.95]},
		"pickle_6": {"shape": "model", "model": PILE_MODEL, "part": "pickle", "colors": JAR, "shown": false, "scale": 0.7, "rot": [12, 66, 38], "at": [0.0, 0.5, 1.95]},
		"pickle_7": {"shape": "model", "model": PILE_MODEL, "part": "pickle", "colors": JAR, "shown": false, "scale": 0.7, "rot": [-11, 137, 11], "at": [0.0, 0.5, 1.95]},
		"pickle_8": {"shape": "model", "model": PILE_MODEL, "part": "pickle", "colors": JAR, "shown": false, "scale": 0.7, "rot": [26, 28, -16], "at": [0.0, 0.5, 1.95]},
	},
	"steps": [
		{"do": "camera", "frame": ["carrier", "other", [0.0, 2.9, 0.0], [0.0, -0.6, 3.4], [-0.8, -0.2, 5.1]], "margin": 0.7, "time": 1.2},
		{"do": "face", "who": "carrier", "toward": [0.0, 1.5, 0.0]},
		{"do": "face", "who": "other", "toward": [0.0, 1.5, 0.0]},
		{"do": "wait", "time": 0.9},
		# The shed can wait.
		{"do": "prop", "id": "shed", "to": [1.45, 0.0, -0.5], "arc": 0.5, "time": 0.7, "ease": "in"},
		{"do": "wait", "time": 0.7},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "shake", "amount": 0.5, "for": 0.4},
		{"do": "prop", "id": "shed", "squash": 0.88, "time": 0.08},
		{"do": "pose", "who": "carrier", "bump": true},
		{"do": "pose", "who": "other", "bump": true},
		{"do": "wait", "time": 0.1},
		{"do": "prop", "id": "shed", "squash": 1.0, "time": 0.3, "ease": "back"},
		{"do": "prop", "id": "head", "tilt": [14, 0], "time": 0.4},
		{"do": "wait", "time": 0.5},
		# Give it here.
		{"do": "sound", "cue": "ending_puff"},
		{"do": "prop", "id": "jar", "to": [0.0, 0.62, 0.95], "arc": 1.5, "time": 0.9},
		{"do": "prop", "id": "lid", "to": [0.0, 1.2, 0.95], "arc": 1.5, "time": 0.9},
		{"do": "prop", "id": "arms", "scale": 1.0, "time": 0.35, "ease": "back"},
		{"do": "camera", "frame": ["carrier", "other", [0.0, 2.7, 0.5], [0.0, -0.6, 3.4]], "margin": 0.35, "time": 1.0},
		{"do": "wait", "time": 1.2},
		# She turns it with all she has.
		{"do": "sound", "cue": "rope_creak"},
		{"do": "prop", "id": "body", "squash": 0.93, "time": 0.4},
		{"do": "prop", "id": "body", "shiver": {"amp": 0.03, "rate": 13.0, "for": 2.6}},
		{"do": "prop", "id": "jar", "shiver": {"amp": 0.025, "rate": 15.0, "for": 2.6}},
		{"do": "prop", "id": "lid", "shiver": {"amp": 0.025, "rate": 15.0, "for": 2.6}},
		{"do": "prop", "id": "head", "sway": {"amp": 7.0, "rate": 5.0, "for": 2.6}},
		{"do": "shake", "amount": 0.5, "for": 1.2, "hold": 0.6},
		{"do": "pose", "who": "carrier", "face": "wow", "for": 2.6},
		{"do": "pose", "who": "other", "face": "wow", "for": 2.6},
		{"do": "wait", "time": 1.0},
		{"do": "sound", "cue": "rope_creak"},
		{"do": "wait", "time": 0.8},
		{"do": "sound", "cue": "rope_creak"},
		{"do": "wait", "time": 0.8},
		# Nothing. Did anyone see that?
		{"do": "prop", "id": "body", "squash": 1.0, "time": 0.3},
		{"do": "wait", "time": 0.6},
		{"do": "prop", "id": "head", "turn": -34, "time": 0.25},
		{"do": "wait", "time": 0.6},
		{"do": "prop", "id": "head", "turn": 34, "time": 0.35},
		{"do": "wait", "time": 0.7},
		{"do": "prop", "id": "head", "turn": 0, "tilt": [18, 0], "time": 0.4},
		{"do": "prop", "id": "jar", "to": [0.0, 0.0, 1.95], "time": 1.1},
		{"do": "prop", "id": "lid", "to": [0.0, 0.58, 1.95], "time": 1.1},
		{"do": "wait", "time": 1.1},
		{"do": "sound", "cue": "ending_stamp"},
		{"do": "prop", "id": "arms", "scale": 0.01, "time": 0.3},
		{"do": "face", "who": "carrier", "toward": "other"},
		{"do": "face", "who": "other", "toward": "carrier"},
		{"do": "wait", "time": 0.8},
		{"do": "pose", "who": "carrier", "face": "wink", "for": 1.0},
		{"do": "pose", "who": "other", "face": "happy", "for": 1.0},
		{"do": "wait", "time": 0.6},
		# Up on the lid, one each side.
		{"do": "move", "who": "carrier", "to": [-0.3, 0.71, 1.98], "arc": 0.6, "time": 0.8},
		{"do": "wait", "time": 0.35},
		{"do": "move", "who": "other", "to": [0.3, 0.71, 1.98], "arc": 0.6, "time": 0.8},
		{"do": "wait", "time": 0.9},
		{"do": "face", "who": "carrier", "toward": [-0.3, 0.7, 9.0]},
		{"do": "face", "who": "other", "toward": [0.3, 0.7, 9.0]},
		{"do": "wait", "time": 0.4},
		# Together, now.
		{"do": "move", "who": "carrier", "to": [-0.3, 0.71, 1.98], "arc": 1.3, "time": 1.1},
		{"do": "move", "who": "other", "to": [0.3, 0.71, 1.98], "arc": 1.3, "time": 1.1},
		{"do": "prop", "id": "head", "tilt": [-10, 0], "time": 0.5},
		{"do": "wait", "time": 1.1},
		{"do": "sound", "cue": "ending_burp"},
		{"do": "shake", "amount": 1.4, "for": 0.9},
		{"do": "prop", "id": "jar", "squash": 0.7, "time": 0.07},
		{"do": "wait", "time": 0.08},
		{"do": "prop", "id": "jar", "squash": 1.0, "time": 0.4, "ease": "back"},
		{"do": "prop", "id": "lid", "to": [0.6, 11.0, 2.4], "spin": 700, "time": 1.3, "ease": "out"},
		{"do": "sound", "cue": "ending_fizz"},
		{"do": "camera", "frame": [[-3.6, -0.9, 3.6], [3.8, 4.6, 0.5], [1.3, -0.3, 3.4]], "margin": 0.4, "time": 1.3, "ease": "out"},
		{"do": "prop", "id": "pickle_0", "show": true, "to": [-3.2, 2.4, 3.2], "scale": 2.2, "spin": 24, "time": 1.5, "ease": "out"},
		{"do": "prop", "id": "pickle_1", "show": true, "to": [3.4, 3.0, 2.8], "scale": 2.6, "spin": -31, "time": 1.6, "ease": "out"},
		{"do": "prop", "id": "pickle_2", "show": true, "to": [-1.6, 4.4, 1.4], "scale": 2.0, "spin": 38, "time": 1.7, "ease": "out"},
		{"do": "prop", "id": "pickle_3", "show": true, "to": [1.9, 4.9, 1.8], "scale": 2.4, "spin": -45, "time": 1.8, "ease": "out"},
		{"do": "prop", "id": "pickle_4", "show": true, "to": [-4.6, 4.6, 0.6], "scale": 2.8, "spin": 52, "time": 1.9, "ease": "out"},
		{"do": "prop", "id": "pickle_5", "show": true, "to": [4.9, 4.4, 0.4], "scale": 2.2, "spin": -59, "time": 2.0, "ease": "out"},
		{"do": "prop", "id": "pickle_6", "show": true, "to": [-2.6, 0.9, 4.6], "scale": 1.8, "spin": 66, "time": 2.1, "ease": "out"},
		{"do": "prop", "id": "pickle_7", "show": true, "to": [2.7, 1.1, 4.8], "scale": 2.0, "spin": -73, "time": 2.2, "ease": "out"},
		{"do": "prop", "id": "pickle_8", "show": true, "to": [0.3, 6.2, 0.8], "scale": 2.6, "spin": 80, "time": 2.3, "ease": "out"},
		{"do": "move", "who": "carrier", "to": [-1.25, 0.0, 2.7], "arc": 2.1, "time": 1.7},
		{"do": "move", "who": "other", "to": [1.25, 0.0, 2.7], "arc": 2.1, "time": 1.7},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 7.0},
		{"do": "pose", "who": "other", "face": "joy", "for": 7.0},
		{"do": "wait", "time": 1.8},
		{"do": "sound", "cue": "ending_clear"},
		{"do": "prop", "id": "pickle_0", "to": [-3.8, 2.8, 3.2], "time": 6.0, "ease": "linear"},
		{"do": "prop", "id": "pickle_1", "to": [4.0, 3.4, 2.8], "time": 6.0, "ease": "linear"},
		{"do": "prop", "id": "pickle_2", "to": [-1.9, 4.8, 1.4], "time": 6.0, "ease": "linear"},
		{"do": "prop", "id": "pickle_3", "to": [2.2, 5.2, 1.8], "time": 6.0, "ease": "linear"},
		{"do": "prop", "id": "pickle_4", "to": [-5.4, 4.9, 0.6], "time": 6.0, "ease": "linear"},
		{"do": "prop", "id": "pickle_5", "to": [5.8, 4.8, 0.4], "time": 6.0, "ease": "linear"},
		{"do": "prop", "id": "pickle_6", "to": [-3.1, 1.2, 4.6], "time": 6.0, "ease": "linear"},
		{"do": "prop", "id": "pickle_7", "to": [3.2, 1.5, 4.8], "time": 6.0, "ease": "linear"},
		{"do": "prop", "id": "pickle_8", "to": [0.4, 6.5, 0.8], "time": 6.0, "ease": "linear"},
		{"do": "prop", "id": "body", "to": [0.0, 0.0, 0.0], "arc": 0.35, "time": 0.6},
		{"do": "pose", "who": "carrier", "hop": 0.4, "cheer": true, "sparkle": true},
		{"do": "pose", "who": "other", "hop": 0.4, "cheer": true, "sparkle": true},
		{"do": "wait", "time": 0.6},
		{"do": "shake", "amount": 0.5, "for": 0.4},
		{"do": "prop", "id": "head", "tilt": [0, 0], "sway": {"amp": 6.0, "rate": 1.4, "for": 4.0, "peak": 0.2}, "time": 0.4},
		{"do": "wait", "time": 1.2},
		{"do": "pose", "who": "carrier", "hop": 0.4, "cheer": true},
		{"do": "pose", "who": "other", "hop": 0.4, "cheer": true},
		{"do": "wait", "time": 2.6},
	],
}

## The strongest neighbour, far off on her rock, lifting what the pile sends up: `lifts` nods up and down on her horn.
static func _beetle(lifts: String, size: float, at: Array, haze: float) -> Dictionary:
	return {"at": at, "size": size, "haze": haze, "moves": [{"parts": ["beetle_head", {"part": lifts, "at": [0.0, 1.12, 0.05]}], "how": "sway", "loose": true, "at": [0.0, 1.42, 0.12], "axis": "x", "angle": 13.0, "rate": 0.9}]}

const FAR_COLORS := {"shell": "5fbf85", "shell_dark": "46967a", "shell_light": "d2eea6", "lid_dark": "c4524a", "sofa": "e8a03c", "teal": "7cc9c0", "belt": "d0503f", "brass": "e3b04f", "puff": "ffffff", "ink": "3b3330", "rock": "c9a48f", "rock_dark": "a2788a", "rug": "63b0a8", "cream": "fff1d6",
	"wood": "d3a878", "wood_dark": "a07a58", "wood_light": "ecc794", "ivory": "fff6e2"}

## What holds a floor up: furniture stacked from `foot` (m) to the floor's underside `top` (m), at x, z (m).
static func _under(x: float, top: float, z: float, rot: float, kinds: Array) -> Dictionary:
	var props: Array = []
	var at := top - 0.3
	for index in range(kinds.size()):
		at -= float(TALL_AS[kinds[index]])
		props.append({"kind": kinds[index], "at": [(index % 2) * 14 - 7, 0], "up": at, "lean": [0, (index * 47) % 50 - 25, 0]})
	return {"at": [x, 0.0, z], "rot": rot, "props": props}
const TALL_AS := {"02_wardrobe": 1.47, "02_piano": 0.9, "02_drawers": 0.77, "02_shed": 1.55, "02_sofa": 0.84, "02_table": 0.69}

static var DATA := Kit.dressing({
	"look": "sunset_dust",
	"goal": "crest",
	"far": {"leave_out": ["moon_cheese", "far_kite"], "landmark": {"model": PILE_MODEL, "parts": ["beetle_rock", "beetle_body"], "colors": FAR_COLORS, "tilt": [8, -38, 0], "stages": {
		PILE: _beetle("wardrobe", 0.30, [0.40, 0.03], 0.2), THROW: _beetle("piano", 0.42, [0.40, 0.0], 0.1), MOON: _beetle("shed", 0.50, [0.42, 0.0], 0.0).merged({"real": {"at": [40.9, 8.0, -9.0], "from": 15.0, "to": 12.0}})}}},
	"ground": {"*": "moon_dock", "yard": "grass", "apron": "grass", "porch": "grass", "landing": "mattress", "ledge": "tabletop", "jetty": "tabletop", "moon": "moon_dust", "step": "moon_dust"},
	"space": {
		"rocks": [[-7.6, -0.6, 0.4, 1.8], [-5.2, -1.4, 6.2, 1.5], [3.4, 1.9, -5.2, 1.7], [8.0, -1.6, 6.4, 1.6], [13.6, 0.6, 5.4, 1.5], [15.4, 3.6, -5.4, 1.8], [24.0, 2.4, 6.0, 1.6], [29.0, 2.2, 2.6, 1.7], [31.8, 6.4, -8.4, 1.6], [34.2, 2.6, 1.6, 1.8], [45.4, 4.4, -4.0, 1.9]],
		"drift": [{"props": [{"kind": "02_shed", "at": [0, 0], "size": 0.8}], "at": [-3.0, 3.2, -6.4], "bob": 0.12, "turn": 0.05}, {"props": [{"kind": "02_table", "at": [0, 0]}], "at": [16.4, 5.6, -4.6], "turn": 0.16}, {"props": [{"kind": "02_spoon", "at": [0, 0]}], "at": [30.4, 6.6, -7.2], "turn": 0.2}],
		"stacks": {
			PILE: [_under(6.6, 2.65, -2.2, 0, ["02_drawers", "02_wardrobe"]), _under(10.6, 2.65, -2.2, 0, ["02_piano", "02_shed"]), _under(10.7, 2.65, 2.0, 0, ["02_drawers", "02_piano", "02_sofa"]), _under(6.4, 2.65, 2.0, 0, ["02_wardrobe", "02_drawers"])],
			THROW: [_under(6.6, 2.65, 1.9, 0, ["02_wardrobe", "02_drawers", "02_shed"]), _under(10.0, 2.65, 1.9, 0, ["02_piano", "02_sofa", "02_wardrobe"]), _under(12.4, 2.05, 1.9, 0, ["02_drawers", "02_wardrobe"]), _under(16.4, 2.05, 1.9, 0, ["02_piano", "02_shed"]),
				_under(20.9, 4.35, 3.4, 0, ["02_wardrobe", "02_piano", "02_shed"]), _under(20.0, 5.45, 0.3, 0, ["02_drawers", "02_wardrobe", "02_sofa", "02_shed"]), _under(25.2, 5.45, 0.3, 0, ["02_shed", "02_piano", "02_wardrobe", "02_drawers"])],
			MOON: [_under(20.0, 5.45, 0.3, 0, ["02_drawers", "02_wardrobe", "02_sofa"]), _under(25.0, 5.45, 0.3, 0, ["02_shed", "02_piano", "02_wardrobe"]), _under(28.2, 4.85, -1.1, 0, ["02_wardrobe", "02_drawers"])],
		},
	},
	"props": {
		PILE: [
			{"kind": "02_wheezy_piano", "at": [915, 335], "surface": "apron"},
			{"kind": "02_drawers", "at": [1025, 325], "surface": "apron"},
			{"kind": "cottage", "at": [-520, -210], "surface": "porch", "width": 150, "depth": 100, "size": 0.85},
			{"kind": "tree", "at": [-590, 420], "surface": "yard", "size": 0.95},
			{"kind": "wash_line", "at": [-420, 425], "surface": "yard"},
			{"kind": "02_door", "at": [-560, 110], "surface": "yard", "rot": 20},
			{"kind": "02_spoon", "at": [-420, 190], "surface": "yard"},
			{"kind": "02_hammer", "at": [-330, 300], "surface": "yard", "rot": 15},
			{"kind": "02_sofa", "at": [-220, 415], "surface": "yard", "rot": -8},
			{"kind": "bush", "at": [370, 430], "surface": "yard", "size": 0.9},
			{"kind": "02_pickle_wardrobe", "at": [650, -240], "surface": "balcony"},
			{"kind": "02_drawers", "at": [765, -255], "surface": "balcony", "rot": -6},
		],
		THROW: [
			{"kind": "02_pickle_wardrobe", "at": [650, -240], "surface": "balcony"},
			{"kind": "02_drawers", "at": [765, -255], "surface": "balcony", "rot": -6},
			{"kind": "02_wheezy_piano", "at": [1240, -100], "surface": "landing"},
			{"kind": "02_sofa", "at": [2020, -300], "surface": "roof", "rot": 40},
			{"kind": "wash_line", "at": [2250, -410], "surface": "roof"},
			{"kind": "02_spoon", "at": [2540, 40], "surface": "roof"},
		],
		MOON: [
			{"kind": "02_sofa", "at": [2020, -300], "surface": "roof", "rot": 40},
			{"kind": "02_wardrobe", "at": [2690, -420], "surface": "jetty"},
			{"kind": "02_cushions", "at": [3750, -80], "surface": "moon"},
			{"kind": "02_table", "at": [4010, -390], "surface": "moon", "solid": []},
			{"kind": "02_beetle", "at": [4090, -900], "surface": "step", "anchor": "beetle"},
		],
	},
})
