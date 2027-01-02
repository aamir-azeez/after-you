extends CanvasLayer
## Room hub presentation. Requests are emitted to the app; this screen never
## creates a room, polls a server, or marks activity seen during an open tap.
const UiTokens = preload("res://presentation/ui_tokens.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const UnreadDot = preload("res://presentation/kit/unread_dot.gd")
const Sources = preload("res://services/unread_sources.gd")
const InboxClient = preload("res://services/room_inbox_client.gd")
const ShareCodes = preload("res://services/share_codes.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const WorldPicker = preload("res://presentation/world_picker.gd")
## The room visibility buttons, their words to the server's ids.
const VISIBILITY := {"Friends": "friends", "Invitation only": "invitation_only"}
const WorldPickerConfig = preload("res://presentation/world_picker_config.gd")
const ChapterRegistry = preload("res://services/chapter_registry.gd")
const ThumbnailShelf = preload("res://presentation/chapter_thumbnail_shelf.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const TouchInput = preload("res://presentation/touch_input.gd")
const KeyboardLift = preload("res://presentation/kit/keyboard_lift.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const RoomCardMenu = preload("res://presentation/room_card_menu.gd")
const REMOVE_ICON = preload("res://assets/ui/social/trash.svg")
## The queue row's button that opens its levels again.
const QUEUE_WAIT_ICON = preload("res://assets/ui/social/clock.svg")
const QUEUE_LEVELS_ICON = preload("res://assets/ui/social/pencil-simple.svg")
const MENU_ICON = preload("res://assets/ui/room/dots.svg")
const HIDE_ICON = preload("res://assets/ui/room/eye-off.svg")
const LEAVE_ICON = preload("res://assets/ui/room/door-exit.svg")
const ADD_FRIEND_ICON = preload("res://assets/ui/social/plus.svg")
const REPORT_ICON = preload("res://assets/ui/room/flag.svg")
const REQUESTED_ICON = preload("res://assets/ui/check.svg")
const PHONE_ICON = preload("res://assets/ui/room/phone.svg")
const FOLD_CLOSED_ICON = preload("res://assets/ui/social/chevron-right.svg")
const FOLD_OPEN_ICON = preload("res://assets/ui/social/chevron-down.svg")
const Typed = preload("res://services/typed_values.gd")
const ChatBubble = preload("res://presentation/chat_bubble.gd")
const ChatLines = preload("res://core/physical/chat_lines.gd")
const EndReactions = preload("res://presentation/end_reactions.gd")
const TurnLine = preload("res://presentation/kit/turn_line.gd")
const HardMode = preload("res://services/hard_mode.gd")
const HardModeView = preload("res://presentation/hard_mode_view.gd")
const QueueKit = preload("res://presentation/queue_kit.gd")
const ProfileTap = preload("res://presentation/kit/profile_tap.gd")
const QueuePick = preload("res://presentation/queue_pick.gd")
const WARM := Color("f4d77b")
## Rooms still in play; closing one ends it for both members.
const ACTIVE_STATUSES := InboxClient.IN_PLAY
const CREAM := UiTokens.CREAM
const MUTED := Color("afc6be")
const PANEL := Color("173f39")
## A room card's Open, Continue or Watch replay button width.
const ROOM_ACTION_WIDTH := 96.0
## A room card's picture, its gaps and its button's side padding; narrow (_narrow_cards) each gives the level's name room.
const ROOM_PICTURE := Vector2(112,80)
const ROOM_PICTURE_NARROW := Vector2(84,80)
const ROOM_NAME_SIZE := 22
## The two columns' shares: the rooms list is the narrow one, so the levels panel has room.
const LEFT_RATIO := 1.0
const RIGHT_RATIO := 1.4
## With the match queue on, the rooms column is this wide whether or not a queue is waiting (it no longer
## shares the width), so the levels panel beside it is as wide as it can be and never moves when a queue is
## joined, changes or is left.
## test_queue.gd checks a queue row at its longest words is no wider than this.
const QUEUE_LEFT_MIN := 470.0
## A queue row's picture, and its title's size.
const QUEUE_THUMB := Vector2(112,76)
const QUEUE_TITLE_SIZE := 24
const SURFACE := Color("1b4941")
signal closed
## Taps pass the control they came from, so the app's busy-tap gate can label it.
signal room_open_requested(room: Dictionary, source: Control)
signal host_requested(chapter_key: String, visibility: String, source: Control)
signal chapter_picked(chapter_key: String)
signal visibility_picked(visibility: String)
## The Hard chip changed (services/hard_mode.gd): host a hard room.
signal hard_picked(on: bool)
signal join_code_requested(code: String, source: Control)
signal friends_requested(source: Control)
## "lobby" retries a held create or join request, "redo" reopens the room with
## an unfinished redo request.
signal retry_requested(kind: String)
## "close" ends a room still in play for both members and "leave" drops a room
## the other member closed, both after a confirm step. From a finished room's
## "..." menu, "hide" takes it off this device's list at once, and
## "leave_finished" leaves it on the server after its confirm step.
signal room_remove_requested(room: Dictionary, action: String)
## Show again on a room in the Hidden rooms section.
signal room_show_requested(room: Dictionary)
## "Add friend" picked on a finished room's menu: the room and its partner's id.
signal add_friend_requested(room: Dictionary, partner: String)
signal report_requested(room: Dictionary)
## The room cards were rebuilt (a refresh landed); a tap still waiting moves its
## label onto the new copy of its control (room_action).
signal _read_done(ok: bool)
signal cards_redrawn
## The match queue (public Play with a friend, services/queue_client.gd): Queue with the picked levels,
## a queue row's Levels (to change its levels) and its confirmed Leave.
signal queue_join_requested(levels: Array, control: Control)
signal queue_levels_requested(entry: Dictionary)
## A locked level tapped on the Public side's pick: why it is locked (room_hub_flow.gd toasts it).
signal queue_locked_tapped(reason: String)
## A Full Journey level tapped on either side's pick without the Full Journey: the flow opens the same Full Journey screen as hosting one.
signal full_journey_tapped(chapter_key: String)
## A locked level tapped on the host's picker, with its button (room_hub_flow.gd answers it).
signal locked_chapter_picked(chapter_key: String, opener: Control)
signal queue_leave_requested(entry: Dictionary)

var client: RefCounted
var chapters: Array[Dictionary] = []
var display_name: Callable
## Callable() -> bool: whether Show quick chat is on (the friend's line shows on a row only then).
var quick_chat: Callable
## (display_name is called with the member and its room: a public duel's room names its partner by the duel.)
## (room_id) -> "friend", "ghost" or "": a duel's room shows a small Duel tag beside its title.
var duel_kind: Callable
## () -> the ids of rooms whose turn has not reached the server: their cards say so.
var turns_to_send: Callable
var _unsent_rooms: Array = []
## (room: Dictionary) -> {"state": PartnerFriends state, "partner": id}: whether
## a finished room's menu offers to add its partner as a friend.
var partner_friend: Callable
## (room: Dictionary, open: bool) -> bool: whether the room's other member has an overview (open false), and opens it (open true).
## Unset or false, the names line is only words.
var partner_profile: Callable
## room -> whether a queue match made it (its partner is a stranger, so its menu offers Report).
var stranger_room: Callable
var thumbnail_for: Callable
## ChapterCompletion.chapters() for the friend marks on the chapter picker.
var completion_marks: Dictionary = {}
var _root: Control
var _margin: MarginContainer
var _layout: VBoxContainer
var _body: BoxContainer
var _rooms_column: VBoxContainer
var _right_scroll: ScrollContainer
var _right_column: VBoxContainer
var _rooms_scroll: ScrollContainer
var _rooms_list: VBoxContainer
var _tabs: HBoxContainer
var _notice: Label
var _footer: Label
## Shown while the server has older rooms than the list holds.
var _older_button: Button
var _older_busy := false
var _heading_font: FontVariation
var _chapter_choice: Button
## Hard rooms: shown once the server says it hosts them, for a chapter whose
## hard play is open.
var _hard_available := false
var _hard_states: Dictionary = {}
var _hard_on := false
var _hard_chip: Button
var _hard_note: Label
var _host: Button
var _selected_key := ""
var _picker_page: VBoxContainer
var _picker: WorldPicker
var _join_code: LineEdit
var _join: Button
var _hero: TextureRect
var _hero_title: Label
var _tab_buttons: Dictionary = {}
var _visibility_buttons: Dictionary = {}
var _tab := "Your rooms"
var _visibility := "friends"
var _busy := false
var _compact := false
var _stacked := false
var _visible_rooms: Array[Dictionary] = []
var _message := ""
var _held := ""
var _held_title := ""
var _held_panel: PanelContainer
var _modal: Control
var _removing := false
## The server lets a member leave a finished room (capability room_leave_version).
var _leave_finished := false
## The open "..." menu of a finished room card (room_card_menu.gd), if any.
var _menu: CanvasLayer
## The room whose menu is open.
var _menu_room: Dictionary = {}
## Whether the Hidden rooms section is unfolded; folded each time the hub opens.
var _hidden_open := false
## What the room cards were last drawn from; a refresh that changes nothing
## keeps the same cards, so a finger already on one still taps it.
var _rooms_drawn := 0
## Each drawn room card's Open, Continue or Watch replay button, by room id.
var _room_actions: Dictionary = {}
var _rooms_waiting := false
## The match queue for this mode, set by the flow: while the server has it (queue_friends) the panel gets its
## Public / Host a room switch and the queue rows lead Your rooms; without it everything is as it was.
var queue_on := false
var queue_entries: Array = []
var queue_limit := 5
## The header's Energy meter (presentation/duels/energy_meter.gd, the one the Duels header shows): in a slot at the
## title's right that shows only on the Public side, and only once the flow gave it one (the server charges energy).
var _header: HBoxContainer
var _energy_slot: HBoxContainer
## Whether the energy cost chip shows on Queue (the server charges the sprout when it is joined).
var queue_energy := false
var _public_side := true
var _host_group: VBoxContainer
var _public_group: VBoxContainer
var _switch_row: HBoxContainer
var _switch_buttons: Dictionary = {}
var _queue_picker: Control
var _cards: Control
## The level keys a changed queue starts from, or [] for a new one.
var _queue_changing: Dictionary = {}

func _ready() -> void:
	layer = 60
	set_process(false)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = Theme.new()
	var body_font := FontVariation.new()
	body_font.base_font = preload("res://assets/fonts/nunito.ttf")
	body_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):600.0}
	var heading_font := FontVariation.new()
	heading_font.base_font = preload("res://assets/fonts/fredoka.ttf")
	heading_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):600.0}
	_heading_font = heading_font
	_root.theme.default_font = body_font
	_root.theme.default_font_size = 20
	_root.theme.set_color("font_color","Label",CREAM)
	ThemeRules.install_buttons(_root.theme)
	add_child(_root)
	SafeArea.backdrop(_root)
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_margin)
	_layout = VBoxContainer.new()
	_layout.add_theme_constant_override("separation",14)
	_margin.add_child(_layout)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",14)
	_layout.add_child(header)
	_header = header
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(0,52)
	ThemeRules.danger(back,preload("res://assets/ui/back.svg"))
	back.pressed.connect(func(): closed.emit())
	header.add_child(back)
	var title := Label.new()
	title.text = "Play with a friend"
	title.add_theme_font_override("font",heading_font)
	title.add_theme_font_size_override("font_size",38)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation",10)
	_layout.add_child(_tabs)
	for tab_name: String in ["Your rooms","Friends","Completed"]:
		var tab_button := Button.new()
		tab_button.text = tab_name
		tab_button.custom_minimum_size = Vector2(130,50)
		tab_button.pressed.connect(func(): _select_tab(tab_name))
		_tabs.add_child(tab_button)
		_tab_buttons[tab_name] = tab_button
	_style_tabs()
	# Each column scrolls on its own; the body itself never scrolls.
	_body = BoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation",22)
	_layout.add_child(_body)
	_rooms_column = VBoxContainer.new()
	_rooms_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rooms_column.size_flags_stretch_ratio = LEFT_RATIO
	_rooms_column.add_theme_constant_override("separation",10)
	_body.add_child(_rooms_column)
	_notice = Label.new()
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.add_theme_color_override("font_color",MUTED)
	_rooms_column.add_child(_notice)
	_rooms_scroll = ScrollContainer.new()
	_rooms_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rooms_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rooms_scroll.follow_focus = true
	_rooms_scroll.add_theme_constant_override("scrollbar_v_separation",6)
	ThemeRules.touch_scroll(_rooms_scroll)
	_rooms_column.add_child(_rooms_scroll)
	_rooms_list = VBoxContainer.new()
	_rooms_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Fills the column, so an empty list's art gets the blank space.
	_rooms_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rooms_list.add_theme_constant_override("separation",10)
	_rooms_scroll.add_child(_rooms_list)
	_footer = Label.new()
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer.add_theme_color_override("font_color",Color("f4d77b"))
	_footer.visible = false
	_rooms_column.add_child(_footer)
	_older_button = Button.new()
	_older_button.text = PlayerCopy.HUB_OLDER_ROOMS
	_older_button.visible = false
	ThemeRules.secondary(_older_button)
	_older_button.pressed.connect(_load_older)
	_rooms_column.add_child(_older_button)
	_right_scroll = ScrollContainer.new()
	_right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_scroll.size_flags_stretch_ratio = RIGHT_RATIO
	_right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right_scroll.follow_focus = true
	# Host controls and the chapter picker pass drags to this column too.
	ThemeRules.touch_scroll(_right_scroll)
	_body.add_child(_right_scroll)
	_right_column = VBoxContainer.new()
	_right_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_column.add_theme_constant_override("separation",12)
	_right_scroll.add_child(_right_column)
	_build_host_panel(heading_font)
	SafeArea.watch(self,_layout_safe_area)
	_layout_safe_area()
	_fit_rooms_column()
	_render()

