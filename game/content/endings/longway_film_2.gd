extends RefCounted
## A short film of Long Way Home (services/ending_scene.gd): the level's opening, with its talk. The view fades to where the
## level starts the pips. Points are metres from the story file's "longway_islet".
const BITS := "res://assets/models/story_bits.glb"
const DUSK := "2a2350"
const IN_LEFT := [-0.34, -0.27, 1.07]
const IN_RIGHT := [0.34, -0.27, 1.07]
const OUT_LEFT := [-0.8, 0.0, 2.05]
const OUT_RIGHT := [0.1, 0.0, 2.05]
## Far off the way the camera looks from, so whoever faces it shows its face.
const LENS := [3.0, 0.0, 11.0]

const DATA := {
	"film": true,
	"origin": "longway_islet",
	"cast": {"fallback": "me"},
	"props": {
		"card": {"shape": "model", "model": BITS, "part": "card", "colors": {"paper": "f4ecd8", "ink": "6a4bb5"}, "on": "other", "at": [0.17, 0.2, -0.27], "rot": [0, 120, 0], "scale": 1.3},
	},
	# They sit in it.
	"touches": [["pips", "hedge"], ["pips", "bank"]],
	"steps": [
		{"do": "tint", "color": "000000", "alpha": 1.0, "time": 0.0},
		{"do": "move", "who": "carrier", "to": IN_LEFT, "time": 0.0, "carried": true},
		{"do": "move", "who": "other", "to": IN_RIGHT, "time": 0.0, "carried": true},
		{"do": "face", "who": "carrier", "toward": LENS},
		{"do": "face", "who": "other", "toward": LENS},
		{"do": "camera", "at": [0.0, 0.62, 1.0], "size": 3.0, "time": 0.0},
		{"do": "wait", "time": 0.2},
		{"do": "tint", "color": DUSK, "alpha": 0.3, "time": 0.9},
		{"do": "wait", "time": 0.5},
		{"do": "pose", "who": "carrier", "hop": 0.05, "for": 0.3},
		{"do": "wait", "time": 0.4},
		{"do": "pose", "who": "other", "hop": 0.05, "for": 0.3},
		{"do": "wait", "time": 0.9},
		{"do": "pose", "who": "carrier", "face": "surprised", "hop": 0.12, "for": 0.5},
		{"do": "wait", "time": 0.5},
		{"do": "pose", "who": "other", "face": "surprised", "hop": 0.12, "for": 0.5},
		{"do": "wait", "time": 0.8},
		{"do": "sound", "cue": "ending_puff"},
		{"do": "move", "who": "carrier", "to": OUT_LEFT, "time": 0.6, "arc": 0.75, "carried": true},
		{"do": "move", "who": "other", "to": OUT_RIGHT, "time": 0.6, "arc": 0.75, "carried": true},
		{"do": "camera", "at": [-0.35, 0.55, 1.5], "size": 2.8, "time": 0.8},
		{"do": "wait", "time": 1.0},
		{"do": "talk", "id": "open"},
		{"do": "wait", "time": 0.4},
		{"do": "tint", "color": "000000", "alpha": 1.0, "time": 0.6},
		{"do": "wait", "time": 0.8},
		{"do": "move", "who": "carrier", "to": "home", "time": 0.0, "carried": true},
		{"do": "move", "who": "other", "to": "home", "time": 0.0, "carried": true},
		{"do": "camera", "home": true, "time": 0.0},
		{"do": "tint", "color": "000000", "alpha": 0.0, "time": 0.8},
		{"do": "wait", "time": 1.0},
	],
}
