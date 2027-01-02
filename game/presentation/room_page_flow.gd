extends RefCounted
## The room page of the level screen: the ready card, the waiting panel and card, and the room action table's facts, hooks
## and rows (presentation/room_actions.gd). The screen routes to it (_show_ready, _show_online_waiting) and keeps the
## handlers its rows run.
##
## Host contract (relay_preview.gd): the screen's room state, nodes and handlers, each read as host.<name>.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const LevelWords = preload("res://services/level_words.gd")
const LevelMusic = preload("res://services/level_music.gd")
const LevelMusicNotice = preload("res://presentation/level_music_notice.gd")
const DownloadMusicButton = preload("res://presentation/kit/download_music_button.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const RoomReadyPanel = preload("res://presentation/room_ready_panel.gd")
const RoomActions = preload("res://presentation/room_actions.gd")
const RoomPageBuilder = preload("res://presentation/room_page_builder.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const ShareCodes = preload("res://services/share_codes.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const PartnerFriends = preload("res://services/partner_friends.gd")
const RoomsApi = preload("res://services/rooms_api.gd")
const TypedChatDrawer = preload("res://presentation/typed_chat_drawer.gd")
const TypedChatFlow = preload("res://presentation/typed_chat_flow.gd")
const TurnLine = preload("res://presentation/kit/turn_line.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const OpenTurnStore = preload("res://services/open_turn_store.gd")
const CREAM := Color("eceddb")
const MINT := Color("a6d9c4")
const CHIP_FILL := Color("1d4b44")

var host: Node
## The room page's typed chat (the left drawer), kept per room so its open state survives a page redraw.
var _typed_page: RefCounted
var _room_hooks: Dictionary = {}

func _init(screen: Node) -> void:
	host = screen

## The ready card for the turn the screen has just set up: a wide screen's side panel, else the centred card.
func ready_card() -> void:
	var body := _chapter_body(int(host.checkpoint.stage_index), host.role, host.stage)
	body += host.hard_flow.ready_note()
	var invited: bool = host.online_session != null and not host.online_session.invitation_code().is_empty()
	var joined: bool = host.online_session != null and host.journey.snapshot().get("guest_id") != null
	if invited and not joined:
		body += "\n\nInvitation: " + ShareCodes.display(ShareCodes.ROOM, host.online_session.invitation_code())
	var title: String = host.hard_flow.heading(host._turn_title(host.role))
	var compact: bool = host._room_panel_fits()
	var facts := room_facts()
	host.level_talk.read_names_again()
	# A friend's start over request leads the page (redo_flow.gd): its rows follow.
	var start_over_asked: bool = host.online_session != null and room_fact("start_over_answer", "", {})
	if start_over_asked: title = PlayerCopy.START_OVER_ASKED_FOR % FriendNicknames.sentence_start(host._waiting_partner_name(host.journey.snapshot()))
	var news := {} if start_over_asked else turn_news()
	if compact:
		var hint: String = PlayerCopy.START_OVER_LINE if start_over_asked else (host.level_talk.standing(LevelWords.free_hint(PlayerCopy.from_canonical(str(Registry.stage_presentation(host.chapter_key,host.stage)["hint_"+host.role]), host.online_session == null))) + host.hard_flow.ready_note()).strip_edges()
		var panel := ordinary_card(title,hint)
		host._set_room_state(RoomActions.panel_state("ready", facts))
		# A solo chapter has no friend strip: the panel opens on what just happened.
		if host.online_session != null: host._add_friend_strip(panel, joined)
		add_news(RoomPageBuilder.group(panel, 4), news)
		add_panel_actions(panel, facts)
	else:
		var card: VBoxContainer = host._plain_card(title,body)
		add_news(card, news, true)
		# Before a friend joins, the invitation heading already states that status.
		if host._presence_available() and (joined or not invited): card.add_child(host._presence_badge())
		host._set_room_state("ready_card")
		if invited: host._add_friend_status(card, joined)
		add_room_actions(card, "ready_card", "invite", facts)
		add_room_actions(card, "ready_card", "turn", facts)
		add_chapter_letter(card)

## The waiting page under its heading (_show_online_waiting): the wide panel, else the narrow card.
func waiting_card(room: Dictionary, heading: String, subline: String, whose: String, partner_present: bool, saved: bool, joined: bool, notices: PackedStringArray) -> void:
	if host._room_panel_fits():
		_waiting_panel(room, heading, subline, whose, partner_present, saved, notices)
		return
	# The narrow card: the chip carries the room status the heading does not state.
	var chip_text := ""
	if not joined: chip_text = host.WAITING_FOR_FRIEND if heading != host.WAITING_FOR_FRIEND else ""
	elif not host._presence_available() and not host._stranger_room(room): chip_text = host.FRIEND_JOINED
	var card: VBoxContainer = host._plain_card(heading, "")
	card.get_child(1).visible = false
	if heading == whose: card.get_child(0).name = "WaitingPartnerLine"
	var chip: PanelContainer = _add_room_status_chip(card, chip_text) if joined or not chip_text.is_empty() else null
	if chip != null: card.move_child(chip, 0)
	RoomPageBuilder.waiting_lines(card, subline, whose, notices)
	_add_turn_line(card)
	host._add_stage_time(card)
	if saved: host._add_pollen_line(card)
	host._set_room_state("waiting_card")
	var facts := room_facts()
	add_room_actions(card, "waiting_card", "invite", facts)
	add_room_actions(card, "waiting_card", "turn", facts)
	host.refresh_flow.add_sync_status(card)
	add_room_actions(card, "waiting_card", "more", facts)
	add_chapter_letter(card)

## Concept 04 and 05: the friend strip, then what happened and whose turn is
## next, then the panel's actions.
func _waiting_panel(room: Dictionary, heading: String, subline: String, whose: String, partner_present: bool, saved: bool, notices: PackedStringArray) -> void:
	var card := ordinary_card(host._room_stage_title(), "")
	var facts := room_facts()
	host._set_room_state(RoomActions.panel_state("waiting", facts))
	var top := RoomPageBuilder.group(card, 4)
	# Before a friend arrives the strip says so, and carries the saved turn.
	host._add_friend_strip(top, room.get("guest_id") != null, host.WAITING_TURN_SAVED if saved and not partner_present else "")
	if partner_present:
		var gap := Control.new()
		gap.custom_minimum_size.y = 8
		top.add_child(gap)
		var title: Label = host._label(heading, 30)
		title.add_theme_font_override("font", host.title_font)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if heading == whose: title.name = "WaitingPartnerLine"
		top.add_child(title)
	RoomPageBuilder.waiting_lines(top, subline if partner_present or not saved else "", whose, notices)
	_add_turn_line(top)
	host._add_stage_time(top)
	if saved: host._add_pollen_line(top)
	add_room_actions(top, host._room_state, "status", facts)
	add_panel_actions(card, facts)
	host.refresh_flow.add_sync_status(card, true)
	host.online_sync_status.add_theme_color_override("font_color", RoomPageBuilder.MUTED)
	host.online_sync_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	host.online_sync_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _chapter_body(stage_index: int, for_role: String, stage_item: Dictionary) -> String:
	host.level_talk.read_names_again()
	var hint: String = Registry.turn_intro(host.chapter_key, stage_index) + host.level_talk.standing(LevelWords.free_hint(PlayerCopy.from_canonical(str(Registry.stage_presentation(host.chapter_key,stage_item)["hint_" + for_role]), host.online_session == null)))
	return (hint + (PlayerCopy.RELAY_PREVIEW_441E8D9C7D61 if host.online_session != null else PlayerCopy.RELAY_PREVIEW_DC436BB6F967)).strip_edges()

## What just happened, heading the turn's panel (or card): the turn played
## again, the stage just kept, or this player's saved turn. Read from the saved
## journey or room, so it stays across redraws and reopening. {} when nothing
## leads the turn. A friend's room states its own saved turn on its waiting page.
func turn_news() -> Dictionary:
	if host.redo_flow.replacing(): return {"heading": PlayerCopy.REDO_AGAIN_NOTE}
	if host.journey.chapter_complete(): return {}
	if host.online_session == null:
		if host.journey.role() == "b": return {"heading": host.WAITING_TURN_SAVED}
		if not host.journey.pairs().is_empty(): return {"heading": str(host.chapter.checkpoint_title)}
		return {}
	var room: Dictionary = host.journey.snapshot()
	if str(room.get("active_role", "")) == "a" and int(room.get("stage_index", 0)) > 0: return {"heading": str(host.chapter.checkpoint_title), "sub": str(host.chapter.checkpoint_text)}
	return {}

## The news's heading and line on a panel's top group, or (`card`) leading a
## centred card. On the panel a divider follows (add_panel_actions); with
## no news the empty group goes, and nothing stands above the first row.
func add_news(parent: VBoxContainer, news: Dictionary, card: bool = false) -> void:
	var before := parent.get_child_count()
	if news.is_empty():
		host._add_stage_time(parent)
		if not card and parent.get_child_count() == 0:
			parent.get_parent().remove_child(parent)
			parent.queue_free()
		elif card: _move_to_top(parent, before)
		return
	var heading: Label = host._label(str(news.heading), 30)
	heading.name = "TurnNewsHeading"
	heading.add_theme_font_override("font", host.title_font)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(heading)
	RoomPageBuilder.waiting_lines(parent, str(news.get("sub", "")), "", PackedStringArray())
	# The stage just kept is the stage cleared card: under stage pay it shows the stage's Pollen, whoever closed it.
	if news.get("pollen", true): host._add_pollen_line(parent, host._stage_result() if str(news.heading) == str(host.chapter.checkpoint_title) else {})
	if host.online_session == null and str(news.heading) == str(host.chapter.checkpoint_title): host._add_finish_time(parent, false)
	host._add_stage_time(parent)
	if card: _move_to_top(parent, before)

## Moves what was added after the first `before` children up to lead a centred card.
func _move_to_top(parent: Container, before: int) -> void:
	for index in range(parent.get_child_count() - before): parent.move_child(parent.get_child(before + index), index)

func ordinary_card(title: String, hint: String) -> VBoxContainer:
	host._plain_card("", "")
	# The ordinary card's deferred width constraints must not own this layout.
	host.controls.modal_scroll = null
	host.controls.modal_stack = null
	for child: Node in host.overlay.get_children():
		if child == host.controls.modal_shade: continue
		host.overlay.remove_child(child)
		child.queue_free()
	host.controls.modal_shade.color = Color(0.025,0.10,0.10,0.26)
	host._room_ready_panel = RoomReadyPanel.new()
	host.overlay.add_child(host._room_ready_panel)
	var card: VBoxContainer = host._room_ready_panel.build(str(host.chapter.title),title,hint,host.title_font,host._leave)
	host._room_ready_panel.scene_space.resized.connect(host._frame_ready_world.call_deferred)
	var camera: Camera3D = host.world.camera
	host._room_camera = {"transform":camera.transform,"size":camera.size,"keep_aspect":camera.keep_aspect,"h_offset":camera.h_offset,"v_offset":camera.v_offset}
	host.world.set_process(false)
	host._frame_ready_world.call_deferred()
	# The envelope sits on every room page (ready, waiting, finished), here once.
	var envelope: Button = host.controls.letter_button(host.chapter_key, host._show_chapter_letter, host._letter_readable())
	host._room_ready_panel.add_foot(envelope, music_button())
	add_typed_drawer()
	return card

## The chat drawer on a room page (presentation/typed_chat_drawer.gd): nothing at all while the server's typed chat flag is
## off, the room is not a chat room or the friend has not joined. It floats over the page, so nothing else moves.
func add_typed_drawer() -> void:
	if host.online_session == null or not RoomsApi.typed_chat_supported or not host.journey.has_method("chat_room") or not host.journey.chat_room(): return
	var room: Dictionary = host.journey.snapshot()
	if room.get("guest_id") == null: return
	var room_id := str(room.get("room_id", ""))
	if _typed_page == null or _typed_page.room_id != room_id:
		_typed_page = TypedChatFlow.new(host.online_session.typed_chat(), room_id)
		_typed_page.toast = host._toast
		_typed_page.card_parent = func() -> Control: return host.overlay
	var drawer := TypedChatDrawer.new()
	drawer.reduced_motion = bool(host.settings.get("reduced_motion", false))
	drawer.block = host._open_block
	host.overlay.add_child(drawer)
	drawer.build(_typed_page, host._waiting_partner_name(room))
	_typed_page.refresh()

## The chapter's envelope at the foot of a narrow card (the wide pages get it in ordinary_card).
func add_chapter_letter(card: VBoxContainer) -> void:
	var envelope: Button = host.controls.letter_button(host.chapter_key, host._show_chapter_letter, host._letter_readable())
	if envelope != null: card.add_child(envelope)
	var download := music_button()
	if download != null: card.add_child(download)

## "Download music" while this level's own music is not on the phone, else null. A lobby is
## only ever open to a player who has the level, and a free level's music is in the app.
func music_button() -> Button:
	var tracks := LevelMusic.tracks(host.chapter_key)
	if tracks.is_empty(): return null
	var button := DownloadMusicButton.new(host.controls.LETTER_BUTTON_SIDE)
	button.reduced_motion = bool(host.settings.get("reduced_motion", false))
	button.ask = LevelMusicNotice.tapped
	button.say = host._toast
	button.follow(tracks)
	if button.missing(): return button
	button.free()
	return null

func _add_room_status_chip(card: VBoxContainer, fixed_text: String = "") -> PanelContainer:
	# One pill for the room's status: fixed text when the room snapshot already
	# knows it, otherwise the live presence label.
	var text: Label
	if not fixed_text.is_empty():
		text = host._label(fixed_text, 16)
		text.add_theme_color_override("font_color", MINT)
	elif host._presence_available():
		text = host._presence_badge()
	else:
		return null
	var chip := PanelContainer.new()
	chip.name = "RoomStatusChip"
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override("panel", ControlTheme.padded(ControlTheme.rounded(CHIP_FILL, 14), 14.0, 6.0))
	chip.add_child(text)
	card.add_child(chip)
	return chip

## The turn line chip in place of the room page's line that names whose turn it
## is (WaitingPartnerLine): the friend's turn and the turns left. While the
## player's own saved turn is still on its way the room's count stands on that
## turn, and the friend's is the one after it: in the next stage when that turn
## closes this one.
func _add_turn_line(card: Control) -> void:
	var sending := room_fact("pending", "", {})
	var sent: Dictionary = host.journey.pending().get("body", {}) if sending else {}
	var open: Dictionary = _next_stage_line(sent.checkpoint) if sent.has("checkpoint") else host._open_turns_view(true, -1 if sending else 0)
	var line := card.find_child("WaitingPartnerLine", true, false) as Control
	if open.is_empty() or line == null: return
	var room: Dictionary = host.journey.snapshot()
	var chip := TurnLine.new(24, bool(host.settings.get("reduced_motion", false)))
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.friend_id = host._partner_id(room)
	chip.name_width = 220.0
	chip.show_line(open, host._turn_line_name(room))
	line.visible = false
	line.get_parent().add_child(chip)
	line.get_parent().move_child(chip, line.get_index() + 1)

## The friend's first turn of the stage after the one `closed` ends, {} past the last stage or before open turns.
func _next_stage_line(closed: Dictionary) -> Dictionary:
	if host._open_turns_view().is_empty(): return {}
	var index := int(host.journey.open_turns().get("stage_index", -1)) + 1
	if index <= 0 or index >= host.definition.stages.size(): return {}
	var stage: Dictionary = host.definition.stages[index]
	return TurnLine.view({"turn": 1, "cap": OpenTurns.cap(stage)}, OpenTurnStore.first_slot(stage, closed), true)

## One draw's facts for the room action table: each is read at most once, in
## the order the rows ask for them.
func room_facts() -> Callable:
	return room_fact.bind({})

func room_fact(name: String, state: String, known: Dictionary) -> bool:
	if not known.has(name):
		known[name] = false
		known[name] = _read_room_fact(name, state, known)
	return known[name]

func _read_room_fact(name: String, state: String, known: Dictionary) -> bool:
	match name:
		"online": return host.online_session != null
		"solo": return host.online_session == null
		"hard": return host._hard_on()
		"duel": return host._duel_room()
		"ending": return host.mode == "complete" and host.ending_flow.offered()
		"finale_held": return host.mode == "complete" and host._finale_held()
		"leaderboard": return host.people_flow != null and not Runs.board_key(host.chapter_key).is_empty()
		# A hard run with a saved draft goes on only from it.
		"resume_only": return host._hard_on() and room_fact("draft", state, known)
		"invited": return host.online_session != null and not host.online_session.invitation_code().is_empty()
		"joined": return host.journey.snapshot().get("guest_id") != null
		"share": return host._share_available()
		# A solo draft is checked only on Resume, behind the wait card.
		"draft": return host.journey.has_draft() if host.journey.has_method("has_draft") else not host.journey.draft().is_empty()
		"pending": return host.online_session != null and not host.journey.pending().is_empty()
		"held": return host.online_session != null and bool(host.journey.pending().get("held", false))
		# Turn alerts can be offered and are still off.
		"notifications": return host._notifications_available() and not host.turn_notification_status.call().get("registered", false)
		"alerts": return host._notifications_available()
		# A finished chapter always has its replays; otherwise finished pairs,
		# or solo an archived attempt.
		"watchable": return host.mode == "complete" or not host._pairs().is_empty() or (host.online_session == null and not host.journey.archived_attempts().is_empty())
		"redo": return host._redo_offered()
		"redo_accept": return host.online_session != null and host.online_session.redo_client().can_accept()
		"redo_ask": return host.redo_flow.can_ask()
		"redo_answered": return not host.redo_flow.answer().is_empty()
		"redo_unsettled": return host.redo_flow.unsettled()
		# Play my turn again before the friend has it (solo, after any save), and start over (redo_flow.gd).
		"redo_self": return (host.online_session == null or host._bound_redo()) and host.redo_flow.can_replace()
		"replacing": return host.redo_flow.replacing()
		"start_over_ask": return (host.online_session == null or host._bound_redo()) and host.redo_flow.can_ask_start_over()
		"start_over_answer": return host._bound_redo() and host.redo_flow.can_answer_start_over()
		"start_over_answered": return host._bound_redo() and not host.redo_flow.start_over_line().is_empty()
		"my_turn": return host.journey.my_turn()
		"photo": return not host._recent_photo_receipt().is_empty()
		"safety": return host._safety_available()
		"partner_addable": return host._partner_friend_state() == PartnerFriends.ADDABLE
		"partner_requested": return host._partner_friend_state() == PartnerFriends.REQUESTED
	push_error("Unknown room action fact: " + name)
	return false

## Each RoomActions row's hooks on this screen, by id:
##   run: a plain row's handler; the row's bind and with_receipt give its
##   arguments.
##   widget: builds and wires a widget row. It takes (parent, id, facts, look)
##   and returns the row's button, if any.
##   drawn: told about the row's button once it is drawn.
## Method references, not names (test_room_action_hooks checks each resolves).
## They still call by name, so a subclass's override answers.
func action_hooks() -> Dictionary:
	if not _room_hooks.is_empty(): return _room_hooks
	_room_hooks = {
		"copy_code": {"widget": host._add_invitation_code_row},
		"copy_code_button": {"widget": _add_copy_code_button},
		"share": {"widget": _add_share_row},
		"check_saved": {"run": host._online_refresh},
		"keep_held": {"run": host._keep_held_turn},
		"alerts": {"widget": _add_alerts_status},
		"notify": {"run": host._enable_turn_notifications, "drawn": _track_notify_offer},
		"resume": {"run": host._turn_tap, "drawn": _track_turn_button},
		"record": {"run": host._turn_tap, "drawn": _track_turn_button},
		"replays": {"run": host._play_replays},
		"local_replays": {"run": host._show_local_replays},
		"redo_play": {"run": host._redo_play, "drawn": host._track_redo_play},
		"redo_keep": {"run": host._redo_keep, "drawn": host._track_redo_keep},
		"redo": {"run": host._redo_ask, "drawn": host._track_redo_ask},
		"redo_status": {"widget": host._add_redo_status},
		"redo_retry": {"run": host._open_redo},
		"redo_self": {"run": host._redo_self, "drawn": host._track_redo_self},
		"redo_self_keep": {"run": host._redo_self_keep, "drawn": host._track_redo_self_keep},
		"start_over": {"run": host._start_over_ask, "drawn": host._track_start_over_ask},
		"start_over_status": {"widget": host._add_start_over_status},
		"start_over_agree": {"run": host._start_over_agree, "drawn": host._track_start_over_agree},
		"start_over_keep": {"run": host._start_over_keep, "drawn": host._track_start_over_keep},
		"photo": {"run": host._offer_recent_photo},
		"hard_again": {"run": host._hard_again},
		"ending": {"run": host._watch_ending},
		"go_on": {"run": host._go_on_to_finale},
		"leaderboard": {"run": host._open_leaderboard, "drawn": host._track_leaderboard_button},
		"duel_result": {"run": host._leave},
		"new_room": {"run": host._create_another_room, "drawn": host._track_new_room_button},
		"add_friend": {"run": host._add_partner_friend},
		"friend_requested": {"run": host._partner_friend_requested},
		"safety": {"run": host._open_report},
		"report": {"run": host._open_report},
		"block": {"run": host._open_block},
		"back": {"widget": host._add_card_home},
	}
	return _room_hooks

## A plain table row's handler, with its bound arguments and, for a
## with_receipt row, the receipt it was drawn for.
func action_handler(id: String) -> Callable:
	var row: Dictionary = RoomActions.ACTIONS[id]
	var run: Callable = action_hooks()[id].run.bindv(row.get("bind", []))
	return run.bind(host._recent_photo_receipt()) if row.get("with_receipt", false) else run

## A plain table row as the shared action button or a plain card button, cream
## when its slot's look (or, where the look leaves it, the row) says so.
func _room_action_button(id: String, facts: Callable, cream: bool) -> Button:
	var row: Dictionary = RoomActions.ACTIONS[id]
	var run := action_handler(id)
	if row.has("button"):
		var shared: Button = host._action_button(str(row.button), run, cream)
		shared.text = RoomActions.label(id, facts)
		return shared
	return host._button(RoomActions.label(id, facts), run, cream)

## One slot of a room state, in the table's order and its slot's look.
func add_room_actions(parent: Container, state: String, slot: String, facts: Callable) -> void:
	var look := RoomActions.look(state, slot, is_instance_valid(host._room_ready_panel) and host._room_ready_panel.short_layout)
	for id: String in RoomActions.shown(state, slot, facts): add_room_action(parent, id, facts, look)

## A wide panel's actions under its status: the invitation, a divider, the
## cream rows, the outlined rows, then the last line's rows side by side.
func add_panel_actions(card: VBoxContainer, facts: Callable) -> void:
	var state: String = host._room_state
	if not RoomActions.shown(state, "invite", facts).is_empty(): add_room_actions(RoomPageBuilder.group(card, 8), state, "invite", facts)
	# The divider sets the turn's actions apart (RoomPageBuilder.divide: never around nothing); an invitation that
	# leads the panel's actions (a cream Share) stays one block with the code above it.
	var primary := RoomActions.shown(state, "primary", facts)
	var main_rows := primary.size() + RoomActions.shown(state, "turn", facts).size() + RoomActions.shown(state, "pair", facts).size()
	if main_rows > 0 and (primary.is_empty() or RoomActions.ACTIONS[primary[0]].get("section", "") != "invite"): RoomPageBuilder.divide(card)
	add_room_actions(card, state, "primary", facts)
	add_room_actions(card, state, "turn", facts)
	var line := HBoxContainer.new()
	line.name = "RoomPanelLastLine"
	line.add_theme_constant_override("separation", 10)
	card.add_child(line)
	add_room_actions(line, state, "pair", facts)
	# A page with nothing on its last line keeps no gap for it.
	line.visible = line.get_child_count() > 0
	# A destructive action (Start over) comes last and set apart.
	if not RoomActions.shown(state, "last", facts).is_empty():
		RoomPageBuilder.divide(card)
		add_room_actions(card, state, "last", facts)

## Adds one table row when it applies, drawn in `look` (RoomActions.look), and
## returns its button. A plain row is one button; a widget row is built by its
## widget hook (action_hooks).
func add_room_action(parent: Container, id: String, facts: Callable = Callable(), look: Dictionary = {}) -> Button:
	if not facts.is_valid(): facts = room_facts()
	if not RoomActions.applies(id, facts, host._room_state): return null
	var row: Dictionary = RoomActions.ACTIONS[id]
	var hooks: Dictionary = action_hooks()[id]
	# One white row per state: the first that wants it (RoomActions.lead).
	var cream: bool = RoomActions.wants_primary(id, look) and RoomActions.lead(host._room_state, facts) == id
	if look.has("cream") and not cream: look = look.merged({"cream": false})
	if look.get("heading", false) and row.get("heading", false):
		var divider := HSeparator.new()
		divider.name = "RoomRowDivider"
		parent.add_child(divider)
		var heading: Label = host._label(RoomActions.label(id), 17)
		heading.name = "RoomRowHeading"
		heading.add_theme_color_override("font_color", CREAM)
		parent.add_child(heading)
	var button: Button
	if hooks.has("widget"):
		button = hooks.widget.call(parent, id, facts, look)
	else:
		button = _room_action_button(id, facts, cream)
		parent.add_child(button)
	if button == null: return null
	if look.get("icon_only", false): RoomPageBuilder.icon_button(button, row.icon, button.text, true)
	elif look.get("icon", false): RoomPageBuilder.panel_row_look(button, RoomActions.icon(id), cream)
	if look.get("icon", false) and row.get("alert", false): RoomPageBuilder.alert_outline(button)
	if row.get("danger", false): ControlTheme.danger(button, RoomActions.icon(id))
	elif row.get("quiet", false): ControlTheme.danger_quiet(button, RoomActions.icon(id))
	if look.has("height"): button.custom_minimum_size.y = look.height
	if look.get("fill", false): button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if hooks.has("drawn"): hooks.drawn.call(button)
	return button

## Widget rows (widget hooks): each takes (parent, id, facts, look).

## The narrow card's Copy invitation code button and its result line.
func _add_copy_code_button(parent: Container, id: String, _facts: Callable, _look: Dictionary) -> Button:
	var status := RoomPageBuilder.feedback_label("RelayCopyStatus")
	var button := RoomPageBuilder.panel_button(RoomActions.label(id), false)
	button.name = "CopyInvitationCode"
	button.pressed.connect(host._copy_invitation.bind(status))
	parent.add_child(button)
	parent.add_child(status)
	return button

## Share and its result line, which shows the row's line where the look has lines.
func _add_share_row(parent: Container, id: String, _facts: Callable, look: Dictionary) -> Button:
	var share := RoomPageBuilder.panel_button(RoomActions.label(id), look.get("cream", false))
	parent.add_child(share)
	var lined: bool = look.get("line", false)
	var status: Label = host._label(str(RoomActions.ACTIONS[id].line) if lined else "", 17)
	status.visible = lined
	parent.add_child(status)
	host._wire_share(share, status)
	return share

## Turn alerts' status line ("Turn notifications are on", or a problem). It
## shows only when it has something to say; Notify is its own row.
func _add_alerts_status(parent: Container, _id: String, _facts: Callable, _look: Dictionary) -> Button:
	host.notification_hint = host._label("", 16)
	host.notification_hint.name = "WaitingNotificationHint"
	host.notification_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(host.notification_hint)
	# A change in registration redraws the panel (see update_notification_offer).
	host._waiting_notify_section = true
	host._waiting_notify_offered = not host.turn_notification_status.call().get("registered", false)
	host.update_notification_offer()
	return null

## Drawn hooks: each takes the row's button.

## A tap still waiting keeps its label on the redrawn Play or Resume.
func _track_turn_button(button: Button) -> void:
	host._ready_turn_buttons[str(button.get_meta("action_id"))] = button

func _track_notify_offer(button: Button) -> void:
	host.notification_offer = button
	host.update_notification_offer()
