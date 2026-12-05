extends RefCounted
## World kit: the swing bridge, a control that is a bridge (a style of the selector and lever slots,
## content/dressing/prop_styles.gd; built by kit/pieces/selector.gd and lever.gd, models/swing_bridge.py).
## A short plank deck stands on a stout post, and a long tiller is fixed to the deck at the post.
## Working the control means pushing the tiller, and the whole bridge swings round the post to
## point at the crossing the chosen value serves. The control and the bridge are one object, so
## nothing joins them: no rope, no rod, no letter marks (cooperative_world skips their pair tags).
##
##   var swing := SwingBridge.build(root, owner_colour, aims)
##   swing.pose(angle)                   # the deck's yaw: where it points, radians about up
##
## `aims` is one yaw per value: the way the deck points at that value, from `aims_of` (the crossings
## the value's gates name) or the default fan. The post stands off the spot so the tiller's grip, in
## its two places, lies either side of the spot (grip_at): the control's spot is where the tiller
## swings through. Presentation only: the snapshot's value alone decides the pose.

const Parts = preload("res://presentation/kit/pieces/parts.gd")
const Models = preload("res://presentation/kit/models.gd")
## The piece style name (a selector and lever slot style).
const STYLE := "swing_bridge"
const MODEL := "res://assets/models/swing_bridge.glb"
## The model's deck length from the post, the tiller's reach to its grip and the deck's width
## (m, models/swing_bridge.py), and the whole piece's scale: a bridge a pip can walk.
const SCALE := 1.3
const REACH := 0.62 * SCALE
const LENGTH := 0.8 * SCALE
const WIDTH := 0.42 * SCALE
## How high the anchor's bubble tail lands over the spot (m), clear of the grip's knob.
const KNOB_TOP := 0.5
## Two values that aim closer than this (radians) are fanned apart instead.
## How far a lever's bridge swings aside when let go (radians).
const ASIDE := -1.9
const MIN_FAN := 0.5
## The fan of a control that names no crossing: each side of straight east (radians).
const FAN := 0.8

var root: Node3D
## Everything that turns, at the post, and the post's own spot (the spot's own frame).
var pivot: Node3D
var _turn: Node3D
var _deck: MeshInstance3D
var _aims: Array = []

## A swing bridge under `parent` (the control's own root): the post's offset from the spot
## follows from `aims`, the tiller's grip passing through the spot.
static func build(parent: Node3D, knob: Color, aims: Array) -> RefCounted:
	var made: RefCounted = load("res://presentation/kit/pieces/swing_bridge.gd").new()
	made._make(parent, knob, aims)
	return made

## The yaw (radians about up) of the deck for each of `values`, in the plane of `at` (cm): toward
## the crossings (`crossings`: {id: rect_cm}) the stage's `gates` name for that value.
## A value no gate names, or two aiming the same way, are fanned across east instead.
static func aims_of(control_id: String, values: Array, gates: Array, crossings: Dictionary, at: Array) -> Array:
	var aims: Array = []
	for value: Variant in values: aims.append(_yaw_to(control_id, str(value), gates, crossings, at))
	return _settled(aims)

## The yaw toward the nearest crossing `gates` name for `id` at `value`, or INF when none.
static func _yaw_to(id: String, value: String, gates: Array, crossings: Dictionary, at: Array) -> float:
	var best := INF
	var yaw := INF
	for gate: Dictionary in gates:
		var rect: Variant = crossings.get(str(gate.get("route_id", "")))
		if rect == null or not _names(gate.get("when", {}), id, value): continue
		var way := Vector2((float(rect[0]) + float(rect[2])) * 0.5 - float(at[0]), (float(rect[1]) + float(rect[3])) * 0.5 - float(at[1]))
		if way.length() < best:
			best = way.length()
			yaw = atan2(-way.y, way.x)
	return yaw

