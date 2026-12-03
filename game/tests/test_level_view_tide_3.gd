extends "res://tests/test_level_view.gd"
## The level view of Turn of the Tide (the Tide's world); see test_level_view.gd.
const TIDE_WORLD := "res://presentation/tide_world.gd"

func _runs(key: String) -> bool:
	return Registry.world_script(key).resource_path == TIDE_WORLD

func _answers(prefix: String) -> bool:
	return prefix.begins_with("turn-of-the-tide ")

func _runs_shared() -> bool:
	return false

func _least() -> Dictionary:
	return {"spots": 20, "bubbles": 55, "cut": 1, "boats": 5, "stones": 0, "cover": 3000, "wall_spots": 1000, "walls": 10, "feet": 3, "holes": 1, "sized": 3000, "water_edges": 17000}
