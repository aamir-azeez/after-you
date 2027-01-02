extends "res://tests/story_run.gd"
## With the story on: nobody in a film goes through anything. It plays every film through, so test_story_film_clipping_2.gd has
## other levels (test_film_clipping.gd part()) and each fits the CI time limit.
const FilmClipping = preload("res://tests/test_film_clipping.gd")

func _part() -> String:
	return FilmClipping.part(1)

func _suites() -> Array[String]:
	OS.set_environment("AY_FILM_PART", _part())
	return ["test_film_clipping"]
