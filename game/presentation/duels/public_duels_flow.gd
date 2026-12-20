extends RefCounted
const Typed = preload("res://services/typed_values.gd")
## Public duels' glue, owned by the duels flow (presentation/duels/duels_flow.gd), which hosts the lobby
## and the pages over it. Strangers meet only through the match queue; this is what its duels need. Every
## request goes through services/public_duels_client.gd:
## - ask_rules(): the community rules card, with Continue, before anything public happens: the first
##   lobby read after Duels opens (once a launch) and a party invite just accepted, while the lobby says
##   this player has not accepted the rules in force and their switch is on. The server's safety answer
##   has the last word: when it says they are, that same acceptance is sent again.
## - turn_on() / choose(): Settings' Public duels switch (on unless turned off, backend
##   leaderboards/member.ts publicDuelsChosen); on goes through the rules first.
## - stranger(): a stranger's card from the duel page: faces, Report, Block (leaving when it's your
##   partner) and Add friend once the duel is over.
## Each request is refused at once while the phone is offline (offline_hold.gd), and every key is kept
## until the server answers it, so a retry after a lost answer is the same report, never a second one.
const PublicClient = preload("res://services/public_duels_client.gd")
const DuelModel = preload("res://services/duel_model.gd")
const Sheets = preload("res://presentation/duels/public_sheets.gd")
const BlockPopup = preload("res://presentation/block_popup.gd")
const ReportPopup = preload("res://presentation/report_popup.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const ServerSwitches = preload("res://services/server_switches.gd")
const LeaderboardClient = preload("res://services/leaderboard_client.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const RoomsApi = preload("res://services/rooms_api.gd")

## The duels flow this belongs to; Main through its host.
var flow: Node
## Whether the lobby's rules card showed this launch (ask_rules), so opening Duels again asks no more.
static var _rules_asked := false
## Each attempt's idempotency key, by what it asked, until the server answers it.
var _keys: Dictionary = {}
## Friend requests sent this launch, by duel and seat, so the card offers each once.
var _befriended: Dictionary = {}
## True while Turn on runs (the rules, then the switch), so a second tap waits for it.
var _turning_on := false
## What Settings' switch shows while its request is out (true or false), or null when none is.
var _switch_asked: Variant = null
## True while ask_rules checks the safety client, so a second ask waits for it.
var _asking_rules := false

func _init(duels_flow: Node) -> void:
	flow = duels_flow

func host() -> Node:
	return flow.host

func client() -> RefCounted:
	return PublicClient.new(host().api, flow.client())

## Whether the server has public duels open: this session's capabilities, else the switch last heard.
func offered() -> bool:
	return supported() or ServerSwitches.shared().on_for(host().api, "public_duels")

func supported() -> bool:
	return host().relay_session != null and host().relay_session.public_duels_supported()

## The player's own switch, as the server last said.
func switched_on() -> bool:
	return flow.client().public_on()

func _partner() -> Dictionary:
	var party: Dictionary = flow.client().last_lobby().get("party", {})
	if not party.get("intact", false) or party.get("partner") == null: return {}
	return {"id": party.partner, "name": flow._name_of(party.partner), "look": party.get("partner_look", {})}

func _safety() -> RefCounted:
	return host().relay_session.safety_client() if host().relay_session != null and host().relay_session.has_method("safety_client") else null

## The rules card before anything public (the first lobby read after Duels opens, once a launch,
## and with `again` a party invite just accepted): only while public duels are open, the
## player's switch is on (a phone switched off, say a child's, is never asked) and `lobby` says
## the rules in force are not accepted. The server's safety answer has the last word: when it
## says they are, that same acceptance is sent again, which writes the lobby's copy that went
## missing. Not now leaves everything as it was; Continue reads the lobby again, so the
## partner's greying clears.
func ask_rules(lobby: Dictionary, again := false) -> void:
	if _asking_rules or (_rules_asked and not again) or not supported() or not switched_on() or not flow.is_open(): return
	var rules: Variant = lobby.get("public", {}).get("rules")
	if not rules is bool or rules: return
	var safety := _safety()
	if safety == null: return
	# Asked afresh: a kept answer may be for the rules before public duels were on.
	_asking_rules = true
	var checked: bool = await safety.check_terms()
	_asking_rules = false
	if not checked or not flow.is_open() or not switched_on(): return
	if safety.terms_accepted:
		safety.accept_rules()
		return
	# A page opened over the lobby meanwhile (a duel, a result): its next read asks instead.
	if not again and flow._under_page():
		flow._rules_due = true
		return
	_first_time(func() -> void: flow._refresh())

## The first-time card over whatever page is in front; `then` runs once the rules are accepted and the switch is on.
## With the switch on (the default) its Continue only asks for the rules and the name choice: it never sends the
## switch, so a phone that has not heard the server's word yet can't turn a parent's off back on. Any card shown
## counts as the launch's ask, so opening Duels after it asks no more (ask_rules).
func _first_time(then: Callable) -> void:
	_rules_asked = true
	var page: CanvasLayer = flow.screen.overlay() if flow.screen.overlay() != null else flow.screen
	var name_on: bool = LeaderboardClient.shared(host().api, str(host().api.player_id)).show_name()
	var continuing := switched_on()
	page.hold_modal(Sheets.first_time(page.root, name_on, func(show_name: bool) -> void:
		if await turn_on(show_name, not continuing) and flow.is_open(): then.call(), PlayerCopy.PUBLIC_FIRST_CONTINUE if continuing else PlayerCopy.PUBLIC_TURN_ON))

## The safety answers that stop a turn-on until the rules are read again: the rules refused, or a safety
## reply this phone could not read (safety_client.gd). Each gets the rules card rather than only a toast.
## The block pop-up's extra line: only a partner's block leaves your duel; a stranger's needs none.
static func block_note(partner: bool, name: String) -> String:
	if not partner: return ""
	return (PlayerCopy.PUBLIC_BLOCK_PARTNER % name) + " " + PlayerCopy.PUBLIC_BLOCK_PAID

static func rules_stop(code: String) -> bool:
	return code in ["terms_acceptance_required", "unsupported_safety_response"]

## A queue join the server refused for the rules: the rules card, then `again` once accepted. False for any other answer.
func rules_stopped(answer: Dictionary, again: Callable) -> bool:
	if answer.get("ok", false) or not rules_stop(str(answer.get("code", ""))): return false
	_rules_retry(again)
	return true

## The rules card again for a second refusal, then `again` once accepted. Each try takes a tap, so it never loops.
func _rules_retry(again: Callable) -> void:
	var safety := _safety()
	if safety == null or _turning_on: return
	_turning_on = true
	var accepted := await _rules_entry(safety)
	_turning_on = false
	if accepted and flow.is_open(): again.call()

## The community rules card (rules page board A) over the page in front, or over Settings: Read the rules opens
## the full rules; Accept and join asks for them afresh and accepts in one tap. True once accepted, false when
## the card closed without (Not now, or the page under it went).
func _rules_entry(safety: RefCounted) -> bool:
	var layer: CanvasLayer = null
	var page: CanvasLayer = null
	var parent: Control
	if flow.is_open():
		page = flow.screen.overlay() if flow.screen.overlay() != null else flow.screen
		parent = page.root
	else:
		# Settings' switch: its own layer over Settings, gone with the card.
		layer = CanvasLayer.new()
		layer.layer = 90
		host().add_child(layer)
		parent = Control.new()
		parent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.add_child(parent)
	var accepted := [false]
	var held: Array = []
	var card := Sheets.rules_entry(parent, _partner().get("look", {}) if page != null else {}, func() -> void: _read_rules(safety),
		func() -> void: await _accept_rules(held, safety, accepted))
	held.append(card)
	if page != null: page.hold_modal(card)
	await card.tree_exited
	if layer != null: layer.queue_free()
	return accepted[0]

func _read_rules(safety: RefCounted) -> void:
	if not safety.open_public("/community-rules"): _say(PlayerCopy.SAFETY_SCREEN_99C248C9E5D3)

## Accept and join: the config and the rules asked afresh, then the acceptance (sent again when the server already
## holds it, which writes the lobby's copy), with the card held (Checking…) meanwhile. A refusal is a toast, and
## the card stays for another try.
func _accept_rules(held: Array, safety: RefCounted, accepted: Array) -> void:
	var card: Control = held[0]
	if OfflineHold.refuse(host()._toast): return
	Sheets.rules_entry_hold(card, true)
	var ok: bool = await safety.check_terms()
	if ok: ok = await safety.accept_rules()
	if not is_instance_valid(card): return
	if not ok:
		Sheets.rules_entry_hold(card, false)
		_say(safety.last_error if not str(safety.last_error).is_empty() else PlayerCopy.DUELS_ACTION_FAILED)
		return
	accepted[0] = true
	card.close()

## Turns the switch on: the community rules first when not accepted (the rules card), then the name choice and
## the switch (`set_switch` false: the rules and the name only). False when it did not go through (said in a toast).
func turn_on(show_name: Variant = null, set_switch := true) -> bool:
	if _turning_on or OfflineHold.refuse(host()._toast): return false
	_turning_on = true
	var done := await _turn_on(show_name, set_switch)
	_turning_on = false
	return done

func _turn_on(show_name: Variant, set_switch: bool) -> bool:
	var safety := _safety()
	if safety == null: return _say(PlayerCopy.DUELS_ACTION_FAILED)
	var checked: bool = await safety.check_terms()
	if not checked and not rules_stop(str(safety.last_code)): return _say(safety.last_error if not str(safety.last_error).is_empty() else PlayerCopy.DUELS_ACTION_FAILED)
	# Not accepted, or a safety reply this phone could not read: the rules card, whose Accept and join asks afresh.
	if not checked or not safety.terms_accepted:
		if not await _rules_entry(safety): return false
	if show_name is bool:
		var names: RefCounted = LeaderboardClient.shared(host().api, str(host().api.player_id))
		if names.show_name() != show_name or not names.choice_known(): names.set_show_name(show_name)
	if not set_switch: return true
	var answer: Dictionary = await client().set_on(true)
	if not answer.get("ok", false): return _say(_failure_text(answer))
	if flow.is_open(): flow._refresh()
	return true

## Settings' Public duels switch as it shows: what a request still out asked for, else the server's last word.
func switch_shown() -> bool:
	return bool(_switch_asked) if _switch_asked != null else switched_on()

## Settings' Public duels switch: on goes through turn_on (the rules first), off at once. The
## switch shows the ask until the server answers, then Settings reads it again; a refusal is a toast.
## Off while Turn on is still out waits for it.
func choose(on: bool) -> bool:
	if _switch_asked != null or _turning_on: return true
	if OfflineHold.refuse(host()._toast): return false
	_settle_switch(on)
	return true

func _settle_switch(on: bool) -> void:
	_switch_asked = on
	if on: await turn_on()
	else:
		var answer: Dictionary = await client().set_on(false)
		if not answer.get("ok", false): _say(_failure_text(answer))
	_switch_asked = null
	var settings: Variant = host().get("settings_flow")
	if settings != null and is_instance_valid(settings): settings.refresh()

## A stranger's card from the duel page: the player in seat `slot` of side `index`.
func stranger(page: CanvasLayer, view: Dictionary, index: int, slot: int) -> void:
	if not DuelModel.seat_stranger(view, index, slot): return
	var seat := index * 2 + slot
	var name := DuelModel.seat_name(view, index, slot, flow._name_of)
	var partner: bool = index == view.mine
	var over: bool = view.status != "running"
	var actions := {
		"report": func() -> void: page.hold_modal(ReportPopup.open(page, {"name": name, "send": func(reason: String) -> bool: return await _report(view, seat, reason)}, host()._toast).modal),
		"block": func() -> void: page.hold_modal(BlockPopup.open(page, name, func() -> void: _block(page, view, seat), Callable(), block_note(partner, name), false).modal),
	}
	if over: actions["befriend"] = func() -> void: _befriend(view, seat)
	var who := {"name": name, "partner": partner, "color": "peach" if slot == 0 else "mint", "look": DuelModel.looks(view, index)[slot], "over": over,
		"friend_sent": _befriended.has("%s|%d" % [view.duel_id, seat]), "duel_id": view.duel_id}
	var settings: Dictionary = host().settings_flow.show_settings() if "settings_flow" in host() and host().settings_flow != null else {}
	page.hold_modal(Sheets.stranger(page.root, who, settings, actions))

func _report(view: Dictionary, seat: int, reason: String) -> bool:
	if OfflineHold.refuse(host()._toast): return false
	var answer := await _keyed("report|%s|%d|%s" % [view.duel_id, seat, reason], func(key: String) -> Dictionary: return await client().report(str(view.board), str(view.duel_id), seat, reason, key))
	host()._toast(PlayerCopy.PUBLIC_REPORTED if answer.get("ok", false) else _failure_text(answer))
	return answer.get("ok", false)

func _block(page: CanvasLayer, view: Dictionary, seat: int) -> void:
	if OfflineHold.refuse(host()._toast): return
	var answer: Dictionary = await client().block(str(view.board), str(view.duel_id), seat)
	if not answer.get("ok", false):
		host()._toast(_failure_text(answer))
		return
	host()._toast(PlayerCopy.PUBLIC_BLOCKED)
	if not flow.is_open(): return
	flow._refresh()
	# Blocking your partner left the duel: the page shows it as the server has it now.
	if answer.get("left", false) and is_instance_valid(page) and page.alive():
		var fresh: Dictionary = await flow.client().duel(str(view.board), str(view.duel_id))
		if fresh.get("ok", false) and is_instance_valid(page): flow._show_duel(page, fresh.duel)

func _befriend(view: Dictionary, seat: int) -> void:
	await befriend_seat(view, seat)

## Asks the stranger in `seat` to be a friend: true once the request went (also the end strip's Add friend).
func befriend_seat(view: Dictionary, seat: int) -> bool:
	if OfflineHold.refuse(host()._toast): return false
	var answer: Dictionary = await client().befriend(str(view.board), str(view.duel_id), seat)
	if answer.get("ok", false): _befriended["%s|%d" % [view.duel_id, seat]] = true
	host()._toast(PlayerCopy.PUBLIC_FRIEND_SENT if answer.get("ok", false) else _failure_text(answer))
	return bool(answer.get("ok", false))

## The overview's Add friend for the stranger in `seat` of the duel `board`/`duel_id`: "" once the request went, else the
## words for the refusal (a toast comes from the page, not from here).
func befriend_line(board: String, duel_id: String, seat: int) -> String:
	var answer: Dictionary = await client().befriend(board, duel_id, seat)
	if not answer.get("ok", false): return _failure_text(answer)
	_befriended["%s|%d" % [duel_id, seat]] = true
	return ""

## Whether a request to the stranger in `seat` of this duel already went.
func friend_sent(view: Dictionary, seat: int) -> bool:
	return _befriended.has("%s|%d" % [view.duel_id, seat])

## Sends `request` with the key kept for `asked`, made on its first try, dropped once the server answers it.
func _keyed(asked: String, request: Callable) -> Dictionary:
	if not _keys.has(asked): _keys[asked] = RoomsApi.new_key()
	var answer: Dictionary = await request.call(_keys[asked])
	var status := int(answer.get("status", 0))
	if answer.get("ok", false) or (status >= 400 and status < 500): _keys.erase(asked)
	return answer

## The words for a refused public duel request (the switch, a report, a block, Add friend).
func _failure_text(answer: Dictionary) -> String:
	var partner := str(_partner().get("name", PlayerCopy.DUEL_PARTNER))
	match str(answer.get("code", "")):
		"public_duels_off": return PlayerCopy.PUBLIC_TURN_ON_FIRST
		"partner_public_off": return PlayerCopy.PUBLIC_PARTNER_OFF % partner
		"partner_rules_required": return PlayerCopy.PUBLIC_PARTNER_RULES % partner
		"terms_acceptance_required": return PlayerCopy.PUBLIC_RULES_FIRST
		"duel_limit_reached": return PlayerCopy.DUELS_LIMIT % flow.client().limit()
		"duel_not_found", "duel_not_running": return PlayerCopy.PUBLIC_GONE
	# Everything else says its own reason (full block list, a report limit and its wait, an outage).
	return RoomsApi.error_message(str(answer.get("code", "")), HTTPClient.METHOD_GET, "", int(answer.get("status", 0)), int(answer.get("retry_after_ms", 0)))

func _say(text: String) -> bool:
	host()._toast(text)
	return false
