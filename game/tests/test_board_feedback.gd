extends SceneTree
## What a player hears about a together run's leaderboard time:
## services/board_status.gd (one state for a run), presentation/board_status_line.gd
## (the end-of-run line and its Turn off Forgiving catches button),
## presentation/board_feedback_flow.gd (the line's one board read, the place
## celebrated over the room before its check, and Home's throttled watch), the
## board as this phone shows it (a run waiting for its check at its place, with
## a clock), the board screen's reason under Your best, LocalSave's
## one-time Forgiving catches switch off, the cloud never turning it back on,
## a player in two pairs lit on both rows, and the platform rule's refused runs.
## Every request goes to a fake transport; saves use their own files.
const BackLayers = preload("res://presentation/back_layers.gd")
const BoardStatus = preload("res://services/board_status.gd")
const Line = preload("res://presentation/board_status_line.gd")
const Flow = preload("res://presentation/board_feedback_flow.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const Client = preload("res://services/leaderboard_client.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const Placings = preload("res://services/leaderboard_placings.gd")
const Screen = preload("res://presentation/leaderboard_screen.gd")
const Celebration = preload("res://presentation/leaderboard_celebration.gd")
const Toast = preload("res://presentation/toast.gd")
const Registry = preload("res://services/chapter_registry.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Storage = preload("res://services/local_save.gd")
const Sources = preload("res://services/platform_games/cloud_save_sources.gd")
const Bundle = preload("res://services/platform_games/cloud_save_bundle.gd")
const State = preload("res://services/platform_games/platform_games_state.gd")
const OWNER := "OOOOOOOOOOOOOOOOOOOOOO"
const PARTNER := "GGGGGGGGGGGGGGGGGGGGGG"
const OTHER := "HHHHHHHHHHHHHHHHHHHHHH"
const SHARED_PLACINGS_PATH := "user://board-feedback-placings-shared-test.json"
const Rows = preload("res://presentation/leaderboard_rows.gd")
const RUNS_PATH := "user://board-feedback-runs-test.json"
const PLACINGS_PATH := "user://board-feedback-placings-test.json"
## Long Way Home's board.
var PAID_BOARD := Runs.board_key("long-way-home@4")
const RELAY_BOARD := "relay-isles@3"

var checks := 0
var failures := 0
func _initialize() -> void: _run.call_deferred()
func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay: failures += 1; push_error(message)

## A stand-in for services/rooms_api.gd: answers from `replies` by "METHOD path" and records each request.
class FakeApi extends Node:
	var player_id := ""
	var replies: Dictionary = {}
	var requests: Array = []
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		var name: String = {HTTPClient.METHOD_GET: "GET", HTTPClient.METHOD_PUT: "PUT", HTTPClient.METHOD_POST: "POST"}.get(method, "?")
		requests.append([name, path, body])
		await Engine.get_main_loop().process_frame
		# An open turns room's run posts to a path of its own (leaderboard_client.gd post_room).
		var route := Client.POST_PATH if name == "POST" and path.begins_with(Client.POST_PATH + "/") else path
		return replies.get(name + " " + route, {"ok": false, "code": "not_found"}).duplicate(true)

class FakeSession extends RefCounted:
	var on := true
	var platform := false
	func leaderboards_supported() -> bool: return on
	func leaderboards_platform_required() -> bool: return on and platform

class FakeSettingsFlow extends RefCounted:
	var saves: RefCounted
	var kept := true
	func save_setting(key: String, value: Variant) -> bool:
		if not kept: return false
		saves.data.settings[key] = value
		return true

class FakeSaves extends RefCounted:
	var data := {"settings": {"assistance": true, "reduced_motion": true}}

class FakeSound extends Node:
	var cues: Array = []
	func play_fixed_cue(key: String, _variant: int = 0) -> void: cues.append(key)

## The parts of a room's screen (relay_preview.gd) the flow reads: its ui and its soundscape.
class FakeRoom extends Node:
	var ui := Control.new()
	var soundscape := FakeSound.new()
	var card := VBoxContainer.new()
	var host: Node
	## Times the end card's board was opened (relay_preview.gd _open_leaderboard).
	var boards_opened := 0
	func _open_leaderboard() -> void: boards_opened += 1
	func _init() -> void:
		ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(ui)
		ui.add_child(card)
		add_child(soundscape)

## Friends may open once no room is up (notification_flow.gd friends_ready).
class FakeNotifications extends RefCounted:
	var host: Node
	func friends_ready() -> bool: return not is_instance_valid(host.relay_child)

## The parts of Main presentation/board_feedback_flow.gd reads.
class FakeHost extends Node:
	var api: Node
	var saves := FakeSaves.new()
	var relay_session: RefCounted = FakeSession.new()
	var settings_flow := FakeSettingsFlow.new()
	var relay_child: Node
	var free_for_card := true
	var toasts: Array = []
	var boards_viewed: Array = []
	var toast := Toast.new()
	var notification_flow := FakeNotifications.new()
	func _init() -> void:
		notification_flow.host = self
		add_child(toast)
	func _home_free_for_card() -> bool: return free_for_card
	func _view_leaderboard(board: String) -> void: boards_viewed.append(board)
	func _home_settling() -> bool: return false
	func _toast(text: String) -> void: toasts.append(text)
	func _news(text: String) -> void: toasts.append(text)

func _run() -> void:
	for path: String in [RUNS_PATH, PLACINGS_PATH]: _clear(path)
	Runs.use_path(RUNS_PATH)
	Placings.use_shared(Placings.new(PLACINGS_PATH))
	_states()
	_shown_rows()
	_line_words()
	await _end_of_run_line()
	await _end_of_run_celebration()
	await _home_watch()
	for me: String in [OWNER, PARTNER]: await _refused_run(me)
	await _board_reasons()
	await _refused_row()
	await _shared_player()
	await _platform_rule()
	_settings_migration()
	_cloud_never_turns_it_on()
	Placings.use_shared(null)
	for path: String in [RUNS_PATH, PLACINGS_PATH]: _clear(path)
	print("Board feedback: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _clear(path: String) -> void:
	for suffix: String in ["", ".tmp", ".backup"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))

func _now_iso(offset_seconds: int = 0) -> String:
	return Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) + offset_seconds) + ".000Z"

## Long Way Home's real final checkpoint read as a run played with Forgiving
## catches off: every turn says so, and the turns' lengths are cut so the run
## takes 1473 ticks (the times below are built on it). Only the board reads it.
func _paid_final() -> Dictionary:
	var final: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/long-way-home-v4-final-checkpoint.json"))
	var turns: Array = []
	var stage: Dictionary = final
	while stage.get("proof") is Dictionary and not stage.proof.is_empty():
		turns.append_array(stage.proof.turns)
		stage = stage.proof.checkpoint
	for turn: Dictionary in turns:
		turn.catch_assistance = false
		turn.erase("handoff_tick")
		turn.duration_ticks = 1473 / turns.size()
	turns[0].duration_ticks += 1473 - 1473 / turns.size() * turns.size()
	return final

func _relay_final() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/relay-isles-v3-final-checkpoint.json"))

func _snapshot(room: String, checkpoint: Dictionary, updated_at: String) -> Dictionary:
	return {"room_id": room, "branch": 1, "active_role": "complete", "host_id": OWNER, "guest_id": PARTNER, "checkpoint": checkpoint, "updated_at": updated_at}

func _view(board: String, top: Array, checking: Array) -> Dictionary:
	return {"schema_version": 1, "board": board, "top": top, "checking": checking}

func _row(rank: int, entry: String, ticks: int) -> Dictionary:
	return {"rank": rank, "entry_id": entry, "ticks": ticks, "finished_on": "2026-10-29", "names": null, "gold_leaf": false, "replay_hash": null}

func _states() -> void:
	var now := Time.get_unix_time_from_system()
	var fresh := {"board": PAID_BOARD, "entry_id": "a".repeat(32), "ticks": 1473, "assisted": false, "finished_at": _now_iso(-30)}
	var old := fresh.duplicate()
	old.finished_at = "2026-10-20T10:00:00.000Z"
	var assisted := fresh.duplicate()
	assisted.assisted = true
	_check(BoardStatus.of_run(fresh, false, {}, now).state == BoardStatus.OFF, "with leaderboards off on the server, nothing was posted")
	_check(BoardStatus.of_run(assisted, true, {}, now).state == BoardStatus.ASSISTED, "a run with Forgiving catches on can't rank")
	_check(BoardStatus.of_run(fresh, true, {}, now).state == BoardStatus.CHECKING, "a run just finished counts as checking before any board read")
	_check(BoardStatus.of_run(fresh, true, _view(PAID_BOARD, [], [fresh.entry_id]), now).state == BoardStatus.CHECKING, "a run the board lists as checking is checking")
	var ranked := BoardStatus.of_run(fresh, true, _view(PAID_BOARD, [_row(1, "c".repeat(32), 900), _row(2, fresh.entry_id, 1473)], []), now)
	_check(ranked.state == BoardStatus.RANKED and ranked.rank == 2 and ranked.ticks == 1473, "a run in the top 10 has its place: %s" % [ranked])
	_check(BoardStatus.of_run(fresh, true, _view(PAID_BOARD, [], []), now).state == BoardStatus.CHECKING, "a board copy from before the post does not call a new run settled")
	_check(BoardStatus.of_run(old, true, _view(PAID_BOARD, [], []), now).state == BoardStatus.NOT_LISTED, "an older run the board no longer lists is off the board")
	var ten: Array = []
	for index in range(10): ten.append(_row(index + 1, "%032x" % (index + 1), 100 + index))
	_check(BoardStatus.of_run(fresh, true, _view(PAID_BOARD, ten, []), now).state == BoardStatus.NOT_LISTED, "a run slower than ten listed runs is off the board at once")
	_check(BoardStatus.of_run({"board": PAID_BOARD, "entry_id": "d".repeat(32), "ticks": 5, "assisted": false, "finished_at": ""}, true, _view(PAID_BOARD, [], []), now).state == BoardStatus.CHECKING, "a run with no readable time is never called settled")
	_check(BoardStatus.of_run(old, true, {}, now).state == BoardStatus.UNKNOWN and Line.text(BoardStatus.of_run(old, true, {}, now)).is_empty(), "an older run with no board read has no line, never a guess")
	# One entry per pair (backend board.ts submit): a repeat no faster than the pair's own listed run was never taken.
	var mine_first := {"board": PAID_BOARD, "entry_id": "e".repeat(32), "ticks": 1400, "assisted": false, "finished_at": _now_iso(-3600), "partner": PARTNER}
	var repeat := fresh.duplicate()
	repeat.partner = PARTNER
	var waiting := _view(PAID_BOARD, [], [mine_first.entry_id])
	_check(BoardStatus.of_run(repeat, true, waiting, now, [mine_first, repeat]).state == BoardStatus.NOT_LISTED, "a slower repeat by the same pair is off the board at once, even just finished")
	_check(BoardStatus.of_run(repeat, true, _view(PAID_BOARD, [_row(1, mine_first.entry_id, 1400)], []), now, [mine_first, repeat]).state == BoardStatus.NOT_LISTED, "the same when the pair's faster run is ranked")
	var other_partner := mine_first.duplicate()
	other_partner.partner = "PPPPPPPPPPPPPPPPPPPPPP"
	_check(BoardStatus.of_run(repeat, true, waiting, now, [other_partner, repeat]).state == BoardStatus.CHECKING, "a run with another partner is a different pair")
	var slower := mine_first.duplicate()
	slower.ticks = 1600
	_check(BoardStatus.of_run(repeat, true, waiting, now, [slower, repeat]).state == BoardStatus.CHECKING, "a faster repeat replaces the pair's run, so it may be checking")
	_check(BoardStatus.listed_checking(fresh, _view(PAID_BOARD, [], [fresh.entry_id])) and not BoardStatus.listed_checking(fresh, _view(PAID_BOARD, [], [])) and not BoardStatus.listed_checking(fresh, {}), "only a board that lists the run says it is checking")
	# The server's own rules (backend board.ts submit, rules.ts compareRuns): equal times keep the earlier run ahead.
	var level_tenth := fresh.duplicate()
	level_tenth.ticks = 109
	_check(BoardStatus.of_run(level_tenth, true, _view(PAID_BOARD, ten, []), now).state == BoardStatus.NOT_LISTED and not BoardStatus.stands_waiting(level_tenth, _view(PAID_BOARD, ten, []), now, [level_tenth]), "a run level with the tenth never enters")
	var level_pair := repeat.duplicate()
	level_pair.ticks = 1400
	_check(BoardStatus.of_run(level_pair, true, waiting, now, [mine_first, level_pair]).state == BoardStatus.NOT_LISTED and not BoardStatus.stands_waiting(level_pair, waiting, now, [mine_first, level_pair]), "nor a repeat level with the pair's own waiting run")
	_check(BoardStatus.stands_waiting(repeat, waiting, now, [slower, repeat]) and not BoardStatus.stands_waiting(repeat, waiting, now, [mine_first, repeat]), "a run counts as waiting only when it would stand above the pair's own run")

