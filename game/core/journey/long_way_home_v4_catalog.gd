extends RefCounted
## long-way-home@4: the Long Way Home@3 with crossings that let go
## (OpenTurns.let_go): A Place Beside You keeps none of its crossings or doors
## open for a pip that has walked it, and its front bed is solid.
const LongWayHomeV3 = preload("res://core/journey/long_way_home_v3_catalog.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")

## The front bed, solid to pips: its rect is the bed plus the 22 cm a pip is drawn
## past its collision circle, and the world draws the planter from it.
const FRONT_BED := {"id": "front-bed", "rect_cm": [1372, 250, 1678, 320], "surface_id": "home-room"}

static func definition() -> Dictionary:
	var level: Dictionary = LongWayHomeV3.definition()
	level.version = 4
	level.get_or_add("obstacles", []).append(FRONT_BED.duplicate(true))
	# The partner's walk home passes behind the bed.
	for point: Array in level.stages[1].receiver_route_cm:
		if int(point[1]) == 272: point[1] = 224
	return OpenTurns.let_go(level)
