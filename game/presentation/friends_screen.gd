extends CanvasLayer
const TapButton = preload("res://presentation/kit/tap_button.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const BackLayers = preload("res://presentation/back_layers.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const UnreadDot = preload("res://presentation/kit/unread_dot.gd")
const UnreadMarks = preload("res://services/unread_marks.gd")
const UnreadSources = preload("res://services/unread_sources.gd")
const FriendsClient = preload("res://services/friends_client.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const DisplayNames = preload("res://services/display_names.gd")
const PlayerAvatar = preload("res://presentation/player_avatar.gd")
const OutfitPicture = preload("res://presentation/kit/outfit_picture.gd")
const BACK_ICON = preload("res://assets/ui/social/arrow-left.svg")
const REFRESH_ICON = preload("res://assets/ui/refresh.svg")
const COPY_ICON = preload("res://assets/ui/social/copy.svg")
const REMOVE_ICON = preload("res://assets/ui/social/minus-circle.svg")
const SHARE_ICON = preload("res://assets/ui/social/share-network.svg")
const ADD_ICON = preload("res://assets/ui/social/plus.svg")
const USERS_ICON = preload("res://assets/ui/social/users.svg")
const PENCIL_ICON = preload("res://assets/ui/social/pencil-simple.svg")
const CHECK_ICON = preload("res://assets/ui/check.svg")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const BlockPopup = preload("res://presentation/block_popup.gd")
const ShareCodes = preload("res://services/share_codes.gd")
const Usernames = preload("res://services/usernames.gd")
const InviteShare = preload("res://services/invite_share.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const RoomActions = preload("res://presentation/room_actions.gd")
const CheckCross = preload("res://presentation/kit/check_cross.gd")
const TouchInput = preload("res://presentation/touch_input.gd")
const KeyboardLift = preload("res://presentation/kit/keyboard_lift.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const TAB_FRIENDS := "friends"
const TAB_REQUESTS := "requests"
## The tabs never move: both are this tall (at least 45 px at 1280x720) and share the card's width.
const TAB_HEIGHT := 56
const CREAM := UiTokens.CREAM
const MUTED := Color("afc6be")
const PAGE := UiTokens.PAGE
## Delay before an invite-link confirmation accepts a press.
const INVITE_CONFIRM_ARM_SEC := 0.4
## How long the icon-only Copy shows a tick after copying.
const COPY_FEEDBACK_SEC := 1.2
## The top row (friends | current room) and the bottom code row share one split, so
## the code columns line up with the panels' content edges above them.
const SPLIT_GAP := 16
const SPLIT_RATIO := 1.35
## Gap between the code columns once they stack.
const UTILITY_GAP_STACKED := 24
## Panel and field fills, shared with the clipped-code fades that blend into them.
const CARD_FILL := UiTokens.PAGE
const FIELD_FILL := Color("14312f")
## Muted code text, and its slightly brighter hover/press.
const CODE_INK := MUTED
const CODE_INK_ACTIVE := Color("d3e2dc")
## Minimum touch height of a friend row's code, which stays one text line tall.
const CODE_HIT_HEIGHT := 44.0
signal hosting_view_ready(events: Array)
## The player shared this room from Friends; Main sends any alert it still owes.
signal room_shared(room: Dictionary)
signal closed
signal host_requested
signal open_requested
signal join_requested(descriptor: Dictionary)
## A short line for the app's pop-up (presentation/toast.gd): an error, a result
## or `news` (a friend request, a room made available). The page never draws
## it, so nothing on the page moves for one.
signal notice(text: String, news: bool)
## A read nobody asked for failed.
signal poll_failed(text: String)
var client: RefCounted
var event_client: RefCounted
## The phone's live socket (services/live_connection.gd), or null. An early
## friends hint makes the list due at once (the server opened that read
## early); a request that arrived or was cancelled, or a socket that reopened
## after dropping, makes it due only as soon as a manual refresh may be. The
## page's own refresh then reads the list and the hosting inbox as usual.
var live: Node:
	set(value):
		live = value
		if is_instance_valid(value):
			value.friends_changed.connect(_live_hint)
			value.friend_online.connect(_live_online)
			value.missed_hints.connect(func(_since_ms: int) -> void: _live_hint(false))
var shareable_room: Dictionary = {}
var room_title := ""
## Names the chapter of a shared room ({api_version, room_id}) from that room's
## own record, or "" when this phone cannot tell. Set by Main.
var shared_room_title: Callable
var room_status := ""
var openable_room := false
var nickname_store: RefCounted
var _root: Control
var _margin: MarginContainer
var _content: VBoxContainer
var _context: Dictionary = {}
var _alive := true
var _foreground := true
## Friends is only the backdrop of your own overview (main.gd _open_own_profile): it reads nothing and polls
## nothing, so opening your overview sends no friends or inbox requests and nothing here toasts under it.
var overview_host := false
var _busy := false
## The last error an automatic refresh said, so a poll that keeps failing the
## same way says it once.
var _poll_error := ""
var _remove: Dictionary = {}
var _code := ShareCodes.FRIEND + "-"
var _presence_signature := ""
## What the page was last drawn from; a refresh that changes none of it keeps
## the drawn page (a poll used to rebuild every row every minute).
var _render_signature := ""
## A background redraw held back while a finger is on a button in the page.
var _render_waiting := false
## True while the list refresh that opens the page (or the 60 s one) is out.
## Its buttons stay drawn as ready, so a tap then is kept and runs after it.
var _refreshing := false
var _after_refresh := Callable()
var _next_local_refresh := 0
var _refresh_button: Button
var _countdown: Label
var _join_buttons: Array[Button] = []
var notification_transport: Node
var _notify_buttons: Array[Button] = []
var _compact := false
var _stacked := false
var _narrow := false
var _safe_width := 0.0
# Bottom code row (see _fit_utilities): the split container, its two slots, and
# each slot's single-line row (null when that slot has none).
var _utility_columns: BoxContainer
var _utility_slots: Array[MarginContainer] = []
var _utility_rows: Array = []
var _title: Label
## (row: Dictionary) -> String, awaited: blocks a friend or a request's sender by its row
## (friends_flow.gd, through services/safety_client.gd block_friend); "" when blocked,
## else the line to show. Without it the confirm card offers no Block.
var block_player: Callable
## (peer: Dictionary) -> void opens a friend's profile page, and () -> bool says whether the server has profiles on
## (friends_flow.gd sets both; unset, a row's picture is only a picture).
var view_profile: Callable
var profiles_on: Callable
## () -> bool: whether a friend request's player may open too (friends_flow.gd profile_refs_on).
var profile_refs_on: Callable
## () -> Control or null: the Display name chip for the header
## (display_name_flow.gd chip), asked again once a list read turns names on.
var name_chip: Callable
var _name_chip: Control
var _heading_font: FontVariation
var _scroll: ScrollContainer
var _nicknames: RefCounted
var _social_events: Array[Dictionary] = []
var _hint_next_ms := 0
var _notification_preferences: Dictionary = {}
var _events_supported := false
var _event_ack_pending := false
var _modal: Control
## A page opened over this one (presentation/leaderboard_screen.gd); Back closes it first.
var _overlay: CanvasLayer
## One validated invite-link friend ID waiting for confirmation; never sent without a tap.
var _link_id := ""
## Clipboard and system share outputs; tests replace them.
var clipboard_copy: Callable = func(text: String) -> void: DisplayServer.clipboard_set(text)
var share_text: Callable = func(text: String) -> bool: return InviteShare.native_share(text)

## A friend row's code: one line of text that copies on tap. Taps land across a
## CODE_HIT_HEIGHT band from its top, so the row keeps its height.
class CodeButton extends TapButton:
	var hit_height := 44.0
	func _has_point(point: Vector2) -> bool:
		return Rect2(Vector2.ZERO, Vector2(size.x, maxf(size.y, hit_height))).has_point(point) or super(point)

## The friends whose accepted request this screen showed: news no more once it closes.
var _accepted_shown: Array = []
## The tab the left card shows: TAB_FRIENDS or TAB_REQUESTS (opening Requests marks its requests seen).
var _tab := TAB_FRIENDS

func _ready() -> void:
	tree_exiting.connect(func() -> void:
		for id: String in _accepted_shown: UnreadMarks.shared().lower(UnreadSources.FRIEND_ACCEPTED, id))
	layer = 50
	_context = client.context()
	_nicknames = nickname_store if nickname_store != null else FriendNicknames.new()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = Theme.new()
	var body := FontVariation.new()
	body.base_font = preload("res://assets/fonts/nunito.ttf")
	body.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):600.0}
	_root.theme.default_font = body
	_heading_font = FontVariation.new()
	_heading_font.base_font = preload("res://assets/fonts/fredoka.ttf")
	_heading_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):600.0}
	_root.theme.default_font_size = 20
	_root.theme.set_color("font_color","Label",UiTokens.CREAM)
	ThemeRules.install_buttons(_root.theme)
	add_child(_root)
	SafeArea.backdrop(_root)
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation",18)
	_margin.add_child(layout)
	var refresh_row := HBoxContainer.new()
	refresh_row.add_theme_constant_override("separation",14)
	layout.add_child(refresh_row)
	_icon_button(BACK_ICON,"Back",close,true,refresh_row)
	_title = _label("Friends",54,refresh_row)
	_title.add_theme_font_override("font",_heading_font)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	show_name_chip()
	_countdown = Label.new()
	_countdown.add_theme_color_override("font_color",MUTED)
	_refresh_button = _online(_icon_button(REFRESH_ICON,"Refresh",func(): _refresh(true),true,refresh_row))
	refresh_row.add_child(_countdown)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	# Cards are panels, which stop a drag by default; this lets the page scroll
	# from anywhere and covers the nested friend list as it is rebuilt.
	ThemeRules.touch_scroll(_scroll)
	layout.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Fill the page height so the friend list, not empty space, takes any spare room.
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation",18)
	_scroll.add_child(_content)
	SafeArea.watch(self,_layout)
	_layout()
	# The list read is throttled across visits, so start from the alerts the
	# shared client already knows rather than showing every friend as off.
	if event_client != null and event_client.has_method("hosting_preferences"): _notification_preferences = event_client.hosting_preferences()
	# Opening the page reads the list as soon as a manual refresh may: hints that
	# came while it was closed, and the slow timed read, leave it older otherwise.
	if not overview_host: client.hint(false)
	_render()
	if overview_host: return
	await _refresh()