func _build_host_panel(heading_font: FontVariation) -> void:
	_build_held_panel()
	var panel := _panel()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_right_column.add_child(panel)
	# PanelContainer overlaps its children, so stack the host controls in a box.
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Start another journey"
	title.add_theme_font_override("font",heading_font)
	title.add_theme_font_size_override("font_size",28)
	# Play with a friend's switch: Public (the queue) or Host a room (today's panel, unchanged).
	# The title takes the slack, so the switch hugs the panel's right edge; a title that is too long for
	# the panel wraps (it never pushes the switch out of the panel).
	var title_row := HBoxContainer.new()
	title_row.name = "TitleRow"
	title_row.add_theme_constant_override("separation",16)
	box.add_child(title_row)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_row.add_child(title)
	_switch_row = HBoxContainer.new()
	_switch_row.name = "QueueSwitch"
	_switch_row.visible = false
	_switch_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_switch_row.add_theme_constant_override("separation",0)
	title_row.add_child(_switch_row)
	for side: String in ["Public","Host"]:
		var tab := Button.new()
		tab.name = "Switch_" + side
		tab.text = PlayerCopy.QUEUE_PUBLIC if side == "Public" else PlayerCopy.QUEUE_HOST
		tab.custom_minimum_size = Vector2(0,44)
		tab.add_theme_font_size_override("font_size",18)
		tab.pressed.connect(func():
			if side == "Host": _queue_changing = {}
			set_public_side(side == "Public"))
		_switch_row.add_child(tab)
		_switch_buttons[side] = tab
	_public_group = VBoxContainer.new()
	_public_group.name = "PublicSide"
	_public_group.add_theme_constant_override("separation",10)
	_public_group.visible = false
	box.add_child(_public_group)
	# Everything under the title is today's host panel, in one group the switch can hide.
	_host_group = VBoxContainer.new()
	_host_group.name = "HostSide"
	_host_group.add_theme_constant_override("separation",10)
	box.add_child(_host_group)
	box = _host_group
	# The picker's square dark frame shows until the picture arrives. The
	# picture inside sets the height, so _fit_hero can still shrink it.
	var hero_frame := ChapterArt.picture_frame(Vector2.ZERO,0)
	hero_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero = hero_frame.get_child(0) as TextureRect
	_hero.custom_minimum_size = Vector2(0,150)
	# Keep the chapter picture at a steady 2.4:1 so the whole island arrangement
	# stays visible instead of a thin, cropped strip of scenery.
	_hero.resized.connect(_fit_hero)
	_right_scroll.resized.connect(_fit_hero)
	box.add_child(hero_frame)
	_hero_title = Label.new()
	_hero_title.add_theme_font_override("font",heading_font)
	_hero_title.add_theme_font_size_override("font_size",24)
	_hero_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# The chapter button right below already names the selection.
	_hero_title.visible = false
	box.add_child(_hero_title)
	# Opens the same chapter picker as Play Solo, as a page over the hub.
	_chapter_choice = ChapterArt.chooser("")
	_chapter_choice.pressed.connect(open_chapter_picker)
	box.add_child(_chapter_choice)
	var visibility_row := HBoxContainer.new()
	visibility_row.add_theme_constant_override("separation",8)
	box.add_child(visibility_row)
	for option: String in VISIBILITY:
		var button := Button.new()
		button.text = option
		button.custom_minimum_size = Vector2(0,50)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func(): _set_visibility(option))
		visibility_row.add_child(button)
		_visibility_buttons[option] = button
	_style_visibility()
	var hard_row := HBoxContainer.new()
	hard_row.name = "HardRow"
	hard_row.add_theme_constant_override("separation",12)
	box.add_child(hard_row)
	_hard_chip = HardModeView.chip(_hard_on)
	_hard_chip.toggled.connect(func(on: bool):
		_hard_on = on
		_update_hard()
		hard_picked.emit(on))
	hard_row.add_child(_hard_chip)
	_hard_note = Label.new()
	_hard_note.name = "HardNote"
	_hard_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hard_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hard_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hard_note.add_theme_color_override("font_color",MUTED)
	hard_row.add_child(_hard_note)
	_host = Button.new()
	_host.name = "HostRoom"
	_host.text = "Host a room"
	_host.custom_minimum_size.y = 54
	_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_host.pressed.connect(_request_host)
	box.add_child(_host)
	_update_hero()
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation",8)
	_right_column.add_child(join_row)
	_join_code = LineEdit.new()
	_join_code.placeholder_text = "Invitation code"
	_join_code.max_length = ShareCodes.MAX_INPUT
	for field_state: String in ["normal","focus"]:
		var field_style := ThemeRules.padded(ThemeRules.rounded(Color("112c29"),12,Color("a6d9c4") if field_state == "focus" else Color("466e63")),16.0,10.0)
		_join_code.add_theme_stylebox_override(field_state,field_style)
	_join_code.custom_minimum_size.y = 50
	KeyboardLift.attach(_join_code)
	_join_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_row.add_child(_join_code)
	_join = Button.new()
	_join.text = "Join"
	_join.custom_minimum_size = Vector2(96,50)
	_secondary(_join)
	_join.pressed.connect(func():
		# The receiver parses room-<code>, legacy and link input; friend IDs are case-sensitive.
		var code := _join_code.text.strip_edges()
		if not code.is_empty(): join_code_requested.emit(code, _join)
	)
	join_row.add_child(_join)
	_join_code.text_changed.connect(func(_text: String): _update_join())
	_update_join()

