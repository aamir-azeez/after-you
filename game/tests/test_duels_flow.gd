extends SceneTree
## presentation/duels/duels_flow.gd against a stand-in Main: duels hide while
## the server has them off, Play opens your pair's room, joins the one your
## partner made, or makes it, and joins your partner's when both of you made
## one at once; a chapter you have not reached is never played; Accept and
## Not now go to the server once per tap; the community rules card comes before
## anything public (public_duels_flow.gd ask_rules). Synthetic ids only.
const Flow = preload("res://presentation/duels/duels_flow.gd")
const Client = preload("res://services/duels_client.gd")
const ChapterUnlocks = preload("res://services/chapter_unlocks.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const BackLayers = preload("res://presentation/back_layers.gd")
const Connectivity = preload("res://services/connectivity.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LogWatch = preload("res://tests/log_watch.gd")
const Clock = preload("res://services/refresh_schedule.gd")
const ResultPage = preload("res://presentation/duels/duel_result_page.gd")
const DuelPage = preload("res://presentation/duels/duel_page.gd")
const GhostPage = preload("res://presentation/duels/duel_ghost_page.gd")
const Icons = preload("res://presentation/kit/icons.gd")
const StampBook = preload("res://services/stamp_book.gd")
const Index = preload("res://content/chapters/index.gd")
const PublicFlow = preload("res://presentation/duels/public_duels_flow.gd")
const ExpiredGames = preload("res://services/expired_games.gd")
const DuelModel = preload("res://services/duel_model.gd")
const Toast = preload("res://presentation/toast.gd")
const ME := "MMMMMMMMMMMMMMMMMMMMMM"
const MAYA := "AAAAAAAAAAAAAAAAAAAAAA"
const FINN := "FFFFFFFFFFFFFFFFFFFFFF"
const LazyScripts = preload("res://services/lazy_scripts.gd")
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
const BOARD := Registry.FIRST_STEPS
const DUEL := "d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0"

var checks := 0
var failures := 0
func _initialize() -> void: _run.call_deferred()
func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay: failures += 1; push_error(message)

class FakeApi extends Node:
	var player_id := ME
	var replies: Dictionary = {}
	var requests: Array = []
	## Frames a request takes to answer, by "METHOD path" (1 when not named).
	var delays: Dictionary = {}
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		var name: String = {HTTPClient.METHOD_GET: "GET", HTTPClient.METHOD_POST: "POST"}.get(method, "?")
		requests.append([name, path, body])
		for index in range(int(delays.get(name + " " + path, 1))): await Engine.get_main_loop().process_frame
		return replies.get(name + " " + path, {"ok": false, "code": "not_found"}).duplicate(true)

class FakeSession extends RefCounted:
	var on := true
	var capabilities := {"duels_version": 1}
	var last_lobby_code := ""
	var pending := {}
	var public_on := false
	var safety: RefCounted
	func duels_supported() -> bool: return on
	func public_duels_supported() -> bool: return public_on
	func safety_client() -> RefCounted: return safety
	func pollen_supported() -> bool: return true
	func load_capabilities(_still: Callable = Callable()) -> void: pass
	func pending_lobby() -> Dictionary: return pending.duplicate(true)

## The room steps as relay_lobby_flow.gd takes them: a refusal sets the
## session's code and returns to the hub through Main; a step that goes through
## enters the room. `refuse` refuses the next steps, in order, with those codes
## ("" goes through); `taken` and `missing` refuse every create and join.
class FakeLobby extends RefCounted:
	var calls: Array = []
	var session: FakeSession
	var host: Node
	var taken := false
	var missing := false
	var refuse: Array = []
	## Frames each step takes.
	var frames := 0
	## False: the lobby check stops without a word, its card left up.
	var lobby_ok := true
	## Moved on by Main's return to the hub, as relay_lobby_flow.gd cancel(): a step still out stops.
	var generation := 0
	## The username card as the real lobby asks it; these tests have a name already.
	func name_first() -> bool: return true
	func open_lobby(chapter: String = "") -> bool:
		calls.append(["open_lobby", chapter])
		return lobby_ok
	func lobby_action(action: String, value: String = "", _hard: bool = false, duel: Dictionary = {}) -> void:
		calls.append([action, value, duel])
		await _answer("duel_room_taken" if taken and action == "duel" else "")
	func join_room(code: String) -> void:
		calls.append(["join", code])
		await _answer("invite_not_found" if missing else "")
	func _answer(code: String) -> void:
		var started := generation
		for index in range(frames): await Engine.get_main_loop().process_frame
		if started != generation: return
		if not refuse.is_empty(): code = refuse.pop_front()
		session.last_lobby_code = code
		if code.is_empty(): host.enter_room()
		else: host._return_to_room_hub("refused " + code)

## The safety client as the rules card uses it: the server's answer (`server_accepts`) a frame later.
class FakeSafety extends RefCounted:
	var terms_accepted := false
	var server_accepts := false
	var checks := 0
	var accepts := 0
	var last_error := ""
	var last_code := ""
	## A reply this phone could not read (unsupported_safety_response) while true.
	var unreadable := false
	var opened: Array = []
	func check_terms() -> bool:
		checks += 1
		await Engine.get_main_loop().process_frame
		if unreadable:
			terms_accepted = false
			last_code = "unsupported_safety_response"
			return false
		terms_accepted = server_accepts
		return true
	func open_public(path: String) -> bool:
		opened.append(path)
		return true
	func accept_rules() -> bool:
		accepts += 1
		terms_accepted = true
		return true

class QuietRoom extends RefCounted:
	var value: Dictionary = {}
	var partner_personality: Variant = null
	func snapshot() -> Dictionary: return value

class QuietSession extends RefCounted:
	func nickname_scope() -> Dictionary: return {"server": "https://rooms.test", "owner": ME}

class Nicknames extends RefCounted:
	func display_name(_server: String, _owner: String, friend: String, _fallback: String = "") -> String: return "Maya" if friend == MAYA else "a friend"

class FakeFriends extends RefCounted:
	func view() -> Dictionary: return {"friends": [{"player_id": MAYA, "status": "accepted"}, {"player_id": FINN, "status": "accepted"}]}
	func refresh(_manual: bool = false) -> bool: return true

## Main's live socket: hints by hand, healthy while `good`.
class FakeLive extends Node:
	signal duels_changed(duel_id: String, at_ms: int)
	signal missed_hints(since_ms: int)
	signal duel_over(duel_id: String)
	var good := false
	func healthy() -> bool: return good

## An open room: which duel rooms were told their duel ended.
class FakeRoom extends Node:
	var ended: Array = []
	var watched: Array = []
	var duel_room := ""
	func watch_replays(whole: bool) -> void: watched.append(whole)
	func duel_room_id() -> String: return duel_room
	func duel_ended(room_id: String) -> void: ended.append(room_id)

## A page that closes, standing in for the ghost and challenge pages.
class FakePage extends CanvasLayer:
	func close() -> void: queue_free()

## A friends list not read yet this session: it arrives a few frames after it is asked for.
class SlowFriends extends FakeFriends:
	var read := false
	func view() -> Dictionary: return super() if read else {}
	func refresh(_manual: bool = false) -> bool:
		for index in range(4): await Engine.get_main_loop().process_frame
		read = true
		return true
	func read_for_tap() -> String:
		if view().is_empty(): await refresh(true)
		return ""

class FakeHub extends RefCounted:
	var inbox: RefCounted
	func rooms_client() -> RefCounted: return inbox

## The room list as far as the room limit asks (services/room_inbox_client.gd full).
class FakeInbox extends RefCounted:
	var kept := false
	var reads := true
	var fresh := false
	func full() -> bool: return kept
	func refresh() -> bool:
		await Engine.get_main_loop().process_frame
		if reads: kept = fresh
		return reads

class FakeMain extends Node:
	var room_hub_flow: RefCounted
	var api: Node
	var live_connection: Node
	var config := {}
	var relay_session := FakeSession.new()
	var relay_lobby_flow := FakeLobby.new()
	var mode := "home"
	var ui := Control.new()
	var application_backgrounded := false
	var toasts: Array = []
	var unlocks := {}
	var duels_flow: Node
	var relay_child: Node
	var shared_replay_child: Node
	var toast: CanvasLayer
	## The room hub opened, and the rooms entered.
	var hubs := 0
	var hub_notices: Array = []
	var entered := 0
	func ensure_relay_session() -> void: pass
	func _return_to_room_hub(notice: String = "", _refresh: bool = true) -> void:
		relay_lobby_flow.generation += 1
		if duels_flow.return_instead(notice): return
		hubs += 1
		hub_notices.append(notice)
		mode = "rooms"
	func enter_room() -> void:
		entered += 1
		mode = "relay_online"
		if not is_instance_valid(relay_child):
			relay_child = Node.new()
			add_child(relay_child)
	var friends: RefCounted = FakeFriends.new()
	func _friends_client(_create: bool) -> RefCounted: return friends
	func _friend_display_name(id: String) -> String: return {MAYA: "Maya", FINN: "Finn"}.get(id, "a friend")
	func _toast(text: String) -> void: toasts.append(text)
	func _news(text: String) -> void: toasts.append(text)
	func _chapter_unlocks() -> Dictionary: return unlocks
	func _full_journey_access() -> bool: return false
	func _paid_content_hidden() -> bool: return false
	var friends_flow: FakeBoards

## Friends' one way to open a level's board over a finish card (friends_flow.gd open_leaderboard_over).
class FakeBoards extends RefCounted:
	var asked: Array = []
	var board: FakeBoard
	func profiles_on() -> bool: return false
	func open_leaderboard_over(over: Node, chapter_key: String) -> CanvasLayer:
		asked.append([over, chapter_key])
		board = FakeBoard.new()
		over.add_child(board)
		return board

class FakeBoard extends CanvasLayer:
	func _ready() -> void: BackLayers.add(self, queue_free)

## A finished duel's result offers its level's board, and Back leaves the board before the page.
func _result_board(main: FakeMain, api: FakeApi, flow: Node) -> void:
	main.friends_flow = FakeBoards.new()
	# A chapter changed since its board opened ranks under a hashed board id, which is no chapter key.
	var chapter := Runs.chapter_of(BOARD)
	var known := Registry.descriptor(chapter)
	Runs._opened = {"%s@%d" % [known.level_id, int(known.level_version)]: "0000000000000000"}
	var hashed := Runs.board_key(chapter)
	var raw := _view({"finished": true}, "decided")
	raw.board = hashed
	var won := Client.valid_view(raw)
	won.result = {"outcome": "won", "reason": "faster", "margin_ticks": 30}
	flow.open()
	await _frames(2)
	flow._open_result(won)
	await _frames(3)
	var page: Node = flow.screen._overlay
	var button := page.root.find_child("DuelResultLeaderboard", true, false) as Button
	_check(button != null and button.is_visible_in_tree() and button.text == PlayerCopy.LEADERBOARDS, "a duel's result offers Leaderboards")
	if button != null:
		button.pressed.emit()
		var asked: Array = main.friends_flow.asked
		_check(asked.size() == 1 and asked[0][0] == page and hashed != chapter and asked[0][1] == chapter, "over the result, on the duel's level: %s from %s" % [asked, hashed])
		page.go_back()
		await _frames(2)
		_check(is_instance_valid(page) and page.alive() and not is_instance_valid(main.friends_flow.board), "Back leaves the board and keeps the result")
		page.go_back()
		await _frames(2)
		_check(not is_instance_valid(page), "the next Back leaves the result")
	Runs._opened = {}
	# Offline, a tap on the greyed button says why.
	var connection := Connectivity.new()
	Connectivity.use_shared(connection)
	connection.force(false)
	flow._open_result(won)
	await _frames(3)
	var held := flow.screen._overlay.root.find_child("DuelResultLeaderboard", true, false) as Button
	main.toasts.clear()
	for pressed: bool in [true, false]:
		var tap := InputEventMouseButton.new()
		tap.button_index = MOUSE_BUTTON_LEFT
		tap.pressed = pressed
		tap.position = held.size / 2.0
		held.gui_input.emit(tap)
	await _frames(2)
	_check(held.disabled and main.toasts.has(PlayerCopy.OFFLINE_NEEDS_CONNECTION), "offline the tap says why: %s" % [main.toasts])
	Connectivity.use_shared(null)
	flow.close()
	await _frames(2)

## Leaving a result while it waits on the other pair's run drops that try: a result opened next takes its tap at once.
func _their_run_left(main: FakeMain, api: FakeApi, flow: Node) -> void:
	var raw := _view({"finished": true}, "decided")
	raw.duel_id = "7e".repeat(16)
	var view := Client.valid_view(raw)
	view.result = {"outcome": "won", "reason": "faster", "margin_ticks": 30}
	var path := "GET /v1/duels/%s/%s/their-run" % [view.board, view.duel_id]
	api.replies[path] = {"ok": false, "code": "their_run_unavailable"}
	var held := {"waiting": true}
	flow.open()
	await _frames(2)
	var client: RefCounted = flow.client()
	var pause: Callable = client.pause
	client.pause = func(_seconds: float) -> void:
		while held.waiting: await process_frame
	var asked := func() -> int: return api.requests.filter(func(item: Array) -> bool: return "GET " + str(item[1]) == path).size()
	main.toasts.clear()
	flow._open_result(view)
	await _frames(3)
	var left: Node = flow.screen._overlay
	flow._watch_theirs(left, view)
	await _frames(3)
	left.go_back()
	await _frames(2)
	flow._open_result(view)
	await _frames(3)
	flow._watch_theirs(flow.screen._overlay, view)
	await _frames(3)
	_check(main.toasts.count(PlayerCopy.DUEL_THEIRS_LOADING) == 2 and asked.call() == 2, "the next result's tap asks at once: %s" % [main.toasts])
	held.waiting = false
	await _frames(20)
	_check(main.toasts.count(PlayerCopy.DUEL_THEIRS_FAILED) == 1, "and the try left behind says nothing: %s" % [main.toasts])
	client.pause = pause
	api.replies.erase(path)
	flow.close()
	await _frames(2)

## A duel's result is the finish card of the pip who was away for its closing turn: the stamp lands there, won or lost,
## once; a pair that did not finish (gave up, ran out) gets none.
func _result_stamp(api: FakeApi, flow: Node) -> void:
	# The page keeps the view it was opened with: no read of this duel answers.
	for asked: String in api.replies.keys():
		if asked.contains(DUEL): api.replies.erase(asked)
	var story := OS.get_environment(Index.STORY_ENV)
	OS.set_environment(Index.STORY_ENV, "1")
	var path := "user://stamp-duel-test-%d.json" % Time.get_ticks_usec()
	var chapter := Runs.chapter_of(BOARD)
	var level := chapter.get_slice("@", 0)
	for outcome: String in ["won", "lost", "gave up"]:
		StampBook.use_path(path)
		DirAccess.remove_absolute(path)
		StampBook.sync([StampBook.RULE.opens_after])
		var room := "40173cc9d5bee436613f7a"
		StampBook.waiting(room, chapter)
		var finished := outcome != "gave up"
		var view := Client.valid_view(_view({"finished": finished, "left": not finished, "room_id": room}, "decided"))
		view.result = {"outcome": "lost" if outcome != "won" else "won", "reason": "faster", "margin_ticks": 30}
		for again in range(2):
			flow.open()
			await _frames(2)
			flow._open_result(view)
			await _frames(8)
			var page: Node = flow.screen._overlay
			var landing: Node = page.root.get_node_or_null("StampLanding")
			if finished and again == 0:
				_check(landing != null, "a duel %s lands the stamp on its result" % outcome)
				_check(StampBook.stamp(level, true) == StampBook.PICTURE, "and the book has it (%s)" % outcome)
				var guard := 0
				while StampBook.due(chapter) and guard < 600:
					await process_frame
					guard += 1
				_check(not StampBook.due(chapter), "and it came down (%s)" % outcome)
				_check(StampBook.waits(room), "and the room, never opened since, still has its finish to show (%s)" % outcome)
			else: _check(landing == null, "a result %s has no new stamp (%s)" % ["seen again" if finished else "of a pair that gave up", outcome])
			flow.close()
			await _frames(2)
	_check(not finished_stamp(level), "and nothing in the book for the give up")
	DirAccess.remove_absolute(path)
	StampBook.use_path(StampBook.PATH)
	OS.set_environment(Index.STORY_ENV, story)

func finished_stamp(level: String) -> bool:
	return StampBook.stamp(level, true) == StampBook.PICTURE

func _view(own: Dictionary, status: String = "running") -> Dictionary:
	var side := {"members": [ME, MAYA], "you": true, "steps": 0, "ticks": 0, "turn": null, "finished": false, "left": false, "check": "none", "room_id": null, "invite_code": null, "hosting": false}
	side.merge(own, true)
	return {"schema_version": 1, "duel_id": DUEL, "kind": "friend", "board": BOARD, "status": status, "steps": 4, "created_ms": 1, "accepted_ms": 2, "updated_ms": 3, "mine": 0,
		"ghost": null, "result": null, "eligible": true, "sides": [side, {"members": [FINN, null], "you": false, "steps": 0, "ticks": 0, "turn": null, "finished": false, "left": false, "check": "none"}]}

func _run() -> void:
	_clear()
	var main := FakeMain.new()
	var api := FakeApi.new()
	main.api = api
	main.relay_lobby_flow.session = main.relay_session
	main.unlocks = ChapterUnlocks.unsettled(true)
	root.add_child(main)
	root.add_child(api)
	main.add_child(main.ui)
	main.live_connection = FakeLive.new()
	main.add_child(main.live_connection)
	var flow := Flow.new(main)
	main.add_child(flow)
	main.duels_flow = flow
	main.relay_lobby_flow.host = main
	api.replies["GET /v1/duels"] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [_view({}, "challenged")]}}
	# Off: nothing opens and no room is tagged.
	main.relay_session.on = false
	var race_keys: Array = []
	var lost := func(key: String) -> Dictionary:
		race_keys.append(key)
		return {"ok": false, "status": 0, "retryable": true}
	await flow._send_once("ghost|lost", lost)
	flow._left()
	await flow._send_once("ghost|lost", lost)
	_check(race_keys.size() == 2 and race_keys[0] == race_keys[1], "A race tapped again after leaving Duels keeps its key: %s" % [race_keys])
	# The kept key answered with a duel declined since: the tap asks again with a new one.
	var asked_keys: Array = []
	var answered := func(key: String) -> Dictionary:
		asked_keys.append(key)
		return {"ok": true, "duel": {"status": "declined" if key == race_keys[0] else "challenged"}}
	var fresh: Dictionary = await flow._send_once("ghost|lost", answered)
	_check(asked_keys.size() == 2 and asked_keys[0] == race_keys[0] and asked_keys[1] != asked_keys[0] and fresh.duel.status == "challenged", "A kept key whose duel is over sends once more with a new one: %s" % [asked_keys])
	asked_keys.clear()
	await flow._send_once("ghost|lost", answered)
	_check(asked_keys.size() == 1 and asked_keys[0] != race_keys[0], "An answered key is not kept: %s" % [asked_keys])
	flow.open()
	_check(not flow.is_open() and flow.room_kind(ROOM) == "", "duels stay hidden while the server has them off")
	var ghost_wait := {"kind": "ghost", "mine": 0, "sides": [{"check": "waiting"}, null]}
	_check(Flow.refresh_ms(ghost_wait) == Clock.DUEL_CHECK_INTERVAL_MS and Flow.refresh_ms({"kind": "ghost", "mine": 0, "sides": [{"check": "none"}, null]}) == Clock.DUEL_INTERVAL_MS and Flow.refresh_ms({"kind": "friend", "mine": 1, "sides": [{"check": "none"}, {"check": "waiting"}]}) == Clock.DUEL_INTERVAL_MS and Clock.DUEL_INTERVAL_MS == 60000, "without hints an open duel reads once a minute, a ghost race waiting for its check too")
	main.relay_session.on = true
	flow.open()
	await _frames(4)
	_check(flow.is_open() and main.mode == Flow.MODE_DUELS and not main.ui.visible, "the lobby opens over Home")
	# Play: your own room opens.
	await flow._play(Client.valid_view(_view({"room_id": ROOM, "invite_code": "abcdefabcdefabcdefab", "hosting": true})))
	_check(main.relay_lobby_flow.calls == [["open_lobby", Registry.FIRST_STEPS], ["open", ROOM, {}]], "Play opens the room you made: %s" % [main.relay_lobby_flow.calls])
	_check(not flow.is_open() and main.ui.visible, "the room flow takes over from Duels")
	# Play: your partner's room is joined.
	main.relay_lobby_flow.calls.clear()
	_leave_room(main)
	flow.open()
	await _frames(2)
	await flow._play(Client.valid_view(_view({"room_id": ROOM, "invite_code": "abcdefabcdefabcdefab", "hosting": false})))
	_check(main.relay_lobby_flow.calls == [["join", "abcdefabcdefabcdefab"]], "Play joins the room your partner made: %s" % [main.relay_lobby_flow.calls])
	# Play: no room yet, so this phone makes it for the duel.
	main.relay_lobby_flow.calls.clear()
	_leave_room(main)
	flow.open()
	await _frames(2)
	await flow._play(Client.valid_view(_view({})))
	_check(main.relay_lobby_flow.calls == [["open_lobby", Registry.FIRST_STEPS], ["duel", Registry.FIRST_STEPS, {"duel_id": DUEL, "board": BOARD}]], "Play makes the pair's room for the duel: %s" % [main.relay_lobby_flow.calls])
	# Both made one at once: the server kept your partner's, so this phone joins it.
	main.relay_lobby_flow.calls.clear()
	main.relay_lobby_flow.taken = true
	api.replies["GET /v1/duels/%s/%s" % [BOARD, DUEL]] = {"ok": true, "data": {"schema_version": 1, "duel": _view({"room_id": ROOM, "invite_code": "fedcbafedcbafedcbafe", "hosting": false})}}
	_leave_room(main)
	flow.open()
	await _frames(2)
	await flow._play(Client.valid_view(_view({})))
	_check(main.relay_lobby_flow.calls.size() == 3 and main.relay_lobby_flow.calls[2] == ["join", "fedcbafedcbafedcbafe"], "a room your partner made first is joined instead: %s" % [main.relay_lobby_flow.calls])
	# A chapter not reached is never played.
	main.relay_lobby_flow.calls.clear()
	main.unlocks = ChapterUnlocks.progress([], {}, {}, false, [])
	flow.open()
	await _frames(2)
	var locked := Client.valid_view(_view({}))
	locked.chapter = "long-way-home@4"
	locked.board = "long-way-home@4"
	await flow._play(locked)
	_check(main.relay_lobby_flow.calls.is_empty() and PlayerCopy.DUELS_CHAPTER_CLOSED in main.toasts and flow.is_open(), "a chapter you have not reached is never played")
	# Accept goes once per tap and the lobby is read again.
	main.unlocks = ChapterUnlocks.unsettled(true)
	api.replies["POST /v1/duels/%s/%s/accept" % [BOARD, DUEL]] = {"ok": true, "data": {"schema_version": 1, "duel": _view({})}}
	var before := api.requests.size()
	var accept := Button.new()
	flow.screen.root.add_child(accept)
	flow._on_duel_action(Client.valid_view(_view({}, "challenged")), "accept", accept)
	flow._on_duel_action(Client.valid_view(_view({}, "challenged")), "accept", accept)
	await _frames(6)
	var sent: Array = api.requests.slice(before).filter(func(item: Array) -> bool: return item[1].ends_with("/accept"))
	_check(sent.size() == 1, "a second tap while the first runs does nothing: %d" % sent.size())
	_check(api.requests.slice(before).any(func(item: Array) -> bool: return item[1] == "/v1/duels"), "the lobby is read again after it")
	# Room tags come from what the client kept.
	api.replies["GET /v1/duels"] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [_view({"room_id": ROOM, "finished": true, "check": "waiting"})]}}
	await flow.client().lobby()
	_check(flow.room_kind(ROOM) == "friend", "a duel room is tagged")
	# A room your partner claimed but never made: Play makes one instead.
	main.relay_lobby_flow.calls.clear()
	main.relay_lobby_flow.missing = true
	main.relay_lobby_flow.taken = false
	_leave_room(main)
	await flow._play(Client.valid_view(_view({"room_id": ROOM, "invite_code": "abcdefabcdefabcdefab", "hosting": false})))
	_check(main.relay_lobby_flow.calls.size() == 3 and main.relay_lobby_flow.calls[2][0] == "duel", "a room that never appeared is made here: %s" % [main.relay_lobby_flow.calls])
	main.relay_lobby_flow.missing = false
	await _play_orders(main, api, flow)
	# A race or challenge whose answer was lost: a tap again sends the same key, so the server answers the duel the first tap made.
	var asked: CanvasLayer = FakePage.new()
	root.add_child(asked)
	var keys := func(path: String) -> Array: return api.requests.filter(func(item: Array) -> bool: return item[1] == path).map(func(item: Array) -> String: return item[2].idempotency_key)
	for path: String in ["/v1/duels/ghost", "/v1/duels/challenge"]: api.replies["POST " + path] = {"ok": false, "code": "connection_interrupted"}
	for index in range(2):
		await flow._race(asked, Registry.FIRST_STEPS, "developer", null)
		await flow._challenge(asked, FINN, Registry.FIRST_STEPS)
	await flow._race(asked, Registry.FIRST_STEPS, "board", "e".repeat(32))
	var raced: Array = keys.call("/v1/duels/ghost")
	var challenged: Array = keys.call("/v1/duels/challenge")
	_check(raced.size() == 3 and raced[0] == raced[1] and raced[2] != raced[0], "a race tapped again after a lost answer keeps its key; another ghost gets its own: %s" % [raced])
	_check(challenged.size() == 2 and challenged[0] == challenged[1], "a challenge tapped again after a lost answer keeps its key: %s" % [challenged])
	api.replies["POST /v1/duels/challenge"] = {"ok": true, "data": {"schema_version": 1, "duel": _view({}, "challenged")}}
	await flow._challenge(asked, FINN, Registry.FIRST_STEPS)
	_check(not is_instance_valid(asked) or asked.is_queued_for_deletion(), "the answered challenge closes its page")
	asked = FakePage.new()
	root.add_child(asked)
	await flow._challenge(asked, FINN, Registry.FIRST_STEPS)
	challenged = keys.call("/v1/duels/challenge")
	_check(challenged.size() == 4 and challenged[2] == challenged[0] and challenged[3] != challenged[0], "once a challenge is answered, the next one is a new challenge: %s" % [challenged])
	if is_instance_valid(asked): asked.close()
	asked = FakePage.new()
	root.add_child(asked)
	api.replies["POST /v1/duels/challenge"] = {"ok": false, "status": 409, "code": "duel_limit_reached"}
	for index in range(2): await flow._challenge(asked, FINN, Registry.FIRST_STEPS)
	challenged = keys.call("/v1/duels/challenge")
	_check(challenged.size() == 6 and challenged[4] != challenged[3] and challenged[5] != challenged[4], "a refusal from the server settles its key too: %s" % [challenged])
	# The limit line names the number the lobby reported, or the server's own before any lobby said one.
	_check(main.toasts.back() == PlayerCopy.DUELS_LIMIT % Client.DUEL_LIMIT and Client.DUEL_LIMIT == 30, "a challenge past the limit says how many duels a party may have: %s" % main.toasts.back())
	api.replies["POST /v1/duels/ghost"] = {"ok": false, "status": 409, "code": "duel_limit_reached"}
	await flow._race(asked, Registry.FIRST_STEPS, "developer", null)
	_check(main.toasts.back() == PlayerCopy.DUELS_LIMIT % Client.DUEL_LIMIT, "a race past the limit names the same shared number: %s" % main.toasts.back())
	var kept_lobby: Dictionary = api.replies["GET /v1/duels"]
	api.replies["GET /v1/duels"] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [], "limits": {"friend": 7, "ghost": 7}}}
	await flow.client().lobby()
	await flow._challenge(asked, FINN, Registry.FIRST_STEPS)
	_check(main.toasts.back() == PlayerCopy.DUELS_LIMIT % 7, "the server's number wins over the phone's: %s" % main.toasts.back())
	await flow._race(asked, Registry.FIRST_STEPS, "developer", null)
	_check(main.toasts.back() == PlayerCopy.DUELS_LIMIT % 7, "and for races too: %s" % main.toasts.back())
	api.replies["GET /v1/duels"] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [], "limits": {"friend": "lots", "ghost": -1}}}
	await flow.client().lobby()
	_check(flow.client().limit() == Client.DUEL_LIMIT, "a limit this build cannot read falls back to the server's own")
	api.replies["GET /v1/duels"] = kept_lobby
	api.replies.erase("POST /v1/duels/ghost")
	asked.close()
	# Back on the Party or Start a duel page while the friends list loads: the page is gone, and nothing writes to it.
	var watch: LogWatch = LogWatch.start(["previously freed"])
	for open: Callable in [flow._open_party, flow._open_challenge]:
		main.friends = SlowFriends.new()
		flow.open()
		await _frames(2)
		open.call()
		await _frames(1)
		var page: CanvasLayer = flow.screen.overlay()
		_check(page != null, "the page opens before its friends list arrives")
		if page != null: page.close()
		await _frames(8)
	_check(watch.count("previously freed") == 0, "a page closed while its friends list loads is left alone")
	watch.stop()
	main.friends = FakeFriends.new()
	await _polling(main, api, flow)
	await _giving_up(api, flow)
	await _room_limit(main, api, flow)
	await _already_open(main, api, flow)
	await _hinted(main, api, flow)
	await _picker(main, api, flow)
	await _rules_card(main, api, flow)
	await _result_board(main, api, flow)
	await _result_stamp(api, flow)
	await _their_run_left(main, api, flow)
	await _over_in_room(main, api, flow)
	await _other_pair(main, api, flow)
	await _over_asked(main, api, flow)
	_refused_leave()
	flow.open()
	await _frames(2)
	flow.close()
	await _frames(2)
	_check(not flow.is_open(), "close takes the lobby away")
	main.queue_free()
	api.queue_free()
	await process_frame
	_clear()
	print("AFTER YOU DUELS FLOW: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A duel that ends while this phone is in its room, or elsewhere: told once, the room told, and the room's exit and
## Watch replay land on the result.
func _over_in_room(main: FakeMain, api: FakeApi, flow: Node) -> void:
	const RESULT := "res://presentation/duels/duel_result_page.gd"
	const PAGE := "res://presentation/duels/duel_page.gd"
	var told: Array = []
	var listener := ExpiredGames.listener
	ExpiredGames.listener = func(kind: String, extra: Dictionary) -> void: told.append([kind, extra.get("line", "")])
	var room := "Q".repeat(22)
	var read := "GET /v1/duels/%s/%s" % [BOARD, DUEL]
	var now := int(Time.get_unix_time_from_system() * 1000.0)
	var made := func(own: Dictionary, status: String) -> Dictionary:
		var view := _view(own.merged({"room_id": room, "invite_code": "abcdefabcdefabcdefab"}), status)
		view.updated_ms = now
		if status == "decided": view.result = {"outcome": "lost", "reason": "left" if view.sides[0].left else "faster", "margin_ticks": null if view.sides[0].left else 30, "decided_ms": now}
		return view
	var lobby := func(view: Dictionary) -> void:
		api.replies["GET /v1/duels"] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [view]}}
		await flow.client().lobby()
	var answers := func(view: Dictionary) -> void: api.replies[read] = {"ok": true, "data": {"schema_version": 1, "duel": view}}
	flow.close()
	await _frames(2)
	_leave_room(main)
	main.relay_session.on = true
	await lobby.call(made.call({}, "running"))
	_check(flow.duel_going(), "a running duel keeps the live socket wanted")
	var open := FakeRoom.new()
	main.add_child(open)
	main.relay_child = open
	main.mode = "relay_online"
	answers.call(made.call({"left": true, "gave_up_by": 1}, "decided"))
	api.requests.clear()
	main.live_connection.duel_over.emit(DUEL)
	await _frames(4)
	_check(open.ended == [room], "the room stops waiting when the teammate gives up: %s" % [open.ended])
	_check(told == [["partner_gave_up", PlayerCopy.DUEL_PARTNER_GAVE_UP % "Maya"]], "and is told at once, by name: %s" % [told])
	_check(api.requests.size() == 1 and not flow.duel_going(), "from one read, and the socket is let go: %s" % [api.requests])
	await flow.hear_over(DUEL)
	_check(told.size() == 1, "a push after the hint says nothing twice")
	# The room then closes into the result.
	_leave_room(main)
	await flow.show_room_result(room)
	await _frames(4)
	_check(flow.is_open() and LazyScripts.is_a(flow.screen.overlay(), RESULT), "the room left behind is the duel's result")
	flow.close()
	await _frames(2)
	# Finished while the other pair still plays: the duel's page.
	await lobby.call(made.call({}, "running"))
	var waiting: Dictionary = made.call({"finished": true, "steps": 4}, "running")
	waiting.updated_ms = now + 1
	answers.call(waiting)
	await flow.show_room_result(room)
	await _frames(4)
	_check(LazyScripts.is_a(flow.screen.overlay(), PAGE), "a finished side waiting on the other pair shows the duel's page")
	# Watch replay for the pair's guest: the room by id, never the invite again.
	var decided: Dictionary = made.call({"finished": true, "steps": 4, "hosting": false}, "decided")
	decided.updated_ms = now + 2
	await lobby.call(decided)
	main.relay_lobby_flow.calls.clear()
	await flow._play(Client.valid_view(decided))
	_check(main.relay_lobby_flow.calls == [["open_lobby", Registry.FIRST_STEPS], ["open", room, {}]], "the guest's replay opens by room id: %s" % [main.relay_lobby_flow.calls])
	# A replay that cannot open goes back to the result, not to a duel in progress.
	_leave_room(main)
	flow.open()
	await _frames(2)
	main.relay_lobby_flow.refuse = ["network"]
	answers.call(decided)
	await flow._play(Client.valid_view(decided))
	await _frames(4)
	_check(flow.is_open() and LazyScripts.is_a(flow.screen.overlay(), RESULT), "a failed replay comes back to the result")
	flow.close()
	await _frames(2)
	ExpiredGames.listener = listener