func _layout() -> void:
	if not is_instance_valid(_margin): return
	var rect := get_viewport().get_visible_rect()
	var safe := SafeArea.rect(get_viewport())
	var compact := safe.size.x < 1100
	var stacked := safe.size.x < 900
	var narrow := safe.size.x < 560
	var changed := compact != _compact or stacked != _stacked or narrow != _narrow
	_compact = compact
	_stacked = stacked
	_narrow = narrow
	var side := SafeArea.centred(safe.size.x,1192,20)
	var tall := SafeArea.centred(safe.size.y,SafeArea.PAGE_HEIGHT,16 if compact else 20)
	_safe_width = safe.size.x - side * 2
	SafeArea.pad(_margin,rect,safe,side,tall,side,tall)
	_title.add_theme_font_size_override("font_size",38 if compact else 54)
	_countdown.add_theme_font_size_override("font_size",16 if compact else 20)
	_countdown.visible = not narrow
	if changed: _render()
	else: _fit_utilities()

func _live_online(player_id: String, request_id: String, seconds: int) -> void:
	if client != null and client.note_online(player_id,request_id,seconds): _render_when_free()

func _live_hint(granted: bool) -> void:
	if client != null: client.hint(granted)

func _current() -> bool:
	return _alive and is_inside_tree() and not _context.is_empty() and client.context() == _context

func _process(_delta: float) -> void:
	if not _current(): close(); return
	# An automatic refresh disables the page's buttons, so it waits for a tap
	# in progress to finish.
	if _foreground and not overview_host and not _busy and not client.busy and client.refresh_due() and not TouchInput.press_held(_content): _refresh()
	if _render_waiting and not TouchInput.press_held(_content): _render()
	if _foreground and not _busy and Time.get_ticks_msec() >= _next_local_refresh:
		_next_local_refresh = Time.get_ticks_msec() + 500
		if _presence_key(client.view()) != _presence_signature: _render_when_free()
		_update_countdowns()
	if not _link_id.is_empty(): _offer_link()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]: _foreground = false
	elif what in [NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_IN]: _foreground = true
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and BackLayers.reaches(self): close()
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_IN]: _update_countdowns()

func _update_countdowns() -> void:
	if not is_instance_valid(_refresh_button): return
	var manual_wait := ceili(float(client.refresh_wait_ms(true))/1000.0)
	var auto_wait := ceili(float(client.refresh_wait_ms())/1000.0)
	_refresh_button.tooltip_text = "Refresh" if manual_wait == 0 else "Refresh (%ds)" % manual_wait
	OfflineHold.set_enabled(_refresh_button,not (not _foreground or _busy or client.busy or manual_wait > 0))
	# The list refresh keeps Join and Notify live: a tap on them is kept and
	# runs when the refresh lands, like every other row action.
	var acting: bool = (_busy or client.busy) and not _refreshing
	# A number of seconds shows only inside the last minute; a longer wait shows nothing.
	if _busy and client.busy: _countdown.text = "Refreshing…"
	elif auto_wait < 60: _countdown.text = "Auto-refresh in %ds" % auto_wait
	else: _countdown.text = ""
	var join_wait := ceili(float(client.join_wait_ms())/1000.0)
	for button: Button in _join_buttons:
		if not is_instance_valid(button): continue
		var action: String = button.get_meta("room_action")
		button.text = action if join_wait == 0 else "%s (%ds)" % [action,join_wait]
		OfflineHold.set_enabled(button,not (not _foreground or acting or join_wait > 0))
	for button: Button in _notify_buttons:
		if is_instance_valid(button): OfflineHold.set_enabled(button,not (not _foreground or acting or event_client == null))

## What an empty list says: it is on its way, or why no read is coming yet (a failed one's line).
func _waiting_line() -> String:
	return client.last_error if not client.busy and not client.refresh_due() and not client.last_error.is_empty() else "Refreshing…"

## With no page yet, its line: a page that lands, even with no friends, or a read that fails draws again.
func _presence_key(page: Dictionary) -> String:
	if page.is_empty(): return _waiting_line()
	var values := []
	for peer: Dictionary in page.get("friends",[]): values.append([peer.player_id,peer.online,peer.join_available])
	return JSON.stringify(values)

func _label(value: String, size: int = 20, parent: Node = null) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",size)
	(parent if parent != null else _content).add_child(label)
	return label

func _button(value: String, action: Callable, enabled: bool = true, parent: Node = null) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(0,52)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.disabled = not enabled
	button.pressed.connect(action)
	button.add_theme_constant_override("outline_size",0)
	button.add_theme_constant_override("icon_max_width",28)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state: String in ["normal","hover","pressed","hover_pressed","focus"]:
		button.add_theme_color_override("icon_"+state+"_color",PAGE)
	button.add_theme_color_override("icon_disabled_color",Color("9aaaa3"))
	(parent if parent != null else _content).add_child(button)
	return button

## A button that needs the server: greyed while offline, its reason in the pop-up (presentation/offline_hold.gd).
func _online(button: Button) -> Button:
	OfflineHold.hold_online(button,func(text: String) -> void: _say(text))
	return button

func _secondary(button: Button, quiet: bool = false) -> void:
	for state: String in ["normal","hover","pressed","hover_pressed","disabled"]:
		var color := Color.TRANSPARENT if quiet else Color("173e3a")
		if state in ["hover","pressed","hover_pressed"]: color = Color("2b5550")
		var border := Color.TRANSPARENT if quiet else Color("718f86")
		button.add_theme_stylebox_override(state,ThemeRules.rounded(color,14,border))
		var ink := Color("78938a") if state == "disabled" else CREAM
		button.add_theme_color_override("font_color" if state == "normal" else "font_"+state+"_color",ink)
		button.add_theme_color_override("icon_"+state+"_color",ink)
	button.add_theme_color_override("icon_focus_color",CREAM)
	button.add_theme_color_override("font_focus_color",CREAM)

