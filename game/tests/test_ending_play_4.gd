extends "res://tests/ending_play_cases.gd"
## One quarter of the ending-play checks (the cases and the room are in ending_play_cases.gd), so each suite fits the CI time limit.
func _initialize() -> void:
	solo_cases = []
	with_room = true
	room_again = true
	with_lost = true
	_run.call_deferred()
