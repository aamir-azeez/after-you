extends RefCounted
## conservatory@3: the Conservatory@2 with pips that bonk (PipContact) and crossings that let go
## (OpenTurns.let_go): the high stair, the garden door and the lower crossing
## each stay open only while the light or a plate holds them.
##
## A Light Above: the forks stand on the balcony, and its hatch is a one way
## drop, so a pip let down before the light was up left both pips on the court
## with no way to turn it. The hatch now waits for the high light as well as
## its bolt: the bolt can be pulled first, and the hatch opens once the light
## is up. Whoever is down can always be let through the garden door.
const ConservatoryV2 = preload("res://core/journey/conservatory_v2_catalog.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const PipContact = preload("res://core/physical/pip_contact.gd")
const HATCH_GATE := {"route_id": "balcony-hatch", "when": {"signal_id": "high-light"}}

static func definition() -> Dictionary:
	var level: Dictionary = ConservatoryV2.definition()
	level.version = 3
	level.stages[0].gates.append(HATCH_GATE.duplicate(true))
	return PipContact.pin(OpenTurns.let_go(level))
