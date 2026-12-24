extends Node
const UiTokens = preload("res://presentation/ui_tokens.gd")
const Typed = preload("res://services/typed_values.gd")
## Settings: one page with the player's spirit and the page title on top, a
## rail of categories on the left (each with a live summary) and the chosen
## category's rows on a cream panel on the right. Every row comes from the
## table in presentation/settings_rows.gd and is drawn by the shared builders
## in presentation/settings_kit.gd. Only a licence's full text is a screen of
## its own. It also saves the photo prompt preference that a chapter room's
## photo card changes.
##
## Main hosts it as a child. Settings live in saves; the flow keeps only the
## page it has open (the category on show and the rows drawn), and lets go of
## it when the page leaves the overlay. A change saves through
## saves.update_values, then Main's _apply_settings puts it into the world, HUD,
## sound and presence (a new setting with a runtime effect needs a line there);
## a failed save puts the row back and says so. The flow asks Main to go Home
## through home_requested, and reads Main only through this host contract (read
## at call time, so Main or a test can swap a service):
## - services: saves, _apply_settings, _play_store_enabled, identity_data, api,
##   secrets, get_tree, soundscape (tap_haptic: a flipped tile's tick and
##   a turned spirit's)
## - screen: mode, overlay, ui, _clear_overlay, _back_button, _card,
##   _label, _toast
## - flows (flow to flow, through the rows table): notification_flow
##   (reconcile, status_line, turn_notifications_on, set_turn_notifications,
##   turn_requests_on, set_turn_requests, friend_alerts_on, set_friend_alerts, turn_off), account_flow (panel_state,
##   identity_unread and the Account & recovery actions), store_flow
##   (restore_purchases, show_tester_switches, show_store_from_settings),
##   _open_safety, _open_whats_new_card
## Main opens it through show_settings(category) (the Home cog, Safety's return,
## Photo transfer's return, Android Back from a licence or Tester switches, and the
## settings_requested signals of StoreFlow and AccountFlow, which land on
## Account & recovery). show_graphics_settings() and show_licenses() open their
## categories. NotificationFlow calls refresh() when the service changes, and
## Main when a secure identity read or a new identity finishes.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const LocalSave = preload("res://services/local_save.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const InGameModal = preload("res://presentation/in_game_modal.gd")
const ControlTheme = preload("res://presentation/control_theme.gd")
const Rows = preload("res://presentation/settings_rows.gd")
const Kit = preload("res://presentation/settings_kit.gd")
const Spirit = preload("res://presentation/settings_spirit.gd")
const TouchInput = preload("res://presentation/touch_input.gd")
const PollenMark = preload("res://presentation/kit/pollen_mark.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const CREAM := UiTokens.CREAM
## Main's modes on these screens.
const MODE_SETTINGS := "settings"
const MODE_LICENSE_TEXT := "license_text"
## The categories, for callers that open one.
const EVERYDAY := Rows.EVERYDAY
const PLAY := Rows.PLAY
const GRAPHICS := Rows.GRAPHICS
const FRIENDS := Rows.FRIENDS
const ACCOUNT := Rows.ACCOUNT
const ABOUT := Rows.ABOUT
## The page at its 1280x720 base: side margins, the rail's width, the gap
## between rail and panel, and below this panel width a choice stacks under its text.
const MARGIN_X := 58
const RAIL_WIDTH := 262
const GAP := 24
const STACK_BELOW := 640.0

signal home_requested
## Settings left the screen, by any way out (a moment for cloud save to catch up).
signal closed

var host: Node
## The open page, or empty. Freed with the overlay; see _forget().
var _page: Control
var _category := ""
var _categories: Array[Dictionary] = []
var _rows: Array[Dictionary] = []
var _rail: Dictionary = {}
var _title: Label
var _head: HBoxContainer
## The title row's reset, for a category that has one.
var _reset: Button
## A confirm_on question while it is up.
var _confirm_modal: Control
var _list: VBoxContainer
var _scroll: ScrollContainer
var _fade: Control
var _spirit: Control
## The rows on show and their controls, for refresh().
var _live: Array[Dictionary] = []
## Bumped whenever the panel is drawn again; a late answer checks it.
var _view := 0
## The licence row a licence's text returns to.
var _license_row := ""
## The ids of the category's rows drawn now (visible_if held), so refresh()
## can tell when that set changes; and whether a redraw waits for a finger.
var _shown_ids := PackedStringArray()
var _redraw_waiting := false

func _init(main: Node = null) -> void:
	host = main

## Opens Settings on a category (Everyday unless one is named). reveal: a row
## to scroll into view.
func show_settings(category: String = EVERYDAY, reveal: String = "") -> void:
	host.mode = MODE_SETTINGS
	host._clear_overlay()
	_categories = Rows.categories(host)
	_rows = Rows.rows(host)
	if Rows.category(_categories, category).is_empty(): category = EVERYDAY
	_build_page()
	_select(category, reveal)

## Older entry points: Graphics and the licences are categories now.
func show_graphics_settings() -> void:
	show_settings(GRAPHICS)

func show_licenses() -> void:
	show_settings(ABOUT, _license_row)

func is_open() -> bool:
	return host.mode == MODE_SETTINGS and is_instance_valid(_page) and _page.is_inside_tree() and not _page.is_queued_for_deletion()

func category() -> String:
	return _category if is_open() else ""

func showing(id: String) -> bool:
	return is_open() and _category == id

## The inline box under an action row on show, or null.
func detail(row_id: String) -> VBoxContainer:
	if not is_open(): return null
	var block := _list.find_child(row_id + "Block", true, false)
	return block.get_node("DetailPad/Detail") as VBoxContainer if block != null else null

## A late answer may draw only into the panel it started on.
func view_token() -> int:
	return _view

func view_current(token: int) -> bool:
	return is_open() and token == _view

func _forget() -> void:
	if _page != null: closed.emit()
	_page = null
	_reset = null
	_fade = null
	_live.clear()
	_rail.clear()
	_rows.clear()
	_categories.clear()

func _build_page() -> void:
	var page := Control.new()
	page.name = "SettingsPage"
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.tree_exiting.connect(_forget)
	var backdrop := ColorRect.new()
	backdrop.name = "SettingsBackdrop"
	backdrop.color = Kit.PAGE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The page colour reaches every edge; the content stays in the safe area.
	SafeArea.bleed(backdrop)
	page.add_child(backdrop)
	var frame := MarginContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var compact: bool = host.overlay.size.y < 640.0
	_fit_frame(frame, compact)
	page.add_child(frame)
	# A window that changes size (split screen, freeform) centres the page again.
	SafeArea.watch(page, func() -> void: _fit_frame.call_deferred(frame, compact))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16 if compact else 30)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(column)
	column.add_child(_header(compact))
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", GAP)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(body)
	body.add_child(_rail_list())
	body.add_child(_panel())
	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.alignment = BoxContainer.ALIGNMENT_END
	var mark := Kit.label(PlayerCopy.SETTINGS_WORDMARK, 20, Kit.MUTED, 600, true)
	mark.name = "Wordmark"
	footer.add_child(mark)
	column.add_child(footer)
	host.overlay.add_child(page)
	_page = page

