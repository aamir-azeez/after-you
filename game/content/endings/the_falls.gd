extends RefCounted
## The Falls' ending (services/ending_scene.gd has the format). It plays at the
## falls' foot (the dressing's "falls_pool" anchor). The level itself stands the
## pool's whole set all the time, so none of it appears when the scene starts:
## the mossy stepping rocks, a short wooden dock off the lookout, and the rope
## post on its rock (the props marked "standing", built by the dressing's
## "ending_set", kit/ending_set.gd). The scene adds only what moves: the raft
## and its rope, the real pipsport in place of the world's, and the fog banks it
## floats into. The carrier (the pip holding the pipsport) is the one who
## jumps. Everything sits well clear of the falls' rock (its foot is 1.1 m from
## the anchor, toward the falls).
##   1. Both pips walk from wherever they ended the level (to the lookout's
##      east edge). The carrier, both hands on the pipsport, walks the dock out
##      to the big rock (stones take both hands); the other follows onto the
##      dock's end. A spot lights (a goal ring) the moment its pip is on it.
##   2. The other hops the stepping rocks on to the rope post's rock, and every
##      hop is its own quick prompt: it crouches ready and the Jump pill asks
##      for the leap (window HOP_WINDOW s). A tap and it springs across in the
##      game's own stone hop (kit/stone_hops.gd, lifted and squashed on
##      landing); a window that runs out plays that hop's miss: the other falls
##      short into the pool, wades back to its stone, climbs up and shakes off,
##      and the prompt is back, its ring full again (no fail state).
##   3. The other sends the raft out from the far bank, a rope trailing from
##      the post. The raft shows the pipsport's dotted outline (the item
##      pedestal's convention) so the carrier knows to step on with it.
##   4. The rope pays out, runs out and snaps taut: the raft snags one hop
##      short of the carrier, jolts and bobs, and the rope twangs.
##   5. A "hold": the carrier crouches ready and the Jump pill sits in Finish's
##      place, its ring draining over 4 s (presentation/ending_player.gd).
##      Nothing is recorded or sent. A tap plays on; a window that runs out
##      plays the miss below, and the scene is back here, the ring full again.
##   6. The hop: the carrier springs onto the raft, it dips, the pipsport slips
##      off, dips under and bobs back up in a splash of drops, foam and rings,
##      and floats away into the fog, turning and tilting as it goes, while the
##      camera follows it; both pips droop and watch it go; the bars and the
##      wash leave as the camera glides home.
## The raft and the pipsport float as the water's own look has everything
## float (kit/floats.gd, the water's rings from `ripple_from`); no flat disc is
## left lying on the water under anything.
## The scene is a function of time like any other. The branches after `stop`
## are only played when jumped to, and start with a `restore`.

const MODEL := "res://assets/models/falls_raft.glb"
const ROCK := {"stone": "8b8f7e", "stone_light": "9ea08c", "stone_dark": "5f6457", "moss": "6f8f5a", "moss_dark": "56734a", "stone_wet": "4d5a52", "lichen": "c3c07e"}
## The lookout's east edge, where the pips step off it (0.4 m over the pool).
const EDGE_C := [-7.45, 0.4, 4.00]
const EDGE_O := [-7.45, 0.4, 4.85]
## The dock off the lookout (its walking top 0.26 m over the pool), and the lanes the pips walk it by.
const DOCK_TOP := 0.26
const DK_C1 := [-6.7, 0.26, 4.30]
const DK_C2 := [-5.55, 0.26, 4.30]
const DK_O1 := [-6.7, 0.26, 4.75]
const DK_O := [-5.45, 0.26, 4.85]
## The stones' tops (measured from the rock meshes, so a pip stands ON each): the big near rock, the stepping rocks,
## the far rock, then the flat top of the rope post's rock beside the post (not in it).
const N := [-4.8, 0.169, 4.40]
const S1 := [-4.75, 0.166, 5.45]
const S2 := [-3.75, 0.163, 5.75]
const S3 := [-2.75, 0.161, 5.75]
const RF := [-1.65, 0.169, 5.80]
const F := [-0.92, 0.165, 5.14]
const SNAG := [-3.0, 0.02, 3.80]
const DECK := [-3.0, 0.15, 3.80]
const RAFT_YAW := -15
## Where the carrier's missed hop drops into the pool, and where it wades to.
const SHORT := [-4.0, -0.28, 4.20]
const WADE := [-4.1, -0.28, 5.0]
## Where the other's missed hops drop (SHORT_k) and wade to (WADE_k), hop k from the stone before to the next.
const SHORT_0 := [-5.17, -0.28, 5.23]
const WADE_0 := [-5.47, -0.28, 5.16]
const SHORT_1 := [-4.28, -0.28, 5.7]
const WADE_1 := [-4.62, -0.28, 5.75]
const SHORT_2 := [-3.25, -0.28, 5.85]
const WADE_2 := [-3.55, -0.28, 6]
const SHORT_3 := [-2.2, -0.28, 6.1]
const WADE_3 := [-2.54, -0.28, 6.01]
const SHORT_4 := [-0.98, -0.28, 5.72]
const WADE_4 := [-1.2, -0.28, 6.4]
## How long each hop's prompt waits (s), and how fast the other crosses a gap when it springs (m/s).
const HOP_WINDOW := 3.0
const HOP_SPEED := 2.0
## Where the pipsport rests afloat (its keel a little under the surface) and the water's own surface.
const AFLOAT := -0.02

