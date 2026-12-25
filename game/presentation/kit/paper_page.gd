extends RefCounted
## World kit: one big loose sheet of a book. "loose_page" lies on a floor hinged along its fold, breathing a little, and holds
## still while a pip is near (a space level's "sights", presentation/space_world.gd). turn() is a page or a cover lying over
## the whole stage that turns over to the left, off it, as a stage opens, and slips into its fold. Show only.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Paper = preload("res://presentation/kit/paper.gd")
const PaperArt = preload("res://presentation/kit/paper_art.gd")
const Motion = preload("res://presentation/kit/motion.gd")
## The sheet lies this far over its floor (m) and lifts by up to this much (radians) as it breathes.
const LIES := 0.03
const BREATH := 0.035
## A page turning: how long it lies there first and how long it takes to go over (s).
const REST := 0.45
const OVER := 1.35
## How long a turned page takes to slip into its fold (s): left lying there it was a blank sheet beside the stage.
const AWAY := 0.4

var root: Node3D
var _sheet: Node3D
var _calm := 0.0
var _age := 0.0

## `spec`: "at" [x, height, z] m (the middle of its fold), "size", "part" (kit/paper_art.gd).
static func build(spec: Dictionary, parent: Node3D) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/paper_page.gd").new()
	piece._make(Vector3(spec.at[0], spec.at[1] + LIES, spec.at[2]), parent)
	var sheet := PaperArt.build(str(spec.part), Color.WHITE, false, piece._sheet)
	sheet.rotation.x = PI * 0.5
	sheet.scale = Vector3.ONE * float(spec.get("size", 1.0))
	return piece

## A sheet over `rect` (m) at `height`, `color` with a border and a tooth printed on its middle.
static func turn(rect: Rect2, height: float, color: Color, parent: Node3D) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/paper_page.gd").new()
	piece._make(Vector3(rect.position.x, height, rect.get_center().y), parent)
	var half := rect.size.y * 0.5
	var big := minf(rect.size.x, rect.size.y) * 1.25
	var tooth := PackedVector2Array()
	for point: Vector2 in Paper.points([-0.17, 0.40, -0.19, 0.24, -0.13, 0.0, -0.07, 0.0, 0.0, 0.13, 0.07, 0.0, 0.13, 0.0, 0.19, 0.24, 0.17, 0.40, 0.08, 0.43, 0.0, 0.40, -0.08, 0.43]): tooth.append((point - Vector2(0, 0.215)) * big + Vector2(rect.size.x * 0.5, 0))
	var paper := Paper.new()
	paper.cut_out([[color, Paper.card(0.0, -half, rect.size.x, half, 0.25)], [color.lightened(0.22), Paper.card(0.35, -half + 0.35, rect.size.x - 0.35, half - 0.35, 0.2), true], [color, Paper.card(0.5, -half + 0.5, rect.size.x - 0.5, half - 0.5, 0.15), true], [Paper.CUT, tooth, true]], 0.0, 0.08)
	paper.done(piece._sheet, "TurningPage").rotation.x = -PI * 0.5
	return piece

func _make(at: Vector3, parent: Node3D) -> void:
	root = Node3D.new()
	root.name = "PaperPage"
	parent.add_child(root)
	root.position = at
	_sheet = Node3D.new()
	root.add_child(_sheet)

func present(_finished: bool, _immediate: bool) -> void: pass
func flinch() -> void: pass

func advance(delta: float, clock: float, pips: PackedVector3Array, still: bool) -> void:
	var near := still
	for pip: Vector3 in pips: near = near or Vector2(pip.x - root.global_position.x, pip.z - root.global_position.z).length() < 5.5
	_calm = move_toward(_calm, 0.0 if near else 1.0, delta * 2.0)
	_sheet.rotation.x = -BREATH * _calm * (0.5 + 0.5 * sin(clock * 1.1))

## Moves a turning page on.
func turn_on(delta: float) -> void:
	_age += delta
	var share := clampf((_age - REST) / OVER, 0.0, 1.0)
	_sheet.rotation.z = PI * Motion.ease("inout", share)
	var gone := clampf((_age - REST - OVER) / AWAY, 0.0, 1.0)
	_sheet.scale.x = maxf(1.0 - Motion.ease("inout", gone), 0.001)
	_sheet.visible = gone < 1.0