func _build_held_panel() -> void:
	_held_panel = _panel()
	_held_panel.name = "HeldRequest"
	_held_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	_right_column.add_child(_held_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",10)
	_held_panel.add_child(box)
	var text := Label.new()
	text.name = "HeldText"
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_color_override("font_color",MUTED)
	box.add_child(text)
	var retry := Button.new()
	retry.name = "RetryHeld"
	retry.custom_minimum_size.y = 52
	retry.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	retry.pressed.connect(func(): if not _held.is_empty(): retry_requested.emit(_held))
	box.add_child(retry)
	_update_held()

## Shows the retry for a held request; an empty kind hides it. A redo request names its room
## (`title`) and only offers to open it: it holds no other room.
func set_held_request(kind: String, title: String = "") -> void:
	_held = kind if kind in ["lobby","redo"] else ""
	_held_title = title
	_update_held()

func _update_held() -> void:
	if not is_instance_valid(_held_panel): return
	_held_panel.visible = not _held.is_empty()
	var retry := _held_panel.find_child("RetryHeld",true,false) as Button
	(_held_panel.find_child("HeldText",true,false) as Label).text = "Complete the saved request before entering another room." if _held == "lobby" else PlayerCopy.REDO_HELD_NOTE % _held_title
	retry.text = "Retry saved create / join request" if _held == "lobby" else PlayerCopy.REDO_HELD_OPEN
	retry.tooltip_text = retry.text

## The match queue state from the flow: whether the server has it, this player's waiting and paused queues,
## and whether Queue wears the sprout chip. Redraws the panel's side and the rows.
func set_queue(on: bool, entries: Array, limit: int, energy: bool = false) -> void:
	var changed := on != queue_on or entries != queue_entries or limit != queue_limit or energy != queue_energy
	queue_on = on
	queue_entries = entries
	queue_limit = limit
	queue_energy = energy
	if not is_instance_valid(_switch_row): return
	_switch_row.visible = on
	_fit_rooms_column()
	if not changed: return
	_apply_side()
	_render()

func has_energy_meter() -> bool:
	return is_instance_valid(_energy_slot)

## The Energy meter for the header's right (the flow makes it with energy_meter.gd), or null while the server charges none.
## Set again on every queue redraw; the same meter stays.
func set_energy_meter(meter: Control) -> void:
	if meter == null:
		if is_instance_valid(_energy_slot): _energy_slot.queue_free()
		_energy_slot = null
		return
	if has_energy_meter() or not is_instance_valid(_header):
		meter.free()
		return
	_energy_slot = HBoxContainer.new()
	_energy_slot.name = "EnergySlot"
	_energy_slot.visible = public_side()
	_energy_slot.add_child(meter)
	_header.add_child(_energy_slot)

## Public (the queue) or Host a room (today's panel). Public is the default.
func set_public_side(public: bool) -> void:
	_public_side = public
	_apply_side()

func public_side() -> bool:
	return queue_on and _public_side

func _apply_side() -> void:
	if not is_instance_valid(_host_group): return
	var public := public_side()
	_host_group.visible = not public
	_public_group.visible = public
	if is_instance_valid(_energy_slot): _energy_slot.visible = public
	for side: String in _switch_buttons:
		var picked: bool = (side == "Public") == public
		var tab: Button = _switch_buttons[side]
		ThemeRules.selected_tab(tab) if picked else ThemeRules.outlined_tab(tab)
	if public: _fill_public()

## The Public side: the level pick inline (every level, locked ones grey) and Queue with the sprout chip.
func _fill_public() -> void:
	if not is_instance_valid(_public_group): return
	for child: Node in _public_group.get_children():
		_public_group.remove_child(child)
		child.queue_free()
	_queue_picker = null
	var offered: Array = []
	var open: Array = []
	for chapter: Dictionary in chapters:
		offered.append(str(chapter.get("key","")))
		# Locked also covers a Full Journey chapter without it: its queue is for players who all hold it (a friend's private room stays open to join).
		if str(chapter.get("unlock_reason","")).is_empty() and not bool(chapter.get("locked",false)): open.append(str(chapter.get("key","")))
	var items := QueuePick.entries(offered,open,func(key: String) -> String: return str(chapters[_chapter_index(key)].get("title",key)))
	var setup := QueuePick.config(items,QueuePick.start_picked(offered,open,_queue_changing.get("levels",[])),func(keys: Array) -> void: queue_join_requested.emit(keys,_queue_picker.multi.queue_button),func() -> void: pass)
	setup.title = PlayerCopy.QUEUE_PICK_FRIEND_TITLE
	setup.locked_tap = func(key: String) -> void:
		var reason := _queue_lock_reason(key)
		if reason == PlayerCopy.CHAPTER_LOCKED_FULL_JOURNEY: full_journey_tapped.emit(key)
		else: queue_locked_tapped.emit(reason)
	setup.inline = true
	setup.android_back = false
	setup.energy_cost = queue_energy
	setup.button_text_override = PlayerCopy.QUEUE_SAVE if not _queue_changing.is_empty() else ""
	_queue_picker = WorldPicker.new(setup)
	_public_group.add_child(_queue_picker)

## Why a locked level cannot be queued: its own unlock reason, else the Full Journey line.
func _queue_lock_reason(key: String) -> String:
	var reason := _unlock_reason(key)
	return reason if not reason.is_empty() else PlayerCopy.CHAPTER_LOCKED_FULL_JOURNEY

## A queue row's Levels: the Public side opens with that queue's levels picked, and Save levels replaces it.
func change_queue(entry: Dictionary) -> void:
	_queue_changing = entry
	set_public_side(true)
	_fill_public()

## The Public side's picker, or null.
func queue_picker() -> Control:
	return _queue_picker

## The change is over (saved, or a join went): the side starts from every open level again.
func finish_queue_change() -> void:
	_queue_changing = {}
	if public_side(): _fill_public()

## A message above the room list, kept until the hub closes, a new one
## replaces it or the next tap starts (room_hub_flow.gd _tap).
func show_notice(text: String) -> void:
	_message = text
	_render()

## Android Back and Escape with nothing open over the hub (presentation/back_layers.gd).
func go_back() -> void:
	closed.emit()

## True while the app closes or removes a room; the remove buttons wait.
func set_removing(value: bool) -> void:
	_removing = value
	_render()

## Whether a finished room's menu offers Leave room as well as Hide.
func set_leave_finished(value: bool) -> void:
	if value == _leave_finished: return
	_leave_finished = value
	_render()

func _update_join() -> void:
	if is_instance_valid(_join) and is_instance_valid(_join_code): _join.disabled = _join_code.text.strip_edges().is_empty()

func _secondary(button: Button) -> void:
	ThemeRules.secondary(button)
	button.add_theme_stylebox_override("disabled",ThemeRules.padded(ThemeRules.rounded(Color("203f39"),14,Color("54766a"))))
	button.add_theme_color_override("font_disabled_color",Color("9aaaa3"))

func _fit_hero() -> void:
	# Shortened only when the host column would not otherwise fit its height.
	if not is_instance_valid(_hero) or not is_instance_valid(_right_scroll): return
	var target := roundf(_hero.size.x / 2.4)
	if _right_scroll.size.y > 0.0:
		var others := _right_column.get_combined_minimum_size().y - _hero.custom_minimum_size.y
		target = minf(target,_right_scroll.size.y - others)
	_hero.custom_minimum_size.y = clampf(target,110.0,220.0)

## With the queue on the rooms column is QUEUE_LEFT_MIN wide and the levels panel takes the rest (a narrow
## window shares the width as before, never below that); stacked on a phone it is full width as always.
func _fit_rooms_column() -> void:
	if not is_instance_valid(_rooms_column): return
	var fixed := queue_on and not _stacked
	_rooms_column.custom_minimum_size.x = QUEUE_LEFT_MIN if fixed else 0.0
	_rooms_column.size_flags_horizontal = Control.SIZE_FILL if fixed and not _compact else Control.SIZE_EXPAND_FILL
	# A room card wider than the column scrolls sideways inside it; it never widens the column and moves the levels panel.
	_rooms_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if fixed else ScrollContainer.SCROLL_MODE_DISABLED

func _layout_safe_area() -> void:
	if not is_instance_valid(_margin): return
	var rect := get_viewport().get_visible_rect()
	var safe := SafeArea.rect(get_viewport())
	var compact := safe.size.x < 1050
	var stacked := safe.size.x < 820
	var narrow := _narrow_cards()
	_compact = compact
	_stacked = stacked
	if is_instance_valid(_rooms_list) and narrow != _narrow_cards(): _render.call_deferred()
	_body.vertical = stacked
	_body.add_theme_constant_override("separation",12 if compact else 22)
	_fit_rooms_column()
	var side := SafeArea.centred(safe.size.x,1480,18)
	# The hub keeps a phone's height on a tall screen; the chapter picker
	# shares this margin and keeps the full height for more rows.
	var picking := is_instance_valid(_picker_page) and _picker_page.visible
	var tall := 12 if picking else SafeArea.centred(safe.size.y,SafeArea.PAGE_HEIGHT,12)
	SafeArea.pad(_margin,rect,safe,side,tall,side,tall)

func set_chapters(value: Array[Dictionary]) -> void:
	chapters = value.duplicate(true)
	# Keep the current choice while it is still offered and open; otherwise
	# the first open chapter (First Steps is always open).
	if _chapter_index(_selected_key) < 0 or not _unlock_reason(_selected_key).is_empty():
		_selected_key = str(chapters[0].get("key","")) if not chapters.is_empty() else ""
		for chapter: Dictionary in chapters:
			if str(chapter.get("unlock_reason","")).is_empty():
				_selected_key = str(chapter.get("key",""))
				break
	_update_hero()
	if is_instance_valid(_picker) and _picker_page.visible: _picker.set_entries(chapters)

## The player's last choice, kept by Main across hub rebuilds. Call before
## set_chapters; a chapter no longer offered, or not open, falls back to the
## first open one.
func restore_choice(key: String, visibility: String) -> void:
	_selected_key = key
	_visibility = "invitation_only" if visibility == "invitation_only" else "friends"

## The selected chapter's key; Host a room hosts this chapter.
func selected_key() -> String:
	return _selected_key

## Where a card goes to be seen over the hub: the hub is a layer above the app's overlay, which is hidden under it.
func card_parent(theme: Theme) -> Control:
	if not is_instance_valid(_cards):
		_cards = Control.new()
		_cards.name = "HubCards"
		_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cards.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_cards.theme = theme
		add_child(_cards)
	return _cards

## Shows the world picker in place of the hub, at the current choice.
func open_chapter_picker() -> void:
	if chapters.is_empty() or not is_instance_valid(_margin): return
	if not is_instance_valid(_picker_page): _build_picker_page()
	_layout.visible = false
	_picker_page.visible = true
	_layout_safe_area()
	_fill_picker()

## Returns to the hub without changing the choice.
func close_chapter_picker() -> void:
	if not is_instance_valid(_picker_page) or not _picker_page.visible: return
	var focus := get_viewport().gui_get_focus_owner()
	_picker_page.visible = false
	_layout.visible = true
	_layout_safe_area()
	if focus != null and _picker_page.is_ancestor_of(focus): _chapter_choice.grab_focus()

func _build_picker_page() -> void:
	_picker_page = VBoxContainer.new()
	_picker_page.name = "ChapterPickerPage"
	_picker_page.visible = false
	_margin.add_child(_picker_page)

## The picker is drawn fresh each time it opens, at the current choice.
func _fill_picker() -> void:
	if is_instance_valid(_picker):
		_picker_page.remove_child(_picker)
		_picker.queue_free()
	var config := WorldPickerConfig.new()
	config.mode = WorldPickerConfig.FRIEND
	config.entries = chapters
	config.marks = completion_marks
	config.play = _choose_chapter
	config.back = close_chapter_picker
	config.hard = HardMode.TOGETHER if _hard_available else ""
	config.hard_states = _hard_states
	config.start = WorldPicker.FLORA
	config.open_key = _selected_key
	config.direct = true
	config.embedded = true
	_picker = WorldPicker.new(config)
	_picker.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker_page.add_child(_picker)

func _choose_chapter(key: String) -> void:
	if _chapter_index(key) < 0: return
	# A locked chapter is never chosen.
	if not _unlock_reason(key).is_empty() or bool(chapters[_chapter_index(key)].get("locked", false)):
		locked_chapter_picked.emit(key, _picker.opener_for(key) if is_instance_valid(_picker) else null)
		return
	_selected_key = key
	_update_hero()
	chapter_picked.emit(key)
	close_chapter_picker()

## Why `key` cannot be hosted yet (services/chapter_unlocks.gd), "" when it can.
func _unlock_reason(key: String) -> String:
	var index := _chapter_index(key)
	return str(chapters[index].get("unlock_reason","")) if index >= 0 else ""

func _chapter_index(key: String) -> int:
	for index in range(chapters.size()):
		if str(chapters[index].get("key","")) == key: return index
	return -1

## True while a rooms read is out.
func refreshing() -> bool:
	return _busy

## Reads the rooms and says whether it worked; a read already out is awaited, not skipped.
func refresh() -> bool:
	if client == null: return false
	if _busy: return await _read_done
	_busy = true
	var ok: bool = await client.refresh()
	_busy = false
	_render()
	_read_done.emit(ok)
	return ok

## Caller invokes this after the selected room reports successful render.
func confirm_room_rendered(api_version: int, room_id: String) -> bool:
	if client == null: return false
	var confirmed: bool = client.confirm_room_rendered(api_version,room_id)
	if confirmed: _render()
	return confirmed

func _select_tab(value: String) -> void:
	_tab = value
	_style_tabs()
	_render()
	if value == "Friends": friends_requested.emit(_tab_buttons.get(value))

func _style_tabs() -> void:
	for tab_name: Variant in _tab_buttons:
		var button: Button = _tab_buttons[tab_name]
		_clear_button_style(button)
		if tab_name == _tab: ThemeRules.selected_tab(button)
		else: ThemeRules.outlined_tab(button)

func _style_visibility() -> void:
	for option: Variant in _visibility_buttons:
		var button: Button = _visibility_buttons[option]
		var selected: bool = _visibility == VISIBILITY[option]
		_clear_button_style(button)
		if selected: ThemeRules.selected_tab(button)
		else: ThemeRules.secondary(button)

func _clear_button_style(button: Button) -> void:
	for state: String in ["normal","hover","pressed","hover_pressed","disabled"]:
		button.remove_theme_stylebox_override(state)
	for key: String in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color","font_disabled_color","icon_normal_color","icon_disabled_color"]:
		button.remove_theme_color_override(key)

func _update_hero() -> void:
	if not is_instance_valid(_hero) or chapters.is_empty() or not is_instance_valid(_chapter_choice): return
	var chapter: Dictionary = chapters[maxi(0,_chapter_index(_selected_key))]
	_hero_title.text = str(chapter.get("title",chapter.get("key","Chapter")))
	_chapter_choice.text = _hero_title.text
	_show_hero_picture(_thumbnail(str(chapter.get("key",""))))
	if is_instance_valid(_host):
		_update_hard()

## available: the server hosts hard rooms; states: HardMode.states(); on:
## the chip as last chosen.
func set_hard(available: bool, states: Dictionary, on: bool) -> void:
	_hard_available = available
	_hard_states = states.duplicate(true)
	_hard_on = on
	_update_hard()
	if is_instance_valid(_picker):
		_picker.config.hard = HardMode.TOGETHER if available else ""
		_picker.refresh_hard(_hard_states)

## Whether Host a room hosts a hard room now.
func hard_selected() -> bool:
	return _hard_on and _hard_allowed(_selected_key)

func _hard_allowed(key: String) -> bool:
	return _hard_available and _hard_states.get(key) is Dictionary and str(_hard_states[key].get(HardMode.TOGETHER, HardMode.LOCKED)) != HardMode.LOCKED

func _update_hard() -> void:
	if not is_instance_valid(_hard_chip): return
	var row := _hard_chip.get_parent() as Control
	var offered := _hard_available and _hard_states.has(_selected_key)
	row.visible = offered
	if not offered: return
	var allowed := _hard_allowed(_selected_key)
	_hard_chip.disabled = not allowed
	HardModeView.set_chip(_hard_chip, _hard_on and allowed)
	_hard_note.text = PlayerCopy.HARD_LOCKED_NOTE if not allowed else PlayerCopy.HARD_HOST_NOTE_ON if _hard_on else PlayerCopy.HARD_HOST_NOTE_OFF
	_hard_note.visible = not _hard_note.text.is_empty()

## What the cards say changed on this phone alone (a turn sent, or found waiting).
func redraw_rooms() -> void:
	_render()

func _render() -> void:
	if not is_instance_valid(_rooms_list): return
	var state: Dictionary = client.view() if client != null else {"rooms":[],"stale":true,"error":"Rooms unavailable"}
	var rooms: Array = state.get("rooms",[])
	var listed := _listed(rooms)
	var filtered: Array[Dictionary] = []
	for value: Variant in listed:
		if not value is Dictionary: continue
		var completed: bool = value.get("status") == "completed"
		if (_tab == "Completed" and completed) or (_tab == "Your rooms" and not completed): filtered.append(value)
	_visible_rooms = filtered
	_unsent_rooms = turns_to_send.call() if turns_to_send.is_valid() else []
	# Only a list that has really loaded is "empty"; before the first fetch it
	# is loading. Offline, or showing saved rooms, the notice above says so.
	var list_status := "ready" if client != null and not state.get("stale",true) else "offline" if not str(state.get("error","")).is_empty() or not rooms.is_empty() else "loading"
	_draw_room_cards(filtered,list_status)
	# A tap's reason sits above the list's own state line, never in place of it.
	# The server's own reason (a wait, an update, a lost sign-in) is shown, with the saved rooms named beside it.
	var list_state := "\n".join([str(state.get("error","")),"Displaying saved rooms when offline" if not rooms.is_empty() else ""].filter(func(line: String) -> bool: return not line.is_empty())) if state.get("stale",true) else ""
	_notice.text = "\n".join([_message, list_state].filter(func(line: String) -> bool: return not line.is_empty()))
	_notice.visible = not _notice.text.is_empty()
	_right_column.visible = true
	var active_count := 0
	for value: Variant in listed:
		if value is Dictionary and value.get("status") != "completed": active_count += 1
	_tab_buttons["Your rooms"].text = "Your rooms · %d" % active_count
	_update_footer(listed)
	_older_button.visible = client != null and client.has_method("has_older") and client.has_older()

## Asks for the next older page of rooms. The tap answers at once; a refusal says why above the list.
func _load_older() -> void:
	if _older_busy or client == null or not client.has_method("load_older"): return
	_older_busy = true
	_message = ""
	_older_button.text = PlayerCopy.HUB_OLDER_LOADING
	_older_button.disabled = true
	var ok: bool = await client.load_older()
	_older_busy = false
	if not is_instance_valid(_older_button): return
	_older_button.text = PlayerCopy.HUB_OLDER_ROOMS
	_older_button.disabled = false
	if not ok: _message = str(client.last_error) if not str(client.last_error).is_empty() else PlayerCopy.ROOMS_API_7795AD99E31E
	_render()

## Rebuilds the cards only when what they show has changed, and never while a
## finger is down on one: freeing that button would drop the tap. A rebuild
## held back that way runs on the first frame after the release.
func _draw_room_cards(filtered: Array[Dictionary], list_status: String) -> void:
	var drawn := _room_cards_key(filtered,list_status)
	if drawn == _rooms_drawn and _rooms_list.get_child_count() > 0:
		_rooms_waiting = false
		return
	if TouchInput.press_held(_rooms_list):
		_rooms_waiting = true
		set_process(true)
		return
	# An open "..." menu holds the cards like a finger does: freeing its button
	# would close it under the player, and the next tap would land on a card.
	# The menu's closed signal draws them once it is gone.
	if room_menu() != null:
		_rooms_waiting = false
		return
	_rooms_waiting = false
	_rooms_drawn = drawn
	_room_actions.clear()
	for child: Node in _rooms_list.get_children():
		_rooms_list.remove_child(child)
		child.queue_free()
	if _tab == "Friends":
		var explainer := Label.new()
		explainer.text = "Visit friends and their rooms."
		explainer.add_theme_color_override("font_color",MUTED)
		_rooms_list.add_child(explainer)
		var open := Button.new()
		open.text = "Open friends"
		open.custom_minimum_size.y = 52
		open.pressed.connect(func(): friends_requested.emit(open))
		_rooms_list.add_child(open)
	elif filtered.is_empty() and not _queue_rows() and not (_tab == "Completed" and not _hidden_rooms().is_empty()):
		# Hidden finished rooms mean something is finished: their section, added
		# below, is the list then, without art saying there is nothing.
		var completed := _tab == "Completed"
		var ready := list_status == "ready"
		var title := (PlayerCopy.EMPTY_COMPLETED_TITLE if completed else PlayerCopy.EMPTY_ROOMS_TITLE) if ready else ""
		var text := (PlayerCopy.EMPTY_COMPLETED_TEXT if completed else PlayerCopy.EMPTY_ROOMS_TEXT) if ready else PlayerCopy.EMPTY_ROOMS_LOADING if list_status == "loading" else ""
		ThemeRules.empty_state(_rooms_list,"rooms_completed" if completed else "rooms",title,text)
	else:
		for room: Dictionary in filtered: _add_room_card(room)
	if _queue_rows(): _add_queue_rows()
	if _tab == "Completed": _add_hidden_section(_hidden_rooms())
	cards_redrawn.emit()

## The drawn card's action button for a room, or null.
func room_action(room_id: String) -> Button:
	var found: Variant = _room_actions.get(room_id)
	return found if is_instance_valid(found) else null

func _room_cards_key(filtered: Array[Dictionary], list_status: String) -> int:
	var parts: Array = [_tab, _removing, client == null, list_status, queue_on, queue_entries]
	for room: Dictionary in filtered:
		var names: Array[String] = []
		for member: Variant in room.get("member_ids",[]):
			names.append(_member_shown(str(member), room))
		parts.append([room, Sources.room_news(client, room), _removal(room), _menu_ids(room), names, room.get("room_id") in _unsent_rooms])
	if _tab == "Completed": parts.append([_hidden_open, _hidden_rooms().map(func(room: Dictionary) -> Array: return [room, _friend(room)])])
	return hash(parts)

func _process(_delta: float) -> void:
	if not _rooms_waiting:
		set_process(false)
	elif not TouchInput.press_held(_rooms_list):
		_render()

func _update_footer(rooms: Array) -> void:
	if not is_instance_valid(_footer): return
	var unread_count := 0
	var active_unread := false
	var completed_unread := false
	# The footer counts every unread room; each tab's dot shows where they are.
	for value: Variant in rooms:
		if not value is Dictionary or not Sources.room_news(client, value): continue
		unread_count += 1
		if value.get("status") == "completed": completed_unread = true
		else: active_unread = true
	_set_tab_dot("Your rooms",active_unread)
	_set_tab_dot("Completed",completed_unread)
	if unread_count <= 0:
		_footer.visible = false
		return
	# Mirrors the concept footer, e.g. "2 rooms have new activity".
	_footer.text = "%d %s %s new activity" % [unread_count,"room" if unread_count == 1 else "rooms","has" if unread_count == 1 else "have"]
	_footer.visible = true

func _set_tab_dot(tab_name: String, shown: bool) -> void:
	var button: Button = _tab_buttons.get(tab_name)
	if not is_instance_valid(button): return
	UnreadDot.show_on(button,shown)

func _add_room_card(room: Dictionary) -> void:
	var card := _panel()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	_rooms_list.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	card.add_child(row)
	var narrow := _narrow_cards()
	var picture := _room_picture(str(room.chapter_key),ROOM_PICTURE_NARROW if narrow else ROOM_PICTURE)
	if picture != null: row.add_child(picture)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	details.add_theme_constant_override("separation",4)
	row.add_child(details)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation",8 if narrow else 10)
	details.add_child(title_row)
	# The tags and the unread dot: beside the level's name, or in a narrow card beside the friend's, under it.
	var tag_row := title_row
	if narrow:
		tag_row = HBoxContainer.new()
		tag_row.add_theme_constant_override("separation",8)
	var heading := Label.new()
	heading.text = str(room.get("chapter_title","A journey"))
	if _heading_font != null: heading.add_theme_font_override("font",_heading_font)
	heading.add_theme_font_size_override("font_size",ROOM_NAME_SIZE)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Its longest word always fits, so a name wraps between words and never inside one.
	for word: String in heading.text.split(" "): heading.custom_minimum_size.x = maxf(heading.custom_minimum_size.x,_name_width(heading,word))
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_row.add_child(heading)
	if bool(room.get("hard", false)):
		if narrow: tag_row.add_child(_hard_tag())
		else: _name_then_hard_tag(title_row, heading)
	if duel_kind.is_valid() and not str(duel_kind.call(str(room.get("room_id", "")))).is_empty(): tag_row.add_child(_duel_tag())
	# The unread dot stays inside the details column so every action lines up.
	if Sources.room_news(client, room):
		var unread_dot := UnreadDot.make()
		unread_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tag_row.add_child(unread_dot)
	var meta: Array[String] = []
	var names: Array[String] = []
	for member: String in room.get("member_ids",[]):
		# The display-name hook returns an empty string for the local player.
		# Without the hook nobody is named, so a raw player id never shows.
		var shown := _member_shown(member, room)
		if not shown.is_empty(): names.append(shown)
	if not names.is_empty(): meta.append(" · ".join(names))
	var part := _part_line(room)
	if not part.is_empty(): meta.append(part)
	var meta_label := Label.new()
	meta_label.text = " · ".join(meta)
	meta_label.add_theme_color_override("font_color",MUTED)
	meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta_label.visible = not meta.is_empty()
	var who: Control = meta_label
	if not names.is_empty() and partner_profile.is_valid() and bool(partner_profile.call(room, false)):
		who = ProfileTap.over(meta_label, "RoomPartner", func() -> void: partner_profile.call(room.duplicate(true), true))
	if narrow:
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tag_row.add_child(who)
		tag_row.move_child(who,0)
		tag_row.visible = tag_row.get_child_count() > 1 or meta_label.visible
		details.add_child(tag_row)
	else:
		details.add_child(who)
	var status := str(room.get("status","unavailable"))
	details.add_child(_status_line(room, "not_sent" if room.get("room_id") in _unsent_rooms else status))
	var action := Button.new()
	action.text = "Watch replay" if status == "completed" else "Continue" if status == "your_turn" else "Open"
	action.custom_minimum_size = Vector2(ROOM_ACTION_WIDTH,50)
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	action.mouse_filter = Control.MOUSE_FILTER_PASS
	action.disabled = status in ["unavailable","offline","closed"]
	# Your turn is the dominant call to action, so it keeps the cream primary
	# fill; every other room offers an outlined secondary Open/Watch.
	if status != "your_turn": _secondary(action)
	action.pressed.connect(func(): room_open_requested.emit(room.duplicate(true), action))
	_room_actions[str(room.get("room_id",""))] = action
	# The buttons sit in the card's top row, level with the level name, so the status line under it has the card's width.
	title_row.add_child(action)
	if narrow: _side_padding(action,8 if status == "completed" else 14)
	if status == "completed":
		title_row.add_child(_menu_button(room,action))
		return
	var removal := _removal(room)
	if removal.is_empty(): return
	var remove := _trash_button(_removal_label(removal))
	remove.disabled = _removing
	remove.pressed.connect(func(): _ask_remove(room.duplicate(true),removal,remove))
	title_row.add_child(remove)

## Whether room cards stand in a narrow column now: beside the queue's levels, or on a small screen's half.
func _narrow_cards() -> bool:
	return (queue_on or _compact) and not _stacked

## How wide `words` are as a room card's name.
func _name_width(heading: Label, words: String) -> float:
	var font: Font = _heading_font if _heading_font != null else heading.get_theme_font("font")
	return ceilf(font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,ROOM_NAME_SIZE).x) + 2.0