func _icon_button(icon: Texture2D, description: String, action: Callable, enabled: bool, parent: Node) -> Button:
	var button := _button("",action,enabled,parent)
	button.icon = icon
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.expand_icon = true
	# Mipmapped icons stay crisp when the window is scaled below its design size.
	button.tooltip_text = description
	button.accessibility_name = description
	button.custom_minimum_size = Vector2(48,48)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_secondary(button,true)
	if description in ["Back", "Cancel request", "Remove friend"]:
		ThemeRules.danger(button,icon)
	elif description == "Refresh":
		ThemeRules.icon_square(button, 28.0)
	return button

func _pad_labeled_icon(button: Button) -> void:
	ThemeRules.inset_button(button)
	ThemeRules.center_icon_label(button)

func _card(parent: Node, inset: int = 20) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := ThemeRules.rounded(CARD_FILL,16,Color("466e63"))
	style.content_margin_left = inset
	style.content_margin_right = inset
	style.content_margin_top = inset
	style.content_margin_bottom = inset
	panel.add_theme_stylebox_override("panel",style)
	parent.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",12)
	panel.add_child(content)
	return content

func _field_style(field: LineEdit) -> void:
	var style := ThemeRules.rounded(FIELD_FILL,12,Color("52776d"))
	style.content_margin_left = 16
	style.content_margin_right = 16
	field.add_theme_stylebox_override("normal",style)
	field.add_theme_stylebox_override("read_only",style)
	field.add_theme_stylebox_override("focus",ThemeRules.rounded(Color.TRANSPARENT,12,Color("a6d9c4")))
	field.add_theme_color_override("font_color",CREAM)
	field.add_theme_color_override("font_uneditable_color",CREAM)
	field.add_theme_color_override("font_placeholder_color",Color("8da69e"))
	field.add_theme_color_override("caret_color",CREAM)

func _drawn_from() -> String:
	# A friend's lease countdown changes on every read but is never drawn; with
	# it in, any online friend made every poll rebuild the page.
	var page: Dictionary = client.view().duplicate(true)
	for peer: Variant in page.get("friends",[]):
		if peer is Dictionary: (peer as Dictionary).erase("expires_after_seconds")
	return JSON.stringify([page, _social_events, _notification_preferences, _events_supported])

## Redraws for news the player did not ask for (a poll, a push). Rebuilding
## the page frees every button, so a tap in progress would be lost; the redraw
## waits for the release instead.
func _render_when_free() -> void:
	if TouchInput.press_held(_content): _render_waiting = true
	else: _render()

func _render() -> void:
	if not is_instance_valid(_content): return
	_render_waiting = false
	_render_signature = _drawn_from()
	var focus := get_viewport().gui_get_focus_owner()
	var restore_input := focus is LineEdit and focus.name == "FriendCode"
	var caret: int = focus.caret_column if restore_input else 0
	var selection_from: int = focus.get_selection_from_column() if restore_input else 0
	var selection_to: int = focus.get_selection_to_column() if restore_input else 0
	var scroll_position := _scroll.scroll_vertical
	_join_buttons.clear()
	_notify_buttons.clear()
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_add_hosting_events()
	if not _remove.is_empty():
		var confirmation := _card(_content,24)
		confirmation.get_parent().size_flags_vertical = Control.SIZE_FILL
		var request := str(_remove.get("status","")) == "incoming"
		_label("Decline request?" if request else "Remove friend?",28,confirmation)
		_label(FriendNicknames.sentence_start(_display_name(str(_remove.player_id))),22,confirmation)
		_label(ShareCodes.display(ShareCodes.FRIEND,str(_remove.player_id)),16,confirmation).add_theme_color_override("font_color",MUTED)
		var choices := HBoxContainer.new()
		choices.add_theme_constant_override("separation",12)
		confirmation.add_child(choices)
		_online(_button("Decline" if request else "Remove",func(): _act("remove",_remove),not _busy,choices))
		if block_player.is_valid(): _secondary(_online(_button("Block",func(): _ask_block(_remove),not _busy,choices)))
		_secondary(_button("Cancel",func(): _remove = {}; _render(),not _busy,choices))
		_update_countdowns()
		return
	var page: Dictionary = client.view()
	_presence_signature = _presence_key(page)
	var main := BoxContainer.new()
	main.name = "FriendsAndRoom"
	main.vertical = _stacked
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation",SPLIT_GAP)
	_content.add_child(main)
	var friends := _card(main,_friends_inset())
	friends.get_parent().size_flags_stretch_ratio = SPLIT_RATIO
	friends.get_parent().custom_minimum_size.y = 270 if _compact else 386
	var incoming := _incoming(page)
	_tab_row(incoming,friends)
	var friend_scroll := ScrollContainer.new()
	friend_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	friend_scroll.custom_minimum_size.y = 180 if _compact else 300
	friend_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	friend_scroll.follow_focus = true
	friends.add_child(friend_scroll)
	var friend_list := VBoxContainer.new()
	friend_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Fills the panel, so an empty list's art gets the blank space.
	friend_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	friend_list.add_theme_constant_override("separation",12)
	friend_scroll.add_child(friend_list)
	if _tab == TAB_REQUESTS:
		# Incoming requests only; sent ones stay under Friends.
		for peer: Dictionary in incoming: _friend_row(peer,friend_list)
		if page.is_empty():
			_label(_waiting_line(),22,friend_list).add_theme_color_override("font_color",MUTED)
		elif incoming.is_empty():
			ThemeRules.empty_state(friend_list,"open_a",PlayerCopy.EMPTY_REQUESTS_TITLE,PlayerCopy.EMPTY_REQUESTS_TEXT)
	else:
		# Put available rooms before requests and the lower code utility panel.
		var listed := 0
		for joinable: bool in [true,false]:
			for peer: Dictionary in page.get("friends",[]):
				if peer.join_available != joinable or peer.status == "incoming": continue
				_friend_row(peer,friend_list)
				listed += 1
		if page.is_empty():
			_label(_waiting_line(),22,friend_list).add_theme_color_override("font_color",MUTED)
		elif listed == 0:
			ThemeRules.empty_state(friend_list,"friends",PlayerCopy.EMPTY_FRIENDS_TITLE,PlayerCopy.EMPTY_FRIENDS_TEXT)
	_room_panel(page,main)
	var utility := _card(_content,_utility_inset())
	utility.get_parent().name = "FriendCodeUtilities"
	utility.get_parent().size_flags_vertical = Control.SIZE_FILL
	# The slots carry the side padding (see _fit_utilities), so the panel has none.
	var utility_style := utility.get_parent().get_theme_stylebox("panel") as StyleBoxFlat
	utility_style.content_margin_left = 0
	utility_style.content_margin_right = 0
	var utilities := BoxContainer.new()
	utilities.name = "FriendCodeColumns"
	utilities.vertical = _stacked
	utilities.add_theme_constant_override("separation",UTILITY_GAP_STACKED if _stacked else SPLIT_GAP)
	utility.add_child(utilities)
	_utility_columns = utilities
	_utility_slots.clear()
	_utility_rows = [null,null]
	for ratio: float in [SPLIT_RATIO,1.0]:
		var slot := MarginContainer.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.size_flags_stretch_ratio = ratio
		utilities.add_child(slot)
		_utility_slots.append(slot)
	_utility_slots[0].name = "OwnCodeSlot"
	_utility_slots[1].name = "AddFriendSlot"
	if not page.is_empty():
		var own_column := VBoxContainer.new()
		own_column.add_theme_constant_override("separation",10)
		_utility_slots[0].add_child(own_column)
		_label("Your friend code",20,own_column)
		var own_row := BoxContainer.new()
		own_row.name = "OwnFriendCodeRow"
		own_row.vertical = _narrow
		own_row.add_theme_constant_override("separation",8)
		own_column.add_child(own_row)
		_utility_rows[0] = own_row
		# A player with a username (or a short name) shares friend-<name in lowercase>; the long
		# code still works and shows below.
		var alias: String = _own_name_code(page)
		var own_code: String = alias if not alias.is_empty() else str(page.friend_code)
		var own := LineEdit.new()
		own.name = "OwnFriendCode"
		own.text = ShareCodes.display(ShareCodes.FRIEND,own_code)
		# Clips rather than grows; Copy and Share Invite give the full code. Read-only with
		# no caret or selection, so the start of the code always shows.
		own.editable = false
		own.selecting_enabled = false
		own.focus_mode = Control.FOCUS_NONE
		own.custom_minimum_size = Vector2(120,54)
		own.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		own.add_theme_font_size_override("font_size",18 if _compact else 21)
		_field_style(own)
		own_row.add_child(own)
		_code_fade(own,FIELD_FILL)
		var code_actions := HBoxContainer.new()
		code_actions.add_theme_constant_override("separation",8)
		own_row.add_child(code_actions)
		# Icon-only outlined Copy sits left of the cream Share Invite, on one line even when narrow.
		var copy_holder: Array[Button] = []
		var copy_code := _button("",func(): _copy_code(own_code,copy_holder[0] if not copy_holder.is_empty() else null),true,code_actions)
		copy_holder.append(copy_code)
		copy_code.name = "CopyFriendCode"
		copy_code.tooltip_text = "Copy code"
		copy_code.accessibility_name = "Copy code"
		copy_code.icon = COPY_ICON
		copy_code.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		copy_code.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		copy_code.add_theme_constant_override("icon_max_width",24)
		copy_code.custom_minimum_size = Vector2(54,54)
		copy_code.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_secondary(copy_code)
		var share_code := _button(PlayerCopy.INVITE_LINK_SHARE,func(): _share_invite(own_code),true,code_actions)
		share_code.name = "ShareInviteLink"
		share_code.tooltip_text = PlayerCopy.INVITE_LINK_SHARE
		# The share icon drops in the tighter compact layout.
		if not _compact: share_code.icon = SHARE_ICON
		share_code.custom_minimum_size.y = 54
		share_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _narrow else Control.SIZE_FILL
		_pad_labeled_icon(share_code)
		if not alias.is_empty():
			# Older versions of the game only accept the long code.
			var full := _label(PlayerCopy.FRIEND_CODE_FULL % ShareCodes.display(ShareCodes.FRIEND,page.friend_code),15,own_column)
			full.name = "OwnFriendCodeFull"
			full.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			full.add_theme_color_override("font_color",MUTED)
	var add_column := VBoxContainer.new()
	add_column.add_theme_constant_override("separation",10)
	_utility_slots[1].add_child(add_column)
	var code_label := _label("Friend code",20,add_column)
	var add_row := BoxContainer.new()
	add_row.name = "AddFriendRow"
	add_row.vertical = _narrow
	add_row.add_theme_constant_override("separation",10)
	add_column.add_child(add_row)
	_utility_rows[1] = add_row
	var field := LineEdit.new()
	field.name = "FriendCode"
	field.placeholder_text = "Enter friend code"
	# Long enough for friend-<id> or a pasted invite link.
	field.max_length = ShareCodes.MAX_INPUT
	field.text = _code
	field.editable = not _busy
	field.custom_minimum_size = Vector2(120,54)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_theme_font_size_override("font_size",18 if _compact else 20)
	_field_style(field)
	if not restore_input: field.caret_column = field.text.length()
	field.text_changed.connect(func(value: String):
		var tidy := ShareCodes.tidy_input(value)
		if tidy != value:
			field.text = tidy
			field.caret_column = tidy.length()
		_code = tidy)
	field.text_submitted.connect(func(_value: String): _act("add"))
	KeyboardLift.attach(field,code_label.text)
	add_row.add_child(field)
	if restore_input and not _busy:
		field.grab_focus()
		field.caret_column = caret
		if selection_to > selection_from: field.select(selection_from,selection_to)
	var add := _online(_button("Add friend",func(): _act("add"),not _busy and _has_code(_code),add_row))
	field.text_changed.connect(func(value: String): OfflineHold.set_enabled(add,not _busy and _has_code(value)))
	add.icon = ADD_ICON
	_secondary(add)
	_pad_labeled_icon(add)
	add.custom_minimum_size.x = 156 if _compact else 176
	add.size_flags_horizontal = Control.SIZE_SHRINK_END
	_fit_utilities()
	_scroll.set_deferred("scroll_vertical",scroll_position)
	_update_countdowns()
	if not _social_events.is_empty() and not _event_ack_pending:
		_event_ack_pending = true
		_ack_visible_events.call_deferred()

