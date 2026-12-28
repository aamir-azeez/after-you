extends Control
## One level on the world picker's grid (presentation/world_picker.gd), for every
## level and every flow: its picture with its number and name, a tick, best time
## and Hard mark, a lock, the current level's ring and Play mark, the stage of a
## run in the shown mode, a strip that continues a run waiting in the other mode,
## and the letter button.
##
## A tap on the picture is the level's Play (Host, Pick). The strip and the letter
## button are buttons of their own over it. The strip takes a tap only where it is
## drawn (32 pt high), so no tap aimed at the picture continues the other mode's
## run; the letter button above it reaches a finger's size (44 pt).
const PlayerCopy = preload("res://presentation/player_copy.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const ChapterIndex = preload("res://content/chapters/index.gd")
const Thumbnails = preload("res://services/chapter_thumbnail_catalog.gd")
const ThumbnailShelf = preload("res://presentation/chapter_thumbnail_shelf.gd")
const Registry = preload("res://services/chapter_registry.gd")
const HardMode = preload("res://services/hard_mode.gd")
const HardModeView = preload("res://presentation/hard_mode_view.gd")
const UnreadDot = preload("res://presentation/kit/unread_dot.gd")
const TapReach = preload("res://presentation/kit/tap_reach.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const LOCK_ICON = preload("res://assets/ui/social/lock.svg")
const CHECK_ICON = preload("res://assets/ui/check.svg")
const PLAY_ICON = preload("res://assets/ui/play-circle.svg")

const GOLD := Color("f1c48a")
const MINT := Color("a6d9c4")
const PAPER := UiTokens.CREAM
const NUMBER := Color("9dbeb4")
const LOCKED_NAME := Color("9aaaa3")
const BACK := Color("142e2d")
const DARK := Color(0.04, 0.13, 0.13, 0.9)
const STRIP_WORDS := Color("cfe0d8")
const RADIUS := 14.0
## The tile width the sizes below are drawn for; narrower tiles scale them down.
const DRAWN_WIDTH := 368.0
const SMALLEST_SCALE := 0.8
## A finger's reach in canvas units where the screen's own point size is unknown.
const REACH := 85.0
## The gap above a tile its letter button may reach into.
const OVER := 10.0
const PRESSED_SCALE := 0.97
const PRESS_SECONDS := 0.08

static var _shader: Shader

## The Play (Host, Pick) tap, over the whole tile.
var open_button: Button
## The strip's button, or null.
var run_button: Button
## The letter button, or null (no letter the player can read).
var letter_button: Button

var _key := ""
var _number := 0
var _item: Dictionary
var _title := ""
var _action := ""
var _reduced := false
var _locked := false
var _done := false
var _current := false
var _play_mark := false
var _best := ""
var _hard_mode := ""
var _hard_look := ""
var _playing: Dictionary = {}
var _waiting: Dictionary = {}

var _face: Control
var _picture: TextureRect
var _material: ShaderMaterial
var _focus := 0.5
var _ring: Panel
var _name: Label
var _number_label: Label
var _news: Control
var _pill: PanelContainer
var _tick: TextureRect
var _time: Label
var _hard: HardModeView.Mark
var _lock: Control
var _play: Panel
var _stage: PanelContainer
var _stage_words: Label
## The stage tag's place says "Start here" instead, on a new player's first level until it is done.
var _starts := false
var _strip: PanelContainer
var _strip_stage: Label
var _strip_words: Label
var _envelope: Control
var _press: Tween
var _fonts: Dictionary

## `look`: {"number", "current", "play_mark", "done", "best", "hard_mode", "hard_look",
## "playing", "waiting", "news", "action", "reduced_motion", "heading", "body"}.
func _init(item: Dictionary, look: Dictionary) -> void:
	_item = item
	_key = str(item.key)
	_title = str(item.get("title", _key))
	_number = int(look.number)
	_action = str(look.action)
	_reduced = bool(look.reduced_motion)
	_locked = bool(item.get("locked", false))
	_done = bool(look.done)
	_current = bool(look.current)
	_play_mark = bool(look.play_mark)
	_best = str(look.best)
	_hard_mode = str(look.hard_mode)
	_hard_look = str(look.hard_look)
	_playing = look.playing
	_waiting = look.waiting
	_fonts = {"heading": look.heading, "body": look.body}
	name = "Chapter_" + _key.get_slice("@", 0)
	set_meta("chapter_key", _key)
	set_meta("full_journey_locked", _locked)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_face(bool(look.news))
	open_button = _button("TileButton")
	var focus := _flat(Color.TRANSPARENT, PAPER, RADIUS, 4)
	open_button.add_theme_stylebox_override("focus", focus)
	add_child(open_button)
	_answers(open_button, _face)
	if not _waiting.is_empty(): _build_strip()
	if bool(item.get("letter_readable", false)) and not Registry.letter(_key).is_empty(): _build_letter()
	resized.connect(_layout)
	_name_for_reader()

func _build_face(news: bool) -> void:
	_face = Control.new()
	_face.name = "Face"
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_face)
	# Seen only until the picture arrives.
	var back := Panel.new()
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.add_theme_stylebox_override("panel", _flat(BACK, Color.TRANSPARENT, RADIUS))
	_face.add_child(back)
	_picture = TextureRect.new()
	_picture.name = "TilePicture"
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_material = ShaderMaterial.new()
	_material.shader = _picture_shader()
	_material.set_shader_parameter("saturation", ChapterArt.LOCKED_PICTURE_SATURATION if _locked else 1.0)
	_picture.material = _material
	if _locked: _picture.self_modulate = ChapterArt.LOCKED_PICTURE_TINT
	_focus = float(ChapterIndex.data(_key).get("thumbnail_focus", 0.5))
	ThumbnailShelf.fill(_picture, Thumbnails.tile_path(_key), not _reduced)
	_face.add_child(_picture)
	_number_label = _text(str(_number), NUMBER, "heading")
	_number_label.name = "Number"
	_number_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_face.add_child(_number_label)
	_name = _text(_title, LOCKED_NAME if _locked else PAPER, "heading")
	_name.name = "Title"
	_name.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.max_lines_visible = 2
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_face.add_child(_name)
	if news:
		_news = UnreadDot.make()
		_face.add_child(_news)
	if _locked:
		_lock = _icon(LOCK_ICON, PAPER)
		_lock.name = "TileLock"
		_face.add_child(_lock)
	_build_pill()
	var shown := _stage_text(_playing)
	# A hosting picker's note on a level ("unavailable online") stands where a run's stage would.
	if shown.is_empty(): shown = str(_item.get("tag", "")).trim_prefix(" · ")
	_starts = shown.is_empty() and bool(_item.get("start_here", false))
	if _starts: shown = PlayerCopy.START_HERE
	if not shown.is_empty():
		_stage = PanelContainer.new()
		_stage.name = "StartHere" if _starts else "StageTag"
		_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage_words = _text(shown, PAPER, "body")
		_stage_words.name = "StageTagWords"
		_stage.add_child(_stage_words)
		_stage.visible = not (_starts and _done)
		_face.add_child(_stage)
	_ring = Panel.new()
	_ring.name = "CurrentRing"
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["offset_left", "offset_top"]: _ring.set(side, -2.0)
	for side: String in ["offset_right", "offset_bottom"]: _ring.set(side, 2.0)
	_ring.add_theme_stylebox_override("panel", _flat(Color.TRANSPARENT, GOLD, RADIUS + 2.0, 5))
	_face.add_child(_ring)
	_apply_current()

## The tick, this phone's best and the Hard mark, top right.
func _build_pill() -> void:
	_pill = PanelContainer.new()
	_pill.name = "DonePill"
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := _flat(DARK, Color.TRANSPARENT, 10.0)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	_pill.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	_pill.add_child(row)
	_tick = _icon(CHECK_ICON, MINT)
	_tick.name = "ChapterDone"
	_tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_tick)
	if not _best.is_empty():
		_time = _text(_best, MINT, "heading")
		_time.name = "BestTime"
		row.add_child(_time)
	_face.add_child(_pill)
	_pill.resized.connect(_place_pill)
	_apply_marks()