## An open duel room asks about its own duel once when it opens and when the app comes back, kept lobby or not; a
## missed catch-up names the teammate; a failed read is asked again later, never at once.
func _over_asked(main: FakeMain, api: FakeApi, flow: Node) -> void:
	var told: Array = []
	var listener := ExpiredGames.listener
	ExpiredGames.listener = func(kind: String, extra: Dictionary) -> void: told.append(ExpiredGames.words(kind, extra).line)
	var room := "W".repeat(22)
	var now := int(Time.get_unix_time_from_system() * 1000.0)
	var made := func(duel_id: String, status: String) -> Dictionary:
		var own := {"room_id": room}
		if status == "decided": own.merge({"left": true, "gave_up_by": 1})
		var view := _view(own, status)
		view.duel_id = duel_id
		view.updated_ms = now
		if status == "decided": view.result = {"outcome": "lost", "reason": "left", "margin_ticks": null, "decided_ms": now}
		return view
	var lobby := func(view: Dictionary) -> void:
		api.replies["GET /v1/duels"] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [view]}}
	var named := PlayerCopy.DUEL_PARTNER_GAVE_UP % "Maya"
	# Nothing kept (a cold start, or a level just left), an open duel room, and a teammate who gave up.
	var arrive := func(duel_id: String) -> Node:
		flow.close()
		await _frames(2)
		Client._shared = null
		_leave_room(main)
		var open := FakeRoom.new()
		open.duel_room = room
		main.add_child(open)
		main.relay_child = open
		main.mode = "relay_online"
		lobby.call(made.call(duel_id, "decided"))
		told.clear()
		api.requests.clear()
		return open
	var open: Node = await arrive.call("1".repeat(32))
	var slept := Time.get_ticks_msec()
	flow.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	flow.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _frames(4)
	main.live_connection.missed_hints.emit(slept)
	await _frames(4)
	_check(open.ended == [room] and told == [named], "coming back, an open duel room learns the teammate gave up: %s %s" % [open.ended, told])
	_check(api.requests.size() == 1 and api.requests[0][1] == "/v1/duels", "from one request, the catch-up included: %s" % [api.requests])
	open = await arrive.call("2".repeat(32))
	main.live_connection.missed_hints.emit(Time.get_ticks_msec())
	await _frames(4)
	_check(open.ended == [room] and api.requests.size() == 1, "missed hints with nothing kept still ask for the open room: %s %s" % [open.ended, api.requests])
	# The catch-up on Home, with the duel kept as running: one toast, named.
	await arrive.call("3".repeat(32))
	_leave_room(main)
	lobby.call(made.call("3".repeat(32), "running"))
	await flow.client().lobby()
	lobby.call(made.call("3".repeat(32), "decided"))
	main.live_connection.missed_hints.emit(Time.get_ticks_msec())
	await _frames(4)
	_check(told == [named], "the missed catch-up names the teammate, once: %s" % [told])
	# A failed read: asked again after a wait, not at once.
	open = await arrive.call("4".repeat(32))
	api.replies["GET /v1/duels"] = {"ok": false, "code": "network"}
	await flow.hear_over("4".repeat(32))
	flow._tick(Time.get_ticks_msec())
	await _frames(4)
	_check(api.requests.size() == 1 and open.ended.is_empty(), "a failed read waits: %s" % [api.requests])
	lobby.call(made.call("4".repeat(32), "decided"))
	flow._tick(Time.get_ticks_msec() + 3_600_000)
	await _frames(4)
	_check(api.requests.size() == 2 and open.ended == [room], "and is then asked again: %s %s" % [api.requests, open.ended])
	open = await arrive.call("5".repeat(32))
	flow.call("room_opened")
	await _frames(4)
	_check(open.ended == [room] and api.requests.size() == 1, "opening a duel room asks about its duel: %s %s" % [open.ended, api.requests])
	_leave_room(main)
	ExpiredGames.listener = listener