## Whether the code box holds more than its starting prefix.
static func _has_code(value: String) -> bool:
	var tidy := ShareCodes.tidy_input(value)
	return not tidy.is_empty() and tidy.to_lower() != ShareCodes.FRIEND + "-"

func _friends_inset() -> int:
	return 16 if _compact else 18

func _room_inset() -> int:
	return 12 if _compact else 24

func _utility_inset() -> int:
	return 12 if _compact else 22

## Side by side, the code columns use the top row's split and each top panel's
## padding, so they line up with the friends and room content. They stack (and
## each row stacks) when a single line would not fit its share.
func _fit_utilities() -> void:
	if not is_instance_valid(_utility_columns) or _utility_slots.size() != 2 or _utility_slots.any(func(slot: MarginContainer) -> bool: return not is_instance_valid(slot)): return
	# Leave room for the page scrollbar.
	var available := _safe_width - 16.0
	var share := (available - SPLIT_GAP) / (SPLIT_RATIO + 1.0)
	var shares: Array[float] = [share * SPLIT_RATIO, share]
	var insets: Array[int] = [_friends_inset(), _room_inset()]
	var needs: Array[float] = []
	for slot: MarginContainer in _utility_slots:
		var need := 0.0
		for column: Control in slot.get_children():
			for child: Control in column.get_children():
				var row := child as BoxContainer
				need = maxf(need,_line_width(row) if row != null and row in _utility_rows else child.get_combined_minimum_size().x)
		needs.append(need)
	var side_by_side := not _stacked and needs[0] + insets[0] * 2 <= shares[0] and needs[1] + insets[1] * 2 <= shares[1]
	_utility_columns.vertical = not side_by_side
	_utility_columns.add_theme_constant_override("separation",SPLIT_GAP if side_by_side else UTILITY_GAP_STACKED)
	for index in range(2):
		var inset := insets[index] if side_by_side else _utility_inset()
		_utility_slots[index].add_theme_constant_override("margin_left",inset)
		_utility_slots[index].add_theme_constant_override("margin_right",inset)
		var row := _utility_rows[index] as BoxContainer
		if row == null or not is_instance_valid(row): continue
		var room := (shares[index] if side_by_side else available) - inset * 2
		row.vertical = _narrow or _line_width(row) > room

## Width a BoxContainer needs to lay its children out on one line.
func _line_width(box: BoxContainer) -> float:
	var width := 0.0
	for child: Control in box.get_children():
		width += child.get_combined_minimum_size().x
	return width + box.get_theme_constant("separation") * maxi(0,box.get_child_count() - 1)