## The page's margins. A tall screen centres a page of a phone's height
## (SafeArea.PAGE_HEIGHT); a phone keeps the usual spacing.
func _fit_frame(frame: MarginContainer, compact: bool) -> void:
	if not is_instance_valid(frame) or not is_instance_valid(host) or not is_instance_valid(host.overlay): return
	var height: float = host.overlay.size.y
	var top := SafeArea.centred(height, SafeArea.PAGE_HEIGHT, 16 if compact else 30)
	var bottom := SafeArea.centred(height, SafeArea.PAGE_HEIGHT, 14 if compact else 36)
	for side: Array in [["left", MARGIN_X], ["right", MARGIN_X], ["top", top], ["bottom", bottom]]:
		frame.add_theme_constant_override("margin_" + side[0], side[1])

func _header(compact: bool) -> Control:
	var header := HBoxContainer.new()
	header.name = "SettingsHeader"
	header.add_theme_constant_override("separation", 18)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var spirit := Spirit.new(_reduced_motion())
	if compact: spirit.custom_minimum_size = Vector2(54, 75)
	# Turning the spirit by hand starts with the usual light tick.
	spirit.turn.grabbed.connect(_tap_haptic)
	header.add_child(spirit)
	_spirit = spirit
	var titles := VBoxContainer.new()
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	titles.add_theme_constant_override("separation", 4)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := Kit.label(PlayerCopy.MAIN_0FEE4C6E23F4, 30 if compact else 36, Kit.CREAM, 600, true)
	title.name = "SettingsTitle"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(title)
	titles.add_child(Kit.label(PlayerCopy.SETTINGS_SAVED, 17, Kit.MUTED, 500))
	header.add_child(titles)
	var done: Button = host._back_button(PlayerCopy.SETTINGS_DONE, home_requested.emit)
	done.name = "SettingsDone"
	# Done lines up with the title, not with the spirit's middle.
	var corner := MarginContainer.new()
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.add_theme_constant_override("margin_top", 0 if compact else 18)
	corner.add_child(done)
	header.add_child(corner)
	Kit.style_done(done)
	done.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if not compact else Control.SIZE_SHRINK_CENTER
	return header