## A room another screen's route could not leave still ends on its duel.
func _refused_leave() -> void:
	var room: Node = load("res://relay_preview.gd").new()
	var duel := FakeDuelRoom.new()
	var session := FakeDuelOnline.new()
	session.coordinator = duel
	room.online_session = session
	room.journey = duel
	room.mode = "save_error"
	_check(not room.leave() and room.finished_duel_room() == ROOM, "a refused leave keeps the room's way to its duel")
	room.free()

class FakeDuelRoom extends RefCounted:
	func duel_room() -> bool: return true
	func chapter_complete() -> bool: return true
	func snapshot() -> Dictionary: return {"room_id": ROOM}

class FakeDuelOnline extends RefCounted:
	var coordinator: RefCounted

## The lobby and an open duel read on their own at the slower pace, never in
## the background or while hidden, and once at once on coming back. The clock
## is driven by hand (_tick) with made-up times; real frames only let the
## stand-in requests answer.
func _polling(main: FakeMain, api: FakeApi, flow: Node) -> void:
	var lobby_path := "/v1/duels"
	var duel_path := "/v1/duels/%s/%s" % [BOARD, DUEL]
	var reads := func(path: String) -> int: return api.requests.filter(func(item: Array) -> bool: return item[0] == "GET" and item[1] == path).size()
	var running_lobby := {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [_view({})]}}
	api.replies["GET " + lobby_path] = running_lobby
	flow.close()
	await _frames(4)
	var before: int = reads.call(lobby_path)
	flow.open()
	flow.set_process(false)
	await _frames(3)
	_check(reads.call(lobby_path) == before + 1, "opening the lobby reads it at once: %d" % (reads.call(lobby_path) - before))
	var t := Time.get_ticks_msec() + 1000
	flow._tick(t + 30000)
	await _frames(3)
	_check(reads.call(lobby_path) == before + 1, "the lobby does not read again after 30 s")
	flow._tick(t + 61000)
	await _frames(3)
	_check(reads.call(lobby_path) == before + 2, "the lobby reads again after a minute while a duel runs")
	# In the background nothing reads; coming back reads once, however many signals arrive.
	flow._notification(NOTIFICATION_APPLICATION_PAUSED)
	flow._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	flow._tick(t + 200000)
	await _frames(3)
	_check(reads.call(lobby_path) == before + 2, "nothing reads while the app is in the background")
	flow._notification(NOTIFICATION_APPLICATION_RESUMED)
	flow._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await _frames(3)
	flow._tick(t + 200001)
	await _frames(3)
	_check(reads.call(lobby_path) == before + 3, "coming back reads the lobby once, at once: %d" % (reads.call(lobby_path) - before))
	# Hidden (the other pair's run playing over it): no read until it shows again.
	flow.screen.visible = false
	flow._tick(t + 300000)
	await _frames(3)
	_check(reads.call(lobby_path) == before + 3, "a hidden lobby does not read")
	flow.screen.visible = true
	flow._tick(t + 300001)
	await _frames(3)
	_check(reads.call(lobby_path) == before + 4, "the lobby reads once it shows again")
	# A failed read keeps the minute: no quicker retries.
	api.replies["GET " + lobby_path] = {"ok": false, "code": "connection_interrupted"}
	flow._tick(t + 361000)
	await _frames(3)
	for later: int in [366000, 376000, 391000]: flow._tick(t + later)
	await _frames(3)
	_check(reads.call(lobby_path) == before + 5, "a failed lobby read is not retried within the minute: %d" % (reads.call(lobby_path) - before))
	flow._tick(t + 421000)
	await _frames(3)
	_check(reads.call(lobby_path) == before + 6, "the lobby reads again a minute after a failed read")
	api.replies["GET " + lobby_path] = running_lobby
	# Nothing can change without this player: no timed read, but a page closing still reads at once.
	api.replies["GET " + lobby_path] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [_view({}, "decided")]}}
	flow._refresh()
	await _frames(3)
	flow._tick(t + 500000)
	await _frames(3)
	_check(reads.call(lobby_path) == before + 7, "a quiet lobby only reads when asked")
	api.replies["GET " + lobby_path] = running_lobby
	# Without hints an open duel reads once a minute; the lobby under it does not read on its own.
	api.replies["GET " + duel_path] = {"ok": true, "data": {"schema_version": 1, "duel": _view({})}}
	flow._open_duel(Client.valid_view(_view({})))
	await _frames(3)
	var lobby_reads: int = reads.call(lobby_path)
	var duel_reads: int = reads.call(duel_path)
	var at := t + 600000
	flow._tick(at)
	flow._tick(at + 59999)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads, "an open duel does not read before a minute")
	flow._tick(at + 60000)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads + 1 and reads.call(lobby_path) == lobby_reads, "an open duel reads after a minute, and the lobby under it does not")
	flow._notification(NOTIFICATION_APPLICATION_PAUSED)
	flow._tick(at + 100000)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads + 1, "an open duel does not read in the background")
	flow._notification(NOTIFICATION_APPLICATION_RESUMED)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads + 2 and reads.call(lobby_path) == lobby_reads, "coming back reads the open duel once, and not the lobby under it")
	api.replies["GET " + duel_path] = {"ok": false, "code": "connection_interrupted"}
	flow._tick(at + 160000)
	await _frames(3)
	for later: int in [165000, 205000]: flow._tick(at + later)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads + 3, "a failed duel read is not retried within a minute")
	flow._tick(at + 220000)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads + 4, "an open duel reads again a minute after a failed read")
	# A ghost race waiting for its check reads once a minute.
	var ghost := _view({"members": [ME, null], "finished": true, "check": "waiting"})
	ghost.kind = "ghost"
	ghost.ghost = {"source": "developer", "ticks": 900}
	ghost.sides[1] = null
	api.replies["GET " + duel_path] = {"ok": true, "data": {"schema_version": 1, "duel": ghost}}
	flow._open_duel(Client.valid_view(ghost))
	await _frames(3)
	duel_reads = reads.call(duel_path)
	at = t + 900000
	flow._tick(at)
	flow._tick(at + 30000)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads, "a ghost race waiting for its check does not read after 30 s")
	flow._tick(at + 60000)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads + 1, "a ghost race waiting for its check reads after a minute")
	lobby_reads = reads.call(lobby_path)
	flow.screen.overlay().close()
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 1, "closing the duel reads the lobby at once")
	flow.close()
	await _frames(2)

