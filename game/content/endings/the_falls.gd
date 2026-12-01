extends RefCounted
## The Falls' ending (services/ending_scene.gd has the format). It plays at the
## falls' foot (the dressing's "falls_pool" anchor): the world stands the falls,
## the pool and the bank; the scene adds the stepping stones, the raft and its
## rope post, the splash and the fog banks the pipsport floats into, and the
## real pipsport in place of the world's. The carrier (the pip holding the
## pipsport) is the one who jumps.
##   1. Two spots read without a word, in the goal's own language: the near
##      stone the carrier stands on and the far bank's rope post. Each lights
##      (a goal ring) the moment its pip is on it. The other pip hops the
##      stepping stones to the post; the scene goes on once both are lit.
##   2. The other pip sends the raft out from the far bank, a rope trailing from
##      the post. The raft shows the pipsport's dotted outline (the item
##      pedestal's convention) so the carrier knows to step on with it.
##   3. The rope pays out, runs out and snaps taut: the raft snags one hop short
##      of the carrier, with a shake and a twang.
##   4. A "hold": the Jump pill sits in Finish's place, its ring draining over
##      8 s (presentation/ending_player.gd). Nothing is recorded or sent.
##      A tap plays on; a window that runs out plays the miss below, and the
##      scene is back here, the ring full again.
##   5. The hop: the carrier lands on the raft, it rocks, the pipsport slips
##      off into the water, and floats away into the fog while the camera
##      follows it; the bars and the wash leave as the camera glides home.
## The scene is a function of time like any other. The branches after `stop`
## are only played when jumped to, and each starts with a `restore`.

const STONE := "a3906f"
const N := [-4.5, 0.24, 1.6]
const F := [-1.45, 0.24, 2.85]
const SNAG := [-2.7, 0.02, 1.16]
const DECK := [-2.7, 0.15, 1.16]
const RAFT_YAW := -15