func _rail_list() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "SettingsRail"
	scroll.custom_minimum_size.x = RAIL_WIDTH
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ControlTheme.touch_scroll(scroll)
	Kit.style_scroll(scroll, false)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 9)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_rail.clear()
	for entry: Dictionary in _categories:
		var item := Kit.rail_item(entry, Rows.summary(entry, _rows, _value))
		item.pressed.connect(_open_category.bind(str(entry.id)))
		list.add_child(item)
		_rail[entry.id] = item
	return scroll

func _panel() -> Control:
	var panel := PanelContainer.new()
	panel.name = "SettingsPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := Kit.rounded(Kit.PANEL, 20)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 20
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", style)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	panel.add_child(stack)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	_title = Kit.label("", 28, Kit.INK, 600, true)
	_title.name = "PanelTitle"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_title)
	_head = head
	var title_pad := MarginContainer.new()
	title_pad.add_theme_constant_override("margin_left", Kit.ROW_PAD)
	title_pad.add_theme_constant_override("margin_right", Kit.ROW_PAD)
	title_pad.add_child(head)
	stack.add_child(title_pad)
	_scroll = ScrollContainer.new()
	_scroll.name = "SettingsRows"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ControlTheme.touch_scroll(_scroll)
	Kit.style_scroll(_scroll, true)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 0)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	# Only the panel scrolls, and only down. A soft fade at its bottom edge
	# says more lies below, until the end is reached.
	var area := Control.new()
	area.name = "SettingsRowsArea"
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	area.add_child(_scroll)
	_fade = Kit.bottom_fade()
	area.add_child(_fade)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_value: float): _update_fade())
	_scroll.get_v_scroll_bar().changed.connect(_update_fade)
	stack.add_child(area)
	return panel

func _open_category(id: String) -> void:
	if id != _category: _select(id)

## Shows a category: the rail marks it and the panel draws its rows, once.
func _select(id: String, reveal: String = "") -> void:
	if not is_instance_valid(_page): return
	_category = id
	var entry := Rows.category(_categories, id)
	for key: String in _rail: Kit.select_rail_item(_rail[key], key == id)
	_title.text = str(entry.title)
	var reset: Dictionary = entry.get("reset", {})
	if is_instance_valid(_reset):
		_head.remove_child(_reset)
		_reset.queue_free()
	_reset = null
	if not reset.is_empty():
		_reset = Kit.reset_button(str(reset.label))
		_reset.name = "Reset" + id.capitalize().replace(" ", "")
		_reset.pressed.connect(_confirm_reset)
		_head.add_child(_reset)
	_build_rows(Rows.in_category(_rows, id))
	if entry.has("on_open"): entry.on_open.call()
	refresh()
	if not reveal.is_empty(): _reveal.call_deferred(reveal)