## Give up shows at once from the server's answer (board forfeit-finished A3 to A7): the coral
## Give up ends the duel for the pair at once: one tap sends one request, a read that went out before
## cannot bring the old duel back, and the answer's result shows. A teammate's give up reads as their
## line on the card and the result, and is told once. No running duel offers a solo Leave.
func _giving_up(api: FakeApi, flow: Node) -> void:
	var duel_path := "/v1/duels/%s/%s" % [BOARD, DUEL]
	var offer := {"give_up": {"mode": "ask"}}
	api.replies["GET /v1/duels"] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [_view(offer)]}}
	flow.open()
	flow.set_process(false)
	await _frames(3)
	var running := Client.valid_view(_view(offer))
	flow._open_duel(running)
	await _frames(3)
	var page: CanvasLayer = flow.screen.overlay()
	_check(page != null and page.find_child("DuelGiveUp", true, false) != null and page.find_child("DuelLeave", true, false) == null, "a running duel offers Give up, never Leave")
	var ended := _view({"left": true, "turn": null, "gave_up_by": 0}, "decided")
	ended.updated_ms = 10
	ended.result = {"outcome": "lost", "reason": "left"}
	api.replies["POST %s/give-up" % duel_path] = {"ok": true, "data": {"schema_version": 1, "duel": ended}}
	api.replies["GET " + duel_path] = {"ok": true, "data": {"schema_version": 1, "duel": ended}}
	page.give_up_requested.emit(running)
	# A second tap while the first is out sends nothing more.
	page.give_up_requested.emit(running)
	await _frames(3)
	var sent := api.requests.filter(func(item: Array) -> bool: return item[0] == "POST" and item[1] == duel_path + "/give-up")
	_check(sent.size() == 1 and sent[0][2] == {"schema_version": 1}, "Give up sends once, with no answer to give: %s" % [sent])
	_check(flow.screen.overlay() is ResultPage, "one pip's give up shows the duel's result at once")
	# A teammate's give up: the card and the result name them, and it is told once.
	var theirs := Client.valid_view(_view({"left": true, "turn": null, "gave_up_by": 1}, "decided"))
	theirs.result = {"outcome": "lost", "reason": "left"}
	_check(DuelModel.gave_up_by(theirs, 0, ME) == "partner" and DuelModel.gave_up_by(Client.valid_view(ended), 0, ME) == "you", "the pip who gave up is told apart")
	_check(DuelModel.result_line(theirs, func(_id: String) -> String: return "Maya", ME) == PlayerCopy.DUEL_PARTNER_GAVE_UP % "Maya", "the result names the teammate who gave up")
	var told: Array = []
	ExpiredGames.listener = func(kind: String, _extra: Dictionary) -> void: told.append(kind)
	var path := "user://test-gave-up-told.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	theirs.updated_ms = 0
	_check(ExpiredGames.tell_duel(ME, theirs, path) and not ExpiredGames.tell_duel(ME, theirs, path) and told == [ExpiredGames.PARTNER_GAVE_UP], "a teammate's give up is told once")
	var mine_view := Client.valid_view(ended)
	mine_view.updated_ms = 0
	_check(not ExpiredGames.tell_duel(ME, mine_view, path), "your own give up tells you nothing")
	ExpiredGames.listener = Callable()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	flow.close()
	await _frames(2)

## A challenge the server refuses with duel_already_open: the running duel
## opens, one still waiting for an answer shows on the lobby with a line, and
## with none found only the line shows, never the generic failure.
## At the room limit a challenge, an accept, a race and the queue say so before anything is sent, so no energy goes.
func _room_limit(main: FakeMain, api: FakeApi, flow: Node) -> void:
	var inbox := FakeInbox.new()
	main.room_hub_flow = FakeHub.new()
	main.room_hub_flow.inbox = inbox
	api.replies["GET /v1/duels"] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": []}}
	flow.open()
	flow.set_process(false)
	await _frames(3)
	flow._open_challenge()
	await _frames(3)
	var page: CanvasLayer = flow.screen.overlay()
	var control := Button.new()
	page.add_child(control)
	# [what the phone kept, whether the fresh read came, what it says, whether the challenge goes out].
	for case: Array in [[true, true, true, false], [true, true, false, true], [true, false, true, true], [false, true, true, true]]:
		inbox.kept = case[0]
		inbox.reads = case[1]
		inbox.fresh = case[2]
		main.toasts.clear()
		api.requests.clear()
		page.send_requested.emit(FINN, Registry.FIRST_STEPS, control)
		await _frames(6)
		var sent := api.requests.any(func(item: Array) -> bool: return item[1] == "/v1/duels/challenge")
		_check(sent == case[3] and main.toasts.has(PlayerCopy.ROOM_LIMIT_REACHED) != case[3], "the room limit before a challenge, %s: sent %s, %s" % [case, sent, main.toasts])
	inbox.kept = true
	inbox.reads = true
	inbox.fresh = true
	api.requests.clear()
	main.toasts.clear()
	flow._on_duel_action(Client.valid_view(_view({}, "challenged")), "accept", control)
	await _frames(6)
	_check(not api.requests.any(func(item: Array) -> bool: return item[0] == "POST") and main.toasts == [PlayerCopy.ROOM_LIMIT_REACHED], "an accept is held too: %s" % [main.toasts])
	main.room_hub_flow = null
	flow.close()
	await _frames(2)

