extends RefCounted
## The body under a floor in a "books" ground style (kit/surfaces.gd): the floor is the open page of a book, and under it
## lies the pile the book is on, sized from the floor's drawn shape and how high it stands. print_page() lays the page's
## printing on its top: lines of words, a drawn panel, a page number. One mesh each.
const Paper = preload("res://presentation/kit/paper.gd")
const PAGES := Color("f6ead0")
const PAGES_LINE := Color("dccaa4")
## Cover, title band and page-edge colours, turn about down the pile.
const COVERS := [Color("c9503f"), Color("2f7f86"), Color("e2a63c"), Color("4a5a94"), Color("7fae78"), Color("d98a76")]
const BAND := Color("f7e3ae")
## Every floor's pile goes this far (m) below the lowest page, at most this deep.
const UNDER := 0.9
const DEEPEST := 7.0
const BOARD := 0.045
const LIP := 0.05

static func build(shape: Array, style: Dictionary, height: float, parent: Node3D) -> void:
	var low := Vector2(INF, INF)
	var high := -low
	for r: Array in shape:
		low = low.min(Vector2(r[0], r[1]) / 100.0)
		high = high.max(Vector2(r[2], r[3]) / 100.0)
	var paper := Paper.new()
	var salt := RandomNumberGenerator.new()
	# Pages side by side at one height lie on one and the same pile.
	salt.seed = roundi(height * 100.0) + 11
	var depth := minf(height + UNDER, DEEPEST)
	var y := -0.02
	var count := 0
	while y > -depth:
		var thick := 0.30 if count == 0 else salt.randf_range(0.26, 0.52)
		var pull := 0.0 if count == 0 else salt.randf_range(0.02, 0.12)
		var push := 0.0 if count == 0 else salt.randf_range(0.02, 0.16)
		var spine := count > 0 and salt.randf() < 0.62
		var cover: Color = style.get("cover", COVERS[0]) if count == 0 else COVERS[(count + int(height * 3.0)) % COVERS.size()]
		_book(paper, Vector2(low.x + pull, low.y + push), Vector2(high.x - push, high.y - pull), y, y - thick, cover, spine, salt)
		y -= thick
		count += 1
	paper.done(parent, "BookPile")

## One closed book lying flat from `top` down to `foot`: two boards, the pages set back between them, and either its spine
## or its page edges to the front.
static func _book(paper: Paper, low: Vector2, high: Vector2, top: float, foot: float, cover: Color, spine: bool, salt: RandomNumberGenerator) -> void:
	var dark := cover.darkened(0.12)
	for board: float in [top, foot + BOARD]: paper.box(Vector3(low.x, board - BOARD, low.y), Vector3(high.x, board, high.y), cover, dark)
	var from := Vector3(low.x + LIP, foot + BOARD, low.y + LIP)
	var to := Vector3(high.x - LIP, top - BOARD, high.y - LIP)
	paper.box(from, to, PAGES, PAGES)
	var lines := maxi(2, roundi((to.y - from.y) / 0.055))
	for line in range(1, lines):
		var at := lerpf(from.y, to.y, float(line) / float(lines))
		if not spine: paper.wall(Vector2(from.x, to.z + 0.002), Vector2(to.x, to.z + 0.002), at - 0.006, at + 0.006, PAGES_LINE)
		paper.wall(Vector2(to.x + 0.002, to.z), Vector2(to.x + 0.002, from.z), at - 0.006, at + 0.006, PAGES_LINE)
	if not spine: return
	paper.wall(Vector2(low.x, high.y - 0.004), Vector2(high.x, high.y - 0.004), foot, top, cover)
	# The spine's bands and title.
	var width := high.x - low.x
	for side: float in [0.05, 0.95]:
		var at := lerpf(low.x, high.x, side)
		paper.wall(Vector2(at - 0.03, high.y), Vector2(at + 0.03, high.y), foot + 0.012, top - 0.012, BAND)
	var words := salt.randi_range(2, 4)
	var x := low.x + width * 0.5 - float(words) * 0.16
	for _word in range(words):
		var long := salt.randf_range(0.14, 0.30)
		paper.wall(Vector2(x, high.y), Vector2(x + long, high.y), lerpf(foot, top, 0.40), lerpf(foot, top, 0.62), BAND)
		x += long + 0.07

## The page printed on the floor: `keep` are rects (cm) it leaves blank.
static func print_page(shape: Array, style: Dictionary, parent: Node3D) -> void:
	var ink: Color = style.get("ink", Color("b9a888"))
	var paper := Paper.new()
	for r: Array in shape:
		var area := Rect2(float(r[0]), float(r[1]), float(r[2] - r[0]), float(r[3] - r[1]))
		area = Rect2(area.position / 100.0, area.size / 100.0).grow(-0.22)
		if area.size.x < 0.5 or area.size.y < 0.5: continue
		var salt := RandomNumberGenerator.new()
		salt.seed = int(r[0]) * 31 + int(r[1])
		_frame(paper, area, ink)
		_words(paper, area.grow(-0.16), ink, salt)
	paper.done(parent, "PagePrint")

static func _frame(paper: Paper, area: Rect2, ink: Color) -> void:
	var line := 0.018
	for edge: Rect2 in [Rect2(area.position, Vector2(area.size.x, line)), Rect2(area.position + Vector2(0, area.size.y - line), Vector2(area.size.x, line)), Rect2(area.position, Vector2(line, area.size.y)), Rect2(area.position + Vector2(area.size.x - line, 0), Vector2(line, area.size.y))]:
		paper.rect(edge, 0.003, ink.lerp(Color("f6ead0"), 0.25))

## Rows of words in short paragraphs, two columns on a wide page.
static func _words(paper: Paper, area: Rect2, ink: Color, salt: RandomNumberGenerator) -> void:
	var columns := maxi(1, roundi(area.size.x / 2.6))
	var width := (area.size.x - 0.24 * float(columns - 1)) / float(columns)
	for column in range(columns):
		var left := area.position.x + float(column) * (width + 0.24)
		var y := area.position.y
		var row := 0
		var ends := salt.randi_range(3, 5)
		while y < area.end.y - 0.05:
			var x := left + (0.18 if row == 0 else 0.0)
			var stop := left + width * (salt.randf_range(0.35, 0.7) if row == ends else 1.0)
			while x < stop - 0.06:
				var long := minf(salt.randf_range(0.08, 0.26), stop - x)
				paper.rect(Rect2(x, y, long, 0.045), 0.003, ink)
				x += long + 0.055
			row += 1
			y += 0.145
			if row > ends:
				row = 0
				ends = salt.randi_range(3, 5)
				y += 0.13
	return
