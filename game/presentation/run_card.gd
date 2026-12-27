extends RefCounted
## One saved run's card, the same wherever runs are listed: Older runs over a replay, the
## Replays page's Solo and Together lists and its Hard runs. What a run is comes from
## services/replay_run.gd, and each part shows only when the run has it: its picture,
## its date, its stages, its time and Best on the fastest.
##
## The whole card is one tap target: an invisible full-card button sits under the art,
## title and caption, which let presses through, so all of it opens the run. Buttons
## added to its row (Play) stay their own targets on top.
const ControlTheme = preload("res://presentation/control_theme.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ReplayRun = preload("res://services/replay_run.gd")
const Shelf = preload("res://presentation/chapter_thumbnail_shelf.gd")
const Thumbnails = preload("res://services/chapter_thumbnail_catalog.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
## In a list beside a preview the picked card is the lighter teal one; OWN is the cream
## card of the run just played, and SHEET the cards beside it on a card over the level.
enum Look {LIST, PICKED, SHEET, OWN}
const PICTURE := Vector2(128, 72)
const TITLE_SIZE := 24
const SHEET_TITLE_SIZE := 27
const TIME_SIZE := 27
const SHEET_TIME_SIZE := 31

## The card's looks, one style each.
static func _surface(look: Look) -> StyleBoxFlat:
	match look:
		Look.PICKED: return ControlTheme.rounded(Color("27564e"), 16, Color("6fb39d"))
		Look.SHEET: return ControlTheme.rounded(UiTokens.SECONDARY, 16, UiTokens.SECONDARY_BORDER)
		Look.OWN: return ControlTheme.rounded(UiTokens.CREAM, 16)
	return ControlTheme.rounded(Color("1b443e"), 16)

## {"panel": the card, "row": its line, for buttons after the time}. `words`: "title",
## "caption", "font" (the heading font), and optionally "picture" (a level's key),
## "run" (services/replay_run.gd, for its time and Best) and "below" (a control under the caption).
static func build(words: Dictionary, look: Look, open: Callable) -> Dictionary:
	var sheet := look in [Look.SHEET, Look.OWN]
	var ink := UiTokens.INK if look == Look.OWN else UiTokens.CREAM
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override("panel", _surface(look))
	var hit := Button.new()
	hit.name = "RowTapTarget"
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	hit.mouse_filter = Control.MOUSE_FILTER_PASS
	hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]: hit.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	hit.pressed.connect(open)
	panel.add_child(hit)
	var pad := MarginContainer.new()
	for side: String in ["left", "right"]: pad.add_theme_constant_override("margin_" + side, 28 if not sheet else 26)
	for side: String in ["top", "bottom"]: pad.add_theme_constant_override("margin_" + side, 20 if not sheet else 13)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(pad)
	var row := HBoxContainer.new()
	row.name = "CardLine"
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(row)
	if words.has("picture"): row.add_child(_picture(str(words.picture)))
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)
	column.add_child(_title(str(words.title), words.font, SHEET_TITLE_SIZE if sheet else TITLE_SIZE, ink, 38.0 if sheet else 48.0, open))
	var caption := Label.new()
	caption.name = "RunCaption"
	caption.text = str(words.get("caption", ""))
	caption.visible = not caption.text.is_empty()
	caption.custom_minimum_size.x = 200
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_size_override("font_size", 19 if sheet else 17)
	caption.add_theme_color_override("font_color", UiTokens.INK if look == Look.OWN else UiTokens.MINT if look == Look.PICKED else UiTokens.MUTED)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(caption)
	if words.get("below") is Control:
		var gap := Control.new()
		gap.custom_minimum_size.y = 6
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(gap)
		column.add_child(words.below)
	_add_result(row, words, sheet, ink)
	return {"panel": panel, "row": row}

## The level's small picture, as the level picker draws it: loaded by the shelf, its
## corners already in the file, so a list of runs clips and copies nothing.
static func _picture(key: String) -> TextureRect:
	var art := TextureRect.new()
	art.name = "RunPicture"
	art.custom_minimum_size = PICTURE
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Shelf.fill(art, Thumbnails.small_path(key), false)
	return art

## A run's title and caption on a card over the level, where the level needs no name.
static func sheet_words(run: Dictionary, own: bool, font: Font) -> Dictionary:
	var day := ReplayRun.day(run)
	var title := PlayerCopy.RUN_THIS if own else day if not day.is_empty() else PlayerCopy.RUN_ATTEMPT % int(run.get("attempt", 1))
	return {"title": title, "caption": ReplayRun.stages_text(run), "run": run, "font": font}

## A run's caption in a list, under its level's name: what there is of `before` (who with), its date and its stages.
static func list_caption(run: Dictionary, before: String = "") -> String:
	var day := ReplayRun.day(run)
	if day.is_empty() and run.has("attempt"): day = PlayerCopy.RUN_ATTEMPT % int(run.attempt)
	return " · ".join([before, day, ReplayRun.stages_text(run)].filter(func(part: String) -> bool: return not part.is_empty()))

static func _title(text: String, font: Font, size: int, ink: Color, tall: float, open: Callable) -> Button:
	# A heading that starts flush with its caption below, and the card's keyboard target.
	var title := Button.new()
	title.name = "RunTitle"
	title.set_meta("replay_row", true)
	title.text = text
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.custom_minimum_size.y = tall
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	title.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	title.focus_mode = Control.FOCUS_ALL
	title.pressed.connect(open)
	title.add_theme_font_override("font", font)
	title.add_theme_font_size_override("font_size", size)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]: title.add_theme_stylebox_override(state, ControlTheme.padded(StyleBoxEmpty.new(), 0.0, 0.0))
	title.add_theme_color_override("font_color", ink)
	title.add_theme_color_override("font_focus_color", ink)
	for state: String in ["hover", "pressed", "hover_pressed"]: title.add_theme_color_override("font_" + state + "_color", ink if ink == UiTokens.INK else UiTokens.MINT)
	return title

## The time at the right, with Best beside it, or over it where a list's row is short of room.
static func _add_result(row: HBoxContainer, words: Dictionary, sheet: bool, ink: Color) -> void:
	var run: Dictionary = words.get("run", {})
	var time := ReplayRun.time_text(run)
	if time.is_empty(): return
	var result: BoxContainer = HBoxContainer.new() if sheet else VBoxContainer.new()
	result.name = "RunResult"
	result.alignment = BoxContainer.ALIGNMENT_CENTER
	result.add_theme_constant_override("separation", 72 if sheet else 2)
	result.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(result)
	if run.get("best", false):
		var best := Label.new()
		best.name = "RunBest"
		best.text = PlayerCopy.RUN_BEST
		best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		best.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		best.size_flags_horizontal = Control.SIZE_SHRINK_END
		best.add_theme_font_override("font", words.font)
		best.add_theme_font_size_override("font_size", 19 if sheet else 16)
		best.add_theme_color_override("font_color", UiTokens.INK)
		best.add_theme_stylebox_override("normal", ControlTheme.padded(ControlTheme.rounded(UiTokens.SOLO, 17), 20.0 if sheet else 12.0, 4.0 if sheet else 2.0))
		best.mouse_filter = Control.MOUSE_FILTER_IGNORE
		result.add_child(best)
	var figure := Label.new()
	figure.name = "RunTime"
	figure.text = time
	figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	figure.add_theme_font_override("font", words.font)
	figure.add_theme_font_size_override("font_size", SHEET_TIME_SIZE if sheet else TIME_SIZE)
	figure.add_theme_color_override("font_color", ink)
	figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_child(figure)