func _already_open(main: FakeMain, api: FakeApi, flow: Node) -> void:
	api.replies["POST /v1/duels/challenge"] = {"ok": false, "status": 409, "code": "duel_already_open"}
	var lobby_with := func(duels: Array) -> Dictionary: return {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": duels}}
	for case: Array in [["running", true], ["challenged", false], ["", false]]:
		var duels: Array = [] if case[0] == "" else [_view({}, case[0])]
		# Newer than any copy of this duel the earlier steps kept.
		for view: Dictionary in duels: view.updated_ms = 100
		api.replies["GET /v1/duels"] = lobby_with.call(duels)
		flow.open()
		flow.set_process(false)
		await _frames(3)
		var page: CanvasLayer = FakePage.new()
		root.add_child(page)
		main.toasts.clear()
		await flow._challenge(page, FINN, Registry.FIRST_STEPS)
		await _frames(2)
		var overlay: CanvasLayer = flow.screen.overlay()
		var page_gone := not is_instance_valid(page)
		if case[1]:
			_check(page_gone and overlay is DuelPage and overlay.view.duel_id == DUEL and main.toasts.is_empty(), "a running duel with that pair opens instead")
		else:
			_check(main.toasts == [PlayerCopy.DUELS_ALREADY_OPEN], "the refusal says a duel is already open: %s" % [main.toasts])
			_check(overlay == null and page_gone == (case[0] == "challenged"), "a challenge waiting for an answer shows on the lobby; with none found the page stays")
		if is_instance_valid(page): page.close()
		flow.close()
		await _frames(2)
	api.replies.erase("POST /v1/duels/challenge")

## With a healthy socket to a server that sends duel hints, a hint reads only
## the screen it touches, once per burst, and the timed reads drop to the
## backup pace; a dropped socket brings back the old pace, and a socket that
## comes back reads once.
func _hinted(main: FakeMain, api: FakeApi, flow: Node) -> void:
	var lobby_path := "/v1/duels"
	var duel_path := "/v1/duels/%s/%s" % [BOARD, DUEL]
	var other := "e1e1e1e1e1e1e1e1e1e1e1e1e1e1e1e1"
	var reads := func(path: String) -> int: return api.requests.filter(func(item: Array) -> bool: return item[0] == "GET" and item[1] == path).size()
	var live: FakeLive = main.live_connection
	var running := _view({})
	running.updated_ms = 200
	var hinted_lobby := {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [running], "duel_hints_version": 1}}
	api.replies["GET " + lobby_path] = hinted_lobby
	api.replies["GET " + duel_path] = {"ok": true, "data": {"schema_version": 1, "duel": running, "duel_hints_version": 1}}
	live.good = true
	flow.open()
	flow.set_process(false)
	await _frames(3)
	# The first frame after the open read takes the pace its answer set (a read the older clocks still owed comes here).
	var at := Time.get_ticks_msec() + 4000000
	flow._tick(at)
	await _frames(3)
	var lobby_reads: int = reads.call(lobby_path)
	flow._tick(at + Clock.DUELS_LOBBY_INTERVAL_MS + 1000)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads, "with hints the lobby does not read every minute")
	for index in range(3): live.duels_changed.emit("", 300)
	flow._tick(at + 70000)
	await _frames(3)
	flow._tick(at + 70001)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 1, "hints arriving together read the lobby once: %d" % (reads.call(lobby_path) - lobby_reads))
	live.duels_changed.emit(DUEL, 200)
	flow._tick(at + 80000)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 1, "a hint for a duel the lobby already has as new reads nothing")
	# Each turn in a running duel sends a hint; its tile shows the dots, time and whose turn it is, so that duel alone reads, once per burst.
	var stepped := running.duplicate(true)
	stepped.updated_ms = 252
	stepped.sides[1].steps = 1
	api.replies["GET " + duel_path] = {"ok": true, "data": {"schema_version": 1, "duel": stepped, "duel_hints_version": 1}}
	var single_reads: int = reads.call(duel_path)
	for index in range(3): live.duels_changed.emit(DUEL, 250 + index)
	flow._tick(at + 85000)
	await _frames(3)
	flow._tick(at + 85001)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 1 and reads.call(duel_path) == single_reads + 1, "turn hints for a duel the lobby shows read that duel once, and not the lobby: %d, %d" % [reads.call(lobby_path) - lobby_reads - 1, reads.call(duel_path) - single_reads])
	var tile: Dictionary = flow.client().last_lobby().duels[0]
	_check(int(tile.updated_ms) == 252 and int(tile.sides[1].steps) == 1 and flow.screen._lobby.duels[0].updated_ms == 252, "the duel's newer copy goes into the lobby and its tile redraws")
	live.duels_changed.emit(DUEL, 252)
	flow._tick(at + 85002)
	await _frames(3)
	_check(reads.call(duel_path) == single_reads + 1, "a hint the patched tile already shows reads nothing")
	live.duels_changed.emit(other, 300)
	flow._tick(at + 90000)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 2, "a hint for a duel the lobby lacks reads the lobby")
	flow._tick(at + 90000 + Clock.DUELS_LOBBY_BACKUP_MS)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 3, "the lobby still reads at the backup pace")
	# The socket drops: the minute comes back at once.
	live.good = false
	var dropped := at + 100000 + Clock.DUELS_LOBBY_BACKUP_MS
	flow._tick(dropped)
	flow._tick(dropped + Clock.DUELS_LOBBY_INTERVAL_MS)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 4, "without the socket the lobby reads every minute again")
	# A socket that comes back reads once, unless a read begun since it dropped covers it.
	live.good = true
	live.missed_hints.emit(dropped)
	flow._tick(dropped + Clock.DUELS_LOBBY_INTERVAL_MS + 1)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 4, "a read begun after the socket dropped covers the hints it missed")
	live.missed_hints.emit(dropped + Clock.DUELS_LOBBY_INTERVAL_MS + 1)
	flow._tick(dropped + Clock.DUELS_LOBBY_INTERVAL_MS + 2)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 5, "a socket that comes back reads the lobby once")
	# An open duel: its hint reads it alone, other hints wait for the page to close.
	flow._open_duel(Client.valid_view(running))
	await _frames(3)
	lobby_reads = reads.call(lobby_path)
	var duel_reads: int = reads.call(duel_path)
	var later := dropped + 2 * Clock.DUELS_LOBBY_INTERVAL_MS
	flow._tick(later)
	flow._tick(later + Clock.DUEL_INTERVAL_MS)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads, "with hints an open duel does not read every 30 s")
	live.duels_changed.emit(DUEL, 150)
	live.duels_changed.emit(other, 400)
	live.duels_changed.emit("", 400)
	flow._tick(later + Clock.DUEL_INTERVAL_MS + 1)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads and reads.call(lobby_path) == lobby_reads, "an older hint for the open duel and hints for the lobby under it read nothing")
	# The other pair takes two turns: their hints read the open duel once, and its page shows the new steps.
	var turned := running.duplicate(true)
	turned.updated_ms = 501
	turned.sides[1].steps = 2
	turned.sides[1].ticks = 190
	api.replies["GET " + duel_path] = {"ok": true, "data": {"schema_version": 1, "duel": turned, "duel_hints_version": 1}}
	live.duels_changed.emit(DUEL, 500)
	live.duels_changed.emit(DUEL, 501)
	flow._tick(later + Clock.DUEL_INTERVAL_MS + 2)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads + 1 and reads.call(lobby_path) == lobby_reads, "hints for the open duel read it once, and not the lobby")
	var open_page: CanvasLayer = flow.screen.overlay()
	_check(open_page != null and int(open_page.view.sides[1].steps) == 2 and int(open_page.view.updated_ms) == 501, "a turn hint brings the other pair's new steps to the open duel")
	flow._tick(later + Clock.DUEL_INTERVAL_MS + 2 + Clock.DUEL_BACKUP_MS)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads + 2, "an open duel still reads at its backup pace")
	# A server rolled back to one without hints: its next answer brings back the old pace.
	var plain := running.duplicate(true)
	plain.updated_ms = 700
	api.replies["GET " + duel_path] = {"ok": true, "data": {"schema_version": 1, "duel": plain}}
	live.duels_changed.emit(DUEL, 700)
	var ending := later + Clock.DUEL_INTERVAL_MS + 3 + Clock.DUEL_BACKUP_MS
	flow._tick(ending)
	await _frames(3)
	# The next frame takes the pace that answer set.
	flow._tick(ending + 1)
	flow._tick(ending + 1 + Clock.DUEL_INTERVAL_MS)
	await _frames(3)
	_check(reads.call(duel_path) == duel_reads + 4, "a server that stopped sending hints brings back the 30 s pace at its next answer: %d" % (reads.call(duel_path) - duel_reads))
	live.good = false
	flow.close()
	await _frames(2)
	await _hint_reads(main, api, flow)

