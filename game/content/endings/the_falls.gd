extends RefCounted
## The Falls' ending (services/ending_scene.gd has the format). It plays at the
## falls' foot (the dressing's "falls_pool" anchor): the world stands the falls
## and the pool; the scene adds mossy rocks standing in the pool, the raft and
## its rope post, the splash and the fog banks the pipsport floats into, and the
## real pipsport in place of the world's. The carrier (the pip holding the
## pipsport) is the one who jumps. Everything sits well clear of the falls' rock
## (its foot is 1.1 m from the anchor, toward the falls).
##   1. Both pips walk from wherever they ended the level (to the lookout's
##      east edge) and hop the rocks out into the pool: the carrier to the near
##      rock, the other on across the stepping rocks to the far one. A spot
##      lights (a goal ring) the moment its pip is on it.
##   2. The other pip sends the raft out from the far bank, a rope trailing from
##      the post. The raft shows the pipsport's dotted outline (the item
##      pedestal's convention) so the carrier knows to step on with it.
##   3. The rope pays out, runs out and snaps taut: the raft snags one hop
##      short of the carrier, jolts and bobs, and the rope twangs.
##   4. A "hold": the carrier crouches ready and the Jump pill sits in Finish's
##      place, its ring draining over 4 s (presentation/ending_player.gd).
##      Nothing is recorded or sent. A tap plays on; a window that runs out
##      plays the miss below, and the scene is back here, the ring full again.
##   5. The hop: the carrier springs onto the raft, it dips, the pipsport slips
##      off into the water and floats away into the fog while the camera
##      follows it; both pips droop and watch it go; the bars and the wash
##      leave as the camera glides home.
## The scene is a function of time like any other. The branch after `stop` is
## only played when jumped to, and starts with a `restore`.

const MODEL := "res://assets/models/falls_raft.glb"
const ROCK := {"stone": "8b8f7e", "stone_light": "9ea08c", "stone_dark": "5f6457", "moss": "6f8f5a", "moss_dark": "56734a", "stone_wet": "4d5a52", "lichen": "c3c07e"}
## The lookout's east edge, where the pips step off it (0.4 m over the pool).
const EDGE_C := [-7.45, 0.4, 4.00]
const EDGE_O := [-7.45, 0.4, 4.85]
const C0 := [-6.7, 0.17, 4.60]
const C1 := [-5.75, 0.17, 5.00]
const N := [-4.8, 0.17, 4.40]
const S1 := [-4.75, 0.17, 5.45]
const S2 := [-3.75, 0.17, 5.75]
const S3 := [-2.75, 0.17, 5.75]
## The far stone the other crosses to (a stepping rock), then the rope post's flat top beside the post (not in it).
const RF := [-1.65, 0.17, 5.80]
const F := [-1.15, 0.17, 5.25]
const SNAG := [-3.0, 0.02, 3.80]
const DECK := [-3.0, 0.15, 3.80]
const RAFT_YAW := -15
## Where the carrier's missed hop drops into the pool, and where it wades to.
const SHORT := [-4.0, -0.28, 4.20]
const WADE := [-4.1, -0.28, 5.0]

