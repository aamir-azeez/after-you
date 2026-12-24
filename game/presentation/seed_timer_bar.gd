extends Range
const UiTokens = preload("res://presentation/ui_tokens.gd")
const InkMesh = preload("res://presentation/kit/ink_mesh.gd")
## The one turn timer every chapter HUD shows: the remaining seconds above a
## rounded track, where the icon's seed rides the edge of the gold fill toward
## a small sprout at the end of the turn. `value` is the elapsed time and
## `max_value` the turn length, both in seconds, as on the old ProgressBar.
##
## Cheap by design: the seed is one cached 2D texture from assets/ui/seed.svg,
## the dotted road is one mesh (kit/ink_mesh.gd), the styles are built once, nothing runs per frame, and the bar redraws only
## when its value, range or size changes.
const SEED_TEXTURE: Texture2D = preload("res://assets/ui/seed.svg")
const TITLE_FONT: Font = preload("res://assets/fonts/fredoka.ttf")
const CREAM := UiTokens.CREAM
const TRACK := Color("35584f")
const TRACK_EDGE := Color("54766a")
const GOLD := Color("f1c48a")
const GOLD_LIGHT := Color("ffe1a0")
const LEAF := Color("a2bd81")
const PATH_DOT := Color(0.81, 0.80, 0.78, 0.38)
const SHADOW := Color(0.04, 0.09, 0.13, 0.42)
const LABEL_HEIGHT := 40.0
const TRACK_HEIGHT := 12.0
const TRACK_CENTRE := 52.0
const SEED_SIZE := Vector2(25.5, 30.0)
## Where the seed body's centre sits inside seed.svg, as a fraction of its size.
const SEED_BODY := Vector2(0.42, 0.615)
const SEED_BODY_HALF_WIDTH := 0.4
const DOT_SPACING := 13.0
const ROCKS_PER_TURN := 6.0
const ROCK_ANGLE := 0.12
const MIN_SIZE := Vector2(160.0, 66.0)

static var _styles: Dictionary = {}
static var _number_font: FontVariation

## The remaining seconds, readable over any world.
var label: Label
## Reduced motion keeps the seed upright instead of rocking as it rolls.
var reduced_motion := false:
	set(value):
		if reduced_motion == value: return
		reduced_motion = value
		queue_redraw()
## Counts real redraws, so tests can prove unchanged values cost nothing.
var draw_count := 0
## The road's dots, all of them from the far end (_road_pen), and the mesh of
## those still ahead (_road), rebuilt only when a dot is passed or the track
## changes length.
var _road_pen: RefCounted
var _road_high := -1.0
var _road_dots := 0
var _road_all := 0
var _road: ArrayMesh
## A ghost race's mark (race-picker board 5C): where the raced run finished
## this turn, as a fraction of it (-1 for none), and the small still pip above
## the track there (presentation/race_ghost_view.gd gives both). Beat the mark
## and you beat that turn. Drawn with the bar; nothing per frame.
var race_ratio := -1.0
var _race_pip: Control
const MARK_TICK := Color(0.93, 0.93, 0.86, 0.55)
const MARK_GAP := 3.0
## Open turns: where the friend's replay ends in this turn, as a fraction of
## it (-1 for none), in the friend's pip colour: a small notch pointing up at
## the track from below, so it never meets the ghost race's tick and pip
## above. Hollow while the replay plays, filled once it has ended.
var replay_ratio := -1.0
var replay_color := Color.WHITE
var replay_passed := false
const NOTCH_GAP := 1.0
const NOTCH_SIZE := Vector2(9.0, 6.5)

func _init() -> void:
	step = 0.01
	max_value = 20.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = MIN_SIZE
	set_process(false)
	label = Label.new()
	label.name = "Remaining"
	label.text = "20.0"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _font())
	label.add_theme_font_size_override("font_size", 25)
	label.add_theme_color_override("font_color", CREAM)
	# A dark outline and halo keep the number readable over pale walls and grass.
	label.add_theme_color_override("font_outline_color", Color("101f31"))
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_shadow_color", Color(0.04, 0.09, 0.13, 0.62))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", 12)
	add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.offset_bottom = LABEL_HEIGHT
	changed.connect(queue_redraw)
	value_changed.connect(_value_redraw)

## Seconds above the last ten count down whole; tenths show only near the end.
const TENTHS_BELOW := 10.0

## Shows a turn of `duration` seconds with `remaining` seconds left.
func set_remaining(remaining: float, duration: float) -> void:
	max_value = duration
	value = clampf(duration - remaining, 0.0, duration)
	var text := format_remaining(remaining)
	if label.text != text: label.text = text

