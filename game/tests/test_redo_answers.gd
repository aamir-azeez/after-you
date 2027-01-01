extends SceneTree
## The asker's side of a redo (presentation/redo_flow.gd note_answers): the friend keeps their turn
## (a pop-up, or a toast while the turn plays, and the turn goes on) or agrees (this turn ends at once
## and a pop-up says the friend is playing theirs again). Each answer shows once. Deterministic: a stub
## redo client and a stub room page, no network and no timers.
const RedoFlow = preload("res://presentation/redo_flow.gd")
const RedoClient = preload("res://services/redo_client.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const ME := "GGGGGGGGGGGGGGGGGGGGGG"
const FRIEND := "HHHHHHHHHHHHHHHHHHHHHH"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"

class StubRedo:
	extends RefCounted
	var own: Dictionary = {}
	var last_code := ""
	var busy := false
	var over: Dictionary = {}
	func own_request() -> Dictionary: return own.duplicate(true)
	func start_over() -> Dictionary: return over.duplicate(true)
	func start_over_role() -> String: return "" if over.is_empty() else "asker"
	func can_cancel_start_over() -> bool: return over.get("status") == "pending"
	func view() -> Dictionary: return {"request": own} if not own.is_empty() else {}
	## Every answering tap is refused with this reason.
	var last_error := ""
	func can_accept() -> bool: return true
	func can_answer_start_over() -> bool: return true
	func accept() -> bool: return false
	func decline() -> bool: return false
	func accept_start_over() -> bool: return false
	func decline_start_over() -> bool: return false
class StubSession:
	extends RefCounted
	var redo := StubRedo.new()
	func redo_client() -> RefCounted: return redo
	func busy() -> bool: return false
	func redo_extras_supported() -> bool: return true
class StubJourney:
	extends RefCounted
	var room := {"room_id": ROOM, "revision": 2, "branch": 0}
	func snapshot() -> Dictionary: return room.duplicate(true)
	var mine := true
	func my_turn() -> bool: return mine
	func pending() -> Dictionary: return {}
class StubControls:
	extends Node
	var ui := Control.new()
class StubPage:
	extends Node
	var online_session := StubSession.new()
	var journey := StubJourney.new()
	var controls := StubControls.new()
	var running := false
	var mode := "ready"
	var left := 0
	var backgrounded := false
	var _leaving := false
	var _room_context_lost := false
	func _duel_room() -> bool: return false
	func _show_ready() -> void: pass
	func _show_online_waiting() -> void: pass
	func _ordinary_redo_available() -> bool: return true
	func _hard_on() -> bool: return false
	func _waiting_partner_name(_room: Dictionary) -> String: return "Sam"
	func _leave_turn_for_redo() -> void: left += 1
	var lines: Array[String] = []
	func _news(line: String) -> void: lines.append(line)

var checks := 0
var failures := 0
func _initialize() -> void: _run.call_deferred()
func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)

func _source(revision: int, branch: int) -> Dictionary:
	return {"room_id": ROOM, "revision": revision, "branch": branch, "stage_index": 0, "a_hash": "a".repeat(64), "first_player_id": FRIEND, "second_player_id": ME}
func _request(status: String, revision: int = 2, branch: int = 0) -> Dictionary:
	return {"request_id": "9".repeat(64), "source": _source(revision, branch), "status": status}
func _cards(page: StubPage) -> Array:
	return page.controls.ui.get_children().filter(func(node: Node) -> bool: return node.name.begins_with("RedoAnswer") and not node.is_queued_for_deletion())
func _says(card: Node, text: String) -> bool:
	for label: Node in card.find_children("*", "Label", true, false):
		if (label as Label).text == text: return true
	return false

