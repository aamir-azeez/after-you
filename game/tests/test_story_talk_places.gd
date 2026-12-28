extends "res://tests/story_run.gd"
## Where the pips stand in the talks a stage ends with (tests/talk_places.gd), in every other level with its story on:
## test_story_talk_places_more.gd has the rest.

func _suites() -> Array[String]:
	OS.set_environment("AY_TALK_PLACES_PART", _part())
	return ["talk_places"]

func _part() -> String:
	return "0"
