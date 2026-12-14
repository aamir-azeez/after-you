extends RefCounted
## The public duel cards (boards 3, 4 and 6), each a shared in-game pop-up
## (presentation/in_game_modal.gd) over a duel page's root:
## - first_time(): the short yes or no before anything public, with the one Show my
##   name switch (the leaderboard name choice, shared) right there.
## - stranger(): a player you don't know, from their pip on the duel page: who
##   they are to you, the Reactions grid (the game's preset faces, drawn as
##   presentation/end_reactions.gd draws them), Report and Block, and Add friend
##   once the duel is over. The server has no route for a face outside a turn,
##   so a face picked here only sets the default face your next turn's pill
##   offers (services/end_reaction_store.gd use_last); nothing is sent.
## - block(): what blocking does: leaving the duel when it's your partner.
## - report(): the six report reasons, as the community rules list them.
## The flow (public_duels_flow.gd) does every request; a card only says what
## was tapped. Each card closes itself before its action runs.
const Modal = preload("res://presentation/in_game_modal.gd")
const Kit = preload("res://presentation/duels/duel_kit.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SafetyScreen = preload("res://presentation/safety_screen.gd")
const RulesCard = preload("res://presentation/kit/rules_card.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")
const FaceStore = preload("res://services/end_reaction_store.gd")
## The Reactions grid's paper and ink, as the faces card draws them (presentation/end_reactions.gd).
const PAPER := Color("f6f1e1")
const FACE_CELL := Vector2(78, 66)
const OfflineHold = preload("res://presentation/offline_hold.gd")
const FACES_ICON = preload("res://assets/ui/social/users.svg")
const NAME_ICON = preload("res://assets/ui/social/user.svg")
const FLAG_ICON = preload("res://assets/ui/room/flag.svg")
const INFO_ICON = preload("res://assets/ui/social/info.svg")
const WIDE := 620.0

## The first time public duels are used with the switch off, or before the community
## rules are accepted (board 6.2). `show_name`: the name
## switch as it is now. `action`: the go button's words, Turn on while the switch
## is off, else Continue (public duels are on by default). confirm(show_name)
## runs after the card closes.
static func first_time(root: Control, show_name: bool, confirm: Callable, action: String = PlayerCopy.PUBLIC_TURN_ON) -> Control:
	var modal := Modal.open(root, "PublicFirstTime", PlayerCopy.PUBLIC_FIRST_TITLE)
	modal.widen(WIDE)
	modal.label(PlayerCopy.PUBLIC_FIRST_LINE, 18).add_theme_color_override("font_color", UiTokens.SOFT)
	modal.content.add_child(_point(FACES_ICON, PlayerCopy.PUBLIC_FIRST_FACES))
	modal.content.add_child(_point(NAME_ICON, PlayerCopy.PUBLIC_FIRST_NAME))
	modal.content.add_child(_point(FLAG_ICON, PlayerCopy.PUBLIC_FIRST_REPORT))
	var row := Kit.switch_row("PublicShowName", "PublicShowNameSwitch", PlayerCopy.PUBLIC_FIRST_SHOW_NAME, show_name)
	var toggle := row.find_child("PublicShowNameSwitch", true, false) as CheckButton
	modal.content.add_child(row)
	var go: Button = modal.add_actions(action, func() -> void:
		var named := toggle.button_pressed
		modal.close(false)
		confirm.call(named), PlayerCopy.DUELS_NOT_NOW)
	go.name = "PublicTurnOn"
	OfflineHold.hold_online(go)
	go.grab_focus()
	return modal

## The community rules before a public post or join (rules page board A): the rules inline, Read the rules opens the
## full page (read(), the card stays), Accept and join runs accept() with the card held (rules_entry_hold) until the
## flow closes it. `look`: the partner's look on the second pip ({} when alone). Close is Not now.
static func rules_entry(root: Control, look: Variant, read: Callable, accept: Callable) -> Control:
	var modal := Modal.open(root, "PublicRulesEntry", PlayerCopy.PUBLIC_RULES_FIRST)
	modal.widen(RulesCard.WIDTH)
	RulesCard.pips(modal.header, look)
	RulesCard.rules(modal.content)
	modal.content.add_child(RulesCard.actions([[PlayerCopy.PUBLIC_RULES_READ, read, false, "PublicRulesRead"], [PlayerCopy.PUBLIC_ACCEPT_JOIN, accept, true, "PublicRulesAccept"]]))
	var go := modal.find_child("PublicRulesAccept", true, false) as Button
	OfflineHold.hold_online(go)
	modal.refresh_focus_order()
	return modal

## Holds the entry card while Accept and join checks: both buttons greyed, Checking… on Accept and join.
static func rules_entry_hold(modal: Control, busy: bool) -> void:
	if is_instance_valid(modal): RulesCard.hold(modal, busy, "PublicRulesAccept", PlayerCopy.PUBLIC_ACCEPT_JOIN)

## A stranger's card (board 6.3). `who`: {name, partner (your own partner), color
## ("peach" or "mint"), look, over (the duel ended), friend_sent}. `actions`:
## {report, block, befriend, pick(face)} callables; each runs after the card closes,
## except pick, which only sets the default face of your next turn (see above).
static func stranger(root: Control, who: Dictionary, _settings: Dictionary, actions: Dictionary) -> Control:
	var modal := Modal.open(root, "PublicStrangerCard", str(who.get("name", "")), PlayerCopy.PUBLIC_CARD_PARTNER if who.get("partner", false) else PlayerCopy.PUBLIC_CARD_OTHER)
	modal.widen(520.0)
	var pip := Kit.pip(Vector2(44, 52), Kit.FIRST_PIP if who.get("color", "peach") == "peach" else Kit.SECOND_PIP, false, who.get("look", {}))
	modal.header.add_child(pip)
	modal.header.move_child(pip, 0)
	modal.content.add_child(_faces("peach" if who.get("color", "peach") == "mint" else "mint", actions.get("pick", Callable())))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	modal.content.add_child(buttons)
	var add := func(node_name: String, label: String, key: String) -> void:
		var run: Variant = actions.get(key)
		if not run is Callable or not (run as Callable).is_valid(): return
		var button := Kit.button(label, Callable(), false, 52)
		button.name = node_name
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void:
			modal.close(false)
			(run as Callable).call())
		OfflineHold.hold_online(button)
		buttons.add_child(button)
	add.call("PublicReport", PlayerCopy.PUBLIC_REPORT, "report")
	add.call("PublicBlock", PlayerCopy.PUBLIC_BLOCK, "block")
	if who.get("over", false) and not who.get("friend_sent", false): add.call("PublicAddFriend", PlayerCopy.PUBLIC_ADD_FRIEND, "befriend")
	modal.refresh_focus_order()
	return modal

