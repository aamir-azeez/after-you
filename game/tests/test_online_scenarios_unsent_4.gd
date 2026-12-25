extends "res://tests/test_online_scenarios_unsent.gd"
## A hanging turn, or the lookup before one, holds neither a finished room's
## replay nor another room.

func scenarios() -> Array[Callable]:
	return [_one_hangs_then_watch_replay, _a_lookup_hangs_then_another_room]

func suite_name() -> String:
	return "Online scenarios (unsent turns, replay and another room)"

## A finished room this phone has not saved yet opens its replay beside a turn still out.
func _one_hangs_then_watch_replay() -> void:
	await _begin("one turn hangs, then Watch replay")
	var done: String = await h.hosted_and_joined()
	await h.play_out(done)
	await h.step("host closes the app", func(): await h.reopen(host))
	var key := "chapter:" + done
	await h.step("host opens the hub", func(): h.open_hub(host))
	h.check(host.app.shared_replays == null or host.app.shared_replays.listed(key).is_empty(), "the finished room is not saved on this phone yet")
	await h.step("host hosts", func(): h.host_room(host))
	var room: String = h.current_room(host)
	await h.step("host plays the turn", func(): await h.play_turn(host))
	await h.step("the turn hangs, and host taps Watch replay", func():
		_fail_turns(host, room, {"kind": "hold"})
		h.save_turn(host)
		await _until(func() -> bool: return host.api.held == 1)
		h.back(host)
		await _until(func() -> bool: return host.hub() != null)
		host.hub()._select_tab("Completed")
		h.open_room_card(host, done)
		var shows := func() -> bool: return host.app.mode == "shared_memories" and host.app.replays_flow.shared_replay_room == key and host.app.shared_replays != null and host.app.shared_replays.listed(key).size() == 2
		await _until(shows)
		h.check(shows.call() and host.api.held == 1, "the replay opens while the turn is still out (at %s)" % host.where())
		host.api.release_held(), [host])
	h.check(_took(room) and _posts(host, room) == 1, "the turn arrives with its one request (%d)" % _posts(host, room))
	await h.finish()

## Opening a room with an unsent turn looks the turn up first; a slow lookup stays its room's.
func _a_lookup_hangs_then_another_room() -> void:
	await _begin("a lookup hangs, then another room")
	await h.step("host opens the hub", func(): h.open_hub(host))
	await h.step("host hosts", func(): h.host_room(host))
	var other: String = h.current_room(host)
	await h.step("host leaves", func(): h.back(host))
	var room := await _host_with_turn(OUTAGE)
	await h.step("the lookup hangs, and host goes to the other room", func():
		host.api.faults.append({"kind": "hold", "path": "/v2/rooms/" + room + "/operations/"})
		h.open_room_card(host, room)
		var deadline := Time.get_ticks_msec() + Harness.SETTLE_MS
		while host.api.held == 0 and Time.get_ticks_msec() < deadline:
			h.elapse(host)
			await h.frames(1)
		h.check(host.api.held == 1 and h.current_room(host) == room, "the lookup is out (at %s)" % host.where())
		h.back(host)
		await _until(func() -> bool: return host.hub() != null)
		h.open_room_card(host, other)
		var there := func() -> bool: return h.current_room(host) == other and host.child().mode == "ready"
		await _until(there)
		h.check(there.call() and host.api.held == 1, "the other room opens while the lookup is still out (at %s)" % host.where())
		host.api.release_held(), [host])
	await h.step("host leaves the other room", func(): h.back(host))
	await h.to_hub(host)
	await h.step("host opens the first room again", func(): h.open_room_card(host, room))
	await h.step("time passes", func(): h.elapse(host))
	h.check(h.current_room(host) == room and host.app.relay_session.coordinator.pending().is_empty() and h.server.accepted(room).size() == 1, "its turn is then confirmed, and taken once (at %s)" % host.where())
	await h.finish()

func _took(room: String) -> bool:
	return h.server.accepted(room).size() == 1
