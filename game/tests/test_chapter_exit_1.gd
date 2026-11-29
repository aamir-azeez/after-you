extends "res://tests/chapter_exit_case.gd"
## Chapter exit, the chapters at index % 3 == 0 of Registry.keys(); see chapter_exit_case.gd.

func _run() -> void:
	await _run_chapters(_part_keys(0))
