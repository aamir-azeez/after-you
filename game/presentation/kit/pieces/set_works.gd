extends RefCounted
## A space set's model (content/space/sets.gd) that works with the piece it stands beside: a pad's signal, a lever's barrier.
## A part whose row has "works" {"axis", "off", "on" (radians), "wave" (radians), "rate"} turns from "off" to "on" while
## its piece is held or pulled, and keeps waving there; with "slide" (m) it goes that far up instead of turning. Everything else
## stands still.
const SpaceSet = preload("res://presentation/kit/space_set.gd")
## Seconds from one end to the other.
const EASE := 0.35

var model: Node3D
var _parts: Array[Node3D] = []
var _target := 0.0
var _shown := 0.0
var _clock := 0.0

## `kind`'s model on `parent`, `beside` ([x, z] m) its piece.
func _init(kind: String, beside: Array, parent: Node3D) -> void:
	model = Node3D.new()
	model.name = "SetWorks"
	model.position = Vector3(float(beside[0]), 0, float(beside[1]))
	parent.add_child(model)
	SpaceSet.build(model, {"kind": kind}, 1.0, true)
	for node: Node in model.find_children("*", "Node3D", true, false):
		if node.has_meta(SpaceSet.WORKS): _parts.append(node)
	_pose()

func set_on(on: bool, immediate: bool) -> void:
	_target = 1.0 if on else 0.0
	if not immediate: return
	_shown = _target
	_clock = 0.0
	_pose()

func parts() -> Array[Node3D]:
	return _parts

func moving() -> bool:
	return _shown != _target or (_shown > 0.0 and _parts.any(func(node: Node3D) -> bool: return node.get_meta(SpaceSet.WORKS).has("wave")))

func advance(delta: float) -> void:
	_shown = move_toward(_shown, _target, maxf(delta, 0.0) / EASE)
	_clock = _clock + delta if _shown > 0.0 else 0.0
	_pose()

func _pose() -> void:
	var share := smoothstep(0.0, 1.0, _shown)
	for node: Node3D in _parts:
		var how: Dictionary = node.get_meta(SpaceSet.WORKS)
		if how.has("slide"):
			node.transform = (node.get_meta(SpaceSet.WORKS_REST) as Transform3D).translated(Vector3(0, float(how.slide) * share, 0))
			continue
		var axis := Vector3.RIGHT if str(how.get("axis", "z")) == "x" else Vector3.BACK
		var turned := lerpf(float(how.off), float(how.on), share) + share * float(how.get("wave", 0.0)) * sin(_clock * float(how.get("rate", 7.0)))
		node.transform = (node.get_meta(SpaceSet.WORKS_REST) as Transform3D) * Transform3D(Basis(axis, turned), Vector3.ZERO)
