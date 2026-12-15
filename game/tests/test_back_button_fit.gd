extends SceneTree
## The shared Back (ControlTheme.danger with the arrow) always shows its arrow inside the pill with its label beside
## it, on the owner's test window (1311x697), 1280x720 and a narrow 16:9 phone, and never stays wide after it was
## once wider: its margins never follow its width (they would raise its minimum size and keep it from shrinking).
## Synthetic data only.
const DuelsScreen = preload("res://presentation/duels/duels_screen.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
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
	for i in range(4): await process_frame

## The arrow, the gap and the label all sit inside the button's content box, in that order.
func _fits(back: Button, context: String) -> void:
	var style := back.get_theme_stylebox("normal")
	var room := back.size.x - style.content_margin_left - style.content_margin_right
	var font := back.get_theme_font("font")
	var label := font.get_string_size(back.text, HORIZONTAL_ALIGNMENT_LEFT, -1, back.get_theme_font_size("font_size")).x
	var needed := minf(float(BACK_ICON.get_width()), float(back.get_theme_constant("icon_max_width"))) + float(back.get_theme_constant("h_separation")) + label
	_check(back.icon == BACK_ICON and back.icon_alignment == HORIZONTAL_ALIGNMENT_LEFT, "%s: the arrow sits at the left padding" % context)
	_check(style.content_margin_left >= 0.0 and style.content_margin_left == style.content_margin_right and style.content_margin_left <= 24.0, "%s: fixed equal margins (%s, %s)" % [context, style.content_margin_left, style.content_margin_right])
	_check(room >= needed - 0.5, "%s: the arrow and the label have room inside the pill (%.1f of %.1f)" % [context, room, needed])
	_check(back.size.x <= 140.0, "%s: the pill is its own width, %.0f" % [context, back.size.x])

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
			_fits(back, "%s, Duels Back" % size)
			# Wider for a moment (a long label, a wide cell), then as it was: the pill follows, never stays wide.
			back.custom_minimum_size.x = 320
			await _settle()
			back.custom_minimum_size.x = 132
			await _settle()
			_fits(back, "%s, Duels Back after being wide" % size)
			_check(back.size.x == 132.0, "%s: Back went back to 132 wide, not %.0f" % [size, back.size.x])
		screen.close()
		await _settle()
	# Any labelled Back in any row: the same through the shared style.
	var row := HBoxContainer.new()
	root.add_child(row)
	var other := Button.new()
	other.text = "Back to account"
	ThemeRules.danger(other, BACK_ICON)
	row.add_child(other)
	await _settle()
	var narrow := other.size.x
	other.custom_minimum_size.x = 400
	await _settle()
	other.custom_minimum_size.x = 0
	await _settle()
	_check(is_equal_approx(other.size.x, narrow), "a labelled Back shrinks back to %.0f after being wide (%.0f)" % [narrow, other.size.x])
	row.queue_free()
	await _settle()
	for property: String in original: root.set(property, original[property])
	await _settle()
	print("AFTER YOU BACK BUTTON FIT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
