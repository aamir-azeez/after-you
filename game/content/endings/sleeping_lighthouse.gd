extends RefCounted
## The Sleeping Lighthouse's ending (services/ending_scene.gd has the format).
## The two pips leave the doorstep where the last stage ended and walk to the
## gallery ladder, one beside the other, and climb it to the deck. Dusk deepens.
## The lantern room wakes and its beam lands on the harbour, the isle the lens was
## turned to, and stays there; the view follows it out, then the light builds and
## the pips cheer on the gallery. No bell. It plays at the lighthouse's foot
## (the dressing's "lighthouse_foot" anchor, the keep's centre on the ground).
## The keep is the lighthouse model the level stands (assets/models/lighthouse_keep.glb);
## here its lantern glass glows over the world's and the beam model lies on the harbour.
const KEEP := "res://assets/models/lighthouse_keep.glb"
const BEAM_MODEL := "res://assets/models/lighthouse_beam.glb"
## The lens's centre over the keep's foot and the gallery deck's top, metres.
const LAMP_Y := 2.7
const GALLERY_Y := 2.0
## The harbour's landing spot from the keep's foot, metres (the "home" receiver, the lens turned west):
## the beam leaves the lens at LAMP_Y, drops to the floor there and is as long as the way.
const HOME := [-24.98, 0.06, 3.71]
const HOME_YAW := 188.45
const HOME_PITCH := -6.2
const TOWARD_HOME := [0.0, HOME_YAW, HOME_PITCH]
## By the ladder up to the gallery, clear of its rails and of the crank up there.
const UP := [[-2.02, 0.0, 2.8], [-2.02, 0.0, 2.68], [-2.02, 1.97, 0.58], [-2.02, 2.0, 0.5], [-2.25, 2.0, -0.2]]

const DATA := {
	"cast": {"holds": "", "fallback": "p0"},
	"origin": "lighthouse_foot",
	"props": {
		"lamp": {"shape": "model", "model": KEEP, "part": "lantern_glass", "colors": {"glass": "ffe9a8"}, "alpha": 0.0, "glow": 3.2, "glow_color": "ffd36a", "at": [0.0, 0.0, 0.0]},
		"halo": {"shape": "cloud", "size": [1.2], "count": 9, "spread": [0.5, 0.5, 0.5], "color": "ffe6a0", "alpha": 0.0, "scale": 0.3, "at": [0.0, LAMP_Y, 0.0]},
		"beam": {"shape": "model", "model": BEAM_MODEL, "part": "beam_core", "colors": {"beam_core": "fff1c4"}, "alpha": 0.0, "glow": 1.4, "glow_color": "fff0b8", "scale": 1.8, "rot": TOWARD_HOME, "at": [0.0, LAMP_Y, 0.0]},
		"beam_soft": {"shape": "model", "model": BEAM_MODEL, "part": "beam_soft", "colors": {"beam_soft": "ffd894"}, "alpha": 0.0, "glow": 0.6, "glow_color": "ffd894", "scale": 1.8, "rot": TOWARD_HOME, "at": [0.0, LAMP_Y, 0.0]},
		"beam_flare": {"shape": "model", "model": BEAM_MODEL, "part": "beam_flare", "colors": {"beam_flare": "fff6dc"}, "alpha": 0.0, "glow": 2.0, "glow_color": "fff6dc", "scale": 1.8, "rot": TOWARD_HOME, "at": [0.0, LAMP_Y, 0.0]},
		"landing": {"shape": "ring", "size": [1.1], "at": HOME, "alpha": 0.0, "glow": 1.6, "shown": false},
	},
	"steps": [
		# Where the last turn ended: both by the doorstep, the lamp fed and the lens turned home. They look at each other.
		{"do": "camera", "frame": ["carrier", "other"], "margin": 2.2, "time": 1.0},
		{"do": "face", "who": "carrier", "toward": "other"},
		{"do": "face", "who": "other", "toward": "carrier"},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 1.0, "hop": 0.4, "cheer": true},
		{"do": "pose", "who": "other", "face": "joy", "for": 1.0, "hop": 0.4, "cheer": true},
		{"do": "wait", "time": 1.4},
		# Over to the ladder foot and up to the gallery, one after the other, the camera going with the first.
		{"do": "camera", "who": "carrier", "track": true, "size": 7.0, "time": 1.0},
		{"do": "walk", "who": "other", "to": [-3.1, 2.0, -1.4], "via": UP, "together": true},
		{"do": "walk", "who": "carrier", "to": [-2.4, 2.0, -0.9], "via": UP},
		{"do": "wait", "time": 1.2},
		{"do": "face", "who": "carrier", "toward": [-8.0, GALLERY_Y, 4.0]},
		{"do": "face", "who": "other", "toward": [-8.0, GALLERY_Y, 4.0]},
		{"do": "camera", "frame": ["carrier", "other", [0.0, LAMP_Y, 0.0]], "margin": 2.0, "time": 2.0},
		{"do": "tint", "color": "0c1636", "alpha": 0.4, "time": 2.4},
		{"do": "wait", "time": 2.2},
		# The lantern wakes: glass first, then the halo, a glow that grows.
		{"do": "sound", "cue": "ending_ignite"},
		{"do": "prop", "id": "lamp", "alpha": 1.0, "time": 1.2},
		{"do": "prop", "id": "halo", "alpha": 0.8, "scale": 1.4, "time": 1.6},
		{"do": "wait", "time": 1.6},
		# The beam finds the harbour and stays there; the view follows it out to the far isle.
		{"do": "sound", "cue": "ending_clear"},
		{"do": "prop", "id": "beam", "alpha": 0.5, "time": 1.2},
		{"do": "prop", "id": "beam_soft", "alpha": 0.2, "time": 1.2},
		{"do": "prop", "id": "beam_flare", "alpha": 0.7, "time": 1.2},
		{"do": "camera", "frame": [[0.0, LAMP_Y, 0.0], HOME], "margin": 3.0, "time": 3.0},
		{"do": "wait", "time": 1.6},
		{"do": "prop", "id": "landing", "show": true, "alpha": 1.0, "time": 1.2},
		{"do": "wait", "time": 2.2},
		# Then it builds: the light grows brighter along its whole way, the halo swells and the view shakes with it.
		{"do": "prop", "id": "beam", "alpha": 0.9, "time": 2.0},
		{"do": "prop", "id": "beam_soft", "alpha": 0.45, "time": 2.0},
		{"do": "prop", "id": "beam_flare", "alpha": 1.0, "time": 2.0},
		{"do": "prop", "id": "halo", "alpha": 1.0, "scale": 1.7, "time": 2.0},
		{"do": "tint", "color": "ffe9b0", "alpha": 0.14, "time": 2.0},
		{"do": "shake", "amount": 0.6, "for": 1.0, "hold": 0.5},
		{"do": "wait", "time": 2.4},
		# The last frame: both pips, cheering on the gallery under the lit lantern.
		{"do": "pose", "who": "carrier", "face": "joy", "for": 2.5, "hop": 0.3, "cheer": true},
		{"do": "pose", "who": "other", "face": "joy", "for": 2.5, "hop": 0.3, "cheer": true},
		{"do": "camera", "frame": ["carrier", "other", [0.0, LAMP_Y, 0.0]], "margin": 2.0, "time": 2.4},
		{"do": "wait", "time": 3.0},
	],
}
