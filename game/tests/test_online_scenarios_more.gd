extends "res://tests/test_online_scenarios.gd"
## Closing mid-turn, lost replies and double taps.

func scenarios() -> Array[Callable]:
	return [_close_while_partner_mid_turn, _lost_replies, _double_taps]

func suite_name() -> String:
	return "Online scenarios (more)"
