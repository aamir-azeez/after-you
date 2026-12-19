extends SceneTree
## The pull-up ladder's plate (kit/pieces/ladder.gd, the "ladder_pull" slot's "plate"
## style, pinned on Fog Marsh's rope-ladder): the plate sits on the landing against the
## ladder's foot, presses down while the ladder is let down and springs up when it is
## rolled back; the ladder unrolls from rolled to down and back over time, in between
## only partly out, and snaps on an immediate call or under Reduce motion.
const Ladder = preload("res://presentation/kit/pieces/ladder.gd")
const Styles = preload("res://content/dressing/piece_styles.gd")
const Marsh = preload("res://content/chapters/fog_marsh.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _build(plate: bool) -> RefCounted:
	var parent := Node3D.new()
	root.add_child(parent)
	return Ladder.build(Rect2(91.75, -2.36, 2.0, 0.8), 0.0, 1.92, true, true, parent, Ladder.OVERRUN, false, true, plate)

func _run() -> void:
	_check(Styles.style("ladder_pull", "rope-ladder", {"piece_styles": {"rope-ladder": "plate"}}, {}) == "plate", "The pin picks the plate")
	_check(Styles.style("ladder_pull", "rope-ladder", {}, {}) == "none", "No pin, no plate")
	_check(str(Marsh.DATA.piece_styles.get("rope-ladder", "")) == "plate", "Fog Marsh turns the plate on")
	var ladder := _build(true)
	_check(ladder.plate() != null and not ladder.plate().held() and ladder.unrolled() == 0.0, "Built rolled up, the plate up")
	var rails: Node3D = ladder._parts.filter(func(part: Dictionary) -> bool: return part.has("tile") and is_zero_approx(float(part.u)))[0].node
	_check(not rails.visible and ladder._rolled.visible, "Rolled up shows the bundle and no rail")
	ladder.set_pulled(false)
	_check(ladder.plate().held() and ladder.moving(), "Letting it down presses the plate and starts the unrolling")
	for step in range(30): ladder.advance(1.0 / 60.0)
	var half: float = ladder.unrolled()
	_check(half > 0.0 and half < 1.0 and rails.visible and ladder._rolled.visible, "Half a second in it is partly out")
	var rungs: int = ladder._parts.filter(func(part: Dictionary) -> bool: return not part.has("tile") and (part.node as Node3D).visible).size()
	_check(rungs > 0 and rungs < ladder._parts.filter(func(part: Dictionary) -> bool: return not part.has("tile")).size(), "Only some of the rungs are out")
	for step in range(120): ladder.advance(1.0 / 60.0)
	_check(ladder.unrolled() == 1.0 and not ladder.moving() and not ladder._rolled.visible, "It ends all the way down and still")
	ladder.set_pulled(true)
	_check(not ladder.plate().held(), "Releasing lifts the plate")
	for step in range(30): ladder.advance(1.0 / 60.0)
	_check(ladder.unrolled() < 1.0 and ladder.unrolled() > 0.0, "It rolls back up over time")
	for step in range(120): ladder.advance(1.0 / 60.0)
	_check(ladder.unrolled() == 0.0 and ladder._rolled.visible and not rails.visible, "It ends rolled up")
	ladder.set_pulled(false, true)
	_check(ladder.unrolled() == 1.0 and not ladder.moving(), "An immediate call snaps it down")
	var calm := _build(false)
	_check(calm.plate() == null, "No plate without the style")
	calm.reduced_motion = true
	calm.set_pulled(false)
	_check(calm.unrolled() == 1.0 and not calm.moving(), "Reduce motion snaps it")
	print("ladder_plate: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