## What a block does (board 6.4): `partner` true leaves the duel. confirm() runs after the card closes.
static func block(root: Control, name: String, partner: bool, confirm: Callable) -> Control:
	var modal := Modal.open(root, "PublicBlockCard", PlayerCopy.PUBLIC_BLOCK_TITLE % name)
	modal.widen(WIDE)
	modal.label(PlayerCopy.PUBLIC_BLOCK_LINE % [name, name], 18).add_theme_color_override("font_color", UiTokens.SOFT)
	if partner:
		modal.content.add_child(_point(INFO_ICON, PlayerCopy.PUBLIC_BLOCK_PARTNER % name))
		modal.content.add_child(_point(INFO_ICON, PlayerCopy.PUBLIC_BLOCK_PAID))
	else:
		modal.content.add_child(_point(INFO_ICON, PlayerCopy.PUBLIC_BLOCK_OTHER % name))
	modal.content.add_child(_point(INFO_ICON, PlayerCopy.PUBLIC_BLOCK_UNDO))
	var go: Button = modal.add_actions(PlayerCopy.PUBLIC_BLOCK_LEAVE if partner else PlayerCopy.PUBLIC_BLOCK, func() -> void:
		modal.close(false)
		confirm.call(), PlayerCopy.DUELS_NOT_NOW)
	go.name = "PublicBlockConfirm"
	OfflineHold.hold_online(go)
	return modal

