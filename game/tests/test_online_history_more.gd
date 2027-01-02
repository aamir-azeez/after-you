extends "res://tests/test_online_history.gd"
const DuelsClient = preload("res://services/duels_client.gd")
const PublicDuels = preload("res://tests/test_public_duels.gd")
## The rest of the room history scenarios.

func scenarios() -> Array[Callable]:
	return [_new_phone_asks_friend, _new_phone_asks_busy_friend, _older_build_keeps_rooms, _offload_off, _strangers_room_keeps_replays]

func suite_name() -> String:
	return "Online history (more)"

## A queue game or a public duel's team room is a room like any other for replays (owner, 2026-12-20): both phones keep the
## finished attempt through room history and the room reaches the Completed list. Only the v1 whole-room transfer stays off for it.
func _strangers_room_keeps_replays() -> void:
	await _begin("history: a strangers' room keeps its replays like a friend room")
	_history()
	var room: String = await h.hosted_and_joined()
	for device: Node in [host, guest]:
		var view: Dictionary = PublicDuels._public_view()
		view.sides[0].room_id = room
		DuelsClient.shared(device.api, device.player_id)._remember([DuelsClient.valid_view(view)])
	h.check(DuelsClient.public_room(room), "the phones know the room as a strangers' room")
	await h.play_out(room)
	await _leave_both(room)
	h.check(h.server.attempt_states(room) == ["offloaded"], "the finished attempt left the server (%s)" % [h.server.attempt_states(room)])
	for device: Node in [host, guest]: h.check(_kept(device, room).has(0), "%s keeps the attempt" % device.label)
	for device: Node in [host, guest]: await h.check_replays(device, room, "strangers room")
	await h.finish()
