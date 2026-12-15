extends CanvasLayer
const PlayerCopy = preload("res://presentation/player_copy.gd")
## Explicit community rules, reporting and blocking. Back stays available.
const Client = preload("res://services/safety_client.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const BACK_ICON = preload("res://assets/ui/back.svg")
const SafeArea = preload("res://presentation/safe_area.gd")
const Modal = preload("res://presentation/in_game_modal.gd")
const RulesCard = preload("res://presentation/kit/rules_card.gd")
const ContactButton = preload("res://presentation/kit/contact_button.gd")
const ContactUs = preload("res://services/contact_us.gd")
const REASONS := [["Sexual content", "sexual_content"], ["Child safety", "child_safety"], ["Threats or harassment", "harassment"], ["Hateful content", "hate"], ["Someone's private information", "privacy"], ["Other inappropriate content", "other"]]
var client: RefCounted
var context: Dictionary = {}
var terms_only := false
## A friend's id when the page opens straight on their report (Friends profile): reasons, then client.report_friend.
var friend_id := ""
## A public duel stranger's seat {board, duel_id, seat} when the page opens on their report (a duel result's profile); the server names no id.
var seat_report: Dictionary = {}
## A room's Report or Block button (room context): "report" opens on the reasons, "block" on the question, over the
## screen it was opened from, never on the community page ("" = that page, as Settings opens it). Cancel closes.
var open_on := ""
var _closed: Callable
var _blocked: Callable
var _root: Control
var _margin: MarginContainer
var _content: VBoxContainer
var _owner_context: Dictionary = {}
var _alive := true
var _busy := false
var _message := ""
var _page := "home"
var _photo: Variant = null
var _heading_font: FontVariation
## Rules only (the photo flow): the rules as a card over the photo (rules_card.gd), never a full page.
var _card: Control
var _just_accepted := false

func _init(service: RefCounted = null, room: Dictionary = {}, on_closed: Callable = Callable(), on_blocked: Callable = Callable(), rules_only: bool = false) -> void:
	client = service
	context = room.duplicate(true)
	_closed = on_closed
	_blocked = on_blocked
	terms_only = rules_only

func _ready() -> void:
	layer = 50
	# Over the screen it was opened from: an ancestor canvas layer at 50 or more (Friends, the room hub) is a tie
	# that tree order does not settle across parents, and the page would draw and take taps behind it.
	var above := get_parent()
	while above != null and not above is CanvasLayer: above = above.get_parent()
	if above is CanvasLayer: layer = maxi(layer, (above as CanvasLayer).layer + 10)
	_owner_context = client._context()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = Theme.new()
	# Match the Friends screen: Nunito at weight 600 for body text, Fredoka for the title.
	var body := FontVariation.new()
	body.base_font = preload("res://assets/fonts/nunito.ttf")
	body.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):600.0}
	_root.theme.default_font = body
	_heading_font = FontVariation.new()
	_heading_font.base_font = preload("res://assets/fonts/fredoka.ttf")
	_heading_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"):600.0}
	_root.theme.default_font_size = 20
	_root.theme.set_color("font_color", "Label", Color("eceddb"))
	ThemeRules.install_buttons(_root.theme)
	add_child(_root)
	if terms_only:
		_card = Modal.open(_root, "RulesCard", "Community & privacy")
		_card.widen(RulesCard.WIDTH)
		RulesCard.pips(_card.header)
		_card.header.find_child("ModalClose", true, false).visible = false
		_card.back_step = func() -> bool:
			close()
			return true
		_content = _card.content
		_render()
		if not _owner_context.is_empty(): await _load()
		return
	var background := ColorRect.new()
	background.color = Color("123936")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(background)
	# Under a camera cutout too, like every full-screen dim (SafeArea.bleed).
	SafeArea.bleed(background)
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_margin.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 12)
	scroll.add_child(_content)
	SafeArea.watch(self, _layout)
	_layout()
	if not _owner_context.is_empty() and not Client.valid_room(context): open_on = ""
	if _direct(): _page = open_on if open_on in ["report", "block"] else "report"
	_render()
	if not _owner_context.is_empty(): await _load()

func _layout() -> void:
	if not is_instance_valid(_margin): return
	var rect := get_viewport().get_visible_rect()
	var safe := SafeArea.rect(get_viewport())
	var side := maxi(20, int((safe.size.x - 780) * 0.5))
	SafeArea.pad(_margin, rect, safe, side, 24, side, 24)

func _current() -> bool:
	return _alive and is_inside_tree() and client._context() == _owner_context

func _process(_delta: float) -> void:
	if _alive and not _current(): close()

func _label(text: String, size: int = 20) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	_content.add_child(label)
	return label

func _button(text: String, action: Callable, enabled: bool = true, emphasis: String = "") -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 54
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.disabled = not enabled
	button.pressed.connect(action)
	if emphasis == "secondary": ThemeRules.secondary(button)
	elif emphasis != "primary" and (text == "Back" or text.begins_with("Back to ")): ThemeRules.danger(button,BACK_ICON)
	_content.add_child(button)

