extends RefCounted
## Descriptor for a-house-for-two@2. Fields: content/chapters/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"key": "a-house-for-two@2",
	"family": "cooperative",
	"definition": ["res://core/cooperative/a_house_for_two_v2_catalog.gd", "definition"],
	"world": "res://presentation/house_world.gd",
	"scene": "res://a_house_for_two_v2.tscn",
	"local_path": "user://a-house-for-two-journey-v2.json",
	"copy": {
		"summary": PlayerCopy.HOUSE_SUMMARY,
		"completion": PlayerCopy.HOUSE_COMPLETION,
	},
	"letter": {"stamp": "house", "address": [PlayerCopy.LETTER_NEW_HOUSE, PlayerCopy.LETTER_NEW_HOUSE_LINE],
		"postmark": PlayerCopy.LETTER_POST_HOUSE, "signoff": PlayerCopy.LETTER_BACK_IN_A_BIT},
	"thumbnail": "res://assets/paid_levels/a-house-for-two.png",
	"dressing": "res://content/dressing/a_house_for_two_v2.gd",
	"story": "res://content/story/a_house_for_two.gd",
	"beds": ["layer_a_house_for_two"],
	"keepsakes": [
		{"stage_id": "open-the-house", "title": "Open the House"},
		{"stage_id": "the-room-below", "title": "The Room Below"},
	],
	# The chapter's keepsake on Home (presentation/keepsakes/).
	"home_keepsake": {
		"builder": "res://presentation/keepsakes/little_house.gd",
		"island": "journey_left",
		"slot": [-0.8, -4.0],
		"copy": {
			"name": PlayerCopy.KEEPSAKE_HOUSE_NAME,
			"action": PlayerCopy.KEEPSAKE_HOUSE_ACTION,
			"together": PlayerCopy.KEEPSAKE_HOUSE_TOGETHER,
			"hard": PlayerCopy.KEEPSAKE_HOUSE_HARD,
			"top": PlayerCopy.KEEPSAKE_HOUSE_TOP,
		},
		"sounds": {"base": "bolt_drawn", "together": "seed_caught", "hard": "bolt_shot", "top": "garden_opened"},
	},
	"server": {"flag": "A_HOUSE_FOR_TWO_V2_CHAPTER_ENABLED", "max_branches": 7},
}
