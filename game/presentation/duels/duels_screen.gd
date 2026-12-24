extends "res://presentation/duels/duel_page_base.gd"
## The Duels lobby, your pair's duel home (duels-concepts OWNER-CHOSEN-lobby):
## - Your party: both pips, the room boost line while it applies, and Party;
## - Open duels: challenges to your pair with Accept and Not now, and the ones
##   you sent, waiting; then Race a recorded run;
## - Your duels, in two tabs (board forfeit-finished A1, A2), each counting its tiles:
##   Going, running duels and ghost races as tiles with both pairs' dots and
##   times; Finished, result tiles for the week they show, then Not played, the
##   challenges that never started, faded. The lobby opens on Going.
## Every challenge and running tile wears its time left tag on its picture
## (Kit.time_tag), coral under a day.
## Start a duel sits in the header. While the server charges duel energy
## (board-10-energy-lobby), the energy meter (energy_meter.gd pill, made by the
## flow) stands beside the title in place of the quiet line, and Start a duel,
## Accept and Race a recorded run wear the cost chip (kit/energy_chip.gd).
## Every request goes through the flow
## (presentation/duels/duels_flow.gd), which owns the client; this page only
## draws the lobby it is given and says what was tapped. Taps wait through a
## BusyTapGate, so a first tap always registers and a second one waits.
## The flow reads the lobby again on open, when a page over it closes, and
## once a minute while it is in front and wants_refresh() says something can
## change without this player (services/refresh_schedule.gd); never per frame.
const DuelModel = preload("res://services/duel_model.gd")
const BusyTapGate = preload("res://presentation/busy_tap_gate.gd")
const Registry = preload("res://services/chapter_registry.gd")
const RoomChapterTitle = preload("res://services/room_chapter_title.gd")
## The leaderboard icon every screen shares (presentation/kit/icons.gd): Race a recorded run picks from the board.
const Icons = preload("res://presentation/kit/icons.gd")
const PollenMark = preload("res://presentation/kit/pollen_mark.gd")
## The party boost line's font size; its Pollen mark is sized from it.
const BOOST_FONT := 26
const TILE_WIDTH := 268.0
## A tile's picture height, wide and compact.
const TILE_PICTURE := 132.0
const TILE_PICTURE_COMPACT := 106.0
## The empty lobby's art (presentation/empty_state.gd SPOTS), the owner's pick.
## The empty Open duels column's art (presentation/empty_state.gd SPOTS), the owner's pick.
const OPEN_EMPTY_ART := "open_a"
## The empty Going and Finished tabs, each its own art in the first ghost tile (empty_state.gd SPOTS).
const GOING_EMPTY_ART := "duel_going"
const FINISHED_EMPTY_ART := "duel_finished"
## What every tab's body keeps under the tile picture, whichever tab shows: the tallest tile (278), a scroll bar under a long row
## (8) and an empty tab's art with its title and line (276). The body's height is this plus the picture's, so the panel, and the
## left column beside it, never change height when the tab does (test_duels_tab_steady.gd).
const TILE_BELOW := 288.0
## Gap between tiles; an empty tab's ghost tiles use it too.
const TILE_GAP := 12
const Seats = preload("res://presentation/duels/public_seats.gd")
const UnreadDot = preload("res://presentation/kit/unread_dot.gd")
const UnreadMarks = preload("res://services/unread_marks.gd")
const UnreadSources = preload("res://services/unread_sources.gd")
const ProfileTap = preload("res://presentation/kit/profile_tap.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const EnergyChip = preload("res://presentation/kit/energy_chip.gd")
const QueueKit = preload("res://presentation/queue_kit.gd")

signal start_requested
## Challenge a friend, kept beside Party while Start a duel opens the queue's level pick.
signal challenge_requested
signal party_requested
signal ghosts_requested
## A tile's or challenge's button: "accept", "decline", "play", "open" or "result".
signal duel_action(view: Dictionary, action: String, control: Control)
signal refresh_requested
## A queue card's Leave (services/queue_client.gd entry).
signal queue_leave_requested(entry: Dictionary, control: Control)

## This player's id, and func(id) -> String naming a player ("You", a friend's name or "").
var me := ""
var name_of: Callable
## (view, side, slot): opens that player's overview; (id): a friend's. Set by the flow (duels_flow.gd), which owns the one path.
var view_player: Callable
var view_friend: Callable
## The party's room boost percent this phone knows of (this player's own Full Journey).
var boost_percent := 0
## The energy meter's pill beside the title (presentation/duels/energy_meter.gd); set by the flow before
## the lobby opens. It hides itself while the server charges no energy or no meter is kept yet.
var energy_meter: Control = null
## Whether starting and joining cost energy: the cost chips show only then.
var energy_cost := false
## A line under a challenge's buttons, by duel id, kept across redraws (the partner waiting for energy).
var _notes: Dictionary = {}
var _lobby: Dictionary = {}
var _state := "loading"
var _party_box: Control
var _open_list: VBoxContainer
var _tiles: HBoxContainer
var _tile_scroll: ScrollContainer
## Holds an empty tab's ghost tiles, art, title and line in place of the tiles.
var _empty: VBoxContainer
var _overlay: CanvasLayer
var _gate: BusyTapGate
## The Your duels tab shown: "going" or "finished". A new lobby page opens on Going.
var _tab := "going"
## The finished duels the Finished tab shows now: their results are seen once it is left.
var _results_shown: Array = []
## The match queue (queue_duels): the card in Your duels, the count chip and the pair line show only while
## the server has it (the flow sets this). Without it the lobby is exactly as it was.
var queue_on := false
## This player's queues as the queue client last read them (waiting and paused), the most allowed, and whether a read answered.
var queue_entries: Array = []
var queue_limit := 5
var queue_known := false
var _tab_row: HBoxContainer

func page_name() -> String: return "DuelsScreen"
func title_text() -> String: return PlayerCopy.DUELS_TITLE

func header_action() -> Control:
	var start := Kit.button(PlayerCopy.DUELS_START, func(): start_requested.emit())
	start.name = "DuelsStart"
	Kit.icon_on(start, ARROW_ICON)
	start.custom_minimum_size = Vector2(260, 56)
	# The chip in the arrow's place, as the board draws it.
	if energy_cost: EnergyChip.on_button(start, 22)
	# Starting needs the server: greyed while the phone is offline.
	OfflineHold.hold_online(start)
	return start

func header_beside() -> Control:
	return energy_meter

func opened() -> void:
	_gate = BusyTapGate.new(root)
	tree_exiting.connect(_commit_results)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST: go_back()

func go_back() -> void:
	# A screen over Duels that takes Back itself (the community rules) closes alone.
	if back_held(): return
	if Kit.showing(_overlay): _overlay.go_back()
	else: super()

## Opens a page over the lobby; it closes with the lobby, and Back reaches it first.
func open_overlay(page: CanvasLayer) -> void:
	if Kit.showing(_overlay): _overlay.close()
	_overlay = page
	page.set("stack_layer", layer + 1)
	page.closed.connect(func() -> void: if alive(): refresh_requested.emit())
	add_child(page)

func overlay() -> CanvasLayer:
	return _overlay if Kit.showing(_overlay) else null

## Whether anything on the lobby can change without this player: a running duel or a challenge. Only then does the lobby read again on its own.
func wants_refresh() -> bool:
	if _lobby.is_empty() or (queue_on and not queue_entries.is_empty()): return true
	if not _lobby.party.invites_in.is_empty() or _lobby.party.invite_out != null: return true
	return _lobby.duels.any(func(view: Dictionary) -> bool: return view.status in ["running", "challenged"])

## The flow's answer: a lobby (services/duels_client.gd valid_lobby), or {} with `failed`.
func show_lobby(lobby: Dictionary, failed: bool = false) -> void:
	if not lobby.is_empty():
		_lobby = lobby
		_state = "ready"
		# What this read found new (a challenge, your move, a result) is kept for Home's Duels row too.
		if not failed: UnreadSources.sync_duels(UnreadMarks.shared(), lobby, me)
	elif _lobby.is_empty():
		_state = "failed" if failed else "loading"
	if is_instance_valid(_tiles): _render()

## The queue client's entries (waiting and paused ones, `limit` allowed); the cards and the count redraw.
func show_queue(entries: Array, limit: int, known: bool = true) -> void:
	queue_entries = entries
	queue_limit = limit
	queue_known = known
	if is_instance_valid(_tiles): _render()

## Says `words` under the buttons of the challenge `duel_id` ("Maya is waiting for energy"), kept
## across the lobby's redraws until the next tap on it.
func note(duel_id: String, words: String) -> void:
	_notes[duel_id] = words
	if is_instance_valid(_tiles): _render()

## A tap that waits for its work: `run` is awaited with the control holding a short label.
func tap(control: Control, run: Callable) -> void:
	await _gate.tap(control, "...", Callable(), run, alive)

func _build() -> void:
	_party_box = Kit.panel("DuelsParty", Kit.PANEL_FILL, Kit.PANEL_EDGE, 18, 16.0)
	body.add_child(_party_box)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 18)
	body.add_child(columns)
	var left := Kit.panel("DuelsOpen")
	left.custom_minimum_size.x = 330.0 if compact else 380.0
	columns.add_child(left)
	var left_column := VBoxContainer.new()
	left_column.add_theme_constant_override("separation", 10)
	left.add_child(left_column)
	left_column.add_child(Kit.text(PlayerCopy.DUELS_OPEN, 28 if compact else 32, UiTokens.CREAM, true))
	_open_list = Kit.scrolling_list(left_column, 10)
	_open_list.name = "DuelsOpenList"
	left_column.add_child(_ghost_row())
	var right := Kit.panel("DuelsYours")
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	var right_column := VBoxContainer.new()
	right_column.add_theme_constant_override("separation", 10)
	right.add_child(right_column)
	_tab_row = HBoxContainer.new()
	_tab_row.name = "DuelsTabs"
	_tab_row.add_theme_constant_override("separation", 10)
	right_column.add_child(_tab_row)
	var tile_scroll := ScrollContainer.new()
	tile_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tile_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ThemeRules.touch_scroll(tile_scroll)
	right_column.add_child(tile_scroll)
	_tile_scroll = tile_scroll
	var body_height := (TILE_PICTURE_COMPACT if compact else TILE_PICTURE) + TILE_BELOW
	tile_scroll.custom_minimum_size.y = body_height
	_empty = VBoxContainer.new()
	_empty.name = "DuelsEmpty"
	_empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_empty.visible = false
	_empty.custom_minimum_size.y = body_height
	right_column.add_child(_empty)
	_tiles = HBoxContainer.new()
	_tiles.name = "DuelsTiles"
	_tiles.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tiles.add_theme_constant_override("separation", TILE_GAP)
	tile_scroll.add_child(_tiles)
	_render()