func set_done(done: bool) -> void:
	_done = done
	_apply_marks()

## The Hard mark: shown once that hard play is open or done, "" where there is none.
func set_hard(look: String) -> void:
	_hard_look = look
	_apply_marks()

func _apply_marks() -> void:
	var row := _pill.get_child(0)
	var shown := "" if _hard_look == HardMode.LOCKED else _hard_look
	if shown.is_empty() and _hard != null:
		row.remove_child(_hard)
		_hard.queue_free()
		_hard = null
	elif not shown.is_empty() and _hard == null:
		_hard = HardModeView.mark(_hard_mode, shown, 24.0)
		_hard.name = "HardMark"
		_hard.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(_hard)
	elif _hard != null:
		_hard.set_look(shown)
	_tick.visible = _done
	if _starts and _stage != null: _stage.visible = not _done
	_pill.visible = _done or _time != null or _hard != null
	if is_instance_valid(open_button): _name_for_reader()
	if is_inside_tree(): _layout()

func set_current(current: bool) -> void:
	if current == _current: return
	_current = current
	_apply_current()
	_name_for_reader()
	_layout()

func is_current() -> bool:
	return _current

func _apply_current() -> void:
	_ring.visible = _current
	if _current and _play_mark and not _locked and _play == null:
		_play = Panel.new()
		_play.name = "CurrentPlay"
		_play.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_play.add_theme_stylebox_override("panel", _flat(PAPER, Color.TRANSPARENT, 40.0))
		var mark := _icon(PLAY_ICON, UiTokens.INK)
		mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mark.offset_left = 10
		mark.offset_top = 10
		mark.offset_right = -10
		mark.offset_bottom = -10
		_play.add_child(mark)
		_face.add_child(_play)
	if _play != null: _play.visible = _current
	if _stage != null:
		var tone := HardModeView.SOLO_LIT if str(_playing.get("mode", "")) == "hard" else PAPER
		var filled := _current or _starts
		var style := _flat(MINT if _starts else GOLD, Color.TRANSPARENT, 10.0) if filled else _flat(DARK, tone, 10.0, 2)
		style.content_margin_left = 10
		style.content_margin_right = 10
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		_stage.add_theme_stylebox_override("panel", style)
		_stage_words.add_theme_color_override("font_color", UiTokens.INK if filled else tone)