const DATA := {
	"cast": {"holds": "pipsport", "fallback": "p0"},
	"origin": "falls_pool",
	"props": {
		# The near spot (the carrier's), three small stepping stones and the far
		# bank's spot, each big enough for a pip.
		"stone_n": {"shape": "cylinder", "size": [0.42, 0.4], "color": STONE, "at": [-4.5, 0.04, 1.6]},
		"stone_1": {"shape": "cylinder", "size": [0.22, 0.36], "color": STONE, "at": [-3.85, 0.02, 2.2]},
		"stone_2": {"shape": "cylinder", "size": [0.22, 0.36], "color": STONE, "at": [-3.0, 0.02, 2.55]},
		"stone_3": {"shape": "cylinder", "size": [0.22, 0.36], "color": STONE, "at": [-2.2, 0.02, 2.8]},
		"stone_f": {"shape": "cylinder", "size": [0.55, 0.4], "color": STONE, "at": [-1.25, 0.04, 2.75]},
		# The goal's cream ring, lit by its alpha while a pip is on the spot.
		"ring_n": {"shape": "ring", "size": [0.32], "at": [-4.5, 0.265, 1.6], "alpha": 0.0},
		"ring_f": {"shape": "ring", "size": [0.32], "at": [-1.45, 0.265, 2.85], "alpha": 0.0},
		"ring_post": {"shape": "ring", "size": [0.22], "at": [-0.95, 0.265, 2.5], "alpha": 0.0},
		"post": {"shape": "model", "model": "res://assets/models/falls_raft.glb", "part": "falls_post", "colors": {"post_wood": "8a6a4a", "rope": "d1b98c"}, "at": [-0.95, 0.24, 2.5]},
		"raft": {"shape": "model", "model": "res://assets/models/falls_raft.glb", "part": "falls_raft", "colors": {"log_wood": "9b7653", "log_end": "d8bd8e", "beam": "7a5d45", "rope": "d1b98c"}, "at": [-1.3, 0.02, 1.6], "rot": [0, RAFT_YAW, 0]},
		"seat": {"shape": "outline", "style": "pipsport", "at": [-1.3, 0.116, 1.6], "rot": [0, RAFT_YAW, 0]},
		"rope": {"shape": "rope", "from": [-0.95, 0.86, 2.5], "to": "raft", "tie": [0.6, 0.106, 0], "length": 1.86, "twang": "snag", "at": [0, 0, 0]},
		"splash": {"shape": "sphere", "size": [0.5, 1.0], "color": "ffffff", "at": [-2.2, 0.06, 1.8], "shown": false, "alpha": 0.0},
		"pipsport": {"shape": "item", "style": "pipsport", "at": [-4.2, 1.22, 1.6], "rot": [0, -15, 0]},
		# Soft banks of fog downstream, out on the pool.
		"fog": {"shape": "sphere", "size": [1.0, 0.5], "color": "eef2f2", "at": [-2.3, 0.35, 6.7], "alpha": 0.0},
		"fog2": {"shape": "sphere", "size": [0.8, 0.4], "color": "eef2f2", "at": [-0.8, 0.32, 6.3], "alpha": 0.0},
		"fog3": {"shape": "sphere", "size": [1.2, 0.6], "color": "eef2f2", "at": [-1.5, 0.4, 7.4], "alpha": 0.0},
	},
	"steps": [
		{"do": "prop", "id": "pipsport", "follow": "carrier"},
		{"do": "bars", "show": true, "time": 0.7},
		{"do": "camera", "frame": [[-4.9, 0.3, 1.2], [-0.7, 0.3, 3.1], [-2.7, 0.1, 1.0]], "margin": 0.9, "time": 1.8, "orbit": -8},
		# The carrier takes the near spot, the other comes to the bank.
		{"do": "move", "who": "carrier", "to": N, "time": 1.0, "carried": true},
		{"do": "move", "who": "other", "to": [-5.15, 0.2, 2.3], "time": 1.0, "carried": true},
		{"do": "face", "who": "carrier", "toward": [-2.5, 0.24, 2.2]},
		{"do": "face", "who": "other", "toward": [-3.85, 0.2, 2.2]},
		{"do": "wait", "time": 1.1},
		{"do": "prop", "id": "ring_n", "alpha": 1.0, "time": 0.4},
		{"do": "pose", "who": "carrier", "face": "happy", "for": 1.4},
		{"do": "wait", "time": 0.9},
		# The other hops the stones one at a time.
		{"do": "sound", "cue": "slosh"},
		{"do": "move", "who": "other", "to": [-3.85, 0.2, 2.2], "time": 0.6, "arc": 0.25, "carried": true, "ease": "back"},
		{"do": "pose", "who": "other", "hop": 0.6},
		{"do": "wait", "time": 0.8},
		{"do": "face", "who": "other", "toward": [-3.0, 0.2, 2.55]},
		{"do": "move", "who": "other", "to": [-3.0, 0.2, 2.55], "time": 0.6, "arc": 0.25, "carried": true, "ease": "back"},
		{"do": "pose", "who": "other", "hop": 0.6},
		{"do": "wait", "time": 0.8},
		{"do": "face", "who": "other", "toward": [-2.2, 0.2, 2.8]},
		{"do": "move", "who": "other", "to": [-2.2, 0.2, 2.8], "time": 0.6, "arc": 0.25, "carried": true, "ease": "back"},
		{"do": "pose", "who": "other", "hop": 0.6},
		{"do": "wait", "time": 0.8},
		{"do": "face", "who": "other", "toward": F},
		{"do": "move", "who": "other", "to": F, "time": 0.65, "arc": 0.25, "carried": true, "ease": "back"},
		{"do": "pose", "who": "other", "hop": 0.65},
		{"do": "wait", "time": 0.7},
		# Both spots are lit: the post glows like a goal and the scene goes on.
		{"do": "prop", "id": "ring_f", "alpha": 1.0, "time": 0.4},
		{"do": "prop", "id": "ring_post", "alpha": 1.0, "time": 0.4},
		{"do": "pose", "who": "other", "face": "happy", "for": 1.4},
		{"do": "face", "who": "other", "toward": "carrier"},
		{"do": "wait", "time": 1.2},
		# The raft is sent out from the far bank on its rope, pushed along in
		# little shoves, the rope paying out behind it.
		{"do": "face", "who": "other", "toward": [-1.6, 0.1, 1.6]},
		{"do": "pose", "who": "other", "face": "yay", "for": 2.6, "cheer": true},
		{"do": "sound", "cue": "slosh"},
		{"do": "prop", "id": "raft", "to": [-1.75, 0.02, 1.45], "time": 1.0, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-1.75, 0.116, 1.45], "time": 1.0, "ease": "out"},
		{"do": "wait", "time": 1.2},
		{"do": "sound", "cue": "slosh"},
		{"do": "prop", "id": "raft", "to": [-2.2, 0.02, 1.3], "time": 1.0, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-2.2, 0.116, 1.3], "time": 1.0, "ease": "out"},
		{"do": "pose", "who": "carrier", "face": "curious", "for": 2.0},
		{"do": "wait", "time": 1.2},
		# The rope runs out: it snaps taut and the raft snags one hop short.
		{"do": "sound", "cue": "slosh"},
		{"do": "prop", "id": "raft", "to": [-2.8, 0.02, 1.14], "time": 0.9, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-2.8, 0.116, 1.14], "time": 0.9, "ease": "out"},
		{"do": "wait", "time": 0.9},
		{"do": "mark", "id": "snag"},
		{"do": "shake", "amount": 0.5, "for": 0.35},
		{"do": "prop", "id": "raft", "to": SNAG, "time": 0.25, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-2.7, 0.116, 1.16], "time": 0.25, "ease": "out"},
		{"do": "pose", "who": "carrier", "face": "surprised", "for": 1.0, "bump": true},
		{"do": "pose", "who": "other", "face": "gasp", "for": 1.2},
		{"do": "wait", "time": 1.0},
		{"do": "pose", "who": "carrier", "face": "curious", "for": 60.0},
		{"do": "pose", "who": "other", "face": "please", "for": 60.0},
		{"do": "face", "who": "carrier", "toward": DECK},
		{"do": "camera", "frame": ["carrier", "other", [-2.7, 0.1, 1.16]], "margin": 0.8, "time": 1.2},
		{"do": "wait", "time": 1.2},
		# The Jump prompt: the clock waits here for the player.
		{"do": "mark", "id": "ready"},
		{"do": "hold", "id": "jump", "window": 8.0, "miss": "miss"},
		# A tap: the hop onto the raft, pipsport held overhead.
		{"do": "sound", "cue": "drip"},
		{"do": "camera", "who": "carrier", "track": true, "size": 4.6, "time": 1.0},
		{"do": "pose", "who": "carrier", "face": "yay", "for": 1.4, "hop": 1.2},
		{"do": "move", "who": "carrier", "to": DECK, "time": 1.2, "arc": 0.9, "carried": true, "ease": "back"},
		{"do": "prop", "id": "seat", "alpha": 0.0, "time": 0.3},
		{"do": "wait", "time": 1.3},
		# The raft rocks under the landing and the pipsport slips off.
		{"do": "shake", "amount": 0.5, "for": 0.4},
		{"do": "prop", "id": "raft", "to": [-2.7, -0.03, 1.16], "time": 0.3, "ease": "out"},
		{"do": "pose", "who": "carrier", "face": "gasp", "for": 2.0, "wobble": {"amp": 0.22, "rate": 1.7, "for": 1.4}},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "raft", "to": [-2.7, 0.02, 1.16], "time": 0.6, "ease": "back"},
		{"do": "wait", "time": 0.5},
		{"do": "prop", "id": "pipsport", "follow": ""},
		{"do": "prop", "id": "pipsport", "to": [-2.15, 0.06, 1.85], "time": 0.75, "ease": "in", "arc": 0.25},
		{"do": "wait", "time": 0.75},
		{"do": "sound", "cue": "ending_splash"},
		{"do": "tint", "color": "ffffff", "alpha": 0.35, "time": 0.06},
		{"do": "prop", "id": "splash", "to": [-2.15, 0.06, 1.85], "time": 0.0},
		{"do": "prop", "id": "splash", "show": true, "alpha": 0.9},
		{"do": "prop", "id": "splash", "alpha": 0.0, "time": 0.8},
		{"do": "shake", "amount": 0.5, "for": 0.4},
		{"do": "wait", "time": 0.08},
		{"do": "tint", "color": "ffffff", "alpha": 0.0, "time": 0.5, "ease": "out"},
		{"do": "wait", "time": 0.9},
		# The pipsport floats off downstream into the fog; the camera goes with it.
		{"do": "prop", "id": "pipsport", "to": [-1.7, 0.06, 6.0], "time": 4.2, "ease": "linear", "spin": 25.0},
		{"do": "prop", "id": "fog", "alpha": 0.6, "time": 2.2},
		{"do": "prop", "id": "fog2", "alpha": 0.5, "time": 2.2},
		{"do": "prop", "id": "fog3", "alpha": 0.6, "time": 2.2},
		{"do": "face", "who": "carrier", "toward": [-1.7, 0.16, 6]},
		{"do": "face", "who": "other", "toward": [-1.7, 0.16, 6]},
		{"do": "pose", "who": "carrier", "face": "gasp", "for": 3.0},
		{"do": "pose", "who": "other", "face": "huh", "for": 3.0},
		{"do": "camera", "at": [-2.2, 0.3, 3.4], "size": 5.6, "time": 2.4, "orbit": 14},
		{"do": "wait", "time": 2.4},
		{"do": "camera", "at": [-2.0, 0.3, 4.9], "size": 6.0, "time": 2.0, "orbit": 10},
		{"do": "tint", "color": "dfe9ea", "alpha": 0.3, "time": 2.0},
		{"do": "wait", "time": 2.0},
		{"do": "prop", "id": "pipsport", "alpha": 0.0, "time": 1.0},
		{"do": "wait", "time": 1.0},
		# The bars and the wash leave together as the camera glides home.
		{"do": "bars", "show": false, "time": 0.8},
		{"do": "camera", "home": true, "time": 0.8},
		{"do": "tint", "color": "dfe9ea", "alpha": 0.0, "time": 0.8},
		{"do": "wait", "time": 0.8},
		{"do": "stop"},
		{"do": "wait", "time": 0.05},
		# A missed jump (the window ran out): the carrier hops short and falls
		# in, comes up laughing and wades back to the near spot; then the scene
		# goes back to the hold with the ring full.
		{"do": "mark", "id": "miss"},
		{"do": "restore", "id": "ready"},
		{"do": "prop", "id": "pipsport", "follow": "carrier"},
		{"do": "pose", "who": "carrier", "face": "surprised", "for": 1.0, "hop": 0.9},
		{"do": "move", "who": "carrier", "to": [-3.55, 0.24, 1.45], "time": 0.5, "arc": 0.5, "carried": true},
		{"do": "move", "who": "carrier", "to": [-3.6, -0.14, 1.45], "time": 0.4, "carried": true, "ease": "in"},
		{"do": "wait", "time": 0.9},
		{"do": "sound", "cue": "ending_splash"},
		{"do": "tint", "color": "ffffff", "alpha": 0.35, "time": 0.06},
		{"do": "prop", "id": "splash", "to": [-3.6, 0.06, 1.45], "time": 0.0},
		{"do": "prop", "id": "splash", "show": true, "alpha": 0.9},
		{"do": "prop", "id": "splash", "alpha": 0.0, "time": 0.8},
		{"do": "shake", "amount": 0.5, "for": 0.4},
		{"do": "pose", "who": "other", "face": "gasp", "for": 1.4},
		{"do": "wait", "time": 0.08},
		{"do": "tint", "color": "ffffff", "alpha": 0.0, "time": 0.5, "ease": "out"},
		{"do": "wait", "time": 0.8},
		{"do": "move", "who": "carrier", "to": [-3.6, 0.02, 1.45], "time": 0.5, "carried": true, "ease": "back"},
		{"do": "pose", "who": "carrier", "face": "giggle", "for": 1.6, "bob": {"amp": 0.04, "rate": 0.8, "for": 1.6}},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 1.2},
		{"do": "move", "who": "carrier", "to": N, "time": 0.9, "arc": 0.3, "carried": true, "ease": "back"},
		{"do": "wait", "time": 1.0},
		{"do": "restore", "id": "ready"},
		{"do": "prop", "id": "pipsport", "follow": "carrier"},
		{"do": "loop", "to": "ready"},
	],
}
