extends RefCounted
## The pancake race, space level 8's own models (sets.gd): the private Blender kit's models/pancake_race.py.
const MODEL := "res://assets/models/space/08/race.glb"
const COLORS := {
	"batter": Color("f6dda6"), "golden": Color("dc9a45"), "brown": Color("b9702c"), "iron": Color("4d4f5e"), "iron_light": Color("6d7082"), "spring": Color("d9b45a"),
	"red": Color("dd6a55"), "cream": Color("fff3dc"), "dark": Color("4a4060"), "wood": Color("c08f5f"), "wood_dark": Color("8d6644"), "butter": Color("ffe17d"),
	"butter_light": Color("fff0b0"), "syrup": Color("a4572b"), "rock": Color("c9c0d6"), "ember": {"color": Color("ffb35c"), "glow": Color("ff8a3c"), "energy": 0.9},
	"shell": Color("7fae6a"), "shell_dark": Color("5b8a55"), "skin": Color("d8c78c"), "snail": Color("f0c9a8"), "snail_shell": Color("c98ab0"),
	"snail_dark": Color("a96a95"), "eye": Color("3b3330"), "sack": Color("e8d6b4"), "blue": Color("6f9fd0"),
}
const KINDS := {
	# What the race is run with.
	"08_pancake": {"half": Vector3(0.35, 0.35, 0.08), "solid": [], "item": {"material": "cloth", "foot": [0.62, 0.62]}, "parts": ["pancake"]},
	"08_griddle": {"half": Vector3(0.64, 0.64, 0.05), "solid": [], "stand": {"rest": 0.03, "reach": 0.64}, "parts": ["griddle", "griddle_light"]},
	"08_plate": {"half": Vector3(0.33, 0.33, 0.44), "solid": [[0, 0, 30, 41]], "stand": {"rest": 0.41, "reach": 0.33}, "parts": ["plate_table"]},
	"08_pan": {"half": Vector3(1.16, 0.64, 0.15), "solid": [], "pan": {"spring": "pan_spring", "seat": 0.064, "handle": 0.41}, "parts": ["sprung_pan"]},
	"08_table": {"half": Vector3(0.6, 0.5, 0.05), "solid": [], "fold": {"size": [1.2, 1.0], "strut": "picnic_strut", "foot": [-0.62, 0.01]}, "parts": ["picnic_table"]},
	"08_finish": {"half": Vector3(0.97, 0.13, 2.29), "solid": [[-88, 0, 8, 215], [88, 0, 8, 215]], "goal": {"back": 0.85, "sign": 1.92, "out": 0.3}, "parts": ["finish_banner"]},
	# The crowd and the lane.
	"08_flag": {"half": Vector3(0.56, 0.14, 1.55), "solid": [[0, 0, 6]], "tint": "red", "parts": ["race_pole", {"part": "race_pennant", "at": [0.03, 1.34, 0], "how": {"move": "sway", "axis": "y", "angle": 0.24, "rate": 2.3, "near": 0.9, "again": 1.6}}]},
	"08_rope": {"half": Vector3(1.55, 0.05, 0.74), "solid": [[-150, 0, 6, 66], [-75, 0, 5, 58], [0, 0, 5, 58], [75, 0, 5, 58], [150, 0, 6, 66]],
		"parts": [{"part": "race_rope", "at": [-1.5, 0, 0]}, {"part": "race_rope", "at": [-0.5, 0, 0]}, {"part": "race_rope", "at": [0.5, 0, 0]}, {"part": "race_post", "at": [1.5, 0, 0]}]},
	"08_snail": {"half": Vector3(0.62, 0.23, 0.52), "solid": [[-5, 0, 18, 44], [24, 0, 9, 44]], "tint": "snail_shell",
		"parts": ["snail", {"part": "snail_plate", "at": [0.42, 0.26, 0.04], "how": {"move": "raise", "reach": 0.3, "near": 1.0, "again": 3.0}}]},
	"08_tortoise": {"half": Vector3(0.6, 0.36, 0.5), "solid": [[0, 0, 31, 43]], "tint": "shell",
		"parts": ["tortoise", {"part": "tortoise_head", "at": [0.3, 0.17, 0], "how": {"move": "sway", "angle": 0.12, "rate": 0.7, "near": 0.9, "again": 3.0}}]},
	"08_stack": {"half": Vector3(0.45, 0.45, 0.57), "solid": [[0, 0, 35, 49]], "parts": ["pancake_stack"]},
	"08_butter": {"half": Vector3(0.13, 0.11, 0.11), "solid": [], "parts": [{"part": "butter_pat", "how": {"move": "skate", "reach": 0.75, "near": 0.42, "again": 3.4}}]},
	"08_jug": {"half": Vector3(0.34, 0.27, 0.82), "solid": [[0, 0, 26, 68]], "tint": "syrup", "parts": ["syrup_jug"]},
	"08_flour": {"half": Vector3(0.31, 0.31, 0.66), "solid": [[0, 0, 29, 58]], "parts": ["flour_sack"]},
	"08_box": {"half": Vector3(0.95, 0.43, 0.25), "solid": [[-55, 0, 32, 25], [0, 0, 34, 25], [55, 0, 32, 25]], "parts": ["winner_box"]},
	"08_start": {"half": Vector3(1.0, 0.2, 0.0), "solid": [], "parts": ["start_line"]},
	"08_dash": {"half": Vector3(0.25, 0.05, 0.0), "solid": [], "parts": ["chalk_dash"]},
}