## The strip for a run waiting in the other mode: its stage and Continue Hard (or Normal).
func _build_strip() -> void:
	var hard: bool = str(_waiting.mode) == "hard"
	var tone := HardModeView.SOLO_LIT if hard else PAPER
	run_button = _button("RunContinue")
	run_button.set_meta("run_mode", str(_waiting.mode))
	# Over the Play tap: the shared reach would grow it up into the picture.
	run_button.set_meta(TapReach.AS_DRAWN, true)
	_strip = PanelContainer.new()
	_strip.name = "RunStrip"
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := _flat(Color(DARK, 0.94), tone, 12.0, 3)
	style.content_margin_left = 9
	style.content_margin_right = 9
	_strip.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	_strip.add_child(row)
	if hard:
		var peak := HardModeView.mark(HardMode.SOLO, HardMode.OPEN, 20.0)
		peak.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(peak)
	_strip_stage = _text(_stage_text(_waiting), STRIP_WORDS, "body")
	_strip_stage.name = "RunStripStage"
	_strip_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_strip_stage)
	_strip_words = _text(PlayerCopy.HARD_CONTINUE if hard else PlayerCopy.NORMAL_CONTINUE, tone, "heading")
	_strip_words.name = "RunStripWords"
	row.add_child(_strip_words)
	run_button.add_child(_strip)
	run_button.add_theme_stylebox_override("focus", _flat(Color.TRANSPARENT, PAPER, 14.0, 4))
	run_button.accessibility_name = " · ".join([_title, (PlayerCopy.HARD_RUN_WAITING if hard else PlayerCopy.NORMAL_RUN_WAITING) % [int(_waiting.stage), int(_waiting.stages)], _strip_words.text])
	add_child(run_button)
	_answers(run_button, _strip)

## The envelope in the picture's bottom right: the level's letter, as About this chapter shows it.
func _build_letter() -> void:
	letter_button = _button("ChapterLetterButton")
	letter_button.tooltip_text = "About this chapter"
	letter_button.accessibility_name = "About this chapter · " + _title
	_envelope = Panel.new()
	_envelope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_envelope.add_theme_stylebox_override("panel", _flat(Color("f0e9d8"), Color.TRANSPARENT, 9.0))
	var mark := EnvelopeMark.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_envelope.add_child(mark)
	letter_button.add_child(_envelope)
	letter_button.add_theme_stylebox_override("focus", _flat(Color.TRANSPARENT, PAPER, 10.0, 3))
	add_child(letter_button)
	_answers(letter_button, _envelope)

