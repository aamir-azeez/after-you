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
## smoke and the flame, and the real pipsport in place of the world's. The rocket is fuelled from a tank on its landing: two green hoses
## run to its side, a green gauge glows on its hull, and the hoses pop off and drop with a puff as it lifts. The launch builds (a rumble
## and a squat on the pad), then it climbs straight up at its own size, rolling and rocking, leaving a trail, out of the top of the frame.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const HoseRun = preload("res://presentation/kit/hose_run.gd")

const MODEL := "res://assets/models/marsh_rocket.glb"
const STAMP := "res://assets/models/marsh_stamp.glb"
## Weathered and marsh-built: the post office's boards and the marsh's greens, the paint gone dull and mossy.
const COLORS := {"hull": "b1a68b", "nose": "7f8d88", "teal": "5f8672", "gold": "b08a48", "glass": "a8c7cf", "inside": "2f261f",
	"nozzle": "5a4636", "door": "7d6a4c", "beacon": "ffe29a", "pad": "7a6648", "pad_dark": "4d3f2f", "ring": "e8c47a", "reed": "6f8f52", "moss": "5f7d3e",
	"grime": "3f3b2d", "board": "6b5238", "patch": "6f8a5e", "plank": "c9a46a", "rope": "c4aa78", "iron": "3e4447", "rust": "94593b", "tin": "93988f", "hose": "3f9a4a", "fuel": HoseRun.FLUID_HEX}
const STAMP_COLORS := {"wood": "b98f5a", "handle": "6b5038", "rubber": "c0504d", "ink": "c0504d", "paper": "f7ecd0"}
## The marsh's own fog colour (kit/fog_cover.gd lit_tint), for the fog over the rocket.
const FOG := "d6e6e0"
## The rocket stands on its own marsh landing, this far along from the desk (x); it is out in the marsh behind the office (z -5.2).
const RX := 7.3
## How a pip has a thing as it goes in there: low, before it.
const THROUGH := [0.0, 0.36, 0.54]
## On the way there from over its head.
const FORWARD := [0.0, 1.0, 0.6]
## The rocket is built a little under full size so it does not dwarf the marsh (every rocket part and its landing is drawn at this scale).
const S := 0.8
## Where the fuel tank's hoses meet the rocket and the tank (models/marsh_rocket.py, model metres): each hose leaves its nozzle and is turned
## by its yaw to face its collar on the hull; the puffs are where they come off.
## The fuel is the marsh's own glowing fluid (kit/hose_run.gd), the green its pipes glow in.
const FUEL_GREEN := HoseRun.FLUID_HEX
const TANK_AT := [RX + 2.5702 * S, -0.3, -5.2 + 2.6616 * S]
const HOSE_A := [RX + 2.269 * S, -0.3 + 1.3 * S, -5.2 + 2.0905 * S]
const HOSE_B := [RX + 2.0101 * S, -0.3 + 1.9 * S, -5.2 + 2.3406 * S]
## The tank's parts and the gauge on the hull (model metres from models/marsh_rocket.py, scaled and set like TANK_AT): the sight glass's
## fluid (its origin on the glass floor), the lid, the valve wheel, the dial's needle (its pivot), the bubbles' foot in front of the
## glass, the smoke's mouth over the lid, and the hull gauge's fluid (its origin on the strip's floor).
const FLUID_AT := [RX + 2.5702 * S, -0.3 + 0.65 * S, -5.2 + 3.2616 * S]
const CAP_AT := [RX + 2.5702 * S, -0.3 + 2.29 * S, -5.2 + 2.6616 * S]
const VALVE_AT := [RX + 2.8702 * S, -0.3 + 2.4 * S, -5.2 + 2.9416 * S]
const NEEDLE_AT := [RX + 2.2102 * S, -0.3 + 1.2 * S, -5.2 + 3.3016 * S]
const BUBBLES_AT := [RX + 2.5702 * S, -0.3 + 0.7 * S, -5.2 + 3.33 * S]
const VENT_AT := [RX + 2.5702 * S, -0.3 + 2.45 * S, -5.2 + 2.6616 * S]
const GAUGE_AT := [RX + 0.6137 * S, -0.3 + 3.08 * S, -5.2 + 0.9821 * S]
## Each hose's line from its nozzle to its collar in the hose's own frame (the model's HOSE_PATH), so the fluid's blobs follow the real hose.
const PATH_A := [[0.0, 0.0, 0.0], [-0.25, -0.06, 0.0], [-0.8283, -0.5, 0.0], [-1.3567, 0.15, 0.0], [-1.6567, 0.2, 0.0]]
const PATH_B := [[0.0, 0.0, 0.0], [-0.25, -0.06, 0.0], [-0.8619, -0.38, 0.0], [-1.4238, 0.35, 0.0], [-1.7238, 0.4, 0.0]]
const COLLAR_A := [RX + 0.94 * S, -0.3 + 1.5 * S, -5.2 + 1.11 * S]
const COLLAR_B := [RX + 0.77 * S, -0.3 + 2.3 * S, -5.2 + 1.14 * S]
## The climb: the rocket rises straight up at its built size, out of the top of the frame, in CLIMB seconds. The view stays as close as
## it was at the launch (same size) and only tilts up to follow it, so the beacon leaves the top at about half the climb and the foot last.
## How long the fuelling runs, from the fog lifting to the tank being full (the happy beat at the foot of the steps; tests/test_ending_marsh.gd checks it).
const PUMP_FOR := 10.25
const CLIMB := 5.2
const SKY := [RX, 16.0, -5.2]
const LIFT_VIEW := [RX, 8.0, -5.2]
const LIFT_SIZE := 8.5