func _run_on(entry: String, ticks: int, partner: String, finished_at: String, assisted: bool = false) -> Dictionary:
	return {"board": PAID_BOARD, "entry_id": entry, "ticks": ticks, "assisted": assisted, "finished_at": finished_at, "partner": partner}

func _ranks(rows: Array) -> Array:
	return rows.map(func(row: Dictionary) -> Array: return [row.rank, str(row.entry_id).left(2), bool(row.pending)])

## The board as this phone shows it (BoardStatus.shown_rows and place).
func _shown_rows() -> void:
	var now := Time.get_unix_time_from_system()
	var ten: Array = []
	for index in range(10): ten.append(_row(index + 1, ("%02d" % (index + 1)).repeat(16), 1000 + 100 * index))
	var waiting := _run_on("aa".repeat(16), 1250, PARTNER, _now_iso(-30))
	var view := _view(PAID_BOARD, ten, [waiting.entry_id])
	var rows := BoardStatus.shown_rows(view, [waiting], now)
	_check(rows.size() == 10 and rows[3].entry_id == waiting.entry_id and rows[3].pending and rows[3].rank == 4 and rows[4].entry_id == ten[3].entry_id and rows[4].rank == 5, "a run waiting for its check stands at the place its time gets, the rest move down: %s" % [_ranks(rows)])
	_check(not rows.any(func(row: Dictionary) -> bool: return row.entry_id == ten[9].entry_id), "and the tenth drops off the board this phone shows")
	_check(BoardStatus.place(waiting, view, now, [waiting]) == 4, "its place: %d" % BoardStatus.place(waiting, view, now, [waiting]))
	_check(ten[3].rank == 4 and not ten[3].has("pending"), "the board read is never changed")
	var tie := waiting.duplicate()
	tie.ticks = 1300
	_check(BoardStatus.place(tie, _view(PAID_BOARD, ten, [tie.entry_id]), now, [tie]) == 5, "on equal times the listed run stays ahead")
	var others := _view(PAID_BOARD, ten.slice(0, 3), ["bb".repeat(16), "cc".repeat(16)])
	_check(_ranks(BoardStatus.shown_rows(others, [], now)) == [[1, "01", false], [2, "02", false], [3, "03", false]], "other pairs' runs waiting for their checks move nobody")
	# The pair's slower ranked run gives its place to the faster run waiting, and keeps its names.
	var ranked := _run_on("dd".repeat(16), 1650, PARTNER, "2026-10-20T10:00:00.000Z")
	var with_ranked: Array = ten.duplicate(true)
	with_ranked[6] = _row(7, ranked.entry_id, 1650)
	with_ranked[6].names = ["Ada", "Bo"]
	rows = BoardStatus.shown_rows(_view(PAID_BOARD, with_ranked, [waiting.entry_id]), [ranked, waiting], now)
	_check(rows.size() == 10 and not rows.any(func(row: Dictionary) -> bool: return row.entry_id == ranked.entry_id) and rows[3].pending and rows[3].names == ["Ada", "Bo"] and rows[9].entry_id == ten[9].entry_id, "one row a pair: the waiting run takes the pair's ranked row's place and names: %s" % [_ranks(rows)])
	var slower := waiting.duplicate()
	slower.entry_id = "ee".repeat(16)
	slower.ticks = 1700
	var slower_view := _view(PAID_BOARD, with_ranked, [])
	_check(BoardStatus.place(slower, slower_view, now, [ranked, slower]) == 0 and BoardStatus.place(ranked, slower_view, now, [ranked, slower]) == 7 and not BoardStatus.shown_rows(slower_view, [ranked, slower], now).any(func(row: Dictionary) -> bool: return row.pending), "a repeat slower than the pair's ranked run shows nothing waiting")
	var both := waiting.duplicate()
	both.entry_id = "ff".repeat(16)
	both.ticks = 1150
	rows = BoardStatus.shown_rows(_view(PAID_BOARD, ten, []), [waiting, both], now)
	_check(rows.filter(func(row: Dictionary) -> bool: return row.pending).size() == 1 and rows[2].entry_id == both.entry_id, "two runs just finished by one pair: only the faster shows: %s" % [_ranks(rows)])
	# A pair named on another board this phone read: its waiting run carries those names (pair_names).
	var relay_run := _run_on("ab".repeat(16), 5000, PARTNER, "2026-10-20T10:00:00.000Z")
	relay_run.board = RELAY_BOARD
	var relay_named := _row(2, relay_run.entry_id, 5000)
	relay_named.names = ["Ada", "Bo"]
	var views := {RELAY_BOARD: _view(RELAY_BOARD, [relay_named], [])}
	var known := BoardStatus.pair_names([waiting, relay_run], views)
	_check(known == {PARTNER: ["Ada", "Bo"]}, "a named row of the pair on any board read names the pair: %s" % [known])
	var hidden := relay_named.duplicate()
	hidden.names = null
	_check(BoardStatus.pair_names([waiting, relay_run], {RELAY_BOARD: _view(RELAY_BOARD, [hidden], [])}).is_empty(), "an \"A pair\" row says nothing of the partner's choice")
	var stranger := relay_run.duplicate()
	stranger.partner = "PPPPPPPPPPPPPPPPPPPPPP"
	_check(not BoardStatus.pair_names([stranger], views).has(PARTNER) and BoardStatus.pair_names([relay_run.merged({"partner": ""}, true)], views).is_empty(), "only a row of the same pair counts")
	rows = BoardStatus.shown_rows(view, [waiting], now, {}, known)
	_check(rows[3].pending and rows[3].names == ["Ada", "Bo"], "the waiting row is named as the board will name it: %s" % [rows[3].names])
	_check(BoardStatus.shown_rows(view, [waiting], now)[3].names == null, "and with no names known it is \"A pair\"")
	rows = BoardStatus.shown_rows(_view(PAID_BOARD, with_ranked, [waiting.entry_id]), [ranked.merged({"seat": 0}), waiting], now, {}, {PARTNER: ["Cy", "Di"]})
	_check(rows[3].names == ["Ada", "Bo"], "the pair's ranked row on this board names it first")
	_check(BoardStatus.shown_row(waiting, view, now, [waiting], known).names == ["Ada", "Bo"], "shown_row names it the same")
	# The pair keeps the order it sat in: a guest's own name is second, and so it stays when the seats of the two runs differ.
	var as_guest := waiting.merged({"seat": 1}, true)
	_check(BoardStatus.shown_rows(view, [as_guest], now, {}, known)[3].names == ["Bo", "Ada"] and BoardStatus.shown_rows(view, [as_guest], now, {}, known)[3].seat == 1, "a run played as the guest names the host first")
	var hosted := _view(PAID_BOARD, with_ranked, [waiting.entry_id])
	_check(BoardStatus.shown_rows(hosted, [ranked.merged({"seat": 0}, true), as_guest], now)[3].names == ["Bo", "Ada"] and BoardStatus.shown_rows(hosted, [ranked.merged({"seat": 1}, true), as_guest], now)[3].names == ["Ada", "Bo"], "and the names of the run it takes the place of follow the seats")
	# A run kept before seats were turns no names around and names nothing over a run that has one.
	_check(BoardStatus.shown_rows(hosted, [ranked, as_guest], now)[3].names == ["Ada", "Bo"], "a run with no seat hands its row's names on as listed")
	_check(BoardStatus.shown_rows(hosted, [ranked, as_guest], now, {}, {PARTNER: ["Cy", "Di"]})[3].names == ["Di", "Cy"], "and never replaces names already known")
	var borrowed := BoardStatus.pair_names([as_guest, relay_run], views)
	_check(BoardStatus.shown_rows(view, [as_guest], now, {}, borrowed)[3].names == ["Ada", "Bo"], "nor does its row on another board: %s" % [borrowed])
	var old := _run_on("ac".repeat(16), 1000, PARTNER, _now_iso(-30))
	var file := FileAccess.open(RUNS_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema_version": 1, "players": {OWNER: [old, old.merged({"seat": 0}), old.merged({"seat": 1})]}}))
	file.close()
	Runs.use_path(RUNS_PATH)
	_check(Runs.runs_of(OWNER).map(func(run: Dictionary) -> int: return run.seat) == [-1, 0, 1], "a run kept with no seat loads with none")
	_fresh_runs()
	var first := waiting.duplicate()
	first.ticks = 900
	var gold: Array = ten.duplicate(true)
	gold[0].gold_leaf = true
	rows = BoardStatus.shown_rows(_view(PAID_BOARD, gold, [first.entry_id]), [first], now)
	_check(rows[0].pending and rows[0].gold_leaf and not rows[1].gold_leaf and rows.filter(func(row: Dictionary) -> bool: return row.gold_leaf).size() == 1, "a waiting first place wears the Gold leaf here, and the run it passes loses it: %s" % [rows.slice(0, 2)])
	rows = BoardStatus.shown_rows(_view(PAID_BOARD, gold, []), [first], now, {first.entry_id: true})
	_check(not rows[0].pending and rows[0].gold_leaf and rows[0].entry_id == gold[0].entry_id, "a failed check takes it off quietly: the first place has its leaf back")
	_check(BoardStatus.shown_rows(_view(PAID_BOARD, [], [first.entry_id]), [first], now)[0].gold_leaf, "first on an empty board wears it too")
	var level := first.duplicate()
	level.ticks = 1000
	_check(not BoardStatus.shown_rows(_view(PAID_BOARD, gold, [level.entry_id]), [level], now)[0].pending, "a waiting run level with first stays behind it")
	var two := first.duplicate()
	two.entry_id = "cd".repeat(16)
	two.partner = "PPPPPPPPPPPPPPPPPPPPPP"
	rows = BoardStatus.shown_rows(_view(PAID_BOARD, gold, [first.entry_id, two.entry_id]), [first, two], now)
	_check(rows[0].pending and rows[1].pending and not rows[0].gold_leaf and not rows[1].gold_leaf and not rows[2].gold_leaf, "two waiting runs level at the top: neither is strictly first, so no leaf: %s" % [rows.slice(0, 3)])
	_check(BoardStatus.shown_rows(_view(PAID_BOARD, ten, [first.entry_id]), [first], now)[0].gold_leaf, "a waiting run passing a first place with no leaf still earns it")
	# A board read that does not list the run yet (the server's copy from before the post).
	_check(BoardStatus.place(waiting, _view(PAID_BOARD, ten, []), now, [waiting]) == 4, "a run a moment old the board does not list yet keeps its place")
	# Refused: off the checking list once past the settle window.
	var refused := waiting.duplicate()
	refused.finished_at = _now_iso(-BoardStatus.SETTLE_SECONDS - 60)
	_check(BoardStatus.shown_rows(_view(PAID_BOARD, ten, []), [refused], now).all(func(row: Dictionary) -> bool: return not row.pending), "a run that failed its check leaves the board quietly")
	_check(BoardStatus.shown_rows(_view(PAID_BOARD, ten, []), [waiting], now, {waiting.entry_id: true}).all(func(row: Dictionary) -> bool: return not row.pending), "and at once when an earlier read listed it waiting, inside the settle window too")
	var accepted: Array = ten.duplicate(true)
	accepted.insert(3, _row(4, waiting.entry_id, 1250))
	rows = BoardStatus.shown_rows(_view(PAID_BOARD, accepted.slice(0, 10), []), [waiting], now)
	_check(rows[3].entry_id == waiting.entry_id and not rows[3].pending, "a run that passed is an ordinary row, no clock")
	var assisted := waiting.duplicate()
	assisted.assisted = true
	_check(BoardStatus.place(assisted, view, now, [assisted]) == 0, "a run with Forgiving catches never shows")
	_check(BoardStatus.shown_rows({}, [waiting], now).is_empty() and BoardStatus.place(waiting, {}, now, [waiting]) == 0, "without a board read nothing is placed")
	var eleventh := waiting.duplicate()
	eleventh.ticks = 5000
	_check(BoardStatus.place(eleventh, _view(PAID_BOARD, ten, [eleventh.entry_id]), now, [eleventh]) == 0, "a run slower than the ten listed has no place")

func _line_words() -> void:
	_check(Line.text({"state": BoardStatus.CHECKING, "ticks": 1473}).is_empty(), "a run waiting for its check has no words on the card (2026-11-02): its place is celebrated instead")
	_check(Line.text({"state": BoardStatus.RANKED, "ticks": 1473, "rank": 3}) == PlayerCopy.BOARD_LINE_RANKED % ["0:49.1", "3rd"], "a ranked run names its place")
	_check(Line.text({"state": BoardStatus.ASSISTED, "ticks": 1}) == PlayerCopy.BOARD_LINE_ASSISTED and Line.text({"state": BoardStatus.OFF}) == PlayerCopy.BOARD_LINE_OFF, "assisted and off have their own lines")
	_check(Line.text({"state": BoardStatus.NOT_LISTED, "ticks": 1473}) == PlayerCopy.BOARD_LINE_NOT_LISTED % "0:49.1" and Line.text({}).is_empty(), "off the board has its line; no state, no line")
	var lines := [PlayerCopy.BOARD_LINE_OFF, PlayerCopy.BOARD_LINE_ASSISTED, PlayerCopy.BOARD_LINE_TURN_OFF, PlayerCopy.BOARD_LINE_TURNED_OFF, PlayerCopy.LEADERBOARD_WAITING_CHECK, PlayerCopy.BOARD_LINE_RANKED,
		PlayerCopy.BOARD_LINE_NOT_LISTED, PlayerCopy.BOARD_HOME_CHECKING, PlayerCopy.LEADERBOARD_OWN_ASSISTED, PlayerCopy.LEADERBOARD_OWN_NOT_LISTED, PlayerCopy.LEADERBOARD_RULES,
		PlayerCopy.SETTINGS_ASSISTANCE_CONFIRM_TITLE, PlayerCopy.SETTINGS_ASSISTANCE_CONFIRM_BODY, PlayerCopy.SETTINGS_ASSISTANCE_CONFIRM_ACCEPT]
	_check(lines.all(func(text: String) -> bool: return not text.is_empty() and not "—" in text and not "–" in text and not " - " in text), "the new words have no dashes")
	_check(not "week" in PlayerCopy.LEADERBOARD_RULES and not "different" in PlayerCopy.LEADERBOARD_RULES, "the rules name no account age or partner count (relaxed 2026-10-29)")

func _host() -> FakeHost:
	var host := FakeHost.new()
	host.api = FakeApi.new()
	host.api.player_id = OWNER
	host.settings_flow.saves = host.saves
	root.add_child(host.api)
	root.add_child(host)
	return host

func _drop(host: FakeHost) -> void:
	host.api.queue_free()
	host.queue_free()

func _frames(count: int) -> void:
	for frame in range(count): await process_frame

func _end_of_run_line() -> void:
	var host := _host()
	var flow := Flow.new(host)
	var path := "/v1/leaderboards/" + PAID_BOARD
	var room := "L1L1L1L1L1L1L1L1L1L1L1"
	var entry := Runs.entry_id(room, 1)
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, [], [entry])}
	var line: Control = flow.line_for(_snapshot(room, _paid_final(), _now_iso(-5)), "long-way-home@4")
	root.add_child(line)
	var words := line.find_child("BoardStatusText", true, false) as Label
	_check(not line.visible and words.text.is_empty(), "the end-of-run card never says the time is being checked")
	_check(Runs.on_board(OWNER, PAID_BOARD).any(func(run: Dictionary) -> bool: return run.entry_id == entry), "the finished run is noted for the board screen too")
	await _frames(4)
	_check(host.api.requests.size() == 1 and host.api.requests[0][1] == path, "the line reads its board once: %s" % [host.api.requests])
	_check(not line.visible and not (line.find_child("BoardStatusTurnOff", true, false) as Button).visible, "nor once the board confirms it is checking; no button")
	var reads: int = host.api.requests.size()
	flow.service_home()
	await _frames(2)
	flow._next_check = 0
	flow.service_home()
	await _frames(2)
	_check(host.toasts == [PlayerCopy.BOARD_HOME_CHECKING % "0:49.1"] and host.api.requests.size() == reads, "back on Home it says so once, with no read of its own: %s" % [host.toasts])
	line.queue_free()
	host.toasts.clear()
	# Just finished and not listed yet: the card guesses checking; Home stays quiet.
	var guess_room := "Q1Q1Q1Q1Q1Q1Q1Q1Q1Q1Q1"
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, [], [])}
	Client.shared(host.api, OWNER)._views.clear()
	line = flow.line_for(_snapshot(guess_room, _paid_final(), _now_iso(-1)), "long-way-home@4")
	root.add_child(line)
	await _frames(4)
	_check((line.find_child("BoardStatusText", true, false) as Label).text.is_empty(), "nor for a run a moment old the board does not list yet")
	flow._next_check = 0
	flow.service_home()
	await _frames(3)
	_check(host.toasts.is_empty() and not flow._seen_checking.has(Runs.entry_id(guess_room, 1)), "Home posts nothing on that guess")
	line.queue_free()
	# A run already ranked by the time the card opens again shows its place.
	var ranked_room := "R1R1R1R1R1R1R1R1R1R1R1"
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, [_row(1, Runs.entry_id(ranked_room, 1), 1473)], [])}
	Client.shared(host.api, OWNER)._views.clear()
	line = flow.line_for(_snapshot(ranked_room, _paid_final(), _now_iso(-5)), "long-way-home@4")
	root.add_child(line)
	await _frames(4)
	_check((line.find_child("BoardStatusText", true, false) as Label).text == PlayerCopy.BOARD_LINE_RANKED % ["0:49.1", "1st"], "a ranked run's card names its place")
	line.queue_free()
	# Assisted: no request, a button that turns Forgiving catches off in place.
	host.api.requests.clear()
	line = flow.line_for(_snapshot("S1S1S1S1S1S1S1S1S1S1S1", _relay_final(), _now_iso(-5)), Registry.RELAY)
	root.add_child(line)
	await _frames(3)
	var button := line.find_child("BoardStatusTurnOff", true, false) as Button
	_check((line.find_child("BoardStatusText", true, false) as Label).text == PlayerCopy.BOARD_LINE_ASSISTED and button.visible, "an assisted run says why it can't rank and offers to turn it off")
	_check(host.api.requests.is_empty(), "an assisted run needs no board read")
	host.settings_flow.kept = false
	button.pressed.emit()
	_check(host.toasts == [PlayerCopy.MAIN_34B82590B663] and button.visible and host.saves.data.settings.assistance == true, "a failed save says so and keeps the button")
	host.toasts.clear()
	host.settings_flow.kept = true
	button.pressed.emit()
	_check(host.saves.data.settings.assistance == false and not button.visible and (line.find_child("BoardStatusText", true, false) as Label).text == PlayerCopy.BOARD_LINE_TURNED_OFF, "Turn off saves it and says the next run can count")
	line.queue_free()
	line = flow.line_for(_snapshot("S1S1S1S1S1S1S1S1S1S1S1", _relay_final(), _now_iso(-5)), Registry.RELAY)
	root.add_child(line)
	_check(not (line.find_child("BoardStatusTurnOff", true, false) as Button).visible, "with it already off on this phone there is no button")
	line.queue_free()
	# Leaderboards off on the server: says so, asks nothing.
	host.relay_session.on = false
	host.api.requests.clear()
	line = flow.line_for(_snapshot(room, _paid_final(), _now_iso(-5)), "long-way-home@4")
	root.add_child(line)
	await _frames(3)
	_check((line.find_child("BoardStatusText", true, false) as Label).text == PlayerCopy.BOARD_LINE_OFF and host.api.requests.is_empty(), "with the board off the line says it was not posted")
	line.queue_free()
	var solo := _snapshot(room, _paid_final(), _now_iso())
	solo.guest_id = null
	_check(flow.line_for(solo, "long-way-home@4") == null, "a room without a partner has no line")
	_drop(host)

