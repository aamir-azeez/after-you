extends CanvasLayer
## The one report pop-up (owner-approved board A, claude-20261011\report-sheet\v2): the kit's InGameModal with eight
## reason toggles in two columns and Send report, which stays held until a reason is picked. Every report entry point
## opens it through ReportPopup.open(parent, target, toast, on_closed): a room's Report, a friend's or duel stranger's
## profile Report, a replay's Report, a photo's Report and the duel stranger card.
##
## `target` names who is reported and how it is sent:
##   {"name": "Finn", "client": safety client, "room": {room context}[, "photo": {photo reference}]}  client.report
##   {"name": "Finn", "client": safety client, "friend": "<player id>"}                              client.report_friend
##   {"name": "",     "client": safety client, "seat": {"board", "duel_id", "seat"}}                 client.report_seat
##   {"name": "Finn", "send": Callable(reason)}  a sender that keeps its own retries and toast (the public duel card)
## "name" is the one on screen, which may be this player's nickname for them; "hide" (optional) is the name they go
## by themselves, when the caller has it. A bad name report hides that one, never the nickname (_real_names).
## The sending, the saved report and its retries stay in services/safety_client.gd. The popup closes first, then the
## report goes out and a toast says it was received, or why it was not (the client's last_error).
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Modal = preload("res://presentation/in_game_modal.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const FriendNicknames = preload("res://services/friend_nicknames.gd")
const HiddenNames = preload("res://services/hidden_names.gd")
const DisplayNames = preload("res://services/display_names.gd")
const WIDTH := 740.0
## Every reason row draws its icon in the same square and keeps the same gap before its text, whatever the glyph
## or the length of the text (an expanding icon shrank when the text was long).
const ICON_BOX := 26
const ICON_GAP := 12
## Label, reason code (the server's), line icon.
const REASONS := [
	["Sexual content", "sexual_content", preload("res://assets/ui/room/eye-off.svg")],
	["Child safety", "child_safety", preload("res://assets/ui/report/shield.svg")],
	["Threats or harassment", "harassment", preload("res://assets/ui/report/chat-alert.svg")],
	["Hateful content", "hate", preload("res://assets/ui/room/block.svg")],
	["Someone's private information", "privacy", preload("res://assets/ui/social/lock.svg")],
	["Rude or unsafe name", "bad_name", preload("res://assets/ui/social/pencil-simple.svg")],
	["Spam or ads", "spam", preload("res://assets/ui/whats_new/bell.svg")],
	["Something else", "other", preload("res://assets/ui/room/flag.svg")],
]
const ICON_COLORS := ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]

var modal: Control
var send_button: Button
var _picked := ""
var _target: Dictionary = {}
var _toast: Callable
var _root: Control

## Opens the pop-up over `parent`; returns it (go_back() closes it, as Android Back does). on_closed runs when it
## closes, sent or not.
static func open(parent: Node, target: Dictionary, toast: Callable = Callable(), on_closed: Callable = Callable()) -> CanvasLayer:
	var popup: CanvasLayer = LazyScripts.fetch("res://presentation/report_popup.gd").new()
	popup._target = target
	popup._toast = toast
	popup.name = "ReportPopup"
	parent.add_child(popup)
	popup._build(on_closed)
	return popup

## Sends `reason` for `target` through the client call that matches it. True when it was received.
static func send(target: Dictionary, reason: String) -> bool:
	if target.has("send"): return bool(await (target.send as Callable).call(reason))
	var client: RefCounted = target.client
	if target.has("friend"): return await client.report_friend(str(target.friend), reason)
	if target.has("seat"):
		var seat: Dictionary = target.seat
		return await client.report_seat(str(seat.board), str(seat.duel_id), int(seat.seat), reason)
	var photo: Variant = target.get("photo")
	return await client.report(target.room, reason, photo if photo is Dictionary else null)

func go_back() -> void:
	if is_instance_valid(modal): modal.go_back()

