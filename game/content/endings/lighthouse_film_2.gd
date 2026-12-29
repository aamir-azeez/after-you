extends RefCounted
## The Sleeping Lighthouse's ending with the story on (services/ending_scene.gd): the level's own, then its closing talk on
## the gallery. Points are metres from the keep's foot (the dressing's "lighthouse_foot" anchor).
const Ending = preload("res://content/endings/sleeping_lighthouse.gd")
const BITS := "res://assets/models/story_bits.glb"
const DESK := "res://assets/models/keeper_desk.glb"
const BEAM := "res://assets/models/lighthouse_beam.glb"
const KEEP_BIT := {"cover": "2f3e66", "page": "f4ecd8", "photo": "e8ba4a", "line": "8b99c4"}

## A spot past the cove and the pose of a beam from the lamp to it.
const STEPS := [-33.69, 0.04, 6.96]
const BEAM_LONG := 2.44
const BEAM_ROT := [0.0, 191.67, -3.79]
const LAMP := [0.0, 2.7, 0.0]

## Every view of the four on the deck looks in this far round from the level's own (degrees), square to the line they stand in.
const FRONT := -70.7
## And this much back for what lies on the deck: in through the gap in the front rail, so the rail is not across it.
const ON_DECK := 39.0
## Spots on the deck: a line from its far corner to the ladder, a body's width apart, as near that view one as another: nobody
## is before another's face, and nobody so near that the words below cover them.
const WEST_NEAR := [-3.12, 2.0, -0.97]
const WEST_FAR := [-3.5, 2.0, -1.6]
const WEST_BEHIND := [[-2.4, 2.0, -1.6], [-3.12, 2.0, -1.66]]
const FIRST_SPOT := [-2.62, 2.0, -0.38]
const SECOND_SPOT := [-2.18, 2.0, 0.24]
## Turning points.
const KEEPER_LOOKS := [-2.88, 2.0, 0.59]
const OTTER_LOOKS := [-3.0, 2.0, 0.8]
## A path: the floor beside the boat, then the ending's own ladder.
const ASHORE := [1.4, 0.0, 2.88]
const LADDER := Ending.UP
const FIRST_WAY := [ASHORE, LADDER[0], LADDER[1], LADDER[2], LADDER[3], FIRST_SPOT]
const SECOND_WAY := [IN_BOW, ASHORE, LADDER[0], LADDER[1], LADDER[2], LADDER[3], SECOND_SPOT]
const BOAT_FAR := [9.0, -0.22, 2.0]
const BOAT_IN := [2.02, -0.22, 2.24]
const FAR_BOW := [8.65, -0.14, 2.0]
const FAR_STERN := [9.35, -0.14, 2.0]
const IN_BOW := [1.67, -0.14, 2.24]
const IN_STERN := [2.37, -0.14, 2.24]
const WATER = preload("res://content/endings/lighthouse_film_1.gd").WATER
const OVER_ROOF := [0.75, 5.1, 0.9]
const RAIL := [-2.41, 2.57, -1.95]
## Two poses of a prop, its top away from the view, and a print flat on the middle of its right half, where the stamp comes down.
const PAGE_DOWN := [-2.773, 2.01, -0.11]
const PAGE_TURN := [0, -15, 0]
const PRINT := [PAGE_DOWN[0] + 0.078, PAGE_DOWN[1] + 0.023, PAGE_DOWN[2]]
const PAGE_UP := [-2.86, 2.27, 0.05]
const PAGE_SIZE := 1.6
const PAD := [-3.1, 2.0, -0.06]
const LID := [-3.1, 2.03, -0.06]
## Low in front of the second pip, a step from the keeper: what that pip hands him starts here.
const HELD_OUT := [-3.04, 2.34, -0.55]
## Beside the first pip, on its camera side.
const LID_OUT := [-3.66, 2.5, -1.15]

