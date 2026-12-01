extends RefCounted
## Fog Marsh's ending (services/ending_scene.gd has the format): the fog clears
## as the pips walk over the post office's bridge to the stamp desk, the soggy
## pipsport is set on the desk and stamped, both pips hold it up, then the fog
## lifts off a rocket standing on its own landing in the marsh. The pips walk to it with
## the pipsport, go in at its hatch, and it blasts off: next, Space.
## It plays at the post office's stamp desk (the dressing's "stamp_desk"
## anchor, the desk's foot). The pips start where the level left them (the goal
## on the north deck) and walk the way they would in play. The scene adds the
## stamp and its print (Blender models, models/marsh_stamp.py), its landing out in
## the marsh with its rocket (models/marsh_rocket_v3b.py), clouds for the fog, the
## smoke and the flame, and the real pipsport in place of the world's.
const PlayerCopy = preload("res://presentation/player_copy.gd")

const MODEL := "res://assets/models/marsh_rocket.glb"
const STAMP := "res://assets/models/marsh_stamp.glb"
## Weathered and marsh-built: the post office's boards and the marsh's greens, the paint gone dull and mossy.
const COLORS := {"hull": "b1a68b", "nose": "7f8d88", "teal": "5f8672", "gold": "b08a48", "glass": "a8c7cf", "inside": "2f261f",
	"nozzle": "5a4636", "door": "7d6a4c", "beacon": "ffe29a", "pad": "7a6648", "pad_dark": "4d3f2f", "ring": "e8c47a", "reed": "6f8f52", "moss": "5f7d3e",
	"grime": "3f3b2d", "board": "6b5238", "patch": "6f8a5e", "plank": "c9a46a", "rope": "c4aa78", "iron": "3e4447", "rust": "94593b", "tin": "93988f"}
const STAMP_COLORS := {"wood": "b98f5a", "handle": "6b5038", "rubber": "c0504d", "ink": "c0504d", "paper": "f7ecd0"}
## The marsh's own fog colour (kit/fog_cover.gd lit_tint), for the fog over the rocket.
const FOG := "d6e6e0"
## The rocket stands on its own marsh landing, this far along from the desk (x); it is out in the marsh behind the office (z -5.2).
const RX := 7.3
## The rocket is built a little under full size so it does not dwarf the marsh (every rocket part and its landing is drawn at this scale).
const S := 0.8
## A hopping walk: a clear arc and a squash and stretch each hop.

