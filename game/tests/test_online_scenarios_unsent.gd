extends "res://tests/test_online_scenarios.gd"
## A finished turn the server has not confirmed holds only its own room: every
## other room hosts, joins, opens and plays, and the turn goes out again by
## itself, once, however the app was left (services/unsent_turns.gd).
const UnsentTurns = preload("res://services/unsent_turns.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Recordings = preload("res://core/physical/recording_primitives.gd")
const Coordinator = preload("res://services/relay_room_coordinator.gd")
const REPLY_LOST := {"kind": "drop_after", "count": 99}
const OUTAGE := {"kind": "status", "status": 503, "code": "service_unavailable", "count": 99}
const REFUSED := {"kind": "status", "status": 422, "code": "invalid_recording", "count": 99}

func scenarios() -> Array[Callable]:
	return [_two_rooms_at_once, _outage_waits_longer, _refused_holds_nothing, _left_while_sending, _reply_lost_then_host]

func suite_name() -> String:
	return "Online scenarios (unsent turns)"

func _begin(name: String) -> void:
	UnsentTurns.test_ahead_ms = 0
	await super(name)

func _turns_path(room: String) -> String:
	return "/v2/rooms/" + room + "/turns"

## What happens to every turn `device` sends in `room` during the step.
func _fail_turns(device: Node, room: String, fault: Dictionary) -> void:
	device.api.faults.append(fault.merged({"path": _turns_path(room)}))

func _posts(device: Node, room: String) -> int:
	return device.api.requests.filter(func(item: Dictionary) -> bool: return item.method == HTTPClient.METHOD_POST and item.path == _turns_path(room)).size()

func _pending(device: Node, room: String) -> Dictionary:
	var saved: Dictionary = Harness.RelayStore.new().load_scope("relay-room-v2:" + device.player_id + ":" + room)
	return saved.get("value", {}).get("pending", {})

## Whether the host's phone knows the server answered the turn of `room`.
func _answered(room: String) -> bool:
	return host.app.relay_session.unsent()._rooms.get(room, {}).get("answered", false)

## Whether the hub's card for `room` says its turn has not been sent.
func _says_unsent(device: Node, room: String) -> bool:
	var hub: Node = device.hub()
	if hub == null: return false
	for card: Node in hub._rooms_list.get_children():
		if h._card_room(hub, card) == room: return card.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.text == PlayerCopy.ROOM_TURN_NOT_SENT)
	return false

## Hosts a room and plays its first turn, whose POST meets `fault`; ends on the hub, where `also` fails on too.
func _host_with_turn(fault: Dictionary, also: Dictionary = {}) -> String:
	await h.step("host hosts", func(): h.host_room(host))
	var room: String = h.current_room(host)
	h.check(not room.is_empty(), "a new room is hosted (at %s)" % host.where())
	await h.step("the turn is not confirmed", func():
		_fail_turns(host, room, fault)
		for other: String in also: _fail_turns(host, other, also[other])
		await h.take_turn(host), [host])
	h.check(not _pending(host, room).is_empty(), "the turn stays with its room")
	await h.step("host leaves the room", func():
		_fail_turns(host, room, fault)
		for other: String in also: _fail_turns(host, other, also[other])
		h.back(host), [host])
	h.check(host.hub() != null, "the room list is up (at %s)" % host.where())
	return room

func _confirm_on_open(device: Node, room: String) -> void:
	await h.to_hub(device)
	var posts := _posts(device, room)
	await h.step("the room opens", func(): h.open_room_card(device, room))
	await h.step("time passes", func(): h.elapse(device))
	h.check(h.current_room(device) == room and device.app.relay_session.coordinator.pending().is_empty(), "opening the room confirms its turn (at %s)" % device.where())
	h.check(_posts(device, room) == posts, "a turn the server has is looked up, not sent again")
	h.check(h.server.accepted(room).size() == 1, "the server took the turn once (%d)" % h.server.accepted(room).size())

## Two rooms wait at once, through a restart, and a third is hosted beside them.
func _two_rooms_at_once() -> void:
	await _begin("two rooms with unsent turns")
	await h.step("host opens the hub", func(): h.open_hub(host))
	var first := await _host_with_turn(OUTAGE)
	h.check(_says_unsent(host, first), "the card says the turn is not sent")
	var second := await _host_with_turn(OUTAGE, {first: OUTAGE})
	h.check(second != first and not _pending(host, first).is_empty() and not _pending(host, second).is_empty(), "both rooms keep their own turn")
	h.check(_says_unsent(host, first) and _says_unsent(host, second), "both cards say so")
	await h.step("the app closes and opens with the server down", func():
		await h.reopen(host)
		for room: String in [first, second]: _fail_turns(host, room, OUTAGE)
		await h.frames(5)
		h.open_hub(host), [host])
	h.check(_says_unsent(host, first) and _says_unsent(host, second), "both cards still say so after a restart")
	await h.step("host hosts a third room", func(): h.host_room(host))
	var third: String = h.current_room(host)
	h.check(not third.is_empty() and third not in [first, second], "a third room opens beside them (at %s)" % host.where())
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MS * 4
	await h.step("host leaves the third room", func(): h.back(host))
	h.check(h.server.accepted(first).size() == 1 and h.server.accepted(second).size() == 1, "both turns reach the server from the list")
	h.check(not _says_unsent(host, first) and not _says_unsent(host, second), "both cards are back to their own state")
	await _confirm_on_open(host, first)
	await _confirm_on_open(host, second)
	await h.finish()

