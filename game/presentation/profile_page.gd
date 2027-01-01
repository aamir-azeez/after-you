extends CanvasLayer
## A player's profile (board "Player overview", v3): the name and level, the real 3D pip in what they
## wear with the record badge, and two tabs. General: the stat tiles and the best time on each level.
## Beside the level, how their pip talks; on your own page it is a button that asks Elder's question again
## (wardrobe_talk.gd). Outfit: one wardrobe card per slot (Hat, Body, Leaf, Trail, Face, Record, Ability pack), drawn by the
## Wardrobe's own card (wardrobe_page.gd card_for), without its button.
##
## Your own page adds Pollen and Fruits (only when the server sent them), the games, Change outfit and
## Share my id. Someone else's shows four tiles, Add friend or Friends, and Block and Report, small.
##
## It reads through services/profile_client.gd (kept ten minutes, out of order answers dropped) and
## never reaches the server itself: the flow that opens it (friends_flow.gd open_profile) hands it the
## client and the actions. A profile the server refuses, or cannot send, is a gentle line, never a code.
## The level ring and badge stay hidden until the server sends a level.
const BackLayers = preload("res://presentation/back_layers.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const SettingsKit = preload("res://presentation/settings_kit.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const RecordPill = preload("res://presentation/kit/record_pill.gd")
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const OfflineHold = preload("res://presentation/offline_hold.gd")
const Talk = preload("res://presentation/wardrobe_talk.gd")
const FirstWardrobe = preload("res://services/first_wardrobe.gd")
const BlockPopup = preload("res://presentation/block_popup.gd")
const WardrobePage = preload("res://presentation/wardrobe_page.gd")
const SpiritLook = preload("res://presentation/spirit_look.gd")
const Outfit = preload("res://services/outfit.gd")
const HiddenNames = preload("res://services/hidden_names.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")
const AbilityCatalog = preload("res://services/ability_catalog.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const PollenMoney = preload("res://services/pollen_money.gd")
const BACK_ICON = preload("res://assets/ui/social/arrow-left.svg")
const CLOCK_ICON = preload("res://assets/ui/social/clock.svg")
const USERS_ICON = preload("res://assets/ui/social/users.svg")
const USER_ICON = preload("res://assets/ui/social/user.svg")
const PLUS_ICON = preload("res://assets/ui/social/plus.svg")
const SHARE_ICON = preload("res://assets/ui/social/share-network.svg")
const COPY_ICON = preload("res://assets/ui/social/copy.svg")
const CLOSE_ICON = preload("res://assets/ui/social/x.svg")
const CHECK_ICON = preload("res://assets/ui/check.svg")
const HANGER_ICON = preload("res://assets/ui/hanger.svg")
const FLAG_ICON = preload("res://assets/ui/room/flag.svg")
const PLAY_ICON = preload("res://assets/ui/play.svg")
const PANEL_FILL := Color("173f39")
const TILE_FILL := Color("1d4a44")
const TILE_EDGE := Color("3f6a60")
const ROW_FILL := Color("163f3c")
const GOLD := Color("f1c48a")
const GOLD_INK := Color("5a3f10")
const FJ_FILL := Color("3a3a2a")
const FJ_EDGE := Color("8a7a45")
const QUIET := Color("8aa89e")
const NONE_DASH := Runs.NO_TIME
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
## The outfit tab's rows, as the board draws them: four cards, then three wider ones.
const OUTFIT_ROWS := [["hat", "body", "leaf", "trail"], ["rest_face", "record", "back"]]
## The pip's column and the panel share the width in these parts. The column is wide enough that the pip, drawn
## at its fixed view shape (the record player and the trail inside it), grows to the column's height.
const STAGE_SHARE := 1.2
const PANEL_SHARE := 2.0
## The stat chips take this many parts of the panel's width to the best times' one.
const CHIPS_SHARE := 1.0
const BEST_SHARE := 1.0
## A best time's row is never shorter than this.
const BEST_ROW_LEAST := 32.0
## A chip's words grow with its height, between these sizes (value, label).
const VALUE_FONT := Vector2(28.0, 42.0)
const LABEL_FONT := Vector2(15.0, 21.0)
const GENERAL := "general"
const OUTFIT := "outfit"

signal closed
## A short line for the app's pop-up (presentation/toast.gd).
signal notice(text: String, news: bool)

## services/profile_client.gd, and whose page this is ("me", a friend's id or a seat ref).
var client: RefCounted
var ref := "me"
## The levels the best times list shows (the free-only build leaves out the paid ones).
var chapter_keys: Array[String] = []
var reduced_motion := false
## (profile_name: String) -> String: the name to show (a friend's nickname first, FriendNicknames).
var name_for: Callable
## The code under the name ("7KQ-4MX") and how it is copied; "" shows no code.
var id_text := ""
var clipboard_copy: Callable = DisplayServer.clipboard_set
## () -> Dictionary: what the player wears now ({slot: id}, and "back" for the pack). Only your own page
## uses it: the phone knows your wardrobe better than a read kept for ten minutes.
var own_outfit: Callable
## How your own pip talks: () -> String, and (mood) -> bool keeping a picked one. Set on your own page alone; anybody
## else's shows what the server sent, takes no touch and has no way to write a setting.
var talk_now: Callable
var pick_talk: Callable
## Whether the player is on your friends list (the button reads Friends), and the async actions the flow
## passes: add_friend() -> String ("" once the request went, else the line to show, as block_player does), block_player() -> String ("" when blocked, else the line to show),
## report_player() opens the report, change_outfit() and share_id() on your own page.
var is_friend := false
## A friend request to this player is already out (the button reads Request sent).
var request_sent := false
var add_friend: Callable
var block_player: Callable
var report_player: Callable
var change_outfit: Callable
var share_id: Callable
## () -> Dictionary: your own overview from what this phone keeps (name, level, Pollen), shaped like
## ProfileClient.clean(). With it, your own page never waits on the server and never shows an error card:
## it opens at once, and a server answer (when there is one) only adds to it.
var local_profile: Callable

var _alive := true
var _generation := 0
var _state := "loading"
var _profile: Dictionary = {}
var _tab := GENERAL
var _busy := false
var _compact := false
var _root: Control
var _margin: MarginContainer
var _header: HBoxContainer
var _title: Label
var _meta: HBoxContainer
var _actions: HBoxContainer
var _stage: Control
var _pip: PipAvatar
var _pill: Control
## The host's soundscape: your own record's pill follows it as Home's does.
var soundscape: Node
var _panel: PanelContainer
var _safe: HBoxContainer
var _tab_buttons := {}
var _modal: Control
var _shown_outfit := ""
var _shown_record := ""

func _ready() -> void:
	BackLayers.add(self, close)
	layer = 60
	_root = Control.new()
	_root.name = "ProfilePage"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = Theme.new()
	_root.theme.default_font = SettingsKit.font(600)
	_root.theme.default_font_size = 20
	_root.theme.set_color("font_color", "Label", UiTokens.CREAM)
	ThemeRules.install_buttons(_root.theme)
	add_child(_root)
	SafeArea.backdrop(_root)
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	_margin.add_child(layout)
	_header = HBoxContainer.new()
	_header.name = "ProfileHeader"
	_header.add_theme_constant_override("separation", 18)
	layout.add_child(_header)
	var back := Button.new()
	back.name = "ProfileBack"
	back.text = PlayerCopy.PROFILE_BACK
	back.custom_minimum_size = Vector2(132, 52)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ThemeRules.danger(back, BACK_ICON)
	back.pressed.connect(close)
	_header.add_child(back)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(names)
	_title = _text("", 50, UiTokens.CREAM, true)
	_title.name = "ProfileName"
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(_title)
	_meta = HBoxContainer.new()
	_meta.name = "ProfileMeta"
	_meta.add_theme_constant_override("separation", 10)
	names.add_child(_meta)
	_actions = HBoxContainer.new()
	_actions.name = "ProfileActions"
	_actions.add_theme_constant_override("separation", 12)
	_actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header.add_child(_actions)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	layout.add_child(body)
	_stage = Stage.new()
	_stage.name = "ProfileStage"
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.size_flags_stretch_ratio = STAGE_SHARE
	_stage.custom_minimum_size = Vector2(240, 0)
	_stage.resized.connect(_place_pip)
	body.add_child(_stage)
	_pip = PipAvatar.new(reduced_motion, SpiritLook.PEACH, Vector2(150, 200))
	_pip.smooth = true
	_pip.name = "ProfilePip"
	_stage.add_child(_pip)
	_panel = PanelContainer.new()
	_panel.name = "ProfilePanel"
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.size_flags_stretch_ratio = PANEL_SHARE
	_panel.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(PANEL_FILL, 20, UiTokens.PANEL_EDGE), 14.0, 12.0))
	body.add_child(_panel)
	_safe = HBoxContainer.new()
	_safe.name = "ProfileSafety"
	_safe.alignment = BoxContainer.ALIGNMENT_END
	_safe.add_theme_constant_override("separation", 18)
	layout.add_child(_safe)
	var tabs := HBoxContainer.new()
	tabs.name = "ProfileTabs"
	tabs.add_theme_constant_override("separation", 14)
	layout.add_child(tabs)
	_tab_buttons[GENERAL] = _tab_button(PlayerCopy.PROFILE_TAB_GENERAL, USER_ICON, GENERAL)
	_tab_buttons[OUTFIT] = _tab_button(PlayerCopy.PROFILE_TAB_OUTFIT, HANGER_ICON, OUTFIT)
	for key: String in [GENERAL, OUTFIT]: tabs.add_child(_tab_buttons[key])
	SafeArea.watch(self, _layout)
	_layout()
	_render()
	_load(false)

