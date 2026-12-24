extends RefCounted
## a-house-for-two@3: A House for Two@2 with pips that bonk into each other (core/physical/pip_contact.gd).
const Earlier = preload("res://core/cooperative/a_house_for_two_v2_catalog.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")

static func definition() -> Dictionary:
	var level: Dictionary = Earlier.definition()
	level.version = 3
	return PipContact.pin(level)
