extends RefCounted
## What a level's talks draw with, got ready once while the level loads (presentation/level_talk.gd) and shared by every
## sticker and every close view of it, so neither the first line nor the first big moment waits for anything: the
## characters' drawings, loaded behind the loading card, the stickers' white edge, and what stands about in the stage as
## the boxes of its single pieces.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
const HoseRun = preload("res://presentation/kit/hose_run.gd")
const Talker = preload("res://presentation/kit/talker.gd")
## Smaller than this (m, corner to corner) a piece hides nobody.
const TINY := 0.05
## A pip's body for clear(): [how high (m), how far to each side], over the floor and the low edges it stands on. It is felt
## for this many ways round.
const ROUND := [[0.16, 0.24], [0.36, 0.33], [0.66, 0.33]]
const SPOKES := 10

## How often the stage's pieces were looked up (a test reads it: never as a talk goes on).
var gathered := 0
var _pictures := {}
var _asked := {}
var _edges := {}
## The stage's meshes: {"mesh", "at": where it stood, "parts": its pieces [transform, box], "found": [[its box in the world,
## into its own space, its own box, its mesh], ...]}. Nothing one can see through is among them.
var _things: Array[Dictionary] = []
## The pipes that run through it: [its mesh, its centre line, where it stood].
var _runs: Array = []
var _seen_as: Array = []

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for path: String in _asked: LazyScripts.drop(path)

## Loads a drawing ahead, behind whatever is on screen: from the next frame on, never in the middle of a screen's setup. A
## load that setup waits for runs what others put off, and theirs would be done too early.
func ask(path: String) -> void:
	if _pictures.has(path) or _asked.has(path) or not ResourceLoader.exists(path): return
	_asked[path] = true
	var frame: Signal = (Engine.get_main_loop() as SceneTree).process_frame
	if not frame.is_connected(_load_asked): frame.connect(_load_asked, CONNECT_ONE_SHOT)

func _load_asked() -> void:
	for path: String in _asked: LazyScripts.request(path)

## A drawing, null when there is none.
func picture(path: String) -> Texture2D:
	if _pictures.has(path): return _pictures[path]
	if _asked.erase(path): _pictures[path] = LazyScripts.take(path)
	else: _pictures[path] = LazyScripts.fetch(path) if ResourceLoader.exists(path) else null
	return _pictures[path]

## The white edge `wide` (a share of the sticker) drawn by `code`: one shader, one material for each width.
func edge(code: String, wide: float) -> ShaderMaterial:
	if _edges.has(wide): return _edges[wide]
	var made := ShaderMaterial.new()
	if _edges.is_empty():
		made.shader = Shader.new()
		made.shader.code = code
	else: made.shader = (_edges.values()[0] as ShaderMaterial).shader
	made.set_shader_parameter("wide", wide)
	_edges[wide] = made
	return made

## Looks up what stands about in `world` in `stage`, once for each stage, and once more when its scenery has been folded;
## nobody in `without` counts, nor any character, there or on its way out (it would hide whoever comes to stand there). A folded batch counts as the pieces it draws, which the fold kept as the level loaded
## (kit/static_batch.gd PARTS_META).
func look_about(world: Node3D, stage: String, without: Array) -> void:
	var now := [world.get_instance_id(), stage, world.has_method("scenery_folding") and world.scenery_folding()]
	if now == _seen_as: return
	_seen_as = now
	gathered += 1
	_things.clear()
	_runs.clear()
	without = without + world.find_children("*", "Node3D", true, false).filter(func(node: Node) -> bool: return node is Talker)
	for mesh: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null and mesh.mesh.has_meta(HoseRun.RUN_META): _runs.append([mesh, mesh.mesh.get_meta(HoseRun.RUN_META), mesh.global_transform])
		if mesh.mesh == null or mesh.mesh.get_surface_count() == 0 or not solid(mesh.get_active_material(0)): continue
		if without.any(func(one: Node) -> bool: return one.is_ancestor_of(mesh)): continue
		var parts: Array = mesh.get_meta(StaticBatch.PARTS_META, [[Transform3D.IDENTITY, mesh.get_aabb()]])
		parts = parts.filter(func(part: Array) -> bool: return (part[1] as AABB).size.length() >= TINY)
		if parts.is_empty(): continue
		var thing := {"mesh": mesh, "parts": parts}
		_stand(thing)
		_things.append(thing)

