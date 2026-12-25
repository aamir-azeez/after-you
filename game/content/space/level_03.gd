extends RefCounted
## Space level 3, Open Wide: a pop-up book about a crocodile's teeth, three pages, one a stage. Turning the reel pulls the
## floss through the fold and turns the page, and every flat piece of paper on it stands up, or folds down, with whoever is
## on it. The floss has a reel at each end, one down on the page and one up on the books behind, and both turn the same
## page, so whoever gets up first turns it for the other.
##
## Heights over each stage's page, by the reel's page (cm):
##   1 Take a Seat       chair 0, 180                                                 the books: 262
##   2 Brush Up          brush 0, 180, 90   toothpaste 150, 0, 285   mirror 285, 0, 90  the books: 375
##   3 One Loose Tooth   left 0, 180, 90    right 270, 180, 0        far one 270, 0, 90  the books: 270
##
## A jump rises 100 cm, 184 off a friend's head. The one at the reel is always too far off to be on the paper as it rises,
## so nobody gets up alone. On stage 2 the toothpaste is tallest on the page after it is flat: be on it when it looks
## useless. On stage 3 hands are full of tooth and can't jump, so it is walked over paper that stands level: the way up goes
## down first. Nothing tall stands near the paper: from a lolly a pip alone would get on it once it is up. Each stage stands on its own floors only ("floors"): the page before is over.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "Open Wide"
const SUMMARY := "A pop-up book about a crocodile's teeth, and you're in it."
const COMPLETION := "All his own teeth."
const STAGES := {
	"turn-the-page": {"title": "Take a Seat", "hint_a": "Turn the reel and see what the paper does.", "hint_b": "Get on the chair while it's still flat."},
	"the-castle-page": {"title": "Brush Up", "hint_a": "Every page puts everything at a new height.", "hint_b": "Hop from the brush onto the flat toothpaste."},
	"the-last-page": {"title": "One Loose Tooth", "hint_a": "You can't jump holding his tooth. Walk where the paper is level.", "hint_b": "Sometimes the way up goes down first."},
}
const PIECES := {
	"ribbon": "ribbon_reel", "ribbon-top": "ribbon_reel", "castle-ribbon": "ribbon_reel", "castle-ribbon-top": "ribbon_reel", "last-ribbon": "ribbon_reel", "last-ribbon-top": "ribbon_reel",
	"house": "pop_chair", "tree": "pop_brush", "tower": "pop_paste", "swan": "pop_mirror", "left": "pop_tooth", "right-hand": "pop_gold_tooth", "cloud": "pop_tooth", "star": "03_tooth",
}
const BOOSTS := {
	"house": "One gets on the paper late. The friend below still has to be on it when it is turned again.",
	"tree": "One gets on the paper late. The friend below still has to be on it when it is turned again.",
	"tower": "One gets on the paper late. The friend below still has to be on it when it is turned again.",
	"swan": "One gets on the paper late. The friend below still has to be on it when it is turned again.",
	"shelf": "From paper that stands half way. The friend is lifted by the reel up there.",
	"left": "Empty hands only: the tooth still has to be walked over level paper.",
	"right-hand": "Empty hands only: the tooth still has to be walked over level paper.",
	"last": "Empty hands only: the tooth still has to be walked over level paper.",
	"books": "Skill: Past the page before it is turned. The friend left below still needs the paper lifted.",
	"cloud": "Skill: From the shelf onto the cloud as it goes by. The tooth still has to be walked over level paper.",
}
## The heights of the pages (cm).
const TWO := 262
const THREE := 637
const LAST := 907
const BOOKS := ["1", "2", "3"]

## The two ends of a page's ribbon, turning as one.
static func _ribbon(id: String, low: Array, low_floor: String, low_height: int, high: Array, high_floor: String, high_height: int, pages: int) -> Array:
	var values := BOOKS.slice(0, pages)
	return [{"block": "selector", "id": id, "at": low, "surface": low_floor, "owner": "p0", "height": low_height, "values": values, "initial": "1", "joined": id, "word": "reel"},
		{"block": "selector", "id": id + "-top", "at": high, "surface": high_floor, "owner": "p1", "height": high_height, "values": values, "initial": "1", "joined": id, "word": "reel"}]

## A piece of paper that stands at `heights` (cm over `page`, one a page) in `rect`: its stops as crossings.
static func _paper(id: String, rect: Array, page: int, heights: Array, from: String, to: String) -> Array:
	return range(heights.size()).map(func(index: int) -> Dictionary: return {"id": "%s-%d" % [id, index + 1], "rect_cm": rect, "from_surface": from, "to_surface": to, "height_cm": page + int(heights[index])})