## keep_scroll: a redraw of the same category keeps its place.
func _build_rows(rows: Array[Dictionary], keep_scroll: bool = false) -> void:
	_view += 1
	_live.clear()
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if not keep_scroll: _scroll.scroll_vertical = 0
	var stacked := _panel_width() < STACK_BELOW
	# On/off settings are tiles, two to a row, above every other row. A page whose
	# sliders follow them (Everyday) fits three tiles across in tighter cards, so
	# the sliders are in view on open.
	var tiles := rows.filter(func(row: Dictionary) -> bool: return row.kind == Rows.TOGGLE)
	if not tiles.is_empty():
		var fit_sliders := not stacked and tiles.size() == 3 and rows.any(func(row: Dictionary) -> bool: return row.kind == Rows.SLIDER)
		var grid := Kit.tile_grid(3 if fit_sliders else 2)
		for row: Dictionary in tiles:
			var tile := _row_control(row, stacked, fit_sliders)
			grid.add_child(tile)
			_hold_online(row, tile)
			_live.append({"row": row, "control": tile})
		_list.add_child(Kit.pad(grid, Kit.ROW_PAD, 6))
	var previous: Dictionary = {}
	for row: Dictionary in rows:
		if row.kind == Rows.TOGGLE: continue
		if row.get("danger", false) or (previous.is_empty() and not tiles.is_empty()): _list.add_child(Kit.separation())
		elif not previous.is_empty(): _list.add_child(Kit.divider())
		var control := _row_control(row, stacked)
		_list.add_child(control)
		_hold_online(row, control)
		_live.append({"row": row, "control": control})
		previous = row
	_shown_ids = _visible_ids()
	_update_fade.call_deferred()

## A row that needs the server (`online`) is greyed while the phone is
## offline and says why on a tap (presentation/offline_hold.gd).
func _hold_online(row: Dictionary, control: Control) -> void:
	if not row.get("online", false): return
	var target := control.find_child(str(row.id), true, false)
	if target is BaseButton: OfflineHold.hold(target)

## The ids of the category's own rows whose visible_if holds now (expanded
## rows follow their parent, so they are not read again).
func _visible_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for row: Dictionary in _rows:
		if row.category == _category and Rows.shown(row): ids.append(str(row.id))
	return ids

## Draws the category again when the rows it shows changed (an identity that
## finished loading while Account & recovery is open), keeping the scroll
## position and the focused row. Waits while a finger is on a row.
func _redraw_rows() -> void:
	if _redraw_waiting: return
	if TouchInput.press_held(_list):
		_redraw_waiting = true
		await TouchInput.until_released(_list)
		_redraw_waiting = false
		if is_open(): refresh()
		return
	var scroll := _scroll.scroll_vertical
	var focused := get_viewport().gui_get_focus_owner()
	var focus_name := str(focused.name) if focused != null and _list.is_ancestor_of(focused) else ""
	var view := _view
	_build_rows(Rows.in_category(_rows, _category), true)
	refresh()
	# The new rows have no layout until the next frame; the scroll may have
	# been clamped meanwhile. Focus comes back by node name (row ids; an inline
	# detail's own buttons have none and are let go).
	await get_tree().process_frame
	if not is_open() or _view != view + 1: return
	_scroll.scroll_vertical = scroll
	var again := _list.find_child(focus_name, true, false) as Control if not focus_name.is_empty() else null
	if again != null and again.focus_mode != Control.FOCUS_NONE: again.grab_focus()

func _update_fade() -> void:
	if not is_open() or not is_instance_valid(_fade): return
	var bar := _scroll.get_v_scroll_bar()
	_fade.visible = bar.max_value - bar.page - bar.value > 1.0

