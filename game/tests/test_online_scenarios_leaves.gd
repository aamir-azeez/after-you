extends "res://tests/test_online_scenarios.gd"
## Leaving at a stage's end, leaving and rejoining, and invites that ran out.

func scenarios() -> Array[Callable]:
	return [_leave_at_stage_boundary, _guest_leaves_and_rejoins, _expired_and_closed_invites]

func suite_name() -> String:
	return "Online scenarios (leaves)"
