extends SceneTree
## The shore gull (kit/props.gd "gull", kit/gull.gd): the dressing names its
## living part, the pose depends only on the gull and the time, every act comes
## round, a peck reaches the ground, a flap opens both wings alike, and rest()
## stands it as built. What it is given to do beside its own beats, and the
## snail (kit/snail.gd), which shares its hooks (island_world enliven).
const Props = preload("res://presentation/kit/props.gd")
const Gull = preload("res://presentation/kit/gull.gd")
const Models = preload("res://presentation/kit/models.gd")

var failures := 0
var holder := Node3D.new()

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func _build() -> Node3D:
	var prop: Node3D = Props.build({"kind": "gull", "at": [-1262, 262], "size": 1.0}, holder, 0.0, false)
	return prop

func _pose(bird: Node3D) -> Array:
	var out: Array = []
	for node: Node in bird.find_children("*", "Node3D", true, false):
		if node.name != &"gull_frown": out.append((node as Node3D).transform)
	return out

## Given something to do it does that, the same at the same time, and its own beats again once it is over.
func _doings(bird: Node3D, twin: Node3D, built: Array) -> void:
	_check(bird.find_child("gull_frown", true, false) == null, "no frown is made until it sulks")
	for doing: String in Gull.DOINGS:
		bird.doing = doing
		twin.doing = doing
		bird.pose_at(2.0)
		var once := _pose(bird)
		twin.pose_at(9.0)
		twin.pose_at(2.0)
		_check(once.slice(0, 7) == _pose(twin).slice(0, 7), "%s depends only on the time" % doing)
		bird.pose_at(2.05)
		_check(_pose(bird) != once, "%s moves" % doing)
		var frown := bird.find_child("gull_frown", true, false) as Node3D
		_check((frown != null and frown.visible) == (doing == "sulk"), "it frowns only as it sulks: %s" % doing)
	for each: Node3D in [bird, twin]: each.doing = ""
	bird.rest()
	_check(_pose(bird).slice(0, built.size()) == built and not (bird.find_child("gull_frown", true, false) as Node3D).visible, "and it stands as built after it")

## Two stalks move, each in its own time, and nothing else of it; now and then one pulls in.
func _snail() -> void:
	var snail: Node3D = Props.build({"kind": "snail"}, holder, 0.0, false).get_meta("alive")
	var body := snail.get_node("snail") as Node3D
	var still := body.transform
	var stalks: Array = [snail.get_node("snail_eye_l"), snail.get_node("snail_eye_r")]
	var apart := false
	var least := 1.0
	for step in range(400):
		snail.pose_at(step * 0.1)
		apart = apart or not (stalks[0] as Node3D).basis.is_equal_approx((stalks[1] as Node3D).basis)
		for stalk: Node3D in stalks:
			least = minf(least, stalk.scale.y)
			_check(stalk.basis.get_euler().length() < 0.3, "a stalk only sways a little")
	_check(body.transform == still, "its body and shell keep still")
	_check(apart and least > 0.5 and least < 0.7, "its stalks go each their own way and pull in now and then: %f" % least)
	snail.rest()
	_check(stalks.all(func(stalk: Node3D) -> bool: return stalk.basis == Basis.IDENTITY), "rest stands them as built")

func _run() -> void:
	root.add_child(holder)
	var prop := _build()
	_check(prop.has_meta("alive"), "the gull prop names its living part")
	var bird: Node3D = prop.get_meta("alive")
	var twin: Node3D = _build().get_meta("alive")
	var built := _pose(bird)
	for t: float in [0.4, 9.9, 33.3]:
		bird.pose_at(t)
		twin.pose_at(t + 5.0)
		twin.pose_at(t)
		_check(_pose(bird) == _pose(twin), "the pose depends only on the time: %f" % t)
	var seen := {}
	for index in range(200):
		seen[int(bird.act(index).kind)] = true
	_check(seen.size() == 4, "rest, peck, shuffle and flap all come round")
	var hip := bird.get_node("Hip") as Node3D
	var head := hip.get_node("gull_head") as MeshInstance3D
	for index in range(200):
		var act: Dictionary = bird.act(index)
		var start: float = index * Gull.BEAT + float(act.start)
		if int(act.kind) == Gull.PECK:
			bird.pose_at(start + 0.35)
			var low := INF
			var into := bird.global_transform.affine_inverse() * head.global_transform
			for point: Vector3 in head.mesh.get_faces():
				low = minf(low, (into * point).y)
			_check(low > -0.005 and low < 0.03, "a peck reaches the ground and stops there: %f" % low)
			break
	for index in range(200):
		var act: Dictionary = bird.act(index)
		if int(act.kind) != Gull.FLAP: continue
		bird.pose_at(index * Gull.BEAT + float(act.start) + Gull.FLAP_SECONDS * 0.5)
		var left := (hip.get_node("gull_wing_l") as Node3D).rotation.z
		var right := (hip.get_node("gull_wing_r") as Node3D).rotation.z
		_check(right > 0.3 and is_equal_approx(left, -right), "a flap lifts both wings alike")
		break
	bird.rest()
	_check(_pose(bird) == built, "rest stands it as built")
	_doings(bird, twin, built)
	_snail()
	# A model that is not there is looked for once (a gull asks every frame); it says so once.
	var missing := "res://assets/models/no_such_model.glb"
	_check(Models.transform(missing, "gull") == Transform3D.IDENTITY and Models._models.has(missing), "A model that is not there is remembered as missing")
	Models._models.erase(missing)
	print("PASS gull" if failures == 0 else "FAIL gull: %d" % failures)
	quit(1 if failures > 0 else 0)
