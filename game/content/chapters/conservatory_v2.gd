extends RefCounted
## Descriptor for conservatory@2. Fields: content/chapters/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"key": "conservatory@2",
	"family": "journey",
	"definition": ["res://core/journey/conservatory_v2_catalog.gd", "definition"],
	"world": "res://presentation/conservatory_world.gd",
	"scene": "res://conservatory_v2.tscn",
	"local_path": "user://conservatory-journey-v2.json",
	"copy": {
		"title": PlayerCopy.CONSERVATORY_TITLE,
		"summary": PlayerCopy.CONSERVATORY_V2_SUMMARY,
		"completion": PlayerCopy.CONSERVATORY_COMPLETION,
	},
	"letter": {"stamp": "basket", "address": [PlayerCopy.LETTER_NEW_DECK, PlayerCopy.LETTER_NEW_DECK_LINE],
		"postmark": PlayerCopy.LETTER_POST_GARDEN, "signoff": PlayerCopy.LETTER_SEE_YOU_SOON},
	"stage_copy": {
		"a-light-above": {
			"title": PlayerCopy.CONSERVATORY_ABOVE_TITLE,
			"hint_a": PlayerCopy.CONSERVATORY_ABOVE_HINT_A,
			"hint_b": PlayerCopy.CONSERVATORY_ABOVE_HINT_B,
		},
		"the-way-light-returns": {
			"title": PlayerCopy.CONSERVATORY_RETURNS_TITLE,
			"hint_a": PlayerCopy.CONSERVATORY_RETURNS_HINT_A,
			"hint_b": PlayerCopy.CONSERVATORY_RETURNS_HINT_B,
		},
	},
	"thumbnail": "res://assets/paid_levels/conservatory.png",
	"dressing": "res://content/dressing/conservatory_v2.gd",
	"story": "res://content/story/conservatory.gd",
	"beds": [],
	"keepsakes": [
		{"stage_id": "a-light-above", "title": "A Light Above"},
		{"stage_id": "the-way-light-returns", "title": "The Way Light Returns"},
	],
	# The chapter's keepsake on Home (presentation/keepsakes/).
	"home_keepsake": {
		"builder": "res://presentation/keepsakes/glasshouse.gd",
		"island": "journey_left",
		"slot": [0.0, 1.0],
		"copy": {
			"name": PlayerCopy.KEEPSAKE_GLASSHOUSE_NAME,
			"action": PlayerCopy.KEEPSAKE_GLASSHOUSE_ACTION,
			"together": PlayerCopy.KEEPSAKE_GLASSHOUSE_TOGETHER,
			"hard": PlayerCopy.KEEPSAKE_GLASSHOUSE_HARD,
			"top": PlayerCopy.KEEPSAKE_GLASSHOUSE_TOP,
		},
		"sounds": {"base": "island_bloomed", "together": "item_down_glass_1", "hard": "garden_opened", "top": "receivers_joined"},
	},
	"server": {"flag": "CONSERVATORY_V2_CHAPTER_ENABLED", "max_branches": 7},
}
