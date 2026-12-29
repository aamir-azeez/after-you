extends "res://tests/story_run.gd"
## With the story on, a level of its own opens the game: the first opening, and it at the head of every list and on Home.

func _suites() -> Array[String]:
	return ["test_first_opening", "test_first_wardrobe", "test_home_keepsake_states", "test_solo_picker", "test_world_picker", "test_stamp_book"]