## Each case its own runs: one pair's runs share one row.
func _fresh_runs() -> void:
	_clear(RUNS_PATH)
	Runs.use_path(RUNS_PATH)

## The end card celebrates the run's place straight away over the room, once.
func _end_of_run_celebration() -> void:
	_clear(RUNS_PATH)
	_clear(PLACINGS_PATH)
	Runs.use_path(RUNS_PATH)
	Placings.use_shared(Placings.new(PLACINGS_PATH))
	var host := _host()
	var room := FakeRoom.new()
	room.host = host
	host.relay_child = room
	root.add_child(room)
	var flow := Flow.new(host)
	var path := "/v1/leaderboards/" + PAID_BOARD
	var three := [_row(1, "01".repeat(16), 900), _row(2, "02".repeat(16), 1200), _row(3, "03".repeat(16), 2000)]
	var first_room := "C1C1C1C1C1C1C1C1C1C1C1"
	var entry := Runs.entry_id(first_room, 1)
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, three, [entry])}
	Client.shared(host.api, OWNER)._views.clear()
	var snapshot := _snapshot(first_room, _paid_final(), _now_iso(-5))
	var line: Control = flow.line_for(snapshot, "long-way-home@4")
	room.card.add_child(line)
	await _frames(5)
	var shown: Node = room.ui.find_child(Celebration.NODE_NAME, false, false)
	_check(shown != null and shown.placing.rank == 3 and shown.placing.entry_id == entry and shown.placing.ticks == 1473 and shown.placing.names == null and not shown.placing.gold_leaf, "once the board is read the place the run gets is celebrated over the room: %s" % [shown.placing if shown != null else {}])
	_check(room.soundscape.cues == ["ui_third"], "with the place's own sound, on the room's soundscape: %s" % [room.soundscape.cues])
	_check(Placings.shared().was_shown(OWNER, entry) and not line.visible, "marked shown, and the card says nothing about the check")
	_check(shown != null and shown.reduced, "under Reduce motion")
	_check(BackLayers.close_top(room.ui) and not BackLayers.close_top(room.ui), "Back closes the celebration, and only it")
	await _frames(1)
	# The card drawn again (the room refreshed, or opened again later): no second one.
	line.queue_free()
	line = flow.line_for(snapshot, "long-way-home@4")
	room.card.add_child(line)
	await _frames(5)
	_check(not Celebration.showing(room.ui) and room.soundscape.cues.size() == 1, "a run is celebrated once")
	# It passes: the read that ranks it queues nothing for Home.
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, [three[0], three[1], _row(3, entry, 1473), _row(4, three[2].entry_id, 2000)], [])}
	await Client.shared(host.api, OWNER).board(PAID_BOARD, true)
	_check(not Placings.shared().has_pending(OWNER), "its confirmation later is no news")
	line.queue_free()
	# A board already read celebrates at once, before the card's own read.
	_fresh_runs()
	var kept_room := "C2C2C2C2C2C2C2C2C2C2C2"
	var kept_entry := Runs.entry_id(kept_room, 1)
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, [_row(1, "01".repeat(16), 2000)], [])}
	await Client.shared(host.api, OWNER).board(PAID_BOARD, true)
	line = flow.line_for(_snapshot(kept_room, _paid_final(), _now_iso(-2)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(1)
	shown = room.ui.find_child(Celebration.NODE_NAME, false, false)
	_check(shown != null and shown.placing.entry_id == kept_entry and shown.placing.rank == 1 and room.soundscape.cues.back() == "ui_first", "the board this phone kept places it first straight away")
	_check(shown != null and shown.placing.gold_leaf and shown.get("_gold"), "a waiting first place is celebrated with the Gold leaf, as the board shows it here")
	shown.find_child("CelebrationViewBoard", true, false).pressed.emit()
	_check(host.boards_viewed.is_empty() and host.relay_child == room, "View board keeps the player in the room")
	await _frames(5)
	_check(not Celebration.showing(room.ui), "the card's own read after it celebrates nothing more")
	Placings.use_shared(Placings.new(PLACINGS_PATH))
	_check(Placings.shared().was_shown(OWNER, kept_entry), "shown survives a restart")
	line.queue_free()
	# View board keeps the room and its card; the board opens over them.
	_fresh_runs()
	room.boards_opened = 0
	var view_room := "C3C3C3C3C3C3C3C3C3C3C3"
	Client.shared(host.api, OWNER)._views.clear()
	line = flow.line_for(_snapshot(view_room, _paid_final(), _now_iso(-2)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(5)
	shown = room.ui.find_child(Celebration.NODE_NAME, false, false)
	_check(shown != null and shown.placing.rank == 1, "a run placing first celebrates")
	if shown != null: shown.find_child("CelebrationViewBoard", true, false).pressed.emit()
	await _frames(2)
	_check(room.boards_opened == 1 and host.boards_viewed.is_empty() and host.relay_child == room and is_instance_valid(line) and line.is_inside_tree(), "View board opens the board over the room and its result card: %d, %s" % [room.boards_opened, host.boards_viewed])
	line.queue_free()
	await _frames(1)
	# A run already confirmed when the card reads its board: its row's names and Gold leaf.
	_fresh_runs()
	var gold_room := "C7C7C7C7C7C7C7C7C7C7C7"
	var gold_row := _row(1, Runs.entry_id(gold_room, 1), 1473)
	gold_row.names = ["Ada", "Bo"]
	gold_row.gold_leaf = true
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, [gold_row], [])}
	Client.shared(host.api, OWNER)._views.clear()
	line = flow.line_for(_snapshot(gold_room, _paid_final(), _now_iso(-2)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(5)
	shown = room.ui.find_child(Celebration.NODE_NAME, false, false)
	_check(shown != null and shown.placing.gold_leaf and shown.placing.names == ["Ada", "Bo"] and not Placings.shared().has_pending(OWNER), "a confirmed first place keeps its Gold leaf and names, celebrated once, here")
	if shown != null: BackLayers.close_top(room.ui)
	line.queue_free()
	await _frames(1)
	# A pair a board this phone read names (another chapter's row of theirs): its
	# waiting run is celebrated with the names the board will give it.
	var client: RefCounted = Client.shared(host.api, OWNER)
	_fresh_runs()
	var relay_room := "R9R9R9R9R9R9R9R9R9R9R9"
	Runs.note(OWNER, _snapshot(relay_room, _relay_final(), "2026-10-20T10:00:00.000Z"), Registry.RELAY)
	var relay_row := _row(4, Runs.entry_id(relay_room, 1), 5000)
	relay_row.names = ["Ada", "Bo"]
	client._views.clear()
	client._views[RELAY_BOARD] = {"at": Time.get_ticks_msec(), "view": _view(RELAY_BOARD, [relay_row], [])}
	var named_room := "C9C9C9C9C9C9C9C9C9C9C9"
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, [_row(1, "01".repeat(16), 2000)], [Runs.entry_id(named_room, 1)])}
	line = flow.line_for(_snapshot(named_room, _paid_final(), _now_iso(-2)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(5)
	shown = room.ui.find_child(Celebration.NODE_NAME, false, false)
	_check(shown != null and shown.placing.rank == 1 and shown.placing.names == ["Ada", "Bo"], "a waiting run of a pair named on another board carries those names: %s" % [shown.placing.names if shown != null else "no celebration"])
	if shown != null: BackLayers.close_top(room.ui)
	line.queue_free()
	await _frames(1)
	# The room changed under the card's read: nothing, and Home can still celebrate it.
	_fresh_runs()
	var swap_room := "C8C8C8C8C8C8C8C8C8C8C8"
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, [_row(1, "01".repeat(16), 2000)], [])}
	Client.shared(host.api, OWNER)._views.clear()
	line = flow.line_for(_snapshot(swap_room, _paid_final(), _now_iso(-2)), "long-way-home@4")
	room.card.add_child(line)
	var other := FakeRoom.new()
	other.host = host
	root.add_child(other)
	host.relay_child = other
	await _frames(5)
	_check(not Celebration.showing(room.ui) and not Celebration.showing(other.ui) and not Placings.shared().was_shown(OWNER, Runs.entry_id(swap_room, 1)), "a card whose room is no longer the open one celebrates nothing")
	host.relay_child = room
	other.queue_free()
	line.queue_free()
	# No celebration: the card gone before the read, a failed read, a place outside the top 10.
	_fresh_runs()
	var gone_room := "C4C4C4C4C4C4C4C4C4C4C4"
	Client.shared(host.api, OWNER)._views.clear()
	line = flow.line_for(_snapshot(gone_room, _paid_final(), _now_iso(-2)), "long-way-home@4")
	room.card.add_child(line)
	line.queue_free()
	await _frames(5)
	_check(not Celebration.showing(room.ui) and not Placings.shared().was_shown(OWNER, Runs.entry_id(gone_room, 1)), "a card gone before its read celebrates nothing, so Home can later")
	var failed_room := "C5C5C5C5C5C5C5C5C5C5C5"
	Client.shared(host.api, OWNER)._views.clear()
	host.api.replies["GET " + path] = {"ok": false, "code": "offline"}
	line = flow.line_for(_snapshot(failed_room, _paid_final(), _now_iso(-2)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(5)
	_check(not Celebration.showing(room.ui) and not Placings.shared().was_shown(OWNER, Runs.entry_id(failed_room, 1)), "no board read, no guess")
	line.queue_free()
	var ten: Array = []
	for index in range(10): ten.append(_row(index + 1, ("%02d" % (index + 11)).repeat(16), 100 + index))
	var slow_room := "C6C6C6C6C6C6C6C6C6C6C6"
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, ten, [])}
	Client.shared(host.api, OWNER)._views.clear()
	line = flow.line_for(_snapshot(slow_room, _paid_final(), _now_iso(-2)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(5)
	_check(not Celebration.showing(room.ui), "a time outside the top 10 celebrates nothing")
	line.queue_free()
	room.queue_free()
	host.relay_child = null
	_drop(host)
	await _frames(1)
	_clear(PLACINGS_PATH)
	Placings.use_shared(Placings.new(PLACINGS_PATH))

func _home_watch() -> void:
	Runs.use_path(RUNS_PATH)
	_clear(RUNS_PATH)
	Runs.use_path(RUNS_PATH)
	var host := _host()
	var flow := Flow.new(host)
	var room := "H1H1H1H1H1H1H1H1H1H1H1"
	var entry := Runs.entry_id(room, 1)
	var path := "/v1/leaderboards/" + PAID_BOARD
	Runs.note(OWNER, _snapshot(room, _paid_final(), _now_iso(-60)), "long-way-home@4")
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, [], [entry])}
	host.free_for_card = false
	flow.service_home()
	await _frames(3)
	_check(host.api.requests.is_empty(), "Home reads nothing while it is busy")
	host.free_for_card = true
	flow._next_check = 0
	flow.service_home()
	await _frames(4)
	_check(host.api.requests.size() == 1 and host.toasts == [PlayerCopy.BOARD_HOME_CHECKING % "0:49.1"], "Home reads the board once and says the time is being checked: %s %s" % [host.api.requests, host.toasts])
	for step in range(3):
		flow.service_home()
		await _frames(2)
	_check(host.api.requests.size() == 1, "every frame after costs nothing")
	flow._next_check = 0
	flow.service_home()
	await _frames(3)
	_check(host.api.requests.size() == 1, "the same board is read again only after READ_MS")
	# Ten minutes on, the run has ranked: the read hands it to Home's celebration and stops.
	flow._next_check = 0
	flow._read_at[PAID_BOARD] = Time.get_ticks_msec() - Flow.READ_MS - 1
	Client.shared(host.api, OWNER)._views.clear()
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, [_row(4, entry, 1473)], [])}
	flow.service_home()
	await _frames(4)
	_check(host.api.requests.size() == 2 and host.toasts.size() == 1, "one more read, no second note")
	_check(Placings.shared().has_pending(OWNER) and Placings.shared().next(OWNER).entry_id == entry, "the ranked run waits for Home's celebration")
	flow._next_check = 0
	flow._read_at.clear()
	flow.service_home()
	await _frames(3)
	_check(host.api.requests.size() == 2, "a settled run is not read again")
	var later := Flow.new(host)
	host.relay_session.on = false
	later.service_home()
	await _frames(2)
	_check(host.api.requests.size() == 2, "with the board off Home reads nothing")
	_drop(host)