## Presses act on release, so a drag that starts on a tile scrolls the grid.
func _button(node_name: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state_name: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.add_theme_stylebox_override(state_name, StyleBoxEmpty.new())
	return button

## What a button moves answers the finger at once: it gives a little, or only
## dims under Reduce motion.
func _answers(button: Button, shown: Control) -> void:
	button.button_down.connect(_pressed_look.bind(shown, true))
	button.button_up.connect(_pressed_look.bind(shown, false))

func _pressed_look(shown: Control, down: bool) -> void:
	if _reduced:
		shown.modulate = Color(0.82, 0.82, 0.82) if down else Color.WHITE
		return
	if is_instance_valid(_press): _press.kill()
	shown.pivot_offset = shown.size * 0.5
	_press = create_tween()
	_press.tween_property(shown, "scale", Vector2.ONE * (PRESSED_SCALE if down else 1.0), PRESS_SECONDS)

## The small settle as the grid opens.
func settle() -> void:
	if _reduced: return
	_face.pivot_offset = custom_minimum_size * 0.5
	_face.scale = Vector2.ONE * 0.96
	create_tween().tween_property(_face, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## A finger's reach in canvas units.
func _reach() -> float:
	var points := TapReach.points_per_unit(self) if is_inside_tree() else 0.0
	return TapReach.TAP_POINTS / points if points > 0.0 else REACH

func _layout() -> void:
	var box := size
	if box.x < 1.0 or box.y < 1.0: return
	var k := clampf(box.x / DRAWN_WIDTH, SMALLEST_SCALE, 1.0)
	_face.position = Vector2.ZERO
	_face.size = box
	open_button.position = Vector2.ZERO
	open_button.size = box
	var reach := _reach()
	var strip_height := roundf(reach * 32.0 / 44.0)
	var strip_top := box.y - 6.0 - strip_height
	if run_button != null:
		_strip_stage.add_theme_font_size_override("font_size", roundi(21 * k))
		_strip_words.add_theme_font_size_override("font_size", roundi(26 * k))
		# Narrow tiles shrink the words until the strip holds them.
		var font := 26
		while font > 16 and _strip.get_combined_minimum_size().x > box.x - 12.0:
			font -= 1
			_strip_words.add_theme_font_size_override("font_size", roundi(font * k))
			_strip_stage.add_theme_font_size_override("font_size", roundi((font - 5) * k))
		_strip.size = Vector2(box.x - 12.0, strip_height)
		run_button.position = Vector2(6, strip_top)
		run_button.size = _strip.size
		_strip.pivot_offset = _strip.size * 0.5
	var letter_width := 0.0
	var picture_bottom := box.y - (strip_height + 6.0 if run_button != null else 0.0)
	if letter_button != null:
		var bottom := strip_top if run_button != null else box.y
		var top := maxf(bottom - reach, -OVER)
		letter_button.position = Vector2(box.x - reach, top)
		letter_button.size = Vector2(reach, bottom - top)
		_envelope.size = Vector2(52, 38) * k
		_envelope.position = letter_button.size - _envelope.size - Vector2(8, 6)
		letter_width = _envelope.size.x + 8.0
	_number_label.add_theme_font_size_override("font_size", roundi(26 * k))
	_name.add_theme_font_size_override("font_size", roundi(26 * k))
	var name_bottom := picture_bottom - 6.0
	var number_width := _number_label.get_minimum_size().x
	_number_label.position = Vector2(12, 0)
	_number_label.size = Vector2(number_width, name_bottom)
	var left := 12.0 + number_width + 9.0 * k
	var room := box.x - left - letter_width - 8.0
	_name.position = Vector2(left, 0)
	_name.size = Vector2(room, name_bottom)
	if _news != null:
		var wide := _name.get_theme_font("font").get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, _name.get_theme_font_size("font_size")).x
		_news.position = Vector2(left + minf(wide + 6.0, room - UnreadDot.SIDE), name_bottom - _name.get_theme_font_size("font_size") - 8.0)
	var shade := (122.0 if run_button != null else 72.0) * k
	_material.set_shader_parameter("box", box)
	_material.set_shader_parameter("shade", shade)
	_material.set_shader_parameter("focus", _focus)
	var middle := Vector2(box.x * 0.5, picture_bottom * 0.5 + 2.0)
	if _lock != null:
		_lock.size = Vector2(40, 40) * k
		_lock.position = middle - _lock.size * 0.5 - Vector2(0, 8)
	if _play != null:
		_play.size = Vector2(64, 64) * k
		_play.position = middle - _play.size * 0.5 - Vector2(0, 4)
	if _stage != null:
		_stage_words.add_theme_font_size_override("font_size", roundi(22 * k))
		_stage.position = Vector2(8, 8)
		_stage.reset_size()
	if _time != null: _time.add_theme_font_size_override("font_size", roundi(23 * k))
	_tick.custom_minimum_size = Vector2(22, 22) * k
	if _hard != null: _hard.custom_minimum_size = Vector2(22, 22) * k
	_pill.reset_size()
	_place_pill()

func _place_pill() -> void:
	_pill.position = Vector2(size.x - _pill.size.x - 8.0, 8.0)

## What a screen reader says: the level, its state, and what a tap does.
func _name_for_reader() -> void:
	var words: Array[String] = ["%d %s" % [_number, _title]]
	words.append(access(_item))
	if _starts and not _done: words.append(PlayerCopy.START_HERE)
	# A level the player has not reached also says what opens it.
	var why := str(_item.get("unlock_reason", "")) if _locked else ""
	if not why.is_empty() and why != access(_item): words.append(why)
	if not str(_item.get("tag", "")).is_empty(): words.append(str(_item.tag).trim_prefix(" · "))
	words.append(PlayerCopy.stage_count(maxi(int(_item.get("stage_count", 1)), 1)))
	if _done: words.append("done")
	if not _best.is_empty(): words.append("%s %s" % [PlayerCopy.LEADERBOARD_YOUR_BEST, _best])
	if not _playing.is_empty(): words.append(_stage_text(_playing))
	words.append(PlayerCopy.CONTINUE_TITLE if not _playing.is_empty() else _action)
	open_button.accessibility_name = " · ".join(words)

## The words naming a chapter's access: the screen's own note, else Full Journey or Free to play.
static func access(item: Dictionary) -> String:
	var note := str(item.get("note", ""))
	return note if not note.is_empty() else "Full Journey" if bool(item.get("premium", false)) else "Free to play"

static func _stage_text(run: Dictionary) -> String:
	return "" if run.is_empty() else PlayerCopy.CONTINUE_STAGE % [int(run.stage), int(run.stages)]

func _text(words: String, color: Color, font: String) -> Label:
	var label := Label.new()
	label.text = words
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _fonts[font])
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.02, 0.08, 0.09, 0.8))
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label

