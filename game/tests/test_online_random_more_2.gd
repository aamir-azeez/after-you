extends "res://tests/test_online_random.gd"
## One more fixed seed for the random Play with a friend walks (a long walk, so alone).

func seeds() -> Array:
	return [41]

func suite_name() -> String:
	return "Online random walks (more 2)"