## The panel's width for its rows, from the page's own measures.
func _panel_width() -> float:
	return host.overlay.size.x - MARGIN_X * 2 - RAIL_WIDTH - GAP - 36.0 - Kit.ROW_PAD * 2

func _row_control(row: Dictionary, stacked: bool, compact: bool = false) -> Control:
	var id := str(row.id)
	var shown_row := row.duplicate()
	shown_row.label = Rows.text(row.get("label", ""))
	shown_row.note = Rows.text(row.get("note", ""))
	match str(row.kind):
		Rows.TOGGLE:
			var holder := Kit.toggle_tile(shown_row, bool(_value(row)), row.get("icon"), compact)
			var toggle := holder.get_node(id) as CheckButton
			toggle.toggled.connect(func(on: bool): _change(row, on))
			(holder.find_child("Switch", true, false) as Kit.Switch).reduced = _reduced_motion()
			return holder
		Rows.LOOK:
			var suggested: String = str(row.suggested.call())
			var holder := Kit.look_row(shown_row, str(_value(row)), suggested, stacked, _panel_width())
			for option: Button in Kit.options(holder.find_child(id, true, false)):
				option.pressed.connect(_change.bind(row, str(option.get_meta("value"))))
			return holder
		Rows.KNOB:
			var holder := Kit.switch_row(shown_row, bool(_value(row)))
			var knob := holder.find_child(id, true, false) as CheckButton
			knob.toggled.connect(func(on: bool): _change(row, on))
			(holder.find_child("Switch", true, false) as Kit.Switch).reduced = _reduced_motion()
			return holder
		Rows.CHOICE:
			var holder := Kit.choice_row(shown_row, str(_value(row)), stacked)
			for option: Button in Kit.options(holder.find_child(id, true, false)):
				option.pressed.connect(_change.bind(row, str(option.get_meta("value"))))
			return holder
		Rows.SLIDER:
			var holder := Kit.slider_row(shown_row, float(_value(row)), stacked)
			var slider := holder.find_child(id, true, false) as HSlider
			# Heard live while the finger moves; saved once it lets go (or at once from keys).
			slider.drag_started.connect(func(): slider.set_meta(SLIDING, true))
			slider.drag_ended.connect(func(_changed: bool):
				slider.remove_meta(SLIDING)
				_change(row, slider.value))
			slider.value_changed.connect(func(value: float): _slide(row, value, slider.has_meta(SLIDING)))
			return holder
		Rows.LINK:
			# A Pollen row shows the balance, after its mark (pollen board 1).
			var pollen: int = int(row.pollen_value.call()) if row.has("pollen_value") else -1
			var holder := Kit.link_row(shown_row, PollenMoney.grouped(pollen) if pollen >= 0 else "")
			if row.get("featured", false): Kit.featured_surface(holder.get_node(id) as Button)
			if pollen >= 0:
				var value := holder.find_child("Value", true, false) as Control
				var mark := PollenMark.beside(17)
				value.get_parent().add_child(mark)
				value.get_parent().move_child(mark, value.get_index())
			(holder.get_node(id) as Button).pressed.connect(row.open)
			return holder
		Rows.ACTION:
			if row.get("danger", false):
				var danger := Kit.danger_row(shown_row)
				(danger.get_node(id) as Button).pressed.connect(row.run)
				return danger
			var block := Kit.action_row(shown_row)
			var holder: Control = block.get_node(id + "Row")
			var box := block.get_node("DetailPad/Detail") as VBoxContainer
			var button := holder.get_node(id) as Button
			if row.has("inline"): button.pressed.connect(func(): row.inline.call(box, holder))
			else: button.pressed.connect(row.run)
			return block
	if row.get("heading", false): return Kit.heading_row(shown_row)
	return Kit.info_row(shown_row)

## Set on a slider while a finger drags it.
const SLIDING := "settings_sliding"

