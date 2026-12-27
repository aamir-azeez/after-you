extends RefCounted
## Lost Luggage's last scene. Everything is measured from the middle of the last dock ("ring-post").
## The far plane flies off and comes in for real at the end of the line, and its whole nose lifts open. The luggage train
## comes round for the pips, the yellow suitcase hops on by itself, and they drive in at the nose. Inside, the case bursts
## and rubber rings fill the hold. The nose bumps on them twice; the third time it shuts, and the two pips pop out onto the
## plane's back, each sitting in a ring. Off it goes with the sock caught in the door, and one ring comes down round the goose.
const MODEL := "res://assets/models/space/04/set.glb"
const COLORS := {"yellow": "dfa83c", "orange": "ee8a45", "van": "7fa3b8", "mat": "8b8299", "steel": "cfd3dc", "case": "a87a55", "case_dark": "70503f", "sock": "f7ead2",
	"plane": "d9cfc0", "plane_wing": "b9afb8", "red": "d8674f", "navy": "4b5a86", "cream": "fdeed2", "teal": "63b0a8", "iron": "6c6a7d", "dark": "4a4060", "lamp": "ffe3a0", "eye": "3b3330", "rope": "c9a578", "gold": "e0aa45"}
const YELLOW_CASE := {"case": "f2b93b", "case_dark": "b9762f", "sock": "f7ead2", "red": "d8674f", "navy": "4b5a86", "cream": "fdeed2", "steel": "cfd3dc", "dark": "4a4060"}
const TEAL_RING := {"red": "63b0a8", "cream": "fdeed2"}
const GOLD_RING := {"red": "e0aa45", "cream": "fdeed2"}
## The line's height off the dock's middle, and how far the train still has to go from its stop to be inside.
const Z := 2.6
const DRIVE := 15.1
const IN := 2.6
## The plane, as big as the train needs: where it stands and where its nose hinges.
const BIG := 2.8
const PLANE := [10.7, -4.55, Z]
const HINGE := [8.236, 0.126, Z]
const MOUTH := [7.6, -1.7, Z]
## Where each pip sits on its back, and the same two places as it climbs away, leaning back with it.
const SEAT_A := [10.5, 0.49, Z]
const SEAT_B := [12.1, 0.49, Z]
const AWAY := [-17.0, 11.0, Z]
const AWAY_A := [-16.322, 15.999, Z]
const AWAY_B := [-14.746, 15.721, Z]
const CLIMB := 3.4
const GOOSE := [-1.2, -2.55, 4.4]

