extends SceneTree
## Expired games (services/expired_games.gd, presentation/expired_game_card.gd): each case the server says
## (duel status expired, a result reason stalled or nobody_joined, a queue entry that expired, a join with
## invite_expired) asks for the one big card once, per player, kept through atomic_file; old or unrelated
## endings and a missing listener show nothing; the card carries the case line, a next line, the main
## button that goes on and Close.
const ExpiredGames = preload("res://services/expired_games.gd")
const ExpiredGameCard = preload("res://presentation/expired_game_card.gd")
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
	ExpiredGames.listener = Callable()

	var root := Control.new()
	get_root().add_child(root)
	var went: Array = []
	for kind: String in ExpiredGames.KINDS:
		var card := ExpiredGameCard.show_over(root, kind, {}, func() -> void: went.append(kind))
		var texts := _texts(card)
		var words := ExpiredGameCard.copy_for(kind)
		_check(texts.has(PlayerCopy.EXPIRED_TITLE) and texts.has(words.line) and texts.has(words.next) and texts.has(words.go) and texts.has(PlayerCopy.EXPIRED_CLOSE), "%s: the card has the title, both lines, the next action and Close" % kind)
		_check(ExpiredGameCard.show_over(root, kind, {}, Callable()) == card, "%s: it never stacks" % kind)
		card.find_child("ModalConfirm", true, false).emit_signal("pressed")
		_check(went.back() == kind, "%s: the main button goes on" % kind)
		card.free()
	var refund := ExpiredGameCard.show_over(root, ExpiredGames.QUEUE_FRIEND, {"refunded": true}, Callable())
	_check(_texts(refund).any(func(text: String) -> bool: return text.ends_with(PlayerCopy.QUEUE_REFUND)), "A refunded queue says the sprout is back")
	refund.find_child("ModalCancel", true, false).emit_signal("pressed")
	_check(went.size() == ExpiredGames.KINDS.size(), "Close goes nowhere")
	root.free()
	_clean()
	print("EXPIRED GAMES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _view(id: String, status: String, mine: int, updated: int, reason: String = "") -> Dictionary:
	return {"duel_id": id, "status": status, "mine": mine, "updated_ms": updated, "result": {"outcome": "none", "reason": reason} if not reason.is_empty() else null}

func _clean() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))

func _texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	for child: Node in node.find_children("*", "", true, false):
		if child is Label or child is Button: out.append(child.text)
	return out

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + what)
		print("FAIL: ", what)
