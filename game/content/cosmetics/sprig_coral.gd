extends RefCounted
## Descriptor for the Coral sprig cosmetic (the Orchard, bought with Fruits). Fields: content/cosmetics/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"id": "sprig_coral",
	"code": 15,
	"slot": "leaf",
	"tier": "sprig",
	"set": "orchard",
	"name": PlayerCopy.COSMETIC_SPRIG_CORAL,
	"art": "res://presentation/pip_wear/model_wear.gd",
}
