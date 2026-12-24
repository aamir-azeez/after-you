extends RefCounted
## Open Wide's own things (content/space/level_03.gd), all cut out of paper (presentation/kit/paper_art.gd), so there is no model file.
## content/space/sets.gd says what a row's fields mean, presentation/kit/space_set.gd how its parts move.
const MODEL := ""
const COLORS := {}
const KINDS := {
	"03_lolly": {"half": Vector3(0.36, 0.36, 1.30), "tint": "paper", "solid": [[0, 0, 9, 95], [0, 0, 30, 130, 1]], "parts": [{"paper": "lolly_stick", "across": true}, {"paper": "lolly_head", "at": [0, 0.98, 0], "how": {"move": "spin", "rate": 0.12, "near": 0.9, "again": 2.5}}]},
	"03_sweet": {"half": Vector3(0.37, 0.37, 0.34), "tint": "paper", "solid": [], "parts": [{"paper": "sweet", "across": true, "how": {"move": "hop", "reach": 0.35, "near": 0.75, "again": 3.5}}]},
	"03_mouthwash": {"half": Vector3(0.26, 0.26, 0.92), "solid": [[0, 0, 24, 90]], "parts": [{"paper": "mouthwash", "across": true, "how": {"move": "squash", "angle": 0.16, "near": 0.8, "again": 1.6}}]},
	"03_apple_core": {"half": Vector3(0.22, 0.22, 0.56), "solid": [[0, 0, 19, 45]], "parts": [{"paper": "apple_core", "across": true, "how": {"move": "sway", "angle": 0.05, "rate": 1.1, "near": 0.8, "again": 2.0}}]},
	"03_no_biting": {"half": Vector3(0.33, 0.1, 1.32), "solid": [[0, 0, 8, 80]], "parts": [{"paper": "no_biting", "how": {"move": "sway", "angle": 0.03, "rate": 1.0, "near": 0.9, "again": 2.0}}]},
	# A tube lying about: walk by and a stripe of toothpaste jumps out of it.
	"03_tube": {"half": Vector3(0.62, 0.20, 0.36), "tint": "paper", "solid": [], "parts": [{"paper": "tube"}, {"paper": "paste", "at": [0.46, 0.05, 0.02], "how": {"move": "hop", "reach": 0.30, "near": 0.8, "again": 2.2}}]},
	# The gap the tooth came out of.
	"03_gum": {"half": Vector3(0.42, 0.42, 0.16), "solid": [], "parts": [{"paper": "gum", "across": true}]},
	"03_tooth": {"half": Vector3(0.38, 0.38, 0.99), "solid": [], "item": {"material": "wood", "foot": [0.34, 0.34]}, "parts": [{"paper": "loose_tooth", "size": 1.7, "across": true}]},
	"03_rinse_cup": {"half": Vector3(0.32, 0.32, 1.3), "solid": [], "goal": {"back": 0.8, "sign": 1.75}, "parts": [{"paper": "brush_a", "size": 1.45, "at": [-0.09, 0.14, -0.03]}, {"paper": "brush_b", "size": 1.45, "at": [0.10, 0.14, 0.03]}, {"paper": "cup", "size": 1.45, "across": true}]},
	# Far off behind it all.
	"03_dentures": {"half": Vector3(1.62, 0.1, 2.7), "tint": "paper", "solid": [], "parts": [{"paper": "dentures", "at": [0, 1.3, 0]}]},
	"03_cloud": {"half": Vector3(0.85, 0.1, 0.7), "tint": "paper", "solid": [], "parts": [{"paper": "cloud"}]},
}
