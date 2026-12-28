extends RefCounted
## Lost Luggage's own models (content/space/sets.gd). The train's five cars have their tops at 0 and their wheels on one line, 55 cm under the flat cart's deck.
const MODEL := "res://assets/models/space/04/set.glb"
const COLORS := {
	"yellow": Color("dfa83c"), "orange": Color("ee8a45"), "van": Color("7fa3b8"), "mat": Color("8b8299"), "steel": Color("cfd3dc"), "case": Color("a87a55"), "case_dark": Color("70503f"), "sock": Color("f7ead2"),
	"plane": Color("d9cfc0"), "plane_wing": Color("b9afb8"), "red": Color("d8674f"), "navy": Color("4b5a86"), "cream": Color("fdeed2"),
}
const SUITCASE := {"case": Color("f2b93b"), "case_dark": Color("b9762f")}
## The paddles hang down until somebody stands on the board, then wave the train on.
const WAVE := {"off": -1.9, "on": 0.0, "wave": 0.42, "rate": 7.5}
const KINDS := {
	"04_cart_flat": {"half": Vector3(0.95, 0.8, 0.55), "parts": ["cart_flat"], "lift": [1.9, 1.6]},
	"04_cart_cage": {"half": Vector3(0.95, 0.8, 1.45), "parts": ["cart_cage"], "lift": [1.9, 1.6]},
	"04_cart_box": {"half": Vector3(0.95, 0.8, 2.35), "parts": ["cart_box"], "lift": [1.9, 1.6]},
	"04_tug_cab": {"half": Vector3(0.48, 0.82, 2.35), "parts": ["tug_cab"], "lift": [0.9, 1.6]},
	"04_tug_nose": {"half": Vector3(0.88, 0.8, 1.65), "parts": ["tug_nose"], "lift": [1.6, 1.6]},
	"04_suitcase": {"half": Vector3(0.52, 0.2, 0.53), "colors": SUITCASE, "parts": ["case", {"part": "sock", "at": [0.27, 0.38, 0.05]}], "item": {"material": "cloth", "foot": [0.64, 0.34]}},
	# Drawn big: it is carried, and has to read on a phone.
	"04_suitcase_sock": {"half": Vector3(0.86, 0.26, 0.69), "colors": SUITCASE, "parts": [{"part": "case", "size": 1.3}, {"part": "sock", "at": [0.35, 0.49, 0.065], "size": 2.2}], "item": {"material": "cloth", "foot": [0.83, 0.44], "overhead": 0.46}},
	"04_scale": {"half": Vector3(0.48, 0.3, 1.67), "tint": "red", "parts": ["scale", {"part": "scale_needle", "at": [0, 1.22, -0.012], "how": {"move": "sway", "angle": 0.4, "rate": 2.2, "near": 1.0, "again": 1.8}}], "goal": {"back": 0.75, "sign": 2.0}, "solid": [[-22, 0, 24, 16], [22, 0, 24, 16], [0, -14, 20, 166]]},
	"04_paddle_post": {"half": Vector3(0.42, 0.24, 2.0), "tint": "orange", "parts": ["paddle_post", {"part": "paddle", "at": [0.12, 1.36, 0.02], "works": WAVE}, {"part": "paddle", "at": [-0.12, 1.36, 0.02], "rot": 180, "works": WAVE}], "pad": {"beside": [0.45, -0.42]}, "solid": [[0, 0, 13, 166]]},
	"04_barrier": {"half": Vector3(0.2, 2.85, 0.9), "parts": ["gate_post", {"part": "booth_arm", "at": [0, 0.72, 0.1], "size": 1.36, "rot": -90, "works": {"off": -0.95, "on": 1.15}}], "lever": {"beside": [0.42, 0.62]}, "solid": [[0, 0, 12, 82]]},
	"04_booth": {"half": Vector3(1.05, 0.65, 2.32), "parts": ["booth", {"part": "booth_window"}], "solid": [[-34, 0, 48, 232], [34, 0, 48, 232]]},
	"04_bags": {"half": Vector3(0.5, 0.3, 0.98), "tint": "case", "parts": [{"part": "bag_c"}, {"part": "bag_a", "at": [-0.04, 0.41, 0], "rot": 6}], "solid": [[-20, 0, 18, 83], [20, 0, 18, 83]]},
	"04_bag": {"half": Vector3(0.36, 0.15, 0.61), "tint": "case", "variants": [["bag_a"], ["bag_b"], ["bag_c"]], "solids": [[[-15, 0, 15, 42], [15, 0, 15, 42]], [[-11, 0, 14, 56], [11, 0, 14, 56]], [[-18, 0, 15, 37], [18, 0, 15, 37]]]},
	"04_plane": {"half": Vector3(2.35, 1.9, 2.3), "parts": ["plane", {"part": "plane_nose", "at": [-0.88, 1.67, 0]}], "solid": []},
	"04_ring": {"half": Vector3(0.42, 0.42, 0.24), "tint": "red", "parts": ["ring"]},
	"04_goose": {"half": Vector3(0.17, 0.32, 0.66), "parts": [{"part": "goose", "how": {"move": "squash", "near": 0.9, "again": 2.4}}], "solid": []},
	"04_arrivals": {"half": Vector3(0.85, 0.22, 1.8), "parts": ["arrivals"], "solid": [[-62, 0, 12, 180], [0, 0, 12, 180], [62, 0, 12, 180]]},
	"04_net": {"half": Vector3(0.54, 0.46, 0.2), "tint": "orange", "parts": ["net"], "solid": [], "stand": {"rest": 0.1, "reach": 0.54}},
	"04_track": {"half": Vector3(29.3, 0.85, 0.52), "hangs": 0.2, "parts": ["track"], "solid": []},
	"04_cone": {"half": Vector3(0.17, 0.17, 0.46), "tint": "orange", "parts": ["cone"], "solid": []},
	"04_trolley": {"half": Vector3(0.5, 0.38, 0.26), "parts": [{"part": "cart_flat", "at": [0.03, 0.25, 0], "size": 0.45}], "solid": [], "stand": {"rest": 0.25, "reach": 0.52}},
}
