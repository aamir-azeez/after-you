extends SceneTree
## About this chapter's letter (presentation/letter/letter_view.gd) at the size
## of a 6-inch phone's canvas (1600 x 720) and the iPhone Duo's outer screen
## (1280 x 880): the closed envelope first, the letter out after a tap with
## its Back tag, a long letter scrolling under the title, emphasis leaning and
## underlined, reduced motion showing the letter at once, and every chapter's
## letter opening and settling (on a 1280 x 720 window too).
const LetterView = preload("res://presentation/letter/letter_view.gd")
const ChapterControls = preload("res://presentation/chapter_controls.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Actions = preload("res://presentation/action_buttons.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const StampArt = preload("res://presentation/letter/stamp_art.gd")
const AwardLetter = preload("res://content/award_letter.gd")
const WorldPicker = preload("res://presentation/world_picker.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const SCREENS := {"phone": Vector2(1600, 720), "duo outer": Vector2(1280, 880)}
## The Windows window where High and Low's letter hung the game (2026-12-04).
const WINDOW := Vector2(1280, 720)
## The letter with *knew* in it, and one that fits without scrolling. The
## long letter is that one written out three times.
const ITALIC_KEY := "long-way-home@3"
const SHORT_KEY := "turn-of-the-tide@3"
## A screen with a soundscape that only writes down the fixed cues it is asked for.
class Hall extends Control:
	var soundscape: Node
class Sound extends Node:
	var cues: Array = []
	func play_fixed_cue(key: String, _variant: int = 0, _lift: int = 0) -> void: cues.append(key)
var checks := 0
var failures := 0
var _backs := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _run() -> void:
	for screen: String in SCREENS:
		await _closed_then_open(screen, SCREENS[screen])
	await _reduced_motion()
	await _names()
	await _opening_sounds()
	_pen_has_every_letter()
	_every_stamp_draws()
	await _badge()
	await _every_letter_opens()
	print("AFTER YOU LETTER VIEW: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _view(letter: Dictionary, area: Vector2, reduced: bool, title_font: Font = ThemeDB.fallback_font) -> Control:
	var holder := Control.new()
	holder.size = area
	root.add_child(holder)
	var view := LetterView.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(view)
	view.configure("Chapter", letter, title_font, reduced, Actions.create("back", func() -> void: _backs += 1))
	await process_frame
	await process_frame
	return view

func _closed_then_open(screen: String, area: Vector2) -> void:
	var long := Registry.letter(SHORT_KEY)
	long.body = " ".join([long.body, long.body, long.body])
	var view := await _view(long, area, false)
	var stage: Control = view.envelope.get_parent()
	_check(view.envelope.visible and not view.envelope.side_back and not view.scroll.visible and not view.back_button.visible, "Closed first: the envelope's front, no letter, no tag (%s)" % screen)
	_check(Rect2(Vector2.ZERO, stage.size).encloses(Rect2(view.envelope.position, view.envelope.size)), "The closed envelope fits the card (%s)" % screen)
	view.envelope.pressed.emit()
	var guard := 0
	while not view.back_button.visible and guard < 600:
		await process_frame
		guard += 1
	_check(view.opened and view.scroll.visible and view.back_button.visible and view.envelope.side_back and view.envelope.flap == 1.0, "A tap turns it over, opens it and brings the letter out with its tag (%s)" % screen)
	var card: Control = view.get_node("LetterCard")
	_check(Rect2(Vector2.ZERO, area).encloses(card.get_rect()), "The card stays on screen (%s): %s" % [screen, card.get_rect()])
	_check(view.body.line_count() >= 4 and view.body.size.x >= 560.0, "The letter's words wrap across a wide sheet (%s): %d lines, %.0f wide" % [screen, view.body.line_count(), view.body.size.x])
	_check(view.scroll.get_v_scroll_bar().visible and view.scroll.get_v_scroll_bar().max_value > view.scroll.size.y, "A long letter scrolls under the title (%s)" % screen)
	var tag_before: Vector2 = view.back_button.global_position
	view.scroll.scroll_vertical = 200
	await process_frame
	_check(view.scroll.scroll_vertical > 0 and view.back_button.global_position == tag_before, "The tag stays put while the letter scrolls (%s)" % screen)
	_check(Rect2(Vector2.ZERO, stage.size).encloses(view.back_button.get_rect()), "The tag sits inside the card (%s)" % screen)
	view.back_button.pressed.emit()
	_check(_backs == 1, "The tag is the room's Back (%s)" % screen)
	_backs = 0
	view.get_parent().queue_free()
	await process_frame
	var short := await _view(Registry.letter(SHORT_KEY), area, true)
	_check(not short.scroll.get_v_scroll_bar().visible and short.scroll.get_v_scroll_bar().max_value <= short.scroll.size.y, "A letter that fits shows no scroll bar (%s)" % screen)
	short.get_parent().queue_free()
	await process_frame

## The opening's cues fire from its tween steps, in order and once each; shown at once (a tap with `instant`, or reduced motion) it is one unfold; a locked envelope's tap is the locked cue.
func _opening_sounds() -> void:
	var hall := Hall.new()
	hall.size = SCREENS.phone
	var sound := Sound.new()
	hall.soundscape = sound
	hall.add_child(sound)
	root.add_child(hall)
	var view := LetterView.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hall.add_child(view)
	view.configure("Chapter", Registry.letter(SHORT_KEY), ThemeDB.fallback_font, false, Actions.create("back", func() -> void: pass))
	await process_frame
	await process_frame
	_check(sound.cues.is_empty(), "A closed letter is silent: " + str(sound.cues))
	view.envelope.pressed.emit()
	var guard := 0
	while not view.back_button.visible and guard < 600:
		await process_frame
		guard += 1
	_check(sound.cues == ["ui_letter_flip", "ui_letter_seal", "ui_letter_flap", "ui_letter_slide"], "The opening plays flip, seal, flap, slide once each in order: " + str(sound.cues))
	view.queue_free()
	await process_frame
	sound.cues.clear()
	# A letter that names a "cue" plays it once when the paper is out (after the slide), and never otherwise.
	var cued_letter: Dictionary = Registry.letter(SHORT_KEY).duplicate()
	cued_letter["cue"] = "ui_award"
	var cued := LetterView.new()
	cued.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hall.add_child(cued)
	cued.configure("Chapter", cued_letter, ThemeDB.fallback_font, false, Actions.create("back", func() -> void: pass))
	await process_frame
	await process_frame
	cued.envelope.pressed.emit()
	guard = 0
	while not cued.back_button.visible and guard < 600:
		await process_frame
		guard += 1
	await process_frame
	_check(sound.cues == ["ui_letter_flip", "ui_letter_seal", "ui_letter_flap", "ui_letter_slide", "ui_award"], "A letter's cue plays once, after the slide: " + str(sound.cues))
	cued.queue_free()
	await process_frame
	sound.cues.clear()
	var cued_instant := LetterView.new()
	cued_instant.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hall.add_child(cued_instant)
	cued_instant.configure("Chapter", cued_letter, ThemeDB.fallback_font, false, Actions.create("back", func() -> void: pass))
	await process_frame
	cued_instant.open(true)
	await process_frame
	_check(sound.cues == ["ui_letter_unfold", "ui_award"], "An instant open plays the unfold, then the cue: " + str(sound.cues))
	cued_instant.queue_free()
	await process_frame
	sound.cues.clear()
	var cued_reduced := LetterView.new()
	cued_reduced.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hall.add_child(cued_reduced)
	cued_reduced.configure("Chapter", cued_letter, ThemeDB.fallback_font, true, Actions.create("back", func() -> void: pass))
	await process_frame
	_check(sound.cues == ["ui_letter_unfold", "ui_award"], "Reduced motion plays the unfold, then the cue: " + str(sound.cues))
	cued_reduced.queue_free()
	await process_frame
	sound.cues.clear()
	var instant := LetterView.new()
	instant.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hall.add_child(instant)
	instant.configure("Chapter", Registry.letter(SHORT_KEY), ThemeDB.fallback_font, false, Actions.create("back", func() -> void: pass))
	await process_frame
	instant.open(true)
	await process_frame
	_check(sound.cues == ["ui_letter_unfold"], "An instant open is one unfold: " + str(sound.cues))
	instant.queue_free()
	await process_frame
	sound.cues.clear()
	var reduced := LetterView.new()
	reduced.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hall.add_child(reduced)
	reduced.configure("Chapter", Registry.letter(SHORT_KEY), ThemeDB.fallback_font, true, Actions.create("back", func() -> void: pass))
	await process_frame
	_check(sound.cues == ["ui_letter_unfold"], "Reduced motion shows the letter with one unfold: " + str(sound.cues))
	sound.cues.clear()
	var locked := Button.new()
	hall.add_child(locked)
	locked.disabled = true
	ChapterArt.fade_locked(locked)
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	locked.gui_input.emit(tap)
	_check(sound.cues == ["control_locked"], "A locked envelope's tap plays the locked cue: " + str(sound.cues))
	hall.queue_free()
	await process_frame

func _reduced_motion() -> void:
	var view := await _view(Registry.letter(ITALIC_KEY), SCREENS.phone, true)
	_check(view.opened and view.scroll.visible and view.back_button.visible, "Reduced motion shows the letter at once")
	var leaning: Array = view.body.placed().filter(func(item: Dictionary) -> bool: return item.emphasis)
	_check(leaning.size() == 1 and leaning[0].text == "knew", "Only *knew* leans and is underlined: " + str(leaning))
	_check(not view.body.placed().any(func(item: Dictionary) -> bool: return str(item.text).contains("*")), "No asterisk is drawn")
	view.get_parent().queue_free()
	await process_frame

## A friends room's letter is from the friend: the player's own name on the
## greeting and the address, the friend's in pen under the sign-off. Solo play
## and a missing name keep the letter's own words; a long name wraps or shrinks
## and never leaves the paper.
func _names() -> void:
	var plain := Registry.letter(SHORT_KEY)
	var solo := await _view(ChapterControls.with_names(plain, {}), SCREENS.phone, true)
	_check(_labels(solo).has(PlayerCopy.LETTER_GREETING) and solo.envelope.letter.get("to", PlayerCopy.LETTER_TO) == PlayerCopy.LETTER_TO and solo.find_child("LetterFrom", true, false) == null, "Solo play keeps the letter's own greeting, address and sign-off")
	solo.get_parent().queue_free()
	var missing := await _view(ChapterControls.with_names(plain, {"to": "", "from": "  "}), SCREENS.phone, true)
	_check(_labels(missing).has(PlayerCopy.LETTER_GREETING) and missing.find_child("LetterFrom", true, false) == null, "A missing name falls back to the current text")
	missing.get_parent().queue_free()
	var named := await _view(ChapterControls.with_names(plain, {"to": "Alex", "from": "Sam"}), SCREENS.phone, true)
	var written: Label = named.find_child("LetterFrom", true, false)
	_check(_labels(named).has("To Alex,") and named.envelope.letter.to == "To Alex", "The greeting and the address use the player's own name")
	_check(written != null and written.text == "Sam" and written.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT, "The friend's name is written under the sign-off")
	var order := written.get_parent().get_children()
	_check(order.find(written) == order.size() - 1 and (order[order.size() - 2] as Label).text == plain.signoff, "The name sits on the line right after the sign-off")
	named.get_parent().queue_free()
	var long_name := "Bartholomew-Wolfeschlegelstein"
	var long := await _view(ChapterControls.with_names(plain, {"to": long_name, "from": long_name}), SCREENS.phone, true)
	var long_from: Label = long.find_child("LetterFrom", true, false)
	var sheet: Control = long_from.get_parent().get_parent()
	_check(long_from.autowrap_mode != TextServer.AUTOWRAP_OFF and long_from.size.x <= sheet.size.x + 0.5 and long_from.get_global_rect().end.x <= sheet.get_global_rect().end.x + 1.0, "A long name wraps inside the paper")
	long.get_parent().queue_free()
	await process_frame

func _labels(view: Control) -> Array:
	return view.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)

## Every character of every chapter's letter and envelope is in the pen subset.
func _pen_has_every_letter() -> void:
	var missing := ""
	for key: String in Registry.keys():
		var letter := Registry.letter(key)
		var words := "%s %s %s %s %s" % [letter.greeting, letter.body, letter.signoff, " ".join(letter.address), PlayerCopy.LETTER_TO]
		for i in range(words.length()):
			var character := words[i]
			if character != "*" and not LetterView.PEN.has_char(character.unicode_at(0)) and not missing.contains(character): missing += character
	_check(missing.is_empty(), "The pen hand has every character the letters use: missing '%s'" % missing)

## Every stamp kind, used or waiting for a level, draws at its size.
func _every_stamp_draws() -> void:
	for kind: String in StampArt.KINDS:
		var stamp := StampArt.texture(kind, 2.0, Color("f0e9d8"))
		_check(stamp != null and stamp.get_size() == StampArt.SIZE * 2.0, "The %s stamp draws" % kind)

## A letter that asks for "badge": "award" carries the badge centred on its paper, under the words and clear of the pocket; one that does not has none.
func _badge() -> void:
	for screen: String in SCREENS:
		var view := await _view(AwardLetter.LETTER, SCREENS[screen], true)
		var badge: Control = view.paper.find_child("LetterBadge", true, false)
		_check(badge != null and badge.size.x > 0.0 and badge.size.y > 0.0, "The award letter carries its badge on %s" % screen)
		if badge != null:
			var paper_box: Rect2 = view.paper.get_global_rect()
			_check(badge.get_global_rect().get_center().x > paper_box.position.x and absf(badge.get_global_rect().get_center().x - paper_box.get_center().x) < 12.0, "The badge is centred on the paper on %s" % screen)
			_check(badge.get_global_rect().position.y > view.body.get_global_rect().position.y, "The badge sits under the words on %s" % screen)
		view.get_parent().queue_free()
		await process_frame
	var plain := await _view(Registry.letter(ITALIC_KEY), SCREENS.phone, true)
	_check(plain.paper.find_child("LetterBadge", true, false) == null, "A letter without the key has no badge")
	plain.get_parent().queue_free()
	await process_frame

## Every chapter's letter opens and settles on every screen under the picker's
## heading, High and Low's at 1280 x 720 among them, and is as wide whether it
## scrolls or not: a scroll bar that took width from the paper rewrapped it,
## and a letter one line from fitting (High and Low's there) showed and hid the
## bar forever in one frame.
func _every_letter_opens() -> void:
	var screens: Dictionary = SCREENS.duplicate()
	screens.window = WINDOW
	for screen: String in screens:
		var long := Registry.letter(SHORT_KEY)
		long.body = " ".join([long.body, long.body, long.body])
		var scrolling := await _view(long, screens[screen], true, WorldPicker.HEADING)
		var width: float = scrolling.body.size.x
		_check(scrolling.scroll.get_v_scroll_bar().visible, "The long letter scrolls (%s)" % screen)
		scrolling.get_parent().queue_free()
		for key: String in Registry.keys():
			# Opened over a laid-out card, as a tap opens it.
			var view := await _view(Registry.letter(key), screens[screen], false, WorldPicker.HEADING)
			view.open(true)
			await process_frame
			var bar: ScrollBar = view.scroll.get_v_scroll_bar()
			var settled: float = view.paper.size.y
			await process_frame
			_check(view.opened and view.scroll.visible and view.back_button.visible and view.body.line_count() > 0, "%s's letter opens (%s)" % [key, screen])
			_check(is_equal_approx(view.body.size.x, width), "%s's letter is as wide as one that scrolls (%s): %.0f, not %.0f" % [key, screen, view.body.size.x, width])
			_check(view.paper.size.y == settled and bar.visible == (bar.max_value > view.scroll.size.y), "%s's letter settles, its scroll bar only where it scrolls (%s)" % [key, screen])
			view.get_parent().queue_free()
	await process_frame
