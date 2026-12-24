extends RefCounted
## Descriptor for the Sky sprig cosmetic (the Orchard, bought with Fruits). Fields: content/cosmetics/index.gd.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const DATA := {
	"id": "sprig_sky",
	"code": 18,
	"slot": "leaf",
	"tier": "sprig",
	"set": "orchard",
	"name": PlayerCopy.COSMETIC_SPRIG_SKY,
	"art": "res://presentation/pip_wear/model_wear.gd",
}
