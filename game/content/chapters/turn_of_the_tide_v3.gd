extends RefCounted
## Descriptor for turn-of-the-tide@3. Fields: content/chapters/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"key": "turn-of-the-tide@3",
	"family": "journey",
	"definition": ["res://core/journey/turn_of_the_tide_v3_catalog.gd", "definition"],
	"world": "res://presentation/tide_world.gd",
	"scene": "res://turn_of_the_tide_v3.tscn",
	"stair_gates": false,
	"local_path": "user://turn-of-the-tide-journey-v3.json",
	"prewarm_world": true,
	"copy": {
		"title": PlayerCopy.TURN_OF_THE_TIDE_TITLE,
		"summary": PlayerCopy.TURN_OF_THE_TIDE_V3_SUMMARY,
		"completion": PlayerCopy.TURN_OF_THE_TIDE_COMPLETION,
	},
	"letter": {"stamp": "boat", "address": [PlayerCopy.LETTER_OLD_BOAT, PlayerCopy.LETTER_OLD_BOAT_LINE],
		"postmark": PlayerCopy.LETTER_POST_HARBOUR, "signoff": PlayerCopy.LETTER_WRITE_BACK_SOON},
	"stage_copy": {
		"set-the-tide": {
			"title": PlayerCopy.TURN_OF_THE_TIDE_SET_TITLE,
			"hint_a": PlayerCopy.TURN_OF_THE_TIDE_SET_HINT_A,
			# Open turns have no bell to ring, so the later turns show no free line; the goal's beacon marks the place. Ask
			# Elder still has the story's steps for them.
			"hint_b": "",
			"ask_b": PlayerCopy.TURN_OF_THE_TIDE_SET_HINT_B,
		},
		"slack-water": {
			"title": PlayerCopy.TURN_OF_THE_TIDE_SLACK_TITLE,
			"hint_a": PlayerCopy.TURN_OF_THE_TIDE_SLACK_HINT_A,
			"goal_a": PlayerCopy.TURN_OF_THE_TIDE_SLACK_GOAL_A,
			"hint_b": PlayerCopy.TURN_OF_THE_TIDE_V2_SLACK_HINT_B,
		},
	},
	"thumbnail": "res://assets/chapter_thumbnails/turn-of-the-tide.png",
	"store_picture": "res://assets/paid_levels/turn-of-the-tide.png",
	"dressing": "res://content/dressing/turn_of_the_tide_v3.gd",
	"story": "res://content/story/turn_of_the_tide.gd",
	"water": "res://content/water/turn_of_the_tide_v3.gd",
	"water_levels": {"tide": ["low", "half", "high"], "basin": ["shut", "low", "half", "high"], "chamber": ["low", "half", "high"]},
	"beds": ["water_near", "shore"],
	# The winch reads as the slipway it moves.
	"selector_names": {"winch": {"stowed": PlayerCopy.TURN_OF_THE_TIDE_WINCH_STOWED, "slip": PlayerCopy.TURN_OF_THE_TIDE_WINCH_SLIP}},
	# The chains wind onto hand winches, each chained to what it hauls (the sluice's
	# to its sluice gate), and the bars are sliding bolts (the stone bar bolts the
	# stones from the rock); the button says what the pip pulls. The three water
	# wheels are valves the pip turns.
	# The chains, bars and water wheels are machines, and the mole's goal is its
	# harbour lantern; every other piece takes the dressing's pick.
	"piece_styles": {"winch": "rope_wheel", "boom-chain": "winch", "punt-chain": "winch", "gangway": "winch", "sluice": "winch", "gate-bar": "bolt", "sea-bar": "bolt", "stone-bar": "bolt", "tide": "valve", "basin": "valve", "chamber": "valve",
		"harbour-lantern": "harbour_lantern"},
	"lever_actions": {"gangway": PlayerCopy.TURN_OF_THE_TIDE_PULL_CHAIN, "boom-chain": PlayerCopy.TURN_OF_THE_TIDE_PULL_CHAIN, "punt-chain": PlayerCopy.TURN_OF_THE_TIDE_PULL_CHAIN, "gate-bar": PlayerCopy.TURN_OF_THE_TIDE_PULL_BAR, "sea-bar": PlayerCopy.TURN_OF_THE_TIDE_PULL_BAR, "stone-bar": PlayerCopy.TURN_OF_THE_TIDE_PULL_BAR, "sluice": PlayerCopy.TURN_OF_THE_TIDE_PULL_CHAIN},
	# Full Journey, played last in it; its published definitions stay free.
	"full_journey": true,
	"keepsakes": [
		{"stage_id": "set-the-tide", "title": "Set the Tide"},
		{"stage_id": "slack-water", "title": "Slack Water"},
	],
	# The chapter's keepsake on Home (presentation/keepsakes/).
	"home_keepsake": {
		"builder": "res://presentation/keepsakes/slipway.gd",
		"island": "tide",
		"slot": [-0.6, 0.8],
		"copy": {
			"name": PlayerCopy.KEEPSAKE_SLIPWAY_NAME,
			"action": PlayerCopy.KEEPSAKE_SLIPWAY_ACTION,
			"together": PlayerCopy.KEEPSAKE_SLIPWAY_TOGETHER,
			"hard": PlayerCopy.KEEPSAKE_SLIPWAY_HARD,
			"top": PlayerCopy.KEEPSAKE_SLIPWAY_TOP,
		},
		"sounds": {"base": "winch_wound", "hard": "rope_creak", "top": "receivers_joined", "together": "water_fall"},
	},
	"server": {"flag": "TURN_OF_THE_TIDE_V3_CHAPTER_ENABLED", "max_branches": 7},
}
