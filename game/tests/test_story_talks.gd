extends "res://tests/story_run.gd"
## Every level opens with its story on and goes through all of its talks (tests/story_talks.gd), and the engine finds nothing wrong.

func _suites() -> Array[String]:
	return ["story_talks"]

func _ran(_suite: String, log: String) -> void:
	_check(not log.contains("ERROR:"), "The engine finds nothing wrong")
