extends RefCounted
## The chapter pictures and entries every chapter list shares: a registry
## chapter's entry, the order chapters show in, the framed picture, the locked
## picture look and the button that opens the world picker from another screen.
## The picker itself is presentation/world_picker.gd, the only one.
const UiTokens = preload("res://presentation/ui_tokens.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Thumbnails = preload("res://services/chapter_thumbnail_catalog.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const Registry = preload("res://services/chapter_registry.gd")
const ButtonTicks = preload("res://presentation/button_ticks.gd")
const CREAM := UiTokens.CREAM
const MINT := Color("a6d9c4")
const GOLD := Color("f1c48a")
## Locked Full Journey art is mostly grey and dimmed toward the navy page, so it
## never reads brighter than owned art.
const LOCKED_PICTURE_TINT := Color(0.50,0.56,0.58)
const LOCKED_PICTURE_SATURATION := 0.3
## A locked chapter's small controls (its letter) are greyed and faded with the picture's tint.
const LOCKED_FADE := 0.6

## Greys and fades a locked chapter's control (its letter envelope). A tap on it
## (the control is disabled, so only its raw click) plays the soft locked cue.
static func fade_locked(control: Control) -> void:
	control.modulate = Color(LOCKED_PICTURE_TINT, LOCKED_FADE)
	control.gui_input.connect(_locked_tap.bind(control))

static func _locked_tap(event: InputEvent, control: Control) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT): return
	var sound := ButtonTicks.soundscape_for(control.get_parent())
	if sound != null: sound.play_fixed_cue("control_locked")
const CHOOSER_ICON = preload("res://assets/ui/social/chevron-right.svg")

static var _thumb_masks: Dictionary = {}
static var _locked_material: ShaderMaterial

## An entry for a registry chapter. Screens set "locked", "tag", "note" and so on after.
static func entry(key: String) -> Dictionary:
	var item := Registry.descriptor(key)
	return {"key": key, "title": str(item.get("title",key)), "premium": bool(item.get("premium",false)),
		"level_key": str(item.get("level_id",key.get_slice("@",0))), "mark": key, "stage_count": int(item.get("stage_count",1))}

## The entries in the order their cards show (Registry.picker_rank): free
## chapters lead; every Full Journey chapter follows. Within each, chapters that
## lead the pickers come first, then the rest, each in the order given. Entries
## marked "story_order" (a Full Journey player's, ChapterUnlocks.lock_entry) keep
## the order given.
static func shown_order(entries: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	result.assign(Registry.picker_order(entries,func(item: Dictionary) -> int: return 0 if item.get("story_order",false) else Registry.picker_rank(str(item.get("key","")),bool(item.get("premium",false)))))
	return result

static func locked_picture_material() -> ShaderMaterial:
	if _locked_material == null:
		var shader := Shader.new()
		shader.code = "shader_type canvas_item;\nuniform float saturation = 0.3;\nvoid fragment() {\n\tfloat grey = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));\n\tCOLOR.rgb = mix(vec3(grey), COLOR.rgb, saturation);\n}\n"
		_locked_material = ShaderMaterial.new()
		_locked_material.shader = shader
		_locked_material.set_shader_parameter("saturation",LOCKED_PICTURE_SATURATION)
		# The shader is a GPU resource: let it go before the renderer stops.
		SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/chapter_art.gd"), "release_cached"))
	return _locked_material

## Lets go of the kept locked picture look (SessionRelease calls this at shutdown).
static func release_cached() -> void:
	_locked_material = null

## A steady framed chapter picture that keeps a full 16:9/2:1 cover crop instead
## of a thin sliver. The art runs edge to edge and the frame's rounded corners
## clip it. The picture is loaded here, from the thumbnail catalog.
static func thumbnail(key: String, min_size: Vector2, radius: int) -> Control:
	var frame := picture_frame(min_size, radius)
	(frame.get_child(0) as TextureRect).texture = Thumbnails.texture(key)
	return frame

## The frame with its picture still empty: its own dark fill shows until the
## picture is set, at the same size, so setting it later moves nothing. Its
## picture is its only child. Square frames (radius 0) skip the rounded clip.
static func picture_frame(min_size: Vector2, radius: int) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = min_size
	frame.clip_contents = true
	if radius > 0: frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	if min_size.x > 0: frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not _thumb_masks.has(radius):
		var mask := StyleBoxFlat.new()
		mask.bg_color = Color("0d2a27")
		mask.set_corner_radius_all(radius)
		for edge: String in ["left","top","right","bottom"]: mask.set("content_margin_"+edge,0)
		_thumb_masks[radius] = mask
	frame.add_theme_stylebox_override("panel",_thumb_masks[radius])
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(picture)
	return frame

## Centres a picture_frame's covered picture on `focus` of its height (0 top, 1
## bottom) instead of its middle, never past either edge. 0.5 leaves it as built.
static func focus_picture(frame: PanelContainer, focus: float) -> void:
	if is_equal_approx(focus, 0.5): return
	var picture := frame.get_child(0) as TextureRect
	var window := Control.new()
	window.clip_contents = true
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.remove_child(picture)
	frame.add_child(window)
	frame.move_child(window, 0)
	window.add_child(picture)
	window.resized.connect(func() -> void:
		# The bundled pictures are all 16:9.
		var tall := maxf(window.size.y, window.size.x * 9.0 / 16.0)
		picture.size = Vector2(window.size.x, tall)
		picture.position = Vector2(0.0, clampf(window.size.y * 0.5 - tall * focus, window.size.y - tall, 0.0)))

## The button that opens a picker from another screen: the current chapter's
## title with a chevron, in the outlined secondary look of the old dropdown.
static func chooser(title: String) -> Button:
	var button := Button.new()
	button.name = "ChapterChoice"
	button.text = title
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.icon = CHOOSER_ICON
	button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.custom_minimum_size.y = 50
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.focus_mode = Control.FOCUS_ALL
	for state: String in ["normal","hover","pressed","hover_pressed","disabled"]:
		var fill := Color("203f39") if state == "disabled" else Color("254b45") if state == "normal" else Color("315e53")
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.set_corner_radius_all(14)
		style.set_border_width_all(1)
		style.border_color = Color("54766a")
		style.content_margin_left = 18
		style.content_margin_right = 16
		style.content_margin_top = 10
		style.content_margin_bottom = 10
		button.add_theme_stylebox_override(state,style)
		button.add_theme_color_override("font_color" if state == "normal" else "font_"+state+"_color",Color("9aaaa3") if state == "disabled" else CREAM)
	for color_name: String in ["icon_normal_color","icon_hover_color","icon_pressed_color","icon_hover_pressed_color","icon_focus_color"]:
		button.add_theme_color_override(color_name,CREAM)
	button.add_theme_color_override("font_focus_color",CREAM)
	var ring := StyleBoxFlat.new()
	ring.bg_color = Color.TRANSPARENT
	ring.set_corner_radius_all(14)
	ring.set_border_width_all(1)
	ring.border_color = MINT
	button.add_theme_stylebox_override("focus",ring)
	button.add_theme_constant_override("icon_max_width",20)
	return button
