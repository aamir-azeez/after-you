extends RefCounted
## The Sleeping Lighthouse's ending (services/ending_scene.gd has the format),
## blocked out for the owner's concept check: the two pips leave the keeper's
## step where the last stage ended and walk to the lighthouse's door, one after
## the other, and go in. Dusk deepens. The lantern wakes at the top, the pips
## step out on the gallery, and the beam sweeps round over the water, out past
## every isle. No bell. It plays at the lighthouse's foot (the dressing's
## "lighthouse_foot" anchor, the tower's base). The tower is the harbour kit's
## striped one (assets/models/harbour_more.glb) as the level stands it, here with
## its lantern lit over the dark one and a beam turning on the lamp.
const MODEL := "res://assets/models/harbour_more.glb"
## The lantern's centre over the tower's foot, metres (the tower is drawn at size 1.8).
const LAMP_Y := 5.13
const GALLERY_Y := 4.86
const BEAM := "fff0b8"

const DATA := {
	"cast": {"holds": "", "fallback": "p0"},
	"origin": "lighthouse_foot",
	"props": {
		"lamp": {"shape": "model", "model": MODEL, "part": "tower_lamp", "colors": {"glass": "ffe9a8"}, "scale": 1.8, "alpha": 0.0, "glow": 3.2, "glow_color": "ffd36a", "at": [0.0, 0.0, 0.0]},
		"halo": {"shape": "cloud", "size": [1.2], "count": 9, "spread": [0.5, 0.5, 0.5], "color": "ffe6a0", "alpha": 0.0, "scale": 0.3, "at": [0.0, LAMP_Y, 0.0]},
		"beam": {"shape": "cylinder", "size": [0.22, 26.0], "color": BEAM, "alpha": 0.0, "glow": 1.4, "rot": [0.0, 0.0, 90.0], "at": [0.0, LAMP_Y, 0.0]},
		"beam_glow": {"shape": "cylinder", "size": [0.55, 26.0], "color": BEAM, "alpha": 0.0, "glow": 0.6, "rot": [0.0, 0.0, 90.0], "at": [0.0, LAMP_Y, 0.0]},
	},
	"steps": [
		# Where the last turn ended: both on the keeper's step, the lamps on their pads lit. They look at each other.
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
		{"do": "walk", "who": "carrier", "to": [0.0, 0.0, 1.2]},
		{"do": "pose", "who": "carrier", "fade": 0.0, "time": 0.4},
		{"do": "wait", "time": 0.4},
		{"do": "pose", "who": "carrier", "hidden": true},
		{"do": "walk", "who": "other", "to": [0.0, 0.0, 1.2]},
		{"do": "pose", "who": "other", "fade": 0.0, "time": 0.4},
		{"do": "wait", "time": 0.4},
		{"do": "pose", "who": "other", "hidden": true},
		# Dusk deepens while the view climbs the tower to the dark lantern.
		{"do": "tint", "color": "0c1636", "alpha": 0.4, "time": 2.4},
		{"do": "camera", "at": [0.0, 3.6, 0.0], "size": 8.0, "time": 2.4},
		{"do": "wait", "time": 2.6},
		# The lantern wakes: glass first, then the halo, a glow that grows.
		{"do": "sound", "cue": "ending_ignite"},
		{"do": "prop", "id": "lamp", "alpha": 1.0, "time": 1.2},
		{"do": "prop", "id": "halo", "alpha": 0.8, "scale": 1.4, "time": 1.6},
		{"do": "wait", "time": 1.6},
		# The pips come out on the gallery.
		{"do": "move", "who": "carrier", "to": [-0.55, GALLERY_Y, 0.5], "time": 0.01, "carried": true},
		{"do": "move", "who": "other", "to": [0.55, GALLERY_Y, 0.5], "time": 0.01, "carried": true},
		{"do": "pose", "who": "carrier", "hidden": false, "fade": 1.0, "time": 0.6},
		{"do": "pose", "who": "other", "hidden": false, "fade": 1.0, "time": 0.6},
		{"do": "face", "who": "carrier", "toward": [-6.0, GALLERY_Y, 8.0]},
		{"do": "face", "who": "other", "toward": [6.0, GALLERY_Y, 8.0]},
		{"do": "wait", "time": 0.8},
		# The beam: two arms of light through the lamp, turning slowly, the view swinging out and up to take in the whole water.
		{"do": "sound", "cue": "ending_clear"},
		{"do": "prop", "id": "beam", "alpha": 0.7, "time": 0.8},
		{"do": "prop", "id": "beam_glow", "alpha": 0.25, "time": 0.8},
		{"do": "prop", "id": "beam", "spin": 22.0},
		{"do": "prop", "id": "beam_glow", "spin": 22.0},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 3.0, "hop": 0.3, "cheer": true},
		{"do": "pose", "who": "other", "face": "joy", "for": 3.0, "hop": 0.3, "cheer": true},
		{"do": "camera", "at": [0.0, 4.0, 2.0], "size": 22.0, "time": 4.0},
		{"do": "shake", "amount": 0.6, "for": 1.0, "hold": 0.5},
		{"do": "wait", "time": 3.5},
		{"do": "tint", "color": "ffe9b0", "alpha": 0.12, "time": 2.0},
		{"do": "camera", "at": [-3.0, 5.0, 4.0], "size": 34.0, "time": 5.0},
		{"do": "wait", "time": 5.0},
		{"do": "camera", "home": true, "time": 1.2},
	],
}
