extends RefCounted
## The Conservatory, version 2: version 1's look, with the fork balcony over
## the court's west side laid as a plank deck. Its posts, rails and the fern
## trough meeting the back wall are the world's (conservatory_world.gd
## _build_balcony), since they stand over the court's walkable floor. The west
## basket hangs further west, clear of the balcony's corner.


## The garden stands 128 cm further east (core/journey/conservatory_v2_catalog.gd
## SPREAD_CM), so the props on it stand 128 cm further east too.
const GARDEN := [
	{"kind": "bank", "rect": [800, -270, 1008, -128], "surface": "garden", "height": 12},
	{"kind": "bank", "rect": [992, -128, 1078, 330], "surface": "garden", "height": 12},
	{"kind": "bank", "rect": [808, 320, 992, 350], "surface": "garden", "height": 6},
	{"kind": "tree", "at": [898, -210], "surface": "garden", "y": 12, "size": 0.8, "variant": 1},
	{"kind": "lantern", "at": [973, -200], "surface": "garden", "y": 12},
	{"kind": "hedge", "from": [1040, -100], "to": [1040, 300], "surface": "garden", "y": 12},
	{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [838, 336], "to": [968, 336], "count": 3, "surface": "garden", "y": 6, "vary": true},
]

const COURT_BACK := [
	{"kind": "bank", "rect": [-650, -540, -150, -448], "surface": "court", "height": 14, "side": "b97b5a", "top": "6b5240"},
	{"kind": "fern", "at": [-580, -494], "surface": "court", "y": 14},
	{"kind": "fern", "at": [-460, -496], "surface": "court", "y": 14, "size": 0.9},
	{"kind": "fern", "at": [-340, -494], "surface": "court", "y": 14},
	{"kind": "fern", "at": [-220, -496], "surface": "court", "y": 14, "size": 0.85},
]
## Hung over the court's west side (version 2 hangs it further west, clear of its balcony).
const WEST_BASKET := {"kind": "basket", "at": [-520, -436], "surface": "court", "y": 150, "wall": true}
## The rest of the court, the gallery and the garden.
const COURT_AND_GALLERY := [
	{"kind": "basket", "at": [-300, -436], "surface": "court", "y": 150, "wall": true},
	{"kind": "bank", "rect": [-730, -448, -640, 330], "surface": "court", "height": 14, "side": "b97b5a", "top": "6b5240"},
	{"kind": "row", "of": {"kind": "pot", "size": 1.1}, "from": [-686, -380], "to": [-686, 260], "count": 5, "surface": "court", "y": 14, "vary": true},
	{"kind": "bank", "rect": [-640, 320, -480, 350], "surface": "court", "height": 6, "side": "b97b5a", "top": "6b5240"},
	{"kind": "bank", "rect": [-350, 320, -160, 350], "surface": "court", "height": 6, "side": "b97b5a", "top": "6b5240"},
	{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [-610, 336], "to": [-510, 336], "count": 2, "surface": "court", "y": 6},
	{"kind": "row", "of": {"kind": "flowers", "size": 0.45}, "from": [-320, 336], "to": [-190, 336], "count": 2, "surface": "court", "y": 6},
	# Gallery: a trough of ferns behind its glass and baskets from the ribs.
	{"kind": "bank", "rect": [32, -540, 672, -448], "surface": "gallery", "height": 14, "side": "b97b5a", "top": "6b5240"},
	{"kind": "fern", "at": [100, -494], "surface": "gallery", "y": 14, "size": 0.9},
	{"kind": "fern", "at": [260, -496], "surface": "gallery", "y": 14},
	{"kind": "fern", "at": [470, -494], "surface": "gallery", "y": 14, "size": 0.85},
	{"kind": "fern", "at": [610, -496], "surface": "gallery", "y": 14},
	{"kind": "basket", "at": [130, -436], "surface": "gallery", "y": 150, "wall": true},
	{"kind": "basket", "at": [560, -436], "surface": "gallery", "y": 150, "wall": true},
]
const REST := COURT_AND_GALLERY + GARDEN

const BASE := {
	"look": "meadow",
	"ground": {"*": "tile", "garden": "grass"},
	"stairs": "timber",
	"bridges": "timber",
	# The recovery stair's handrail on its open side, away from the gallery.
	"stair_rail": "open",
	# A low garden crest, never a tall bell where the completion garden grows.
	"goal": "crest",
	"props": {"*": COURT_BACK + [WEST_BASKET] + REST},
}

const DATA := {
	"look": BASE.look,
	"ground": {"*": "tile", "garden": "grass", "fork-balcony": "deck"},
	"stairs": BASE.stairs,
	"bridges": BASE.bridges,
	"stair_rail": BASE.stair_rail,
	"goal": BASE.goal,
	# The balcony's solid posts (the definition's obstacles) drawn as timber.
	"obstacles": "post",
	"props": {"*": COURT_BACK + [{"kind": "basket", "at": [-600, -436], "surface": "court", "y": 150, "wall": true}] + COURT_AND_GALLERY + GARDEN},
}