func _room_panel(page: Dictionary, parent: Node) -> void:
	var room := _card(parent,_room_inset())
	room.add_theme_constant_override("separation",6 if _compact else 8)
	var has_room := not shareable_room.is_empty() or openable_room
	var heading := HBoxContainer.new()
	room.add_child(heading)
	var caption := _label("CURRENT ROOM",18,heading)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.add_theme_color_override("font_color",MUTED)
	var room_actions := HBoxContainer.new() if _compact and openable_room else null
	if room_actions != null: room_actions.add_theme_constant_override("separation",8)
	if has_room:
		var host := _online(_button("Host a room",_host,not _busy and not client.busy,room_actions if room_actions != null else heading))
		host.add_theme_font_size_override("font_size",16)
		host.custom_minimum_size = Vector2(112,48)
		host.size_flags_horizontal = Control.SIZE_SHRINK_END
		_secondary(host,true)
	var title := _label(room_title if not room_title.is_empty() and has_room else "Current room" if has_room else "No current room",28 if _compact else 34,room)
	title.add_theme_font_override("font",_heading_font)
	if not has_room:
		_label("Choose a chapter to host, then share it with friends.",20,room).add_theme_color_override("font_color",MUTED)
	if has_room and not room_status.is_empty():
		var status := HBoxContainer.new()
		status.add_theme_constant_override("separation",12)
		room.add_child(status)
		var people := TextureRect.new()
		people.texture = USERS_ICON
		people.custom_minimum_size = Vector2(28,28)
		people.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		people.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		people.self_modulate = MUTED
		status.add_child(people)
		var detail := _label(room_status,20,status)
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail.add_theme_color_override("font_color",MUTED)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 0 if _compact else 6
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room.add_child(spacer)
	if not has_room: _online(_button("Host a room",_host,not _busy and not client.busy,room))
	if room_actions != null: room.add_child(room_actions)
	if openable_room:
		var return_button := _online(_button("Return to room",_open,not _busy and not client.busy,room_actions if room_actions != null else room))
		if room_actions != null: room_actions.move_child(return_button,0)
	if not shareable_room.is_empty():
		if FriendsClient.same_room(page.get("shared_room"),shareable_room):
			_label(RoomActions.SHARED,20,room).add_theme_color_override("font_color",MUTED)
		else:
			var share := _online(_button(RoomActions.SHARE,func(): _act("share"),not _busy,room))
			share.icon = SHARE_ICON
			_secondary(share)
			_pad_labeled_icon(share)
			var scope := _label(RoomActions.SHARE_SCOPE,18,room)
			scope.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			scope.add_theme_color_override("font_color",MUTED)
	# A room shared earlier that is not this card's room is named by its own
	# chapter, so the card's title above is never read as the shared room.
	var shared: Variant = page.get("shared_room")
	if shared is Dictionary and not FriendsClient.same_room(shared,shareable_room):
		var chapter := str(shared_room_title.call(shared)) if shared_room_title.is_valid() else ""
		var other := _label(RoomActions.SHARED + ("" if chapter.is_empty() else " · " + chapter),20,room)
		other.name = "SharedRoomLine"
		other.add_theme_color_override("font_color",MUTED)
	if page.get("shared_room") != null:
		var unshare := _online(_button(RoomActions.STOP_SHARING,func(): _act("unshare"),not _busy,room))
		_secondary(unshare)

## The requests waiting for an answer, oldest first as the page lists them.
func _incoming(page: Dictionary) -> Array[Dictionary]:
	var waiting: Array[Dictionary] = []
	for peer: Dictionary in page.get("friends",[]):
		if peer.status == "incoming": waiting.append(peer)
	return waiting

## The two tabs at the top of the left card, "Friends | Requests". They never move or change size: a request
## arriving only puts a gold count on Requests (the one new cue), cleared by opening the tab.
func _tab_row(incoming: Array[Dictionary], parent: Node) -> void:
	var ids: Array = incoming.map(func(peer: Dictionary) -> String: return str(peer.request_id))
	var marks := UnreadMarks.shared()
	# Asking first seeds a source nobody has read yet; opening the tab then marks what it shows.
	var unseen: Array = marks.unseen(UnreadSources.FRIEND_REQUESTS,ids,true)
	if _tab == TAB_REQUESTS and not unseen.is_empty():
		marks.mark_seen(UnreadSources.FRIEND_REQUESTS,ids)
		unseen = []
	var row := HBoxContainer.new()
	row.name = "FriendsTabs"
	row.add_theme_constant_override("separation",6)
	parent.add_child(row)
	for tab: String in [TAB_FRIENDS,TAB_REQUESTS]:
		var button := Button.new()
		button.name = "FriendsTab_" + tab
		button.text = "Friends" if tab == TAB_FRIENDS else "Requests"
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0,TAB_HEIGHT)
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size",18 if _compact else 20)
		button.toggle_mode = false
		_tab_style(button,tab == _tab)
		button.pressed.connect(func() -> void:
			if _tab == tab: return
			_tab = tab
			_render())
		row.add_child(button)
		if tab != TAB_REQUESTS: continue
		# Seen requests still count, quietly, in the label; unseen ones are the gold badge.
		if not incoming.is_empty() and unseen.is_empty(): button.text = "Requests · %d" % incoming.size()
		UnreadDot.show_on(button,not unseen.is_empty(),unseen.size())

## A tab of the segmented row, as the Wardrobe's All items | Owned: cream when picked, plain otherwise.
func _tab_style(button: Button, picked: bool) -> void:
	for state: String in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
		var fill := CREAM if picked else (Color.TRANSPARENT if state in ["normal","focus","disabled"] else Color("2b5550"))
		button.add_theme_stylebox_override(state,ThemeRules.rounded(fill,14,Color.TRANSPARENT if picked else Color("466e63")))
		button.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state,PAGE if picked else CREAM)

