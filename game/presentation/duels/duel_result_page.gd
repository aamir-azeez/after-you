extends "res://presentation/duels/duel_page_base.gd"
## A duel's result (duels-concepts OWNER-CHOSEN-result, without its Full
## Journey note): the title, both pairs' cards with their whole times and
## dots (Winner on the winning pair), the gap, and Pollen earned from this
## duel's real pay: the turns' own pay, the duel bonus and the room boost as
## the wallet credited them, and the win bonus, or on a ghost race the first
## win over Our run on the board (services/duel_model.gd pay_lines). The card hides while Pollen is off or nothing was paid. While
## the runs are still checked, the cards show the times under "Checking both
## runs". Watch replay opens the pair's room, which plays its finished run. While Fruits show, a
## public win the goals did not count says so after the gap, in the same line (services/duel_model.gd goal_line).
const DuelModel = preload("res://services/duel_model.gd")
const Registry = preload("res://services/chapter_registry.gd")
const RoomChapterTitle = preload("res://services/room_chapter_title.gd")
const BreakdownView = preload("res://presentation/pollen_breakdown_view.gd")
const PLAY_ICON = preload("res://assets/ui/play-circle.svg")
const PollenMoney = preload("res://services/pollen_money.gd")
const PollenMark = preload("res://presentation/kit/pollen_mark.gd")
const Seats = preload("res://presentation/duels/public_seats.gd")
const Backdrop = preload("res://presentation/duels/duel_result_backdrop.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const PeopleStrip = preload("res://presentation/kit/people_strip.gd")
const XpLine = preload("res://presentation/xp_line.gd")
const Icons = preload("res://presentation/kit/icons.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")

signal watch_requested(view: Dictionary, control: Control)
## Watch their run: the other pair's run, after a friend duel (services/duel_their_run.gd).
signal their_run_requested(view: Dictionary, control: Control)
## A public duel's stranger was tapped: side `index`, seat `slot` (their card offers Add friend now).
signal stranger_requested(view: Dictionary, index: int, slot: int)

var me := ""
var name_of: Callable
var view: Dictionary = {}
## services/duels_client.gd duel(): the pay and win bonus (a ghost race's first win over Our run), {} when none.
var pay: Dictionary = {}
var win_bonus: Dictionary = {}
## A public duel's held duel extra (services/duels_client.gd `held`): paid, a line in the card;
## not paid, the reason under it with the amount.
var held: Dictionary = {}
## Whether this build names Full Journey (services/pollen_surfaces.gd), and shows Pollen at all.
var show_boost := true
var show_pollen := true
## Whether Fruits show (presentation/fruit_spend_flow.gd visible), for the line a public win the goals did not count gets.
var show_fruits := false
## The people strip (presentation/kit/people_strip.gd), shown only while the server has profiles on (`people_on`):
## `people_state`(person) -> {friend, sent}, `person_add`(person) -> bool (async), `person_view`(person).
var people_on := false
var people_state: Callable
var person_add: Callable
var person_view: Callable
## A tapped pip: `view_player`(index, slot) opens that player's overview, your own too (duels_flow.gd _view_seat).
var view_player: Callable
## This duel's level on the leaderboard, over this page (duels_flow.gd).
var view_board: Callable
## The XP row (presentation/xp_line.gd) for this duel's `pay.xp` ({gain, total, level}, when the server's receipt carries it):
## `xp_scope` {server, owner} reads the level rules; `xp_motion` {reduced, on_level} plays its beat on the first showing only.
var xp_scope: Dictionary = {}
var xp_motion: Dictionary = {}
var _xp_played := false
var _column: VBoxContainer
var _content: VBoxContainer
var _buttons: HBoxContainer
var _backdrop: Control

func page_name() -> String: return "DuelResult"

## Leaderboards at the top right, clear of the result and its buttons.
func header_action() -> Control:
	var button := Kit.button(PlayerCopy.LEADERBOARDS, _open_board, false, 52)
	button.name = "DuelResultLeaderboard"
	# Not an expanding icon: the button is as wide as the icon and the word together.
	button.icon = Icons.LEADERBOARD
	button.add_theme_constant_override("icon_max_width", 28)
	button.add_theme_constant_override("h_separation", 12)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	OfflineHold.hold(button, func(text: String) -> void: notice.emit(text, false))
	return button

func _open_board() -> void:
	if view_board.is_valid(): view_board.call(level_key())

func backdrop() -> Control:
	_backdrop = Backdrop.new()
	return _backdrop

func show_result(next: Dictionary, paid: Dictionary = {}, bonus: Dictionary = {}) -> void:
	view = next
	pay = paid
	win_bonus = bonus
	if is_instance_valid(_column): _render()

func _build() -> void:
	_column = VBoxContainer.new()
	_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Tight rows, so the larger pips and three buttons fit a 720 high screen.
	_column.add_theme_constant_override("separation", 4)
	body.add_child(_column)
	# The content centres in the room above the buttons, which stay at the page's bottom.
	_content = VBoxContainer.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_theme_constant_override("separation", 4)
	_column.add_child(_content)
	_render()

## Breathing room between the stacked rows (the column itself stays tight).
func _gap(height: int) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	return spacer

func _render() -> void:
	Kit.clear(_content)
	if is_instance_valid(_buttons):
		_column.remove_child(_buttons)
		_buttons.queue_free()
	if view.is_empty(): return
	var key := str(view.chapter)
	var paid := DuelModel.pay_lines(pay, win_bonus, show_boost, view.kind == "ghost", held)
	# The XP row first: its first showing plays the beat once, a redraw shows it settled.
	var xp := _xp()
	# The full page (Pollen card too) stays tight so it still fits; the roomy gaps only where there is space.
	var roomy: bool = not short and not (show_pollen and not paid.lines.is_empty())
	set_title("", "")
	if is_instance_valid(_backdrop): _backdrop.show_chapter(level_key())
	var title := Kit.text(DuelModel.result_title(view, name_of), 46 if not short else 40, UiTokens.CREAM, true)
	title.name = "DuelResultHeadline"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(title)
	var chapter := Kit.text(RoomChapterTitle.title(key, str(Registry.descriptor(key).get("title", key))), 24 if not short else 22, UiTokens.SOFT, true)
	chapter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(chapter)
	if roomy: _content.add_child(_gap(10))
	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 18)
	var result: Variant = view.result
	for index: int in [view.mine, 1 - view.mine]:
		var won: bool = result is Dictionary and ((result.outcome == "won" and index == view.mine) or (result.outcome == "lost" and index != view.mine))
		cards.add_child(_card(index, won))
	_content.add_child(cards)
	# The gap, then why a public win counts toward no goal, in one line that wraps so the page still fits a phone.
	var line := (DuelModel.result_line(view, name_of, me) + " " + (DuelModel.goal_line(win_bonus) if show_fruits else "")).strip_edges()
	if not line.is_empty():
		var gap := Kit.wrapped(line, 22 if not short else 20, UiTokens.SOFT, true)
		gap.name = "DuelResultLine"
		if roomy: _content.add_child(_gap(12))
		gap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_content.add_child(gap)
	# What stands beside the Pollen card: the people met, then the XP row under them.
	var side := VBoxContainer.new()
	side.name = "DuelPollenSide"
	side.size_flags_vertical = Control.SIZE_SHRINK_END
	side.add_theme_constant_override("separation", 8)
	var strip := _people()
	if strip != null: side.add_child(strip)
	if xp != null:
		xp.custom_minimum_size.x = 330.0 if compact else 400.0
		side.add_child(xp)
	var card: Control = _pollen(paid) if show_pollen and not paid.lines.is_empty() else null
	if card != null and side.get_child_count() > 0:
		# The side stands right of the Pollen card, as the board draws it.
		var beside := HBoxContainer.new()
		beside.name = "DuelPollenBeside"
		beside.alignment = BoxContainer.ALIGNMENT_CENTER
		beside.add_theme_constant_override("separation", 14)
		beside.add_child(card)
		beside.add_child(side)
		_content.add_child(beside)
	elif card != null:
		_content.add_child(card)
	elif side.get_child_count() > 0:
		side.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_content.add_child(side)
	if show_pollen and not str(paid.note).is_empty():
		# Why the held duel bonus was not paid, in one short line.
		var note := Kit.text(str(paid.note), 19, UiTokens.SOFT)
		note.name = "DuelHeldNote"
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_content.add_child(note)
	_buttons = HBoxContainer.new()
	_buttons.name = "DuelResultButtons"
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 22)
	# Three buttons share the row when the other pair's run can be watched too.
	var theirs := DuelModel.their_run_ready(view)
	var width := 300 if theirs else 400
	if str(view.sides[view.mine].get("room_id", "")) != "":
		var watch := Kit.button(PlayerCopy.DUEL_WATCH, Callable(), false, 56)
		watch.name = "DuelWatch"
		Kit.icon_on(watch, PLAY_ICON, true, 34)
		watch.custom_minimum_size.x = width
		watch.pressed.connect(func(): watch_requested.emit(view, watch))
		_buttons.add_child(watch)
	if theirs:
		var their := Kit.button(PlayerCopy.DUEL_WATCH_THEIRS, Callable(), false, 56)
		their.name = "DuelWatchTheirs"
		Kit.icon_on(their, PLAY_ICON, true, 34)
		their.custom_minimum_size.x = width
		their.pressed.connect(func(): their_run_requested.emit(view, their))
		_buttons.add_child(their)
	var back := Kit.button(PlayerCopy.DUEL_BACK_TO_DUELS, close, true, 56)
	back.name = "DuelBackToDuels"
	back.custom_minimum_size.x = width
	back.add_theme_font_size_override("font_size", 24)
	_buttons.add_child(back)
	# Pinned under the content, at the page's bottom.
	_column.add_child(_buttons)

