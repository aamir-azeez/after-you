extends RefCounted
## A short film of The Falls (services/ending_scene.gd): the far platform across the pool. What it leaves
## ("stays") remains in the level. Points are metres from the
## pool (the dressing's "falls_pool" anchor).

## His platform's top; the ink lies over the boards that stand proud of it (kit/surfaces.gd PLANK_TOP).
const TOP := 0.26
const INK := TOP + 0.012
## Where he stamps, and his way off from there.
const SPOT := [3.3, TOP, 4.12]
const WAY := [SPOT, [5.72, TOP, 4.14], [7.6, TOP, 4.2]]
const PACE := 1.15
const LENGTH := 4.3

const DATA := {
	"film": true,
	"origin": "falls_pool",
	"cast": {"fallback": "p0"},
	"props": {
		"keeper": {"shape": "placed", "talker": "keeper", "stays": true},
		"prints": {"shape": "kit", "spec": {"kind": "ink_steps", "points": [[330, 412], [572, 414], [760, 420]]}, "at": [0, INK, 0], "level": 0.0, "stays": true},
		"ring": {"shape": "kit", "spec": {"kind": "ink_circle", "radius": 13, "variant": 1}, "at": [3.17, INK, 4.39], "shown": false, "stays": true},
	},
	"steps": [
		{"do": "camera", "at": [2.15, 0.62, 4.45], "size": 1.75, "time": 1.4},
		{"do": "wait", "time": 0.9},
		{"do": "actor", "id": "keeper", "toward": [-4.0, TOP, 9.5], "clip": "idle", "for": 0.9},
		{"do": "wait", "time": 1.2},
		{"do": "camera", "at": [3.0, 0.6, 4.4], "size": 1.75, "time": 1.0},
		{"do": "actor", "id": "keeper", "path": [[2.6, TOP, 4.12], SPOT], "speed": PACE},
		{"do": "actor", "id": "keeper", "toward": [2.6, TOP, 5.6], "clip": "idle", "for": 0.35},
		{"do": "wait", "time": 0.35},
		{"do": "prop", "id": "keeper", "act": "stamp_thump", "for": 1.8},
		{"do": "wait", "time": 0.76},
		{"do": "prop", "id": "ring", "show": true},
		{"do": "sound", "cue": "keeper_thump"},
		{"do": "shake", "amount": 0.3, "for": 0.3},
		{"do": "wait", "time": 1.1},
		{"do": "camera", "at": [3.4, 0.55, 4.5], "size": 3.4, "time": 1.6},
		{"do": "actor", "id": "keeper", "path": WAY, "speed": PACE, "leave": true, "together": true},
		{"do": "prop", "id": "prints", "level": 1.0, "time": LENGTH / PACE, "ease": "linear"},
		{"do": "wait", "time": LENGTH / PACE + 0.5},
	],
}