## Hints with the lobby in front: list changes read the lobby at most once per
## DUELS_LIST_HINT_GAP_MS; a duel that ended, or whose read failed, reads the
## lobby too; many duels waiting at once read the lobby instead; a duel read
## answered after a newer lobby keeps the newer copy; nothing reads in the
## background; without hints, five running duels read every two minutes.
func _hint_reads(main: FakeMain, api: FakeApi, flow: Node) -> void:
	var lobby_path := "/v1/duels"
	var reads := func(path: String) -> int: return api.requests.filter(func(item: Array) -> bool: return item[0] == "GET" and item[1] == path).size()
	var live: FakeLive = main.live_connection
	var ids := ["d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0", "e1e1e1e1e1e1e1e1e1e1e1e1e1e1e1e1", "f2f2f2f2f2f2f2f2f2f2f2f2f2f2f2f2", "a3a3a3a3a3a3a3a3a3a3a3a3a3a3a3a3", "b4b4b4b4b4b4b4b4b4b4b4b4b4b4b4b4"]
	var views: Array = []
	for id: String in ids:
		var view := _view({})
		view.duel_id = id
		view.updated_ms = 1000
		views.append(view)
	var path_of := func(index: int) -> String: return "/v1/duels/%s/%s" % [BOARD, ids[index]]
	for index in range(ids.size()): api.replies["GET " + path_of.call(index)] = {"ok": true, "data": {"schema_version": 1, "duel": views[index], "duel_hints_version": 1}}
	api.replies["GET " + lobby_path] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": views, "duel_hints_version": 1}}
	live.good = true
	flow.open()
	flow.set_process(false)
	await _frames(3)
	var at := Time.get_ticks_msec() + 9000000
	flow._tick(at)
	await _frames(3)
	# A read that begins at `at` for certain: the gap counts from it.
	flow._refresh()
	await _frames(3)
	var lobby_reads: int = reads.call(lobby_path)
	# A burst of list changes reads once, no sooner than the gap after the last read began.
	live.duels_changed.emit("", 1100)
	flow._tick(at + 1000)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads, "a list change right after a read waits for the gap")
	live.duels_changed.emit("c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5", 1100)
	flow._tick(at + Clock.DUELS_LIST_HINT_GAP_MS - 1)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads, "still waiting just before the gap")
	flow._tick(at + Clock.DUELS_LIST_HINT_GAP_MS)
	await _frames(3)
	flow._tick(at + Clock.DUELS_LIST_HINT_GAP_MS + 1)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 1, "list changes in one gap read the lobby once: %d" % (reads.call(lobby_path) - lobby_reads))
	# An own action still reads at once.
	flow._refresh()
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 2, "an own action reads the lobby at once, gap or not")
	lobby_reads += 2
	var t := at + 100000
	# A duel that ended: its read redraws the tile and asks for the lobby, spaced.
	var ended: Dictionary = views[0].duplicate(true)
	ended.status = "decided"
	ended.updated_ms = 1200
	ended.result = {"outcome": "won", "reason": "faster", "margin_ticks": 30, "decided_ms": 1200}
	api.replies["GET " + path_of.call(0)] = {"ok": true, "data": {"schema_version": 1, "duel": ended, "duel_hints_version": 1}}
	var ended_reads: int = reads.call(path_of.call(0))
	live.duels_changed.emit(ids[0], 1200)
	flow._tick(t)
	await _frames(3)
	_check(reads.call(path_of.call(0)) == ended_reads + 1 and flow.client().last_lobby().duels.any(func(view: Dictionary) -> bool: return view.duel_id == ids[0] and view.status == "decided"), "an ended duel's read puts its result on the lobby")
	flow._tick(t + 1)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 1, "an ended duel reads the lobby once after it: %d" % (reads.call(lobby_path) - lobby_reads))
	lobby_reads += 1
	# A duel the server no longer has: the lobby reads, spaced, and nothing retries the duel.
	api.replies["GET " + path_of.call(1)] = {"ok": false, "status": 404, "code": "duel_not_found"}
	live.duels_changed.emit(ids[1], 1300)
	t += 100000
	flow._tick(t)
	await _frames(3)
	flow._tick(t + 1)
	await _frames(3)
	flow._tick(t + 2)
	await _frames(3)
	_check(reads.call(path_of.call(1)) == 1 and reads.call(lobby_path) == lobby_reads + 1, "a duel read that fails reads the lobby once, and never again by itself: %d, %d" % [reads.call(path_of.call(1)), reads.call(lobby_path) - lobby_reads])
	lobby_reads += 1
	api.replies["GET " + path_of.call(1)] = {"ok": true, "data": {"schema_version": 1, "duel": views[1], "duel_hints_version": 1}}
	# Many duels at once (a burst of turns on every tile): the lobby once costs less than each duel's read.
	var singles := func() -> int:
		var count := 0
		for index in range(ids.size()): count += reads.call(path_of.call(index))
		return count
	var before_singles: int = singles.call()
	for index in range(2, 5): live.duels_changed.emit(ids[index], 1400)
	t += 100000
	flow._tick(t)
	await _frames(3)
	flow._tick(t + 1)
	await _frames(3)
	_check(singles.call() == before_singles and reads.call(lobby_path) == lobby_reads + 1, "three duels waiting on one chapter read the lobby once instead: %d, %d" % [singles.call() - before_singles, reads.call(lobby_path) - lobby_reads])
	lobby_reads += 1
	# A duel's read answered after a newer lobby keeps the newer copy.
	var older: Dictionary = views[2].duplicate(true)
	older.updated_ms = 1500
	var newer: Dictionary = views[2].duplicate(true)
	newer.updated_ms = 1600
	newer.sides[1].steps = 3
	api.replies["GET " + path_of.call(2)] = {"ok": true, "data": {"schema_version": 1, "duel": older, "duel_hints_version": 1}}
	api.delays["GET " + path_of.call(2)] = 8
	live.duels_changed.emit(ids[2], 1500)
	t += 100000
	flow._tick(t)
	await _frames(1)
	var fresh: Array = views.duplicate(true)
	fresh[2] = newer
	fresh[0] = ended
	api.replies["GET " + lobby_path] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": fresh, "duel_hints_version": 1}}
	flow._refresh()
	await _frames(12)
	var kept: Dictionary = flow.client().last_lobby().duels.filter(func(view: Dictionary) -> bool: return view.duel_id == ids[2])[0]
	_check(int(kept.updated_ms) == 1600 and int(kept.sides[1].steps) == 3, "a duel read that answers after a newer lobby read leaves the newer copy: %d" % int(kept.updated_ms))
	api.delays.erase("GET " + path_of.call(2))
	# In the background a hinted duel waits; coming back reads the lobby, which covers it.
	var paused_singles: int = singles.call()
	flow._notification(NOTIFICATION_APPLICATION_PAUSED)
	live.duels_changed.emit(ids[3], 1700)
	t += 100000
	flow._tick(t)
	await _frames(3)
	_check(singles.call() == paused_singles, "nothing reads a hinted duel in the background")
	var moved: Array = fresh.duplicate(true)
	moved[3].updated_ms = 1700
	api.replies["GET " + lobby_path] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": moved, "duel_hints_version": 1}}
	lobby_reads = reads.call(lobby_path)
	flow._notification(NOTIFICATION_APPLICATION_RESUMED)
	await _frames(3)
	flow._tick(t + 1)
	await _frames(3)
	flow._tick(t + 2)
	await _frames(3)
	# (The resume's own read runs on the real clock here, so a duel read may come first; services/duel_hint_reads.gd drops one the lobby caught up on.)
	var resumed: Dictionary = flow.client().last_lobby().duels.filter(func(view: Dictionary) -> bool: return view.duel_id == ids[3])[0]
	_check(reads.call(lobby_path) == lobby_reads + 1 and int(resumed.updated_ms) == 1700, "coming back reads the lobby once and shows the duel hinted while away: %d" % (reads.call(lobby_path) - lobby_reads))
	# Without hints: the minute pace, and two minutes with five or more running.
	var four: Array = views.slice(0, 4)
	_check(Flow.lobby_refresh_ms({"duels": four}) == Clock.DUELS_LOBBY_INTERVAL_MS and Flow.lobby_refresh_ms({"duels": views}) == Clock.DUELS_LOBBY_BUSY_INTERVAL_MS and Flow.lobby_refresh_ms({"duels": views}, true) == Clock.DUELS_LOBBY_BACKUP_MS, "five running duels read every two minutes without hints, four every minute")
	var ended_five: Array = views.duplicate(true)
	ended_five[0] = ended
	_check(Flow.lobby_refresh_ms({"duels": ended_five}) == Clock.DUELS_LOBBY_INTERVAL_MS, "only running duels count toward the slower pace")
	live.good = false
	var busy: Array = views.duplicate(true)
	for view: Dictionary in busy: view.updated_ms = 5000
	api.replies["GET " + lobby_path] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": busy}}
	flow._refresh()
	await _frames(3)
	# The read the minute pace still owed: from its answer on, the pace is two minutes.
	t += 100000
	flow._tick(t)
	await _frames(3)
	lobby_reads = reads.call(lobby_path)
	var slow_start := t
	flow._tick(slow_start + Clock.DUELS_LOBBY_INTERVAL_MS + 1)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads, "five running duels do not read after a minute")
	flow._tick(slow_start + Clock.DUELS_LOBBY_BUSY_INTERVAL_MS + 1)
	await _frames(3)
	_check(reads.call(lobby_path) == lobby_reads + 1, "five running duels read after two minutes: %d" % (reads.call(lobby_path) - lobby_reads))
	flow.close()
	await _frames(2)

## Play in every order, for either member of the pair, in a friend duel and a
## ghost race: the room opens or the duel comes back, never the room hub.
func _play_orders(main: FakeMain, api: FakeApi, flow: Node) -> void:
	var lobby: FakeLobby = main.relay_lobby_flow
	var duel_path := "GET /v1/duels/%s/%s" % [BOARD, DUEL]
	var shown := func() -> bool:
		var page: CanvasLayer = flow.screen.overlay() if flow.is_open() else null
		return page is DuelPage and page.view.duel_id == DUEL and main.mode == Flow.MODE_DUELS
	for kind: String in ["friend", "ghost"]:
		var made := func(own: Dictionary) -> Dictionary: return Client.valid_view(_server_view(kind, own))
		var hubs := main.hubs
		var entered := main.entered
		# The member whose turn is second taps Play before anyone opened the duel: they make the room (whoever opens first does).
		await _tap_play(main, flow, made.call({"turn": 1}))
		_check(lobby.calls.size() == 2 and lobby.calls[1][0] == "duel" and main.entered == entered + 1 and main.hubs == hubs, "%s: the second-turn member's Play makes the pair's room and opens it: %s" % [kind, lobby.calls])
		# The partner already made it: the second member joins and sees the room wait for the partner's turn.
		await _tap_play(main, flow, made.call({"turn": 1, "room_id": ROOM, "invite_code": "abcdefabcdefabcdefab", "hosting": false}))
		_check(lobby.calls == [["join", "abcdefabcdefabcdefab"]] and main.entered == entered + 2 and main.hubs == hubs, "%s: the room the partner made is joined: %s" % [kind, lobby.calls])
		# The first member opens after the second made the room, from a page read before it: the create is refused and the room joined.
		api.replies[duel_path] = {"ok": true, "data": {"schema_version": 1, "duel": _server_view(kind, {"room_id": ROOM, "invite_code": "fedcbafedcbafedcbafe", "hosting": false})}}
		await _tap_play(main, flow, made.call({"turn": 0}), ["duel_room_taken"])
		_check(lobby.calls.size() == 3 and lobby.calls[2] == ["join", "fedcbafedcbafedcbafe"] and main.entered == entered + 3 and main.hubs == hubs, "%s: a page from before the partner's room joins it: %s" % [kind, lobby.calls])
		# Both tapped at once and the partner's room is still on its way: another join a moment later.
		await _tap_play(main, flow, made.call({}), ["duel_room_taken", "invite_not_found", ""])
		var joins: Array = lobby.calls.filter(func(call: Array) -> bool: return call[0] == "join")
		_check(joins.size() == 2 and main.entered == entered + 4 and main.hubs == hubs, "%s: both at once, a room still on its way is joined on a second try: %s" % [kind, lobby.calls])
		# A refusal Play cannot go on from: the duel's page again, with the reason, never the hub.
		await _tap_play(main, flow, made.call({}), ["duel_not_running"])
		_check(shown.call() and "refused duel_not_running" in main.toasts and main.hubs == hubs, "%s: a refused room brings the duel back with its reason" % kind)
		# The partner's room is gone and making one here is refused too: still the duel.
		await _tap_play(main, flow, made.call({"room_id": ROOM, "invite_code": "abcdefabcdefabcdefab", "hosting": false}), ["invite_not_found", "room_limit_reached"])
		_check(shown.call() and "refused room_limit_reached" in main.toasts and main.hubs == hubs, "%s: a fallback that fails brings the duel back too" % kind)
		# The lobby check stops without a word: the duel again.
		lobby.lobby_ok = false
		await _tap_play(main, flow, made.call({}))
		lobby.lobby_ok = true
		_check(shown.call() and main.hubs == hubs, "%s: a room step that stops quietly brings the duel back" % kind)
		# Back on the progress card while the room is made: the duel at once; the late answer opens nothing.
		lobby.frames = 4
		_leave_room(main)
		flow._play(made.call({}))
		await _frames(1)
		main._return_to_room_hub("")
		_check(shown.call() and main.hubs == hubs, "%s: Back while the room is made brings the duel back" % kind)
		await _frames(8)
		lobby.frames = 0
		_check(shown.call() and main.entered == entered + 4 and main.hubs == hubs, "%s: the step Back left opens no room afterwards" % kind)
		# Two taps: the second does nothing while the first opens the room.
		lobby.calls.clear()
		lobby.frames = 3
		_leave_room(main)
		var view: Dictionary = made.call({})
		flow._play(view)
		flow._play(view)
		await _frames(8)
		lobby.frames = 0
		_check(lobby.calls.size() == 2 and main.entered == entered + 5, "%s: a second tap while the room opens does nothing: %s" % [kind, lobby.calls])
		# The answer to this duel's create was lost: Play sends that same create again.
		main.relay_session.pending = {"path": "/v2/rooms", "body": {"duel": {"duel_id": DUEL, "board": BOARD}}}
		await _tap_play(main, flow, made.call({}))
		main.relay_session.pending = {}
		_check(lobby.calls.size() == 2 and lobby.calls[1][0] == "retry" and main.entered == entered + 6, "%s: a create whose answer was lost is sent again: %s" % [kind, lobby.calls])
		# Leaving the room afterwards goes to the hub as any room does.
		_leave_room(main)
		main._return_to_room_hub("")
		_check(main.hubs == hubs + 1, "%s: leaving a duel's room goes to the room hub as before" % kind)
		await _more_orders(main, api, flow, made)
		main.mode = "home"
	# Duels switched off while a room was being made: Home, not the hub.
	var hubs_before := main.hubs
	if not flow.is_open(): flow.open()
	await _frames(2)
	lobby.calls.clear()
	lobby.refuse = ["duels_disabled"]
	main.relay_session.on = false
	await flow._play(Client.valid_view(_view({})))
	main.relay_session.on = true
	await _frames(2)
	_check(not flow.is_open() and main.hubs == hubs_before and main.ui.visible, "duels switched off meanwhile: back to Home, never the hub")

