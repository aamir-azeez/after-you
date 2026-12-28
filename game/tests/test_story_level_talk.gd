extends "res://tests/story_run.gd"
## With the story on: a whole level's talks, from the first to the end card. A suite of its own, for it plays the level through.

func _suites() -> Array[String]:
	return ["test_level_talk"]