func _render() -> void:
	if not is_instance_valid(_content): return
	if terms_only:
		_render_card()
		return
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_label("Community & privacy", 32).add_theme_font_override("font", _heading_font)
	if not _message.is_empty(): _label(_message)
	if _busy:
		_label(PlayerCopy.photo_words(PlayerCopy.SAFETY_SCREEN_BF2F0442C98C, PlayerCopy.SAFETY_SCREEN_BF2F0442C98C_NO_PHOTOS))
		_button("Back", close)
		return
	if _page == "report":
		_label("Report this photo" if _photo is Dictionary else "Report this player", 25)
		_label(PlayerCopy.SAFETY_SCREEN_25F225BDB8EB)
		for reason: Array in REASONS: _button(reason[0], func(): _report(reason[1]))
		_button("Cancel", close if _direct() else func(): _page = "home"; _render())
		return
	if _page == "done":
		_button("Back", close)
		return
	if _page == "block":
		_label("Block this player?", 25)
		_label(PlayerCopy.photo_words(PlayerCopy.SAFETY_SCREEN_2FEE2DCBAAB6, PlayerCopy.SAFETY_SCREEN_2FEE2DCBAAB6_NO_PHOTOS))
		_button("Block player", _block)
		_button("Cancel", close if open_on == "block" else func(): _page = "home"; _render())
		return
	if _page == "clear_report":
		_label(PlayerCopy.SAFETY_SCREEN_9922536928E7, 25)
		_label(PlayerCopy.SAFETY_SCREEN_EA0ECD988D13)
		_button("Clear local report request", _clear_report)
		_button("Keep checking it", func(): _page = "home"; _render())
		return
	_label(PlayerCopy.SAFETY_SCREEN_FC4E2885E0D5)
	_button("Read community rules", func(): _open_link("/community-rules"),true,"secondary")
	_button("Privacy policy", func(): _open_link("/privacy"),true,"secondary")
	_content.add_child(ContactButton.new(ContactUs.ref_for("settings", str(_owner_context.get("player_id", "")))))
	_button("Account deletion information", func(): _open_link("/account-deletion"),true,"secondary")
	if _owner_context.is_empty():
		_label(PlayerCopy.SAFETY_SCREEN_CEE9D4103053)
	elif not client.config.is_empty():
		if client.terms_accepted: _label(PlayerCopy.SAFETY_SCREEN_BC57296AFA63)
		else:
			_label(PlayerCopy.SAFETY_SCREEN_14484BCCA0FD)
			_button("I accept the community rules", _accept)
	if not _owner_context.is_empty() and not terms_only:
		var pending: Dictionary = client.pending_report()
		if not pending.is_empty():
			_label(PlayerCopy.SAFETY_SCREEN_D83D834525F5)
			_button("Check saved report", func(): _report_request(false))
			# Hidden while the last refusal is one that sending again cannot change.
			if client.retry_helps: _button("Retry same report", func(): _report_request(true))
			_button("Clear local report request…", func(): _page = "clear_report"; _render())
		if Client.valid_room(context):
			var photos: Array = context.get("photos", [])
			for index in range(photos.size()):
				var photo: Dictionary = photos[index].duplicate(true)
				_button("Report photo " + str(index + 1), func(): _photo = photo; _page = "report"; _render(), pending.is_empty())
		var blocked: Array = client.blocked_players()
		if not blocked.is_empty():
			_label("Players you blocked", 25)
			_label(PlayerCopy.SAFETY_SCREEN_7C2E596D74AB)
			for index in range(blocked.size()):
				var player: String = blocked[index]
				_button("Unblock player " + str(index + 1) + " · " + player.substr(0, 6), func(): _unblock(player))
		# Strangers blocked from public duels: no id reaches this phone, so they are named as the duel showed them.
		if blocked.is_empty() and not client.duel_blocks.is_empty(): _label("Players you blocked", 25)
		for item: Dictionary in client.duel_blocks:
			var handle: String = item.handle
			_button(PlayerCopy.PUBLIC_UNBLOCK % (item.label if not str(item.label).is_empty() else PlayerCopy.PUBLIC_BLOCKED_PLAYER), func(): _unblock_duel(handle))
	if not _owner_context.is_empty(): _button("Check again", _load,true,"secondary")
	_button(PlayerCopy.photo_words("Back to your photo", "Back") if terms_only else "Back",close,true,"primary" if terms_only else "")

