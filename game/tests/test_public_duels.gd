extends SceneTree
## Public duels on the phone (made by the match queue): the replies the phone keeps (a public duel
## view, the lobby's switch part, the held duel extra and its receipt line), how a seat is named (never
## by a stranger's id), and every surface that shows one: a lobby tile (5C), the duel page with its
## stranger card and block card (6.3, 6.4), the first-time and rules cards (6.2), the result's held
## extra, Settings' rows (6.1) and Reports & blocked players. Layouts are checked at phone sizes.
## Synthetic ids only.
const SafeArea = preload("res://presentation/safe_area.gd")
const DuelsClient = preload("res://services/duels_client.gd")
const DuelModel = preload("res://services/duel_model.gd")
const Sheets = preload("res://presentation/duels/public_sheets.gd")
const Seats = preload("res://presentation/duels/public_seats.gd")
const DuelsScreen = preload("res://presentation/duels/duels_screen.gd")
const DuelPage = preload("res://presentation/duels/duel_page.gd")
const ResultPage = preload("res://presentation/duels/duel_result_page.gd")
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
const BlockPopup = preload("res://presentation/block_popup.gd")
const Kit = preload("res://presentation/duels/duel_kit.gd")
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

class StubFlow extends Node:
	var host: Node
	func _name_of(_id: Variant) -> String: return ""

func _settle() -> void:
	for i in range(4): await process_frame

