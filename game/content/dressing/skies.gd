extends RefCounted
## The skies of the space levels, as data. A sky is what a kit/look.gd preset names in "vista": the backdrop's colours and
## weather ("sky", the uniforms of kit/space_vista.gdshader) and the far things in front of it ("far", kit/far_sky.gd).
## A dressing takes one by its look ("look": "moon_dawn") and may add its own far things and its landmark in "far".
##
## Positions are screen heights from the middle of the screen, x to the right, y up; sizes are screen heights too, so 0.4 is
## four tenths of the screen tall on every phone and at every zoom. A far thing:
##   "part"    a part of assets/models/space_far.glb (moon_cheese, moon_crater, moon_moss, moonlet_house, moonlet_washing,
##             moonlet_tree, far_rock_a, far_rock_b, far_rocket, far_kite), or
##   "planet"  a banded giant {"light", "dark", "spot", "bands", "ring": {"light", "dark"}}, or
##   any kit prop: "kind" and its fields as in a dressing, or "model" (a res:// GLB), "parts" and "colors"
##   "at" [x, y]; "size" its height; "share" how fast it slides as the camera pans (0 still, 0.3 near)
##   "haze"    0 its own colours, 1 lost in the sky; "tilt" [x, y, z] degrees; "colors" {slot: hex} over the usual ones
##   "spin"    degrees a second round its own upright; "bob" how far it rides up and down; "rock" degrees it leans to and fro
##   "drift"   screen heights a second it sails across (it comes round again); "detail" true: left out on Low graphics
##   "lands"   on the landmark: as the ending begins it slides up out of the sky, for a scene that brings it down
## Later things in a list stand nearer.