func _friend_row(peer: Dictionary, parent: Node) -> void:
	# A username shows on every row, a request too, so the player always knows who it is.
	var username: String = str(peer.username) if Usernames.valid_remote(peer.get("username")) else ""
	var status := "Online" if peer.online else "Offline"
	if peer.status == "incoming": status = PlayerCopy.USERNAME_WANTS_FRIENDS % username if not username.is_empty() else "Friend request"
	elif peer.status == "outgoing": status = "Request sent"
	var card := _card(parent,10 if _compact else 16)
	card.get_parent().size_flags_vertical = Control.SIZE_FILL
	card.get_parent().custom_minimum_size.y = 84 if _compact else 116
	var row := BoxContainer.new()
	row.vertical = _narrow
	row.add_theme_constant_override("separation",8 if _compact else 12)
	card.add_child(row)
	var avatar := TextureRect.new()
	avatar.texture = PlayerAvatar.texture_for(str(peer.player_id))
	# A row with the friend's worn look shows its saved picture (the mark until it is drawn).
	if peer.has("outfit"):
		var picture := OutfitPicture.request(peer.outfit,func(_hash: String, drawn: Texture2D) -> void: if is_instance_valid(avatar): avatar.texture = drawn)
		if picture != null: avatar.texture = picture
	avatar.custom_minimum_size = Vector2(48,48) if _compact else Vector2(64,64)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A friend's or a request's picture opens their profile once the server has profiles on (the flow sets all three); until then it is only a picture.
	var opens: Callable = profiles_on if peer.status == "accepted" else profile_refs_on
	if view_profile.is_valid() and opens.is_valid() and bool(opens.call()):
		var open := Button.new()
		open.name = "FriendRowProfile"
		open.flat = true
		open.focus_mode = Control.FOCUS_NONE
		open.accessibility_name = "Profile of %s" % _display_name(str(peer.player_id))
		open.custom_minimum_size = avatar.custom_minimum_size
		open.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for state: String in ["normal","hover","pressed","hover_pressed","focus","disabled"]: open.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		avatar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		open.add_child(avatar)
		open.pressed.connect(func(): view_profile.call(peer))
		row.add_child(open)
	else:
		row.add_child(avatar)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	identity.add_theme_constant_override("separation",5)
	row.add_child(identity)
	var shown := _display_name(str(peer.player_id))
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation",6)
	identity.add_child(name_row)
	var name_size := 20 if _compact else 24
	var heading := FriendNicknames.sentence_start(shown)
	var name_label := _label(heading,name_size,name_row)
	name_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	name_label.add_theme_font_override("font",_heading_font)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# Size the name to its text (capped) so the pencil sits right beside it and a
	# long nickname is trimmed instead of pushing the row actions off screen.
	var name_width := _heading_font.get_string_size(heading,HORIZONTAL_ALIGNMENT_LEFT,-1,name_size).x + 4.0
	# A friend with a room shows Join and Notify together, leaving less room for the name.
	var both_actions: bool = peer.status == "accepted" and peer.join_available
	var name_cap := (72.0 if both_actions else 150.0) if _compact else (120.0 if both_actions else 230.0)
	name_label.custom_minimum_size.x = minf(name_width,name_cap)
	if peer.status == "accepted":
		var opener: Array[Control] = []
		var rename := _icon_button(PENCIL_ICON,"Edit nickname",func(): _edit_nickname(peer,opener[0] if not opener.is_empty() else null),not _busy,name_row)
		opener.append(rename)
		rename.accessibility_name = "Edit nickname for %s" % shown
		rename.add_theme_constant_override("icon_max_width",20)
		# Under a nickname, the name the friend chose for themselves, so the
		# player still knows who it is.
		var chosen: String = DisplayNames.shared().chosen(str(_context.get("base_url","")),str(_context.get("player_id","")),str(peer.player_id))
		if not chosen.is_empty() and chosen != shown:
			var goes_by := _label(PlayerCopy.DISPLAY_NAME_GOES_BY % DisplayNames.short(chosen),15 if _compact else 17,name_row)
			goes_by.name = "FriendGoesBy"
			goes_by.autowrap_mode = TextServer.AUTOWRAP_OFF
			goes_by.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			goes_by.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			goes_by.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			goes_by.add_theme_color_override("font_color",MUTED)
	# The real friend code stays on its own line so a local nickname never hides
	# the identifier players share and compare.
	# Codes fade at a clipped end (names keep their ellipsis); a tap copies the full code.
	var code_button := CodeButton.new()
	code_button.name = "FriendRowCode"
	var code_id: String = Usernames.key(username) if not username.is_empty() else str(peer.player_id)
	code_button.text = ShareCodes.display(ShareCodes.FRIEND,code_id)
	code_button.hit_height = CODE_HIT_HEIGHT
	code_button.flat = true
	code_button.clip_text = true
	code_button.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	code_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	code_button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	code_button.add_theme_constant_override("icon_max_width",16)
	code_button.mouse_filter = Control.MOUSE_FILTER_PASS
	code_button.focus_mode = Control.FOCUS_ALL
	code_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_button.disabled = _busy
	code_button.tooltip_text = "Copy code"
	code_button.accessibility_name = "Copy friend code for %s" % shown
	code_button.add_theme_font_size_override("font_size",14 if _compact else 16)
	for state: String in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		code_button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	code_button.add_theme_color_override("font_color",CODE_INK)
	code_button.add_theme_color_override("font_disabled_color",CODE_INK)
	for state: String in ["hover","pressed","hover_pressed","focus"]:
		code_button.add_theme_color_override("font_"+state+"_color",CODE_INK_ACTIVE)
	for state: String in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
		code_button.add_theme_color_override("icon_"+state+"_color",Color("a6edb0"))
	identity.add_child(code_button)
	code_button.pressed.connect(func(): _copy_code(code_id,code_button,null))
	_code_fade(code_button,CARD_FILL)
	var state := HBoxContainer.new()
	# Status is display only, so taps just below the code reach its copy band.
	state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state.add_theme_constant_override("separation",8)
	identity.add_child(state)
	var dot := Panel.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.custom_minimum_size = Vector2(10,10)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.add_theme_stylebox_override("panel",ThemeRules.rounded(Color("a6edb0") if peer.online and peer.status == "accepted" else Color("96aaa4"),5))
	state.add_child(dot)
	var status_label := _label(status,16 if _compact else 20,state)
	status_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.add_theme_color_override("font_color",MUTED)
	var actions := HBoxContainer.new()
	# Keep the coral remove control clear of the neighbouring room actions.
	actions.add_theme_constant_override("separation",10 if _compact else 12)
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(actions)
	if peer.status == "incoming":
		var accept := _online(CheckCross.check("Accept","Accept friend request",func(): _act("accept",peer),"Accept"))
		accept.disabled = _busy
		actions.add_child(accept)
		# Decline asks first, so Block sits beside it on the same card.
		var decline := _online(CheckCross.cross("Decline","Decline friend request",func(): _remove = peer.duplicate(true); _render(),"Decline"))
		decline.disabled = _busy
		actions.add_child(decline)
	elif peer.status == "outgoing": _online(_icon_button(REMOVE_ICON,"Cancel request",func(): _act("remove",peer),not _busy,actions))
	else:
		# A request you sent that was accepted: the row shows a dot until this screen has shown it once.
		if peer.status == "accepted" and str(peer.player_id) in UnreadMarks.shared().raised(UnreadSources.FRIEND_ACCEPTED):
			UnreadDot.show_on(name_row, true, 0, UnreadDot.INLINE)
			if not _accepted_shown.has(str(peer.player_id)): _accepted_shown.append(str(peer.player_id))
		var action_width := 112 if _compact else 128
		if peer.join_available:
			var join := _online(_button("Join",func(): _act("join",peer),not _busy,actions))
			join.custom_minimum_size.x = action_width
			join.add_theme_font_size_override("font_size",18 if _compact else 22)
			join.set_meta("room_action","Join")
			_join_buttons.append(join)
		# Hosting alerts are a separate per-friend choice, so Notify stays beside Join.
		var notifying: bool = bool(_notification_preferences.get(str(peer.player_id),false))
		var notify := _online(_button("Notifying" if notifying else "Notify",func(): _ask_hosting_alert(peer),not _busy and event_client != null,actions))
		notify.custom_minimum_size.x = action_width
		notify.add_theme_font_size_override("font_size",18 if _compact else 22)
		notify.tooltip_text = "Turn hosting alerts on or off"
		if notifying:
			ThemeRules.selected_tab(notify)
			notify.add_theme_color_override("font_disabled_color",Color("9aaaa3"))
		else: _secondary(notify)
		_notify_buttons.append(notify)
		_online(_icon_button(REMOVE_ICON,"Remove friend",func(): _remove = peer.duplicate(true); _render(),not _busy,actions))

## Adds the Display name chip beside the title once names are on (no-op after).
func show_name_chip() -> void:
	if is_instance_valid(_name_chip) or not name_chip.is_valid() or not is_instance_valid(_title): return
	var made: Variant = name_chip.call()
	if not made is Control: return
	_name_chip = made
	_title.get_parent().add_child(_name_chip)
	_title.get_parent().move_child(_name_chip, _title.get_index() + 1)

## The screen's root control, which in-game pop-ups cover.
func page_root() -> Control:
	return _root

## The name part of this player's own friend code: their username in lowercase,
## else their short name, else "" (they share their long code).
static func _own_name_code(page: Dictionary) -> String:
	if Usernames.valid_remote(page.get("username")): return Usernames.key(str(page.username))
	return str(page.get("friend_alias","")) if ShareCodes.is_alias(page.get("friend_alias")) else ""

func _display_name(player_id: String) -> String:
	if _nicknames == null: return FriendNicknames.FALLBACK
	return _nicknames.display_name(str(_context.get("base_url","")),str(_context.get("player_id","")),player_id)

func _ask_hosting_alert(peer: Dictionary) -> void:
	if _keep_for_after_refresh(_ask_hosting_alert.bind(peer)): return
	if event_client == null or not _current() or _busy or is_instance_valid(_modal): return
	var enabled: bool = bool(_notification_preferences.get(str(peer.player_id),false))
	var friend := str(peer.player_id)
	_modal = InGameModal.open(_root,"HostingAlertModal","Hosting alerts",ShareCodes.display(ShareCodes.FRIEND,friend))
	_modal.label(("Would you like to stop alerts when %s hosts a room?" if enabled else "Do you want to be notified when %s hosts a room?") % _display_name(friend))
	if is_instance_valid(notification_transport): _modal.label("Phone notifications: Ready" if notification_transport.hosting_registered() else "Phone notifications: Not enabled")
	var confirm: Button = _modal.add_actions("Turn off" if enabled else "Notify me",func():
		_close_modal(false)
		_set_hosting_alert(peer,not enabled))
	confirm.grab_focus()

func _set_hosting_alert(peer: Dictionary, enabled: bool) -> void:
	if event_client == null or _busy or not _current(): return
	_busy = true
	_render()
	var okay: bool = await event_client.set_hosting_alert(peer,enabled)
	if not _current(): return
	if okay:
		_notification_preferences[str(peer.player_id)] = enabled
		if is_instance_valid(notification_transport): notification_transport.set_hosting_friend(str(peer.player_id),enabled,str(peer.request_id))
		_say("Hosting alerts saved" if enabled else "Hosting alerts turned off")
	else:
		_say(event_client.last_error if not event_client.last_error.is_empty() else "Hosting alerts could not be updated")
	_busy = false
	_render()

