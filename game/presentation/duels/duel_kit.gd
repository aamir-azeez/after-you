extends RefCounted
## The duel pages' shared pieces (presentation/duels/): panels, text, the two
## button looks, a pair of still pips, a chapter picture and a row of step
## dots. Every page builds from these, so the lobby, the duel page and the
## result page look the same. Pips are always still (kit/pip_avatar.gd), so a
## page of tiles runs no 3D views and draws nothing per frame. Every pip wears
## its player's look: this player's own from services/own_look.gd, anyone
## else's as the server sent it, cleaned by services/outfit.gd, so an item
## this build is not offered never shows. A friend the duel replies say nothing
## about (the party page's friends, Start a duel's list) wears the look this
## phone last heard them wear in a room (last_seen).
const ThemeRules = preload("res://presentation/control_theme.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const SettingsKit = preload("res://presentation/settings_kit.gd")
const PipStage = preload("res://presentation/kit/pip_stage.gd")
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const ThumbnailShelf = preload("res://presentation/chapter_thumbnail_shelf.gd")
const Thumbnails = preload("res://services/chapter_thumbnail_catalog.gd")
const Dots = preload("res://presentation/duels/duel_dots.gd")
const Outfit = preload("res://services/outfit.gd")
const TurnLooks = preload("res://services/turn_looks.gd")
const PageFrame = preload("res://presentation/kit/page_frame.gd")
const DuelModel = preload("res://services/duel_model.gd")
const DuelPenalty = preload("res://services/duel_penalty.gd")
const TryPill = preload("res://presentation/try_pill.gd")
const ProfileTap = preload("res://presentation/kit/profile_tap.gd")
const CLOCK_ICON = preload("res://assets/ui/social/clock.svg")
const BACKGROUND := Color("123936")
const PANEL_FILL := Color("163f3b")
const PANEL_EDGE := Color("2d5a53")
const CARD_FILL := Color("1b4641")
const LANE_FILL := Color("123531")
const HIGHLIGHT_EDGE := Color("a6d9c4")
## The worlds' pips by slot, as the leaderboard rows draw them.
const FIRST_PIP := Color("f4c38d")
const SECOND_PIP := Color("91d6c6")

static func text(value: String, font_size: int, ink: Color = UiTokens.CREAM, heading: bool = false) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	label.add_theme_font_override("font", SettingsKit.font(600, heading))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

## A one-line `label` that never grows past its place: a long name ends in an
## ellipsis instead of widening the card around it. It keeps at least `least`
## and, when `most` is given, its text's own width up to `most`.
static func fitted(label: Label, least: float = 0.0, most: float = 0.0) -> Label:
	var own := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = maxf(least, minf(ceilf(own), most)) if most > 0.0 else least
	return label

## A one-line heading that fits its place whatever the name in it: the largest font size, from
## `largest` down to `smallest`, at which its words fit the width it was given.
static func shrinking(value: String, largest: int, smallest: int, ink: Color = UiTokens.CREAM) -> Label:
	var label := text(value, largest, ink, true)
	label.clip_text = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.resized.connect(func() -> void:
		var font := label.get_theme_font("font")
		var fitting := largest
		while fitting > smallest and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fitting).x > label.size.x: fitting -= 1
		if label.get_theme_font_size("font_size") != fitting: label.add_theme_font_size_override("font_size", fitting))
	return label

static func wrapped(value: String, font_size: int, ink: Color = UiTokens.SOFT, heading: bool = false) -> Label:
	var label := text(value, font_size, ink, heading)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

## A list that scrolls on its own inside `parent`, as every duel list does: the shared
## scrolling column (kit/page_frame.gd scrolling: its bar only while the list is longer
## than its room, with room kept beside it then), a drag anywhere scrolls it
## (control_theme.gd touch_scroll), and the pages' quiet bar (settings_kit.gd). The page
## around it then stops scrolling (duel_page_base.gd), so a list never scrolls inside a
## scrolling page. Returns the list's column; its ScrollContainer is named `scroll_name`.
static func scrolling_list(parent: Control, separation: int, scroll_name: String = "") -> VBoxContainer:
	var column := PageFrame.scrolling(parent, separation)
	var scroll := column.get_parent().get_parent() as ScrollContainer
	if not scroll_name.is_empty(): scroll.name = scroll_name
	ThemeRules.touch_scroll(scroll)
	SettingsKit.style_scroll(scroll, false)
	return column

## The ScrollContainer around a list scrolling_list() made.
static func list_scroll(column: Control) -> ScrollContainer:
	return column.get_parent().get_parent() as ScrollContainer