## The orders the critic found: a lost create with the partner's room made
## meanwhile, a partner's room that never arrives, another room's saved
## request, and another screen or player taking over mid-step.
func _more_orders(main: FakeMain, api: FakeApi, flow: Node, made: Callable) -> void:
	var lobby: FakeLobby = main.relay_lobby_flow
	var kind: String = made.call({}).kind
	var shown := func() -> bool:
		var page: CanvasLayer = flow.screen.overlay() if flow.is_open() else null
		return page is DuelPage and page.view.duel_id == DUEL and main.mode == Flow.MODE_DUELS
	var hubs := main.hubs
	var entered := main.entered
	# This duel's create lost its answer and the partner made the room meanwhile: the same create goes first, is refused as taken, and the partner's room is joined.
	main.relay_session.pending = {"path": "/v2/rooms", "body": {"duel": {"duel_id": DUEL, "board": BOARD}}}
	await _tap_play(main, flow, made.call({"room_id": ROOM, "invite_code": "abcdefabcdefabcdefab", "hosting": false}), ["duel_room_taken"])
	main.relay_session.pending = {}
	_check(lobby.calls.size() == 3 and lobby.calls[1][0] == "retry" and lobby.calls[2] == ["join", "fedcbafedcbafedcbafe"] and main.entered == entered + 1 and main.hubs == hubs, "%s: a lost create goes again before the partner's room is joined: %s" % [kind, lobby.calls])
	# The partner's room never arrives: three joins, then the duel with the reason.
	await _tap_play(main, flow, made.call({}), ["duel_room_taken", "invite_not_found", "invite_not_found", "invite_not_found"])
	var joins: Array = lobby.calls.filter(func(call: Array) -> bool: return call[0] == "join")
	_check(joins.size() == Flow.JOIN_TRIES and shown.call() and "refused invite_not_found" in main.toasts and main.hubs == hubs, "%s: a partner's room that never arrives brings the duel back after %d joins: %s" % [kind, Flow.JOIN_TRIES, lobby.calls])
	# Another room's saved create or join holds every room step: the hub's card for it, as for any room.
	main.relay_session.pending = {"path": "/v2/rooms/join", "body": {"invite_code": "fedcbafedcbafedcbafe"}}
	await _tap_play(main, flow, made.call({}))
	main.relay_session.pending = {}
	_check(lobby.calls.is_empty() and main.hubs == hubs + 1 and main.hub_notices.back() == PlayerCopy.RELAY_ONLINE_SESSION_8C3AC7311985 and not flow.is_open(), "%s: another room's saved request goes to the hub's card for it" % kind)
	# Another screen (a notification) takes over mid-step: the duel never comes back over it, and that screen's own hub return goes on.
	for change: String in ["screen", "player"]:
		hubs = main.hubs
		_leave_room(main)
		if not flow.is_open(): flow.open()
		await _frames(2)
		lobby.frames = 4
		lobby.refuse = ["duel_not_running"]
		flow._play(made.call({}))
		await _frames(1)
		if change == "screen": main.mode = "friends"
		else: api.player_id = FINN
		await _frames(8)
		api.player_id = ME
		lobby.frames = 0
		lobby.refuse = []
		_check(not flow.is_open() and main.hubs == hubs + 1, "%s: a %s that changes mid-step gets no duel back over it" % [kind, change])
		main._return_to_room_hub("")
		_check(main.hubs == hubs + 2, "%s: after a %s change, a later hub return is never held for the duel" % [kind, change])
	main.mode = "home"

## Opens `view`'s page over the lobby and taps Play, the room steps answering `refuse` in order.
func _tap_play(main: FakeMain, flow: Node, view: Dictionary, refuse: Array = []) -> void:
	var lobby: FakeLobby = main.relay_lobby_flow
	_leave_room(main)
	lobby.calls.clear()
	main.toasts.clear()
	if not flow.is_open(): flow.open()
	await _frames(2)
	flow._open_duel(view)
	await _frames(1)
	lobby.refuse = refuse.duplicate()
	await flow._play(view)
	await _frames(2)
	lobby.refuse = []

## The room entered last is left, as Duels only opens with no room up.
func _leave_room(main: FakeMain) -> void:
	if is_instance_valid(main.relay_child): main.relay_child.free()
	main.relay_child = null

## The top 10 picker over Race a recorded run: the board's rows with Race,
## a run that left the board before the tap, and the pair's race limit.
func _picker(main: FakeMain, api: FakeApi, flow: Node) -> void:
	var board_path := "GET /v1/leaderboards/" + BOARD
	var row := func(rank: int, entry: String, ticks: int) -> Dictionary: return {"rank": rank, "entry_id": entry.repeat(32), "ticks": ticks, "gold_leaf": rank == 1, "names": ["Lee", "Sam"]}
	api.replies[board_path] = {"ok": true, "data": {"schema_version": 1, "board": BOARD, "top": [row.call(1, "a", 1400), row.call(2, "b", 1500)], "checking": []}}
	flow.open()
	await _frames(2)
	flow._open_ghosts()
	await _frames(4)
	var page: CanvasLayer = flow.screen.overlay()
	_check(page is GhostPage, "Race a recorded run opens")
	if not page is GhostPage: return
	var reads := func() -> int: return api.requests.filter(func(item: Array) -> bool: return "GET " + item[1] == board_path).size()
	var before: int = reads.call()
	await flow._open_picker(page, Registry.FIRST_STEPS, null)
	var picker: Node = page.root.find_child("RacePicker", true, false)
	_check(picker != null and reads.call() == before + 1, "the leaderboard button opens the chapter's top 10, read once")
	if picker == null: return
	var races: Array = picker.find_children("LeaderboardRace", "Button", true, false)
	_check(races.size() == 2 and races.all(func(button: Button) -> bool: return not button.disabled), "each top 10 row has its own Race: %d" % races.size())
	var line: Label = picker.modal.find_child("RacePickerLine", true, false)
	_check(line != null and line.text == PlayerCopy.RACE_PICK_WITH % "Maya", "the sheet names the partner you race with")
	_check((picker.modal.find_child("ModalHeadingIcon", true, false) as TextureRect).texture == Icons.LEADERBOARD, "with the shared leaderboard podium beside the chapter")
	# The second run left the board between the read and the tap.
	api.replies["POST /v1/duels/ghost"] = {"ok": false, "status": 404, "code": "ghost_not_found"}
	api.replies[board_path] = {"ok": true, "data": {"schema_version": 1, "board": BOARD, "top": [row.call(1, "a", 1400)], "checking": []}}
	before = reads.call()
	(races[1] as Button).pressed.emit()
	await _frames(10)
	_check(main.toasts.back() == PlayerCopy.RACE_PICK_LEFT and reads.call() == before + 1, "a run that left the top 10 says so and the board is read again: %s" % main.toasts.back())
	_check(is_instance_valid(picker) and picker.find_children("LeaderboardRace", "Button", true, false).size() == 1, "the picker shows the board as it is now")
	# Two races and a friend duel going fill a shared limit of three: every Race greys before a tap, under the lobby's limit line.
	var kept_lobby: Dictionary = api.replies["GET /v1/duels"]
	var going: Array = []
	for index in range(3):
		var race := _server_view("ghost" if index < 2 else "friend", {})
		race.duel_id = str(index).repeat(32)
		going.append(race)
	var lobby := {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": going, "limits": {"friend": 3, "ghost": 3}}
	api.replies["GET /v1/duels"] = {"ok": true, "data": lobby}
	await flow.client().lobby()
	_check(flow.client().at_limit(), "ghost races and friend duels count together against one limit")
	await flow._fill_picker(page, picker, Registry.FIRST_STEPS, false)
	var greyed: Array = picker.find_children("LeaderboardRace", "Button", true, false)
	_check(not greyed.is_empty() and greyed.all(func(button: Button) -> bool: return button.disabled) and picker.find_child("RacePickerLimit", true, false) != null, "at the limit every Race greys under the limit line")
	var one_done: Dictionary = lobby.duplicate(true)
	one_done.duels[0].sides[0].finished = true
	_check(Client.duels_going(Client.valid_lobby(one_done)) == 2, "a race whose own side finished no longer counts, as on the server")
	# Opened at the limit, the picker reads the lobby once first: an old lobby never greys rows the server would race.
	var lobby_reads := func() -> int: return api.requests.filter(func(item: Array) -> bool: return item[0] == "GET" and item[1] == "/v1/duels").size()
	api.replies["GET /v1/duels"] = kept_lobby
	page.go_back()
	await _frames(2)
	var asked_lobby: int = lobby_reads.call()
	await flow._open_picker(page, Registry.FIRST_STEPS, null)
	picker = page.root.find_child("RacePicker", true, false)
	_check(lobby_reads.call() == asked_lobby + 1 and not flow.client().at_limit() and picker != null and picker.find_children("LeaderboardRace", "Button", true, false).all(func(button: Button) -> bool: return not button.disabled), "a picker opened at the limit reads the lobby once and races what the server allows")
	# The server says the limit is reached after all: the toast, and the rows grey.
	api.replies["POST /v1/duels/ghost"] = {"ok": false, "status": 409, "code": "duel_limit_reached"}
	(picker.find_children("LeaderboardRace", "Button", true, false)[0] as Button).pressed.emit()
	await _frames(10)
	_check(main.toasts.back() == PlayerCopy.DUELS_LIMIT % Client.DUEL_LIMIT and picker.find_children("LeaderboardRace", "Button", true, false).all(func(button: Button) -> bool: return button.disabled), "a race refused at the limit says so and greys every row")
	api.replies.erase("POST /v1/duels/ghost")
	# Closed while its board read is out: nothing writes to the gone sheet.
	page.go_back()
	await _frames(2)
	var watch: LogWatch = LogWatch.start(["previously freed", "Invalid"])
	api.delays[board_path] = 6
	flow._open_picker(page, Registry.FIRST_STEPS, null)
	await _frames(1)
	api.replies[board_path] = {"ok": true, "data": {"schema_version": 1, "board": BOARD, "top": [row.call(1, "a", 1400)], "checking": []}}
	page.go_back()
	await _frames(10)
	_check(watch.count("previously freed") == 0 and watch.count("Invalid") == 0 and page.alive(), "a picker closed while its board loads is left alone")
	watch.stop()
	api.delays.erase(board_path)
	# Back closes the sheet first, then the page.
	await flow._open_picker(page, Registry.FIRST_STEPS, null)
	page.go_back()
	await _frames(2)
	_check(is_instance_valid(page) and page.alive() and page.root.find_child("RacePicker", true, false) == null, "Back closes the picker and leaves Race a recorded run open")
	page.close()
	flow.close()
	await _frames(2)

## The community rules card before anything public: the first lobby read after Duels opens (once a
## launch) and a party invite just accepted, only while public duels are open, the switch is on and
## the lobby says the rules are not accepted. A partner without them greys Post duel with the reason.
func _rules_card(main: FakeMain, api: FakeApi, flow: Node) -> void:
	var safety := FakeSafety.new()
	main.relay_session.safety = safety
	main.relay_session.public_on = true
	var party := {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}
	var lobby := func(rules: bool, partner_rules: Variant, on := true) -> Dictionary:
		return {"ok": true, "data": {"schema_version": 1, "party": party, "duels": [],
			"public": {"version": 1, "on": on, "partner_on": true, "paused": false, "running": 0, "rules": rules, "partner_rules": partner_rules}}}
	var card := func() -> bool: return flow.is_open() and flow.screen.find_child("PublicFirstTime", true, false) != null
	var reopen := func() -> void:
		if flow.is_open(): flow.close()
		await _frames(2)
		flow.open()
		await _frames(8)
	PublicFlow._rules_asked = false
	# Switched off (a child's phone): never asked.
	api.replies["GET /v1/duels"] = lobby.call(false, true, false)
	await reopen.call()
	_check(not card.call() and safety.checks == 0, "a player who switched public duels off is never asked for the rules")
	# Accepted: nothing asked, nothing checked.
	api.replies["GET /v1/duels"] = lobby.call(true, true)
	await reopen.call()
	_check(not card.call() and safety.checks == 0, "a player whose lobby says the rules are accepted is not asked")
	# The lobby lost its copy but the server holds the acceptance: sent again, no card.
	api.replies["GET /v1/duels"] = lobby.call(false, true)
	safety.server_accepts = true
	await reopen.call()
	_check(not card.call() and safety.checks == 1 and safety.accepts == 1, "an acceptance the server holds is sent again for the lobby's copy, with no card")
	# Not accepted: the card on opening Duels, once a launch.
	safety.server_accepts = false
	await reopen.call()
	_check(card.call(), "opening Duels without the rules shows the rules card first")
	await reopen.call()
	_check(not card.call(), "opening Duels again the same launch asks no more")
	# A party invite just accepted asks again, after the accept went through.
	api.replies["POST /v1/duels/party/accept"] = lobby.call(false, null)
	flow._open_party()
	await _frames(4)
	var accepted: CanvasLayer = flow.screen.overlay()
	await flow._party(accepted, "accept", MAYA)
	await _frames(4)
	_check(api.requests.any(func(item: Array) -> bool: return item[1] == "/v1/duels/party/accept") and accepted.find_child("PublicFirstTime", true, false) != null, "a party invite accepted shows the rules card after it")
	# A full party (two) invites nobody and says yes to nobody until it is left: the toast, nothing sent (backend party_full says the same).
	accepted.show_party({"partner": MAYA, "intact": true, "invites_in": [FINN], "invite_out": null})
	var sent_before: int = api.requests.size()
	main.toasts.clear()
	for action: String in ["invite", "accept"]: accepted.party_action.emit(action, FINN, null)
	_check(api.requests.size() == sent_before and main.toasts == [PlayerCopy.DUELS_PARTY_FULL, PlayerCopy.DUELS_PARTY_FULL] and PlayerCopy.DUELS_PARTY_FULL == "Your party is full. Leave it to invite someone else.", "a full party's invite and say yes each toast and send nothing: %s" % [main.toasts])
	accepted.show_party({"partner": null, "intact": false, "invites_in": [FINN], "invite_out": null})
	_check(not (accepted.get_script().is_full(accepted.party)), "a party with no partner is not full")
	accepted.close()
	await _frames(2)
	flow.close()
	await _frames(2)
	# The rules card (rules page board A), never the photo rules screen: a reply this phone could not read still
	# shows it; Read the rules opens the full page; Accept and join asks afresh and accepts in one tap, held meanwhile.
	flow.open()
	await _frames(6)
	safety.unreadable = true
	safety.server_accepts = false
	var before := [safety.checks, safety.accepts]
	var turned := [null]
	var asking := func() -> void: turned[0] = await flow.public().turn_on(false)
	asking.call()
	await _frames(4)
	var entry: Control = flow.screen.find_child("PublicRulesEntry", true, false) if flow.is_open() else null
	_check(entry != null and main.find_children("*", "CanvasLayer", true, false).all(func(layer: Node) -> bool: return not layer.has_method("_render_card")), "a safety reply that could not be read opens the rules card, not the photo rules screen")
	(entry.find_child("PublicRulesRead", true, false) as Button).pressed.emit()
	_check(safety.opened == ["/community-rules"] and is_instance_valid(entry), "Read the rules opens the full rules and keeps the card")
	safety.unreadable = false
	var go := entry.find_child("PublicRulesAccept", true, false) as Button
	go.pressed.emit()
	await _frames(0)
	_check(go.disabled and go.text == PlayerCopy.RULES_CHECKING and (entry.find_child("PublicRulesRead", true, false) as Button).disabled, "Accept and join holds the card, both greyed, while it checks")
	await _frames(6)
	_check(not is_instance_valid(entry) and turned[0] == true and safety.checks == before[0] + 2 and safety.accepts == before[1] + 1, "one tap asks the rules afresh, accepts them and goes on")
	flow.close()
	await _frames(2)
	main.relay_session.public_on = false
	main.relay_session.safety = null
	PublicFlow._rules_asked = false

## A duel as the server answers it, with this phone's side as `own` says.
func _server_view(kind: String, own: Dictionary) -> Dictionary:
	var view := _view(own)
	if kind == "ghost":
		view.kind = "ghost"
		view.sides[1] = null
		view.ghost = {"source": "developer", "entry_id": null, "rank": null, "ticks": 588, "names": null}
	return view

func _frames(count: int) -> void:
	for index in range(count): await process_frame

func _clear() -> void:
	for candidate: String in [Client.SAVE_PATH, Client.SAVE_PATH + ".tmp", Client.SAVE_PATH + ".bak", ExpiredGames.PATH, ExpiredGames.PATH + ".bak"]:
		if FileAccess.file_exists(candidate): DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))

