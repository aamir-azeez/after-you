extends "res://tests/story_run.gd"
## With the story on: talks in a level work as with it off. A suite of its own, for it plays a level through many times.

func _suites() -> Array[String]:
	return ["test_talk_level"]