## A slider moved: heard at once (the soundscape's levels, not saved), and saved
## too unless a finger is still dragging it.
func _slide(row: Dictionary, value: float, dragging: bool) -> void:
	var heard: Dictionary = host.saves.data.settings.duplicate()
	heard[row.key] = value
	if is_instance_valid(host.soundscape):
		host.soundscape.apply_volumes(heard)
		host.soundscape.refresh_music()
	if not dragging: _change(row, value)

## A row's current value: its saved setting, or its own getter.
func _value(row: Dictionary) -> Variant:
	if row.has("get"): return row.get.call()
	if not row.has("key"): return null
	return host.saves.data.settings.get(row.key, LocalSave.defaults().settings.get(row.key))

## Saves a row's new value (the shared path for every row), or puts it back.
## A row with confirm_on asks first before it turns on.
func _change(row: Dictionary, value: Variant) -> void:
	if not is_open() or value == _value(row) and not row.has("set"):
		refresh()
		return
	if value is bool and value and row.get("confirm_on") is Dictionary:
		_confirm_on(row)
		return
	_save_change(row, value)

## The row's question before it turns on: the switch stays off behind it, and
## only the accept button saves.
func _confirm_on(row: Dictionary) -> void:
	refresh()
	if is_instance_valid(_confirm_modal) and not _confirm_modal.is_queued_for_deletion(): return
	var ask: Dictionary = row.confirm_on
	var opener := _list.find_child(str(row.id), true, false) as Control
	var modal := InGameModal.open(host.ui, "ConfirmOn_" + str(row.id), str(ask.title), "", opener) as InGameModal
	_confirm_modal = modal
	modal.label(str(ask.body))
	modal.add_actions(str(ask.accept), func():
		# A second tap before the card goes writes nothing more.
		if modal.is_queued_for_deletion() or Typed.equal(_value(row), true): return
		modal.close(false)
		if is_open(): _save_change(row, true), PlayerCopy.SETTINGS_CANCEL)
	modal.closed.connect(refresh)

func _save_change(row: Dictionary, value: Variant) -> void:
	var kept: bool
	if row.has("set"):
		kept = bool(row.set.call(value))
	else:
		kept = save_setting(str(row.key), value)
	if not kept: host._toast(_save_failed_line())
	else:
		if row.has("on_change"): row.on_change.call(value)
		# A flipped tile answers with the usual light tick (when haptics are on);
		# its click is every button's (presentation/button_ticks.gd).
		if row.kind == Rows.TOGGLE: _tap_haptic()
	refresh()

## Puts every row on show, the rail's summaries, the reset and the spirit in
## step with what is saved. Updates controls in place; only when the set of
## rows a category shows has changed is it drawn again, never under a finger.
func refresh() -> void:
	if not is_open(): return
	if _visible_ids() != _shown_ids:
		_redraw_rows()
		return
	for item: Dictionary in _live:
		var row: Dictionary = item.row
		var control: Control = item.control
		var target := control.find_child(str(row.id), true, false)
		if target == null and str(row.id) == control.name: target = control
		var on := Rows.enabled(row)
		match str(row.kind):
			Rows.TOGGLE:
				var toggle := target as CheckButton
				toggle.set_pressed_no_signal(bool(_value(row)))
				OfflineHold.set_enabled(toggle, on)
				var mark := toggle.get_parent().find_child("Switch", true, false) as Kit.Switch
				mark.reduced = _reduced_motion()
				mark.refresh()
			Rows.CHOICE, Rows.LOOK:
				for option: Button in Kit.options(target):
					option.set_pressed_no_signal(str(option.get_meta("value")) == str(_value(row)))
					option.disabled = not on
					if str(row.kind) == Rows.LOOK: Kit.paint_look(option)
			Rows.KNOB:
				var knob := target as CheckButton
				knob.set_pressed_no_signal(bool(_value(row)))
				var mark := control.find_child("Switch", true, false) as Kit.Switch
				mark.reduced = _reduced_motion()
				mark.refresh()
			Rows.SLIDER:
				var slider := target as HSlider
				if not slider.has_meta(SLIDING): Kit.set_level(slider, float(_value(row)))
				slider.editable = on
			Rows.LINK, Rows.ACTION:
				if target is BaseButton: OfflineHold.set_enabled(target as BaseButton, on)
		if row.get("label") is Callable and str(row.kind) != Rows.INFO:
			var title := control.find_child("Label", true, false) as Label
			if title != null: title.text = Rows.text(row.label)
			if target is Control: (target as Control).accessibility_name = Rows.text(row.label)
		if row.get("note") is Callable:
			var note := control.find_child("Note", true, false) as Label
			if note != null:
				note.text = Rows.text(row.note)
				note.visible = not note.text.is_empty()
	for id: String in _rail: Kit.set_rail_summary(_rail[id], Rows.summary(Rows.category(_categories, id), _rows, _value))
	var reset: Dictionary = Rows.category(_categories, _category).get("reset", {})
	if is_instance_valid(_reset): _reset.disabled = reset.is_empty() or _at_defaults(reset.rows)
	if _spirit.has_method("set_reduced"): _spirit.set_reduced(_reduced_motion())