## `button` with `pixels` at its left and right in every state.
func _side_padding(button: Button, pixels: float) -> void:
	for state: String in ["normal","hover","pressed","disabled","focus"]:
		if not button.has_theme_stylebox(state): continue
		var style := button.get_theme_stylebox(state).duplicate() as StyleBox
		style.content_margin_left = pixels
		style.content_margin_right = pixels
		button.add_theme_stylebox_override(state,style)

## Whether the queue rows lead Your rooms now.
func _queue_rows() -> bool:
	return queue_on and _tab == "Your rooms" and not queue_entries.is_empty()

## The square trash button of a room row and a queue row: the secondary look with its icon kept large.
func _trash_button(tooltip: String) -> Button:
	var remove := _square_button(REMOVE_ICON,tooltip)
	remove.name = "RemoveRoom"
	return remove

## A 50px square secondary button with only an icon (the name is its tooltip and screen-reader name).
func _square_button(icon: Texture2D, tooltip: String) -> Button:
	var remove := Button.new()
	remove.icon = icon
	remove.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	remove.expand_icon = true
	remove.add_theme_constant_override("icon_max_width",22)
	remove.custom_minimum_size = Vector2(50,50)
	remove.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	remove.mouse_filter = Control.MOUSE_FILTER_PASS
	remove.tooltip_text = tooltip
	remove.accessibility_name = tooltip
	_secondary(remove)
	# Text padding would shrink the icon to a speck inside a 50px target.
	for state: String in ["normal","hover","pressed","disabled","focus"]:
		if not remove.has_theme_stylebox(state): continue
		var style := remove.get_theme_stylebox(state).duplicate() as StyleBox
		for edge: String in ["left","top","right","bottom"]: style.set("content_margin_"+edge,12)
		remove.add_theme_stylebox_override(state,style)
	return remove

