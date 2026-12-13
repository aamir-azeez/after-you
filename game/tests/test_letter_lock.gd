extends SceneTree
## A chapter's letter follows the player's unlock state (ChapterUnlocks.letter_open),
## the same check the world picker and the lobby use. A locked chapter's letter is
## greyed and faded, its button is disabled and a tap does nothing; an unlocked
## chapter's letter opens; a chapter with no letter has no button at all.
const Unlocks = preload("res://services/chapter_unlocks.gd")
const Registry = preload("res://services/chapter_registry.gd")
const RelayPreview = preload("res://relay_preview.gd")
const ChapterControls = preload("res://presentation/chapter_controls.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const HardMode = preload("res://services/hard_mode.gd")
const WorldPicker = preload("res://presentation/world_picker.gd")
const WorldPickerConfig = preload("res://presentation/world_picker_config.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
	return value

func _run() -> void:
	var chain := Unlocks.chain()
	var fresh := Unlocks.progress([])
	var open_key := ""
	var locked_key := ""
	for key: String in chain:
		if Registry.letter(key).is_empty(): continue
		if Unlocks.reached(key, fresh) and open_key.is_empty(): open_key = key
		if not Unlocks.reached(key, fresh) and locked_key.is_empty(): locked_key = key
	_check(not open_key.is_empty(), "A fresh player can read a chapter's letter (First Steps)")
	_check(not locked_key.is_empty(), "A chapter the fresh player has not reached has a letter to lock")
	if open_key.is_empty() or locked_key.is_empty():
		print("LETTER LOCK: %d checks, %d failures" % [checks, failures])
		quit(1)
		return
	_check(Unlocks.letter_open(open_key, fresh), "%s is open to a fresh player: its letter reads" % open_key)
	_check(not Unlocks.letter_open(locked_key, fresh), "%s is locked to a fresh player: its letter does not read" % locked_key)
	_entries(open_key, locked_key, fresh)
	_buttons(open_key, locked_key)
	await _hard_picker(open_key, fresh)
	_handed_state_outlives_main()
	print("LETTER LOCK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## A chapter opens by changing scene, which frees Main: the unlock state Main hands over
## is read at once, so the page's envelope still reads after Main is gone.
func _handed_state_outlives_main() -> void:
	var main := Node.new()
	main.set_meta("state", Unlocks.unsettled(true))
	RelayPreview.request_letter_unlocks(Callable(main, "get_meta").bind("state"))
	main.free()
	var handed: Callable = RelayPreview._letter_unlocks
	_check(handed.is_valid() and Unlocks.letter_open("fog-marsh@1", handed.call()) and Unlocks.letter_open("the-falls@1", handed.call()), "The handed unlock state still answers once Main is freed")
	RelayPreview.request_letter_unlocks(Callable())
	_check(not RelayPreview._letter_unlocks.is_valid(), "No source hands over no unlock state")

## The picker's entries carry the same answer as the check.
func _entries(open_key: String, locked_key: String, fresh: Dictionary) -> void:
	var open_item := {"key": open_key, "premium": false}
	var locked_item := {"key": locked_key, "premium": false}
	Unlocks.lock_entry(open_item, fresh)
	Unlocks.lock_entry(locked_item, fresh)
	_check(bool(open_item.get("letter_readable", false)), "The picker reads an unlocked chapter's letter")
	_check(not bool(locked_item.get("letter_readable", true)), "The picker does not read a locked chapter's letter")
	_check(bool(locked_item.get("locked", false)), "A locked chapter stays locked in the picker")

## Hard's picker follows the same rule for its own lock: a chapter Hard has not opened shows its
## envelope greyed and a tap does not open the letter, however open the chapter is in Normal.
func _hard_picker(key: String, fresh: Dictionary) -> void:
	var shut := _hard_entries(key, fresh, {})
	_check(not bool(shut[0].get("letter_readable", true)), "A chapter Hard has not opened has its letter shut")
	var open := _hard_entries(key, fresh, {key: {"solo": true}})
	_check(bool(open[0].get("letter_readable", false)), "A chapter Hard has opened reads its letter")
	var picker := await _picker(shut)
	picker.select_chapter(0)
	await process_frame
	var envelope := picker.rows[0].find_child("ChapterLetterButton", true, false) as Button
	_check(envelope != null and envelope.disabled, "A locked Hard envelope is disabled")
	if envelope != null:
		_check(envelope.modulate.is_equal_approx(Color(ChapterArt.LOCKED_PICTURE_TINT, ChapterArt.LOCKED_FADE)), "A locked Hard envelope is greyed and faded")
		envelope.pressed.emit()
	picker.open_letter(0)
	await process_frame
	_check(picker.get_node_or_null("ChapterLetter") == null, "A locked Hard envelope does not open the letter")
	picker.free()
	picker = await _picker(open)
	picker.select_chapter(0)
	await process_frame
	envelope = picker.rows[0].find_child("ChapterLetterButton", true, false) as Button
	_check(envelope != null and not envelope.disabled, "An open Hard envelope is enabled")
	picker.open_letter(0)
	await process_frame
	_check(picker.get_node_or_null("ChapterLetter") != null, "An open Hard envelope opens the letter")
	picker.free()

## The Hard picker's entries for `key` as Main builds them (JourneyFlow.entries).
func _hard_entries(key: String, state: Dictionary, marks: Dictionary) -> Array[Dictionary]:
	var item := ChapterArt.entry(key)
	item.locked = false
	Unlocks.lock_entry(item, state)
	var items: Array[Dictionary] = [item]
	return HardMode.picker_entries(items, marks)

func _picker(items: Array[Dictionary]) -> WorldPicker:
	var config := WorldPickerConfig.new()
	config.entries = items
	config.hard = HardMode.SOLO
	config.hard_on = true
	config.hard_chip = true
	config.start = WorldPicker.FLORA
	var picker := WorldPicker.new(config)
	root.add_child(picker)
	await process_frame
	await process_frame
	return picker

## The lobby's envelope: locked is greyed, faded, disabled and inert; unlocked opens.
func _buttons(open_key: String, locked_key: String) -> void:
	var controls := ChapterControls.new()
	var taps := [0]
	var open := func() -> void: taps[0] += 1
	var locked := controls.letter_button(locked_key, open, false)
	_check(locked != null, "A locked chapter with a letter still shows its envelope, greyed")
	if locked != null:
		_check(locked.disabled, "A locked chapter's envelope is disabled")
		_check(locked.modulate.is_equal_approx(Color(ChapterArt.LOCKED_PICTURE_TINT, ChapterArt.LOCKED_FADE)), "A locked chapter's envelope is greyed and faded")
		_check(not locked.is_connected("pressed", open), "A locked chapter's envelope is not wired to open its letter")
		locked.pressed.emit()
		_check(taps[0] == 0, "A tap on a locked chapter's envelope does nothing")
		locked.free()
	var unlocked := controls.letter_button(open_key, open, true)
	_check(unlocked != null and not unlocked.disabled, "An unlocked chapter offers its letter")
	if unlocked != null:
		_check(unlocked.modulate.is_equal_approx(Color.WHITE), "An unlocked chapter's envelope is not faded")
		var style := unlocked.get_theme_stylebox("normal")
		var room := unlocked.custom_minimum_size.x - style.content_margin_left - style.content_margin_right
		_check(unlocked.has_theme_stylebox_override("normal") and room >= ChapterControls.LETTER_ICON_SIDE - 0.01 and unlocked.get_theme_constant("icon_max_width") == int(ChapterControls.LETTER_ICON_SIDE), "The envelope fills its square (icon room %.1f of %.1f), padded like the back arrow" % [room, unlocked.custom_minimum_size.x])
		unlocked.pressed.emit()
		_check(taps[0] == 1, "A tap on an unlocked chapter's envelope opens its letter")
		unlocked.free()
	_check(controls.letter_button("no-such-chapter", open, true) == null, "A chapter with no letter offers no envelope")
	controls.free()
