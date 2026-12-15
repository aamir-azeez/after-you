extends "res://presentation/kit/spirit_preview.gd"
## One pip, wherever a little pip appears on a screen. Two modes:
## - live (the default): the real SpiritVisual in its own small view, idling at
##   the idle card rate, turned by a drag (kit/spirit_preview.gd);
## - still: a texture of the pip at rest from the one shared offscreen renderer
##   (kit/pip_snapshots.gd). No view of its own and no processing, so a list
##   may show many; matching pips share one render. It takes no input.
##   With `animate_moving` (the Wardrobe's item cards), a still pip whose
##   outfit moves on its own (Outfit.moving: the Orchard skin's petals) is
##   drawn live instead, still taking no input, unless Reduce motion is on;
##   like any live pip it draws at the idle card rate and only while on screen.
##   Every other still pip stays a picture.
## With `own`, it is the player's own pip: its colour and outfit come from
## services/own_look.gd when it enters the tree.
const Snapshots = preload("res://presentation/kit/pip_snapshots.gd")
const OwnLook = preload("res://services/own_look.gd")
const Outfit = preload("res://services/outfit.gd")

## An item card's pip (the Wardrobe's card, the overview's Outfit card, the sheets, the Pollen result card) that wears only an
## ability pack rests turned to show the pack on its back, a three-quarter back view. Pips of players stay front.
const BACK_YAW := PI - REST_YAW

## Set by an item card's pip (see BACK_YAW); every other pip keeps its front view.
var item_card := false
## Drawn as a still texture instead of live.
var still := false
## The player's own pip (services/own_look.gd).
var own := false
## The face it rests in (Stage.CELEBRATE for a win); set before it enters the tree.
var face: StringName = Stage.REST_FACE
## A still pip wearing an item that moves on its own is drawn live (set before
## it enters the tree).
var animate_moving := false
## Still, but drawn live because its outfit moves.
var _live_still := false
## The snapshot key this pip shows or waits for (still mode).
var _wanted := ""
var _still_drawn := Vector2i.ZERO

func _init(reduced: bool = false, color: Color = PEACH, size_at_least: Vector2 = MIN_SIZE, still_view: bool = false, own_pip: bool = false) -> void:
	super(reduced, color, size_at_least)
	name = "PipAvatar"
	still = still_view
	own = own_pip
	if still: mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	if own:
		_color = OwnLook.color()
		outfit = OwnLook.outfit()
	if face != Stage.REST_FACE: show_face(face)
	_live_still = still and animate_moving and not _reduced and Outfit.moving(Outfit.from(outfit))
	if not still or _live_still:
		super()
		return
	set_process(false)
	resized.connect(_fit_view)
	_show_still()

## Whether it draws a live view (live mode, or a still pip whose outfit moves).
func live() -> bool:
	return not still or _live_still

## Dresses the pip in `worn` (services/outfit.gd).
func wear(worn: Dictionary) -> void:
	if live():
		super(worn)
		return
	outfit = worn.duplicate()
	if is_inside_tree(): _show_still()

func set_reduced(reduced: bool) -> void:
	if not live():
		_reduced = reduced
		return
	super(reduced)

func _gui_input(event: InputEvent) -> void:
	if still: return
	super(event)

func _process(delta: float) -> void:
	if not live():
		set_process(false)
		return
	super(delta)

## The size the still texture is drawn at, in pixels.
func still_size() -> Vector2i:
	return view_size()

func _fit_view() -> void:
	if live():
		super()
	elif is_inside_tree() and still_size() != _still_drawn:
		_show_still()

func _show_still() -> void:
	_still_drawn = still_size()
	var yaw := BACK_YAW if item_card and Outfit.back_only(outfit) else rest_yaw
	_wanted = Snapshots.key(_color, outfit, still_size(), yaw, place, face, fixed_fov)
	var cached := Snapshots.request(_color, outfit, still_size(), yaw, _on_still, place, face, fixed_fov)
	if cached != null: texture = cached

func _on_still(key: String, drawn_texture: Texture2D) -> void:
	if key == _wanted: texture = drawn_texture
