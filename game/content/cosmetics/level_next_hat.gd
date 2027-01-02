extends RefCounted
## Descriptor for the hat of level-next. Its id and code are the ones of the lamp it took over from, kept because wardrobes,
## outfits and rooms store them: whoever owned or wore that owns and wears this. Fields: content/cosmetics/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"id": "lighthouse_lamp",
	"code": 6,
	"slot": "hat",
	"tier": "special",
	"name": PlayerCopy.LEVEL_NEXT_HAT_NAME,
	"art": "res://presentation/pip_wear/level_next_hat.gd",
	"unlock": "level-next",
	## The leaf stands on the base, behind the arm.
	"leaf_mode": "sits_on_top",
	"leaf_max": "medium",
}
