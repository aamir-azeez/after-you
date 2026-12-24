extends SceneTree
## Expired games (services/expired_games.gd, presentation/toast.gd): each case the server says
## (duel status expired, a result reason stalled or nobody_joined, a queue entry that expired, a join with
## invite_expired) asks for the shared toast once, per player, kept through atomic_file; old or unrelated
## endings and a missing listener show nothing; the toast carries the case line and one button that goes on.
const ExpiredGames = preload("res://services/expired_games.gd")
const Toast = preload("res://presentation/toast.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PATH := "user://test-expired-games.json"

var checks := 0
var failures := 0

func _initialize() -> void:
	_clean()
	var seen: Array = []
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	# No listener: nothing is shown and nothing is marked seen.
	_check(not ExpiredGames.tell_duel("p1", _view("d1", "expired", 0, now_ms), PATH) and not ExpiredGames.seen("p1", ExpiredGames.CHALLENGE_MINE, "d1", PATH), "Without a listener nothing shows or is kept")
	ExpiredGames.listener = func(kind: String, extra: Dictionary) -> void: seen.append([kind, extra])
	_check(ExpiredGames.tell_duel("p1", _view("d1", "expired", 0, now_ms), PATH) and seen[0][0] == ExpiredGames.CHALLENGE_MINE, "A challenge nobody answered, sent by me")
	_check(not ExpiredGames.tell_duel("p1", _view("d1", "expired", 0, now_ms), PATH) and seen.size() == 1, "The same game shows once")
	_check(ExpiredGames.tell_duel("p2", _view("d1", "expired", 0, now_ms), PATH) and seen.size() == 2, "Another player has not seen it")
	ExpiredGames.tell_duel("p1", _view("d2", "expired", 1, now_ms), PATH)
	ExpiredGames.tell_duel("p1", _view("d3", "unfinished", 0, now_ms, "stalled"), PATH)
	ExpiredGames.tell_duel("p1", _view("d4", "unfinished", 0, now_ms, "nobody_joined"), PATH)
	_check(seen.slice(2).map(func(item: Array) -> String: return item[0]) == [ExpiredGames.CHALLENGE_THEIRS, ExpiredGames.DUEL_STALLED, ExpiredGames.DUEL_NOBODY], "Challenge to me, stalled and nobody joined each have their case")
	var before := seen.size()
	ExpiredGames.tell_duel("p1", _view("d5", "decided", 0, now_ms, "faster"), PATH)
	ExpiredGames.tell_duel("p1", _view("d6", "unfinished", 0, now_ms, "left"), PATH)
	ExpiredGames.tell_duel("p1", _view("d7", "declined", 0, now_ms), PATH)
	ExpiredGames.tell_duel("p1", _view("d8", "expired", 0, now_ms - ExpiredGames.FRESH_MS - 1000), PATH)
	_check(seen.size() == before, "Decided, left, declined and long ago endings show nothing")
	_check(ExpiredGames.note("p1", ExpiredGames.QUEUE_DUEL, "q1", {"refunded": true}, PATH) and seen.back() == [ExpiredGames.QUEUE_DUEL, {"refunded": true}] and not ExpiredGames.note("p1", ExpiredGames.QUEUE_DUEL, "q1", {}, PATH), "A queue shows once")
	_check(ExpiredGames.note("p1", ExpiredGames.INVITE, "ABCDEF0123", {}, PATH) and not ExpiredGames.note("p1", ExpiredGames.INVITE, "ABCDEF0123", {}, PATH), "An invite code shows once")
	_check(not FileAccess.get_file_as_string(PATH).contains("ABCDEF0123"), "A room code is never kept in the file")
	_check(not ExpiredGames.note("p1", "made_up", "x", {}, PATH) and not ExpiredGames.note("", ExpiredGames.INVITE, "x", {}, PATH), "An unknown case or no player shows nothing")
	for index in range(ExpiredGames.MAX_SEEN + 10): ExpiredGames.note("p3", ExpiredGames.QUEUE_FRIEND, "e%d" % index, {}, PATH)
	_check(ExpiredGames._read(PATH).p3.size() == ExpiredGames.MAX_SEEN and ExpiredGames.seen("p3", ExpiredGames.QUEUE_FRIEND, "e%d" % (ExpiredGames.MAX_SEEN + 9), PATH) and not ExpiredGames.seen("p3", ExpiredGames.QUEUE_FRIEND, "e0", PATH), "The seen set is capped, oldest first")
	# A busy case (friend turns) never pushes out another case's key: the closed room is not told again.
	ExpiredGames.note("p4", ExpiredGames.QUEUE_ROOM_LEFT, "room", {}, PATH)
	for index in range(ExpiredGames.MAX_SEEN + 1): ExpiredGames.keep("p4", "turn_toast", "t%d" % index, PATH)
	_check(ExpiredGames.seen("p4", ExpiredGames.QUEUE_ROOM_LEFT, "room", PATH) and not ExpiredGames.seen("p4", "turn_toast", "t0", PATH) and not ExpiredGames.note("p4", ExpiredGames.QUEUE_ROOM_LEFT, "room", {}, PATH), "Each case has its own cap")
	ExpiredGames.listener = Callable()

	var toast := Toast.new()
	get_root().add_child(toast)
	var went: Array = []
	for kind: String in ExpiredGames.KINDS:
		var words := ExpiredGames.words(kind)
		_check(not words.line.is_empty() and words.line.length() <= 60 and not words.go.is_empty() and words.go.length() <= 18, "%s: a short line and a short button label" % kind)
		toast.dismiss()
		toast.post(words.line, Toast.CLOCK_ICON, words.go, func() -> void: went.append(kind))
		_check(toast.showing() and toast.text == words.line and toast._action.visible and toast._action.text == words.go, "%s: the toast has the line and the next action" % kind)
		toast._action.emit_signal("pressed")
		_check(went.back() == kind, "%s: the button goes on" % kind)
	toast.dismiss()
	# Several at once: they show one by one, each in the order it came.
	toast.post(ExpiredGames.words(ExpiredGames.INVITE).line, Toast.CLOCK_ICON, "Go", func() -> void: pass)
	toast.post(ExpiredGames.words(ExpiredGames.DUEL_NOBODY).line, Toast.CLOCK_ICON, "Go", func() -> void: pass)
	_check(toast.text == ExpiredGames.words(ExpiredGames.INVITE).line and toast.waiting_lines().size() == 1, "A second expired game waits behind the first")
	_check(ExpiredGames.words(ExpiredGames.QUEUE_ROOM).line == PlayerCopy.EXPIRED_QUEUE_ROOM and ExpiredGames.words(ExpiredGames.QUEUE_ROOM).go == PlayerCopy.EXPIRED_GO_QUEUE, "A queue room that ran out of turns has its own line and offers a new match")
	_check(ExpiredGames.words(ExpiredGames.QUEUE_FRIEND, {"refunded": true}).line.ends_with(PlayerCopy.QUEUE_REFUND) and not ExpiredGames.words(ExpiredGames.QUEUE_FRIEND, {}).line.ends_with(PlayerCopy.QUEUE_REFUND), "A refunded queue says the sprout is back")
	toast.free()
	_clean()
	print("EXPIRED GAMES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _view(id: String, status: String, mine: int, updated: int, reason: String = "") -> Dictionary:
	return {"duel_id": id, "status": status, "mine": mine, "updated_ms": updated, "result": {"outcome": "none", "reason": reason} if not reason.is_empty() else null}

func _clean() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: ", what)