## The number above the track: "37" while more than ten seconds remain, then "9.8".
static func format_remaining(remaining: float) -> String:
	var left := maxf(0.0, remaining)
	return "%d" % ceili(left) if left > TENTHS_BELOW else "%.1f" % left

## Shows the raced run's finish at `ratio` of the turn, with `pip` standing over it.
func set_race_mark(ratio: float, pip: Control) -> void:
	clear_race_mark()
	race_ratio = clampf(ratio, 0.0, 1.0)
	_race_pip = pip
	pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pip)
	_place_race_pip()
	queue_redraw()

func clear_race_mark() -> void:
	if is_instance_valid(_race_pip): _race_pip.queue_free()
	_race_pip = null
	if race_ratio < 0.0: return
	race_ratio = -1.0
	queue_redraw()

## Shows the friend's replay ending at `ratio` of the turn in `color`;
## `passed` once it has. Unchanged values redraw nothing.
func set_replay_mark(ratio: float, color: Color, passed: bool) -> void:
	var at := clampf(ratio, 0.0, 1.0)
	if is_equal_approx(at, replay_ratio) and color == replay_color and passed == replay_passed: return
	replay_ratio = at
	replay_color = color
	replay_passed = passed
	queue_redraw()

func clear_replay_mark() -> void:
	if replay_ratio < 0.0: return
	replay_ratio = -1.0
	replay_passed = false
	queue_redraw()

## The notch's box under the track (empty when there is none).
func replay_mark_rect() -> Rect2:
	if replay_ratio < 0.0: return Rect2()
	var top := TRACK_CENTRE + TRACK_HEIGHT * 0.5 + NOTCH_GAP
	return Rect2(track_x(replay_ratio) - NOTCH_SIZE.x * 0.5, top, NOTCH_SIZE.x, NOTCH_SIZE.y)

## The ghost race's tick and its pip, for keeping clear of them (none: empty).
func race_mark_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if race_ratio < 0.0: return rects
	var x := track_x(race_ratio)
	rects.append(Rect2(x - 1.0, TRACK_CENTRE - TRACK_HEIGHT * 0.5 - MARK_GAP, 2.0, TRACK_HEIGHT + MARK_GAP))
	if is_instance_valid(_race_pip): rects.append(Rect2(_race_pip.position, _race_pip.size))
	return rects

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED: _place_race_pip()

## Where on the track a fraction of the turn sits (the seed's own path).
func track_x(ratio: float) -> float:
	var seed_half := SEED_SIZE.x * SEED_BODY_HALF_WIDTH
	return lerpf(seed_half, maxf(seed_half, size.x - seed_half), clampf(ratio, 0.0, 1.0))

## The pip stands over its tick, stepping aside from the seconds number when the two would meet.
func _place_race_pip() -> void:
	if not is_instance_valid(_race_pip) or race_ratio < 0.0: return
	var pip_size := _race_pip.custom_minimum_size
	_race_pip.size = pip_size
	var x := track_x(race_ratio) - pip_size.x * 0.5
	var number := label.get_minimum_size().x * 0.5 + 4.0
	var middle := size.x * 0.5
	if x + pip_size.x > middle - number and x < middle + number:
		x = middle + number if track_x(race_ratio) >= middle else middle - number - pip_size.x
	_race_pip.position = Vector2(x, TRACK_CENTRE - TRACK_HEIGHT * 0.5 - MARK_GAP - pip_size.y)

func ratio_elapsed() -> float:
	var span := max_value - min_value
	return clampf((value - min_value) / span, 0.0, 1.0) if span > 0.0 else 0.0

func _value_redraw(_value: float) -> void:
	queue_redraw()

