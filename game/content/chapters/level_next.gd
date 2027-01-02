extends RefCounted
## Descriptor for level-next@1. Fields: content/chapters/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"key": "level-next@1",
	"family": "journey",
	"definition": ["res://core/journey/level_next_catalog.gd", "definition"],
	"world": "res://presentation/level_next_world.gd",
	"scene": "res://level_next.tscn",
	"local_path": "user://level-next-journey-v1.json",
	"released": false,
	"dressing": "res://content/dressing/level_next.gd",
	"story": "res://content/story/level_next.gd",
	# The bag is set down at each goal in the same wicker rest it waits in.
	"piece_styles": {"wedge": "40_wedge", "deck-four": "none", "deck-five": "none",
		"three-goal-pedestal": "40_sack_rest", "four-goal-pedestal": "40_sack_rest", "five-goal-pedestal": "40_sack_rest"},
	# Sleeping Lighthouse is gone from the game; this level has its place, keepsake and hat.
	"replaces": {"level": "sleeping-lighthouse", "journal": "user://sleeping-lighthouse-journey-v3.json",
		"stages": ["borrowed-light", "missing-piece", "two-promises", "after-the-first-bell", "what-carried-you", "a-welcome-left-on"]},
	"store_button": PlayerCopy.LEVEL_NEXT_STORE_BUTTON,
	"copy": {
		"title": PlayerCopy.LEVEL_NEXT_TITLE,
		"summary": PlayerCopy.LEVEL_NEXT_SUMMARY,
		"completion": PlayerCopy.LEVEL_NEXT_COMPLETION,
	},
	"letter": {"stamp": "cart", "address": [PlayerCopy.LEVEL_NEXT_LETTER_PLACE, PlayerCopy.LEVEL_NEXT_LETTER_PLACE_LINE],
		"postmark": PlayerCopy.LEVEL_NEXT_LETTER_POSTMARK, "signoff": PlayerCopy.LETTER_SEE_YOU_SOON},
	"stage_copy": {
		"next-one": {
			"title": PlayerCopy.LEVEL_NEXT_STAGE_1_TITLE,
			"hint_a": PlayerCopy.LEVEL_NEXT_STAGE_1_HINT_A,
			"hint_b": PlayerCopy.LEVEL_NEXT_STAGE_1_HINT_B,
		},
		"next-two": {
			"title": PlayerCopy.LEVEL_NEXT_STAGE_2_TITLE,
			"hint_a": PlayerCopy.LEVEL_NEXT_STAGE_2_HINT_A,
			"hint_b": PlayerCopy.LEVEL_NEXT_STAGE_2_HINT_B,
		},
		"next-three": {
			"title": PlayerCopy.LEVEL_NEXT_STAGE_3_TITLE,
			"hint_a": PlayerCopy.LEVEL_NEXT_STAGE_3_HINT_A,
			"hint_b": PlayerCopy.LEVEL_NEXT_STAGE_3_HINT_B,
		},
		"next-four": {
			"title": PlayerCopy.LEVEL_NEXT_STAGE_4_TITLE,
			"hint_a": PlayerCopy.LEVEL_NEXT_STAGE_4_HINT_A,
			"hint_b": PlayerCopy.LEVEL_NEXT_STAGE_4_HINT_B,
		},
		"next-five": {
			"title": PlayerCopy.LEVEL_NEXT_STAGE_5_TITLE,
			"hint_a": PlayerCopy.LEVEL_NEXT_STAGE_5_HINT_A,
			"hint_b": PlayerCopy.LEVEL_NEXT_STAGE_5_HINT_B,
		},
	},
	"block_source": ["res://core/journey/level_next_catalog.gd", "source"],
	"thumbnail": "res://assets/chapter_thumbnails/level-next.png",
	"keepsakes": [
		{"stage_id": "next-one", "title": PlayerCopy.LEVEL_NEXT_STAGE_1_TITLE},
		{"stage_id": "next-two", "title": PlayerCopy.LEVEL_NEXT_STAGE_2_TITLE},
		{"stage_id": "next-three", "title": PlayerCopy.LEVEL_NEXT_STAGE_3_TITLE},
		{"stage_id": "next-four", "title": PlayerCopy.LEVEL_NEXT_STAGE_4_TITLE},
		{"stage_id": "next-five", "title": PlayerCopy.LEVEL_NEXT_STAGE_5_TITLE},
	],
	# The chapter's keepsake on Home (presentation/keepsakes/).
	"home_keepsake": {
		"builder": "res://presentation/keepsakes/level_next.gd",
		"island": "journey_left",
		"slot": [-1.6, 4.4],
		"copy": {
			"name": PlayerCopy.LEVEL_NEXT_KEEPSAKE_NAME,
			"action": PlayerCopy.LEVEL_NEXT_KEEPSAKE_ACTION,
			"together": PlayerCopy.LEVEL_NEXT_KEEPSAKE_TOGETHER,
			"hard": PlayerCopy.LEVEL_NEXT_KEEPSAKE_HARD,
			"top": PlayerCopy.LEVEL_NEXT_KEEPSAKE_TOP,
		},
		"sounds": {"base": "winch_wound", "together": "seed_caught", "hard": "seed_landed", "top": "island_bloomed"},
	},
	"server": {"flag": "LEVEL_NEXT_CHAPTER_ENABLED", "max_branches": 7},
}