const SKIES := {
	# A plain day by the sea, for a level on real ground: pale and calm, paler still where it meets the water, and nothing in it.
	"sea_day": {
		"sky": {"high": "8ec3e0", "middle": "bcdde8", "low": "dcebe6", "at": 0.22, "stars": "ffffff", "star_share": 0.0, "star_light": 0.0, "glow": "f4f6e8", "glow_at": [0.2, 0.2, 1.0, 0.35]},
		"haze": "bcdde8", "key": "fff3d6", "shade": "9fc2c8", "far": []},
	# The inside of a paper book: plain mint, a touch lighter low down, and nothing else in it.
	"mint_paper": {
		"sky": {"high": "9fd8c4", "middle": "bfe8d6", "low": "e4f6e8", "at": 0.05, "stars": "ffffff", "star_share": 0.0, "star_light": 0.0, "glow": "f4fbe9", "glow_at": [0.1, -0.1, 0.9, 0.5]},
		"haze": "bfe8d6", "key": "fff6e2", "shade": "8fc4b4",
		"far": [
			{"kind": "03_dentures", "at": [0.78, 0.24], "size": 0.34, "share": 0.05, "haze": 0.55, "color": "ffc4cb", "rock": 5.0, "bob": 0.012, "tilt": [0, -18, 10]},
			{"kind": "03_dentures", "at": [-0.86, -0.20], "size": 0.20, "share": 0.09, "haze": 0.42, "color": "ffc4cb", "rock": 7.0, "bob": 0.010, "tilt": [0, 16, -14]},
			{"kind": "03_cloud", "at": [-0.70, 0.40], "size": 0.11, "share": 0.06, "haze": 0.12, "color": "fffaf0", "drift": 0.006, "bob": 0.006},
			{"kind": "03_cloud", "at": [0.62, 0.45], "size": 0.08, "share": 0.05, "haze": 0.25, "color": "fffaf0", "drift": 0.004, "bob": 0.005},
			{"kind": "03_cloud", "at": [0.10, -0.42], "size": 0.13, "share": 0.09, "haze": 0.15, "color": "fffaf0", "drift": -0.008, "bob": 0.008}]},
	# Early morning on a pink moon: rose and peach, round clouds below, a great pale crater moon.
	"moon_dawn": {
		"sky": {"high": "8f86c4", "middle": "eab0bd", "low": "ffe0bd", "at": 0.06, "stars": "fff6e4", "star_share": 0.55, "star_light": 0.75,
			"glow": "fff0cf", "glow_at": [0.62, 0.30, 0.42, 0.75], "clouds": {"top": -0.27, "lit": "fff4e6", "dark": "e8a9ba"}},
		"haze": "d9a5bd", "key": "fff1dc", "shade": "a88bb8",
		"far": [
			{"part": "moon_crater", "at": [0.62, 0.17], "size": 0.62, "share": 0.03, "haze": 0.34, "spin": 0.5, "tilt": [12, 0, -14], "colors": {"rock": "f6d3d3", "rock_dark": "d79fb8", "rock_light": "fff0e4"}},
			{"part": "moonlet_washing", "at": [-0.62, 0.22], "size": 0.15, "share": 0.10, "haze": 0.38, "bob": 0.008, "rock": 2.0, "tilt": [16, 14, 0]},
			{"part": "far_rock_b", "at": [0.98, -0.16], "size": 0.09, "share": 0.18, "haze": 0.3, "bob": 0.01, "spin": 3.0, "tilt": [14, 0, 6], "detail": true}]},
	# A deep blue evening under a giant with a ring, its moon beside it.
	"ringed_giant": {
		"sky": {"high": "1c2657", "middle": "35539a", "low": "7f9fd0", "at": 0.10, "stars": "fff1cf", "star_share": 1.0, "star_light": 1.0,
			"glow": "8f8fd8", "glow_at": [0.42, 0.16, 0.55, 0.45]},
		"haze": "3c5596", "key": "fff0d6", "shade": "8088c4",
		"far": [
			{"planet": {"light": "ffe3bd", "dark": "eba98a", "spot": "fff3d8", "bands": 4.6, "ring": {"light": "ffe9c4", "dark": "c99ac4"}}, "at": [0.50, 0.17], "size": 0.66, "share": 0.03, "haze": 0.10, "tilt": [16, 0, -20]},
			{"part": "moon_cheese", "at": [-0.34, 0.31], "size": 0.12, "share": 0.05, "haze": 0.25, "spin": 1.2},
			{"part": "moonlet_house", "at": [-0.74, 0.13], "size": 0.19, "share": 0.11, "haze": 0.25, "bob": 0.008, "rock": 1.5, "tilt": [16, 10, 0]},
			{"part": "far_rocket", "at": [-0.2, -0.30], "size": 0.055, "share": 0.16, "haze": 0.15, "drift": 0.02, "bob": 0.012, "tilt": [0, 0, 9], "detail": true}]},
	# A green night: slow curtains of light over a mossy moon.
	"aurora": {
		"sky": {"high": "123344", "middle": "1d5f66", "low": "4fa08c", "at": 0.12, "stars": "e9fff0", "star_share": 0.9, "star_light": 0.9,
			"weather": "aurora", "weather_a": "a8f5b4", "weather_b": "7fb6f0", "glow": "7fe0b0", "glow_at": [-0.5, -0.45, 0.5, 0.35]},
		"haze": "2a6b70", "key": "eafff0", "shade": "5f95ae",
		"far": [
			{"part": "moon_moss", "at": [-0.60, -0.36], "size": 0.62, "share": 0.05, "haze": 0.36, "spin": 0.6, "tilt": [18, 0, 10]},
			{"part": "moonlet_tree", "at": [0.66, 0.22], "size": 0.2, "share": 0.10, "haze": 0.3, "bob": 0.008, "rock": 1.5, "tilt": [14, -12, 0]},
			{"part": "far_kite", "at": [0.2, 0.36], "size": 0.075, "share": 0.14, "haze": 0.05, "drift": 0.014, "bob": 0.02, "rock": 4.0, "detail": true},
			{"part": "far_rock_a", "at": [1.0, -0.2], "size": 0.08, "share": 0.18, "haze": 0.35, "spin": 4.0, "bob": 0.01, "detail": true}]},
	# Sunset in a haze of warm dust, with a low half sunk cheese moon and rocks drifting by.
	"sunset_dust": {
		"sky": {"high": "573569", "middle": "cf6f74", "low": "ffbf77", "at": 0.02, "stars": "fff0c8", "star_share": 0.7, "star_light": 0.8,
			"glow": "ffd98f", "glow_at": [-0.42, -0.24, 0.5, 0.85], "clouds": {"top": -0.31, "lit": "ffd19a", "dark": "a95a78"}},
		"haze": "c76f77", "key": "ffe6b8", "shade": "9a6090",
		"far": [
			{"part": "moon_cheese", "at": [-0.46, -0.12], "size": 0.70, "share": 0.03, "haze": 0.16, "spin": 0.5, "tilt": [10, 0, 12], "colors": {"cheese": "ffd987", "cheese_dark": "e99a5c", "cheese_light": "fff0bf"}},
			{"part": "far_rock_b", "at": [0.72, 0.27], "size": 0.14, "share": 0.10, "haze": 0.45, "spin": 1.5, "bob": 0.008, "tilt": [14, 0, -8]},
			{"part": "far_rock_a", "at": [0.48, 0.36], "size": 0.06, "share": 0.08, "haze": 0.5, "spin": 3.0, "bob": 0.006},
			{"part": "far_kite", "at": [0.42, 0.10], "size": 0.17, "share": 0.13, "haze": 0.2, "bob": 0.012, "drift": 0.003, "rock": 2.0, "tilt": [8, 0, 0]}]},
	# Inside a great glowing shell, looking out of its mouth at the night.
	"glow_shell": {
		"sky": {"high": "213a6b", "middle": "3f6f9c", "low": "8fc4c4", "at": 0.1, "stars": "fff6da", "star_share": 1.0, "star_light": 1.0,
			"weather": "shell", "weather_a": "ffcfa6", "weather_b": "8d5a86", "mouth": [0.30, 0.10, 0.30], "glow": "fff0c9", "glow_at": [0.30, 0.10, 0.2, 0.25]},
		"haze": "a87a94", "key": "fff0d8", "shade": "a888b0",
		"far": [
			{"part": "moon_crater", "at": [0.36, 0.12], "size": 0.22, "share": 0.05, "haze": 0.2, "spin": 0.8, "colors": {"rock": "dfe6f4", "rock_dark": "a3b4d8", "rock_light": "ffffff"}},
			{"part": "far_rock_a", "at": [-0.60, 0.30], "size": 0.10, "share": 0.13, "haze": 0.2, "bob": 0.012, "spin": 2.0}]},
	# Bath time: a clean pale blue going pink, with banks of cloud like suds.
	"bubble_bath": {
		"sky": {"high": "6fb4d6", "middle": "b8dfea", "low": "ffe0e4", "at": 0.04, "stars": "ffffff", "star_share": 0.35, "star_light": 0.7,
			"glow": "fff6ea", "glow_at": [-0.45, 0.32, 0.5, 0.6], "clouds": {"top": -0.24, "lit": "fffaf8", "dark": "f2c3d0"}},
		"haze": "bcdce8", "key": "fff6ea", "shade": "a9a3c8",
		"far": [
			{"part": "moonlet_washing", "at": [-0.86, 0.30], "size": 0.13, "share": 0.10, "haze": 0.3, "bob": 0.008, "rock": 2.0, "tilt": [16, 14, 0]},
			{"part": "far_kite", "at": [0.86, 0.36], "size": 0.09, "share": 0.14, "haze": 0.1, "bob": 0.014, "rock": 4.0, "detail": true}]},
	# A violet night with a river of stars and kites let go into it.
	"lantern_night": {
		"sky": {"high": "2a2358", "middle": "57428c", "low": "a06fa8", "at": 0.12, "stars": "fff2cf", "star_share": 1.0, "star_light": 1.0,
			"weather": "river", "weather_a": "ffe6c4", "weather_b": "b583c9", "glow": "ffc98f", "glow_at": [0.0, -0.6, 0.6, 0.4]},
		"haze": "5b468e", "key": "fff0d2", "shade": "8f7cc0",
		"far": [
			{"part": "moon_cheese", "at": [-0.70, 0.24], "size": 0.32, "share": 0.03, "haze": 0.12, "spin": 0.6, "tilt": [8, 0, 10]},
			{"part": "far_kite", "at": [0.24, 0.30], "size": 0.09, "share": 0.08, "haze": 0.15, "bob": 0.014, "drift": 0.003, "rock": 4.0},
			{"part": "far_kite", "at": [0.52, 0.13], "size": 0.14, "share": 0.11, "haze": 0.05, "bob": 0.014, "drift": 0.004, "rock": 4.0},
			{"part": "moonlet_house", "at": [0.98, -0.12], "size": 0.17, "share": 0.13, "haze": 0.25, "bob": 0.008, "rock": 1.5, "tilt": [16, -14, 0]}]},
	# Close by a big golden sun: cream and gold, hardly a star.
	"golden_sun": {
		"sky": {"high": "77a9b8", "middle": "f3d59a", "low": "ffeec2", "at": -0.02, "stars": "ffffff", "star_share": 0.4, "star_light": 0.55,
			"glow": "fff3bd", "glow_at": [0.55, 0.30, 0.60, 0.95], "clouds": {"top": -0.29, "lit": "fffaf0", "dark": "f0c79a"}},
		"haze": "f1d7a4", "key": "fff6dc", "shade": "d9a888",
		"far": [
			{"planet": {"light": "ffe48f", "dark": "ffc766", "spot": "fff6c9", "bands": 2.4}, "at": [0.55, 0.30], "size": 0.60, "share": 0.02, "haze": 0.0, "tilt": [10, 0, 14]},
			{"part": "moonlet_tree", "at": [-0.66, 0.20], "size": 0.2, "share": 0.10, "haze": 0.28, "bob": 0.008, "rock": 1.5, "tilt": [14, 12, 0]},
			{"part": "far_kite", "at": [-0.28, 0.36], "size": 0.08, "share": 0.13, "haze": 0.1, "drift": 0.012, "bob": 0.02, "rock": 4.0, "colors": {"lamp": "dd7460"}, "detail": true}]},
}

static func has(name: String) -> bool:
	return SKIES.has(name)

static func sky(name: String) -> Dictionary:
	return SKIES.get(name, {})
