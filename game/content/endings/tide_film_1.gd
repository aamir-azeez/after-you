extends RefCounted
## The end of Turn of the Tide with its talk in it (services/ending_scene.gd):
## a walk, then the talk's pictures. Points are the level's own, in metres.
const BITS := "res://assets/models/story_bits.glb"
const SCHOOL := "res://assets/models/school_bits.glb"
const Tide = preload("res://content/story/turn_of_the_tide.gd")
const WICKER = Tide.WICKER
const SAND := -0.21
## The terrace's height.
const UP := 0.48
## Spots by the bench.
const BENCH := [18.6, 0.0, 2.95]
const SEAT := 0.36
const ON_BENCH := [18.6, SEAT, 2.98]
const CLOTH_Z := 3.78
## Where a look at the cloth goes, so a face stays toward the lens.
const OVER_CLOTH := [19.0, 0.0, 4.4]
## In front of the lens, for a face that is meant for it.
const LENS := [20.0, 0.0, 14.0]
const LEFT_SPOT := [17.7, 0.0, 2.75]
const RIGHT_SPOT := [19.5, 0.0, 2.75]
## On the sand past the rock.
const ELDER_SPOT := [21.1, SAND, 3.05]
## A turning point.
const ELDER_FACES := [19.5, 0.0, 5.8]
## More to the lens, so the arm on the rope is clear of the head.
const AT_ROPE := [20.7, 0.0, 6.6]
## Out on the sand, clear of the wall and of whoever is beside it.
const BELL := [20.6, SAND, 2.0]
const HUNG := [20.6, 1.25, 1.88]
## The end of its clapper, from where it hangs.
const CLAPPER := [0.0, -0.37, 0.0]
## A view.
const BELL_VIEW := [19.95, 0.6, 2.85]
const CRAB_SPOT := [16.75, 0.0, 4.1]
## What it turns to, a little toward the lens.
const CRAB_FACES := [18.6, 0.0, 6.4]
## Past its claws from the lens.
const KEEPER_SPOT := [17.02, 0.0, 2.5]
## Out of the way of the steps until they are down.
const ASIDE := [16.4, 0.0, 2.95]
const OTTER_SPOT := [22.9, SAND, 2.15]
## Behind it, then up on it.
const AT_SHELL := [16.75, 0.0, 3.2]
const ON_SHELL := [16.82, 0.6, 3.885]
## Hold offsets.
const IN_HAND := [-0.43, 0.35, 0.2]
## The end of an arm, in the arm's own space.
const GRIP := [-0.4, -0.245, 0.336]
## Where a card's foot is, held by its top edge.
const PAW := [-0.03, -0.4, 0.5]
## The bare side of its shell, from its feet.
const ON_CRAB := [0.129, 0.61, 0.075]
const CARRIED := [-0.69, 0.08, 0.06]
## It turns with him from IN_FROM to ELDER_FACES, and is square on the bench after it.
const SQUARE := -60.0
const IN_FROM := [19.5, SAND, 3.4]
const EGG := {"cup": "6f94b8", "shell": "f7efe0"}
const FOOD = preload("res://presentation/kit/story_bits.gd").COLORS
const NIGHT := "1d1a4a"
const RED := "d9574a"

