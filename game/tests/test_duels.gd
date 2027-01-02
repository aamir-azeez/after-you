extends SceneTree
## Duels on the phone: what services/duel_model.gd says about a duel, how
## services/duels_client.gd checks and keeps the server's answers (the duel
## rooms and duel clears it saves), and the pages' states (presentation/duels/):
## the lobby's party, challenges and tiles, the duel page with times, the
## result page with the real pay lines, the party page, Start a duel, Race a
## recorded run, Home's Duels row and the Duel tag. Every request goes to a
## fake transport; synthetic ids only.
const BackLayers = preload("res://presentation/back_layers.gd")
const Driver = preload("res://tests/world_picker_driver.gd")
const DuelModel = preload("res://services/duel_model.gd")
const Client = preload("res://services/duels_client.gd")
const Lobby = preload("res://presentation/duels/duels_screen.gd")
const DuelPage = preload("res://presentation/duels/duel_page.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const BlobCodec = preload("res://services/blob_codec.gd")
const TheirRun = preload("res://services/duel_their_run.gd")
const ResultPage = preload("res://presentation/duels/duel_result_page.gd")
const PartyPage = preload("res://presentation/duels/duel_party_page.gd")
const ChallengePage = preload("res://presentation/duels/duel_challenge_page.gd")
const GhostPage = preload("res://presentation/duels/duel_ghost_page.gd")
const Picker = preload("res://presentation/duels/duel_race_picker.gd")
const HomeMenu = preload("res://presentation/home_menu.gd")
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Registry = preload("res://services/chapter_registry.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const HintReads = preload("res://services/duel_hint_reads.gd")
const ME := "MMMMMMMMMMMMMMMMMMMMMM"
const MAYA := "AAAAAAAAAAAAAAAAAAAAAA"
const FINN := "FFFFFFFFFFFFFFFFFFFFFF"
const NOOR := "NNNNNNNNNNNNNNNNNNNNNN"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
## Long Way Home's current board (its mirrors went solid, so it opened again by definition).
var BOARD := Runs.board_key("long-way-home@4")
const SAVE_PATH := "user://duels-test.json"
const DUEL := "d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0d0"

var checks := 0
var failures := 0
func _initialize() -> void: _run.call_deferred()
func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay: failures += 1; push_error(message)

class FakeApi extends Node:
	var replies: Dictionary = {}
	var requests: Array = []
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		var name: String = {HTTPClient.METHOD_GET: "GET", HTTPClient.METHOD_POST: "POST"}.get(method, "?")
		requests.append([name, path, body])
		await Engine.get_main_loop().process_frame
		return replies.get(name + " " + path, {"ok": false, "code": "not_found"}).duplicate(true)

func _name_of(id: Variant) -> String:
	return {ME: PlayerCopy.DUEL_YOU, MAYA: "Maya", FINN: "Finn", NOOR: "Noor"}.get(id, "")

## A duel as the server sends it (backend duels/model.ts DuelView), from this player's side 0.
func _wire(status: String = "running", overrides: Dictionary = {}) -> Dictionary:
	var view := {"schema_version": 1, "duel_id": DUEL, "kind": "friend", "board": BOARD, "status": status, "steps": 12,
		"created_ms": 1, "accepted_ms": 2, "updated_ms": 3, "mine": 0, "ghost": null, "result": null, "eligible": true,
		"sides": [
			{"members": [ME, MAYA], "you": true, "steps": 3, "ticks": 3240, "turn": 0, "finished": false, "left": false, "check": "none", "room_id": ROOM, "invite_code": "abcdefabcdefabcdefab", "hosting": true},
			{"members": [FINN, null], "you": false, "steps": 2, "ticks": 2760, "turn": 1, "finished": false, "left": false, "check": "none"}]}
	view.merge(overrides, true)
	return view

func _run() -> void:
	_clear(SAVE_PATH)
	_model()
	_hint_reads()
	await _compared()
	await _client()
	await _their_run()
	await _pages()
	await _home()
	_clear(SAVE_PATH)
	print("AFTER YOU DUELS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _model() -> void:
	var view := Client.valid_view(_wire())
	_check(not view.is_empty(), "a running duel reads")
	_check(DuelModel.time_text(3240) == "1:48.0" and DuelModel.time_text(2760) == "1:32.0", "times read as the board shows them")
	_check(DuelModel.time_text(0) == "–", "a side that played nothing has no time, not 0:00.0")
	_check(DuelModel.pair_title(view, 0, _name_of) == "You + Maya", "your pair reads You + Maya")
	_check(DuelModel.pair_title(view, 1, _name_of) == "Finn + Finn's friend", "a player the server did not name reads as Finn's friend: " + DuelModel.pair_title(view, 1, _name_of))
	_check(DuelModel.turn_line(view, 0, _name_of) == PlayerCopy.DUEL_YOUR_TURN and DuelModel.turn_line(view, 1, _name_of) == PlayerCopy.DUEL_WAITING_FOR % PlayerCopy.DUEL_PARTNER, "whose turn each pair shows")
	_check(DuelModel.action(view, ME) == "play" and DuelModel.action(view, MAYA) == "open", "Play for the player whose turn it is, Open for the partner")
	var level := Client.valid_view(_wire("running", {"sides": [_wire().sides[0].merged({"steps": 2, "ticks": 3000}, true), _wire().sides[1].merged({"steps": 2, "ticks": 3360}, true)]}))
	_check(DuelModel.ahead_line(level) == PlayerCopy.DUEL_AHEAD % ["0:12.0", 2], "ahead once both pairs finished the same stage: " + DuelModel.ahead_line(level))
	_check(DuelModel.ahead_line(view) == "", "no ahead line mid stage")
	_check(DuelModel.margin_text(720) == PlayerCopy.DUEL_MARGIN_SECONDS % 24 and DuelModel.margin_text(2) == PlayerCopy.DUEL_MARGIN_HUNDREDTHS % (2.0 / 30.0), "the gap reads seconds, or hundredths under a tenth")
	var won := Client.valid_view(_wire("decided", {"result": {"outcome": "won", "reason": "faster", "margin_ticks": 720, "decided_ms": 9}}))
	_check(DuelModel.result_title(won, _name_of) == "You and Maya won" and DuelModel.result_line(won) == PlayerCopy.DUEL_FASTER % (PlayerCopy.DUEL_MARGIN_SECONDS % 24), "the result title and line")
	_check(DuelModel.result_cue(won) == "ui_first" and SoundCues.CUES.ui_first.get("fixed", false), "a won result sounds the first place bell, a fixed cue")
	_check(DuelModel.action(won, ME) == "result", "a decided duel is a result tile")
	var checking := Client.valid_view(_wire("running", {"sides": [_wire().sides[0].merged({"finished": true, "check": "waiting"}, true), _wire().sides[1]]}))
	_check(DuelModel.result_title(checking, _name_of) == PlayerCopy.DUEL_CHECKING_TITLE and DuelModel.result_line(checking) == PlayerCopy.DUEL_CHECKING_LINE, "a finished pair waits for the check")
	_check(DuelModel.result_cue(checking) == "" and DuelModel.result_cue(Client.valid_view(_wire("decided", {"result": {"outcome": "lost", "reason": "faster", "margin_ticks": 30, "decided_ms": 9}}))) == "", "a result still checked or lost sounds nothing")
	var pay := {"turns": 6, "plain": 600, "blooms": 111, "duel": 300, "duel_percent": 50, "boost": 60, "boost_percent": 10, "total": 1071}
	var lines := DuelModel.pay_lines(pay, {"amount": 250, "counted": true, "reason": ""})
	_check(lines.total == 1321 and lines.lines.size() == 4 and lines.lines[1][0] == PlayerCopy.DUEL_PAY_PREMIUM % 50 and lines.lines[3][0] == PlayerCopy.DUEL_PAY_WIN, "the real pay: turns, duel bonus, boost, win bonus: %s" % lines)
	var quiet := DuelModel.pay_lines(pay, {}, false)
	_check(quiet.total == 1071 and quiet.lines.size() == 2, "where Full Journey is not named, the boost folds into the turns line")
	_check(DuelModel.pay_lines({}, {"amount": 0, "counted": false, "reason": "same_pair"}).lines[0][0] == PlayerCopy.DUEL_PAY_WIN_SAME, "a win that did not count says why")
	_check(DuelModel.pay_lines({}, {"amount": 125, "counted": true, "reason": "repeat_pair"}).lines[0] == [PlayerCopy.DUEL_PAY_WIN_SMALLER, 125], "a repeat win over the same pair says its bonus is smaller")
	# A public win's goals line, from the server's answers: the second win over a pair that week, the third, and the next week.
	var goals: Array = [{"amount": 0, "counted": false, "reason": "same_pair"}, {"amount": 0, "counted": false, "reason": "same_pair", "goal_reason": "same_pair"}, {"amount": 250, "counted": true}]
	_check(goals.map(func(answer: Dictionary) -> String: return DuelModel.goal_line(Client._bonus(answer))) == ["", PlayerCopy.PUBLIC_WIN_NOT_COUNTED, ""], "only a win past two over the same pair a week says it counts toward no goal")
	var ghost := Client.valid_view(_wire("running", {"kind": "ghost", "ghost": {"source": "developer", "ticks": 3000, "rank": null, "names": null}, "sides": [_wire().sides[0], null]}))
	_check(not ghost.is_empty() and DuelModel.pair_title(ghost, 1, _name_of) == PlayerCopy.DUEL_GHOST_PAIR and DuelModel.lane(ghost, 1).ticks == 3000 and DuelModel.lane(ghost, 1).played == 12, "a ghost race with no splits shows the recorded run's whole time")
	var ghost_checking := Client.valid_view(_wire("running", {"kind": "ghost", "ghost": {"source": "developer", "ticks": 3000, "rank": null, "names": null}, "sides": [_wire().sides[0].merged({"finished": true, "check": "waiting"}, true), null]}))
	_check(DuelModel.result_title(ghost_checking, _name_of) == PlayerCopy.DUEL_CHECKING_RUN_TITLE and DuelModel.checking_line(ghost_checking) == PlayerCopy.DUEL_CHECKING_RUN_LINE and DuelModel.result_line(ghost_checking) == PlayerCopy.DUEL_CHECKING_RUN_LINE, "a run faster than Our run waits for its own check")
	var ghost_done := Client.valid_view(_wire("running", {"kind": "ghost", "ghost": {"source": "developer", "ticks": 3000, "rank": null, "names": null}, "sides": [_wire().sides[0].merged({"finished": true, "check": "none"}, true), null]}))
	_check(DuelModel.checking_line(ghost_done) == "" and DuelModel.checking_line(checking) == PlayerCopy.DUEL_CHECKING_LINE, "a ghost run with no check says nothing, a friend run waiting for one says so")
	# The server not checking duel runs (DUEL_RUN_CHECKS off): a finished friend run waits on nothing, and the result comes with the other pair's finish.
	var unchecked := Client.valid_view(_wire("running", {"sides": [_wire().sides[0].merged({"finished": true, "check": "none"}, true), _wire().sides[1]]}))
	_check(not unchecked.is_empty() and DuelModel.checking_line(unchecked) == "", "a friend run no check waits on says nothing about a check")
	var won_unchecked := Client.valid_view(_wire("decided", {"sides": [_wire().sides[0].merged({"finished": true, "check": "none"}, true), _wire().sides[1].merged({"finished": true, "check": "none"}, true)], "result": {"outcome": "won", "reason": "faster", "margin_ticks": 30, "decided_ms": 9}}))
	_check(DuelModel.result_title(won_unchecked, _name_of) == "You and Maya won" and DuelModel.result_cue(won_unchecked) == "ui_first" and DuelModel.result_line(won_unchecked) == PlayerCopy.DUEL_FASTER % DuelModel.margin_text(30), "an unchecked win shows its result and rings the bell at once")
	var ghost_won := Client.valid_view(_wire("decided", {"kind": "ghost", "ghost": {"source": "developer", "ticks": 3000, "rank": null, "names": null}, "sides": [_wire().sides[0].merged({"finished": true, "check": "none"}, true), null], "result": {"outcome": "won", "reason": "faster", "margin_ticks": 5, "decided_ms": 9}}))
	_check(DuelModel.result_title(ghost_won, _name_of) == PlayerCopy.DUEL_BEAT_GHOST and DuelModel.result_cue(ghost_won) == "ui_first" and DuelModel.checking_line(ghost_won) == "", "a race won over Our run with no check shows its win and rings the bell at once")
	var first := DuelModel.pay_lines(pay, {"amount": 100, "counted": true, "reason": ""}, true, true)
	_check(first.total == 1171 and first.lines[-1] == [PlayerCopy.DUEL_PAY_GHOST_FIRST, 100], "the first win over Our run is its own line: %s" % first)
	_check(DuelModel.pay_lines(pay, {}, true, true).lines.size() == 3, "and no line where the board already paid it")
	_check(lines.lines[2][0] == "Full Journey (10%)", "the boost line words Full Journey as the room rows do: " + str(lines.lines[2][0]))
	_check(DuelModel.pay_lines(pay.merged({"boost_percent": 20}, true), {}).lines[2][0] == "Full Journey (2 × 10%)", "both with Full Journey: each one's 10%")
	var ours := {"source": "developer", "ticks": 3000, "rank": null, "names": null}
	var failed_check := Client.valid_view(_wire("decided", {"kind": "ghost", "ghost": ours, "sides": [_wire().sides[0], null], "result": {"outcome": "lost", "reason": "failed_check", "margin_ticks": null}}))
	_check(DuelModel.result_title(failed_check, _name_of) == PlayerCopy.DUEL_NO_RESULT, "a run that failed its check never says the recorded run was faster")
	var left_race := Client.valid_view(_wire("unfinished", {"kind": "ghost", "ghost": ours, "sides": [_wire().sides[0].merged({"left": true}, true), null], "result": {"outcome": "none", "reason": "left", "margin_ticks": null}}))
	_check(DuelModel.result_line(left_race) == PlayerCopy.DUEL_RESULT_GAVE_UP_RACE, "a race given up says you gave it up")
	var they_left := Client.valid_view(_wire("decided", {"result": {"outcome": "won", "reason": "left", "margin_ticks": null}}))
	var we_left := Client.valid_view(_wire("decided", {"result": {"outcome": "lost", "reason": "left", "margin_ticks": null}}))
	_check(DuelModel.result_line(they_left) == PlayerCopy.DUEL_RESULT_OTHER_GAVE_UP and DuelModel.result_line(we_left) == PlayerCopy.DUEL_RESULT_GAVE_UP, "a pair that gave up: yours, or the other pair")
	_check(DuelModel.result_line(they_left, _name_of) == PlayerCopy.DUEL_RESULT_THEY_GAVE_UP % DuelModel.other_pair_names(they_left, _name_of) and not DuelModel.other_pair_names(they_left, _name_of).is_empty(), "the winners name the pair that gave up: " + DuelModel.result_line(they_left, _name_of))
	# Answers this build cannot read are refused whole.
	_check(Client.valid_view(_wire("bogus")).is_empty() and Client.valid_view(_wire("running", {"duel_id": "x"})).is_empty() and Client.valid_view(_wire("running", {"sides": []})).is_empty(), "malformed duels are refused")
	_check(Client.valid_lobby({"schema_version": 1, "party": {"partner": "short", "intact": true, "invites_in": [], "invite_out": null}, "duels": []}).is_empty(), "a malformed party is refused")

## Like for like (owner, 2026-11-08): while one pair is ahead, its lane shows its time after as many turns as the
## pair behind, from the splits the server sends, on the lobby tile and the duel page; without them, or once the
## duel is over, whole times as before. Dots fill bright for the turns the time covers, soft for the rest played.
func _compared() -> void:
	var ahead_wire := _wire("running", {"sides": [_wire().sides[0].merged({"splits": [600, 1500, 3240]}, true), _wire().sides[1].merged({"splits": [1200, 2760]}, true)]})
	var ahead := Client.valid_view(ahead_wire)
	_check(DuelModel.lane(ahead, 0) == {"ticks": 1500, "counted": 2, "played": 3, "total": 12, "compared": true, "penalty": 0}, "the pair ahead shows its time after the other pair's 2 steps: %s" % DuelModel.lane(ahead, 0))
	_check(DuelModel.lane(ahead, 1) == {"ticks": 2760, "counted": 2, "played": 2, "total": 12, "compared": false, "penalty": 0}, "the pair behind shows its whole time: %s" % DuelModel.lane(ahead, 1))
	var plain := Client.valid_view(_wire())
	_check(not DuelModel.lane(plain, 0).compared and DuelModel.lane(plain, 0).ticks == 3240 and DuelModel.lane(plain, 0).counted == 3, "without splits (an older server) a lane shows its whole time, as before")
	for wrong: Variant in [[600, 1500, 3000], [1500, 600, 3240], [600, 3240], [600, 600, 3240], [0, 1500, 3240], [600, 1500.5, 3240], "600,1500,3240", {}]:
		var read := Client.valid_view(_wire("running", {"sides": [_wire().sides[0].merged({"splits": wrong}, true), _wire().sides[1]]}))
		_check(not read.is_empty() and read.sides[0].splits.is_empty() and not DuelModel.lane(read, 0).compared, "splits that do not fit are dropped and the duel still reads: %s" % [wrong])
	var over := Client.valid_view(_wire("unfinished", {"sides": ahead_wire.sides, "result": {"outcome": "none", "reason": "stalled", "margin_ticks": null}}))
	_check(not DuelModel.lane(over, 0).compared and DuelModel.lane(over, 0).ticks == 3240, "an ended duel shows whole times")
	var left := Client.valid_view(_wire("running", {"sides": [ahead_wire.sides[0], ahead_wire.sides[1].merged({"left": true, "turn": null}, true)]}))
	_check(not DuelModel.lane(left, 0).compared and DuelModel.lane(left, 0).ticks == 3240, "a pair still playing after the other pair left shows its whole time")
	var ours := {"source": "developer", "ticks": 3000, "rank": null, "names": null, "splits": [27, 100, 300, 450, 700, 900, 1200, 1500, 1800, 2200, 2600, 3000]}
	var race := Client.valid_view(_wire("running", {"kind": "ghost", "ghost": ours, "sides": [_wire().sides[0], null]}))
	_check(DuelModel.lane(race, 1) == {"ticks": 300, "counted": 3, "played": 12, "total": 12, "compared": true, "penalty": 0}, "a race sets the recorded run's time after 3 turns beside yours: %s" % DuelModel.lane(race, 1))
	_check(not DuelModel.lane(race, 0).compared and DuelModel.lane(race, 0).ticks == 3240, "and your own whole time so far")
	var first_turn := Client.valid_view(_wire("running", {"kind": "ghost", "ghost": ours, "sides": [_wire().sides[0].merged({"steps": 1, "ticks": 27, "splits": [27]}, true), null]}))
	_check(DuelModel.lane(first_turn, 1).ticks == 27 and DuelModel.lane(first_turn, 1).counted == 1, "after your first turn the recorded run's first turn sits beside it")
	var unplayed := Client.valid_view(_wire("running", {"kind": "ghost", "ghost": ours, "sides": [_wire().sides[0].merged({"steps": 0, "ticks": 0, "turn": -1}, true), null]}))
	_check(not DuelModel.lane(unplayed, 1).compared and DuelModel.lane(unplayed, 1).ticks == 3000, "before your first turn the recorded run shows its whole time")
	var old_race := Client.valid_view(_wire("running", {"kind": "ghost", "ghost": ours.merged({"splits": null}, true), "sides": [_wire().sides[0], null]}))
	_check(not old_race.is_empty() and not DuelModel.lane(old_race, 1).compared and DuelModel.lane(old_race, 1).ticks == 3000, "a race made before splits shows the whole recorded time")
	# The duel page says what each time covers; its step count still says how far each pair has played.
	var page := DuelPage.new()
	page.me = ME
	page.name_of = _name_of
	page.view = ahead
	root.add_child(page)
	await process_frame
	_check(page.find_child("DuelTime0", true, false).text == DuelModel.time_text(1500) and page.find_child("DuelTimeLabel0", true, false).text == PlayerCopy.DUEL_TIME_AFTER % 2, "the pair ahead: its time after 2 steps, said so")
	_check(page.find_child("DuelTime1", true, false).text == DuelModel.time_text(2760) and page.find_child("DuelTimeLabel1", true, false).text == PlayerCopy.DUEL_TIME_SO_FAR, "the pair behind: time so far")
	_check(_has_text(page, PlayerCopy.DUEL_STEPS % [3, 12]), "the pair ahead's step count is its own")
	var dots: Array = page.find_child("DuelSide0", true, false).find_children("*", "", true, false).filter(func(node: Node) -> bool: return "counted" in node)
	_check(dots.size() == 1 and dots[0].counted == 2 and dots[0].done == 3, "its dots: 2 bright for the time, the third soft")
	page.show_duel(first_turn)
	await process_frame
	_check(page.find_child("DuelTime1", true, false).text == DuelModel.time_text(27) and page.find_child("DuelTimeLabel1", true, false).text == PlayerCopy.DUEL_TIME_AFTER_ONE, "a race's recorded run after 1 step, said so")
	page.queue_free()
	# The lobby tile shows the same.
	var lobby := Lobby.new()
	lobby.me = ME
	lobby.name_of = _name_of
	root.add_child(lobby)
	await process_frame
	lobby.show_lobby(Client.valid_lobby({"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [ahead_wire]}))
	await process_frame
	var tile: Node = lobby.find_child("DuelsTiles", true, false).get_child(0)
	_check(tile.find_child("TileTime0", true, false).text == DuelModel.time_text(1500) and tile.find_child("TileTime1", true, false).text == DuelModel.time_text(2760), "the lobby tile sets both pairs side by side after 2 steps")
	lobby.queue_free()
	await process_frame

## The other pair's run: when it can be watched, the answer read and kept on this phone, acknowledged
## once kept and only until the server took it, played from the phone's own copy after that.
func _their_run() -> void:
	var over := Client.valid_view(_wire("decided", {"result": {"outcome": "won", "reason": "faster", "margin_ticks": 30}, "sides": [_wire().sides[0].merged({"finished": true}, true), _wire().sides[1].merged({"finished": true}, true)]}))
	_check(DuelModel.their_run_ready(over), "after a friend duel the other pair's run can be watched")
	var waiting := Client.valid_view(_wire("running", {"sides": [_wire().sides[0], _wire().sides[1].merged({"finished": true}, true)]}))
	_check(not DuelModel.their_run_ready(waiting), "not while your own run is still going")
	var left := Client.valid_view(_wire("running", {"sides": [_wire().sides[0].merged({"left": true}, true), _wire().sides[1].merged({"finished": true}, true)]}))
	_check(DuelModel.their_run_ready(left), "or once you left the duel")
	_check(not DuelModel.their_run_ready(Client.valid_view(_wire("decided", {"sides": [_wire().sides[0].merged({"finished": true}, true), _wire().sides[1]]}))), "never before the other pair finished")
	var ghost := Client.valid_view(_wire("decided", {"kind": "ghost", "ghost": {"source": "developer", "ticks": 3000, "rank": null, "names": null}, "sides": [_wire().sides[0].merged({"finished": true}, true), null]}))
	_check(not ghost.is_empty() and not DuelModel.their_run_ready(ghost), "a ghost race has no other pair's run")
	# A real whole run of the board's chapter, as the server sends it.
	var final: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/journey/long-way-home-v4-final-checkpoint.json"))
	var bytes := JSON.stringify(final).to_utf8_buffer()
	var answer := {"schema_version": 1, "duel_id": DUEL, "board": BOARD, "digest": BlobCodec.digest(bytes), "byte_length": bytes.size(),
		"body": Marshalls.raw_to_base64(PackedByteArray([BlobCodec.ENCODING_DEFLATE]) + bytes.compress(FileAccess.COMPRESSION_DEFLATE))}
	var chapter := Runs.chapter_of(BOARD)
	_check(not TheirRun.valid(answer, DUEL, BOARD).is_empty() and TheirRun.valid(answer, "e".repeat(32), BOARD).is_empty() and TheirRun.valid(answer.merged({"digest": "x"}, true), DUEL, BOARD).is_empty(), "an answer is read only for its own duel and a real digest")
	_check(TheirRun.parts(TheirRun.valid(answer, DUEL, BOARD), chapter).size() == 2, "a kept run unwinds into the viewer's parts, a stage each")
	_check(TheirRun.parts(TheirRun.valid(answer.merged({"digest": "0".repeat(64)}, true), DUEL, BOARD), chapter).is_empty(), "bytes that do not hash to their digest never play")
	var root_dir := TheirRun.ROOT.path_join(ME)
	_clear_runs(root_dir)
	var api := FakeApi.new()
	root.add_child(api)
	var client := Client.new(api, ME, SAVE_PATH)
	var path := "/v1/duels/%s/%s/their-run" % [BOARD, DUEL]
	api.replies["GET " + path] = {"ok": true, "data": answer}
	api.replies["POST " + path + "/ack"] = {"ok": false, "code": "connection_interrupted"}
	var first: Dictionary = await client.their_run(over, chapter)
	await process_frame
	_check(first.ok and first.parts.size() == 2 and api.requests.map(func(item: Array) -> String: return item[0]) == ["GET", "POST"] and api.requests[1][2].digest == answer.digest, "the first tap fetches, keeps, then acknowledges: %s" % [api.requests])
	_check(not TheirRun.kept_run(ME, DUEL).is_empty() and not TheirRun.kept_run(ME, DUEL).acked, "the run is kept here; a lost acknowledgement is remembered as not heard")
	api.requests.clear()
	api.replies["POST " + path + "/ack"] = {"ok": true, "data": {"schema_version": 1, "kept": true}}
	var second: Dictionary = await client.their_run(over, chapter)
	await process_frame
	_check(second.ok and api.requests.map(func(item: Array) -> String: return item[0]) == ["POST"], "the next tap plays the phone's copy and sends only the acknowledgement again")
	_check(TheirRun.kept_run(ME, DUEL).acked, "and notes that the server heard it")
	api.requests.clear()
	_check((await client.their_run(over, chapter)).ok and api.requests.is_empty(), "after that it plays with no request at all")
	_check(TheirRun.kept_run(MAYA, DUEL).is_empty(), "each account keeps its own")
	_clear_runs(root_dir)
	api.replies["GET " + path] = {"ok": false, "code": "their_run_gone"}
	var gone: Dictionary = await client.their_run(over, chapter)
	_check(not gone.ok and gone.code == "their_run_gone" and TheirRun.kept_run(ME, DUEL).is_empty(), "a run the server no longer keeps says so and keeps nothing")
	for index: int in TheirRun.MAX_KEPT + 2:
		TheirRun.keep(ME, "%032x" % index, TheirRun.valid(answer, DUEL, BOARD))
	_check(DirAccess.get_files_at(root_dir).size() == TheirRun.MAX_KEPT, "at most MAX_KEPT runs are kept")
	# Right after the finish the other phone may still be sending its run: one tap waits for it.
	TheirRun.forget(ME, DUEL)
	api.replies["GET " + path] = {"ok": false, "code": "their_run_unavailable"}
	var waits: Array = []
	client.pause = func(seconds: float) -> void:
		waits.append(seconds)
		if waits.size() == 2: api.replies["GET " + path] = {"ok": true, "data": answer}
	_check((await client.their_run(over, chapter)).ok and waits == Client.THEIR_RUN_WAITS.slice(0, 2), "a run on its way is asked for again until it is there: %s" % [waits])
	# Its acknowledgement lands first.
	for _i in 3: await process_frame
	TheirRun.forget(ME, DUEL)
	waits.clear()
	api.requests.clear()
	api.replies["GET " + path] = {"ok": false, "code": "their_run_unavailable"}
	client.pause = func(seconds: float) -> void: waits.append(seconds)
	_check((await client.their_run(over, chapter)).code == "their_run_unavailable" and waits == Client.THEIR_RUN_WAITS, "but not for ever: %s" % [waits])
	waits.clear()
	api.requests.clear()
	await client.their_run(over, chapter, func() -> bool: return false)
	_check(waits.size() == 1 and api.requests.size() == 1, "and no longer than somebody waits for it")
	# A kept copy that no longer decodes is dropped, so the next tap fetches it again.
	TheirRun.keep(ME, DUEL, TheirRun.valid(answer.merged({"body": "AAAA"}, true), DUEL, BOARD))
	api.replies["GET " + path] = {"ok": true, "data": answer}
	var broken: Dictionary = await client.their_run(over, chapter)
	_check(not broken.ok and TheirRun.kept_run(ME, DUEL).is_empty(), "a broken copy is dropped")
	_check((await client.their_run(over, chapter)).ok and not TheirRun.kept_run(ME, DUEL).is_empty(), "and the next tap fetches the run again")
	# A kept file that does not read is kept aside like any damaged file, and forgetting the run drops that copy too.
	var damaged := FileAccess.open(root_dir.path_join(DUEL + ".json"), FileAccess.WRITE)
	damaged.store_string("{\"digest\"")
	damaged.close()
	var aside := func() -> bool: return Array(DirAccess.get_files_at(root_dir)).any(func(name: String) -> bool: return name.begins_with(DUEL + ".json.unreadable-"))
	_check(TheirRun.kept_run(ME, DUEL).is_empty() and aside.call(), "a damaged kept run reads as none and is kept aside")
	TheirRun.forget(ME, DUEL)
	_check(not aside.call(), "forgetting it drops the kept-aside copy too")
	_check(TheirRun.erase_owner(ME) and not DirAccess.dir_exists_absolute(root_dir) and TheirRun.erase_owner(ME), "an erased account's runs and folder go, and a second erase is fine")
	await process_frame
	_clear_runs(root_dir)
	api.queue_free()
	await process_frame

## services/duel_hint_reads.gd: which read a duel hint asks of the lobby, and the duels waiting for their own.
func _hint_reads() -> void:
	var other := "e1e1e1e1e1e1e1e1e1e1e1e1e1e1e1e1"
	var kept := {"duels": [_wire("running", {"updated_ms": 500}), _wire("running", {"duel_id": other, "board": Registry.FIRST_STEPS, "updated_ms": 500})]}
	_check(HintReads.route(kept, "", 600) == HintReads.LOBBY, "a party hint reads the lobby")
	_check(HintReads.route(kept, "f".repeat(32), 600) == HintReads.LOBBY, "a hint for a duel the lobby lacks (a new challenge) reads the lobby")
	_check(HintReads.route(kept, DUEL, 500) == HintReads.NONE and HintReads.route(kept, DUEL, 400) == HintReads.NONE, "a hint the lobby already shows reads nothing")
	_check(HintReads.route(kept, DUEL, 501) == HintReads.DUEL, "a newer hint for a duel on the lobby reads only that duel")
	_check(HintReads.lobby_requests(kept) == 5 and HintReads.lobby_requests({}) == 3, "a lobby read costs 3 requests and one per chapter holding a duel")
	var waiting := HintReads.new()
	waiting.note(DUEL, 700)
	waiting.note(DUEL, 650)
	_check(waiting.waiting() == 1 and not waiting.cheaper_as_lobby(kept), "hints for one duel wait as one read, which costs less than the lobby")
	waiting.note(other, 700)
	var one_chapter := {"duels": [kept.duels[0], kept.duels[0].merged({"duel_id": other}, true), kept.duels[0].merged({"duel_id": "f".repeat(32)}, true)]}
	_check(not waiting.cheaper_as_lobby(one_chapter) and not waiting.cheaper_as_lobby(kept), "two duels waiting cost no more one by one than a lobby read of one chapter")
	waiting.note("f".repeat(32), 700)
	_check(waiting.cheaper_as_lobby(one_chapter), "three duels on one chapter cost more one by one than the lobby once")
	var first := waiting.next(kept)
	_check(first.duel_id == DUEL and waiting.waiting() == 2, "the waiting duels come one at a time, as the lobby keeps them")
	var caught := {"duels": [kept.duels[0], kept.duels[1].merged({"updated_ms": 700}, true)]}
	_check(waiting.next(caught).is_empty() and waiting.waiting() == 0, "a duel the lobby caught up on, or no longer shows, needs no read")
	waiting.note(DUEL, 800)
	waiting.clear()
	_check(waiting.next(kept).is_empty(), "cleared duels never read")
	_check(HintReads.ended(_wire("running"), _wire("decided")) and HintReads.ended(_wire("challenged"), _wire("declined")), "a duel that ended changes the list")
	_check(not HintReads.ended(_wire("challenged"), _wire("running")) and not HintReads.ended(_wire("decided"), _wire("decided")), "an accepted duel, or one that was already over, does not")

func _clear_runs(folder: String) -> void:
	for file: String in DirAccess.get_files_at(folder): DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(file)))

func _client() -> void:
	var api := FakeApi.new()
	root.add_child(api)
	var lobby := {"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null},
		"duels": [_wire("running", {"sides": [_wire().sides[0].merged({"finished": true, "check": "waiting"}, true), _wire().sides[1]]})], "limits": {"friend": 30, "ghost": 30}}
	api.replies["GET /v1/duels"] = {"ok": true, "data": lobby}
	var client := Client.new(api, ME, SAVE_PATH)
	var answer: Dictionary = await client.lobby()
	_check(answer.ok and answer.lobby.party.partner == MAYA, "the lobby reads")
	_check(client.room_kind(ROOM) == "friend" and client.room_kind("other") == "", "a duel's room is known for the Duel tag")
	var again := Client.new(api, ME, SAVE_PATH)
	_check(again.room_kind(ROOM) == "friend", "it survives a restart")
	_check(Client.new(api, MAYA, SAVE_PATH).room_kind(ROOM) == "", "and belongs to this player only")
	var made_id := "m".repeat(22)
	Client._shared = client
	Client.note_duel_room(_wire().duel_id, made_id)
	_check(client.room_kind(made_id) == "friend" and Client.new(api, ME, SAVE_PATH).room_kind(made_id) == "friend", "a private duel's new room is known as a duel's from the moment it is made")
	Client.note_duel_room("x".repeat(32), "n".repeat(22))
	_check(client.room_kind("n".repeat(22)) == "", "a room of an unknown duel is left alone")
	Client._shared = null
	api.replies["POST /v1/duels/challenge"] = {"ok": true, "data": {"schema_version": 1, "duel": _wire("challenged")}}
	var key := Client.new_key()
	var sent: Dictionary = await client.challenge(FINN, BOARD, key)
	_check(sent.ok and api.requests[-1][2].idempotency_key == key and api.requests[-1][2].friend == FINN, "a challenge carries its tap's key")
	api.replies["GET /v1/duels/%s/%s" % [BOARD, DUEL]] = {"ok": true, "data": {"schema_version": 1, "duel": _wire("decided", {"result": {"outcome": "won", "reason": "faster", "margin_ticks": 30}}), "pay": {"turns": 6, "plain": 1, "blooms": 0, "duel": 1, "duel_percent": 50, "boost": 0, "boost_percent": 0, "total": 2}, "win_bonus": {"amount": 250, "counted": true}}}
	var detail: Dictionary = await client.duel(BOARD, DUEL)
	_check(detail.ok and detail.pay.turns == 6 and detail.win_bonus.amount == 250, "a duel's pay and win bonus read")
	# A won duel rings its bell once per player, after a restart too (duels_flow.gd _open_result).
	_check(client.bell_due(detail.duel), "a won duel's bell is due")
	client.mark_rung(str(detail.duel.duel_id))
	_check(not client.bell_due(detail.duel) and not Client.new(api, ME, SAVE_PATH).bell_due(detail.duel), "once rung it never rings again, after a restart too")
	_check(Client.new(api, MAYA, SAVE_PATH).bell_due(detail.duel) and Client.new(api, ME, SAVE_PATH).room_kind(ROOM) == "friend", "another player's bell is their own, and the rooms are kept beside it")
	# Account deletion forgets this player's part of the file; another player's part stays.
	Client.new(api, MAYA, SAVE_PATH).mark_rung(str(detail.duel.duel_id))
	var shared: RefCounted = Client.shared(api, ME)
	Client.clear_owner(ME, SAVE_PATH)
	shared.mark_rung("b".repeat(32))
	_check(Client.new(api, ME, SAVE_PATH).room_kind(ROOM) == "" and Client.new(api, ME, SAVE_PATH).bell_due(detail.duel), "forgetting a player (account deletion) drops their duel rooms and rung bells")
	_check(not Client.new(api, MAYA, SAVE_PATH).bell_due(detail.duel), "and keeps another player's")
	_check(Client._shared == null and not FileAccess.file_exists(Client.SAVE_PATH), "and the shared client holding them is let go, and never writes them back")
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string("{damaged")
	file.close()
	var aside := SAVE_PATH + ".unreadable-" + FileAccess.get_sha256(SAVE_PATH)
	Client.new(api, MAYA, SAVE_PATH)
	_check(FileAccess.file_exists(aside), "a damaged duels file is kept aside")
	Client.clear_owner(ME, SAVE_PATH)
	_check(not FileAccess.file_exists(aside) and FileAccess.get_file_as_string(SAVE_PATH) == "{}", "forgetting a player replaces it and removes the kept copy")
	var lost := Client.valid_view(_wire("decided", {"result": {"outcome": "lost", "reason": "faster", "margin_ticks": 30, "decided_ms": 9}}))
	_check(not lost.is_empty() and not client.bell_due(lost), "a lost duel has no bell")
	var ghost_wire := _wire("decided", {"kind": "ghost", "ghost": {"source": "developer", "entry_id": null, "ticks": 3000, "rank": null, "names": null}, "sides": [_wire().sides[0], null], "result": {"outcome": "won", "reason": "faster", "margin_ticks": 30}})
	api.replies["GET /v1/duels/%s/%s" % [BOARD, DUEL]] = {"ok": true, "data": {"schema_version": 1, "duel": ghost_wire, "ghost_bonus": {"amount": 100, "counted": true}, "win_bonus": {"amount": 250, "counted": true}}}
	detail = await client.duel(BOARD, DUEL)
	_check(detail.ok and detail.win_bonus.amount == 100, "a ghost race reads its first win bonus, never a friend duel's field")
	api.replies["GET /v1/duels/%s/%s" % [BOARD, DUEL]] = {"ok": true, "data": {"schema_version": 1, "duel": ghost_wire}}
	detail = await client.duel(BOARD, DUEL)
	_check(detail.ok and detail.win_bonus.is_empty(), "and nothing on a later win")
	api.replies["GET /v1/duels"] = {"ok": true, "data": {"schema_version": 1, "party": {}, "duels": "nope"}}
	_check(not (await client.lobby()).ok and not client.last_lobby().is_empty(), "a bad answer keeps the last good lobby")
	api.queue_free()
	await process_frame

func _pages() -> void:
	var lobby_data := Client.valid_lobby({"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [
		_wire(), _wire("challenged", {"duel_id": "d1d1d1d1d1d1d1d1d1d1d1d1d1d1d1d1", "mine": 1, "sides": [_wire().sides[1].merged({"you": false}, true), _wire().sides[0].merged({"you": true}, true)]}),
		_wire("decided", {"duel_id": "d2d2d2d2d2d2d2d2d2d2d2d2d2d2d2d2", "result": {"outcome": "won", "reason": "faster", "margin_ticks": 30}}),
		_wire("declined", {"duel_id": "d3d3d3d3d3d3d3d3d3d3d3d3d3d3d3d3"})]})
	_check(not lobby_data.is_empty(), "the page lobby reads")
	var lobby := Lobby.new()
	lobby.me = ME
	lobby.name_of = _name_of
	lobby.boost_percent = 10
	root.add_child(lobby)
	await process_frame
	_check(lobby.find_child("DuelsTiles", true, false).get_child_count() == 0 and _has_text(lobby, PlayerCopy.DUELS_LOADING), "the lobby says it is loading until its lobby arrives")
	lobby.show_lobby(lobby_data)
	await process_frame
	var tiles: Node = lobby.find_child("DuelsTiles", true, false)
	_check(tiles.get_child_count() == 1, "Going: the running duel is a tile: %d" % tiles.get_child_count())
	_check(str(tiles.get_child(0).name).begins_with("Tile_d0") and tiles.get_child(0).find_child("TileAction", true, false).text == PlayerCopy.DUELS_PLAY, "your move comes first, with Play")
	_check(_has_text(tiles.get_child(0), "1:48.0") and _has_text(tiles.get_child(0), "1:32.0"), "a tile shows both pairs' times")
	var open: Node = lobby.find_child("DuelsOpenList", true, false)
	_check(open.get_child_count() == 1 and open.find_child("Accept", true, false) != null and open.find_child("NotNow", true, false) != null, "a challenge to you has Accept and Not now")
	_check(_has_text(lobby, PlayerCopy.DUELS_BOOST % 10) and _has_text(lobby, "Maya"), "your party with its boost")
	var boost: Node = lobby.find_child("DuelsBoost", true, false)
	_check(boost != null and boost.find_child("PollenMark", true, false) != null, "the Pollen mark sits beside the boost")
	_check(lobby.find_child("DuelsFullJourneyTag", true, false) != null and _has_text(lobby.find_child("DuelsFullJourneyTag", true, false), PlayerCopy.SETTINGS_FULL_JOURNEY), "Full Journey shows under your pip while it counts")
	var party_pips: Array = pips_of_party(lobby)
	_check(party_pips.size() == 2 and party_pips[0].custom_minimum_size == party_pips[1].custom_minimum_size, "both party pips share a size with the tag, so the names line up")
	_check(Lobby.Icons.LEADERBOARD.resource_path.ends_with("podium.svg"), "Race a recorded run has the leaderboard podium")
	var pips: Array = lobby.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node is PipAvatar)
	_check(not pips.is_empty() and pips.all(func(pip: Node) -> bool: return pip.still), "the lobby draws still pips only")
	var seen: Array = []
	lobby.duel_action.connect(func(view: Dictionary, action: String, _control: Control) -> void: seen.append(action))
	(open.find_child("Accept", true, false) as Button).pressed.emit()
	(tiles.get_child(0).find_child("TileAction", true, false) as Button).pressed.emit()
	# Finished: the result is a tile, then the declined challenge under Not played.
	lobby.show_tab("finished")
	tiles = lobby.find_child("DuelsTiles", true, false)
	_check(tiles.get_child_count() == 2 and str(tiles.get_child(0).name).begins_with("Tile_d2") and tiles.get_child(1).find_child("NotPlayed_d3d3d3d3", true, false) != null, "Finished: the result's tile, then the declined challenge, faded")
	(tiles.get_child(0).find_child("TileAction", true, false) as Button).pressed.emit()
	_check(seen == ["accept", "play", "result"], "taps say what they are: %s" % [seen])
	# A page over the lobby closes first on Back.
	var page := DuelPage.new()
	page.me = ME
	page.name_of = _name_of
	page.view = Client.valid_view(_wire())
	lobby.open_overlay(page)
	await process_frame
	_check(page.find_child("DuelTime0", true, false).text == "1:48.0" and page.find_child("DuelTime1", true, false).text == "1:32.0", "the duel page shows both times so far")
	_check(_has_text(page, PlayerCopy.DUEL_STEPS % [3, 12]) and not _has_text(page, "Waiting does not add time") and page.find_child("DuelPlay", true, false).text == PlayerCopy.DUEL_PLAY_TURN, "steps, no waiting line and Play your turn")
	var waiting := Client.valid_view(_wire("running", {"sides": [_wire().sides[0].merged({"turn": 1}, true), _wire().sides[1]]}))
	page.show_duel(waiting)
	_check(page.find_child("DuelPlay", true, false).text == PlayerCopy.DUEL_VIEW_TURNS and _has_text(page, PlayerCopy.DUEL_WAITING_TITLE % "Maya"), "while your partner plays: View turns")
	_check(page.find_child("DuelViewTurns", true, false) == null, "One play button, never a second View turns beside Play your turn")
	# Every other player's pip opens their overview once the flow hands the page its opener: your partner and the other pair.
	var tapped: Array = []
	for index: int in [0, 1]:
		for slot: int in [0, 1]:
			_check(page.find_child("DuelPlayer%d_%d" % [index, slot], true, false) == null, "No pip is a button without the opener")
	page.view_player = func(index: int, slot: int) -> void: tapped.append([index, slot])
	page.show_duel(waiting)
	var wanted: Array = []
	for index: int in [0, 1]:
		for slot: int in [0, 1]:
			var member: Variant = page.view.sides[index].members[slot]
			var button := page.find_child("DuelPlayer%d_%d" % [index, slot], true, false) as Button
			_check((button != null) == (member != null and str(member) != ME), "Seat %d_%d: a button exactly for another player" % [index, slot])
			if button != null:
				button.pressed.emit()
				wanted.append([index, slot])
	_check(not wanted.is_empty() and tapped == wanted, "Each pip hands its side and slot to the opener")
	lobby.go_back()
	await process_frame
	_check(not is_instance_valid(page) or page.is_queued_for_deletion(), "Back closes the page over the lobby first")
	_check(is_instance_valid(lobby) and not lobby.is_queued_for_deletion(), "and keeps the lobby")
	# The result page: the real pay, and nothing about who has Full Journey.
	var result := ResultPage.new()
	result.me = ME
	result.name_of = _name_of
	result.view = Client.valid_view(_wire("decided", {"result": {"outcome": "won", "reason": "faster", "margin_ticks": 720}, "sides": [_wire().sides[0].merged({"steps": 12, "finished": true, "check": "passed"}, true), _wire().sides[1].merged({"steps": 12, "finished": true, "check": "passed"}, true)]}))
	result.pay = {"turns": 6, "plain": 600, "blooms": 0, "duel": 300, "duel_percent": 50, "boost": 60, "boost_percent": 10, "total": 960}
	result.win_bonus = {"amount": 250, "counted": true, "reason": ""}
	var viewed: Array = []
	result.view_player = func(index: int, slot: int) -> void: viewed.append([index, slot])
	lobby.open_overlay(result)
	await process_frame
	# Every member's pip in either card, your own too, hands its side and slot to the one overview opener.
	var expected: Array = []
	for index: int in [0, 1]:
		for slot: int in [0, 1]:
			var pip_tap := result.find_child("ResultSide%d" % index, true, false).find_child("PipTap%d" % slot, true, false) as Button
			var seated: bool = result.view.sides[index].members[slot] != null
			_check((pip_tap != null) == seated, "result card %d pip %d is tappable exactly when someone sits there" % [index, slot])
			if pip_tap != null:
				pip_tap.pressed.emit()
				expected.append([index, slot])
	_check(expected.size() >= 3 and viewed == expected, "tapping a result card pip calls the overview opener with its side and slot: %s" % [viewed])
	_check(result.find_child("DuelResultHeadline", true, false).text == "You and Maya won" and _has_text(result, PlayerCopy.DUEL_WINNER), "the winner's title and card")
	var pollen: Node = result.find_child("DuelPollen", true, false)
	_check(pollen != null and _has_text(pollen, PlayerCopy.DUEL_PAY_PREMIUM % 50) and _has_text(pollen, PlayerCopy.DUEL_PAY_WIN) and _has_text(pollen, "1,210"), "Pollen earned lists the duel's real pay and its total")
	await process_frame
	# Every line is Base's row shape (pollen_breakdown_view.gd amount_row): its words, the mark, the amount.
	var marks: Array = pollen.find_children("PollenMark", "", true, false)
	_check(marks.size() == 5, "a mark beside each of the four lines and the total: %d" % marks.size())
	var boost_words: Array = pollen.find_children("*", "Label", true, false).filter(func(label: Label) -> bool: return label.text.begins_with("Full Journey"))
	_check(boost_words.size() == 1 and (boost_words[0] as Label).get_theme_font("font").has_char(0xD7), "the duel card's font has the × a two Full Journey line uses")
	# The lines after the first add to it: a "+" right before their mark ("+[grain] 300").
	var pluses: Array = pollen.find_children("PollenPlus", "Label", true, false)
	_check(pluses.size() == 3 and pluses.all(func(plus: Label) -> bool: return plus.text == "+" and plus.get_parent().get_child(1).name == "PollenMark"), "a plus before the mark on the duel bonus, Full Journey and win bonus lines: %d" % pluses.size())
	for each: Control in marks:
		var row: Control = each.get_parent()
		if row.name == "PollenSign": row = row.get_parent()
		var value: Control = row.get_child(row.get_child_count() - 1)
		_check(absf(each.get_global_rect().get_center().y - value.get_global_rect().get_center().y) <= 0.5 and absf(each.get_global_rect().get_center().y - row.get_child(0).get_global_rect().get_center().y) <= 0.5, "the Pollen mark is centred on its amount and its words: " + str((value as Label).text))
	var mark: Control = marks[-1] if not marks.is_empty() else null
	var total_row: Control = mark.get_parent() if mark != null else null
	var amount: Control = total_row.get_child(total_row.get_child_count() - 1) if total_row != null else null
	_check(amount != null and mark.size.y <= amount.size.y and mark.get_global_rect().position.y > total_row.get_parent().get_child(total_row.get_index() - 2).get_global_rect().end.y, "and stays inside the total's line, clear of the rule above")
	_check(not _has_text(result, "member in your party"), "no Full Journey member line")
	var stages: Node = result.find_child("ResultStages", true, false)
	_check(stages != null and stages.joined and stages.total == 6 and stages.done == 6 and result.find_child("ResultChapterBadge", true, false) != null, "each pair's stages sit on one joined line ending in the chapter badge")
	var theirs: Button = result.find_child("DuelWatchTheirs", true, false)
	var asked: Array = []
	if theirs != null: result.their_run_requested.connect(func(next: Dictionary, _control: Control) -> void: asked.append(next.duel_id))
	if theirs != null: theirs.pressed.emit()
	_check(theirs != null and theirs.text == PlayerCopy.DUEL_WATCH_THEIRS and asked == [DUEL] and result.find_child("DuelBackToDuels", true, false).custom_minimum_size.x == 300, "a friend duel's result offers the other pair's run beside your own, three buttons in a row")
	var behind: Control = result.find_child("DuelResultBackdrop", true, false)
	_check(behind != null and behind.get_index() == 1 and not behind.is_processing() and behind.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the result has the chapter behind it, over the page's green, still and never in the way")
	var drawn := ResultPage.Backdrop.new()
	root.add_child(drawn)
	drawn.show_chapter(Runs.chapter_of(BOARD))
	await process_frame
	var picture: TextureRect = drawn.find_child("ResultPicture", true, false)
	_check(picture != null and picture.texture != null and picture.self_modulate.a < 0.5 and picture.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the chapter's own picture, faint over the green")
	drawn.show_chapter("no-such-chapter")
	_check(picture.texture == null and not picture.has_meta(ResultPage.Backdrop.ThumbnailShelf.PATH_META), "a chapter with no picture shows none, and no late one lands on it")
	drawn.free()
	result.close()
	var hidden := ResultPage.new()
	hidden.view = result.view
	hidden.pay = result.pay
	hidden.show_pollen = false
	lobby.open_overlay(hidden)
	await process_frame
	_check(hidden.find_child("DuelPollen", true, false) == null, "no Pollen card where Pollen is off")
	hidden.close()
	# A ghost race won against Our run: the first win's line, and none once the board was paid.
	var beat := Client.valid_view(_wire("decided", {"kind": "ghost", "ghost": {"source": "developer", "entry_id": null, "ticks": 3000, "rank": null, "names": null}, "result": {"outcome": "won", "reason": "faster", "margin_ticks": 30}, "sides": [_wire().sides[0].merged({"steps": 12, "finished": true, "check": "passed"}, true), null]}))
	for paid_before: bool in [false, true]:
		var raced := ResultPage.new()
		raced.me = ME
		raced.name_of = _name_of
		raced.view = beat
		lobby.open_overlay(raced)
		raced.show_result(beat, {"turns": 6, "plain": 600, "blooms": 0, "duel": 0, "duel_percent": 0, "boost": 0, "boost_percent": 0, "total": 600}, {} if paid_before else {"amount": 100, "counted": true, "reason": ""})
		await process_frame
		var card: Node = raced.find_child("DuelPollen", true, false)
		_check(raced.find_child("DuelResultHeadline", true, false).text == PlayerCopy.DUEL_BEAT_GHOST and card != null, "a won ghost race shows its title and Pollen card")
		if paid_before: _check(not _has_text(card, PlayerCopy.DUEL_PAY_GHOST_FIRST) and not _has_text(card, PlayerCopy.DUEL_PAY_WIN) and _has_text(card, "600"), "a board already paid shows nothing extra")
		else: _check(_has_text(card, PlayerCopy.DUEL_PAY_GHOST_FIRST) and _has_text(card, "100") and _has_text(card, "700") and not _has_text(card, PlayerCopy.DUEL_PAY_WIN), "the first win over Our run shows its own line and counts in the total")
		raced.close()
		await process_frame
	# The party page.
	var party := PartyPage.new()
	party.name_of = _name_of
	party.party = {"partner": null, "intact": false, "invites_in": [FINN], "invite_out": NOOR}
	party.friends = [{"id": NOOR, "name": "Noor"}, {"id": MAYA, "name": "Maya"}]
	lobby.open_overlay(party)
	await process_frame
	_check(_has_text(party, PlayerCopy.DUELS_PARTY_COUNT % 1) and _has_text(party, PlayerCopy.DUELS_PARTY_INVITED % "Finn") and _has_text(party, PlayerCopy.DUELS_PARTY_ASKED), "one of two, an invite to answer and an ask out")
	var actions: Array = []
	party.party_action.connect(func(action: String, friend: String, _control: Control) -> void: actions.append([action, friend]))
	(party.find_child("Friend_" + MAYA.left(6), true, false).find_children("*", "Button", true, false)[0] as Button).pressed.emit()
	_check(actions == [["invite", MAYA]], "Ask invites the friend")
	party.show_party({"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null})
	_check(_has_text(party, PlayerCopy.DUELS_PARTY_COUNT % 2) and party.find_child("DuelPartyLeave", true, false) != null, "a full party with Leave")
	party.close()
	# Start a duel: Send waits for both choices.
	var challenge := ChallengePage.new()
	challenge.friends = [{"id": FINN, "name": "Finn"}]
	challenge.chapters = [Registry.FIRST_STEPS, "long-way-home@4"]
	lobby.open_overlay(challenge)
	await process_frame
	var send: Button = challenge.find_child("DuelSend", true, false)
	_check(send.disabled, "Send waits for a pair and a chapter")
	(challenge.find_child("Pair_" + FINN.left(6), true, false) as Button).pressed.emit()
	(challenge.find_child("ChapterChoice", true, false) as Button).pressed.emit()
	await process_frame
	await process_frame
	var duel_picker: Control = challenge._picker
	_check(duel_picker != null and duel_picker.config.mode == "duel" and duel_picker._hard_chip == null and BackLayers.top(challenge) == duel_picker, "A duel picks its chapter in the world picker, with no Hard, and Back stays with the picker")
	_check(duel_picker.entries.size() == 2, "It offers the chapters open to the player")
	Driver.button(duel_picker, "long-way-home@4").pressed.emit()
	await process_frame
	_check(challenge._picker == null and (challenge.find_child("ChapterChoice", true, false) as Button).text == challenge._chapter_title("long-way-home@4"), "Picking returns to the page with the chapter named on its button")
	_check(not send.disabled, "then it is ready")
	var sent: Array = []
	challenge.send_requested.connect(func(friend: String, chapter: String, _control: Control) -> void: sent.append([friend, chapter]))
	send.pressed.emit()
	_check(sent == [[FINN, "long-way-home@4"]], "Send names both")
	challenge.close()
	# Race a recorded run.
	var ghosts := GhostPage.new()
	ghosts.chapters = [BOARD]
	lobby.open_overlay(ghosts)
	await process_frame
	_check(_has_text(ghosts, PlayerCopy.DUELS_LOADING), "the ghost list loads")
	ghosts.show_ghosts([{"board": BOARD, "developer": 1470, "top": [{"entry_id": "e1e1e1e1e1e1e1e1e1e1e1e1e1e1e1e1", "ticks": 1400, "rank": 1, "names": null}]}])
	var top: Button = ghosts.find_child("RaceTop_" + BOARD.replace("@", "_"), true, false)
	_check(ghosts.find_child("Race_developer", true, false) != null and _has_text(ghosts, "0:49.0") and top != null and not top.disabled and top.text == PlayerCopy.RACE_PICK_TOP and top.icon == preload("res://presentation/kit/icons.gd").LEADERBOARD, "our run with its time, and the chapter's Top 10 with the leaderboard podium")
	_check(ghosts.find_children("Race_board*", "", true, false).is_empty(), "the board's times are picked from the top 10, never listed here")
	var picked: Array = []
	ghosts.picker_requested.connect(func(chapter: String, _control: Control) -> void: picked.append(chapter))
	top.pressed.emit()
	_check(picked == [BOARD], "Top 10 asks for the chapter's picker")
	ghosts.show_ghosts([{"board": BOARD, "developer": 1470, "top": []}])
	top = ghosts.find_child("RaceTop_" + BOARD.replace("@", "_"), true, false)
	_check(top != null and top.disabled and top.text == PlayerCopy.RACE_PICK_NO_TIMES, "a board with no times greys its button and says so")
	await _picker_states(ghosts)
	ghosts.close()
	# Nothing at all: each tab still shows its own art, title and line (below), never a generic page.
	lobby.show_lobby(Client.valid_lobby({"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": []}))
	lobby.show_tab("going")
	await process_frame
	var open_empty: Node = lobby.find_child("DuelsOpenList", true, false).find_child("EmptyState", true, false)
	_check(open_empty != null and open_empty.art == Lobby.OPEN_EMPTY_ART and _has_text(open_empty, PlayerCopy.DUELS_NO_OPEN), "an empty Open duels column draws its own art and line")
	var race: Control = lobby.find_child("DuelsRaceRecorded", true, false)
	_check(open_empty != null and race != null and (open_empty as Control).get_global_rect().end.y <= race.get_global_rect().position.y, "and it sits above the Race a recorded run card, never over it")
	_check(Lobby.OPEN_EMPTY_ART == "open_a" and preload("res://presentation/empty_state.gd").SPOTS.keys().filter(func(art: String) -> bool: return art.begins_with("open_")) == ["open_a"], "the owner's pick is the only Open duels art kept")
	var none_going: Node = lobby.find_child("DuelsTabEmpty", true, false)
	_check(none_going != null and none_going.art == Lobby.GOING_EMPTY_ART and _has_text(none_going, PlayerCopy.DUELS_NO_GOING_TITLE) and _has_text(none_going, PlayerCopy.DUELS_NO_DUELS) and not _has_text(lobby, "No duels yet"), "with no duels at all the Ongoing tab shows its own art, title and line")
	var tile_check := func(empty_tab: Node) -> bool:
		var cards: Array = empty_tab._layout().cards
		var fits: bool = not cards.is_empty() and empty_tab.tile.x == Lobby.TILE_WIDTH and empty_tab.tile.z == Lobby.TILE_GAP
		for ghost: Rect2 in cards: fits = fits and is_equal_approx(ghost.size.x, Lobby.TILE_WIDTH) and ghost.size.y > Lobby.TILE_PICTURE_COMPACT
		return fits
	_check(none_going != null and tile_check.call(none_going), "the Ongoing tab with no duels at all shows real size ghost tiles")
	lobby.show_tab("finished")
	await process_frame
	var none_finished: Node = lobby.find_child("DuelsTabEmpty", true, false)
	_check(none_finished != null and none_finished.art == Lobby.FINISHED_EMPTY_ART and _has_text(none_finished, PlayerCopy.DUELS_NO_FINISHED_TITLE) and _has_text(none_finished, PlayerCopy.DUELS_NO_FINISHED) and tile_check.call(none_finished), "and the Finished tab its own art, title, line and real size ghost tiles")
	lobby.show_tab("going")
	lobby.show_lobby(lobby_data)
	await process_frame
	var gone: Node = lobby.find_child("DuelsEmpty", true, false).find_child("EmptyState", true, false)
	_check(gone == null or gone.is_queued_for_deletion(), "and it goes once a duel arrives")
	# One empty tab with the other full keeps its own art and title under the tab.
	lobby.show_lobby(Client.valid_lobby({"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [_wire("decided", {"duel_id": "d2d2d2d2d2d2d2d2d2d2d2d2d2d2d2d2", "result": {"outcome": "won", "reason": "faster", "margin_ticks": 30}})]}))
	lobby.show_tab("going")
	await process_frame
	var going_empty: Node = lobby.find_child("DuelsTabEmpty", true, false)
	_check(going_empty != null and going_empty.art == Lobby.GOING_EMPTY_ART and Lobby.GOING_EMPTY_ART == "duel_going" and _has_text(going_empty, PlayerCopy.DUELS_NO_GOING_TITLE) and _has_text(going_empty, PlayerCopy.DUELS_NO_DUELS), "an empty Going tab shows its art, title and line")
	var ghost_tiles: Array = going_empty._layout().cards if going_empty != null else []
	var ghost_widths_ok := not ghost_tiles.is_empty()
	for ghost: Rect2 in ghost_tiles: ghost_widths_ok = ghost_widths_ok and is_equal_approx(ghost.size.x, Lobby.TILE_WIDTH) and ghost.size.y > Lobby.TILE_PICTURE_COMPACT
	_check(ghost_widths_ok and going_empty.tile.x == Lobby.TILE_WIDTH and going_empty.tile.z == Lobby.TILE_GAP, "the empty Going tab's ghost tiles are the real tiles' width")
	lobby.show_lobby(lobby_data)
	await process_frame
	lobby.show_tab("finished")
	lobby.show_lobby(Client.valid_lobby({"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [_wire()]}))
	await process_frame
	var finished_empty: Node = lobby.find_child("DuelsTabEmpty", true, false)
	_check(finished_empty != null and finished_empty.art == Lobby.FINISHED_EMPTY_ART and Lobby.FINISHED_EMPTY_ART == "duel_finished" and Lobby.FINISHED_EMPTY_ART != Lobby.GOING_EMPTY_ART and _has_text(finished_empty, PlayerCopy.DUELS_NO_FINISHED_TITLE) and _has_text(finished_empty, PlayerCopy.DUELS_NO_FINISHED), "an empty Finished tab shows its art, title and line")
	lobby.close()
	await process_frame

## The top 10 picker's states (race-picker board 2): every row races, the pair's
## own included; a run waiting for its check is the one row that can't; the
## limit greys them all; an empty board offers Our run.
func _picker_states(page: CanvasLayer) -> void:
	var picker: Node = Picker.open(page, BOARD, "Maya")
	_check(picker != null and page.root.find_child("RacePickerSheet", true, false) != null, "the picker opens as a sheet over the page")
	_check(Picker.open(page, BOARD, "Maya") == null, "a second tap while it is up opens no second sheet")
	var raced: Array = []
	picker.race_requested.connect(func(source: String, entry_id: Variant, _control: Control) -> void: raced.append([source, entry_id]))
	var mine := "c".repeat(32)
	var rows := [{"rank": 1, "entry_id": "a".repeat(32), "ticks": 1400, "names": null, "gold_leaf": true, "pending": false, "looks": []},
		{"rank": 2, "entry_id": mine, "ticks": 1450, "names": ["You", "Maya"], "gold_leaf": false, "pending": false, "looks": []},
		{"rank": 3, "entry_id": "d".repeat(32), "ticks": 1500, "names": null, "gold_leaf": false, "pending": true, "looks": []}]
	picker.show_board(rows, {mine: {}, "d".repeat(32): {}}, false, 3, 1470)
	await process_frame
	var races: Array = picker.find_children("LeaderboardRace", "Button", true, false)
	_check(races.size() == 2 and races.all(func(button: Button) -> bool: return not button.disabled), "every ranked row races, your own pair's too")
	var own: Control = picker.find_child("LeaderboardRow2", true, false)
	_check(own != null and (own.get_theme_stylebox("panel") as StyleBoxFlat).bg_color == preload("res://presentation/leaderboard_rows.gd").MINE_FILL, "your own row stays lit")
	(races[1] as Button).pressed.emit()
	_check(raced == [["board", mine]], "Race names the row's run")
	var waiting: Button = picker.find_child("LeaderboardRaceWaiting", true, false)
	_check(waiting != null and waiting.disabled and waiting.text == PlayerCopy.RACE_PICK_WAITING, "a run waiting for its check is greyed, Being checked")
	picker.show_board(rows, {}, true, 3, 1470)
	await process_frame
	_check(picker.find_children("LeaderboardRace", "Button", true, false).all(func(button: Button) -> bool: return button.disabled) and _has_text(picker, PlayerCopy.DUELS_LIMIT % 3), "a full limit greys every row under the limit line")
	picker.show_board([], {}, false, 3, 1470)
	await process_frame
	var ours: Button = picker.find_child("RacePickerOurRun", true, false)
	_check(_has_text(picker, PlayerCopy.LEADERBOARD_EMPTY) and ours != null and not ours.disabled, "an empty board says so and offers Our run")
	raced.clear()
	ours.pressed.emit()
	_check(raced == [["developer", null]], "which races Our run")
	page.go_back()
	await process_frame
	_check(page.alive() and page.root.find_child("RacePicker", true, false) == null, "Back closes the sheet before the page")

func _home() -> void:
	var holder := Control.new()
	holder.size = Vector2(1280, 720)
	root.add_child(holder)
	var menu := HomeMenu.new()
	holder.add_child(menu)
	var none := func() -> void: pass
	menu.build({"play": func(_button: Button) -> void: pass, "solo": none, "friends": none, "duels": none, "replays": none, "wardrobe": none, "invite": none, "whats_new": none, "leaderboard": none, "settings": none, "full_journey": none}, preload("res://assets/fonts/nunito.ttf"))
	await process_frame
	_check(not menu.duels_button.visible, "Home hides Duels until the server says they are on")
	var index := menu.duels_button.get_index()
	_check(menu.duels_button.get_parent() == menu.friends_button.get_parent() and index == menu.friends_button.get_index() + 1, "Duels sits under Friends")
	menu.show_duels(true)
	await process_frame
	_check(menu.duels_button.visible and menu.duels_button.custom_minimum_size.y >= 48.0, "then shows, at least 48 high")
	_check(menu.get_node("HomeMenuMargin").get_combined_minimum_size().y <= menu.size.y + 0.5, "and the column still fits 720")
	# With the Wardrobe row too (main's Home), every row still fits 720.
	menu.show_wardrobe(true)
	await process_frame
	_check(menu.wardrobe_button.visible and menu.duels_button.visible and menu.get_node("HomeMenuMargin").get_combined_minimum_size().y <= menu.size.y + 0.5, "beside the Wardrobe row the column still fits 720")
	holder.queue_free()
	await process_frame
	var hub := preload("res://presentation/room_hub_screen.gd").new()
	var tag: Control = hub._duel_tag()
	_check(tag.name == "DuelTag" and (tag.get_child(0) as Label).text == PlayerCopy.DUEL_TAG, "a duel's room card carries the Duel tag")
	tag.free()
	hub.free()

func _has_text(node: Node, text: String) -> bool:
	if node == null: return false
	for child: Node in node.find_children("*", "", true, false):
		if (child is Label or child is Button) and str(child.text).contains(text): return true
	return false

func _clear(path: String) -> void:
	for candidate: String in [path, path + ".tmp", path + ".bak"]:
		if FileAccess.file_exists(candidate): DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))

func pips_of_party(lobby: Node) -> Array:
	var tag: Node = lobby.find_child("DuelsFullJourneyTag", true, false)
	var row: Node = tag.get_parent().get_parent() if tag != null else null
	return [] if row == null else row.get_children().map(func(column: Node) -> Node: return column.get_child(0))
