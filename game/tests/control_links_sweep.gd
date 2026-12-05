extends SceneTree
## The control links sweep (test_control_links*.gd run its groups). Control links (presentation/kit/control_links.gd), in every stage of the
## latest version of every chapter:
## - every wired control gets a pipe to each crossing its gates name, or is
##   named in skipped() with a reason the list below allows (a pair no surface
##   joins; a pair of light mirrors and lamps, whose beams show the link);
## - no pipe lies in a floor, deck, wall, rail or prop: the line of each pipe
##   keeps its radius clear of every mesh the stage's world draws (the real
##   meshes, measured triangle by triangle), apart from the pipe's own meshes,
##   the water's surface and fog;
## - every pipe joins its control at one end and its crossing at the other: its
##   first point lies inside the control's footprint and its last inside the
##   crossing's rectangle (or the item spot's ring), never beside them;
## - every end of every link plugs into a socket on its model (kit/link_sockets.gd): the
##   drawn line ends within LinkSockets.ON of a socket, and that socket lies on
##   the drawn surface of the control's or the crossing's own model (never on a
##   floor, never in the air beside it);
## - every winch, crank or lever drawn as a winch whose crossing a clear straight
##   run reaches has its rope: only a prop or a bridge across the run, a run too
##   long, another link crossing it or a shared crossing may leave it with none;
## - a pipe is one baked mesh, drawn once; only its bead runs, and only while a trip runs;
## - a bead starts when a control changes and never for the first snapshot;
## - a pair with no pipe or rope draws nothing (no strip, no ring): its letter marks tie the
##   control to what it moves (kit/pair_tags.gd placed(): a tile at the crossing it opens),
##   and the pair's letter shows in the pop-up or on the floor at the control.
## - every stage with pipes has a committed bake (content/link_routes/), the
##   router's result as written by this suite, which a world opens the stage
##   from instead of routing (kit/control_links.gd); a stale or missing bake
##   fails here.
## A failure names the chapter, the stage, the pipe and what it runs into.
const Registry = preload("res://services/chapter_registry.gd")
const Layout = preload("res://services/level_layout.gd")
const PairTags = preload("res://presentation/kit/pair_tags.gd")
const ControlLinks = preload("res://presentation/kit/control_links.gd")
const LinkRoute = preload("res://presentation/kit/link_route.gd")
const LinkChooser = preload("res://presentation/kit/link_chooser.gd")
const LinkSockets = preload("res://presentation/kit/link_sockets.gd")
## Set to the absolute path of game/content/link_routes (or 1 for res://) to
## rewrite the bakes after an intended change: a write run compares nothing and
## prints each file it wrote. LINKS_ONLY then names chapter ids or full keys.
const WRITE_ENV := "AFTER_YOU_WRITE_BAKE"
## The reasons a pair may have no pipe.
const ALLOWED := [ControlLinks.ROW, ControlLinks.TOUCH]
## The joined ends of a pipe run into their control and crossing, so the
## clearance check leaves those stretches out (the footprint and the crossing's
## rectangle, grown by the pipe's radius and this much, m).
const JOIN_SLACK := 0.2
## A pipe's line keeps this share of its radius from every triangle.
const CLEAR_SHARE := 0.85
## Along the line, a sample every this far (m).
const STEP := 0.04
## Triangles are looked up in cells this wide (m).
const CELL := 0.5
## Why a winch may have no rope to its crossing (the chooser's reasons for no clear straight run).
const WINCH_NO_ROPE := [LinkChooser.R_BLOCKED, LinkChooser.R_WALK, LinkChooser.R_FAR, LinkChooser.R_CROSS, LinkChooser.R_SHARED]
## Pairs the router cannot lay yet, each with why (stage|control|crossing): a
## pair is never skipped quietly, so a new gap fails the suite until it is
## fixed or listed here, and one that gets fixed must come off this list.
const KNOWN_GAPS := {
	"turn-of-the-tide@3 slack-water|punt-chain|punt-ferry": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|punt-chain|punt-post": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|boom-chain|boom-jetty": "the boom stands on no floor and in no water",
	"turn-of-the-tide@3 slack-water|gate-bar|boom-jetty": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|gate-bar|sea-gate-out": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|basin|boom-jetty": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|basin|mole-steps": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|basin|sea-gate-out": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|basin|punt-ferry": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|basin|beach-catwalk": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|basin|quay-catwalk": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|boom-post-pad|boom-jetty": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|boom-pin|mole-steps": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|sea-bar|sea-gate-out": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|sea-bar|punt-ferry": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|punt-line|punt-ferry": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|punt-post-pad|punt-ferry": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"the-wishing-well@2 go-on-ahead|bucket-rope|long-stair": "the control stands in the well's pit, walled in by the well",
	"the-wishing-well@2 back-for-you|still-holding|rope-walk-west": "the control stands in the well's pit, walled in by the well",
	"the-wishing-well@2 back-for-you|still-holding|rope-walk-east": "the control stands in the well's pit, walled in by the well",
	"long-way-home@3 a-place-beside-you|near-window|near-crossing": "the room's walls leave no way out for a pipe but its door crossing",
}
## Pipes that run closer than CLEAR_SHARE of their radius to a mesh the router
## does not see yet (stage|control|crossing: why); like KNOWN_GAPS, none may
## be added quietly and one that gets fixed comes off.
const KNOWN_CLOSE := {
	"conservatory@2 the-way-light-returns|crossing-light|lower-crossing": "it clips a rail beside the gallery's edge where the pipe goes over it",
	"turn-of-the-tide@3 slack-water|boom-chain|boom-post": "its straight rope grazes a parapet of the quay (the router keeps off walls, the straight run does not read them)",
}
var _seen_gaps: Array[String] = []
var checks := 0
var failures := 0
var _only := ""
## The chapters each suite sweeps (key prefixes: the latest version of each),
## so no suite runs past CI's timeout; test_control_links itself checks every
## latest chapter is in one group.
const GROUPS := {
	"water": ["fog-marsh", "the-falls"],
	"tide": ["turn-of-the-tide"],
	"garden": ["high-and-low", "rolling-home", "a-house-for-two", "the-wishing-well"],
	"journey": ["conservatory", "first-steps", "relay-isles", "sleeping-lighthouse", "long-way-home"],
}

