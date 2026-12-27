extends RefCounted
## World kit: paper that pops up out of a page and folds flat into it again, for a lift (kit/pieces/lift.gd, the "pop_"
## styles). Its deck is the printed sheet a pip stands on. Under it hang paper walls folded like a concertina
## (kit/paper_fold.gdshader), and on the side the camera sees a picture cut out of paper slides up through the page with it
## (kit/paper_slot.gdshader). All of it is sized from the lift's own rectangle and tallest stop, so any level gets one with no
## work. A style is a row of LOOKS and its picture in _picture().
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Paper = preload("res://presentation/kit/paper.gd")
const FOLD := preload("res://presentation/kit/paper_fold.gdshader")
const SLOT := preload("res://presentation/kit/paper_slot.gdshader")
const MINT := Color("9ed9c3")
const TEAL := Color("2f8f8a")
const CORAL := Color("e8705c")
const CREAM := Color("fff4e0")
const YELLOW := Color("f4bd4a")
const GUM := Color("f2a0a8")
const BLUE := Color("6fa8dc")
const LOOKS := {
	"pop_chair": {"wall": Color("cfeadd"), "wall_dark": Color("b5dccb"), "deck": Color("5fb9a4"), "deck_ink": Color("4aa38e"), "top": "buttons"},
	"pop_brush": {"wall": Color("ffe3cf"), "wall_dark": Color("f9cfb4"), "deck": Color("f7fbff"), "deck_ink": Color("8fc3ea"), "top": "bristles"},
	"pop_paste": {"wall": Color("d7e8f7"), "wall_dark": Color("bcd6ee"), "deck": Color("e8705c"), "deck_ink": Color("fff4e0"), "top": "stripes"},
	"pop_mirror": {"wall": Color("e4e0f2"), "wall_dark": Color("cdc7e4"), "deck": Color("c3dfe8"), "deck_ink": Color("f4fbfd"), "top": "shine"},
	"pop_tooth": {"wall": Color("f7c3c4"), "wall_dark": Color("eeabad"), "deck": Color("fffaf0"), "deck_ink": Color("e6dcc6"), "top": "crown"},
	"pop_gold_tooth": {"wall": Color("f7c3c4"), "wall_dark": Color("eeabad"), "deck": Color("fffaf0"), "deck_ink": Color("dda83a"), "top": "cap"},
}
## About how tall one panel of paper is between two creases (m), the deck sheet's thickness and its white rim.
const PANEL := 0.40
const SHEET := 0.05
const RIM := 0.05

var _walls: MeshInstance3D
var _look: ShaderMaterial
var _slot: ShaderMaterial
var _picture_node: MeshInstance3D
var _foot := 0.0

## Hangs the pop-up in `style` on the lift's deck node `root`: `size` its rectangle (m), `foot` its lowest stop, `tall` how
## far it stands up.
static func build(style: String, size: Vector2, foot: float, tall: float, root: Node3D) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/pop_up.gd").new()
	piece._make(style, size, foot, tall, root)
	return piece

func _make(style: String, size: Vector2, foot: float, tall: float, root: Node3D) -> void:
	var look: Dictionary = LOOKS[style]
	_foot = foot
	var half := size * 0.5
	var sheet := Paper.new()
	sheet.box(Vector3(-half.x, -SHEET, -half.y), Vector3(half.x, 0.0, half.y), Paper.CUT, Paper.CUT)
	var inside := Rect2(-half, size).grow(-RIM)
	sheet.rect(inside, 0.002, look.deck)
	_top(sheet, inside, str(look.top), look)
	sheet.done(root, "PopUpDeck")
	var folds := maxi(2, roundi(tall / PANEL / 2.0) * 2)
	_look = ShaderMaterial.new()
	_look.shader = FOLD
	_look.set_shader_parameter("half_size", half - Vector2.ONE * 0.03)
	_look.set_shader_parameter("tall", tall)
	_look.set_shader_parameter("folds", float(folds))
	_walls = MeshInstance3D.new()
	_walls.name = "PopUpWalls"
	_walls.mesh = _paper(look, folds)
	_walls.custom_aabb = AABB(Vector3(-half.x, -tall, -half.y), Vector3(size.x, tall, size.y))
	_walls.material_override = _look
	_walls.position.y = -SHEET
	root.add_child(_walls)
	var cut := Paper.new()
	cut.cut_out(_picture(style, size.x, tall))
	_picture_node = cut.done(root, "PopUpPicture")
	_picture_node.position = Vector3(0, 0, half.y + 0.006)
	_slot = ShaderMaterial.new()
	_slot.shader = SLOT
	_picture_node.material_override = _slot

