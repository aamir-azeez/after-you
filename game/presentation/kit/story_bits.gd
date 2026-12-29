extends RefCounted
## The shared set of small story props (assets/models/story_bits.glb): each part is one "story_bit" {model, part}, and
## these are the colours its slots start from, so a level places a part by name alone. A row's own colours go over them.
## A part stands on its own origin. model_faces goes on model_house's own spot; model_bell
## hangs (0.232, 0.218, -0.02) m from model_house's; model_ball turns about its middle and hill_picture* about
## theirs; a cup sits 0.022 m up on a saucer.
const MODEL := "res://assets/models/story_bits.glb"
## The parts a pip can sit on, for the one sit pose (spirit_idle.gd): "at" is the seat's top, far
## enough in front of the part's middle to be clear of a backrest, and "radius" how far on from there the seat ends, in the model's own metres.
const SEATS := {
	"chair": {"at": Vector3(0.0, 0.34, 0.13), "radius": 0.11},
	"gate_post": {"at": Vector3(0.0, 0.56, 0.02), "radius": 0.11},
}
## The snail (kit/snail.gd) on the wet pipsport's cover: where from that part's origin (m), its turn (degrees) and its size. Along the
## front edge, clear of the crest, the hole and any stamp, its foot flat on the cover's slope and its face to the front.
const SNAIL_AT := [0.0, 0.0813, 0.0785]
const SNAIL_ROT := [0.6, 3, 4]
const SNAIL_SIZE := 0.6
const COLORS := {
	"wood": Color("7d5e45"), "wood_light": Color("b08a62"), "wood_dark": Color("5e3f2a"), "china": Color("f4ead2"),
	"trim": Color("6f94b8"), "paper": Color("f4ecd8"), "ink": Color("6a4bb5"), "tin": Color("4d5a66"),
	"plaster": Color("efe2c4"), "roof": Color("b5654a"), "window": Color("4a3b36"), "soil": Color("6b5240"),
	"picture": Color("bfe0ea"), "hill": Color("6f9a5c"), "leaf": Color("7fa36a"), "leaf_dark": Color("5f8452"),
	"shell": Color("f0c9a8"), "stone": Color("c9b79a"), "stone_dark": Color("a3906f"), "orange": Color("f08c3a"),
	"teal": Color("3fa89c"), "stripe": Color("c4574a"), "brass": Color("d3a64f"), "glass": Color("bfe0ea"),
	"cabbage": Color("8fbd6c"), "snail": Color("e3c292"), "snail_shell": Color("b5654a"), "bag": Color("e2c79b"), "bag_in": Color("5f4630"),
	"bread": Color("e3bd7d"), "filling": Color("8fbd6c"), "cloth": Color("efe2c4"), "cheese": Color("f2c14e"),
	"sock": Color("9a9aa0"), "cactus": Color("6f9f62"), "cactus_flat": Color("c5dc8f"), "pot": Color("b97b5a"), "apple": Color("d9574a"),
	"silver": Color("cdd3da"), "pudding": Color("c98a52"), "cream": Color("fbf3df"), "book": Color("5a6b93"), "gold": Color("e2b25e"),
	"eye": Color("3b3330"), "frog": Color("7fa36a"), "frog_belly": Color("f4e8c4"),
}