func _render() -> void:
	_render_party()
	Kit.clear(_open_list)
	Kit.clear(_tiles)
	Kit.clear(_empty)
	_empty.visible = false
	_tile_scroll.visible = true
	var sections := {"challenge": [], "going": [], "finished": [], "not_played": []}
	if _state == "ready":
		for view: Dictionary in _lobby.duels: sections[DuelModel.section(view)].append(view)
	var marks := UnreadMarks.shared()
	var news_results := UnreadSources.duel_news(marks, "result")
	_results_shown = sections.finished.map(func(view: Dictionary) -> String: return str(view.duel_id)) if _tab == "finished" else []
	var waiting_turn: bool = sections.going.any(func(view: Dictionary) -> bool: return DuelModel.action(view, me) == "play")
	_render_tabs(sections.going.size() + _queue_cards(), sections.finished.size() + sections.not_played.size(), {"going": waiting_turn and _tab != "going", "finished": _tab != "finished" and sections.finished.any(func(view: Dictionary) -> bool: return str(view.duel_id) in news_results)})
	if _state != "ready":
		_open_list.add_child(Kit.wrapped(PlayerCopy.DUELS_LOADING if _state == "loading" else PlayerCopy.DUELS_FAILED, 18))
		return
	var open: Array = sections.challenge
	# Challenges to you first, then the ones you sent.
	open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.mine > b.mine)
	for view: Dictionary in open: _open_list.add_child(_challenge_card(view))
	# No challenge: the column's own small empty art, above the Race a recorded run card and never over it.
	if open.is_empty(): ThemeRules.empty_state(_open_list, OPEN_EMPTY_ART, "", PlayerCopy.DUELS_NO_OPEN)
	var tiles: Array = sections.going if _tab == "going" else sections.finished
	# A queue waits at the front of Going, before the duels it may turn into.
	if _tab == "going" and queue_on:
		for entry: Dictionary in queue_entries: _tiles.add_child(_queue_card(entry))
	# Going: your move first, then the newest. Finished: the newest first.
	var order := func(view: Dictionary) -> int: return 0 if DuelModel.action(view, me) == "play" else 1
	tiles.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return order.call(a) < order.call(b) or (order.call(a) == order.call(b) and a.updated_ms > b.updated_ms))
	for view: Dictionary in tiles: _tiles.add_child(_tile(view))
	if _tab == "finished" and not sections.not_played.is_empty(): _tiles.add_child(_not_played(sections.not_played))
	elif tiles.is_empty() and not (_tab == "going" and _queue_cards() > 0):
		# An empty tab, with duels or none at all: ghost tiles the real tiles' size, its own art, title and line.
		var going := _tab == "going"
		_tile_scroll.visible = false
		_empty.visible = true
		var tab_empty := ThemeRules.empty_state(_empty, GOING_EMPTY_ART if going else FINISHED_EMPTY_ART, PlayerCopy.DUELS_NO_GOING_TITLE if going else PlayerCopy.DUELS_NO_FINISHED_TITLE, PlayerCopy.DUELS_NO_DUELS if going else PlayerCopy.DUELS_NO_FINISHED, null, false, Vector3(TILE_WIDTH, TILE_PICTURE_COMPACT if compact else TILE_PICTURE, TILE_GAP))
		tab_empty.name = "DuelsTabEmpty"

