extends SceneTree
## The people strip under the duel result (presentation/kit/people_strip.gd, services/duel_model.gd people): who it
## lists (your partner, then the other pair; nobody on a ghost race, never an open seat or you), the Add friend /
## Friends / Sent states, a first tap that registers once while its answer is out (and again after a refusal),
## View that opens once on a double tap, nothing at all while the server has profiles off, and the flow's
## show_profile_over gate. Synthetic ids only.
const DuelModel = preload("res://services/duel_model.gd")
const PeopleStrip = preload("res://presentation/kit/people_strip.gd")
const ResultPage = preload("res://presentation/duels/duel_result_page.gd")
const Client = preload("res://services/duels_client.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ME := "MMMMMMMMMMMMMMMMMMMMMM"
const MAYA := "AAAAAAAAAAAAAAAAAAAAAA"
const FINN := "FFFFFFFFFFFFFFFFFFFFFF"
const NOOR := "NNNNNNNNNNNNNNNNNNNNNN"
const BOARD := "sleeping-lighthouse@3"
const DUEL := "d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0"

var checks := 0
var failures := 0
var added: Array = []
var viewed: Array = []
var answer := true
var gate: Array = []

func _initialize() -> void: _run.call_deferred()
func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

func _name_of(id: Variant) -> String:
	return {ME: PlayerCopy.DUEL_YOU, MAYA: "Maya", FINN: "Finn", NOOR: "Noor"}.get(id, "")

func _view(overrides: Dictionary = {}) -> Dictionary:
	var view := {"schema_version": 1, "duel_id": DUEL, "kind": "friend", "board": BOARD, "status": "decided", "steps": 12,
		"created_ms": 1, "accepted_ms": 2, "updated_ms": 3, "mine": 0, "ghost": null, "eligible": true,
		"result": {"outcome": "won", "reason": "faster", "margin_ticks": 30},
		"sides": [
			{"members": [ME, MAYA], "you": true, "steps": 12, "ticks": 3240, "turn": 0, "finished": true, "left": false, "check": "none", "looks": [{}, {}]},
			{"members": [FINN, NOOR], "you": false, "steps": 12, "ticks": 3600, "turn": 1, "finished": true, "left": false, "check": "none", "looks": [{}, {}]}]}
	view.merge(overrides, true)
	return view

func _add(person: Dictionary) -> bool:
	added.append(person.name)
	await process_frame
	return answer

func _see(person: Dictionary) -> void:
	viewed.append(person.name)

func _run() -> void:
	var view := Client.valid_view(_view())
	var people := DuelModel.people(view, ME, _name_of)
	_check(people.map(func(p: Dictionary) -> String: return p.name) == ["Maya", "Finn", "Noor"], "your partner, then both of the other pair: %s" % [people])
	_check(people[0].caption == PlayerCopy.PEOPLE_PARTNER and people[1].caption == PlayerCopy.PEOPLE_OTHER_PAIR, "the captions say who they are")
	_check(people[0].ref == "duel:%s:%s:1" % [BOARD, DUEL] and people[2].ref == "duel:%s:%s:3" % [BOARD, DUEL], "each person's seat names the profile")
	var race := Client.valid_view(_view({"kind": "ghost", "ghost": {"source": "board", "ticks": 3000, "rank": 1, "names": null, "looks": [{}, {}]}, "sides": [_view().sides[0], null]}))
	_check(DuelModel.people(race, ME, _name_of).size() == 1, "a ghost race lists only your partner")
	_check(DuelModel.people({}, ME, _name_of).is_empty(), "no view, nobody")

	var strip := PeopleStrip.build([{"name": "Maya", "caption": "Your partner", "look": {}, "friend": true}, {"name": "Finn", "caption": "Other pair", "look": {}}, {"name": "Noor", "caption": "Other pair", "look": {}, "sent": true}], Callable(self, "_add"), Callable(self, "_see"))
	root.add_child(strip)
	await process_frame
	var adds := strip.find_children("PeopleAdd", "Button", true, false)
	_check(adds.size() == 3 and adds[0].disabled and adds[0].text == PlayerCopy.PEOPLE_FRIENDS and adds[2].disabled and adds[2].text == PlayerCopy.PEOPLE_SENT and not adds[1].disabled and adds[1].text == PlayerCopy.PEOPLE_ADD, "Friends, Add friend and Sent show as each person is")
	answer = false
	adds[1].pressed.emit()
	adds[1].pressed.emit()
	await process_frame
	await process_frame
	_check(added == ["Finn"] and not adds[1].disabled and adds[1].text == PlayerCopy.PEOPLE_ADD, "a first tap registers once while its answer is out, and a refusal can be tried again: %s" % [added])
	answer = true
	adds[1].pressed.emit()
	await process_frame
	await process_frame
	_check(added == ["Finn", "Finn"] and adds[1].disabled and adds[1].text == PlayerCopy.PEOPLE_SENT, "an answered request reads Sent")
	var views := strip.find_children("PeopleView", "Button", true, false)
	views[0].pressed.emit()
	views[0].pressed.emit()
	_check(viewed == ["Maya"], "a double tap on View opens one page: %s" % [viewed])
	strip.free()
	_check(PeopleStrip.build([], Callable(self, "_add"), Callable(self, "_see")) == null, "nobody gives no strip")

	var page := ResultPage.new()
	page.me = ME
	page.name_of = _name_of
	page.show_pollen = false
	page.view = view
	root.add_child(page)
	await process_frame
	_check(page.find_child("PeopleStrip", true, false) == null, "with profiles off the result page has no strip")
	page.people_on = true
	page.person_add = Callable(self, "_add")
	page.person_view = Callable(self, "_see")
	page.people_state = func(p: Dictionary) -> Dictionary: return {"friend": p.id == MAYA}
	page.show_result(view)
	await process_frame
	var found := page.find_child("PeopleStrip", true, false)
	_check(found != null and found.get_child_count() == 3, "with profiles on the result page lists the three")
	_check(found != null and (found.find_children("PeopleAdd", "Button", true, false)[0] as Button).text == PlayerCopy.PEOPLE_FRIENDS, "a known friend reads Friends")
	page.free()
	print("AFTER YOU PEOPLE STRIP: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