## The light tick, when haptics are on (the soundscape checks).
func _tap_haptic() -> void:
	if is_instance_valid(host.soundscape): host.soundscape.tap_haptic()

func _reduced_motion() -> bool:
	return bool(host.saves.data.settings.get("reduced_motion", false))

func _at_defaults(ids: Array) -> bool:
	var defaults: Dictionary = _reset_values()
	for id: String in ids:
		var row := Rows.find(_rows, id)
		if not row.is_empty() and str(_value(row)) != str(defaults.get(row.key)): return false
	return true

func _confirm_reset() -> void:
	var reset: Dictionary = Rows.category(_categories, _category).get("reset", {})
	if reset.is_empty() or _at_defaults(reset.rows): return
	var modal := InGameModal.open(host.ui, "ResetConfirm", str(reset.confirm), "", _reset) as InGameModal
	modal.add_actions(PlayerCopy.SETTINGS_RESET, func():
		modal.close(false)
		_reset_rows(reset.rows), PlayerCopy.SETTINGS_CANCEL, true)

## Puts rows back to their defaults in one save.
func _reset_rows(ids: Array) -> void:
	if not is_open(): return
	var defaults: Dictionary = _reset_values()
	var next: Dictionary = host.saves.data.settings.duplicate(true)
	for id: String in ids:
		var row := Rows.find(_rows, id)
		if row.has("key"): next[row.key] = defaults[row.key]
	# Reset graphics leaves Custom's own knobs behind.
	if ids.has("graphics_quality"):
		next.erase(GraphicsPolicy.CUSTOM_KEY)
		next.unlimited_frame_rate = next.get("frame_rate") == "unlimited"
	if host.saves.update_values({"settings": next}): host._apply_settings()
	else: host._toast(_save_failed_line())
	refresh()

## What a category's Reset puts back: the defaults, over which the category's own
## target (Graphics: the Look suggested for this phone) takes its rows.
func _reset_values() -> Dictionary:
	var values: Dictionary = LocalSave.defaults().settings.duplicate()
	var target: Variant = Rows.category(_categories, _category).get("reset", {}).get("target")
	if target is Callable: values.merge(target.call(), true)
	return values

## Read-only saves never take a try again; they say the app needs an update.
func _save_failed_line() -> String:
	return PlayerCopy.SETTINGS_READ_ONLY if host.saves.read_only else PlayerCopy.MAIN_34B82590B663

func _reveal(row_id: String) -> void:
	if not is_open(): return
	var target := _list.find_child(row_id, true, false) as Control
	if target == null: return
	# Rows have no layout until the next frame.
	await get_tree().process_frame
	if is_open() and is_instance_valid(target): _scroll.ensure_control_visible(target)

