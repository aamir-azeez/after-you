extends RefCounted
## Every goal style as one row of data. A level (dressing "goal") or one stage of
## it (a descriptor's "piece_styles" {goal id: style}) names one, and that one
## name picks its look, its moving parts, its pose while it waits for the second
## pip, what it does and says for one pip, and what it does and says for both.
## The drawing (presentation/kit/pieces/goal.gd) and the sound map
## (services/chapter_sound_map.gd) both read here. Space sets keep their own rows
## (content/space/sets.gd). Pure data.
##
##   name:    the piece's root node name
##   disc:    the top of the disc under the plate (m)
##   sign:    where the need sign hangs (goal space); post: it needs its own post
##   stands:  what stands up from the floor (x, z rects, goal space)
##   board:   its pads' boards in this colour (none: timber)
##   bare:    no slab of its own under the pads
##   marked:  its cradle carries the owner's mark
##   cue:     the SoundCues noise as the goal lights, which the stage's flourish
##            follows (none: the shared sparkle)
##   one:     with a cue, the cue as one pip steps on its half
##   model:   a noise's thing (assets/models/), painted by "colors" {slot: Color}: every part stands still but those in "parts"
##   parts:   what moves: {part, or "plate" for the two pads: {"big": a move as both pips land on it, "one": as one pip steps on
##            its half, "ready": [pose, amount, axis] while one waits, "axis": what "roll" turns about, "on": the part that
##            carries it, "hidden": true while it does nothing}}
##            moves (goal.gd _moved): [squash or bounce, amount, seconds], [tip, radians, seconds, axis], or
##            ["keys", [[second, {"at" m, "turn" degrees, "roll" degrees, "scale"}], ...]], from rest and back to it; ready: lean, quiver
##   pips:    what each pip does to it as the goal lights: {slot: {"do": an action of assets/characters/pip.json, which also says
##            when it lands ("hit"), "at": where it does it (goal space; none: on its half), "faces": true to turn to the thing}}
##            Drawn only: nobody's real place moves.
## A level turns a thing round its plate, to stand "right" or "left" of it, with its descriptor's "goal_sides" {goal id: side}.

const PLANTER_DRUM := 0.04
const UP := Vector3.UP
const ACROSS := Vector3.RIGHT
const ALONG := Vector3.BACK
## How the barrow's model stands (tools: models/goal_barrow.py), which way it rolls from there, its wheel's axle and that wheel's radius (m).
const BARROW_STANDS := Transform3D(Basis(Vector3.UP, -PI * 25.0 / 180.0), Vector3(0.15, 0, -1.34))
const ROLLS := Vector3(0.4226, 0, -0.9063)
const AXLE := Vector3(-0.9063, 0, -0.4226)
const WHEEL := 0.195

const RED := Color("c9483c")
const BRASS := Color("e0ac49")
const TIMBER := Color("9b7653")
const TIMBER_DARK := Color("8b6a4c")
const DARK := Color("3f464c")
const CREAM := Color("ece6d2")