## The Going and Finished tabs, the game's own (ThemeRules selected_tab, outlined_tab), each with its count.
func _render_tabs(going: int, finished: int, news: Dictionary = {}) -> void:
	Kit.clear(_tab_row)
	for tab: String in ["going", "finished"]:
		var button := Button.new()
		button.name = "DuelsTab_" + tab
		button.text = (PlayerCopy.DUELS_GOING if tab == "going" else PlayerCopy.DUELS_FINISHED) % (going if tab == "going" else finished)
		button.custom_minimum_size = Vector2(140, 42 if compact else 48)
		button.add_theme_font_size_override("font_size", 20 if compact else 22)
		if tab == _tab: ThemeRules.selected_tab(button)
		else: ThemeRules.outlined_tab(button)
		button.pressed.connect(func() -> void: show_tab(tab))
		_tab_row.add_child(button)
		UnreadDot.show_on(button, bool(news.get(tab, false)))
	if queue_on:
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tab_row.add_child(spacer)
		_tab_row.add_child(QueueKit.count_chip(queue_entries.size(), queue_limit, queue_known))

## Shows the Going or Finished tab, from its start.
func show_tab(tab: String) -> void:
	if tab == _tab or not tab in ["going", "finished"]: return
	_commit_results()
	_tab = tab
	if is_instance_valid(_tiles):
		_render()
		_tile_scroll.scroll_horizontal = 0

