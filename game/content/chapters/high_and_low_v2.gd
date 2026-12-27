extends RefCounted
## Descriptor for high-and-low@2. Fields: content/chapters/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"key": "high-and-low@2",
	"family": "cooperative",
	"definition": ["res://core/cooperative/high_and_low_v2_catalog.gd", "definition"],
	"world": "res://presentation/cooperative_world.gd",
	"scene": "res://high_and_low_v2.tscn",
	"local_path": "user://high-and-low-journey-v2.json",
	"copy": {
		"summary": PlayerCopy.COOPERATIVE_HIGH_SUMMARY,
		"completion": PlayerCopy.COOPERATIVE_COMPLETION,
	},
	"letter": {"stamp": "daisy", "address": [PlayerCopy.LETTER_DECK, PlayerCopy.LETTER_DECK_LINE],
		"postmark": PlayerCopy.LETTER_POST_MEADOW, "signoff": PlayerCopy.LETTER_WRITE_BACK_SOON},
	"thumbnail": "res://assets/chapter_thumbnails/high-and-low.png",
	"dressing": "res://content/dressing/high_and_low_v2.gd",
	"story": "res://content/story/high_and_low.gd",
	"beds": ["layer_high_and_low"],
	"keepsakes": [
		{"stage_id": "upper-path", "title": "Upper Path"},
		{"stage_id": "down-and-around", "title": "Down and Around"},
	],
	# The chapter's keepsake on Home (presentation/keepsakes/).
	"home_keepsake": {
		"builder": "res://presentation/keepsakes/giant_steps.gd",
		"island": "tide",
		"slot": [-0.6, -2.8],
		"copy": {
			"name": PlayerCopy.KEEPSAKE_GIANT_STEPS_NAME,
			"action": PlayerCopy.KEEPSAKE_GIANT_STEPS_ACTION,
			"together": PlayerCopy.KEEPSAKE_GIANT_STEPS_TOGETHER,
			"hard": PlayerCopy.KEEPSAKE_GIANT_STEPS_HARD,
			"top": PlayerCopy.KEEPSAKE_GIANT_STEPS_TOP,
		},
		"sounds": {"base": "seed_thrown", "together": "seed_landed", "hard": "lever_pulled", "top": "receivers_joined"},
	},
	"server": {"flag": "HIGH_AND_LOW_V2_CHAPTER_ENABLED", "max_branches": 7},
}
