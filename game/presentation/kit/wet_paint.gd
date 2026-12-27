extends RefCounted
## World kit: what stands behind space level 9 (content/space/level_09.gd, set_09.gd): the one silo that never got its paint,
## the finished row going off behind it, the scaffolding under the floors, the paint shed and the pigeon on the ladder.
## Each stage finished slaps one more band of colour round the silo. In the ending the pips fall down its front with the
## roller, and the stripe is wherever they have been. Show only: it follows the stage and the pips.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Set = preload("res://content/space/set_09.gd")
const SHADER := preload("res://presentation/kit/wet_silo.gdshader")
const RADIUS := 3.2
const PAINTS := ["yellow", "aqua", "coral"]
## Seconds a band takes to go round, and its paint to run.
const SLAP := 1.7
const RUN := 2.4
## Half the stripe's width, and how near the wall (m) and the stripe's middle a pip paints.
const STRIPE := 0.56
const NEAR := Vector2(1.5, 1.3)
## The row of finished silos: [pattern, one colour, the other].
const ROW := [[1, "yellow", "coral"], [2, "aqua", "puff"], [3, "pink", "red"], [4, "puff", "coral"], [5, "aqua", "yellow"], [6, "pink", "puff"], [2, "coral", "yellow"]]

var root: Node3D
var pigeon: Node3D
var _paint: ShaderMaterial
var _looks: Array[ShaderMaterial] = []
var _centre := Vector3.ZERO
var _bands := 0
var _band_top := 0.0
var _band_tall := 0.0
var _finished := false
var _age := 0.0
var _down := 0.0
var _feet := Vector3.ZERO
var _bird := Vector2.ZERO
var _flown := -1.0
var _pink: Node3D
var _wings: Array[Node3D] = []
## Seconds the painted pigeon goes on sitting there once they are down, and it flies for.
const SITS := 2.6
const FLIES := 3.2

## `spec`: "silo" [x, roof's edge, z] m, "bands" how many it has from the stages before, "band" [top, height] m of this
## stage's, "legs" [[x0, z0, x1, z1, top, foot] m, ...] scaffolding, "shed" [x, roof, z] m (optional), "pigeon" m under the roof,
## "done" the bands before as [top, height] m, "row" how many finished ones show.
static func build(spec: Dictionary, parent: Node3D) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/wet_paint.gd").new()
	piece._make(spec, parent)
	return piece

func _make(spec: Dictionary, parent: Node3D) -> void:
	root = Node3D.new()
	root.name = "WetPaint"
	parent.add_child(root)
	var at := Vector3(spec.silo[0], spec.silo[1], spec.silo[2])
	_centre = parent.global_transform * at
	_looks = _silo(at, 1.0, _centre)
	var bands := PackedVector4Array()
	var colors := PackedColorArray()
	for index in range(4):
		var painted: Array = spec.get("done", [])[index] if index < spec.get("done", []).size() else []
		bands.append(Vector4(painted[0], painted[0] + painted[1], 1.0, 1.0) if not painted.is_empty() else Vector4.ZERO)
		colors.append(Set.COLORS[PAINTS[index % 3]])
	_bands = spec.get("done", []).size()
	_band_top = float(spec.band[0])
	_band_tall = float(spec.band[1])
	_each("band", bands)
	_each("band_color", colors)
	_each("stripe_color", Set.COLORS.pink)
	for index in range(int(spec.get("row", ROW.size()))):
		var share := pow(0.86, index + 1)
		var spot := at + Vector3(6.6 + index * 5.3, -1.2 * index, -7.0 - index * 4.0)
		var row := _silo(spot, share, parent.global_transform * spot, false)
		for look: ShaderMaterial in row:
			look.set_shader_parameter("radius", RADIUS * share)
			look.set_shader_parameter("pattern", ROW[index][0])
			look.set_shader_parameter("one", Set.COLORS[ROW[index][1]])
			look.set_shader_parameter("two", Set.COLORS[ROW[index][2]])
			look.set_shader_parameter("haze", minf(0.1 + index * 0.1, 0.65))
	for deck: Array in spec.get("legs", []): _scaffold(deck)
	if spec.has("shed"): Models.still(Set.MODEL, "shed", Set.COLORS, root).position = Vector3(spec.shed[0], spec.shed[1], spec.shed[2])
	if spec.has("pigeon"):
		_bird = Vector2(0.0, float(spec.pigeon))
		pigeon = Models.moving(Set.MODEL, "pigeon", Set.COLORS, root)
		pigeon.position = at + Vector3(0, -_bird.y - 0.02, RADIUS + 0.2)
		var paint := Set.COLORS.duplicate()
		for slot: String in ["pigeon", "pigeon_light"]: paint[slot] = Set.COLORS.pink
		paint["pigeon_dark"] = (Set.COLORS.pink as Color).darkened(0.12)
		_pink = Node3D.new()
		_pink.name = "PinkPigeon"
		root.add_child(_pink)
		_pink.position = pigeon.position
		for part: String in ["pigeon", "pigeon_flying"]: Models.moving(Set.MODEL, part, paint, _pink).name = part
		for side: float in [1.0, -1.0]:
			var wing := Models.moving(Set.MODEL, "pigeon_feather", paint, _pink.get_node("pigeon_flying"))
			wing.scale.x = side
			_wings.append(wing)
		_pink.visible = false