func _add_hosting_events() -> void:
	if _social_events.is_empty(): return
	var panel := _card(_content,16)
	panel.get_parent().size_flags_vertical = Control.SIZE_FILL
	_label("FRIENDS ARE HOSTING",18,panel).add_theme_color_override("font_color",MUTED)
	for event: Dictionary in _social_events:
		var peer := {"player_id":str(event.player_id),"request_id":str(event.request_id)}
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",10)
		panel.add_child(row)
		var detail := _label(FriendNicknames.sentence_start(_display_name(str(event.player_id)))+" has a room ready",20,row)
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var join := _online(_button("Join",func(): _act("join",peer),not _busy,row))
		join.custom_minimum_size.x = 120

func _ack_visible_events() -> void:
	var visible_events := _social_events.duplicate(true)
	for event: Dictionary in visible_events:
		if not _current() or not _foreground: break
		while _events_busy():
			await get_tree().process_frame
			if not _current(): break
		if not _current(): break
		await event_client.acknowledge_rendered(event)
	_event_ack_pending = false

## The events client sends one of its own requests at a time.
func _events_busy() -> bool:
	return event_client == null or event_client.busy

func _edit_nickname(peer: Dictionary, opener: Control = null) -> void:
	if _keep_for_after_refresh(_edit_nickname.bind(peer,opener)): return
	if not _current() or not _foreground or _busy or is_instance_valid(_modal): return
	var server := str(_context.get("base_url",""))
	var owner := str(_context.get("player_id",""))
	var friend := str(peer.get("player_id",""))
	_modal = InGameModal.open(_root,"NicknameModal","Friend nickname",ShareCodes.display(ShareCodes.FRIEND,friend),opener)
	var box: VBoxContainer = _modal.content
	var field_label := _label("Nickname",17,box)
	field_label.add_theme_color_override("font_color",CREAM)
	var field := LineEdit.new()
	field.name = "FriendNickname"
	field.max_length = FriendNicknames.MAX_LENGTH
	field.placeholder_text = FriendNicknames.sentence_start(FriendNicknames.FALLBACK)
	field.text = _nicknames.nickname(server,owner,friend)
	field.custom_minimum_size.y = 54
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.caret_blink = true
	for state: String in ["normal","focus","read_only"]:
		var style := ThemeRules.rounded(Color("123533"),12,UiTokens.CREAM if state == "focus" else Color("4f776d"))
		if state == "focus": style.set_border_width_all(2)
		field.add_theme_stylebox_override(state,ThemeRules.padded(style,16.0,10.0))
	field.add_theme_color_override("font_color",CREAM)
	field.add_theme_color_override("caret_color",CREAM)
	field.add_theme_color_override("font_placeholder_color",Color("7f9a92"))
	field.add_theme_font_size_override("font_size",22)
	box.add_child(field)
	var counter := _label("",15,box)
	counter.name = "NicknameCounter"
	counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	counter.add_theme_color_override("font_color",MUTED)
	var count := func(text: String): counter.text = "%d / %d" % [text.length(),FriendNicknames.MAX_LENGTH]
	count.call(field.text)
	field.text_changed.connect(count)
	KeyboardLift.attach(field,field_label.text,counter)
	_modal.add_actions("Save",func(): _save_nickname(server,owner,friend,field.text))
	field.text_submitted.connect(func(text: String): _save_nickname(server,owner,friend,text))
	field.grab_focus()
	field.caret_column = field.text.length()

func _save_nickname(server: String, owner: String, friend: String, text: String) -> void:
	if not is_instance_valid(_modal) or not _current(): return
	if not _nicknames.set_nickname(server,owner,friend,text): _say("Nickname could not be saved")
	_close_modal(false)
	_render()

func _close_modal(restore_focus: bool = true) -> void:
	if is_instance_valid(_modal): _modal.close(restore_focus)
	_modal = null

func _share_invite(player_id: String) -> void:
	InviteShare.share(player_id,share_text,clipboard_copy)

func _copy_code(player_id: String, button: Button = null, restore: Texture2D = COPY_ICON) -> void:
	var code := ShareCodes.format(ShareCodes.FRIEND,player_id)
	if code.is_empty(): return
	clipboard_copy.call(code)
	# A brief tick on the pressed control confirms the copy instead of a message.
	if button == null or not is_instance_valid(button) or not button.is_inside_tree(): return
	button.icon = CHECK_ICON
	_place_code_fade(button)
	var shown: WeakRef = weakref(button)
	get_tree().create_timer(COPY_FEEDBACK_SEC).timeout.connect(func():
		var copied: Button = shown.get_ref()
		if copied == null: return
		copied.icon = restore
		_place_code_fade(copied))

