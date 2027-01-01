extends RefCounted
## Descriptor for rolling-home@2. Fields: content/chapters/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"key": "rolling-home@2",
	"family": "cooperative",
	"definition": ["res://core/cooperative/rolling_home_v2_catalog.gd", "definition"],
	"world": "res://presentation/cooperative_world.gd",
	"scene": "res://rolling_home_v2.tscn",
	"local_path": "user://rolling-home-journey-v2.json",
	"copy": {
		"summary": PlayerCopy.COOPERATIVE_ROLLING_SUMMARY,
		"completion": PlayerCopy.COOPERATIVE_COMPLETION,
	},
	"letter": {"stamp": "bee", "address": [PlayerCopy.LETTER_LONG_WAY_ROUND, PlayerCopy.LETTER_LONG_WAY_ROUND_LINE],
		"postmark": PlayerCopy.LETTER_POST_MEADOW, "signoff": PlayerCopy.LETTER_SEE_YOU_SOON},
	"thumbnail": "res://assets/paid_levels/rolling-home.png",
	"dressing": "res://content/dressing/rolling_home.gd",
	"story": "res://content/story/rolling_home.gd",
	"beds": ["layer_rolling_home"],
	# The ball rolled home.
	"sound_cues": {"prop_fitted": "ball_home"},
	# A rope bridge has end posts, so the shore plate plugs into one by a short link; the
	# home bridge, which the shore one matched, takes the same look.
	"piece_styles": {"shore-middle": "rope", "far-home": "rope"},
	# The ball rolls home behind the last one.
	"goal_sides": {"home-bell": "right"},
	"keepsakes": [
		{"stage_id": "weight-of-a-friend", "title": "Weight of a Friend"},
		{"stage_id": "bring-it-home", "title": "Bring It Home"},
	],
	# The chapter's keepsake on Home (presentation/keepsakes/).
	"home_keepsake": {
		"builder": "res://presentation/keepsakes/rolling_rail.gd",
		"island": "journey_right",
		"slot": [-0.5, 3.05],
		"yaw": 0.0,
		"copy": {
			"name": PlayerCopy.KEEPSAKE_ROLLING_RAIL_NAME,
			"action": PlayerCopy.KEEPSAKE_ROLLING_RAIL_ACTION,
			"together": PlayerCopy.KEEPSAKE_ROLLING_RAIL_TOGETHER,
			"hard": PlayerCopy.KEEPSAKE_ROLLING_RAIL_HARD,
			"top": PlayerCopy.KEEPSAKE_ROLLING_RAIL_TOP,
		},
		"sounds": {"base": "ball_home", "together": "seed_landed", "hard": "switch_set", "top": "noise_wheelbarrow_one"},
	},
	"server": {"flag": "ROLLING_HOME_V2_CHAPTER_ENABLED", "max_branches": 7},
}
