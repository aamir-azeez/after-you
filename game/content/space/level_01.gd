extends RefCounted
## Space level 1, The High Shelf: one stage about two screens wide.
##
##   porch (60 cm, the cottage)      shelf (175 cm, the rock's plate)   lookout (240 cm, the lantern)
##   yard (0 cm, both start here) --- the floating rock ---^   a 240 cm gap      ^
##
## A jump rises 100 cm, a pip's head is 84 cm up, and the shelf is 175 cm up.
##   1 One pip stands still at the cliff's foot; the other jumps up off its head.
##   2 The plate on the shelf winds the floating rock up by its rope, with whoever
##     stands on it. Hands that carry can't jump, so the parcel rides it.
##   3 The gap is a jump, so the parcel is thrown over it, slowly enough to jump
##     after it and catch your own throw.
## No pip gets off the yard alone: nothing there within a jump of the shelf is
## over 74 cm tall, and the tall things (the cottage, the lamp, the trees) stand too far off.
const Kit = preload("res://content/space/kit.gd")
const TITLE := "The High Shelf"
const SUMMARY := "A garden on floating rocks, where one hop goes a long way."
const COMPLETION := "You both made it to the lookout."
const STAGES := {"the-high-shelf": {"title": "The High Shelf", "hint_a": "Press Jump to float up. You can stand on nearly everything.", "hint_b": "Press Jump to float up. You can stand on your friend too."}}
const PIECES := {"rock": "rock", "post": "pedestal"}
const BOOSTS := {
	"shelf": "Standing on your friend is the way up this level teaches.",
	"lookout": "Skill: Straight over the shelf. The parcel still has to ride up and be thrown over.",
}
const PORCH := 60
const SHELF := 175
const LOOKOUT := 240

static func source() -> Dictionary:
	return {
		"starts": {"p0": {"position_cm": [-900, 300], "height_cm": 0, "surface_id": "yard"}, "p1": {"position_cm": [-790, 380], "height_cm": 0, "surface_id": "yard"}},
		"items": [{"id": "parcel", "at": "post"}],
		"item_spots": [{"id": "post", "surface_id": "yard", "position_cm": [-430, 150], "height_cm": 0}, {"id": "landing", "surface_id": "lookout", "position_cm": [580, 40], "height_cm": LOOKOUT}],
		"islands": [{"id": "yard", "rect_cm": [-1100, 60, 100, 480], "height_cm": 0}, {"id": "porch", "rect_cm": [-1100, -200, -640, 60], "height_cm": PORCH},
			{"id": "shelf", "rect_cm": [-140, -260, 260, 60], "height_cm": SHELF}, {"id": "lookout", "rect_cm": [500, -260, 1120, 160], "height_cm": LOOKOUT}],
		"bridges": [{"id": "rock-low", "rect_cm": [100, 60, 260, 220], "from_surface": "yard", "to_surface": "shelf", "height_cm": 0},
			{"id": "rock-high", "rect_cm": [100, 60, 260, 220], "from_surface": "yard", "to_surface": "shelf", "height_cm": SHELF}],
		"stages": [{"id": "the-high-shelf", "item_starts": {"parcel": "post"},
			"throws": [{"id": "parcel-throw", "mark": {"position_cm": [215, 0], "surface_id": "shelf", "height_cm": SHELF, "radius_cm": 34}, "to": "landing", "flight_ticks": 80, "catch_cm": 90}],
			"blocks": [
				{"block": "pad", "id": "plate", "at": [0, -50], "surface": "shelf", "owner": "p0", "height": SHELF, "style": "crank"},
				{"block": "platform", "id": "rock", "stops": {"rock-low": {"not": {"pad_id": "plate"}}, "rock-high": {"pad_id": "plate"}}},
				{"block": "ring_bell", "id": "lookout-goal", "at": [790, -110], "surface": "lookout", "owner": "p1", "height": LOOKOUT, "radius": 60, "plate": true, "when": {"item_id": "parcel", "carried": true}}]}]}

