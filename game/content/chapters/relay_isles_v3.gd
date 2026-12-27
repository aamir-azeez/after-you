extends RefCounted
## Descriptor for relay-isles@3. Fields: content/chapters/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"key": "relay-isles@3",
	"family": "journey",
	"definition": ["res://core/journey/relay_isles_v3_catalog.gd", "definition"],
	# The plates' and crank boards' looks and the rope deck come from the blocks
	# (content/blocks/defaults.gd).
	"block_source": ["res://core/journey/relay_isles_v3_catalog.gd", "source"],
	"world": "res://presentation/journey_world.gd",
	"scene": "res://relay_isles_v3.tscn",
	"local_path": "user://relay-isles-journey-v3.json",
	"copy": {
		"title": PlayerCopy.RELAY_ISLES_TITLE,
		"summary": PlayerCopy.CHAPTER_REGISTRY_F78F85CE3DE5,
		"completion": PlayerCopy.RELAY_ISLES_COMPLETION,
	},
	"stage_copy": {
		"relay": {
			"title": PlayerCopy.RELAY_ISLES_RELAY_TITLE,
			"hint_a": PlayerCopy.RELAY_ISLES_RELAY_HINT_A,
			"hint_b": PlayerCopy.RELAY_ISLES_RELAY_HINT_B,
		},
		"garden": {
			"title": PlayerCopy.RELAY_ISLES_GARDEN_TITLE,
			"hint_a": PlayerCopy.RELAY_ISLES_GARDEN_HINT_A,
			"hint_b": PlayerCopy.RELAY_ISLES_GARDEN_HINT_B,
		},
	},
	"thumbnail": "res://assets/chapter_thumbnails/relay-isles.png",
	# The garden crossing: the meadow shores, the plank relay isle and the
	# cottage garden.
	"dressing": "res://content/dressing/relay_isles.gd",
	"story": "res://content/story/relay_isles.gd",
	"beds": ["layer_relay_isles"],
	# The seed is the seed every world draws, its pedestal First Steps' stone drum,
	# its nest the relay socket and the garden a planter (kit/pieces/socket.gd).
	"piece_styles": {"seed": "seed", "seed-pedestal": "pedestal", "relay-socket": "nest", "garden": "planter", "west-relay": "rope"},
	"keepsakes": [
		{"stage_id": "relay", "title": "The Relay"},
		{"stage_id": "garden", "title": "The Garden"},
	],
	# The chapter's keepsake on Home (presentation/keepsakes/).
	"home_keepsake": {
		"builder": "res://presentation/keepsakes/relay_masts.gd",
		"island": "right",
		"slot": [0.2, 2.67],
		# Turned about, so its basket and first mast stand clear of the Bell
		# Arch and the pip walks straight on from the Home bridge.
		"yaw": PI,
		"copy": {
			"name": PlayerCopy.KEEPSAKE_RELAY_MASTS_NAME,
			"action": PlayerCopy.KEEPSAKE_RELAY_MASTS_ACTION,
			"together": PlayerCopy.KEEPSAKE_RELAY_MASTS_TOGETHER,
			"hard": PlayerCopy.KEEPSAKE_RELAY_MASTS_HARD,
			"top": PlayerCopy.KEEPSAKE_RELAY_MASTS_TOP,
		},
		"sounds": {"base": "handoff_offered", "together": "seed_caught", "hard": "switch_set", "top": "receivers_joined"},
	},
	"letter": {"stamp": "bench", "address": [PlayerCopy.LETTER_BENCH, PlayerCopy.LETTER_BENCH_LINE],
		"postmark": PlayerCopy.LETTER_POST_ISLAND, "signoff": PlayerCopy.LETTER_BACK_IN_A_BIT},
	"server": {"flag": "RELAY_ISLES_V3_CHAPTER_ENABLED", "max_branches": 7},
}