func close() -> void:
	if not _alive: return
	_alive = false
	_generation += 1
	closed.emit()
	queue_free()

## The state the page shows: "loading", "ready", "missing" (the server does not offer this profile to this
## player) or "failed" (it could not be read).
func state() -> String:
	return _state

## Sets the code under the name. Your own code can arrive after the page opened (the friends list answers later).
func set_code(code: String) -> void:
	id_text = code
	if is_instance_valid(_meta): _render_meta(bool(_profile.get("own", ref == "me")))

func _layout() -> void:
	if not is_instance_valid(_margin): return
	var rect := get_viewport().get_visible_rect()
	var safe := SafeArea.rect(get_viewport())
	_compact = safe.size.x < 1100
	var side := SafeArea.centred(safe.size.x, 1240, 18)
	var tall := SafeArea.centred(safe.size.y, SafeArea.PAGE_HEIGHT, 12 if _compact else 14)
	SafeArea.pad(_margin, rect, safe, side, tall, side, tall)
	_title.add_theme_font_size_override("font_size", 38 if _compact else 50)

## Reads the profile. A newer read (a Try again, a second open) replaces this one while it is out, and the
## older answer is dropped by the client and again here.
func _load(force: bool) -> void:
	_generation += 1
	var mine := _generation
	var kept := _own_local()
	if not kept.is_empty():
		_profile = kept
		_state = "ready"
		_render()
	elif client == null: return
	else:
		_state = "loading"
		_render()
	if client == null: return
	var answer: Dictionary = await client.read(ref, force)
	if not _alive or mine != _generation or answer.get("stale", false): return
	if answer.get("ok", false):
		_profile = (answer.profile as Dictionary).duplicate()
		_state = "ready"
		# The server has no name to send for a player who never chose one: your own page keeps the name this phone
		# shows you everywhere (services/display_names.gd own_shown).
		if str(_profile.get("name", "")).is_empty() and not kept.is_empty(): _profile.name = kept.get("name", "")
	elif kept.is_empty():
		_state = "missing" if answer.get("missing", false) else "failed"
	_render()

