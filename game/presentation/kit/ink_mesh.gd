extends RefCounted
## Flat vector art kept as one mesh, so it costs one draw call instead of one
## (or three) a shape. A pen takes the same calls as a CanvasItem and builds
## the triangles the engine itself would (renderer_canvas_cull.cpp, Godot 4.7:
## the same 64 sided circle and 1.25 px antialiasing feather), so the picture
## does not change at any size or UI scale. A mesh is ready the moment it is
## made, takes modulate like any drawing, and needs no viewport or texture.
##
## Art that draws through it takes its pen untyped (a CanvasItem or a pen).
## InkMesh.draw() keeps one mesh a key for the session; a piece that changes
## often (seed_timer_bar.gd's road) keeps its own and builds it with mesh().

const LazyScripts = preload("res://services/lazy_scripts.gd")
const SessionRelease = preload("res://presentation/kit/session_release.gd")
const SCRIPT_PATH := "res://presentation/kit/ink_mesh.gd"
const FEATHER := 1.25
const SEGMENTS := 64
## Kept meshes at most. A window dragged through many sizes on desktop stops
## here and draws the rest live, rather than growing without end. Nothing is
## ever dropped early: a canvas item still shows the mesh it drew.
const KEEP_LIMIT := 256

static var _kept: Dictionary = {}

var points := PackedVector2Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var _at := Transform2D.IDENTITY

## Draws `paint`'s art with its origin at `origin` on `canvas`, from the mesh
## kept under `key`. paint(pen, origin) draws the art round `origin` on the pen
## it is given; the key names everything that changes the picture but `origin`.
static func draw(canvas: CanvasItem, key: Variant, origin: Vector2, paint: Callable) -> void:
	var found: ArrayMesh = _kept.get(key)
	if found == null:
		if _kept.size() >= KEEP_LIMIT:
			paint.call(canvas, origin)
			return
		var pen: RefCounted = LazyScripts.fetch(SCRIPT_PATH).new()
		paint.call(pen, Vector2.ZERO)
		found = pen.mesh()
		if found == null: return
		if _kept.is_empty(): SessionRelease.on_exit(LazyScripts.fetch(SCRIPT_PATH).release)
		_kept[key] = found
	canvas.draw_mesh(found, null, Transform2D(0.0, origin))

static func kept_count() -> int:
	return _kept.size()

static func release() -> void:
	_kept.clear()

## The triangles so far as a mesh (null when there are none). `vertex_count`
## and `index_count` cut it to what had been drawn at that point.
func mesh(vertex_count: int = -1, index_count: int = -1) -> ArrayMesh:
	if vertex_count < 0: vertex_count = points.size()
	if index_count < 0: index_count = indices.size()
	if index_count == 0: return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points.slice(0, vertex_count)
	arrays[Mesh.ARRAY_COLOR] = colors.slice(0, vertex_count)
	arrays[Mesh.ARRAY_INDEX] = indices.slice(0, index_count)
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made

func draw_set_transform(position: Vector2, rotation: float = 0.0, scale: Vector2 = Vector2.ONE) -> void:
	_at = Transform2D(rotation, scale, 0.0, position)

## Filled circles only, as all the art kept this way uses.
func draw_circle(position: Vector2, radius: float, color: Color, filled: bool = true, _width: float = -1.0, antialiased: bool = false) -> void:
	assert(filled)
	var reach := maxf(0.0, radius - FEATHER * 0.25) if antialiased else radius
	var round := PackedVector2Array()
	for step: int in range(SEGMENTS + 1): round.append(Vector2.from_angle(step * TAU / SEGMENTS))
	var fan := PackedVector2Array()
	var fan_colors := PackedColorArray()
	var fan_indices := PackedInt32Array()
	for step: int in range(SEGMENTS + 1):
		fan.append(position + round[step] * reach)
		fan_colors.append(color)
	fan.append(position)
	fan_colors.append(color)
	for step: int in range(SEGMENTS): fan_indices.append_array([SEGMENTS + 1, step, step + 1])
	_add(fan, fan_colors, fan_indices)
	if not antialiased: return
	var border := FEATHER
	if reach * 2.0 < 1.0: border *= reach
	var ring := PackedVector2Array()
	var ring_colors := PackedColorArray()
	for step: int in range(SEGMENTS + 1):
		ring.append(position + round[step] * reach)
		ring.append(position + round[step] * (reach + border))
		ring_colors.append(color)
		ring_colors.append(Color(color, 0.0))
	_strip(ring, ring_colors)