const DATA := {
	"cast": {"holds": "pipsport", "fallback": "p0"},
	"origin": "stamp_desk",
	"props": {
		"pipsport": {"shape": "item", "style": "pipsport", "at": [1.17, 1.06, 0.25]},
		# The stamp comes down on the pipsport's cover, below its crest; the print rides the pipsport wherever it goes.
		"stamp": {"shape": "model", "model": STAMP, "part": "marsh_stamp", "colors": STAMP_COLORS, "scale": 0.7, "at": [0.0, 1.2, 0.048], "alpha": 0.0},
		"mark": {"shape": "model", "model": STAMP, "part": "marsh_mark", "colors": STAMP_COLORS, "scale": 0.6, "at": [1.17, 1.0985, 0.298], "alpha": 0.0, "ride": "pipsport"},
		"pad": {"shape": "model", "model": MODEL, "part": "rocket_pad", "colors": COLORS, "scale": S, "at": [RX, -0.3, -5.2]},
		"rocket": {"shape": "model", "model": MODEL, "part": "rocket_body", "colors": COLORS, "scale": S, "at": [RX, -0.3, -5.2]},
		"fins": {"shape": "model", "model": MODEL, "part": "rocket_fins", "colors": COLORS, "scale": S, "at": [RX, -0.3, -5.2], "ride": "rocket"},
		"door": {"shape": "model", "model": MODEL, "part": "rocket_door", "colors": COLORS, "scale": S, "at": [RX - 0.45 * S, -0.3, -5.2 + 1.35 * S], "ride": "rocket"},
		"window": {"shape": "model", "model": MODEL, "part": "rocket_window", "colors": COLORS, "scale": S, "glow": 0.9, "glow_color": "bfe9f4", "at": [RX, -0.3 + 2.7 * S, -5.2 + 1.18 * S], "ride": "rocket"},
		"beacon": {"shape": "model", "model": MODEL, "part": "rocket_beacon", "colors": COLORS, "scale": S, "glow": 3.0, "glow_color": "ffd27a", "at": [RX, -0.3 + 6.42 * S, -5.2], "ride": "rocket"},
		# The fuel: a green-filled tank on the landing with its sight glass, two hoses to the hull (hinged at the tank, turned to face their
		# collars), the collars and a gauge frame on the hull, and the glowing gauge, which rides the rocket.
		"tank": {"shape": "model", "model": MODEL, "part": "fuel_tank", "colors": COLORS, "scale": S, "at": TANK_AT},
		# What the tank carries rides it, so it shakes with it: the fluid in the sight glass (drains as the rocket fills), the lid that
		# rattles, the valve wheel that spins, the dial's needle that climbs, and the hoses. Bubbles climb in the glass, smoke puffs off the lid.
		"tank_fluid": {"shape": "model", "model": MODEL, "part": "fuel_tank_fluid", "colors": COLORS, "scale": S, "glow": 1.4, "glow_color": FUEL_GREEN, "at": FLUID_AT, "ride": "tank"},
		"tank_cap": {"shape": "model", "model": MODEL, "part": "fuel_cap", "colors": COLORS, "scale": S, "at": CAP_AT, "ride": "tank", "shadow": false},
		"valve": {"shape": "model", "model": MODEL, "part": "fuel_valve", "colors": COLORS, "scale": S, "at": VALVE_AT, "ride": "tank", "shadow": false},
		"needle": {"shape": "model", "model": MODEL, "part": "fuel_needle", "colors": COLORS, "scale": S, "at": NEEDLE_AT, "ride": "tank", "shadow": false},
		"tank_bubbles": {"shape": "motes", "mode": "rise", "count": 7, "rate": 0.55, "size": [0.035], "height": 1.0, "spread": [0.045, 0.0], "wobble": 0.015, "color": "e8ffe0", "glow": 1.0, "alpha": 0.0, "scale": S, "at": BUBBLES_AT, "ride": "tank"},
		"tank_smoke": {"shape": "motes", "mode": "rise", "count": 5, "rate": 0.55, "size": [0.09], "height": 0.8, "spread": [0.04, 0.04], "drift": [0.16, 0.0], "grow": 2.6, "color": "dfe8dc", "alpha": 0.0, "scale": S, "at": VENT_AT, "ride": "tank"},
		"tank_burp": {"shape": "motes", "mode": "rise", "count": 10, "rate": 1.5, "size": [0.05], "height": 1.1, "spread": [0.14, 0.14], "wobble": 0.04, "grow": 1.5, "color": "e8ffe0", "glow": 1.0, "alpha": 0.0, "scale": S, "at": VENT_AT, "ride": "tank"},
		"hose_a": {"shape": "model", "model": MODEL, "part": "fuel_hose_a", "colors": COLORS, "scale": S, "at": HOSE_A, "rot": [0, -36.2, 0], "ride": "tank"},
		"hose_b": {"shape": "model", "model": MODEL, "part": "fuel_hose_b", "colors": COLORS, "scale": S, "at": HOSE_B, "rot": [0, -44.1, 0], "ride": "tank"},
		# Blobs of the fluid swell along each hose to its brass coupling, and shrink away into it.
		"flow_a": {"shape": "motes", "mode": "path", "path": PATH_A, "count": 4, "rate": 0.5, "size": [0.1], "color": FUEL_GREEN, "glow": 1.0, "alpha": 0.0, "scale": S, "at": HOSE_A, "rot": [0, -36.2, 0], "ride": "hose_a"},
		"flow_b": {"shape": "motes", "mode": "path", "path": PATH_B, "count": 4, "rate": 0.5, "size": [0.1], "color": FUEL_GREEN, "glow": 1.0, "alpha": 0.0, "scale": S, "at": HOSE_B, "rot": [0, -44.1, 0], "ride": "hose_b"},
		"ports": {"shape": "model", "model": MODEL, "part": "rocket_ports", "colors": COLORS, "scale": S, "at": [RX, -0.3, -5.2], "ride": "rocket"},
		# The hull's fuel strip starts nearly empty and fills as the fuel arrives.
		"gauge": {"shape": "model", "model": MODEL, "part": "rocket_fuel", "colors": COLORS, "scale": S, "glow": 1.6, "glow_color": FUEL_GREEN, "at": GAUGE_AT, "level": 0.06, "ride": "rocket"},
		# A green puff where each hose lets go, and the exhaust trail: puffs left along the climb.
		"puff_a": {"shape": "cloud", "size": [0.3], "count": 6, "spread": [0.18, 0.15, 0.18], "color": "a8f08a", "alpha": 0.0, "scale": 0.2, "at": COLLAR_A},
		"puff_b": {"shape": "cloud", "size": [0.3], "count": 6, "spread": [0.18, 0.15, 0.18], "color": "a8f08a", "alpha": 0.0, "scale": 0.2, "at": COLLAR_B},
		"trail_1": {"shape": "cloud", "size": [0.8], "count": 8, "spread": [0.5, 0.4, 0.5], "color": "f1ece2", "alpha": 0.0, "scale": 0.3, "at": [RX, 0.0, -5.2]},
		"trail_2": {"shape": "cloud", "size": [0.8], "count": 8, "spread": [0.5, 0.4, 0.5], "color": "f1ece2", "alpha": 0.0, "scale": 0.3, "at": [RX, 0.0, -5.2]},
		"trail_3": {"shape": "cloud", "size": [0.8], "count": 8, "spread": [0.5, 0.4, 0.5], "color": "ece7dc", "alpha": 0.0, "scale": 0.3, "at": [RX, 0.0, -5.2]},
		"trail_4": {"shape": "cloud", "size": [0.8], "count": 8, "spread": [0.5, 0.4, 0.5], "color": "ece7dc", "alpha": 0.0, "scale": 0.3, "at": [RX, 0.0, -5.2]},
		"trail_5": {"shape": "cloud", "size": [0.8], "count": 8, "spread": [0.5, 0.4, 0.5], "color": "f1ece2", "alpha": 0.0, "scale": 0.3, "at": [RX, 0.0, -5.2]},
		"trail_6": {"shape": "cloud", "size": [0.8], "count": 8, "spread": [0.5, 0.4, 0.5], "color": "ece7dc", "alpha": 0.0, "scale": 0.3, "at": [RX, 0.0, -5.2]},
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
	# In by the rocket's door.
	"touches": [["pips", "rocket"]],
	"steps": [
		# The fog clears (the player does that) as the pips walk back over the bridge from where the level left them.
		{"do": "prop", "id": "pipsport", "follow": "carrier"},
		{"do": "camera", "who": "carrier", "track": true, "size": 6.0, "time": 1.0},
		{"do": "walk", "who": "other", "via": [[1.45, 0.0, -6.7], [1.45, 0.0, -2.7]], "to": [1.9, 0.0, 0.25], "together": true},
		{"do": "walk", "who": "carrier", "via": [[1.15, 0.0, -6.6], [1.15, 0.0, -2.8]], "to": [1.0, 0.0, 0.25]},
		{"do": "camera", "at": [1.17, 0.5, 0.05], "size": 5.5, "time": 0.8},
		{"do": "wait", "time": 0.7},
		# The soggy pipsport, set on the stamp desk.
		{"do": "face", "who": "carrier", "toward": [0.0, 0.0, 0.0]},
		{"do": "face", "who": "other", "toward": [0.0, 0.0, 0.0]},
		{"do": "prop", "id": "pipsport", "follow": ""},
		{"do": "camera", "at": [0.25, 0.9, 0.1], "size": 1.1, "time": 0.9},
		{"do": "prop", "id": "pipsport", "to": [0.0, 0.69, 0.0], "time": 0.6, "arc": 0.2},
		{"do": "pose", "who": "carrier", "face": "nervous", "for": 1.0},
		{"do": "sound", "cue": "drip"},
		{"do": "wait", "time": 0.7},
		# Thunk. Stamped for Space: the rubber face lands on the cover and leaves its print.
		{"do": "prop", "id": "stamp", "alpha": 1.0, "time": 0.2},
		{"do": "prop", "id": "stamp", "to": [0.0, 0.7285, 0.048], "time": 0.35, "ease": "in"},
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
		{"do": "move", "who": "carrier", "to": [0.68, 0.0, 0.25], "time": 0.5},
		{"do": "move", "who": "other", "to": [1.7, 0.0, 0.25], "time": 0.5},
		{"do": "camera", "at": [1.0, 1.0, 0.15], "size": 4.2, "time": 0.7},
		{"do": "prop", "id": "pipsport", "to": [1.17, 1.5, 0.25], "time": 0.6, "arc": 0.15},
		{"do": "wait", "time": 0.6},
		{"do": "face", "who": "carrier", "toward": "other"},
		{"do": "face", "who": "other", "toward": "carrier"},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 2.0, "hop": 0.5, "cheer": true},
		{"do": "pose", "who": "other", "face": "joy", "for": 2.0, "hop": 0.5, "cheer": true},
		{"do": "move", "who": "carrier", "to": [0.68, 0.0, 0.25], "time": 0.5, "arc": 0.5},
		{"do": "move", "who": "other", "to": [1.7, 0.0, 0.25], "time": 0.5, "arc": 0.5},
		{"do": "wait", "time": 0.7},
		{"do": "pose", "who": "carrier", "hop": 0.5},
		{"do": "pose", "who": "other", "hop": 0.5},
		{"do": "move", "who": "carrier", "to": [0.68, 0.0, 0.25], "time": 0.5, "arc": 0.5},
		{"do": "move", "who": "other", "to": [1.7, 0.0, 0.25], "time": 0.5, "arc": 0.5},
		{"do": "wait", "time": 0.7},
		{"do": "pose", "who": "carrier", "hop": 0.5},
		{"do": "pose", "who": "other", "hop": 0.5},
		# The camera follows the marsh's glowing pipe (the dressing's south hint run S11) east past the office to
		# where it dives into the fog, then swings out to the landing: a rocket stands there, hidden in fog. The fog lifts off it.
		{"do": "camera", "at": [5.6, -1.2, 1.6], "size": 4.6, "time": 1.4},
		{"do": "wait", "time": 1.4},
		{"do": "camera", "frame": [[RX, 6.8, -5.2], [RX, -0.6, -5.2], [RX - 3.4, -0.6, -1.8], [RX + 3.4, -0.6, -8.6]], "margin": 0.8, "time": 1.6},
		{"do": "wait", "time": 0.7},
		{"do": "wait", "time": 0.6},
		{"do": "sound", "cue": "ending_clear"},
		# The fuelling starts as the fog lifts and runs while the pips cross to the rocket: the tank rattles on its legs, its lid chatters,
		# the valve wheel spins and the dial climbs, bubbles climb in the sight glass as its fluid drains, smoke puffs off the lid, and
		# blobs of the fluid swell along both hoses into their brass couplings while the strip on the hull fills.
		{"do": "mark", "id": "pump_on"},
		{"do": "sound", "cue": "ending_glug"},
		{"do": "prop", "id": "tank_bubbles", "alpha": 0.9, "time": 0.5},
		{"do": "prop", "id": "tank_smoke", "alpha": 0.5, "time": 0.6},
		{"do": "prop", "id": "flow_a", "alpha": 0.9, "time": 0.5},
		{"do": "prop", "id": "flow_b", "alpha": 0.9, "time": 0.5},
		{"do": "prop", "id": "tank", "shiver": {"amp": 0.025, "rate": 15.0, "for": PUMP_FOR, "peak": 0.08}},
		{"do": "prop", "id": "tank_cap", "sway": {"amp": 5.0, "rate": 11.0, "for": PUMP_FOR, "peak": 0.08}},
		{"do": "prop", "id": "valve", "spin": 220.0},
		{"do": "prop", "id": "needle", "tilt": [0.0, -105.0], "time": PUMP_FOR, "ease": "out", "sway": {"amp": 3.0, "rate": 7.0, "for": PUMP_FOR, "peak": 0.1}},
		{"do": "prop", "id": "tank_fluid", "level": 0.12, "time": PUMP_FOR, "ease": "linear"},
		{"do": "prop", "id": "tank_bubbles", "level": 0.12, "time": PUMP_FOR, "ease": "linear"},
		{"do": "prop", "id": "gauge", "level": 1.0, "time": PUMP_FOR, "ease": "linear"},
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
		{"do": "sound", "cue": "ending_puff"},
		{"do": "camera", "frame": [[0.65, 1.3, 0.25], [1.7, 0.0, 0.25], [RX + 1.8, -0.3, -2.5], [RX - 1.9, -0.3, -5.0]], "margin": 0.8, "time": 1.4},
		{"do": "wait", "time": 1.4},
		{"do": "sound", "cue": "ending_glug"},
		# They take the pipsport: it hangs where it was held up, the carrier steps under it and hops to catch it, the pipsport comes down into
		# the carrier's hands and rests on its carry point as it does in play. Then they set off over the gangway to the rocket, one after
		# the other, walking.
		{"do": "face", "who": "other", "toward": "carrier"},
		{"do": "move", "who": "carrier", "to": [1.0, 0.0, 0.25], "time": 0.4},
		{"do": "face", "who": "carrier", "toward": [1.17, 0.0, 0.25]},
		{"do": "wait", "time": 0.4},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 0.9, "hop": 0.45},
		{"do": "prop", "id": "pipsport", "to": [1.04, 1.18, 0.25], "time": 0.3, "ease": "inout"},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "pipsport", "follow": "carrier"},
		{"do": "sound", "cue": "ending_puff"},
		{"do": "wait", "time": 0.5},
		{"do": "face", "who": "carrier", "toward": [3.1, 0.0, -2.8]},
		{"do": "face", "who": "other", "toward": [3.1, 0.0, -2.8]},
		{"do": "wait", "time": 0.1},
		# One pip after the other: the second sets off a moment after the first, by a different lane.
		{"do": "walk", "who": "carrier", "via": [[1.2, 0.0, -0.9], [2.4, 0.0, -1.4], [2.75, 0.0, -2.4], [3.1, 0.0, -2.85], [3.2, 0.06, -2.85], [3.66, 0.06, -2.85], [4.5, -0.26, -2.86], [4.72, -0.26, -2.93], [4.92, -0.3, -3.12], [5.4, -0.3, -3.12], [6.2, -0.3, -2.7]], "to": [RX + 0.9, -0.3, -2.9], "together": true},
		{"do": "wait", "time": 1.0},
		{"do": "sound", "cue": "ending_glug"},
		{"do": "walk", "who": "other", "via": [[2.0, 0.0, -0.1], [2.7, 0.0, -1.2], [2.75, 0.0, -2.4], [3.1, 0.0, -2.85], [3.2, 0.06, -2.85], [3.66, 0.06, -2.85], [4.5, -0.26, -2.86], [4.72, -0.26, -2.93], [4.92, -0.3, -3.12], [5.4, -0.3, -3.12], [6.2, -0.3, -2.7]], "to": [RX - 0.7, -0.3, -2.9]},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 1.4, "hop": 0.5},
		{"do": "move", "who": "carrier", "to": [RX + 0.9, -0.3, -2.9], "time": 0.5, "arc": 0.45},
		{"do": "wait", "time": 0.6},
		{"do": "move", "who": "carrier", "to": [RX + 0.9, -0.3, -2.9], "time": 0.5, "arc": 0.45},
		{"do": "wait", "time": 0.6},
		# A happy beat at the foot of the steps: they look at each other and cheer, one then the other, hop together, twirl, then face the hatch.
		{"do": "face", "who": "carrier", "toward": "other"},
		{"do": "face", "who": "other", "toward": "carrier"},
		{"do": "camera", "at": [RX, 1.2, -3.9], "size": 4.8, "time": 1.0},
		# The rocket is full: the pump stops, one last happy burp of bubbles and a puff pop out of the lid, and the tank gives a little hop.
		{"do": "mark", "id": "pump_off"},
		{"do": "sound", "cue": "ending_burp"},
		{"do": "sound", "cue": "ending_puff"},
		{"do": "prop", "id": "flow_a", "alpha": 0.0, "time": 0.3},
		{"do": "prop", "id": "flow_b", "alpha": 0.0, "time": 0.3},
		{"do": "prop", "id": "tank_bubbles", "alpha": 0.0, "time": 0.4},
		{"do": "prop", "id": "valve", "spin": 0.0},
		{"do": "prop", "id": "tank_burp", "alpha": 0.9, "time": 0.12},
		{"do": "prop", "id": "tank_smoke", "alpha": 0.8, "time": 0.15},
		{"do": "prop", "id": "tank", "squash": 1.08, "time": 0.12, "ease": "out", "shiver": {"amp": 0.05, "rate": 20.0, "for": 0.6, "peak": 0.3}},
		{"do": "prop", "id": "tank_cap", "sway": {"amp": 9.0, "rate": 14.0, "for": 0.6, "peak": 0.3}},
		{"do": "prop", "id": "needle", "sway": {"amp": 6.0, "rate": 12.0, "for": 0.8, "peak": 0.2}},
		{"do": "wait", "time": 0.15},
		{"do": "prop", "id": "tank", "squash": 1.0, "time": 0.35, "ease": "back"},
		{"do": "prop", "id": "tank_burp", "alpha": 0.0, "time": 0.6},
		{"do": "prop", "id": "tank_smoke", "alpha": 0.0, "time": 1.0},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 2.6, "hop": 0.5, "cheer": true, "sparkle": true},
		{"do": "move", "who": "carrier", "to": [RX + 0.9, -0.3, -2.9], "time": 0.5, "arc": 0.5},
		{"do": "wait", "time": 0.5},
		{"do": "pose", "who": "other", "face": "joy", "for": 2.4, "hop": 0.5, "cheer": true, "sparkle": true},
		{"do": "move", "who": "other", "to": [RX - 0.7, -0.3, -2.9], "time": 0.5, "arc": 0.5},
		{"do": "wait", "time": 0.6},
		{"do": "pose", "who": "carrier", "sparkle": true},
		{"do": "pose", "who": "other", "sparkle": true},
		{"do": "face", "who": "carrier", "toward": [RX + 1.9, 0.0, -2.9]},
		{"do": "face", "who": "other", "toward": [RX + 0.3, 0.0, -2.9]},
		{"do": "wait", "time": 0.17},
		{"do": "face", "who": "carrier", "toward": [RX + 0.9, 0.0, -1.9]},
		{"do": "face", "who": "other", "toward": [RX - 0.7, 0.0, -1.9]},
		{"do": "wait", "time": 0.17},
		{"do": "pose", "who": "carrier", "sparkle": true},
		{"do": "pose", "who": "other", "sparkle": true},
		{"do": "face", "who": "carrier", "toward": [RX - 0.1, 0.0, -2.9]},
		{"do": "face", "who": "other", "toward": [RX - 1.7, 0.0, -2.9]},
		{"do": "wait", "time": 0.17},
		{"do": "face", "who": "carrier", "toward": [RX + 0.9, 0.0, -3.9]},
		{"do": "face", "who": "other", "toward": [RX - 0.7, 0.0, -3.9]},
		{"do": "wait", "time": 0.17},
		{"do": "face", "who": "carrier", "toward": [RX, 0.0, -5.2]},
		{"do": "face", "who": "other", "toward": [RX, 0.0, -5.2]},
		{"do": "pose", "who": "carrier", "hop": 0.4, "sparkle": true},
		{"do": "pose", "who": "other", "hop": 0.4, "sparkle": true},
		{"do": "move", "who": "carrier", "to": [RX + 0.9, -0.3, -2.9], "time": 0.4, "arc": 0.35},
		{"do": "move", "who": "other", "to": [RX - 0.7, -0.3, -2.9], "time": 0.4, "arc": 0.35},
		{"do": "wait", "time": 0.5},
		{"do": "sound", "cue": "ending_hatch"},
		{"do": "prop", "id": "door", "turn": -120.0, "time": 0.9},
		{"do": "wait", "time": 1.0},
		# Up the steps and in at the hatch, the pipsport with the carrier, held low before it: it goes in under the arch, not through
		# it. Each fades into the dark inside as it passes the hatch.
		{"do": "prop", "id": "pipsport", "follow": "carrier", "hold": FORWARD, "time": 0.3},
		{"do": "wait", "time": 0.3},
		{"do": "prop", "id": "pipsport", "follow": "carrier", "hold": THROUGH, "time": 0.35},
		{"do": "walk", "who": "carrier", "via": [[RX, -0.12, -3.28], [RX, 0.05, -3.64]], "to": [RX, 0.26, -4.08]},
		{"do": "walk", "who": "carrier", "to": [RX, 0.26, -4.5], "speed": 0.9, "together": true},
		{"do": "pose", "who": "carrier", "fade": 0.0, "time": 0.45},
		{"do": "prop", "id": "pipsport", "alpha": 0.0, "time": 0.45},
		{"do": "prop", "id": "mark", "alpha": 0.0, "time": 0.45},
		{"do": "wait", "time": 0.5},
		{"do": "pose", "who": "carrier", "hidden": true},
		{"do": "walk", "who": "other", "via": [[RX, -0.3, -2.5], [RX, -0.12, -3.28], [RX, 0.05, -3.64]], "to": [RX, 0.26, -4.08]},
		{"do": "walk", "who": "other", "to": [RX, 0.26, -4.5], "speed": 0.9, "together": true},
		{"do": "pose", "who": "other", "fade": 0.0, "time": 0.45},
		{"do": "wait", "time": 0.5},
		{"do": "pose", "who": "other", "hidden": true},
		{"do": "wait", "time": 0.25},
		# The hatch shuts. The engine builds: the rocket rumbles and rocks, the hoses strain, steam and smoke pile up on the landing and the
		# view shakes harder each time.
		{"do": "sound", "cue": "ending_hatch"},
		{"do": "prop", "id": "door", "turn": 0.0, "time": 0.9},
		{"do": "camera", "at": [RX, 2.6, -5.2], "size": LIFT_SIZE, "time": 2.0},
		{"do": "wait", "time": 0.9},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "prop", "id": "rocket", "shiver": {"amp": 0.04, "rate": 13.0, "for": 1.4}, "sway": {"amp": 0.5, "rate": 6.0, "for": 1.4}},
		# The tank strains with the engine: it rattles harder with each beat, the valve spins up and the lid chatters.
		{"do": "prop", "id": "tank", "shiver": {"amp": 0.03, "rate": 15.0, "for": 1.4}},
		{"do": "prop", "id": "valve", "spin": 360.0},
		{"do": "prop", "id": "tank_smoke", "alpha": 0.5, "time": 0.6},
		{"do": "prop", "id": "smoke_pad", "alpha": 0.2, "scale": 0.5, "time": 0.6, "ease": "out"},
		{"do": "wait", "time": 0.5},
		# Ignition. Three beats, each worse than the last: the rocket shivers and rocks harder, smoke and steam pile up and spread, flames
		# catch, the hoses jump on their nozzles, and the view shakes more each time.
		{"do": "sound", "cue": "ending_rocket_ignite"},
		{"do": "sound", "cue": "ending_fizz"},
		{"do": "prop", "id": "rocket", "shiver": {"amp": 0.08, "rate": 15.0, "for": 2.0}, "sway": {"amp": 0.9, "rate": 7.0, "for": 2.0}},
		{"do": "prop", "id": "hose_a", "sway": {"amp": 1.2, "rate": 8.0, "for": 2.0}},
		{"do": "prop", "id": "hose_b", "sway": {"amp": 1.2, "rate": 9.0, "for": 2.0}},
		{"do": "prop", "id": "tank", "shiver": {"amp": 0.05, "rate": 17.0, "for": 2.0}},
		{"do": "prop", "id": "tank_cap", "sway": {"amp": 6.0, "rate": 13.0, "for": 2.0}},
		{"do": "prop", "id": "valve", "spin": 480.0},
		{"do": "shake", "amount": 1.2, "for": 1.0, "hold": 0.8},
		{"do": "prop", "id": "smoke_pad", "alpha": 0.6, "scale": 0.8, "time": 1.0, "ease": "out"},
		{"do": "prop", "id": "smoke_up", "alpha": 0.45, "scale": 0.7, "time": 1.0, "ease": "out"},
		{"do": "wait", "time": 1.0},
		{"do": "prop", "id": "rocket", "shiver": {"amp": 0.17, "rate": 17.0, "for": 2.2}, "sway": {"amp": 1.5, "rate": 8.0, "for": 2.2}},
		{"do": "prop", "id": "hose_a", "sway": {"amp": 2.2, "rate": 10.0, "for": 2.2}},
		{"do": "prop", "id": "hose_b", "sway": {"amp": 2.2, "rate": 11.0, "for": 2.2}},
		{"do": "prop", "id": "tank", "shiver": {"amp": 0.08, "rate": 19.0, "for": 2.2}},
		{"do": "prop", "id": "tank_cap", "sway": {"amp": 8.0, "rate": 15.0, "for": 2.2}},
		{"do": "shake", "amount": 2.4, "for": 1.0, "hold": 0.8},
		{"do": "prop", "id": "smoke_pad", "alpha": 0.85, "scale": 1.3, "time": 1.0, "ease": "out"},
		{"do": "prop", "id": "smoke_up", "alpha": 0.7, "scale": 1.1, "to": [RX, 2.0, -5.2], "time": 1.0, "ease": "out"},
		{"do": "prop", "id": "flame_out", "alpha": 0.5, "scale": 0.5, "time": 1.0},
		{"do": "prop", "id": "flame_mid", "alpha": 0.6, "scale": 0.5, "time": 1.0},
		{"do": "wait", "time": 1.0},
		{"do": "prop", "id": "rocket", "shiver": {"amp": 0.3, "rate": 19.0, "for": 2.4}, "sway": {"amp": 2.0, "rate": 9.0, "for": 2.4}},
		{"do": "prop", "id": "hose_a", "sway": {"amp": 3.2, "rate": 12.0, "for": 1.0}},
		{"do": "prop", "id": "hose_b", "sway": {"amp": 3.2, "rate": 13.0, "for": 1.0}},
		{"do": "prop", "id": "tank", "shiver": {"amp": 0.12, "rate": 21.0, "for": 1.8}},
		{"do": "prop", "id": "tank_cap", "sway": {"amp": 10.0, "rate": 17.0, "for": 1.8}},
		{"do": "prop", "id": "needle", "sway": {"amp": 8.0, "rate": 14.0, "for": 1.8, "peak": 0.2}},
		{"do": "shake", "amount": 3.8, "for": 1.0, "hold": 0.8},
		{"do": "prop", "id": "smoke_pad", "alpha": 0.9, "scale": 1.6, "time": 1.0},
		{"do": "prop", "id": "smoke_up", "alpha": 0.8, "scale": 1.3, "to": [RX, 2.9, -5.2], "time": 1.0},
		{"do": "prop", "id": "flame_out", "alpha": 0.85, "scale": 0.9, "time": 1.0},
		{"do": "prop", "id": "flame_mid", "alpha": 0.95, "scale": 0.9, "time": 1.0},
		{"do": "prop", "id": "flame_core", "alpha": 1.0, "scale": 0.9, "time": 1.0},
		# It squats on its pad, pressed down, ready to spring.
		{"do": "prop", "id": "rocket", "squash": 0.9, "time": 0.9, "ease": "inout"},
		{"do": "wait", "time": 1.0},
		# Liftoff: the squash springs up long, the hoses tear off at the hull and fall away with a green puff, the shake peaks, and it goes.
		# It climbs straight up at its own size, rolling and rocking, leaving a trail of puffs, and leaves out of the top of the frame.
		{"do": "sound", "cue": "ending_rocket_liftoff"},
		{"do": "shake", "amount": 4.0, "for": 1.5},
		{"do": "prop", "id": "rocket", "squash": 1.1, "time": 0.15, "ease": "out"},
		{"do": "prop", "id": "rocket", "to": SKY, "time": CLIMB, "ease": "in"},
		{"do": "prop", "id": "rocket", "turn": 65.0, "time": CLIMB, "ease": "inout"},
		{"do": "prop", "id": "rocket", "sway": {"amp": 4.0, "rate": 1.1, "for": CLIMB, "peak": 0.12}},
		{"do": "prop", "id": "flame_out", "scale": 1.2, "time": 1.0},
		{"do": "camera", "at": LIFT_VIEW, "size": LIFT_SIZE, "time": CLIMB},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "prop", "id": "valve", "spin": 0.0},
		{"do": "prop", "id": "tank_smoke", "alpha": 0.0, "time": 1.5},
		{"do": "prop", "id": "hose_a", "tilt": [0.0, 56.0], "time": 0.9, "ease": "bounce"},
		{"do": "prop", "id": "hose_b", "tilt": [0.0, 62.0], "time": 1.0, "ease": "bounce"},
		{"do": "prop", "id": "puff_a", "alpha": 0.8, "scale": 1.0, "time": 0.15},
		{"do": "prop", "id": "puff_b", "alpha": 0.8, "scale": 1.0, "time": 0.15},
		{"do": "prop", "id": "smoke_pad", "alpha": 0.0, "scale": 2.6, "time": 3.0},
		{"do": "prop", "id": "smoke_up", "alpha": 0.0, "scale": 2.0, "to": [RX, 5.0, -5.2], "time": 3.0},
		{"do": "wait", "time": 0.15},
		{"do": "prop", "id": "rocket", "squash": 1.0, "time": 0.6, "ease": "inout"},
		{"do": "prop", "id": "puff_a", "alpha": 0.0, "scale": 2.4, "time": 1.0},
		{"do": "prop", "id": "puff_b", "alpha": 0.0, "scale": 2.4, "time": 1.0},
		{"do": "wait", "time": 0.99},
		{"do": "prop", "id": "trail_1", "to": [RX, 0.08, -5.2], "time": 0.0},
		{"do": "prop", "id": "trail_1", "alpha": 0.7, "scale": 0.8, "time": 0.2},
		{"do": "prop", "id": "trail_1", "alpha": 0.0, "scale": 2.4, "time": 1.6},
		{"do": "wait", "time": 0.62},
		{"do": "prop", "id": "trail_2", "to": [RX, 1.17, -5.2], "time": 0.0},
		{"do": "prop", "id": "trail_2", "alpha": 0.7, "scale": 0.8, "time": 0.2},
		{"do": "prop", "id": "trail_2", "alpha": 0.0, "scale": 2.4, "time": 1.6},
		{"do": "wait", "time": 0.62},
		{"do": "prop", "id": "trail_3", "to": [RX, 2.72, -5.2], "time": 0.0},
		{"do": "prop", "id": "trail_3", "alpha": 0.7, "scale": 0.8, "time": 0.2},
		{"do": "prop", "id": "trail_3", "alpha": 0.0, "scale": 2.4, "time": 1.6},
		{"do": "wait", "time": 0.62},
		{"do": "prop", "id": "trail_4", "to": [RX, 4.73, -5.2], "time": 0.0},
		{"do": "prop", "id": "trail_4", "alpha": 0.7, "scale": 0.8, "time": 0.2},
		{"do": "prop", "id": "trail_4", "alpha": 0.0, "scale": 2.4, "time": 1.6},
		{"do": "wait", "time": 0.62},
		{"do": "prop", "id": "trail_5", "to": [RX, 7.2, -5.2], "time": 0.0},
		{"do": "prop", "id": "trail_5", "alpha": 0.7, "scale": 0.8, "time": 0.2},
		{"do": "prop", "id": "trail_5", "alpha": 0.0, "scale": 2.4, "time": 1.6},
		{"do": "wait", "time": 0.62},
		{"do": "prop", "id": "trail_6", "to": [RX, 10.1, -5.2], "time": 0.0},
		{"do": "prop", "id": "trail_6", "alpha": 0.7, "scale": 0.8, "time": 0.2},
		{"do": "prop", "id": "trail_6", "alpha": 0.0, "scale": 2.4, "time": 1.6},
		{"do": "wait", "time": 1.24},
		{"do": "prop", "id": "flame_out", "alpha": 0.0, "scale": 0.4, "time": 0.6},
		{"do": "caption", "text": PlayerCopy.ENDING_NEXT_SPACE, "for": 2.2},
	],
}