## The results the Finished tab showed are seen (and no longer news on Home).
func _commit_results() -> void:
	if _results_shown.is_empty(): return
	var shown := _results_shown
	_results_shown = []
	UnreadSources.results_seen(UnreadMarks.shared(), shown)

## The Finished tab's challenges that never started, faded, after the result tiles: a list that scrolls on its own.
func _not_played(views: Array) -> Control:
	var stack := VBoxContainer.new()
	stack.name = "DuelsNotPlayed"
	stack.custom_minimum_size.x = 280
	stack.add_theme_constant_override("separation", 10)
	stack.add_child(Kit.text(PlayerCopy.DUELS_NOT_PLAYED, 20, UiTokens.SOFT, true))
	var list := Kit.scrolling_list(stack, 10)
	views.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.updated_ms > b.updated_ms)
	for view: Dictionary in views: list.add_child(_challenge_card(view))
	return stack

func _render_party() -> void:
	Kit.clear(_party_box)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 22)
	_party_box.add_child(line)
	line.add_child(Kit.text(PlayerCopy.DUELS_YOUR_PARTY, 30 if compact else 36, UiTokens.CREAM, true))
	var party: Dictionary = _lobby.get("party", {})
	var partner: Variant = party.get("partner") if party.get("intact", false) else null
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 18)
	# Full Journey shows under your own pip while it counts here (boost_percent: never on iPhone).
	pips.add_child(_named_pip(PlayerCopy.DUEL_YOU, Kit.FIRST_PIP, true, boost_percent > 0, {}, boost_percent > 0))
	if partner != null:
		var partner_pip := _named_pip(str(name_of.call(partner)) if name_of.is_valid() else "", Kit.SECOND_PIP, false, false, party.get("partner_look", {}), boost_percent > 0)
		pips.add_child(ProfileTap.over(partner_pip, "DuelsPartyPlayer", func() -> void: view_friend.call(str(partner))) if view_friend.is_valid() else partner_pip)
	line.add_child(pips)
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(middle)
	if partner == null:
		var waiting: Variant = party.get("invite_out")
		var invites: Array = party.get("invites_in", [])
		var words := PlayerCopy.DUELS_NO_PARTY
		if not invites.is_empty(): words = PlayerCopy.DUELS_PARTY_INVITED % str(name_of.call(invites[0]))
		elif waiting != null: words = PlayerCopy.DUELS_PARTY_WAITING % str(name_of.call(waiting))
		middle.add_child(Kit.wrapped(words, 18))
	elif boost_percent > 0:
		# The Pollen mark (kit/pollen_mark.gd) beside the boost, sized from its line.
		var boost := HBoxContainer.new()
		boost.name = "DuelsBoost"
		boost.add_theme_constant_override("separation", 10)
		boost.add_child(PollenMark.beside(BOOST_FONT))
		boost.add_child(Kit.text(PlayerCopy.DUELS_BOOST % boost_percent, BOOST_FONT, UiTokens.CREAM, true))
		middle.add_child(boost)
		middle.add_child(Kit.text(PlayerCopy.DUELS_BOOST_NOTE, 18, UiTokens.SOFT))
	if queue_on and partner != null:
		var pair_line := Kit.pill(PlayerCopy.QUEUE_TOGETHER, false, 16)
		pair_line.name = "QueueTogether"
		pair_line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		middle.add_child(pair_line)
	if queue_on:
		var challenge := Kit.button(PlayerCopy.DUELS_CHALLENGE_FRIEND, func(): challenge_requested.emit(), false, 56)
		challenge.name = "DuelsChallengeFriend"
		OfflineHold.hold_online(challenge)
		line.add_child(challenge)
	var party_button := Kit.button(PlayerCopy.DUELS_PARTY, func(): party_requested.emit(), false, 56)
	party_button.name = "DuelsPartyButton"
	party_button.custom_minimum_size.x = 200
	Kit.icon_on(party_button, preload("res://assets/ui/settings/chevron.svg"), false, 20)
	line.add_child(party_button)
	# A friend asking you into their party waits behind this button.
	UnreadDot.show_on(party_button, not (party.get("invites_in", []) as Array).is_empty())

