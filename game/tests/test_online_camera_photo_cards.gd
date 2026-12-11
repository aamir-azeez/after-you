extends "res://tests/test_online_camera_photo.gd"
## The camera photo's restarts that meet a tap or a Home card as the room opens.

func trips() -> Array:
	return [["host", TAPPED], ["host", CARD], ["host", CARD_FIRST], ["host", CARD_SOLO], ["host", CARD_BOARD]]

func suite_name() -> String:
	return "Online camera photo (cards)"
