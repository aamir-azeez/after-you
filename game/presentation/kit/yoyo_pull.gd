extends RefCounted
## The Yo-yo bringing an item back: the item flies from where it was lost to where the rules have it again, on a string from the
## yo-yo (pip_wear/ability_back.gd tip). The world's own item is hidden meanwhile (journey_world.gd hold_item), so there is one of it.
## Visual only, and over at once when the world goes; call advance() each frame while it lasts.
const Motion = preload("res://presentation/kit/motion.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")

const LIFE := 0.5
## How high (m) it swings on the way.
const SWING := 0.35
const STRING := 0.012

var _world: Node3D
var _id := ""
var _from := Vector3.ZERO
var _tip: Callable
var _copy: Node3D
var _string: MeshInstance3D
var _age := 0.0

## Starts item `id` of `world` on its way back from `from` (global); `tip` gives where the yo-yo is (global).
static func start(world: Node3D, id: String, from: Vector3, tip: Callable) -> RefCounted:
	var pull := new()
	pull._world = world
	pull._id = id
	pull._from = from
	pull._tip = tip
	var item: Node3D = world.item_node(id)
	pull._copy = item.duplicate(0)
	item.get_parent().add_child(pull._copy)
	pull._string = Primitives.mesh_node(Primitives.cached_box(Vector3(STRING, STRING, 1.0)), Primitives.shared_material(Color("fff6e0")), Vector3.ZERO, item.get_parent())
	world.hold_item(id, true)
	pull.advance(0.0)
	return pull

func advance(delta: float) -> bool:
	_age += maxf(delta, 0.0)
	var item: Node3D = _world.item_node(_id) if is_instance_valid(_world) else null
	if _age >= LIFE or item == null or not is_instance_valid(_copy) or not item.is_inside_tree():
		end()
		return false
	var share := Motion.ease("inout", _age / LIFE)
	var parent := _copy.get_parent() as Node3D
	_copy.visible = true
	_copy.transform = item.transform
	_copy.global_position = _from.lerp(item.global_position, share) + Vector3.UP * SWING * 4.0 * share * (1.0 - share)
	Primitives.stretch(_string, parent.to_local(_tip.call()), parent.to_local(_copy.global_position))
	return true

## Over: the world's own item shows again.
func end() -> void:
	if is_instance_valid(_world): _world.hold_item(_id, false)
	for node: Variant in [_copy, _string]:
		if is_instance_valid(node): (node as Node).queue_free()