const DATA := {
	"cast": {"holds": "", "fallback": "p0"},
	"origin": "lighthouse_foot",
	"props": {
		"beam_on": {"shape": "model", "model": BEAM, "part": "beam_core", "colors": {"beam_core": "fff1c4"}, "alpha": 0.0, "glow": 0.7, "glow_color": "fff0b8", "scale": BEAM_LONG, "rot": BEAM_ROT, "at": LAMP},
		"beam_on_soft": {"shape": "model", "model": BEAM, "part": "beam_soft", "colors": {"beam_soft": "ffd894"}, "alpha": 0.0, "glow": 0.6, "glow_color": "ffd894", "scale": BEAM_LONG, "rot": BEAM_ROT, "at": LAMP},
		"pool": {"shape": "ring", "size": [0.9], "at": STEPS, "alpha": 0.0, "glow": 1.4, "shown": false},
		"elder": {"shape": "placed", "talker": "elder"},
		"keeper": {"shape": "actor", "character": "keeper", "at": FAR_BOW, "shown": false},
		"otter": {"shape": "actor", "character": "otter", "at": FAR_STERN, "shown": false},
		"mark": {"shape": "kit", "spec": {"kind": "stamp_print", "stamp": "boat", "width": 24}, "on": "otter", "part": "Head", "at": [0.0, 0.7, 0.31], "rot": [72, 0, 0]},
		"boat": {"shape": "kit", "spec": {"kind": "boat"}, "at": BOAT_FAR, "shown": false},
		"gull": {"shape": "kit", "spec": {"kind": "gull", "size": 1.6, "does": "sulk"}, "at": WATER, "rot": [0, -30, 0]},
		"book": {"shape": "item", "style": "pipsport", "at": HELD_OUT, "shown": false},
		"page": {"shape": "model", "model": DESK, "part": "pipsport_open", "colors": KEEP_BIT, "at": PAGE_DOWN, "rot": PAGE_TURN, "shown": false, "shadow": false},
		"print": {"shape": "kit", "spec": {"kind": "stamp_print", "stamp": "sleeping-lighthouse", "width": 13}, "at": PRINT, "ride": "page", "shown": false},
		"pad": {"shape": "model", "model": DESK, "part": "inkpad", "colors": {"tin": "8d9aa0", "ink": "6a4bb5"}, "at": PAD, "shown": false},
		"lid": {"shape": "model", "model": BITS, "part": "ink_lid", "colors": {"tin": "8d9aa0", "ink": "6a4bb5"}, "at": LID, "shown": false},
	},
	# In the boat, up the ladder, with the book in hand, on a seat and on a perch.
	"touches": [["boat", "keeper"], ["boat", "otter"], ["keeper", "book"], ["keeper", "page"], ["keeper", "~/wood"], ["otter", "~/wood"], ["keeper", "~/wood_light"], ["otter", "~/wood_light"], ["elder", "story_bit"], ["gull", "lighthouse"]],
	"steps": [
		{"do": "scene", "of": "sleeping_lighthouse", "from": {"do": "camera", "frame": ["carrier", "other"], "margin": 2.2, "time": 1.0}},
		{"do": "camera", "frame": [STEPS, LAMP], "margin": 2.0, "time": 2.2},
		{"do": "prop", "id": "beam", "alpha": 0.0, "time": 1.2},
		{"do": "prop", "id": "beam_soft", "alpha": 0.0, "time": 1.2},
		{"do": "prop", "id": "beam_flare", "alpha": 0.0, "time": 1.2},
		{"do": "prop", "id": "landing", "show": false, "alpha": 0.0, "time": 1.2},
		{"do": "prop", "id": "halo", "alpha": 0.2, "time": 1.2},
		{"do": "prop", "id": "beam_on", "alpha": 0.4, "time": 1.2},
		{"do": "prop", "id": "beam_on_soft", "alpha": 0.15, "time": 1.2},
		{"do": "wait", "time": 1.6},
		{"do": "prop", "id": "pool", "show": true, "alpha": 0.8, "time": 0.6},
		{"do": "wait", "time": 1.0},
		# The beam and its ring go before the close view, so nothing lies across it.
		{"do": "prop", "id": "beam_on", "alpha": 0.0, "time": 0.8},
		{"do": "prop", "id": "beam_on_soft", "alpha": 0.0, "time": 0.8},
		# A ring at no alpha is still drawn, so it is put away.
		{"do": "prop", "id": "pool", "show": false, "alpha": 0.0, "time": 0.8},
		{"do": "camera", "at": [-33.59, 0.6, 7.04], "size": 3.6, "time": 1.8},
		{"do": "prop", "id": "elder", "act": "surprised", "for": 2.0},
		{"do": "wait", "time": 3.2},
		# From the front, for a talk looks from where the view before it does: so nobody there hides behind another.
		{"do": "camera", "frame": ["carrier", "other", FIRST_SPOT, SECOND_SPOT], "margin": 0.8, "orbit": FRONT, "tilt": 22.0, "time": 1.4},
		# The other steps out of the way first, and the carrier goes round behind it.
		{"do": "walk", "who": "other", "to": WEST_NEAR, "speed": 1.2},
		{"do": "walk", "who": "carrier", "to": WEST_FAR, "via": WEST_BEHIND, "speed": 1.2},
		{"do": "face", "who": "carrier", "toward": STEPS},
		{"do": "face", "who": "other", "toward": STEPS},
		{"do": "wait", "time": 0.8},
		{"do": "talk", "id": "done"},
		{"do": "camera", "at": [0.6, 0.6, 2.2], "size": 5.4, "orbit": -FRONT, "time": 0.9},
		{"do": "prop", "id": "boat", "show": true},
		{"do": "prop", "id": "keeper", "show": true},
		{"do": "prop", "id": "otter", "show": true},
		{"do": "prop", "id": "boat", "to": BOAT_IN, "time": 2.0, "ease": "out"},
		{"do": "prop", "id": "keeper", "to": IN_BOW, "time": 2.0, "ease": "out"},
		{"do": "prop", "id": "otter", "to": IN_STERN, "time": 2.0, "ease": "out"},
		{"do": "sound", "cue": "slosh"},
		{"do": "wait", "time": 0.7},
		{"do": "sound", "cue": "slosh"},
		{"do": "wait", "time": 0.7},
		{"do": "sound", "cue": "slosh"},
		{"do": "wait", "time": 0.6},
		{"do": "sound", "cue": "rope_creak"},
		{"do": "wait", "time": 0.1},
		{"do": "actor", "id": "keeper", "path": FIRST_WAY, "speed": 2.1, "together": true},
		{"do": "wait", "time": 0.7},
		{"do": "camera", "at": [-1.2, 1.5, 1.4], "size": 4.6, "time": 2.4},
		{"do": "actor", "id": "otter", "path": SECOND_WAY, "speed": 2.1, "together": true},
		{"do": "prop", "id": "gull", "act": "fly", "to": OVER_ROOF, "time": 1.3, "ease": "inout"},
		{"do": "sound", "cue": "rope_creak"},
		{"do": "wait", "time": 1.3},
		{"do": "prop", "id": "gull", "to": RAIL, "time": 1.3, "ease": "inout"},
		{"do": "wait", "time": 0.3},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 1.0},
		{"do": "prop", "id": "gull", "act": ""},
		# Long enough for the walks to be over: a turn told while one still walks is lost under the walk's own.
		{"do": "wait", "time": 2.4},
		# From the front, so all four faces show.
		{"do": "camera", "frame": ["carrier", "other", FIRST_SPOT, SECOND_SPOT], "margin": 0.8, "orbit": FRONT, "tilt": 22.0, "time": 1.4},
		{"do": "face", "who": "carrier", "toward": FIRST_SPOT},
		{"do": "face", "who": "other", "toward": FIRST_SPOT},
		{"do": "actor", "id": "keeper", "toward": KEEPER_LOOKS, "together": true},
		{"do": "actor", "id": "otter", "toward": OTTER_LOOKS, "together": true},
		{"do": "wait", "time": 1.6},
		{"do": "prop", "id": "book", "show": true},
		{"do": "wait", "time": 0.4},
		{"do": "talk_on"},
		{"do": "camera", "at": [-2.9, 2.75, -0.3], "size": 2.6, "orbit": ON_DECK, "tilt": 16.0, "time": 1.0},
		{"do": "prop", "id": "pad", "show": true},
		{"do": "prop", "id": "book", "to": [PAGE_DOWN[0], 2.06, PAGE_DOWN[2]], "time": 0.7, "arc": 0.1},
		{"do": "wait", "time": 0.8},
		{"do": "prop", "id": "book", "show": false},
		{"do": "prop", "id": "page", "show": true},
		{"do": "prop", "id": "keeper", "act": "stamp_picture", "for": 4.0},
		{"do": "wait", "time": 2.12},
		{"do": "prop", "id": "print", "show": true},
		{"do": "sound", "cue": "keeper_thump"},
		{"do": "shake", "amount": 0.4, "for": 0.35},
		{"do": "wait", "time": 1.0},
		{"do": "prop", "id": "page", "to": PAGE_UP, "tilt": [62, 0], "scale": PAGE_SIZE, "time": 0.9, "arc": 0.2},
		{"do": "sound", "cue": "ending_clear"},
		{"do": "wait", "time": 4.4},
		{"do": "prop", "id": "page", "to": PAGE_DOWN, "tilt": [0, 0], "scale": 1.0, "time": 0.7, "arc": 0.2},
		{"do": "wait", "time": 0.7},
		{"do": "prop", "id": "page", "show": false},
		{"do": "prop", "id": "print", "show": false},
		{"do": "camera", "at": [-2.18, 2.55, 0.24], "size": 1.5, "time": 0.8},
		{"do": "wait", "time": 1.6},
		{"do": "camera", "frame": ["carrier", "other", FIRST_SPOT, SECOND_SPOT], "margin": 0.8, "orbit": -ON_DECK, "tilt": 22.0, "time": 1.0},
		{"do": "wait", "time": 1.0},
		{"do": "talk_on"},
		{"do": "prop", "id": "lid", "show": true},
		{"do": "prop", "id": "lid", "to": LID_OUT, "time": 1.2, "arc": 0.3},
		{"do": "wait", "time": 1.8},
		{"do": "talk_on", "asked": true},
		{"do": "wait", "time": 1.6},
	],
}