## The default aims of a control that names no crossing: `count` yaws fanned across east.
static func fan(count: int) -> Array:
	var aims: Array = []
	for index in range(maxi(count, 2)): aims.append(lerpf(FAN, -FAN, float(index) / float(maxi(count, 2) - 1)))
	return aims

## The two yaws of a lever (let go, pulled): pulled, toward the crossings its gates name; let go,
## swung aside `ASIDE` radians (negative: the other way round from the tiller's sweep so it lies back over its own bank) (the bridge stowed along its bank). The default fan when no gate names it.
static func lever_aims(lever_id: String, gates: Array, crossings: Dictionary, at: Array) -> Array:
	var pulled := _yaw_to(lever_id, "on", gates, crossings, at)
	return fan(2) if is_inf(pulled) else [pulled + ASIDE, pulled]

## Unwraps `aims` so each follows the one before by less than half a turn, and fans any that
## are missing or too near together.
static func _settled(aims: Array) -> Array:
	var count := aims.size()
	var fixed := count >= 2
	for aim: Variant in aims:
		if is_inf(float(aim)): fixed = false
	var settled: Array = []
	if fixed:
		settled.append(float(aims[0]))
		for index in range(1, count): settled.append(float(settled[index - 1]) + wrapf(float(aims[index]) - float(settled[index - 1]), -PI, PI))
		fixed = absf(float(settled[count - 1]) - float(settled[0])) >= MIN_FAN
	if fixed: return settled
	return fan(count)

## Whether a gate's `when` tree needs control `id` at `value` (or any value of it, when `value` is "").
static func _names(when: Variant, id: String, value: String) -> bool:
	if when is Array: return (when as Array).any(func(part: Variant) -> bool: return _names(part, id, value))
	if not when is Dictionary: return false
	var node: Dictionary = when
	if str(node.get("control_id", "")) == id and str(node.get("value", "")) == value: return true
	# A lever is "on" while it is pulled (a gate's lever_id, second_lever_id).
	if value == "on" and (str(node.get("lever_id", "")) == id or str(node.get("second_lever_id", "")) == id): return true
	for key: String in ["all", "any"]:
		if node.has(key) and _names(node[key], id, value): return true
	return false

## The grip's spot (plane, relative to the post) on the tiller's +z end with the deck at `yaw`.
static func grip_at(yaw: float) -> Vector2:
	return Vector2(sin(yaw), cos(yaw)) * REACH

## Where the post stands from the spot (plane): the grips of the first and last aim lie either
## side of it.
static func post_offset(aims: Array) -> Vector2:
	if aims.is_empty(): return Vector2.ZERO
	return -(grip_at(float(aims[0])) + grip_at(float(aims[aims.size() - 1]))) * 0.5

func _make(parent: Node3D, knob: Color, aims: Array) -> void:
	_aims = aims
	root = parent
	var offset := post_offset(aims)
	pivot = Node3D.new()
	pivot.name = "SwingPivot"
	pivot.position = Vector3(offset.x, 0, offset.y)
	pivot.scale = Vector3.ONE * SCALE
	parent.add_child(pivot)
	var timber := Parts.TIMBER
	var colors := {"timber": timber, "timber_dark": Parts.TIMBER_DARK, "timber_light": Parts.TIMBER_LIGHT, "iron": Parts.IRON, "knob": knob}
	Models.still(MODEL, "swing_post", colors, pivot, false)
	_turn = Node3D.new()
	_turn.name = "SwingTurn"
	pivot.add_child(_turn)
	_deck = Models.moving(MODEL, "swing_deck", colors, _turn, false)
	Models.moving(MODEL, "swing_tiller", colors, _turn, false)

func aims() -> Array:
	return _aims

## The deck and tiller turned to `yaw` (about up, as the deck points along +x at 0).
func pose(yaw: float) -> void:
	_turn.rotation.y = yaw

func moving_parts() -> Array[Node3D]:
	return [_turn]