static func _pop_up(id: String, ribbon: String, pages: int) -> Dictionary:
	var stops: Dictionary = {}
	for index in range(pages): stops["%s-%d" % [id, index + 1]] = {"control_id": ribbon, "value": BOOKS[index]}
	return {"block": "platform", "id": id, "stops": stops, "solid": true}

static func source() -> Dictionary:
	return {
		"starts": {"p0": {"position_cm": [350, 250], "height_cm": 0, "surface_id": "page"}, "p1": {"position_cm": [460, 330], "height_cm": 0, "surface_id": "page"}},
		"items": [{"id": "star", "at": "star-hole"}],
		"item_spots": [{"id": "star-hole", "surface_id": "shelf", "position_cm": [2060, -690], "height_cm": THREE}],
		"islands": [{"id": "page", "rect_cm": [120, 0, 640, 440], "height_cm": 0}, {"id": "front", "rect_cm": [640, 180, 820, 440], "height_cm": 0}, {"id": "right", "rect_cm": [820, 0, 1260, 440], "height_cm": 0},
			{"id": "books", "rect_cm": [560, -340, 1260, 0], "height_cm": TWO}, {"id": "shelf", "rect_cm": [1680, -780, 2200, -340], "height_cm": THREE}, {"id": "last", "rect_cm": [2580, -1020, 3120, -480], "height_cm": LAST}],
		"bridges": _paper("house", [640, 20, 820, 180], 0, [0, 180], "page", "books")
			+ _paper("tree", [1260, -250, 1420, -90], TWO, [0, 180, 90], "books", "shelf") + _paper("tower", [1680, -340, 1860, -180], TWO, [150, 0, 285], "books", "shelf") + _paper("swan", [1680, -160, 1860, 0], TWO, [285, 0, 90], "books", "shelf")
			+ _paper("left", [2200, -720, 2380, -460], THREE, [0, 180, 90], "shelf", "last") + _paper("right-hand", [2380, -600, 2580, -460], THREE, [270, 180, 0], "shelf", "last") + _paper("cloud", [2380, -720, 2580, -600], THREE, [270, 0, 90], "shelf", "last"),
		"stages": [
			{"id": "turn-the-page", "floors": ["page", "front", "right", "books"], "item_starts": {"star": "away"},
				"blocks": _ribbon("ribbon", [220, 60], "page", 0, [980, -60], "books", TWO, 2) + [_pop_up("house", "ribbon", 2),
					{"block": "ring_bell", "id": "first-goal", "at": [780, -230], "surface": "books", "owner": "p1", "height": TWO, "radius": 60, "plate": true}]},
			{"id": "the-castle-page", "floors": ["books", "shelf"], "item_starts": {"star": "away"},
				"blocks": _ribbon("castle-ribbon", [800, -290], "books", TWO, [1750, -540], "shelf", THREE, 3) + [_pop_up("tree", "castle-ribbon", 3), _pop_up("tower", "castle-ribbon", 3), _pop_up("swan", "castle-ribbon", 3),
					{"block": "ring_bell", "id": "castle-goal", "at": [1980, -520], "surface": "shelf", "owner": "p0", "height": THREE, "radius": 60, "plate": true}]},
			{"id": "the-last-page", "floors": ["shelf", "last"], "item_starts": {"star": "star-hole"},
				"blocks": _ribbon("last-ribbon", [1760, -730], "shelf", THREE, [2660, -960], "last", LAST, 3) + [_pop_up("left", "last-ribbon", 3), _pop_up("right-hand", "last-ribbon", 3), _pop_up("cloud", "last-ribbon", 3),
					{"block": "ring_bell", "id": "last-goal", "at": [2920, -760], "surface": "last", "owner": "p1", "height": LAST, "radius": 60, "plate": true, "when": {"item_id": "star", "carried": true}}]},
		]}

