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
##   drawn line ends within LinkSockets.ON of a socket, and that socket lies on a
##   visible triangle of the control's own model at the control's end and of the
##   crossing's own model at the other (the world's link_models: never a floor, a
##   trim, a letter tile, another crossing's rail or a neighbouring prop), on the
##   side that faces the link; each end's last segment is at least
##   LinkSockets.MIN_END long (no pinch), and the drawn line keeps clear of every
##   mesh but where it meets its sockets; an end on a part that moves follows it
##   (moved, the drawn end stays on its socket);
## - every winch, crank or lever drawn as a winch whose crossing a clear straight
##   run reaches has its rope: only a prop or a bridge across the run, a line too
##   long or not clean, another link crossing it or a shared crossing may leave it with none;
## - every drawn line is short and clean (LinkChooser.verdict on the line as drawn: a
##   rope or chain as it hangs off its drum, a pipe socket to socket): at most
##   LinkChooser.LINK_MAX, one bend at most and no hairpin or zigzag, never on or
##   low over floor people walk past each end's stub, a pipe never in the air; what
##   sits round each end (a pipe's collar, an eye's plate) lies on its model
##   (LinkSockets.covers); a winch's line leaves the coil it winds on and
##   is the line that part winds (a chain off a chain drum); a control whose piece
##   already shows its own line (shown_by) draws no other;
## - with AFTER_YOU_NEEDS_PLACEMENT=<folder>, every pair that draws no line (but a row
##   of stones and a control at its crossing) is written to needs-placement.json
##   there, for the level helpers to bring its control to what it moves;
## - a pipe is one baked mesh, drawn once; only its bead runs, and only while a trip runs;
## - a bead starts when a control changes and never for the first snapshot;
## - a pair with no pipe or rope draws nothing (no strip, no ring): its letter marks tie the
##   control to what it moves (kit/pair_tags.gd: a tile or plate at what it moves, the
##   letter at the control in the pop-up, a ball pad's on a tile beside it).
## - every stage with pipes or letters has a committed bake (content/link_routes/),
##   the router's result as written by this suite, which a world opens the stage
##   from instead of routing (kit/control_links.gd); a stale or missing bake
##   fails here. An older version's bake, where it has one, must still be the one
##   its stage opens from, letters and all (_old_bakes).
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
## A pipe's line keeps this share of its radius from every triangle.
const CLEAR_SHARE := 0.85
## Along the line, a sample every this far (m).
const STEP := 0.04
## Triangles are looked up in cells this wide (m).
const CELL := 0.5
## Why a winch may have no rope to its crossing (the chooser's reasons for no clear straight run).
const WINCH_NO_ROPE := [LinkChooser.R_BLOCKED, LinkChooser.R_WALK, LinkChooser.R_FAR, LinkChooser.R_CROSS, LinkChooser.R_SHARED, LinkChooser.R_DRY, LinkChooser.R_ONE, LinkChooser.R_DOCK, LinkChooser.R_BENDS, LinkChooser.R_AIR]
## Where the sweep writes the pairs that draw no line (a folder), and the file it merges them into.
const PLACEMENT_ENV := "AFTER_YOU_NEEDS_PLACEMENT"
const PLACEMENT_FILE := "needs-placement.json"
## Pairs the router cannot lay yet, each with why (stage|control|crossing): a
## pair is never skipped quietly, so a new gap fails the suite until it is
## fixed or listed here, and one that gets fixed must come off this list.
const KNOWN_GAPS := {
	"the-wishing-well@3 go-on-ahead|ladder-step|well-ladder": "the bridge hangs below the cliff's edge, so no floor joins it to the step and a straight rope would run through the rock; the step's letter lies at both",
	"turn-of-the-tide@3 slack-water|basin|boom-jetty": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|basin|mole-steps": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|basin|sea-gate-out": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|basin|punt-ferry": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|basin|beach-catwalk": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|basin|quay-catwalk": "its terrace or quay is walled in by sea walls and props, so no way leads down to the water",
	"turn-of-the-tide@3 slack-water|boom-post-pad|boom-jetty": "the plate stands on its post out in the water and no surface joins the post to the jetty's end; it waits for the anchor post at the jetty's end",
	"turn-of-the-tide@3 slack-water|gate-bar|sea-gate-in": "the bar stands on its catwalk post, which the router does not count as a floor; it waits for the anchor post at the gate's end",
	"turn-of-the-tide@3 slack-water|punt-post-pad|punt-ferry": "the plate stands on its post, which the router does not count as a floor; it waits for the anchor post at the ferry's end",
}
## Pipes that run closer than CLEAR_SHARE of their radius to a mesh the router
## does not see yet (stage|control|crossing: why); like KNOWN_GAPS, none may
## be added quietly and one that gets fixed comes off.
const KNOWN_CLOSE := {}
## Where the drawn line meets its socket it may touch the model it plugs into:
## within this far (m, past the link's radius) of a socket the clearance check stops.
const SOCKET_SLACK := 0.06
var _seen_gaps: Array[String] = []
## The pairs that draw no line, for PLACEMENT_ENV.
var _placement: Array = []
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
	"journey": ["conservatory", "first-steps", "relay-isles", "long-way-home", "pip-school", "level-next"],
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
			_clean(world, kit, view, where)
			_note_placement(world, kit, key, str(stage.id))
			_raft(kit, where)
			_beads(world, kit, where)
			for laid: Dictionary in kit.links():
				if laid.style == "glow" and laid.has("dock"): print("LINKS undocked %s: %s to %s (%s)" % [where, laid.control, laid.gate, laid.dock])
				elif writing and laid.style != "glow": print("LINKS ends %s: %s to %s %s a %s b %s%s" % [where, laid.control, laid.gate, laid.style, laid.sockets.a.pos, laid.sockets.b.pos, " follows " + ",".join((laid.get("follows", []) as Array).map(func(f: Dictionary) -> String: return str(f.end))) if not (laid.get("follows", []) as Array).is_empty() else ""])
			for gap: Dictionary in kit.skipped():
				print("LINKS skipped %s: %s to %s (%s) %s" % [where, gap.control, gap.gate, gap.reason, gap.get("detail", "")])
		world.free()
	if not writing: _old_bakes()
	_write_placement()
	_check(stages > 0, "The sweep sees the chapters' stages: %d" % stages)
	print("CONTROL LINKS: %d pipes on %d stages, %d pairs skipped" % [links, stages, skipped])
	print("CONTROL LINKS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

## The stage's bake: written in a write run, else the committed one equals the
## router's result, is the one the world asks for, and loads back to it.
func _bake(kit: RefCounted, key: String, stage_id: String, where: String) -> void:
	if kit.links().is_empty() and kit.skipped().is_empty() and (kit._world.pair_tags.laid().asked as Array).is_empty(): return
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
	_check(FileAccess.file_exists(path), "%s: a stage with pipes or letters has its bake: %s" % [where, path])
	# A Windows checkout may turn the file's line ends into CRLF.
	var committed := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
	_check(ControlLinks.bakes_match(committed, text), "%s: the pipe bake matches the router (rewrite it with %s): %s" % [where, WRITE_ENV, path])
	_check(kit.reload(path) and kit.from_bake and ControlLinks.bakes_match(kit.bake_text(), text), "%s: the pipes load back from their bake: %s" % [where, path])

## The older versions of this group's chapters open each stage that has a bake
## file from it: its digest is the stage's, and its letter places were found for
## the rows the stage asks for. Only loads, so it stays fast.
func _old_bakes() -> void:
	ControlLinks.use_bakes = true
	var latest := latest_keys()
	for key: String in Registry.keys():
		var id := key.split("@")[0]
		var prefixes: Array = Array(_only.split(",")) if not _only.is_empty() else GROUPS[_group()]
		if key in latest or not (key in prefixes or id in prefixes): continue
		var level := Registry.definition(key)
		var baked: Array = level.stages.filter(func(stage: Dictionary) -> bool: return FileAccess.file_exists(ControlLinks.bake_path(key, str(stage.id))))
		if baked.is_empty(): continue
		var world: Node3D = Registry.world_script(key).new()
		root.add_child(world)
		world.set_process(false)
		world.load_level(level)
		for stage: Dictionary in baked:
			world.show_stage(stage)
			var kit: RefCounted = world.control_links
			kit.lay()
			var asked: Array = world.pair_tags.laid().asked
			_check(kit.from_bake and (asked.is_empty() or not kit.baked_tags(asked).is_empty()), "%s %s: the stage opens from its bake, letters too (rewrite it with %s): %s" % [key, stage.id, WRITE_ENV, ControlLinks.bake_path(key, str(stage.id))])
		world.free()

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
	_pure_clean()

## The short and clean rule on made-up lines: a floor 4 m square at 0, water past
## x 4.2 (its level -0.1), a deck over it.
func _pure_clean() -> void:
	var r := 0.045
	var on := LinkRoute.ROOF + r
	var surfaces := {
		"floors": [{"id": "quay", "y": 0.0, "pieces": [Rect2(0, 0, 4, 4)], "bounds": Rect2(0, 0, 4, 4)}],
		"decks": [{"rect": Rect2(6.0, 0.0, 1.0, 4.0), "y": 0.3, "low": 0.3}],
		"water": func(at: Vector2) -> Dictionary: return {"low": -0.1, "bed": -1.0} if at.x > 4.2 else {},
	}
	var cases := [
		["a pipe under the water", PackedVector3Array([Vector3(4.6, -0.3, 1), Vector3(5.8, -0.3, 1)]), false, ""],
		["a pipe down a wall", PackedVector3Array([Vector3(4.1, on, 1), Vector3(4.1, -1.0, 1)]), false, ""],
		["a pipe under a deck", PackedVector3Array([Vector3(6.5, 0.1, 0.2), Vector3(6.5, 0.1, 1.6)]), false, ""],
		["a pipe longer than a link", PackedVector3Array([Vector3(4.6, -0.3, 1), Vector3(6.4, -0.3, 1)]), false, LinkChooser.R_FAR],
		["a pipe across the floor", PackedVector3Array([Vector3(1.0, on, 1), Vector3(2.4, on, 1)]), false, LinkChooser.R_DRY],
		["a rope low over the floor", PackedVector3Array([Vector3(1.0, 0.45, 1), Vector3(2.4, 0.2, 1)]), true, LinkChooser.R_DRY],
		["a rope low over a deck", PackedVector3Array([Vector3(6.5, 0.6, 0.2), Vector3(6.5, 0.5, 1.6)]), true, LinkChooser.R_DRY],
		["a rope over the water", PackedVector3Array([Vector3(4.6, 0.4, 1), Vector3(5.8, 0.3, 1)]), true, ""],
		["a pipe in the air", PackedVector3Array([Vector3(4.6, 0.4, 1), Vector3(5.8, 0.3, 1)]), false, LinkChooser.R_AIR],
		["a pipe under the floors, over no water", PackedVector3Array([Vector3(2.0, -0.69, 4.5), Vector3(2.0, -0.69, 5.9)]), false, LinkChooser.R_AIR],
		["a hairpin", PackedVector3Array([Vector3(4.6, -0.3, 1), Vector3(5.0, -0.3, 1), Vector3(5.1, -0.3, 1.05), Vector3(5.0, -0.3, 1.1), Vector3(4.7, -0.3, 1.1)]), false, LinkChooser.R_BENDS],
		["a zigzag", PackedVector3Array([Vector3(4.6, -0.3, 1), Vector3(5.0, -0.3, 1), Vector3(5.0, -0.3, 1.15), Vector3(5.15, -0.3, 1.15), Vector3(5.15, -0.3, 1.0), Vector3(5.5, -0.3, 1.0)]), false, LinkChooser.R_BENDS],
		["two bends apart", PackedVector3Array([Vector3(4.6, -0.3, 1), Vector3(5.1, -0.3, 1), Vector3(5.1, -0.3, 1.5), Vector3(5.5, -0.3, 1.5)]), false, LinkChooser.R_BENDS],
		["one bend", PackedVector3Array([Vector3(4.6, -0.3, 1), Vector3(5.1, -0.3, 1), Vector3(5.1, -0.3, 1.6)]), false, ""],
	]
	for case: Array in cases:
		var got: Dictionary = LinkChooser.verdict(case[1], case[2], r, surfaces)
		_check(str(got.reason) == str(case[3]), "The rule judges %s: %s, wanted %s (%s)" % [case[0], "drawn" if str(got.reason).is_empty() else got.reason, "drawn" if str(case[3]).is_empty() else case[3], got.detail])
	# A collar round a pipe into a post thinner than it pokes past the post; on a wide face it sits.
	var collar := r * ControlLinks.COLLAR
	var post := _box_tris(Vector3.ZERO, Vector3(0.03, 0.5, 0.03))
	var wall := _box_tris(Vector3.ZERO, Vector3(0.03, 0.5, 0.5))
	_check(not LinkSockets.covers(post, Vector3(0.03, 0, 0), Vector3.LEFT, collar), "A collar wider than its post pokes past it")
	_check(LinkSockets.covers(wall, Vector3(0.03, 0, 0), Vector3.LEFT, collar), "A collar on a wide face sits on it")

## The triangles of a box centred `c` with half sizes `h`, outward faces.
static func _box_tris(c: Vector3, h: Vector3) -> Array:
	var found: Array = []
	for axis in range(3):
		for sign: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = sign
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			var mid := c + n * h[axis]
			found.append([mid - u - v, mid + u - v, mid + u + v])
			found.append([mid - u - v, mid + u + v, mid - u + v])
	return found

## Every pair has its pipe or an allowed reason; every control that has gates
## is accounted for.
func _coverage(world: Node3D, kit: RefCounted, view: Dictionary, where: String) -> void:
	var pairs := ControlLinks.pairs_of(view, world.control_links.skips(), ControlLinks.shown_by(world))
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
			var winch: bool = kit.is_winch(pair)
			_check(laid or (left.size() == 1 and (left[0].reason in ALLOWED or (winch and left[0].reason in WINCH_NO_ROPE))), "%s: %s has a pipe to %s or an allowed reason (%s)" % [where, pair.control, route.id, left])
			# A winch with no real link at all (a glow) has a reason only a blocked or too long run gives.
			if kit.is_winch(pair) and not route.has("spot"):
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

## No drawn link lies in a raft's swept footprint: where the current's raft rests
## at its moorings and glides between them (a moving mesh, so _clearance does not
## see it). Sampled every STEP along each line drawn, its radius grown by CLEAR_SHARE.
func _raft(kit: RefCounted, where: String) -> void:
	var swept: Array[Rect2] = kit.raft_swept()
	if swept.is_empty(): return
	var worst := ""
	for link: Dictionary in _drawn(kit):
		var grow := float(link.radius) * CLEAR_SHARE
		var pts: PackedVector3Array = link.dpts
		for index in range(1, pts.size()):
			var count := maxi(1, int(ceilf(pts[index - 1].distance_to(pts[index]) / STEP)))
			for s in range(count + 1):
				var p := pts[index - 1].lerp(pts[index], float(s) / float(count))
				for rect: Rect2 in swept:
					if rect.grow(grow).has_point(Vector2(p.x, p.z)) and worst.is_empty():
						worst = "pipe %s to %s at %s" % [link.control, link.gate, p]
	_check(worst.is_empty(), "%s: no pipe lies in the raft's swept footprint (%d footprints): %s" % [where, swept.size(), worst])

## The links drawn (a pair with nothing drawn has no line to keep clear).
static func _drawn(kit: RefCounted) -> Array:
	return kit.links().filter(func(link: Dictionary) -> bool: return link.style != "glow")

## No drawn link lies in the stage's real geometry, checked along the line drawn
## right up to its sockets.
func _clearance(world: Node3D, kit: RefCounted, where: String) -> void:
	var drawn_links := _drawn(kit)
	if drawn_links.is_empty(): return
	var box := AABB()
	var first := true
	for link: Dictionary in drawn_links:
		for p: Vector3 in link.dpts:
			if first:
				box = AABB(p, Vector3.ZERO)
				first = false
			else: box = box.expand(p)
	box = box.grow(1.0)
	var cells := _triangles(world, kit, box)
	for link: Dictionary in drawn_links:
		var radius: float = ControlLinks.rope_of(link) if link.style == "crank" else float(link.radius)
		var worst := INF
		var culprit := ""
		var at := Vector3.ZERO
		var along := 0.0
		var walked := 0.0
		var pts: PackedVector3Array = link.dpts
		var sockets: Dictionary = link.get("sockets", {})
		for index in range(1, pts.size()):
			var seg := pts[index - 1].distance_to(pts[index])
			var count := maxi(1, int(ceilf(seg / STEP)))
			for s in range(count + 1):
				var p := pts[index - 1].lerp(pts[index], float(s) / float(count))
				if _at_socket(link, sockets, p): continue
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

## Whether `p` of a drawn link lies where it meets one of its sockets.
static func _at_socket(link: Dictionary, sockets: Dictionary, p: Vector3) -> bool:
	for end: String in ["a", "b"]:
		var socket: Dictionary = sockets.get(end, {})
		if not socket.is_empty() and p.distance_to(socket.pos) <= float(link.radius) + SOCKET_SLACK: return true
	return false

## Every link end plugs into a socket on its own model: the drawn line ends within
## LinkSockets.ON of the socket; the socket lies on a visible triangle of the
## control's model (its end "a") or the crossing's (its end "b"), as the world
## names them (link_models), facing the link; the end's last segment is no pinch
## (LinkSockets.MIN_END); and an end on a part that moves follows it.
func _sockets(world: Node3D, kit: RefCounted, where: String) -> void:
	if kit.links().is_empty(): return
	var models: Dictionary = world.call(&"link_models")
	for link: Dictionary in kit.links():
		if link.style == "glow": continue
		var line: PackedVector3Array = link.get("dpts", link.pts)
		var sockets: Dictionary = link.get("sockets", {})
		for end: String in ["a", "b"]:
			var last := line.size() - 1
			var at: Vector3 = line[0] if end == "a" else line[last]
			var before: Vector3 = line[1] if end == "a" else line[last - 1]
			var id := str(link.control) if end == "a" else str(link.gate)
			var what := "%s: link %s to %s, its %s end at %s" % [where, link.control, link.gate, "control" if end == "a" else "crossing", at]
			_check(at.distance_to(before) >= LinkSockets.MIN_END - 0.001, "%s: its last segment is %.3f m, a pinch (at least %.2f m)" % [what, at.distance_to(before), LinkSockets.MIN_END])
			var socket: Dictionary = sockets.get(end, {})
			if socket.is_empty():
				_check(false, "%s has no socket on its model" % what)
				continue
			_check(at.distance_to(socket.pos) <= LinkSockets.ON, "%s is %.3f m from its socket %s" % [what, at.distance_to(socket.pos), socket.pos])
			# An end that follows a moving part is read where its part holds it now.
			var now: Vector3 = socket.pos
			for follow: Dictionary in link.get("follows", []):
				if follow.end == end and is_instance_valid(follow.get("node")): now = (follow.node as Node3D).global_transform * (follow.get("at", follow.local) as Vector3)
			var own := _own_triangles(kit, models.get(id, {}), now)
			var gap := INF
			var facing := false
			var moving := false
			var nearest := INF
			for tri: Array in own:
				var d := _distance(now, tri[0], tri[1], tri[2])
				nearest = minf(nearest, d)
				if d > LinkSockets.ON: continue
				if bool(tri[4]) or LinkSockets.front(tri[0], tri[1], tri[2]).dot(before - now) > 0.0: facing = true
				# Its part is that of its nearest triangle; the part a rope leaves (the
				# model's pull part, a drum) only turns in place.
				if d < gap: moving = bool(tri[3]) and not bool(tri[5])
				gap = minf(gap, d)
			_check(gap <= LinkSockets.ON, "%s: its socket %s is on no triangle of %s's own model (%d of them near, the nearest %.3f m off)" % [what, now, id, own.size(), nearest])
			_check(gap > LinkSockets.ON or facing, "%s: its socket %s is on the far side of %s's model, facing away from the link" % [what, now, id])
			if moving: _follows(kit, link, end, what)

## The visible triangles of `model` (a link_models entry) near `p`, each
## [a, b, c, whether it is on a part that moves, whether both its sides show,
## whether it is on the model's pull part], the kit's own meshes left out.
static func _own_triangles(kit: RefCounted, model: Dictionary, p: Vector3) -> Array:
	var found: Array = []
	var near := AABB(p, Vector3.ZERO).grow(0.3)
	var made: Array = kit.made()
	for root: Node in model.get("nodes", []):
		var meshes: Array = root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D: meshes.append(root)
		for node: Node in meshes:
			var mesh_node := node as MeshInstance3D
			if mesh_node.mesh == null or not mesh_node.is_visible_in_tree(): continue
			if made.any(func(holder: Node) -> bool: return is_instance_valid(holder) and (holder == node or holder.is_ancestor_of(node))): continue
			var xf := mesh_node.global_transform
			if not (xf * mesh_node.get_aabb()).intersects(near): continue
			var moving: bool = (model.get("moving", []) as Array).any(func(part: Node) -> bool: return part == node or part.is_ancestor_of(node))
			var both := LinkSockets.two_sided(mesh_node)
			var pull: Variant = model.get("pull")
			var pulls: bool = pull is Node and is_instance_valid(pull) and (pull == node or (pull as Node).is_ancestor_of(node))
			var faces := mesh_node.mesh.get_faces()
			for index in range(0, faces.size(), 3):
				found.append([xf * faces[index], xf * faces[index + 1], xf * faces[index + 2], moving, both, pulls])
	return found

## An end plugged into a part that moves follows it: the part moved, the drawn end
## is still on its socket (kit/control_links.gd follow), then put back.
func _follows(kit: RefCounted, link: Dictionary, end: String, what: String) -> void:
	var follow: Dictionary = {}
	for each: Dictionary in link.get("follows", []): if each.end == end: follow = each
	_check(not follow.is_empty() and is_instance_valid(follow.get("node")), "%s: its socket is on a part that moves, and the end does not follow it" % what)
	if follow.is_empty() or not is_instance_valid(follow.get("node")): return
	var node: Node3D = follow.node
	var kept := node.global_transform
	node.global_transform = Transform3D(kept.basis.rotated(Vector3.RIGHT, 0.2), kept.origin + Vector3(0.05, -0.3, 0.1))
	kit.follow_now()
	var socket: Vector3 = node.global_transform * (follow.local as Vector3)
	var drawn: Vector3 = kit.follow_end(link, end)
	_check(drawn.distance_to(socket) <= LinkSockets.ON, "%s: moved, the drawn end stays on its socket (%.3f m off)" % [what, drawn.distance_to(socket)])
	node.global_transform = kept
	kit.follow_now()

## The box round every link of the stage.
static func _box_of(kit: RefCounted) -> AABB:
	var box := AABB()
	var first := true
	for link: Dictionary in kit.links():
		for p: Vector3 in link.pts:
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	return box.grow(1.5)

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
	return p.distance_to(LinkSockets.closest_on_triangle(p, a, b, c))

## The real links drawn (none when every link is unlined), a bead on every pipe and nothing
## on any other link; a bead runs when its control changes. A pair with no line has its letter
## mark at the crossing it opens, so nothing else is drawn for it.
func _beads(world: Node3D, kit: RefCounted, where: String) -> void:
	if kit.links().is_empty(): return
	var meshes := 0
	var drawn := 0
	for node: Node in kit.made():
		meshes += node.find_children("Links", "MeshInstance3D", true, false).size()
		# Every drawn link piece, as the drawer names them: the baked body (Links), a rope's or pipe's
		# end riding a moving part (LinkEnd, itself in made()) and a chain's or pipe's moving leg (LinkLeg).
		for called: String in ["Links", "LinkEnd", "LinkLeg"]:
			drawn += node.find_children(called, "MeshInstance3D", true, false).size() + (1 if node.name == called and node is MeshInstance3D else 0)
		_check(node.find_children("Glow", "Node3D", true, false).is_empty() and node.find_children("Ring", "MeshInstance3D", true, false).is_empty() and node.find_children("Strip", "MeshInstance3D", true, false).is_empty(), "%s: no glow strip or ring is drawn" % where)
	var unlined: Array = kit.links().filter(func(laid: Dictionary) -> bool: return laid.style == "glow")
	var real: bool = unlined.size() < kit.links().size()
	_check(meshes <= 1 and (drawn > 0) == real, "%s: at most one baked mesh of the real links, and every drawn link piece counted, none without them (%d baked, %d drawn)" % [where, meshes, drawn])
	for laid: Dictionary in kit.links(): _check((laid.style == "pipe") == (laid.get("strip") is Node3D), "%s: only a pipe carries a bead (%s to %s)" % [where, laid.control, laid.gate])
	var tiles: Array[Dictionary] = world.pair_tags.tile_states()
	for laid: Dictionary in unlined:
		var marked := tiles.any(func(tile: Dictionary) -> bool: return tile.control == laid.control and (str(laid.gate) in tile.gates or str(laid.gate).replace("current:", "stop:") in tile.gates))
		_check(marked, "%s: %s to %s draws no line, so its letter at what it moves is its only tie" % [where, laid.control, laid.gate])
	_pipes(kit, where)
	# A piece made and never hung in the world outlives it, two more each time the level is opened.
	var loose := Array(Node.get_orphan_node_ids()).map(func(id: int) -> Node: return instance_from_id(id)).filter(func(node: Node) -> bool: return str(node.name).begins_with("Link") and node.get_parent() == null and not node.is_queued_for_deletion())
	_check(loose.is_empty(), "%s: every link piece made stands in the world (%s)" % [where, loose])

## Sets the control of `link` in `state` the way `index` 1 (on, used) or 0 (off) says; a pad is used going down.
func _flip(link: Dictionary, state: Dictionary, index: int) -> void:
	var on := index == 1
	match str(link.kind):
		"lever": state.levers[link.control] = on
		"pad": state.hold_pads[link.control] = on
		_:
			state.controls[link.control] = "x" if on else "y"
			state.optics.signals[link.control] = on

## A pipe's bead runs the whole way when its control is used, resting at the end with reduced motion.
func _pipes(kit: RefCounted, where: String) -> void:
	var piped: Array = kit.links().filter(func(laid: Dictionary) -> bool: return laid.style == "pipe")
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
	var pts: PackedVector3Array = link.get("dpts", link.pts)
	var nearest := INF
	for index in range(1, pts.size()): nearest = minf(nearest, Geometry3D.get_closest_point_to_segment(bead.position, pts[index - 1], pts[index]).distance_to(bead.position))
	_check(nearest < 0.01, "%s: the bead runs along the pipe of %s to %s (%.3f m off)" % [where, link.control, link.gate, nearest])
	kit.advance(ControlLinks.BEAD_MAX * 2.0)
	_check(not kit.moving() and not bead.visible, "%s: the bead ends its trip" % where)
	kit.forget()

# --- Short and clean ----------------------------------------------------------

## Every drawn line is short and clean, sits on its models at both ends, a winch's
## line leaves the part it winds on and matches it, and a control whose piece shows
## its own line draws no other (see the header).
func _clean(world: Node3D, kit: RefCounted, view: Dictionary, where: String) -> void:
	var drawn: Array = kit.links().filter(func(laid: Dictionary) -> bool: return laid.style != "glow")
	var shown: Dictionary = {}
	for pair: Array in ControlLinks.shown_by(world): shown[str(pair[0])] = true
	var per_control: Dictionary = {}
	for laid: Dictionary in drawn:
		per_control[laid.control] = int(per_control.get(laid.control, 0)) + 1
		_check(not shown.has(str(laid.control)), "%s: %s already shows its own line, and draws a %s to %s as well" % [where, laid.control, laid.style, laid.gate])
	for control: String in per_control: _check(int(per_control[control]) == 1, "%s: %s draws %d lines" % [where, control, per_control[control]])
	if drawn.is_empty(): return
	var surfaces := {"floors": kit._floors(view), "decks": LinkChooser.decks(view), "water": LinkChooser.water_of(world.get("waters"))}
	var models: Dictionary = world.call(&"link_models")
	for laid: Dictionary in drawn:
		var rope: bool = laid.style == "crank"
		var line: PackedVector3Array = laid.dpts
		var sockets: Dictionary = laid.get("sockets", {})
		var what := "%s: the %s of %s to %s" % [where, "line" if rope else "pipe", laid.control, laid.gate]
		# A rope or chain is judged as it hangs, from its drum to its eye's ring.
		var holds: Array[Vector3] = [line[0], line[1]]
		var judged := ControlLinks._sagged(holds) if rope else line
		var verdict: Dictionary = LinkChooser.verdict(judged, rope, ControlLinks.rope_of(laid) if rope else float(laid.radius), surfaces)
		_check(str(verdict.reason).is_empty(), "%s is short and clean (%.2f m): %s, %s" % [what, float(verdict.length), verdict.reason, verdict.detail])
		if sockets.is_empty(): continue
		var last := line.size() - 1
		for end: String in ["a", "b"]:
			var socket: Dictionary = sockets.get(end, {})
			if socket.is_empty(): continue
			var id := str(laid.control) if end == "a" else str(laid.gate)
			var pos: Vector3 = socket.pos
			var own := _own_triangles(kit, models.get(id, {}), pos)
			var into: Vector3
			var rim: float
			var fitting: String
			if not rope:
				into = (pos - (line[1] if end == "a" else line[last - 1])).normalized()
				rim = float(laid.radius) * ControlLinks.COLLAR
				fitting = "collar"
			elif end == "a":
				var on_coil := own.any(func(tri: Array) -> bool: return bool(tri[5]) and LinkSockets.closest_on_triangle(pos, tri[0], tri[1], tri[2]).distance_to(pos) < LinkSockets.ON)
				_check(on_coil, "%s: it leaves %s's own drum coil at %s" % [what, id, pos])
				continue
			else:
				into = -(socket.normal as Vector3)
				rim = ControlLinks.EYE_RIM
				fitting = "eye plate"
			_check(LinkSockets.covers(own, pos, into, rim), "%s: its %s at %s lies on %s's own model" % [what, fitting, pos, id])
		if rope:
			var model: Dictionary = models.get(str(laid.control), {})
			_check(str(laid.get("line", "rope")) == str(model.get("line", "rope")), "%s is a %s off a drum that winds %s" % [what, laid.get("line", "rope"), model.get("line", "rope")])

# --- Needs placement ----------------------------------------------------------

## Notes every pair of the stage that draws no line (PLACEMENT_ENV), but a row of
## stones (its row's line) and a control at its crossing: where its control and
## crossing stand and why no line is drawn.
func _note_placement(world: Node3D, kit: RefCounted, key: String, stage: String) -> void:
	if OS.get_environment(PLACEMENT_ENV).is_empty(): return
	var linked: Dictionary = {}
	for pair: Array in ControlLinks.shown_by(world): linked[str(pair[0])] = true
	for laid: Dictionary in kit.links():
		if laid.style != "glow": linked[str(laid.control)] = true
	var left: Array = kit.links().filter(func(laid: Dictionary) -> bool: return laid.style == "glow") + kit.skipped().filter(func(gap: Dictionary) -> bool: return not (gap.reason in [ControlLinks.ROW, ControlLinks.TOUCH]))
	for pair: Dictionary in left:
		var way := 0.0
		var pts: PackedVector3Array = pair.get("pts", PackedVector3Array())
		for index in range(1, pts.size()): way += pts[index - 1].distance_to(pts[index])
		_placement.append({"chapter": key, "stage": stage, "control": str(pair.control), "crossing": str(pair.gate), "distance": snappedf(kit.model_gap(str(pair.control), str(pair.gate)), 0.01), "way": snappedf(way, 0.01), "reason": str(pair.reason), "detail": str(pair.get("detail", pair.get("dock", ""))), "control_linked": linked.has(str(pair.control))})

## Writes this run's pairs (PLACEMENT_ENV) and merges every group's into PLACEMENT_FILE.
func _write_placement() -> void:
	var folder := OS.get_environment(PLACEMENT_ENV)
	if folder.is_empty(): return
	DirAccess.make_dir_recursive_absolute(folder)
	var part := folder.path_join("needs-placement-%s.json" % (_group() if not _group().is_empty() else "only"))
	var out := FileAccess.open(part, FileAccess.WRITE)
	out.store_string(JSON.stringify(_placement, "\t", true) + "\n")
	out.close()
	var all: Array = []
	for file: String in DirAccess.get_files_at(folder):
		if not (file.begins_with("needs-placement-") and file.ends_with(".json")): continue
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(file)))
		if read is Array: all.append_array(read)
	all.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return "%s %s %s %s" % [x.chapter, x.stage, x.control, x.crossing] < "%s %s %s %s" % [y.chapter, y.stage, y.control, y.crossing])
	var merged := FileAccess.open(folder.path_join(PLACEMENT_FILE), FileAccess.WRITE)
	merged.store_string(JSON.stringify(all, "\t", true) + "\n")
	merged.close()
	print("WROTE %s (%d pairs here, %d in all)" % [part, _placement.size(), all.size()])