## Shows the paper for the deck at `height` (m, the lift's parent space).
func stand(height: float) -> void:
	var up := height - _foot
	_walls.visible = up > SHEET + 0.03
	_picture_node.visible = up > 0.03
	_look.set_shader_parameter("height", maxf(up - SHEET, 0.0))
	_slot.set_shader_parameter("height", maxf(up, 0.0))

## The four walls, crease by crease, with a white cut edge along each outer crease.
static func _paper(look: Dictionary, folds: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in range(4):
		for fold in range(folds):
			_panel(tool, side, fold, folds, 0.0, 1.0, look.wall if fold % 2 == 0 else look.wall_dark, 1.0)
			_panel(tool, side, fold, folds, 0.0 if fold % 2 == 0 else 0.93, 0.07 if fold % 2 == 0 else 1.0, Paper.CUT, 1.002)
	tool.index()
	return tool.commit()

## A wall's panel from `from` to `to` down it (0 to 1).
static func _panel(tool: SurfaceTool, side: int, fold: int, folds: int, from: float, to: float, color: Color, out: float) -> void:
	var normal: Vector3 = [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT][side]
	var right := Vector3.UP.cross(normal)
	var lean := -1.0 if fold % 2 == 0 else 1.0
	for corner: Array in [[-1.0, from], [1.0, from], [1.0, to], [-1.0, from], [1.0, to], [-1.0, to]]:
		var at: Vector3 = normal * out + right * float(corner[0])
		tool.set_color(color)
		tool.set_normal(normal)
		tool.set_uv(Vector2(float(corner[1]) if fold % 2 == 0 else 1.0 - float(corner[1]), lean))
		tool.add_vertex(Vector3(at.x, 1.0 - (float(fold) + float(corner[1])) / float(folds), at.z))

## The picture of `style`, `wide` across, from the deck (y 0) down to the page at its tallest (y -`tall`).
static func _picture(style: String, wide: float, tall: float) -> Array:
	var h := wide * 0.5
	match style:
		"pop_chair":
			# A dentist's chair from the front: headrest, back, arms and seat on one fat leg.
			return [[TEAL, Paper.card(-0.13, -tall, 0.13, -tall * 0.62, 0.0)], [TEAL, Paper.card(-h * 0.62, -tall, h * 0.62, -tall + 0.12, 0.05)],
				[CORAL, Paper.card(-h * 0.96, -tall * 0.60, -h * 0.66, -tall * 0.36, 0.08)], [CORAL, Paper.card(h * 0.66, -tall * 0.60, h * 0.96, -tall * 0.36, 0.08)],
				[MINT, Paper.card(-h * 0.60, -tall * 0.56, h * 0.60, -0.06, 0.16)], [Color("5fb9a4"), Paper.card(-h * 0.80, -tall * 0.70, h * 0.80, -tall * 0.50, 0.10)],
				[Color("7cc9b2"), Paper.card(-h * 0.44, -tall * 0.44, h * 0.44, -tall * 0.26, 0.08), true], [CREAM, Paper.card(-h * 0.30, -tall * 0.18, h * 0.30, -0.10, 0.07), true],
				[YELLOW, Paper.oval(0.0, -tall * 0.35, 0.05, 0.05), true]]
		"pop_brush":
			# Bristles up, the handle running down into the page.
			var found: Array = [[CORAL, Paper.points([-0.05, -tall - 0.05, 0.25, -tall - 0.05, 0.27, -tall * 0.80, 0.10, -0.98, 0.26, -0.80, -0.26, -0.80, -0.14, -0.98, 0.02, -tall * 0.80])],
				[CORAL, Paper.card(-h * 0.92, -0.86, h * 0.92, -0.70, 0.07)], [YELLOW, Paper.points([0.03, -tall, 0.18, -tall, 0.20, -tall * 0.84, 0.09, -tall * 0.72, 0.03, -tall * 0.74, 0.08, -tall * 0.84]), true]]
			var tufts := maxi(5, roundi(wide / 0.22))
			for index in range(tufts):
				var x := lerpf(-h * 0.86, h * 0.86, (float(index) + 0.5) / float(tufts))
				var thick := h * 0.86 / float(tufts)
				found.append([[Color("f7fbff"), BLUE, Color("9ed9c3")][index % 3], Paper.points([x - thick * 0.62, -0.72, x + thick * 0.62, -0.72, x + thick * 1.02, -0.05, x - thick * 1.02, -0.05])])
				found.append([Color("d5e4ee"), Paper.points([x - 0.012, -0.70, x + 0.012, -0.70, x + 0.012, -0.12, x - 0.012, -0.12]), true])
			return found
		"pop_paste":
			# The tube stands on its cap; the deck is the folded end.
			return [[CREAM, Paper.card(-0.30, -tall, 0.30, -tall + 0.34, 0.05)], [TEAL, Paper.points([-0.26, -tall + 0.34, 0.26, -tall + 0.34, h * 0.80, -tall + 0.72, h * 0.94, -0.26, -h * 0.94, -0.26, -h * 0.80, -tall + 0.72])],
				[CORAL, Paper.card(-h * 0.98, -0.28, h * 0.98, -0.02, 0.02)], [CREAM, Paper.points([-h * 0.84, -tall * 0.62, h * 0.86, -tall * 0.44, h * 0.89, -tall * 0.27, -h * 0.88, -tall * 0.45]), true],
				[CORAL, Paper.points([-h * 0.82, -tall * 0.68, h * 0.85, -tall * 0.50, h * 0.86, -tall * 0.45, -h * 0.83, -tall * 0.63]), true],
				[Color("e6d9bd"), Paper.card(-0.18, -tall + 0.05, -0.14, -tall + 0.30), true], [Color("e6d9bd"), Paper.card(-0.02, -tall + 0.05, 0.02, -tall + 0.30), true], [Color("e6d9bd"), Paper.card(0.14, -tall + 0.05, 0.18, -tall + 0.30), true]]
		"pop_mirror":
			# A little round mirror on a long stick.
			var r := h * 0.90
			return [[TEAL, Paper.card(-0.10, -tall - 0.05, 0.10, -r * 1.7, 0.02)], [YELLOW, Paper.card(-0.15, -tall * 0.80, 0.15, -tall * 0.72, 0.03)], [Color("7b87a8"), Paper.oval(0.0, -r - 0.03, r, r, 0.0, 28)],
				[Color("cdeaf2"), Paper.oval(0.0, -r - 0.03, r * 0.84, r * 0.84, 0.0, 28), true], [CREAM, Paper.points([-r * 0.42, -r * 1.42, -r * 0.18, -r * 1.55, r * 0.44, -r * 0.62, r * 0.20, -r * 0.50]), true], [CREAM, Paper.points([-r * 0.02, -r * 1.62, r * 0.08, -r * 1.66, r * 0.60, -r * 0.90, r * 0.50, -r * 0.82]), true]]
		"pop_tooth", "pop_gold_tooth":
			# A back tooth: a fat crown on two roots in pink gum.
			var gold := style == "pop_gold_tooth"
			var body := Color("fffaf0")
			var dim := Color("e9dfca")
			var neck := -minf(1.05, tall * 0.48)
			var tooth: Array = [[GUM, Paper.points([-h * 0.99, -tall - 0.05, h * 0.99, -tall - 0.05, h * 0.99, neck - 0.30, h * 0.60, neck - 0.10, 0.0, neck - 0.02, -h * 0.60, neck - 0.10, -h * 0.99, neck - 0.30])],
				[body, Paper.points([-h * 0.95, -0.03, h * 0.95, -0.03, h * 0.97, neck * 0.55, h * 0.80, neck - 0.12, h * 0.52, neck - 0.52, h * 0.30, neck - 0.20, 0.0, neck - 0.10, -h * 0.30, neck - 0.20, -h * 0.52, neck - 0.52, -h * 0.80, neck - 0.12, -h * 0.97, neck * 0.55])],
				[dim, Paper.points([-h * 0.70, -0.20, -h * 0.58, -0.20, -h * 0.62, neck * 0.80, -h * 0.76, neck * 0.80]), true], [Color("fbbcc1"), Paper.oval(-h * 0.5, -tall * 0.86, 0.10, 0.05), true], [Color("fbbcc1"), Paper.oval(h * 0.55, -tall * 0.74, 0.12, 0.05), true]]
			# The gold one: a little cap on one corner.
			if gold: tooth.append([Color("f6c958"), Paper.points([h * 0.34, -0.03, h * 0.95, -0.03, h * 0.96, -0.30, h * 0.66, -0.22, h * 0.34, -0.30]), true])
			return tooth
	return []

static func _top(sheet: Paper, area: Rect2, print: String, look: Dictionary) -> void:
	var y := 0.004
	match print:
		"buttons":
			# A stuffed seat with a seam and its buttons.
			for edge: Rect2 in _frame(area.grow(-0.12), 0.03): sheet.rect(edge, y, look.deck_ink)
			for spot: Vector2 in [Vector2(0.3, 0.32), Vector2(0.7, 0.32), Vector2(0.5, 0.52), Vector2(0.3, 0.72), Vector2(0.7, 0.72)]: sheet.round_spot(area.position + area.size * spot, 0.055, y, YELLOW, 10)
		"bristles":
			var step := 0.20
			var row := 0
			var z := area.position.y + 0.14
			while z < area.end.y - 0.08:
				var x := area.position.x + (0.13 if row % 2 == 0 else 0.13 + step * 0.5)
				while x < area.end.x - 0.08:
					sheet.round_spot(Vector2(x, z), 0.062, y, look.deck_ink if row % 2 else Color("c9dff0"), 8)
					x += step
				z += step * 0.82
				row += 1
		"stripes":
			var count := maxi(3, roundi(area.size.y / 0.22))
			for index in range(count): sheet.rect(Rect2(area.position.x + 0.10, area.position.y + area.size.y * (float(index) + 0.35) / float(count), area.size.x - 0.20, 0.035), y, look.deck_ink)
		"shine":
			var middle := area.get_center()
			sheet.round_spot(middle, minf(area.size.x, area.size.y) * 0.44, y, Color("dff1f6"), 24)
			for slide: float in [-0.12, 0.14]: sheet.flat(PackedVector2Array([middle + Vector2(slide - 0.28, 0.30), middle + Vector2(slide - 0.16, 0.30), middle + Vector2(slide + 0.28, -0.30), middle + Vector2(slide + 0.16, -0.30)]), y + 0.002, look.deck_ink)
		"cap":
			# A white back tooth with a little gold cap on it.
			var side := minf(area.size.x, area.size.y) * 0.46
			var cap := Rect2(area.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side)
			sheet.rect(cap, y, Color("f6c958"))
			for edge: Rect2 in _frame(cap, 0.035): sheet.rect(edge, y + 0.002, look.deck_ink)
		"crown":
			# The dents on top of a back tooth.
			var middle := area.get_center()
			for spot: Vector2 in [Vector2(-0.25, -0.24), Vector2(0.25, -0.24), Vector2(-0.25, 0.24), Vector2(0.25, 0.24)]: sheet.round_spot(middle + area.size * spot, minf(area.size.x, area.size.y) * 0.13, y, look.deck_ink, 14)
			sheet.rect(Rect2(middle.x - area.size.x * 0.30, middle.y - 0.02, area.size.x * 0.60, 0.04), y, look.deck_ink)

static func _frame(area: Rect2, line: float) -> Array:
	return [Rect2(area.position, Vector2(area.size.x, line)), Rect2(Vector2(area.position.x, area.end.y - line), Vector2(area.size.x, line)), Rect2(area.position, Vector2(line, area.size.y)), Rect2(Vector2(area.end.x - line, area.position.y), Vector2(line, area.size.y))]
