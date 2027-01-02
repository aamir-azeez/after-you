extends RefCounted
## What the story puts into the level, over its dressing. Fields: content/story/layer.gd.

## The first stage's deck, at each of its stops.
const FIRST_DECK := ["cart-one-up-0", "cart-one-down-1", "cart-one-up-2"]

## The end deck.
const HEAD := ["CartDeck"]

const DATA := {
	"opening": "next_film_1",
	"ending": "next_film_2",
	"props": {
		"*": [{"kind": "40_skip", "at": [-160, -250], "rot": 84, "instead": true, "stands_for": "cover"}],
	},
	"places": {
		"next_1": {"on": "rode:cart-one", "surface": FIRST_DECK},
		"next_2": {"on": "selector:two-low-2-on", "while": "control:sluice-2:IN"},
		"next_3": {"on": "item_thrown:parcel", "stage": "next-four"},
		"next_4": {"on": "scene:noise", "talk": "scene:noise", "of": "DeckFront", "beside": [0.5, 0.5], "grow": 1.9},
	},
	"pictures": {
		"open": [{"mark": "m1"}, {"mark": "m7"}],
		"stage_done:next-one": [{"kind": "sound", "look": "cart_squeak", "at": "w1"}],
		"done": [{"mark": "m3"}, {"mark": "m4"}, {"mark": "m5"}, {"mark": "m12"}, {"mark": "m8"}, {"at": "w5"}, {"mark": "m9"}, {"mark": "m10"}, {"at": "w6"}, {"mark": "m11"}],
	},
	"calls": {
		"open": {"whistle": "blown", "from": "w4", "looks": [{"look": "window_12", "from": "w4"}], "to": "w3", "shows": ["Cart", "CartDeck"]},
		"stage_done:next-one": {"whistle": "hangs", "looks": [{"look": "window_13"}], "shows": ["Cart", "CartDeck"]},
		"stage_done:next-two": {"whistle": "hangs", "looks": [{"look": "window_14"}], "shows": HEAD},
		"stage_done:next-three": {"whistle": "hangs", "looks": [{"look": "window_15"}], "shows": HEAD},
		"stage_done:next-four": {"whistle": "hangs", "looks": [{"look": "window_16"}], "shows": HEAD},
		"before_ending": {"whistle": "off", "from": "w2"},
		"done": {"looks": [{"look": "window_17", "from": 1}, {"look": "window_18", "from": 4}, {"look": "window_19", "from": "m5"}], "to": 6, "shows": HEAD},
	},
}