## A room the server keeps failing is tried only at a moment, and ever less often.
func _outage_waits_longer() -> void:
	await _begin("an outage is not hammered")
	await h.step("host opens the hub", func(): h.open_hub(host))
	var room := await _host_with_turn(OUTAGE)
	var posts := _posts(host, room)
	for wait: int in [0, UnsentTurns.WAIT_MS, UnsentTurns.WAIT_MS * 2]:
		UnsentTurns.test_ahead_ms += wait
		for visit in 3:
			await h.step("the list refreshes", func():
				_fail_turns(host, room, OUTAGE)
				h.nudge(host), [host])
		posts += 0 if wait == 0 else 1
		h.check(_posts(host, room) == posts, "after %d s the turn went %d times in all (%d)" % [wait / 1000, posts, _posts(host, room)])
	await h.step("time passes with nothing tapped", func(): await h.frames(30))
	h.check(_posts(host, room) == posts, "nothing repeats by itself")
	await h.finish()

## A turn the server will never take stays in its room, is not sent again, and stops nothing.
func _refused_holds_nothing() -> void:
	await _begin("a refused turn")
	await h.step("host opens the hub", func(): h.open_hub(host))
	var on_screen := await _host_with_turn(REFUSED)
	h.check(_pending(host, on_screen).get("held", false), "the room knows its turn was refused")
	var quiet := await _host_with_turn(OUTAGE)
	h.check(not _pending(host, on_screen).is_empty(), "the refused turn is still in its room")
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MS * 2
	await h.step("the second turn is refused while its room is closed", func():
		_fail_turns(host, quiet, REFUSED)
		h.nudge(host), [host])
	var posts := [_posts(host, on_screen), _posts(host, quiet)]
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MAX_MS
	await h.step("the list refreshes much later", func(): h.nudge(host))
	h.check([_posts(host, on_screen), _posts(host, quiet)] == posts, "neither is sent again")
	h.check(not _says_unsent(host, on_screen) and not _says_unsent(host, quiet), "neither card says a turn is on its way")
	h.check(not _pending(host, quiet).is_empty(), "the turn stays with its room")
	await h.step("guest opens the hub", func(): h.open_hub(guest))
	await h.step("guest hosts", func(): h.host_room(guest))
	var code: String = h.invitation(guest)
	await h.step("host joins a friend's room", func(): h.join_room(host, code))
	h.check(h.current_room(host) == h.current_room(guest), "another room is joined (at %s)" % host.where())
	await h.step("host leaves it", func(): h.back(host))
	# Its reply now says yes: opening the room is what sends it.
	await h.step("host opens the room", func(): h.open_room_card(host, quiet))
	await h.step("time passes", func(): h.elapse(host))
	h.check(h.current_room(host) == quiet, "the room itself opens (at %s)" % host.where())
	await h.finish()

## The room is left with its turn still on its way over a slow line, and another is hosted meanwhile.
func _left_while_sending() -> void:
	await _begin("left while the turn is still going")
	await h.step("host opens the hub", func(): h.open_hub(host))
	await h.step("host hosts", func(): h.host_room(host))
	var room: String = h.current_room(host)
	await h.step("host plays the turn", func(): await h.play_turn(host))
	await h.step("host saves, leaves and hosts again", func():
		_fail_turns(host, room, {"kind": "hold"})
		h.save_turn(host)
		await _until(func() -> bool: return host.api.held == 1)
		h.back(host)
		await _until(func() -> bool: return host.hub() != null)
		h.host_room(host)
		await _until(func() -> bool: return h.current_room(host) not in ["", room])
		h.check(h.current_room(host) not in ["", room] and host.api.held == 1, "another room opens while the turn is out (at %s)" % host.where())
		host.api.release_held())
	h.check(h.server.accepted(room).size() == 1 and _posts(host, room) == 1, "the turn arrives with the one request it was saved for (%d)" % _posts(host, room))
	h.check(not _pending(host, room).is_empty() and _answered(room), "its reply is kept for its room")
	await h.step("host leaves the other room", func(): h.back(host))
	h.check(not _says_unsent(host, room) and _posts(host, room) == 1, "nothing waits to be sent")
	await _confirm_on_open(host, room)
	await h.finish()

## The server has the turn, only its reply was lost: another room is hosted at once, and the same request finds the receipt.
func _reply_lost_then_host() -> void:
	await _begin("reply lost, then another room")
	await h.step("host opens the hub", func(): h.open_hub(host))
	var room := await _host_with_turn(REPLY_LOST)
	h.check(h.server.accepted(room).size() == 1, "the server has the turn")
	await h.step("host hosts another room", func(): h.host_room(host))
	h.check(h.current_room(host) not in ["", room], "another room is hosted (at %s)" % host.where())
	UnsentTurns.test_ahead_ms += UnsentTurns.WAIT_MS
	await h.step("host plays there", func(): await h.take_turn(host))
	await h.step("host leaves it", func(): h.back(host))
	h.check(not _says_unsent(host, room), "the first room's turn is confirmed from the list")
	await _confirm_on_open(host, room)
	await h.finish()

func _until(holds: Callable) -> void:
	var deadline := Time.get_ticks_msec() + Harness.SETTLE_MS
	while not holds.call() and Time.get_ticks_msec() < deadline: await h.frames(1)
