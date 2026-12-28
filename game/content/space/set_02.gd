extends RefCounted
## The furniture, the jar and the beetle of space level 2 (sets.gd): models/pile_bits.py.
const MODEL := "res://assets/models/space/02/pile.glb"
const COLORS := {
	"brine": Color("c9d47a"), "pickle": Color("6f9a4a"), "pickle_light": Color("8fb85c"), "lid": Color("d0503f"), "lid_dark": Color("a83a34"), "wood_light": Color("d0a878"),
	"sofa": Color("e8a03c"), "sofa_dark": Color("bf7430"), "brass": Color("e3b04f"), "ivory": Color("fff6e2"), "ink": Color("3b3330"), "steel": Color("aab3c2"), "steel_dark": Color("7f889b"),
	"shell": Color("3f9468"), "shell_dark": Color("2c6b57"), "shell_light": Color("b5d68c"), "belt": Color("d0503f"), "rug": Color("63b0a8"),
}
const KINDS := {
	"02_jar": {"half": Vector3(0.21, 0.21, 0.58), "parts": ["jar_body", {"part": "jar_lid", "at": [0, 0.465, 0]}], "solid": [[0, 0, 20, 57]], "item": {"material": "glass", "foot": [0.4, 0.4], "size": 1.12}},
	"02_sofa": {"half": Vector3(0.86, 0.45, 0.86), "tint": "sofa", "parts": ["sofa"], "loose": true, "solid": [[-48, 12, 30, 42], [0, 12, 30, 42], [48, 12, 30, 42], [-75, 0, 12, 54], [75, 0, 12, 54], [-50, -34, 14, 84], [0, -34, 14, 84], [50, -34, 14, 84]]},
	"02_sofa_ride": {"half": Vector3(0.9, 0.8, 0.82), "tint": "sofa", "parts": ["sofa_ride"], "raft": [1.8, 1.6], "hangs": 0.45, "solid": []},
	"02_cushions": {"half": Vector3(0.45, 0.4, 0.1), "tint": "sofa", "parts": [{"part": "cushions", "how": {"move": "squash", "angle": 0.5, "near": 0.6, "again": 1.2}}], "solid": []},
	"02_piano": {"half": Vector3(0.56, 0.34, 0.91), "parts": ["piano"], "solid": [[-32, -6, 24, 90], [0, -6, 24, 90], [32, -6, 24, 90]], "goal": {"back": 1.0, "sign": 1.75}},
	"02_wheezy_piano": {"half": Vector3(0.56, 0.34, 0.91), "parts": [{"part": "piano", "how": {"move": "squash", "angle": 0.09, "near": 0.95, "again": 1.6}}], "solid": [[-32, -6, 24, 90], [0, -6, 24, 90], [32, -6, 24, 90]]},
	"02_drawers": {"half": Vector3(0.44, 0.33, 0.77), "tint": "teal", "parts": ["drawers", {"part": "drawer", "at": [0, 0.375, 0.265], "how": {"move": "slide", "reach": 0.24, "near": 1.0, "again": 3.5}}], "solid": [[-18, 0, 29, 77], [18, 0, 29, 77]]},
	"02_wardrobe": {"half": Vector3(0.49, 0.28, 1.6), "parts": ["wardrobe"], "solid": [[-22, 0, 25, 147], [22, 0, 25, 147]]},
	# Nobody says so, but somebody hid a pickle up there. It minds being found.
	"02_pickle_wardrobe": {"half": Vector3(0.49, 0.28, 1.75), "parts": ["wardrobe", {"part": "pickle", "at": [0.12, 1.53, 0.02], "how": {"move": "hop", "reach": -0.3, "near": 0.4, "again": 3.0}}], "solid": [[-22, 0, 25, 147], [22, 0, 25, 147]]},
	"02_table": {"half": Vector3(0.285, 0.285, 0.69), "parts": ["side_table"], "solid": [[0, 0, 28, 69]]},
	"02_shed": {"half": Vector3(0.68, 0.56, 1.68), "tint": "teal", "parts": ["shed"], "solid": [[-26, 0, 42, 130], [26, 0, 42, 130], [0, 0, 24, 160]]},
	"02_door": {"half": Vector3(0.4, 0.15, 1.4), "tint": "teal", "parts": ["dented_door"], "solid": [[-30, 0, 8, 140], [0, 0, 8, 140], [30, 0, 8, 140]], "goal": {"back": 0.95, "sign": 2.0}},
	"02_spoon": {"half": Vector3(0.6, 0.12, 0.98), "parts": [{"part": "bent_spoon", "how": {"move": "sway", "angle": 0.02, "rate": 1.1, "near": 0.9, "again": 1.5}}], "solid": [[24, 0, 16, 99], [4, 0, 10, 80], [46, 0, 12, 75]]},
	"02_hammer": {"half": Vector3(0.68, 0.31, 0.22), "parts": ["flat_hammer"], "solid": []},
	"02_beetle": {"half": Vector3(0.9, 0.8, 4.22), "tint": "shell", "parts": ["beetle_body", {"part": "beetle_head", "how": {"move": "turn", "angle": 0.28, "rate": 0.5, "near": 2.6, "again": 5.0}, "kids": {"Shed": {"part": "shed", "at": [0, 1.1, 0.02]}}}],
		"loose": true, "solid": [[0, -16, 58, 160], [0, 10, 36, 250]]},
}
