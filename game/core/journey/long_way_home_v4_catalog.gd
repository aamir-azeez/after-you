extends RefCounted
## long-way-home@4: the Long Way Home@3 with pips that bonk (PipContact) and crossings that let go
## (OpenTurns.let_go): A Place Beside You keeps none of its crossings or doors
## open for a pip that has walked it.
const LongWayHomeV3 = preload("res://core/journey/long_way_home_v3_catalog.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")

static func definition() -> Dictionary:
	var level: Dictionary = LongWayHomeV3.definition()
	level.version = 4
	return PipContact.pin(OpenTurns.let_go(level))