## The rules card: before Accept, Back to your photo and I accept; while it checks, the same card with both held
## (Checking…), never a red Back; after Accept, only a cream Back to your photo.
func _render_card() -> void:
	for child: Node in _content.get_children():
		if child == _card.header: continue
		_content.remove_child(child)
		child.queue_free()
	RulesCard.rules(_content)
	_content.add_child(RulesCard.links(_open_link))
	var known: bool = not _owner_context.is_empty() and not client.config.is_empty()
	if not _busy and known and client.terms_accepted:
		_content.add_child(RulesCard.accepted(PlayerCopy.SAFETY_SCREEN_98CB7DC115E5 if _just_accepted else PlayerCopy.SAFETY_SCREEN_BC57296AFA63))
		_content.add_child(RulesCard.actions([[PlayerCopy.photo_words("Back to your photo", "Back"), close, true, "RulesBack"]]))
		_card.refresh_focus_order()
		return
	var line: String = PlayerCopy.photo_words(PlayerCopy.SAFETY_SCREEN_BF2F0442C98C, PlayerCopy.SAFETY_SCREEN_BF2F0442C98C_NO_PHOTOS) if _busy else _message if not _message.is_empty() else PlayerCopy.SAFETY_SCREEN_CEE9D4103053 if _owner_context.is_empty() else PlayerCopy.SAFETY_SCREEN_14484BCCA0FD
	var note := RulesCard.note(line)
	_content.add_child(note)
	RulesCard.keep_room(note)
	if _owner_context.is_empty():
		_content.add_child(RulesCard.actions([[PlayerCopy.photo_words("Back to your photo", "Back"), close, true, "RulesBack"]]))
	else:
		# A check that could not finish leaves nothing to accept yet: Check again asks afresh.
		var go: Array = ["I accept the community rules", _accept, true, "RulesAccept"] if known or _busy else ["Check again", _load, true, "RulesAccept"]
		var row := RulesCard.actions([[PlayerCopy.photo_words("Back to your photo", "Back"), close, false, "RulesBack"], go])
		_content.add_child(row)
		RulesCard.hold(row, _busy, "RulesAccept", go[0])
	_card.refresh_focus_order()

func _load() -> void:
	if _busy or not _current(): return
	_busy = true
	_render()
	# Its requests wait their turn in the app's request queue.
	var ok: bool = await client.check_terms()
	if ok and not terms_only: ok = await client.refresh_blocks()
	if not _current(): return
	_busy = false
	_message = "" if ok else client.last_error
	_render()

func _accept() -> void:
	if _busy or not _current(): return
	_busy = true
	_render()
	var ok: bool = await client.accept_rules()
	if not _current(): return
	_busy = false
	_just_accepted = ok
	_message = PlayerCopy.SAFETY_SCREEN_98CB7DC115E5 if ok else client.last_error
	_render()

func _unblock_duel(handle: String) -> void:
	if _busy or not _current(): return
	_busy = true
	_render()
	var ok: bool = await client.unblock_duel(handle)
	if not _current(): return
	_busy = false
	_message = "" if ok else client.last_error
	_render()

## Whether the page opened straight on a profile's report (by id or by seat), not from the safety home.
func _direct() -> bool:
	return not friend_id.is_empty() or not seat_report.is_empty() or not open_on.is_empty()

func _report(reason: String) -> void:
	if _busy or not _current(): return
	_busy = true
	_render()
	var ok: bool
	if not seat_report.is_empty(): ok = await client.report_seat(str(seat_report.board), str(seat_report.duel_id), int(seat_report.seat), reason)
	elif friend_id.is_empty(): ok = await client.report(context, reason, _photo)
	else: ok = await client.report_friend(friend_id, reason)
	if not _current(): return
	_busy = false
	_page = "done" if _direct() else "home"
	friend_id = ""
	seat_report = {}
	_message = PlayerCopy.SAFETY_SCREEN_258F2B933FD3 if ok else client.last_error
	_render()

func _report_request(retry: bool) -> void:
	if _busy or not _current(): return
	_busy = true
	_render()
	var ok: bool = await client.retry_report() if retry else await client.check_report()
	if not _current(): return
	_busy = false
	_message = PlayerCopy.SAFETY_SCREEN_EB1718025BA7 if ok else client.last_error
	_render()

func _clear_report() -> void:
	_message = PlayerCopy.SAFETY_SCREEN_084C3C974A7B if client.clear_pending_report() else client.last_error
	_page = "home"
	_render()

func _block() -> void:
	if _busy or not _current(): return
	_busy = true
	_render()
	var ok: bool = await client.block(context)
	if not _current(): return
	_busy = false
	if ok:
		_alive = false
		client.invalidate()
		if _blocked.is_valid(): _blocked.call()
		elif _closed.is_valid(): _closed.call()
		queue_free()
	else:
		_page = "done" if _direct() else "home"
		_message = client.last_error
		_render()

func _unblock(player: String) -> void:
	if _busy or not _current(): return
	_busy = true
	_render()
	var ok: bool = await client.unblock(player)
	if not _current(): return
	_busy = false
	_message = PlayerCopy.SAFETY_SCREEN_FEB4A4F8B768 if ok else client.last_error
	_render()

func _open_link(path: String) -> void:
	if not client.open_public(path): _message = PlayerCopy.SAFETY_SCREEN_99C248C9E5D3; _render()

func close() -> void:
	if not _alive: return
	_alive = false
	client.invalidate()
	if _closed.is_valid(): _closed.call()
	queue_free()

func _exit_tree() -> void:
	_alive = false
	if client != null: client.invalidate()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_WM_CLOSE_REQUEST] and _alive and is_instance_valid(client): close()
