extends "res://tests/story_run.gd"
## With the story on: nobody in a film goes through anything. A suite of its own, for it plays every film through.

func _suites() -> Array[String]:
	return ["test_film_clipping"]