func _named_pip(label: String, color: Color, own: bool, full_journey: bool = false, look: Dictionary = {}, small: bool = false) -> Control:
	var column := VBoxContainer.new()
	# While the Full Journey tag shows, both pips are a little smaller so the names share a line and the tag hangs below.
	column.add_theme_constant_override("separation", -5 if small else 0)
	column.add_child(Kit.pip(Vector2(50, 56) if small else Vector2(56, 64), color, own, look))
	var name_label := Kit.text(label, 17)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(name_label)
	if full_journey:
		var tag := Kit.pill(PlayerCopy.SETTINGS_FULL_JOURNEY, true, 13)
		tag.name = "DuelsFullJourneyTag"
		column.add_child(tag)
	return column

## A challenge: the chapter with its time left, the other pair and its buttons. One that never
## started (the Finished tab's Not played) is faded, with no picture, and says why instead.
func _challenge_card(view: Dictionary) -> Control:
	var played_out := DuelModel.section(view) == "not_played"
	var card := Kit.panel(("NotPlayed_" if played_out else "Challenge_") + str(view.duel_id).left(8), Kit.CARD_FILL, Kit.PANEL_EDGE, 14, 10.0)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	card.add_child(line)
	# A challenge to you waits for your answer.
	UnreadDot.show_on(card, not played_out and int(view.mine) == 1)
	if played_out: card.modulate = Color(1, 1, 1, 0.78)
	else:
		var picture := Kit.picture(view.chapter, Vector2(118, 96) if not compact else Vector2(96, 84))
		var tag := Kit.time_tag(view, Time.get_ticks_msec(), 14)
		if tag != null: Kit.on_picture(picture, tag)
		line.add_child(picture)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 4)
	line.add_child(column)
	var title := Kit.text(_chapter_title(view.chapter), 21, UiTokens.CREAM, true)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(title)
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 6)
	pair.add_child(_viewable(Kit.pips(Vector2(30, 40), DuelModel.members(view, 1 - view.mine), me, DuelModel.looks(view, 1 - view.mine)), view, 1 - int(view.mine)))
	var who := Kit.text(DuelModel.pair_title(view, 1 - view.mine, name_of).replace(" + ", " and "), 17, UiTokens.SOFT)
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pair.add_child(who)
	column.add_child(pair)
	if played_out:
		var why := Kit.text(DuelModel.not_played_line(view), 16, UiTokens.SOFT)
		why.name = "NotPlayedLine"
		column.add_child(why)
	elif view.mine == 1:
		var buttons := HBoxContainer.new()
		buttons.add_theme_constant_override("separation", 8)
		var accept := Kit.button(PlayerCopy.DUELS_ACCEPT, Callable(), true, 46)
		accept.name = "Accept"
		accept.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		accept.pressed.connect(func():
			_notes.erase(view.duel_id)
			duel_action.emit(view, "accept", accept))
		if energy_cost: EnergyChip.on_button(accept, 18)
		OfflineHold.hold_online(accept)
		buttons.add_child(accept)
		var later := Kit.button(PlayerCopy.DUELS_NOT_NOW, Callable(), false, 46)
		later.name = "NotNow"
		later.pressed.connect(func(): duel_action.emit(view, "decline", later))
		buttons.add_child(later)
		column.add_child(buttons)
		if _notes.has(view.duel_id):
			var said := Kit.wrapped(str(_notes[view.duel_id]), 15, UiTokens.SOFT)
			said.name = "ChallengeNote"
			column.add_child(said)
	else:
		column.add_child(Kit.text(PlayerCopy.DUELS_WAITING_ANSWER, 16, UiTokens.MUTED))
	return card

