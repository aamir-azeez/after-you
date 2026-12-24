extends RefCounted
## The hats and leaves made with the Blender kit (models/hats_v2.py, leaves_v2.py): each item's model
## part, colours and fit. Their descriptors name presentation/pip_wear/model_wear.gd as art, which draws
## them from this table. Pure data: colours are hex strings, painted onto the part's slots.
const HATS := "res://assets/models/hats_v2.glb"
const LEAVES := "res://assets/models/leaves_v2.glb"

## Item id -> {"model", "part", "colors": {slot: hex}}, plus "seed_lift" (metres a carried seed rides
## higher under a hat) or "seed_with_leaf" (a leaf that carries the seed with it). "tint" names the slot a
## flat drawing of the item takes its colour from; "turn" (the part's turn on the head, radians, as
## hats_v2.py sets it) and "centre" (the slot at its middle) let a part be shown alone, facing front; "tail" (a slot) then hangs straight down.
const LOOKS := {
	"seashell": {"model": HATS, "part": "hat_seashell", "colors": {"shell_rib": "ea8a76", "shell_light": "f3a690", "shell_hinge": "d66b58"}},
	"tea_cup": {"model": HATS, "part": "hat_tea_cup", "colors": {"cup_clay": "b6967a", "cup": "eee9d4", "cup_mint": "95c0b7", "cup_tea": "8a5a3a"}, "seed_lift": 0.185},
	"top_ten_ribbon": {"model": HATS, "part": "hat_top_ten_ribbon", "colors": {"rib_blue": "4f7fc4", "rib_light": "6b95d3", "rib_gold": "e9b949", "rib_tail": "37609f"}, "turn": Vector3(-0.3, 0.12, -0.1), "centre": "rib_gold", "tail": "rib_tail"},
	"feather": {"model": LEAVES, "part": "leaf_feather", "colors": {"fe_quill": "7fa6b3", "fe_vane": "9cc3cf", "fe_light": "bfdde4"}},
	"maple": {"model": LEAVES, "part": "leaf_maple", "colors": {"mp_stem": "8a6a48", "mp_leaf": "e8924a", "mp_vein": "c9702f"}},
	"twin_sprout": {"model": LEAVES, "part": "leaf_twin_sprout", "colors": {"tw_stem": "7d9e5e", "tw_leaf": "b4c97a"}},
	"apple_leaf": {"model": LEAVES, "part": "leaf_apple_leaf", "colors": {"ap_rib": "6f9a48", "ap_blade": "a2cf72"}, "seed_with_leaf": 0.0},
	"sprig_coral": {"model": LEAVES, "part": "leaf_sprig_coral", "colors": {"sp_coral": "f2a988", "sp_coral_rib": "f8c4ac"}, "tint": "sp_coral"},
	"sprig_plum": {"model": LEAVES, "part": "leaf_sprig_plum", "colors": {"sp_plum": "c98bc0", "sp_plum_rib": "dcaad4"}, "tint": "sp_plum"},
	"sprig_sun": {"model": LEAVES, "part": "leaf_sprig_sun", "colors": {"sp_sun": "e9c35a", "sp_sun_rib": "f3d985"}, "tint": "sp_sun"},
	"sprig_sky": {"model": LEAVES, "part": "leaf_sprig_sky", "colors": {"sp_sky": "8cc5d9", "sp_sky_rib": "b3dcea"}, "tint": "sp_sky"},
}
