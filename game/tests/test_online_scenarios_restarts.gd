extends "res://tests/test_online_scenarios.gd"
## Force quits, a reinstall with old rooms, and skipped and early replays.

func scenarios() -> Array[Callable]:
	return [_force_quit_everywhere, _reinstall_with_old_rooms, _skip_and_early_replays, _closing_reply_lost]

func suite_name() -> String:
	return "Online scenarios (restarts)"

## The closing turn reaches the server, its reply is lost and the app closes: the
## room, now finished in the list, still opens as a room and confirms the turn,
## so other rooms are not held behind it.
func _closing_reply_lost() -> void:
	await _begin("closing turn reply lost, app closed")
	var room: String = await h.hosted_and_joined()
	for turn in 8:
		if h.server.accepted(room).size() >= 5: break
		var device: Node = host if h.server.active_player(room) == host.player_id else guest
		await h.step(device.label + " takes a turn", func():
			h.nudge(device)
			await h.settle()
			await h.continue_after_turn(device)
			await h.take_turn(device))
	var closer: Node = host if h.server.active_player(room) == host.player_id else guest
	await h.step("closer notices", func(): h.nudge(closer))
	await h.step("closer continues", func(): await h.continue_after_turn(closer))
	await h.step("the closing turn's reply is lost and the app closes", func():
		await h.play_turn(closer)
		closer.api.faults.append({"path": "/v2/rooms/" + room + "/turns", "kind": "drop_after"})
		h.save_turn(closer)
		await h.frames(2)
		closer.api.offline = true
		await h.frames(20)
		await h.reopen(closer), [closer])
	h.check(h.server.room_state(room) == "complete", "the server kept the closing turn")
	await h.step("closer opens the hub", func(): h.open_hub(closer))
	await h.step("closer shows finished rooms", func(): h.press(closer, "Completed"))
	await h.step("closer taps the finished room", func(): h.open_room_card(closer, room))
	h.check(h.current_room(closer) == room, "a finished room with an unconfirmed turn opens as the room (at %s)" % closer.where())
	await h.step("time passes", func(): h.elapse(closer))
	h.check(closer.app.relay_session.coordinator.pending().is_empty(), "the turn is confirmed")
	await h.to_hub(closer)
	await h.step("closer hosts again", func(): h.host_room(closer))
	h.check(not h.current_room(closer).is_empty() and h.current_room(closer) != room, "a new room can be hosted (at %s)" % closer.where())