## A running duel, ghost race or result: the chapter, whose turn it is, both
## pairs' pips, dots and times, and one button.
func _tile(view: Dictionary) -> Control:
	var action := DuelModel.action(view, me)
	var lit := action == "play"
	var card := Kit.panel("Tile_" + str(view.duel_id).left(8), Kit.CARD_FILL, Kit.HIGHLIGHT_EDGE if lit else Kit.PANEL_EDGE, 16, 10.0)
	card.custom_minimum_size.x = TILE_WIDTH
	# Your move, or a result you have not looked at.
	UnreadDot.show_on(card, lit or str(view.duel_id) in UnreadSources.duel_news(UnreadMarks.shared(), "result"))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	# Sized so a lobby with an invite and a result tile fits a phone without scrolling (tests/test_duel_page_layout.gd).
	var picture := Kit.picture(view.chapter, Vector2(TILE_WIDTH - 20.0, TILE_PICTURE_COMPACT if compact else TILE_PICTURE))
	picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(picture)
	# The time left tag, then a public duel's small tag (board 5C), along the picture's top.
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation", 6)
	tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := Kit.time_tag(view, Time.get_ticks_msec(), 15)
	if left != null: tags.add_child(left)
	if DuelModel.is_public(view): tags.add_child(Seats.tag(12))
	if tags.get_child_count() > 0: Kit.on_picture(picture, tags)
	else: tags.free()
	var title := Kit.text(_chapter_title(view.chapter), 22, UiTokens.CREAM, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(title)
	var status := DuelModel.result_title(view, name_of) if action == "result" else DuelModel.turn_line(view, view.mine, name_of)
	column.add_child(Kit.pill(status, lit))
	var lanes := Kit.panel("Lanes", Kit.LANE_FILL, Kit.PANEL_EDGE, 12, 8.0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	lanes.add_child(row)
	for index: int in [view.mine, 1 - view.mine]:
		row.add_child(_lane(view, index))
	column.add_child(lanes)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var label := PlayerCopy.DUELS_PLAY if action == "play" else PlayerCopy.DUELS_SEE_RESULT if action == "result" else PlayerCopy.DUELS_OPEN_DUEL
	var go := Kit.button(label, Callable(), lit, 52)
	go.name = "TileAction"
	go.pressed.connect(func(): duel_action.emit(view, action, go))
	column.add_child(go)
	return card

## The queues that show a card: the waiting and paused ones, only while the server has the queue.
func _queue_cards() -> int:
	return queue_entries.size() if queue_on else 0

## A queue in Your duels, as big as a duel tile and with the same button place: the levels' collage,
## "Waiting for a match", how many levels, your party and the shortest wait, and Leave.
func _queue_card(entry: Dictionary) -> Control:
	var card := Kit.panel("Queue_" + str(entry.entry_id).left(8), Kit.CARD_FILL, Kit.PANEL_EDGE, 16, 10.0)
	card.custom_minimum_size.x = TILE_WIDTH
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	var picture := QueueKit.collage(entry.levels, Vector2(TILE_WIDTH - 20.0, TILE_PICTURE_COMPACT if compact else TILE_PICTURE))
	picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(picture)
	var title := Kit.text(PlayerCopy.QUEUE_WAITING, 22, UiTokens.CREAM, true)
	title.name = "QueueTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var chip := Kit.pill(QueueKit.levels_text(entry.levels.size()), true)
	chip.name = "QueueLevels"
	column.add_child(chip)
	var lane := Kit.panel("Lanes", Kit.LANE_FILL, Kit.PANEL_EDGE, 12, 8.0)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", 2)
	lane.add_child(inside)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 6)
	var members: Array = entry.members if not entry.members.is_empty() else [me]
	var names := PackedStringArray()
	for id: Variant in members:
		var named := str(name_of.call(id)) if name_of.is_valid() else ""
		if not named.is_empty(): names.append(named)
	var party_name := Kit.text(" + ".join(names), 15, UiTokens.CREAM)
	party_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	party_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(party_name)
	who.add_child(Kit.pips(Vector2(24, 32), members.slice(0, 2), me, []))
	inside.add_child(who)
	# One slot for the wait, as tall as "Shortest wait" over its value, so a hold, an estimate that arrives
	# and one that changes never move the lane or the Leave button.
	var slot := VBoxContainer.new()
	slot.name = "QueueWaitSlot"
	slot.add_theme_constant_override("separation", 2)
	slot.clip_contents = true
	inside.add_child(slot)
	slot.custom_minimum_size.y = SettingsKit.font(600).get_height(14) + 2.0 + SettingsKit.font(600, true).get_height(24)
	if entry.state == "paused":
		var held := Kit.wrapped(PlayerCopy.QUEUE_PAUSED, 15, UiTokens.SOFT)
		held.name = "QueueHold"
		slot.add_child(held)
	else:
		slot.add_child(Kit.text(PlayerCopy.QUEUE_SHORTEST, 14, UiTokens.SOFT))
		var wait := Kit.text(QueueKit.wait_text(int(entry.wait_s)), 24, UiTokens.CREAM, true)
		wait.name = "QueueWait"
		slot.add_child(wait)
		QueueKit.reserve(wait, QueueKit.wait_samples())
	column.add_child(lane)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var leave := Kit.button(PlayerCopy.QUEUE_LEAVE, Callable(), false, 52)
	leave.name = "QueueLeave"
	leave.pressed.connect(func(): queue_leave_requested.emit(entry, leave))
	OfflineHold.hold_online(leave)
	column.add_child(leave)
	return card

func _lane(view: Dictionary, index: int) -> Control:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 3)
	var who := Kit.text(DuelModel.pair_title(view, index, name_of), 15, UiTokens.CREAM)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	who.custom_minimum_size.x = 100
	column.add_child(who)
	var pips: Control = Kit.pips(Vector2(30, 40), DuelModel.members(view, index), me, DuelModel.looks(view, index)) if not DuelModel.is_public(view) else _public_pips(view, index)
	if index == 1 and view.kind == "ghost": pips.modulate = Color(1, 1, 1, 0.55)
	column.add_child(_viewable(pips, view, index))
	# The pair ahead shows its time after as many turns as the pair behind; its dots say how many (DuelModel.lane).
	var lane := DuelModel.lane(view, index)
	column.add_child(Kit.lane_dots(lane, TILE_WIDTH * 0.5 - 24.0, 10.0))
	var time := Kit.text(DuelModel.time_text(int(lane.ticks)), 24, UiTokens.CREAM, true)
	time.name = "TileTime%d" % index
	time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# The retries and extra turns the time holds, as the coral chip beside it (board A).
	var chip := Kit.penalty_chip(lane, 11)
	if chip == null:
		column.add_child(time)
	else:
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 4)
		line.add_child(time)
		line.add_child(chip)
		column.add_child(line)
	return column

