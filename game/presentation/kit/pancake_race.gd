extends RefCounted
## The pancake race's one model (the private Blender kit's models/pancake_race.py) and its colours: the pancake a pip carries
## (pieces/carried_item.gd), its griddle and plate stands (pieces/socket.gd), the sprung pans (pieces/current.gd), the
## finish banner (pieces/goal.gd), the folding picnic table (pieces/fold_table.gd) and what stands along the lane (space_set.gd).
const MODEL := "res://assets/models/pancake_race.glb"
const COLORS := {
	"batter": Color("f6dda6"), "golden": Color("dc9a45"), "brown": Color("b9702c"), "iron": Color("4d4f5e"), "iron_light": Color("6d7082"), "spring": Color("d9b45a"),
	"red": Color("dd6a55"), "cream": Color("fff3dc"), "dark": Color("4a4060"), "wood": Color("c08f5f"), "wood_dark": Color("8d6644"), "butter": Color("ffe17d"),
	"butter_light": Color("fff0b0"), "syrup": Color("a4572b"), "rock": Color("c9c0d6"), "ember": {"color": Color("ffb35c"), "glow": Color("ff8a3c"), "energy": 0.9},
	"shell": Color("7fae6a"), "shell_dark": Color("5b8a55"), "skin": Color("d8c78c"), "snail": Color("f0c9a8"), "snail_shell": Color("c98ab0"),
	"snail_dark": Color("a96a95"), "eye": Color("3b3330"), "sack": Color("e8d6b4"), "blue": Color("6f9fd0"),
}
