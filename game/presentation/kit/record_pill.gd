extends PanelContainer
## The small pill that names the record playing: a black disc with a peach
## label, the record's name and three little bars. The one component Home and the
## Wardrobe's header both use (owner board "Records for the Wardrobe"). It shows
## only while the Soundscape's music is a record (services/soundscape.gd
## record_playing: the chosen record on Home or in menus, or a preview), follows
## its record_changed, and goes quiet with the music. It takes no input.
## Between plays the chip stays: the disc stops with its tonearm lifted and the
## bars rest; while music sounds the disc turns slowly with the arm down and the
## bars bounce (Soundscape.music_sounding). Drawn in the chip only, IDLE_FPS
## times a second while visible, still under Reduce motion.
## With `record` (a record's id) it names that record with the disc at rest instead,
## following no Soundscape (a friend's profile: their record, not what this phone plays).
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const Records = preload("res://services/records.gd")
const Catalog = preload("res://services/cosmetic_catalog.gd")

const FILL := Color("0f302c")
const EDGE := Color("2c5a52")
const PEACH := Color("f4c38d")

var _soundscape: Node
var _label: Label
var _disc: Disc
var _bars: Bars
var _reduced := false
var _since := 0.0
var _record := ""

const IDLE_FPS := 10.0

func _init(soundscape: Node = null, reduced: bool = false, record: String = "") -> void:
	name = "RecordPill"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_soundscape = soundscape
	_reduced = reduced
	_record = record
	add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(FILL, 18, EDGE), 12, 6))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	_disc = Disc.new()
	_disc.custom_minimum_size = Vector2(24, 18)
	_disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_disc)
	_label = ShopKit.text("", 16, ShopKit.CREAM, ShopKit.bold_font())
	_label.name = "RecordPillName"
	row.add_child(_label)
	_bars = Bars.new()
	_bars.custom_minimum_size = Vector2(14, 14)
	_bars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_bars)
	if _record.is_empty() and is_instance_valid(soundscape) and soundscape.has_signal("record_changed"): soundscape.record_changed.connect(refresh)
	refresh()

## Shows the name of the record sounding now, or hides.
func refresh() -> void:
	var title := Catalog.display_name(_record) if not _record.is_empty() else (Records.name_of_music(str(_soundscape.record_playing())) if is_instance_valid(_soundscape) and _soundscape.has_method("record_playing") else "")
	_label.text = title
	visible = not title.is_empty()
	var on := _sounding()
	_disc.rest(on)
	_bars.rest(on)
	accessibility_name = PlayerCopy.RECORD_PILL % title if not title.is_empty() else ""

func _sounding() -> bool:
	return _record.is_empty() and is_instance_valid(_soundscape) and _soundscape.has_method("music_sounding") and _soundscape.music_sounding()

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_READY: set_process(is_visible_in_tree() and not _reduced)

## Moves the disc, tonearm and bars IDLE_FPS times a second while the chip shows.
func _process(delta: float) -> void:
	_since += delta
	if _since < 1.0 / IDLE_FPS: return
	var step := _since
	_since = 0.0
	var on := _sounding()
	_disc.advance(step, on)
	_bars.advance(step, on)

class Disc extends Control:
	const SPIN := 0.3
	const LIFT := 0.9
	const PIVOT := Vector2(21.0, 2.5)
	const NEEDLE := Vector2(-6.0, 5.0)
	var _angle := 0.0
	var _speed := 0.0
	var _arm := 0.0
	var _is_on := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	## A still pose (Reduce motion, or the first draw): arm down while sounding, lifted otherwise.
	func rest(on: bool) -> void:
		_arm = 1.0 if on else 0.0
		_is_on = on
		queue_redraw()
	## The turn slows to a stop and the arm swings off in a rest, and back in when music starts.
	func advance(step: float, on: bool) -> void:
		_speed = move_toward(_speed, 1.0 if on else 0.0, step * 1.5)
		_arm = move_toward(_arm, 1.0 if on else 0.0, step * 2.0)
		_angle = fmod(_angle + _speed * SPIN * TAU * step, TAU)
		queue_redraw()
	func _draw() -> void:
		var radius := minf(size.y, size.x) * 0.5
		var middle := Vector2(radius, size.y * 0.5)
		draw_circle(middle, radius, Color("1b1722"))
		# Light groove streaks and a highlight that turn with the disc, so the turning reads.
		draw_arc(middle, radius * 0.8, _angle + 0.4, _angle + 1.6, 8, Color(1, 1, 1, 0.28), 1.0)
		draw_arc(middle, radius * 0.6, _angle + 3.5, _angle + 4.7, 8, Color(1, 1, 1, 0.22), 1.0)
		draw_arc(middle, radius * 0.8, _angle + 3.6, _angle + 4.0, 4, Color(1, 1, 1, 0.6), 1.5)
		draw_circle(middle, radius * 0.34, PEACH)
		draw_circle(middle + Vector2.from_angle(_angle) * radius * 0.17, radius * 0.07, Color("1b1722"))
		# The tonearm: rests on the disc while sounding, swings up and off in a gap.
		var arm := NEEDLE.rotated(LIFT * (1.0 - _arm))
		var tip := PIVOT + arm
		draw_line(PIVOT, tip, Color("f3efdf"), 1.5)
		draw_circle(tip, 1.4, PEACH)
		draw_circle(PIVOT, 1.6, Color("f3efdf"))

## Three bars that bounce gently while the pill shows (each its own phase, a
## slow sway), redrawn IDLE_FPS times a second and only while visible; still
## under Reduce motion.
class Bars extends Control:
	const BASE := [0.55, 1.0, 0.75]
	const PHASE := [0.0, 2.1, 4.2]
	const SPEED := 2.6
	const SWAY := 0.3
	var _clock := 0.0
	var _energy := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	## A still pose: bounced out while sounding, resting heights otherwise.
	func rest(on: bool) -> void:
		_energy = 0.0
		queue_redraw()
	## The bounce eases in while music sounds and settles back to the resting heights in a gap.
	func advance(step: float, on: bool) -> void:
		_energy = move_toward(_energy, 1.0 if on else 0.0, step * 2.0)
		if _energy > 0.0: _clock += step
		queue_redraw()
	func _draw() -> void:
		var width := size.x / 5.0
		for index: int in 3:
			var sway: float = sin(_clock * SPEED + PHASE[index]) * SWAY * _energy
			var height: float = size.y * clampf(BASE[index] + sway * (1.0 - BASE[index] * 0.5), 0.25, 1.0)
			draw_rect(Rect2(Vector2(width * (index * 2.0 + 0.5), size.y - height), Vector2(width, height)), Color("f3efdf"))
