extends RefCounted
## Descriptor for sleeping-lighthouse@3. Fields: content/chapters/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"key": "sleeping-lighthouse@3",
	"family": "journey",
	"definition": ["res://core/journey/sleeping_lighthouse_v3_catalog.gd", "definition"],
	"world": "res://presentation/journey_world.gd",
	"scene": "res://sleeping_lighthouse_v3.tscn",
	"local_path": "user://sleeping-lighthouse-journey-v3.json",
	"copy": {
		"title": PlayerCopy.SLEEPING_LIGHTHOUSE_TITLE,
		"summary": PlayerCopy.LIGHTHOUSE_SUMMARY,
		"completion": PlayerCopy.LIGHTHOUSE_PREVIEW_7F3B08F42FED,
	},
	"stage_copy": {
		"borrowed-light": {
			"title": PlayerCopy.SLEEPING_LIGHTHOUSE_BORROWED_TITLE,
			"hint_a": PlayerCopy.SLEEPING_LIGHTHOUSE_BORROWED_HINT_A,
			"hint_b": PlayerCopy.SLEEPING_LIGHTHOUSE_BORROWED_HINT_B,
		},
		"missing-piece": {
			"title": PlayerCopy.SLEEPING_LIGHTHOUSE_MISSING_TITLE,
			"hint_a": PlayerCopy.SLEEPING_LIGHTHOUSE_MISSING_HINT_A,
			"hint_b": PlayerCopy.SLEEPING_LIGHTHOUSE_MISSING_HINT_B,
		},
		"two-promises": {
			"title": PlayerCopy.SLEEPING_LIGHTHOUSE_PROMISES_TITLE,
			"hint_a": PlayerCopy.SLEEPING_LIGHTHOUSE_PROMISES_HINT_A,
			"hint_b": PlayerCopy.SLEEPING_LIGHTHOUSE_PROMISES_HINT_B,
		},
		"after-the-first-bell": {
			"title": PlayerCopy.SLEEPING_LIGHTHOUSE_BELL_TITLE,
			"hint_a": PlayerCopy.SLEEPING_LIGHTHOUSE_BELL_HINT_A,
			"hint_b": PlayerCopy.SLEEPING_LIGHTHOUSE_BELL_HINT_B,
		},
		"what-carried-you": {
			"title": PlayerCopy.STAGE_CATALOG_7EF4E1C96BAC,
			"hint_a": PlayerCopy.SLEEPING_LIGHTHOUSE_CARRIED_HINT_A,
			"hint_b": PlayerCopy.SLEEPING_LIGHTHOUSE_CARRIED_HINT_B,
		},
		"a-welcome-left-on": {
			"title": PlayerCopy.SLEEPING_LIGHTHOUSE_WELCOME_TITLE,
			"hint_a": PlayerCopy.SLEEPING_LIGHTHOUSE_WELCOME_HINT_A,
			"hint_b": PlayerCopy.SLEEPING_LIGHTHOUSE_WELCOME_HINT_B,
		},
	},
	"thumbnail": "res://assets/paid_levels/sleeping-lighthouse.png",
	"dressing": "res://content/dressing/sleeping_lighthouse_v3.gd",
	"story": "res://content/story/sleeping_lighthouse.gd",
	"beds": ["water_far", "shore"],
	"reverb": "room",
	# The court and tower bells keep their bells, the crests where the light
	# ends are low crests, the lens is the Lighthouse's lens, resting on a stone
	# pedestal on the north isle and in a cradle wherever it lights a lamp.
	"piece_styles": {"court-bell": "bell", "tower-bell": "bell", "lens-crest": "crest", "promise-crest": "crest", "projector-crest": "crest", "keeper-step": "crest", "lens": "lens", "bellows": "bellows", "lens-crank": "lens_crank",
		"north-shelf": "keep_cradle", "court-cradle": "keep_cradle", "rest-perch": "keep_cradle", "tower-projector": "keep_cradle"},
	"keepsakes": [
		{"stage_id": "borrowed-light", "title": "Borrowed Light"},
		{"stage_id": "missing-piece", "title": "The Missing Piece"},
		{"stage_id": "two-promises", "title": "Two Promises"},
		{"stage_id": "after-the-first-bell", "title": "After the First Bell"},
		{"stage_id": "what-carried-you", "title": "What Carried You Can Come With You"},
		{"stage_id": "a-welcome-left-on", "title": "A Welcome, Left On"},
	],
	# The chapter's keepsake on Home (presentation/keepsakes/).
	"home_keepsake": {
		"builder": "res://presentation/keepsakes/lighthouse.gd",
		"island": "journey_left",
		"slot": [-1.6, 4.4],
		"copy": {
			"name": PlayerCopy.KEEPSAKE_LIGHTHOUSE_NAME,
			"action": PlayerCopy.KEEPSAKE_LIGHTHOUSE_ACTION,
			"held_action": PlayerCopy.KEEPSAKE_LIGHTHOUSE_HELD_ACTION,
			"together": PlayerCopy.KEEPSAKE_LIGHTHOUSE_TOGETHER,
			"hard": PlayerCopy.KEEPSAKE_LIGHTHOUSE_HARD,
			"top": PlayerCopy.KEEPSAKE_LIGHTHOUSE_TOP,
		},
		"sounds": {"base": "garden_opened", "together": "waypoint", "hard": "tower_bell", "top": "island_bloomed"},
	},
	"letter": {"stamp": "lighthouse", "address": [PlayerCopy.LETTER_LIGHTHOUSE, PlayerCopy.LETTER_LIGHTHOUSE_LINE],
		"postmark": PlayerCopy.LETTER_POST_HARBOUR, "signoff": PlayerCopy.LETTER_SEE_YOU_SOON},
	"ending": "sleeping_lighthouse",
	"leads_picker": true,
	"server": {"flag": "SLEEPING_LIGHTHOUSE_V3_CHAPTER_ENABLED", "max_branches": 7},
}
