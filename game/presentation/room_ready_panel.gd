extends MarginContainer
## Ordinary online room presentation; the caller retains all turn/session actions.
const ThemeRules = preload("res://presentation/control_theme.gd")
const ToastSpot = preload("res://presentation/toast_spot.gd")
const BACK = preload("res://assets/ui/social/arrow-left.svg")
## The shade behind the title and hint: the page colour, and how far below
## the hint it fades out.
const SHADE := Color(0.055, 0.17, 0.16, 0.8)
const SHADE_FADE := 72.0
## The card's one width on every room page, whatever it holds: long text wraps or shortens inside.
const WIDTH := 520.0
## The one exception: a finished friend room's results, two columns side by side on a wide screen, so nothing scrolls.
const RESULTS_WIDTH := 920.0
var scene_space: Control
var actions: VBoxContainer
## The actions pinned under the scrolling content, at the panel's bottom (the finished chapter's buttons).
var footer: VBoxContainer
var header: HBoxContainer
var _panel: PanelContainer
## The page's left column: the stage text, the scene and the envelope under it.
var introduction: VBoxContainer
var short_layout := false

func build(chapter: String, turn: String, hint: String, heading_font: Font, back: Callable) -> VBoxContainer:
	# Empty turn/hint text omits those rows.
	short_layout = (get_parent() as Control).size.y < 640
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left","right","top","bottom"]:
		add_theme_constant_override("margin_"+edge,28)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation",24)
	add_child(page)
	header = HBoxContainer.new()
	header.add_theme_constant_override("separation",20)
	page.add_child(header)
	var back_button := Button.new()
	back_button.icon = BACK
	back_button.expand_icon = true
	back_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back_button.custom_minimum_size = Vector2(48,48)
	back_button.tooltip_text = "Back"
	back_button.accessibility_name = "Back"
	# The shared Back action (action_buttons.gd "back"), drawn as the page's icon.
	back_button.set_meta("action_id", "back")
	ThemeRules.danger(back_button,BACK)
	back_button.pressed.connect(back)
	header.add_child(back_button)
	var title := _label(chapter,38)
	title.add_theme_font_override("font",heading_font)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation",28)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(columns)
	introduction = VBoxContainer.new()
	introduction.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	introduction.add_theme_constant_override("separation",16)
	columns.add_child(introduction)
	if not turn.is_empty():
		var stage := _label(turn,36)
		stage.add_theme_font_override("font",heading_font)
		introduction.add_child(stage)
	if not hint.is_empty(): introduction.add_child(_label(hint,20))
	scene_space = Control.new()
	scene_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	introduction.add_child(scene_space)
	_add_title_shade()
	var panel := PanelContainer.new()
	_panel = panel
	panel.name = "RoomActionsPanel"
	panel.custom_minimum_size.x = WIDTH
	# Hug the actions and sit at the top of the row; the scroll viewport caps the
	# height and owns any overflow, so no empty space trails the last action.
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel",ThemeRules.rounded(Color("163c36"),20,Color("54766a")))
	columns.add_child(panel)
	ToastSpot.keep_clear(panel)
	var inset := MarginContainer.new()
	inset.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var padding := 20 if short_layout else 28
	for edge: String in ["left","right","top","bottom"]:
		inset.add_theme_constant_override("margin_"+edge,padding)
	panel.add_child(inset)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	stack.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	inset.add_child(stack)
	var scroll := ScrollContainer.new()
	scroll.name = "RoomActionsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	stack.add_child(scroll)
	footer = VBoxContainer.new()
	footer.name = "RoomActionsFooter"
	footer.add_theme_constant_override("separation", 12)
	footer.visible = false
	stack.add_child(footer)
	actions = VBoxContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("separation",12 if short_layout else 16)
	scroll.add_child(actions)
	var fit := func():
		if not is_inside_tree() or not is_instance_valid(scroll): return
		# Keep the panel within the available row height. A page a little too
		# tall for it takes the short layout's gaps and padding first; the scroll
		# viewport owns only the overflow left after that.
		var row := get_viewport_rect().size.y-56-header.get_combined_minimum_size().y-24
		var gaps := maxi(actions.get_children().filter(func(child: Node) -> bool: return child is Control and child.visible).size()-1,0)
		# The pinned footer keeps its own room; the scroll gets what is left above it.
		var pinned := footer.get_combined_minimum_size().y+stack.get_theme_constant("separation") if footer.visible else 0.0
		var loose := actions.get_combined_minimum_size().y+(16-actions.get_theme_constant("separation"))*gaps+pinned
		var tight := short_layout or loose > row-56
		var pad := 20 if tight else 28
		if actions.get_theme_constant("separation") != (12 if tight else 16):
			actions.add_theme_constant_override("separation",12 if tight else 16)
			for edge: String in ["left","right","top","bottom"]:
				inset.add_theme_constant_override("margin_"+edge,pad)
		scroll.custom_minimum_size.y = minf(actions.get_combined_minimum_size().y,maxf(0,row-2*pad-pinned))
	footer.minimum_size_changed.connect(fit.call_deferred)
	actions.minimum_size_changed.connect(fit.call_deferred)
	columns.resized.connect(fit.call_deferred)
	fit.call_deferred()
	return actions

## Gives the card the results width (RESULTS_WIDTH).
func show_results() -> void:
	_panel.custom_minimum_size.x = RESULTS_WIDTH

## A soft shade behind the title and hint rows, so they stay readable when the
## room camera brings the scene up under them. It reaches the screen's top and
## sides, under a camera cutout too, and fades out below the hint. The panel's
## parent clears it with the panel.
func _add_title_shade() -> void:
	var gradient := Gradient.new()
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(0, 1)
	texture.width = 4
	texture.height = 128
	var shade := TextureRect.new()
	shade.name = "TitleShade"
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	# Beside the panel in its parent, drawn just before it, so it stays under
	# every row of the page.
	get_parent().add_child(shade)
	get_parent().move_child(shade, get_index())
	var fit := func():
		if not is_instance_valid(shade) or not shade.is_inside_tree(): return
		var view := get_viewport().get_visible_rect()
		var solid := maxf(0.0, scene_space.global_position.y - view.position.y)
		shade.global_position = view.position
		shade.size = Vector2(view.size.x, solid + SHADE_FADE)
		gradient.offsets = PackedFloat32Array([0.0, solid / (solid + SHADE_FADE), 1.0])
		gradient.colors = PackedColorArray([SHADE, SHADE, Color(SHADE, 0.0)])
	# The panel fills the screen, so a resize moves the scene space too.
	scene_space.item_rect_changed.connect(fit.call_deferred)
	fit.call_deferred()

func _label(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",font_size)
	return label

## The page's bottom left, under the scene: the chapter's envelope, and beside it
## "Download music" while the level's music is missing. Either may be null.
func add_foot(envelope: Button, download: Button) -> void:
	var into: Container = introduction
	if download != null:
		into = HBoxContainer.new()
		into.name = "RoomFoot"
		into.add_theme_constant_override("separation", 16)
		introduction.add_child(into)
	for button: Button in [envelope, download]:
		if button != null: into.add_child(button)