## A run the server never takes (backend board.ts submit "not_placed": no
## faster than the pair's own ranked run) shows nothing waiting anywhere: no
## celebration from the kept board or the card's read, and no note on Home.
## A run the board lists waiting that would stand above the pair's row has
## both. `me` is either member: both phones note the run (Runs.note).
func _refused_run(me: String) -> void:
	_fresh_runs()
	_clear(PLACINGS_PATH)
	Placings.use_shared(Placings.new(PLACINGS_PATH))
	var host := _host()
	host.api.player_id = me
	var client: RefCounted = Client.shared(host.api, me)
	var room := FakeRoom.new()
	room.host = host
	host.relay_child = room
	root.add_child(room)
	var flow := Flow.new(host)
	var path := "/v1/leaderboards/" + PAID_BOARD
	var tag := me.left(1)
	# The pair's earlier run, ranked second with the same time (1473 ticks).
	var earlier_room := tag + "E" + "1".repeat(20)
	Runs.note(me, _snapshot(earlier_room, _paid_final(), "2026-10-20T10:00:00.000Z"), "long-way-home@4")
	var top := [_row(1, "01".repeat(16), 900), _row(2, Runs.entry_id(earlier_room, 1), 1473), _row(3, "03".repeat(16), 2000)]
	var refused_room := tag + "N" + "1".repeat(20)
	var refused := Runs.entry_id(refused_room, 1)
	var board := _view(PAID_BOARD, top, [])
	client._views[PAID_BOARD] = {"at": Time.get_ticks_msec(), "view": board}
	host.api.replies["GET " + path] = {"ok": true, "data": board}
	var line: Control = flow.line_for(_snapshot(refused_room, _paid_final(), _now_iso(-5)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(1)
	_check(not Celebration.showing(room.ui), "%s: a run no faster than the pair's ranked run is not celebrated from the kept board" % tag)
	await _frames(5)
	var run: Dictionary = Runs.on_board(me, PAID_BOARD).filter(func(item: Dictionary) -> bool: return item.entry_id == refused)[0]
	_check(not Celebration.showing(room.ui) and not Placings.shared().was_shown(me, refused) and not BoardStatus.stands_waiting(run, board, Time.get_unix_time_from_system(), Runs.on_board(me, PAID_BOARD)), "%s: nor after the card's read, and it never stands waiting" % tag)
	flow._next_check = 0
	flow.service_home()
	await _frames(4)
	_check(host.toasts.is_empty() and not flow._seen_checking.has(refused), "%s: Home says nothing about it: %s" % [tag, host.toasts])
	# A board that lists it waiting anyway (never from the server) still moves nothing.
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, top, [refused])}
	client._views.clear()
	flow._next_check = 0
	flow._read_at.clear()
	flow._settled.clear()
	flow.service_home()
	await _frames(4)
	_check(host.toasts.is_empty() and not flow._seen_checking.has(refused), "%s: a listed run that would not stand above the pair's row has no note either" % tag)
	line.queue_free()
	# A faster run the board lists waiting stands above the pair's row: celebrated, and Home says it.
	# This time the pair's earlier run on this phone is slower (1600 ticks).
	_clear(RUNS_PATH)
	var file := FileAccess.open(RUNS_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema_version": 1, "players": {me: [_run_on(Runs.entry_id(earlier_room, 1), 1600, PARTNER if me == OWNER else OWNER, "2026-10-20T10:00:00.000Z")]}}))
	file.close()
	Runs.use_path(RUNS_PATH)
	var faster_room := tag + "F" + "1".repeat(20)
	var faster := Runs.entry_id(faster_room, 1)
	var slower_top := [_row(1, "01".repeat(16), 900), _row(2, Runs.entry_id(earlier_room, 1), 1600), _row(3, "03".repeat(16), 2000)]
	host.api.replies["GET " + path] = {"ok": true, "data": _view(PAID_BOARD, slower_top, [faster])}
	# The board this phone kept from before the post does not list it: the card's read is fresh, so it hears the post's answer.
	client._views.clear()
	client._views[PAID_BOARD] = {"at": Time.get_ticks_msec(), "view": _view(PAID_BOARD, slower_top, [])}
	line = flow.line_for(_snapshot(faster_room, _paid_final(), _now_iso(-5)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(5)
	var shown: Node = room.ui.find_child(Celebration.NODE_NAME, false, false)
	_check(shown != null and shown.placing.entry_id == faster and shown.placing.rank == 2, "%s: a listed run above the pair's row is celebrated at its place" % tag)
	if shown != null: BackLayers.close_top(room.ui)
	line.queue_free()
	flow._next_check = 0
	flow.service_home()
	await _frames(3)
	_check(host.toasts == [PlayerCopy.BOARD_HOME_CHECKING % "0:49.1"], "%s: and Home says it is being checked: %s" % [tag, host.toasts])
	room.queue_free()
	host.relay_child = null
	_drop(host)
	await _frames(1)
	_fresh_runs()
	_clear(PLACINGS_PATH)
	Placings.use_shared(Placings.new(PLACINGS_PATH))

func _board_reasons() -> void:
	_clear(RUNS_PATH)
	Runs.use_path(RUNS_PATH)
	var api := FakeApi.new()
	root.add_child(api)
	Runs.note(OWNER, _snapshot("A1A1A1A1A1A1A1A1A1A1A1", _relay_final(), "2026-10-20T10:00:00.000Z"), Registry.RELAY)
	api.replies["GET /v1/leaderboards/" + RELAY_BOARD] = {"ok": true, "data": _view(RELAY_BOARD, [], [])}
	var screen := Screen.new()
	screen.client = Client.new(api, OWNER)
	screen.player_id = OWNER
	screen.chapter_filter = func(key: String) -> bool: return key == Registry.RELAY
	root.add_child(screen)
	await _frames(10)
	var own: Node = screen.find_child("LeaderboardOwn", true, false)
	_check(own != null and _texts(own).has(PlayerCopy.LEADERBOARD_OWN_ASSISTED), "Your best from an assisted run says why it has no place: %s" % [_texts(own) if own != null else []])
	screen.close()
	_clear(RUNS_PATH)
	Runs.use_path(RUNS_PATH)
	Runs.note(OWNER, _snapshot("B1B1B1B1B1B1B1B1B1B1B1", _paid_final(), "2026-10-20T10:00:00.000Z"), "long-way-home@4")
	api.replies["GET /v1/leaderboards/" + PAID_BOARD] = {"ok": true, "data": _view(PAID_BOARD, [], [])}
	screen = Screen.new()
	screen.client = Client.new(api, OWNER)
	screen.player_id = OWNER
	screen.chapter_filter = func(key: String) -> bool: return key == "long-way-home@4"
	root.add_child(screen)
	await _frames(10)
	own = screen.find_child("LeaderboardOwn", true, false)
	_check(own != null and _texts(own).has(PlayerCopy.LEADERBOARD_OWN_NOT_LISTED) and not _texts(own).has(PlayerCopy.LEADERBOARD_OWN_ASSISTED), "an older run the board does not list says it didn't make the board")
	screen.close()
	api.queue_free()
	await _frames(2)

func _texts(node: Node) -> Array:
	var result: Array = []
	for label: Node in node.find_children("*", "Label", true, false): result.append(label.text)
	return result

func _save_path(tag: String) -> String:
	return "user://board-feedback-save-%s-%s.json" % [tag, Crypto.new().generate_random_bytes(6).hex_encode()]

func _remove_save(path: String) -> void:
	_clear(path)
	var dir := DirAccess.open("user://")
	if dir == null: return
	for name: String in dir.get_files():
		if name.begins_with(path.get_file() + Storage.UNREADABLE) or name.begins_with(path.get_file() + ".") and name.contains(Storage.UNREADABLE):
			dir.remove(name)

func _open(path: String) -> RefCounted:
	var store := Storage.new(path)
	store.load_data()
	store.start_fresh_if_unreadable()
	return store

## A run that fails its check inside the settle window leaves the board screen
## once a read stops listing it, and stays gone when its board shows again.
func _refused_row() -> void:
	_clear(RUNS_PATH)
	Runs.use_path(RUNS_PATH)
	var api := FakeApi.new()
	root.add_child(api)
	var room := "X1X1X1X1X1X1X1X1X1X1X1"
	var entry := Runs.entry_id(room, 1)
	Runs.note(OWNER, _snapshot(room, _paid_final(), _now_iso(-60)), "long-way-home@4")
	var paid := "GET /v1/leaderboards/" + PAID_BOARD
	api.replies[paid] = {"ok": true, "data": _view(PAID_BOARD, [_row(1, "01".repeat(16), 900)], [entry])}
	api.replies["GET /v1/leaderboards/" + RELAY_BOARD] = {"ok": true, "data": _view(RELAY_BOARD, [], [])}
	var screen := Screen.new()
	screen.client = Client.new(api, OWNER)
	screen.player_id = OWNER
	screen.chapter_key = "long-way-home@4"
	screen.chapter_filter = func(key: String) -> bool: return key in ["long-way-home@4", Registry.RELAY]
	root.add_child(screen)
	await _frames(10)
	var waiting: Node = screen.find_child("LeaderboardRow2", true, false)
	_check(waiting != null and waiting.find_child("LeaderboardWaiting", true, false) != null, "the run waiting for its check stands second with its clock")
	api.replies[paid] = {"ok": true, "data": _view(PAID_BOARD, [_row(1, "01".repeat(16), 900)], [])}
	screen._load(true)
	await _frames(4)
	_check(screen.find_child("LeaderboardWaiting", true, false) == null and screen.find_child("LeaderboardRow2", true, false) == null, "a read that lists it nowhere takes it off at once, quietly")
	screen._choose(Registry.RELAY)
	await _frames(4)
	screen._choose("long-way-home@4")
	await _frames(4)
	_check(screen.find_child("LeaderboardWaiting", true, false) == null and screen.find_child("LeaderboardRow1", true, false) != null, "and it stays off when its board shows again")
	_check(screen.find_child(Celebration.NODE_NAME, true, false) == null, "with nothing to celebrate")
	screen.close()
	api.queue_free()
	await _frames(1)

func _settings_migration() -> void:
	# An existing install from before: Forgiving catches on, no migration mark.
	var path := _save_path("old")
	var old := Storage.new(path)
	old.load_data()
	old.data.settings.photo_prompts = false
	_check(old.data.settings.assistance == true and old.flush(), "an older install's save keeps Forgiving catches on")
	var store := _open(path)
	_check(store.settle_settings(), "the first start of this build switches it off")
	_check(store.data.settings.assistance == false and store.data.settings.photo_prompts == false and store.data[Storage.SETTINGS_MIGRATION_KEY] == Storage.SETTINGS_MIGRATION, "only Forgiving catches changes, and the save is marked")
	var reread := _open(path)
	_check(reread.data.settings.assistance == false and reread.data.get(Storage.SETTINGS_MIGRATION_KEY) == Storage.SETTINGS_MIGRATION, "the switch off is written at once")
	_check(not reread.data.settings.has(Storage.SETTINGS_MIGRATION_KEY) and Storage.default_settings_envelope_valid(Storage.defaults().settings) and Storage.defaults().settings.assistance == true, "the mark sits outside settings; chapter envelopes and defaults() are unchanged")
	# The player turns it back on: their choice stays.
	var next: Dictionary = reread.data.settings.duplicate(true)
	next.assistance = true
	_check(reread.update_values({"settings": next}), "turning it on again saves")
	var again := _open(path)
	_check(not again.settle_settings() and again.data.settings.assistance == true, "a later start keeps the player's choice")
	_remove_save(path)
	# A save read from its backup keeps the note for the player through the switch off.
	path = _save_path("backup")
	var first := Storage.new(path)
	first.load_data()
	first.flush()
	first.flush()
	var broken := FileAccess.open(path, FileAccess.WRITE)
	broken.store_string("{ damaged")
	broken.close()
	var from_backup := Storage.new(path)
	from_backup.load_data()
	var note := from_backup.last_error
	_check(not note.is_empty() and not from_backup.read_only and from_backup.settle_settings() and from_backup.last_error == note and from_backup.data.settings.assistance == false, "the switch off keeps the startup note: %s" % from_backup.last_error)
	_remove_save(path)
	# A brand new install: off, marked in memory, nothing written until the first save.
	path = _save_path("new")
	var fresh := _open(path)
	_check(fresh.fresh and fresh.settle_settings() and fresh.data.settings.assistance == false and fresh.data[Storage.SETTINGS_MIGRATION_KEY] == Storage.SETTINGS_MIGRATION, "a new install starts with it off and marked")
	_check(not FileAccess.file_exists(path), "a new install writes nothing at start")
	_check(fresh.flush() and _open(path).data.settings.assistance == false and not _open(path).settle_settings(), "after its first save it is never migrated again")
	_remove_save(path)
	# A save a newer app wrote is left alone.
	path = _save_path("newer")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 2, "generation": 4, "settings": {"assistance": true}}))
	file.close()
	var newer := _open(path)
	_check(newer.read_only and not newer.settle_settings() and newer.data.settings.assistance == true, "a read-only save is not changed")
	_remove_save(path)
	# A save that could not be read starts over as a new install would.
	path = _save_path("broken")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	var started_over := _open(path)
	_check(started_over.fresh and started_over.settle_settings() and started_over.data.settings.assistance == false, "a save that starts over gets the new player settings too")
	_remove_save(path)