## One silo with its roof's edge at `at`, every part under one shader: [its materials].
func _silo(at: Vector3, share: float, centre: Vector3, whole := true) -> Array[ShaderMaterial]:
	var holder := Node3D.new()
	holder.name = "Silo"
	root.add_child(holder)
	holder.position = at
	holder.scale = Vector3.ONE * share
	var looks: Array[ShaderMaterial] = []
	var of: Dictionary = {}
	for part: String in ["silo_wall", "silo_roof", "silo_hoops", "silo_ladder", "silo_window"] if whole else ["silo_wall", "silo_roof"]:
		var node := Models.moving(Set.MODEL, part, Set.COLORS, holder)
		if part == "silo_window":
			var turn := 0.62
			node.rotation.y = turn
			node.position = Vector3(sin(turn), 0, cos(turn)) * RADIUS + Vector3(0, -4.6, 0)
		elif part == "silo_ladder": node.position = Vector3(0, 0, RADIUS)
		var slot := "wall" if part in ["silo_wall", "silo_roof"] else "hoop" if part == "silo_hoops" else "ladder" if part == "silo_ladder" else "glass_blue"
		if not of.has(slot):
			var look := ShaderMaterial.new()
			look.shader = SHADER
			look.set_shader_parameter("base", Set.COLORS[slot])
			look.set_shader_parameter("centre", centre)
			of[slot] = look
			looks.append(look)
		for mesh: Node in [node] + node.find_children("*", "MeshInstance3D", true, false):
			if mesh is MeshInstance3D: (mesh as MeshInstance3D).material_override = of[slot]
	return looks

func _each(name: String, value: Variant) -> void:
	for look: ShaderMaterial in _looks: look.set_shader_parameter(name, value)

## Tubes under a floor: a leg at each corner down to its foot, tied across with one long X on the front and the back.
func _scaffold(deck: Array) -> void:
	var tube := Primitives.shared_material(Set.COLORS.tube)
	var dark := Primitives.shared_material(Set.COLORS.tube_dark)
	var clamp := Primitives.shared_material(Set.COLORS.clamp)
	var top := float(deck[4])
	var foot := float(deck[5])
	for z: float in [float(deck[1]) + 0.12, float(deck[3]) - 0.12]:
		var left := float(deck[0]) + 0.12
		var right := float(deck[2]) - 0.12
		var bays := maxi(1, roundi((right - left) / 3.4))
		for index in range(bays + 1):
			var x := lerpf(left, right, float(index) / bays)
			Primitives.mesh_node(Primitives.cached_box(Vector3(0.075, top - foot, 0.075)), tube, Vector3(x, (top + foot) * 0.5, z), root)
			for joint: float in [top - 0.42, lerpf(top, foot, 0.62)]: Primitives.mesh_node(Primitives.cached_box(Vector3(0.13, 0.13, 0.13)), clamp, Vector3(x, joint, z), root)
		Primitives.bar_between(Vector3(left, top - 0.42, z), Vector3(right, top - 0.42, z), 0.06, dark, root)
		Primitives.bar_between(Vector3(left, lerpf(top, foot, 0.62), z), Vector3(right, lerpf(top, foot, 0.62), z), 0.06, dark, root)
		for index in range(bays):
			var from := lerpf(left, right, float(index) / bays)
			var to := lerpf(left, right, float(index + 1) / bays)
			Primitives.bar_between(Vector3(from, top - 0.42, z), Vector3(to, lerpf(top, foot, 0.62), z), 0.045, dark, root)

