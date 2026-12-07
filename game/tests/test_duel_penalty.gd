extends SceneTree
## The duel retry penalty on the phone (services/duel_penalty.gd): how services/duels_client.gd reads a side's
## `penalty_splits`, what DuelModel.lane() says of them (the whole penalty, the penalty after the steps a compared
## lane covers, none for a recorded run or a server that sends none), the coral "+N s" chip beside the time on the duel
## page and the lobby tile and under it on the result page, the "+1 s" chip inside a duel's Try again button, and the
## duel page without the old "Waiting does not add time." line. The server works the time out (backend duels/ticks.ts);
## nothing here sends a request. Synthetic ids only.
const DuelModel = preload("res://services/duel_model.gd")
const Client = preload("res://services/duels_client.gd")
const DuelPenalty = preload("res://services/duel_penalty.gd")
const Kit = preload("res://presentation/duels/duel_kit.gd")
const Lobby = preload("res://presentation/duels/duels_screen.gd")
const DuelPage = preload("res://presentation/duels/duel_page.gd")
const ResultPage = preload("res://presentation/duels/duel_result_page.gd")
const TryPill = preload("res://presentation/try_pill.gd")
const ChapterControls = preload("res://presentation/chapter_controls.gd")
const ActionButtons = preload("res://presentation/action_buttons.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ME := "MMMMMMMMMMMMMMMMMMMMMM"
const MAYA := "AAAAAAAAAAAAAAAAAAAAAA"
const FINN := "FFFFFFFFFFFFFFFFFFFFFF"
const NOOR := "NNNNNNNNNNNNNNNNNNNNNN"
const BOARD := "sleeping-lighthouse@3"

var checks := 0
var failures := 0
func _initialize() -> void: _run.call_deferred()
func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay: failures += 1; push_error(message)

func _name_of(id: Variant) -> String:
	return {ME: PlayerCopy.DUEL_YOU, MAYA: "Maya", FINN: "Finn", NOOR: "Noor"}.get(id, "")

## A duel as the server sends it: this pair 3 steps in at 3240 ticks, 90 of them penalty (60 after step 2); the other pair
## `other_steps` in at 2760 with no penalty. `status` "decided" is a finished duel (12 steps each).
func _wire(status: String = "running", other_steps: int = 2, own: Dictionary = {}) -> Dictionary:
	var side := {"members": [ME, MAYA], "you": true, "steps": 3, "ticks": 3240, "turn": 0, "finished": false, "left": false, "check": "none",
		"room_id": "RRRRRRRRRRRRRRRRRRRRRR", "invite_code": "abcdefabcdefabcdefab", "hosting": true, "splits": [1000, 2100, 3240], "penalty_ticks": 90, "penalty_splits": [30, 60, 90]}
	if status == "running": side["give_up"] = {"mode": "ask", "asked": null, "asked_at": null}
	side.merge(own, true)
	var view := {"schema_version": 1, "duel_id": "ab".repeat(16), "kind": "friend", "board": BOARD, "status": status, "steps": 12,
		"created_ms": 1, "accepted_ms": 2, "updated_ms": 3, "mine": 0, "ghost": null, "result": null, "eligible": true,
		"sides": [side, {"members": [FINN, NOOR], "you": false, "steps": other_steps, "ticks": 2760, "turn": 1, "finished": false, "left": false, "check": "none", "splits": [1300, 2760]}]}
	if status == "running": view["ends_in_ms"] = 29 * 86_400_000
	if status == "decided":
		view["result"] = {"outcome": "won", "reason": "faster", "margin_ticks": 720}
		view.sides[0].merge({"steps": 12, "finished": true, "check": "passed"}, true)
		view.sides[1].merge({"steps": 12, "finished": true, "check": "passed"}, true)
		view.sides[0].erase("splits")
		view.sides[1].erase("splits")
		view.sides[0].erase("penalty_splits")
		view.sides[0].erase("penalty_ticks")
		view.sides[0]["penalty_ticks"] = 90
		view.sides[0]["penalty_splits"] = [30, 30, 30, 30, 30, 30, 30, 30, 60, 60, 60, 90]
	return view

func _run() -> void:
	_client()
	_lane()
	_chip()
	await _pages()
	print("AFTER YOU DUEL PENALTY: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _client() -> void:
	var view := Client.valid_view(_wire())
	_check(view.sides[0].penalty_splits == [30, 60, 90], "a side's penalty after each step is kept: %s" % [view.sides[0].penalty_splits])
	_check(view.sides[1].penalty_splits == [], "a side that sends none has none")
	for bad: Variant in [[30, 60], [30, 90, 60], [30, 60, 80], "30", [0, 30, 90.5]]:
		_check(Client.valid_view(_wire("running", 2, {"penalty_splits": bad})).sides[0].penalty_splits == [], "a penalty that does not fit its steps is dropped: %s" % [bad])
	for penalty: Variant in [0, 3240, 5000, null, "90"]:
		_check(Client.valid_view(_wire("running", 2, {"penalty_ticks": penalty})).sides[0].penalty_splits == [], "a total that is nothing, the whole time or not a number is dropped: %s" % [penalty])
	_check(not Client.valid_view(_wire("running", 2, {"penalty_splits": []})).is_empty(), "a bad penalty never refuses the duel")

func _lane() -> void:
	var view := Client.valid_view(_wire())
	# The pair ahead (3 steps) shows its time after the 2 steps the other pair played, and the penalty of those 2 steps.
	var ahead := DuelModel.lane(view, 0)
	_check(ahead.compared and int(ahead.ticks) == 2100 and int(ahead.penalty) == 60, "a compared lane's penalty is its penalty after the steps it shows: %s" % [ahead])
	_check(int(DuelModel.lane(view, 1).penalty) == 0, "a pair with none shows none")
	var level := Client.valid_view(_wire("running", 3))
	level.sides[1]["splits"] = [1000, 2000, 2760]
	_check(not DuelModel.lane(level, 0).compared and int(DuelModel.lane(level, 0).penalty) == 90, "level pairs show their whole penalty")
	var done := Client.valid_view(_wire("decided"))
	_check(int(DuelModel.lane(done, 0).penalty) == 90 and int(DuelModel.lane(done, 1).penalty) == 0, "a finished duel shows each side's whole penalty")
	var without := Client.valid_view(_wire("running", 2, {"penalty_splits": null, "penalty_ticks": null}))
	_check(int(DuelModel.lane(without, 0).penalty) == 0, "a server that sends no penalty shows none")
	var race := _wire("running", 2)
	race["kind"] = "ghost"
	race["ghost"] = {"source": "board", "entry_id": "e".repeat(32), "rank": 1, "ticks": 2760, "names": null, "looks": [{}, {}]}
	race.sides[1] = null
	var ghost := Client.valid_view(race)
	_check(not ghost.is_empty() and int(DuelModel.lane(ghost, 1).penalty) == 0, "a recorded run has no penalty")

func _chip() -> void:
	_check(Kit.penalty_chip({"penalty": 0}) == null and Kit.penalty_chip({}) == null, "no penalty, no chip")
	var chip: TryPill = Kit.penalty_chip({"penalty": 90}, 15)
	_check(chip != null and chip.visible and chip.label.text == "+3 s", "ninety ticks are a chip of +3 s")
	if chip != null:
		var look: StyleBoxFlat = chip.get_theme_stylebox("panel")
		_check(look.bg_color == ControlTheme.CORAL and chip._icon.visible, "the chip is coral with the retry mark")
		chip.free()
	_check(DuelPenalty.seconds_of(30) == 1 and DuelPenalty.chip_text(1) == "+1 s", "a second is 30 ticks")
	var button := ActionButtons.create("try_again", func() -> void: pass)
	var inside: TryPill = ChapterControls.attach_penalty(button, DuelPenalty.RETRY_SECONDS)
	_check(inside.get_parent() == button and inside.label.text == "+1 s" and button.find_child("PenaltyChip", false, false) == inside, "a duel's Try again carries a +1 s chip inside it")
	button.free()

func _pages() -> void:
	root.size = Vector2i(1280, 720)
	var page := DuelPage.new()
	page.me = ME
	page.name_of = _name_of
	page.view = Client.valid_view(_wire())
	root.add_child(page)
	await process_frame
	await process_frame
	var mine := page.find_child("DuelTime0", true, false) as Label
	_check(mine != null and mine.text == DuelModel.time_text(2100) and mine.get_parent() is HBoxContainer, "the pair ahead's time sits in a line with its chip")
	var chips := page.find_children("PenaltyChip", "", true, false)
	_check(chips.size() == 1 and (chips[0] as TryPill).label.text == "+2 s" and chips[0].get_parent() == mine.get_parent(), "the duel page shows one +2 s chip beside the time after 2 steps")
	_check(not _has_text(page, "Waiting does not add time"), "the duel page no longer says waiting does not add time")
	# Level and with no penalty anywhere: no chip, and the info line goes with its words.
	var plain := _wire("running", 3)
	plain.sides[0].erase("penalty_ticks")
	plain.sides[0].erase("penalty_splits")
	plain.sides[1]["ticks"] = 3240
	plain.sides[1]["splits"] = [1000, 2000, 3240]
	page.show_duel(Client.valid_view(plain))
	await process_frame
	_check(page.find_children("PenaltyChip", "", true, false).is_empty() and not (page.find_child("DuelInfo", true, false) as Control).visible, "no penalty: no chip, and no empty info line")
	page.queue_free()
	var result := ResultPage.new()
	result.me = ME
	result.name_of = _name_of
	result.view = Client.valid_view(_wire("decided"))
	root.add_child(result)
	await process_frame
	await process_frame
	var chip := result.find_child("PenaltyChip", true, false) as TryPill
	var time := result.find_child("ResultSide0", true, false).find_children("*", "Label", true, false).filter(func(node: Node) -> bool: return (node as Label).text.contains(":"))
	_check(chip != null and chip.label.text == "+3 s" and not time.is_empty() and chip.get_parent() == (time[0] as Node).get_parent(), "the result page shows +3 s under the winner's time")
	_check(result.find_children("PenaltyChip", "", true, false).size() == 1, "and none for the pair without a penalty")
	result.queue_free()
	var lobby := Lobby.new()
	lobby.me = ME
	lobby.name_of = _name_of
	var column: Control = lobby._lane(Client.valid_view(_wire()), 0)
	_check(column.find_child("PenaltyChip", true, false) != null and (column.find_child("TileTime0", true, false) as Label).get_parent() is HBoxContainer, "the lobby tile's lane carries the chip beside its time")
	_check(lobby._lane(Client.valid_view(_wire()), 1).find_child("PenaltyChip", true, false) == null, "the other lane carries none")
	column.free()
	lobby.free()

func _has_text(node: Node, text: String) -> bool:
	if node is Label and (node as Label).text.contains(text): return true
	if node is Button and (node as Button).text.contains(text): return true
	for child in node.get_children():
		if _has_text(child, text): return true
	return false
