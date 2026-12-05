extends RefCounted
## Descriptor for long-way-home@3. Fields: content/chapters/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"key": "long-way-home@3",
	"family": "journey",
	"definition": ["res://core/journey/long_way_home_v3_catalog.gd", "definition"],
	"world": "res://presentation/long_way_home_world.gd",
	"scene": "res://long_way_home_v3.tscn",
	"local_path": "user://long-way-home-journey-v3.json",
	"copy": {
		"title": PlayerCopy.LONG_WAY_HOME_TITLE,
		"summary": PlayerCopy.LONG_WAY_HOME_V3_SUMMARY,
		"completion": PlayerCopy.LONG_WAY_HOME_COMPLETION,
	},
	"letter": {"stamp": "signpost", "address": [PlayerCopy.LETTER_WOODEN_PATH, PlayerCopy.LETTER_WOODEN_PATH_LINE],
		"postmark": PlayerCopy.LETTER_POST_LANE, "signoff": PlayerCopy.LETTER_WRITE_BACK_SOON},
	"stage_copy": {
		"the-path-you-leave": {
			"title": PlayerCopy.LONG_WAY_HOME_PATH_TITLE,
			"hint_a": PlayerCopy.LONG_WAY_HOME_PATH_HINT_A,
			"hint_b": PlayerCopy.LONG_WAY_HOME_PATH_HINT_B,
		},
		"a-place-beside-you": {
			"title": PlayerCopy.LONG_WAY_HOME_PLACE_TITLE,
			"hint_a": PlayerCopy.LONG_WAY_HOME_V2_PLACE_HINT_A,
			"hint_b": PlayerCopy.LONG_WAY_HOME_V2_PLACE_HINT_B,
		},
	},
	"thumbnail": "res://assets/paid_levels/long-way-home.png",
	"dressing": "res://content/dressing/long_way_home_v3.gd",
	# The window inside the house stands in a short plaster wall; the finale's
	# selectors are the hall lamp's post, the walk's gate arch and the porch
	# shutter beside their levers; the path and return switches and the bank and court gates are swing bridges.
	"piece_styles": {"second-window": "walled_window", "hall-lamp": "lamp_post", "walk-gate": "gate_arch", "porch-shutter": "shutter", "path-selector": "swing_bridge", "return-selector": "swing_bridge", "bank-gate": "swing_bridge", "court-gate": "swing_bridge"},
	"keepsakes": [
		{"stage_id": "the-path-you-leave", "title": "The Path You Leave"},
		{"stage_id": "a-place-beside-you", "title": "A Place Beside You"},
	],
	# The chapter's keepsake on Home (presentation/keepsakes/).
	"home_keepsake": {
		"builder": "res://presentation/keepsakes/crossroads.gd",
		"island": "journey_right",
		"slot": [-0.6, -0.6],
		"copy": {
			"name": PlayerCopy.KEEPSAKE_CROSSROADS_NAME,
			"action": PlayerCopy.KEEPSAKE_CROSSROADS_ACTION,
			"together": PlayerCopy.KEEPSAKE_CROSSROADS_TOGETHER,
			"hard": PlayerCopy.KEEPSAKE_CROSSROADS_HARD,
			"top": PlayerCopy.KEEPSAKE_CROSSROADS_TOP,
		},
		"sounds": {"base": "valve_turned", "together": "waypoint", "hard": "winch_wound", "top": "island_bloomed"},
	},
	"server": {"flag": "LONG_WAY_HOME_V3_CHAPTER_ENABLED", "max_branches": 7},
}