## The other pair gives up: this pair has won, is told at once and stops playing. And a duel's room before the partner
## joins: their name and how they talk come from the duel.
func _other_pair(main: FakeMain, api: FakeApi, flow: Node) -> void:
	var told: Array = []
	var listener := ExpiredGames.listener
	ExpiredGames.listener = func(kind: String, extra: Dictionary) -> void: told.append([kind, extra.get("line", "")])
	var room := "O".repeat(22)
	var read := "GET /v1/duels/%s/%s" % [BOARD, DUEL]
	var now := int(Time.get_unix_time_from_system() * 1000.0) + 5000
	var made := func(own: Dictionary, status: String) -> Dictionary:
		var view := _view(own.merged({"room_id": room, "invite_code": "abcdefabcdefabcdefab"}), status)
		view.updated_ms = now
		return view
	var lobby := func(view: Dictionary) -> void:
		api.replies["GET /v1/duels"] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null, "partner_personality": "calm"}, "duels": [view]}}
		await flow.client().lobby()
	var answers := func(view: Dictionary) -> void: api.replies[read] = {"ok": true, "data": {"schema_version": 1, "duel": view}}
	flow.close()
	await _frames(2)
	# The other pair gives up: this pair has won, is told at once, and stops playing.
	await _frames(2)
	_leave_room(main)
	await lobby.call(made.call({}, "running"))
	var winner := FakeRoom.new()
	main.add_child(winner)
	main.relay_child = winner
	main.mode = "relay_online"
	var theirs: Dictionary = made.call({}, "decided")
	theirs.sides[1].merge({"left": true, "gave_up_by": 0}, true)
	theirs.result = {"outcome": "won", "reason": "left", "margin_ticks": null, "decided_ms": now}
	answers.call(theirs)
	told.clear()
	main.live_connection.duel_over.emit(DUEL)
	await _frames(4)
	var line := DuelModel.result_line(Client.valid_view(theirs), flow._name_of, ME)
	_check(winner.ended == [room] and told == [["other_gave_up", line]], "the winners' room stops and they are told: %s %s" % [winner.ended, told])
	await flow.hear_over(DUEL)
	await lobby.call(theirs)
	_check(told.size() == 1, "once, however often it is heard")
	# Watch replay asks the room to start its replays; a plain open does not.
	flow._opening = Client.valid_view(theirs)
	flow._watching = true
	winner.duel_room = room
	flow.room_opened()
	flow._watching = false
	flow.room_opened()
	_check(winner.watched == [bool(theirs.sides[0].finished)], "Watch replay starts them: %s" % [winner.watched])
	flow._opening = {}
	# After a restart no lobby is kept: a duel's room still listed as going asks for one, once.
	_leave_room(main)
	flow.client()._lobby = {}
	api.requests.clear()
	flow.hear_listed([{"room_id": "N".repeat(22), "status": "your_turn"}, {"room_id": room, "status": "completed"}])
	await _frames(2)
	_check(api.requests.is_empty(), "no duel room still going, no read: %s" % [api.requests])
	flow.hear_listed([{"room_id": room, "status": "your_turn"}])
	await _frames(4)
	flow.hear_listed([{"room_id": room, "status": "your_turn"}])
	await _frames(2)
	_check(api.requests.size() == 1 and api.requests[0].slice(0, 2) == ["GET", "/v1/duels"], "a restarted app hears of the end from the room list: %s" % [api.requests])
	_leave_room(main)
	var quiet_view: Dictionary = made.call({}, "running")
	quiet_view.updated_ms = now + 10
	await lobby.call(quiet_view)
	var preview: Node = load("res://relay_preview.gd").new()
	var quiet := QuietRoom.new()
	quiet.value = {"room_id": room, "player_slot": "p0", "host_id": ME, "guest_id": null}
	preview.journey = quiet
	preview.online_session = QuietSession.new()
	preview.nickname_store = Nicknames.new()
	_check(preview._waiting_partner_name(quiet.value) == "Maya", "a duel's room names the partner before they join: '%s'" % preview._waiting_partner_name(quiet.value))
	_check(preview._partner_personality() == "calm", "and they talk as the duel said: %s" % [preview._partner_personality()])
	quiet.partner_personality = "grumbly"
	_check(preview._partner_personality() == "grumbly", "the room's own word comes first")
	var other := {"room_id": "Z".repeat(22), "player_slot": "p0", "host_id": ME, "guest_id": null}
	_check(preview._waiting_partner_name(other) == "", "a room of no duel still names nobody")
	# The party changed since (leaving it ends no duel): the room still names its own duel's member.
	quiet.partner_personality = null
	api.replies["GET /v1/duels"] = {"ok": true, "data": {"schema_version": 1, "party": {"partner": FINN, "intact": true, "invites_in": [], "invite_out": null, "partner_personality": "grumbly"}, "duels": [quiet_view]}}
	await flow.client().lobby()
	_check(preview._waiting_partner_name(quiet.value) == "Maya" and preview._partner_personality() == null, "after a party change: '%s' %s" % [preview._waiting_partner_name(quiet.value), preview._partner_personality()])
	preview.free()
	# A lobby read that keeps failing: later list reads add none to the retry pacing.
	flow.client()._lobby = {}
	api.replies.erase("GET /v1/duels")
	api.requests.clear()
	var listed := [{"room_id": room, "status": "your_turn"}]
	flow.hear_listed(listed)
	await _frames(3)
	flow.hear_listed(listed)
	await _frames(3)
	_check(api.requests.size() == 1, "one read while its retry is owed: %s" % [api.requests])
	flow._over_due = 0
	flow._retry_over(Time.get_ticks_msec())
	await _frames(3)
	flow.hear_listed(listed)
	await _frames(3)
	_check(api.requests.size() == 2, "the retry is the owed one, and a list read adds none: %s" % [api.requests])
	flow._over_owed = false
	flow._over_tries = 0
	await _toasts_and_results(main, api, flow, made, lobby, answers)
	ExpiredGames.listener = listener

## A result page says a give-up itself, so that toast is taken back or never posted; and the toast's New duel button,
## with Duels up, closes what is over the lobby and starts a duel.
func _toasts_and_results(main: FakeMain, api: FakeApi, flow: Node, made: Callable, lobby: Callable, answers: Callable) -> void:
	var toast := Toast.new()
	main.add_child(toast)
	main.toast = toast
	ExpiredGames.listener = func(kind: String, extra: Dictionary) -> void:
		var words := ExpiredGames.words(kind, extra)
		toast.post(words.line, null, words.go, func() -> void: pass, Callable(), Callable(), "", str(extra.get("about", "")))
	var won := func(duel_id: String) -> Dictionary:
		var view: Dictionary = made.call({}, "decided")
		view.duel_id = duel_id
		view.sides[1].merge({"left": true, "gave_up_by": 0}, true)
		view.result = {"outcome": "won", "reason": "left", "margin_ticks": null}
		return view
	api.replies.erase("GET /v1/duels/%s/%s" % [BOARD, DUEL])
	flow.open()
	await _frames(4)
	await lobby.call(won.call("a".repeat(32)))
	_check(toast.showing(), "on the lobby the other pair's give-up is told")
	flow._open_result(Client.valid_view(won.call("a".repeat(32))))
	await _frames(3)
	_check(not toast.showing() and toast.waiting_lines().is_empty(), "its result takes the toast back")
	flow.screen.overlay().close()
	await _frames(3)
	flow._open_result(Client.valid_view(won.call("b".repeat(32))))
	await _frames(3)
	await lobby.call(won.call("b".repeat(32)))
	_check(not toast.showing() and toast.waiting_lines().is_empty(), "with the result up it is never posted: %s" % toast.text)
	flow.start_new()
	await _frames(3)
	_check(LazyScripts.is_a(flow.screen.overlay(), Flow.CHALLENGE_PAGE_PATH), "New duel over a result: %s" % [flow.screen.overlay()])
	flow.screen.overlay().close()
	await _frames(3)
	flow.start_new()
	await _frames(3)
	_check(LazyScripts.is_a(flow.screen.overlay(), Flow.CHALLENGE_PAGE_PATH), "New duel on the bare lobby")
	flow.close()
	await _frames(2)
	toast.dismiss()
	main.toast = null
	toast.queue_free()