const DATA := {
	"origin": "level",
	"touches": [["keeper", "boat"], ["otter", "boat"], ["elder", "grip"], ["otter", "card"]],
	"cast": {"fallback": "left"},
	"props": {
		"elder": {"shape": "placed", "talker": "elder", "stays": true},
		"crab": {"shape": "placed", "talker": "crab", "stays": true},
		"keeper": {"shape": "placed", "talker": "keeper", "stays": true},
		"otter": {"shape": "placed", "talker": "otter", "stays": true},
		"frame": {"shape": "kit", "spec": {"kind": "bell_frame"}, "at": BELL, "stays": true},
		"bell": {"shape": "kit", "spec": {"kind": "hung_bell"}, "at": HUNG, "stays": true},
		"grip": {"shape": "cylinder", "size": [0.05, 0.16], "color": "8a5a3a", "at": [20.6, 0.3, 2.0], "hand": {"part": "ArmL", "at": GRIP}, "stays": true},
		"rope": {"shape": "rope", "from": "bell", "hangs": CLAPPER, "to": "grip", "length": 1.45, "stays": true},
		"bench": {"shape": "kit", "spec": {"kind": "bench", "size": 1.25}, "at": BENCH, "stays": true},
		"cloth": {"shape": "kit", "spec": {"kind": "rug", "width": 176, "depth": 76, "color": RED}, "at": [18.6, 0.0, CLOTH_Z], "stays": true},
		"basket": {"shape": "model", "model": SCHOOL, "part": "lunch_basket", "colors": WICKER, "scale": 1.3, "at": [22.5, 0.1, 3.4], "rot": [0, SQUARE, 0], "shown": false, "stays": true},
		"lid": {"shape": "model", "model": SCHOOL, "part": "lunch_basket_lid", "colors": WICKER, "scale": 1.3, "ride": "basket", "at": [22.5, 0.331, 3.4], "rot": [0, SQUARE, 0], "shown": false, "stays": true},
		"egg": {"shape": "model", "model": SCHOOL, "part": "boiled_egg", "colors": EGG, "at": [18.6, 0.5, 2.98], "shown": false, "scale": 1.05, "stays": true},
		"apple_1": {"shape": "model", "model": BITS, "part": "apple", "colors": FOOD, "at": [18.6, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 1.05, "stays": true},
		"sandwich_1": {"shape": "model", "model": BITS, "part": "sandwich", "colors": FOOD, "at": [18.6, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 1.05, "stays": true},
		"pudding_1": {"shape": "model", "model": BITS, "part": "pudding", "colors": FOOD, "at": [18.6, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 0.85, "stays": true},
		"spoon_1": {"shape": "model", "model": BITS, "part": "spoon", "colors": FOOD, "at": [18.6, 0.5, 2.98], "rot": [0, 90, 0], "shown": false, "scale": 1.05, "stays": true},
		"apple_2": {"shape": "model", "model": BITS, "part": "apple", "colors": FOOD, "at": [18.6, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 1.05, "stays": true},
		"sandwich_2": {"shape": "model", "model": BITS, "part": "sandwich", "colors": FOOD, "at": [18.6, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 1.05, "stays": true},
		"pudding_2": {"shape": "model", "model": BITS, "part": "pudding", "colors": FOOD, "at": [18.6, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 0.85, "stays": true},
		"spoon_2": {"shape": "model", "model": BITS, "part": "spoon", "colors": FOOD, "at": [18.6, 0.5, 2.98], "rot": [0, 90, 0], "shown": false, "scale": 1.05, "stays": true},
		"apple_3": {"shape": "model", "model": BITS, "part": "apple", "colors": FOOD, "at": [18.6, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 1.05, "stays": true},
		"sandwich_3": {"shape": "model", "model": BITS, "part": "sandwich", "colors": FOOD, "at": [18.6, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 1.05, "stays": true},
		"pudding_3": {"shape": "model", "model": BITS, "part": "pudding", "colors": FOOD, "at": [18.6, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 0.85, "stays": true},
		"spoon_3": {"shape": "model", "model": BITS, "part": "spoon", "colors": FOOD, "at": [18.6, 0.5, 2.98], "rot": [0, 90, 0], "shown": false, "scale": 1.8, "stays": true},
		"lamp": {"shape": "kit", "spec": {"kind": "lantern", "size": 1.35}, "at": [21.7, SAND, 1.8], "stays": true},
		"pool": {"shape": "kit", "spec": {"kind": "light_pool", "radius": 130}, "at": [19.6, 0.02, 3.5], "stays": true},
		"card": {"shape": "model", "model": BITS, "part": "card", "colors": {"paper": "f4ecd8", "ink": "6a4bb5"}, "at": [15.65, 0.4, 2.6], "rot": [0, 180, 0], "hand": {"part": "ArmL", "at": PAW}, "shown": false},
		"print": {"shape": "kit", "spec": Tide.PRINTS, "on": "crab", "part": "Shell", "at": ON_CRAB, "rot": [32, 0, 0], "shown": false},
	},
	"steps": [
		{"do": "camera", "frame": ["carrier", "other"], "margin": 1.3, "time": 0.8},
		{"do": "pose", "who": "carrier", "face": "happy", "hop": 0.3, "for": 1.2},
		{"do": "pose", "who": "other", "face": "happy", "hop": 0.3, "for": 1.2},
		{"do": "wait", "time": 1.2},
		{"do": "face", "who": "carrier", "toward": BENCH},
		{"do": "face", "who": "other", "toward": BENCH},
		{"do": "wait", "time": 0.4},
		{"do": "camera", "who": "carrier", "track": true, "size": 3.4, "time": 0.9},
		{"do": "tint", "color": NIGHT, "alpha": 0.2, "time": 4.0},
		{"do": "walk", "who": "other", "to": [-9.0, 0.0, 3.2], "via": [[-10.3, UP, 1.15], [-10.3, 0.0, 2.35]], "together": true},
		{"do": "wait", "time": 0.45},
		# Whoever waits there gets in place and turns while nobody can see it, before the view cuts to them.
		{"do": "actor", "id": "elder", "to": [23.5, SAND, 3.4], "speed": 900.0, "toward": IN_FROM, "together": true, "parts": {"Lunch": false}},
		{"do": "actor", "id": "crab", "to": CRAB_SPOT, "speed": 900.0, "toward": CRAB_FACES, "together": true},
		{"do": "actor", "id": "keeper", "to": ASIDE, "speed": 900.0, "toward": ELDER_SPOT, "together": true},
		{"do": "actor", "id": "otter", "to": OTTER_SPOT, "speed": 900.0, "toward": ELDER_FACES, "together": true},
		{"do": "prop", "id": "card", "follow": "otter", "hold": [0.0, 0.06, 0.46], "show": true},
		{"do": "prop", "id": "basket", "follow": "elder", "hold": CARRIED, "show": true},
		{"do": "prop", "id": "lid", "show": true},
		{"do": "walk", "who": "carrier", "to": [-9.75, 0.0, 3.6], "via": [[-10.8, UP, 1.15], [-10.8, 0.0, 2.35]]},
		# Further along the same walk, over the rock and down its steps.
		{"do": "camera", "at": [18.4, 0.45, 2.75], "size": 3.5, "time": 0.0},
		{"do": "move", "who": "other", "to": [17.15, UP, 0.75], "time": 0.0, "carried": true},
		{"do": "move", "who": "carrier", "to": [16.75, UP, 0.0], "time": 0.0, "carried": true},
		{"do": "walk", "who": "other", "to": RIGHT_SPOT, "via": [[17.15, UP, 1.25], [17.15, 0.0, 2.3], [17.75, 0.0, 2.85], [17.85, 0.0, 3.5], [19.4, 0.0, 3.5]], "together": true},
		{"do": "walk", "who": "carrier", "to": LEFT_SPOT, "via": [[17.0, UP, 1.25], [17.0, 0.0, 2.25]]},
		{"do": "camera", "at": [18.75, 0.45, 3.35], "size": 3.5, "time": 1.2},
		{"do": "actor", "id": "keeper", "to": KEEPER_SPOT, "speed": 0.8, "toward": ELDER_SPOT, "together": true},
		{"do": "wait", "time": 1.4},
		{"do": "sound", "cue": "ending_clear"},
		{"do": "face", "who": "carrier", "toward": [22.5, 0.0, 3.4]},
		{"do": "face", "who": "other", "toward": [22.5, 0.0, 3.4]},
		{"do": "wait", "time": 0.6},
		{"do": "sound", "cue": "ending_clear"},
		{"do": "wait", "time": 0.6},
		{"do": "sound", "cue": "ending_clear"},
		{"do": "actor", "id": "elder", "to": [22.4, SAND, 3.4], "speed": 0.9, "steps": "sand", "clip": "cane_point", "for": 1.6},
		{"do": "sound", "cue": "cane_tap"},
		{"do": "actor", "id": "elder", "clip": "cane_tap", "for": 1.3},
		{"do": "actor", "id": "elder", "path": [[21.7, SAND, 3.35], ELDER_SPOT], "speed": 0.8, "steps": "sand", "toward": ELDER_FACES},
		{"do": "wait", "time": 0.4},
		{"do": "tint", "color": NIGHT, "alpha": 0.0, "time": 1.2},
		{"do": "prop", "id": "basket", "follow": "", "to": ON_BENCH, "time": 0.9, "arc": 0.5, "bend": [0.0, 0.0, 0.8]},
		{"do": "wait", "time": 0.8},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "wait", "time": 0.5},
		{"do": "talk", "id": "done"},
	# Picture 1.
		{"do": "actor", "id": "elder", "toward": ELDER_FACES, "clip": "sit", "rests": true, "together": true},
		{"do": "pose", "who": "carrier", "rest": "sit"},
		{"do": "pose", "who": "other", "rest": "sit"},
		{"do": "camera", "at": [18.65, 0.55, 3.0], "size": 1.7, "time": 0.0},
		{"do": "face", "who": "carrier", "toward": ON_BENCH},
		{"do": "face", "who": "other", "toward": ON_BENCH},
		{"do": "wait", "time": 0.4},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "prop", "id": "lid", "tilt": [-88, 0], "time": 0.8, "ease": "back"},
		{"do": "wait", "time": 1.3},
		{"do": "camera", "at": [18.6, 0.25, 3.55], "size": 1.85, "time": 0.9},
		{"do": "face", "who": "carrier", "toward": OVER_CLOTH},
		{"do": "face", "who": "other", "toward": OVER_CLOTH},
		{"do": "sound", "cue": "ending_burp", "variant": 0},
		{"do": "prop", "id": "apple_1", "show": true, "to": [17.9, 0.02, 3.62], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.13},
		{"do": "prop", "id": "apple_2", "show": true, "to": [18.42, 0.02, 3.62], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.13},
		{"do": "prop", "id": "apple_3", "show": true, "to": [18.94, 0.02, 3.62], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.35},
		{"do": "sound", "cue": "ending_burp", "variant": 1},
		{"do": "prop", "id": "sandwich_1", "show": true, "to": [18.17, 0.02, 3.62], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.13},
		{"do": "prop", "id": "sandwich_2", "show": true, "to": [18.69, 0.02, 3.62], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.13},
		{"do": "prop", "id": "sandwich_3", "show": true, "to": [19.21, 0.02, 3.62], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.35},
		{"do": "sound", "cue": "ending_burp", "variant": 2},
		{"do": "prop", "id": "pudding_1", "show": true, "to": [17.94, 0.02, 3.95], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.13},
		{"do": "prop", "id": "pudding_2", "show": true, "to": [18.46, 0.02, 3.95], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.13},
		{"do": "prop", "id": "pudding_3", "show": true, "to": [18.98, 0.02, 3.95], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.35},
		{"do": "sound", "cue": "ending_latch", "variant": 1},
		{"do": "prop", "id": "spoon_1", "show": true, "to": [18.19, 0.02, 3.96], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.13},
		{"do": "prop", "id": "spoon_2", "show": true, "to": [18.71, 0.02, 3.96], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.13},
		{"do": "prop", "id": "spoon_3", "show": true, "to": [19.25, 0.02, 3.96], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.35},
		{"do": "sound", "cue": "ending_burp", "variant": 0},
		{"do": "prop", "id": "egg", "show": true, "to": [19.41, 0.02, 3.78], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 3.0},
		{"do": "talk_on"},
		# Picture 2.
		{"do": "camera", "at": [16.9, 0.45, 3.6], "size": 1.9, "time": 0.0},
		{"do": "prop", "id": "lid", "tilt": [0, 0], "time": 0.0},
		{"do": "actor", "id": "crab", "toward": LENS, "together": true},
		{"do": "actor", "id": "keeper", "to": AT_SHELL, "speed": 1.0, "toward": LENS},
		{"do": "wait", "time": 0.3},
		{"do": "actor", "id": "keeper", "to": ON_SHELL, "arc": 0.3, "speed": 1.8, "toward": LENS},
		{"do": "actor", "id": "keeper", "clip": "stamp_picture", "for": 4.0, "together": true},
		{"do": "wait", "time": 2.12},
		{"do": "sound", "cue": "keeper_thump"},
		{"do": "shake", "amount": 0.5, "for": 0.4},
		{"do": "actor", "id": "crab", "parts": {"print": true}, "together": true},
		{"do": "wait", "time": 1.9},
		{"do": "actor", "id": "keeper", "to": AT_SHELL, "arc": 0.2, "speed": 1.8, "together": true},
		{"do": "wait", "time": 0.9},
		{"do": "actor", "id": "keeper", "to": KEEPER_SPOT, "speed": 1.3, "toward": CRAB_SPOT, "together": true},
		{"do": "camera", "at": [16.8, 0.4, 4.05], "size": 1.15, "time": 0.8},
		{"do": "wait", "time": 3.4},
		{"do": "talk_on"},
	# Picture 3.
		{"do": "camera", "at": [16.75, 0.5, 4.05], "size": 1.2, "tilt": 16, "time": 0.0},
		{"do": "actor", "id": "crab", "toward": LENS, "clip": "claw_up", "for": 4.4, "together": true},
		{"do": "wait", "time": 4.2},
		{"do": "talk_on"},
		# Picture 4.
		{"do": "camera", "at": BELL_VIEW, "size": 3.5, "tilt": 0, "time": 0.0},
		{"do": "actor", "id": "crab", "toward": CRAB_FACES},
		{"do": "actor", "id": "elder", "toward": AT_ROPE, "clip": "point", "for": 1.9, "together": true},
		{"do": "pose", "who": "carrier", "rest": "rest"},
		{"do": "pose", "who": "other", "rest": "rest"},
		{"do": "wait", "time": 0.4},
		{"do": "prop", "id": "grip", "follow": "elder", "hold": IN_HAND, "time": 0.7},
		{"do": "sound", "cue": "rope_creak"},
		{"do": "wait", "time": 2.4},
		{"do": "talk_on"},
		# Picture 5.
		{"do": "camera", "at": BELL_VIEW, "size": 3.5, "time": 0.0},
		{"do": "wait", "time": 0.3},
		# One pull: the arm goes up, and comes down as this clip is let go.
		{"do": "actor", "id": "elder", "clip": "wave", "for": 0.65, "together": true},
		{"do": "wait", "time": 0.8},
		{"do": "sound", "cue": "ending_bell"},
		{"do": "shake", "amount": 0.7, "for": 0.5},
		{"do": "prop", "id": "bell", "sway": {"amp": 15, "rate": 1.0, "for": 4.0, "peak": 0.06}},
		{"do": "wait", "time": 1.6},
		{"do": "talk_on"},
	# Picture 6.
		{"do": "camera", "at": BELL_VIEW, "size": 3.5, "time": 0.0},
		# From where they are: nearer they would stand in the bench.
		{"do": "face", "who": "carrier", "toward": ON_BENCH},
		{"do": "face", "who": "other", "toward": ON_BENCH},
		{"do": "pose", "who": "carrier", "face": "happy", "for": 1.2, "hop": 0.12},
		{"do": "pose", "who": "other", "face": "happy", "for": 1.2, "hop": 0.12},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "prop", "id": "lid", "tilt": [-75, 0], "time": 0.9, "ease": "inout"},
		{"do": "wait", "time": 1.6},
		{"do": "actor", "id": "elder", "clip": "wave", "for": 0.65, "together": true},
		{"do": "wait", "time": 0.8},
		{"do": "sound", "cue": "ending_bell"},
		{"do": "shake", "amount": 0.7, "for": 0.5},
		{"do": "prop", "id": "bell", "sway": {"amp": 15, "rate": 1.0, "for": 5.0, "peak": 0.06}},
		{"do": "pose", "who": "carrier", "face": "surprised", "for": 9.0},
		{"do": "pose", "who": "other", "face": "surprised", "for": 9.0},
		{"do": "wait", "time": 1.4},
		{"do": "prop", "id": "lid", "tilt": [0, 0], "time": 0.3, "ease": "bounce"},
		{"do": "sound", "cue": "ending_lid"},
		{"do": "wait", "time": 1.0},
		{"do": "face", "who": "carrier", "toward": ELDER_SPOT},
		{"do": "face", "who": "other", "toward": ELDER_SPOT},
		{"do": "wait", "time": 1.4},
		{"do": "actor", "id": "elder", "toward": BELL, "clip": "idle", "for": 1.9, "together": true},
		{"do": "wait", "time": 2.6},
		{"do": "actor", "id": "elder", "toward": AT_ROPE, "clip": "idle", "for": 0.8, "together": true},
		{"do": "wait", "time": 1.2},
		{"do": "talk_on"},
		{"do": "wait", "time": 0.8},
	],
}
