extends RefCounted
## Turn of the Tide's dressing, with every prop on the spread-out floors
## (core/journey/turn_of_the_tide_v3_catalog.gd SPREAD: the mole 192 cm west, the
## sea chamber 96, the mill and east terraces 64 east, the rock 256).
## Turn of the Tide at dusk: pale sand beaches, terracotta terraces and honey
## cobbled quays. A harbour light, a boathouse, trees, lamps and a beached boat
## stand on the bank behind the quays; low flowers line the beach fronts, so
## nothing on the camera's side of the harbour can hide a spirit. Low bollards
## stand on the quay fenders and ivy hangs down the quay faces, off every
## walkable floor; lobster pots and barrels sit out on the foreshore.

const DATA := {
	"look": "dusk",
	"tag": "wooden_plaque",
	"barrier": "rope",
	"ground": {"*": "terracotta",
		"mole-beach": "sand", "w-beach": "sand", "m-beach": "sand", "e-beach": "sand", "r-beach": "sand",
		"mole-quay": "honey_cobble", "w-quay": "honey_cobble", "m-quay": "honey_cobble", "e-quay": "honey_cobble", "r-quay": "honey_cobble",
		"sea-chamber": "timber", "lock-chamber": "timber"},
	"stairs": "timber",
	"bridges": "timber",
	# Pieces (content/dressing/piece_styles.gd): brass levers and selectors and
	# a bell for a goal (the mole's lantern is pinned).
	"lever": "brass",
	"selector": "brass",
	"pad": "board",
	"ball_pad": "woven_mat",
	"goal": "bell",
	"lift": "plain",
	"deck": "plank",
	"bridge_sound": "water",
	"raft": "logs",
	"ladder": "rope",
	"ladder_pull": "none",
	"leap": "ladder",
	"fog": "mist",
	"spillway": "trickle",
	"carried_item": "parcel",
	"current": "ripples",
	"pulley": "theme_hanger",
	# The quays' lamps are the harbour's.
	"picks": {"lamp": "pile_lamp"},
	"seabed": "sand",
	"item_spot": "none",
	"swing": "crane_bucket",
	"link": "harbour",
	# The sluice moves water: its winch hauls a sluice gate right in front of it up over a sheave
	# (tide_world._build_sluice), which drains the pool over the stones it holds shut into the
	# harbour; the water is the visible cause there.
	"drained_by": ["sluice"],
	"water_driven": ["sluice"],
	# Decks that sink whole while shut instead of sagging (tide_world._sink_whole): the railed
	# gangway goes under the water with its rails, its top this many metres under the surface.
	"sunk_whole": {"jetty-3": 0.66},
	# How each crossing is built (tide_world._lay_deck); "stones" stand in
	# the channel as they are, under the water when it rises over them. The
	# slipway is its winch's ramp (tide_world._build_ramps).
	"decks": {"sand-1": "sand", "stones-1": "stones", "stones-2": "stones", "stones-3": "stones",
		"jetty-1": "jetty", "jetty-2": "jetty", "boom-jetty": "jetty", "jetty-3": "gangway", "towpath": "towpath", "punt-ferry": "punt"},
	# Mooring posts on the bank at a crossing's end ([x, z] cm, tide_world._moorings), each tied
	# to by the rope of the winch that hauls the crossing.
	"moorings": {"jetty-3": [[1396, -424]], "sea-gate-out": [[-906, 76]]},
	# Rowboats moored in the harbour channels, clear of every crossing, riding
	# the named water: heading in radians.
	"moored_boats": [{"at": [-32, 176], "heading": 0.12, "water": "harbour"}, {"at": [544, 168], "heading": -0.18, "water": "harbour"},
		{"at": [1504, -176], "heading": 0.10, "water": "harbour"}],
	"fireflies": 12,
	"props": {"*": [
		# Behind the mole: the harbour light on its bank.
		{"kind": "bank", "rect": [-1152, -690, -896, -490], "surface": "mole-quay", "height": 12},
		{"kind": "tower", "at": [-1052, -605], "surface": "mole-quay", "y": 12, "size": 0.7},
		{"kind": "bush", "at": [-942, -540], "surface": "mole-quay", "y": 12, "size": 0.7},
		# Behind the west quay, east of the quay catwalk: a tree, a lamp and a bench.
		{"kind": "bank", "rect": [-424, -650, -224, -490], "surface": "w-quay", "height": 12},
		{"kind": "tree", "at": [-384, -585], "surface": "w-quay", "y": 12, "size": 0.8},
		{"slot": "lamp", "at": [-322, -530], "surface": "w-quay", "y": 12, "bunting": [-232, -640]},
		{"kind": "bench", "at": [-264, -545], "surface": "w-quay", "y": 12},
		# Behind the mill quay's steps, kept clear of them.
		{"kind": "bank", "rect": [64, -690, 448, -560], "surface": "m-quay", "height": 12},
		{"kind": "tree", "at": [124, -620], "surface": "m-quay", "y": 12, "size": 0.7},
		{"kind": "bush", "at": [254, -610], "surface": "m-quay", "y": 12, "size": 0.7},
		{"kind": "tree", "at": [389, -625], "surface": "m-quay", "y": 12, "size": 0.7, "variant": 1},
		# Behind the east quay: the boathouse, crates, a lamp and a beached boat.
		{"kind": "bank", "rect": [640, -700, 1356, -490], "surface": "e-quay", "height": 12},
		{"kind": "crate", "at": [714, -535], "surface": "e-quay", "y": 12, "stack": true},
		{"kind": "cottage", "at": [874, -605], "surface": "e-quay", "y": 12, "width": 170, "depth": 100, "size": 0.85},
		{"slot": "lamp", "at": [1221, -530], "surface": "e-quay", "y": 12, "bunting": [1396, -655]},
		{"kind": "boat", "at": [1326, -590], "surface": "e-quay", "y": 12, "rot": 12},
		# Behind the rock quay: trees and a lamp above the bell.
		{"kind": "bank", "rect": [1600, -670, 1984, -490], "surface": "r-quay", "height": 12},
		{"kind": "tree", "at": [1676, -585], "surface": "r-quay", "y": 12, "size": 0.85, "variant": 1},
		{"slot": "lamp", "at": [1796, -530], "surface": "r-quay", "y": 12, "bunting": [1956, -640]},
		{"kind": "tree", "at": [1906, -595], "surface": "r-quay", "y": 12, "size": 0.8},
		# The beach fronts: low banks of flowers that never hide a spirit.
		{"kind": "bank", "rect": [-1152, 484, -896, 514], "surface": "mole-beach", "height": 6},
		{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [-1117, 499], "to": [-932, 499], "count": 3, "surface": "mole-beach", "y": 6, "vary": true},
		{"kind": "bank", "rect": [-270, 484, -150, 514], "surface": "w-beach", "height": 6},
		{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [-240, 499], "to": [-180, 499], "count": 2, "surface": "w-beach", "y": 6, "vary": true},
		{"kind": "bank", "rect": [64, 484, 256, 514], "surface": "m-beach", "height": 6},
		{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [104, 499], "to": [214, 499], "count": 2, "surface": "m-beach", "y": 6, "vary": true},
		{"kind": "bank", "rect": [640, 484, 1408, 514], "surface": "e-beach", "height": 6},
		{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [674, 499], "to": [1376, 499], "count": 5, "surface": "e-beach", "y": 6, "vary": true},
		{"kind": "bank", "rect": [1600, 484, 1984, 514], "surface": "r-beach", "height": 6},
		{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [1631, 499], "to": [1956, 499], "count": 4, "surface": "r-beach", "y": 6, "vary": true},
		# Sea grass along the beaches' front edges: flat, and gone on low quality.
		{"kind": "row", "of": {"kind": "tuft", "detail": true}, "from": [-490, 468], "to": [-250, 468], "count": 5, "surface": "w-beach", "vary": true},
		{"kind": "row", "of": {"kind": "tuft", "detail": true}, "from": [664, 468], "to": [1386, 468], "count": 7, "surface": "e-beach", "vary": true},
		# Bollards on the quay fenders, just off each quay's front edge and clear of its steps.
		{"kind": "bollard", "at": [-1140, -216], "surface": "mole-quay"}, {"kind": "bollard", "at": [-908, -216], "surface": "mole-quay"},
		{"kind": "bollard", "at": [-500, -216], "surface": "w-quay"}, {"kind": "bollard", "at": [-240, -216], "surface": "w-quay"},
		{"kind": "bollard", "at": [76, -216], "surface": "m-quay"}, {"kind": "bollard", "at": [436, -216], "surface": "m-quay"},
		{"kind": "bollard", "at": [652, -216], "surface": "e-quay"}, {"kind": "bollard", "at": [1396, -216], "surface": "e-quay"},
		{"kind": "bollard", "at": [1612, -216], "surface": "r-quay"}, {"kind": "bollard", "at": [1972, -216], "surface": "r-quay"},
		# Ivy down the quay faces.
		{"kind": "ivy", "at": [-952, -213], "surface": "mole-quay", "length": 50}, {"kind": "ivy", "at": [-632, -213], "surface": "w-quay", "length": 45},
		{"kind": "ivy", "at": [-300, -213], "surface": "w-quay", "length": 55}, {"kind": "ivy", "at": [230, -213], "surface": "m-quay", "length": 50},
		{"kind": "ivy", "at": [914, -213], "surface": "e-quay", "length": 45}, {"kind": "ivy", "at": [1266, -213], "surface": "e-quay", "length": 55},
		{"kind": "ivy", "at": [1836, -213], "surface": "r-quay", "length": 50},
		# Out on the foreshore, below the beaches: lobster pots and barrels.
		{"kind": "lobster_pot", "at": [-430, 575], "surface": "w-beach", "y": -30, "rot": 12}, {"kind": "barrel", "at": [-300, 600], "surface": "w-beach", "y": -30},
		{"kind": "lobster_pot", "at": [764, 590], "surface": "e-beach", "y": -30, "rot": -20}, {"kind": "barrel", "at": [1246, 585], "surface": "e-beach", "y": -30},
		{"kind": "lobster_pot", "at": [1726, 575], "surface": "r-beach", "y": -30, "rot": 30}, {"kind": "barrel", "at": [1876, 600], "surface": "r-beach", "y": -30},
		# Shells along the beach fronts: flat, so they may lie on the sand.
		{"kind": "row", "of": {"kind": "rug", "width": 8, "depth": 6, "color": "efe0cc"}, "from": [-470, 458], "to": [-280, 462], "count": 3, "surface": "w-beach", "vary": true},
		{"kind": "row", "of": {"kind": "rug", "width": 8, "depth": 6, "color": "e8c4b4"}, "from": [704, 460], "to": [1336, 456], "count": 4, "surface": "e-beach", "vary": true},
		{"kind": "row", "of": {"kind": "rug", "width": 8, "depth": 6, "color": "efe0cc"}, "from": [1656, 458], "to": [1936, 462], "count": 3, "surface": "r-beach", "vary": true},
	]},
}
