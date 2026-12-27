extends "res://tests/story_run.gd"
## With the story on: every level's story fits it, its dressing and films hold together, and every stage plays by the same rules
## as with it off.

func _suites() -> Array[String]:
	return ["test_story_layer", "test_dressing_mixes", "test_film_props", "test_chapter_unlocks"]

func _ran(suite: String, log: String) -> void:
	if suite != "test_story_layer": return
	var on := Array(log.replace("\r", "").split("\n")).filter(func(line: String) -> bool: return line.begins_with("RULES|"))
	_check(not on.is_empty() and on == Array(rules()), "Every stage has the same rules with the story on and off")
