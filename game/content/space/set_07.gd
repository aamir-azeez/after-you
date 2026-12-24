extends RefCounted
## Bath Day's own things (content/space/sets.gd): what it takes to wash a dog the size of a shed, and the dog.
const MODEL := "res://assets/models/space/07/set.glb"
const COLORS := {
	"soap": Color("f59bb0"), "soap_mark": Color("e27d97"), "foam": Color("fff8f4"), "foam_blue": Color("cfeaf5"), "foam_pink": Color("fbd9e3"),
	"stave": Color("d9a36b"), "stave_dark": Color("a8733f"), "hoop": Color("7f97a8"), "can": Color("5fb6b0"), "can_dark": Color("43948f"), "rose": Color("f2b84e"), "post": Color("a9744a"),
	"water": Color("a9e2f2"), "brush": Color("e58a4e"), "brush_dark": Color("c26d38"), "bristle": Color("fbefd2"), "line": Color("fff1d6"), "bone": Color("fff0d2"), "bone_dark": Color("e6cc9f"),
	"dish": Color("e0584f"), "dish_in": Color("b9413d"), "box": Color("f2c14e"), "box_dark": Color("d79c33"), "paper": Color("fff4dd"), "biscuit": Color("c98a4b"), "biscuit_dark": Color("a56b35"),
	"towel_a": Color("f7efe0"), "towel_b": Color("f08f86"), "towel_c": Color("7cc0c4"), "rail": Color("e6b656"), "peg": Color("f2b84e"), "mud": Color("8a5f43"), "mud_dark": Color("704a33"),
	"lead": Color("d8453f"), "metal": Color("aab6c2"), "duck": Color("ffd34d"), "beak": Color("f08a3c"), "sponge": Color("ffd86b"), "sponge_dark": Color("e0a93c"), "bottle": Color("8c7ad6"), "bottle_light": Color("b7a8ee"),
	"coat": Color("8a5c3c"), "coat_light": Color("a97a53"), "coat_dark": Color("6f4730"), "nose": Color("3a2a2e"), "white": Color("fffaf2"), "tongue": Color("f08a94"), "clean": Color("f8ecd8"),
	"bath": Color("8fc6cf"), "bath_light": Color("f4f6f2"),
}
## Her coat once the mud is off.
const WASHED := {"coat": "f8ecd8", "coat_light": "fff6e8", "coat_dark": "efd9bb"}

const POP := {"move": "pop", "reach": 0.07, "near": 0.55, "again": 3.6}
const KINDS := {
	# The lift: a bar of soap on a heap of suds in a deep tub, under a watering can that a line pulls over.
	"07_soap": {"half": Vector3(0.8, 0.8, 2.64), "lift": [1.56, 1.56], "parts": ["soap", "foam"],
		"works": {"still": ["tub", "stand"], "tips": {"part": "can", "at": [0, 3.95, -1.3], "degrees": 62},
			"pours": {"part": "pour", "from": [0, 0.66, 1.21], "splash": "splash"},
			"line": {"at": [0, 4.1, -1.3], "side": 0.72, "slot": "line", "width": 0.028, "hung": ["line_towel", "line_sock", "line_jumper"]}}},
	"07_brush": {"half": Vector3(0.5, 0.97, 3.2), "pad": {"wide": 0.96, "top": 0.14, "line": [0, 3.04, -0.855]}, "parts": ["brush"]},
	"07_bone": {"half": Vector3(0.31, 0.16, 0.2), "item": {"material": "wood", "foot": [0.62, 0.34]}, "parts": ["bone"]},
	"07_rail": {"half": Vector3(0.72, 0.15, 1.4), "goal": {"back": 0.78, "sign": 1.75}, "parts": ["towel_rail"]},
	"07_hook": {"half": Vector3(0.32, 0.36, 1.62), "goal": {"back": 0.72, "sign": 1.95}, "parts": ["hook"]},
	# The boxes the treat tower is (the level's obstacles) and what the raised floors stand on.
	"07_treat_tin": {"half": Vector3(0.36, 0.40, 0.87), "solid": [], "parts": ["treat_tin"]},
	"07_treat_box": {"half": Vector3(0.64, 0.45, 1.72), "solid": [], "parts": ["treat_box"]},
	"07_stool": {"half": Vector3(3.96, 2.21, 2.92), "solid": [], "parts": ["stool_legs"]},
	"07_towels": {"half": Vector3(2.93, 1.24, 1.96), "solid": [], "parts": ["towel_pile"]},
	# To poke: bubbles burst, the dish spins, the sponge squashes, the duck hops off.
	"07_bubbles": {"half": Vector3(0.45, 0.32, 1.1), "solid": [], "parts": [{"part": "suds", "size": 0.5, "at": [0.04, 0, 0.04]},
		{"part": "bubble", "at": [-0.22, 0.62, 0.05], "glass": true, "how": POP, "kids": {"Shine": {"part": "shine"}}},
		{"part": "bubble", "at": [0.2, 0.92, -0.05], "size": 0.75, "glass": true, "how": {"move": "pop", "reach": 0.09, "near": 0.7, "again": 3.6, "phase": 1.3}, "kids": {"Shine": {"part": "shine"}}},
		{"part": "bubble", "at": [0.3, 0.36, 0.12], "size": 0.55, "glass": true, "how": {"move": "pop", "reach": 0.05, "near": 0.45, "again": 3.6, "phase": 2.9}, "kids": {"Shine": {"part": "shine"}}}]},
	"07_dish": {"half": Vector3(0.56, 0.56, 0.27), "solid": [], "parts": [{"part": "dish", "how": {"move": "twirl", "turns": 3.0, "near": 0.62, "again": 2.5}}]},
	"07_sponge": {"half": Vector3(0.52, 0.37, 0.46), "solid": [[0, 0, 40, 42]], "parts": [{"part": "sponge", "how": {"move": "squash", "angle": 0.34, "near": 0.85, "again": 1.0}}]},
	"07_duck": {"half": Vector3(0.18, 0.24, 0.48), "solid": [], "parts": [{"part": "duck", "how": {"move": "hop", "reach": 0.6, "near": 0.75, "again": 4.0}}]},
	"07_shampoo": {"half": Vector3(0.38, 0.4, 1.7), "tint": "bottle", "solid": [[0, 0, 37, 128], [0, 0, 16, 168]], "parts": ["shampoo"]},
	"07_suds": {"half": Vector3(0.42, 0.32, 0.36), "solid": [], "parts": [{"part": "suds", "how": {"move": "squash", "angle": 0.2, "near": 0.6, "again": 1.0}}]},
	"07_print": {"half": Vector3(0.3, 0.28, 0.02), "solid": [], "parts": ["print"]},
	"07_puddle": {"half": Vector3(0.78, 0.42, 0.03), "solid": [], "parts": ["puddle"]},
	"07_biscuits": {"half": Vector3(0.6, 0.45, 0.18), "solid": [], "parts": ["biscuits"]},
	"07_lead_post": {"half": Vector3(0.45, 0.4, 0.8), "solid": [[0, 0, 11, 80]], "parts": ["lead_post"]},
}