## A queue in Your rooms, in the room rows' own shape: the levels' collage, "Waiting for a match" with its Public
## tag, the levels chip and the shortest wait, then Levels (the pick again) and the trash (Leave, after a confirm).
func _add_queue_rows() -> void:
	var index := 0
	for entry: Dictionary in queue_entries:
		_rooms_list.move_child(_add_queue_row(entry),index)
		index += 1

func _add_queue_row(entry: Dictionary) -> PanelContainer:
	var card := _panel()
	card.name = "Queue_" + str(entry.entry_id).left(8)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	_rooms_list.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	card.add_child(row)
	var collage := QueueKit.collage(entry.levels,QUEUE_THUMB,10)
	collage.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(collage)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	details.add_theme_constant_override("separation",5)
	details.clip_contents = true
	row.add_child(details)
	# The title keeps the room of its own words; the Public tag and the chips sit under it, stacked, so the
	# row stays narrow and the levels panel beside it keeps its width.
	var heading := Label.new()
	heading.name = "QueueTitle"
	heading.text = PlayerCopy.QUEUE_WAITING
	if _heading_font != null: heading.add_theme_font_override("font",_heading_font)
	heading.add_theme_font_size_override("font_size",QUEUE_TITLE_SIZE)
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.custom_minimum_size.x = ceilf(heading.get_theme_font("font").get_string_size(heading.text,HORIZONTAL_ALIGNMENT_LEFT,-1,QUEUE_TITLE_SIZE).x) + 2.0
	details.add_child(heading)
	# Quiet tags of one height: Public and the level count on one line, the wait (clock, minutes) on its own
	# line under them (all three do not fit the row's width). Each hugs its own words, and the wait changing
	# moves nothing.
	var tags := HBoxContainer.new()
	tags.add_theme_constant_override("separation",6)
	details.add_child(tags)
	tags.add_child(_tag(PlayerCopy.QUEUE_PUBLIC,"PublicTag"))
	tags.add_child(_tag(QueueKit.levels_text(entry.levels.size()),"QueueLevels"))
	var wait_tag := _tag(QueueKit.status_short(entry),"QueueWait",null if entry.state == "paused" else QUEUE_WAIT_ICON)
	wait_tag.accessibility_name = QueueKit.status_text(entry)
	wait_tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	details.add_child(wait_tag)
	# Two small squares in a stack: change the levels (the pencil), leave (the trash).
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation",6)
	buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(buttons)
	var levels := _square_button(QUEUE_LEVELS_ICON,PlayerCopy.QUEUE_LEVELS_BUTTON)
	levels.name = "QueueLevelsButton"
	levels.pressed.connect(func(): queue_levels_requested.emit(entry))
	buttons.add_child(levels)
	var leave := _trash_button(PlayerCopy.QUEUE_LEAVE)
	leave.name = "QueueLeave"
	leave.pressed.connect(func(): _ask_queue_leave(entry,leave))
	buttons.add_child(leave)
	return card

