extends "res://tests/story_run.gd"
## With the story on: every film finds what it moves, and no ending is too long. A suite of its own, for it builds most levels again.

func _suites() -> Array[String]:
	return ["test_film_props", "test_ending_reach", "test_ending_talk_views", "test_film_frames"]