func _draw() -> void:
	draw_count += 1
	var track := Rect2(0.0, TRACK_CENTRE - TRACK_HEIGHT * 0.5, size.x, TRACK_HEIGHT)
	# The body is narrower than the texture; keep it, not the leaf, on the track.
	var seed_half := SEED_SIZE.x * SEED_BODY_HALF_WIDTH
	var low := track.position.x + seed_half
	var high := track.end.x - seed_half
	var edge := lerpf(low, maxf(low, high), ratio_elapsed())
	draw_style_box(_style("track"), track)
	# The road still ahead is the icon's dotted throw path.
	_draw_road(high, edge + seed_half + 4.0)
	_draw_sprout(Vector2(track.end.x - 8.0, track.position.y + 1.0))
	if race_ratio >= 0.0:
		var mark_x := track_x(race_ratio)
		draw_line(Vector2(mark_x, track.position.y - MARK_GAP), Vector2(mark_x, track.end.y), MARK_TICK, 1.5, true)
	if replay_ratio >= 0.0: _draw_replay_notch()
	# Before the first tick the seed alone marks the start; no gold peeks behind it.
	if edge > low + 0.5:
		draw_style_box(_style("fill"), Rect2(track.position, Vector2(maxf(TRACK_HEIGHT, edge - track.position.x), TRACK_HEIGHT)))
	if edge - track.position.x > 10.0 and edge > low + 0.5:
		draw_style_box(_style("shine"), Rect2(track.position.x + 4.0, track.position.y + 2.0, edge - track.position.x - 6.0, 3.0))
	var angle := 0.0 if reduced_motion else sin(ratio_elapsed() * TAU * ROCKS_PER_TURN) * ROCK_ANGLE
	var body := Rect2(-SEED_SIZE * SEED_BODY, SEED_SIZE)
	draw_set_transform(Vector2(edge, TRACK_CENTRE + 2.0), angle)
	draw_texture_rect(SEED_TEXTURE, body, false, SHADOW)
	draw_set_transform(Vector2(edge, TRACK_CENTRE), angle)
	draw_texture_rect(SEED_TEXTURE, body, false)
	draw_set_transform(Vector2.ZERO)

## A dot every DOT_SPACING from `high` back to `stop`.
func _draw_road(high: float, stop: float) -> void:
	var dots := maxi(0, ceili((high - stop) / DOT_SPACING))
	if dots == 0: return
	if high != _road_high:
		_road_high = high
		_road_dots = 0
		_road_pen = InkMesh.new()
		# Every dot the track holds, so passing one only cuts the end off.
		_road_all = maxi(dots, ceili(high / DOT_SPACING))
		for index: int in range(_road_all): _road_pen.draw_circle(Vector2(high - index * DOT_SPACING, TRACK_CENTRE), 1.6, PATH_DOT, true, -1.0, true)
	if dots != _road_dots:
		_road_dots = dots
		@warning_ignore("integer_division")
		var corners: int = _road_pen.points.size() / _road_all
		@warning_ignore("integer_division")
		var indices: int = _road_pen.indices.size() / _road_all
		_road = _road_pen.mesh(corners * dots, indices * dots)
	draw_mesh(_road, null)

func _draw_replay_notch() -> void:
	var box := replay_mark_rect()
	var points := PackedVector2Array([Vector2(box.get_center().x, box.position.y), Vector2(box.end.x, box.end.y), Vector2(box.position.x, box.end.y)])
	draw_colored_polygon(points, replay_color if replay_passed else TRACK)
	points.append(points[0])
	draw_polyline(points, replay_color, 1.5, true)

## A two-leaf sprout standing on the end of the track, where the turn ends.
func _draw_sprout(base: Vector2) -> void:
	draw_line(base, base + Vector2(0.0, -6.0), LEAF, 1.6, true)
	for side: float in [-1.0, 1.0]:
		# Each leaf opens up and out from the stem tip, like the icon's sprouts.
		draw_set_transform(base + Vector2(side * 3.2, -8.2), -side * 0.62, Vector2(1.0, 0.52))
		draw_circle(Vector2.ZERO, 3.8, LEAF, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)

static func _font() -> Font:
	if _number_font == null:
		_number_font = FontVariation.new()
		_number_font.base_font = TITLE_FONT
		_number_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600.0}
		# Even-width figures keep the number from shifting as it counts down.
		_number_font.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	return _number_font

static func _style(key: String) -> StyleBoxFlat:
	if _styles.is_empty():
		var track := StyleBoxFlat.new()
		track.bg_color = TRACK
		track.set_corner_radius_all(int(TRACK_HEIGHT * 0.5))
		track.set_border_width_all(1)
		track.border_color = TRACK_EDGE
		track.shadow_color = SHADOW
		track.shadow_size = 3
		track.shadow_offset = Vector2(0.0, 1.0)
		track.anti_aliasing = true
		var fill := StyleBoxFlat.new()
		fill.bg_color = GOLD
		fill.set_corner_radius_all(int(TRACK_HEIGHT * 0.5))
		fill.anti_aliasing = true
		var shine := StyleBoxFlat.new()
		shine.bg_color = Color(GOLD_LIGHT, 0.7)
		shine.set_corner_radius_all(2)
		shine.anti_aliasing = true
		_styles = {"track": track, "fill": fill, "shine": shine}
	return _styles[key]