## Leave this queue? The same confirm card as closing a room.
func _ask_queue_leave(entry: Dictionary, opener: Control) -> void:
	if is_instance_valid(_modal): return
	_modal = InGameModal.open(_root,"QueueLeaveModal",PlayerCopy.QUEUE_LEAVE_TITLE,"",opener)
	_modal.label(PlayerCopy.QUEUE_LEAVE_NOTE)
	var confirm: Button = _modal.add_actions(PlayerCopy.QUEUE_LEAVE_CONFIRM,func():
		_modal.close(false)
		queue_leave_requested.emit(entry),"Cancel",true)
	confirm.grab_focus()

## A small rounded chip: mint (`lit`) or glass.
## The small Duel tag on a duel's room card.
func _duel_tag() -> PanelContainer:
	return _tag(PlayerCopy.DUEL_TAG,"DuelTag")

## A Hard room's mint pill beside its chapter name: the name takes the width it needs (up to NAME_WIDTH,
## then it wraps) so the pill sits against it, and a spacer takes the rest of the row.
const NAME_WIDTH := 240.0
func _name_then_hard_tag(title_row: HBoxContainer, heading: Label) -> void:
	heading.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	heading.custom_minimum_size.x = minf(_name_width(heading,heading.text) + 2.0,NAME_WIDTH)
	title_row.add_child(_hard_tag())
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(spacer)

## The small mint "Hard" pill (the together colour) with the peak, after a Hard room's name.
func _hard_tag() -> PanelContainer:
	var tag := _tag(PlayerCopy.HARD_CHIP,"HardTag")
	var label := tag.get_child(0) as Label
	label.name = "HardTagWords"
	var style := ThemeRules.rounded(Color.TRANSPARENT,12,HardModeView.TOGETHER_LIT)
	ThemeRules.padded(style,8.0,2.0)
	tag.add_theme_stylebox_override("panel",style)
	tag.remove_child(label)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",4)
	tag.add_child(row)
	var peak := HardModeView.mark(HardMode.TOGETHER,HardMode.OPEN,16.0)
	peak.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(peak)
	row.add_child(label)
	return tag

## A small outlined tag after a room card's title (Duel, Public).
func _tag(text: String, node_name: String, icon: Texture2D = null) -> PanelContainer:
	var tag := PanelContainer.new()
	tag.name = node_name
	var style := ThemeRules.rounded(Color("204d47"), 9, Color("54766a"))
	ThemeRules.padded(style, 10.0, 2.0)
	tag.add_theme_stylebox_override("panel", style)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", UiTokens.CREAM)
	if icon == null:
		tag.add_child(label)
		return tag
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation",4)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glyph := TextureRect.new()
	glyph.texture = icon
	glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glyph.custom_minimum_size = Vector2(17,17)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glyph.modulate = UiTokens.CREAM
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(glyph)
	line.add_child(label)
	tag.add_child(line)
	return tag