const DATA := {
	"cast": {"holds": "pipsport", "fallback": "p0"},
	"origin": "falls_pool",
	# The crossings the pips walk: they lift in the game's own stepping-stone hop between the spots.
	"hops": [
		{"kind": "stone", "spots": [{"at": EDGE_C, "radius": 0.0}, {"prop": "rock_c0", "radius": 0.2}, {"prop": "rock_c1", "radius": 0.2}, {"prop": "rock_n", "radius": 0.4}]},
		{"kind": "stone", "spots": [{"at": EDGE_O, "radius": 0.0}, {"prop": "rock_c0", "radius": 0.2}]},
		{"kind": "stone", "spots": [{"prop": "rock_c1", "radius": 0.2}, {"prop": "rock_s1", "radius": 0.2}, {"prop": "rock_s2", "radius": 0.2}, {"prop": "rock_s3", "radius": 0.2}, {"prop": "rock_f", "radius": 0.5}]},
	],
	"props": {
		# Rocks standing in the pool (pool floor to 0.18 m over the water, a mossy
		# top) each with a pale ripple ring where it meets the water.
		"rock_c0": {"shape": "model", "model": MODEL, "part": "falls_rock_small_b", "colors": ROCK, "scale": 0.9, "rot": [1.5, 40, -1.0], "at": [-6.7, 0.026, 4.60]},
		"rock_c1": {"shape": "model", "model": MODEL, "part": "falls_rock_small_c", "colors": ROCK, "scale": 0.78, "rot": [-1.2, 170, 1.4], "at": [-5.75, 0.045, 5.00]},
		"rock_n": {"shape": "model", "model": MODEL, "part": "falls_rock_big_a", "colors": ROCK, "scale": 1.0, "rot": [0.8, 0, -0.6], "at": [-4.8, 0.010, 4.40]},
		"rock_s1": {"shape": "model", "model": MODEL, "part": "falls_rock_small_d", "colors": ROCK, "scale": 0.82, "rot": [1.0, 95, 1.8], "at": [-4.75, 0.039, 5.45]},
		"rock_s2": {"shape": "model", "model": MODEL, "part": "falls_rock_small_a", "colors": ROCK, "scale": 0.72, "rot": [-1.6, 250, 0.9], "at": [-3.75, 0.055, 5.75]},
		"rock_s3": {"shape": "model", "model": MODEL, "part": "falls_rock_small_e", "colors": ROCK, "scale": 0.88, "rot": [1.3, 20, -1.4], "at": [-2.75, 0.029, 5.75]},
		"rock_f": {"shape": "model", "model": MODEL, "part": "falls_rock_big_c", "colors": ROCK, "scale": 1.1, "rot": [-0.7, 130, 1.0], "at": [-1.65, -0.006, 5.80]},
		"rock_post": {"shape": "model", "model": MODEL, "part": "falls_rock_big_b", "colors": ROCK, "scale": 0.92, "rot": [0.9, 210, 0.7], "at": [-0.75, 0.023, 4.95]},
		"foam_c0": {"shape": "cylinder", "size": [0.32, 0.01], "color": "ffffff", "at": [-6.7, 0.012, 4.60], "alpha": 0.3},
		"foam_c1": {"shape": "cylinder", "size": [0.27, 0.01], "color": "ffffff", "at": [-5.75, 0.012, 5.00], "alpha": 0.3},
		"foam_n": {"shape": "cylinder", "size": [0.68, 0.01], "color": "ffffff", "at": [-4.8, 0.012, 4.40], "alpha": 0.3},
		"foam_s1": {"shape": "cylinder", "size": [0.29, 0.01], "color": "ffffff", "at": [-4.75, 0.012, 5.45], "alpha": 0.3},
		"foam_s2": {"shape": "cylinder", "size": [0.25, 0.01], "color": "ffffff", "at": [-3.75, 0.012, 5.75], "alpha": 0.3},
		"foam_s3": {"shape": "cylinder", "size": [0.31, 0.01], "color": "ffffff", "at": [-2.75, 0.012, 5.75], "alpha": 0.3},
		"foam_f": {"shape": "cylinder", "size": [0.74, 0.01], "color": "ffffff", "at": [-1.65, 0.012, 5.80], "alpha": 0.3},
		"foam_post": {"shape": "cylinder", "size": [0.62, 0.01], "color": "ffffff", "at": [-0.75, 0.012, 4.95], "alpha": 0.3},
		# The goal's cream ring, lit by its alpha while a pip is on the spot.
		"ring_n": {"shape": "ring", "size": [0.32], "at": [-4.8, 0.195, 4.40], "alpha": 0.0},
		"ring_f": {"shape": "ring", "size": [0.36], "at": [-1.15, 0.195, 5.25], "alpha": 0.0},
		"ring_post": {"shape": "ring", "size": [0.24], "at": [-0.75, 0.195, 4.95], "alpha": 0.0},
		"post": {"shape": "model", "model": MODEL, "part": "falls_post", "colors": {"post_wood": "8a6a4a", "post_dark": "5f4733", "rope": "d1b98c", "stone": "8b8f7e", "moss": "6f8f5a"}, "scale": 1.3, "at": [-0.75, 0.17, 4.95]},
		"post_shade": {"shape": "cylinder", "size": [0.3, 0.01], "color": "2c3a28", "at": [-0.75, 0.178, 4.95], "alpha": 0.3},
		"raft": {"shape": "model", "model": MODEL, "part": "falls_raft", "colors": {"log_wood": "9b7653", "log_dark": "7e5f44", "log_end": "d8bd8e", "log_ring": "b08e63", "plank": "b8925f", "beam": "6f533c", "rope": "d1b98c", "moss": "6f8f5a", "moss_dark": "56734a"}, "at": [-2.4, 0.02, 4.35], "rot": [0, RAFT_YAW, 0]},
		"raft_wake": {"shape": "box", "size": [1.5, 0.01, 1.0], "color": "ffffff", "at": [-2.4, 0.012, 4.35], "rot": [0, RAFT_YAW, 0], "alpha": 0.22},
		"seat": {"shape": "outline", "style": "pipsport", "at": [-2.4, 0.165, 4.35], "rot": [0, RAFT_YAW, 0]},
		"rope": {"shape": "rope", "from": [-0.75, 0.95, 4.95], "to": "raft", "tie": [0.6, 0.106, 0], "length": 2.11, "twang": "snag", "at": [0, 0, 0]},
		"ripple": {"shape": "cylinder", "size": [0.55, 0.01], "color": "ffffff", "at": [-2.6, 0.016, 5.0], "alpha": 0.0},
		"splash": {"shape": "sphere", "size": [0.3, 0.6], "color": "ffffff", "at": [-2.45, 0.06, 4.50], "alpha": 0.0},
		"pipsport": {"shape": "item", "style": "pipsport", "at": [-4.5, 1.22, 4.40], "rot": [0, -15, 0]},
		# Soft banks of fog downstream, out on the pool.
		"fog": {"shape": "sphere", "size": [1.0, 0.5], "color": "eef2f2", "at": [-2.3, 0.35, 9.20], "alpha": 0.0},
		"fog2": {"shape": "sphere", "size": [0.8, 0.4], "color": "eef2f2", "at": [-0.8, 0.32, 8.80], "alpha": 0.0},
		"fog3": {"shape": "sphere", "size": [1.2, 0.6], "color": "eef2f2", "at": [-1.5, 0.4, 9.90], "alpha": 0.0},
	},
	"steps": [
		{"do": "prop", "id": "pipsport", "follow": "carrier"},
		{"do": "bars", "show": true, "time": 0.7},
		{"do": "camera", "frame": ["carrier", "other", N], "margin": 1.2, "time": 1.4, "orbit": -8},
		# Both walk from where the level left them to the lookout's edge.
		{"do": "walk", "who": "other", "to": EDGE_O, "hop": 0.1, "together": true},
		{"do": "walk", "who": "carrier", "to": EDGE_C, "hop": 0.1},
		{"do": "wait", "time": 0.15},
		# The carrier hops out over the rocks, the other a rock behind.
		{"do": "sound", "cue": "slosh"},
		{"do": "walk", "who": "carrier", "to": C0, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.75},
		{"do": "sound", "cue": "slosh"},
		{"do": "walk", "who": "carrier", "to": C1, "speed": 1.6, "together": true},
		{"do": "walk", "who": "other", "to": C0, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.75},
		{"do": "sound", "cue": "slosh"},
		{"do": "walk", "who": "carrier", "to": N, "speed": 1.6, "together": true},
		{"do": "walk", "who": "other", "to": C1, "speed": 1.6, "together": true},
		{"do": "face", "who": "carrier", "toward": [-3.0, 0.2, 3.80]},
		{"do": "wait", "time": 0.7},
		{"do": "camera", "frame": [[-5.4, 0.3, 3.70], [-0.2, 0.3, 6.30], [-3.0, 0.1, 3.50]], "margin": 0.9, "time": 1.4, "orbit": -8},
		{"do": "prop", "id": "ring_n", "alpha": 1.0, "time": 0.4},
		{"do": "pose", "who": "carrier", "face": "happy", "for": 1.2},
		{"do": "wait", "time": 0.6},
		# The other hops the stepping rocks one at a time to the far one.
		{"do": "face", "who": "carrier", "toward": "other"},
		{"do": "face", "who": "other", "toward": S1},
		{"do": "sound", "cue": "slosh"},
		{"do": "walk", "who": "other", "to": S1, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.7},
		{"do": "face", "who": "other", "toward": S2},
		{"do": "sound", "cue": "slosh"},
		{"do": "walk", "who": "other", "to": S2, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.7},
		{"do": "face", "who": "other", "toward": S3},
		{"do": "sound", "cue": "slosh"},
		{"do": "walk", "who": "other", "to": S3, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.7},
		{"do": "face", "who": "other", "toward": RF},
		{"do": "sound", "cue": "slosh"},
		{"do": "walk", "who": "other", "to": RF, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.5},
		{"do": "face", "who": "other", "toward": F},
		{"do": "sound", "cue": "slosh"},
		{"do": "walk", "who": "other", "to": F, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.65},
		# Both spots are lit: the post glows like a goal and the scene goes on.
		{"do": "prop", "id": "ring_f", "alpha": 1.0, "time": 0.4},
		{"do": "prop", "id": "ring_post", "alpha": 1.0, "time": 0.4},
		{"do": "pose", "who": "other", "face": "happy", "for": 1.2},
		{"do": "pose", "who": "carrier", "face": "yay", "for": 1.0, "hop": 0.45},
		{"do": "wait", "time": 1.0},
		# The raft is sent out from the far bank on its rope, pushed along in
		# little shoves, the rope paying out behind it.
		{"do": "face", "who": "other", "toward": [-2.4, 0.1, 4.35]},
		{"do": "pose", "who": "other", "face": "yay", "for": 2.4, "cheer": true},
		{"do": "sound", "cue": "slosh"},
		{"do": "prop", "id": "raft", "to": [-2.6, 0.02, 4.20], "time": 0.9, "ease": "out"},
		{"do": "prop", "id": "raft_wake", "to": [-2.6, 0.012, 4.20], "time": 0.9, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-2.6, 0.165, 4.20], "time": 0.9, "ease": "out"},
		{"do": "wait", "time": 1.0},
		{"do": "sound", "cue": "rope_creak"},
		{"do": "sound", "cue": "slosh"},
		{"do": "prop", "id": "raft", "to": [-2.85, 0.02, 4.00], "time": 0.9, "ease": "out"},
		{"do": "prop", "id": "raft_wake", "to": [-2.85, 0.012, 4.00], "time": 0.9, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-2.85, 0.165, 4.00], "time": 0.9, "ease": "out"},
		{"do": "pose", "who": "carrier", "face": "curious", "for": 1.6},
		{"do": "wait", "time": 1.0},
		# The rope runs out: it snaps taut, the raft jolts and bobs, the rope twangs.
		{"do": "sound", "cue": "rope_creak"},
		{"do": "prop", "id": "raft", "to": [-3.1, 0.02, 3.75], "time": 0.7, "ease": "out"},
		{"do": "prop", "id": "raft_wake", "to": [-3.1, 0.012, 3.75], "time": 0.7, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-3.1, 0.165, 3.75], "time": 0.7, "ease": "out"},
		{"do": "wait", "time": 0.7},
		{"do": "mark", "id": "snag"},
		{"do": "sound", "cue": "rope_twang"},
		{"do": "shake", "amount": 0.9, "for": 0.45},
		{"do": "prop", "id": "raft", "to": [-3.0, -0.12, 3.80], "time": 0.12, "ease": "out"},
		{"do": "prop", "id": "raft_wake", "to": [-3.0, 0.012, 3.80], "time": 0.12, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-3.0, 0.025, 3.80], "time": 0.12, "ease": "out"},
		{"do": "pose", "who": "carrier", "face": "surprised", "for": 1.0, "bump": true},
		{"do": "pose", "who": "other", "face": "gasp", "for": 1.2},
		{"do": "shake", "amount": 0.8, "for": 0.5},
		{"do": "wait", "time": 0.12},
		{"do": "prop", "id": "raft", "to": [-3.0, 0.1, 3.80], "time": 0.14, "ease": "out"},
		{"do": "prop", "id": "raft_wake", "to": [-3.0, 0.012, 3.80], "time": 0.14, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-3.0, 0.245, 3.80], "time": 0.14, "ease": "out"},
		{"do": "wait", "time": 0.14},
		{"do": "prop", "id": "raft", "to": [-3.0, -0.03, 3.80], "time": 0.13, "ease": "inout"},
		{"do": "prop", "id": "raft_wake", "to": [-3.0, 0.012, 3.80], "time": 0.13, "ease": "inout"},
		{"do": "prop", "id": "seat", "to": [-3.0, 0.115, 3.80], "time": 0.13, "ease": "inout"},
		{"do": "wait", "time": 0.13},
		{"do": "prop", "id": "raft", "to": SNAG, "time": 0.3, "ease": "back"},
		{"do": "prop", "id": "raft_wake", "to": [-3.0, 0.012, 3.80], "time": 0.3, "ease": "back"},
		{"do": "prop", "id": "seat", "to": [-3.0, 0.165, 3.80], "time": 0.3, "ease": "back"},
		{"do": "wait", "time": 0.6},
		# The carrier crouches ready and the Jump prompt comes up: the clock waits here for the player.
		{"do": "face", "who": "carrier", "toward": DECK},
		{"do": "pose", "who": "carrier", "face": "normal", "for": 60.0, "rest": "ready"},
		{"do": "pose", "who": "other", "face": "please", "for": 60.0},
		{"do": "camera", "frame": ["carrier", "other", [-3.0, 0.1, 3.80]], "margin": 0.8, "time": 0.9},
		{"do": "wait", "time": 0.9},
		{"do": "mark", "id": "ready"},
		{"do": "hold", "id": "jump", "window": 4.0, "miss": "miss"},
		# A tap: the spring and a real hop onto the raft, pipsport held overhead.
		{"do": "camera", "at": [-2.5, 0.7, 4.8], "size": 3.6, "time": 0.9},
		{"do": "pose", "who": "carrier", "face": "yay", "for": 1.2, "rest": "rest", "hop": 0.75},
		{"do": "move", "who": "carrier", "to": DECK, "time": 0.75, "arc": 0.6, "carried": true, "ease": "linear"},
		{"do": "prop", "id": "seat", "alpha": 0.0, "time": 0.3},
		{"do": "wait", "time": 0.75},
		# The raft dips under the landing and the pipsport slips off.
		{"do": "sound", "cue": "slosh"},
		{"do": "shake", "amount": 0.7, "for": 0.4},
		{"do": "prop", "id": "raft", "to": [-3.0, -0.06, 3.80], "time": 0.15, "ease": "out"},
		{"do": "prop", "id": "raft_wake", "to": [-3.0, 0.012, 3.80], "time": 0.15, "ease": "out"},
		{"do": "pose", "who": "carrier", "face": "gasp", "for": 1.6, "wobble": {"amp": 0.22, "rate": 1.7, "for": 1.4}},
		{"do": "wait", "time": 0.15},
		{"do": "prop", "id": "raft", "to": [-3.0, 0.02, 3.80], "time": 0.5, "ease": "back"},
		{"do": "prop", "id": "raft_wake", "to": [-3.0, 0.012, 3.80], "time": 0.5, "ease": "back"},
		{"do": "wait", "time": 0.5},
		{"do": "prop", "id": "pipsport", "follow": ""},
		{"do": "prop", "id": "pipsport", "to": [-2.6, 0.06, 5.0], "time": 0.7, "ease": "in", "arc": 0.25},
		{"do": "wait", "time": 0.7},
		{"do": "sound", "cue": "ending_splash"},
		{"do": "tint", "color": "ffffff", "alpha": 0.12, "time": 0.06},
		# The ring and the spray fade in with the splash and out again; neither pops.
		{"do": "prop", "id": "ripple", "to": [-2.6, 0.016, 5.0], "time": 0.0},
		{"do": "prop", "id": "ripple", "alpha": 0.7, "time": 0.12},
		{"do": "prop", "id": "splash", "to": [-2.6, 0.06, 5.0], "time": 0.0},
		{"do": "prop", "id": "splash", "alpha": 0.8, "time": 0.12},
		{"do": "wait", "time": 0.12},
		{"do": "prop", "id": "ripple", "alpha": 0.0, "time": 1.2},
		{"do": "prop", "id": "splash", "to": [-2.6, 0.45, 5.0], "time": 0.7, "ease": "out"},
		{"do": "prop", "id": "splash", "alpha": 0.0, "time": 0.7},
		{"do": "wait", "time": 0.08},
		{"do": "tint", "color": "ffffff", "alpha": 0.0, "time": 0.5, "ease": "out"},
		{"do": "wait", "time": 0.6},
		# The pipsport floats off downstream into the fog; the camera goes with it.
		# Both pips gasp, then droop and watch it go.
		{"do": "prop", "id": "pipsport", "to": [-1.7, 0.06, 8.50], "time": 4.2, "ease": "linear", "spin": 25.0},
		{"do": "prop", "id": "fog", "alpha": 0.6, "time": 2.2},
		{"do": "prop", "id": "fog2", "alpha": 0.5, "time": 2.2},
		{"do": "prop", "id": "fog3", "alpha": 0.6, "time": 2.2},
		{"do": "face", "who": "carrier", "toward": [-1.7, 0.16, 8.50]},
		{"do": "face", "who": "other", "toward": [-1.7, 0.16, 8.50]},
		{"do": "pose", "who": "carrier", "face": "gasp", "for": 0.9},
		{"do": "pose", "who": "other", "face": "huh", "for": 0.9},
		{"do": "camera", "at": [-2.2, 0.3, 5.90], "size": 5.6, "time": 1.6, "orbit": 14},
		{"do": "wait", "time": 1.2},
		{"do": "pose", "who": "carrier", "face": "sad", "for": 60.0, "rest": "slump"},
		{"do": "pose", "who": "other", "face": "sad", "for": 60.0, "rest": "slump"},
		{"do": "camera", "frame": ["carrier", "other"], "margin": 0.4, "time": 1.4},
		{"do": "tint", "color": "dfe9ea", "alpha": 0.3, "time": 2.0},
		{"do": "wait", "time": 1.6},
		{"do": "prop", "id": "pipsport", "alpha": 0.0, "time": 0.8},
		{"do": "wait", "time": 1.4},
		# Sorry to leave it, they hop back the way they came (the carrier's one
		# jump off the raft, then the rocks), the other a rock behind, to where
		# the play left them; the bars and the wash leave as the camera glides home.
		{"do": "camera", "frame": [[-7.2, 0.3, 4.30], [-1.2, 0.3, 6.30]], "margin": 1.0, "time": 1.0, "orbit": -8},
		{"do": "tint", "color": "dfe9ea", "alpha": 0.0, "time": 1.0},
		{"do": "pose", "who": "carrier", "rest": "rest"},
		{"do": "pose", "who": "other", "rest": "rest"},
		{"do": "face", "who": "carrier", "toward": N},
		{"do": "pose", "who": "carrier", "hop": 0.75},
		{"do": "move", "who": "carrier", "to": N, "time": 0.75, "arc": 0.6, "carried": true, "ease": "linear"},
		{"do": "walk", "who": "other", "to": RF, "speed": 1.6, "together": true},
		{"do": "walk", "who": "other", "to": S3, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.75},
		{"do": "walk", "who": "carrier", "to": C1, "speed": 1.6, "together": true},
		{"do": "walk", "who": "other", "to": S2, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.7},
		{"do": "walk", "who": "carrier", "to": C0, "speed": 1.6, "together": true},
		{"do": "walk", "who": "other", "to": S1, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.7},
		{"do": "bars", "show": false, "time": 0.8},
		{"do": "camera", "home": true, "time": 1.0},
		{"do": "walk", "who": "carrier", "to": EDGE_C, "speed": 1.6, "together": true},
		{"do": "walk", "who": "other", "to": C1, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.7},
		{"do": "walk", "who": "carrier", "to": "home", "hop": 0.08, "together": true},
		{"do": "walk", "who": "other", "to": C0, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.7},
		{"do": "walk", "who": "other", "to": EDGE_O, "hop": 0.08},
		{"do": "walk", "who": "other", "to": "home", "hop": 0.08},
		{"do": "stop"},
		{"do": "wait", "time": 0.05},
		# A missed jump (the window ran out): the carrier springs, hops short,
		# drops into the pool with a splash, wades back to the rock, climbs up and
		# shakes off; then the scene goes back to the hold, the ring full.
		{"do": "mark", "id": "miss"},
		{"do": "restore", "id": "ready"},
		{"do": "prop", "id": "pipsport", "follow": "carrier"},
		{"do": "pose", "who": "carrier", "face": "nervous", "for": 1.0, "rest": "rest", "hop": 0.6},
		{"do": "move", "who": "carrier", "to": SHORT, "time": 0.6, "arc": 0.5, "carried": true, "ease": "linear"},
		{"do": "wait", "time": 0.62},
		{"do": "sound", "cue": "ending_splash"},
		{"do": "tint", "color": "ffffff", "alpha": 0.12, "time": 0.06},
		{"do": "prop", "id": "ripple", "to": [-4.0, 0.016, 4.2], "time": 0.0},
		{"do": "prop", "id": "ripple", "alpha": 0.7, "time": 0.12},
		{"do": "prop", "id": "splash", "to": [-4.0, 0.06, 4.2], "time": 0.0},
		{"do": "prop", "id": "splash", "alpha": 0.8, "time": 0.12},
		{"do": "shake", "amount": 0.5, "for": 0.4},
		{"do": "pose", "who": "carrier", "face": "surprised", "for": 1.2},
		{"do": "pose", "who": "other", "face": "gasp", "for": 1.4},
		{"do": "wait", "time": 0.12},
		{"do": "prop", "id": "ripple", "alpha": 0.0, "time": 1.2},
		{"do": "prop", "id": "splash", "to": [-4.0, 0.45, 4.2], "time": 0.7, "ease": "out"},
		{"do": "prop", "id": "splash", "alpha": 0.0, "time": 0.7},
		{"do": "wait", "time": 0.08},
		{"do": "tint", "color": "ffffff", "alpha": 0.0, "time": 0.5, "ease": "out"},
		{"do": "wait", "time": 0.9},
		# Wading back to the near rock through the water, then climbing up.
		{"do": "walk", "who": "carrier", "to": WADE, "speed": 1.1},
		{"do": "sound", "cue": "slosh"},
		{"do": "pose", "who": "carrier", "hop": 0.6},
		{"do": "move", "who": "carrier", "to": N, "time": 0.6, "arc": 0.6, "carried": true, "ease": "out"},
		{"do": "wait", "time": 0.6},
		{"do": "pose", "who": "carrier", "face": "giggle", "for": 1.4, "wobble": {"amp": 0.18, "rate": 2.4, "for": 1.2}},
		{"do": "sound", "cue": "drip"},
		{"do": "pose", "who": "other", "face": "please", "for": 60.0},
		{"do": "wait", "time": 1.3},
		# A second try: crouch ready again.
		{"do": "face", "who": "carrier", "toward": DECK},
		{"do": "wait", "time": 0.3},
		{"do": "restore", "id": "ready"},
		{"do": "prop", "id": "pipsport", "follow": "carrier"},
		{"do": "loop", "to": "ready"},
	],
}