## The XP row for this duel's receipt (`pay.xp`), or null while the server sends none. The beat plays once.
func _xp() -> Control:
	var told: Variant = pay.get("xp")
	if not told is Dictionary: return null
	var row := XpLine.for_scope(xp_scope, {"xp": told}, UiTokens.SOFT, {} if _xp_played else xp_motion)
	if row != null: _xp_played = true
	return row

## The strip of the people met in this duel, or null (profiles off, or nobody to list).
func _people() -> Control:
	if not people_on or not person_view.is_valid() or not person_add.is_valid(): return null
	var people := DuelModel.people(view, me, name_of)
	if people_state.is_valid():
		for person: Dictionary in people: person.merge(people_state.call(person), true)
	return PeopleStrip.build(people, person_add, person_view, 330.0 if compact else 400.0)

## The panels and buttons in view, in one global rect: what the stamp landing stands clear of.
func shown_rect() -> Rect2:
	var shown := Rect2()
	for node: Node in _column.find_children("*", "Control", true, false):
		if (node is PanelContainer or node is Button) and (node as Control).is_visible_in_tree() and not node.is_queued_for_deletion():
			var rect := (node as Control).get_global_rect()
			shown = shown.merge(rect) if shown.has_area() else rect
	return shown

## The bundled chapter whose picture shows behind the result: the board's own version, as duels_flow.gd opens it.
func level_key() -> String:
	var key := Runs.chapter_of(str(view.get("board", "")))
	return key if not key.is_empty() else str(view.chapter)