## Turn 1 the first pip fetches the parcel and stands at the cliff's foot. Turn 2 the second jumps up off its head,
## gives it time to get on the rock and winds it up. Turn 3 the first rides up, throws the parcel, jumps after it and
## catches it, and the second is over there with it.
const ROUTE := {"the-high-shelf": {"turns": [
	[["walk", [-600, 290]], ["jump", [-540, 380], "crate"], ["jump", [-640, 440], "tree"], ["jump", [-470, 230], "yard"], ["walk", [-440, 175]], ["tap"], ["walk", [-60, 100]], ["wait", 200]],
	[["wait", 40], ["walk", [-750, 250]], ["jump", [-720, 20], "porch"], ["walk", [-700, 130]], ["walk", [-160, 230]], ["before_end", 170], ["jump", [-60, 100], "on:p0"], ["wait", 4], ["jump", [-60, 5], "shelf"], ["wait", 120], ["walk", [0, -50]], ["wait", 230],
		["walk", [210, -60]], ["wait", 4], ["jump", [600, -100], "lookout"], ["walk", [820, -110]], ["wait", 10]],
	[["walk", [40, 140]], ["walk", [180, 140]], ["until_height", 175], ["walk", [215, 10]], ["tap"], ["jump", [570, 40], "lookout"], ["wait", 120], ["walk", [744, 3]], ["tap"], ["walk", [760, -110]]],
]}}

