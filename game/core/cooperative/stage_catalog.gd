extends RefCounted
## Bounded physical chapters; all positions and walking heights use integer cm.
const Canonical = preload("res://core/v2/canonical.gd")
const Solid = preload("res://core/solid_footprint.gd")
const HighAndLowV2Catalog = preload("res://core/cooperative/high_and_low_v2_catalog.gd")
const HighAndLowV3Catalog = preload("res://core/cooperative/high_and_low_v3_catalog.gd")
const RollingHomeV2Catalog = preload("res://core/cooperative/rolling_home_v2_catalog.gd")
const HouseV2Catalog = preload("res://core/cooperative/a_house_for_two_v2_catalog.gd")
const RollingHomeV3Catalog = preload("res://core/cooperative/rolling_home_v3_catalog.gd")
const AHouseForTwoV3Catalog = preload("res://core/cooperative/a_house_for_two_v3_catalog.gd")
const KEYS := ["high-and-low@2", "high-and-low@3", "rolling-home@2", "rolling-home@3", "a-house-for-two@2", "a-house-for-two@3"]

## Every chapter's definition as it plays: its catalog's, with the hand
## controls made solid (core/solid_footprint.gd with_hands, the one rule).
static func definition(key: String = "high-and-low@3") -> Dictionary:
	return Solid.with_hands(_authored(key))

static func _authored(key: String) -> Dictionary:
	match key:
		"high-and-low@2": return HighAndLowV2Catalog.definition()
		"high-and-low@3": return HighAndLowV3Catalog.definition()
		"rolling-home@2": return RollingHomeV2Catalog.definition()
		"rolling-home@3": return RollingHomeV3Catalog.definition()
		"a-house-for-two@2": return HouseV2Catalog.definition()
		"a-house-for-two@3": return AHouseForTwoV3Catalog.definition()
	return {}

## A definition is checked against its own id@version.
static func known(value: Dictionary) -> bool:
	var version: Variant = value.get("version")
	if not (version is int or version is float) or float(version) != floor(float(version)): return false
	var expected := definition("%s@%d" % [str(value.get("id", "")), int(version)])
	return not expected.is_empty() and Canonical.same(value, expected)

static func stage_definition(level: Dictionary, stage_id: String) -> Dictionary:
	for stage: Dictionary in level.get("stages", []):
		if stage.id != stage_id: continue
		var result := level.duplicate(true)
		result.erase("stages")
		result.merge(stage, true)
		result.id=level.id
		result["stage_id"]=stage.id
		result["stage_version"]=stage.version
		return result
	return {}

## A level with the shared ball: the crossings a finished stage leaves open for the
## next one, {crossing id: the floors the ball must lie on for it}, since that stage
## has no control of its own for them and its ball could never come over. Beside the
## definition, like the journey's tall_stones, so no definition hash moves.
static func carried_crossings(level: Dictionary, stage_id: String) -> Dictionary:
	match str(level.get("id", "")):
		"rolling-home": return RollingHomeV2Catalog.CARRIED.get(stage_id, {})
		"a-house-for-two": return HouseV2Catalog.CARRIED.get(stage_id, {})
	return {}

static func initial_checkpoint(level: Dictionary) -> Dictionary:
	var players: Dictionary={}
	for slot: String in ["p0", "p1"]:
		var coords: Array=level.starts[slot]
		players[slot]={"x":coords[0],"z":coords[1],"height":0,"surface_id":str(level.islands[0].id)}
	var props: Dictionary={}
	for prop: Dictionary in level.get("props", []):
		props[prop.id]={"status":"free","holder_slot":"","socket_id":"","x":prop.position_cm[0],"z":prop.position_cm[1],"height":0,"surface_id":prop.surface_id}
	var checkpoint := {"schema_version":6,"level_id":level.id,"level_version":level.version,"definition_hash":Canonical.digest(level),
		"stage_index":0,"completed_stage_id":"","next_stage_id":level.stages[0].id,"players":players,
		"mechanisms":{"latched_bridges":[],"props":props,"levers":{}},"previous_checkpoint_hash":"","a_recording_hash":"","b_recording_hash":"","proof":{}}
	checkpoint["checkpoint_hash"]=checkpoint_hash(checkpoint)
	return checkpoint

static func checkpoint_hash(checkpoint: Dictionary) -> String:
	var body := checkpoint.duplicate(true)
	body.erase("proof")
	body.erase("checkpoint_hash")
	return Canonical.digest(body)