const DATA := {
	"cast": {"holds": "sack", "fallback": "p0"},
	"origin": "ring-post",
	"hides": ["flat", "van", "coach", "cab", "boiler", "landmark"],
	"props": {
		"box": {"shape": "model", "model": MODEL, "part": "cart_box", "colors": COLORS, "at": [-21.95, -0.85, Z]},
		"cage": {"shape": "model", "model": MODEL, "part": "cart_cage", "colors": COLORS, "at": [-23.95, -1.75, Z], "ride": "box"},
		"flat": {"shape": "model", "model": MODEL, "part": "cart_flat", "colors": COLORS, "at": [-25.95, -2.65, Z], "ride": "box"},
		"cab": {"shape": "model", "model": MODEL, "part": "tug_cab", "colors": COLORS, "at": [-20.45, -0.85, Z], "ride": "box"},
		"bonnet": {"shape": "model", "model": MODEL, "part": "tug_nose", "colors": COLORS, "at": [-19.1, -1.55, Z], "ride": "box"},
		"case": {"shape": "model", "model": MODEL, "part": "case", "colors": YELLOW_CASE, "at": [1.2, 0.19, 0.53]},
		"case_sock": {"shape": "model", "model": MODEL, "part": "sock", "colors": YELLOW_CASE, "scale": 1.7, "at": [1.47, 0.57, 0.58], "ride": "case"},
		"plane": {"shape": "model", "model": MODEL, "part": "plane", "colors": COLORS, "scale": BIG, "at": [44.0, 13.0, Z]},
		"nose": {"shape": "model", "model": MODEL, "part": "plane_nose", "colors": COLORS, "scale": BIG, "at": [41.886, 17.476, Z], "ride": "plane"},
		"sock": {"shape": "model", "model": MODEL, "part": "sock", "colors": YELLOW_CASE, "scale": 5.0, "at": [41.3, 14.6, Z + 1.75], "ride": "plane"},
		"ring_a": {"shape": "model", "model": MODEL, "part": "ring", "colors": COLORS, "scale": 2.3, "at": [11.4, -2.6, Z], "rot": [62, 25, 0]},
		"ring_b": {"shape": "model", "model": MODEL, "part": "ring", "colors": TEAL_RING, "scale": 2.4, "at": [11.7, -2.0, Z], "rot": [80, -30, 0]},
		"ring_c": {"shape": "model", "model": MODEL, "part": "ring", "colors": GOLD_RING, "scale": 2.1, "at": [12.0, -2.4, Z], "rot": [40, 60, 0]},
		"ring_goose": {"shape": "model", "model": MODEL, "part": "ring", "colors": TEAL_RING, "scale": 1.15, "at": [11.1, -1.8, Z]},
		"seat_a": {"shape": "model", "model": MODEL, "part": "ring", "colors": COLORS, "scale": 1.7, "at": [10.3, -1.8, Z]},
		"seat_b": {"shape": "model", "model": MODEL, "part": "ring", "colors": TEAL_RING, "scale": 1.7, "at": [11.1, -2.2, Z]},
		"steam": {"shape": "cloud", "size": [0.7], "count": 12, "spread": [2.6, 0.4, 1.2], "color": "eef4f2", "alpha": 0.0, "at": [10.7, -4.2, Z]},
	},
	"steps": [
		# The scale is happy. The case is not: something wants out.
		{"do": "prop", "id": "sock", "scale": 0.05, "time": 0.0},
		{"do": "prop", "id": "ring_a", "scale": 0.4, "time": 0.0}, {"do": "prop", "id": "ring_b", "scale": 0.4, "time": 0.0}, {"do": "prop", "id": "ring_c", "scale": 0.4, "time": 0.0},
		{"do": "camera", "at": [0.9, 0.7, 0.0], "size": 5.0, "time": 1.0},
		{"do": "face", "who": "carrier", "toward": [1.2, 0.0, 0.5]},
		{"do": "face", "who": "other", "toward": [1.2, 0.0, 0.5]},
		{"do": "wait", "time": 0.7},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "prop", "id": "case", "shiver": {"amp": 0.04, "rate": 14.0, "for": 1.0}, "sway": {"amp": 7.0, "rate": 6.0, "for": 1.0}},
		{"do": "wait", "time": 0.5},
		{"do": "pose", "who": "carrier", "bump": true},
		{"do": "pose", "who": "other", "bump": true},
		{"do": "wait", "time": 0.6},
		# The plane comes in at the end of the line.
		{"do": "camera", "at": [8.5, 0.6, Z], "size": 11.0, "time": 1.5},
		{"do": "prop", "id": "plane", "to": PLANE, "time": 2.3, "ease": "out"},
		{"do": "face", "who": "carrier", "toward": PLANE},
		{"do": "face", "who": "other", "toward": PLANE},
		{"do": "wait", "time": 1.9},
		{"do": "sound", "cue": "bowl_plop"},
		{"do": "shake", "amount": 1.4, "for": 0.6},
		{"do": "prop", "id": "plane", "squash": 0.92, "time": 0.16, "ease": "out"},
		{"do": "prop", "id": "steam", "alpha": 0.7, "scale": 1.0, "time": 0.2},
		{"do": "wait", "time": 0.16},
		{"do": "prop", "id": "plane", "squash": 1.0, "time": 0.5, "ease": "back"},
		{"do": "prop", "id": "steam", "alpha": 0.0, "scale": 1.8, "time": 1.4},
		{"do": "wait", "time": 0.55},
		# Its whole nose lifts open like a mouth.
		{"do": "sound", "cue": "ending_hatch"},
		{"do": "prop", "id": "nose", "tilt": [0.0, -96.0], "time": 1.0, "ease": "back"},
		{"do": "wait", "time": 0.6},
		{"do": "pose", "who": "carrier", "cheer": true},
		{"do": "pose", "who": "other", "cheer": true},
		{"do": "wait", "time": 0.5},
		# Parp. The train is back for them, and they hop down onto the tall box.
		{"do": "sound", "cue": "ending_burp"},
		{"do": "camera", "at": [-0.6, -0.2, 1.6], "size": 7.4, "time": 1.4},
		{"do": "prop", "id": "box", "to": [-1.95, -0.85, Z], "time": 2.0, "ease": "out"},
		{"do": "walk", "who": "carrier", "to": [-1.55, 0.0, 1.45], "together": true},
		{"do": "walk", "who": "other", "to": [-2.4, 0.0, 1.45]},
		{"do": "wait", "time": 0.25},
		{"do": "sound", "cue": "ending_puff"},
		{"do": "move", "who": "carrier", "to": [-1.5, -0.85, Z], "time": 0.6, "arc": 0.75, "carried": true},
		{"do": "wait", "time": 0.2},
		{"do": "move", "who": "other", "to": [-2.4, -0.85, Z], "time": 0.6, "arc": 0.75, "carried": true},
		{"do": "wait", "time": 0.5},
		# The case will not be left behind.
		{"do": "face", "who": "carrier", "toward": [1.2, 0.0, 0.5]},
		{"do": "face", "who": "other", "toward": [1.2, 0.0, 0.5]},
		{"do": "sound", "cue": "bowl_plop"},
		{"do": "prop", "id": "case", "to": [1.1, 0.0, 1.3], "time": 0.42, "arc": 0.5},
		{"do": "wait", "time": 0.5},
		{"do": "sound", "cue": "bowl_plop"},
		{"do": "prop", "id": "case", "to": [0.9, -1.55, Z], "time": 0.55, "arc": 0.7},
		{"do": "wait", "time": 0.62},
		{"do": "prop", "id": "case", "squash": 0.8, "time": 0.1},
		{"do": "wait", "time": 0.1},
		{"do": "prop", "id": "case", "squash": 1.0, "time": 0.3, "ease": "back"},
		{"do": "wait", "time": 0.35},
		# In at the nose.
		{"do": "sound", "cue": "ending_burp"},
		{"do": "pose", "who": "carrier", "rest": "sit", "face": "happy", "for": 3.0},
		{"do": "pose", "who": "other", "rest": "sit", "face": "happy", "for": 3.0},
		{"do": "face", "who": "carrier", "toward": PLANE},
		{"do": "face", "who": "other", "toward": PLANE},
		{"do": "camera", "at": [8.3, -0.5, Z], "size": 9.2, "time": IN},
		{"do": "prop", "id": "box", "to": [-1.95 + DRIVE, -0.85, Z], "time": IN, "ease": "in"},
		{"do": "prop", "id": "case", "to": [0.9 + DRIVE, -1.55, Z], "time": IN, "ease": "in"},
		{"do": "move", "who": "carrier", "to": [-1.5 + DRIVE, -0.85, Z], "time": IN, "ease": "in", "carried": true},
		{"do": "move", "who": "other", "to": [-2.4 + DRIVE, -0.85, Z], "time": IN, "ease": "in", "carried": true},
		{"do": "wait", "time": IN},
		{"do": "pose", "who": "carrier", "hidden": true},
		{"do": "pose", "who": "other", "hidden": true},
		{"do": "prop", "id": "box", "alpha": 0.0, "time": 0.0}, {"do": "prop", "id": "cage", "alpha": 0.0, "time": 0.0}, {"do": "prop", "id": "flat", "alpha": 0.0, "time": 0.0},
		{"do": "prop", "id": "cab", "alpha": 0.0, "time": 0.0}, {"do": "prop", "id": "bonnet", "alpha": 0.0, "time": 0.0}, {"do": "prop", "id": "case", "alpha": 0.0, "time": 0.0}, {"do": "prop", "id": "case_sock", "alpha": 0.0, "time": 0.0},
		# The case bursts. Ring after ring swells up until they stick out of the nose.
		{"do": "sound", "cue": "ending_latch"},
		{"do": "camera", "at": [8.5, -0.6, Z], "size": 8.2, "time": 0.8},
		{"do": "prop", "id": "plane", "shiver": {"amp": 0.05, "rate": 13.0, "for": 1.0}},
		{"do": "wait", "time": 0.7},
		{"do": "sound", "cue": "ending_burp"},
		{"do": "prop", "id": "ring_a", "to": [7.5, -2.65, 3.1], "scale": 2.3, "time": 0.4, "ease": "back"},
		{"do": "wait", "time": 0.4},
		{"do": "sound", "cue": "ending_burp"},
		{"do": "prop", "id": "ring_b", "to": [7.4, -1.3, 2.0], "scale": 2.4, "time": 0.4, "ease": "back"},
		{"do": "wait", "time": 0.32},
		{"do": "sound", "cue": "ending_burp"},
		{"do": "prop", "id": "ring_c", "to": [7.1, -1.1, 3.3], "scale": 2.1, "time": 0.4, "ease": "back"},
		{"do": "wait", "time": 0.55},
		# The nose comes down on them. Once.
		{"do": "prop", "id": "nose", "tilt": [0.0, -62.0], "time": 0.45, "ease": "in"},
		{"do": "wait", "time": 0.45},
		{"do": "sound", "cue": "bowl_plop"},
		{"do": "shake", "amount": 0.6, "for": 0.3},
		{"do": "prop", "id": "ring_c", "squash": 0.75, "time": 0.12}, {"do": "prop", "id": "ring_b", "squash": 0.8, "time": 0.12},
		{"do": "prop", "id": "nose", "tilt": [0.0, -98.0], "time": 0.5, "ease": "back"},
		{"do": "wait", "time": 0.12},
		{"do": "prop", "id": "ring_c", "squash": 1.0, "time": 0.4, "ease": "back"}, {"do": "prop", "id": "ring_b", "squash": 1.0, "time": 0.4, "ease": "back"},
		{"do": "wait", "time": 0.6},
		# Twice, and one ring shoots off into the sky.
		{"do": "prop", "id": "nose", "tilt": [0.0, -50.0], "time": 0.4, "ease": "in"},
		{"do": "wait", "time": 0.4},
		{"do": "sound", "cue": "bowl_plop"},
		{"do": "shake", "amount": 0.9, "for": 0.3},
		{"do": "sound", "cue": "ending_puff"},
		{"do": "prop", "id": "ring_c", "squash": 0.65, "time": 0.12}, {"do": "prop", "id": "ring_b", "squash": 0.7, "time": 0.12},
		{"do": "prop", "id": "ring_goose", "to": [GOOSE[0], 11.0, GOOSE[2]], "time": 1.3, "ease": "out"},
		{"do": "prop", "id": "nose", "tilt": [0.0, -92.0], "time": 0.5, "ease": "back"},
		{"do": "wait", "time": 0.12},
		{"do": "prop", "id": "ring_c", "squash": 1.0, "time": 0.4, "ease": "back"}, {"do": "prop", "id": "ring_b", "squash": 1.0, "time": 0.4, "ease": "back"},
		{"do": "wait", "time": 0.85},
		# Third time it shuts, and out pop the pips.
		{"do": "camera", "at": [9.5, 0.2, Z], "size": 8.8, "time": 0.9},
		{"do": "move", "who": "carrier", "to": MOUTH, "time": 0.0, "carried": true},
		{"do": "move", "who": "other", "to": MOUTH, "time": 0.0, "carried": true},
		{"do": "prop", "id": "seat_a", "to": MOUTH, "time": 0.0}, {"do": "prop", "id": "seat_b", "to": MOUTH, "time": 0.0},
		{"do": "sound", "cue": "ending_burp"},
		{"do": "pose", "who": "carrier", "hidden": false, "rest": "sit", "face": "happy", "for": 12.0},
		{"do": "prop", "id": "seat_a", "to": SEAT_A, "time": 0.95, "arc": 2.4}, {"do": "move", "who": "carrier", "to": SEAT_A, "time": 0.95, "arc": 2.4, "carried": true},
		{"do": "wait", "time": 0.2},
		{"do": "pose", "who": "other", "hidden": false, "rest": "sit", "face": "happy", "for": 12.0},
		{"do": "prop", "id": "seat_b", "to": SEAT_B, "time": 0.95, "arc": 2.8}, {"do": "move", "who": "other", "to": SEAT_B, "time": 0.95, "arc": 2.8, "carried": true},
		{"do": "prop", "id": "ring_a", "to": [10.3, -2.6, Z], "scale": 0.8, "time": 0.4, "ease": "in"}, {"do": "prop", "id": "ring_b", "to": [10.5, -2.0, Z], "scale": 0.8, "time": 0.4, "ease": "in"}, {"do": "prop", "id": "ring_c", "to": [10.7, -2.3, Z], "scale": 0.8, "time": 0.4, "ease": "in"},
		{"do": "prop", "id": "nose", "tilt": [0.0, 0.0], "time": 0.55, "ease": "in"},
		{"do": "wait", "time": 0.55},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "shake", "amount": 1.0, "for": 0.4},
		{"do": "prop", "id": "sock", "scale": 5.0, "time": 0.35, "ease": "back"},
		{"do": "prop", "id": "ring_a", "alpha": 0.0, "time": 0.0}, {"do": "prop", "id": "ring_b", "alpha": 0.0, "time": 0.0}, {"do": "prop", "id": "ring_c", "alpha": 0.0, "time": 0.0},
		{"do": "wait", "time": 0.25},
		{"do": "sound", "cue": "bowl_plop"},
		{"do": "prop", "id": "sock", "sway": {"amp": 14.0, "rate": 2.4, "for": 8.0, "peak": 0.3}},
		{"do": "wait", "time": 0.75},
		# Down on its wheels, and away over the docks.
		{"do": "sound", "cue": "ending_liftoff"},
		{"do": "shake", "amount": 1.6, "for": 1.2},
		{"do": "prop", "id": "steam", "alpha": 0.8, "scale": 1.0, "time": 0.5},
		{"do": "prop", "id": "plane", "shiver": {"amp": 0.03, "rate": 14.0, "for": 0.8}},
		{"do": "wait", "time": 0.7},
		{"do": "prop", "id": "plane", "to": AWAY, "tilt": [0.0, -10.0], "time": CLIMB, "ease": "in"},
		{"do": "prop", "id": "seat_a", "to": AWAY_A, "tilt": [0.0, -10.0], "time": CLIMB, "ease": "in"}, {"do": "prop", "id": "seat_b", "to": AWAY_B, "tilt": [0.0, -10.0], "time": CLIMB, "ease": "in"},
		{"do": "move", "who": "carrier", "to": AWAY_A, "time": CLIMB, "ease": "in", "carried": true}, {"do": "move", "who": "other", "to": AWAY_B, "time": CLIMB, "ease": "in", "carried": true},
		{"do": "camera", "at": [1.5, 2.6, Z], "size": 12.5, "time": 2.8},
		{"do": "prop", "id": "steam", "alpha": 0.0, "scale": 2.0, "time": 1.8},
		{"do": "wait", "time": CLIMB},
		# One ring had further to go.
		{"do": "camera", "at": [-1.0, -2.0, 4.2], "size": 4.6, "time": 1.3},
		{"do": "wait", "time": 1.0},
		{"do": "prop", "id": "ring_goose", "to": GOOSE, "time": 0.9, "ease": "bounce"},
		{"do": "wait", "time": 0.34},
		{"do": "sound", "cue": "ending_burp"},
		{"do": "prop", "id": "ring_goose", "sway": {"amp": 9.0, "rate": 2.6, "for": 1.6, "peak": 0.2}},
		{"do": "wait", "time": 2.2},
		# The results card stands over the last dock, not the empty sky below it.
		{"do": "camera", "at": [2.0, 0.0, 0.0], "size": 7.0, "time": 1.4},
		{"do": "wait", "time": 1.4},
	],
}