func draw_colored_polygon(polygon: PackedVector2Array, color: Color) -> void:
	var triangles := Geometry2D.triangulate_polygon(polygon)
	if triangles.is_empty(): return
	var fill := PackedColorArray()
	fill.resize(polygon.size())
	fill.fill(color)
	_add(polygon, fill, triangles)

## Lines of a set width (the engine's one pixel line strips are not built here).
func draw_polyline(line: PackedVector2Array, color: Color, width: float = -1.0, antialiased: bool = false) -> void:
	assert(width > 0.0)
	var count := line.size()
	if count < 2: return
	if antialiased:
		if width <= FEATHER * 2.0 + CMP: width *= 0.5
		elif width <= FEATHER * 4.0 + CMP: width = remap(width, FEATHER * 2.0, FEATHER * 4.0, width * 0.5, width - FEATHER * 0.5)
		else: width -= FEATHER * 0.5
	var loop := line[0].is_equal_approx(line[count - 1])
	var first := Vector2.ZERO
	for i: int in range(1, count):
		first = (line[i] - line[i - 1]).normalized()
		if not first.is_zero_approx(): break
	var last := Vector2.ZERO
	for i: int in range(count - 1, 0, -1):
		last = (line[i] - line[i - 1]).normalized()
		if not last.is_zero_approx(): break
	var border_size := FEATHER * minf(width, 1.0)
	var clear := Color(color, 0.0)
	# The solid middle strip and the two feathers, as [left, right] pairs.
	var middle := PackedVector2Array()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var middle_colors := PackedColorArray()
	var side_colors := PackedColorArray()
	var previous := Vector2.ZERO
	for i: int in range(count):
		var is_first := i == 0
		var is_last := i == count - 1
		var along := previous
		if not is_last:
			along = (line[i + 1] - line[i]).normalized()
			if along.is_zero_approx(): along = previous
		if is_first and loop: previous = last
		elif is_last and loop: previous = first
		var offset: Vector2
		if is_first and not loop: offset = first.orthogonal()
		elif is_last and not loop: offset = last.orthogonal()
		else: offset = _corner(along, previous)
		var edge := offset * (width * 0.5)
		var border := offset * border_size
		var at := line[i]
		if is_first and not loop and antialiased:
			var back := -along * border_size
			middle.append_array([at + edge + back, at - edge + back])
			left.append_array([at + edge + back, at + edge + back + border])
			right.append_array([at - edge + back, at - edge + back - border])
			middle_colors.append_array([clear, clear])
			side_colors.append_array([clear, clear])
		middle.append_array([at + edge, at - edge])
		left.append_array([at + edge, at + edge + border])
		right.append_array([at - edge, at - edge - border])
		middle_colors.append_array([color, color])
		side_colors.append_array([color, clear])
		if is_last and not loop and antialiased:
			var ahead := previous * border_size
			middle.append_array([at + edge + ahead, at - edge + ahead])
			middle_colors.append_array([clear, clear])
			# The end corners turn their seam to the edge corner (engine order).
			left.append_array([at + edge, at + edge + ahead + border, at + edge + ahead])
			right.append_array([at - edge, at - edge + ahead - border, at - edge + ahead])
		previous = along
	_strip(middle, middle_colors)
	if not antialiased: return
	if not loop:
		side_colors.append_array([color, clear, clear])
	_strip(left, side_colors)
	_strip(right, side_colors)

const CMP := 0.00001

static func _corner(along: Vector2, previous: Vector2) -> Vector2:
	var bisector := (previous * along.length() - along * previous.length()).normalized()
	var length := 1.0
	var bend := sin(atan2(bisector.cross(previous), bisector.dot(previous)))
	if not is_zero_approx(bend) and not along.is_equal_approx(previous):
		length = clampf(1.0 / bend, -3.0, 3.0)
	else:
		bisector = along.orthogonal()
	if bisector.is_zero_approx(): bisector = along.orthogonal()
	return bisector * length

func _strip(strip: PackedVector2Array, strip_colors: PackedColorArray) -> void:
	var triangles := PackedInt32Array()
	for i: int in range(strip.size() - 2): triangles.append_array([i, i + 1, i + 2])
	_add(strip, strip_colors, triangles)

func _add(shape: PackedVector2Array, shape_colors: PackedColorArray, triangles: PackedInt32Array) -> void:
	var base := points.size()
	points.append_array(_at * shape)
	colors.append_array(shape_colors)
	for index: int in triangles: indices.append(base + index)
