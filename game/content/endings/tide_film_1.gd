extends RefCounted
## The end of Turn of the Tide with its talk in it (services/ending_scene.gd):
## a walk, then the talk's pictures. Points are the level's own, in metres.
const BITS := "res://assets/models/story_bits.glb"
const SCHOOL := "res://assets/models/school_bits.glb"
const WICKER = preload("res://content/story/turn_of_the_tide.gd").WICKER
const SAND := -0.21
## The terrace's height.
const UP := 0.48
## Spots by the bench.
const BENCH := [18.05, 0.0, 2.95]
const SEAT := 0.36
const ON_BENCH := [18.05, SEAT, 2.98]
const CLOTH_Z := 3.78
## In front of the lens, for a face that is meant for it.
const LENS := [20.0, 0.0, 14.0]
const LEFT_SPOT := [17.15, 0.0, 2.75]
const RIGHT_SPOT := [18.95, 0.0, 2.75]
## Two spots.
const LEFT_LID := [17.6, 0.0, 2.68]
const RIGHT_LID := [18.5, 0.0, 2.68]
const ELDER_SPOT := [19.98, 0.0, 3.12]
## A turning point.
const ELDER_FACES := [19.0, 0.0, 5.8]
## A spot by the bench.
const BELL := [19.62, 0.0, 1.72]
const HUNG := [19.62, 1.46, 1.6]
const CRAB_SPOT := [16.1, 0.0, 4.05]
const KEEPER_SPOT := [16.65, 0.0, 2.55]
const OTTER_SPOT := [16.1, 0.0, 2.05]
const STAMPED := [16.55, 0.0, 3.65]
## A spot.
const AT_SHELL := [16.05, 0.0, 3.55]
## Hold offsets.
const IN_HAND := [-0.3, 0.44, 0.22]
const PULLED := [-0.3, 0.24, 0.26]
const CARRIED := [-0.5, 0.08, 0.06]
const EGG := {"cup": "6f94b8", "shell": "f7efe0"}
const FOOD = preload("res://presentation/kit/story_bits.gd").COLORS
const NIGHT := "1d1a4a"
const RED := "d9574a"

