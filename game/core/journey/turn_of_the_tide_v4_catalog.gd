extends RefCounted
## turn-of-the-tide@4: Turn of the Tide@3 with pips that bonk into each other (core/physical/pip_contact.gd).
const Earlier = preload("res://core/journey/turn_of_the_tide_v3_catalog.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")

static func definition() -> Dictionary:
	var level: Dictionary = Earlier.definition()
	level.version = 4
	return PipContact.pin(level)