## The trash button's action on a card that is not finished: "close" for a
## room still in play, "leave" for one the other member closed, "hide" for an
## unavailable one, or "" when nothing applies. Close and leave need the latest
## server list to have confirmed the room. Finished rooms use the "..." menu.
func _removal(room: Dictionary) -> String:
	if client == null or not client.has_method("confirmed"): return ""
	var status := str(room.get("status",""))
	if status == "completed": return ""
	if status == "unavailable": return "hide"
	if Typed.as_int(room.get("api_version")) != 2 or not client.confirmed(room): return ""
	if status == "closed": return "leave"
	return "close" if status in ACTIVE_STATUSES else ""

func _removal_label(removal: String) -> String:
	return "Close room" if removal == "close" else "Remove from list"

## The rows of a finished room's "..." menu: Hide always, and Leave room while
## the server offers it for a room its latest list confirmed.
func _menu_rows(room: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = [{"id": "hide", "title": PlayerCopy.ROOM_HIDE, "detail": PlayerCopy.ROOM_HIDE_DETAIL, "icon": HIDE_ICON}]
	if _leave_finished and int(room.get("api_version",0)) == 2 and client != null and client.has_method("confirmed") and client.confirmed(room):
		rows.append({"id": "leave_finished", "title": PlayerCopy.ROOM_LEAVE, "detail": PlayerCopy.photo_words(PlayerCopy.ROOM_LEAVE_DETAIL, PlayerCopy.ROOM_LEAVE_DETAIL_NO_PHOTOS), "icon": LEAVE_ICON, "tone": "danger"})
	var partner: Dictionary = partner_friend.call(room) if partner_friend.is_valid() else {}
	match str(partner.get("state", "")):
		"addable": rows.insert(0, {"id": "add_friend", "title": PlayerCopy.ROOM_ADD_FRIEND, "detail": PlayerCopy.ROOM_ADD_FRIEND_DETAIL % _friend(room), "icon": ADD_FRIEND_ICON})
		"requested": rows.insert(0, {"id": "friend_requested", "title": PlayerCopy.ROOM_FRIEND_REQUESTED, "detail": PlayerCopy.ROOM_FRIEND_REQUESTED_DETAIL % _friend(room), "icon": REQUESTED_ICON, "tone": "muted"})
	if stranger_room.is_valid() and stranger_room.call(room): rows.append({"id": "report", "title": PlayerCopy.REPORT_OR_BLOCK, "icon": REPORT_ICON, "tone": "danger"})
	return rows

func _menu_ids(room: Dictionary) -> Array:
	if room.get("status") != "completed": return []
	return _menu_rows(room).map(func(row: Dictionary) -> String: return str(row.id))

## The square "..." button after Watch replay, with Watch replay's border and fill.
func _menu_button(room: Dictionary, beside: Button) -> Button:
	var button := Button.new()
	button.name = "RoomMenu"
	button.icon = MENU_ICON
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width",24)
	button.custom_minimum_size = Vector2(beside.custom_minimum_size.y,beside.custom_minimum_size.y)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.tooltip_text = PlayerCopy.ROOM_MENU
	button.accessibility_name = PlayerCopy.ROOM_MENU + ": " + str(room.get("chapter_title",""))
	button.disabled = _removing
	_secondary(button)
	for state: String in ["normal","hover","pressed","disabled","focus"]:
		if not button.has_theme_stylebox(state): continue
		var style := button.get_theme_stylebox(state).duplicate() as StyleBox
		for edge: String in ["left","top","right","bottom"]: style.set("content_margin_"+edge,12)
		button.add_theme_stylebox_override(state,style)
	button.pressed.connect(func(): open_room_menu(room.duplicate(true),button,Input.is_action_pressed("ui_accept")))
	return button

## Opens the menu under a finished room's "..." button.
func open_room_menu(room: Dictionary, button: Control, keyboard: bool = false) -> void:
	if _removing or is_instance_valid(_modal) or (is_instance_valid(_menu) and not _menu.is_closed()): return
	_menu = RoomCardMenu.open(button,_menu_rows(room),keyboard)
	if _menu == null: return
	_menu_room = room
	# Deferred, so a picked row's action runs before the cards it sits on are rebuilt.
	_menu.closed.connect(_render,CONNECT_DEFERRED)
	_menu.chosen.connect(func(id: String):
		if id == "hide": room_remove_requested.emit(room,"hide")
		elif id == "leave_finished": _ask_leave(room,button)
		elif id == "report": report_requested.emit(room)
		elif id == "add_friend": add_friend_requested.emit(room, str((partner_friend.call(room) if partner_friend.is_valid() else {}).get("partner", ""))))

## The friends list arrived (services/partner_friends.gd): an open menu takes its Add friend.
func friends_arrived() -> void:
	if room_menu() == null or not partner_friend.is_valid() or str(partner_friend.call(_menu_room).get("state", "")).is_empty(): return
	var button: Control = _menu.anchor
	var keyboard: bool = _menu.keyboard
	_menu.closed.disconnect(_render)
	_menu.close(false)
	_menu = null
	open_room_menu(_menu_room, button, keyboard)

## The screen's root control, which in-game pop-ups cover.
func page_root() -> Control:
	return _root

## The open menu, for tests and captures; null when none is open.
func room_menu() -> CanvasLayer:
	return _menu if is_instance_valid(_menu) and not _menu.is_closed() else null

## A member's name from display_name, given the room too when it takes it (a public duel's room names its partner by the duel).
func _member_shown(member: String, room: Dictionary) -> String:
	if not display_name.is_valid(): return ""
	return str(display_name.call(member, room) if display_name.get_argument_count() >= 2 else display_name.call(member))

## The friend's nickname for a room's texts, or ROOM_FRIEND.
func _friend(room: Dictionary) -> String:
	for member: Variant in room.get("member_ids",[]):
		var shown := _member_shown(str(member), room)
		if not shown.is_empty(): return shown
	return PlayerCopy.ROOM_FRIEND

## The id of the friend `_friend` names, or "".
func _friend_id(room: Dictionary) -> String:
	for member: Variant in room.get("member_ids",[]):
		if not _member_shown(str(member), room).is_empty(): return str(member)
	return ""

func _ask_leave(room: Dictionary, opener: Control) -> void:
	if _removing or is_instance_valid(_modal): return
	var friend := _friend(room)
	_modal = InGameModal.open(_root,"RoomLeaveModal",PlayerCopy.ROOM_LEAVE_TITLE,PlayerCopy.ROOM_LEAVE_SUBTITLE % [str(room.get("chapter_title","")),friend],opener)
	_modal.label(PlayerCopy.ROOM_LEAVE_BODY_LAST % friend if Typed.equal(room.get("partner_left"), true) else PlayerCopy.photo_words(PlayerCopy.ROOM_LEAVE_BODY, PlayerCopy.ROOM_LEAVE_BODY_NO_PHOTOS) % friend)
	var phone := HBoxContainer.new()
	phone.name = "LeavePhoneLine"
	phone.add_theme_constant_override("separation",10)
	_modal.content.add_child(phone)
	var icon := TextureRect.new()
	icon.name = "PhoneIcon"
	icon.texture = PHONE_ICON
	icon.custom_minimum_size = Vector2(22,22)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.modulate = MUTED
	phone.add_child(icon)
	var line: Label = _modal.label(PlayerCopy.ROOM_LEAVE_PHONE,17,phone)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_theme_color_override("font_color",MUTED)
	var confirm: Button = _modal.add_actions(PlayerCopy.ROOM_LEAVE,func():
		_modal.close(false)
		room_remove_requested.emit(room,"leave_finished"),"Cancel",true)
	# Leaving can't be undone, so the safe choice takes focus first.
	(_modal.find_child("ModalCancel",true,false) as Button).grab_focus()
	confirm.name = "ModalConfirm"

func _hidden_rooms() -> Array:
	return _listed(client.hidden_rooms()) if client != null and client.has_method("hidden_rooms") else []

## The rooms the list shows: every room except a duel's, which lives on the Duels
## page only. The tabs, their counts, the footer and Completed's hidden rooms all
## read this one filter, so they agree.
func _listed(rooms: Array) -> Array:
	return rooms.filter(func(room: Variant) -> bool: return not (room is Dictionary and (room.get("duel") == true or (duel_kind.is_valid() and not str(duel_kind.call(str(room.get("room_id","")))).is_empty()))))

## The fold line "Hidden rooms · N" under the finished rooms, and, unfolded, a
## smaller dimmed card for each hidden room with Show again.
func _add_hidden_section(hidden: Array) -> void:
	if hidden.is_empty(): return
	var divider := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = Color("3e5e55")
	line.thickness = 1
	divider.add_theme_stylebox_override("separator",line)
	_rooms_list.add_child(divider)
	var fold := Button.new()
	fold.name = "HiddenRoomsFold"
	fold.text = PlayerCopy.ROOM_HIDDEN_FOLD % hidden.size()
	fold.icon = FOLD_OPEN_ICON if _hidden_open else FOLD_CLOSED_ICON
	fold.add_theme_constant_override("icon_max_width",20)
	fold.alignment = HORIZONTAL_ALIGNMENT_LEFT
	fold.custom_minimum_size.y = 48
	fold.mouse_filter = Control.MOUSE_FILTER_PASS
	fold.accessibility_name = fold.text
	for state: String in ["normal","hover","pressed","hover_pressed","focus"]:
		fold.add_theme_stylebox_override(state,ThemeRules.padded(ThemeRules.rounded(Color(1,1,1,0.05) if state in ["hover","pressed","hover_pressed"] else Color.TRANSPARENT,12,ThemeRules.CHOICE_BORDER if state == "focus" else Color.TRANSPARENT),10.0,6.0))
	for key: String in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color","icon_normal_color","icon_hover_color","icon_pressed_color","icon_hover_pressed_color","icon_focus_color"]:
		fold.add_theme_color_override(key,WARM)
	fold.pressed.connect(func():
		_hidden_open = not _hidden_open
		_render())
	_rooms_list.add_child(fold)
	if not _hidden_open: return
	for room: Dictionary in hidden: _add_hidden_card(room)

func _add_hidden_card(room: Dictionary) -> void:
	var card := _panel()
	card.name = "HiddenRoom"
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.modulate = Color(1,1,1,0.82)
	_rooms_list.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	card.add_child(row)
	var picture := _room_picture(str(room.chapter_key),Vector2(104,64))
	if picture != null: row.add_child(picture)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	details.add_theme_constant_override("separation",2)
	row.add_child(details)
	var heading := Label.new()
	heading.text = str(room.get("chapter_title","A journey"))
	if _heading_font != null: heading.add_theme_font_override("font",_heading_font)
	heading.add_theme_font_size_override("font_size",20)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(heading)
	var friend := _friend(room)
	var meta := Label.new()
	meta.text = PlayerCopy.ROOM_HIDDEN_ALONE if friend == PlayerCopy.ROOM_FRIEND else PlayerCopy.ROOM_HIDDEN_LINE % friend
	meta.add_theme_font_size_override("font_size",17)
	meta.add_theme_color_override("font_color",MUTED)
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(meta)
	var show := Button.new()
	show.name = "ShowAgain"
	show.text = PlayerCopy.ROOM_SHOW_AGAIN
	show.custom_minimum_size = Vector2(0,46)
	show.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	show.mouse_filter = Control.MOUSE_FILTER_PASS
	show.disabled = _removing
	_secondary(show)
	show.pressed.connect(func(): room_show_requested.emit(room.duplicate(true)))
	row.add_child(show)

func _ask_remove(room: Dictionary, removal: String, opener: Control) -> void:
	if _removing or is_instance_valid(_modal): return
	var label := _removal_label(removal)
	_modal = InGameModal.open(_root,"RoomRemoveModal","Close this room?" if removal == "close" else "Remove this room?",str(room.get("chapter_title","")),opener)
	var status := str(room.get("status",""))
	if removal != "close": _modal.label("It only leaves your list.")
	elif status == "waiting_for_friend": _modal.label("Your invitation stops working, and any turn you saved here is deleted. You can't undo this.")
	else: _modal.label("The room closes for both of you, and its saved turns are deleted. You can't undo this.")
	var confirm: Button = _modal.add_actions(label if removal == "close" else "Remove",func():
		_modal.close(false)
		room_remove_requested.emit(room,removal),"Cancel",true)
	confirm.grab_focus()

## The status chip, and beside it the friend's end-of-run face on their latest
## turn when the room list brought one (presentation/end_reactions.gd).
## An open turns room in play (core/physical/open_turns.gd) shows its turn line
## chip (kit/turn_line.gd) in place of the status chip: whose turn it is and the
## turns left.
func _status_line(room: Dictionary, status: String) -> Control:
	var open: Variant = room.get("open_turns")
	var friend := status == "waiting_for_their_turn"
	var turn: Dictionary = TurnLine.view(open, str(open.get("first_slot", "")), friend) if open is Dictionary and status in ["your_turn","waiting_for_their_turn"] else {}
	var chip: Control = _status_chip(status)
	if not turn.is_empty():
		# A list row is built once and never changes its count, so nothing moves.
		var named := TurnLine.new(18, true)
		named.friend_id = _friend_id(room)
		named.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		named.show_line(turn, _friend(room))
		chip = named
	var reaction: Variant = room.get("partner_reaction")
	# Their quick chat line, only while it is your turn: once you open the room the status says it all.
	var said: Variant = room.get("partner_line")
	var spoken: Array = ChatLines.parse_code(said.get("line")) if said is Dictionary and status == "your_turn" and (not quick_chat.is_valid() or bool(quick_chat.call())) else []
	if not reaction is Dictionary and turn.is_empty() and spoken.is_empty(): return chip
	var line := HBoxContainer.new()
	line.name = "StatusLine"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation",10)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(chip)
	if reaction is Dictionary: EndReactions.attach(line, {"friend": {"face": str(reaction.get("face","")), "color": str(reaction.get("color","mint")), "name": _friend(room)}, "compact": true})
	if not spoken.is_empty():
		var bubble := ChatBubble.make(ChatLines.text_of(spoken), str(said.get("color", "mint")), ChatBubble.TAIL_LEFT, 18)
		bubble.name = "FriendLine"
		bubble.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(bubble)
		ChatBubble.fit_in(line, bubble)
	return line

func _status_chip(status: String) -> PanelContainer:
	var turn := status == "your_turn"
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.add_theme_stylebox_override("panel",ThemeRules.padded(ThemeRules.rounded(Color("2f5d52") if turn else Color("234c44"),9,Color("6f9a8c") if turn else Color.TRANSPARENT),10.0,3.0))
	var label := Label.new()
	label.text = _status_label(status)
	label.add_theme_font_size_override("font_size",18)
	label.add_theme_color_override("font_color",CREAM if turn else Color("a6d9c4"))
	chip.add_child(label)
	return chip

func _part_line(room: Dictionary) -> String:
	# Show stage progress when the room (or local history) carries it, matching
	# the "Part x / y" line in the concept. Avoid inventing numbers otherwise.
	var total := 0
	for chapter: Dictionary in chapters:
		if str(chapter.get("key","")) == str(room.get("chapter_key","")): total = int(chapter.get("stage_count",0))
	# A joined room's chapter may be one this build does not list for hosting.
	if total <= 0 and str(room.get("chapter_key","")) in ChapterRegistry.keys(): total = int(ChapterArt.entry(str(room.get("chapter_key",""))).stage_count)
	var part: int = Typed.as_int(room.get("part"))
	if part <= 0 and room.has("stage_index"): part = Typed.as_int(room.get("stage_index")) + 1
	if total <= 0: total = Typed.as_int(room.get("stage_count"))
	if part <= 0 or total <= 0: return ""
	# A finished room's stage index is past its last stage.
	return "Part %d / %d" % [mini(part,total),total]

func _catalog_thumbnail(chapter_key: String) -> Variant:
	# Loaded by resource path to keep this view usable while the catalog asset
	# package is integrated; catalog owns the chapter-to-thumbnail mapping.
	var script: Script = LazyScripts.fetch("res://services/chapter_thumbnail_catalog.gd")
	if script == null: return null
	return script.path(chapter_key)

## The picture thumbnail_for names for chapter_key: a path, or a texture a
## caller gives directly.
func _thumbnail(chapter_key: String) -> Variant:
	return thumbnail_for.call(chapter_key) if thumbnail_for.is_valid() else _catalog_thumbnail(chapter_key)

## Shows picture on the hero as the picker cards show theirs: a texture at
## once, a path through Main's shelf (at once when kept, else loaded off the
## main thread and faded in). The same path again leaves the hero as it is.
func _show_hero_picture(picture: Variant) -> void:
	var path := str(picture) if picture is String else ""
	if not path.is_empty() and str(_hero.get_meta(ThumbnailShelf.PATH_META,"")) == path: return
	# A picture still on its way for the last chapter never shows on this one.
	_hero.set_meta(ThumbnailShelf.PATH_META,path)
	_hero.texture = picture if picture is Texture2D else null
	ThumbnailShelf.fill(_hero,path)

## A room card's chapter picture in the picker's square dark frame, filled as
## the picker cards are; null when the chapter has no picture.
func _room_picture(chapter_key: String, min_size: Vector2) -> Control:
	var picture: Variant = _thumbnail(chapter_key)
	var path := str(picture) if picture is String else ""
	if not picture is Texture2D and (path.is_empty() or not ResourceLoader.exists(path)): return null
	var frame := ChapterArt.picture_frame(min_size,0)
	# As tall as the card's row, as the picture was before it had a frame.
	frame.size_flags_vertical = Control.SIZE_FILL
	var image := frame.get_child(0) as TextureRect
	if picture is Texture2D: image.texture = picture
	else: ThumbnailShelf.fill(image,path)
	return frame

func _request_host() -> void:
	if _chapter_index(_selected_key) >= 0: host_requested.emit(_selected_key,_visibility,_host)

func _set_visibility(value: String) -> void:
	_visibility = VISIBILITY.get(value, "friends")
	_style_visibility()
	visibility_picked.emit(_visibility)

func _status_label(value: String) -> String:
	match value:
		"your_turn": return "Your turn"
		"waiting_for_their_turn": return "Waiting for their turn"
		"waiting_for_friend": return "Waiting for a friend"
		"completed": return "Completed"
		"closed": return "Closed"
		"not_sent": return PlayerCopy.ROOM_TURN_NOT_SENT
		"offline": return "Offline"
		_: return "Unavailable"

func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_corner_radius_all(16)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel",style)
	return panel
