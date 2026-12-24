extends RefCounted
## World kit: paper that pops up out of a page and folds flat into it again, for a lift (kit/pieces/lift.gd, the "pop_"
## styles). Its deck is the printed sheet a pip stands on; under it hang paper walls folded like a concertina
## (kit/paper_fold.gdshader), sized from the lift's own rectangle and tallest stop, so any level gets one with no work.
## A style is a row of LOOKS: the walls' two papers, the deck's, and what is printed on both.
const Paper = preload("res://presentation/kit/paper.gd")
const FOLD := preload("res://presentation/kit/paper_fold.gdshader")
const LOOKS := {
	"pop_house": {"wall": Color("f3e3c3"), "wall_dark": Color("e6d0a6"), "deck": Color("cf5a45"), "deck_ink": Color("b34433"), "ink": Color("3d8a90"), "print": "windows", "top": "tiles"},
	"pop_tree": {"wall": Color("a9c98a"), "wall_dark": Color("8fb873"), "deck": Color("7fae66"), "deck_ink": Color("a9cf8d"), "ink": Color("e4efc6"), "print": "leaves", "top": "leaves"},
	"pop_tower": {"wall": Color("9fc4c9"), "wall_dark": Color("82adb5"), "deck": Color("3f8a92"), "deck_ink": Color("6bb0b4"), "ink": Color("f7ecd2"), "print": "bricks", "top": "flags"},
	"pop_swan": {"wall": Color("f2b8a4"), "wall_dark": Color("e59d88"), "deck": Color("fbe6d4"), "deck_ink": Color("e59d88"), "ink": Color("fff6e6"), "print": "scallops", "top": "scallops"},
	"pop_cloud": {"wall": Color("c3cbe6"), "wall_dark": Color("a7b3d8"), "deck": Color("f4f3fb"), "deck_ink": Color("c3cbe6"), "ink": Color("ffffff"), "print": "scallops", "top": "scallops"},
	"pop_gold": {"wall": Color("f0c766"), "wall_dark": Color("dfae45"), "deck": Color("f9e3a4"), "deck_ink": Color("dfae45"), "ink": Color("fff3cf"), "print": "stripes", "top": "tiles"},
}
## About how tall one panel of paper is between two creases (m), and the deck sheet's thickness.
const PANEL := 0.40
const SHEET := 0.05
const RIM := 0.05

var _walls: MeshInstance3D
var _look: ShaderMaterial
var _foot := 0.0

## Hangs the pop-up in `style` on the lift's deck node `root`: `size` its rectangle (m), `foot` its lowest stop, `tall` how
## far it stands up.
static func build(style: String, size: Vector2, foot: float, tall: float, root: Node3D) -> RefCounted:
	var piece: RefCounted = load("res://presentation/kit/pieces/pop_up.gd").new()
	piece._make(LOOKS[style], size, foot, tall, root)
	return piece

func _make(look: Dictionary, size: Vector2, foot: float, tall: float, root: Node3D) -> void:
	_foot = foot
	var half := size * 0.5
	var sheet := Paper.new()
	sheet.box(Vector3(-half.x, -SHEET, -half.y), Vector3(half.x, 0.0, half.y), Paper.CUT, Paper.CUT)
	var inside := Rect2(-half, size).grow(-RIM)
	sheet.rect(inside, 0.002, look.deck)
	_top(sheet, inside, str(look.top), look)
	sheet.done(root, "PopUpDeck")
	var folds := maxi(2, roundi(tall / PANEL / 2.0) * 2)
	_walls = MeshInstance3D.new()
	_walls.name = "PopUpWalls"
	_walls.mesh = _paper(look, size, tall, folds)
	_walls.custom_aabb = AABB(Vector3(-half.x, -tall, -half.y), Vector3(size.x, tall, size.y))
	_look = ShaderMaterial.new()
	_look.shader = FOLD
	_look.set_shader_parameter("half_size", half - Vector2.ONE * 0.012)
	_look.set_shader_parameter("tall", tall)
	_look.set_shader_parameter("folds", float(folds))
	_walls.material_override = _look
	_walls.position.y = -SHEET
	root.add_child(_walls)

## Shows the walls for the deck at `height` (m, the lift's parent space).
func stand(height: float) -> void:
	var up := height - _foot - SHEET
	_walls.visible = up > 0.03
	_look.set_shader_parameter("height", maxf(up, 0.0))