## The report reasons for `name`; confirm(reason) runs after the card closes.
static func report(root: Control, name: String, confirm: Callable) -> Control:
	var modal := Modal.open(root, "PublicReportCard", PlayerCopy.PUBLIC_REPORT_TITLE % name)
	modal.widen(WIDE)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	modal.content.add_child(grid)
	for reason: Array in SafetyScreen.REASONS:
		var button := Kit.button(str(reason[0]), Callable(), false, 50)
		button.name = "Reason_" + str(reason[1])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var code := str(reason[1])
		button.pressed.connect(func() -> void:
			modal.close(false)
			confirm.call(code))
		grid.add_child(button)
	modal.refresh_focus_order()
	return modal

## The Reactions grid inside the card (board 6.3): your reaction slots in your colour, as every
## faces card shows them (EndReactions.offered_slots, empty places kept), else the preset faces.
## A tap marks the face and makes it your next turn's default face (FaceStore.use_last); it sends nothing.
static func _faces(color: String, on_pick: Variant) -> PanelContainer:
	var box := PanelContainer.new()
	box.name = "PublicStrangerFaces"
	var style := ThemeRules.rounded(PAPER, 18, Color(UiTokens.INK, 0.18))
	ThemeRules.padded(style, 12.0, 8.0)
	box.add_theme_stylebox_override("panel", style)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	box.add_child(stack)
	stack.add_child(Kit.text(PlayerCopy.END_REACTIONS_TITLE, 22, UiTokens.INK, true))
	var slots: Array = EndReactions.offered_slots({})
	var grid := GridContainer.new()
	grid.columns = 4 if slots.is_empty() else EndReactions.slot_columns(slots.size())
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	stack.add_child(grid)
	var chosen := FaceStore.last_known()
	var faces: Array = slots if not slots.is_empty() else FaceStore.FACES
	for index: int in faces.size():
		var face: String = faces[index]
		if face == FaceStore.HEART: continue
		if face.is_empty():
			var place := Panel.new()
			place.name = "EmptySlot_%d" % index
			place.custom_minimum_size = FACE_CELL
			place.mouse_filter = Control.MOUSE_FILTER_IGNORE
			place.add_theme_stylebox_override("panel", ThemeRules.rounded(Color(UiTokens.INK, 0.03), 12))
			grid.add_child(place)
			continue
		var cell := Button.new()
		cell.name = "Face_" + face
		cell.custom_minimum_size = FACE_CELL
		cell.accessibility_name = EndReactions.face_name(face)
		cell.toggle_mode = true
		cell.button_pressed = face == chosen
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			cell.add_theme_stylebox_override(state, ThemeRules.rounded(Color(UiTokens.MINT, 0.45) if state.ends_with("pressed") else Color(UiTokens.INK, 0.06), 12))
		cell.add_theme_stylebox_override("focus", ThemeRules.rounded(Color.TRANSPARENT, 12, UiTokens.INK))
		var column := VBoxContainer.new()
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_theme_constant_override("separation", 0)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon := EndReactions.FaceIcon.new(face, color, 34.0)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(icon)
		var label := Kit.text(EndReactions.face_name(face), 13, UiTokens.INK)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
		cell.add_child(column)
		cell.pressed.connect(func() -> void:
			for other: Node in grid.get_children().filter(func(node: Node) -> bool: return node is Button): (other as Button).set_pressed_no_signal(other == cell)
			FaceStore.use_last(face)
			if on_pick is Callable and (on_pick as Callable).is_valid(): (on_pick as Callable).call(face))
		grid.add_child(cell)
	return box

## One line with its small icon.
static func _point(icon: Texture2D, words: String) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	var mark := TextureRect.new()
	mark.texture = icon
	mark.modulate = UiTokens.SOFT
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(20, 20)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(mark)
	var label := Kit.wrapped(words, 17, UiTokens.CREAM)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	return line