func _card(index: int, won: bool) -> Control:
	var card := Kit.panel("ResultSide%d" % index, Kit.PANEL_FILL, Kit.HIGHLIGHT_EDGE if won else Kit.PANEL_EDGE, 20, 16.0)
	card.custom_minimum_size.x = 400 if not compact else 340
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	var head := HBoxContainer.new()
	if won: head.add_child(Kit.pill(PlayerCopy.DUEL_WINNER, true, 20))
	var who := Kit.text(DuelModel.pair_title(view, index, name_of), 26, UiTokens.CREAM, true)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(who)
	column.add_child(head)
	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 14)
	var pips: Control = Kit.pips(Vector2(84, 100) if not short else Vector2(70, 84), DuelModel.members(view, index), me, DuelModel.looks(view, index), 4, Kit.PipStage.CELEBRATE if won else Kit.PipStage.REST_FACE, _tap_for(index)) if not DuelModel.is_public(view) else _public_pips(index, won)
	if index == 1 and view.kind == "ghost": pips.modulate = Color(1, 1, 1, 0.55)
	middle.add_child(pips)
	# An ended duel's lanes show whole times (DuelModel.lane compares only while it runs).
	var lane := DuelModel.lane(view, index)
	var time := Kit.text(DuelModel.time_text(int(lane.ticks)), 54 if not short else 46, UiTokens.CREAM, true)
	time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# The retries and extra turns the time holds, as the coral chip under it (board C).
	var chip := Kit.penalty_chip(lane, 17)
	if chip == null:
		middle.add_child(time)
	else:
		var stack := VBoxContainer.new()
		stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stack.alignment = BoxContainer.ALIGNMENT_CENTER
		stack.add_theme_constant_override("separation", 2)
		stack.add_child(time)
		chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		stack.add_child(chip)
		middle.add_child(stack)
	column.add_child(middle)
	# Stages, not turns: two turns make a stage, as the board's stage dots count them.
	column.add_child(Kit.stage_line(int(lane.played) / 2, int(lane.total) / 2, level_key(), 340.0 if not compact else 290.0))
	return card

