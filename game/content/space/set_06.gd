extends RefCounted
## Front Half, Back Half's own models (content/space/sets.gd): backstage of a small theatre, and a pantomime horse in bits.
const MODEL := "res://assets/models/space/06/set.glb"
const COLORS := {
	"sack": Color("c9ab7c"), "sack_dark": Color("a5855a"), "plank": Color("b98f5f"), "timber": Color("8a6242"), "timber_dark": Color("5f4333"), "rope": Color("e6d2a2"), "rope_teal": Color("6fc0b4"), "brass": Color("d9ab52"),
	"curtain": Color("a83a3f"), "curtain_dark": Color("7c2834"), "curtain_lit": Color("d8604a"), "trunk": Color("4f7f86"), "trunk_b": Color("a5524a"), "strap": Color("7a5138"), "felt": Color("f1c65a"), "horse": Color("d3a06c"),
	"horse_light": Color("f0d6ae"), "mane": Color("c9523f"), "hoof": Color("57414a"), "patch_a": Color("6fb3a6"), "patch_b": Color("e79aa4"), "eye": Color("2f2630"), "puff": Color("fff6e6"), "hill": Color("8fc07a"),
	"hill_far": Color("a9d3a0"), "sky_a": Color("bfe0ea"), "sea": Color("4f8fb0"), "sea_light": Color("8cc7d6"), "palace": Color("f0c9cf"), "roof": Color("8a78b8"), "wet": Color("e85f6a"), "frame": Color("a9845c"),
	"tin": Color("a9b3c4"), "penguin": Color("3f4460"), "beak": Color("f0a552"), "bow": Color("d8504a"), "hat_a": Color("4a4f7c"), "hat_b": Color("e0a13e"), "hat_c": Color("5fa08c"), "cloth": Color("8e5b86"),
	"bulb": {"color": Color("ffe9b8"), "glow": Color("ffc870"), "energy": 1.1}, "leak": {"color": Color("ffd48a"), "glow": Color("ffb45a"), "energy": 1.5},
}
const SOFT := {"material": "cloth", "foot": [0.44, 0.38]}
const HAT := {"move": "hat", "sound": "item_down_cloth_1", "near": 0.62, "again": 9.0}
const DAVIT := [[0, 0, 7, 190]]
const STAND := [[-56, 0, 10, 142], [56, 0, 10, 142]]
const KINDS := {
	# The works: a bag to stand on, the post that holds its wheel, and each works' ropes, from the hall's front edge at its middle.
	"06_bag": {"half": Vector3(0.75, 0.75, 2.6), "parts": ["sandbag"], "lift": [1.5, 1.5], "hung": [1.42, 1.75]},
	"06_davit": {"half": Vector3(0.9, 1.02, 1.97), "parts": ["davit"], "solid": DAVIT},
	"06_davit_left": {"half": Vector3(0.9, 1.02, 1.97), "parts": [{"part": "davit", "flip": true}], "solid": DAVIT},
	"06_ropes_a": {"half": Vector3(3.6, 2.9, 4.2), "parts": ["rig_a"], "airy": true},
	"06_ropes_b": {"half": Vector3(3.6, 5.2, 6.9), "parts": ["rig_b"], "airy": true},
	"06_ropes_c": {"half": Vector3(3.6, 5.2, 6.9), "parts": ["rig_c"], "airy": true},
	# To climb.
	"06_trunk": {"half": Vector3(0.46, 0.56, 0.9), "parts": ["trunk"], "solid": [[0, 0, 48, 90]]},
	"06_trunk_tall": {"half": Vector3(0.46, 0.5, 1.8), "parts": ["trunk_tall"], "solid": [[0, 0, 48, 180]]},
	# To walk by and see what happens.
	"06_hats": {"half": Vector3(0.76, 0.4, 1.85), "solid": STAND, "parts": ["hat_stand", {"part": "hat_top", "at": [-0.36, 1.47, 0.12], "how": HAT}, {"part": "hat_crown", "at": [0, 1.47, 0.12], "how": HAT}, {"part": "hat_party", "at": [0.36, 1.47, 0.12], "how": HAT}]},
	"06_thunder": {"half": Vector3(0.68, 0.22, 1.67), "solid": [[-56, 0, 10, 160], [-28, 0, 8, 160], [0, 0, 8, 160], [28, 0, 8, 160], [56, 0, 10, 160]],
		"parts": ["thunder_frame", {"part": "thunder_sheet", "at": [0, 1.62, 0], "how": {"move": "sway", "sound": "barrier_rattle", "axis": "x", "angle": 0.09, "rate": 1.1, "near": 0.95, "again": 1.6}}]},
	"06_trunk_open": {"half": Vector3(0.42, 0.55, 1.05), "solid": [[0, 6, 38, 50], [-24, -42, 11, 105], [0, -42, 11, 105], [24, -42, 11, 105]], "parts": ["trunk_open", {"part": "penguin", "at": [0, 0.22, 0], "how": {"move": "duck", "sound": "ending_puff", "reach": 0.62, "near": 1.1, "again": 3.4}}]},
	"06_penguin": {"half": Vector3(0.26, 0.26, 0.68), "solid": [], "parts": [{"part": "penguin", "how": {"move": "hop", "sound": "ending_clear", "reach": 0.5, "near": 0.8, "again": 4.0}, "kids": {"WingR": {"part": "penguin_wing", "at": [0.19, 0.4, 0]}, "WingL": {"part": "penguin_wing", "at": [-0.19, 0.4, 0], "flip": true}}}]},
	"06_mirror": {"half": Vector3(0.5, 0.25, 1.27), "parts": ["mirror", "mirror_bulbs"], "solid": [[-32, 6, 18, 57], [0, 6, 18, 57], [32, 6, 18, 57], [-32, -10, 9, 126], [0, -10, 9, 126], [32, -10, 9, 126]]},
	# The house.
	"06_curtain": {"half": Vector3(18.0, 0.3, 6.4), "parts": ["curtain", "curtain_leak"]},
	"06_curtain_end": {"half": Vector3(18.0, 0.3, 6.4), "parts": ["curtain_end", "curtain_end_leak"]},
	"06_stalls": {"half": Vector3(4.6, 0.45, 1.35), "parts": [{"part": "stalls_front", "how": {"move": "bob", "reach": 0.05, "angle": 0.012, "rate": 5.0}}]},
	"06_stalls_back": {"half": Vector3(5.3, 2.46, 6.05), "parts": [{"part": "stalls_back", "at": [0, 0.75, -1.3], "how": {"move": "bob", "reach": 0.05, "angle": 0.012, "rate": 5.6, "phase": 0.7}}, {"part": "stalls_wall", "at": [0, 0, -2.4]}]},
	"06_wing": {"half": Vector3(0.85, 0.1, 3.5), "parts": ["wing"]},
	"06_rail": {"half": Vector3(0.74, 0.13, 0.61), "parts": ["rail"], "solid": [[-60, 0, 13, 60], [-36, 0, 6, 45], [-12, 0, 6, 45], [12, 0, 6, 45], [36, 0, 6, 45], [60, 0, 13, 60]]},
	"06_lights": {"half": Vector3(2.65, 0.09, 0.13), "parts": ["lights_mid", "lights_mid_bulbs"]},
	"06_lights_wide": {"half": Vector3(4.15, 0.09, 0.13), "parts": ["lights_low", "lights_low_bulbs"]},
	"06_hills": {"half": Vector3(2.76, 0.12, 7.8), "parts": ["scene_hills"]},
	"06_sea": {"half": Vector3(2.76, 0.12, 7.8), "parts": ["scene_sea"]},
	"06_palace": {"half": Vector3(2.76, 0.12, 7.8), "parts": ["scene_palace"]},
	# The horse, in bits, and the wooden one that wears whatever has come back so far.
	"06_tail": {"half": Vector3(0.22, 0.12, 0.52), "parts": ["horse_tail"], "item": SOFT},
	"06_back_legs": {"half": Vector3(0.22, 0.19, 0.48), "parts": ["horse_back"], "item": SOFT},
	"06_front_legs": {"half": Vector3(0.22, 0.19, 0.48), "parts": ["horse_front"], "item": SOFT},
	"06_head": {"half": Vector3(0.42, 0.18, 0.75), "parts": ["horse_head"], "item": {"material": "cloth", "foot": [0.5, 0.34]}},
	"06_rack": {"half": Vector3(1.0, 0.2, 1.35), "parts": ["rack"], "goal": {"back": 0.7, "sign": 1.75}},
	"06_rack_tail": {"half": Vector3(1.0, 0.2, 1.35), "parts": ["rack_tail"], "goal": {"back": 0.7, "sign": 1.75}},
	"06_rack_back": {"half": Vector3(1.0, 0.27, 1.35), "parts": ["rack_back"], "goal": {"back": 0.7, "sign": 1.75}},
}
