extends SceneTree
## The shared Back (ControlTheme.danger with the arrow) and a room panel row (RoomPageBuilder.panel_row_look: "Play last turn
## again", "Start over") keep their icon immediately left of their label, the pair centred in the button, and never keep a
## width the container no longer gives: on the owner's test window (1311x697), 1280x720 and a narrow 16:9 phone, and when the
## container around a wide row shrinks. Synthetic data only.
const DuelsScreen = preload("res://presentation/duels/duels_screen.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const RoomPageBuilder = preload("res://presentation/room_page_builder.gd")
const BACK_ICON = preload("res://assets/ui/social/arrow-left.svg")
const SIZES := [Vector2i(1311, 697), Vector2i(1280, 720), Vector2i(854, 480)]

var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()
func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(message)
func _settle() -> void:
	for i in range(6): await process_frame

## The arrow, the gap and the label are one group inside the button's content box: equal margins, the group's start at
## (width - group) / 2 (or the natural inset when the button is no wider than the group), nothing past the pill.
func _grouped(button: Button, context: String) -> void:
	var style := button.get_theme_stylebox("normal")
	var font := button.get_theme_font("font")
	var label := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
	var icon := minf(float(button.icon.get_width()), float(button.get_theme_constant("icon_max_width")))
	var gap := float(button.get_theme_constant("h_separation"))
	var group := icon + gap + label
	_check(button.icon_alignment == HORIZONTAL_ALIGNMENT_LEFT and button.alignment == HORIZONTAL_ALIGNMENT_LEFT, "%s: icon and label both start at the left of the content box, so they stay adjacent" % context)
	_check(style.content_margin_left == style.content_margin_right, "%s: equal margins (%s, %s)" % [context, style.content_margin_left, style.content_margin_right])
	var wanted := maxf(float(button.get_meta("center_icon_label_inset")), (button.size.x - group) / 2.0)
	_check(absf(style.content_margin_left - wanted) < 0.6, "%s: the group is centred, margin %.1f wanted %.1f (width %.0f, group %.1f)" % [context, style.content_margin_left, wanted, button.size.x, group])
	_check(button.size.x - style.content_margin_left - style.content_margin_right >= group - 0.5, "%s: the arrow and the label fit inside the pill" % context)

func _run() -> void:
	var original := {"size": root.size, "content_scale_size": root.content_scale_size, "content_scale_mode": root.content_scale_mode,
		"content_scale_aspect": root.content_scale_aspect, "content_scale_factor": root.content_scale_factor}
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_factor = 1.0
	for size: Vector2i in SIZES:
		root.size = size
		await _settle()
		var screen := DuelsScreen.new()
		root.add_child(screen)
		await _settle()
		var back := screen.root.find_child("DuelsScreenBack", true, false) as Button
		_check(back != null, "%s: Duels has its Back" % size)
		if back != null:
			_grouped(back, "%s, Duels Back" % size)
			_check(back.size.x == 132.0, "%s: Back is 132 wide, not %.0f" % [size, back.size.x])
		screen.close()
		await _settle()
	# A wide room panel row, then its container shrinks: the row follows it down (its margins never hold the old width up).
	var host := Control.new()
	root.add_child(host)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(column)
	var row := Button.new()
	row.text = "Play last turn again"
	RoomPageBuilder.panel_row_look(row, BACK_ICON, false)
	column.add_child(row)
	var back_row := Button.new()
	back_row.text = "Back to account"
	ThemeRules.danger(back_row, BACK_ICON)
	column.add_child(back_row)
	for width: float in [640.0, 360.0, 520.0, 300.0]:
		host.size = Vector2(width, 200)
		await _settle()
		_check(row.size.x == width and back_row.size.x == width, "a container %.0f wide gives its rows that width (row %.0f, Back %.0f)" % [width, row.size.x, back_row.size.x])
		_grouped(row, "room panel row in %.0f" % width)
		_grouped(back_row, "Back row in %.0f" % width)
	# A button that leaves takes its watch on every container above it along.
	var watched := column.resized.get_connections().size()
	back_row.queue_free()
	await _settle()
	_check(column.resized.get_connections().size() == watched - 1, "A freed button leaves no connection on its container (%d of %d)" % [column.resized.get_connections().size(), watched])
	column.remove_child(row)
	_check(column.resized.get_connections().size() == watched - 2, "Nor does one taken out of the tree")
	column.add_child(row)
	_check(column.resized.get_connections().size() == watched - 1, "Back in, it is watched again")
	host.queue_free()
	await _settle()
	for property: String in original: root.set(property, original[property])
	await _settle()
	print("AFTER YOU BACK BUTTON FIT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