## The four walls, crease by crease, with their printing a hair outside them.
static func _paper(look: Dictionary, size: Vector2, tall: float, folds: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in range(4):
		var along: float = size.x if side % 2 == 0 else size.y
		for fold in range(folds):
			_panel(tool, side, fold, folds, -1.0, 1.0, 0.0, 1.0, look.wall if fold % 2 == 0 else look.wall_dark, 1.0)
			# The white cut edge along each outer crease.
			_panel(tool, side, fold, folds, -1.0, 1.0, 0.0 if fold % 2 == 0 else 0.93, 0.07 if fold % 2 == 0 else 1.0, Paper.CUT, 1.002)
			for mark: Array in _marks(str(look.print), along, tall / float(folds), fold): _panel(tool, side, fold, folds, mark[0], mark[1], mark[2], mark[3], look[mark[4]] if mark.size() > 4 else look.ink, 1.004)
	tool.index()
	return tool.commit()

## One piece of a wall's panel: `a` to `b` along the wall (-1 to 1) and `from` to `to` down the panel (0 to 1).
static func _panel(tool: SurfaceTool, side: int, fold: int, folds: int, a: float, b: float, from: float, to: float, color: Color, out: float) -> void:
	var normal: Vector3 = [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT][side]
	var right := Vector3.UP.cross(normal)
	var lean := -1.0 if fold % 2 == 0 else 1.0
	for corner: Array in [[a, from], [b, from], [b, to], [a, from], [b, to], [a, to]]:
		var at: Vector3 = normal * out + right * float(corner[0])
		tool.set_color(color)
		tool.set_normal(normal)
		tool.set_uv(Vector2(float(corner[1]) if fold % 2 == 0 else 1.0 - float(corner[1]), lean))
		tool.add_vertex(Vector3(at.x, 1.0 - (float(fold) + float(corner[1])) / float(folds), at.z))

## A panel's printing: [a, b, from, to] rects, the panel `along` by `deep` metres.
static func _marks(print: String, along: float, deep: float, fold: int) -> Array:
	var found: Array = []
	var each := 0.42
	match print:
		"windows":
			var count := maxi(1, floori(along / 0.62))
			for index in range(count):
				var middle := -1.0 + 2.0 * (float(index) + 0.5) / float(count)
				var wide := 0.15 / along * 2.0
				found.append([middle - wide * 0.62, middle - wide * 0.04, 0.24, 0.80])
				found.append([middle + wide * 0.04, middle + wide * 0.62, 0.24, 0.80])
		"bricks":
			var count := maxi(2, roundi(along / each))
			for row in range(2):
				for index in range(count):
					if (index + row + fold) % 3 == 0: continue
					var middle := -1.0 + 2.0 * (float(index) + 0.5 + (0.25 if row == 1 else -0.25) * 0.8) / float(count)
					found.append([maxf(middle - 0.32 / float(count) * 2.0, -0.97), minf(middle + 0.32 / float(count) * 2.0, 0.97), 0.16 + 0.38 * row, 0.44 + 0.38 * row, "wall" if fold % 2 else "wall_dark"])
		"leaves", "scallops":
			var count := maxi(2, roundi(along / 0.34))
			for index in range(count):
				var middle := -1.0 + 2.0 * (float(index) + (0.5 if fold % 2 else 0.75)) / float(count)
				if middle > 0.97: continue
				var wide := (0.20 if print == "leaves" else 0.30) / along
				found.append([maxf(middle - wide, -0.98), minf(middle + wide, 0.98), 0.30, 0.42])
				found.append([maxf(middle - wide * 0.66, -0.98), minf(middle + wide * 0.66, 0.98), 0.42, 0.56])
				found.append([maxf(middle - wide * 0.3, -0.98), minf(middle + wide * 0.3, 0.98), 0.56, 0.68])
		"stripes":
			var count := maxi(2, roundi(along / 0.3))
			for index in range(count): found.append([-1.0 + 2.0 * (float(index) + 0.3) / float(count), -1.0 + 2.0 * (float(index) + 0.7) / float(count), 0.1, 0.9])
	return found

static func _top(sheet: Paper, area: Rect2, print: String, look: Dictionary) -> void:
	var y := 0.004
	match print:
		"tiles":
			var rows := maxi(2, roundi(area.size.y / 0.24))
			for row in range(rows):
				var z := area.position.y + area.size.y * float(row + 1) / float(rows) - 0.04
				if row < rows - 1: sheet.rect(Rect2(area.position.x, z, area.size.x, 0.02), y, look.deck_ink)
				var count := maxi(2, roundi(area.size.x / 0.26))
				for index in range(1, count): sheet.rect(Rect2(area.position.x + area.size.x * (float(index) - (0.5 if row % 2 else 0.0)) / float(count) - 0.008, z - area.size.y / float(rows) + 0.02, 0.016, area.size.y / float(rows)), y, look.deck_ink)
		"flags":
			for edge: Rect2 in [Rect2(area.position + Vector2.ONE * 0.12, Vector2(area.size.x - 0.24, 0.03)), Rect2(Vector2(area.position.x + 0.12, area.end.y - 0.15), Vector2(area.size.x - 0.24, 0.03)), Rect2(area.position + Vector2.ONE * 0.12, Vector2(0.03, area.size.y - 0.24)), Rect2(Vector2(area.end.x - 0.15, area.position.y + 0.12), Vector2(0.03, area.size.y - 0.24))]: sheet.rect(edge, y, look.deck_ink)
		_:
			var step := 0.34
			var row := 0
			var z := area.position.y + 0.2
			while z < area.end.y - 0.12:
				var x := area.position.x + (0.2 if row % 2 == 0 else 0.2 + step * 0.5)
				while x < area.end.x - 0.12:
					sheet.round_spot(Vector2(x, z), 0.085, y, look.deck_ink, 10)
					x += step
				z += step * 0.8
				row += 1
