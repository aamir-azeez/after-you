extends RefCounted
## Wet Paint's ending (services/ending_scene.gd has the format), space level 9. Its origin is the middle of the silo's roof edge
## (the dressing's "silo" anchor). The pips pick the roller up from its rack, an end each, hop over to the roof, look down and
## step off. They fall slowly down the front and the stripe follows them (presentation/kit/wet_paint.gd paints wherever a pip
## has been in front of the wall): over the ladder, over the pigeon. The view pulls out. The pigeon, pink now, sits there a
## while longer, then flies off and leaves a white pigeon in the stripe.
const MODEL := "res://assets/models/space/09/wet_paint.glb"
const ROLLER := {"pink": "ff85b6", "tube": "b9c4d6", "tube_dark": "8391ad", "red": "d0503f"}
## The top platform (0.8 m under the roof), the roof's flat edge, just off the wall, and the perch they land on.
const DECK_C := [3.05, -0.8, 7.65]
const DECK_O := [4.15, -0.8, 7.65]
const DECK_R := [3.6, -0.42, 7.72]
const ROOF_C := [-0.62, 0.0, 2.8]
const ROOF_O := [0.62, 0.0, 2.8]
const ROOF_R := [0.0, 0.38, 2.88]
const OFF_C := [-0.62, 0.12, 3.72]
const OFF_O := [0.62, 0.12, 3.72]
const OFF_R := [0.0, 0.42, 3.54]
const LAND_C := [-0.62, -6.4, 3.85]
const LAND_O := [0.62, -6.4, 3.85]
const LAND_R := [0.0, -6.1, 3.58]
const FALL := 4.2

const DATA := {
	"cast": {"holds": "roller", "fallback": "p0"},
	"origin": "silo",
	"props": {"roller": {"shape": "model", "model": MODEL, "part": "roller", "colors": ROLLER, "scale": 1.0, "at": [2.6, -0.55, 7.9]}},
	"steps": [
		{"do": "wait", "time": 0.7},
		{"do": "walk", "who": "carrier", "to": DECK_C, "hop": 0.1, "together": true},
		{"do": "walk", "who": "other", "to": DECK_O, "hop": 0.1},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "prop", "id": "roller", "to": DECK_R, "time": 0.45, "arc": 0.35, "ease": "back"},
		{"do": "face", "who": "carrier", "toward": ROOF_R}, {"do": "face", "who": "other", "toward": ROOF_R},
		{"do": "wait", "time": 0.7},
		# One long hop over to the roof, the roller between them.
		{"do": "camera", "frame": [DECK_O, ROOF_C, [0, 1.0, 2.8]], "margin": 0.9, "time": 1.5},
		{"do": "move", "who": "carrier", "to": ROOF_C, "time": 1.8, "arc": 1.3, "ease": "linear", "carried": true},
		{"do": "move", "who": "other", "to": ROOF_O, "time": 1.8, "arc": 1.3, "ease": "linear", "carried": true},
		{"do": "prop", "id": "roller", "to": ROOF_R, "time": 1.8, "arc": 1.3, "ease": "linear"},
		{"do": "wait", "time": 1.8},
		{"do": "sound", "cue": "ending_stamp"},
		{"do": "pose", "who": "carrier", "bump": 1.0}, {"do": "pose", "who": "other", "bump": 1.0},
		{"do": "face", "who": "carrier", "toward": [0, -6, 8]}, {"do": "face", "who": "other", "toward": [0, -6, 8]},
		{"do": "camera", "at": [0, -1.2, 3.2], "size": 6.0, "time": 1.0},
		{"do": "wait", "time": 0.8},
		{"do": "pose", "who": "other", "wobble": {"amp": 0.12, "rate": 3.0, "for": 0.8}},
		{"do": "face", "who": "carrier", "toward": "other"}, {"do": "face", "who": "other", "toward": "carrier"},
		{"do": "wait", "time": 0.9},
		{"do": "move", "who": "carrier", "to": OFF_C, "time": 0.5, "arc": 0.35, "carried": true},
		{"do": "move", "who": "other", "to": OFF_O, "time": 0.5, "arc": 0.35, "carried": true},
		{"do": "prop", "id": "roller", "to": OFF_R, "time": 0.5, "arc": 0.35},
		{"do": "wait", "time": 0.5},
		{"do": "sound", "cue": "ending_glug"},
		{"do": "pose", "who": "carrier", "face": "happy", "for": FALL}, {"do": "pose", "who": "other", "face": "happy", "for": FALL},
		{"do": "face", "who": "carrier", "toward": "other"}, {"do": "face", "who": "other", "toward": "carrier"},
		{"do": "camera", "at": [0, -5.2, 3.4], "size": 6.4, "time": FALL, "ease": "linear"},
		{"do": "move", "who": "carrier", "to": LAND_C, "time": FALL, "ease": "linear", "carried": true},
		{"do": "move", "who": "other", "to": LAND_O, "time": FALL, "ease": "linear", "carried": true},
		{"do": "prop", "id": "roller", "to": LAND_R, "time": FALL, "ease": "linear"},
		{"do": "wait", "time": FALL},
		{"do": "sound", "cue": "ending_stamp"}, {"do": "shake", "amount": 0.5, "for": 0.4},
		{"do": "pose", "who": "carrier", "bump": 1.0}, {"do": "pose", "who": "other", "bump": 1.0},
		{"do": "wait", "time": 0.5},
		# All of it at once: the stripe, and the one who never moved.
		{"do": "camera", "at": [0.4, -3.4, 3.4], "size": 11.5, "time": 1.6},
		{"do": "face", "who": "carrier", "toward": [0, -1, 3.2]}, {"do": "face", "who": "other", "toward": [0, -1, 3.2]},
		{"do": "wait", "time": 1.6},
		{"do": "pose", "who": "carrier", "cheer": 1.0}, {"do": "wait", "time": 0.25}, {"do": "pose", "who": "other", "cheer": 1.0},
		{"do": "wait", "time": 3.4},
		{"do": "camera", "home": true, "time": 1.2},
		{"do": "wait", "time": 1.2},
	],
}
