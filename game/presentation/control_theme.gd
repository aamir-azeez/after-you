extends RefCounted
## Shared controls for the original islands and authored chapters.
const TapReach = preload("res://presentation/kit/tap_reach.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const INK := UiTokens.INK
const CREAM := UiTokens.CREAM
const DANGER_INK := Color("503a37")
## The coral of Back and destructive actions (danger), and of anything that must read as urgent beside them.
const DANGER_FILL := Color("e9b3aa")
const DANGER_EDGE := Color("bd8982")
## The soft warning colour: Back's fill, an alert row's edge, Safety's label.
const CORAL := Color("e9b3aa")
const CHOICE_PANEL := Color("173f39")
const CHOICE_BORDER := Color("668e7f")
const CHOICE_HIGHLIGHT := Color("315e53")
const TOUCH_SCROLL_META := "touch_scroll"
const TouchInput = preload("res://presentation/touch_input.gd")
const EmptyState = preload("res://presentation/empty_state.gd")

## `docked`: the width of a control docked beside the buttons, toward the
## middle (ChapterControls.dock_beside_finish), kept clear too.
static func hint_bounds(ui_width: float, left_handed: bool, docked: float = 0.0) -> Rect2:
	# Reserve the full joystick touch area and both action buttons, not just
	# their artwork. These margins cover either existing control layout.
	var left := (258.0 + docked) if left_handed else 218.0
	var right := ui_width - (218.0 if left_handed else 258.0 + docked)
	var width := minf(680.0, maxf(120.0, right - left))
	return Rect2((left + right - width) / 2.0, -94, width, 78)

static func empty_state(parent: Control, art: String, title: String, text: String, below: Control = null, wide: bool = false, tile: Vector3 = Vector3.ZERO) -> Control:
	## An empty list's placeholder (presentation/empty_state.gd), with an
	## optional control of the screen's own under its text. wide is the
	## screen's own wide layout (Replays' split). tile (width, picture height,
	## gap) makes it a row of ghost tiles of that real size. It fills its list, so the
	## list should expand within its scroller.
	var empty := EmptyState.new()
	empty.setup(art, title, text, below, wide, tile)
	parent.add_child(empty)
	return empty

static func rounded(color: Color, radius: int=16, border: Color=Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color=color
	style.set_corner_radius_all(radius)
	style.set_border_width_all(1 if border.a>0 else 0)
	style.border_color=border
	return style

## The shared card frame's surface (UiTokens CARD_*): rounded, filled and edged.
## `padding` adds the frame's padding as content margins; a card that pads with
## its own container passes false.
static func card_surface(padding: bool = true) -> StyleBoxFlat:
	var surface := rounded(UiTokens.CARD_FILL,UiTokens.CARD_RADIUS,UiTokens.CARD_BORDER)
	if padding: padded(surface,UiTokens.CARD_PAD_X,UiTokens.CARD_PAD_Y)
	return surface

static func padded(style: StyleBox, horizontal: float = 18.0, vertical: float = 10.0) -> StyleBox:
	## Text and icons need breathing room from the rounded border on every state.
	style.content_margin_left = horizontal
	style.content_margin_right = horizontal
	style.content_margin_top = vertical
	style.content_margin_bottom = vertical
	return style

static func install_buttons(theme: Theme) -> void:
	for state: String in ["normal","hover","pressed","hover_pressed"]:
		var color := CREAM if state=="normal" else UiTokens.CREAM_HOVER if state=="hover" else UiTokens.MINT
		theme.set_stylebox(state,"Button",padded(rounded(color)))
		theme.set_color("font_color" if state=="normal" else "font_"+state+"_color","Button",INK)
		# An icon (the white line icons, an arrow) takes the label's ink: white on cream is 1.2:1, ink on cream 10:1.
		theme.set_color("icon_"+state+"_color","Button",INK)
	theme.set_stylebox("disabled","Button",padded(rounded(UiTokens.DISABLED_FILL)))
	theme.set_color("font_disabled_color","Button",UiTokens.DISABLED_TEXT)
	theme.set_color("icon_disabled_color","Button",UiTokens.DISABLED_TEXT)
	# Focused cream buttons keep dark ink; the engine default is a light colour.
	theme.set_color("font_focus_color","Button",INK)
	theme.set_color("icon_focus_color","Button",INK)
	theme.set_stylebox("focus","Button",padded(rounded(Color.TRANSPARENT,16,UiTokens.MINT)))

static func secondary(button: Button) -> void:
	button.add_theme_stylebox_override("normal",padded(rounded(UiTokens.SECONDARY,14,UiTokens.SECONDARY_BORDER)))
	button.add_theme_color_override("font_color",CREAM)
	button.add_theme_color_override("font_focus_color",CREAM)
	# Its icon is inked like its label: cream on the dark fill (8:1), the theme's ink once hover or press turns it cream or mint.
	button.add_theme_color_override("icon_normal_color",CREAM)
	button.add_theme_color_override("icon_focus_color",CREAM)

## An icon-only button's room: every state's padding shrinks to what leaves the whole `icon_side` icon
## (the button's own size minus the icon, halved), so a text button's side padding never squeezes the icon.
static func icon_square(button: Button, icon_side: float) -> void:
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", int(icon_side))
	var room := maxf(0.0, (minf(button.custom_minimum_size.x, button.custom_minimum_size.y) - icon_side) / 2.0)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var style := button.get_theme_stylebox(state).duplicate()
		padded(style, room, room)
		button.add_theme_stylebox_override(state, style)

## Every button state the theme can tint an icon in.
const ICON_STATES := ["normal","hover","pressed","hover_pressed","focus","disabled"]

## `button`'s icon in its own colours in every state, disabled too, never inked like the label:
## for artwork whose license forbids recolouring (Apple's Game Center icon).
static func own_colour_icon(button: Button) -> void:
	for state: String in ICON_STATES:
		button.add_theme_color_override("icon_%s_color" % state, Color.WHITE)

static func selected_tab(button: Button) -> void:
	## The current tab or toggle option: a lighter teal pill. Cream stays
	## reserved for the screen's primary action.
	var fill := padded(rounded(UiTokens.SELECTED,14))
	for state: String in ["normal","hover","pressed","hover_pressed","disabled"]:
		button.add_theme_stylebox_override(state,fill)
	for key: String in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color","font_disabled_color","icon_normal_color","icon_disabled_color"]:
		button.add_theme_color_override(key,CREAM)

static func plain_tab(button: Button) -> void:
	## Unselected tabs read as text until chosen.
	button.add_theme_stylebox_override("normal",padded(rounded(Color.TRANSPARENT,14)))
	button.add_theme_stylebox_override("hover",padded(rounded(Color(1,1,1,0.06),14)))
	button.add_theme_stylebox_override("pressed",padded(rounded(UiTokens.SELECTED,14)))
	button.add_theme_stylebox_override("hover_pressed",padded(rounded(UiTokens.SELECTED,14)))
	button.add_theme_color_override("font_color",UiTokens.SOFT)
	for key: String in ["font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color"]:
		button.add_theme_color_override(key,CREAM)

static func outlined_tab(button: Button) -> void:
	## An unselected tab that still shows its own edge, so a row of tabs reads
	## as separate controls; selected_tab keeps the filled look.
	button.add_theme_stylebox_override("normal",padded(rounded(Color("1b4941"),14,UiTokens.SECONDARY_BORDER)))
	button.add_theme_stylebox_override("hover",padded(rounded(UiTokens.SECONDARY,14,Color("6f9a8c"))))
	button.add_theme_stylebox_override("pressed",padded(rounded(UiTokens.SELECTED,14)))
	button.add_theme_stylebox_override("hover_pressed",padded(rounded(UiTokens.SELECTED,14)))
	button.add_theme_color_override("font_color",UiTokens.SOFT)
	for key: String in ["font_hover_color","font_pressed_color","font_hover_pressed_color","font_focus_color"]:
		button.add_theme_color_override(key,CREAM)

## A scroll's view reaching `room` past its box on every side while `content` stays where it would be without it, so
## an outline drawn outside a card (the picked Orchard card's ring) is never cut by the scroll's clip. The one place
## a card row or page scroll gets that room; add the returned box where the scroll would have gone.
static func with_room(scroll: ScrollContainer, content: Control, room: int) -> MarginContainer:
	var reach := MarginContainer.new()
	reach.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reach.size_flags_horizontal = scroll.size_flags_horizontal
	reach.size_flags_vertical = scroll.size_flags_vertical
	var inset := MarginContainer.new()
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.size_flags_vertical = content.size_flags_vertical
	for side: String in ["left", "right", "top", "bottom"]:
		reach.add_theme_constant_override("margin_" + side, -room)
		inset.add_theme_constant_override("margin_" + side, room)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	reach.add_child(scroll)
	scroll.add_child(inset)
	inset.add_child(content)
	return reach

static func touch_scroll(scroll: ScrollContainer) -> ScrollContainer:
	## Lets a drag that starts anywhere in the list scroll it, as the licenses
	## list always has: controls that do not take drags themselves pass the
	## press up to the scroller, and its scroll start cancels a pending tap.
	## Rows added later are adopted as they enter the tree. The list keeps a
	## finger's slop before scrolling, so a tap that wobbles still presses.
	TouchInput.apply(scroll)
	if not scroll.has_meta(TOUCH_SCROLL_META):
		scroll.set_meta(TOUCH_SCROLL_META,true)
		_adopt_touch_branch(scroll)
	return scroll

static func _adopt_touch_branch(node: Node) -> void:
	if not node.child_entered_tree.is_connected(_adopt_touch_node):
		node.child_entered_tree.connect(_adopt_touch_node)
	for child: Node in node.get_children():
		_adopt_touch_node(child)

static func _adopt_touch_node(node: Node) -> void:
	# Popups and layers are separate input roots with their own handling.
	if node is Window or node is CanvasLayer: return
	var control := node as Control
	if control != null and control.mouse_filter == Control.MOUSE_FILTER_STOP and not _keeps_own_drag(control):
		control.mouse_filter = Control.MOUSE_FILTER_PASS
	_adopt_touch_branch(node)

static func _keeps_own_drag(control: Control) -> bool:
	# Text entry, sliders and views that scroll themselves keep the gesture.
	var text := control as RichTextLabel
	if text != null: return text.selection_enabled or (text.scroll_active and not text.fit_content)
	if control.has_meta(&"keeps_own_drag"): return true
	return control is LineEdit or control is TextEdit or control is Slider or control is ScrollBar or control is SpinBox or control is ItemList or control is Tree

static func danger(button: Button, icon: Texture2D = null) -> void:
	## Reserved for Back and destructive actions. Coral stays soft while the
	## darker ink preserves readable text and icon contrast.
	if icon != null:
		button.icon = icon
		button.add_theme_constant_override("icon_max_width",22)
	# An icon-only control centres its icon in the 48 px target; a labelled one
	# keeps the icon inset from the left edge with the label centred.
	var icon_only := button.text.strip_edges().is_empty()
	if button.icon != null:
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if icon_only else HORIZONTAL_ALIGNMENT_LEFT
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("h_separation",0 if icon_only else 10)
	var inset := 12.0 if icon_only else 20.0
	for state: String in ["normal","hover","pressed","hover_pressed","disabled"]:
		var disabled := state == "disabled"
		var fill := Color("755b58") if disabled else DANGER_FILL
		if state == "hover": fill = Color("f2c2b8")
		if state in ["pressed","hover_pressed"]: fill = Color("d99a92")
		var foreground := Color("b8aaa5") if disabled else DANGER_INK
		button.add_theme_stylebox_override(state,padded(rounded(fill,14,DANGER_EDGE if not disabled else Color("786a66")),inset,8.0))
		button.add_theme_color_override("font_color" if state == "normal" else "font_"+state+"_color",foreground)
		button.add_theme_color_override("icon_"+state+"_color",foreground)
	button.add_theme_stylebox_override("focus",padded(rounded(Color.TRANSPARENT,14,Color("f5d1c9")),inset,8.0))
	button.add_theme_color_override("font_focus_color",DANGER_INK)
	button.add_theme_color_override("icon_focus_color",DANGER_INK)
	if not icon_only and button.icon != null:
		# Keep the back-arrow and its label together as one centred group.
		center_icon_label(button, inset)

static func danger_quiet(button: Button, icon: Texture2D = null) -> void:
	## A destructive action that stays out of the way: no fill, a thin coral
	## edge and coral text (a card's Start over, listed after the safe actions).
	if icon != null:
		button.icon = icon
		button.add_theme_constant_override("icon_max_width",22)
	if button.icon != null:
		button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("h_separation",10)
	for state: String in ["normal","hover","pressed","hover_pressed","disabled"]:
		var disabled := state == "disabled"
		var fill := Color.TRANSPARENT
		if state == "hover": fill = Color(DANGER_FILL, 0.16)
		if state in ["pressed","hover_pressed"]: fill = Color(DANGER_FILL, 0.28)
		var foreground := Color("8f8480") if disabled else DANGER_FILL
		button.add_theme_stylebox_override(state,padded(rounded(fill,14,Color(DANGER_EDGE, 0.55) if not disabled else Color("786a66")),20.0,8.0))
		button.add_theme_color_override("font_color" if state == "normal" else "font_"+state+"_color",foreground)
		button.add_theme_color_override("icon_"+state+"_color",foreground)
	button.add_theme_stylebox_override("focus",padded(rounded(Color.TRANSPARENT,14,Color("f5d1c9")),20.0,8.0))
	button.add_theme_color_override("font_focus_color",DANGER_FILL)
	button.add_theme_color_override("icon_focus_color",DANGER_FILL)

static func inset_button(button: Button, horizontal: float = 16, vertical: float = 8) -> void:
	# Off the tree a button's states it has no override for read Godot's own
	# styles, not After You's theme: copied then, a tapped button (touch keeps
	# hover) showed the engine's grey box under the theme's dark ink.
	if not button.is_inside_tree():
		button.tree_entered.connect(inset_button.bind(button, horizontal, vertical), CONNECT_ONE_SHOT)
		return
	for state: String in ["normal","hover","pressed","hover_pressed","disabled"]:
		var style := button.get_theme_stylebox(state).duplicate() as StyleBox
		style.content_margin_left = horizontal
		style.content_margin_right = horizontal
		style.content_margin_top = vertical
		style.content_margin_bottom = vertical
		button.add_theme_stylebox_override(state,style)

static func center_icon_label(button: Button, min_inset: float = 16.0) -> void:
	## A labelled icon button should read as one centred group: the icon, the
	## usual gap, then the label. Both sit left-aligned so they stay adjacent,
	## and equal left/right content margins recentre that group whenever the
	## button resizes. The margins follow the width, and margins raise the
	## button's minimum size, so a width once granted would never be given back
	## (a Back that grew stayed wide, its label pushed out of the pill): when the
	## container around the button changes size, the margins drop to the
	## natural inset first and are set again once the container has laid the
	## button out (_relax_icon_label). Only buttons laid out by a Container are recentred, so
	## fixed-size anchored HUD controls keep their own geometry. Icon-only and
	## text-only buttons keep the engine's own centring.
	if button.icon == null or button.text.strip_edges().is_empty():
		return
	button.set_meta("center_icon_label_inset", min_inset)
	if not button.has_meta("center_icon_label_wired"):
		button.set_meta("center_icon_label_wired", true)
		button.resized.connect(func(): _recenter_icon_label(button))
		button.tree_entered.connect(_watch_icon_label_parent.bind(button))
		button.tree_exiting.connect(_unwatch_icon_label_parent.bind(button))
		if button.is_inside_tree(): _watch_icon_label_parent(button)
	_recenter_icon_label(button)

## Every container above `button` is watched: the one right around it cannot shrink while the button holds its old width up
## (its minimum is the button's), so it is a narrower ancestor that tells.
## Watched only while the button is in the tree (_unwatch_icon_label_parent), so an ancestor that outlives it keeps
## no connection to a button that is gone.
static func _watch_icon_label_parent(button: Button) -> void:
	var ancestor := button.get_parent() as Control
	var seen: Dictionary = button.get_meta("center_icon_label_seen", {})
	var watches: Array = button.get_meta("center_icon_label_watches", [])
	while ancestor != null:
		if not seen.has(ancestor.get_instance_id()):
			seen[ancestor.get_instance_id()] = ancestor.size.x
			# A lambda each: a signal knows a bound static method by the method alone, so a second button could not watch.
			# Ids, not the nodes: a lambda that held the button would error ("Lambda capture was freed") once it is gone.
			var button_id := button.get_instance_id()
			var ancestor_id := ancestor.get_instance_id()
			var watch := func() -> void: _relax_icon_label(instance_from_id(button_id), instance_from_id(ancestor_id))
			ancestor.resized.connect(watch)
			watches.append([ancestor.get_instance_id(), watch])
		ancestor = ancestor.get_parent() as Control
	button.set_meta("center_icon_label_seen", seen)
	button.set_meta("center_icon_label_watches", watches)

static func _unwatch_icon_label_parent(button: Button) -> void:
	for entry: Array in button.get_meta("center_icon_label_watches", []):
		var ancestor := instance_from_id(entry[0]) as Control
		if ancestor != null and ancestor.resized.is_connected(entry[1]): ancestor.resized.disconnect(entry[1])
	button.remove_meta("center_icon_label_watches")
	button.remove_meta("center_icon_label_seen")

## An ancestor of `button` got narrower: the margins go back to the natural inset (the button may now get less width than its
## centred margins held up), then the group is centred again on the next frame, after the container's own layout. Wider or the same: nothing.
static func _relax_icon_label(button_ref: Variant, ancestor_ref: Variant) -> void:
	# Untyped on purpose: a freed button or ancestor must reach the validity check, not fail the typed argument.
	if not is_instance_valid(button_ref) or not is_instance_valid(ancestor_ref): return
	var button := button_ref as Button
	var ancestor := ancestor_ref as Control
	if button == null or ancestor == null or not button.has_meta("center_icon_label_inset"): return
	var seen: Dictionary = button.get_meta("center_icon_label_seen", {})
	var before: float = float(seen.get(ancestor.get_instance_id(), ancestor.size.x))
	seen[ancestor.get_instance_id()] = ancestor.size.x
	button.set_meta("center_icon_label_seen", seen)
	if ancestor.size.x >= before: return
	var inset: float = float(button.get_meta("center_icon_label_inset"))
	for state: String in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		if not button.has_theme_stylebox_override(state): continue
		var current := button.get_theme_stylebox(state)
		if current.content_margin_left == inset and current.content_margin_right == inset: continue
		var style := current.duplicate() as StyleBox
		style.content_margin_left = inset
		style.content_margin_right = inset
		button.add_theme_stylebox_override(state, style)
	# The next frame: the container has taken the smaller minimum and laid the button out by then.
	# By id: a button freed before the next frame leaves nothing the lambda holds.
	var id := button.get_instance_id()
	if button.is_inside_tree(): button.get_tree().process_frame.connect(func() -> void: _recenter_icon_label_later(instance_from_id(id)), CONNECT_ONE_SHOT)

static func _recenter_icon_label_later(button: Variant) -> void:
	if is_instance_valid(button) and (button as Node).is_inside_tree(): await (button as Node).get_tree().process_frame
	_recenter_icon_label(button)

static func _recenter_icon_label(target: Variant) -> void:
	# Each state keeps its own duplicated stylebox so shared theme styles are
	# never mutated; only the left/right margins move to centre the group.
	# Untyped on purpose: deferred calls can arrive after the button was freed.
	if not is_instance_valid(target): return
	var button := target as Button
	if button == null or button.icon == null or button.text.strip_edges().is_empty():
		return
	# Fixed-size anchored controls (gameplay HUD) set their own width; symmetric
	# centring margins would inflate their minimum size, so skip them.
	if not (button.get_parent() is Container):
		return
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var gap: float = float(button.get_theme_constant("h_separation"))
	var icon_width := float(button.icon.get_width())
	var max_width := button.get_theme_constant("icon_max_width")
	if max_width > 0: icon_width = minf(icon_width, float(max_width))
	var font := button.get_theme_font("font")
	var font_size := button.get_theme_font_size("font_size")
	var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var group := icon_width + gap + text_width
	var min_inset: float = float(button.get_meta("center_icon_label_inset", 16.0))
	var inset := maxf(min_inset, (button.size.x - group) / 2.0)
	# A resize that leaves every state's inset as it is changes nothing: no
	# style is copied again.
	var settled := true
	for state: String in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		if not button.has_theme_stylebox_override(state): continue
		var current := button.get_theme_stylebox(state)
		if current.content_margin_left != inset or current.content_margin_right != inset:
			settled = false
			break
	if settled: return
	for state: String in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		if not button.has_theme_stylebox_override(state): continue
		var style := button.get_theme_stylebox(state).duplicate() as StyleBox
		style.content_margin_left = inset
		style.content_margin_right = inset
		button.add_theme_stylebox_override(state, style)