## Your own overview from this phone, or {} for any other page.
func _own_local() -> Dictionary:
	if ref != "me" or not local_profile.is_valid(): return {}
	var mine: Variant = local_profile.call()
	return (mine as Dictionary).duplicate(true) if mine is Dictionary else {}

func _render() -> void:
	if not is_instance_valid(_panel): return
	var own: bool = bool(_profile.get("own", ref == "me"))
	_title.text = _shown_name()
	_render_meta(own)
	_render_actions(own)
	_render_safety(own)
	_dress()
	_clear(_panel)
	match _state:
		"ready": _panel.add_child(_general(own) if _tab == GENERAL else _outfit(own))
		"missing": _panel.add_child(_note(PlayerCopy.PROFILE_MISSING, false))
		"failed": _panel.add_child(_note(PlayerCopy.PROFILE_FAILED, true))
		_: _panel.add_child(_note(PlayerCopy.PROFILE_LOADING, false))
	for key: String in _tab_buttons: _style_tab(_tab_buttons[key], key == _tab)

## The shown name, or "" when the page has none (a duel stranger the server never names): the report pop-up words its title for that.
func shown_name() -> String:
	var shown := _shown_name()
	return "" if shown == PlayerCopy.PROFILE_NAME_FALLBACK else shown

## The name they go by themselves, as the server gave it: shown_name may be a nickname.
func given_name() -> String:
	return str(_profile.get("name", ""))

## A card another flow opened over this page (the report pop-up): no second card opens until it closes.
func hold_modal(modal: Control) -> void:
	_modal = modal

