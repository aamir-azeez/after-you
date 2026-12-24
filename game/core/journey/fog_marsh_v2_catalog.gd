extends RefCounted
## fog-marsh@2: Fog Marsh@1 with pips that bonk into each other (core/physical/pip_contact.gd).
const Earlier = preload("res://core/journey/fog_marsh_catalog.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")

static func definition() -> Dictionary:
	var level: Dictionary = Earlier.definition()
	level.version = 2
	return PipContact.pin(level)