const ROUTE := {
	"turn-the-page": {"turns": [
		[["walk", [254, 82]], ["wait", 110], ["tap"], ["wait", 40]],
		[["walk", [730, 300]], ["walk", [730, 100]], ["until_height", 180], ["jump", [730, -70], "books"], ["walk", [945, -80]], ["tap"], ["wait", 180], ["tap"], ["walk", [808, -230]]],
		[["walk", [560, 100]], ["walk", [730, 100]], ["until_height", 180], ["jump", [730, -70], "books"], ["walk", [752, -230]], ["wait", 200]],
	]},
	"the-castle-page": {"turns": [
		[["walk", [834, -268]], ["wait", 110], ["tap"], ["wait", 190], ["tap"], ["wait", 40]],
		[["walk", [1340, -170]], ["until_height", 442], ["walk", [1400, -200]], ["jump", [1730, -260], "tower-2"], ["until_height", 547], ["walk", [1770, -320]], ["jump", [1770, -430], "shelf"], ["walk", [1760, -495]],
			["tap"], ["wait", 200], ["tap"], ["wait", 190], ["tap"], ["wait", 30], ["walk", [1952, -520]]],
		[["walk", [1200, -170]], ["wait", 60], ["walk", [1340, -170]], ["until_height", 442], ["walk", [1400, -200]], ["jump", [1730, -260], "tower-2"], ["until_height", 547], ["walk", [1770, -320]], ["jump", [1770, -430], "shelf"], ["walk", [1960, -430]], ["walk", [2012, -515]]],
	]},
	"the-last-page": {"turns": [
		[["walk", [1805, -718]], ["wait", 210], ["tap"], ["wait", 180], ["tap"], ["wait", 180], ["tap"], ["wait", 40]],
		[["walk", [2060, -655]], ["tap"], ["walk", [2280, -530]], ["until_height", 817], ["walk", [2480, -530]], ["wait", 220], ["until_height", 907], ["walk", [2700, -600]],
			["walk", [2920, -692]], ["tap"], ["walk", [2700, -940]], ["tap"], ["wait", 130], ["tap"], ["wait", 130], ["tap"], ["wait", 110], ["walk", [2948, -760]]],
		[["walk", [2280, -590]], ["until_height", 817], ["walk", [2480, -530]], ["wait", 130], ["until_height", 907], ["walk", [2700, -600]], ["walk", [2892, -760]], ["wait", 200]],
	]},
}

