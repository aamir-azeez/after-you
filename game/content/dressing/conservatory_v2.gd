extends RefCounted
## The Conservatory, version 2: version 1's look, with the fork balcony over
## the court's west side laid as a plank deck. Its posts, rails and the fern
## trough meeting the back wall are the world's (conservatory_world.gd
## _build_balcony), since they stand over the court's walkable floor. The west
## basket hangs further west, clear of the balcony's corner.

const V1 = preload("res://content/dressing/conservatory.gd")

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

const DATA := {
	"look": V1.DATA.look,
	"ground": {"*": "tile", "garden": "grass", "fork-balcony": "deck"},
	"stairs": V1.DATA.stairs,
	"bridges": V1.DATA.bridges,
	"stair_rail": V1.DATA.stair_rail,
	"goal": V1.DATA.goal,
	# The balcony's solid posts (the definition's obstacles) drawn as timber.
	"obstacles": "post",
	"props": {"*": V1.COURT_BACK + [{"kind": "basket", "at": [-600, -436], "surface": "court", "y": 150, "wall": true}] + V1.COURT_AND_GALLERY + GARDEN},
}
