extends RefCounted
## A Together room's redo request, as the room screen shows it (concept boards
## claude-20261011/redo-concepts, BOARD-1): the friend on their second turn
## asks from the turn itself (the chip beside the try count in play, and the
## turn card's row), is nudged once a turn after 8 tries or 5 minutes, and
## then sees "Asked Sam" or "Sam kept their turn" in place of the button; the
## first player sees the request lead their room page and plays their turn
## again in one tap ("Your turn again"), or keeps it.
##
## The state is the room's redo client (services/redo_client.gd), read from
## the room poll (X-AfterYou-Poll-Redo) or, once on opening a second turn,
## from GET /redo. Taps wait for any read or write still out on this screen
## (BusyTapGate) and then run, so a first tap always registers.
##
## The same rows also play a saved first turn again while the friend has not
## fetched it (replace), and ask, agree to or decline starting the room over
## from its first stage (start over); both need version 2 redo reads.
##
## A solo chapter shares Play my turn again, Keep it as it is and Start over:
## its journey plays the last saved turn again in memory until a new one is
## saved (relay_journey.gd begin_replace), and Start over asks once, then
## takes the chapter back to its first stage.
##
## Host contract (relay_preview.gd): online_session, journey, controls, mode,
## running, backgrounded, _leaving, _room_context_lost; calls _hard_on(),
## _ordinary_redo_available(), _waiting_partner_name(), _partner_id(),
## _show_ready(), _show_online_waiting(), _online_refresh(), _begin(),
## _after_visible_wait(), _drop_prefetch(), _solo_turn_changed(), ability_turn.ability_level_restarted(), ask_elder.level_restarted(), _note_refusal(),
## _leave_turn_for_redo() and offer_redo_alerts.
const ToastSpot = preload("res://presentation/toast_spot.gd")
const RedoClient = preload("res://services/redo_client.gd")
const RedoPrompts = preload("res://services/redo_prompts.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const ProfileTap = preload("res://presentation/kit/profile_tap.gd")
const FriendPip = preload("res://presentation/kit/friend_pip.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const BusyTapGate = preload("res://presentation/busy_tap_gate.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const PEOPLE := preload("res://assets/ui/whats_new/people.svg")
const CHECK := preload("res://assets/ui/check.svg")
## How long "Your turn again" stays over the turn.
const NOTE_SECONDS := 4.0

var host: Node
var _gate: BusyTapGate
## The room the first read of a second turn was made for (ensure_read).
var _read_for := ""
## A friend's request answered with Play my turn again: the turn starts as soon as the room shows it.
var _play_after_accept := false
var _nudge: Control
## The redo alerts question waits for the turn to stop playing (offer_owed_alerts).
var _alerts_owed := false
## Home's Play my turn again or Start over opened this room (accept_on_open), until this time.
var _accept_room := ""
## Which request Home's tap answers: "redo" or "start_over".
var _accept_kind := "redo"
var _accept_until := 0
## How long Home's tap waits for the room to show its request.
const ACCEPT_ON_OPEN_MS := 30000

func _init(screen: Node) -> void:
	host = screen

func client() -> RefCounted:
	return host.online_session.redo_client()

## An ordinary Together room (never a hard one) with a redo client.
func available() -> bool:
	return host._ordinary_redo_available() and not host._hard_on()

## A solo chapter whose journal plays turns again (never a hard run, a replay or a held journal).
func solo() -> bool:
	return is_instance_valid(host) and host.online_session == null and host.journey != null and host.journey.has_method("begin_replace") and not host.journey.read_only and not host._hard_on() and not host._solo_replay_only and not host._solo_replay_context_error

## A solo tap lands only on the page it was drawn on (a turn ending's card is a review).
func _solo_tap_open() -> bool:
	return solo() and host.mode in ["ready", "complete", "review", "paused"] and not host.running and not host.backgrounded and not host._leaving

## The friend's name as the room shows it ("A friend" when unknown).
func partner() -> String:
	return FriendNicknames.sentence_start(host._waiting_partner_name(host.journey.snapshot()))

## The second player may ask now: their turn, and no request yet.
func can_ask() -> bool:
	return available() and host.journey.my_turn() and host.online_session.mutations_enabled() and client().can_request()

## What became of this player's own request on this turn: "pending",
## "declined", or "" when there is none to show.
func answer() -> String:
	if not available() or not host.journey.my_turn(): return ""
	var request: Variant = client().view().get("request")
	return str(request.get("status", "")) if request is Dictionary and request.get("status") in ["pending", "declined"] else ""

## Its line: "Asked Sam" or "Sam kept their turn".
func answer_line() -> String:
	match answer():
		"pending": return PlayerCopy.REDO_ASKED % partner()
		"declined": return PlayerCopy.REDO_KEPT % partner()
	return ""

## A request or answer whose reply never came: its recovery screen offers Retry.
func unsettled() -> bool:
	return host._ordinary_redo_available() and not client().pending().is_empty()

## The first read of a second turn's redo state when nothing has read it yet
## (later polls carry it). Redraws the screen when it changes what shows.
func ensure_read() -> void:
	if not available() or not host.journey.my_turn() or not host.journey.pending().is_empty(): return
	var room: Dictionary = host.journey.snapshot()
	var key := "%s:%s:%s" % [room.get("room_id", ""), room.get("revision", ""), room.get("branch", "")]
	if key == _read_for or RedoClient.source_for("relay", room).is_empty(): return
	var redo := client()
	if redo.busy or not redo.bind_room("relay", room) or not redo.view().is_empty(): return
	_read_for = key
	var read: bool = await redo.refresh()
	if not _same_room(room): return
	note_answers()
	if not read: return
	if host.mode == "ready": host._show_ready()
	elif host.mode == "play": update_hud()

func _same_room(room: Dictionary) -> bool:
	return is_instance_valid(host) and host.is_inside_tree() and not host._leaving and not host._room_context_lost and host.online_session != null and host.journey.snapshot().get("room_id") == room.get("room_id") and host.journey.snapshot().get("revision") == room.get("revision")

# --- the turn: the chip in play ---------------------------------------------------

## The chip beside the try count: Ask while it may, then what became of it.
func update_hud() -> void:
	if not is_instance_valid(host.controls) or not host.controls.has_method("show_redo_chip"): return
	if host.mode != "play" or not available():
		host.controls.show_redo_chip("")
		return
	if can_ask():
		host.controls.show_redo_chip(PlayerCopy.REDO_ASK, PEOPLE)
		hold(host.controls.redo_chip)
		return
	host.controls.show_redo_chip(answer_line(), CHECK if answer() == "pending" else null, false)

## A live hint while the turn plays: the friend may have kept their turn. Play
## never polls, so a request still waiting is read once here.
func live_hint() -> void:
	if not host.running or not available() or client().busy: return
	var request: Variant = client().view().get("request")
	if not request is Dictionary or request.get("status") != "pending" or not host.journey.my_turn(): return
	var room: Dictionary = host.journey.snapshot()
	var read: bool = await client().refresh()
	if not _same_room(room): return
	note_answers()
	if read: update_hud()

# --- asking ----------------------------------------------------------------------

## Every redo button needs the server: greyed while offline, back on its own.
static func hold(button: BaseButton) -> void:
	if is_instance_valid(button): OfflineHold.hold_online(button)

## Ask for a redo, from the chip, the turn card or the nudge.
func ask(control: Control = null) -> void:
	await _tap(control, func() -> void:
		if not can_ask(): return
		var room: Dictionary = host.journey.snapshot()
		var asked: bool = await client().request_redo()
		if not _same_room(room): return
		if host.mode == "play": update_hud()
		elif host.mode == "ready": host._show_ready()
		if asked:
			note_answers()
			_offer_alerts()
		else: _say_refusal())
	# The tap path gives the chip its old words back when it ends: draw what is true now.
	if is_instance_valid(host) and host.mode == "play": update_hud()

## Before a try starts (`start`): the nudge, once a turn, after
## RedoPrompts.NUDGE_TRIES tries or NUDGE_SECONDS on it, while the player may
## still ask. It opens between tries, so it never takes a tap from the turn.
## True when it opened; `start` then runs when it closes.
func nudge_before(tries: int, slot: String, start: Callable) -> bool:
	if is_instance_valid(_nudge) or not can_ask(): return false
	var prompts: RefCounted = RedoPrompts.shared()
	var key := RedoPrompts.turn_key(slot)
	if not prompts.nudge_due(key, tries, int(Time.get_unix_time_from_system())): return false
	prompts.mark_nudged(key)
	var room: Dictionary = host.journey.snapshot()
	var friend_hosts: bool = room.get("player_slot") != "p0"
	_nudge = InGameModal.open(host.controls.ui, "RedoNudge", PlayerCopy.REDO_NUDGE_TITLE, PlayerCopy.REDO_NUDGE_TRIES % tries if tries > 1 else PlayerCopy.REDO_NUDGE_MINUTES)
	_nudge.widen(500.0)
	var pip: Control = FriendPip.make(host._partner_id(room), friend_hosts, 60.0)
	if host._partner_view(room).is_valid(): pip = ProfileTap.over(pip, "RedoNudgePlayer", host._partner_view(room))
	_nudge.header.add_child(pip)
	_nudge.header.move_child(pip, 0)
	_nudge.header.add_theme_constant_override("separation", 16)
	_nudge.label(PlayerCopy.REDO_NUDGE_LINE % partner())
	var asking := [false]
	var ask_button: Button = _nudge.add_actions(PlayerCopy.REDO_ASK, func() -> void:
		asking[0] = true
		if is_instance_valid(_nudge): _nudge.close(false), PlayerCopy.REDO_KEEP_TRYING)
	ask_button.icon = PEOPLE
	ask_button.add_theme_constant_override("icon_max_width", 24)
	for state: String in ["normal", "focus", "hover", "pressed", "hover_pressed"]: ask_button.add_theme_color_override("icon_%s_color" % state, ControlTheme.INK)
	ControlTheme.center_icon_label(ask_button)
	# Keep trying, Close and Back all start the try; Ask also sends the request.
	_nudge.closed.connect(func() -> void:
		_nudge = null
		if not _same_room(room): return
		start.call()
		if asking[0]: ask())
	return true

# --- the friend's answer to this player's request ---------------------------------------

## This player's own request as last seen waiting ({room_id, revision, branch}), until the friend answers.
var _asked: Dictionary = {}
## The same for this player's own request to start over, asked while the friend was playing.
var _over_asked: Dictionary = {}
var _answer_card: Control

## After every redo read of the room (relay_preview.gd _refresh_redo, live_hint, ensure_read, ask): keeps
## this player's own request while it waits, and says once how the friend answered. Kept: a pop-up (a
## toast while the turn plays, so it never takes a tap) and the turn goes on. Agreed: the room moved on
## to a new branch (or, mid-turn, the redo read says so): this turn ends at once, since the friend plays
## theirs again, and a pop-up says why. The system alert for either comes from the server (redo_accepted,
## redo_declined), for when this room is not open.
func note_answers() -> void:
	if not available(): return
	var room: Dictionary = host.journey.snapshot()
	var room_id := str(room.get("room_id", ""))
	_note_start_over(room, room_id)
	var own: Dictionary = client().own_request()
	if not own.is_empty() and str(own.source.get("room_id", "")) == room_id:
		if own.status == "pending":
			_asked = {"room_id": room_id, "revision": int(own.source.revision), "branch": int(own.source.branch)}
			return
		if own.status == "declined" and _asked.get("room_id") == room_id and int(_asked.revision) == int(own.source.revision):
			_asked = {}
			_answered(false)
		return
	if _asked.get("room_id") != room_id: return
	var branch := int(room.get("branch", -1))
	if branch > int(_asked.branch) or client().last_code == RedoClient.ROOM_MOVED:
		_asked = {}
		_answered(true)
	elif branch == int(_asked.branch) and int(room.get("revision", -1)) > int(_asked.revision):
		# This player took their turn instead: the request is over, with nothing to say.
		_asked = {}

## A turn of the friend's that lands while they are asked to start over ends the request (the server drops it with the
## room's old position), so the player hears once that the run goes on. Their own turn, an answer (its line is on the
## page) and an agreed start over (a new branch) have nothing to say here.
func _note_start_over(room: Dictionary, room_id: String) -> void:
	var revision := int(room.get("revision", -1))
	if client().start_over_role() == "asker" and int(client().start_over().source.revision) == revision:
		var waits: bool = client().can_cancel_start_over() and not host.journey.my_turn()
		_over_asked = {"room_id": room_id, "revision": revision, "branch": int(room.branch)} if waits else {}
		return
	if _over_asked.get("room_id") != room_id or revision <= int(_over_asked.revision): return
	var played: bool = int(room.get("branch", -1)) == int(_over_asked.branch)
	_over_asked = {}
	if played: host._news(PlayerCopy.START_OVER_KEPT % partner())

func _answered(accepted: bool) -> void:
	var friend := partner()
	if not accepted and host.running:
		host._news(PlayerCopy.REDO_KEPT % friend + ". " + PlayerCopy.REDO_NO_LINE)
		update_hud()
		return
	if accepted: host._leave_turn_for_redo()
	if is_instance_valid(_answer_card): _answer_card.close(false)
	var card := InGameModal.open(host.controls.ui, "RedoAnswer", PlayerCopy.REDO_YES_TITLE % friend if accepted else PlayerCopy.REDO_KEPT % friend)
	card.widen(500.0)
	card.label(PlayerCopy.REDO_YES_LINE if accepted else PlayerCopy.REDO_NO_LINE)
	card.add_actions(PlayerCopy.REDO_ANSWER_OK, func() -> void: if is_instance_valid(card): card.close(), "")
	_answer_card = card

# --- answering a friend's request ---------------------------------------------------

## Play my turn again: accept the request (a fork), read the room, then start
## the turn at once with "Your turn again".
func play_again(control: Control = null) -> void:
	await _tap(control, func() -> void:
		if not available() or not client().can_accept(): return
		var room: Dictionary = host.journey.snapshot()
		var accepted: bool = await client().accept()
		if not _same_room(room): return
		if not accepted:
			_say_refusal()
			host._show_ready()
			return
		_play_after_accept = true
		await host._online_refresh()
		start_if_accepted())

## Keep it as it is: decline; the friend sees "Sam kept their turn".
func keep(control: Control = null) -> void:
	await _tap(control, func() -> void:
		if not available() or not client().can_accept(): return
		var room: Dictionary = host.journey.snapshot()
		var declined: bool = await client().decline()
		if not _same_room(room): return
		if not declined: _say_refusal()
		host._show_ready())

## After an accepted request the room shows this player's turn again: it starts
## at once, with the note over it. Called when the room is drawn ready.
func start_if_accepted() -> void:
	if not _play_after_accept or not is_instance_valid(host) or host.mode != "ready" or not host.journey.my_turn() or host.online_session.busy(): return
	_play_after_accept = false
	host._begin()
	if host.mode == "play": _show_note()

func _show_note() -> void:
	var room: Dictionary = host.journey.snapshot()
	var panel := PanelContainer.new()
	panel.name = "RedoAgainNote"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", ControlTheme.padded(ControlTheme.rounded(Color("173f39"), 18, Color("3f6b61")), 18.0, 8.0))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	row.add_child(FriendPip.make(host._partner_id(room), room.get("player_slot") != "p0", 40.0))
	var label := Label.new()
	label.text = PlayerCopy.REDO_AGAIN_NOTE
	label.add_theme_font_size_override("font_size", 20)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	panel.visible = false
	host.controls.hud.add_child(panel)
	# It answers the tap that started the turn, so it takes the spot at once; its time counts
	# from now, shown or not, so it never comes up late in the turn.
	var time := Timer.new()
	time.one_shot = true
	time.timeout.connect(panel.queue_free)
	panel.add_child(time)
	time.start(NOTE_SECONDS)
	var shows := func() -> void: panel.visible = true
	var steps_aside := func(_urgent: bool) -> bool:
		panel.visible = false
		return true
	ToastSpot.ask({"card": panel, "rank": ToastSpot.URGENT, "fit": panel.reset_size, "show": shows, "hide": steps_aside})

## Home's Play my turn again (or Start over, `kind` "start_over") opened `room_id`: once its
## request shows, it is answered.
func accept_on_open(room_id: String, kind: String = "redo") -> void:
	_accept_room = room_id
	_accept_kind = kind
	_accept_until = Time.get_ticks_msec() + ACCEPT_ON_OPEN_MS

## The request's Play my turn again was drawn: Home's tap plays it now, or the
## player sees the request in the app (the redo alerts question, once).
func request_drawn(button: Button) -> void:
	var room_id := str(host.journey.snapshot().get("room_id", "")) if available() else ""
	if not _accept_room.is_empty() and _accept_room == room_id and Time.get_ticks_msec() < _accept_until and _accept_kind == "redo":
		_accept_room = ""
		await play_again(button)
		return
	noticed_request()

## The friend's start over request's Start over was drawn: Home's tap agrees now.
func start_over_drawn(button: Button) -> void:
	var room_id := str(host.journey.snapshot().get("room_id", "")) if available() else ""
	if not _accept_room.is_empty() and _accept_room == room_id and Time.get_ticks_msec() < _accept_until and _accept_kind == "start_over":
		_accept_room = ""
		confirm_start_over(button, true)
		return
	if can_answer_start_over(): _offer_alerts()

## Seeing a friend's request in the app for the first time asks about redo alerts once.
func noticed_request() -> void:
	if available() and client().can_accept(): _offer_alerts()

func _offer_alerts() -> void:
	# Never over a turn that is playing: it waits for the next card.
	if host.running:
		_alerts_owed = true
		return
	_alerts_owed = false
	if host.offer_redo_alerts.is_valid(): host.offer_redo_alerts.call(host.controls.ui)

## A question owed from a request sent during play, once the turn stops.
func offer_owed_alerts() -> void:
	if _alerts_owed and is_instance_valid(host) and not host.running and host.is_inside_tree(): _offer_alerts()

# --- Play my turn again, before the friend has the turn ---------------------------------

## The server says the friend's phone has not fetched this player's saved first turn
## (version 2 redo reads): it can be played again, and the new one replaces it when saved.
func can_replace() -> bool:
	if solo(): return not replacing() and not host.journey.redo_plan().is_empty()
	return available() and not host._duel_room() and host.online_session.redo_extras_supported() and host.online_session.mutations_enabled() and not replacing() and host.journey.pending().is_empty() and not host.journey.my_turn() and client().replace_open()

## This player is playing their saved turn again (relay_room_coordinator.gd begin_replace).
func replacing() -> bool:
	return is_instance_valid(host) and host.journey != null and host.journey.has_method("replacing") and host.journey.replacing()

## Play my turn again: the turn starts at once from the same start, with "Your turn again".
## Leaving it unsaved keeps the saved turn.
func replace(control: Control = null) -> void:
	if solo():
		# Solo: the page shows Your turn again with Play, as the board draws it.
		if not _solo_tap_open() or not can_replace(): return
		var journey: RefCounted = host.journey
		var plan: Dictionary = journey.redo_plan()
		host._drop_prefetch()
		# Reopening a stage can replay its kept chain: a slow one says so first, as Save turn does.
		host._after_visible_wait(func() -> void:
			if host.journey != journey: return
			if journey.begin_replace(plan): host._solo_turn_changed()
			var reason: String = journey.last_error
			host._show_ready()
			if not journey.replacing(): host._note_refusal(reason))
		return
	await _tap(control, func() -> void:
		if not can_replace() or not host.journey.begin_replace(): return
		_play_after_accept = true
		host._show_ready())

## Keep it as it is: back to the saved turn and the waiting page.
func keep_saved(control: Control = null) -> void:
	if solo():
		if not replacing() or host.running or host.backgrounded or host._leaving: return
		host.journey.end_replace()
		host._solo_turn_changed()
		host._show_ready()
		return
	await _tap(control, func() -> void:
		if not replacing(): return
		host.journey.end_replace()
		host._show_ready())

# --- start over ---------------------------------------------------------------------

## Every Start over tap asks first: the room goes back to the first stage for both and the run
## is removed. One card at a time (a second tap while it shows does nothing); Cancel sends nothing.
var _over_card: Control
func confirm_start_over(control: Control, agree: bool) -> void:
	if is_instance_valid(_over_card) or not (can_answer_start_over() if agree else can_ask_start_over()): return
	if solo() and not _solo_tap_open(): return
	var card := InGameModal.open(host.controls.ui, "StartOverConfirm", PlayerCopy.START_OVER_CONFIRM_TITLE, "", control)
	_over_card = card
	card.widen(500.0)
	card.label(PlayerCopy.SOLO_START_OVER_BODY if solo() else PlayerCopy.START_OVER_CONFIRM_BODY)
	var journey: RefCounted = host.journey
	var from_mode: String = host.mode
	card.add_actions(PlayerCopy.START_OVER_CONFIRM, func() -> void:
		if _over_card != card or not is_instance_valid(card): return
		_over_card = null
		card.close(false)
		if solo(): _start_over_solo(journey, from_mode)
		elif agree: await agree_start_over(control)
		else: await ask_start_over(control), PlayerCopy.START_OVER_CANCEL, true)
	card.closed.connect(func() -> void: if _over_card == card: _over_card = null)

## Solo Start over, confirmed: the chapter goes back to its first stage, the
## attempt kept in Replays (relay_journey.gd fork_from_stage). A page that moved
## on since the card opened is left as it is.
func _start_over_solo(journey: RefCounted, from_mode: String) -> void:
	if host.journey != journey or host.mode != from_mode or not _solo_tap_open() or not can_ask_start_over(): return
	host._drop_prefetch()
	var done: bool = journey.fork_from_stage(0)
	var reason: String = journey.last_error
	if done:
		host._solo_turn_changed()
		host.ability_turn.ability_level_restarted()
		host.ask_elder.level_restarted()
	host._show_ready()
	if not done: host._note_refusal(reason)

## Either player may ask to take the room back to its first stage, once per room position.
## Solo, any saved progress can start over.
func can_ask_start_over() -> bool:
	if solo(): return not replacing() and host.journey.can_restart()
	return available() and not host._duel_room() and host.online_session.redo_extras_supported() and host.online_session.mutations_enabled() and not replacing() and host.journey.pending().is_empty() and client().can_ask_start_over()

## Which turn the friend asks for: "Your first turn" when it is the stage's first, else "" (it is this player's latest,
## and every turn before it stays).
func asked_turn_line() -> String:
	var open: Variant = host.journey.snapshot().get("open_turns")
	return PlayerCopy.REDO_FIRST_TURN if not open is Dictionary or int(open.get("turn", 0)) == 2 else ""

## The friend asked this player to start over.
func can_answer_start_over() -> bool:
	return available() and not host._duel_room() and host.online_session.redo_extras_supported() and not replacing() and host.journey.pending().is_empty() and client().can_answer_start_over()

## What became of this player's own request: "Asked Sam" or "Sam wants to keep playing".
func start_over_line() -> String:
	if not available() or replacing() or client().start_over_role() != "asker": return ""
	match str(client().start_over().get("status", "")):
		"pending": return PlayerCopy.REDO_ASKED % partner()
		"declined": return PlayerCopy.START_OVER_KEPT % partner()
	return ""

func ask_start_over(control: Control = null) -> void:
	await _tap(control, func() -> void:
		if not can_ask_start_over(): return
		var room: Dictionary = host.journey.snapshot()
		var asked: bool = await client().request_start_over()
		if not _same_room(room): return
		_redraw()
		if asked:
			note_answers()
			_offer_alerts()
		else: _say_refusal())

## Start over: the friend's agreement is the fork back to the first stage; the room is read again.
func agree_start_over(control: Control = null) -> void:
	await _tap(control, func() -> void:
		if not can_answer_start_over(): return
		var room: Dictionary = host.journey.snapshot()
		var agreed: bool = await client().accept_start_over()
		# The room read that follows names the new run: its old copies go (redo_client.gd take_run_reset).
		if not _same_room(room): return
		if agreed: await host._online_refresh()
		else:
			_say_refusal()
			_redraw())

## Keep playing: decline; the friend sees "Sam wants to keep playing".
func keep_playing(control: Control = null) -> void:
	await _tap(control, func() -> void:
		if not can_answer_start_over(): return
		var room: Dictionary = host.journey.snapshot()
		var declined: bool = await client().decline_start_over()
		if not _same_room(room): return
		if not declined: _say_refusal()
		_redraw())

## A refused tap always says why (the one shared toast), never a silent tap.
func _say_refusal() -> void:
	if not client().last_error.is_empty(): OfflineHold.say_reason(client().last_error)

func _redraw() -> void:
	if host.mode == "ready": host._show_ready()
	elif host.mode == "online_waiting": host._show_online_waiting()

## One tap path for every redo button: it waits for a read or write still out
## (the room poll, an earlier redo tap), then runs on the same room.
func _tap(control: Control, run: Callable) -> void:
	if _gate == null: _gate = BusyTapGate.new(host.controls)
	var room_id := str(host.journey.snapshot().get("room_id", ""))
	await _gate.tap(control, PlayerCopy.ROOM_CHECKING,
		func() -> bool: return host.online_session == null or (not host.online_session.busy() and not client().busy),
		run,
		func() -> bool: return is_instance_valid(host) and not host._leaving and not host.backgrounded and host.online_session != null and str(host.journey.snapshot().get("room_id", "")) == room_id)