## The last scene (services/ending_scene.gd), in metres from the middle of the last floor. He has ducked down; the page he is on
## lies over the floor. The pips take its two front corners and run it over their heads, he stands up out of it with his
## mouth open, they climb in and put the tooth back, and he tries it out on them. Two teeth open like doors.
const ENDING := {
	"cast": {"holds": "star", "fallback": "p0"},
	"origin": "last",
	"hides": ["page", "goal"],
	"props": {
		"page": {"shape": "paper", "part": "croc_page", "scale": 0.8, "at": [0.0, 0.03, -1.5]},
		"body": {"shape": "paper", "part": "croc_body", "scale": 0.8, "at": [0.0, 0.03, -1.42], "ride": "page"},
		"mouth": {"shape": "paper", "part": "croc_mouth", "scale": 0.8, "at": [0.0, 0.03, -1.36], "ride": "page"},
		"jaw": {"shape": "paper", "part": "croc_jaw", "scale": 0.8, "at": [0.0, 0.03, -0.80], "ride": "page"},
		"teddy": {"shape": "paper", "part": "croc_teddy", "scale": 0.8, "at": [0.35, 0.03, -0.62], "ride": "page"},
		"head": {"shape": "paper", "part": "croc_head", "scale": 0.8, "at": [0.0, 0.03, -1.40], "ride": "page"},
		"snout": {"shape": "paper", "part": "croc_snout_doors", "scale": 0.8, "at": [0.0, 0.03, -0.72], "ride": "head"},
		"door_left": {"shape": "paper", "part": "croc_door", "scale": 0.8, "at": [-0.649, 1.326, -0.71], "ride": "head"},
		"door_right": {"shape": "paper", "part": "croc_door_right", "scale": 0.8, "at": [0.649, 1.326, -0.71], "ride": "head", "shown": false},
		"eye_left": {"shape": "paper", "part": "croc_pupil", "scale": 0.8, "at": [-0.84, 3.27, -1.36], "ride": "head"},
		"eye_right": {"shape": "paper", "part": "croc_pupil", "scale": 0.8, "at": [0.84, 3.27, -1.36], "ride": "head"},
		"lids": {"shape": "paper", "part": "croc_lids", "scale": 0.8, "at": [0.0, 0.03, -1.32], "ride": "head", "shown": false},
		"joy": {"shape": "paper", "part": "croc_joy", "scale": 0.8, "at": [0.0, 0.03, -1.32], "ride": "head", "shown": false},
		"grin": {"shape": "paper", "part": "croc_grin", "scale": 0.8, "at": [0.0, 0.03, -0.70], "ride": "head", "shown": false},
		"tooth": {"shape": "item", "style": "03_tooth", "at": [0.5, 1.2, 0.0]},
	},
	"steps": [
		{"do": "prop", "id": "tooth", "follow": "carrier"},
		{"do": "prop", "id": "page", "tilt": [90, 0], "time": 0.0},
		{"do": "prop", "id": "head", "to": [0.0, 1.03, -1.40], "time": 0.0},
		{"do": "camera", "frame": [[-2.9, 0.0, 3.8], [2.9, 0.0, 3.8], [0.0, 6.0, -1.5]], "margin": 0.35, "time": 1.4},
		# A corner each.
		{"do": "walk", "who": "carrier", "to": [2.25, 0.0, 2.35], "together": true},
		{"do": "walk", "who": "other", "to": [-2.25, 0.0, 2.35]},
		{"do": "face", "who": "carrier", "toward": "other"},
		{"do": "face", "who": "other", "toward": "carrier"},
		{"do": "wait", "time": 0.35},
		{"do": "pose", "who": "carrier", "hop": 0.25},
		{"do": "pose", "who": "other", "hop": 0.25},
		{"do": "wait", "time": 0.4},
		# Over their heads with it.
		{"do": "sound", "cue": "ending_puff"},
		{"do": "face", "who": "carrier", "toward": [2.0, 0.0, -4.0]},
		{"do": "face", "who": "other", "toward": [-2.0, 0.0, -4.0]},
		{"do": "prop", "id": "page", "tilt": [77, 0], "time": 0.45, "ease": "out"},
		{"do": "wait", "time": 0.55},
		{"do": "walk", "who": "carrier", "to": [1.25, 0.0, 0.35], "speed": 2.0, "together": true},
		{"do": "walk", "who": "other", "to": [-1.25, 0.0, 0.35], "speed": 2.0, "together": true},
		{"do": "prop", "id": "page", "tilt": [0, 0], "time": 1.5, "ease": "back"},
		{"do": "wait", "time": 0.95},
		{"do": "sound", "cue": "ending_stamp"},
		{"do": "shake", "amount": 0.7, "for": 0.5},
		{"do": "pose", "who": "carrier", "face": "wow", "for": 1.4},
		{"do": "pose", "who": "other", "face": "wow", "for": 1.4},
		{"do": "wait", "time": 0.6},
		{"do": "prop", "id": "page", "shiver": {"amp": 0.02, "rate": 9.0, "for": 1.2}},
		{"do": "prop", "id": "eye_left", "to": [-0.78, 3.10, -1.36], "time": 0.25},
		{"do": "prop", "id": "eye_right", "to": [0.78, 3.10, -1.36], "time": 0.25},
		{"do": "prop", "id": "lids", "show": true},
		{"do": "wait", "time": 0.14},
		{"do": "prop", "id": "lids", "show": false},
		{"do": "wait", "time": 0.55},
		# In they go, and the tooth with them.
		{"do": "move", "who": "carrier", "to": [0.44, 0.80, -1.05], "arc": 0.75, "time": 0.75},
		{"do": "wait", "time": 0.3},
		{"do": "move", "who": "other", "to": [-0.44, 0.80, -1.05], "arc": 0.75, "time": 0.75},
		{"do": "wait", "time": 0.85},
		{"do": "face", "who": "carrier", "toward": [0.6, 0.8, 6.0]},
		{"do": "face", "who": "other", "toward": [-0.2, 0.8, 6.0]},
		{"do": "prop", "id": "tooth", "to": [0.457, 1.90, -0.66], "time": 0.4, "ease": "in"},
		{"do": "wait", "time": 0.4},
		{"do": "prop", "id": "tooth", "show": false},
		{"do": "prop", "id": "door_right", "show": true},
		{"do": "sound", "cue": "ending_latch"},
		{"do": "pose", "who": "carrier", "cheer": true, "sparkle": true},
		{"do": "wait", "time": 0.5},
		# He feels it with his eyes.
		{"do": "prop", "id": "eye_left", "to": [-0.66, 3.08, -1.36], "time": 0.2},
		{"do": "prop", "id": "eye_right", "to": [0.66, 3.08, -1.36], "time": 0.2},
		{"do": "wait", "time": 0.75},
		{"do": "prop", "id": "head", "to": [0.0, 1.19, -1.40], "time": 0.22, "ease": "out"},
		{"do": "wait", "time": 0.24},
		{"do": "prop", "id": "head", "to": [0.0, 0.03, -1.40], "time": 0.09, "ease": "in"},
		{"do": "wait", "time": 0.09},
		{"do": "sound", "cue": "ending_stamp"},
		{"do": "shake", "amount": 1.4, "for": 0.7},
		{"do": "prop", "id": "page", "squash": 0.93, "time": 0.06},
		{"do": "wait", "time": 0.07},
		{"do": "prop", "id": "page", "squash": 1.0, "time": 0.45, "ease": "back"},
		{"do": "wait", "time": 0.9},
		# Oh no. Who saw?
		{"do": "prop", "id": "eye_left", "to": [-1.02, 3.27, -1.36], "time": 0.12},
		{"do": "prop", "id": "eye_right", "to": [0.66, 3.27, -1.36], "time": 0.12},
		{"do": "wait", "time": 0.55},
		{"do": "prop", "id": "eye_left", "to": [-0.66, 3.27, -1.36], "time": 0.16},
		{"do": "prop", "id": "eye_right", "to": [1.02, 3.27, -1.36], "time": 0.16},
		{"do": "wait", "time": 0.65},
		{"do": "move", "who": "carrier", "to": [0.457, 0.52, -0.84], "carried": true, "time": 0.2},
		{"do": "move", "who": "other", "to": [-0.457, 0.52, -0.84], "carried": true, "time": 0.2},
		{"do": "camera", "frame": [[-1.9, -0.8, -0.7], [1.9, 5.0, -1.4]], "margin": 0.2, "time": 0.9},
		{"do": "wait", "time": 0.5},
		{"do": "sound", "cue": "ending_hatch"},
		{"do": "prop", "id": "door_left", "turn": -118, "time": 0.4, "ease": "back"},
		{"do": "pose", "who": "other", "bump": true},
		{"do": "wait", "time": 0.45},
		{"do": "sound", "cue": "ending_hatch"},
		{"do": "prop", "id": "door_right", "turn": 118, "time": 0.4, "ease": "back"},
		{"do": "pose", "who": "carrier", "bump": true},
		{"do": "prop", "id": "eye_left", "to": [-0.74, 3.08, -1.36], "time": 0.2},
		{"do": "prop", "id": "eye_right", "to": [0.74, 3.08, -1.36], "time": 0.2},
		{"do": "wait", "time": 1.0},
		{"do": "pose", "who": "carrier", "face": "joy", "for": 6.0},
		{"do": "pose", "who": "other", "face": "joy", "for": 6.0},
		{"do": "sound", "cue": "ending_clear"},
		{"do": "prop", "id": "joy", "show": true},
		{"do": "prop", "id": "grin", "show": true},
		{"do": "prop", "id": "teddy", "to": [0.35, 0.03, -0.62], "arc": 0.35, "time": 0.5},
		{"do": "prop", "id": "head", "to": [0.0, 0.10, -1.40], "time": 0.3, "ease": "back"},
		{"do": "wait", "time": 0.6},
		{"do": "prop", "id": "teddy", "to": [0.35, 0.03, -0.62], "arc": 0.25, "time": 0.45},
		{"do": "wait", "time": 1.6},
		{"do": "tint", "color": "bfe8d6", "alpha": 1.0, "time": 0.6},
		{"do": "wait", "time": 0.7},
	],
}

