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
##   marked:  its cradle carries the owner's mark
##   cue:     the SoundCues noise as the goal lights, which the stage's flourish
##            follows (none: the shared sparkle)
##   one:     with a cue, the cue as one pip steps on its half
##   model:   its model file, once made: a still part "body" and one part for each
##            name in "parts" (but "plate", the two pads), painted by "colors"
##            {slot: Color}. Until the file is there the "temp" shapes stand in.
##   temp:    [part ("" stands still), "box" | "cylinder" | "ball" | "wheel" | "rim",
##            size (m), the part's pivot, the shape's middle from it, colour]
##   parts:   {part: {"big": [move, amount, seconds], "one": the same, "ready": [move, amount]}}
##            moves (goal.gd): squash, bounce, press, tip, turn, spin; ready: lean, quiver

const PLANTER_DRUM := 0.04
## How far behind its plate a noise's thing stands (m), and what of it is walked round.
const BACK := -0.62
const BEHIND := [Rect2(-0.24, -0.86, 0.48, 0.48)]
const SIGN := Vector3(0, 1.5, -0.62)
const BRASS := Color("d9a54a")
const RED := Color("d96f5c")
const TEAL := Color("63b0a8")
const WOOD := Color("a17d60")
const IRON := Color("6c6a7d")
const CREAM := Color("fdeed2")
const DARK := Color("4a4060")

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
	"bike_horn": {"name": "BikeHornGoal", "disc": 0.05, "sign": SIGN, "post": false, "stands": BEHIND,
		"cue": "noise_bike_horn", "one": "noise_bike_horn_one", "model": "res://assets/models/goal_bike_horn.glb", "colors": {},
		"temp": [["", "cylinder", Vector3(0.14, 0.7, 0.14), Vector3(0, 0, BACK), Vector3(0, 0.35, 0), WOOD],
			["", "box", Vector3(0.34, 0.16, 0.16), Vector3(0.05, 0.74, BACK), Vector3.ZERO, BRASS],
			["move", "ball", Vector3(0.34, 0.34, 0.34), Vector3(-0.2, 0.62, BACK), Vector3(0, 0.17, 0), RED]],
		"parts": {"move": {"big": ["squash", 0.4, 0.9], "one": ["squash", 0.15, 0.4], "ready": ["lean", 0.1]}}},
	"trampoline": {"name": "TrampolineGoal", "disc": 0.05, "sign": Vector3(0, 1.45, -0.45), "post": true,
		"cue": "noise_trampoline", "one": "noise_trampoline_one", "model": "res://assets/models/goal_trampoline.glb", "colors": {},
		"temp": [["", "rim", Vector3(0.09, 0.08, 0.09), Vector3.ZERO, Vector3.ZERO, TEAL]],
		"parts": {"plate": {"big": ["bounce", 0.05, 1.0], "one": ["bounce", 0.02, 0.4], "ready": ["quiver", 0.008]}}},
	"boat_hooter": {"name": "BoatHooterGoal", "disc": 0.05, "sign": SIGN, "post": false, "stands": BEHIND,
		"cue": "noise_boat_hooter", "one": "noise_boat_hooter_one", "model": "res://assets/models/goal_boat_hooter.glb", "colors": {},
		"temp": [["", "cylinder", Vector3(0.16, 0.8, 0.16), Vector3(0, 0, BACK), Vector3(0, 0.4, 0), CREAM],
			["horn", "box", Vector3(0.3, 0.28, 0.42), Vector3(0, 0.94, BACK), Vector3.ZERO, RED],
			["move", "box", Vector3(0.4, 0.22, 0.05), Vector3(0, 0.08, BACK + 0.14), Vector3(0, 0.11, 0), BRASS]],
		"parts": {"horn": {"big": ["squash", 0.18, 1.6]}, "move": {"big": ["tip", -0.3, 1.2], "one": ["tip", -0.12, 0.35], "ready": ["lean", 0.06]}}},
	"wheelbarrow": {"name": "WheelbarrowGoal", "disc": 0.05, "sign": SIGN, "post": false, "stands": BEHIND,
		"cue": "noise_wheelbarrow", "one": "noise_wheelbarrow_one", "model": "res://assets/models/goal_wheelbarrow.glb", "colors": {},
		"temp": [["move", "box", Vector3(0.42, 0.22, 0.34), Vector3(0, 0.22, BACK), Vector3(0, 0.11, 0), TEAL],
			["wheel", "wheel", Vector3(0.26, 0.26, 0.06), Vector3(0.28, 0.13, BACK), Vector3.ZERO, DARK],
			["wheel", "box", Vector3(0.04, 0.22, 0.08), Vector3(0.28, 0.13, BACK), Vector3.ZERO, CREAM]],
		# Three turns in 1.65 s: one turn to each squeak of noise_wheelbarrow.
		"parts": {"wheel": {"big": ["turn", -3.0, 1.65], "one": ["tip", 0.35, 0.35]}, "move": {"big": ["tip", 0.07, 1.65], "one": ["tip", 0.05, 0.35], "ready": ["lean", 0.07]}}},
	"stack_of_pans": {"name": "StackOfPansGoal", "disc": 0.05, "sign": SIGN, "post": false, "stands": BEHIND,
		"cue": "noise_stack_of_pans", "one": "noise_stack_of_pans_one", "model": "res://assets/models/goal_stack_of_pans.glb", "colors": {},
		"temp": [["move", "cylinder", Vector3(0.42, 0.18, 0.42), Vector3(0, 0, BACK), Vector3(0, 0.09, 0), IRON],
			["move", "cylinder", Vector3(0.32, 0.18, 0.32), Vector3(0, 0, BACK), Vector3(0.03, 0.28, 0), TEAL],
			["move", "cylinder", Vector3(0.24, 0.18, 0.24), Vector3(0, 0, BACK), Vector3(-0.02, 0.47, 0), IRON],
			["lid", "cylinder", Vector3(0.28, 0.04, 0.28), Vector3(0, 0.6, BACK), Vector3.ZERO, CREAM],
			["lid", "box", Vector3(0.18, 0.05, 0.05), Vector3(0, 0.6, BACK), Vector3(0, 0.04, 0), BRASS]],
		"parts": {"move": {"big": ["squash", 0.5, 0.9], "one": ["tip", 0.06, 0.35], "ready": ["lean", 0.08]},
			"lid": {"big": ["spin", 7.0, 2.3], "one": ["tip", 0.14, 0.35], "ready": ["lean", 0.14]}}},
	"hand_pump": {"name": "HandPumpGoal", "disc": 0.05, "sign": SIGN, "post": false, "stands": BEHIND,
		"cue": "noise_hand_pump", "one": "noise_hand_pump_one", "model": "res://assets/models/goal_hand_pump.glb", "colors": {},
		"temp": [["", "cylinder", Vector3(0.26, 0.78, 0.26), Vector3(0, 0, BACK), Vector3(0, 0.39, 0), TEAL],
			["", "box", Vector3(0.26, 0.08, 0.08), Vector3(-0.2, 0.6, BACK), Vector3.ZERO, TEAL],
			["move", "box", Vector3(0.52, 0.07, 0.07), Vector3(0.08, 0.84, BACK), Vector3(0.2, 0, 0), IRON]],
		"parts": {"move": {"big": ["bounce", 0.1, 1.2], "one": ["bounce", 0.03, 0.35], "ready": ["lean", -0.2]}}},
	"loo": {"name": "LooGoal", "disc": 0.05, "sign": Vector3(0, 1.7, -0.62), "post": false, "stands": BEHIND,
		"cue": "noise_loo", "one": "noise_loo_one", "model": "res://assets/models/goal_loo.glb", "colors": {},
		"temp": [["", "box", Vector3(0.44, 0.34, 0.4), Vector3(0, 0, BACK), Vector3(0, 0.17, 0), CREAM],
			["tank", "box", Vector3(0.44, 0.34, 0.16), Vector3(0, 0.74, BACK - 0.12), Vector3(0, 0.17, 0), TEAL],
			["", "cylinder", Vector3(0.07, 0.42, 0.07), Vector3(0, 0.34, BACK - 0.12), Vector3(0, 0.21, 0), IRON],
			["move", "box", Vector3(0.22, 0.05, 0.16), Vector3(0, 0.08, BACK + 0.28), Vector3.ZERO, RED]],
		"parts": {"move": {"big": ["press", 0.05, 0.9], "one": ["press", 0.03, 0.35], "ready": ["quiver", 0.008]},
			"tank": {"big": ["squash", 0.12, 1.6]}}},
}
