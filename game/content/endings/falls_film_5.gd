extends RefCounted
## A short film of The Falls (services/ending_scene.gd): the far platform across the pool. What it leaves
## ("stays") remains in the level. Points are metres from the
## pool (the dressing's "falls_pool" anchor).

## His platform's top; the ink lies over the boards that stand proud of it (kit/surfaces.gd PLANK_TOP).
const TOP := 0.26
const INK := TOP + 0.012
## A stop, and the way on from it until all of him is past the picture's right edge, on the widest screen too.
const SPOT := [2.75, TOP, 4.1]
const WAY := [SPOT, [3.4, TOP, 4.12], [6.2, TOP, 4.35]]
const LENGTH := 3.46
## A little brisker than his walk clip's own speed; his feet keep to it (kit/talker.gd act).
const PACE := 0.6
## From the start of the clip to its hit.
const HIT := 0.76

const DATA := {
	"film": true,
	# He waits where his prints end, and goes on when they ask where he is off to.
	"walks": {"keeper": [[8.6, TOP, 4.4], PACE, "seen"]},
	"origin": "falls_pool",
	"cast": {"fallback": "p0"},
	"props": {
		"keeper": {"shape": "placed", "talker": "keeper", "stays": true},
		"prints": {"shape": "kit", "spec": {"kind": "ink_steps", "points": [[275, 410], [340, 412], [620, 435]]}, "at": [0, INK, 0], "level": 0.0, "stays": true},
		"ring": {"shape": "kit", "spec": {"kind": "ink_circle", "radius": 10, "variant": 1}, "at": [2.73, INK, 4.4], "shown": false, "stays": true},
	},
	"steps": [
		{"do": "camera", "at": [2.2, 0.72, 4.4], "size": 1.4, "time": 1.3},
		{"do": "wait", "time": 1.2},
		{"do": "actor", "id": "keeper", "toward": [-1.0, TOP, 8.4], "clip": "look", "for": 2.6},
		{"do": "wait", "time": 2.6},
		{"do": "camera", "at": [2.65, 0.78, 4.35], "size": 1.65, "time": 0.9},
		{"do": "actor", "id": "keeper", "to": SPOT, "speed": PACE, "steps": "wood"},
		{"do": "actor", "id": "keeper", "toward": [2.73, TOP, 6.0], "clip": "idle", "for": 0.3},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "keeper", "act": "floor_thump", "for": 1.8},
		{"do": "wait", "time": HIT},
		{"do": "prop", "id": "ring", "show": true},
		{"do": "sound", "cue": "keeper_thump"},
		{"do": "shake", "amount": 0.4, "for": 0.35},
		{"do": "wait", "time": 1.04},
		{"do": "camera", "at": [3.1, 0.6, 4.5], "size": 2.0, "time": 1.6},
		{"do": "actor", "id": "keeper", "path": WAY, "speed": PACE, "steps": "wood", "together": true},
		{"do": "prop", "id": "prints", "level": 1.0, "time": LENGTH / PACE, "ease": "linear"},
		{"do": "wait", "time": 0.5},
		{"do": "sound", "cue": "keeper_hum"},
		{"do": "wait", "time": LENGTH / PACE - 0.2},
	],
}