const FLOSS := {"color": "7fd3b8", "stitch": "f3fff9"}
static var DATA := Kit.dressing({
	"goal": "03_rinse_cup", "look": "mint_paper", "fireflies": 0,
	"ground": {"*": "book_page", "shelf": "book_page_teal", "last": "book_page_gold"},
	"props": {
		"turn-the-page": [
			{"kind": "03_mouthwash", "at": [1180, 390], "surface": "right"},
			{"kind": "03_tube", "at": [1060, 250], "surface": "right", "rot": 20},
			{"kind": "03_lolly", "at": [170, 395], "surface": "page", "color": "e8705c"},
			{"kind": "03_sweet", "at": [560, 395], "surface": "page", "color": "6fa8dc"},
			{"kind": "03_sweet", "at": [860, 410], "surface": "right", "color": "e8705c"},
			{"kind": "03_apple_core", "at": [1010, 415], "surface": "right"},
			{"kind": "03_no_biting", "at": [610, -290], "surface": "books"},
			{"kind": "03_lolly", "at": [596, -48], "surface": "books", "color": "6fa8dc"},
			{"kind": "03_sweet", "at": [1110, -190], "surface": "books", "color": "f4bd4a"},
		],
		"the-castle-page": [
			{"kind": "03_no_biting", "at": [610, -290], "surface": "books"},
			{"kind": "03_lolly", "at": [596, -48], "surface": "books", "color": "6fa8dc"},
			{"kind": "03_sweet", "at": [1110, -190], "surface": "books", "color": "f4bd4a"},
			{"kind": "03_sweet", "at": [1205, -290], "surface": "books", "color": "e8705c"},
			{"kind": "03_mouthwash", "at": [935, -295], "surface": "books"},
			{"kind": "03_tube", "at": [1010, -75], "surface": "books", "rot": -15},
			{"kind": "03_apple_core", "at": [2150, -390], "surface": "shelf"},
			{"kind": "03_lolly", "at": [2150, -735], "surface": "shelf", "color": "e8705c"},
		],
		"the-last-page": [
			{"kind": "03_gum", "at": [2060, -690], "surface": "shelf"},
			{"kind": "03_tube", "at": [1960, -560], "surface": "shelf", "rot": 25},
			{"kind": "03_apple_core", "at": [2150, -390], "surface": "shelf"},
			{"kind": "03_lolly", "at": [1725, -385], "surface": "shelf", "color": "f4bd4a"},
			{"kind": "03_sweet", "at": [1890, -400], "surface": "shelf", "color": "6fa8dc"},
			{"kind": "03_no_biting", "at": [1910, -735], "surface": "shelf"},
			{"kind": "03_lolly", "at": [3075, -975], "surface": "last", "color": "e8705c", "size": 1.15},
			{"kind": "03_sweet", "at": [2985, -985], "surface": "last", "color": "6fa8dc"},
			{"kind": "03_mouthwash", "at": [2840, -985], "surface": "last"},
		],
	},
	"space": {
		# The floss runs along the fold of its page and up to the reel at its other end. From page two on it lies at the
		# foot of the paper and ties into the foot of every piece it moves, so it reads however that piece stands.
		"ribbons": [
			FLOSS.merged({"control": "ribbon", "points": [[220, 1, 60], [220, 1, 10], [980, 1, 10], [980, 1, 3], [980, 264, 3], [980, 264, -60]]}),
			FLOSS.merged({"control": "castle-ribbon", "points": [[800, 263, -290], [800, 263, -325], [1225, 263, -325], [1225, 263, -170], [1262, 263, -170]]}),
			FLOSS.merged({"control": "castle-ribbon", "points": [[1418, 263, -170], [1635, 263, -170], [1635, 263, -372], [1635, 638, -372], [1750, 638, -372], [1750, 638, -540]]}),
			FLOSS.merged({"control": "castle-ribbon", "points": [[1635, 263, -260], [1682, 263, -260]]}),
			FLOSS.merged({"control": "castle-ribbon", "points": [[1635, 263, -170], [1635, 263, -80], [1682, 263, -80]]}),
			FLOSS.merged({"control": "last-ribbon", "points": [[1760, 638, -730], [1760, 638, -765], [2574, 638, -765], [2574, 910, -765], [2660, 908, -800], [2660, 908, -960]]}),
			FLOSS.merged({"control": "last-ribbon", "points": [[2480, 638, -765], [2480, 638, -718]]}),
			FLOSS.merged({"control": "last-ribbon", "points": [[2185, 638, -765], [2185, 638, -425], [2480, 638, -425], [2480, 638, -462]]}),
			FLOSS.merged({"control": "last-ribbon", "points": [[2290, 638, -425], [2290, 638, -462]]}),
		],
		"sights": {
			"turn-the-page": [{"kind": "paper_croc", "at": [2.4, -0.4, -4.3], "size": 1.5, "stand": 0.12, "after": {"stand": 1.0}}],
			"the-castle-page": [{"kind": "paper_croc", "at": [14.2, 1.2, -5.2], "size": 1.5, "after": {"open": 0.8}}],
			"the-last-page": [{"kind": "paper_croc", "at": [23.4, 4.6, -11.2], "size": 1.3, "open": 0.8, "gap": 4, "after": {"stand": -0.42, "open": 0.0}, "kept": {"stand": 1.0, "open": 0.12}},
				{"kind": "loose_page", "at": [28.5, 9.07, -9.0], "size": 0.8, "part": "croc_page", "anchor": "page"}],
		},
		"opening": {"turn-the-page": "e8705c", "the-castle-page": "9ed9c3", "the-last-page": "f4bd4a"},
		"rocks": [[0.0, -30.0, 0.0, 0.1]], "drift": [],
	},
})