## Saves one setting and applies it (the shared path for every saved setting); true when kept.
func save_setting(key: String, value: Variant) -> bool:
	var next: Dictionary = host.saves.data.settings.duplicate(true)
	next[key] = value
	if not host.saves.update_values({"settings": next}): return false
	host._apply_settings()
	if key == "photos" and host.relay_session != null: host.relay_session.publish_photo_words()
	return true

## A Look card: its quality and, for the three presets, the frame rate that
## goes with it (Unlimited is never a preset's). Custom keeps what the player
## sees, so its knobs start as the card they were on. True when kept.
func choose_look(quality: String) -> bool:
	var next: Dictionary = host.saves.data.settings.duplicate(true)
	var was := GraphicsPolicy.normalize(next.get("graphics_quality"))
	quality = GraphicsPolicy.normalize(quality)
	if quality == GraphicsPolicy.CUSTOM:
		if was == GraphicsPolicy.CUSTOM: return true
		next[GraphicsPolicy.CUSTOM_KEY] = GraphicsPolicy.KNOBS[was].duplicate()
	else:
		var preset := GraphicsPolicy.preset(GraphicsPolicy.preset_of(quality))
		next.frame_rate = preset.fps
		next.unlimited_frame_rate = false
	next.graphics_quality = quality
	if not host.saves.update_values({"settings": next}): return false
	host._apply_settings()
	return true

## One of Custom's knobs: saved, and the Look is Custom from then on. True when kept.
func set_knob(id: String, on: bool) -> bool:
	var next: Dictionary = host.saves.data.settings.duplicate(true)
	var was := GraphicsPolicy.normalize(next.get("graphics_quality"))
	var knobs: Dictionary = GraphicsPolicy.custom_knobs(next) if was == GraphicsPolicy.CUSTOM else GraphicsPolicy.KNOBS[was].duplicate()
	knobs[id] = on
	next[GraphicsPolicy.CUSTOM_KEY] = knobs
	next.graphics_quality = GraphicsPolicy.CUSTOM
	if not host.saves.update_values({"settings": next}): return false
	host._apply_settings()
	# Tufts are built with the level, so a new game draws the change.
	if id == "tufts": host._toast(PlayerCopy.ABILITIES_NOTE)
	return true

## The Photos switch (Settings > Friends): off by default; the server keeps it too, and a photo goes only between two players who both have it on.
func choose_photos(on: bool) -> bool:
	if OfflineHold.refuse(host._toast): return false
	if not save_setting("photos", on): return false
	_send_photos(on)
	return true

func _send_photos(on: bool) -> void:
	if host.relay_session == null or await host.relay_session.set_photos_setting(on): return
	# The server kept its old answer: the switch goes back, never ahead of it.
	if is_open() and bool(host.saves.data.settings.get("photos", false)) == on: save_setting("photos", not on)
	host._toast(PlayerCopy.MAIN_34B82590B663)
	refresh()

## The photo card's Don't ask again (a chapter room's save_photo_prompt_preference).
func save_photo_prompt_preference(enabled: bool) -> bool:
	var next: Dictionary = host.saves.data.settings.duplicate(true)
	next.photo_prompts = enabled
	return host.saves.update_values({"settings": next})

## A licence's full text. Back returns to its row in About.
func show_license(entry: Dictionary, row_id: String = "") -> void:
	_license_row = row_id
	host.mode=MODE_LICENSE_TEXT
	var card: VBoxContainer = host._card(920)
	card.add_child(host._label(str(entry.title),30,CREAM,true))
	var text := RichTextLabel.new()
	text.name="LicenseText"
	text.bbcode_enabled=false
	text.selection_enabled=true
	text.scroll_active=true
	text.custom_minimum_size=Vector2(840,390)
	text.add_theme_font_size_override("normal_font_size",18)
	text.add_theme_color_override("default_color",CREAM)
	text.text=str(entry.text)
	card.add_child(text)
	card.add_child(host._back_button("Back to licenses",show_licenses,false,host.BACK_LOOK))
