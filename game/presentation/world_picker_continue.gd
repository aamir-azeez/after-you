extends RefCounted
## The card over the world picker's lines that opens where the player is: the
## chapter's picture, name, stage and Play (config.resume, which Play Solo alone
## sets). Its Play is the chapter line's Play (config.play).
const PlayerCopy = preload("res://presentation/player_copy.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const ChapterArt = preload("res://presentation/chapter_art.gd")
const ChapterIndex = preload("res://content/chapters/index.gd")
const Thumbnails = preload("res://services/chapter_thumbnail_catalog.gd")
const ThumbnailShelf = preload("res://presentation/chapter_thumbnail_shelf.gd")
const PLAY_ICON = preload("res://assets/ui/play-circle.svg")
const PICTURE_HEIGHT := 224.0

## Null when there is no card to show.
static func build(picker: Control) -> Control:
	var resume: Dictionary = picker.config.resume
	var index: int = picker._index_of(str(resume.get("key", "")))
	if index < 0: return null
	var item: Dictionary = picker.entries[index]
	if bool(item.get("locked", false)): return null
	var key := str(item.key)
	var title := str(item.get("title", key))
	var stage := int(resume.get("stage", 0))
	var stages := maxi(int(resume.get("stages", 1)), 1)
	var heading := PlayerCopy.CONTINUE_TITLE if stage > 0 else PlayerCopy.CONTINUE_NEXT
	var where := PlayerCopy.CONTINUE_STAGE % [stage, stages] if stage > 0 else PlayerCopy.stage_count(stages)
	var card := PanelContainer.new()
	card.name = "ContinueCard"
	card.set_meta("chapter_key", key)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var back: StyleBoxFlat = picker._flat(picker.SELECTED_ROW, Color.TRANSPARENT, 12)
	back.set_content_margin_all(18)
	card.add_theme_stylebox_override("panel", back)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 30)
	card.add_child(row)
	var frame := ChapterArt.picture_frame(Vector2(0, PICTURE_HEIGHT), 12)
	frame.add_theme_stylebox_override("panel", picker._flat(Color("142e2d"), Color.TRANSPARENT, 12))
	var art := frame.get_child(0) as TextureRect
	art.name = "ContinuePicture"
	ThumbnailShelf.fill(art, Thumbnails.path(key), not picker.reduced_motion)
	ChapterArt.focus_picture(frame, float(ChapterIndex.data(key).get("thumbnail_focus", 0.5)))
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = 0.62
	# 16:9 where the card is narrow, so a tablet does not crop the level's sides.
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.resized.connect(func() -> void: frame.custom_minimum_size.y = minf(PICTURE_HEIGHT, roundf(frame.size.x * 9.0 / 16.0)))
	row.add_child(frame)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 2)
	row.add_child(column)
	column.add_child(picker._text(heading, 24, picker.GOLD, picker.HEADING))
	var name_label: Label = picker._text(title, 40, picker.PAPER, picker.HEADING)
	name_label.name = "ContinueName"
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(name_label)
	var stage_label: Label = picker._text(where, 22, picker.MINT)
	stage_label.name = "ContinueStage"
	column.add_child(stage_label)
	var go: Button = picker._pill("", picker.PAPER, UiTokens.INK, 26)
	go.name = "WorldContinue"
	go.custom_minimum_size = Vector2(0, 68)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.add_child(_play_words(picker))
	go.accessibility_name = " · ".join([heading, title, where, picker.config.button_text()])
	# Acts on release, so a drag that starts on it scrolls the list instead.
	go.pressed.connect(func() -> void:
		if picker.config.play.is_valid(): picker.config.play.call(key))
	var gap := MarginContainer.new()
	gap.mouse_filter = Control.MOUSE_FILTER_PASS
	gap.add_theme_constant_override("margin_top", 10)
	gap.add_child(go)
	column.add_child(gap)
	return card

## The Play mark and word, together in the middle of the wide button.
static func _play_words(picker: Control) -> Control:
	var middle := CenterContainer.new()
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	middle.add_child(row)
	var mark := TextureRect.new()
	mark.texture = PLAY_ICON
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.custom_minimum_size = Vector2(30, 30)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.self_modulate = UiTokens.INK
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(mark)
	var word: Label = picker._text(picker.config.button_text(), 26, UiTokens.INK, picker.HEADING)
	word.name = "PlayWord"
	row.add_child(word)
	return middle
