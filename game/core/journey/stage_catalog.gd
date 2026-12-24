extends RefCounted
## Pinned authored chapters for the separate simulation7 ruleset.
const Canonical = preload("res://core/v2/canonical.gd")
const Solid = preload("res://core/solid_footprint.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
const Seven = preload("res://core/journey/seven_mechanisms.gd")
const LongWayHomeV3Catalog = preload("res://core/journey/long_way_home_v3_catalog.gd")
const LongWayHomeV4Catalog = preload("res://core/journey/long_way_home_v4_catalog.gd")
const TurnOfTheTideV3Catalog = preload("res://core/journey/turn_of_the_tide_v3_catalog.gd")
const ConservatoryV2Catalog = preload("res://core/journey/conservatory_v2_catalog.gd")
const ConservatoryV3Catalog = preload("res://core/journey/conservatory_v3_catalog.gd")
const FirstStepsV2Catalog = preload("res://core/journey/first_steps_v2_catalog.gd")
const RelayIslesV3Catalog = preload("res://core/journey/relay_isles_v3_catalog.gd")
const TheFallsCatalog = preload("res://core/journey/the_falls_catalog.gd")
const FogMarshCatalog = preload("res://core/journey/fog_marsh_catalog.gd")
const TheWishingWellV2Catalog = preload("res://core/journey/the_wishing_well_v2_catalog.gd")
const SleepingLighthouseV3Catalog = preload("res://core/journey/sleeping_lighthouse_v3_catalog.gd")
const FirstStepsV3Catalog = preload("res://core/journey/first_steps_v3_catalog.gd")
const RelayIslesV4Catalog = preload("res://core/journey/relay_isles_v4_catalog.gd")
const TheWishingWellV3Catalog = preload("res://core/journey/the_wishing_well_v3_catalog.gd")
const SleepingLighthouseV4Catalog = preload("res://core/journey/sleeping_lighthouse_v4_catalog.gd")
const TurnOfTheTideV4Catalog = preload("res://core/journey/turn_of_the_tide_v4_catalog.gd")
const TheFallsV2Catalog = preload("res://core/journey/the_falls_v2_catalog.gd")
const FogMarshV2Catalog = preload("res://core/journey/fog_marsh_v2_catalog.gd")
const KEYS := ["long-way-home@3","long-way-home@4","turn-of-the-tide@3","turn-of-the-tide@4","conservatory@2","conservatory@3","first-steps@2","first-steps@3","the-falls@1","the-falls@2","fog-marsh@1","fog-marsh@2","relay-isles@3","relay-isles@4","the-wishing-well@2","the-wishing-well@3","sleeping-lighthouse@3","sleeping-lighthouse@4"]

## Every chapter's definition as it plays: its catalog's, with the hand
## controls made solid (core/solid_footprint.gd with_hands, the one rule).
static func definition(key: String = "long-way-home@4") -> Dictionary:
	return Solid.with_hands(_authored(key))

static func _authored(key: String) -> Dictionary:
	match key:
		"long-way-home@3": return LongWayHomeV3Catalog.definition()
		"long-way-home@4": return LongWayHomeV4Catalog.definition()
		"turn-of-the-tide@3": return TurnOfTheTideV3Catalog.definition()
		"turn-of-the-tide@4": return TurnOfTheTideV4Catalog.definition()
		"conservatory@2": return ConservatoryV2Catalog.definition()
		"conservatory@3": return ConservatoryV3Catalog.definition()
		"first-steps@2": return FirstStepsV2Catalog.definition()
		"first-steps@3": return FirstStepsV3Catalog.definition()
		"relay-isles@3": return RelayIslesV3Catalog.definition()
		"relay-isles@4": return RelayIslesV4Catalog.definition()
		"the-falls@1": return TheFallsCatalog.definition()
		"the-falls@2": return TheFallsV2Catalog.definition()
		"fog-marsh@1": return FogMarshCatalog.definition()
		"fog-marsh@2": return FogMarshV2Catalog.definition()
		"the-wishing-well@2": return TheWishingWellV2Catalog.definition()
		"the-wishing-well@3": return TheWishingWellV3Catalog.definition()
		"sleeping-lighthouse@3": return SleepingLighthouseV3Catalog.definition()
		"sleeping-lighthouse@4": return SleepingLighthouseV4Catalog.definition()
	return {}

## A definition is checked against its own id@version.
static func known(value: Dictionary) -> bool:
	var version: Variant = value.get("version")
	if not (version is int or version is float) or float(version) != floor(float(version)): return false
	var expected:=definition("%s@%d" % [str(value.get("id","")), int(version)])
	return not expected.is_empty() and Canonical.same(value,expected)

static func stage_definition(level: Dictionary, stage_id: String) -> Dictionary:
	for stage: Dictionary in level.get("stages",[]):
		if stage.id!=stage_id: continue
		var result:=level.duplicate(true)
		result.erase("stages")
		result.merge(stage,true)
		result.id=level.id
		result["stage_id"]=stage.id
		result["stage_version"]=stage.version
		return result
	return {}

static func initial_checkpoint(level: Dictionary) -> Dictionary:
	var players: Dictionary={}
	for slot: String in ["p0","p1"]:
		var start: Dictionary=level.starts[slot]
		players[slot]={"x":start.position_cm[0],"z":start.position_cm[1],"height":int(start.height_cm),"surface_id":str(start.surface_id)}
	var controls: Dictionary={}
	for stage: Dictionary in level.stages:
		for control: Dictionary in stage.get("controls",[]): controls[control.id]=str(control.initial)
	var checkpoint: Dictionary={"schema_version":7,"level_id":level.id,"level_version":level.version,"definition_hash":Canonical.digest(level),"stage_index":0,
		"completed_stage_id":"","next_stage_id":level.stages[0].id,"players":players,"mechanisms":{"latched_bridges":[],"props":{},"levers":{},"controls":controls},
		"previous_checkpoint_hash":"","a_recording_hash":"","b_recording_hash":"","proof":{}}
	# Rules 20's carried items ride in the mechanisms, only where a level declares them.
	if CarriedItems.declared(level): checkpoint.mechanisms["items"]=CarriedItems.initial(level)
	checkpoint["checkpoint_hash"]=checkpoint_hash(checkpoint)
	return checkpoint

## Stepping stones the water can leave standing too tall to step on, by
## chapter (every version alike): route id -> a controls-only predicate that
## holds while its water stands below it. A shut stone is then left high
## instead of under the water; the tide rules (simulation.gd) keep a pip on it
## up there and a pip that walks off it falls, and the water world draws it
## standing tall (presentation/water_world.gd). Beside the definition, not in
## it: no published hash, record or checkpoint moves, since a pip on a shut
## stone used to drown, so no kept turn ever had one there.
static func tall_stones(level: Dictionary) -> Dictionary:
	return TurnOfTheTideV3Catalog.TALL_STONES if str(level.get("id", "")) == "turn-of-the-tide" else {}

## Whether shut stone `id` stands too tall for its water under `controls`.
static func left_high(level: Dictionary, id: String, controls: Dictionary) -> bool:
	var when: Variant = tall_stones(level).get(id)
	return when is Dictionary and Seven.predicate(when, {}, {}, {"controls": controls, "levers": {}})

static func checkpoint_hash(checkpoint: Dictionary) -> String:
	var body:=checkpoint.duplicate(true)
	body.erase("proof")
	body.erase("checkpoint_hash")
	return Canonical.digest(body)
