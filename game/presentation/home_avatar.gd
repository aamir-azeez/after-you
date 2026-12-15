extends Control
## The player's own pip beside the Home title: a round picture of the pip
## (kit/pip_avatar.gd, still, the player's own look) inside a level ring with the
## level number. The ring and number stay hidden until there is a level
## (set_level); until then the picture stands alone. A tap emits `pressed`; the
## profile page, when it exists, connects there.
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const OwnLook = preload("res://services/own_look.gd")
const PipStage = preload("res://presentation/kit/pip_stage.gd")

signal pressed

## Home's size steps (home_menu.gd DENSITIES); the avatar is drawn in fractions of its diameter, as on the
## owner-approved board (profile-concepts-1213 v3-board-2-home): a ring 9% thick, the picture 78% wide, a
## round level badge at the bottom right.
const DIAMETER := 96.0
const RING_CENTER := 0.455
const RING_WIDTH := 0.09
const PICTURE := 0.78
const BADGE_H := 0.27
const BADGE_MIN_W := 0.3125
const BADGE_PAD := 0.073
const BADGE_EDGE := 0.02
const BADGE_FONT := 0.177
## The track is the ring's mint, dim; the badge border is the page's deep teal.
const TRACK_ALPHA := 0.22
const BADGE_BORDER := Color("123a3d")
## The still pip was fitted to a 46 px picture; it scales with the picture.
const PIP_SIZE := Vector2(44, 62)
const PIP_FIT := 46.0

## The player's level (0 while there is none) and how far toward the next one (0 to 1).
var level := 0
var progress := 0.0
var _pip: PipAvatar
var _clip: Panel
var _badge: Control
var _store: RefCounted = null
var _server := ""
var _owner := ""
var _live := false
var _diameter := DIAMETER
## The font of the level number; the theme default until the menu gives it the heading font.
var font: Font = null

func _init() -> void:
	name = "HomeAvatar"
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	# A round mask: the panel's rounded fill clips the pip to the circle.
	_clip = Panel.new()
	_clip.name = "HomeAvatarClip"
	_clip.clip_contents = true
	_clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_pip = PipAvatar.new(true, PipAvatar.PEACH, PIP_SIZE, true, true)
	_pip.name = "HomeAvatarPip"
	# The board's framing for every outfit: a hat, leaf or back item never pulls the camera back and shrinks the pip.
	_pip.fixed_fov = PipStage.FOV
	_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_pip)
	# The level badge is its own layer above the picture, so the pip never covers it.
	_badge = Control.new()
	_badge.name = "HomeAvatarBadge"
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.draw.connect(_draw_badge)
	add_child(_badge)
	set_diameter(DIAMETER)

func diameter() -> float:
	return _diameter

## Sizes the whole avatar (ring, picture and badge follow) to `value` pixels across.
func set_diameter(value: float) -> void:
	_diameter = value
	custom_minimum_size = Vector2(value, value)
	size = Vector2(value, value)
	var picture := value * PICTURE
	var mask := StyleBoxFlat.new()
	mask.bg_color = UiTokens.SECONDARY
	mask.set_corner_radius_all(ceili(picture * 0.5))
	_clip.add_theme_stylebox_override("panel", mask)
	_clip.size = Vector2(picture, picture)
	_clip.position = Vector2(value, value) * 0.5 - _clip.size * 0.5
	_badge.size = Vector2(value, value)
	var fit := picture / PIP_FIT
	_pip.size = PIP_SIZE * fit
	_pip.position = Vector2((picture - _pip.size.x) * 0.5, fit)
	queue_redraw()
	_badge.queue_redraw()

## Shows `new_level` (0 hides the ring and number) and the fill toward the next.
func set_level(new_level: int, new_progress: float = 0.0) -> void:
	level = maxi(new_level, 0)
	progress = clampf(new_progress, 0.0, 1.0)
	queue_redraw()
	_badge.queue_redraw()

## The level the shared store (services/player_level.gd) keeps for this player, and it follows that store's changes
## until the avatar is freed. The ring stays hidden offline (`live` false), while the server counts no levels for
## them, and at level 0.
func show_from(store: RefCounted, server: String, owner: String, live: bool) -> void:
	if _store != store:
		if _store != null and _store.changed.is_connected(_on_store_changed): _store.changed.disconnect(_on_store_changed)
		_store = store
		if not _store.changed.is_connected(_on_store_changed): _store.changed.connect(_on_store_changed)
	_server = server
	_owner = owner
	_live = live
	var told: Dictionary = store.progress(server, owner) if live else {}
	if not told.is_empty() and int(told.level) >= 1:
		var need := int(told.need)
		var fill := float(told.have) / float(need) if need > 0 else 1.0
		set_level(int(told.level), fill)
		store.remember(server, owner, int(told.level), fill)
		return
	# Before any read has landed (just launched) the last level shown stands in, from the save.
	var last: Dictionary = store.last_known(server, owner) if not store.has_scope(server, owner) else {}
	if not last.is_empty():
		set_level(int(last.level), float(last.progress))
		return
	set_level(0)

func _on_store_changed(server: String, owner: String) -> void:
	if server == _server and owner == _owner: show_from(_store, _server, _owner, _live)

## Whether the ring and number show.
func ring_visible() -> bool:
	return level > 0

## Dresses the pip in what the player wears now.
func refresh() -> void:
	_pip.wear(OwnLook.outfit())

func _gui_input(event: InputEvent) -> void:
	var tap: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var touch: bool = event is InputEventScreenTouch and event.pressed
	if tap or touch: pressed.emit()

## The badge's text: the level while the ring shows, empty otherwise.
func badge_text() -> String:
	return str(level) if ring_visible() else ""

func _draw() -> void:
	if not ring_visible(): return
	var d := _diameter
	var middle := Vector2(d, d) * 0.5
	var radius := d * RING_CENTER
	var width := d * RING_WIDTH
	var steps := 96
	draw_arc(middle, radius, 0.0, TAU, steps, Color(UiTokens.MINT, TRACK_ALPHA), width, true)
	if progress > 0.0:
		var start := -PI * 0.5
		var end := start + TAU * progress
		draw_arc(middle, radius, start, end, maxi(int(steps * progress), 3), UiTokens.MINT, width, true)
		# Round ends, as the board's ring has.
		for angle: float in [start, end]: draw_circle(middle + Vector2.from_angle(angle) * radius, width * 0.5, UiTokens.MINT)

func _draw_badge() -> void:
	if not ring_visible(): return
	var d := _diameter
	var f: Font = font if font != null else get_theme_default_font()
	var size := maxi(roundi(d * BADGE_FONT), 8)
	var text := str(level)
	var text_w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var h := d * BADGE_H
	var w := maxf(d * BADGE_MIN_W, text_w + 2.0 * d * BADGE_PAD)
	# Bottom right, a little over the ring's edge: the board's right -8%, bottom -4%.
	var box := Rect2(Vector2(d * 1.083 - w, d * 1.042 - h), Vector2(w, h))
	var edge := maxf(d * BADGE_EDGE, 1.0)
	var round_box := StyleBoxFlat.new()
	round_box.bg_color = UiTokens.CREAM
	round_box.border_color = BADGE_BORDER
	round_box.set_border_width_all(ceili(edge))
	round_box.set_corner_radius_all(ceili(h * 0.5))
	round_box.anti_aliasing = true
	_badge.draw_style_box(round_box, box)
	var baseline := box.get_center().y + (f.get_ascent(size) - f.get_descent(size)) * 0.5
	_badge.draw_string(f, Vector2(box.get_center().x - text_w * 0.5, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, UiTokens.INK)