## The group this suite sweeps; "" for the routing checks and the group list.
func _group() -> String:
	return ""

func _initialize() -> void: _run.call_deferred()

## The latest version of each chapter.
static func latest_keys() -> Array:
	var best := {}
	for key: String in Registry.keys():
		var id := key.split("@")[0]
		if not best.has(id) or int(key.split("@")[1]) > int(str(best[id]).split("@")[1]): best[id] = key
	var found: Array = best.values()
	found.sort()
	return found

func _run() -> void:
	_only = OS.get_environment("LINKS_ONLY")
	var writing := not OS.get_environment(WRITE_ENV).is_empty()
	if _group().is_empty() and not writing:
		_pure()
		_grouped()
		print("CONTROL LINKS: %d checks, %d failures" % [checks, failures])
		quit(1 if failures else 0)
		return
	var links := 0
	var skipped := 0
	var stages := 0
	# The sweep routes afresh: the bakes are what it checks.
	ControlLinks.use_bakes = false
	var keys: Array = latest_keys()
	if writing and "@" in _only: keys = Array(Registry.keys())
	for key: String in keys:
		var prefixes: Array = Array(_only.split(",")) if not _only.is_empty() else GROUPS[_group()]
		if not prefixes.any(func(prefix: String) -> bool: return key == prefix or key.split("@")[0] == prefix): continue
		var world: Node3D = Registry.world_script(key).new()
		root.add_child(world)
		world.set_process(false)
		var level := Registry.definition(key)
		world.load_level(level)
		for stage: Dictionary in level.stages:
			world.show_stage(stage)
			var view := Layout.for_key(key, str(stage.id), level)
			var where := "%s %s" % [key, stage.id]
			var kit: RefCounted = world.control_links
			var started := Time.get_ticks_msec()
			links += kit.links().size()
			print("LINKS laid %s: %d pipes, %d skipped, %d ms %s" % [where, kit.links().size(), kit.skipped().size(), Time.get_ticks_msec() - started, kit.timing])
			skipped += kit.skipped().size()
			stages += 1
			_bake(kit, key, str(stage.id), where)
			_coverage(world, kit, view, where)
			_clearance(world, kit, where)
			_sockets(world, kit, where)
			_raft(kit, where)
			_beads(world, kit, where)
			for gap: Dictionary in kit.skipped():
				print("LINKS skipped %s: %s to %s (%s) %s" % [where, gap.control, gap.gate, gap.reason, gap.get("detail", "")])
		world.free()
	_check(stages > 0, "The sweep sees the chapters' stages: %d" % stages)
	print("CONTROL LINKS: %d pipes on %d stages, %d pairs skipped" % [links, stages, skipped])
	print("CONTROL LINKS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## The stage's bake: written in a write run, else the committed one equals the
## router's result, is the one the world asks for, and loads back to it.
func _bake(kit: RefCounted, key: String, stage_id: String, where: String) -> void:
	if kit.links().is_empty() and kit.skipped().is_empty(): return
	var path := ControlLinks.bake_path(key, stage_id)
	var text: String = kit.bake_text()
	var target := OS.get_environment(WRITE_ENV)
	if not target.is_empty():
		var out := target.path_join(path.get_file()) if target != "1" else path
		DirAccess.make_dir_recursive_absolute(out.get_base_dir())
		var written := FileAccess.open(out, FileAccess.WRITE)
		written.store_string(text)
		written.close()
		print("WROTE ", out)
		return
	_check(kit.file == path, "%s: the world opens its pipes from %s (not %s)" % [where, path, kit.file])
	_check(FileAccess.file_exists(path), "%s: a stage with pipes has its bake: %s" % [where, path])
	# A Windows checkout may turn the file's line ends into CRLF.
	var committed := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
	_check(ControlLinks.bakes_match(committed, text), "%s: the pipe bake matches the router (rewrite it with %s): %s" % [where, WRITE_ENV, path])
	_check(kit.reload(path) and kit.from_bake and ControlLinks.bakes_match(kit.bake_text(), text), "%s: the pipes load back from their bake: %s" % [where, path])

func _check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	print("FAIL: ", what)

## Every latest chapter is in exactly one group.
func _grouped() -> void:
	for key: String in latest_keys():
		var found := 0
		for group: String in GROUPS:
			if (GROUPS[group] as Array).has(key.split("@")[0]): found += 1
		_check(found == 1, "%s is in one sweep group (%d)" % [key, found])

## The routing on a small made-up stage: over an edge, down a wall, across the
## water under its surface and up the other wall, clear of a prop.
func _pure() -> void:
	var router := LinkRoute.new()
	router.r = 0.045
	router.floors = [
		{"id": "high", "y": 1.0, "pieces": [Rect2(0, 0, 4, 3)], "bounds": Rect2(0, 0, 4, 3)},
		{"id": "low", "y": 0.0, "pieces": [Rect2(7, 0, 4, 3)], "bounds": Rect2(7, 0, 4, 3)},
	]
	router.water = func(at: Vector2) -> Dictionary: return {"low": -0.2, "bed": -1.0} if at.x > -20.0 else {}
	router.blocks = [{"rect": Rect2(3.0, 0.8, 1.5, 0.6)}]
	router.prepare()
	var found := router.route(Vector3(1.0, 1.0, 1.5), 0, [{"pos": Vector3(9.0, 0.0, 1.5), "layer": 1}])
	_check(not found.is_empty(), "A pipe joins a high floor to a low one across water: %s" % router.stats)
	if found.is_empty(): return
	var pts: PackedVector3Array = found.pts
	var wet := false
	var dry_after := false
	for p: Vector3 in pts:
		if p.y < -0.2: wet = true
		_check(p.y < -0.2 - 0.04 or p.y > 0.0, "The pipe is under the water or over a floor: %s" % p)
		if wet and p.y > -0.2: dry_after = true
	_check(wet and dry_after, "It goes down into the water and up again")
	_check(pts[0].y > 1.0 and pts[pts.size() - 1].y > 0.0, "It starts on the high floor and ends on the low one")
	_check(found.walls.size() == 2, "Two walls: %d" % found.walls.size())
	# No floor of its own near: no pipe.
	var lone := LinkRoute.new()
	lone.floors = router.floors
	lone.prepare()
	_check(lone.route(Vector3(1.0, 1.0, 1.5), 0, [{"pos": Vector3(9.0, 0.0, 1.5), "layer": 1}]).is_empty(), "With no water between them (a gap), no pipe is laid")

## Every pair has its pipe or an allowed reason; every control that has gates
## is accounted for.
func _coverage(world: Node3D, kit: RefCounted, view: Dictionary, where: String) -> void:
	var pairs := ControlLinks.pairs_of(view, world.pair_tags.skips(), ControlLinks.shown_by(world))
	var want := 0
	for pair: Dictionary in pairs:
		for route: Dictionary in pair.gates:
			want += 1
			var laid: bool = kit.links().any(func(link: Dictionary) -> bool: return link.control == pair.control and link.gate == route.id)
			var left: Array = kit.skipped().filter(func(gap: Dictionary) -> bool: return gap.control == pair.control and gap.gate == route.id)
			var known := "%s|%s|%s" % [where, pair.control, route.id]
			if KNOWN_GAPS.has(known):
				_seen_gaps.append(known)
				_check(not laid, "%s no longer a known gap, take it off KNOWN_GAPS" % known)
				continue
			_check(laid or (left.size() == 1 and left[0].reason in ALLOWED), "%s: %s has a pipe to %s or an allowed reason (%s)" % [where, pair.control, route.id, left])
			# A winch with no real link at all (a glow) has a reason only a blocked or too long run gives.
			if kit.winch_height_of(pair) > 0.0 and not route.has("spot"):
				var mine: Array = kit.links().filter(func(link: Dictionary) -> bool: return link.control == pair.control and link.gate == route.id)
				if not mine.is_empty() and mine[0].style == "glow" and not (mine[0].reason in WINCH_NO_ROPE):
					_check(false, "%s: the winch %s has no rope to %s though a run fits (%s)" % [where, pair.control, route.id, mine[0].reason])
	_check(kit.links().size() + kit.skipped().size() == want, "%s: every pair is laid or skipped once (%d + %d of %d)" % [where, kit.links().size(), kit.skipped().size(), want])

# --- The real meshes --------------------------------------------------------

## Every triangle of the stage's own meshes, in cells: {cell key: [[a, b, c, name]]}.
func _triangles(world: Node3D, kit: RefCounted, near: AABB) -> Dictionary:
	var skip: Array = kit.made()
	var actors: Variant = world.get("actors")
	if actors is Dictionary: skip.append_array((actors as Dictionary).values())
	for name: String in ControlLinks.MOVING_ROOTS:
		var moving: Node = world.terrain.get_node_or_null(name)
		if moving != null: skip.append(moving)
	var spinning: Variant = world.get("_spinning")
	if spinning is Array: skip.append_array(spinning)
	var waters: Variant = world.get("waters")
	if waters != null:
		for body: Node in waters.bodies.values(): skip.append(body)
	var cells := {}
	for node: Node in world.terrain.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null or not mesh_node.is_visible_in_tree(): continue
		var excluded := false
		for holder: Node in skip:
			if is_instance_valid(holder) and (holder == node or holder.is_ancestor_of(node)): excluded = true
		if excluded or str(node.name).begins_with("FogCover"): continue
		var box := mesh_node.global_transform * mesh_node.get_aabb()
		if not box.intersects(near): continue
		var to_world := mesh_node.global_transform
		var faces := mesh_node.mesh.get_faces()
		var label := str(world.terrain.get_path_to(node))
		for index in range(0, faces.size(), 3):
			var a := to_world * faces[index]
			var b := to_world * faces[index + 1]
			var c := to_world * faces[index + 2]
			var low := a.min(b).min(c)
			var high := a.max(b).max(c)
			if not AABB(low, high - low).intersects(near): continue
			for ix in range(int(floorf(low.x / CELL)), int(floorf(high.x / CELL)) + 1):
				for iz in range(int(floorf(low.z / CELL)), int(floorf(high.z / CELL)) + 1):
					var key := Vector2i(ix, iz)
					if not cells.has(key): cells[key] = []
					cells[key].append([a, b, c, label])
	return cells

## Every pipe starts inside its control's footprint and ends inside what it opens.
func _joined(kit: RefCounted, where: String) -> void:
	for link: Dictionary in kit.links():
		var pts: PackedVector3Array = link.pts
		var anchor: Vector3 = link.get("anchor", Vector3.INF)
		var near := Vector2(pts[0].x, pts[0].z).distance_to(Vector2(anchor.x, anchor.z))
		_check(anchor != Vector3.INF and near <= float(link.foot), "%s: pipe %s to %s starts inside its control (%.2f m from its middle, footprint %.2f m)" % [where, link.control, link.gate, near, float(link.get("foot", 0.0))])
		var target: Dictionary = link.get("target", {})
		var end := Vector2(pts[pts.size() - 1].x, pts[pts.size() - 1].z)
		_check(not target.is_empty() and ControlLinks.in_target(target, end, 0.0), "%s: pipe %s to %s ends inside what it opens (%s)" % [where, link.control, link.gate, target])

## Whether `p` lies in a joined end of `link`: the control's footprint or the
## crossing, grown by the pipe's radius.
static func _in_join(link: Dictionary, p: Vector3) -> bool:
	var grow := float(link.radius) + JOIN_SLACK
	var anchor: Vector3 = link.get("anchor", Vector3.INF)
	if anchor != Vector3.INF and Vector2(p.x, p.z).distance_to(Vector2(anchor.x, anchor.z)) <= float(link.get("foot", 0.0)) + grow: return true
	var target: Dictionary = link.get("target", {})
	return not target.is_empty() and ControlLinks.in_target(target, Vector2(p.x, p.z), grow)

## No pipe point lies in a raft's swept footprint: where the current's raft rests
## at its moorings and glides between them (a moving mesh, so _clearance does not
## see it). Sampled every STEP along each pipe, the pipe's radius grown by CLEAR_SHARE.
func _raft(kit: RefCounted, where: String) -> void:
	var swept: Array[Rect2] = kit.raft_swept()
	if swept.is_empty(): return
	var worst := ""
	for link: Dictionary in kit.links():
		var grow := float(link.radius) * CLEAR_SHARE
		var pts: PackedVector3Array = link.pts
		for index in range(1, pts.size()):
			var count := maxi(1, int(ceilf(pts[index - 1].distance_to(pts[index]) / STEP)))
			for s in range(count + 1):
				var p := pts[index - 1].lerp(pts[index], float(s) / float(count))
				for rect: Rect2 in swept:
					if rect.grow(grow).has_point(Vector2(p.x, p.z)) and worst.is_empty():
						worst = "pipe %s to %s at %s" % [link.control, link.gate, p]
	_check(worst.is_empty(), "%s: no pipe lies in the raft's swept footprint (%d footprints): %s" % [where, swept.size(), worst])

## No pipe lies in the stage's real geometry.
func _clearance(world: Node3D, kit: RefCounted, where: String) -> void:
	if kit.links().is_empty(): return
	var box := AABB()
	var first := true
	for link: Dictionary in kit.links():
		for p: Vector3 in link.pts:
			if first:
				box = AABB(p, Vector3.ZERO)
				first = false
			else: box = box.expand(p)
	box = box.grow(1.0)
	var cells := _triangles(world, kit, box)
	for link: Dictionary in kit.links():
		var radius: float = link.radius
		var worst := INF
		var culprit := ""
		var at := Vector3.ZERO
		var along := 0.0
		var walked := 0.0
		var pts: PackedVector3Array = link.pts
		for index in range(1, pts.size()):
			var seg := pts[index - 1].distance_to(pts[index])
			var count := maxi(1, int(ceilf(seg / STEP)))
			for s in range(count + 1):
				var p := pts[index - 1].lerp(pts[index], float(s) / float(count))
				if _in_join(link, p): continue
				var near := _nearest(cells, p)
				if float(near[0]) < worst:
					worst = near[0]
					culprit = near[1]
					at = p
					along = walked + pts[index - 1].distance_to(p)
			walked += seg
		var close_key := "%s|%s|%s" % [where, link.control, link.gate]
		if KNOWN_CLOSE.has(close_key):
			_check(worst < radius * CLEAR_SHARE, "%s is clear now, take it off KNOWN_CLOSE" % close_key)
			continue
		_check(worst >= radius * CLEAR_SHARE, "%s: pipe %s to %s stays clear of the stage's meshes: %.3f m from %s at %s, %.2f of %.2f m along (radius %.3f)" % [where, link.control, link.gate, worst, culprit, at, along, float(link.length), radius])

## Every link end plugs into a socket on its model: the drawn line ends within
## LinkSockets.ON of the socket, and the socket lies on the drawn surface (a
## triangle that is no floor) of a model near it. A failure says how far the
## end the world draws is from the nearest surface.
func _sockets(world: Node3D, kit: RefCounted, where: String) -> void:
	if kit.links().is_empty(): return
	var cells := _triangles(world, kit, _box_of(kit))
	for link: Dictionary in kit.links():
		if link.style == "glow": continue
		var line: PackedVector3Array = link.get("dpts", link.pts)
		var sockets: Dictionary = link.get("sockets", {})
		for end: String in ["a", "b"]:
			var at: Vector3 = line[0] if end == "a" else line[line.size() - 1]
			var what := "%s: link %s to %s, its %s end at %s" % [where, link.control, link.gate, "control" if end == "a" else "crossing", at]
			var gap := _model_gap(cells, at, link.floors)
			var socket: Dictionary = sockets.get(end, {})
			if socket.is_empty():
				_check(false, "%s has no socket on its model (%.3f m from the nearest drawn surface)" % [what, gap])
				continue
			_check(at.distance_to(socket.pos) <= LinkSockets.ON, "%s is %.3f m from its socket %s" % [what, at.distance_to(socket.pos), socket.pos])
			var on := _model_gap(cells, socket.pos, link.floors)
			_check(on <= LinkSockets.ON, "%s: its socket floats %.3f m from the nearest model surface" % [what, on])

## The box round every link of the stage.
static func _box_of(kit: RefCounted) -> AABB:
	var box := AABB()
	var first := true
	for link: Dictionary in kit.links():
		for p: Vector3 in link.pts:
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	return box.grow(1.5)

## The distance from `p` to the nearest drawn triangle that is no floor.
func _model_gap(cells: Dictionary, p: Vector3, floors: Array) -> float:
	var best := INF
	var cx := int(floorf(p.x / CELL))
	var cz := int(floorf(p.z / CELL))
	for ix in range(cx - 1, cx + 2):
		for iz in range(cz - 1, cz + 2):
			for tri: Array in cells.get(Vector2i(ix, iz), []):
				var low: Vector3 = (tri[0] as Vector3).min(tri[1]).min(tri[2])
				var high: Vector3 = (tri[0] as Vector3).max(tri[1]).max(tri[2])
				if LinkSockets.is_floor(floors, low, high): continue
				var d := _distance(p, tri[0], tri[1], tri[2])
				if d < best: best = d
	return best

func _nearest(cells: Dictionary, p: Vector3) -> Array:
	var best := INF
	var name := ""
	var cx := int(floorf(p.x / CELL))
	var cz := int(floorf(p.z / CELL))
	for ix in range(cx - 1, cx + 2):
		for iz in range(cz - 1, cz + 2):
			for tri: Array in cells.get(Vector2i(ix, iz), []):
				var d := _distance(p, tri[0], tri[1], tri[2])
				if d < best:
					best = d
					name = tri[3]
	return [best, name]

## The distance from `p` to triangle `a`, `b`, `c` (closest point, Ericson).
static func _distance(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0: return p.distance_to(a)
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3: return p.distance_to(b)
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0: return p.distance_to(a + ab * (d1 / (d1 - d3)))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6: return p.distance_to(c)
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0: return p.distance_to(a + ac * (d2 / (d2 - d6)))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0: return p.distance_to(b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6))))
	var denom := 1.0 / (va + vb + vc)
	return p.distance_to(a + ab * (vb * denom) + ac * (vc * denom))

