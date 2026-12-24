extends RefCounted
## Space level 3, The Pop-Up Book: three pages, one a stage. Pulling the ribbon turns the page, and every flat piece of
## paper on it stands up, or folds down, with whoever is on it. The ribbon has two ends, one down on the page and one up
## on the books behind, and both turn the same page, so whoever gets up first turns it for the other.
##
## Heights over each stage's page, by the ribbon's page (cm):
##   1 Turn the Page      house 0, 180                                          the books: 262
##   2 The Castle Page    tree 0, 180, 90   tower 150, 0, 285   swan 285, 0, 90  the books: 375
##   3 The Last Page      left 0, 180, 90   right 270, 180, 0   cloud 270, 0, 90  the books: 270
##
## A jump rises 100 cm, 184 off a friend's head. The one at the ribbon is always too far off to be on the paper as it
## rises, so nobody gets up alone. On stage 2 the tower is tallest on the page after it is flat: be on it when it looks
## useless. On stage 3 hands are full of star and can't jump, so it is walked over paper that stands level: the way up
## goes down first. Each stage stands on its own floors only ("floors"): the page before is over.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "The Pop-Up Book"
const SUMMARY := "Pull the ribbon and the paper stands up, with you on it."
const COMPLETION := "You both made it to the last page."
const STAGES := {
	"turn-the-page": {"title": "Turn the Page", "hint_a": "Pull the ribbon and watch the flat paper.", "hint_b": "Stand on the flat paper before the page turns."},
	"the-castle-page": {"title": "The Castle Page", "hint_a": "Everything on the page moves at once. Watch all three.", "hint_b": "The tower is flat before it is tall."},
	"the-last-page": {"title": "The Last Page", "hint_a": "No jumping with the star. Walk where the paper is level.", "hint_b": "Sometimes the way up goes down first."},
}
const PIECES := {
	"ribbon": "ribbon_reel", "ribbon-top": "ribbon_reel", "castle-ribbon": "ribbon_reel", "castle-ribbon-top": "ribbon_reel", "last-ribbon": "ribbon_reel", "last-ribbon-top": "ribbon_reel",
	"house": "pop_house", "tree": "pop_tree", "tower": "pop_tower", "swan": "pop_swan", "left": "pop_tree", "right-hand": "pop_gold", "cloud": "pop_cloud",
}
## Reached off a friend's head too, from the ink bottle or from paper that stands halfway.
const BOOSTS := ["shelf", "last"]
## The heights of the pages (cm).
const TWO := 262
const THREE := 637
const LAST := 907
const BOOKS := ["1", "2", "3"]

## The two ends of a page's ribbon, turning as one.
static func _ribbon(id: String, low: Array, low_floor: String, low_height: int, high: Array, high_floor: String, high_height: int, pages: int) -> Array:
	var values := BOOKS.slice(0, pages)
	return [{"block": "selector", "id": id, "at": low, "surface": low_floor, "owner": "p0", "height": low_height, "values": values, "initial": "1", "joined": id},
		{"block": "selector", "id": id + "-top", "at": high, "surface": high_floor, "owner": "p1", "height": high_height, "values": values, "initial": "1", "joined": id}]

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
		[["walk", [1200, -170]], ["wait", 60], ["walk", [1340, -170]], ["until_height", 442], ["walk", [1400, -200]], ["jump", [1730, -260], "tower-2"], ["until_height", 547], ["walk", [1770, -320]], ["jump", [1770, -430], "shelf"], ["walk", [2008, -520]]],
	]},
	"the-last-page": {"turns": [
		[["walk", [1805, -718]], ["wait", 160], ["tap"], ["wait", 180], ["tap"], ["wait", 180], ["tap"], ["wait", 40]],
		[["walk", [2060, -655]], ["tap"], ["walk", [2280, -530]], ["until_height", 817], ["walk", [2480, -530]], ["wait", 220], ["until_height", 907], ["walk", [2700, -600]],
			["walk", [2920, -692]], ["tap"], ["walk", [2700, -940]], ["tap"], ["wait", 130], ["tap"], ["wait", 130], ["tap"], ["wait", 110], ["walk", [2948, -760]]],
		[["walk", [2280, -590]], ["until_height", 817], ["walk", [2480, -530]], ["wait", 130], ["until_height", 907], ["walk", [2700, -600]], ["walk", [2892, -760]], ["wait", 200]],
	]},
}

static var DATA := Kit.dressing({
	"ground": {"*": "book_page", "shelf": "book_page_teal", "last": "book_page_gold"},
	"props": {"*": []},
	"space": {
		# Each ribbon runs along the fold of its page and up to the reel at its other end.
		"ribbons": [
			{"control": "ribbon", "points": [[220, 1, 60], [220, 1, 10], [980, 1, 10], [980, 1, 3], [980, 264, 3], [980, 264, -60]]},
			{"control": "castle-ribbon", "points": [[800, 263, -290], [800, 263, -325], [1262, 263, -325], [1674, 640, -372], [1750, 638, -372], [1750, 638, -540]]},
			{"control": "last-ribbon", "points": [[1760, 638, -730], [1760, 638, -765], [2200, 638, -765], [2574, 910, -800], [2660, 908, -800], [2660, 908, -960]]},
		],
	},
})
