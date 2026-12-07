extends SceneTree
## Public duels on the phone: the spot rules against the server's own table
## (tests/fixtures/public_duels/spots.json), the replies the phone keeps (list
## rows, a public duel view, the lobby's switch part, the held duel extra and
## its receipt line), how a seat is named (never by a stranger's id), and every
## surface that shows one: the list (board 2), the join cards (3, 4), Start a
## duel's Anyone (5A), a lobby tile (5C), the duel page with its stranger card
## and block card (6.3, 6.4), the first-time card (6.2), the result's held
## extra, Settings' rows (6.1) and Reports & blocked players. Layouts are checked
## at phone sizes. Synthetic ids only.
const SafeArea = preload("res://presentation/safe_area.gd")
const Spots = preload("res://services/public_duel_spots.gd")
const PublicClient = preload("res://services/public_duels_client.gd")
const DuelsClient = preload("res://services/duels_client.gd")
const DuelModel = preload("res://services/duel_model.gd")
const ListPage = preload("res://presentation/duels/public_list_page.gd")
const Sheets = preload("res://presentation/duels/public_sheets.gd")
const Seats = preload("res://presentation/duels/public_seats.gd")
const DuelsScreen = preload("res://presentation/duels/duels_screen.gd")
const DuelPage = preload("res://presentation/duels/duel_page.gd")
const ResultPage = preload("res://presentation/duels/duel_result_page.gd")
const ChallengePage = preload("res://presentation/duels/duel_challenge_page.gd")
const SafetyClient = preload("res://services/safety_client.gd")
const PollenWallet = preload("res://services/pollen_wallet.gd")
const Breakdown = preload("res://presentation/pollen_breakdown.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const PartnerFriends = preload("res://services/partner_friends.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const ReplaysFlow = preload("res://presentation/replays_flow.gd")
const RoomPartnerNames = preload("res://services/room_partner_names.gd")
const AtomicFile = preload("res://services/atomic_file.gd")
const PublicFlow = preload("res://presentation/duels/public_duels_flow.gd")
const ME := "MMMMMMMMMMMMMMMMMMMMMM"
const MAYA := "AAAAAAAAAAAAAAAAAAAAAA"
const ROOM := "RRRRRRRRRRRRRRRRRRRRRR"
const BOARD := "sleeping-lighthouse@3"
const SCREENS := [[Vector2i(2340, 1080), Vector4.ZERO, "2340x1080 phone"], [Vector2i(1600, 738), Vector4.ZERO, "1600x738 phone"], [Vector2i(1280, 720), Vector4.ZERO, "1280x720 phone"],
	[Vector2i(2400, 1080), Vector4(110, 0, 0, 30), "2400x1080 phone, cutout and gesture bar"], [Vector2i(2034, 1398), Vector4(0, 252, 0, 63), "iPhone Duo outer"]]

var checks := 0
var failures := 0

## Answers every request with `answer`, and keeps what was asked.
class FakeApi extends Node:
	var answer: Dictionary = {}
	var asked: Array = []
	func request_json(method: int, path: String, body: Dictionary = {}, _still: Callable = Callable()) -> Dictionary:
		asked.append([method, path, body])
		return answer

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _settle() -> void:
	for i in range(4): await process_frame

func _run() -> void:
	_spots()
	_replies()
	_names()
	_receipts()
	_switch_kept()
	_safety()
	await _leave()
	await _surfaces()
	print("AFTER YOU PUBLIC DUELS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

# The spot rules ---------------------------------------------------------------

func _spots() -> void:
	var table: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/public_duels/spots.json"))
	_check(table is Dictionary and table.get("cases") is Array and table.cases.size() >= 10, "The shared spot table reads")
	if not table is Dictionary: return
	for item: Dictionary in table.cases:
		var answer := Spots.spot_for(item.seats, str(item.as), int(item.wanted) if item.wanted != null else -1)
		if item.has("seat"): _check(int(answer.get("seat", -1)) == int(item.seat), "%s: seat %s, got %s" % [item.name, item.seat, answer])
		else: _check(str(answer.get("reason", "")) == str(item.reason), "%s: %s, got %s" % [item.name, item.reason, answer])
	var row := _row([false, true, true, true], [1, 0])
	_check(Spots.greyed(row, Spots.ALONE, {}) == "", "A row with a spot beside a player is open to a player alone")
	_check(Spots.greyed(row, Spots.PARTY, {"partner_on": true}) == "", "With a whole pair open it is open to a party too")
	_check(Spots.greyed(row, Spots.PARTY, {"partner_on": false}) == Spots.PARTNER_OFF, "A partner who has public duels off greys it for the party")
	_check(Spots.greyed(row, Spots.PARTY, {"partner_on": true, "partner_rules": false}) == Spots.PARTNER_RULES, "A partner who has not accepted the rules greys it for the party")
	_check(Spots.greyed(row, Spots.PARTY, {"partner_on": true, "partner_rules": null}) == "" and Spots.greyed(row, Spots.ALONE, {"partner_rules": false}) == "", "Only a clear no greys, and only a party join")
	_check(ListPage.reason_text(Spots.PARTNER_RULES, "Maya", 10) == PlayerCopy.PUBLIC_PARTNER_RULES % "Maya", "The greyed line is the approved partner rules line")
	_check(Spots.greyed(row, Spots.ALONE, {"chapter_open": false}) == Spots.CHAPTER, "A chapter you can't play greys it")
	_check(Spots.greyed(row, Spots.ALONE, {"at_limit": true}) == Spots.LIMIT, "A full limit greys it")
	var mine := row.duplicate(true)
	mine.mine = true
	_check(Spots.greyed(mine, Spots.ALONE, {"chapter_open": false}) == Spots.MINE, "A duel you're in says so first")
	_check(Spots.greyed(_row([false, false, false, true], [2, 1]), Spots.PARTY, {"partner_on": true}) == Spots.ONE_LEFT, "One spot left greys a party")
	_check(Spots.greyed(_row([false, true, false, true], [2, 1]), Spots.PARTY, {"partner_on": true}) == Spots.SPLIT, "Spots in different pairs grey a party")

## A list row as the server sends it, read through the client's check. `open`: four seat flags; `steps`: each side's.
func _row(open: Array, steps: Array, labels: Array = ["Kite", "", "", ""], posted: int = 0) -> Dictionary:
	var sides: Array = []
	for index in range(2):
		var seats: Array = []
		for slot in range(2):
			var seat := index * 2 + slot
			seats.append({"open": open[seat], "label": null if open[seat] or str(labels[seat]).is_empty() else labels[seat]} if not open[seat] else {"open": true, "label": null})
		sides.append({"steps": steps[index], "seats": seats})
	return PublicClient.valid_row({"duel_id": "b".repeat(32), "board": BOARD, "posted_ms": posted, "open_until_ms": posted + 7 * 86_400_000, "steps": 12, "mine": false, "sides": sides})

# What the phone keeps -----------------------------------------------------------

func _replies() -> void:
	var row := _row([false, true, true, true], [1, 0])
	_check(not row.is_empty() and row.sides[0].seats[0].label == "Kite" and row.sides[0].seats[1].open, "A list row reads, with its seats")
	_check(PublicClient.valid_row({"duel_id": "b".repeat(32), "board": BOARD}).is_empty(), "A row without its seats is refused")
	var bad := {"duel_id": "b".repeat(32), "board": BOARD, "posted_ms": 1, "open_until_ms": 2, "steps": 12, "sides": [{"steps": 0, "seats": [{"open": false, "label": 5}, {"open": true}]}, {"steps": 0, "seats": [{"open": true}, {"open": true}]}]}
	_check(PublicClient.valid_row(bad).is_empty(), "A seat whose label is not text is refused")
	var page := PublicClient.valid_list({"schema_version": 1, "page": 0, "next": 1, "rows": [_wire_row()]})
	_check(page.get("next") == 1 and page.rows.size() == 1, "A list page reads with its next page")
	_check(PublicClient.valid_list({"schema_version": 1, "page": 0, "next": null, "rows": []}).get("next") == -1, "The last page has no next")
	_check(PublicClient._taken_row({"error": {"code": "spot_taken", "row": _wire_row()}}).duel_id == "b".repeat(32), "A spot_taken refusal carries the row as it is now")
	_check(PublicClient._taken_row({"error": {"code": "spot_taken", "row": null}}).is_empty(), "A closed duel's refusal carries no row")
	var view := DuelsClient.valid_view(_public_view())
	_check(view.has("public") and view.sides[0].seats[0].you and not view.sides[0].seats[1].open and view.sides[1].seats[0].label == "Kite", "A public duel view keeps its seats and list times")
	var broken := _public_view()
	broken.sides[1].erase("seats")
	_check(DuelsClient.valid_view(broken).is_empty(), "A public duel with a side missing its seats is refused")
	var lobby := DuelsClient.valid_lobby({"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [],
		"public": {"version": 1, "on": true, "show_name": false, "partner_on": null, "paused": false, "running": 3}})
	_check(lobby.public == {"on": true, "show_name": false, "partner_on": null, "paused": false, "running": 3, "rules": null, "partner_rules": null}, "The lobby keeps its public part; a server that says nothing of the rules leaves them unknown")
	var told := DuelsClient.valid_lobby({"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [],
		"public": {"version": 1, "on": true, "show_name": false, "partner_on": true, "paused": false, "running": 0, "rules": true, "partner_rules": false}})
	_check(told.public.rules == true and told.public.partner_rules == false, "The lobby keeps whether you and your partner accepted the rules")
	_check(not DuelsClient.valid_lobby({"schema_version": 1, "party": {"partner": null, "intact": false, "invites_in": [], "invite_out": null}, "duels": []}).has("public"), "A lobby from a server without public duels has no public part")
	_check(DuelsClient._held({"amount": 40, "state": "forfeit", "reason": "left"}) == {"amount": 40, "state": "forfeit", "reason": "left"} and DuelsClient._held({"amount": 40, "state": "kept"}).is_empty(), "The held extra reads only in its three states")
	_check(DuelsClient._pay({"turns": 2, "plain": 100, "blooms": 0, "duel": 0, "duel_percent": 50, "boost": 0, "boost_percent": 0, "total": 100, "held": 50}).held == 50, "A public duel's pay keeps its held part")

static func _wire_row() -> Dictionary:
	return {"duel_id": "b".repeat(32), "board": BOARD, "posted_ms": 1, "open_until_ms": 2, "steps": 12, "mine": false,
		"sides": [{"steps": 1, "seats": [{"open": false, "label": "Kite", "look": {"hat": "daisy"}}, {"open": true, "label": null}]}, {"steps": 0, "seats": [{"open": true, "label": null}, {"open": true, "label": null}]}]}

## A public duel as the server sends it to this player, beside Kite with the other pair open.
static func _public_view(mine_open: bool = false, other: Array = [false, true]) -> Dictionary:
	return {"schema_version": 1, "duel_id": "c".repeat(32), "kind": "friend", "board": BOARD, "status": "running", "steps": 12,
		"created_ms": 1, "accepted_ms": 2, "updated_ms": 3, "mine": 0, "ghost": null, "result": null, "eligible": true,
		"public": {"posted_ms": 1, "open_until_ms": 9, "seats_open": 1 + int(mine_open)},
		"sides": [{"members": [ME, null], "you": true, "steps": 0 if mine_open else 1, "ticks": 630, "turn": 0, "finished": false, "left": false, "check": "none", "room_id": ROOM, "invite_code": "abcdefabcdefabcdefab", "hosting": true,
			"seats": [{"open": false, "you": true, "label": null}, {"open": mine_open, "you": false, "label": null}], "looks": [{}, {"hat": "daisy"}]},
			{"members": [null, null], "you": false, "steps": 1, "ticks": 630, "turn": 1, "finished": false, "left": false, "check": "none",
			"seats": [{"open": other[0], "you": false, "label": null if other[0] else "Kite"}, {"open": other[1], "you": false, "label": null}], "looks": [{"hat": "daisy"}, {}]}]}

# Names --------------------------------------------------------------------------

func _names() -> void:
	var name_of := func(id: Variant) -> String: return "You" if id == ME else "Maya" if id == MAYA else ""
	var view := DuelsClient.valid_view(_public_view())
	_check(DuelModel.pair_title(view, 1, name_of) == "Kite + open spot", "A named stranger with an open spot: %s" % DuelModel.pair_title(view, 1, name_of))
	_check(DuelModel.pair_title(view, 0, name_of) == "You + A player", "Your unnamed stranger partner: %s" % DuelModel.pair_title(view, 0, name_of))
	var open_pair := DuelsClient.valid_view(_public_view(false, [true, true]))
	_check(DuelModel.pair_title(open_pair, 1, name_of) == PlayerCopy.PUBLIC_OPEN_PAIR and DuelModel.turn_line(open_pair, 1, name_of) == PlayerCopy.PUBLIC_NOBODY_YET, "An open pair says so, with Nobody yet")
	var strangers := _public_view(false, [false, false])
	strangers.sides[1].seats[0].label = null
	var both := DuelsClient.valid_view(strangers)
	_check(DuelModel.pair_title(both, 1, name_of) == PlayerCopy.LEADERBOARD_A_PAIR, "Two unnamed strangers are A pair, as the leaderboard says")
	var alone := DuelsClient.valid_view(_public_view(true))
	alone.sides[0].turn = -1
	_check(DuelModel.your_turn(alone, ME) and DuelModel.turn_line(alone, 0, name_of) == PlayerCopy.DUEL_YOUR_TURN, "Alone on a new pair, you go first")
	_check(DuelModel.partner_name(alone, ME, name_of) == "", "An open seat beside you has no partner name")
	var waiting := DuelsClient.valid_view(_public_view(true))
	waiting.sides[0].turn = 1
	_check(not DuelModel.your_turn(waiting, ME) and DuelModel.turn_line(waiting, 0, name_of) == PlayerCopy.PUBLIC_WAITING_PARTNER, "The next turn belongs to a partner who hasn't joined")
	_check(DuelModel.action(waiting, ME) == "open", "so the tile opens the duel, with no Play")
	# A stranger takes the open seat after your first turn (the server points the turn at their seat, backend public.ts publicWaitingSlot).
	var taken := DuelsClient.valid_view(_public_view())
	taken.sides[0].turn = 1
	_check(not DuelModel.your_turn(taken, ME) and DuelModel.turn_line(taken, 0, name_of) == PlayerCopy.DUEL_THEIR_TURN % PlayerCopy.PUBLIC_DUEL_PARTNER, "Their turn once a stranger sits beside you: %s" % DuelModel.turn_line(taken, 0, name_of))
	var theirs := DuelsClient.valid_view(_public_view())
	theirs.sides[0].members = [null, MAYA]
	theirs.sides[0].seats = [{"open": false, "you": false, "label": "Kite"}, {"open": false, "you": true, "label": ""}]
	theirs.sides[0].turn = 1
	_check(DuelModel.your_turn(theirs, MAYA) and DuelModel.action(theirs, MAYA) == "play" and DuelModel.turn_line(theirs, 0, func(id: Variant) -> String: return "You" if id == MAYA else "") == PlayerCopy.DUEL_YOUR_TURN, "and the stranger who took it plays next")
	_check(DuelModel.looks(view, 1)[0] == {"hat": "daisy"} and DuelModel.looks(view, 1)[1] == {}, "A stranger wears their look; an open seat wears nothing")
	_check(not DuelModel.seat_stranger(view, 0, 0) and DuelModel.seat_stranger(view, 0, 1) and DuelModel.seat_stranger(view, 1, 0), "You are no stranger; the other seats are")
	var ended := DuelsClient.valid_view(_public_view())
	ended.status = "unfinished"
	ended.result = {"outcome": "none", "reason": "nobody_joined", "margin_ticks": -1}
	_check(DuelModel.result_line(ended) == PlayerCopy.PUBLIC_RESULT_NOBODY, "Nobody joined has its own line")
	var paid := DuelModel.pay_lines({}, {}, true, false, {"amount": 60, "state": "paid", "reason": ""})
	_check(paid.lines == [[PlayerCopy.PUBLIC_HELD_PAID, 60]] and paid.total == 60, "A paid held extra adds to the total")
	var lost := DuelModel.pay_lines({}, {}, true, false, {"amount": 60, "state": "forfeit", "reason": "left"})
	_check(lost.lines.is_empty() and lost.note == PlayerCopy.PUBLIC_HELD_LEFT and lost.note_amount == 60, "A forfeited held extra says why, outside the total")
	_check(ListPage.status_line(_row([false, true, true, true], [1, 0])) == "Kite has played 1 step", "One named player's progress")
	_check(ListPage.status_line(_row([false, false, false, true], [2, 2], ["", "", "Juniper", ""])) == "Both pairs have played 2 steps", "Both pairs level")
	_check(ListPage.status_line(_row([false, false, true, true], [5, 0], ["Pebble", "", "", ""])) == "5 of 12 steps", "A pair with an unnamed player")
	var started := _row([false, true, true, true], [0, 0])
	started.sides[0].played = true
	_check(ListPage.status_line(started) == "0 of 12 steps" and ListPage.status_line(_row([false, true, true, true], [0, 0])) == PlayerCopy.PUBLIC_NO_STEPS, "A pair that played turns but closed no stage yet has played")
	_check(ListPage.posted_text(0, 4 * 60_000) == "Posted 4 min ago" and ListPage.posted_text(0, 3 * 3_600_000) == "Posted 3 h ago", "Posted times read as drawn")
	_check(ListPage.reason_text(Spots.PARTNER_OFF, "Maya", 10) == "Maya has public duels off" and ListPage.reason_text(Spots.LIMIT, "", 10) == "You have 10 duels going", "Greyed lines name the reason")

# The switch as the phone keeps it -----------------------------------------------

## On by default, as the server keeps it (backend leaderboards/member.ts publicDuelsChosen): only an
## off the server said is saved, and an older save's own `public_on: false` never turns it off.
func _switch_kept() -> void:
	var path := "user://test-public-switch.json"
	AtomicFile.write_text(path, JSON.stringify({ME: {"rooms": {}, "rung": [], "public_on": false}}))
	var api := FakeApi.new()
	var client: RefCounted = DuelsClient.new(api, ME, path)
	_check(client.public_on(), "A player the server never answered, or an older save that kept its own default, reads on")
	client.note_public(false)
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(not DuelsClient.new(api, ME, path).public_on() and saved is Dictionary and saved[ME].get("public_off") == true and not saved[ME].has("public_on"), "An off the server said is kept across launches")
	client.note_public(true)
	saved = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(DuelsClient.new(api, ME, path).public_on() and not saved[ME].has("public_off"), "On again keeps nothing: the default")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	api.free()
	# On by default, a player meets the rules at their first post or join: the refusal opens the card once.
	var rules := {"ok": false, "status": 403, "code": "terms_acceptance_required"}
	_check(PublicFlow.rules_refusal(rules, false) and not PublicFlow.rules_refusal(rules, true), "A post or join refused for the rules asks for them, once")
	_check(not PublicFlow.rules_refusal({"ok": false, "code": "public_duels_off"}, false) and not PublicFlow.rules_refusal({"ok": true}, false), "Any other answer is said as usual")
	# A rules refusal again, or a safety reply the phone could not read, gets the rules card rather than only a toast.
	_check(PublicFlow.rules_stop("terms_acceptance_required") and PublicFlow.rules_stop("unsupported_safety_response") and not PublicFlow.rules_stop("public_duels_off"), "Only the rules stops get the rules card")

# Receipts -----------------------------------------------------------------------

func _receipts() -> void:
	var turn := {"kind": "bank", "amount": 100, "total": 100, "bonuses": [], "bonus_percent": 0, "bloom": 1, "bloom_extra": 0, "boost_percent": 0, "boost": 0, "base": 100, "bonus_percents": [], "duel_held": 50, "duel_percent": 50}
	var kept := PollenWallet.checked_receipt({"schema_version": 1, "earned": 100, "balance": 900, "turn": turn, "clears": []})
	_check(int(kept.get("turn", {}).get("duel_held", 0)) == 50, "A public duel turn's receipt keeps its held extra")
	var rows := Breakdown.rows({"schema_version": 1, "earned": 100, "turn": turn, "clears": []})
	_check(rows.any(func(row: Dictionary) -> bool: return row.kind == "reason" and str(row.label).contains("paid when the duel ends")), "The turn card says the duel extra is paid when the duel ends")
	_check(rows.filter(func(row: Dictionary) -> bool: return row.kind == "total")[0].value == "100", "This turn's total leaves the held extra out")

# Safety -------------------------------------------------------------------------

func _safety() -> void:
	_check(SafetyClient.valid_version("2026-11-03") and SafetyClient.valid_version(SafetyClient.TERMS_VERSION) and not SafetyClient.valid_version("soon"), "Any dated rules version reads")
	_check(SafetyClient.valid_duel_blocks([{"handle": "h".repeat(22), "label": null}, {"handle": "k".repeat(22), "label": "Kite"}]).size() == 2, "Duel blocks read by handle")
	_check(SafetyClient.valid_duel_blocks([{"handle": "bad id!", "label": null}]) == null, "A handle that is not one is refused")
	for path: String in ["/v1/safety/config", "/v1/safety/terms", "/v1/safety/blocks"]:
		_check(RoomsApi.capability_headers(HTTPClient.METHOD_GET, path).has(RoomsApi.PUBLIC_DUELS_SAFETY_HEADER), "%s asks with the public duels header, so the server sends their rules and duel blocks" % path)
	_check(not RoomsApi.capability_headers(HTTPClient.METHOD_GET, "/v1/friends").has(RoomsApi.PUBLIC_DUELS_SAFETY_HEADER), "Other routes do not send it")

# A seat given back ------------------------------------------------------------

func _leave() -> void:
	var api := FakeApi.new()
	var client: RefCounted = DuelsClient.new(api, "", "user://test-public-duels.json")
	client._lobby = {"party": {}, "duels": [DuelsClient.valid_view(_public_view())], "limits": {}}
	api.answer = {"ok": true, "status": 200, "data": {"schema_version": 1, "duel": null, "left": true}}
	# Give up on a seat never entered gives it back (backend duels/public.ts giveUpMode "leave").
	var answer: Dictionary = await client.give_up(BOARD, "c".repeat(32), -1)
	_check(answer.ok and answer.left and (answer.duel as Dictionary).is_empty(), "A seat given back answers left with no duel")
	_check(client.last_lobby().duels.is_empty(), "and the duel leaves the kept lobby")
	var post := PublicClient.new(api, client)
	api.answer = {"ok": false, "status": 409, "code": "spot_taken", "data": {"error": {"code": "spot_taken", "row": _wire_row()}}}
	var taken: Dictionary = await post.join(BOARD, "b".repeat(32), Spots.ALONE, -1, "k".repeat(22))
	_check(not taken.ok and taken.code == "spot_taken" and taken.row.duel_id == "b".repeat(32), "A spot taken first comes back with its row")
	_check(api.asked[-1][2] == {"schema_version": 1, "idempotency_key": "k".repeat(22), "as": "alone", "seat": null}, "Join sends its key and lets the server pick: %s" % [api.asked[-1][2]])
	# A public duel's room is known as one, for the room screens and the history passes that skip it.
	var shared: RefCounted = DuelsClient.shared(api, ME)
	shared._remember([DuelsClient.valid_view(_public_view())])
	_check(DuelsClient.public_room(ROOM) and shared.room_kind(ROOM) == "public", "A public duel's room is kept as public")
	_check(not ReplaysFlow._replay_save_transient({"status": 409, "code": "public_duel_history_off"}), "The server keeping a public room's recordings is final, never retried")
	_check(RoomPartnerNames.public_partner(ROOM) == PlayerCopy.PUBLIC_A_PLAYER and RoomPartnerNames.public_partner("x".repeat(22)) == "", "A public room's unnamed stranger is A player; another room asks its own resolver")
	_check(not RoomPartnerNames.presence_shown(ROOM), "A public room shows no partner presence")
	var named := _public_view()
	named.sides[0].seats[1].label = "Kite"
	shared._remember([DuelsClient.valid_view(named)])
	_check(RoomPartnerNames.public_partner(ROOM) == "Kite", "A named stranger partner keeps their shown name in the room")
	DuelsClient.clear_owner(ME)
	_check(not DuelsClient.public_room(ROOM), "Account deletion forgets it")
	api.free()

# Surfaces -----------------------------------------------------------------------

func _surfaces() -> void:
	var original := {"size": root.size, "content_scale_size": root.content_scale_size, "content_scale_mode": root.content_scale_mode, "content_scale_aspect": root.content_scale_aspect}
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	for screen: Array in SCREENS: await _screen(screen[0], screen[1], screen[2])
	SafeArea.simulate(Rect2())
	SafeArea.poll(self)
	for property: String in original: root.set(property, original[property])
	await _settle()

func _screen(size: Vector2i, insets: Vector4, name: String) -> void:
	root.size = size
	SafeArea.simulate(Rect2(insets.x, insets.y, size.x - insets.x - insets.z, size.y - insets.y - insets.w))
	SafeArea.poll(self)
	await _settle()
	var safe := SafeArea.rect(root)
	var name_of := func(id: Variant) -> String: return "You" if id == ME else "Maya" if id == MAYA else ""
	var lobby := DuelsScreen.new()
	lobby.me = ME
	lobby.name_of = name_of
	lobby.public_shown = true
	root.add_child(lobby)
	await _settle()
	lobby.show_lobby(DuelsClient.valid_lobby({"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [_public_view()],
		"public": {"version": 1, "on": false, "show_name": false, "partner_on": true, "paused": false, "running": 1}}))
	await _settle()
	var row := lobby.root.find_child("DuelsPublic", true, false) as Button
	_check(row != null and row.is_visible_in_tree() and _inside(row, safe), "%s: the lobby's Public duels row shows" % name)
	_check(lobby.root.find_child("PublicTag", true, false) != null, "%s: a public duel's tile wears its tag" % name)
	_check(_texts(row).has(PlayerCopy.PUBLIC_DUELS_ROW_OFF), "%s: with the switch off the row invites you in" % name)
	var asked := [false]
	lobby.public_requested.connect(func() -> void: asked[0] = true)
	row.pressed.emit()
	_check(asked[0], "%s: the row asks for the list" % name)
	# The list (board 2), Alone and With Maya.
	var page := ListPage.new()
	page.partner_name = "Maya"
	page.boards = [[BOARD, BOARD]]
	page.known = func(_row: Dictionary) -> Dictionary: return {"chapter_open": true, "partner_on": true, "at_limit": false}
	lobby.open_overlay(page)
	await _settle()
	page.show_rows([_row([false, true, true, true], [1, 0]), _row([false, false, false, true], [2, 2], ["", "", "Juniper", ""]), _row([false, true, false, true], [2, 2], ["", "", "Moss", ""])], 1)
	await _settle()
	_check(_fits(page, "PublicList"), "%s: the list page's header and filters fit" % name)
	var joins := page.root.find_children("PublicJoin", "Button", true, false)
	_check(joins.size() == 3 and joins.all(func(button: Button) -> bool: return not button.disabled), "%s: every row joins alone" % name)
	_check(page.root.find_child("PublicMore", true, false) != null, "%s: Show more reads the next page" % name)
	for button: Button in joins: _check(_inside(button, safe), "%s: Join is inside the safe area" % name)
	page._set_joining(Spots.PARTY)
	await _settle()
	joins = page.root.find_children("PublicJoin", "Button", true, false)
	_check(not joins[0].disabled and joins[1].disabled and joins[2].disabled, "%s: with Maya, only the duel with a whole open pair joins" % name)
	var reasons := page.root.find_children("PublicReason", "Label", true, false).map(func(label: Label) -> String: return label.text)
	_check(reasons.has(PlayerCopy.PUBLIC_REASON_ONE_LEFT) and reasons.has(PlayerCopy.PUBLIC_REASON_SPLIT), "%s: greyed rows say why: %s" % [name, reasons])
	# Maya has not accepted the rules (the lobby said so): every party Join greys with that reason, before any tap.
	page.known = func(_row: Dictionary) -> Dictionary: return {"chapter_open": true, "partner_on": true, "partner_rules": false, "at_limit": false}
	page.redraw()
	await _settle()
	joins = page.root.find_children("PublicJoin", "Button", true, false)
	reasons = page.root.find_children("PublicReason", "Label", true, false).map(func(label: Label) -> String: return label.text)
	_check(joins.all(func(button: Button) -> bool: return button.disabled) and reasons.count(PlayerCopy.PUBLIC_PARTNER_RULES % "Maya") == 3, "%s: a partner without the rules greys every party Join: %s" % [name, reasons])
	for label: Label in page.root.find_children("PublicReason", "Label", true, false): _check(_inside(label, safe), "%s: the reason fits inside the safe area" % name)
	page.known = func(_row: Dictionary) -> Dictionary: return {"chapter_open": true, "partner_on": true, "partner_rules": true, "at_limit": false}
	page.redraw()
	await _settle()
	joins = page.root.find_children("PublicJoin", "Button", true, false)
	var tapped := []
	page.join_requested.connect(func(item: Dictionary, seat: int, _control: Control) -> void: tapped.append(seat))
	joins[0].pressed.emit()
	_check(tapped == [-1], "%s: Join asks for the server's pick" % name)
	page.update_row("b".repeat(32), _row([false, false, true, true], [1, 0]), PlayerCopy.PUBLIC_SPOT_TAKEN)
	await _settle()
	_check(page.root.find_children("PublicReason", "Label", true, false).any(func(label: Label) -> bool: return label.text == PlayerCopy.PUBLIC_SPOT_TAKEN), "%s: a spot taken first says so on its row" % name)
	var older: int = page.begin_read()
	var newer: int = page.begin_read()
	_check(not page.answered(older, page.scope, page.sort) and page.reading(), "%s: an answer a newer read overtook is dropped" % name)
	_check(not page.answered(newer, "all", "almost_full") and not page.reading(), "%s: an answer for another sort is dropped, and the read is over" % name)
	var count: int = page.rows().size()
	page.show_rows([page.rows()[0]], -1, true)
	_check(page.rows().size() == count, "%s: a row already listed is not added twice" % name)
	# The join cards (boards 3 and 4).
	var confirmed := [0]
	for case: Array in [[Spots.ALONE, 1], [Spots.ALONE, 2], [Spots.PARTY, 2]]:
		var card := Sheets.join(page.root, _row([false, true, true, true], [1, 0]), case[1], case[0], {"title": "Sleeping Lighthouse", "partner": "Maya"}, func() -> void: confirmed[0] += 1)
		page.hold_modal(card)
		await _settle()
		var go := card.find_child("PublicJoinConfirm", true, false) as Button
		_check(go != null and _inside(go, safe), "%s: the %s join card's Join and play shows" % [name, case[0]])
		var title: String = card.title_label.text
		_check(title == ("Join beside Kite?" if case[1] == 1 else "Take a pair spot?" if case[0] == Spots.ALONE else "Join with Maya?"), "%s: the join card reads %s" % [name, title])
		go.pressed.emit()
		await _settle()
	_check(confirmed[0] == 3, "%s: Join and play runs after the card closes" % name)
	# The rules card before a public post or join (rules page board A): the rules inline, both buttons inside the safe
	# area, held while it checks, and no red anywhere.
	var rules_asked := [0, 0]
	var rules_card := Sheets.rules_entry(page.root, {}, func() -> void: rules_asked[0] += 1, func() -> void: rules_asked[1] += 1)
	page.hold_modal(rules_card)
	await _settle()
	var read := rules_card.find_child("PublicRulesRead", true, false) as Button
	var go := rules_card.find_child("PublicRulesAccept", true, false) as Button
	_check(read != null and go != null and read.text == PlayerCopy.PUBLIC_RULES_READ and go.text == PlayerCopy.PUBLIC_ACCEPT_JOIN and _inside(read, safe) and _inside(go, safe), "%s: the rules card's Read the rules and Accept and join show" % name)
	_check(rules_card.title_label.text == PlayerCopy.PUBLIC_RULES_FIRST and _texts(rules_card).has(PlayerCopy.RULES_SHARE) and _texts(rules_card).has(PlayerCopy.RULES_NOT_ALLOWED), "%s: the rules card reads the rules inline" % name)
	read.pressed.emit()
	go.pressed.emit()
	Sheets.rules_entry_hold(rules_card, true)
	_check(rules_asked == [1, 1] and is_instance_valid(rules_card) and read.disabled and go.disabled and go.text == PlayerCopy.RULES_CHECKING, "%s: the card stays while it checks, both buttons greyed" % name)
	_check(not _red(rules_card), "%s: nothing on the rules card is red" % name)
	rules_card.close()
	await _settle()
	page.close()
	await _settle()
	# Start a duel's Anyone (board 5A).
	var start := ChallengePage.new()
	start.chapters = [BOARD]
	start.public_offered = true
	start.anyone = true
	start.partner_name = "Maya"
	lobby.open_overlay(start)
	await _settle()
	start._pick_chapter(BOARD)
	await _settle()
	var send := start.root.find_child("DuelSend", true, false) as Button
	_check(send.text == PlayerCopy.PUBLIC_POST_DUEL and not send.disabled, "%s: Anyone posts, with Post duel" % name)
	_check(start.root.find_child("PublicPostPreview", true, false) != null, "%s: the seats others will see show under Post as" % name)
	var posted := []
	start.post_requested.connect(func(joining: String, chapter: String, _control: Control) -> void: posted.append([joining, chapter]))
	send.pressed.emit()
	_check(posted == [["party", BOARD]], "%s: Post duel posts with Maya on the chapter" % name)
	# Maya has not accepted the community rules: Post duel with her greys with the reason; Alone posts.
	start.set_partner("Maya", {}, PlayerCopy.PUBLIC_PARTNER_RULES % "Maya")
	await _settle()
	var post_reason := start.root.find_child("PublicPostReason", true, false) as Label
	_check(send.disabled and post_reason != null and post_reason.text == PlayerCopy.PUBLIC_PARTNER_RULES % "Maya" and _inside(post_reason, safe), "%s: Post duel with Maya greys with the reason" % name)
	start._post_as_chosen("alone")
	await _settle()
	_check(not send.disabled and start.root.find_child("PublicPostReason", true, false) == null, "%s: posting alone is open" % name)
	start.close()
	await _settle()
	# The duel page (boards 3 and 6), its stranger card and block card.
	var duel := DuelPage.new()
	duel.me = ME
	duel.name_of = name_of
	duel.view = DuelsClient.valid_view(_public_view())
	lobby.open_overlay(duel)
	await _settle()
	duel.held = {"amount": 45, "state": "running", "reason": ""}
	await _settle()
	_check(duel.root.find_child("PublicTag", true, false) != null, "%s: the duel page wears the PUBLIC tag" % name)
	var held := duel.root.find_child("DuelHeld", true, false) as Label
	_check(held != null and held.text.contains("45"), "%s: the duel extra held so far shows" % name)
	var card := duel.root.find_child("DuelTurnCard", true, false) as Control
	_check(card != null and _inside(card, safe), "%s: the turn card shows whole (%s in %s)" % [name, card.get_global_rect() if card != null else Rect2(), safe])
	var strangers := []
	duel.stranger_requested.connect(func(_view: Dictionary, index: int, slot: int) -> void: strangers.append([index, slot]))
	var kite := duel.root.find_child("DuelSeat1_0", true, false)
	_check(kite is Button, "%s: a stranger's pip is a button" % name)
	if kite is Button: kite.pressed.emit()
	_check(strangers == [[1, 0]], "%s: it asks for the stranger's card" % name)
	_check(not (duel.root.find_child("DuelSeat0_0", true, false) is Button), "%s: your own pip is no button" % name)
	var actions := {"report": func() -> void: pass, "block": func() -> void: pass}
	var stranger := Sheets.stranger(duel.root, {"name": "Kite", "partner": false, "color": "peach", "over": false, "duel_id": "c".repeat(32)}, {}, actions)
	await _settle()
	_check(stranger.find_child("PublicReport", true, false) != null and stranger.find_child("PublicBlock", true, false) != null and stranger.find_child("PublicAddFriend", true, false) == null, "%s: a running duel's stranger card has Report and Block, no Add friend" % name)
	_check(stranger.find_child("PublicStrangerFaces", true, false) != null and stranger.find_children("Face_*", "Button", true, false).size() == 8, "%s: the Reactions grid sits inside the card" % name)
	stranger.close()
	actions["befriend"] = func() -> void: pass
	stranger = Sheets.stranger(duel.root, {"name": "Kite", "partner": true, "color": "peach", "over": true, "duel_id": "c".repeat(32)}, {}, actions)
	await _settle()
	_check(stranger.find_child("PublicAddFriend", true, false) != null, "%s: after the duel, Add friend" % name)
	stranger.close()
	var block := Sheets.block(duel.root, "Kite", true, func() -> void: pass)
	await _settle()
	_check((block.find_child("PublicBlockConfirm", true, false) as Button).text == PlayerCopy.PUBLIC_BLOCK_LEAVE, "%s: blocking your partner reads Block and leave" % name)
	block.close()
	var first := Sheets.first_time(duel.root, false, func(_named: bool) -> void: pass)
	await _settle()
	_check(first.find_child("PublicShowNameSwitch", true, false) != null and _inside(first.find_child("PublicTurnOn", true, false), safe), "%s: the first-time card has the name switch and Turn on" % name)
	_check((first.find_child("PublicTurnOn", true, false) as Button).text == PlayerCopy.PUBLIC_TURN_ON, "%s: with the switch turned off it says Turn on" % name)
	first.close()
	var rules_first := Sheets.first_time(duel.root, false, func(_named: bool) -> void: pass, PlayerCopy.PUBLIC_FIRST_CONTINUE)
	await _settle()
	_check((rules_first.find_child("PublicTurnOn", true, false) as Button).text == PlayerCopy.PUBLIC_FIRST_CONTINUE, "%s: with the switch on by default it says Continue, the rules next" % name)
	rules_first.close()
	duel.close()
	await _settle()
	# The result's held extra.
	var result := ResultPage.new()
	result.me = ME
	result.name_of = name_of
	var ended := DuelsClient.valid_view(_public_view())
	ended.status = "unfinished"
	ended.result = {"outcome": "none", "reason": "nobody_joined", "margin_ticks": -1}
	result.view = ended
	result.held = {"amount": 30, "state": "forfeit", "reason": "nobody_joined"}
	lobby.open_overlay(result)
	await _settle()
	_check(result.root.find_child("DuelHeldNote", true, false) != null, "%s: a held extra not paid says why" % name)
	result.close()
	await _settle()
	# A win the goals did not count says so while Fruits show, and nothing while they hide.
	for fruits: bool in [true, false]:
		var won := ResultPage.new()
		won.me = ME
		won.name_of = name_of
		won.show_fruits = fruits
		var decided := DuelsClient.valid_view(_public_view())
		decided.status = "decided"
		decided.result = {"outcome": "won", "reason": "faster", "margin_ticks": 30}
		won.view = decided
		won.win_bonus = {"amount": 0, "counted": false, "reason": "same_pair", "goal_reason": "same_pair"}
		lobby.open_overlay(won)
		await _settle()
		var line := won.root.find_child("DuelResultLine", true, false) as Label
		_check(line != null and line.text.ends_with(PlayerCopy.PUBLIC_WIN_NOT_COUNTED) == fruits, "%s: the goals line shows only while Fruits show (%s)" % [name, fruits])
		won.close()
		await _settle()
	lobby.close()
	await _settle()

func _fits(page: CanvasLayer, page_name: String) -> bool:
	var scroll := page.root.find_child(page_name + "Scroll", true, false) as ScrollContainer
	return scroll != null and scroll.get_v_scroll_bar().max_value <= scroll.size.y + 0.5

## Whether any button under `node` wears the danger (coral) style.
static func _red(node: Node) -> bool:
	return node.find_children("*", "Button", true, false).any(func(button: Button) -> bool:
		var style := button.get_theme_stylebox("normal") as StyleBoxFlat
		return style != null and style.bg_color == Color("e9b3aa"))

static func _inside(control: Control, safe: Rect2) -> bool:
	return control != null and safe.grow(0.5).encloses(control.get_global_rect())

static func _texts(node: Node) -> Array:
	return node.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