func _cloud_never_turns_it_on() -> void:
	_check(Sources.cloud_values({"assistance": true, "photo_prompts": false}) == {"photo_prompts": false} and Sources.cloud_values({"assistance": false, "haptics": true}) == {"haptics": true}, "Forgiving catches never comes from the cloud, on or off; other settings still follow")
	var bundle := Bundle.collect({"settings": {"assistance": true, "photo_prompts": false}}, 5, {}, {})
	_check(not bundle.settings.values.has("assistance") and bundle.settings.values.photo_prompts == false, "this phone never sends it")
	var older := Bundle.empty()
	older.settings = {"values": {"assistance": true, "photo_prompts": true}, "stamp": 9}
	_check(not Bundle.validated(older).is_empty(), "a copy from an older build that holds it still reads")
	var host := Node.new()
	root.add_child(host)
	var state_path := "user://board-feedback-cloud-state.json"
	_clear(state_path)
	var sources: RefCounted = Sources.new(host, State.new(state_path))
	var fresh_settings: Dictionary = Storage.defaults().settings.duplicate()
	fresh_settings.merge(Storage.NEW_PLAYER_SETTINGS, true)
	_check(sources.settings_stamp(Sources._values(fresh_settings)) == 0, "a new install's untouched settings count as no change, so a restore takes the cloud's Sound and Haptics")
	_clear(state_path)
	host.queue_free()

