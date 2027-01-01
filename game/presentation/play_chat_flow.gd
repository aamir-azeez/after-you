extends RefCounted
## Chat during a level (core/physical/chat_lines.gd, presentation/quick_chat_*.gd and typed_chat_game.gd): the chat
## button, the bubbles over the pips, the picked line on its tick and the level's typed chat bar.
##
## Host contract (relay_preview.gd): sim, _watch, world, hud, settings, controls, mode, running, online_session, journey,
## run_reactions; adds its typed chat as the screen's child; calls _toast(), _open_block() and _waiting_partner_name().
const PlayerCopy = preload("res://presentation/player_copy.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")
const QuickChat = preload("res://services/quick_chat.gd")
const QuickChatPlayer = preload("res://presentation/quick_chat_player.gd")
const QuickChatPicker = preload("res://presentation/quick_chat_picker.gd")
const ChatLines = preload("res://core/physical/chat_lines.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const TypedChatGame = preload("res://presentation/typed_chat_game.gd")

var host: Node
## Quick chat (core/physical/chat_lines.gd): the bubbles over the pips, the line the picker chose for the next tick, the open picker.
var chat_player := QuickChatPlayer.new()
var chat_press: Variant = null
var _chat_picker: Control
## Typed chat in this level (presentation/typed_chat_game.gd): made once a live chat turn begins and the server offers it.
var _typed_game: Node
## The room it was made for, and the replayed turn's revision with the simulation it was read for.
var _typed_room := ""
var _replay_revision := -1
var _replay_sim := 0

func _init(screen: Node) -> void:
	host = screen

func chat() -> RefCounted:
	chat_player.world = host.world
	chat_player.hud = host.hud
	chat_player.settings = host.settings
	chat_player.avoid = controls_in_the_way
	chat_player.clear_of = _chat_clear_of
	return chat_player

## Your own pip's head and body in the HUD's space, for a friend's bubble to stay off (the same placement as the controls');
## your own bubble belongs over it, so it has none.
func _chat_clear_of(slot: String) -> Array:
	var own: String = _slots().mine
	if slot == own or not is_instance_valid(host.world) or not host.world.get("actors") is Dictionary: return []
	var top: Variant = EndReactions.point_above(host.world.camera, host.world.actors.get(own), host.hud, 1.7)
	var foot: Variant = EndReactions.point_above(host.world.camera, host.world.actors.get(own), host.hud, 0.0)
	if not top is Vector2 or not foot is Vector2: return []
	return [Rect2(Vector2(top.x - 55.0, top.y), Vector2(110.0, maxf(foot.y - top.y, 1.0)))]

## What a bubble must stay clear of: the HUD's controls and the world's label bubbles, in the HUD's space.
func controls_in_the_way() -> Array:
	var rects := hud_in_the_way()
	var labels: Variant = host.world.get("_bubbles") if is_instance_valid(host.world) else null
	if labels is Array and host.world.get("camera") is Camera3D:
		for bubble: Variant in labels:
			if is_instance_valid(bubble) and (bubble as Node3D).visible and bubble.has_method("screen_rect"): rects.append(bubble.screen_rect(host.world.camera))
	var origin: Vector2 = host.hud.global_position
	return rects.map(func(rect: Rect2) -> Rect2: return Rect2(rect.position - origin, rect.size))

## The HUD's controls alone, in screen pixels (a cutout insets the HUD): what the world's own label bubbles rise clear of.
func hud_in_the_way() -> Array:
	var rects: Array = []
	for node: Variant in [host.controls.pause_button, host.controls.chat_button, host.controls.action_button, host.controls.finish_button, host.controls.ability_button, host.controls.jump_button, host.controls.fast_forward_button, host.controls.skip_wait_button, host.controls.turn_progress, host.controls.turn_line, host.controls.objective_panel, host.run_reactions,
			# The title column at the top left.
			host.controls.brand, host.controls.chapter_label, host.controls.try_pill, host.controls.redo_chip, host.controls.sunshine_pill, host.controls.wait_row]:
		if is_instance_valid(node) and (node as Control).is_visible_in_tree(): rects.append((node as Control).get_global_rect())
	# The joystick as drawn: its touch area reaches past it.
	if is_instance_valid(host.controls.stick) and host.controls.stick.is_visible_in_tree(): rects.append(host.controls.stick.art_rect())
	if _typed_game != null and _typed_game.is_open():
		var bar: Control = _typed_game.bar
		rects.append(Rect2(0, bar.global_position.y + bar.top_edge(), host.get_viewport().get_visible_rect().size.x, host.hud.size.y))
	return rects

## Whether this turn is played live in a room that reads quick chat.
func _chat_live() -> bool:
	return host.mode == "play" and host.running and "chat_enabled" in host.sim and bool(host.sim.chat_enabled)

## The pip this phone moves in this turn, and the friend's replayed one (not the room seat: open turns swap them). While the
## friend's turn is watched, theirs is the one that plays.
func _slots() -> Dictionary:
	var played := str(host.sim.active_slot)
	var other := str(host.sim.memory_slot)
	return {"mine": other, "friend": played} if _watching() else {"mine": played, "friend": other}

## Whether the friend's turn plays back before the hand-off (also under a pause).
func _watching() -> bool:
	return not host._watch.is_empty()

func show_chat() -> void:
	if host.controls.has_method("show_chat"): host.controls.show_chat(_chat_live(), not QuickChat.enabled(host.settings))
	if _chat_live() and QuickChat.enabled(host.settings) and host.online_session != null and RoomsApi.typed_chat_supported: _typed().arrive()

## The typed chat of this level's room, made on first use (never while the server's flag is off) and again for a new room.
func _typed() -> Node:
	var room_id: String = host.online_session.last_room()
	if _typed_game != null:
		if _typed_room == room_id: return _typed_game
		_typed_game.close()
		_typed_game.queue_free()
	_typed_room = room_id
	var room: Dictionary = host.journey.snapshot()
	_typed_game = TypedChatGame.new()
	_typed_game.service = host.online_session.typed_chat()
	_typed_game.room_id = str(room.get("room_id", ""))
	_typed_game.partner = host._waiting_partner_name(room)
	_typed_game.settings = host.settings
	_typed_game.host = {
		"live": _chat_live,
		"supported": func() -> bool: return RoomsApi.typed_chat_supported,
		"hud": func() -> Control: return host.hud,
		"parent": func() -> Control: return host.hud,
		"toast": host._toast,
		"slots": _slots,
		"bubbles": func(slot: String, text: String, on_reply: Callable, on_hold: Callable) -> void: chat().show_text(slot, text, on_reply, on_hold),
		"clear": func(slot: String) -> void: chat().clear(slot),
		"block": host._open_block,
		"place": func() -> Dictionary: return {"revision": int(host.journey.snapshot().get("revision", 0)), "tick": int(host.sim.tick)},
		"revision": _typed_replay_revision,
		"answering": func(slot: String, on: bool) -> void: chat().answering(slot, on),
		"pick": _typed_chip,
		"more": _open_picker,
	}
	host.add_child(_typed_game)
	return _typed_game

## The room revision of the friend's turn being replayed now: a turn sent from revision R is accepted as R + 1, and the
## friend's replay plays on that room. -1 without one. Asked on every tick, so read once a simulation (a snapshot is a copy).
func _typed_replay_revision() -> int:
	if _replay_sim != host.sim.get_instance_id():
		_replay_sim = host.sim.get_instance_id()
		_replay_revision = maxi(int(host.journey.snapshot().get("revision", 0)) - 1, -1)
	return _replay_revision

## The friend's typed lines of a replayed turn, each on its tick (after the quick lines): the turn being watched, or the
## rest of it beside a live turn. The room says whether there is chat: a watched recording only shows whether a quick line
## was said in it.
func typed_note(state: Dictionary) -> void:
	if host.online_session == null or not RoomsApi.typed_chat_supported or not QuickChat.enabled(host.settings) or not host.journey.has_method("chat_room") or not host.journey.chat_room(): return
	if _watching(): _typed().note_tick(int(state.tick))
	# A stage's first turn has no friend's replay beside it.
	elif host.mode == "play" and str(host.sim.role) == "b": _typed().note_tick(int(host.sim.handoff_tick) + int(state.tick))

## A quick chip on the typed bar goes the way the picker's lines do (its cooldown and cap say why with a toast).
func _typed_chip(args: Array) -> bool:
	var wait: int = host.sim.chat_wait()
	if wait < 0:
		host._toast(PlayerCopy.QUICK_CHAT_FULL_TOAST)
		return false
	if wait > 0 or chat_press != null:
		host._toast(PlayerCopy.QUICK_CHAT_COOLDOWN_TOAST)
		return false
	_chat_picked(args)
	return true

## The chat button: a toast when it cannot say anything now, else the picker.
func chat_tapped() -> void:
	if not _chat_live() or is_instance_valid(_chat_picker): return
	if not QuickChat.enabled(host.settings):
		host._toast(PlayerCopy.QUICK_CHAT_OFF_TOAST)
		return
	# With typed chat on, the button opens the one bar (chips and field); a chip's cooldown and cap toast come when it is tapped.
	if host.online_session != null and RoomsApi.typed_chat_supported:
		_typed().open()
		return
	_open_picker()

## The full list of quick lines: a toast when it cannot say anything now, else the picker.
func _open_picker() -> void:
	var wait: int = host.sim.chat_wait()
	if wait < 0:
		host._toast(PlayerCopy.QUICK_CHAT_FULL_TOAST)
		return
	if wait > 0 or chat_press != null:
		host._toast(PlayerCopy.QUICK_CHAT_COOLDOWN_TOAST)
		return
	_chat_picker = QuickChatPicker.open_over(host, _chat_picked, host.controls.chat_button)

## The picker chose a line: the next tick carries it.
func _chat_picked(args: Array) -> void:
	if _chat_live() and chat_press == null: chat_press = args

## `input` with the line the picker chose on it, once.
func with_chat(input: Dictionary) -> Dictionary:
	if chat_press != null:
		input[ChatLines.USE] = chat_press
		chat_press = null
	return input

func close_picker() -> void:
	if _typed_game != null: _typed_game.close()
	if is_instance_valid(_chat_picker): _chat_picker.close(false)
	_chat_picker = null