func _run() -> void:
	_replies()
	_names()
	_receipts()
	_switch_kept()
	_safety()
	await _leave()
	await _surfaces()
	print("AFTER YOU PUBLIC DUELS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

# What the phone keeps -----------------------------------------------------------

func _replies() -> void:
	var view := DuelsClient.valid_view(_public_view())
	_check(view.has("public") and view.sides[0].seats[0].you and view.sides[1].seats[0].label == "Kite", "A public duel view keeps its seats")
	_check(view.sides.all(func(side: Dictionary) -> bool: return side.seats.all(func(seat: Dictionary) -> bool: return not seat.has("open"))), "and keeps no open seat: every seat is taken (backend duels/public.ts)")
	var bare := _public_view()
	bare.public.erase("open_until_ms")
	bare.public.erase("seats_open")
	for side: Dictionary in bare.sides:
		for seat: Dictionary in side.seats: seat.erase("open")
	_check(not DuelsClient.valid_view(bare).is_empty(), "A view without the open-seat fields 0.8.x phones need still reads")
	var broken := _public_view()
	broken.sides[1].erase("seats")
	_check(DuelsClient.valid_view(broken).is_empty(), "A public duel with a side missing its seats is refused")
	var lobby := DuelsClient.valid_lobby({"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [],
		"public": {"version": 1, "on": true, "partner_on": null, "paused": false, "running": 3}})
	_check(lobby.public == {"on": true, "partner_on": null, "paused": false, "running": 3, "rules": null, "partner_rules": null}, "The lobby keeps its public part; a server that says nothing of the rules leaves them unknown")
	var told := DuelsClient.valid_lobby({"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [],
		"public": {"version": 1, "on": true, "partner_on": true, "paused": false, "running": 0, "rules": true, "partner_rules": false}})
	_check(told.public.rules == true and told.public.partner_rules == false, "The lobby keeps whether you and your partner accepted the rules")
	_check(not DuelsClient.valid_lobby({"schema_version": 1, "party": {"partner": null, "intact": false, "invites_in": [], "invite_out": null}, "duels": []}).has("public"), "A lobby from a server without public duels has no public part")
	_check(DuelsClient._held({"amount": 40, "state": "forfeit", "reason": "left"}) == {"amount": 40, "state": "forfeit", "reason": "left"} and DuelsClient._held({"amount": 40, "state": "kept"}).is_empty(), "The held extra reads only in its three states")
	_check(DuelsClient._pay({"turns": 2, "plain": 100, "blooms": 0, "duel": 0, "duel_percent": 50, "boost": 0, "boost_percent": 0, "total": 100, "held": 50}).held == 50, "A public duel's pay keeps its held part")

## A public duel as the server sends it to this player: an unnamed stranger beside you, Kite and another stranger
## on the other pair. Every seat is taken; `open`, `open_until_ms` and `seats_open` stay on the wire for 0.8.x phones.
static func _public_view() -> Dictionary:
	return {"schema_version": 1, "duel_id": "c".repeat(32), "kind": "friend", "board": BOARD, "status": "running", "steps": 12,
		"created_ms": 1, "accepted_ms": 2, "updated_ms": 3, "mine": 0, "ghost": null, "result": null, "eligible": true,
		"public": {"posted_ms": 1, "open_until_ms": 1, "seats_open": 0},
		"sides": [{"members": [ME, null], "you": true, "steps": 1, "ticks": 630, "turn": 0, "finished": false, "left": false, "check": "none", "room_id": ROOM, "invite_code": "abcdefabcdefabcdefab", "hosting": true,
			"seats": [{"open": false, "you": true, "label": null}, {"open": false, "you": false, "label": null}], "looks": [{}, {"hat": "daisy"}]},
			{"members": [null, null], "you": false, "steps": 1, "ticks": 630, "turn": 1, "finished": false, "left": false, "check": "none",
			"seats": [{"open": false, "you": false, "label": "Kite"}, {"open": false, "you": false, "label": null}], "looks": [{"hat": "daisy"}, {}]}]}

## Seat 1 of a queue-made side whose room seat 0 has not made yet: the server names seat 0's turn, no run played, no room.
static func _held_view() -> Dictionary:
	var view := _public_view()
	view.sides[0].members = [MAYA, ME]
	view.sides[0].steps = 0
	view.sides[0].turn = 0
	view.sides[0].played = false
	view.sides[0].room_id = null
	view.sides[0].invite_code = null
	view.sides[0].hosting = false
	view.sides[0].seats = [{"open": false, "you": false, "label": ""}, {"open": false, "you": true, "label": null}]
	return view

# Names --------------------------------------------------------------------------

func _names() -> void:
	var name_of := func(id: Variant) -> String: return "You" if id == ME else "Maya" if id == MAYA else ""
	var view := DuelsClient.valid_view(_public_view())
	_check(DuelModel.pair_title(view, 1, name_of) == "Kite + A player", "A named stranger beside an unnamed one: %s" % DuelModel.pair_title(view, 1, name_of))
	_check(DuelModel.pair_title(view, 0, name_of) == "You + A player", "Your unnamed stranger partner: %s" % DuelModel.pair_title(view, 0, name_of))
	var strangers := _public_view()
	strangers.sides[1].seats[0].label = null
	var both := DuelsClient.valid_view(strangers)
	_check(DuelModel.pair_title(both, 1, name_of) == PlayerCopy.LEADERBOARD_A_PAIR, "Two unnamed strangers are A pair, as the leaderboard says")
	var held := DuelsClient.valid_view(_held_view())
	_check(not DuelModel.your_turn(held, ME) and DuelModel.waiting_on_teammate(held, ME) and DuelModel.action(held, ME) == "open", "Seat 1 before the room exists: no turn, no Play, waiting on the teammate")
	_check(DuelModel.turn_line(held, 0, name_of) == PlayerCopy.DUEL_THEIR_TURN % "Maya", "and the line is their teammate's turn: %s" % DuelModel.turn_line(held, 0, name_of))
	var opened := _held_view()
	opened.sides[0].turn = -1
	opened.sides[0].room_id = ROOM
	var seen := DuelsClient.valid_view(opened)
	_check(DuelModel.your_turn(seen, ME) and not DuelModel.waiting_on_teammate(seen, ME), "Once seat 0's room exists seat 1 reads the normal state")
	var first := DuelsClient.valid_view(_public_view())
	first.sides[0].turn = -1
	first.sides[0].steps = 0
	_check(DuelModel.your_turn(first, ME) and DuelModel.turn_line(first, 0, name_of) == PlayerCopy.DUEL_YOUR_TURN, "Before any turn, you may go first")
	_check(DuelModel.partner_name(first, ME, name_of) == PlayerCopy.PUBLIC_DUEL_PARTNER, "Your unnamed partner is your partner")
	# After your first turn the server points the turn at your partner's seat, entered or not (backend public.ts publicWaitingSlot).
	var taken := DuelsClient.valid_view(_public_view())
	taken.sides[0].turn = 1
	_check(not DuelModel.your_turn(taken, ME) and DuelModel.turn_line(taken, 0, name_of) == PlayerCopy.DUEL_THEIR_TURN % PlayerCopy.PUBLIC_DUEL_PARTNER, "Their turn next: %s" % DuelModel.turn_line(taken, 0, name_of))
	_check(DuelModel.action(taken, ME) == "open", "so the tile opens the duel, with no Play")
	# A partner who gave up before entering ends your side like any give up (backend duels/model.ts giveUp): never an open spot.
	var sent := _public_view()
	sent.status = "decided"
	sent.sides[0].left = true
	sent.sides[0].gave_up_by = 1
	sent.result = {"outcome": "lost", "reason": "left", "margin_ticks": null}
	var quit := DuelsClient.valid_view(sent)
	_check(DuelModel.turn_line(quit, 0, name_of) == PlayerCopy.DUEL_GAVE_UP and DuelModel.gave_up_by(quit, 0, ME) == "partner" and DuelModel.pair_title(quit, 0, name_of) == "You + A player", "A teammate's give up shows as theirs, beside you in their seat")
	var theirs := DuelsClient.valid_view(_public_view())
	theirs.sides[0].members = [null, MAYA]
	theirs.sides[0].seats = [{"open": false, "you": false, "label": "Kite"}, {"open": false, "you": true, "label": ""}]
	theirs.sides[0].turn = 1
	_check(DuelModel.your_turn(theirs, MAYA) and DuelModel.action(theirs, MAYA) == "play" and DuelModel.turn_line(theirs, 0, func(id: Variant) -> String: return "You" if id == MAYA else "") == PlayerCopy.DUEL_YOUR_TURN, "and the stranger who took it plays next")
	_check(DuelModel.looks(view, 1)[0] == {"hat": "daisy"} and DuelModel.looks(view, 1)[1] == {}, "A stranger wears their look, one who wears nothing plain")
	_check(not DuelModel.seat_stranger(view, 0, 0) and DuelModel.seat_stranger(view, 0, 1) and DuelModel.seat_stranger(view, 1, 0), "You are no stranger; the other seats are")
	var ended := DuelsClient.valid_view(_public_view())
	ended.status = "unfinished"
	ended.result = {"outcome": "none", "reason": "nobody_joined", "margin_ticks": -1}
	_check(DuelModel.result_line(ended) == PlayerCopy.PUBLIC_RESULT_NOBODY, "Nobody joined has its own line")
	var paid := DuelModel.pay_lines({}, {}, true, false, {"amount": 60, "state": "paid", "reason": ""})
	_check(paid.lines == [[PlayerCopy.PUBLIC_DUEL_BONUS, 60]] and paid.total == 60, "A paid held extra adds to the total")
	var dual := DuelModel.pay_lines({"turns": 2, "plain": 100, "blooms": 0, "duel": 20, "duel_percent": 20, "boost": 0, "boost_percent": 0, "total": 120}, {}, true, false, {"amount": 60, "state": "paid", "reason": ""})
	_check(dual.lines.filter(func(line: Array) -> bool: return str(line[0]).begins_with(PlayerCopy.PUBLIC_DUEL_BONUS)).size() == 1, "A public duel shows one Duel bonus row, never a premium and a held one")
	_check(DuelsClient._pay({"turns": 2, "plain": 100, "blooms": 0, "duel": 0, "duel_percent": 0, "boost": 0, "boost_percent": 0, "total": 100, "xp": {"gain": 25.0, "total": 125.0, "level": 2.0}}).xp == {"gain": 25, "total": 125, "level": 2}, "A duel's pay keeps the XP its receipt carries")
	_check(DuelsClient._pay({"turns": 2, "plain": 100, "blooms": 0, "duel": 0, "duel_percent": 0, "boost": 0, "boost_percent": 0, "total": 100, "xp": {"gain": 75.0, "total": 200.0, "level": 3.0, "win": 50.0}}).xp == {"gain": 75, "total": 200, "level": 3, "win": 50}, "A won duel's pay keeps its played plus win XP as one total")
	var lost := DuelModel.pay_lines({}, {}, true, false, {"amount": 60, "state": "forfeit", "reason": "left"})
	_check(lost.lines.is_empty() and lost.note == PlayerCopy.PUBLIC_HELD_LEFT, "A forfeited duel bonus says why in one line, outside the total")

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

# Give up ----------------------------------------------------------------------

func _leave() -> void:
	var api := FakeApi.new()
	var client: RefCounted = DuelsClient.new(api, "", "user://test-public-duels.json")
	client._lobby = {"party": {}, "duels": [DuelsClient.valid_view(_public_view())], "limits": {}}
	# Give up on a seat never entered is a give up like any other (backend duels/model.ts giveUp): the answer is the ended duel.
	var gave := _public_view()
	gave.status = "decided"
	gave.sides[0].left = true
	gave.sides[0].gave_up_by = 0
	gave.result = {"outcome": "lost", "reason": "left", "margin_ticks": null}
	api.answer = {"ok": true, "status": 200, "data": {"schema_version": 1, "duel": gave}}
	var answer: Dictionary = await client.give_up(BOARD, "c".repeat(32))
	_check(answer.ok and answer.duel.status == "decided" and answer.duel.sides[0].left and DuelModel.gave_up_by(answer.duel, 0, ME) == "you", "A give up before entering answers the ended duel")
	_check(client.last_lobby().duels.size() == 1 and client.last_lobby().duels[0].status == "decided", "and the duel stays in the kept lobby, ended")
	# A public duel's room is known as one, for the room screens and the whole-room transfer that skips it.
	var shared: RefCounted = DuelsClient.shared(api, ME)
	shared._remember([DuelsClient.valid_view(_public_view())])
	_check(DuelsClient.public_room(ROOM) and shared.room_kind(ROOM) == "public", "A public duel's room is kept as public")
	_check(not ReplaysFlow._replay_save_transient({"status": 409, "code": "public_duel_history_off"}), "The server keeping a public room's whole-room transfer off is final, never retried")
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
	root.add_child(lobby)
	await _settle()
	lobby.show_lobby(DuelsClient.valid_lobby({"schema_version": 1, "party": {"partner": MAYA, "intact": true, "invites_in": [], "invite_out": null}, "duels": [_public_view()],
		"public": {"version": 1, "on": false, "partner_on": true, "paused": false, "running": 1}}))
	await _settle()
	_check(lobby.root.find_child("PublicTag", true, false) != null, "%s: a public duel's tile wears its tag" % name)
	_check(lobby.root.find_child("DuelsPublic", true, false) == null, "%s: the lobby has no Public duels row" % name)
	var page := DuelPage.new()
	page.me = ME
	page.name_of = name_of
	page.view = DuelsClient.valid_view(_public_view())
	lobby.open_overlay(page)
	await _settle()
	# The rules card before anything public (rules page board A): the rules inline, both buttons inside the safe
	# area, held while it checks, and no red anywhere.
	var rules_asked := [0, 0]
	var rules_card := Sheets.rules_entry(page.root, {}, func() -> void: rules_asked[0] += 1, func() -> void: rules_asked[1] += 1)
	page.hold_modal(rules_card)
	await _settle()
	var read := rules_card.find_child("PublicRulesRead", true, false) as Button
	var go := rules_card.find_child("PublicRulesAccept", true, false) as Button
	_check(read != null and go != null and read.text == PlayerCopy.PUBLIC_RULES_READ and go.text == PlayerCopy.PUBLIC_ACCEPT_JOIN and _inside(read, safe) and _inside(go, safe), "%s: the rules card's Read the rules and Accept and join show" % name)
	_check(rules_card.title_label.text == PlayerCopy.PUBLIC_RULES_FIRST and _texts(rules_card).has(PlayerCopy.RULES_KIND) and _texts(rules_card).has(PlayerCopy.RULES_REPORT), "%s: the rules card reads the rules inline" % name)
	var lined := true
	for mark: Control in rules_card.find_children("RuleMark", "Control", true, false):
		var label := mark.get_parent().get_child(1) as Label
		var icon := mark.get_child(0) as Control
		var icon_mid := icon.get_global_rect().get_center().y
		var line_mid := label.get_global_rect().position.y + label.get_line_height() / 2.0
		lined = lined and absf(icon_mid - line_mid) <= 1.0 and label.get_global_rect().position.x >= mark.get_global_rect().end.x
	_check(lined and not rules_card.find_children("RuleMark", "Control", true, false).is_empty(), "%s: each rule's icon centres on its first text line, words beside it" % name)
	read.pressed.emit()
	go.pressed.emit()
	Sheets.rules_entry_hold(rules_card, true)
	_check(rules_asked == [1, 1] and is_instance_valid(rules_card) and read.disabled and go.disabled and go.text == PlayerCopy.RULES_CHECKING, "%s: the card stays while it checks, both buttons greyed" % name)
	_check(not _red(rules_card), "%s: nothing on the rules card is red" % name)
	rules_card.close()
	await _settle()
	page.close()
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
	_check(duel.root.find_child("DuelPlay", true, false) != null, "%s: your own turn shows its button" % name)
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
	await _settle()
	# You in slot 1: your partner is drawn second, in green, and their card's pip is green too.
	var second := _public_view()
	second.sides[0].members = [null, ME]
	second.sides[0].seats = [{"open": false, "you": false, "label": "Kite"}, {"open": false, "you": true, "label": null}]
	var stub := StubFlow.new()
	stub.host = Node.new()
	PublicFlow.new(stub).stranger(duel, DuelsClient.valid_view(second), 0, 0)
	await _settle()
	stranger = duel.root.find_child("PublicStrangerCard", true, false)
	var pips: Array = stranger.find_children("PipAvatar*", "", true, false) if stranger != null else []
	_check(not pips.is_empty() and pips[0]._color == Kit.SECOND_PIP, "%s: your partner's card wears the colour they are drawn in" % name)
	stub.host.free()
	stub.free()
	stranger.close()
	actions["befriend"] = func() -> void: pass
	var blocks := [0]
	actions["block"] = func() -> void: blocks[0] += 1
	stranger = Sheets.stranger(duel.root, {"name": "Kite", "partner": true, "color": "peach", "over": true, "duel_id": "c".repeat(32)}, {}, actions)
	await _settle()
	_check(stranger.find_child("PublicAddFriend", true, false) != null, "%s: after the duel, Add friend" % name)
	(stranger.find_child("PublicBlock", true, false) as Button).pressed.emit()
	await _settle()
	_check(blocks[0] == 1 and not is_instance_valid(stranger), "%s: Block on a stranger's card runs its block action once, the card closed" % name)
	# The block pop-up's extra line: a partner's block says you leave the duel and the bonus is paid; a stranger's has none.
	var partner_pop := BlockPopup.open(duel.root, "Kite", func() -> void: pass, Callable(), PublicFlow.block_note(true, "Kite"))
	await _settle()
	_check(_labels_have(partner_pop, "Kite is your partner, so you leave this duel.") and _labels_have(partner_pop, "The duel bonus your turns earned is still paid."), "%s: a partner's block says you leave the duel and the bonus is still paid" % name)
	partner_pop.queue_free()
	var stranger_pop := BlockPopup.open(duel.root, "Kite", func() -> void: pass, Callable(), PublicFlow.block_note(false, "Kite"), false)
	await _settle()
	_check(not _labels_have(stranger_pop, "is your partner") and not _labels_have(stranger_pop, "bonus") and stranger_pop.find_child("BlockPopupCard", true, false) != null, "%s: a stranger's block has no duel line" % name)
	_check(_labels_have(stranger_pop, "put together again") and not _labels_have(stranger_pop, "friends list"), "%s: a stranger's block does not say they come off a friends list" % name)
	stranger_pop.queue_free()
	var friend_pop := BlockPopup.open(duel.root, "Kite", func() -> void: pass)
	await _settle()
	_check(_labels_have(friend_pop, "friends list"), "%s: a friend's block still says they come off the friends list" % name)
	friend_pop.queue_free()
	await _settle()
	var first := Sheets.first_time(duel.root, func() -> void: pass)
	await _settle()
	_check(_inside(first.find_child("PublicTurnOn", true, false), safe), "%s: the first-time card has Turn on" % name)
	_check((first.find_child("PublicTurnOn", true, false) as Button).text == PlayerCopy.PUBLIC_TURN_ON, "%s: with the switch turned off it says Turn on" % name)
	first.close()
	var rules_first := Sheets.first_time(duel.root, func() -> void: pass, PlayerCopy.PUBLIC_FIRST_CONTINUE)
	await _settle()
	_check((rules_first.find_child("PublicTurnOn", true, false) as Button).text == PlayerCopy.PUBLIC_FIRST_CONTINUE, "%s: with the switch on by default it says Continue, the rules next" % name)
	rules_first.close()
	duel.close()
	await _settle()
	var teammate := DuelPage.new()
	teammate.me = ME
	teammate.name_of = name_of
	teammate.view = DuelsClient.valid_view(_held_view())
	lobby.open_overlay(teammate)
	await _settle()
	_check(teammate.root.find_child("DuelPlay", true, false) == null, "%s: seat 1 before their teammate's room has no Play button" % name)
	teammate.close()
	await _settle()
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

## Whether any button under `node` wears the danger (coral) style.
static func _red(node: Node) -> bool:
	return node.find_children("*", "Button", true, false).any(func(button: Button) -> bool:
		var style := button.get_theme_stylebox("normal") as StyleBoxFlat
		return style != null and style.bg_color == Color("e9b3aa"))

static func _inside(control: Control, safe: Rect2) -> bool:
	return control != null and safe.grow(0.5).encloses(control.get_global_rect())

static func _texts(node: Node) -> Array:
	return node.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)

static func _labels_have(node: Node, part: String) -> bool:
	return _texts(node).any(func(text: String) -> bool: return text.contains(part))