const ROWS := {
	"bell": {"name": "CourtBell", "disc": 0.065, "sign": Vector3(0, 2.05, -0.12), "post": false,
		"stands": [Rect2(-0.58, -0.29, 0.26, 0.26), Rect2(0.32, -0.29, 0.26, 0.26)]},
	"harbour_lantern": {"name": "HarbourLanternGoal", "disc": 0.05, "sign": Vector3(0, 2.6, -0.85), "post": false, "marked": true,
		"stands": [Rect2(-0.18, -1.03, 0.36, 0.36)]},
	"crest": {"name": "GardenLightCrest", "disc": 0.044, "sign": Vector3(0, 1.45, -0.45), "post": true},
	"window": {"name": "ArrivalWindowGoal", "disc": 0.0475, "sign": Vector3(0, 1.85, -0.44), "post": false, "marked": true,
		"stands": [Rect2(-0.46, -0.52, 0.92, 0.12)]},
	"walled_window": {"name": "ArrivalWindowGoal", "disc": 0.0475, "sign": Vector3(0, 1.85, -0.44), "post": false, "marked": true,
		"stands": [Rect2(-0.93, -0.55, 1.86, 0.15)]},
	"planter": {"name": "GardenPlanter", "disc": PLANTER_DRUM + 0.0325, "sign": Vector3(0, 1.45, -0.45), "post": true},
	"bike_horn": {"name": "BikeHornGoal", "disc": 0.05, "sign": Vector3(0, 1.9, -0.92), "post": false, "stands": [Rect2(-0.79, -1.22, 1.38, 0.6)],
		"cue": "noise_bike_horn", "one": "noise_bike_horn_one", "model": "res://assets/models/goal_horn.glb",
		"colors": {"wood": TIMBER_DARK, "brass": BRASS, "rubber": RED, "dark": Color("3a3336")},
		"pips": {"p0": {"do": "jump_on", "at": Vector3(-0.67, 0.35, -0.9)}, "p1": {"do": "jump_on", "at": Vector3(-0.13, 0.35, -0.9)}},
		# Flat while they sit on it, then it fills again with a wheeze.
		"parts": {"bulb": {"one": ["squash", 0.15, 0.4], "ready": ["lean", 0.05, ALONG],
			"big": ["keys", [[0.0, {}], [0.09, {"scale": Vector3(1.2, 0.46, 1.16)}], [0.24, {"scale": Vector3(1.14, 0.56, 1.1)}], [1.3, {"scale": Vector3(1.16, 0.52, 1.12)}], [1.75, {"scale": Vector3(0.95, 1.08, 0.95)}], [1.95, {}]]]}}},
	"trampoline": {"name": "TrampolineGoal", "disc": 0.015, "bare": true, "board": Color("2f3438"), "sign": Vector3(0, 1.45, -0.55), "post": true,
		"cue": "noise_trampoline", "one": "noise_trampoline_one", "model": "res://assets/models/goal_trampoline.glb",
		"colors": {"pad": Color("4f86a8"), "pad_dark": Color("33607f")},
		"pips": {"p0": {"do": "bounce_high"}, "p1": {"do": "bounce_low"}},
		"parts": {"plate": {"big": ["bounce", 0.02, 1.15], "one": ["bounce", 0.012, 0.4], "ready": ["quiver", 0.004]}}},
	"boat_hooter": {"name": "BoatHooterGoal", "disc": 0.05, "sign": Vector3(0, 2.25, -0.8), "post": false, "stands": [Rect2(-0.72, -1.0, 1.44, 0.49)],
		"cue": "noise_boat_hooter", "one": "noise_boat_hooter_one", "model": "res://assets/models/goal_hooter.glb",
		"colors": {"white": CREAM, "stripe": RED, "dark": DARK, "brass": BRASS, "plate": Color("e2b040")},
		"pips": {"p0": {"do": "lean_back", "at": Vector3(-0.3, 0, -0.24)}, "p1": {"do": "lean_back", "at": Vector3(0.3, 0, -0.24)}},
		# Two coughs, then the long note.
		"parts": {"trumpet": {"one": ["squash", 0.08, 0.3],
				"big": ["keys", [[0.0, {}], [0.05, {"scale": Vector3.ONE * 1.1}], [0.11, {}], [0.18, {"scale": Vector3.ONE * 1.08}], [0.36, {"scale": Vector3.ONE * 0.94}], [0.55, {"scale": Vector3.ONE * 1.28}],
					[0.75, {"scale": Vector3.ONE * 1.2}], [0.95, {"scale": Vector3.ONE * 1.28}], [1.15, {"scale": Vector3.ONE * 1.2}], [1.35, {"scale": Vector3.ONE * 1.27}], [1.6, {"scale": Vector3.ONE * 1.16}], [2.1, {}]]]},
			"plate": {"one": ["tip", -0.1, 0.35, ACROSS], "ready": ["lean", -0.05, ACROSS],
				"big": ["keys", [[0.0, {}], [0.14, {"turn": Vector3(-13, 0, 0)}], [1.55, {"turn": Vector3(-12, 0, 0)}], [1.75, {"turn": Vector3(3, 0, 0)}], [1.9, {}]]]}}},
	"wheelbarrow": {"name": "WheelbarrowGoal", "disc": 0.05, "sign": Vector3(0, 1.6, -1.3), "post": false, "stands": [Rect2(-0.44, -1.94, 1.04, 1.38)],
		"cue": "noise_wheelbarrow", "one": "noise_wheelbarrow_one", "model": "res://assets/models/goal_barrow.glb",
		"colors": {"tray": Color("4d8579"), "wood": TIMBER, "iron": Color("4f5458"), "tyre": Color("3a3e42"), "turnip": Color("eee6cf"), "crown": Color("a45f8e"), "leaf": Color("6f9a55")},
		"pips": {"p0": {"do": "shove", "at": Vector3(-0.57, 0, -0.48), "faces": true}, "p1": {"do": "shove", "at": Vector3(-0.03, 0, -0.24), "faces": true}},
		# Three shoves, a squeak of noise_wheelbarrow to each: the wheel turns as far as the barrow rolls.
		"parts": {"barrow": {"one": ["tip", 0.03, 0.35, ALONG], "ready": ["lean", 0.02, ALONG],
				"big": ["keys", [[0.0, {}], [0.1, {}], [0.4, {"at": ROLLS * 0.14}], [0.62, {"at": ROLLS * 0.03}], [0.95, {"at": ROLLS * 0.16}], [1.17, {"at": ROLLS * 0.04}], [1.5, {"at": ROLLS * 0.16}], [2.0, {}]]]},
			"rim": {"on": "barrow", "axis": AXLE, "one": ["tip", 0.3, 0.35, AXLE],
				"big": ["keys", [[0.0, {}], [0.1, {}], [0.4, {"roll": 41.0}], [0.62, {"roll": 9.0}], [0.95, {"roll": 47.0}], [1.17, {"roll": 12.0}], [1.5, {"roll": 47.0}], [2.0, {}]]]},
			"heap": {"on": "barrow",
				"big": ["keys", [[0.1, {}], [0.3, {"at": UP * 0.16, "turn": Vector3(5, 0, -6)}], [0.46, {}], [0.66, {}], [0.86, {"at": UP * 0.12, "turn": Vector3(-4, 0, 6)}], [1.01, {}], [1.21, {}], [1.41, {"at": UP * 0.14, "turn": Vector3(4, 0, -5)}], [1.56, {}]]]}}},
	"stack_of_pans": {"name": "StackOfPansGoal", "disc": 0.05, "sign": Vector3(0, 2.0, -0.9), "post": false, "stands": [Rect2(-0.42, -1.22, 0.84, 0.62)],
		"cue": "noise_stack_of_pans", "one": "noise_stack_of_pans_one", "model": "res://assets/models/goal_pans.glb",
		"colors": {"wood": TIMBER, "copper": Color("c9814f"), "steel": Color("a7b0b4"), "enamel": RED, "dark": DARK, "china": Color("5d93b0"), "cream": CREAM},
		"pips": {"p0": {"do": "bum_bump", "at": Vector3(-0.3, 0, -0.33)}, "p1": {"do": "bum_bump", "at": Vector3(0.3, 0, -0.33)}},
		# Up they all go and down again one on the other; the lid spins on by itself (noise_stack_of_pans has the same beats).
		"parts": {"shelf": {"big": ["tip", 0.09, 0.5, ALONG]},
			"pan_1": {"ready": ["lean", 0.02, ALONG], "big": ["keys", [[0.0, {}], [0.1, {"at": UP * 0.1, "turn": Vector3(0, 0, 9)}], [0.24, {}]]]},
			"pan_2": {"ready": ["lean", 0.035, ALONG], "big": ["keys", [[0.0, {}], [0.18, {"at": Vector3(-0.36, 0.2, 0.03), "turn": Vector3(12, 0, 40)}], [0.33, {"at": UP * 0.04}], [0.38, {}]]]},
			"pan_3": {"ready": ["lean", 0.05, ALONG], "big": ["keys", [[0.0, {}], [0.24, {"at": Vector3(0.46, 0.3, 0.05), "turn": Vector3(8, 20, -48)}], [0.46, {"at": UP * 0.05}], [0.51, {}]]]},
			"pan_4": {"ready": ["lean", 0.065, ALONG], "big": ["keys", [[0.0, {}], [0.3, {"at": Vector3(-0.5, 0.52, 0.0), "turn": Vector3(-20, 0, 75)}], [0.6, {"at": UP * 0.06}], [0.66, {}]]]},
			"pan_5": {"ready": ["lean", 0.08, ALONG], "one": ["tip", 0.05, 0.35, ALONG], "big": ["keys", [[0.0, {}], [0.36, {"at": Vector3(0.54, 0.66, 0.0), "turn": Vector3(15, 40, -70)}], [0.73, {"at": UP * 0.06}], [0.79, {}]]]},
			"lid": {"axis": UP, "ready": ["lean", 0.12, ALONG], "one": ["tip", 0.14, 0.35, ALONG],
				"big": ["keys", [[0.0, {}], [0.42, {"at": Vector3(0.05, 0.85, 0.0), "turn": Vector3(0, 0, 60), "roll": 200.0}], [0.84, {"turn": Vector3(0, 0, 14), "roll": 540.0}], [1.05, {"turn": Vector3(10, 0, 0), "roll": 900.0}], [1.25, {"turn": Vector3(0, 0, -8), "roll": 1260.0}],
					[1.45, {"turn": Vector3(-5, 0, 0), "roll": 1620.0}], [1.65, {"turn": Vector3(0, 0, 3), "roll": 1900.0}], [1.95, {"roll": 2160.0}]]]}}},
	"hand_pump": {"name": "HandPumpGoal", "disc": 0.05, "sign": Vector3(0, 2.0, -0.76), "post": false, "stands": [Rect2(-1.03, -0.98, 1.73, 0.46)],
		"cue": "noise_hand_pump", "one": "noise_hand_pump_one", "model": "res://assets/models/goal_pump.glb",
		"colors": {"iron": Color("3d6fae"), "dark": Color("29405f"), "wood": Color("c7a06a"), "stone": Color("a8947a")},
		"pips": {"p0": {"do": "jump_on", "at": Vector3(-0.71, 0.5, -0.76)}, "p1": {"do": "jump_on", "at": Vector3(-0.16, 0.68, -0.76)}},
		"parts": {"handle": {"one": ["tip", 0.05, 0.35, ALONG], "ready": ["lean", 0.03, ALONG],
			"big": ["keys", [[0.0, {}], [0.14, {"turn": Vector3(0, 0, 18)}], [0.3, {"turn": Vector3(0, 0, 15)}], [0.5, {"turn": Vector3(0, 0, 18)}], [0.7, {"turn": Vector3(0, 0, 16)}], [1.3, {"turn": Vector3(0, 0, 17)}], [1.5, {"turn": Vector3(0, 0, -5)}], [1.65, {}]]]}}},
	"loo": {"name": "LooGoal", "disc": 0.056, "bare": true, "sign": Vector3(0, 2.25, -1.0), "post": false, "stands": [Rect2(-0.48, -1.29, 1.22, 0.66)],
		"cue": "noise_loo", "one": "noise_loo_one", "model": "res://assets/models/goal_loo.glb",
		"colors": {"stripe": RED, "white": CREAM, "wood": TIMBER_DARK, "roof": Color("3f6f8a"), "dark": Color("2c2f33"), "seat": Color("f4f1e6"), "tank": Color("7b8287"), "pipe": Color("b8914f"), "pedal": TIMBER, "water": Color("6fc3e8")},
		"pips": {"p0": {"do": "stomp"}, "p1": {"do": "stomp"}},
		"parts": {"pedal": {"one": ["tip", 0.02, 0.35, ACROSS], "ready": ["quiver", 0.004],
				"big": ["keys", [[0.0, {}], [0.06, {"turn": Vector3(2.5, 0, 0)}], [1.2, {"turn": Vector3(2.5, 0, 0)}], [1.4, {}]]]},
			"hut": {"big": ["tip", 0.06, 1.5, ALONG]}, "door": {"on": "hut", "big": ["tip", 0.25, 1.5, UP]}, "tank": {"big": ["tip", -0.05, 1.5, ALONG]},
			"splash": {"hidden": true, "big": ["keys", [[0.0, {"scale": Vector3.ONE * 0.05, "at": Vector3(0, -0.5, 0)}], [0.2, {"scale": Vector3.ONE * 1.1}], [0.5, {"scale": Vector3.ONE * 0.85, "at": UP * -0.22}], [0.75, {"scale": Vector3.ONE * 1.05, "at": UP * 0.04}],
				[1.1, {"scale": Vector3.ONE * 0.8, "at": UP * -0.28}], [1.4, {"scale": Vector3.ONE * 0.05, "at": Vector3(0, -0.6, 0)}]]]}}},
}
