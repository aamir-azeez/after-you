extends RefCounted
## The two pieces the Wardrobe shows where Elder asks something (presentation/wardrobe_page.gd): Guide, Elder and the plank
## with what he says, in the featured shelf's place; and Answers, four pips, one for each personality, each with what it
## says. The planks, sticker and voice are the talk's own (presentation/talk/).
const Plank = preload("res://presentation/talk/talk_plank.gd")
const Sticker = preload("res://presentation/talk/talk_sticker.gd")
const Cast = preload("res://presentation/talk/talk_cast.gd")
const GoOn = preload("res://presentation/talk/talk_go_on.gd")
const TalkVoice = preload("res://services/talk_voice.gd")
const Personality = preload("res://services/personality.gd")
const Feelings = preload("res://presentation/feelings.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const PipOutfit = preload("res://presentation/pip_outfit.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const Look = preload("res://presentation/spirit_look.gd")
const CREAM := Color("fdf1d8")
const TAIL_WOOD := Color("483224")
const PANEL := Color("e4eee0")
const EDGE := Color("d3e2d0")
const PICKED := Color("2c6458")
const RING := Color("8fc9a6")
const RING_EDGE := Color("ffd66e")

## Elder over the plank with what he says, typed with his voice. A tap shows the rest of the line at once, and on a line
## all shown emits `tapped`.
class Guide extends Control:
	signal tapped
	const HIGH := 196.0
	const FACE := 200.0
	const PLANK_LEFT := 222.0
	const WORDS := 38
	var reduced := false
	var soundscape: Node
	var words := Label.new()
	var _panel := StyleBoxFlat.new()
	var _sticker: Control = Sticker.new()
	var _plank: Control = Plank.new(Plank.DARK, 16.0, 3.0)
	var _tab: Control = Plank.new(Plank.paint(Cast.who("elder").tag), 12.0, 9.0)
	var _name := Label.new()
	var _more := GoOn.new()
	var _key := ""
	var _plan := {}
	var _at := 0.0
	var _blip := 0
	var _waits := false

	func _init() -> void:
		name = "WardrobeGuide"
		custom_minimum_size = Vector2(0, HIGH)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_PASS
		_panel.bg_color = PANEL
		_panel.border_color = EDGE
		_panel.set_border_width_all(1)
		_panel.set_corner_radius_all(16)
		add_child(_plank)
		add_child(_tab)
		_name.text = Cast.who("elder").name
		_name.add_theme_font_override("font", Cast.heading())
		_name.add_theme_font_size_override("font_size", 24)
		_name.add_theme_color_override("font_color", Color("fff6e2"))
		_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_tab.add_child(_name)
		words.name = "GuideWords"
		words.add_theme_font_override("font", Cast.body())
		words.add_theme_color_override("font_color", CREAM)
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# A wrapping label that clips takes the size it is given, not the height it needed while it was narrower.
		words.clip_text = true
		words.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
		add_child(words)
		_sticker.size = Vector2(FACE, FACE)
		_sticker.position = Vector2(8, (HIGH - FACE) * 0.5 - 2.0)
		add_child(_sticker)
		add_child(_more)
		for part: Node in [_plank, _tab, words, _sticker, _more]: (part as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(_place)

	## `waits`: the line is one of several, so the plank says to tap on. The same line again changes nothing.
	func say(text: String, mood: String, sounds: Dictionary, waits: bool) -> void:
		var key := text + "|" + mood
		_waits = waits
		if key == _key:
			_more.visible = waits and typed()
			return
		_key = key
		_sticker.reduced = reduced
		_sticker.show_speaker("elder", mood)
		if soundscape != null and soundscape.has_method("warm_talk"): soundscape.warm_talk("elder")
		words.text = text
		words.visible_characters = 0
		_plan = TalkVoice.plan("elder", text, mood, sounds)
		_at = 0.0
		_blip = 0
		_more.visible = false
		_more.reduced = reduced
		_place()

	## Whether all of the line is up.
	func typed() -> bool:
		return words.visible_characters < 0

	func finish() -> void:
		if typed(): return
		words.visible_characters = -1
		_more.visible = _waits
		if soundscape != null and soundscape.has_method("stop_talk"): soundscape.stop_talk()

	func _process(delta: float) -> void:
		if _plan.is_empty() or typed() or not is_visible_in_tree(): return
		_at += delta
		while _blip < _plan.blips.size() and _at >= float(_plan.blips[_blip][0]):
			if soundscape != null and soundscape.has_method("say_blip"): soundscape.say_blip("elder", _plan.blips[_blip])
			_blip += 1
		words.visible_characters = TalkVoice.shown(_plan, words.text, _at)
		if _at >= float(_plan.length): finish()

	func _gui_input(event: InputEvent) -> void:
		# The release, so a drag that scrolls the list is not a tap.
		if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed): return
		if not Rect2(Vector2.ZERO, size).has_point(event.position): return
		if typed(): tapped.emit()
		else: finish()

	func _place() -> void:
		var wide := maxf(size.x - PLANK_LEFT - 18.0, 100.0)
		_plank.position = Vector2(PLANK_LEFT, 44)
		_plank.size = Vector2(wide, HIGH - 64.0)
		_tab.position = Vector2(PLANK_LEFT + 24.0, 22)
		_tab.size = Vector2(Cast.heading().get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 56.0, 42)
		_name.size = _tab.size
		words.position = Vector2(PLANK_LEFT + 30.0, 66)
		words.size = Vector2(wide - 60.0, HIGH - 90.0)
		words.add_theme_font_size_override("font_size", Cast.fitted(Cast.body(), words.text, words.size - Vector2(0, 12), WORDS, 20))
		_more.position = Vector2(size.x - 118.0, HIGH - 46.0)
		queue_redraw()

	func _draw() -> void:
		draw_style_box(_panel, Rect2(Vector2.ZERO, size))
		draw_colored_polygon(PackedVector2Array([Vector2(PLANK_LEFT + 4.0, 88), Vector2(PLANK_LEFT + 4.0, 130), Vector2(PLANK_LEFT - 28.0, 120)]), TAIL_WOOD)

## One pip's answer: its words on a plank over it, the personality's name under it, ringed while it is the one picked.
class Answer extends "res://presentation/kit/tap_button.gd":
	const PLANK_HIGH := 86.0
	const PIP_TOP := 100.0
	const PIP_HIGH := 112.0
	var mood := ""
	var picked := false
	var outfit := {}
	var _plank: Control = Plank.new(Plank.DARK, 10.0, 5.0)
	var _words := Label.new()
	var _pip := TextureRect.new()
	var _name := Label.new()
	var _wanted := ""

	func _init(mood_: String) -> void:
		mood = mood_
		name = "Answer_" + mood
		custom_minimum_size = Vector2(0, PIP_TOP + PIP_HIGH + 40.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: add_theme_stylebox_override(state, StyleBoxEmpty.new())
		var ring := ThemeRules.rounded(Color.TRANSPARENT, 16, RING_EDGE)
		ring.draw_center = false
		add_theme_stylebox_override("focus", ring)
		add_child(_plank)
		_words.add_theme_font_override("font", Cast.body())
		_words.add_theme_color_override("font_color", CREAM)
		_words.add_theme_constant_override("line_spacing", -2)
		_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_words.clip_text = true
		add_child(_words)
		_pip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_pip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(_pip)
		_name.text = str(Feelings.TEMPERS[mood].name)
		_name.add_theme_font_override("font", Cast.heading())
		_name.add_theme_font_size_override("font_size", 22)
		_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_name)
		for part: Control in [_plank, _words, _pip, _name]: part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(_place)
		button_down.connect(func() -> void: _plank.lift = 2.0)
		button_up.connect(func() -> void: _plank.lift = 7.0)

	func show_answer(text_: String, picked_: bool, outfit_: Dictionary) -> void:
		_words.text = text_
		accessibility_name = "%s: %s" % [_name.text, text_]
		picked = picked_
		outfit = outfit_
		_name.add_theme_color_override("font_color", CREAM if picked else ShopKit.INK)
		_place()

	func _place() -> void:
		_plank.position = Vector2(4, 0)
		_plank.size = Vector2(size.x - 8.0, PLANK_HIGH)
		_words.position = Vector2(12, 6)
		_words.size = Vector2(size.x - 24.0, PLANK_HIGH - 12.0)
		_words.add_theme_font_size_override("font_size", Cast.fitted(Cast.body(), _words.text, _words.size - Vector2(0, 6), 24, 14))
		_name.position = Vector2(0, PIP_TOP + PIP_HIGH + 4.0)
		_name.size = Vector2(size.x, 34)
		var side := minf(PIP_HIGH, size.x)
		_pip.position = Vector2((size.x - side) * 0.5, PIP_TOP + PIP_HIGH - side)
		_pip.size = Vector2(side, side)
		_draw_pip()
		queue_redraw()

	func _draw_pip() -> void:
		if not is_inside_tree() or _pip.size.x < 1.0: return
		var pose := Feelings.temper(mood)
		var pixels := Vector2i(_pip.size * 2.0)
		var yaw := deg_to_rad(float(pose.yaw))
		_wanted = Snapshots.key(Look.PEACH, outfit, pixels, yaw, PipOutfit.STUDIO, pose.face)
		var found := Snapshots.request(Look.PEACH, outfit, pixels, yaw, _drawn, PipOutfit.STUDIO, pose.face)
		if found != null: _pip.texture = found
		Feelings.stand(_pip, pose)

	func _drawn(key: String, texture: Texture2D) -> void:
		if key == _wanted: _pip.texture = texture

	func _ready() -> void:
		_place()

	func _draw() -> void:
		var centre := size.x * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(centre - 11, PLANK_HIGH - 3), Vector2(centre + 11, PLANK_HIGH - 3), Vector2(centre + 1, PLANK_HIGH + 13)]), TAIL_WOOD)
		var feet := Vector2(centre, PIP_TOP + PIP_HIGH - 8.0)
		draw_set_transform(feet, 0.0, Vector2(1.0, 0.22))
		if picked:
			draw_circle(Vector2.ZERO, 70.0, RING_EDGE, true, -1.0, true)
			draw_circle(Vector2.ZERO, 62.0, RING, true, -1.0, true)
		else: draw_circle(Vector2.ZERO, 46.0, Color(0, 0, 0, 0.08), true, -1.0, true)
		draw_set_transform(Vector2.ZERO)
		if picked:
			var wide := minf(Cast.heading().get_string_size(_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 40.0, size.x)
			draw_style_box(ThemeRules.rounded(PICKED, 17), Rect2(centre - wide * 0.5, PIP_TOP + PIP_HIGH + 4.0, wide, 34))

## The four side by side, in Personality.LIST's order.
class Answers extends HBoxContainer:
	signal picked(mood: String)

	func _init() -> void:
		name = "WardrobeAnswers"
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 10)
		for mood: String in Personality.LIST:
			var answer := Answer.new(mood)
			answer.pressed.connect(func() -> void: picked.emit(mood))
			add_child(answer)

	## `texts` in the same order; `chosen` is the one ringed; `outfit` what the pips wear.
	func show_answers(texts: Array, chosen: String, outfit: Dictionary) -> void:
		for index in get_child_count():
			var answer := get_child(index) as Answer
			answer.show_answer(str(texts[index]), answer.mood == chosen, outfit)
