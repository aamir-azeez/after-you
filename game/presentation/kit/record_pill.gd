extends PanelContainer
## The small pill that names the record playing: a black disc with a peach
## label, the record's name and three little bars. The one component Home and the
## Wardrobe's header both use (owner board "Records for the Wardrobe"). It shows
## only while the Soundscape's music is a record (services/soundscape.gd
## record_playing: the chosen record on Home or in menus, or a preview), follows
## its record_changed, and goes quiet with the music. It takes no input.
const PlayerCopy = preload("res://presentation/player_copy.gd")
const ShopKit = preload("res://presentation/kit/shop_kit.gd")
const ThemeRules = preload("res://presentation/control_theme.gd")
const Records = preload("res://services/records.gd")

const FILL := Color("0f302c")
const EDGE := Color("2c5a52")
const PEACH := Color("f4c38d")

var _soundscape: Node
var _label: Label

func _init(soundscape: Node = null) -> void:
	name = "RecordPill"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_soundscape = soundscape
	add_theme_stylebox_override("panel", ThemeRules.padded(ThemeRules.rounded(FILL, 18, EDGE), 12, 6))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	var disc := Disc.new()
	disc.custom_minimum_size = Vector2(16, 16)
	disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(disc)
	_label = ShopKit.text("", 16, ShopKit.CREAM, ShopKit.bold_font())
	_label.name = "RecordPillName"
	row.add_child(_label)
	var bars := Bars.new()
	bars.custom_minimum_size = Vector2(14, 14)
	bars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bars)
	if is_instance_valid(soundscape) and soundscape.has_signal("record_changed"): soundscape.record_changed.connect(refresh)
	refresh()

## Shows the name of the record sounding now, or hides.
func refresh() -> void:
	var title := Records.name_of_music(str(_soundscape.record_playing())) if is_instance_valid(_soundscape) and _soundscape.has_method("record_playing") else ""
	_label.text = title
	visible = not title.is_empty()
	accessibility_name = PlayerCopy.RECORD_PILL % title if not title.is_empty() else ""

class Disc extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var middle := size * 0.5
		draw_circle(middle, minf(size.x, size.y) * 0.5, Color("1b1722"))
		draw_circle(middle, minf(size.x, size.y) * 0.17, PEACH)

class Bars extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var width := size.x / 5.0
		for index: int in 3:
			var height: float = size.y * [0.55, 1.0, 0.75][index]
			draw_rect(Rect2(Vector2(width * (index * 2.0 + 0.5), size.y - height), Vector2(width, height)), Color("f3efdf"))
