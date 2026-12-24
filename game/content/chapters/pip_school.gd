extends RefCounted
## Descriptor for pip-school@1. Fields: content/chapters/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"key": "pip-school@1",
	"family": "journey",
	"definition": ["res://core/journey/pip_school_catalog.gd", "definition"],
	"world": "res://presentation/pip_school_world.gd",
	"scene": "res://pip_school.tscn",
	"local_path": "user://pip-school-journey-v1.json",
	"solo_only": true,
	"opens_game": true,
	"leads_picker": true,
	"turn_clock": false,
	"copy": {
		"title": PlayerCopy.PIP_SCHOOL_TITLE,
		"summary": PlayerCopy.PIP_SCHOOL_SUMMARY,
		"completion": PlayerCopy.PIP_SCHOOL_COMPLETION,
	},
	"letter": {"stamp": "teacup", "address": [PlayerCopy.PIP_SCHOOL_LETTER_PLACE, PlayerCopy.PIP_SCHOOL_LETTER_PLACE_LINE],
		"postmark": PlayerCopy.PIP_SCHOOL_LETTER_POSTMARK, "signoff": PlayerCopy.LETTER_SEE_YOU_SOON},
	"stage_copy": {
		"first-walk": {
			"title": PlayerCopy.PIP_SCHOOL_STAGE_1_TITLE,
			"hint_a": PlayerCopy.PIP_SCHOOL_STAGE_1_HINT_A,
			"hint_b": PlayerCopy.PIP_SCHOOL_STAGE_1_HINT_B,
		},
		"hold-the-plank": {
			"title": PlayerCopy.PIP_SCHOOL_STAGE_2_TITLE,
			"hint_a": PlayerCopy.PIP_SCHOOL_STAGE_2_HINT_A,
			"hint_b": PlayerCopy.PIP_SCHOOL_STAGE_2_HINT_B,
		},
		"hands-full": {
			"title": PlayerCopy.PIP_SCHOOL_STAGE_3_TITLE,
			"hint_a": PlayerCopy.PIP_SCHOOL_STAGE_3_HINT_A,
			"hint_b": PlayerCopy.PIP_SCHOOL_STAGE_3_HINT_B,
		},
		"the-school-bell": {
			"title": PlayerCopy.PIP_SCHOOL_STAGE_4_TITLE,
			"hint_a": PlayerCopy.PIP_SCHOOL_STAGE_4_HINT_A,
			"hint_b": PlayerCopy.PIP_SCHOOL_STAGE_4_HINT_B,
		},
	},
	# Elder Cane's words and when each is due (services/talk_cues.gd).
	"talk": "res://content/talk/pip_school.json",
	"block_source": ["res://core/journey/pip_school_catalog.gd", "source"],
	"dressing": "res://content/dressing/pip_school.gd",
	"water": "res://content/water/pip_school.gd",
	"ending": "pip_school",
	"piece_styles": {"stones": "stones", "stump": "stump", "bench": "bench", "far-ring-pedestal": "pedestal"},
	"thumbnail": "res://assets/chapter_thumbnails/pip-school.png",
	"keepsakes": [
		{"stage_id": "first-walk", "title": PlayerCopy.PIP_SCHOOL_STAGE_1_TITLE},
		{"stage_id": "hold-the-plank", "title": PlayerCopy.PIP_SCHOOL_STAGE_2_TITLE},
		{"stage_id": "hands-full", "title": PlayerCopy.PIP_SCHOOL_STAGE_3_TITLE},
		{"stage_id": "the-school-bell", "title": PlayerCopy.PIP_SCHOOL_STAGE_4_TITLE},
	],
	# The chapter's keepsake on Home (presentation/keepsakes/).
	"home_keepsake": {
		"builder": "res://presentation/keepsakes/pip_school.gd",
		"island": "tide",
		"slot": [1.75, 0.2],
		"copy": {
			"name": PlayerCopy.PIP_SCHOOL_KEEPSAKE_NAME,
			"action": PlayerCopy.PIP_SCHOOL_KEEPSAKE_ACTION,
		},
		"sounds": {"base": "school_bell"},
	},
	"server": {"flag": "PIP_SCHOOL_CHAPTER_ENABLED", "max_branches": 7},
}