## The name again, once a report from this page may have hidden it.
## The owner's friend actions changed after the page opened.
func refresh_actions() -> void:
	_render()

func refresh_name() -> void:
	if is_instance_valid(_title): _title.text = _shown_name()

func _shown_name() -> String:
	var given := str(_profile.get("name", ""))
	# A name this player reported stays quiet here too, never their own.
	if not bool(_profile.get("own", ref == "me")): given = HiddenNames.shown(given, "")
	var shown := str(name_for.call(given)) if name_for.is_valid() else given
	return shown if not shown.is_empty() else PlayerCopy.PROFILE_NAME_FALLBACK

# Header --------------------------------------------------------------------------------------------

func _render_meta(_own: bool) -> void:
	_clear(_meta)
	if _state != "ready": return
	if int(_profile.get("level", 0)) > 0:
		var badge := PanelContainer.new()
		badge.name = "ProfileLevel"
		badge.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(GOLD, 17), 14.0, 3.0))
		badge.add_child(_text(PlayerCopy.PROFILE_LEVEL % str(int(_profile.level)), 20, GOLD_INK, true))
		_meta.add_child(badge)
	var mood := _talk_mood()
	if not mood.is_empty() and FirstWardrobe.offered():
		_meta.add_child(Talk.pill(mood, _ask_talk if pick_talk.is_valid() else Callable()))
	if not id_text.is_empty():
		var tag := Button.new()
		tag.name = "ProfileId"
		tag.text = PlayerCopy.PROFILE_ID % id_text
		tag.icon = COPY_ICON
		tag.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.add_theme_constant_override("icon_max_width", 18)
		tag.add_theme_font_size_override("font_size", 17)
		tag.focus_mode = Control.FOCUS_NONE
		tag.accessibility_name = "Copy " + tag.text
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			tag.add_theme_stylebox_override(state, ThemeRules.padded(ThemeRules.rounded(Color(0.03, 0.12, 0.12, 0.55), 10, Color("3e6a60")), 12.0, 4.0))
			tag.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, UiTokens.SOFT)
			tag.add_theme_color_override("icon_%s_color" % state, UiTokens.SOFT)
		tag.pressed.connect(func() -> void:
			if clipboard_copy.is_valid(): clipboard_copy.call(id_text)
			tag.icon = CHECK_ICON)
		_meta.add_child(tag)

## The personality the pill names: your own as the phone has it now, else the one the server sent; "" for not known.
func _talk_mood() -> String:
	return str(talk_now.call()) if talk_now.is_valid() else str(_profile.get("personality", ""))

func _ask_talk() -> void:
	if is_instance_valid(_modal) and not _modal.is_queued_for_deletion(): return
	var keep := func(mood: String) -> bool:
		if not pick_talk.call(mood): return false
		_render_meta(true)
		return true
	_modal = Talk.card(_root, _talk_mood(), Outfit.from(_worn()), reduced_motion, soundscape, keep)

func _render_actions(own: bool) -> void:
	_clear(_actions)
	if own:
		if _tab == OUTFIT and change_outfit.is_valid(): _actions.add_child(_action(PlayerCopy.PROFILE_CHANGE_OUTFIT, HANGER_ICON, true, "ProfileChangeOutfit", func() -> void: change_outfit.call()))
		if share_id.is_valid(): _actions.add_child(_action(PlayerCopy.PROFILE_SHARE_ID, SHARE_ICON, false, "ProfileShare", func() -> void: share_id.call()))
		return
	if _state != "ready": return
	if is_friend: _actions.add_child(_chip(PlayerCopy.PROFILE_FRIENDS, "ProfileFriends"))
	elif request_sent: _actions.add_child(_chip(PlayerCopy.PROFILE_REQUEST_SENT, "ProfileRequestSent"))
	elif add_friend.is_valid():
		_actions.add_child(_action(PlayerCopy.PROFILE_ADD_FRIEND, PLUS_ICON, true, "ProfileAddFriend", _add, true))

## The quiet state chip beside the name: Friends, or Request sent.
func _chip(words: String, node_name: String) -> Control:
	var chip := PanelContainer.new()
	chip.name = node_name
	chip.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(Color.TRANSPARENT, 16, UiTokens.SECONDARY_BORDER), 22.0, 10.0))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	chip.add_child(line)
	var tick := TextureRect.new()
	tick.texture = CHECK_ICON
	tick.custom_minimum_size = Vector2(20, 20)
	tick.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tick.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tick.self_modulate = UiTokens.MINT
	tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(tick)
	line.add_child(_text(words, 20, UiTokens.CREAM))
	return chip

