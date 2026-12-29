extends RefCounted
## the-wishing-well@3: the-wishing-well@2 with one way less out of the well.
## Go On Ahead: the rope bridge out of the well comes down with the rope-walk,
## while somebody holds the ladder step by the lookout bell, so whoever hops in
## waits for the other to let them out. Both may hop in; then nobody is left to
## hold the step and the turn is played again (tests/test_the_wishing_well_v3.gd).
## Back for You already keeps the bridge away until the handle is fitted.
const V2 = preload("res://core/journey/the_wishing_well_v2_catalog.gd")
const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")

static func definition() -> Dictionary:
	return PiecesRules.pin(StageBlocks.expand(source()), V2.CAPS)

static func source() -> Dictionary:
	var level: Dictionary = V2.source()
	level.version = 3
	for block: Dictionary in level.stages[0].blocks:
		if block.block == "open_route": block.routes.erase("well-ladder")
		elif block.has("pad") and block.pad.id == "ladder-step": block.routes.append("well-ladder")
	return level