func _run() -> void:
	var toasts: Array = []
	OfflineHold.say_default = func(text: String) -> void: toasts.append(text)
	var page := StubPage.new()
	root.add_child(page)
	root.add_child(page.controls.ui)
	var flow := RedoFlow.new(page)
	var redo: StubRedo = page.online_session.redo
	# Asked: nothing to say while it waits.
	redo.own = _request("pending")
	flow.note_answers()
	_check(_cards(page).is_empty() and toasts.is_empty(),"A waiting request says nothing")
	# Kept: a pop-up on the room page, and the turn goes on.
	redo.own = _request("declined")
	flow.note_answers()
	var cards := _cards(page)
	_check(cards.size() == 1 and _says(cards[0], PlayerCopy.REDO_KEPT % "Sam") and _says(cards[0], PlayerCopy.REDO_NO_LINE),"Kept: the asker gets a pop-up naming the friend")
	_check(page.left == 0,"Kept: the asker keeps their turn")
	flow.note_answers()
	_check(_cards(page).size() == 1,"Kept: it shows once")
	cards[0].close(false)
	await process_frame
	# Kept while the turn plays: a toast, never a card that takes a tap from the turn.
	redo.own = _request("pending")
	flow.note_answers()
	page.running = true
	redo.own = _request("declined")
	flow.note_answers()
	_check(_cards(page).is_empty() and page.lines.size() == 1 and page.lines[0].begins_with(PlayerCopy.REDO_KEPT % "Sam"),"Kept mid-turn: a toast, and play goes on")
	_check(page.left == 0,"Kept mid-turn: the turn is not taken")
	# Agreed mid-turn: the redo read says the room moved on; the turn ends and a pop-up says why.
	page.running = true
	redo.own = _request("pending")
	flow.note_answers()
	redo.own = {}
	redo.last_code = RedoClient.ROOM_MOVED
	flow.note_answers()
	cards = _cards(page)
	_check(page.left == 1,"Agreed mid-turn: the asker is taken out of their turn")
	_check(cards.size() == 1 and _says(cards[0], PlayerCopy.REDO_YES_TITLE % "Sam") and _says(cards[0], PlayerCopy.REDO_YES_LINE),"Agreed: a pop-up says the friend is playing their turn again")
	flow.note_answers()
	_check(page.left == 1 and _cards(page).size() == 1,"Agreed: it shows once")
	cards[0].close(false)
	await process_frame
	# Agreed seen from the room read: a new branch.
	page.running = false
	redo.last_code = ""
	redo.own = _request("pending")
	flow.note_answers()
	redo.own = {}
	page.journey.room = {"room_id": ROOM, "revision": 3, "branch": 1}
	flow.note_answers()
	_check(page.left == 2 and _cards(page).size() == 1,"Agreed from a room read: the turn ends and the pop-up shows")
	_cards(page)[0].close(false)
	await process_frame
	# The asker played their own turn instead: the request is over, with nothing to say.
	redo.own = _request("pending", 3, 1)
	flow.note_answers()
	redo.own = {}
	page.journey.room = {"room_id": ROOM, "revision": 4, "branch": 1}
	flow.note_answers()
	_check(page.left == 2 and _cards(page).is_empty(),"A turn played instead says nothing")
	# Another room's answer never shows here.
	redo.own = _request("declined")
	flow.note_answers()
	_check(_cards(page).is_empty(),"An answer for another position shows nothing")
	_start_over_dropped(page, flow, redo)
	await _refused_answers(flow, redo, toasts)
	OfflineHold.say_default = Callable()
	page.queue_free()
	page.controls.ui.queue_free()
	await process_frame
	print("After You redo answers: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A start over asked while the friend plays: their turn drops it, and the asker hears so once.
## Play last turn again, Keep it as it is, Start over and Keep playing: a refusal is said, never swallowed.
func _refused_answers(flow: RefCounted, redo: StubRedo, toasts: Array) -> void:
	for tap: Callable in [flow.play_again, flow.keep, flow.agree_start_over, flow.keep_playing]:
		toasts.clear()
		redo.last_error = "No, because."
		await tap.call()
		_check(toasts == ["No, because."], "%s says why it was refused: %s" % [tap.get_method(), toasts])

func _start_over_dropped(page: StubPage, flow: RefCounted, redo: StubRedo) -> void:
	var kept := PlayerCopy.START_OVER_KEPT % "Sam"
	redo.own = {}
	for case: Array in [
		["the friend's turn lands", false, "", 11, 1, 1],
		["the friend answers first, then plays", false, "declined", 11, 1, 0],
		["the friend agrees", false, "", 11, 2, 0],
		["the asker plays their own turn", true, "", 11, 1, 0],
	]:
		page.lines.clear()
		page.journey.mine = case[1]
		page.journey.room = {"room_id": ROOM, "revision": 10, "branch": 1}
		redo.over = _request("pending", 10, 1)
		flow.note_answers()
		_check(page.lines.is_empty(), "Start over waits without a word")
		if not case[2].is_empty():
			redo.over = _request(case[2], 10, 1)
			flow.note_answers()
		redo.over = {}
		page.journey.room = {"room_id": ROOM, "revision": case[3], "branch": case[4]}
		page.journey.mine = not case[1]
		flow.note_answers()
		flow.note_answers()
		_check(page.lines.count(kept) == case[5] and page.lines.size() == case[5], "Start over, %s: %d toasts (%s)" % [case[0], case[5], page.lines])
	# A read that still holds the old request beside the newer room says it too.
	page.lines.clear()
	page.journey.mine = false
	page.journey.room = {"room_id": ROOM, "revision": 10, "branch": 1}
	redo.over = _request("pending", 10, 1)
	flow.note_answers()
	page.journey.room.revision = 11
	flow.note_answers()
	_check(page.lines == [kept], "An old view of the request does not hide it: %s" % str(page.lines))
	redo.over = {}