func _render_safety(own: bool) -> void:
	_clear(_safe)
	_safe.visible = not own and _state == "ready"
	if not _safe.visible: return
	if block_player.is_valid(): _safe.add_child(_quiet(PlayerCopy.PROFILE_BLOCK, CLOSE_ICON, "ProfileBlock", _ask_block))
	if report_player.is_valid(): _safe.add_child(_quiet(PlayerCopy.PROFILE_REPORT, FLAG_ICON, "ProfileReport", func() -> void: report_player.call()))

func _action(words: String, icon: Texture2D, primary: bool, node_name: String, pressed: Callable, server := false) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = words
	button.icon = icon
	button.add_theme_constant_override("icon_max_width", 22)
	button.add_theme_constant_override("h_separation", 10)
	button.custom_minimum_size = Vector2(0, 52)
	button.focus_mode = Control.FOCUS_NONE
	if not primary:
		ThemeRules.secondary(button)
		button.add_theme_stylebox_override("normal", ThemeRules.padded(ThemeRules.rounded(Color.TRANSPARENT, 16, UiTokens.SECONDARY_BORDER), 22.0, 10.0))
	button.pressed.connect(pressed)
	if server: OfflineHold.hold_online(button)
	return button

func _quiet(words: String, icon: Texture2D, node_name: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = words
	button.icon = icon
	button.flat = true
	button.add_theme_constant_override("icon_max_width", 16)
	button.add_theme_font_size_override("font_size", 16)
	button.custom_minimum_size = Vector2(0, 34)
	button.focus_mode = Control.FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, ThemeRules.padded(StyleBoxEmpty.new(), 6.0, 4.0))
		button.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, QUIET)
		button.add_theme_color_override("icon_%s_color" % state, QUIET)
	button.pressed.connect(pressed)
	OfflineHold.hold_online(button)
	return button

## Add friend: one send at a time, so a second tap while it is out does nothing. A refusal says why through a toast.
func _add() -> void:
	if _busy or not add_friend.is_valid(): return
	_busy = true
	var line := str(await add_friend.call())
	_busy = false
	if not _alive: return
	if line.is_empty():
		request_sent = true
		notice.emit(PlayerCopy.ROOM_ADD_FRIEND_SENT_PLAIN, false)
		_render()
	else:
		notice.emit(line, false)

func _ask_block() -> void:
	if _busy or (is_instance_valid(_modal) and not _modal.is_queued_for_deletion()) or not block_player.is_valid(): return
	_modal = BlockPopup.open(self, _shown_name(), _block).modal

func _block() -> void:
	if _busy: return
	_busy = true
	var line := str(await block_player.call())
	_busy = false
	if not _alive: return
	if line.is_empty():
		notice.emit(PlayerCopy.PROFILE_BLOCKED, false)
		close()
	else:
		notice.emit(line, false)

# Stage ---------------------------------------------------------------------------------------------

## The big pip in what the player wears, and its record while one is chosen.
func _dress() -> void:
	if not is_instance_valid(_pip): return
	var worn := _worn()
	var key := JSON.stringify(worn)
	var record := str(worn.get("record", "")) if _state == "ready" else ""
	if record != _shown_record or _pill == null and not record.is_empty():
		_shown_record = record
		_show_record(record)
	if key == _shown_outfit: return
	_shown_outfit = key
	_pip.wear(Outfit.from(worn))
	var face := str(worn.get("rest_face", ""))
	_pip.show_face(StringName(face) if not face.is_empty() and SpiritLook.has(StringName(face)) else SpiritLook.NORMAL)

## The record pill (yours follows the Soundscape like Home's; a friend's names their record, at rest) and
## the record player beside the pip, while a record is chosen.
func _show_record(record: String) -> void:
	if is_instance_valid(_pill): _pill.queue_free()
	_pill = null
	_pip.show_record_player(not record.is_empty(), false)
	_place_pip()
	if record.is_empty(): return
	var own := bool(_profile.get("own", ref == "me"))
	_pill = RecordPill.new(soundscape if own else null, reduced_motion, "" if own else record)
	_pill.position = Vector2(0, 6)
	_stage.add_child(_pill)

