extends "res://tests/test_online_scenarios.gd"
## Force quits, a reinstall with old rooms, and skipped and early replays.

func scenarios() -> Array[Callable]:
	return [_force_quit_everywhere, _reinstall_with_old_rooms, _skip_and_early_replays]

func suite_name() -> String:
	return "Online scenarios (restarts)"
