extends RefCounted
## What a level's talks draw with, got ready once while the level loads (presentation/level_talk.gd) and shared by every
## sticker and every close view of it, so neither the first line nor the first big moment waits for anything: the
## characters' drawings, loaded behind the loading card, the stickers' white edge, and what stands about in the stage as
## the boxes of its single pieces.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
## Smaller than this (m, corner to corner) a piece hides nobody.
const TINY := 0.05

## How often the stage's pieces were looked up (a test reads it: never as a talk goes on).
var gathered := 0
var _pictures := {}
var _asked := {}
var _edges := {}
## The stage's meshes: {"mesh", "at": where it stood, "parts": its pieces [transform, box], "found": [[its box in the world,
## into its own space, its own box], ...]}.
var _things: Array[Dictionary] = []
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
## nobody in `without` counts. A folded batch counts as the pieces it draws, which the fold kept as the level loaded
## (kit/static_batch.gd PARTS_META).
func look_about(world: Node3D, stage: String, without: Array) -> void:
	var now := [world.get_instance_id(), stage, world.has_method("scenery_folding") and world.scenery_folding()]
	if now == _seen_as: return
	_seen_as = now
	gathered += 1
	_things.clear()
	for mesh: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or without.any(func(one: Node) -> bool: return one.is_ancestor_of(mesh)): continue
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
		if own.basis.determinant() != 0.0: thing.found.append([own * (part[1] as AABB), own.affine_inverse(), part[1]])

## The pieces that meet `room`, where they stand now, for between().
func near(room: AABB) -> Array:
	var found: Array = []
	for thing: Dictionary in _things:
		# A leaf that was folded since stands where it stood.
		if is_instance_valid(thing.mesh):
			if not thing.mesh.is_visible_in_tree(): continue
			if thing.mesh.global_transform != thing.at: _stand(thing)
		for piece: Array in thing.found:
			if room.intersects(piece[0]): found.append(piece)
	return found

## Whether one of `pieces` (near()) stands between `eye` and `to`. What somebody stands in (an arch, the water) hides nobody.
static func between(pieces: Array, eye: Vector3, to: Vector3) -> bool:
	for piece: Array in pieces:
		if (piece[0] as AABB).intersects_segment(eye, to) == null: continue
		var own: Transform3D = piece[1]
		var box: AABB = piece[2]
		if not box.has_point(own * to) and box.intersects_segment(own * eye, own * to) != null: return true
	return false
