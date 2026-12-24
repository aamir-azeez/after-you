extends RefCounted
## The pieces of the Full Journey offer that are not benefit panels (paywall
## board, option B): a section heading with a small note at its right, the
## outlined "What you get" group, and a plan row (name, the store's price, an
## optional muted per-month figure, and its own Subscribe button). The text is
## all passed in; presentation/store_flow.gd says what it is. Everything here
## takes no input except the button it is given.
const ControlTheme = preload("res://presentation/control_theme.gd")
const BenefitPanel = preload("res://presentation/kit/benefit_panel.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const FREDOKA = preload("res://assets/fonts/fredoka.ttf")
const NUNITO = preload("res://assets/fonts/nunito.ttf")

const GROUP_FILL := Color("18403b")
const GROUP_EDGE := Color("3c685e")
const ROW_FILL := Color("235c54")
const ROW_EDGE := Color("54766a")
const HEADING_SIZE := 20
const NOTE_SIZE := 13
const NAME_SIZE := 20
const PRICE_SIZE := 15
const BUTTON_WIDTH := 150.0
const BUTTON_HEIGHT := 44.0
const GROUP_PAD := Vector2(10.0, 8.0)

## A heading at the left and a small note at the right, on one line.
static func header(title: String, note: String, note_size: int = NOTE_SIZE, note_color: Color = UiTokens.MUTED) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var heading := BenefitPanel.plain_label(title, HEADING_SIZE, UiTokens.CREAM, BenefitPanel.weighted_font(FREDOKA, 600.0))
	heading.name = "HeadingTitle"
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(heading)
	var side := BenefitPanel.plain_label(note, note_size, note_color, BenefitPanel.weighted_font(NUNITO, 800.0))
	side.name = "HeadingNote"
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_vertical = Control.SIZE_SHRINK_END
	side.autowrap_mode = TextServer.AUTOWRAP_OFF
	side.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(side)
	return row

## An outlined group: a header, then `children` stacked tight.
static func group(name: String, title: String, note: String, children: Array[Control]) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := ControlTheme.rounded(GROUP_FILL, 18, GROUP_EDGE)
	ControlTheme.padded(style, GROUP_PAD.x, GROUP_PAD.y)
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 5)
	panel.add_child(column)
	var top := header(title, note)
	top.add_theme_constant_override("separation", 8)
	column.add_child(top)
	for child: Control in children: column.add_child(child)
	return panel

## A plan row: `title` over `price` (and a muted `extra` after it when given), with `button` at the right.
static func plan_row(name: String, title: String, price: String, extra: String, button: Button) -> PanelContainer:
	var row := PanelContainer.new()
	row.name = name
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var style := ControlTheme.rounded(ROW_FILL, 18, ROW_EDGE)
	ControlTheme.padded(style, 16.0, 5.0)
	row.add_theme_stylebox_override("panel", style)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 12)
	row.add_child(line)
	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text.add_theme_constant_override("separation", 0)
	line.add_child(text)
	var name_label := BenefitPanel.plain_label(title, NAME_SIZE, UiTokens.CREAM, BenefitPanel.weighted_font(FREDOKA, 650.0))
	name_label.name = "PlanName"
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	text.add_child(name_label)
	var figures := HBoxContainer.new()
	figures.mouse_filter = Control.MOUSE_FILTER_IGNORE
	figures.add_theme_constant_override("separation", 10)
	text.add_child(figures)
	var price_label := BenefitPanel.plain_label(price, PRICE_SIZE, UiTokens.CREAM, BenefitPanel.weighted_font(NUNITO, 700.0))
	price_label.name = "PlanPrice"
	price_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	figures.add_child(price_label)
	if not extra.is_empty():
		var per := BenefitPanel.plain_label(extra, PRICE_SIZE - 1, UiTokens.MUTED, BenefitPanel.weighted_font(NUNITO, 700.0))
		per.name = "PlanPerMonth"
		per.autowrap_mode = TextServer.AUTOWRAP_OFF
		figures.add_child(per)
	button.custom_minimum_size = Vector2(BUTTON_WIDTH, BUTTON_HEIGHT)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(button)
	return row

