extends RefCounted
## How to Put Up a Tent's own models (content/space/sets.gd): poles, the cap and the ring of pole tips it goes on, camp things, the sheep and the tent itself.
const MODEL := "res://assets/models/space/05/set.glb"
const COLORS := {
	"canvas": Color("f0914a"), "canvas_blue": Color("4f86b5"), "pole": Color("d9b27c"), "pole_dark": Color("a67a4c"), "steel": Color("c9ced8"), "cool": Color("5fa8a6"), "paper": Color("fbf3e0"), "paper_dark": Color("dccfb4"),
	"wool": Color("f8f0e0"), "sheep": Color("6a5a66"), "red": Color("d8604c"),
}
const FLAP := {"move": "sway", "axis": "x", "angle": 0.05, "rate": 0.6, "near": 0.9, "again": 2.6}
const KINDS := {
	"05_pole": {"half": Vector3(0.2, 0.2, 1.86), "tint": "pole", "parts": ["pole"], "solid": [[0, 0, 9, 186]]},
	"05_crossed": {"half": Vector3(0.86, 0.22, 1.85), "tint": "pole", "parts": ["crossed"], "solid": [[-65, 0, 14, 60], [65, 0, 14, 60]]},
	"05_cap": {"half": Vector3(0.29, 0.29, 0.52), "tint": "red", "parts": ["cap"], "item": {"material": "wood", "foot": [0.5, 0.5]}},
	"05_cap_bag": {"half": Vector3(0.52, 0.39, 0.34), "tint": "canvas_blue", "parts": ["cap_bag"], "solid": []},
	"05_pole_tips": {"half": Vector3(0.7, 0.48, 1.5), "tint": "pole", "parts": ["pole_tips"], "goal": {"back": 0.72, "sign": 2.05}, "solid": [[-45, 0, 20, 60], [45, 0, 20, 60], [0, 0, 26, 150]]},
	"05_cool_box": {"half": Vector3(0.46, 0.3, 0.75), "tint": "cool", "parts": ["cool_box", {"part": "cool_box_lid", "at": [0, 0.525, -0.28], "rot": [-12, 0, 0], "how": FLAP}], "solid": [[-19, 0, 27, 64], [19, 0, 27, 64]]},
	"05_sheet": {"half": Vector3(0.48, 0.37, 1.47), "parts": ["sheet"], "solid": [[-30, 0, 14, 146], [0, 0, 14, 146], [30, 0, 14, 146]]},
	"05_mallet": {"half": Vector3(0.2, 0.14, 0.9), "tint": "red", "parts": ["mallet"], "solid": []},
	"05_peg": {"half": Vector3(1.08, 0.1, 1.34), "tint": "red", "parts": ["peg"], "solid": [[0, 0, 8, 26]]},
	"05_sheep": {"half": Vector3(0.34, 0.45, 0.76), "tint": "wool", "parts": ["sheep", {"part": "sheep_head", "at": [0, 0.52, 0.2], "how": {"move": "turn", "angle": 0.5, "rate": 0.3, "near": 1.6, "again": 4.0}}], "solid": [[0, -8, 26, 66], [0, 16, 20, 66]]},
	"05_chair": {"half": Vector3(0.33, 0.33, 0.96), "tint": "canvas", "parts": ["camp_chair"], "solid": [[0, 4, 24, 45], [-16, -24, 10, 94], [16, -24, 10, 94]]},
	"05_tent_heap": {"half": Vector3(3.0, 0.95, 0.5), "parts": ["tent_heap"]},
	"05_tent_half": {"half": Vector3(3.05, 1.25, 2.2), "parts": ["tent_half"]},
	"05_tent_length": {"half": Vector3(3.05, 1.35, 2.35), "parts": ["tent_length"]},
	"05_tent": {"half": Vector3(3.4, 1.35, 2.5), "parts": ["tent_up"]},
}
