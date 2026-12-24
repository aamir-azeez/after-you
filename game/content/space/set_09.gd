extends RefCounted
## Space level 9's own things, Wet Paint (content/space/sets.gd says how a set is read): the painters' wheel and cradles, the
## silo, the paint shed and the pigeon are drawn by presentation/kit/wet_paint.gd and kit/pieces/rim_wheel.gd from the same model.
const MODEL := "res://assets/models/space/09/wet_paint.glb"
const COLORS := {
	"yellow": Color("f7c844"), "aqua": Color("35b9b2"), "coral": Color("ef6b56"), "pink": Color("ff85b6"), "paint": Color("f7c844"),
	"tube": Color("b9c4d6"), "tube_dark": Color("8391ad"), "clamp": Color("f08a3c"), "tin": Color("e6ebf3"),
	"plank": Color("d9a566"), "plank_light": Color("ecc184"), "plank_dark": Color("a97642"), "cream": Color("fbf1dc"), "cream_dark": Color("e3d4b8"),
	"red": Color("d0503f"), "puff": Color("fff8ea"), "glass_blue": Color("8fd0ea"), "wall": Color("fbf8f1"), "hoop": Color("d9dce6"), "ladder": Color("9aa6bd"),
	"pigeon": Color("9aa5bd"), "pigeon_light": Color("ccd3e2"), "pigeon_dark": Color("6d7894"), "eye": Color("2c2f45"),
}
const BLOP := {"move": "squash", "near": 0.75, "again": 0.9}
const KINDS := {
	"09_wheel": {"half": Vector3(3.2, 0.4, 6.2), "parts": ["hoop"], "rim": {"cabin": "cradle", "hoop": "hoop", "radius": 3.0, "tint": "paint", "paints": ["yellow", "aqua", "coral", "pink"], "legs": "tube", "ties": "tube_dark", "feet": "clamp", "base": "plank_dark"}},
	"09_crate": {"half": Vector3(0.43, 0.43, 0.9), "parts": ["crate"], "solid": [[0, 0, 40, 90]]},
	"09_rack": {"half": Vector3(0.8, 0.14, 1.6), "parts": ["rack"], "goal": {"back": 0.86, "sign": 1.75}},
	"09_roller": {"half": Vector3(0.6, 0.3, 0.95), "parts": ["roller"], "item": {"material": "wood", "foot": [0.62, 0.3]}},
	"09_tins": {"half": Vector3(0.42, 0.28, 0.36), "parts": [{"part": "tins", "how": BLOP}], "solid": []},
	"09_tin": {"half": Vector3(0.21, 0.21, 0.34), "tint": "paint", "parts": [{"part": "tin_open", "how": BLOP}], "solid": []},
	"09_steps": {"half": Vector3(0.34, 0.42, 1.3), "parts": ["steps"], "solid": [[0, 0, 26, 129]]},
	"09_brush": {"half": Vector3(0.2, 0.1, 1.26), "tint": "paint", "parts": ["brush"], "solid": []},
	"09_splat": {"half": Vector3(0.5, 0.4, 0.02), "tint": "paint", "parts": ["splat"], "solid": [], "wet": 0.42},
}