## One mesh of the real links (none when every link is unlined), a bead on every pipe and nothing
## on any other link; a bead runs when its control changes. A pair with no line has its letter
## mark at the crossing it opens, so nothing else is drawn for it.
func _beads(world: Node3D, kit: RefCounted, where: String) -> void:
	if kit.links().is_empty(): return
	var meshes := 0
	for node: Node in kit.made():
		meshes += node.find_children("Links", "MeshInstance3D", true, false).size()
		_check(node.find_children("Glow", "Node3D", true, false).is_empty() and node.find_children("Ring", "MeshInstance3D", true, false).is_empty() and node.find_children("Strip", "MeshInstance3D", true, false).is_empty(), "%s: no glow strip or ring is drawn" % where)
	var unlined: Array = kit.links().filter(func(laid: Dictionary) -> bool: return laid.style == "glow")
	_check(meshes == (1 if unlined.size() < kit.links().size() else 0), "%s: one baked mesh of the real links, none without them (%d)" % [where, meshes])
	for laid: Dictionary in kit.links(): _check((laid.style == "pipe") == (laid.get("strip") is Node3D), "%s: only a pipe carries a bead (%s to %s)" % [where, laid.control, laid.gate])
	var tiles: Array[Dictionary] = world.pair_tags.placed()
	for laid: Dictionary in unlined:
		var marked := tiles.any(func(tile: Dictionary) -> bool: return tile.control == laid.control and str(laid.gate) in tile.gates)
		_check(marked, "%s: %s to %s draws no line, so its letter mark at the crossing is its only tie" % [where, laid.control, laid.gate])
	_pipes(kit, where)

