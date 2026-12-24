extends RefCounted
## high-and-low@3: High and Low@2 with pips that bonk (PipContact) and crossings that let go (OpenTurns.let_go):
## the blue stair, the causeway and the red passage each stay open only while a
## control holds them, whoever has walked them.
const HighAndLowV2 = preload("res://core/cooperative/high_and_low_v2_catalog.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")

static func definition() -> Dictionary:
	var level: Dictionary = HighAndLowV2.definition()
	level.version = 3
	return PipContact.pin(OpenTurns.let_go(level))