static var DATA := Kit.dressing({
	"space": {
		"builds": [{"kind": "rocket", "at": [1010, -130], "surface": "lookout"}, {"kind": "glasshouse", "at": [-700, -110], "surface": "porch"}],
	},
	"props": {"*": [
			# The playground: the cottage on its porch, the climb to its roof, the trees and the lamp.
			{"kind": "cottage", "at": [-860, -110], "surface": "porch", "width": 160, "depth": 110, "size": 0.85},
			{"kind": "barrel", "at": [-1040, 10], "surface": "porch", "size": 1.5},
			{"kind": "lamp_post", "at": [-1050, 130], "surface": "yard"},
			{"kind": "tree", "at": [-1040, 420], "surface": "yard", "size": 0.95},
			{"kind": "tree", "at": [-640, 440], "surface": "yard", "size": 0.9, "variant": 1},
			{"kind": "crate", "at": [-540, 380], "surface": "yard", "size": 1.4, "rot": 12},
			{"kind": "bush", "at": [-1070, 235], "surface": "yard", "size": 1.0},
			{"kind": "rock", "at": [-745, 462], "surface": "yard", "size": 0.8, "moss": true},
			# Near the cliff everything is low.
			{"kind": "bench", "at": [-330, 95], "surface": "yard"},
			{"kind": "rock", "at": [-250, 420], "surface": "yard", "size": 1.4, "moss": true},
			{"kind": "bush", "at": [-385, 446], "surface": "yard", "size": 0.9},
			{"kind": "pot", "at": [-215, 88], "surface": "yard", "size": 1.3},
			{"kind": "pot", "at": [62, 445], "surface": "yard", "size": 1.4},
			{"kind": "crate", "at": [30, -215], "surface": "shelf", "size": 1.2, "rot": 20},
			{"kind": "bush", "at": [-105, -225], "surface": "shelf", "size": 0.9},
			{"kind": "rock", "at": [226, -222], "surface": "shelf", "size": 1.1, "moss": true},
			{"kind": "lamp_post", "at": [540, -225], "surface": "lookout"},
			{"kind": "barrel", "at": [870, -225], "surface": "lookout", "size": 1.3},
			{"kind": "crate", "at": [600, -215], "surface": "lookout", "size": 1.3, "rot": -14},
			{"kind": "bush", "at": [1084, 60], "surface": "lookout", "size": 1.0},
			{"kind": "rock", "at": [700, 122], "surface": "lookout", "size": 1.0, "moss": true},
			# On the ground, walked over.
			{"kind": "path", "at": [-860, 30], "surface": "porch", "width": 70, "depth": 56},
			{"kind": "path", "at": [-700, 200], "surface": "yard", "width": 240, "depth": 80},
			{"kind": "path", "at": [-400, 215], "surface": "yard", "width": 240, "depth": 80},
			{"kind": "path", "at": [-60, 170], "surface": "yard", "width": 230, "depth": 84},
			{"kind": "path", "at": [130, -110], "surface": "shelf", "width": 180, "depth": 80},
			{"kind": "path", "at": [680, -40], "surface": "lookout", "width": 170, "depth": 90},
			{"kind": "path", "at": [920, -40], "surface": "lookout", "width": 150, "depth": 70},
			{"kind": "flowers", "at": [-960, 90], "surface": "yard", "size": 0.9},
			{"kind": "flowers", "at": [-480, 450], "surface": "yard", "size": 1.0},
			{"kind": "flowers", "at": [-30, 440], "surface": "yard", "size": 1.0},
			{"kind": "flowers", "at": [-150, 85], "surface": "yard", "size": 0.8},
			{"kind": "flowers", "at": [-1015, 335], "surface": "yard", "size": 0.8},
			{"kind": "flowers", "at": [-880, 455], "surface": "yard", "size": 0.9},
			{"kind": "flowers", "at": [-590, 82], "surface": "yard", "size": 0.9},
			{"kind": "flowers", "at": [-420, 85], "surface": "yard", "size": 0.7},
			{"kind": "flowers", "at": [-310, 455], "surface": "yard", "size": 0.8},
			{"kind": "flowers", "at": [-120, 455], "surface": "yard", "size": 0.8},
			{"kind": "flowers", "at": [78, 330], "surface": "yard", "size": 0.8},
			{"kind": "flowers", "at": [-1070, -60], "surface": "porch", "size": 0.8},
			{"kind": "flowers", "at": [-760, -180], "surface": "porch", "size": 0.8},
			{"kind": "flowers", "at": [-655, -30], "surface": "porch", "size": 0.7},
			{"kind": "flowers", "at": [-115, 20], "surface": "shelf", "size": 0.8},
			{"kind": "flowers", "at": [-40, -238], "surface": "shelf", "size": 0.9},
			{"kind": "flowers", "at": [120, -232], "surface": "shelf", "size": 0.8},
			{"kind": "flowers", "at": [236, -130], "surface": "shelf", "size": 0.8},
			{"kind": "flowers", "at": [1080, 120], "surface": "lookout", "size": 0.9},
			{"kind": "flowers", "at": [520, 130], "surface": "lookout", "size": 0.8},
			{"kind": "flowers", "at": [690, -235], "surface": "lookout", "size": 0.9},
			{"kind": "flowers", "at": [960, 125], "surface": "lookout", "size": 0.8},
			{"kind": "flowers", "at": [1096, -38], "surface": "lookout", "size": 0.9},
			{"kind": "flowers", "at": [820, 130], "surface": "lookout", "size": 0.7},
			{"kind": "tuft", "at": [-830, 440], "surface": "yard"},
			{"kind": "tuft", "at": [-400, 330], "surface": "yard"},
			{"kind": "tuft", "at": [-160, 330], "surface": "yard"},
			{"kind": "tuft", "at": [-560, 110], "surface": "yard"},
			{"kind": "tuft", "at": [-700, 340], "surface": "yard"},
			{"kind": "tuft", "at": [70, 300], "surface": "yard"},
			{"kind": "tuft", "at": [-940, 200], "surface": "yard"},
			{"kind": "tuft", "at": [-290, 300], "surface": "yard"},
			{"kind": "tuft", "at": [130, -200], "surface": "shelf"},
			{"kind": "tuft", "at": [-90, -110], "surface": "shelf"},
			{"kind": "tuft", "at": [880, 110], "surface": "lookout"},
			{"kind": "tuft", "at": [560, 120], "surface": "lookout"},
			{"kind": "tuft", "at": [850, 20], "surface": "lookout"},
			{"kind": "tuft", "at": [620, -120], "surface": "lookout"},
	]},
})
