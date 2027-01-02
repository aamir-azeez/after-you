extends RefCounted
## The yard by a cart's track (content/space/sets.gd; kit/cart_track.gd): what lies about in it, and the pieces that work the track.
const MODEL := "res://assets/models/track_yard.glb"
const COLORS := {
	"wood": Color("8a6848"), "wood_light": Color("b88f60"), "wood_dark": Color("5f4535"), "ply": Color("cba36e"), "ply_dark": Color("ad8450"), "dust": Color("dcbd84"),
	"white": Color("ece3cd"), "light": Color("f1e7cd"), "dark": Color("3f2b22"), "blue": Color("3d6688"), "red": Color("cc4f3a"), "front": Color("e2702a"), "front_dark": Color("b9551f"), "dot": Color("26282c"), "metal": Color("6d7680"),
	"skip": Color("c99332"), "skip_dark": Color("9c6d24"), "paint": Color("6f8f8c"), "paint_light": Color("84a29d"), "cloth": Color("b9482f"), "rope": Color("b8935a"), "white_low": Color("dacdb0"), "cloth_light": Color("e6d8ba"), "low": Color("3d6688"), "side_bar": Color("d79a36"),
	"canvas": Color("cfc6ae"), "fluff": Color("dcb850"), "hide": Color("7d3a34"), "band": Color("d8a765"), "patch": Color("e3c184"), "leaf_a": Color("6c8f4c"), "leaf_b": Color("7a9e55"), "leaf_c": Color("5e8143"),
}
const WEDGE := {"axis": "x", "off": 0.0, "on": -1.72}
const KINDS := {
	"40_board": {"half": Vector3(0.99, 0.14, 1.63), "solid": [], "variants": [[{"part": "board_a", "at": [0, 0.12, 0]}], [{"part": "board_b", "at": [0, 0.15, 0]}]]},
	"40_skip": {"half": Vector3(1.42, 0.86, 1.45), "solid": [], "parts": [{"part": "skip", "at": [0, -0.04, 0]}, {"part": "skip_waste", "at": [0, -0.04, 0]}]},
	"40_tub": {"half": Vector3(1.4, 0.7, 0.72), "tint": "paint", "solid": [], "parts": ["tub_over"]},
	"40_bench": {"half": Vector3(0.76, 0.3, 1.0), "solid": [], "parts": [{"part": "bench", "at": [0, 0.02, 0]}]},
	"40_pots": {"half": Vector3(0.42, 0.2, 0.3), "solid": [], "parts": ["pots"]},
	"40_sawdust": {"half": Vector3(1.05, 1.0, 0.27), "solid": [], "parts": ["sawdust"]},
	"40_spare": {"half": Vector3(0.5, 0.2, 0.98), "solid": [], "parts": ["spare"]},
	"40_small": {"half": Vector3(0.62, 0.3, 1.05), "goal": {"back": 0.74, "sign": 1.5}, "parts": ["small_frame", {"part": "small_top", "at": [0.27, 0.40, 0], "how": {"move": "sway", "axis": "z", "angle": 0.24, "rate": 1.1, "near": 1.1, "again": 2.5}}]},
	"40_small_odd": {"half": Vector3(0.67, 0.3, 1.05), "solid": [], "parts": [{"part": "small_odd", "at": [0, 0.04, 0]}]},
	"40_hedge": {"half": Vector3(0.52, 0.38, 1.0), "solid": [], "variants": [["clipped_a"], ["clipped_b"]]},
	"40_rail": {"half": Vector3(1.07, 0.07, 0.46), "solid": [], "parts": [{"part": "rail_bay", "at": [-1.0, 0.03, 0]}]},
	"40_far_view": {"half": Vector3(3.6, 1.9, 4.6), "solid": [], "parts": ["far_view"]},
	# The carried sack and its stand, and the controls by the track.
	"40_sack": {"half": Vector3(0.36, 0.31, 0.82), "item": {"material": "cloth", "sound": "puff", "foot": [0.62, 0.52], "size": 0.86}, "parts": ["sack"]},
	"40_sack_rest": {"half": Vector3(0.4, 0.4, 0.1), "stand": {"rest": 0.07, "reach": 0.4, "turn": -70.0}, "parts": ["sack_rest"]},
	"40_wedge": {"half": Vector3(1.0, 0.9, 1.1), "lever": {"beside": [0.0, 0.56], "bare": true}, "parts": [{"part": "wheel_wedge", "at": [0, -0.99, 0], "works": WEDGE}, {"part": "wedge_block", "at": [0, 0, -0.28]},
		{"part": "wedge_pole", "at": [0, 0.17, -0.28], "works": {"axis": "z", "off": 0.92, "on": -0.20}}, {"part": "wedge_rod", "at": [0, 0.02, 0.03], "works": {"slide": 0.20}}]},
	"40_sluice": {"half": Vector3(0.62, 0.9, 1.1), "lever": {"beside": [0.0, 0.50], "bare": true}, "parts": ["sluice_frame", {"part": "sluice_board", "at": [0, 0.62, 0.06], "works": {"slide": -0.62}},
		{"part": "sluice_beam", "at": [0, 0.72, -0.30], "works": {"axis": "x", "off": -0.34, "on": 0.20}}]},
}
