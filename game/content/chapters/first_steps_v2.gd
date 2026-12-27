extends RefCounted
## Descriptor for first-steps@2. Fields: content/chapters/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"key": "first-steps@2",
	"family": "journey",
	"definition": ["res://core/journey/first_steps_v2_catalog.gd", "definition"],
	"world": "res://presentation/journey_world.gd",
	"scene": "res://first_steps_v2.tscn",
	"local_path": "user://first-steps-journey-v2.json",
	"copy": {
		"title": PlayerCopy.FIRST_STEPS_TITLE,
		"summary": PlayerCopy.CHAPTER_REGISTRY_49A82D1B1B0C,
		"completion": PlayerCopy.FIRST_STEPS_COMPLETION,
	},
	"stage_copy": {
		"a-little-lift": {
			"title": PlayerCopy.FIRST_STEPS_LIFT_TITLE,
			"hint_a": PlayerCopy.FIRST_STEPS_LIFT_HINT_A,
			"hint_b": PlayerCopy.FIRST_STEPS_LIFT_HINT_B,
		},
		"a-place-to-grow": {
			"title": PlayerCopy.FIRST_STEPS_GROW_TITLE,
			"hint_a": PlayerCopy.FIRST_STEPS_GROW_HINT_A,
			"hint_b": PlayerCopy.FIRST_STEPS_GROW_HINT_B,
		},
	},
	"thumbnail": "res://assets/chapter_thumbnails/first-steps.png",
	"thumbnail_focus": 0.41,
	"dressing": "res://content/dressing/first_steps.gd",
	"story": "res://content/story/first_steps.gd",
	"beds": ["layer_first_steps"],
	# The loft spot is a crank with its own rope to the lift's tower; the loft bell keeps its bell, the garden's lamp is a low crest beside the
	# planter, the seed is the seed every world draws, resting on its stone
	# pedestal or in the garden planter (kit/pieces/socket.gd).
	"piece_styles": {"loft-winch": "crank", "loft-bell": "bell", "garden-lamp": "crest", "seed": "seed", "seed-pedestal": "pedestal", "garden": "planter"},
	"keepsakes": [
		{"stage_id": "a-little-lift", "title": "A Little Lift"},
		{"stage_id": "a-place-to-grow", "title": "A Place to Grow"},
	],
	# The chapter's keepsake on Home (presentation/keepsakes/).
	"home_keepsake": {
		"builder": "res://presentation/keepsakes/bell_arch.gd",
		"island": "right",
		"slot": [-1.8, -1.05],
		"yaw": PI / 2,
		"copy": {
			"name": PlayerCopy.KEEPSAKE_BELL_ARCH_NAME,
			"action": PlayerCopy.KEEPSAKE_BELL_ARCH_ACTION,
			"together": PlayerCopy.KEEPSAKE_BELL_ARCH_TOGETHER,
			"hard": PlayerCopy.KEEPSAKE_BELL_ARCH_HARD,
			"top": PlayerCopy.KEEPSAKE_BELL_ARCH_TOP,
		},
		"sounds": {"base": "bell_rung", "together": "lift_ready", "hard": "tower_bell", "top": "island_bloomed"},
	},
	"letter": {"stamp": "teacup", "address": [PlayerCopy.LETTER_COTTAGE, PlayerCopy.LETTER_COTTAGE_LINE],
		"postmark": PlayerCopy.LETTER_POST_MEADOW, "signoff": PlayerCopy.LETTER_SEE_YOU_SOON},
	"server": {"flag": "FIRST_STEPS_V2_CHAPTER_ENABLED", "max_branches": 7},
}