static func panel(node_name: String, fill: Color = PANEL_FILL, edge: Color = PANEL_EDGE, radius: int = 18, pad: float = 14.0) -> PanelContainer:
	var box := PanelContainer.new()
	box.name = node_name
	var style := ThemeRules.rounded(fill, radius, edge)
	ThemeRules.padded(style, pad, pad * 0.75)
	box.add_theme_stylebox_override("panel", style)
	return box

## The show-my-name choice as one small panel: its words, then `faint` in a softer
## ink and regular weight when given, and a switch at the end (the public duels first-time card and the
## name prompt). The switch is the child named `switch_name`.
static func switch_row(node_name: String, switch_name: String, words: String, on: bool, faint: String = "") -> PanelContainer:
	var row := panel(node_name, PANEL_FILL, PANEL_EDGE, 12, 10.0)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	row.add_child(line)
	var said: Control
	if faint.is_empty():
		said = text(words, 18, UiTokens.CREAM, true)
	else:
		var both := RichTextLabel.new()
		both.fit_content = true
		both.scroll_active = false
		both.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		both.mouse_filter = Control.MOUSE_FILTER_IGNORE
		both.add_theme_font_override("normal_font", SettingsKit.font(600, true))
		both.add_theme_font_size_override("normal_font_size", 18)
		both.push_color(UiTokens.CREAM)
		both.add_text(words + " ")
		both.pop()
		# The quiet part as the cards' other notes: regular Nunito in the soft ink.
		both.push_font(SettingsKit.font(400), 16)
		both.push_color(UiTokens.SOFT)
		both.add_text(faint)
		both.pop()
		both.pop()
		said = both
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	said.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(said)
	var toggle := CheckButton.new()
	toggle.name = switch_name
	toggle.button_pressed = on
	toggle.accessibility_name = words
	toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(toggle)
	return row

## The cream primary (the theme's own button) or the outlined secondary.
static func button(label: String, action: Callable, primary: bool = true, height: float = 52.0) -> Button:
	var made := Button.new()
	made.text = label
	made.custom_minimum_size = Vector2(0, height)
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not primary: ThemeRules.secondary(made)
	if action.is_valid(): made.pressed.connect(action)
	return made

## Puts `texture` on `made` at a fixed size, at its right end unless `left`.
static func icon_on(made: Button, texture: Texture2D, left: bool = false, width: int = 24) -> void:
	made.icon = texture
	made.expand_icon = true
	made.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
	made.add_theme_constant_override("icon_max_width", width)
	made.add_theme_constant_override("h_separation", 14)

## A small rounded label: mint for "Your turn", glass for anything else.
static func pill(value: String, lit: bool, font_size: int = 17) -> PanelContainer:
	var box := PanelContainer.new()
	var style := ThemeRules.rounded(UiTokens.MINT if lit else Color("204d47"), 10, Color.TRANSPARENT if lit else PANEL_EDGE)
	ThemeRules.padded(style, 14.0, 3.0)
	box.add_theme_stylebox_override("panel", style)
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := text(value, font_size, UiTokens.INK if lit else UiTokens.CREAM, lit)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	return box

## The coral "+N s" chip for the retries and extra turns a lane's time holds (DuelModel.lane `penalty`, services/duel_penalty.gd),
## beside the pair's time on the lobby tile and the duel page and under it on the result page. Null for none.
static func penalty_chip(lane: Dictionary, font_size: int = 15) -> Control:
	var seconds := DuelPenalty.seconds_of(int(lane.get("penalty", 0)))
	if seconds < 1: return null
	var chip := TryPill.new(font_size)
	chip.name = "PenaltyChip"
	chip.show_penalty(seconds)
	return chip

## An open duel's time left tag (services/duel_model.gd time_left_text): the clock and the words, coral
## under a day. Null when the duel sends no end (over, or a server without it). `now`: this phone's ticks.
static func time_tag(view: Dictionary, now: int, font_size: int = 15) -> PanelContainer:
	var left := DuelModel.time_left_ms(view, now)
	if left < 0: return null
	var urgent := DuelModel.time_left_urgent(left)
	var style := ThemeRules.rounded(ThemeRules.DANGER_FILL if urgent else Color(0.055, 0.19, 0.20, 0.88), 10, ThemeRules.DANGER_EDGE if urgent else UiTokens.SECONDARY_BORDER)
	style.content_margin_left = 8
	style.content_margin_right = 10
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	var tag := PanelContainer.new()
	tag.name = "DuelTimeLeft"
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(row)
	var ink: Color = ThemeRules.DANGER_INK if urgent else UiTokens.CREAM
	var icon := TextureRect.new()
	icon.texture = CLOCK_ICON
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(font_size + 1, font_size + 1)
	icon.modulate = ink
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var words := text(DuelModel.time_left_text(left), font_size, ink, true)
	words.name = "DuelTimeLeftWords"
	row.add_child(words)
	return tag