static func _stand(thing: Dictionary) -> void:
	thing.at = thing.mesh.global_transform
	thing.found = []
	for part: Array in thing.parts:
		var own: Transform3D = thing.at * (part[0] as Transform3D)
		if own.basis.determinant() != 0.0: thing.found.append([own * (part[1] as AABB), own.affine_inverse(), part[1], part[3] if part.size() > 3 else thing.mesh.mesh])

## Whether `look` hides what is behind it: fog, water, glass and glow do not.
static func solid(look: Material) -> bool:
	if look is BaseMaterial3D: return look.transparency in [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR]
	if not look is ShaderMaterial or look.shader == null: return true
	var code: String = look.shader.code
	return not code.contains("blend_") and not code.contains("ALPHA")

## The pieces that meet `room`, where they stand now, for between().
func near(room: AABB) -> Array:
	var found: Array = []
	for thing: Dictionary in _things:
		# A leaf that was folded since stands where it stood.
		if is_instance_valid(thing.mesh) and thing.mesh.is_inside_tree():
			if not thing.mesh.is_visible_in_tree(): continue
			if thing.mesh.global_transform != thing.at: _stand(thing)
		for piece: Array in thing.found:
			if room.intersects(piece[0]): found.append(piece)
	return found

## Those of `pieces` (near()) that meet the smaller `room`.
static func within(pieces: Array, room: AABB) -> Array:
	return pieces.filter(func(piece: Array) -> bool: return room.intersects(piece[0]))

## Whether a pip at `at` would have nothing that is drawn there in its body: a rim, a post, a flower.
func clear(at: Vector3) -> bool:
	var wide: float = ROUND[1][1]
	for piece: Array in near(AABB(at + Vector3(-wide, ROUND[0][0], -wide), Vector3(wide * 2.0, ROUND[-1][0] - ROUND[0][0], wide * 2.0))):
		if _in_body(piece, at): return false
	return true

## Whether `piece` (near()) goes into the body of a pip at `at`, or is all inside it.
static func _in_body(piece: Array, at: Vector3) -> bool:
	var own: Transform3D = piece[1]
	var middle: Vector3 = (piece[0] as AABB).get_center() - at
	if middle.y > ROUND[0][0] and middle.y < ROUND[-1][0] and Vector2(middle.x, middle.z).length() < ROUND[1][1] and (piece[0] as AABB).size.length() < ROUND[1][1] * 2.0: return true
	var drawn: TriangleMesh = (piece[3] as Mesh).generate_triangle_mesh() if piece.size() > 3 else null
	if drawn == null: return false
	for ring: Array in ROUND:
		var from := at + Vector3(0, ring[0], 0)
		var last := from + Vector3(ring[1], 0, 0)
		for spoke in range(1, SPOKES + 1):
			var out := from + Vector3(ring[1], 0, 0).rotated(Vector3.UP, TAU * spoke / SPOKES)
			for line: Array in [[from, out], [last, out]]:
				if (piece[0] as AABB).intersects_segment(line[0], line[1]) != null and not drawn.intersect_segment(own * line[0], own * line[1]).is_empty(): return true
			last = out
	return false

## Points along the pipes within `far` (m) of `spot`, closer together than a face is wide.
func runs(spot: Vector3, far: float) -> PackedVector3Array:
	var found := PackedVector3Array()
	for run: Array in _runs:
		if is_instance_valid(run[0]) and run[0].is_inside_tree():
			if not run[0].is_visible_in_tree(): continue
			run[2] = run[0].global_transform
		var stands: Transform3D = run[2]
		for index in range(0, run[1].size(), 2):
			var point: Vector3 = stands * run[1][index]
			if point.distance_squared_to(spot) < far * far: found.append(point)
	return found

## Whether one of `pieces` (near()) stands between `eye` and `to`. One whose box somebody stands in (an arch, a lamp's arm,
## the water) does so only where it is really drawn.
static func between(pieces: Array, eye: Vector3, to: Vector3) -> bool:
	for piece: Array in pieces:
		if (piece[0] as AABB).intersects_segment(eye, to) == null: continue
		var own: Transform3D = piece[1]
		var box: AABB = piece[2]
		if not box.has_point(own * to):
			if box.intersects_segment(own * eye, own * to) != null: return true
		elif piece.size() > 3:
			# The mesh keeps its triangles once they were made.
			var drawn: TriangleMesh = (piece[3] as Mesh).generate_triangle_mesh()
			if drawn != null and not drawn.intersect_segment(own * eye, own * to).is_empty(): return true
	return false