## A player in two pairs (A with B, then B with C): every row of theirs is lit
## on the board, Your best is the best placed one, and each place is news.
func _shared_player() -> void:
	_fresh_runs()
	_clear(PLACINGS_PATH)
	Placings.use_shared(Placings.new(PLACINGS_PATH))
	var api := FakeApi.new()
	root.add_child(api)
	var with_partner := "W1W1W1W1W1W1W1W1W1W1W1"
	var with_other := "W2W2W2W2W2W2W2W2W2W2W2"
	Runs.note(OWNER, _snapshot(with_partner, _paid_final(), "2026-10-20T10:00:00.000Z"), "long-way-home@4")
	var other := _snapshot(with_other, _paid_final(), "2026-10-21T10:00:00.000Z")
	other.guest_id = OTHER
	Runs.note(OWNER, other, "long-way-home@4")
	var first := Runs.entry_id(with_partner, 1)
	var second := Runs.entry_id(with_other, 1)
	var top := [_row(1, "01".repeat(16), 900), _row(2, second, 1473), _row(3, "03".repeat(16), 1473), _row(4, first, 1473), _row(5, "05".repeat(16), 2000)]
	var view := _view(PAID_BOARD, top, [])
	api.replies["GET /v1/leaderboards/" + PAID_BOARD] = {"ok": true, "data": view}
	var screen := Screen.new()
	screen.client = Client.new(api, OWNER)
	screen.player_id = OWNER
	screen.chapter_filter = func(key: String) -> bool: return key == "long-way-home@4"
	root.add_child(screen)
	await _frames(10)
	var lit: Array = []
	for rank in range(1, 6):
		var row := screen.find_child("LeaderboardRow%d" % rank, true, false) as PanelContainer
		if row != null and (row.get_theme_stylebox("panel") as StyleBoxFlat).bg_color == Rows.MINE_FILL: lit.append(rank)
	_check(lit == [2, 4], "both pairs' rows are lit as this player's: %s" % [lit])
	_check(screen.find_child("LeaderboardRow2", true, false).find_child("LeaderboardReport", true, false) == null and screen.find_child("LeaderboardRow4", true, false).find_child("LeaderboardReport", true, false) == null, "and neither offers Report")
	var own: Node = screen.find_child("LeaderboardOwnRow", true, false)
	_check(own != null and _texts(own).has("2") and not _texts(own).has("4"), "Your best is the best placed of them: %s" % [_texts(own) if own != null else []])
	screen.close()
	# Each place is celebrated once, whoever the partner was.
	_clear(SHARED_PLACINGS_PATH)
	var placings: RefCounted = Placings.new(SHARED_PLACINGS_PATH)
	placings.learn(OWNER, PAID_BOARD, view)
	var news: Array = []
	while placings.has_pending(OWNER):
		var next: Dictionary = placings.next(OWNER)
		news.append([next.rank, next.partner])
		placings.mark_shown(OWNER, next.entry_id)
	news.sort()
	_check(news == [[2, OTHER], [4, PARTNER]], "a celebration for each pair's place: %s" % [news])
	_clear(SHARED_PLACINGS_PATH)
	api.queue_free()
	await _frames(2)

## The platform service as presentation/board_feedback_flow.gd reads it (services/platform_games/platform_games.gd).
class FakeGames extends Node:
	signal changed
	var is_linked := false
	var offers := true
	var links_on_sign_in := true
	var sign_ins := 0
	func kind() -> String: return "play_games"
	func display_name() -> String: return PlayerCopy.PLATFORM_GAMES_PLAY_GAMES
	func offered() -> bool: return offers
	func linked() -> bool: return is_linked
	var exempt := false
	var relinks := 0
	func can_post() -> bool: return is_linked or exempt
	var signed := false
	func signed_in() -> bool: return signed
	func server_refused() -> void: is_linked = false
	func retry() -> void:
		relinks += 1
		is_linked = true
	## The leaderboard screen's platform board button asks this (presentation/platform_board_button.gd); no board here.
	func board_offered(_board: String) -> bool: return false
	func sign_in_now() -> void:
		sign_ins += 1
		await Engine.get_main_loop().process_frame
		if links_on_sign_in:
			is_linked = true
			changed.emit()

