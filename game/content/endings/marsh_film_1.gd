extends RefCounted
## Fog Marsh's ending with the story on (services/ending_scene.gd has the format). Its middle, from the fog lifting to the launch,
## is the plain ending's own (fog_marsh.gd), a stretch at a time. Points are metres from the stamp desk's foot; the last part is
## far over the marsh, in front of a night of its own, turned to the level's camera.
const PlayerCopy = preload("res://presentation/player_copy.gd")

const BITS := "res://assets/models/story_bits.glb"
const CABIN := "res://assets/models/flight_cabin.glb"
const BIT_COLORS := {"snail": "e3c292", "snail_shell": "b5654a", "eye": "3b3330", "bag": "c49a6c", "book": "e68aa6", "paper": "f4ecd8", "gold": "e2b25e", "ink": "6a4bb5"}
const CABIN_COLORS := {"wall": "8f5f44", "wall_dark": "7d5039", "iron": "3e4447", "brass": "c79a4b", "floor": "7a6648", "floor_dark": "5c4a35", "night": "141a3a",
	"crate": "b08a62", "crate_dark": "7d5e45", "tin": "93988f", "dial": "f4ead2", "needle": "b5654a"}
const RING := {"kind": "ink_circle", "radius": 7.0, "variant": 1}

## Behind the desk he stands on crates, so that what he prints lands on its top, a little higher for what lies on it.
const UP := [0.0, 0.605, -0.325]
const UP_MORE := [0.0, 0.692, -0.325]
const ON_DESK := [0.0, 0.69, 0.0]
const BAG_AT := [-0.25, 0.69, 0.165]
const BAG_SIZE := 0.65
## Where the pips stand at the desk.
const LEFT := [1.2, 0.0, 0.25]
const RIGHT := [1.95, 0.0, 0.25]
## The cabin, turned to the camera by TURN degrees.
const TURN := 16.7
const LEAN := 60.0