const DATA := {
	"cast": {"holds": "pipsport", "fallback": "p0"},
	"origin": "falls_pool",
	# The crossing the other hops: it lifts in the game's own stepping-stone hop between the spots.
	"hops": [
		{"kind": "stone", "spots": [{"at": DK_O, "radius": 0.0}, {"prop": "rock_s1", "radius": 0.2}, {"prop": "rock_s2", "radius": 0.2}, {"prop": "rock_s3", "radius": 0.2}, {"prop": "rock_f", "radius": 0.35}, {"at": F, "radius": 0.15}]},
	],
	"props": {
		# The set the level stands (never built or faded in here): rocks standing in the pool (pool floor to
		# 0.18 m over the water, a mossy top), the dock, and the rope post on its rock. Still things in the
		# water make no rings of their own (the water look rings only what moves).
		"dock": {"shape": "dock", "standing": true, "size": [2.2, 1.0], "at": [-6.4, DOCK_TOP, 4.5], "bed": -0.6},
		"rock_n": {"shape": "model", "standing": true, "model": MODEL, "part": "falls_rock_big_a", "colors": ROCK, "scale": 1.0, "rot": [0.8, 0, -0.6], "at": [-4.8, 0.010, 4.40]},
		"rock_s1": {"shape": "model", "standing": true, "model": MODEL, "part": "falls_rock_small_d", "colors": ROCK, "scale": 0.82, "rot": [1.0, 95, 1.8], "at": [-4.75, 0.039, 5.45]},
		"rock_s2": {"shape": "model", "standing": true, "model": MODEL, "part": "falls_rock_small_a", "colors": ROCK, "scale": 0.72, "rot": [-1.6, 250, 0.9], "at": [-3.75, 0.055, 5.75]},
		"rock_s3": {"shape": "model", "standing": true, "model": MODEL, "part": "falls_rock_small_e", "colors": ROCK, "scale": 0.88, "rot": [1.3, 20, -1.4], "at": [-2.75, 0.029, 5.75]},
		"rock_f": {"shape": "model", "standing": true, "model": MODEL, "part": "falls_rock_big_c", "colors": ROCK, "scale": 1.1, "rot": [-0.7, 130, 1.0], "at": [-1.65, -0.006, 5.80]},
		"rock_post": {"shape": "model", "standing": true, "model": MODEL, "part": "falls_rock_big_b", "colors": ROCK, "scale": 0.92, "rot": [0.9, 210, 0.7], "at": [-0.75, 0.023, 4.95]},
		"post": {"shape": "model", "standing": true, "model": "res://assets/models/mooring_post.glb", "part": "mooring_post", "colors": {"wood": "8a6a4a", "wood_dark": "5f4733", "rope": "d1b98c"}, "scale": 1.3, "at": [-0.75, 0.17, 4.95]},
		# The goal's cream ring, lit by its alpha while a pip is on the spot.
		"ring_n": {"shape": "ring", "size": [0.32], "at": [-4.8, 0.195, 4.40], "alpha": 0.0},
		"ring_f": {"shape": "ring", "size": [0.36], "at": [-0.92, 0.19, 5.14], "alpha": 0.0},
		"ring_post": {"shape": "ring", "size": [0.24], "at": [-0.75, 0.195, 4.95], "alpha": 0.0},
		"raft": {"shape": "model", "model": MODEL, "part": "falls_raft", "colors": {"log_wood": "9b7653", "log_dark": "7e5f44", "log_end": "d8bd8e", "log_ring": "b08e63", "plank": "b8925f", "beam": "6f533c", "rope": "d1b98c", "moss": "6f8f5a", "moss_dark": "56734a"}, "at": [-2.4, 0.02, 4.35], "rot": [0, RAFT_YAW, 0], "floats": "raft", "afloat": true, "tilt": 1.0},
		"seat": {"shape": "outline", "style": "pipsport", "at": [-2.4, 0.165, 4.35], "rot": [0, RAFT_YAW, 0]},
		"rope": {"shape": "rope", "from": [-1.062, 1.015, 4.95], "to": "raft", "tie": [0.6, 0.106, 0], "length": 2.11, "twang": "snag", "at": [0, 0, 0]},
		"pipsport": {"shape": "item", "style": "pipsport", "at": [-4.5, 1.22, 4.40], "rot": [0, -15, 0], "floats": "flat", "bob": 0.04, "tilt": 6.0},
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
		# The carrier, both hands on the pipsport, walks the dock out to the big rock; the other follows onto the dock's end.
		{"do": "walk", "who": "carrier", "to": N, "via": [DK_C1, DK_C2], "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.5},
		{"do": "walk", "who": "other", "to": DK_O, "via": [DK_O1], "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.7},
		{"do": "face", "who": "carrier", "toward": [-3.0, 0.2, 3.80]},
		{"do": "wait", "time": 0.4},
		{"do": "camera", "frame": [[-5.4, 0.3, 3.70], [-0.2, 0.3, 6.30], [-3.0, 0.1, 3.50]], "margin": 0.9, "time": 1.4, "orbit": -8},
		{"do": "prop", "id": "ring_n", "alpha": 1.0, "time": 0.4},
		{"do": "pose", "who": "carrier", "face": "happy", "for": 1.2},
		{"do": "wait", "time": 0.4},
		{"do": "face", "who": "carrier", "toward": "other"},
		{"do": "wait", "time": 0.2},
		# Hop 1: the other crouches ready, the Jump prompt asks for the leap to the next stone, and it springs across.
		{"do": "face", "who": "other", "toward": S1},
		{"do": "pose", "who": "other", "face": "normal", "for": 60.0, "rest": "ready"},
		{"do": "wait", "time": 0.1},
		{"do": "mark", "id": "ready_0"},
		{"do": "hold", "id": "hop_0", "window": HOP_WINDOW, "miss": "miss_0", "who": "other"},
		{"do": "pose", "who": "other", "rest": "rest"},
		{"do": "walk", "who": "other", "to": S1, "speed": HOP_SPEED},
		{"do": "wait", "time": 0.15},
		# Hop 2: the other crouches ready, the Jump prompt asks for the leap to the next stone, and it springs across.
		{"do": "face", "who": "other", "toward": S2},
		{"do": "pose", "who": "other", "face": "normal", "for": 60.0, "rest": "ready"},
		{"do": "wait", "time": 0.3},
		{"do": "mark", "id": "ready_1"},
		{"do": "hold", "id": "hop_1", "window": HOP_WINDOW, "miss": "miss_1", "who": "other"},
		{"do": "pose", "who": "other", "rest": "rest"},
		{"do": "walk", "who": "other", "to": S2, "speed": HOP_SPEED},
		{"do": "wait", "time": 0.15},
		# Hop 3: the other crouches ready, the Jump prompt asks for the leap to the next stone, and it springs across.
		{"do": "face", "who": "other", "toward": S3},
		{"do": "pose", "who": "other", "face": "normal", "for": 60.0, "rest": "ready"},
		{"do": "wait", "time": 0.3},
		{"do": "mark", "id": "ready_2"},
		{"do": "hold", "id": "hop_2", "window": HOP_WINDOW, "miss": "miss_2", "who": "other"},
		{"do": "pose", "who": "other", "rest": "rest"},
		{"do": "walk", "who": "other", "to": S3, "speed": HOP_SPEED},
		{"do": "wait", "time": 0.15},
		# Hop 4: the other crouches ready, the Jump prompt asks for the leap to the next stone, and it springs across.
		{"do": "face", "who": "other", "toward": RF},
		{"do": "pose", "who": "other", "face": "normal", "for": 60.0, "rest": "ready"},
		{"do": "wait", "time": 0.3},
		{"do": "mark", "id": "ready_3"},
		{"do": "hold", "id": "hop_3", "window": HOP_WINDOW, "miss": "miss_3", "who": "other"},
		{"do": "pose", "who": "other", "rest": "rest"},
		{"do": "walk", "who": "other", "to": RF, "speed": HOP_SPEED},
		{"do": "wait", "time": 0.15},
		# Hop 5: the other crouches ready, the Jump prompt asks for the leap to the next stone, and it springs across.
		{"do": "face", "who": "other", "toward": F},
		{"do": "pose", "who": "other", "face": "normal", "for": 60.0, "rest": "ready"},
		{"do": "wait", "time": 0.3},
		{"do": "mark", "id": "ready_4"},
		{"do": "hold", "id": "hop_4", "window": HOP_WINDOW, "miss": "miss_4", "who": "other"},
		{"do": "pose", "who": "other", "rest": "rest"},
		{"do": "walk", "who": "other", "to": F, "speed": HOP_SPEED},
		{"do": "wait", "time": 0.15},
		{"do": "wait", "time": 0.25},
		# Both spots are lit: the post glows like a goal and the scene goes on.
		{"do": "prop", "id": "ring_f", "alpha": 1.0, "time": 0.4},
		{"do": "prop", "id": "ring_post", "alpha": 1.0, "time": 0.4},
		{"do": "pose", "who": "other", "face": "happy", "for": 1.2},
		{"do": "pose", "who": "carrier", "face": "yay", "for": 1.0, "hop": 0.45},
		{"do": "wait", "time": 0.4},
		# The raft is sent out from the far bank on its rope, pushed along in
		# little shoves, the rope paying out behind it.
		{"do": "face", "who": "other", "toward": [-2.4, 0.1, 4.35]},
		{"do": "pose", "who": "other", "face": "yay", "for": 2.4, "cheer": true},
		{"do": "sound", "cue": "slosh"},
		{"do": "prop", "id": "raft", "to": [-2.6, 0.02, 4.20], "time": 0.9, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-2.6, 0.165, 4.20], "time": 0.9, "ease": "out"},
		{"do": "wait", "time": 0.6},
		{"do": "sound", "cue": "rope_creak"},
		{"do": "sound", "cue": "slosh"},
		{"do": "prop", "id": "raft", "to": [-2.85, 0.02, 4.00], "time": 0.9, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-2.85, 0.165, 4.00], "time": 0.9, "ease": "out"},
		{"do": "pose", "who": "carrier", "face": "curious", "for": 1.6},
		{"do": "wait", "time": 0.6},
		# The rope runs out: it snaps taut, the raft jolts and bobs, the rope twangs.
		{"do": "sound", "cue": "rope_creak"},
		{"do": "prop", "id": "raft", "to": [-3.1, 0.02, 3.75], "time": 0.7, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-3.1, 0.165, 3.75], "time": 0.7, "ease": "out"},
		{"do": "wait", "time": 0.7},
		{"do": "mark", "id": "snag"},
		{"do": "sound", "cue": "rope_twang"},
		{"do": "shake", "amount": 0.9, "for": 0.45},
		{"do": "prop", "id": "raft", "to": [-3.0, -0.12, 3.80], "time": 0.12, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-3.0, 0.025, 3.80], "time": 0.12, "ease": "out"},
		{"do": "pose", "who": "carrier", "face": "surprised", "for": 1.0, "bump": true},
		{"do": "pose", "who": "other", "face": "gasp", "for": 1.2},
		{"do": "shake", "amount": 0.8, "for": 0.5},
		{"do": "wait", "time": 0.12},
		{"do": "prop", "id": "raft", "to": [-3.0, 0.1, 3.80], "time": 0.14, "ease": "out"},
		{"do": "prop", "id": "seat", "to": [-3.0, 0.245, 3.80], "time": 0.14, "ease": "out"},
		{"do": "wait", "time": 0.14},
		{"do": "prop", "id": "raft", "to": [-3.0, -0.03, 3.80], "time": 0.13, "ease": "inout"},
		{"do": "prop", "id": "seat", "to": [-3.0, 0.115, 3.80], "time": 0.13, "ease": "inout"},
		{"do": "wait", "time": 0.13},
		{"do": "prop", "id": "raft", "to": SNAG, "time": 0.3, "ease": "back"},
		{"do": "prop", "id": "seat", "to": [-3.0, 0.165, 3.80], "time": 0.3, "ease": "back"},
		{"do": "wait", "time": 0.6},
		# The carrier crouches ready and the Jump prompt comes up: the clock waits here for the player.
		{"do": "face", "who": "carrier", "toward": DECK},
		{"do": "pose", "who": "carrier", "face": "normal", "for": 60.0, "rest": "ready"},
		{"do": "pose", "who": "other", "face": "please", "for": 60.0},
		{"do": "camera", "frame": ["carrier", "other", [-3.0, 0.1, 3.80]], "margin": 0.8, "time": 0.9},
		{"do": "wait", "time": 0.9},
		{"do": "mark", "id": "ready"},
		{"do": "hold", "id": "jump", "window": 4.0, "miss": "miss", "who": "carrier"},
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
		{"do": "pose", "who": "carrier", "face": "gasp", "for": 1.6, "wobble": {"amp": 0.22, "rate": 1.7, "for": 1.4}},
		{"do": "wait", "time": 0.15},
		{"do": "prop", "id": "raft", "to": [-3.0, 0.02, 3.80], "time": 0.5, "ease": "back"},
		{"do": "wait", "time": 0.5},
		{"do": "prop", "id": "pipsport", "follow": ""},
		{"do": "prop", "id": "pipsport", "to": [-2.6, AFLOAT, 5.0], "time": 0.7, "ease": "in", "arc": 0.25},
		{"do": "wait", "time": 0.7},
		# It hits the water: a splash of drops, foam and rings, it dips under and bobs back up, afloat.
		{"do": "sound", "cue": "ending_splash"},
		{"do": "tint", "color": "ffffff", "alpha": 0.12, "time": 0.06},
		{"do": "splash", "at": [-2.6, 0.0, 5.0], "size": 0.5},
		{"do": "prop", "id": "pipsport", "to": [-2.6, -0.17, 5.0], "time": 0.13, "ease": "out"},
		{"do": "wait", "time": 0.13},
		{"do": "tint", "color": "ffffff", "alpha": 0.0, "time": 0.5, "ease": "out"},
		{"do": "prop", "id": "pipsport", "to": [-2.6, AFLOAT, 5.0], "time": 0.5, "ease": "back"},
		{"do": "prop", "id": "pipsport", "afloat": true, "spin": 12.0},
		{"do": "wait", "time": 0.8},
		# The pipsport floats off downstream into the fog, bobbing, turning and tilting; the camera goes with it.
		# Both pips gasp, then droop and watch it go.
		{"do": "prop", "id": "pipsport", "to": [-2.3, AFLOAT, 6.2], "time": 1.2, "ease": "linear"},
		{"do": "prop", "id": "fog", "alpha": 0.6, "time": 2.2},
		{"do": "prop", "id": "fog2", "alpha": 0.5, "time": 2.2},
		{"do": "prop", "id": "fog3", "alpha": 0.6, "time": 2.2},
		{"do": "face", "who": "carrier", "toward": [-1.7, 0.16, 8.50]},
		{"do": "face", "who": "other", "toward": [-1.7, 0.16, 8.50]},
		{"do": "pose", "who": "carrier", "face": "gasp", "for": 0.9},
		{"do": "pose", "who": "other", "face": "huh", "for": 0.9},
		{"do": "camera", "at": [-2.2, 0.3, 5.90], "size": 5.6, "time": 1.6, "orbit": 14},
		{"do": "wait", "time": 1.2},
		{"do": "prop", "id": "pipsport", "to": [-1.95, AFLOAT, 7.6], "time": 1.6, "ease": "linear"},
		{"do": "pose", "who": "carrier", "face": "sad", "for": 60.0, "rest": "slump"},
		{"do": "pose", "who": "other", "face": "sad", "for": 60.0, "rest": "slump"},
		{"do": "camera", "frame": ["carrier", "other"], "margin": 0.4, "time": 1.4},
		{"do": "tint", "color": "dfe9ea", "alpha": 0.3, "time": 2.0},
		{"do": "wait", "time": 1.6},
		{"do": "prop", "id": "pipsport", "to": [-1.7, AFLOAT, 8.6], "time": 1.4, "ease": "linear"},
		{"do": "prop", "id": "pipsport", "alpha": 0.0, "time": 0.8},
		{"do": "wait", "time": 1.4},
		# Sorry to leave it, they go back the way they came (the carrier's one
		# jump off the raft, then the dock; the other hops the rocks, then the dock),
		# to where the play left them; the bars and the wash leave as the camera glides home.
		{"do": "camera", "frame": [[-7.2, 0.3, 4.30], [-1.2, 0.3, 6.30]], "margin": 1.0, "time": 1.0, "orbit": -8},
		{"do": "tint", "color": "dfe9ea", "alpha": 0.0, "time": 1.0},
		{"do": "pose", "who": "carrier", "rest": "rest"},
		{"do": "pose", "who": "other", "rest": "rest"},
		{"do": "face", "who": "carrier", "toward": N},
		{"do": "pose", "who": "carrier", "hop": 0.75},
		{"do": "move", "who": "carrier", "to": N, "time": 0.75, "arc": 0.6, "carried": true, "ease": "linear"},
		{"do": "walk", "who": "other", "to": RF, "speed": 1.6, "together": true},
		{"do": "wait", "time": 0.75},
		{"do": "walk", "who": "other", "to": S3, "speed": 1.6},
		{"do": "walk", "who": "other", "to": S2, "speed": 1.6},
		{"do": "walk", "who": "other", "to": S1, "speed": 1.6},
		{"do": "bars", "show": false, "time": 0.8},
		{"do": "camera", "home": true, "time": 1.0},
		{"do": "walk", "who": "other", "to": DK_O, "speed": 1.6},
		{"do": "walk", "who": "carrier", "to": EDGE_C, "via": [DK_C2, DK_C1], "speed": 1.6, "together": true},
		{"do": "walk", "who": "other", "to": EDGE_O, "via": [DK_O1], "speed": 1.6},
		{"do": "wait", "time": 0.2},
		{"do": "walk", "who": "carrier", "to": "home", "hop": 0.08, "together": true},
		{"do": "walk", "who": "other", "to": "home", "hop": 0.08},
		{"do": "wait", "time": 0.7},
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
		{"do": "splash", "at": [-4.0, 0.0, 4.2], "size": 0.4},
		{"do": "shake", "amount": 0.5, "for": 0.4},
		{"do": "pose", "who": "carrier", "face": "surprised", "for": 1.2},
		{"do": "pose", "who": "other", "face": "gasp", "for": 1.4},
		{"do": "wait", "time": 0.12},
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
		# A missed hop 1: the other springs, falls short between the stones into the pool with a splash, wades back to its stone, climbs up and shakes off; then back to the prompt, the ring full.
		{"do": "mark", "id": "miss_0"},
		{"do": "restore", "id": "ready_0"},
		{"do": "pose", "who": "other", "face": "nervous", "for": 1.0, "rest": "rest", "hop": 0.6},
		{"do": "move", "who": "other", "to": SHORT_0, "time": 0.6, "arc": 0.5, "carried": true, "ease": "linear"},
		{"do": "wait", "time": 0.62},
		{"do": "sound", "cue": "ending_splash"},
		{"do": "tint", "color": "ffffff", "alpha": 0.1, "time": 0.06},
		{"do": "splash", "at": [-5.17, 0, 5.23], "size": 0.4},
		{"do": "shake", "amount": 0.4, "for": 0.35},
		{"do": "pose", "who": "other", "face": "surprised", "for": 1.2},
		{"do": "pose", "who": "carrier", "face": "gasp", "for": 1.4},
		{"do": "wait", "time": 0.12},
		{"do": "tint", "color": "ffffff", "alpha": 0.0, "time": 0.5, "ease": "out"},
		{"do": "wait", "time": 0.9},
		{"do": "walk", "who": "other", "to": WADE_0, "speed": 1.1},
		{"do": "sound", "cue": "slosh"},
		{"do": "pose", "who": "other", "hop": 0.6},
		{"do": "move", "who": "other", "to": DK_O, "time": 0.6, "arc": 0.6, "carried": true, "ease": "out"},
		{"do": "wait", "time": 0.6},
		{"do": "pose", "who": "other", "face": "giggle", "for": 1.4, "wobble": {"amp": 0.18, "rate": 2.4, "for": 1.2}},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 1.3},
		{"do": "face", "who": "other", "toward": S1},
		{"do": "restore", "id": "ready_0"},
		{"do": "loop", "to": "ready_0"},
		# A missed hop 2: the other springs, falls short between the stones into the pool with a splash, wades back to its stone, climbs up and shakes off; then back to the prompt, the ring full.
		{"do": "mark", "id": "miss_1"},
		{"do": "restore", "id": "ready_1"},
		{"do": "pose", "who": "other", "face": "nervous", "for": 1.0, "rest": "rest", "hop": 0.6},
		{"do": "move", "who": "other", "to": SHORT_1, "time": 0.6, "arc": 0.5, "carried": true, "ease": "linear"},
		{"do": "wait", "time": 0.62},
		{"do": "sound", "cue": "ending_splash"},
		{"do": "tint", "color": "ffffff", "alpha": 0.1, "time": 0.06},
		{"do": "splash", "at": [-4.28, 0, 5.7], "size": 0.4},
		{"do": "shake", "amount": 0.4, "for": 0.35},
		{"do": "pose", "who": "other", "face": "surprised", "for": 1.2},
		{"do": "pose", "who": "carrier", "face": "gasp", "for": 1.4},
		{"do": "wait", "time": 0.12},
		{"do": "tint", "color": "ffffff", "alpha": 0.0, "time": 0.5, "ease": "out"},
		{"do": "wait", "time": 0.9},
		{"do": "walk", "who": "other", "to": WADE_1, "speed": 1.1},
		{"do": "sound", "cue": "slosh"},
		{"do": "pose", "who": "other", "hop": 0.6},
		{"do": "move", "who": "other", "to": S1, "time": 0.6, "arc": 0.6, "carried": true, "ease": "out"},
		{"do": "wait", "time": 0.6},
		{"do": "pose", "who": "other", "face": "giggle", "for": 1.4, "wobble": {"amp": 0.18, "rate": 2.4, "for": 1.2}},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 1.3},
		{"do": "face", "who": "other", "toward": S2},
		{"do": "restore", "id": "ready_1"},
		{"do": "loop", "to": "ready_1"},
		# A missed hop 3: the other springs, falls short between the stones into the pool with a splash, wades back to its stone, climbs up and shakes off; then back to the prompt, the ring full.
		{"do": "mark", "id": "miss_2"},
		{"do": "restore", "id": "ready_2"},
		{"do": "pose", "who": "other", "face": "nervous", "for": 1.0, "rest": "rest", "hop": 0.6},
		{"do": "move", "who": "other", "to": SHORT_2, "time": 0.6, "arc": 0.5, "carried": true, "ease": "linear"},
		{"do": "wait", "time": 0.62},
		{"do": "sound", "cue": "ending_splash"},
		{"do": "tint", "color": "ffffff", "alpha": 0.1, "time": 0.06},
		{"do": "splash", "at": [-3.25, 0, 5.85], "size": 0.4},
		{"do": "shake", "amount": 0.4, "for": 0.35},
		{"do": "pose", "who": "other", "face": "surprised", "for": 1.2},
		{"do": "pose", "who": "carrier", "face": "gasp", "for": 1.4},
		{"do": "wait", "time": 0.12},
		{"do": "tint", "color": "ffffff", "alpha": 0.0, "time": 0.5, "ease": "out"},
		{"do": "wait", "time": 0.9},
		{"do": "walk", "who": "other", "to": WADE_2, "speed": 1.1},
		{"do": "sound", "cue": "slosh"},
		{"do": "pose", "who": "other", "hop": 0.6},
		{"do": "move", "who": "other", "to": S2, "time": 0.6, "arc": 0.6, "carried": true, "ease": "out"},
		{"do": "wait", "time": 0.6},
		{"do": "pose", "who": "other", "face": "giggle", "for": 1.4, "wobble": {"amp": 0.18, "rate": 2.4, "for": 1.2}},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 1.3},
		{"do": "face", "who": "other", "toward": S3},
		{"do": "restore", "id": "ready_2"},
		{"do": "loop", "to": "ready_2"},
		# A missed hop 4: the other springs, falls short between the stones into the pool with a splash, wades back to its stone, climbs up and shakes off; then back to the prompt, the ring full.
		{"do": "mark", "id": "miss_3"},
		{"do": "restore", "id": "ready_3"},
		{"do": "pose", "who": "other", "face": "nervous", "for": 1.0, "rest": "rest", "hop": 0.6},
		{"do": "move", "who": "other", "to": SHORT_3, "time": 0.6, "arc": 0.5, "carried": true, "ease": "linear"},
		{"do": "wait", "time": 0.62},
		{"do": "sound", "cue": "ending_splash"},
		{"do": "tint", "color": "ffffff", "alpha": 0.1, "time": 0.06},
		{"do": "splash", "at": [-2.2, 0, 6.1], "size": 0.4},
		{"do": "shake", "amount": 0.4, "for": 0.35},
		{"do": "pose", "who": "other", "face": "surprised", "for": 1.2},
		{"do": "pose", "who": "carrier", "face": "gasp", "for": 1.4},
		{"do": "wait", "time": 0.12},
		{"do": "tint", "color": "ffffff", "alpha": 0.0, "time": 0.5, "ease": "out"},
		{"do": "wait", "time": 0.9},
		{"do": "walk", "who": "other", "to": WADE_3, "speed": 1.1},
		{"do": "sound", "cue": "slosh"},
		{"do": "pose", "who": "other", "hop": 0.6},
		{"do": "move", "who": "other", "to": S3, "time": 0.6, "arc": 0.6, "carried": true, "ease": "out"},
		{"do": "wait", "time": 0.6},
		{"do": "pose", "who": "other", "face": "giggle", "for": 1.4, "wobble": {"amp": 0.18, "rate": 2.4, "for": 1.2}},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 1.3},
		{"do": "face", "who": "other", "toward": RF},
		{"do": "restore", "id": "ready_3"},
		{"do": "loop", "to": "ready_3"},
		# A missed hop 5: the other springs, falls short between the stones into the pool with a splash, wades back to its stone, climbs up and shakes off; then back to the prompt, the ring full.
		{"do": "mark", "id": "miss_4"},
		{"do": "restore", "id": "ready_4"},
		{"do": "pose", "who": "other", "face": "nervous", "for": 1.0, "rest": "rest", "hop": 0.6},
		{"do": "move", "who": "other", "to": SHORT_4, "time": 0.6, "arc": 0.5, "carried": true, "ease": "linear"},
		{"do": "wait", "time": 0.62},
		{"do": "sound", "cue": "ending_splash"},
		{"do": "tint", "color": "ffffff", "alpha": 0.1, "time": 0.06},
		{"do": "splash", "at": [-0.98, 0, 5.72], "size": 0.4},
		{"do": "shake", "amount": 0.4, "for": 0.35},
		{"do": "pose", "who": "other", "face": "surprised", "for": 1.2},
		{"do": "pose", "who": "carrier", "face": "gasp", "for": 1.4},
		{"do": "wait", "time": 0.12},
		{"do": "tint", "color": "ffffff", "alpha": 0.0, "time": 0.5, "ease": "out"},
		{"do": "wait", "time": 0.9},
		{"do": "walk", "who": "other", "to": WADE_4, "speed": 1.1},
		{"do": "sound", "cue": "slosh"},
		{"do": "pose", "who": "other", "hop": 0.6},
		{"do": "move", "who": "other", "to": RF, "time": 0.6, "arc": 0.6, "carried": true, "ease": "out"},
		{"do": "wait", "time": 0.6},
		{"do": "pose", "who": "other", "face": "giggle", "for": 1.4, "wobble": {"amp": 0.18, "rate": 2.4, "for": 1.2}},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 1.3},
		{"do": "face", "who": "other", "toward": F},
		{"do": "restore", "id": "ready_4"},
		{"do": "loop", "to": "ready_4"},
	],
}
