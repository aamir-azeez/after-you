extends RefCounted
## Blender-kit looks for the hats and leaves (models/hats_v2.py, leaves_v2.py),
## kept beside the code-built ones until the owner picks per item. An item
## listed in LOOKS is drawn by presentation/pip_wear/model_wear.gd instead of
## its descriptor's art, unless KEEP_OLD names it. Picking old for an item is
## one line in KEEP_OLD; once every item is picked, the loser's code goes.
## Pure data: colours are hex strings, painted onto the part's slots.
const ART := "res://presentation/pip_wear/model_wear.gd"
const HATS := "res://assets/models/hats_v2.glb"
const LEAVES := "res://assets/models/leaves_v2.glb"

const EFFECT := "res://presentation/pip_wear/model_glow.gd"

## Items that keep their code-built look.
const KEEP_OLD: Array[String] = ["apple_hood", "blueberry_hood", "glass_house", "wave_cap", "wool_cap", "twin_sprout", "lantern", "top_ten_ribbon"]

## "old" or "new" overrides everything (captures and tests); "" follows KEEP_OLD.
static var force := ""

## Item id -> {"model", "part", "colors": {slot: hex}}. Filled by the looks files below.
const LOOKS := {
	"daisy": {"model": HATS, "part": "hat_daisy", "colors": {"daisy_petal": "fffaf0", "daisy_heart": "f2b54e", "daisy_sepal": "86a965"}, "seed_lift": 0.02},
	"seashell": {"model": HATS, "part": "hat_seashell", "colors": {"shell_rib": "ea8a76", "shell_light": "f3a690", "shell_hinge": "d66b58"}},
	"straw_hat": {"model": HATS, "part": "hat_straw_hat", "colors": {"straw": "e9cd8c", "straw_band": "e57668", "straw_tail": "e48f84"}, "seed_lift": 0.05},
	"paper_boat": {"model": HATS, "part": "hat_paper_boat", "colors": {"paper": "eee9d4", "paper_fold": "cb8967", "paper_ink": "193d39"}, "seed_lift": 0.2},
	"rain_cap": {"model": HATS, "part": "hat_rain_cap", "colors": {"rain": "93c5d3", "rain_trim": "e8e9d7", "rain_under": "547f91"}, "seed_lift": 0.085},
	"wool_cap": {"model": HATS, "part": "hat_wool_cap", "colors": {"wool_band": "6f607b", "wool": "82728e", "wool_cuff": "c5aeb8", "wool_pom": "e1ccd5"}, "seed_lift": 0.2},
	"mushroom": {"model": HATS, "part": "hat_mushroom", "colors": {"cap_red": "cf4b3c", "cap_spot": "fff3dc"}, "seed_lift": 0.11},
	"flower_pot": {"model": HATS, "part": "hat_flower_pot", "colors": {"pot": "c68160", "pot_rim": "e7b58c", "pot_dark": "2a1f1a", "pot_sprout": "7fb05a"}, "seed_lift": 0.16},
	"tea_cup": {"model": HATS, "part": "hat_tea_cup", "colors": {"cup_clay": "b6967a", "cup": "eee9d4", "cup_mint": "95c0b7", "cup_tea": "8a5a3a"}, "seed_lift": 0.185},
	"glass_house": {"model": HATS, "part": "hat_glass_house", "colors": {"gh_frame": "eee9d4", "gh_glass": "9fd8c4", "gh_soil": "6b5240", "gh_leaf": "6f9f55", "gh_petal": "e8ad9b"}, "seed_lift": 0.225},
	"lantern": {"model": HATS, "part": "hat_lantern", "colors": {"lan_stalk": "5e9e45", "lan_leaf": "74b055", "lan_paper": {"color": "f7a24e", "glow": "f08a32", "energy": 1.0}, "lan_cap": "c4573f", "lan_rib": "d9893e"}, "effect": EFFECT},
	"lighthouse_lamp": {"model": HATS, "part": "hat_lighthouse_lamp", "colors": {"lh_white": "f0eadb", "lh_slate": "536979", "lh_brass": "b09e78", "lh_light": {"color": "ffd98a", "glow": "ffd98a", "energy": 1.7}, "lh_roof": "c4ad7c"}, "effect": EFFECT},
	"wave_cap": {"model": HATS, "part": "hat_wave_cap", "colors": {"wave_blue": "6797a5", "wave_foam": "eee9d4"}, "seed_lift": 0.07},
	"top_ten_ribbon": {"model": HATS, "part": "hat_top_ten_ribbon", "colors": {"rib_blue": "4f7fc4", "rib_light": "6b95d3", "rib_gold": "e9b949"}},
	"blossom_crown": {"model": HATS, "part": "hat_blossom_crown", "colors": {"bl_vine": "7f9d5f", "bl_pink": "f6c3cf", "bl_heart": "f2b45f", "bl_white": "fbe1e6"}},
	"apple_hood": {"model": HATS, "part": "hat_apple_hood", "colors": {"hood_apple": "d9483f", "apple_stem": "7a5032", "apple_leaf": "7dbb52", "hood_apple_in": "a8342f"}, "seed_lift": 0.14, "hide_leaf": true},
	"blueberry_hood": {"model": HATS, "part": "hat_blueberry_hood", "colors": {"hood_blue": "3c4795", "berry_dark": "232a5e", "berry_dust": "98a2cf"}, "seed_lift": 0.1, "hide_leaf": true},
	"bud": {"model": LEAVES, "part": "leaf_bud", "colors": {"bud_stem": "7d9e5e", "bud_blade": "7d9e5e", "bud_sepal": "6f9250", "bud_pink": "e6a6ad"}},
	"feather": {"model": LEAVES, "part": "leaf_feather", "colors": {"fe_quill": "7fa6b3", "fe_vane": "9cc3cf", "fe_light": "bfdde4"}},
	"maple": {"model": LEAVES, "part": "leaf_maple", "colors": {"mp_stem": "8a6a48", "mp_leaf": "e8924a", "mp_vein": "c9702f"}},
	"twin_sprout": {"model": LEAVES, "part": "leaf_twin_sprout", "colors": {"tw_stem": "7d9e5e", "tw_leaf": "b4c97a"}},
	"warm_tip": {"model": LEAVES, "part": "leaf_warm_tip", "colors": {"wt_stem": "7d9e5e", "wt_drop": "e8963f", "wt_tip": "f7d7a0"}},
	"pond_bud": {"model": LEAVES, "part": "leaf_pond_bud", "colors": {"pb_stem": "6f9a5a", "pb_pad": "7a9b52", "pb_bud": "f5efe0"}},
	"apple_leaf": {"model": LEAVES, "part": "leaf_apple_leaf", "colors": {"ap_rib": "6f9a48", "ap_blade": "a2cf72"}, "seed_with_leaf": 0.0},
	"sprig_coral": {"model": LEAVES, "part": "leaf_sprig_coral", "colors": {"sp_coral": "f2a988", "sp_coral_rib": "f8c4ac"}},
	"sprig_plum": {"model": LEAVES, "part": "leaf_sprig_plum", "colors": {"sp_plum": "c98bc0", "sp_plum_rib": "dcaad4"}},
	"sprig_sun": {"model": LEAVES, "part": "leaf_sprig_sun", "colors": {"sp_sun": "e9c35a", "sp_sun_rib": "f3d985"}},
	"sprig_sky": {"model": LEAVES, "part": "leaf_sprig_sky", "colors": {"sp_sky": "8cc5d9", "sp_sky_rib": "b3dcea"}},
	"every_hard": {"model": LEAVES, "part": "leaf_every_hard", "colors": {"snow": "f6f9ff", "snow_blue": "d7e6f7"}, "add": true},
	"gold_leaf": {"model": LEAVES, "part": "leaf_gold_leaf", "colors": {"gold": "e9a823"}, "effect": EFFECT},
}

static func on(id: String) -> bool:
	if force == "old": return false
	if not LOOKS.has(id): return false
	return force == "new" or not KEEP_OLD.has(id)
