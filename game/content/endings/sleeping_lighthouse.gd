extends RefCounted
## The Sleeping Lighthouse's ending (services/ending_scene.gd has the format).
## The two pips leave the doorstep where the last stage ended and walk to the
## lighthouse's door, one after the other, and go in. Dusk deepens. The lantern
## room wakes, the pips step out on the gallery, and the beam sweeps round over
## the water, out past every isle. No bell. It plays at the lighthouse's foot
## (the dressing's "lighthouse_foot" anchor, the keep's centre on the ground).
## The keep is the lighthouse model the level stands (assets/models/lighthouse_keep.glb);
## here its lantern glass glows over the world's and the beam model turns on the lens.
const KEEP := "res://assets/models/lighthouse_keep.glb"
const BEAM_MODEL := "res://assets/models/lighthouse_beam.glb"
## The lens's centre over the keep's foot and the gallery deck's top, metres.
const LAMP_Y := 2.7
const GALLERY_Y := 2.0
## The beam starts pointing west, at the harbour the lens was turned to.
const WEST := [0.0, 180.0, 0.0]

const DATA := {
	"cast": {"holds": "", "fallback": "p0"},
	"origin": "lighthouse_foot",
	"props": {
		"lamp": {"shape": "model", "model": KEEP, "part": "lantern_glass", "colors": {"glass": "ffe9a8"}, "alpha": 0.0, "glow": 3.2, "glow_color": "ffd36a", "at": [0.0, 0.0, 0.0]},
		"halo": {"shape": "cloud", "size": [1.2], "count": 9, "spread": [0.5, 0.5, 0.5], "color": "ffe6a0", "alpha": 0.0, "scale": 0.3, "at": [0.0, LAMP_Y, 0.0]},
		"beam": {"shape": "model", "model": BEAM_MODEL, "part": "beam_core", "colors": {"beam_core": "fff1c4"}, "alpha": 0.0, "glow": 1.4, "glow_color": "fff0b8", "scale": 1.8, "rot": WEST, "at": [0.0, LAMP_Y, 0.0]},
		"beam_soft": {"shape": "model", "model": BEAM_MODEL, "part": "beam_soft", "colors": {"beam_soft": "ffd894"}, "alpha": 0.0, "glow": 0.6, "glow_color": "ffd894", "scale": 1.8, "rot": WEST, "at": [0.0, LAMP_Y, 0.0]},
		"beam_flare": {"shape": "model", "model": BEAM_MODEL, "part": "beam_flare", "colors": {"beam_flare": "fff6dc"}, "alpha": 0.0, "glow": 2.0, "glow_color": "fff6dc", "scale": 1.8, "rot": WEST, "at": [0.0, LAMP_Y, 0.0]},
	},
	"steps": [
		# Where the last turn ended: both on the doorstep, the lamp fed and the lens turned home. They look at each other.
		{"do": "camera", "frame": ["carrier", "other"], "margin": 2.2, "time": 1.0},
		{"do": "face", "who": "carrier", "toward": "other"},
		{"do": "face", "who": "other", "toward": "carrier"},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 1.0, "hop": 0.4, "cheer": true},
		{"do": "pose", "who": "other", "face": "joy", "for": 1.0, "hop": 0.4, "cheer": true},
		{"do": "wait", "time": 1.4},
		# Over to the door, one after the other, the camera going with the first.
		{"do": "camera", "who": "carrier", "track": true, "size": 6.5, "time": 1.0},
		{"do": "walk", "who": "other", "to": [0.7, 0.0, 1.9], "together": true},
		{"do": "walk", "who": "carrier", "to": [-0.7, 0.0, 1.9]},
		{"do": "face", "who": "carrier", "toward": [0.0, 0.0, 0.0]},
		{"do": "face", "who": "other", "toward": [0.0, 0.0, 0.0]},
		{"do": "wait", "time": 0.4},
		{"do": "walk", "who": "carrier", "to": [0.0, 0.0, 1.3]},
		{"do": "pose", "who": "carrier", "fade": 0.0, "time": 0.4},
		{"do": "wait", "time": 0.4},
		{"do": "pose", "who": "carrier", "hidden": true},
		{"do": "walk", "who": "other", "to": [0.0, 0.0, 1.3]},
		{"do": "pose", "who": "other", "fade": 0.0, "time": 0.4},
		{"do": "wait", "time": 0.4},
		{"do": "pose", "who": "other", "hidden": true},
		# Dusk deepens while the view climbs the tower to the lantern room.
		{"do": "tint", "color": "0c1636", "alpha": 0.4, "time": 2.4},
		{"do": "camera", "at": [-0.6, 1.8, 0.0], "size": 7.0, "time": 2.4},
		{"do": "wait", "time": 2.6},
		# The lantern wakes: glass first, then the halo, a glow that grows.
		{"do": "sound", "cue": "ending_ignite"},
		{"do": "prop", "id": "lamp", "alpha": 1.0, "time": 1.2},
		{"do": "prop", "id": "halo", "alpha": 0.8, "scale": 1.4, "time": 1.6},
		{"do": "wait", "time": 1.6},
		# The pips come out on the gallery deck, the one that turned the lens and the one that fed the lamp.
		{"do": "move", "who": "carrier", "to": [-2.1, GALLERY_Y, -0.7], "time": 0.01, "carried": true},
		{"do": "move", "who": "other", "to": [-3.1, GALLERY_Y, -0.7], "time": 0.01, "carried": true},
		{"do": "pose", "who": "carrier", "hidden": false, "fade": 1.0, "time": 0.6},
		{"do": "pose", "who": "other", "hidden": false, "fade": 1.0, "time": 0.6},
		{"do": "face", "who": "carrier", "toward": [-8.0, GALLERY_Y, 4.0]},
		{"do": "face", "who": "other", "toward": [-8.0, GALLERY_Y, 4.0]},
		{"do": "wait", "time": 0.8},
		# The beam, a soft cone of light from the lens, turning slowly, the view swinging out and up to take in the whole water.
		{"do": "sound", "cue": "ending_clear"},
		{"do": "prop", "id": "beam", "alpha": 0.7, "time": 0.8},
		{"do": "prop", "id": "beam_soft", "alpha": 0.3, "time": 0.8},
		{"do": "prop", "id": "beam_flare", "alpha": 0.9, "time": 0.8},
		{"do": "prop", "id": "beam", "spin": 22.0},
		{"do": "prop", "id": "beam_soft", "spin": 22.0},
		{"do": "prop", "id": "beam_flare", "spin": 22.0},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 3.0, "hop": 0.3, "cheer": true},
		{"do": "pose", "who": "other", "face": "joy", "for": 3.0, "hop": 0.3, "cheer": true},
		{"do": "camera", "at": [-2.0, 2.4, 2.0], "size": 22.0, "time": 4.0},
		{"do": "shake", "amount": 0.6, "for": 1.0, "hold": 0.5},
		{"do": "wait", "time": 3.5},
		{"do": "tint", "color": "ffe9b0", "alpha": 0.12, "time": 2.0},
		{"do": "camera", "at": [-4.0, 3.0, 4.0], "size": 34.0, "time": 5.0},
		{"do": "wait", "time": 5.0},
		{"do": "camera", "home": true, "time": 1.2},
	],
}