## `pair` (a side's two pips) with each other player's pip behind a quiet button that opens their overview
## (view_player; kit/profile_tap.gd). Yours and a ghost's stand-in stay plain.
func _viewable(pair: Control, view: Dictionary, index: int) -> Control:
	if not view_player.is_valid(): return pair
	var people: Array = DuelModel.people(view, me, name_of)
	for slot in range(mini(2, pair.get_child_count())):
		if not people.any(func(person: Dictionary) -> bool: return int(person.side) == index and int(person.slot) == slot): continue
		var pip := pair.get_child(slot)
		pair.remove_child(pip)
		var tapped := ProfileTap.over(pip, "TilePlayer%d_%d" % [index, slot], func() -> void: view_player.call(view, index, slot))
		pair.add_child(tapped)
		pair.move_child(tapped, slot)
	return pair

## A public side on a tile: pips, no names (public_seats.gd).
func _public_pips(view: Dictionary, index: int) -> Control:
	var seats := Seats.view_seats(view, index, me, name_of)
	var pair := HBoxContainer.new()
	pair.alignment = BoxContainer.ALIGNMENT_CENTER
	pair.add_theme_constant_override("separation", 4)
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for slot in range(2):
		pair.add_child(Seats.seat(seats[slot], slot, 36.0, Callable(), 13, false))
	return pair