## Fades the right end of a clipped code into background, so it reads as continuing.
## Shared by the own-code field and the friend-row codes.
func _code_fade(host: Control, background: Color) -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0,Color(background,0.0))
	gradient.set_color(1,Color(background,1.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2(1,0)
	texture.width = 64
	texture.height = 4
	var fade := TextureRect.new()
	fade.name = "CodeFade"
	fade.texture = texture
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.visible = false
	fade.set_meta("fade_width",36.0 if _compact else 48.0)
	host.add_child(fade)
	host.resized.connect(_place_code_fade.bind(host))
	_place_code_fade.call_deferred(host)
	return fade

## Places a host's fade at the end of its text area, shown only while the text is clipped.
func _place_code_fade(target: Variant) -> void:
	# Deferred calls may arrive after a re-render freed the host.
	if not is_instance_valid(target): return
	var host := target as Control
	if host == null: return
	var fade := host.get_node_or_null("CodeFade") as TextureRect
	if fade == null: return
	var field := host as LineEdit
	var button := host as Button
	var style := host.get_theme_stylebox("read_only" if field != null else "normal")
	var text: String = field.text if field != null else button.text
	var font := host.get_theme_font("font")
	var text_width := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,host.get_theme_font_size("font_size")).x
	var reserve := 0.0
	if button != null and button.icon != null:
		reserve = float(button.get_theme_constant("icon_max_width")) + float(button.get_theme_constant("h_separation"))
	var text_end := host.size.x - style.get_margin(SIDE_RIGHT) - reserve
	var width := minf(float(fade.get_meta("fade_width",48.0)),maxf(0.0,text_end - style.get_margin(SIDE_LEFT)))
	# Inside the field's 1-unit border; a row code has none.
	var edge := 1.0 if field != null else 0.0
	fade.position = Vector2(text_end - width,edge)
	fade.size = Vector2(width,maxf(0.0,host.size.y - edge * 2.0))
	fade.visible = style.get_margin(SIDE_LEFT) + text_width > text_end + 0.5

## Queues an invite-link friend ID from the app; the confirmation modal is the only way to add.
func confirm_invite_link(player_id: String) -> void:
	if ShareCodes.format(ShareCodes.FRIEND,player_id).is_empty(): return
	_link_id = player_id
	_offer_link()

func _offer_link() -> void:
	if _link_id.is_empty() or not _current() or not _foreground or _busy or client.busy or is_instance_valid(_modal) or not _remove.is_empty(): return
	var friend := _link_id
	_link_id = ""
	if friend == str(_context.get("player_id","")) or friend == str(client.view().get("friend_alias","")) or friend == _own_name_code(client.view()):
		_say(PlayerCopy.FRIEND_CODE_OWN)
		return
	for peer: Dictionary in client.view().get("friends",[]):
		if peer.player_id != friend and str(peer.get("username","")).to_lower() != friend: continue
		if peer.status in ["accepted","outgoing"]:
			_say(PlayerCopy.FRIEND_ALREADY_ADDED if peer.status == "accepted" else "Request sent")
			return
	var code := ShareCodes.format(ShareCodes.FRIEND,friend)
	_modal = InGameModal.open(_root,"InviteLinkModal",PlayerCopy.INVITE_LINK_TITLE,code)
	var nickname: String = _nicknames.nickname(str(_context.get("base_url","")),str(_context.get("player_id","")),friend)
	if not nickname.is_empty(): _modal.label(PlayerCopy.INVITE_LINK_NICKNAME % nickname)
	var add: Button = _modal.add_actions("Add friend",func():
		if not is_instance_valid(_modal) or _busy: return
		var armed: Button = _modal.find_child("ModalConfirm",true,false)
		if armed == null or armed.disabled: return
		_close_modal(false)
		_code = code
		_act("add"))
	# Add friend stays the cream primary; Cancel is the outlined secondary here.
	var cancel: Button = _modal.find_child("ModalCancel",true,false)
	if cancel != null: _outlined(cancel)
	# The modal can appear right after an automatic navigation; a stray tap must not confirm.
	# Disabled first, so the connection coming back cannot arm it early; the timer arms it through the hold.
	add.disabled = true
	_online(add)
	var armed: WeakRef = weakref(add)
	get_tree().create_timer(INVITE_CONFIRM_ARM_SEC).timeout.connect(func():
		var button: Button = armed.get_ref()
		if button != null: OfflineHold.set_enabled(button,true))
	add.grab_focus()

func _outlined(button: Button) -> void:
	_secondary(button)
	for state: String in ["normal","hover","pressed","hover_pressed","disabled"]:
		ThemeRules.padded(button.get_theme_stylebox(state),20.0,8.0)
	button.add_theme_stylebox_override("focus",ThemeRules.padded(ThemeRules.rounded(Color.TRANSPARENT,14,Color("a6d9c4")),20.0,8.0))

func _host() -> void:
	if _keep_for_after_refresh(_host): return
	if not _current() or not _foreground or _busy or client.busy: return
	_busy = true
	host_requested.emit()
	close()

func _open() -> void:
	if _keep_for_after_refresh(_open): return
	if not openable_room or not _current() or not _foreground or _busy or client.busy: return
	_busy = true
	open_requested.emit()
	close()

func _refresh(manual: bool = false) -> void:
	if not _current() or not _foreground or _busy: return
	# Both social reads share the list refresh deadline; cached reads must not
	# turn repeated hints or reopening this page into extra inbox requests.
	if not client.refresh_due(manual):
		if manual: notice.emit(PlayerCopy.REFUSED_REFRESH_WAIT, false)
		return
	var before: Dictionary = client.view()
	_busy = true
	_refreshing = true
	_update_countdowns()
	_countdown.text = "Refreshing…"
	var refreshed: bool = await client.refresh(manual)
	var social_loaded := false
	if not _current():
		_refreshing = false
		return
	if event_client != null and not event_client.busy and not client.busy:
		var social: Dictionary = await event_client.inbox()
		if not _current():
			_refreshing = false
			return
		if social.get("ok",false):
			social_loaded = true
			_apply_social(social.data)
	_busy = false
	_refreshing = false
	var error: String = "" if refreshed else client.last_error
	if error.is_empty():
		_poll_error = ""
		if _foreground: _say(FriendsClient.change_notice(before,client.view()),true)
	elif manual or error != _poll_error:
		_poll_error = error
		if manual: _say(error)
		elif not error.is_empty(): poll_failed.emit(error)
	if _drawn_from() != _render_signature: _render_when_free()
	else: _update_countdowns()
	if refreshed and social_loaded and _foreground: hosting_view_ready.emit(_social_events.duplicate(true))
	_run_kept()

## Runs the tap kept while a read was out (_keep_for_after_refresh).
func _run_kept() -> void:
	var kept := _after_refresh
	_after_refresh = Callable()
	if kept.is_valid() and _current() and _foreground and not _busy: kept.call()

## A kept row action runs against the friend as the refresh left them, and is
## dropped when they are gone or their room no longer takes a join.
func _act_on_current(action: String, peer: Dictionary) -> void:
	if peer.is_empty():
		_act(action)
		return
	for current: Dictionary in client.view().get("friends",[]):
		if current.get("player_id") != peer.get("player_id"): continue
		if action == "join" and not current.get("join_available",false): return
		_act(action,current)
		return

## A tap made while the list refresh is out is kept, the latest one only, and
## runs when the refresh lands; dropping it made the first tap after opening
## Friends do nothing. Returns true when the tap was kept.
func _keep_for_after_refresh(action: Callable) -> bool:
	if not _refreshing or not _current(): return false
	_after_refresh = action
	return true

func _apply_social(data: Dictionary) -> void:
	_social_events.assign(data.get("events",[]))
	_notification_preferences.clear()
	for item: Dictionary in data.get("preferences",[]): _notification_preferences[str(item.player_id)] = item.enabled
	_events_supported = true
	if is_instance_valid(notification_transport): notification_transport.sync_hosting_preferences(data.get("preferences",[]))

## A hosting push arrived while this screen is open. Android shows no banner
## then, so read the inbox now rather than at the next list refresh.
func hosting_hint() -> void:
	if overview_host or not _current() or not _foreground or _busy or event_client == null or event_client.busy or client.busy: return
	var now := Time.get_ticks_msec()
	if now < _hint_next_ms: return
	_hint_next_ms = now + 10000
	_busy = true
	# A tap made while this read is out is kept, as during a list refresh.
	_refreshing = true
	var social: Dictionary = await event_client.inbox()
	if not _current():
		_refreshing = false
		return
	_busy = false
	_refreshing = false
	if social.get("ok",false): _apply_social(social.data)
	_render_when_free()
	if social.get("ok",false) and _foreground: hosting_view_ready.emit(_social_events.duplicate(true))
	_run_kept()

## Hands a line to the pop-up; an empty line says nothing.
func _say(text: String, news: bool = false) -> void:
	if not text.is_empty(): notice.emit(text,news)

## After a row went (Remove, Decline or Block): its hosting alerts and nickname go too.
func _forget_peer(peer: Dictionary) -> void:
	if is_instance_valid(notification_transport): notification_transport.set_hosting_friend(str(peer.player_id),false)
	_nicknames.clear_friend(str(_context.get("base_url","")),str(_context.get("player_id","")),str(peer.get("player_id","")))

## Block on the remove card asks in the shared block pop-up first; its Block sends the row through the block path.
func _ask_block(peer: Dictionary) -> void:
	if _busy or (is_instance_valid(_modal) and not _modal.is_queued_for_deletion()) or not block_player.is_valid(): return
	_modal = BlockPopup.open(self, _display_name(str(peer.get("player_id", ""))), _act.bind("block", peer)).modal

func _act(action: String, peer: Dictionary = {}) -> void:
	# Enter in the code field and a tap kept for after a refresh come here too, past the greyed buttons.
	if OfflineHold.refuse(func(text: String) -> void: _say(text)): return
	if _keep_for_after_refresh(_act_on_current.bind(action,peer)): return
	if not _current() or not _foreground or _busy: return
	_busy = true
	_render()
	var descriptor := {}
	var blocked_line := ""
	match action:
		"add":
			if await client.add_friend(_code): _code = ShareCodes.FRIEND + "-"
		"accept": await client.accept_friend(peer)
		"remove":
			if await client.remove_friend(peer): _forget_peer(peer)
			_remove = {}
		"block":
			blocked_line = await block_player.call(peer) if block_player.is_valid() else "Friends unavailable"
			if not _current(): return
			if blocked_line.is_empty():
				# The server took the row off both lists; this page drops it too.
				client.drop_row(peer)
				_forget_peer(peer)
			_remove = {}
		"share":
			var room := shareable_room.duplicate(true)
			if await client.share_room(room): room_shared.emit(room)
		"unshare": await client.share_room(null)
		"join": descriptor = await client.join_friend(peer)
	if not _current(): return
	# A request the other side changed meanwhile (taken back, answered): the list is read again, so the stale row goes.
	var changed: bool = client.last_code == "friend_request_changed"
	var failure: String = client.last_error
	if action != "join" and _foreground and (failure.is_empty() or changed) and client.refresh_due(changed):
		await client.refresh(changed)
		if not _current(): return
	_busy = false
	_say(blocked_line if action == "block" else failure if changed else client.last_error)
	if not descriptor.is_empty() and _foreground:
		join_requested.emit(descriptor)
		close()
	else: _render()

## Opens a page over this one; it closes with this page, and Back reaches it first.
func open_overlay(page: CanvasLayer) -> void:
	if is_instance_valid(_overlay): _overlay.close()
	_overlay = page
	add_child(page)

func close() -> void:
	if not _alive: return
	_alive = false
	closed.emit()
	queue_free()