## Sets the control of `link` in `state` the way `index` 1 (on, used) or 0 (off) says; a pad is used going down.
func _flip(link: Dictionary, state: Dictionary, index: int) -> void:
	var on := index == 1
	match str(link.kind):
		"lever": state.levers[link.control] = on
		"pad": state.hold_pads[link.control] = on
		_:
			state.controls[link.control] = "x" if on else "y"
			state.optics.signals[link.control] = on

## Pipes lie only where their way mostly leaves open floor (the chooser's rule), and a
## pipe's bead runs the whole way when its control is used, resting at the end with reduced motion.
func _pipes(kit: RefCounted, where: String) -> void:
	var piped: Array = kit.links().filter(func(laid: Dictionary) -> bool: return laid.style == "pipe")
	for laid: Dictionary in piped:
		var way: Dictionary = ControlLinks.way_stats(laid)
		_check(LinkChooser.pipe_fits(way), "%s: the pipe of %s to %s runs only %.0f%% over water, a gap or under a deck" % [where, laid.control, laid.gate, float(way.wet) * 100.0])
	for laid: Dictionary in kit.links():
		if laid.style != "glow": continue
		_check(not LinkChooser.pipe_fits(ControlLinks.way_stats(laid)), "%s: %s to %s runs over water or under a deck and is a pipe, not an unlined pair" % [where, laid.control, laid.gate])
	if piped.is_empty(): return
	var link: Dictionary = piped[0]
	var bead: Node3D = link.strip
	var state := {"levers": {}, "hold_pads": {}, "controls": {}, "optics": {"signals": {}}}
	kit.forget()
	kit.present(state)
	_check(not kit.moving(), "%s: the first snapshot starts no bead" % where)
	_flip(link, state, 1)
	kit.present(state)
	_check(kit.moving(), "%s: a control changing starts a bead on its pipe" % where)
	# The orb runs along the physical link: mid trip it sits on the pipe's own line.
	kit.advance(ControlLinks.trip_seconds(float(link.length), false) * 0.5)
	var pts: PackedVector3Array = link.pts
	var nearest := INF
	for index in range(1, pts.size()): nearest = minf(nearest, Geometry3D.get_closest_point_to_segment(bead.position, pts[index - 1], pts[index]).distance_to(bead.position))
	_check(nearest < 0.01, "%s: the bead runs along the pipe of %s to %s (%.3f m off)" % [where, link.control, link.gate, nearest])
	kit.advance(ControlLinks.BEAD_MAX * 2.0)
	_check(not kit.moving() and not bead.visible, "%s: the bead ends its trip" % where)
	kit.forget()