## What the player wears, {slot: id} with "back" for the ability pack. Your own page reads your wardrobe now.
func _worn() -> Dictionary:
	if bool(_profile.get("own", ref == "me")) and own_outfit.is_valid():
		var mine: Variant = own_outfit.call()
		if mine is Dictionary: return mine.duplicate()
	var worn: Dictionary = (_profile.get("outfit", {}) as Dictionary).get("ids", {}).duplicate()
	if not worn.has("record") and not str(_profile.get("record", "")).is_empty(): worn["record"] = str(_profile.record)
	return worn

## The pip stands on the stage's floor, as tall as the stage allows.
func _place_pip() -> void:
	if not is_instance_valid(_pip) or not is_instance_valid(_stage): return
	# Clear of the record pill above and the floor shadow below; width is what usually limits it.
	var height := _stage.size.y - 56.0
	# Wider with the record player beside it, so the picture holds both.
	var ratio := 1.1 if not _shown_record.is_empty() else 0.78
	height = minf(height, _stage.size.x / ratio)
	var width := height * ratio
	_pip.custom_minimum_size = Vector2(width, height)
	_pip.size = Vector2(width, height)
	_pip.position = Vector2((_stage.size.x - width) * 0.5, _stage.size.y - height - 18.0)

# Tabs ----------------------------------------------------------------------------------------------

func _tab_button(words: String, icon: Texture2D, key: String) -> Button:
	var button := Button.new()
	button.name = "ProfileTab_" + key
	button.text = words
	button.icon = icon
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 24)
	button.add_theme_constant_override("h_separation", 10)
	button.add_theme_font_size_override("font_size", 22)
	button.custom_minimum_size = Vector2(0, 46)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: show_tab(key))
	return button

## GENERAL or OUTFIT.
func show_tab(key: String) -> void:
	if key == _tab: return
	_tab = key
	_render()

func _style_tab(button: Button, chosen: bool) -> void:
	if chosen:
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			button.remove_theme_stylebox_override(state)
			button.remove_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state)
			button.remove_theme_color_override("icon_%s_color" % state)
		return
	ThemeRules.secondary(button)
	for state: String in ["hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_stylebox_override(state, button.get_theme_stylebox("normal"))

# General -------------------------------------------------------------------------------------------

func _general(own: bool) -> Control:
	var row := HBoxContainer.new()
	row.name = "ProfileGeneral"
	row.add_theme_constant_override("separation", 18)
	# The chips fill their column: rows of two (a last odd one takes the whole row) spread over the panel's
	# full height, and their words grow with them; the best times take the rest of the width beside them.
	var tiles := VBoxContainer.new()
	tiles.name = "ProfileStats"
	tiles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tiles.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tiles.size_flags_stretch_ratio = CHIPS_SHARE
	tiles.add_theme_constant_override("separation", 10)
	row.add_child(tiles)
	var all: Array[Control] = []
	all.append(_tile("Time", PlayerCopy.PROFILE_TIME_PLAYED, _time_text(_profile.get("time_ticks", -1)), CLOCK_ICON))
	if own: all.append(_tile("Games", PlayerCopy.PROFILE_GAMES, _number(_profile.get("games", -1)), PLAY_ICON))
	all.append(_tile("Duels", PlayerCopy.PROFILE_DUELS, _number(_profile.get("duels", -1)), USERS_ICON))
	if own: all.append(_tile("Solo", PlayerCopy.PROFILE_SOLO, _number(_profile.get("solo_games", -1)), USER_ICON))
	all.append(_tile("Won", PlayerCopy.PROFILE_DUELS_WON, _number(_profile.get("win_percent", -1)), null, "%"))
	if own and _profile.has("pollen"): all.append(_tile("Pollen", PlayerCopy.PROFILE_POLLEN, PollenMoney.grouped(int(_profile.pollen)), null))
	if own and _profile.has("fruits"): all.append(_tile("Fruits", PlayerCopy.PROFILE_FRUITS, PollenMoney.grouped(int(_profile.fruits)), null))
	if not str(_profile.get("since", "")).is_empty(): all.append(_journey_tile())
	for index in range(0, all.size(), 2):
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tiles.add_child(line)
		for tile: Control in all.slice(index, index + 2): line.add_child(tile)
	row.add_child(_best_times())
	return row

func _tile(node_name: String, label: String, value: String, icon: Texture2D, unit: String = "") -> Control:
	var tile := PanelContainer.new()
	tile.name = "ProfileStat_" + node_name
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(TILE_FILL, 18, TILE_EDGE), 16.0, 8.0))
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	tile.add_child(column)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 7)
	column.add_child(heading)
	if icon != null:
		var mark := TextureRect.new()
		mark.texture = icon
		mark.custom_minimum_size = Vector2(16, 16)
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mark.self_modulate = UiTokens.SOFT
		mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		heading.add_child(mark)
	var words := _text(label, 15 if _compact else 16, UiTokens.SOFT)
	words.name = "Label"
	heading.add_child(words)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	column.add_child(line)
	var number := _text(value, 28 if _compact else 32, UiTokens.CREAM, true)
	number.name = "Value"
	line.add_child(number)
	if not unit.is_empty() and value != NONE_DASH: line.add_child(_text(unit, 18, UiTokens.MUTED))
	_grow_with(tile, [words], number)
	return tile