const DATA := {
	"origin": "level",
	"cast": {"fallback": "left"},
	"props": {
		"elder": {"shape": "placed", "talker": "elder", "stays": true},
		"crab": {"shape": "placed", "talker": "crab", "stays": true},
		"keeper": {"shape": "placed", "talker": "keeper", "stays": true},
		"otter": {"shape": "placed", "talker": "otter", "stays": true},
		"frame": {"shape": "kit", "spec": {"kind": "bell_frame"}, "at": BELL, "stays": true},
		"bell": {"shape": "kit", "spec": {"kind": "hung_bell"}, "at": HUNG, "stays": true},
		"grip": {"shape": "cylinder", "size": [0.05, 0.16], "color": "8a5a3a", "at": [19.62, 0.6, 1.8], "stays": true},
		"rope": {"shape": "rope", "from": [19.62, 1.02, 1.6], "to": "grip", "length": 1.75, "stays": true},
		"bench": {"shape": "kit", "spec": {"kind": "bench", "size": 1.25}, "at": BENCH, "stays": true},
		"cloth": {"shape": "kit", "spec": {"kind": "rug", "width": 176, "depth": 76, "color": RED}, "at": [18.05, 0.0, CLOTH_Z], "stays": true},
		"basket": {"shape": "model", "model": SCHOOL, "part": "lunch_basket", "colors": WICKER, "scale": 1.3, "at": [22.0, 0.1, 3.4], "stays": true},
		"lid": {"shape": "model", "model": SCHOOL, "part": "lunch_basket_lid", "colors": WICKER, "scale": 1.3, "ride": "basket", "at": [22.0, 0.331, 3.4], "stays": true},
		"egg": {"shape": "model", "model": SCHOOL, "part": "boiled_egg", "colors": EGG, "at": [18.05, 0.5, 2.98], "shown": false, "scale": 1.05, "stays": true},
		"apple_1": {"shape": "model", "model": BITS, "part": "apple", "colors": FOOD, "at": [18.05, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 1.05, "stays": true},
		"sandwich_1": {"shape": "model", "model": BITS, "part": "sandwich", "colors": FOOD, "at": [18.05, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 1.05, "stays": true},
		"pudding_1": {"shape": "model", "model": BITS, "part": "pudding", "colors": FOOD, "at": [18.05, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 0.85, "stays": true},
		"spoon_1": {"shape": "model", "model": BITS, "part": "spoon", "colors": FOOD, "at": [18.05, 0.5, 2.98], "rot": [0, 90, 0], "shown": false, "scale": 1.05, "stays": true},
		"apple_2": {"shape": "model", "model": BITS, "part": "apple", "colors": FOOD, "at": [18.05, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 1.05, "stays": true},
		"sandwich_2": {"shape": "model", "model": BITS, "part": "sandwich", "colors": FOOD, "at": [18.05, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 1.05, "stays": true},
		"pudding_2": {"shape": "model", "model": BITS, "part": "pudding", "colors": FOOD, "at": [18.05, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 0.85, "stays": true},
		"spoon_2": {"shape": "model", "model": BITS, "part": "spoon", "colors": FOOD, "at": [18.05, 0.5, 2.98], "rot": [0, 90, 0], "shown": false, "scale": 1.05, "stays": true},
		"apple_3": {"shape": "model", "model": BITS, "part": "apple", "colors": FOOD, "at": [18.05, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 1.05, "stays": true},
		"sandwich_3": {"shape": "model", "model": BITS, "part": "sandwich", "colors": FOOD, "at": [18.05, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 1.05, "stays": true},
		"pudding_3": {"shape": "model", "model": BITS, "part": "pudding", "colors": FOOD, "at": [18.05, 0.5, 2.98], "rot": [0, 0, 0], "shown": false, "scale": 0.85, "stays": true},
		"spoon_3": {"shape": "model", "model": BITS, "part": "spoon", "colors": FOOD, "at": [18.05, 0.5, 2.98], "rot": [0, 90, 0], "shown": false, "scale": 1.8, "stays": true},
		"lamp": {"shape": "kit", "spec": {"kind": "lantern", "size": 1.35}, "at": [20.55, 0.0, 2.3], "stays": true},
		"pool": {"shape": "kit", "spec": {"kind": "light_pool", "radius": 130}, "at": [19.3, 0.02, 3.5], "stays": true},
		"card": {"shape": "model", "model": BITS, "part": "card", "colors": {"paper": "f4ecd8", "ink": "6a4bb5"}, "at": [15.65, 0.4, 2.6], "scale": 1.2},
	},
	"steps": [
		{"do": "actor", "id": "elder", "to": [23.0, SAND, 3.4], "speed": 900.0, "parts": {"Lunch": false}},
		{"do": "actor", "id": "crab", "to": CRAB_SPOT, "speed": 900.0, "toward": ELDER_SPOT},
		{"do": "actor", "id": "keeper", "to": KEEPER_SPOT, "speed": 900.0, "toward": ELDER_SPOT},
		{"do": "actor", "id": "otter", "to": OTTER_SPOT, "speed": 900.0, "toward": ELDER_SPOT},
		{"do": "prop", "id": "basket", "follow": "elder", "hold": CARRIED},
		{"do": "prop", "id": "card", "follow": "otter", "hold": [0.16, 0.3, 0.2]},
		{"do": "camera", "frame": ["carrier", "other"], "margin": 1.3, "time": 0.8},
		{"do": "pose", "who": "carrier", "face": "happy", "hop": 0.3, "for": 1.2},
		{"do": "pose", "who": "other", "face": "happy", "hop": 0.3, "for": 1.2},
		{"do": "wait", "time": 1.2},
		{"do": "face", "who": "carrier", "toward": BENCH},
		{"do": "face", "who": "other", "toward": BENCH},
		{"do": "wait", "time": 0.4},
		{"do": "camera", "who": "carrier", "track": true, "size": 3.4, "time": 0.9},
		{"do": "tint", "color": NIGHT, "alpha": 0.2, "time": 6.0},
		{"do": "walk", "who": "other", "to": RIGHT_SPOT, "via": [[-10.35, UP, 1.25], [-10.35, 0.0, 2.3], [-9.1, 0.0, 4.4], [-8.4, -0.3, 5.7], [18.55, -0.3, 5.7], [19.0, 0.0, 4.5], [18.95, 0.0, 3.6]], "speed": 4.6, "together": true},
		{"do": "walk", "who": "carrier", "to": LEFT_SPOT, "via": [[-10.75, UP, 1.25], [-10.75, 0.0, 2.3], [-9.6, 0.0, 4.4], [-8.7, -0.3, 5.3], [17.0, -0.3, 5.2], [17.15, 0.0, 4.4]], "speed": 4.4},
		{"do": "camera", "at": [18.2, 0.45, 3.35], "size": 3.5, "time": 1.2},
		{"do": "sound", "cue": "ending_clear"},
		{"do": "face", "who": "carrier", "toward": [22.0, 0.0, 3.4]},
		{"do": "face", "who": "other", "toward": [22.0, 0.0, 3.4]},
		{"do": "wait", "time": 0.6},
		{"do": "sound", "cue": "ending_clear"},
		{"do": "wait", "time": 0.6},
		{"do": "sound", "cue": "ending_clear"},
		{"do": "actor", "id": "elder", "to": [21.9, SAND, 3.4], "speed": 0.9, "steps": "sand", "clip": "cane_point", "for": 1.6},
		{"do": "sound", "cue": "cane_tap"},
		{"do": "actor", "id": "elder", "clip": "cane_tap", "for": 1.3},
		{"do": "actor", "id": "elder", "path": [[20.8, SAND, 3.35], [20.3, 0.0, 3.25], ELDER_SPOT], "speed": 0.8, "steps": "sand", "toward": ELDER_FACES},
		{"do": "wait", "time": 0.4},
		{"do": "tint", "color": NIGHT, "alpha": 0.0, "time": 1.2},
		{"do": "prop", "id": "basket", "follow": "", "to": ON_BENCH, "time": 0.8, "arc": 0.5},
		{"do": "wait", "time": 0.8},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "wait", "time": 0.5},
		{"do": "talk", "id": "done"},
	# Picture 1.
		{"do": "camera", "at": [18.1, 0.55, 3.0], "size": 1.7, "time": 0.0},
		{"do": "face", "who": "carrier", "toward": ON_BENCH},
		{"do": "face", "who": "other", "toward": ON_BENCH},
		{"do": "wait", "time": 0.4},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "prop", "id": "lid", "tilt": [-88, 0], "time": 0.8, "ease": "back"},
		{"do": "wait", "time": 1.3},
		{"do": "camera", "at": [18.05, 0.25, 3.55], "size": 1.85, "time": 0.9},
		{"do": "sound", "cue": "ending_burp", "variant": 0},
		{"do": "prop", "id": "apple_1", "show": true, "to": [17.35, 0.02, 3.62], "time": 0.5, "arc": 0.7},
		{"do": "prop", "id": "apple_2", "show": true, "to": [17.87, 0.02, 3.62], "time": 0.5, "arc": 0.7},
		{"do": "prop", "id": "apple_3", "show": true, "to": [18.39, 0.02, 3.62], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.55},
		{"do": "sound", "cue": "ending_burp", "variant": 1},
		{"do": "prop", "id": "sandwich_1", "show": true, "to": [17.62, 0.02, 3.62], "time": 0.5, "arc": 0.7},
		{"do": "prop", "id": "sandwich_2", "show": true, "to": [18.14, 0.02, 3.62], "time": 0.5, "arc": 0.7},
		{"do": "prop", "id": "sandwich_3", "show": true, "to": [18.66, 0.02, 3.62], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.55},
		{"do": "sound", "cue": "ending_burp", "variant": 2},
		{"do": "prop", "id": "pudding_1", "show": true, "to": [17.39, 0.02, 3.95], "time": 0.5, "arc": 0.7},
		{"do": "prop", "id": "pudding_2", "show": true, "to": [17.91, 0.02, 3.95], "time": 0.5, "arc": 0.7},
		{"do": "prop", "id": "pudding_3", "show": true, "to": [18.43, 0.02, 3.95], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.55},
		{"do": "sound", "cue": "ending_latch", "variant": 1},
		{"do": "prop", "id": "spoon_1", "show": true, "to": [17.64, 0.02, 3.96], "time": 0.5, "arc": 0.7},
		{"do": "prop", "id": "spoon_2", "show": true, "to": [18.16, 0.02, 3.96], "time": 0.5, "arc": 0.7},
		{"do": "prop", "id": "spoon_3", "show": true, "to": [18.7, 0.02, 3.96], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 0.55},
		{"do": "sound", "cue": "ending_burp", "variant": 0},
		{"do": "prop", "id": "egg", "show": true, "to": [18.86, 0.02, 3.78], "time": 0.5, "arc": 0.7},
		{"do": "wait", "time": 3.0},
		{"do": "talk_on"},
		# Picture 2.
		{"do": "camera", "at": [16.4, 0.4, 3.55], "size": 1.9, "time": 0.0},
		{"do": "prop", "id": "lid", "tilt": [0, 0], "time": 0.0},
		{"do": "actor", "id": "crab", "to": STAMPED, "gait": "run", "toward": LENS, "together": true},
		{"do": "actor", "id": "keeper", "to": AT_SHELL, "speed": 1.3, "toward": STAMPED},
		{"do": "actor", "id": "keeper", "toward": STAMPED, "clip": "stamp_thump", "for": 1.8, "together": true},
		{"do": "wait", "time": 0.76},
		{"do": "sound", "cue": "keeper_thump"},
		{"do": "shake", "amount": 0.5, "for": 0.4},
		{"do": "actor", "id": "crab", "parts": {"MarkStamp": true}, "clip": "shell_duck", "for": 0.9, "together": true},
		{"do": "wait", "time": 1.1},
		{"do": "actor", "id": "keeper", "to": KEEPER_SPOT, "speed": 1.3, "toward": STAMPED, "together": true},
		{"do": "camera", "at": [16.57, 0.42, 3.65], "size": 1.15, "time": 0.8},
		{"do": "wait", "time": 1.2},
		{"do": "prop", "id": "crab", "turn": 360, "time": 3.0, "ease": "inout"},
		{"do": "wait", "time": 4.0},
		{"do": "talk_on"},
	# Picture 3.
		{"do": "camera", "at": [16.5, 0.52, 3.65], "size": 1.15, "tilt": 16, "time": 0.0},
		{"do": "actor", "id": "crab", "toward": LENS, "clip": "claw_up", "for": 4.4, "together": true},
		{"do": "wait", "time": 4.2},
		{"do": "talk_on"},
		# Picture 4.
		{"do": "camera", "at": [19.2, 0.95, 2.4], "size": 3.0, "tilt": 0, "time": 0.0},
		{"do": "actor", "id": "crab", "to": CRAB_SPOT, "speed": 900.0, "toward": ELDER_FACES},
		{"do": "actor", "id": "elder", "toward": ELDER_FACES, "together": true},
		{"do": "prop", "id": "grip", "follow": "elder", "hold": IN_HAND, "time": 0.9, "arc": 0.1},
		{"do": "sound", "cue": "rope_creak"},
		{"do": "wait", "time": 2.6},
		{"do": "talk_on"},
		# Picture 5.
		{"do": "camera", "at": [19.2, 0.95, 2.4], "size": 3.0, "time": 0.0},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "grip", "follow": "elder", "hold": PULLED, "time": 0.25},
		{"do": "wait", "time": 0.25},
		{"do": "sound", "cue": "ending_bell"},
		{"do": "shake", "amount": 0.7, "for": 0.5},
		{"do": "prop", "id": "bell", "sway": {"amp": 30, "rate": 1.0, "for": 4.0, "peak": 0.06}},
		{"do": "prop", "id": "grip", "follow": "elder", "hold": IN_HAND, "time": 0.5},
		{"do": "wait", "time": 1.6},
		{"do": "talk_on"},
	# Picture 6.
		{"do": "camera", "at": [18.7, 0.75, 2.7], "size": 2.8, "time": 0.0},
		{"do": "walk", "who": "carrier", "to": LEFT_LID, "speed": 1.4, "hop": 0.18, "stride": 0.25, "together": true},
		{"do": "walk", "who": "other", "to": RIGHT_LID, "speed": 1.4, "hop": 0.18, "stride": 0.25, "together": true},
		{"do": "wait", "time": 0.5},
		{"do": "face", "who": "carrier", "toward": ON_BENCH},
		{"do": "face", "who": "other", "toward": ON_BENCH},
		{"do": "pose", "who": "carrier", "face": "happy", "for": 1.2, "hop": 0.12},
		{"do": "pose", "who": "other", "face": "happy", "for": 1.2, "hop": 0.12},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "prop", "id": "lid", "tilt": [-75, 0], "time": 0.9, "ease": "inout"},
		{"do": "wait", "time": 1.0},
		{"do": "sound", "cue": "ending_bell"},
		{"do": "shake", "amount": 0.7, "for": 0.5},
		{"do": "prop", "id": "bell", "sway": {"amp": 30, "rate": 1.0, "for": 5.0, "peak": 0.06}},
		{"do": "pose", "who": "carrier", "face": "surprised", "for": 9.0},
		{"do": "pose", "who": "other", "face": "surprised", "for": 9.0},
		{"do": "wait", "time": 2.0},
		{"do": "prop", "id": "lid", "tilt": [0, 0], "time": 0.3, "ease": "bounce"},
		{"do": "sound", "cue": "ending_lid"},
		{"do": "wait", "time": 1.0},
		{"do": "face", "who": "carrier", "toward": ELDER_SPOT},
		{"do": "face", "who": "other", "toward": ELDER_SPOT},
		{"do": "camera", "at": [19.1, 0.95, 2.4], "size": 3.0, "time": 0.8},
		{"do": "wait", "time": 1.6},
		{"do": "actor", "id": "elder", "toward": [20.4, 0.0, -1.0], "clip": "idle", "for": 1.9, "together": true},
		{"do": "wait", "time": 2.6},
		{"do": "actor", "id": "elder", "toward": ELDER_FACES, "clip": "idle", "for": 0.8, "together": true},
		{"do": "wait", "time": 1.2},
		{"do": "talk_on"},
		{"do": "wait", "time": 0.8},
	],
}