const DATA := {
	"cast": {"holds": "pipsport", "fallback": "p0"},
	"origin": "stamp_desk",
	"props": {
		"pipsport": {"shape": "item", "style": "pipsport_wet", "bare": true, "at": ON_DESK},
		"rider": {"shape": "model", "model": BITS, "part": "snail", "colors": BIT_COLORS, "scale": 0.62, "at": [0.09, 0.72, -0.045], "rot": [0, 180, 0], "ride": "pipsport", "shadow": false},
		"ring": {"shape": "kit", "spec": RING, "at": [0.0, 0.784, 0.0], "ride": "pipsport", "shown": false},
		"bag": {"shape": "model", "model": BITS, "part": "paper_bag", "colors": BIT_COLORS, "scale": BAG_SIZE, "at": BAG_AT},
		"bag_eyes": {"shape": "model", "model": BITS, "part": "bag_eyes", "colors": BIT_COLORS, "scale": 0.95, "at": [-0.25, 0.58, 0.175], "ride": "bag", "shown": false, "shadow": false},
		"crab": {"shape": "placed", "talker": "crab"},
		"keeper": {"shape": "actor", "character": "keeper", "at": UP},
		"crates": {"shape": "kit", "spec": {"kind": "crate", "stack": true, "size": 1.05}, "at": [0.0, 0.0, -0.46]},
		"cabin": {"shape": "model", "model": CABIN, "part": "cabin", "colors": CABIN_COLORS, "at": [0, 60, 0], "rot": [0, TURN, 0], "shown": false},
		"night": {"shape": "model", "model": CABIN, "part": "cabin_night", "colors": CABIN_COLORS, "at": [-2.586, 60, -8.62], "rot": [0, TURN, 0], "shown": false, "shadow": false},
		"stars": {"shape": "motes", "mode": "rise", "scatter": true, "count": 16, "rate": 0.06, "size": [0.04], "height": -5.5, "spread": [4.6, 0.0], "color": "fff6d8", "glow": 1.0, "alpha": 0.0, "at": [-2.299, 61.6, -7.663], "rot": [0, TURN, 0]},
		"stars_window": {"shape": "motes", "mode": "rise", "scatter": true, "count": 7, "rate": 0.09, "size": [0.02], "height": -0.76, "spread": [0.3, 0.0], "color": "cfe0ff", "glow": 1.0, "alpha": 0.0, "at": [-0.503, 62.0, -1.676], "rot": [0, TURN, 0]},
		"seen_book": {"shape": "model", "model": BITS, "part": "book_wet", "colors": BIT_COLORS, "at": [0.891, 60.55, -0.789], "rot": [LEAN, TURN, 0], "shown": false},
		"seen_ring": {"shape": "kit", "spec": RING, "at": [0.914, 60.598, -0.71], "rot": [LEAN, TURN, 0], "shown": false},
	},
	"steps": [
		# Everyone goes to their own places by the desk as the fog goes.
		{"do": "actor", "id": "keeper", "clip": "work", "for": 6.6, "together": true},
		{"do": "camera", "who": "carrier", "track": true, "size": 6.0, "time": 1.0},
		{"do": "actor", "id": "crab", "path": [[1.12, 0.0, -6.4], [1.12, 0.0, -3.0], [-0.72, 0.0, -2.0], [-0.82, 0.0, 0.2]], "gait": "run", "speed": 1.7, "toward": "keeper", "together": true},
		{"do": "wait", "time": 1.1},
		{"do": "sound", "cue": "keeper_thump"},
		{"do": "walk", "who": "other", "via": [[1.35, 0.0, -6.7], [1.35, 0.0, -2.7]], "to": RIGHT, "together": true},
		{"do": "walk", "who": "carrier", "via": [[0.9, 0.0, -6.6], [0.9, 0.0, -2.8]], "to": LEFT},
		{"do": "camera", "at": [0.5, 0.75, 0.0], "size": 3.4, "time": 0.9},
		{"do": "face", "who": "carrier", "toward": [0.0, 0.0, -0.2]},
		{"do": "face", "who": "other", "toward": [0.0, 0.0, -0.2]},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 0.9},
		{"do": "talk", "id": "before_ending"},
		# The rider goes into the bag, out of the way.
		{"do": "camera", "at": [0.25, 0.95, 0.0], "size": 1.7, "time": 0.9},
		{"do": "wait", "time": 0.6},
		{"do": "prop", "id": "rider", "to": [-0.25, 0.8, 0.165], "time": 0.5, "arc": 0.3},
		{"do": "sound", "cue": "ending_puff"},
		{"do": "wait", "time": 0.5},
		{"do": "prop", "id": "rider", "show": false},
		{"do": "prop", "id": "bag", "squash": 0.92, "time": 0.1, "ease": "out"},
		{"do": "wait", "time": 0.1},
		{"do": "prop", "id": "bag", "squash": 1.0, "time": 0.3, "ease": "back"},
		{"do": "prop", "id": "bag_eyes", "show": true},
		{"do": "wait", "time": 0.5},
		{"do": "prop", "id": "bag", "follow": "other", "time": 0.6, "arc": 0.3},
		{"do": "wait", "time": 0.4},
		# The ink, twice, then all he has.
		{"do": "actor", "id": "keeper", "clip": "ink", "for": 2.0},
		{"do": "wait", "time": 0.64},
		{"do": "sound", "cue": "keeper_dip"},
		{"do": "wait", "time": 0.63},
		{"do": "sound", "cue": "keeper_dip"},
		{"do": "wait", "time": 0.6},
		{"do": "camera", "at": [0.12, 1.12, 0.0], "size": 2.0, "time": 0.8},
		{"do": "prop", "id": "keeper", "to": UP_MORE, "time": 0.5},
		{"do": "actor", "id": "keeper", "clip": "smash", "for": 4.2},
		{"do": "pose", "who": "carrier", "face": "nervous", "for": 1.6},
		{"do": "pose", "who": "other", "face": "nervous", "for": 1.6},
		{"do": "wait", "time": 1.68},
		{"do": "prop", "id": "ring", "show": true},
		{"do": "sound", "cue": "keeper_smash"},
		{"do": "shake", "amount": 1.0, "for": 0.5},
		{"do": "pose", "who": "carrier", "face": "surprised", "for": 0.9},
		{"do": "pose", "who": "other", "face": "wow", "for": 0.9},
		{"do": "wait", "time": 0.7},
		{"do": "camera", "at": [0.0, 1.0, 0.05], "size": 1.35, "time": 0.7},
		{"do": "wait", "time": 1.5},
		# Held up by one, cheered by both.
		{"do": "camera", "at": [1.35, 0.95, 0.15], "size": 3.4, "time": 0.7},
		{"do": "wait", "time": 0.3},
		{"do": "face", "who": "carrier", "toward": [1.6, 0.0, 3.0]},
		{"do": "face", "who": "other", "toward": [1.4, 0.0, 3.0]},
		{"do": "hurrah", "who": "carrier", "item": "pipsport", "for": 1.8},
		{"do": "hurrah", "who": "other", "for": 1.8},
		{"do": "wait", "time": 1.9},
		{"do": "scene", "of": "fog_marsh", "from": {"do": "camera", "at": [5.6, -1.2, 1.6], "size": 4.6, "time": 1.4}, "until": {"do": "face", "who": "other", "toward": "carrier"}},
		{"do": "scene", "of": "fog_marsh", "from": {"do": "face", "who": "carrier", "toward": [3.1, 0.0, -2.8]}, "until": {"do": "pose", "who": "carrier", "fade": 0.0, "time": 0.45}},
		{"do": "pose", "who": "carrier", "fade": 0.0, "time": 0.45},
		{"do": "prop", "id": "pipsport", "alpha": 0.0, "time": 0.45},
		{"do": "wait", "time": 0.2},
		{"do": "prop", "id": "ring", "show": false},
		{"do": "wait", "time": 0.3},
		{"do": "scene", "of": "fog_marsh", "from": {"do": "pose", "who": "carrier", "hidden": true}, "until": {"do": "pose", "who": "other", "fade": 0.0, "time": 0.45}},
		{"do": "pose", "who": "other", "fade": 0.0, "time": 0.45},
		{"do": "prop", "id": "bag", "alpha": 0.0, "time": 0.45},
		{"do": "prop", "id": "bag_eyes", "alpha": 0.0, "time": 0.45},
		{"do": "wait", "time": 0.5},
		{"do": "scene", "of": "fog_marsh", "from": {"do": "pose", "who": "other", "hidden": true}, "until": {"do": "caption", "text": PlayerCopy.ENDING_NEXT_SPACE, "for": 2.2}},
		{"do": "caption", "text": PlayerCopy.ENDING_NEXT_SPACE, "for": 2.2},
		{"do": "wait", "time": 1.7},
		{"do": "tint", "color": "0b0f22", "alpha": 1.0, "time": 0.5},
		{"do": "wait", "time": 0.55},
		# Up there, under the dark: what is in the cabin is put in its place.
		{"do": "prop", "id": "cabin", "show": true},
		{"do": "prop", "id": "night", "show": true},
		{"do": "prop", "id": "stars", "alpha": 0.9},
		{"do": "prop", "id": "stars_window", "alpha": 0.9},
		{"do": "prop", "id": "seen_book", "show": true},
		{"do": "prop", "id": "seen_ring", "show": true},
		{"do": "prop", "id": "bag", "follow": ""},
		{"do": "prop", "id": "bag", "to": [1.101, 60.44, -1.061], "turn": TURN, "scale": 0.95, "alpha": 1.0},
		{"do": "prop", "id": "bag_eyes", "alpha": 1.0},
		{"do": "move", "who": "carrier", "to": [-0.565, 60, 0.274], "time": 0.0, "carried": true},
		{"do": "move", "who": "other", "to": [0.335, 60, 0.004], "time": 0.0, "carried": true},
		{"do": "pose", "who": "carrier", "hidden": false, "fade": 1.0, "time": 0.0},
		{"do": "pose", "who": "other", "hidden": false, "fade": 1.0, "time": 0.0},
		{"do": "face", "who": "carrier", "toward": [0.671, 60, 3.975]},
		{"do": "face", "who": "other", "toward": [1.245, 60, 3.803]},
		{"do": "camera", "at": [0.192, 61.05, -0.057], "size": 3.9, "time": 0.0, "tilt": 16},
		{"do": "wait", "time": 0.3},
		{"do": "tint", "color": "0b0f22", "alpha": 0.0, "time": 0.7},
		{"do": "wait", "time": 1.6},
		{"do": "talk", "id": "done"},
		{"do": "talk", "id": "marsh_3"},
		{"do": "wait", "time": 1.2},
	],
}
