extends RefCounted
## The Sleeping Lighthouse, version 3, on the shared journey world: version
## 1's golden hour (content/dressing/sleeping_lighthouse.gd), with every isle
## dressed on every stage (the journey keeps all six isles in view from the
## start) and the camera following the live pip across the isles and in depth.

const V1 = preload("res://content/dressing/sleeping_lighthouse.gd")

## The roomy floors (core/journey/sleeping_lighthouse_v3_catalog.gd room()):
## every prop is laid where version 1 had it, on every isle on every stage, and
## moves with the floors. Versions 1 and 2 keep V1's.
const Catalog = preload("res://core/journey/sleeping_lighthouse_v3_catalog.gd")

static var DATA: Dictionary = {
	"look": V1.DATA.look,
	"ground": V1.DATA.ground,
	"bridges": V1.DATA.bridges,
	"fireflies": V1.DATA.fireflies,
	"picks": {"bank": "moss", "mirror": "stone_pillar"},
	# Chest high: the lamps, mirrors and receivers stand a little over a pip, so the holders stay low.
	"beam_height": 1.2,
	"edging": V1.DATA.edging,
	"edged": V1.DATA.edged,
	"camera": {"follow": {"size": 7.6, "axes": "xz", "lift": 1.0, "inset": [5.0, 1.6], "zoom": [0.75, 1.6], "pan": [1.0, 0.7]}},
	"props": {"*": Catalog.room(V1.DATA.props["*"] + _north() + V1.SOUTH + V1.TOWER)},
}

## V1's north bank ends exactly where the stretched isle's edge lands, so its side face lay in the floor's; end it a little short.
static func _north() -> Array:
	var banks: Array = V1.NORTH.duplicate(true)
	for prop: Dictionary in banks:
		if prop.kind == "bank": prop.rect[2] = 155
	return banks
