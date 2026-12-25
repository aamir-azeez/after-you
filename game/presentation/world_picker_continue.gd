extends RefCounted
## The card over the world picker's lines that opens where the player is: the
## chapter's picture, name, stage and Play (config.resume, which Play Solo alone
## sets). Its Play is the chapter line's Play (config.play).
const PlayerCopy = preload("res://presentation/player_copy.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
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
	var where := PlayerCopy.CONTINUE_STAGE % [stage, stages] if stage > 0 else "%d stage%s" % [stages, "" if stages == 1 else "s"]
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
	var frame: PanelContainer = picker.picture(key, Vector2(0, PICTURE_HEIGHT), 12, false)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = 0.62
	(frame.find_child("RowPicture", true, false) as Node).name = "ContinuePicture"
	row.add_child(frame)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	column.alignment = BoxContainer.ALIGNMENT_END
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
	var go: Button = picker._pill(picker.config.button_text(), picker.PAPER, UiTokens.INK, 26)
	go.name = "WorldContinue"
	go.icon = preload("res://assets/ui/play-circle.svg")
	go.add_theme_constant_override("icon_max_width", 30)
	go.add_theme_constant_override("h_separation", 10)
	go.custom_minimum_size = Vector2(0, 68)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