func _journey_tile() -> Control:
	var tile := PanelContainer.new()
	tile.name = "ProfileStat_FullJourney"
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(FJ_FILL, 18, FJ_EDGE), 16.0, 8.0))
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	tile.add_child(column)
	column.add_child(_text(PlayerCopy.PROFILE_FULL_JOURNEY, 15 if _compact else 16, GOLD))
	var since := _text(PlayerCopy.PROFILE_SINCE % _month_text(str(_profile.since)), 22, UiTokens.CREAM, true)
	since.name = "Value"
	column.add_child(since)
	_grow_with(tile, [column.get_child(0)], since, 0.6)
	return tile

## A chip's label and value follow its height (a tall chip on a roomy phone reads bigger, a short one keeps the base size).
## `value_scale` shrinks the value for a longer line ("since Mar 2026").
func _grow_with(tile: Control, labels: Array, value: Label, value_scale := 1.0) -> void:
	tile.resized.connect(func() -> void:
		var h := tile.size.y
		for label: Label in labels:
			label.add_theme_font_size_override("font_size", int(clampf(h * 0.14, LABEL_FONT.x, LABEL_FONT.y)))
		value.add_theme_font_size_override("font_size", int(clampf(h * 0.30 * value_scale, VALUE_FONT.x * value_scale, VALUE_FONT.y * value_scale))))

func _best_times() -> Control:
	var column := VBoxContainer.new()
	column.name = "ProfileBest"
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = BEST_SHARE
	column.add_theme_constant_override("separation", 4)
	column.add_child(_text(PlayerCopy.PROFILE_BEST_TIMES.to_upper(), 15, UiTokens.SOFT, true))
	# Every level's row: they share the height while they fit, and scroll once there are too many.
	var scroll := ScrollContainer.new()
	scroll.name = "ProfileBestScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	ThemeRules.touch_scroll(scroll)
	column.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.name = "ProfileBestRows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	scroll.add_child(rows)
	var best: Dictionary = _profile.get("best", {})
	for key: String in chapter_keys:
		var item := Registry.descriptor(key)
		var ticks := int(best.get(str(item.get("level_id", key.get_slice("@", 0))), 0))
		var row := PanelContainer.new()
		row.name = "ProfileBest_" + key.get_slice("@", 0)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.custom_minimum_size.y = BEST_ROW_LEAST
		# A drag on a row scrolls the list.
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(ROW_FILL, 12), 14.0, 0.0))
		var line := HBoxContainer.new()
		row.add_child(line)
		var level := _text(str(item.get("title", key)), 16 if _compact else 18, UiTokens.SOFT)
		level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		level.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(level)
		var time := _text(Runs.time_text(ticks) if ticks > 0 else NONE_DASH, 19 if _compact else 21, UiTokens.CREAM if ticks > 0 else Color("6f9488"), true)
		time.name = "Time"
		line.add_child(time)
		rows.add_child(row)
	return column

## "48 h 12 m", "12 m" or a dash for a player with no time yet.
static func _time_text(ticks: Variant) -> String:
	if not (ticks is int or ticks is float) or ticks < 0: return NONE_DASH
	var minutes := int(ticks) / Runs.TICK_RATE / 60
	if minutes < 60: return PlayerCopy.PROFILE_MINUTES % str(minutes)
	return PlayerCopy.PROFILE_HOURS_MINUTES % [str(minutes / 60), str(minutes % 60)]

static func _number(value: Variant) -> String:
	return PollenMoney.grouped(int(value)) if (value is int or value is float) and value >= 0 else NONE_DASH

## "2026-03" as "Mar 2026".
static func _month_text(month: String) -> String:
	var bits := month.split("-")
	if bits.size() != 2 or not bits[1].is_valid_int(): return month
	return "%s %s" % [MONTHS[clampi(int(bits[1]) - 1, 0, 11)], bits[0]]