func _build(on_closed: Callable) -> void:
	# Over the screen it was opened from: a tie with an ancestor canvas layer is not settled by tree order.
	layer = 80
	var above := get_parent()
	while above != null and not above is CanvasLayer: above = above.get_parent()
	if above is CanvasLayer: layer = maxi(layer, (above as CanvasLayer).layer + 10)
	_root = Control.new()
	_root.name = "ReportRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	SafeArea.watch(self, _inset)
	_inset()
	var who := str(_target.get("name", "")).strip_edges()
	# "a friend" is no name: the title says "this player" instead.
	if who.to_lower() == FriendNicknames.FALLBACK.to_lower(): who = ""
	modal = Modal.open(_root, "ReportPopupCard", PlayerCopy.PUBLIC_REPORT_TITLE % who if not who.is_empty() else PlayerCopy.REPORT_POPUP_UNNAMED)
	modal.widen(WIDTH)
	var grid := GridContainer.new()
	grid.name = "ReportReasons"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	modal.content.add_child(grid)
	var group := ButtonGroup.new()
	for reason: Array in REASONS:
		grid.add_child(_reason(reason, group))
	send_button = modal.add_actions(PlayerCopy.REPORT_POPUP_SEND, _send, "")
	send_button.name = "ReportSend"
	send_button.disabled = true
	modal.refresh_focus_order()
	modal.closed.connect(func() -> void:
		if on_closed.is_valid(): on_closed.call()
		queue_free())

func _reason(reason: Array, group: ButtonGroup) -> Button:
	var button := Button.new()
	button.name = "Reason_" + str(reason[1])
	button.text = str(reason[0])
	button.toggle_mode = true
	button.button_group = group
	button.icon = _boxed(reason[2])
	button.clip_text = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_constant_override("h_separation", ICON_GAP)
	button.add_theme_font_size_override("font_size", 18)
	button.custom_minimum_size = Vector2(0, 56)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeRules.outlined_tab(button)
	for key: String in ICON_COLORS: button.add_theme_color_override(key, UiTokens.CREAM)
	var code := str(reason[1])
	button.toggled.connect(func(on: bool) -> void:
		if on: _pick(code))
	return button

## The icon drawn at exactly ICON_BOX square (a copy, so the shared icon keeps its own size).
static func _boxed(icon: Texture2D) -> Texture2D:
	var copy := icon.duplicate() as DPITexture
	copy.set_size_override(Vector2i(ICON_BOX, ICON_BOX))
	return copy

func _pick(code: String) -> void:
	_picked = code
	send_button.disabled = false

## The card sits in the safe area; its dim still reaches every edge (the modal bleeds it).
func _inset() -> void:
	if is_instance_valid(_root): SafeArea.inset(_root, SafeArea.rect(get_viewport()))

func _send() -> void:
	if _picked.is_empty() or not is_instance_valid(modal): return
	var reason := _picked
	var target := _target
	var toast := _toast
	modal.close(false)
	_deliver(target, reason, toast)

## Runs on after the card is gone, so a late answer still gets its toast.
static func _deliver(target: Dictionary, reason: String, toast: Callable) -> void:
	var ok: bool = await send(target, reason)
	# A reported name goes quiet on this phone at once; the server hides it for everyone after two reporters.
	if ok and reason == "bad_name":
		for real: String in _real_names(target):
			if real.to_lower() not in [FriendNicknames.FALLBACK.to_lower(), PlayerCopy.PUBLIC_A_PLAYER.to_lower()]: HiddenNames.hide(real)
	if target.has("send") or not toast.is_valid(): return
	toast.call(PlayerCopy.SAFETY_SCREEN_258F2B933FD3 if ok else str((target.client as RefCounted).last_error))

## The names the reported player goes by themselves: "hide" when the caller has it; else, where the name on screen is
## a nickname here, what that friend calls themselves; else the name on screen.
static func _real_names(target: Dictionary) -> Array:
	var given := str(target.get("hide", "")).strip_edges()
	if not given.is_empty(): return [given]
	var who := str(target.get("name", "")).strip_edges()
	var peer := str(target.get("friend", (target.get("room", {}) as Dictionary).get("peer_id", "")))
	var called: Array = FriendNicknames.new().friends_called(who).filter(func(entry: Dictionary) -> bool: return peer.is_empty() or entry.friend == peer)
	if called.is_empty(): return [who]
	return called.map(func(entry: Dictionary) -> String: return DisplayNames.shared().chosen(entry.server, entry.owner, entry.friend))
