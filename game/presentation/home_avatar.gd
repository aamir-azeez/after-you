extends Control
## The player's own pip beside the Home title: a round picture of the pip
## (kit/pip_avatar.gd, still, the player's own look) inside a level ring with the
## level number. The ring and number stay hidden until there is a level
## (set_level); until then the picture stands alone. A tap emits `pressed`; the
## profile page, when it exists, connects there.
const UiTokens = preload("res://presentation/ui_tokens.gd")
const PipAvatar = preload("res://presentation/kit/pip_avatar.gd")
const OwnLook = preload("res://services/own_look.gd")

signal pressed

const DIAMETER := 52.0
const RING := 3.0
## The still pip is taller than the circle; its head sits in the circle.
const PIP_SIZE := Vector2(44, 62)
const BADGE := 18.0

## The player's level (0 while there is none) and how far toward the next one (0 to 1).
var level := 0
var progress := 0.0
var _pip: PipAvatar
var _clip: Panel
var _store: RefCounted = null
var _server := ""
var _owner := ""
var _live := false

func _init() -> void:
	name = "HomeAvatar"
	custom_minimum_size = Vector2(DIAMETER, DIAMETER)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	# A round mask: the panel's rounded fill clips the pip to the circle.
	_clip = Panel.new()
	_clip.name = "HomeAvatarClip"
	_clip.clip_contents = true
	_clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var mask := StyleBoxFlat.new()
	mask.bg_color = UiTokens.SECONDARY
	mask.set_corner_radius_all(int(DIAMETER * 0.5))
	_clip.add_theme_stylebox_override("panel", mask)
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_clip.position = Vector2(RING, RING)
	_clip.size = Vector2(DIAMETER - 2.0 * RING, DIAMETER - 2.0 * RING)
	_pip = PipAvatar.new(true, PipAvatar.PEACH, PIP_SIZE, true, true)
	_pip.name = "HomeAvatarPip"
	_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clip.add_child(_pip)
	_pip.position = Vector2((_clip.size.x - PIP_SIZE.x) * 0.5, 1.0)
	_pip.size = PIP_SIZE

## Shows `new_level` (0 hides the ring and number) and the fill toward the next.
func set_level(new_level: int, new_progress: float = 0.0) -> void:
	level = maxi(new_level, 0)
	progress = clampf(new_progress, 0.0, 1.0)
	queue_redraw()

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
	if told.is_empty() or int(told.level) < 1:
		set_level(0)
		return
	var need := int(told.need)
	set_level(int(told.level), float(told.have) / float(need) if need > 0 else 1.0)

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

func _draw() -> void:
	var middle := Vector2(DIAMETER, DIAMETER) * 0.5
	draw_circle(middle, DIAMETER * 0.5 - RING * 0.5, UiTokens.SECONDARY)
	if not ring_visible(): return
	draw_arc(middle, DIAMETER * 0.5 - RING * 0.5, 0.0, TAU, 48, UiTokens.PANEL_EDGE, RING, true)
	if progress > 0.0: draw_arc(middle, DIAMETER * 0.5 - RING * 0.5, -PI * 0.5, -PI * 0.5 + TAU * progress, 48, UiTokens.MINT, RING, true)
	var badge := Vector2(DIAMETER - BADGE * 0.5, DIAMETER - BADGE * 0.5)
	draw_circle(badge, BADGE * 0.5, UiTokens.CREAM)
	var font := get_theme_default_font()
	var text := str(level)
	var size := 11
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, badge + Vector2(-width * 0.5, size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, UiTokens.INK)
