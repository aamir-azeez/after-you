extends "res://tests/test_online_scenarios.gd"
## Leaving at a stage's end, leaving and rejoining, and invites that ran out.
const PlayerCopy = preload("res://presentation/player_copy.gd")

func scenarios() -> Array[Callable]:
	return [_lobby_from_pause, _lobby_from_closing_turn, _home_from_pause, _leave_at_stage_boundary, _guest_leaves_and_rejoins, _expired_and_closed_invites]

## The pause card's Back goes to the room's own page, and Back there leaves for the rooms.
func _lobby_from_pause() -> void:
	await _begin("Lobby from the pause card")
	await h.hosted_and_joined()
	await h.step("host starts stage 1 turn 1", func(): await h.play_turn(host, 0.5))
	await h.step("host presses Back (pause)", func(): h.back(host))
	await h.step("host taps the card's Back twice", func(): h.press(host, "CardBack", 2))
	h.check(host.child() != null and host.button("resume") != null, "Back lands on the room's page with the draft on Resume")
	await h.step("host presses Back again", func(): h.back(host))
	h.check(host.child() == null and host.hub() != null, "and Back there leaves for the rooms")
	await h.finish()

## Back over the friend's closing turn reaches a still card: Continue plays that turn again and the ending, and
## leaving from the card and opening the room again still plays the ending.
func _lobby_from_closing_turn() -> void:
	await _begin("Lobby from the friend's closing turn")
	var room: String = await h.hosted_and_joined()
	var watcher: Node = null
	for turn in 6:
		if h.server.room_state(room) != "in_play": break
		var device: Node = host if h.server.active_player(room) == host.player_id else guest
		watcher = guest if device == host else host
		await h.step(device.label + " takes a turn", func():
			h.nudge(device)
			await h.settle()
			await h.continue_after_turn(device)
			await h.take_turn(device))
	h.check(h.server.room_state(room) == "complete", "the room is finished on the server")
	await h.step("the other phone notices", func():
		await h.continue_after_turn(watcher)
		h.nudge(watcher))
	var child: Node = watcher.child()
	h.check(child != null and child.mode == "watch", "it plays the closing turn (%s, offered %s)" % [watcher.where(), child != null and child.ending_flow.offered()])
	if child == null or child.mode != "watch":
		await h.finish()
		return
	await h.step("Back (pause)", func(): h.back(watcher))
	await h.step("the card's Back", func(): h.press(watcher, "CardBack"))
	h.check(child.mode == "complete" and not child.ending_flow.playing() and watcher.button("Continue") != null, "Back reaches a still card with Continue (%s)" % child.mode)
	await h.step("Continue", func(): h.press(watcher, "Continue"))
	h.check(child.mode == "watch", "Continue plays the closing turn again (%s)" % child.mode)
	await h.step("Back (pause) again", func(): h.back(watcher))
	await h.step("the card's Back again", func(): h.press(watcher, "CardBack"))
	await h.step("Back to the rooms", func(): h.back(watcher))
	await h.step("the room is opened again", func(): h.open_room_card(watcher, room))
	child = watcher.child()
	h.check(child != null and (child.ending_flow.playing() or child.level_talk.talking()), "the ending still plays")
	await h.finish()

## The pause card's Home square leaves as Back does (same kept draft) but lands on Home, not the room lobby.
func _home_from_pause() -> void:
	await _begin("Home from the pause card")
	var room: String = await h.hosted_and_joined()
	await h.step("host starts stage 1 turn 1", func(): await h.play_turn(host, 0.5))
	await h.step("host presses Back (pause)", func(): h.back(host))
	h.check(host.button("CardBack") != null and host.button("CardBack").accessibility_name == PlayerCopy.CARD_BACK_LOBBY and host.button("CardHome") != null, "the pause card offers Back and Home")
	await h.step("host taps Home twice", func(): h.press(host, "CardHome", 2))
	h.check(host.child() == null and host.hub() == null and host.app.mode == "home", "Home lands on Home")
	await h.step("host opens the hub", func(): h.open_hub(host))
	await h.step("host opens the room again", func(): h.open_room_card(host, room))
	h.check(host.child() != null and host.button("resume") != null, "the kept draft still offers Resume")
	await h.finish()

func suite_name() -> String:
	return "Online scenarios (leaves)"
