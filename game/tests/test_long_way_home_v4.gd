extends "res://tests/chapter_suite.gd"
## long-way-home@4's definition, rules, routes, recordings and checkpoints; see chapter_suite.gd.
const Witness = preload("res://tests/long_way_home_v4_witness.gd")
const Navigation = preload("res://core/cooperative/navigation.gd")
const LongWayHomeV4 = preload("res://core/journey/long_way_home_v4_catalog.gd")

## The planter drawn in the front bed is solid: a pip drawn 34 cm round stops at its edge.
func _verify(key: String, level: Dictionary, evidence: Dictionary) -> void:
	super._verify(key, level, evidence)
	var deck := {"height": 0, "surface_id": "home-room"}
	var bed: Array = LongWayHomeV4.FRONT_BED.rect_cm
	var entered := 0
	for x in range(int(bed[0]), mini(int(bed[2]), 1652) + 1, 2):
		for z in range(int(bed[1]) - 11, int(bed[3]) - 11, 2):
			if not Navigation.at(level, {}, {}, deck, x, z, "p0", 12).is_empty(): entered += 1
	_check(entered == 0, "No pip enters the planter")
	_check(not Navigation.at(level, {}, {}, deck, 1525, 224, "p0", 12).is_empty(), "The walk behind the planter stays open")