func _icon(texture: Texture2D, color: Color) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.self_modulate = color
	return icon

static func _flat(color: Color, border: Color, radius: float, width: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.draw_center = color.a > 0.0
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(int(radius))
	return style

## One pass for a tile's picture: it covers the tile (the level's focus kept in
## view), its corners are round, its foot fades dark under the words and a locked
## level's is mostly grey. No clip pass.
static func _picture_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """shader_type canvas_item;
uniform vec2 box = vec2(368.0, 179.0);
uniform float radius = 14.0;
uniform float shade = 72.0;
uniform float focus = 0.5;
uniform float saturation = 1.0;
varying vec2 at;
varying vec4 tint;
void vertex() {
	at = VERTEX;
	tint = COLOR;
}
void fragment() {
	vec2 art = vec2(textureSize(TEXTURE, 0));
	float scale = max(box.x / art.x, box.y / art.y);
	vec2 shown = box / (art * scale);
	vec2 uv = (at / box) * shown + (vec2(1.0) - shown) * vec2(0.5, focus);
	vec4 colour = texture(TEXTURE, uv);
	float grey = dot(colour.rgb, vec3(0.299, 0.587, 0.114));
	colour.rgb = mix(vec3(grey), colour.rgb, saturation);
	colour *= tint;
	float dark = smoothstep(box.y - shade, box.y - shade * 0.5, at.y) * 0.94;
	colour.rgb = mix(colour.rgb, vec3(0.031, 0.102, 0.11), dark);
	vec2 corner = abs(at - box * 0.5) - box * 0.5 + radius;
	colour.a *= clamp(0.5 - (length(max(corner, vec2(0.0))) - radius), 0.0, 1.0);
	COLOR = colour;
}
"""
		# The shader is a GPU resource: let it go before the renderer stops.
		SessionRelease.on_exit(Callable(LazyScripts.fetch("res://presentation/world_picker_tile.gd"), "release_cached"))
	return _shader

static func release_cached() -> void:
	_shader = null

## A small envelope, the stand-in for About this chapter.
class EnvelopeMark extends Control:
	func _draw() -> void:
		var box := Rect2(size * Vector2(0.24, 0.24), size * Vector2(0.52, 0.52))
		var ink := Color("6e746c")
		draw_rect(box, ink, false, 2.0)
		draw_polyline(PackedVector2Array([box.position, box.position + Vector2(box.size.x * 0.5, box.size.y * 0.58), box.position + Vector2(box.size.x, 0)]), ink, 2.0, true)