## Puts `tag` at the top left of a picture (Kit.picture), on a free layer: the picture's frame fills its children.
static func on_picture(picture: Control, tag: Control, at: Vector2 = Vector2(6, 6)) -> void:
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.add_child(layer)
	layer.add_child(tag)
	tag.position = at

## A pair's two still pips in slot order (services/duel_model.gd members and
## looks): the member who is `me` is this player's own pip in their own look,
## wherever they sit; every other wears `looks` at its slot.
## `place`: pip_outfit.gd PLACES (STAGE on a duel's own page and its result).
## `tap`(slot): when valid, each pip of a member opens that player's overview (kit/profile_tap.gd, named "PipTap<slot>").
static func pips(pip_size: Vector2, members: Array = [null, null], me: String = "", looks: Array = [], separation: int = 4, place: StringName = PipOutfit.STUDIO, face: StringName = PipStage.REST_FACE, tap: Callable = Callable()) -> HBoxContainer:
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", separation)
	pair.alignment = BoxContainer.ALIGNMENT_CENTER
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in range(2):
		var member: Variant = members[index] if index < members.size() else null
		var made := pip(pip_size, FIRST_PIP if index == 0 else SECOND_PIP, member != null and not me.is_empty() and member == me, looks[index] if index < looks.size() else {}, place, face)
		if tap.is_valid() and member != null:
			var slot := index
			made = ProfileTap.over(made, "PipTap%d" % slot, func() -> void: tap.call(slot))
		pair.add_child(made)
	return pair

## A single still pip: the player's own when `own`, otherwise wearing `look`,
## drawn for `place` (pip_outfit.gd PLACES: STAGE on a duel's own page and its
## result, which are a room and a result, so a worn foot ring shows there; a
## picture in a list or picker otherwise).
static func pip(pip_size: Vector2, color: Color, own: bool = false, look: Variant = {}, place: StringName = PipOutfit.STUDIO, face: StringName = PipStage.REST_FACE) -> Control:
	var made := PipAvatar.new(true, color, pip_size, true, own)
	made.place = place
	made.face = face
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not own: made.wear(Outfit.from(look))
	return made

## The look this phone last heard `id` wear in a room (services/turn_looks.gd
## members), or {} for someone it never shared a room with. No request.
static func last_seen(id: Variant) -> Dictionary:
	return TurnLooks.shared().member(str(id)) if id is String else {}

## The chapter's real capture in a rounded frame, loaded off the main thread.
static func picture(key: String, frame_size: Vector2, radius: int = 12) -> PanelContainer:
	var frame := ChapterArt.picture_frame(frame_size, radius)
	ThumbnailShelf.fill(frame.get_child(0) as TextureRect, Thumbnails.path(key))
	return frame

## Step dots no wider than `width`: a long chapter's dots shrink, down to 8 pixels.
static func dots_within(done: int, total: int, width: float, largest: float = 24.0, counted: int = -1) -> Control:
	return dots(done, total, clampf(width / maxf(1.0, total * 1.45), 8.0, largest), counted)

## A lane's dots (services/duel_model.gd lane): the turns its time covers bright, the rest it played soft.
static func lane_dots(lane: Dictionary, width: float, largest: float = 24.0) -> Control:
	return dots_within(int(lane.played), int(lane.total), width, largest, int(lane.counted))

## A result's stages: a dot per stage on one joined line that ends in the chapter's round badge.
static func stage_line(done: int, total: int, key: String, width: float, badge: float = 44.0) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 0)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot := clampf((width - badge - 12.0) / maxf(1.0, total * 2.0 - 1.0), 8.0, 24.0)
	var row := Dots.new()
	row.name = "ResultStages"
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.setup(done, total, dot, 12.0)
	line.add_child(row)
	var frame := picture(key, Vector2(badge, badge), int(badge * 0.5))
	frame.name = "ResultChapterBadge"
	line.add_child(frame)
	return line

static func dots(done: int, total: int, dot: float = 16.0, counted: int = -1) -> Control:
	var row := Dots.new()
	row.setup(done, total, dot, -1.0, counted)
	return row

## Removes children at once, so new ones keep their names.
static func clear(holder: Node) -> void:
	for child: Node in holder.get_children():
		holder.remove_child(child)
		child.queue_free()

static func showing(node: Variant) -> bool:
	return is_instance_valid(node) and not node.is_queued_for_deletion()