const DATA := {
	"cast": {"holds": "pipsport", "fallback": "p0"},
	"origin": "stamp_desk",
	"props": {
		"pipsport": {"shape": "item", "style": "pipsport", "at": [1.17, 1.06, 0.25]},
		# The stamp comes down on the pipsport's cover, below its crest; the print rides the pipsport wherever it goes.
		"stamp": {"shape": "model", "model": STAMP, "part": "marsh_stamp", "colors": STAMP_COLORS, "scale": 1.8, "at": [0.0, 1.4, 0.132], "alpha": 0.0},
		"mark": {"shape": "model", "model": STAMP, "part": "marsh_mark", "colors": STAMP_COLORS, "scale": 2.6, "at": [1.17, 1.0985, 0.305], "alpha": 0.0, "ride": "pipsport"},
		"pad": {"shape": "model", "model": MODEL, "part": "rocket_pad", "colors": COLORS, "scale": S, "at": [RX, -0.3, -5.2], "shown": false},
		"rocket": {"shape": "model", "model": MODEL, "part": "rocket_body", "colors": COLORS, "scale": S, "at": [RX, -0.3, -5.2], "shown": false},
		"fins": {"shape": "model", "model": MODEL, "part": "rocket_fins", "colors": COLORS, "scale": S, "at": [RX, -0.3, -5.2], "ride": "rocket", "shown": false},
		"door": {"shape": "model", "model": MODEL, "part": "rocket_door", "colors": COLORS, "scale": S, "at": [RX - 0.45 * S, -0.3, -5.2 + 1.35 * S], "ride": "rocket", "shown": false},
		"window": {"shape": "model", "model": MODEL, "part": "rocket_window", "colors": COLORS, "scale": S, "glow": 0.9, "glow_color": "bfe9f4", "at": [RX, -0.3 + 2.7 * S, -5.2 + 1.18 * S], "ride": "rocket", "shown": false},
		"beacon": {"shape": "model", "model": MODEL, "part": "rocket_beacon", "colors": COLORS, "scale": S, "glow": 3.0, "glow_color": "ffd27a", "at": [RX, -0.3 + 6.42 * S, -5.2], "ride": "rocket", "shown": false},
		# Fog over the rocket: a floor of mist on the deck and five banks, wide at the foot and narrowing to over the nose, each a little off
		# the one below so the mass billows. They hide the rocket completely until they lift, soft at every edge.
		"fog_floor": {"shape": "cloud", "size": [1.25], "count": 34, "spread": [3.5, 0.15, 3.0], "color": FOG, "at": [RX, 0.25, -5.2]},
		"fog_a": {"shape": "cloud", "size": [1.9], "count": 34, "spread": [3.4, 0.5, 2.9], "color": FOG, "at": [RX - 0.5, 1.0, -5.2]},
		"fog_b": {"shape": "cloud", "size": [2.1], "count": 30, "spread": [2.5, 0.7, 2.4], "color": FOG, "at": [RX + 0.8, 2.7, -5.2]},
		"fog_c": {"shape": "cloud", "size": [2.1], "count": 28, "spread": [2.1, 0.7, 2.0], "color": FOG, "at": [RX - 0.7, 4.5, -5.2]},
		"fog_d": {"shape": "cloud", "size": [2.0], "count": 26, "spread": [1.8, 0.6, 1.7], "color": FOG, "at": [RX + 0.6, 6.3, -5.2]},
		"fog_e": {"shape": "cloud", "size": [1.8], "count": 22, "spread": [1.4, 0.5, 1.3], "color": FOG, "at": [RX - 0.2, 8.0, -5.2]},
		"fog_w1": {"shape": "cloud", "size": [1.5], "count": 14, "spread": [1.2, 0.9, 1.2], "color": FOG, "at": [RX - 3.0, 1.7, -4.6]},
		"fog_w2": {"shape": "cloud", "size": [1.5], "count": 14, "spread": [1.2, 0.9, 1.2], "color": FOG, "at": [RX + 3.1, 2.5, -6.0]},
		# The engine: a flame under the nozzle that rides the rocket, and smoke on the landing.
		"flame_out": {"shape": "cloud", "size": [0.85], "count": 5, "spread": [0.35, 0.7, 0.35], "color": "ff6a2c", "alpha": 0.0, "scale": 0.1, "at": [RX, -0.55, -5.2], "ride": "rocket", "flicker": {"amp": 0.14, "rate": 7.0}},
		"flame_mid": {"shape": "cloud", "size": [0.6], "count": 4, "spread": [0.22, 0.5, 0.22], "color": "ffb347", "alpha": 0.0, "scale": 0.1, "at": [RX, -0.42, -5.2], "ride": "rocket", "flicker": {"amp": 0.12, "rate": 9.0}},
		"flame_core": {"shape": "cloud", "size": [0.4], "count": 3, "spread": [0.1, 0.35, 0.1], "color": "fff2c0", "alpha": 0.0, "scale": 0.1, "at": [RX, -0.3, -5.2], "ride": "rocket", "flicker": {"amp": 0.1, "rate": 11.0}},
		# Smoke and steam billow out over the landing as the engine builds: a low wide bank and a taller one that climbs.
		"smoke_pad": {"shape": "cloud", "size": [1.7], "count": 18, "spread": [3.0, 0.35, 2.7], "color": "f1ece2", "alpha": 0.0, "scale": 0.3, "at": [RX, 0.55, -5.2]},
		"smoke_up": {"shape": "cloud", "size": [1.4], "count": 16, "spread": [1.9, 1.0, 1.7], "color": "ece7dc", "alpha": 0.0, "scale": 0.3, "at": [RX, 1.2, -5.2]},
	},
	"steps": [
		# The fog clears (the player does that) as the pips walk back over the bridge from where the level left them.
		{"do": "prop", "id": "pipsport", "follow": "carrier"},
		{"do": "camera", "who": "carrier", "track": true, "size": 6.0, "time": 1.0},
		{"do": "walk", "who": "other", "via": [[1.35, 0.0, -6.7], [1.35, 0.0, -2.7]], "to": [1.9, 0.0, 0.25], "together": true},
		{"do": "walk", "who": "carrier", "via": [[0.9, 0.0, -6.6], [0.9, 0.0, -2.8]], "to": [1.0, 0.0, 0.25]},
		{"do": "camera", "at": [1.17, 0.5, 0.05], "size": 5.5, "time": 0.8},
		{"do": "wait", "time": 0.7},
		# The soggy pipsport, set on the stamp desk.
		{"do": "face", "who": "carrier", "toward": [0.0, 0.0, 0.0]},
		{"do": "face", "who": "other", "toward": [0.0, 0.0, 0.0]},
		{"do": "prop", "id": "pipsport", "follow": ""},
		{"do": "camera", "at": [0.3, 0.85, 0.12], "size": 2.2, "time": 0.9},
		{"do": "prop", "id": "pipsport", "to": [0.0, 0.69, 0.0], "scale": 2.4, "time": 0.6, "arc": 0.2},
		{"do": "pose", "who": "carrier", "face": "nervous", "for": 1.0},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 0.7},
		# Thunk. Stamped for Space: the rubber face lands on the cover and leaves its print.
		{"do": "prop", "id": "stamp", "alpha": 1.0, "time": 0.2},
		{"do": "prop", "id": "stamp", "to": [0.0, 0.783, 0.132], "time": 0.35, "ease": "in"},
		{"do": "wait", "time": 0.35},
		{"do": "sound", "cue": "ending_stamp"},
		{"do": "prop", "id": "mark", "alpha": 1.0, "time": 0.12},
		{"do": "pose", "who": "other", "face": "wow", "for": 1.0},
		{"do": "pose", "who": "carrier", "face": "surprised", "for": 0.6},
		{"do": "wait", "time": 0.12},
		# The stamp swings up and off to the side, so nothing covers the print while it is looked at.
		{"do": "prop", "id": "stamp", "to": [-0.6, 1.2, 0.3], "alpha": 0.0, "time": 0.45, "ease": "out"},
		{"do": "wait", "time": 0.7},
		# Both hold it up.
		{"do": "move", "who": "carrier", "to": [0.65, 0.0, 0.25], "time": 0.5},
		{"do": "move", "who": "other", "to": [1.7, 0.0, 0.25], "time": 0.5},
		{"do": "camera", "at": [1.0, 1.0, 0.15], "size": 4.2, "time": 0.7},
		{"do": "prop", "id": "pipsport", "to": [1.17, 1.5, 0.25], "time": 0.6, "arc": 0.15},
		{"do": "wait", "time": 0.6},
		{"do": "face", "who": "carrier", "toward": "other"},
		{"do": "face", "who": "other", "toward": "carrier"},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 2.0, "hop": 0.5, "cheer": true},
		{"do": "pose", "who": "other", "face": "joy", "for": 2.0, "hop": 0.5, "cheer": true},
		{"do": "move", "who": "carrier", "to": [0.65, 0.0, 0.25], "time": 0.5, "arc": 0.5},
		{"do": "move", "who": "other", "to": [1.7, 0.0, 0.25], "time": 0.5, "arc": 0.5},
		{"do": "wait", "time": 0.7},
		{"do": "pose", "who": "carrier", "hop": 0.5},
		{"do": "pose", "who": "other", "hop": 0.5},
		{"do": "move", "who": "carrier", "to": [0.65, 0.0, 0.25], "time": 0.5, "arc": 0.5},
		{"do": "move", "who": "other", "to": [1.7, 0.0, 0.25], "time": 0.5, "arc": 0.5},
		{"do": "wait", "time": 0.7},
		{"do": "pose", "who": "carrier", "hop": 0.5},
		{"do": "pose", "who": "other", "hop": 0.5},
		# The camera follows the marsh's glowing pipe (the dressing's south hint runs, S11 and S12) east past the office to
		# where it dives into the fog, then swings out to the landing: a rocket stands there, hidden in fog. The fog lifts off it.
		{"do": "camera", "at": [5.6, -1.2, 1.6], "size": 4.6, "time": 1.4},
		{"do": "wait", "time": 1.4},
		{"do": "camera", "frame": [[RX, 6.8, -5.2], [RX, -0.6, -5.2], [RX - 3.4, -0.6, -1.8], [RX + 3.4, -0.6, -8.6]], "margin": 0.8, "time": 1.6},
		{"do": "wait", "time": 0.7},
		{"do": "prop", "id": "pad", "show": true},
		{"do": "prop", "id": "rocket", "show": true},
		{"do": "prop", "id": "fins", "show": true},
		{"do": "prop", "id": "door", "show": true},
		{"do": "prop", "id": "window", "show": true},
		{"do": "prop", "id": "beacon", "show": true},
		{"do": "wait", "time": 0.6},
		{"do": "sound", "cue": "ending_clear"},
		{"do": "prop", "id": "fog_floor", "to": [RX, 1.4, -5.2], "alpha": 0.0, "scale": 1.5, "time": 1.6},
		{"do": "prop", "id": "fog_w1", "to": [RX - 4.6, 3.0, -4.6], "alpha": 0.0, "scale": 1.5, "time": 2.2},
		{"do": "prop", "id": "fog_w2", "to": [RX + 4.7, 3.8, -6.0], "alpha": 0.0, "scale": 1.5, "time": 2.2},
		{"do": "prop", "id": "fog_a", "to": [RX - 0.5, 2.9, -5.2], "alpha": 0.0, "scale": 1.6, "time": 1.8},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "fog_b", "to": [RX + 0.8, 4.6, -5.2], "alpha": 0.0, "scale": 1.6, "time": 1.8},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "fog_c", "to": [RX - 0.7, 6.4, -5.2], "alpha": 0.0, "scale": 1.6, "time": 1.8},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "fog_d", "to": [RX + 0.6, 8.2, -5.2], "alpha": 0.0, "scale": 1.6, "time": 1.8},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "fog_e", "to": [RX - 0.2, 9.9, -5.2], "alpha": 0.0, "scale": 1.6, "time": 1.8},
		# The view holds on the revealed rocket, then makes one smooth move that holds the desk, the gangway and the landing together.
		{"do": "wait", "time": 1.1},
		{"do": "camera", "frame": [[0.65, 1.3, 0.25], [1.7, 0.0, 0.25], [RX + 1.8, -0.3, -2.5], [RX - 1.9, -0.3, -5.0]], "margin": 0.8, "time": 1.4},
		{"do": "wait", "time": 1.4},
		# They take the pipsport: it hangs where it was held up, the carrier steps under it and dips, the pipsport drops to its head
		# and rests on the carrier's carry point as it does in play, and the carrier comes back up with it. Then they set off over the
		# gangway to the rocket, one after the other, hopping as they go.
		{"do": "face", "who": "other", "toward": "carrier"},
		{"do": "move", "who": "carrier", "to": [1.0, 0.0, 0.25], "time": 0.4},
		{"do": "face", "who": "carrier", "toward": [1.17, 0.0, 0.25]},
		{"do": "wait", "time": 0.4},
		{"do": "pose", "who": "carrier", "bob": {"amp": -0.12, "rate": 1.0, "for": 0.5}, "wobble": {"amp": 0.25, "rate": 1.0, "for": 0.5}},
		{"do": "prop", "id": "pipsport", "to": [1.0, 0.94, 0.25], "scale": 1.0, "time": 0.25, "ease": "in"},
		{"do": "prop", "id": "mark", "scale": 0.7, "time": 0.25, "ease": "in"},
		{"do": "wait", "time": 0.25},
		{"do": "prop", "id": "pipsport", "follow": "carrier"},
		{"do": "wait", "time": 0.25},
		{"do": "face", "who": "carrier", "toward": [3.1, 0.0, -2.8]},
		{"do": "face", "who": "other", "toward": [3.1, 0.0, -2.8]},
		{"do": "wait", "time": 0.1},
		# Big hops, one pip after the other: the second sets off once the first is across the gangway, by a different lane.
		{"do": "walk", "who": "carrier", "via": [[1.2, 0.0, -0.9], [2.4, 0.0, -1.4], [3.1, 0.0, -2.85], [4.5, -0.3, -2.85], [6.2, -0.3, -2.5]], "to": [RX + 0.9, -0.3, -2.9], "hop": 0.42, "stride": 1.0, "together": true},
		{"do": "wait", "time": 1.4},
		{"do": "walk", "who": "other", "via": [[2.0, 0.0, -0.1], [2.7, 0.0, -1.2], [3.1, 0.0, -2.85], [4.5, -0.3, -2.85], [6.2, -0.3, -2.5]], "to": [RX - 0.7, -0.3, -2.9], "hop": 0.42, "stride": 1.0, "together": true},
		{"do": "wait", "time": 4.2},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 1.4, "hop": 0.5},
		{"do": "move", "who": "carrier", "to": [RX + 0.9, -0.3, -2.9], "time": 0.5, "arc": 0.45},
		{"do": "wait", "time": 0.6},
		{"do": "move", "who": "carrier", "to": [RX + 0.9, -0.3, -2.9], "time": 0.5, "arc": 0.45},
		{"do": "wait", "time": 0.6},
		# A happy beat at the foot of the steps: they look at each other and cheer, one then the other, hop together, twirl, then face the hatch.
		{"do": "face", "who": "carrier", "toward": "other"},
		{"do": "face", "who": "other", "toward": "carrier"},
		{"do": "camera", "at": [RX, 1.2, -3.9], "size": 4.8, "time": 1.0},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 2.6, "hop": 0.5, "cheer": true},
		{"do": "move", "who": "carrier", "to": [RX + 0.9, -0.3, -2.9], "time": 0.5, "arc": 0.5},
		{"do": "wait", "time": 0.5},
		{"do": "pose", "who": "other", "face": "joy", "for": 2.4, "hop": 0.5, "cheer": true},
		{"do": "move", "who": "other", "to": [RX - 0.7, -0.3, -2.9], "time": 0.5, "arc": 0.5},
		{"do": "wait", "time": 0.6},
		{"do": "face", "who": "carrier", "toward": [RX + 1.9, 0.0, -2.9]},
		{"do": "face", "who": "other", "toward": [RX + 0.3, 0.0, -2.9]},
		{"do": "wait", "time": 0.17},
		{"do": "face", "who": "carrier", "toward": [RX + 0.9, 0.0, -1.9]},
		{"do": "face", "who": "other", "toward": [RX - 0.7, 0.0, -1.9]},
		{"do": "wait", "time": 0.17},
		{"do": "face", "who": "carrier", "toward": [RX - 0.1, 0.0, -2.9]},
		{"do": "face", "who": "other", "toward": [RX - 1.7, 0.0, -2.9]},
		{"do": "wait", "time": 0.17},
		{"do": "face", "who": "carrier", "toward": [RX + 0.9, 0.0, -3.9]},
		{"do": "face", "who": "other", "toward": [RX - 0.7, 0.0, -3.9]},
		{"do": "wait", "time": 0.17},
		{"do": "face", "who": "carrier", "toward": [RX, 0.0, -5.2]},
		{"do": "face", "who": "other", "toward": [RX, 0.0, -5.2]},
		{"do": "pose", "who": "carrier", "hop": 0.4},
		{"do": "pose", "who": "other", "hop": 0.4},
		{"do": "move", "who": "carrier", "to": [RX + 0.9, -0.3, -2.9], "time": 0.4, "arc": 0.35},
		{"do": "move", "who": "other", "to": [RX - 0.7, -0.3, -2.9], "time": 0.4, "arc": 0.35},
		{"do": "wait", "time": 0.5},
		{"do": "sound", "cue": "ending_hatch"},
		{"do": "prop", "id": "door", "spin": -133.0},
		{"do": "wait", "time": 0.9},
		{"do": "prop", "id": "door", "spin": 0.0},
		{"do": "walk", "who": "carrier", "via": [[RX, -0.12, -3.28], [RX, 0.05, -3.64]], "to": [RX, 0.23, -3.8], "hop": 0.1, "stride": 0.68, "together": true},
		{"do": "wait", "time": 0.4},
		{"do": "prop", "id": "pipsport", "alpha": 0.0, "time": 0.15},
		{"do": "prop", "id": "mark", "alpha": 0.0, "time": 0.15},
		{"do": "wait", "time": 0.15},
		{"do": "pose", "who": "carrier", "hidden": true},
		{"do": "walk", "who": "other", "via": [[RX, -0.3, -2.5], [RX, -0.12, -3.28], [RX, 0.05, -3.64]], "to": [RX, 0.23, -3.8], "hop": 0.1, "stride": 0.68, "together": true},
		{"do": "wait", "time": 0.8},
		{"do": "pose", "who": "other", "hidden": true},
		{"do": "wait", "time": 0.25},
		# The hatch shuts. The engine builds: the rocket rumbles, steam and smoke pile up on the landing and the view shakes harder each time.
		{"do": "sound", "cue": "ending_hatch"},
		{"do": "prop", "id": "door", "spin": 133.0},
		{"do": "camera", "at": [RX, 2.6, -5.2], "size": 8.5, "time": 2.0},
		{"do": "wait", "time": 0.8},
		{"do": "prop", "id": "door", "spin": 0.0},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "prop", "id": "rocket", "shiver": {"amp": 0.04, "rate": 13.0, "for": 1.4}},
		{"do": "prop", "id": "smoke_pad", "alpha": 0.2, "scale": 0.5, "time": 0.6, "ease": "out"},
		{"do": "wait", "time": 0.5},
		# Ignition. Three beats, each worse than the last: the rocket shivers harder, smoke and steam pile up and spread, flames
		# catch, and the view shakes more each time.
		{"do": "sound", "cue": "ending_ignite"},
		{"do": "prop", "id": "rocket", "shiver": {"amp": 0.08, "rate": 15.0, "for": 2.0}},
		{"do": "shake", "amount": 1.2, "for": 1.0, "hold": 0.8},
		{"do": "prop", "id": "smoke_pad", "alpha": 0.6, "scale": 0.8, "time": 1.0, "ease": "out"},
		{"do": "prop", "id": "smoke_up", "alpha": 0.45, "scale": 0.7, "time": 1.0, "ease": "out"},
		{"do": "wait", "time": 1.0},
		{"do": "prop", "id": "rocket", "shiver": {"amp": 0.17, "rate": 17.0, "for": 2.2}},
		{"do": "shake", "amount": 2.4, "for": 1.0, "hold": 0.8},
		{"do": "prop", "id": "smoke_pad", "alpha": 0.85, "scale": 1.3, "time": 1.0, "ease": "out"},
		{"do": "prop", "id": "smoke_up", "alpha": 0.7, "scale": 1.1, "to": [RX, 2.0, -5.2], "time": 1.0, "ease": "out"},
		{"do": "prop", "id": "flame_out", "alpha": 0.5, "scale": 0.5, "time": 1.0},
		{"do": "prop", "id": "flame_mid", "alpha": 0.6, "scale": 0.5, "time": 1.0},
		{"do": "wait", "time": 1.0},
		{"do": "prop", "id": "rocket", "shiver": {"amp": 0.3, "rate": 19.0, "for": 2.4}},
		{"do": "shake", "amount": 3.8, "for": 1.0, "hold": 0.8},
		{"do": "prop", "id": "smoke_pad", "alpha": 0.9, "scale": 1.6, "time": 1.0},
		{"do": "prop", "id": "smoke_up", "alpha": 0.8, "scale": 1.3, "to": [RX, 2.9, -5.2], "time": 1.0},
		{"do": "prop", "id": "flame_out", "alpha": 0.85, "scale": 0.9, "time": 1.0},
		{"do": "prop", "id": "flame_mid", "alpha": 0.95, "scale": 0.9, "time": 1.0},
		{"do": "prop", "id": "flame_core", "alpha": 1.0, "scale": 0.9, "time": 1.0},
		{"do": "wait", "time": 1.0},
		# Liftoff: the shake peaks, then eases away as it climbs out of the view.
		{"do": "sound", "cue": "ending_liftoff"},
		{"do": "shake", "amount": 4.0, "for": 1.5},
		{"do": "prop", "id": "rocket", "to": [RX, 30.0, -5.2], "time": 4.0, "ease": "in"},
		{"do": "prop", "id": "flame_out", "scale": 1.2, "time": 1.0},
		{"do": "camera", "at": [RX, 5.0, -5.2], "size": 11.0, "time": 4.0},
		{"do": "prop", "id": "smoke_pad", "alpha": 0.0, "scale": 2.6, "time": 3.0},
		{"do": "prop", "id": "smoke_up", "alpha": 0.0, "scale": 2.0, "to": [RX, 5.0, -5.2], "time": 3.0},
		{"do": "wait", "time": 2.7},
		{"do": "prop", "id": "flame_out", "alpha": 0.0, "scale": 1.6, "time": 0.6},
		{"do": "caption", "text": PlayerCopy.ENDING_NEXT_SPACE, "for": 2.2},
	],
}
