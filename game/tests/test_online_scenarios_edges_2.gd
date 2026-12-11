extends "res://tests/test_online_scenarios_edges.gd"
## The other half of test_online_scenarios_edges.gd.

func scenarios() -> Array[Callable]:
	return [_resend_backs_off, _waiting_polls_answer_small, _tap_while_hub_reads, _host_after_twenty_finished_rooms]

func suite_name() -> String:
	return "Online scenarios (edges 2)"