# Outfit --------------------------------------------------------------------------------------------

func _outfit(_own: bool) -> Control:
	var grid := VBoxContainer.new()
	grid.name = "ProfileOutfit"
	grid.add_theme_constant_override("separation", 12)
	var worn := _worn()
	var clean := Outfit.from(worn)
	var art := clampf((_panel.size.y - 40.0 - 2.0 * WardrobePage.CARD_SIZE.y) / (2.0 * WardrobePage.CARD_PICTURE) + 1.0, 1.0, 1.8) if _panel.size.y > 0.0 else 1.4
	# The first row's four cards share the panel's width, less its padding and the gaps.
	var card_width := (_panel.size.x - 28.0 - 3.0 * 12.0) / 4.0 if _panel.size.x > 0.0 else 190.0
	for slots: Array in OUTFIT_ROWS:
		var line := HBoxContainer.new()
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		line.add_theme_constant_override("separation", 12)
		grid.add_child(line)
		for slot: String in slots:
			var entry := _entry(slot, clean, worn)
			var card: Control = WardrobePage.card_for(entry, false, false, reduced_motion, false, false, Callable(), PlayerCopy.PROFILE_SLOT_WORDS[slot], art, card_width) if not entry.is_empty() else _empty_card(slot, art)
			if entry.is_empty(): card.name = "ProfileEmpty_" + slot
			card.custom_minimum_size.x = 0
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.size_flags_stretch_ratio = 1.0 if slots.size() == 4 else 4.0 / 3.0
			line.add_child(card)
	return grid

## The wardrobe entry for what is worn in `slot`, or {} when nothing is.
func _entry(slot: String, clean: Dictionary, worn: Dictionary) -> Dictionary:
	if slot == "back":
		var ability := Outfit.back_ability(str(clean.get(Outfit.BACK, "")))
		if ability.is_empty(): return {}
		return {"id": "pack_" + ability, "name": str(PlayerCopy.ABILITY_NAMES.get(ability, ability.capitalize())), "tier": AbilityCatalog.rarity(ability), "slot": "back", "look": {Outfit.BACK: str(clean[Outfit.BACK])}, "owned": true, "worn": true}
	var id := str(clean.get(slot, ""))
	if id.is_empty(): return {}
	return {"id": id, "name": Catalog.display_name(id), "tier": Catalog.tier(id), "slot": slot, "owned": true, "worn": true, "sold": false, "price": 0}

## A slot with nothing worn: the card's frame, plain, with the word None.
func _empty_card(slot: String, art: float) -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = WardrobePage.CARD_SIZE + Vector2(0.0, WardrobePage.CARD_PICTURE * (art - 1.0))
	card.add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(Color(1, 1, 1, 0.05), 16, Color("3f6a60")), 10.0, 8.0))
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(column)
	var words := _text(PlayerCopy.PROFILE_NOTHING_WORN, 20, UiTokens.MUTED, true)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(words)
	var chip := ShopKit.tag(PlayerCopy.PROFILE_SLOT_WORDS[slot])
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(chip)
	return card

# Helpers -------------------------------------------------------------------------------------------

func _note(words: String, retry: bool) -> Control:
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	var line := _text(words, 24, UiTokens.SOFT)
	line.name = "ProfileNote"
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(line)
	if retry:
		var again := Button.new()
		again.name = "ProfileRetry"
		again.text = PlayerCopy.PROFILE_RETRY
		again.custom_minimum_size = Vector2(200, 52)
		again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		again.focus_mode = Control.FOCUS_NONE
		again.pressed.connect(func() -> void: _load(true))
		OfflineHold.hold_online(again)
		column.add_child(again)
	return column

func _text(value: String, font_size: int, ink: Color, heading: bool = false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_font_override("font", SettingsKit.font(600, heading))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

## Takes the children out at once, so the new ones keep their names.
static func _clear(holder: Node) -> void:
	for child: Node in holder.get_children():
		holder.remove_child(child)
		child.queue_free()

## The soft floor the big pip stands on.
class Stage extends Control:
	func _draw() -> void:
		var centre := Vector2(size.x * 0.5, size.y - 22.0)
		draw_set_transform(centre, 0.0, Vector2(1.0, 0.16))
		draw_circle(Vector2.ZERO, minf(size.x * 0.4, 170.0), Color(0, 0, 0, 0.34), true, -1.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