func _ghost_row() -> Control:
	var button := Button.new()
	button.name = "DuelsRaceRecorded"
	button.custom_minimum_size = Vector2(0, 84)
	ThemeRules.secondary(button)
	button.pressed.connect(func(): ghosts_requested.emit())
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 16
	line.offset_right = -14
	line.add_theme_constant_override("separation", 14)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(line)
	line.add_child(_icon(Icons.LEADERBOARD, 34))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	var title := Kit.text(PlayerCopy.DUELS_RACE_RECORDED, 21, UiTokens.CREAM, true)
	if energy_cost:
		# The race's cost beside its title (board-10-energy-lobby).
		var line_up := HBoxContainer.new()
		line_up.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line_up.add_theme_constant_override("separation", 12)
		line_up.add_child(title)
		line_up.add_child(EnergyChip.make(20))
		words.add_child(line_up)
	else: words.add_child(title)
	words.add_child(Kit.text(PlayerCopy.DUELS_RACE_RECORDED_NOTE, 16, UiTokens.SOFT))
	line.add_child(words)
	line.add_child(_icon(preload("res://assets/ui/settings/chevron.svg"), 20))
	return button

func _icon(texture: Texture2D, edge: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.modulate = UiTokens.SOFT
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(edge, edge)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon

static func _chapter_title(key: String) -> String:
	return RoomChapterTitle.title(key, str(Registry.descriptor(key).get("title", key)))
