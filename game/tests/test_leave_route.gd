extends SceneTree
## Where a chapter screen's Back and Home land (services/leave_route.gd): Back
## goes to the page the player came from (the chapter list for solo, the room
## lobby for a friend, queue, public or duel room), Home goes Home. The real
## screens' landings are in test_chapter_navigation (solo) and
## test_online_scenarios_leaves (rooms).
const LeaveRoute = preload("res://services/leave_route.gd")
const ScreenSwitch = preload("res://services/screen_switch.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	# Back: solo, a friend room, a public or queue room, a duel's room.
	_check(LeaveRoute.target(false, false) == LeaveRoute.JOURNEY, "Solo Back goes to the chapter list")
	_check(LeaveRoute.target(false, false, true) == LeaveRoute.REPLAYS, "A solo replay goes back to the Replays list it was opened from")
	for room: String in ["friend", "public", "queue", "duel"]:
		_check(LeaveRoute.target(true, false) == LeaveRoute.ROOMS, "Back from a %s room goes to the room lobby" % room)
	# Home: always Home.
	for online: bool in [false, true]:
		_check(LeaveRoute.target(online, true) == LeaveRoute.HOME, "Home goes Home (online: %s)" % online)
	# Home opens on the page the last leave named, once.
	_check(ScreenSwitch.take_arrival() == "", "Nothing asked for before a leave")
	ScreenSwitch._arrival = LeaveRoute.JOURNEY
	_check(ScreenSwitch.take_arrival() == LeaveRoute.JOURNEY and ScreenSwitch.take_arrival() == "", "The asked page is read once")
	print("Leave route: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)
		print("FAIL: " + label)