## The stage as it stands: finished, its band goes round (at once when `immediate`).
func present(complete: bool, immediate: bool) -> void:
	if complete == _finished and not immediate: return
	if complete and not _finished: _age = SLAP + RUN if immediate else 0.0
	_finished = complete
	if not complete:
		_age = 0.0
		_unpaint()
	_lay()

func flinch() -> void: pass

## Bare again where the stripe was, the pigeon back on its rung.
func _unpaint() -> void:
	_down = 0.0
	_flown = -1.0
	if pigeon != null:
		pigeon.visible = true
		_pink.visible = false
	_each("stripe", Vector3.ZERO)
	_each("spared", Vector3.ZERO)

func _lay() -> void:
	if _bands > 3: return
	var gone := smoothstep(0.0, 1.0, _age / SLAP) if _finished else 0.0
	var bands: PackedVector4Array = _looks[0].get_shader_parameter("band")
	bands[_bands] = Vector4(_band_top, _band_top + _band_tall, gone, clampf((_age - SLAP * 0.4) / RUN, 0.0, 1.0)) if _finished else Vector4.ZERO
	_each("band", bands)

func advance(delta: float, _time: float, pips: PackedVector3Array, reduced: bool) -> void:
	if not _finished: return
	if _age < SLAP + RUN:
		_age = SLAP + RUN if reduced else _age + delta
		_lay()
	_stripe(pips)
	_fly(delta, reduced)

## The stripe comes down with the pips in front of the wall. Back on the roof (the ending again) it is bare again.
func _stripe(pips: PackedVector3Array) -> void:
	var lowest := INF
	for pip: Vector3 in pips:
		var off := pip - _centre
		if absf(off.x) <= NEAR.y and off.z > RADIUS - 0.1 and off.z < RADIUS + NEAR.x: lowest = minf(lowest, pip.y)
	if lowest == INF: return
	var down := _centre.y - lowest
	if down < 0.2 and _down > 1.0: _unpaint()
	if down <= _down: return
	_down = down
	_each("stripe", Vector3(0.0, STRIPE, _down))
	if pigeon != null and _down > _bird.y - 0.3 and pigeon.visible:
		pigeon.visible = false
		_pink.visible = true
		_pose_bird(0.0)
		_flown = 0.0
		_each("spared", Vector3(_bird.x, _bird.y - 0.24, 1.0))

## The painted pigeon sits on, then flies off and out of sight.
func _fly(delta: float, reduced: bool) -> void:
	if _flown < 0.0 or not _pink.visible: return
	_flown += delta
	if _flown < SITS: return
	var share := (_flown - SITS) / FLIES
	_pose_bird(share)
	if share >= 1.0 or reduced: _pink.visible = false

func _pose_bird(share: float) -> void:
	(_pink.get_node("pigeon") as Node3D).visible = share <= 0.0
	(_pink.get_node("pigeon_flying") as Node3D).visible = share > 0.0
	_pink.position = pigeon.position + Vector3(share * 7.0, share * share * 5.0 + sin(share * PI) * 0.6, share * 3.0)
	_pink.rotation.y = 0.0 if share <= 0.0 else 1.1
	for index in range(2): _wings[index].rotation.z = (sin(share * 62.0) * 0.8 + 0.15) * (1.0 if index == 0 else -1.0)