## While the server posts only runs whose players both have a platform account
## (backend leaderboards/platform-rule.ts): the end card asks it to post the
## run, says who must sign in, offers Sign in to this player, and no surface
## calls a refused run waiting.
func _platform_rule() -> void:
	var now := Time.get_unix_time_from_system()
	# The state, shared by every surface.
	var refused := _run_on("ab".repeat(16), 1250, PARTNER, _now_iso(-30))
	refused.refused = Runs.REFUSED_YOU
	var empty := _view(PAID_BOARD, [], [])
	var status := BoardStatus.of_run(refused, true, empty, now, [refused])
	_check(status.state == BoardStatus.PLATFORM and status.refused == Runs.REFUSED_YOU, "a refused run says so, never checking: %s" % [status])
	_check(BoardStatus.of_run(refused, true, {}, now).state == BoardStatus.PLATFORM, "also with no board read")
	_check(BoardStatus.of_run(refused, true, _view(PAID_BOARD, [], [refused.entry_id]), now, [refused]).state == BoardStatus.CHECKING, "a board that lists it still wins")
	_check(BoardStatus.shown_rows(empty, [refused], now).is_empty() and not BoardStatus.stands_waiting(refused, empty, now, [refused]), "it never stands on the board as waiting, so no clock, card, celebration or Home note")
	_check(Line.text(status, "Play Games") == PlayerCopy.BOARD_LINE_PLATFORM_YOU % "Play Games" and Line.text({"state": BoardStatus.PLATFORM, "refused": Runs.REFUSED_PARTNER}) == PlayerCopy.BOARD_LINE_PLATFORM_PARTNER, "the line says who must sign in")
	var words := [PlayerCopy.BOARD_LINE_PLATFORM_YOU, PlayerCopy.BOARD_LINE_PLATFORM_PARTNER, PlayerCopy.BOARD_LINE_SIGN_IN, PlayerCopy.LEADERBOARD_OWN_PLATFORM_YOU, PlayerCopy.LEADERBOARD_OWN_PLATFORM_PARTNER]
	_check(words.all(func(text: String) -> bool: return not text.is_empty() and not "—" in text and not "–" in text and not " - " in text), "the new words have no dashes")
	# Kept on the run, with its room, and read back checked.
	_fresh_runs()
	var room_one := "P1P1P1P1P1P1P1P1P1P1P1"
	var entry_one := Runs.entry_id(room_one, 1)
	Runs.note(OWNER, _snapshot(room_one, _paid_final(), _now_iso(-5)), "long-way-home@4")
	_check(not Runs.set_refused(OWNER, entry_one, Runs.REFUSED_YOU, "bad") and Runs.set_refused(OWNER, entry_one, Runs.REFUSED_YOU, room_one), "a refusal needs the run's room")
	Runs.use_path(RUNS_PATH)
	var kept: Dictionary = Runs.runs_of(OWNER)[0]
	_check(kept.refused == Runs.REFUSED_YOU and kept.room == room_one and Runs.refused_by_me(OWNER).size() == 1, "it survives a restart: %s" % [kept])
	_check(BoardStatus.newest_waiting(OWNER, {}, now, Flow.WATCH_SECONDS).is_empty(), "Home never watches it")
	Runs.set_refused(OWNER, entry_one, "")
	_check(Runs.runs_of(OWNER)[0].refused == "" and not Runs.runs_of(OWNER)[0].has("room"), "posted: the mark and its room go")
	var file := FileAccess.open(RUNS_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema_version": 1, "players": {OWNER: [{"board": PAID_BOARD, "entry_id": entry_one, "ticks": 5, "assisted": false, "refused": "everyone", "room": 7}]}}))
	file.close()
	Runs.use_path(RUNS_PATH)
	_check(Runs.runs_of(OWNER)[0].refused == "" and not Runs.runs_of(OWNER)[0].has("room"), "a mark that is not one is dropped")
	# A run on a level that has left the game goes quietly: no board is left to check it, so Home never speaks of it.
	file = FileAccess.open(RUNS_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema_version": 1, "players": {OWNER: [{"board": PAID_BOARD, "entry_id": entry_one, "ticks": 5, "assisted": false, "finished_at": _now_iso(-90)},
		{"board": "a-level-long-gone@3", "entry_id": "9".repeat(32), "ticks": 5, "assisted": false, "finished_at": _now_iso(-30)}]}}))
	file.close()
	Runs.use_path(RUNS_PATH)
	_check(Runs.runs_of(OWNER).size() == 2 and BoardStatus.newest_waiting(OWNER, {}, now, Flow.WATCH_SECONDS).get("entry_id") == entry_one, "a run on a level that is gone is never the one waited for")
	# The end card. A finished run posts from this phone's own copies of its turns.
	for room_id: String in [room_one, "P2P2P2P2P2P2P2P2P2P2P2", "P3P3P3P3P3P3P3P3P3P3P3", "P4P4P4P4P4P4P4P4P4P4P0", "P4P4P4P4P4P4P4P4P4P4P1", "P6P6P6P6P6P6P6P6P6P6P6"]: _keep_run(room_id)
	_fresh_runs()
	_clear(PLACINGS_PATH)
	Placings.use_shared(Placings.new(PLACINGS_PATH))
	var host := _host()
	host.relay_session.platform = true
	var room := FakeRoom.new()
	room.host = host
	host.relay_child = room
	root.add_child(room)
	var flow := Flow.new(host)
	var board_path := "/v1/leaderboards/" + PAID_BOARD
	host.api.replies["GET " + board_path] = {"ok": true, "data": _view(PAID_BOARD, [_row(1, "01".repeat(16), 2000)], [])}
	Client.shared(host.api, OWNER)._views.clear()
	host.api.replies["POST " + Client.POST_PATH] = {"ok": true, "data": {"schema_version": 1, "status": "platform_required", "you": false, "partner": true}}
	var line: Control = flow.line_for(_snapshot(room_one, _paid_final(), _now_iso(-5)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(5)
	var text := line.find_child("BoardStatusText", true, false) as Label
	_check(text.text == PlayerCopy.BOARD_LINE_PLATFORM_YOU % PlayerCopy.PLATFORM_GAMES_PLAY_GAMES and line.visible, "this player without an account is asked to sign in: %s" % text.text)
	_check(host.api.requests.size() == 2 and host.api.requests[0][1] == board_path and host.api.requests[1][0] == "POST" and host.api.requests[1][1] == Client.POST_PATH + "/" + room_one and host.api.requests[1][2].has("checkpoint"), "the card's board read, then one post of the room it did not list: %s" % [host.api.requests])
	_check(not Celebration.showing(room.ui) and not Placings.shared().was_shown(OWNER, entry_one), "and nothing celebrated, though it would place first")
	_check(not (line.find_child("BoardStatusSignIn", true, false) as Button).visible, "with no platform service on this phone, no Sign in button")
	_check(Runs.runs_of(OWNER)[0].refused == Runs.REFUSED_YOU, "the run is noted refused")
	line.queue_free()
	# Drawn again this session: not asked again.
	line = flow.line_for(_snapshot(room_one, _paid_final(), _now_iso(-5)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(5)
	_check(host.api.requests.filter(func(request: Array) -> bool: return request[0] == "POST").size() == 1 and (line.find_child("BoardStatusText", true, false) as Label).text == PlayerCopy.BOARD_LINE_PLATFORM_YOU % PlayerCopy.PLATFORM_GAMES_PLAY_GAMES, "the card drawn again keeps its line and asks nothing new")
	line.queue_free()
	# The partner is the one missing.
	var room_two := "P2P2P2P2P2P2P2P2P2P2P2"
	host.api.replies["POST " + Client.POST_PATH] = {"ok": true, "data": {"schema_version": 1, "status": "platform_required", "you": true, "partner": false}}
	line = flow.line_for(_snapshot(room_two, _paid_final(), _now_iso(-5)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(5)
	_check((line.find_child("BoardStatusText", true, false) as Label).text == PlayerCopy.BOARD_LINE_PLATFORM_PARTNER and not (line.find_child("BoardStatusSignIn", true, false) as Button).visible, "a partner without an account: says so, no button for this player")
	line.queue_free()
	# Sign in on the card: the same sign-in as Settings, then the run posts and goes on as any run.
	# In place of the app's own service (an autoload) while this part runs.
	var real: Node = root.get_node_or_null("PlatformGames")
	if real != null: root.remove_child(real)
	var games := FakeGames.new()
	games.name = "PlatformGames"
	root.add_child(games)
	var room_three := "P3P3P3P3P3P3P3P3P3P3P3"
	var entry_three := Runs.entry_id(room_three, 1)
	host.api.replies["POST " + Client.POST_PATH] = {"ok": true, "data": {"schema_version": 1, "status": "platform_required", "you": false, "partner": true}}
	line = flow.line_for(_snapshot(room_three, _paid_final(), _now_iso(-5)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(5)
	var sign_in := line.find_child("BoardStatusSignIn", true, false) as Button
	_check(sign_in.visible and sign_in.text == PlayerCopy.BOARD_LINE_SIGN_IN, "with the service offered, Sign in shows")
	games.links_on_sign_in = false
	sign_in.pressed.emit()
	sign_in.pressed.emit()
	await _frames(4)
	_check(games.sign_ins == 1 and sign_in.visible and not sign_in.disabled, "one sign-in per tap; cancelled, the button comes back")
	games.links_on_sign_in = true
	host.api.requests.clear()
	host.api.replies["POST " + Client.POST_PATH] = {"ok": true, "data": {"schema_version": 1, "status": "posted"}}
	host.api.replies["GET " + board_path] = {"ok": true, "data": _view(PAID_BOARD, [_row(1, "01".repeat(16), 2000)], [entry_three])}
	sign_in.pressed.emit()
	await _frames(10)
	var posts: Array = host.api.requests.filter(func(request: Array) -> bool: return request[0] == "POST")
	_check(posts.any(func(request: Array) -> bool: return request[1] == Client.POST_PATH + "/" + room_three), "linked, it posts the run again: %s" % [host.api.requests])
	_check(_kept(OWNER, entry_three).refused == "" and not line.visible, "posted: no mark, and the card says nothing about the check")
	var shown: Node = room.ui.find_child(Celebration.NODE_NAME, false, false)
	_check(shown != null and shown.placing.entry_id == entry_three and shown.placing.rank == 1, "and its place is celebrated as for any run")
	# Linking also posted the earlier refused run of this player (Settings links the same way).
	_check(posts.any(func(request: Array) -> bool: return request[1] == Client.POST_PATH + "/" + room_one) and _kept(OWNER, entry_one).refused == "", "this player's other refused run went again once linked: %s" % [posts])
	_check(not posts.any(func(request: Array) -> bool: return request[1] == Client.POST_PATH + "/" + room_two), "a run only the partner kept off is not this player's to post")
	BackLayers.close_top(room.ui)
	line.queue_free()
	await _frames(1)
	# Both linked: the final turn posted it, the card's read lists it, so the route is never asked.
	var listed_room := "P5P5P5P5P5P5P5P5P5P5P5"
	host.api.requests.clear()
	host.api.replies["GET " + board_path] = {"ok": true, "data": _view(PAID_BOARD, [_row(1, "01".repeat(16), 2000)], [Runs.entry_id(listed_room, 1)])}
	line = flow.line_for(_snapshot(listed_room, _paid_final(), _now_iso(-5)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(8)
	_check(host.api.requests.size() == 1 and host.api.requests[0][0] == "GET", "a run the board lists needs no post: %s" % [host.api.requests])
	shown = room.ui.find_child(Celebration.NODE_NAME, false, false)
	_check(shown != null and shown.placing.entry_id == Runs.entry_id(listed_room, 1), "and its place is celebrated once the read lists it")
	BackLayers.close_top(room.ui)
	line.queue_free()
	await _frames(1)
	# A post the server did not confirm (not placed, or no answer): no celebration from the guess.
	for reply: Dictionary in [{"ok": true, "data": {"schema_version": 1, "status": "not_placed"}}, {"ok": false, "status": 503, "code": "unavailable"}]:
		var unsure_room := "P4P4P4P4P4P4P4P4P4P4P%d" % int(reply.ok)
		host.api.replies["POST " + Client.POST_PATH] = reply
		host.api.replies["GET " + board_path] = {"ok": true, "data": _view(PAID_BOARD, [_row(1, "01".repeat(16), 2000)], [])}
		line = flow.line_for(_snapshot(unsure_room, _paid_final(), _now_iso(-5)), "long-way-home@4")
		room.card.add_child(line)
		await _frames(8)
		_check(not Celebration.showing(room.ui) and _kept(OWNER, Runs.entry_id(unsure_room, 1)).refused == "", "a run the server did not confirm is not celebrated from a guess: %s" % [reply])
		line.queue_free()
	# The partner who did not take the final turn opens the card hours later: still asked, and still told to sign in.
	var late_room := "P6P6P6P6P6P6P6P6P6P6P6"
	host.api.requests.clear()
	host.api.replies["GET " + board_path] = {"ok": true, "data": _view(PAID_BOARD, [_row(1, "01".repeat(16), 2000)], [])}
	host.api.replies["POST " + Client.POST_PATH] = {"ok": true, "data": {"schema_version": 1, "status": "platform_required", "you": false, "partner": true}}
	games.is_linked = false
	line = flow.line_for(_snapshot(late_room, _paid_final(), _now_iso(-3 * 3600)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(8)
	_check(host.api.requests.any(func(request: Array) -> bool: return request[0] == "POST" and request[1] == Client.POST_PATH + "/" + late_room) and (line.find_child("BoardStatusText", true, false) as Label).text == PlayerCopy.BOARD_LINE_PLATFORM_YOU % PlayerCopy.PLATFORM_GAMES_PLAY_GAMES, "a run finished hours ago is still posted or explained: %s" % [host.api.requests])
	line.queue_free()
	# One the board rules out (ten faster runs) is never asked about.
	var slow_room := "P7P7P7P7P7P7P7P7P7P7P7"
	var ten: Array = []
	for index in range(10): ten.append(_row(index + 1, "%032x" % (index + 1), 100 + index))
	host.api.requests.clear()
	host.api.replies["GET " + board_path] = {"ok": true, "data": _view(PAID_BOARD, ten, [])}
	line = flow.line_for(_snapshot(slow_room, _paid_final(), _now_iso(-3 * 3600)), "long-way-home@4")
	room.card.add_child(line)
	await _frames(8)
	_check(not host.api.requests.any(func(request: Array) -> bool: return request[0] == "POST"), "a run the board rules out needs no post")
	line.queue_free()
	games.is_linked = true
	# A board read that lists a refused run takes its mark off (the partner linked and posted).
	Runs.note(OWNER, _snapshot(room_two, _paid_final(), _now_iso(-5)), "long-way-home@4")
	_check(_kept(OWNER, Runs.entry_id(room_two, 1)).refused == Runs.REFUSED_PARTNER, "the partner's refusal is still noted")
	host.api.replies["GET " + board_path] = {"ok": true, "data": _view(PAID_BOARD, [], [Runs.entry_id(room_two, 1)])}
	await Client.shared(host.api, OWNER).board(PAID_BOARD, true)
	_check(_kept(OWNER, Runs.entry_id(room_two, 1)).refused == "", "listed on a board read, its mark goes")
	# Already linked (Settings, or the quiet sign-in at launch): Home posts this player's refused runs once a session.
	Runs.set_refused(OWNER, entry_one, Runs.REFUSED_YOU, room_one)
	host.api.requests.clear()
	host.api.replies["POST " + Client.POST_PATH] = {"ok": true, "data": {"schema_version": 1, "status": "posted"}}
	var home := Flow.new(host)
	home.service_home()
	await _frames(4)
	_check(host.api.requests.any(func(request: Array) -> bool: return request[0] == "POST" and request[1] == Client.POST_PATH + "/" + room_one) and _kept(OWNER, entry_one).refused == "", "Home posts a linked player's refused run: %s" % [host.api.requests])
	host.api.requests.clear()
	Runs.set_refused(OWNER, entry_one, Runs.REFUSED_YOU, room_one)
	home._next_check = 0
	home.service_home()
	await _frames(4)
	_check(not host.api.requests.any(func(request: Array) -> bool: return request[0] == "POST"), "once a session")
	# A run whose room left the server, or that the server never takes, is let go: nothing posts it again.
	for refusal: Dictionary in [{"ok": false, "status": 410, "code": "replay_transferred"}, {"ok": false, "status": 404, "code": "room_not_found"}, {"ok": false, "status": 422, "code": "run_mismatch"}]:
		Runs.set_refused(OWNER, entry_one, Runs.REFUSED_YOU, room_one)
		host.api.requests.clear()
		host.api.replies["POST " + Client.POST_PATH] = refusal
		var gone := Flow.new(host)
		gone.service_home()
		await _frames(4)
		gone._next_check = 0
		gone.service_home()
		await _frames(4)
		_check(host.api.requests.filter(func(request: Array) -> bool: return request[0] == "POST").size() == 1 and Runs.refused_by_me(OWNER).is_empty(), "%s ends the reposts: %s" % [refusal.code, host.api.requests])
	# Another refusal (a page that is not the server's, an update needed) keeps the run for the next start and asks no more now.
	for refusal: Dictionary in [{"ok": false, "status": 404, "code": "invalid_response"}, {"ok": false, "status": 403, "code": "client_update_required"}]:
		Runs.set_refused(OWNER, entry_one, Runs.REFUSED_YOU, room_one)
		host.api.requests.clear()
		host.api.replies["POST " + Client.POST_PATH] = refusal
		var held := Flow.new(host)
		held.service_home()
		await _frames(4)
		held._next_check = 0
		held.service_home()
		await _frames(4)
		_check(host.api.requests.filter(func(request: Array) -> bool: return request[0] == "POST").size() == 1 and Runs.refused_by_me(OWNER).size() == 1, "%s waits for the next start: %s" % [refusal.code, host.api.requests])
	# No answer: the run goes again, only after a wait.
	host.api.requests.clear()
	host.api.replies["POST " + Client.POST_PATH] = {"ok": false, "status": 0, "code": "connection_interrupted"}
	var unreached := Flow.new(host)
	unreached.service_home()
	await _frames(4)
	unreached._next_check = 0
	unreached.service_home()
	await _frames(4)
	_check(host.api.requests.filter(func(request: Array) -> bool: return request[0] == "POST").size() == 1, "no answer is not asked again at the next look: %s" % [host.api.requests])
	unreached._next_check = 0
	unreached._next_sweep = 0
	host.api.replies["POST " + Client.POST_PATH] = {"ok": true, "data": {"schema_version": 1, "status": "posted"}}
	unreached.service_home()
	await _frames(4)
	_check(Runs.refused_by_me(OWNER).is_empty(), "after the wait it posts")
	# A tester plays with no link: the server takes their runs anyway, so their refused run goes again with no sign-in.
	games.is_linked = false
	games.exempt = true
	Runs.set_refused(OWNER, entry_one, Runs.REFUSED_YOU, room_one)
	host.api.requests.clear()
	var tester := Flow.new(host)
	tester.service_home()
	await _frames(4)
	_check(host.api.requests.any(func(request: Array) -> bool: return request[0] == "POST" and request[1] == Client.POST_PATH + "/" + room_one) and _kept(OWNER, entry_one).refused == "", "an exempt player's refused run posts with no link: %s" % [host.api.requests])
	games.exempt = false
	# Linked here but the server has no link for this player: link again, post once more, never loop.
	games.is_linked = true
	Runs.set_refused(OWNER, entry_one, Runs.REFUSED_YOU, room_one)
	host.api.requests.clear()
	host.api.replies["POST " + Client.POST_PATH] = {"ok": true, "data": {"schema_version": 1, "status": "platform_required", "you": false, "partner": true}}
	await Flow.new(host)._post(Client.shared(host.api, OWNER), _kept(OWNER, entry_one), room_one)
	var again: Array = host.api.requests.filter(func(request: Array) -> bool: return request[0] == "POST")
	_check(games.relinks == 1 and again.size() == 2, "a link the server lacks is made again and the run posted once more: %s" % [again.size()])
	# The rule off again: no run stays marked.
	host.relay_session.platform = false
	home._next_check = 0
	home.service_home()
	await _frames(2)
	_check(Runs.refused_by_me(OWNER).is_empty() and _kept(OWNER, entry_one).refused == "", "with the rule off the marks go")
	host.relay_session.platform = true
	# Your best on the board screen says who must sign in.
	_fresh_runs()
	Runs.note(OWNER, _snapshot(room_one, _paid_final(), _now_iso(-5)), "long-way-home@4")
	Runs.set_refused(OWNER, entry_one, Runs.REFUSED_YOU, room_one)
	var api := FakeApi.new()
	root.add_child(api)
	api.replies["GET " + board_path] = {"ok": true, "data": _view(PAID_BOARD, [], [])}
	var screen := Screen.new()
	screen.client = Client.new(api, OWNER)
	screen.player_id = OWNER
	screen.chapter_filter = func(key: String) -> bool: return key == "long-way-home@4"
	root.add_child(screen)
	await _frames(10)
	var own: Node = screen.find_child("LeaderboardOwn", true, false)
	_check(own != null and _texts(own).has(PlayerCopy.LEADERBOARD_OWN_PLATFORM_YOU % PlayerCopy.PLATFORM_GAMES_PLAY_GAMES), "Your best says to sign in: %s" % [_texts(own) if own != null else []])
	_check(not (screen.find_child("LeaderboardChecking", true, false) as Control).visible and screen.find_child("LeaderboardRow1", true, false) == null, "no waiting row and no checking card for it")
	# Already signed in to the platform: never told to sign in, but that the link is being made.
	var fake := root.get_node_or_null("PlatformGames")
	if fake != null and fake.has_method("can_post"):
		fake.signed = true
		screen._load(true)
		await _frames(6)
		_check(_texts(screen.find_child("LeaderboardOwn", true, false)).has(PlayerCopy.LEADERBOARD_OWN_PLATFORM_LINKING % PlayerCopy.PLATFORM_GAMES_PLAY_GAMES) and not _texts(screen.find_child("LeaderboardOwn", true, false)).has(PlayerCopy.LEADERBOARD_OWN_PLATFORM_YOU % PlayerCopy.PLATFORM_GAMES_PLAY_GAMES), "a signed-in player is never asked to sign in")
		fake.signed = false
	screen.close()
	api.queue_free()
	root.remove_child(games)
	games.queue_free()
	if real != null: root.add_child(real)
	OpenTurnStore.erase_owner(OWNER)
	room.queue_free()
	_drop(host)
	await _frames(2)

## This phone's copies of Long Way Home's finished run in `room`: every turn, every stage's
## checkpoint and the final one, as a room played here leaves them.
func _keep_run(room: String) -> void:
	var store := OpenTurnStore.new(OWNER, room)
	var stage: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/long-way-home-v4-final-checkpoint.json"))
	var final := stage
	while stage.get("proof") is Dictionary and not stage.proof.is_empty():
		for turn: Dictionary in stage.proof.turns: _check(store.keep_turn(int(stage.stage_index) - 1, turn), "The phone keeps a turn of the run")
		_check(store.keep_checkpoint(stage), "The phone keeps the stage's checkpoint")
		stage = stage.proof.checkpoint
	_check(store.keep_final(final), "The phone keeps the finished run")

func _kept(owner: String, entry: String) -> Dictionary:
	for run: Dictionary in Runs.runs_of(owner):
		if run.entry_id == entry: return run
	return {}
