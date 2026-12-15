extends CanvasLayer
## What every duel page shares: the deep green page, a header with Back, a
## title, a quiet line beside it (or, while a page shows one, something that
## takes its place: the lobby's energy meter, header_beside) and an optional
## button at the right, and a
## body that lays out again only when the safe area changes. The body scrolls
## when it is taller than the space under the header (a long name, a short
## screen), so nothing runs past the page's bottom spacing. A page builds its
## body in _build() and redraws its content in _render(); it never redraws per
## frame. Back closes the page's own pop-up first, then the page.
const Kit = preload("res://presentation/duels/duel_kit.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const SettingsKit = preload("res://presentation/settings_kit.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const BACK_ICON = preload("res://assets/ui/social/arrow-left.svg")
const ARROW_ICON = preload("res://assets/ui/social/arrow-right.svg")

signal closed
## A short line for the app's pop-up (presentation/toast.gd).
signal notice(text: String, news: bool)

## The layer this page draws on; a page opened over another draws one above it.
var stack_layer := 61
var root: Control
var body: Control
var compact := false
## A safe area under 800 high (every phone's landscape): a page with a full card uses its tighter sizes.
var short := false
var _margin: MarginContainer
var _title: Label
var _subtitle: Label
var _header: HBoxContainer
var _alive := true
var _modal: Control
## A screen of another kind over this page that takes Back itself (hold_back), while it is up.
var _back_holder: Node
var _page_scroll: ScrollContainer

func _ready() -> void:
	layer = stack_layer
	root = Control.new()
	root.name = page_name()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = Theme.new()
	root.theme.default_font = SettingsKit.font(600)
	root.theme.default_font_size = 20
	root.theme.set_color("font_color", "Label", UiTokens.CREAM)
	ThemeRules.install_buttons(root.theme)
	add_child(root)
	var background := ColorRect.new()
	background.color = Kit.BACKGROUND
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(background)
	SafeArea.bleed(background)
	var behind := backdrop()
	if behind != null: root.add_child(behind)
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	_margin.add_child(layout)
	_header = HBoxContainer.new()
	_header.add_theme_constant_override("separation", 18)
	layout.add_child(_header)
	var back := Button.new()
	back.name = page_name() + "Back"
	back.text = PlayerCopy.LEADERBOARD_BACK
	back.custom_minimum_size = Vector2(132, 52)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ThemeRules.danger(back, BACK_ICON)
	back.pressed.connect(go_back)
	_header.add_child(back)
	_title = Kit.text(title_text(), 50, UiTokens.CREAM, true)
	_title.name = page_name() + "Title"
	_header.add_child(_title)
	_subtitle = Kit.text(subtitle_text(), 22, UiTokens.SOFT)
	_subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subtitle.size_flags_vertical = Control.SIZE_SHRINK_END
	_subtitle.custom_minimum_size.y = 52
	_subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_header.add_child(_subtitle)
	# The quiet line gives way to what stands beside the title while that shows (the energy meter).
	var beside := header_beside()
	if beside != null:
		_header.add_child(beside)
		beside.visibility_changed.connect(_beside_shown.bind(beside))
		_beside_shown(beside)
	var trailing := header_action()
	if trailing != null: _header.add_child(trailing)
	var scroll := ScrollContainer.new()
	scroll.name = page_name() + "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	# A drag anywhere on the page scrolls it, with a finger's slop so taps still press.
	ThemeRules.touch_scroll(scroll)
	SettingsKit.style_scroll(scroll, false)
	layout.add_child(scroll)
	_page_scroll = scroll
	body = VBoxContainer.new()
	body.name = page_name() + "Body"
	# Filling the scroll's height while it fits, so a panel that takes the rest of the page still does.
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(body as VBoxContainer).add_theme_constant_override("separation", 12)
	scroll.add_child(body)
	SafeArea.watch(self, _layout)
	_layout()
	opened()

## The page's node name; overridden.
func page_name() -> String: return "DuelPage"
func title_text() -> String: return ""
func subtitle_text() -> String: return ""
## What draws between the page's green and its content, or null.
func backdrop() -> Control: return null
## A button at the header's right, or null.
func header_action() -> Control: return null
## What stands beside the title in place of the quiet line while it shows, or null.
func header_beside() -> Control: return null

func _beside_shown(beside: Control) -> void:
	if is_instance_valid(_subtitle): _subtitle.text = "" if beside.visible else subtitle_text()
## Builds the body for the current size.
func _build() -> void: pass
## Called once, after the first build.
func opened() -> void: pass

func set_title(value: String, subtitle: String = "") -> void:
	if is_instance_valid(_title): _title.text = value
	if is_instance_valid(_subtitle): _subtitle.text = subtitle

func _layout() -> void:
	if not is_instance_valid(_margin): return
	var rect := get_viewport().get_visible_rect()
	var safe := SafeArea.rect(get_viewport())
	# Compact on a narrow safe area, or one shorter than a phone's full height: any
	# bottom inset (a gesture bar), the Duo's outer display with its camera band on top.
	var now_compact := safe.size.x < 1100 or safe.size.y < SafeArea.PAGE_HEIGHT - 0.5
	var side := SafeArea.centred(safe.size.x, 1240, 18)
	var tall := SafeArea.centred(safe.size.y, SafeArea.PAGE_HEIGHT, 12 if now_compact else 16)
	SafeArea.pad(_margin, rect, safe, side, tall, side, tall)
	_title.add_theme_font_size_override("font_size", 40 if now_compact else 50)
	var now_short := safe.size.y < 800.0
	if now_compact != compact or now_short != short or body.get_child_count() == 0:
		compact = now_compact
		short = now_short
		Kit.clear(body)
		_build()
		# A page whose lists scroll on their own (Kit.scrolling_list) does not scroll as well: never a scroll inside a scroll.
		var lists := body.find_children("*", "ScrollContainer", true, false).any(func(scroll: ScrollContainer) -> bool: return scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED)
		_page_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if lists else ScrollContainer.SCROLL_MODE_AUTO

func close() -> void:
	if not _alive: return
	_alive = false
	closed.emit()
	queue_free()

func alive() -> bool:
	return _alive and is_inside_tree()

func go_back() -> void:
	if back_held(): return
	if Kit.showing(_modal): _modal.go_back()
	else: close()

## Opens a card over this page (presentation/in_game_modal.gd), the one Back
## closes before the page; null while another card is up or the page is closing.
func sheet(node_name: String, title: String, subtitle: String = "", opener: Control = null) -> Control:
	if Kit.showing(_modal) or not _alive: return null
	_modal = preload("res://presentation/in_game_modal.gd").open(root, node_name, title, subtitle, opener)
	return _modal

## Closes the card over this page, if one is up (a card that must show now, such as the out-of-energy card).
func close_sheet() -> void:
	if Kit.showing(_modal): _modal.close(false)
	_modal = null

## Lets `screen` (a full screen of its own, such as the community rules) take Back while it is up,
## so one Back never closes it and this page too.
func hold_back(screen: Node) -> void:
	_back_holder = screen

func back_held() -> bool:
	return is_instance_valid(_back_holder) and _back_holder.is_inside_tree()

## Keeps `modal` (a card another script opened over this page's root) as this page's own
## pop-up, so Back closes it first and a second card waits for it to close.
func hold_modal(modal: Control) -> void:
	if not Kit.showing(_modal): _modal = modal
	elif modal != _modal: modal.queue_free()

## Opens a question card over this page. `destructive`: the confirm is the coral one and the cream
## cancel keeps things as they are (Keep playing), so the confirm never takes the focus.
func ask(node_name: String, title: String, line: String, confirm_text: String, confirm: Callable, cancel_text: String, destructive: bool = false) -> void:
	if sheet(node_name, title) == null: return
	_modal.label(line)
	var send: Button = _modal.add_actions(confirm_text, func() -> void:
		_modal.close(false)
		confirm.call(), cancel_text, destructive)
	if not destructive: send.grab_focus()
