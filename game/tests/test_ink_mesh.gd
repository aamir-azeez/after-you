extends SceneTree
## kit/ink_mesh.gd, the one way flat vector art is kept as a mesh: the engine's
## own circle, polygon and line triangles, one mesh a key, a cap that draws
## live, and the three places that use it (the Pollen mark, the Play with your
## friend icon, the seed timer's road).
const InkMesh = preload("res://presentation/kit/ink_mesh.gd")
const PollenMark = preload("res://presentation/kit/pollen_mark.gd")
const FriendPlayIcon = preload("res://presentation/friend_play_icon.gd")
const SeedTimerBar = preload("res://presentation/seed_timer_bar.gd")

var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _check(okay: bool, message: String) -> void:
	checks += 1
	if not okay:
		failures += 1
		push_error(message)
		print("FAIL: " + message)

func _run() -> void:
	_shapes()
	await _keeping()
	await _users()
	print("INK MESH: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _shapes() -> void:
	var pen := InkMesh.new()
	pen.draw_circle(Vector2(10, 10), 5.0, Color.RED, true, -1.0, true)
	# Godot's smooth circle: a 64 sided fan a quarter feather in, a feather ring round it.
	_check(pen.points.size() == 196 and pen.indices.size() == 576, "a smooth circle is a fan and a ring: %d, %d" % [pen.points.size(), pen.indices.size()])
	_check(pen.points[0].is_equal_approx(Vector2(14.6875, 10)) and pen.points[67].is_equal_approx(Vector2(15.9375, 10)), "its edge and feather sit where the engine puts them: %s %s" % [pen.points[0], pen.points[67]])
	_check(pen.colors[67].a == 0.0 and pen.colors[0] == Color.RED, "the feather fades out")
	var flat := InkMesh.new()
	flat.draw_set_transform(Vector2(4, 0), 0.0, Vector2(1, 0.5))
	flat.draw_circle(Vector2.ZERO, 2.0, Color.RED)
	_check(flat.points[0].is_equal_approx(Vector2(6, 0)) and flat.points[16].is_equal_approx(Vector2(4, 1)), "a set transform moves and squashes what follows")
	var square := PackedVector2Array([Vector2.ZERO, Vector2(8, 0), Vector2(8, 8), Vector2(0, 8)])
	var line := InkMesh.new()
	line.draw_polyline(square, Color.WHITE, 1.0, true)
	_check(line.points.size() == 38, "an open smooth line has its end caps: %d" % line.points.size())
	var loop := InkMesh.new()
	var ring := square.duplicate()
	ring.append(square[0])
	loop.draw_polyline(ring, Color.WHITE, 1.0, true)
	_check(loop.points.size() == 30, "a closed one has none: %d" % loop.points.size())
	_check(is_equal_approx(loop.points[0].distance_to(loop.points[1]), 0.5 * sqrt(2.0)), "a smooth one pixel line is half as wide inside its feather")
	var fill := InkMesh.new()
	fill.draw_colored_polygon(square, Color.BLUE)
	_check(fill.indices.size() == 6 and fill.mesh().get_surface_count() == 1, "a polygon is its triangles, in one surface")
	var whole: int = pen.indices.size()
	pen.draw_circle(Vector2(30, 10), 5.0, Color.RED, true, -1.0, true)
	_check(pen.mesh(196, whole).surface_get_array_index_len(0) == whole and pen.mesh().surface_get_array_len(0) == 392, "a mesh can stop where the drawing stood earlier")
	_check(InkMesh.new().mesh() == null, "nothing drawn is no mesh")

func _keeping() -> void:
	InkMesh.release()
	var canvas := Node2D.new()
	root.add_child(canvas)
	var painted := [0, 0]
	var paint := func(pen: Variant, at: Vector2) -> void:
		painted[1 if pen is CanvasItem else 0] += 1
		pen.draw_circle(at, 3.0, Color.RED)
	canvas.draw.connect(func() -> void:
		InkMesh.draw(canvas, "a", Vector2.ONE, paint)
		InkMesh.draw(canvas, "a", Vector2(9, 9), paint))
	canvas.queue_redraw()
	await process_frame
	await process_frame
	_check(painted == [1, 0] and InkMesh.kept_count() == 1, "one key is painted once and kept: %s" % [painted])
	var full := Node2D.new()
	root.add_child(full)
	full.draw.connect(func() -> void:
		for index: int in range(InkMesh.KEEP_LIMIT + 2): InkMesh.draw(full, index, Vector2.ZERO, paint))
	full.queue_redraw()
	await process_frame
	await process_frame
	_check(InkMesh.kept_count() == InkMesh.KEEP_LIMIT and painted[1] == 3, "past the limit it draws live and keeps no more: %d kept, %s" % [InkMesh.kept_count(), painted])
	InkMesh.release()
	_check(InkMesh.kept_count() == 0, "release lets every mesh go")
	canvas.queue_free()
	full.queue_free()

func _users() -> void:
	for side: float in [20.0, 20.0, 44.0]: root.add_child(PollenMark.make(side))
	await process_frame
	await process_frame
	_check(InkMesh.kept_count() == 2, "marks keep one mesh a size: %d" % InkMesh.kept_count())
	var icon := FriendPlayIcon.new()
	root.add_child(icon)
	await process_frame
	await process_frame
	_check(InkMesh.kept_count() == 3, "the icon keeps its resting look")
	icon.squish = 0.5
	icon.queue_redraw()
	await process_frame
	_check(InkMesh.kept_count() == 3, "and draws the easing squish live")
	var bar := SeedTimerBar.new()
	bar.size = Vector2(420, 66)
	root.add_child(bar)
	bar.set_remaining(60.0, 60.0)
	await process_frame
	await process_frame
	var first: int = bar._road_dots
	var road: ArrayMesh = bar._road
	_check(first > 20 and road.surface_get_array_len(0) == first * 196, "the road is one mesh of its dots: %d" % first)
	bar.set_remaining(59.99, 60.0)
	await process_frame
	_check(bar._road == road, "and is rebuilt only when a dot is passed")
	bar.set_remaining(30.0, 60.0)
	await process_frame
	_check(bar._road_dots < first and bar._road.surface_get_array_len(0) == bar._road_dots * 196, "passing dots cuts them off: %d of %d" % [bar._road_dots, first])
	bar.size = Vector2(300, 66)
	await process_frame
	await process_frame
	_check(bar._road.get_aabb().end.x < 300.0, "a resized track lays the road again")