## What a pip of side `index` calls when tapped: slot -> the overview, or no tap without a flow to open it.
func _tap_for(index: int) -> Callable:
	if not view_player.is_valid(): return Callable()
	return func(slot: int) -> void: view_player.call(index, slot)

## A public side's pips (public_seats.gd), any seat tappable (their overview, else a stranger's card).
func _public_pips(index: int, won: bool) -> Control:
	var seats := Seats.view_seats(view, index, me, name_of)
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 4)
	var order := Seats.order(seats)
	for at in range(2):
		var slot := order[at]
		var tap := Callable()
		if view_player.is_valid(): tap = func() -> void: view_player.call(index, slot)
		elif DuelModel.seat_stranger(view, index, slot): tap = func() -> void: stranger_requested.emit(view, index, slot)
		var made := Seats.seat(seats[slot], at, 84.0 if not short else 70.0, tap, 15, true, Kit.PipStage.CELEBRATE if won else Kit.PipStage.REST_FACE)
		made.name = "ResultSeat%d_%d" % [index, slot]
		pair.add_child(made)
	return pair

## The cream Pollen earned card: each line and the total, each in the one Pollen
## row shape (pollen_breakdown_view.gd amount_row: words, then the mark and the
## amount). The lines after the first add to it, so their amounts lead with "+".
func _pollen(paid: Dictionary) -> Control:
	var card := Kit.panel("DuelPollen", UiTokens.CREAM, Color.TRANSPARENT, 22, 14.0)
	card.custom_minimum_size.x = 560
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	card.add_child(column)
	column.add_child(Kit.text(PlayerCopy.DUEL_POLLEN_EARNED, 26, UiTokens.INK, true))
	for index in range(paid.lines.size()):
		var item: Array = paid.lines[index]
		column.add_child(_line(str(item[0]), PollenMoney.grouped(int(item[1])), 19, false, index > 0))
	var rule := ColorRect.new()
	rule.color = Color(UiTokens.INK, 0.35)
	rule.custom_minimum_size.y = 1
	column.add_child(rule)
	# A little air under the rule, so the total's row sits clear of it.
	var air := Control.new()
	air.custom_minimum_size.y = 6
	column.add_child(air)
	column.add_child(_line(PlayerCopy.DUEL_PAY_TOTAL, PollenMoney.grouped(int(paid.total)), 26, true))
	return card

func _line(label: String, amount: String, font_size: int, total: bool, plus: bool = false) -> Control:
	return BreakdownView.amount_row(Kit.text(label, font_size, UiTokens.INK, total), Kit.text(amount, font_size, UiTokens.INK, true), font_size, true, plus)
