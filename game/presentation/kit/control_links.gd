extends RefCounted
## World kit: control links, how every control shows what it moves. The pairs
## are the stage's own control-to-gate wiring (kit/pair_tags.gd pairs_of: a
## lever, pad, selector or ball pad and each crossing its gates name, a light
## receiver and the crossing it opens), so a new level gets its links with no
## code of its own. kit/link_chooser.gd picks each one from the real geometry:
## - a rope (only where the control is itself drawn as a winch): its own drum's
##   thick rope to an eye on the crossing, where the straight run is short, clean
##   and over water or a drop, one line to a crossing, none across another;
## - a pipe, where the way kit/link_route.gd finds over the stage's surfaces
##   (along a floor, over each edge, down the wall, across the water, never through
##   a floor, deck, wall, rail or prop) runs a fair share over water or a gap, or
##   under a deck, never across open floor. It ends in a collar on its control and on what it
##   moves, or goes into the water or the wall, and a bead runs along it when the
##   control is used (style PIPE);
## - nothing at rest for every other pair: a soft glow lights the way and rings the
##   control and what it moves while the control is used, then fades (style GLOW, see _strip).
## A pair it cannot lay (no surface joins the control to its gate: a gap with no
## water under it) is left out and named by skipped(), the pair tags still tying its
## ends. Look: the level's "link" slot (content/dressing/prop_styles.gd; LOOKS
## below), which colours the rope, iron, timber, brass, pipe, fittings and the glow.
##
## Presentation only: built from the hashed stage and fed the snapshot;
## nothing here feeds the simulation, a recording or a checkpoint. Cost: the
## real links and pipes of a stage are baked once into one mesh (a surface per
## material) and never change; only a glow or a bead changes, and only while a trip runs.
const LinkRoute = preload("res://presentation/kit/link_route.gd")
const LinkChooser = preload("res://presentation/kit/link_chooser.gd")
const PairTags = preload("res://presentation/kit/pair_tags.gd")
const FloorSpots = preload("res://presentation/kit/floor_spots.gd")
const OwnerMark = preload("res://presentation/kit/owner_mark.gd")
const Props = preload("res://presentation/kit/props.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const WaterBodies = preload("res://presentation/kit/water_bodies.gd")
const DressingCatalog = preload("res://content/dressing/catalog.gd")
const PropStyles = preload("res://content/dressing/prop_styles.gd")
const CarriedItemKit = preload("res://presentation/kit/pieces/carried_item.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")

## The look of each style of the "link" slot: the rope, the iron of rods and caps, the timber of sheave posts, the brass of eyes,
## the clearance radius (m) a way keeps, the glow's colour and, where set, "wet_min": the share of a way over water a pipe needs and "order":
## the glow's draw order (GLOW_PRIORITY when unset; a look under a fog cover draws it over the cover, 0, so the rings keep their colour).
const LOOKS := {
	"workshop": {"rope": Color("ead7a4"), "iron": Color("4b5258"), "timber": Color("8a6238"), "brass": Color("c9a24a"), "pipe": Color("e0883f"), "fitting": Color("8a4f28"), "radius": 0.045, "light": Color("ffd666")},
	"harbour": {"rope": Color("d9c89a"), "iron": Color("3b4349"), "timber": Color("6e4f30"), "brass": Color("b88f3e"), "pipe": Color("e0883f"), "fitting": Color("8a4f28"), "radius": 0.045, "light": Color("9fe3f0")},
	"marsh": {"rope": Color("ead7a4"), "iron": Color("4b5258"), "timber": Color("8a6238"), "brass": Color("c9a24a"), "pipe": Color("e0883f"), "fitting": Color("8a4f28"), "radius": 0.045, "light": Color("ffd666"), "wet_min": 0.55, "order": 0},
}
const DEFAULT_STYLE := "workshop"
## Why a pair has no pipe of its own: its row of stones has one.
const ROW := "its row of stones shares the pipe"
## The other reasons a pair may have no pipe: the control stands at its
## crossing (nothing to run), or on no floor (a boat or a stone in the water).
const TOUCH := "the control and its crossing touch"
const AFLOAT := "the control stands on no floor"
## The control's own footprint (m), by what it is: a link runs into it. A pad's
## footprint is its radius plus PAD_FOOT.
const FOOT := {"lever": 0.3, "other": 0.4, "receiver": 0.55}
const PAD_FOOT := 0.05
## How far into its footprint a pipe's end reaches: this share of the footprint's
## radius from the control's middle, so it ends under the control's own body.
const START_IN := 0.45
## A pipe reaches this far (m) into the crossing it opens, and to within TARGET_FOOT
## of the middle of an item spot (the ring an item sits in).
const TARGET_IN := 0.05
const SPOT_FOOT := 0.3
## Margin kept round everything a pipe lies beside (m), beyond its radius.
const MARGIN := 0.1
## A pipe keeps this far (m, past its radius) from a raft's swept footprint, and
## its end stops this much further off the raft's side (a port).
const RAFT_GAP := 0.03
const RAFT_PORT := 0.05
## The ring round a moored raft a pipe's end lies in (m): reaches the corners of
## the raft's footprint grown by the pipe, so a pipe that stops at the raft's side is "in".
const RAFT_RING := 0.7
## Margin kept round a drawn mesh (m), beyond the pipe's radius.
const MESH_MARGIN := 0.08
## A mesh wider than this (m) is split into cells SPLIT wide (_split).
const BIG_MESH := 2.0
const SPLIT := 0.2
## The most indices of a mesh that is split (_split).
const MAX_SPLIT_INDICES := 24000
## The last try ends a pipe this near its crossing (m), where its foot is crowded.
const WIDE_REACH := 1.3
## The nodes under the terrain that hold the water kit's walls.
const WALL_ROOTS := ["Parapets", "SeaWalls", "WalledCrossings"]
## What moves with the snapshot (the current's hoists, buckets and arrows) is
## no ground a pipe keeps off: the same pipes lie whatever state is shown.
const MOVING_ROOTS := ["Current"]
## A bend's radius (m): along a surface, and the small elbow over an edge.
const BEND := 0.2
const ELBOW := 0.07
## The glow's trip: the whole strip along the way lights at once, fades in,
## holds and fades out (shares of the trip), over GLOW_BASE plus GLOW_PER_M per
## metre of way, kept between GLOW_MIN and GLOW_MAX (s); with reduced motion a
## still fade of GLOW_STILL. How wide the strip is, how far over the floor it
## lies (m), and the pulse rings at the control (its footprint grown by
## RING_SCALE) and at what it moves (at least RING_AT m across). Drawn before the
## fog sheet (kit/fog_cover.gd, priority -1), so fog covers it like everything else.
const GLOW_BASE := 1.0
const GLOW_PER_M := 0.1
const GLOW_MIN := 1.4
const GLOW_MAX := 2.6
const GLOW_STILL := 1.2
const GLOW_IN := 0.2
const GLOW_OUT := 0.35
const GLOW_WIDTH := 0.34
const GLOW_LIFT := 0.03
const GLOW_PRIORITY := -2
const RING_SCALE := 2.6
const RING_AT := 1.3
## A control and what it moves nearer than this (m) show one ring.
const RING_MERGE := 1.5
## The steepest a lit slope is (rise over run): a stair, never a drop down a wall.
const GLOW_SLOPE := 1.2
const SIDES := 8
## A pipe's fittings: a collar ring where it enters its control and where it meets what
## it moves, a strap every STRAP_EVERY along a run, a wall bracket every BRACKET_EVERY down a wall.
const COLLAR := 2.1
const COLLAR_LONG := 0.07
const STRAP_EVERY := 1.6
const BRACKET_EVERY := 0.7
## A pipe's bead: its speed (m/s) kept between these durations (s), and its radius (m).
const BEAD_SPEED := 5.0
const BEAD_MIN := 0.7
const BEAD_MAX := 1.6
const BEAD_RADIUS := 0.075
## The baked mesh's surfaces, one material each (a LOOKS key).
const SURFACES := ["rope", "iron", "timber", "brass", "pipe", "fitting"]
## A rope's radius (m).
const ROPE_RADIUS := 0.03
## Two straight links this near (m) seen from above count as crossing (_settle).
const CROSS_GAP := 0.35
## A crank's rope leaves its winch this high over the floor (the hawse, m), sags this
## much of its run in the middle, and a post holds it up where it runs longer than POST_RUN.
const SAG := 0.04
const POST_RUN := 2.4
## An eye on a crossing: how high its ring stands (m).
const EYE_Y := 0.12
## Where a stage's laid pipes are baked: one JSON file per chapter stage,
## {"digest", "links", "skipped"}, written by the control links sweep
## (tests/control_links_sweep.gd) from the same router. Routing costs seconds
## on a big stage, and the routes depend only on the level, so a stage opens
## from its bake and only routes when the bake is missing or its digest differs.
const BAKE_DIR := "res://content/link_routes/"
## Bump whenever the router would lay a pipe differently for the same level,
## so every bake falls back (logged) until it is rewritten.
const BAKE_VERSION := 5
## The numbers of a bake are compared to this far (m): the same router may land a
## last digit apart on another platform.
const BAKE_TOLERANCE := 0.0005
## Off in the sweep, which routes afresh to check the bakes.
static var use_bakes := true
## Bake files already found missing or stale, so each logs once.
static var _unbaked: Dictionary = {}

var _world: Node3D
var _links: Array[Dictionary] = []
var _skipped: Array[Dictionary] = []
## Controls whose floor no pipe leaves (every way tried): their other pairs are not searched again.
var _enclosed: Dictionary = {}
## How long the last build took, by step (ms), for a test to read.
var timing: Dictionary = {}
var _made: Array[Node] = []
var _holder: Node3D
var _trips: Array[Dictionary] = []
var _last: Dictionary = {}
var _style := DEFAULT_STYLE
## The stage plan waiting to be laid (prepare): the pipes are laid at the first
## look, after the world has drawn everything else of the stage.
var _view: Dictionary = {}
var _bake_file := ""
## Whether the last build took its pipes from the bake, and its digest.
var from_bake := false
var digest := ""
## The bake file and the stage the last build was asked for (a test reloads from them).
var file := ""
var _built_view: Dictionary = {}
var _built_radius := 0.0
var _built_pairs: Array[Dictionary] = []
## The boxes of the meshes and of the water kit's walls drawn before the
## scenery folded (before_fold).
var _unfolded: Array[Dictionary] = []
var _unfolded_walls: Array = []
var reduced_motion := false

func _init(world: Node3D = null) -> void:
	_world = world

## A new stage: the links and glows of the old one come down.
func clear() -> void:
	for node: Node in _made:
		if not is_instance_valid(node): continue
		if node.get_parent() != null: node.get_parent().remove_child(node)
		node.queue_free()
	_made.clear()
	_links.clear()
	_skipped.clear()
	_enclosed.clear()
	_trips.clear()
	_last.clear()
	_view = {}
	_bake_file = ""
	from_bake = false
	file = ""
	_holder = null

## The nodes this kit drew (the static fold leaves them whole).
func made() -> Array[Node]:
	return _made.duplicate()

## The scenery is about to fold into batches while the pipes still wait for
## the first look: notes the boxes of the meshes it draws now, which the
## batches no longer show apart (_mesh_blocks).
func before_fold() -> void:
	if _view.is_empty() or _world == null or _world.get("terrain") == null: return
	_unfolded = _live_meshes()
	_unfolded_walls = _walls()

## The stage's pairs: the pair tags' (a control and each crossing its gates
## name) and, for every control the current reads (a leg's wheel, and what
## its `when` or `stop` reads), a gate at each spot a leg starts from, since
## that control moves what rests there ({id: "current:<spot>", spot}). Used by
## the sweep too.
static func pairs_of(view: Dictionary, skips: Array = [], shown: Array = []) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for pair: Dictionary in PairTags.pairs_of(view, skips):
		found.append(pair.duplicate())
	var spots: Dictionary = {}
	for leg: Dictionary in view.get("current_legs", []):
		var ids: Array[String] = []
		if leg.has("control_id"): ids.append(str(leg.control_id))
		for key: String in ["when", "stop"]:
			if leg.get(key) is Dictionary:
				for id: String in PairTags.predicate_references(leg[key]):
					if id not in ids: ids.append(id)
		for id: String in ids:
			if not spots.has(id): spots[id] = []
			if str(leg.from) not in spots[id]: spots[id].append(str(leg.from))
	for id: String in spots:
		var input := PairTags.input_of(view, id)
		if input.is_empty(): continue
		var gates: Array = (spots[id] as Array).filter(func(spot: String) -> bool: return not PairTags.skipped(skips, id, "current:" + spot)).map(func(spot: String) -> Dictionary: return {"id": "current:" + spot, "spot": spot})
		if gates.is_empty(): continue
		var mine := found.filter(func(pair: Dictionary) -> bool: return pair.control == id)
		if mine.is_empty():
			found.append({"control": id, "entity": input.entity, "kind": input.kind, "group": input.group, "prompted": false, "gates": gates, "values": {}, "inputs": [], "index": found.size()})
		else: mine[0].gates = mine[0].gates + gates
	# A link some piece already shows physically (shown_by) gets no pipe.
	var kept: Array[Dictionary] = []
	for pair: Dictionary in found:
		pair.gates = (pair.gates as Array).filter(func(gate: Dictionary) -> bool: return not PairTags.skipped(shown, str(pair.control), str(gate.id)))
		if not (pair.gates as Array).is_empty(): kept.append(pair)
	return kept

## The [control, crossing] pairs that need no pipe: the world's pieces already
## link them physically (a lift's rope to its power spots, kit/new_pieces.gd
## shown_links; a crank's rope to its hoist, kit/pieces/current.gd), or the
## water level is their visible cause (a body's selector). Empty for a world with no new pieces.
static func shown_by(world: Node3D) -> Array:
	var pieces: Variant = world.get("new_pieces") if world != null else null
	var found: Array = pieces.shown_links() if pieces != null else []
	var current: Variant = world.get("_current_piece") if world != null else null
	if current != null: found.append_array(current.shown())
	# What moves because the water level changes needs no link: the water is the
	# visible cause. A control that sets a body's level (its selector) has none
	# drawn to what that level floats, sinks or covers.
	var waters: Variant = world.get("waters") if world != null else null
	if waters != null:
		for body: Dictionary in waters.water.get("bodies", []):
			if not str(body.get("selector", "")).is_empty(): found.append([str(body.selector), ""])
	return found

## The pipes laid this stage: {control, gate, pts (the centre line), under
## (1 where the pipe runs under a deck), length, group, kind, radius, walls}.
func links() -> Array[Dictionary]:
	_ensure_built()
	return _links

## The pairs no pipe could be laid for: {control, gate, reason}.
func skipped() -> Array[Dictionary]:
	_ensure_built()
	return _skipped

## What the pipes lie on the floor over: {rect, y, what}, which the pair tags
## keep off (a pipe's floor runs). Empty until the pipes are laid at the first
## present; the ownership marks, built first, are ground the pipes keep off.
func keep_clear() -> Array:
	var found: Array = []
	for link: Dictionary in _links:
		if str(link.style) == LinkChooser.GLOW: continue
		var pts: PackedVector3Array = link.pts
		var radius: float = link.radius
		for index in range(1, pts.size()):
			var a := pts[index - 1]
			var b := pts[index]
			if absf(a.y - b.y) > 0.05 or not _lies_on_floor(link, a): continue
			var low := Vector2(minf(a.x, b.x), minf(a.z, b.z))
			var high := Vector2(maxf(a.x, b.x), maxf(a.z, b.z))
			found.append({"rect": Rect2(low, high - low).grow(radius + 0.03), "y": a.y - radius, "what": "the link of %s" % link.control})
	return found

## Whether `at` of `link` is on a floor's top (not in the water).
static func _lies_on_floor(link: Dictionary, at: Vector3) -> bool:
	for floor: Dictionary in link.floors:
		if absf(at.y - (float(floor.y) + LinkRoute.ROOF + float(link.radius))) > 0.01: continue
		for piece: Rect2 in floor.pieces:
			if piece.grow(0.1).has_point(Vector2(at.x, at.z)): return true
	return false

# --- Building ---------------------------------------------------------------

## A new stage whose pipes are laid at the first look (present, links,
## skipped or keep_clear), when the world has drawn all it will: props, items
## and landings count as ground a pipe keeps off.
func prepare(view: Dictionary, bake_file := "") -> void:
	clear()
	_unfolded.clear()
	_unfolded_walls.clear()
	_view = view
	_bake_file = bake_file

func _ensure_built() -> void:
	if _view.is_empty(): return
	var view := _view
	var file := _bake_file
	_view = {}
	build(view, file)

## Where a chapter stage's pipes are baked.
static func bake_path(chapter_key: String, stage_id: String) -> String:
	return BAKE_DIR + "%s-%s.json" % [chapter_key, stage_id]

## Lays a pipe for every pair of `view` (the stage's plan) and bakes them. The
## routes come from the bake file `bake_file` when it was made from this very
## stage (its digest), else from the router (logged once in a debug build).
func build(view: Dictionary, bake_file := "") -> void:
	clear()
	if _world == null or _world.get("terrain") == null: return
	_style = str(_world.dressing.get("link", DEFAULT_STYLE)) if _world.get("dressing") != null else DEFAULT_STYLE
	if not LOOKS.has(_style): _style = DEFAULT_STYLE
	var look: Dictionary = LOOKS[_style]
	var radius := float(look.radius)
	var skips: Array = _world.pair_tags.skips()
	var shown := shown_by(_world)
	var pairs := pairs_of(view, skips, shown)
	if pairs.is_empty(): return
	timing = {}
	var clock := Time.get_ticks_msec()
	digest = _digest(view, skips, shown)
	file = bake_file
	_built_view = view
	_built_radius = radius
	_built_pairs = pairs
	if not (use_bakes and not bake_file.is_empty() and _load_bake(bake_file, radius, view)):
		var router := _router(view, radius)
		var spent: Dictionary = timing
		spent["router"] = Time.get_ticks_msec() - clock
		for pair: Dictionary in pairs:
			for route: Dictionary in pair.gates:
				_lay(view, router, pair, route, radius)
		_settle(view, router, radius)
		timing["pairs"] = Time.get_ticks_msec() - clock - int(timing.router)
		timing["spent"] = router.spent
	_attach(view, pairs)
	if _links.is_empty(): return
	_holder = Node3D.new()
	_holder.name = "ControlLinks"
	_world.terrain.add_child(_holder)
	_made.append(_holder)
	_bake(look)
	for index in range(_links.size()): _links[index]["strip"] = _strip(look, _links[index]) if str(_links[index].style) == LinkChooser.GLOW else (_bead(look) if str(_links[index].style) == LinkChooser.PIPE else null)

## Each laid pipe's two ends: the control it runs into (the middle of its
## footprint, `foot` m across) and the crossing or spot it opens (`target`),
## whether it was routed now or read from its bake.
func _attach(view: Dictionary, pairs: Array[Dictionary]) -> void:
	for link: Dictionary in _links:
		for pair: Dictionary in pairs:
			if str(pair.control) != str(link.control): continue
			for route: Dictionary in pair.gates:
				if str(route.id) != str(link.gate): continue
				link["anchor"] = _world.call(&"_pair_control_anchor", pair.entity)
				link["foot"] = foot_of(pair)
				link["target"] = target_of(view, route)

## The stage's floors as the router reads them (also what a baked pipe keeps).
func _floors(view: Dictionary) -> Array:
	var found: Array = []
	for island: Dictionary in view.get("islands", []):
		var pieces: Array = []
		for piece: Array in _world.call(&"drawn_pieces", island):
			pieces.append(_rect(piece))
		if pieces.is_empty(): pieces.append(_rect(island.rect_cm))
		var bounds: Rect2 = pieces[0]
		for piece: Rect2 in pieces: bounds = bounds.merge(piece)
		found.append({"id": str(island.id), "y": float(island.get("height_cm", 0)) / 100.0, "pieces": pieces, "bounds": bounds})
	return found

## The plan the router reads, from the stage and the world's own geometry.
func _router(view: Dictionary, radius: float) -> LinkRoute:
	var router := LinkRoute.new()
	router.r = radius
	router.floors = _floors(view)
	for route: Dictionary in view.get("bridges", []):
		var top := float(route.get("height_cm", route.get("from_height_cm", 0))) / 100.0
		router.crossings.append({"rect": _rect(route.rect_cm), "y": top, "low": top})
	for stair: Dictionary in view.get("stairs", []):
		var from := float(stair.get("from_height_cm", 0)) / 100.0
		var to := float(stair.get("to_height_cm", from * 100.0)) / 100.0
		router.crossings.append({"rect": _rect(stair.rect_cm).grow(0.1), "y": maxf(from, to), "low": minf(from, to)})
	var waters: Variant = _world.get("waters")
	if waters != null and not (waters.water as Dictionary).is_empty():
		var levels: Dictionary = waters.water_levels()
		router.water = func(at: Vector2) -> Dictionary:
			var body := WaterBodies.body_in(waters.water, at * 100.0)
			if body.is_empty(): return {}
			var low := INF
			for level: float in (levels.get(body, waters.levels_of(body)) as Dictionary).values(): low = minf(low, level)
			return {"low": low, "bed": WaterBodies.bed_in(waters.water, at * 100.0)}
	var clock := Time.get_ticks_msec()
	router.blocks = _blocks(view, radius)
	timing["blocks"] = Time.get_ticks_msec() - clock
	router.walls = _walls()
	timing["walls"] = Time.get_ticks_msec() - clock - int(timing.blocks)
	router.prepare()
	timing["prepare"] = Time.get_ticks_msec() - clock - int(timing.blocks) - int(timing.walls)
	return router

## The boxes of the walls, parapets and fenders the water kit built round the
## floors (kit/water_bodies.gd), in terrain space.
func _walls() -> Array:
	var found: Array = _unfolded_walls.duplicate()
	var folded := not _unfolded.is_empty()
	for name: String in WALL_ROOTS:
		var root: Node = _world.terrain.get_node_or_null(name)
		if root == null: continue
		for node: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh.mesh != null and not (folded and str(node.name).begins_with("StaticBatch")): found.append(mesh.global_transform * mesh.get_aabb())
	return found

static func _rect(r: Array) -> Rect2:
	return Rect2(Vector2(float(r[0]), float(r[1])) / 100.0, Vector2(float(r[2] - r[0]), float(r[3] - r[1])) / 100.0)

## What a pipe keeps clear of, grown by its radius and MARGIN: the scenery
## the marks and tags keep off (kit/floor_spots.gd) and the dressing's props.
## Each carries the id it belongs to, so a pipe may meet its own control.
func _blocks(view: Dictionary, radius: float) -> Array:
	var grow := radius + MARGIN
	var found: Array = []
	for thing: Dictionary in FloorSpots.scenery(view, _world, OwnerMark.reach_of("p1"), false):
		var entry := {"owner": str(thing.get("owner", ""))}
		if thing.has("y"): entry["y"] = thing.y
		if thing.has("rect"): entry["rect"] = (thing.rect as Rect2).grow(grow)
		elif thing.has("centre"): entry["centre"] = thing.centre; entry["radius"] = float(thing.radius) + grow
		else: continue
		found.append(entry)
	var heights: Dictionary = {}
	for island: Dictionary in view.get("islands", []): heights[str(island.id)] = float(island.get("height_cm", 0)) / 100.0
	if _world.get("dressing") != null and not (_world.dressing as Dictionary).is_empty():
		for spec: Dictionary in Props.expand(DressingCatalog.stage_props(_world.dressing, str(_world.call(&"_dressing_stage_id")))):
			var extent := Props.extent(spec)
			if bool(extent.get("flat", false)): continue
			var entry := {"owner": "", "rect": (extent.rect as Rect2).grow(grow)}
			if heights.has(str(spec.get("surface", ""))): entry["y"] = heights[str(spec.surface)]
			found.append(entry)
	found.append_array(_mesh_blocks(radius, heights.values()))
	# A raft rests at its moorings and glides between them: its whole swept
	# footprint is solid for a pipe in the water (the raft is a moving mesh, so
	# the mesh blocks above leave it out).
	for rect: Rect2 in raft_swept():
		found.append({"owner": "", "wet": true, "rect": rect.grow(radius + RAFT_GAP)})
	return found

## Where the current's raft lies as it rests at its moorings and glides between
## them (x, z metres), in every stage; empty when the stage's current is a hoist
## or there is none.
func raft_swept() -> Array[Rect2]:
	var piece: Variant = _world.get("_current_piece") if _world != null else null
	return piece.raft_swept() if piece != null else ([] as Array[Rect2])

## Item spot `id` as a moored raft's: {"centre", "rest" (the raft's footprint
## there), "ports": where a pipe may stop at its side, clear of every floor},
## or {} when no raft rests at the spot.
func _raft_spot(view: Dictionary, id: String) -> Dictionary:
	var piece: Variant = _world.get("_current_piece") if _world != null else null
	if piece == null: return {}
	var moored: Dictionary = piece.moorings()
	if not moored.has(id): return {}
	var at := Vector2((moored[id] as Vector3).x, (moored[id] as Vector3).z)
	var half: Vector2 = CarriedItemKit.FOOTPRINTS.raft / 2.0
	var reach := half + Vector2.ONE * (_built_radius + RAFT_GAP + RAFT_PORT)
	var floors := _floors(view)
	var ports: Array[Vector2] = []
	for offset: Vector2 in [Vector2(reach.x, 0), Vector2(-reach.x, 0), Vector2(0, reach.y), Vector2(0, -reach.y)]:
		var port := at + offset
		var dry := floors.any(func(floor: Dictionary) -> bool: return (floor.pieces as Array).any(func(piece_rect: Rect2) -> bool: return piece_rect.grow(LinkRoute.FOOT).has_point(port)))
		if not dry: ports.append(port)
	return {"centre": at, "rest": Rect2(at - half, half * 2.0), "ports": ports}

## The boxes of the meshes the world drew that stand over a floor (a prop, a
## pad, a pulley, a landing), whatever drew them, by height; the water, the
## walls (_walls), fog, the pips and this kit's own nodes are left out. Once
## the scenery has folded, its meshes are the ones noted by before_fold and the
## pieces drawn since.
func _mesh_blocks(radius: float, tops: Array) -> Array:
	var found: Array = []
	var meshes: Array[Dictionary] = _unfolded + _live_meshes(not _unfolded.is_empty())
	for entry: Dictionary in meshes:
		var mesh: Mesh = entry.mesh
		var box: AABB = (entry.xf as Transform3D) * mesh.get_aabb()
		var boxes: Array[AABB] = [box]
		if box.size.x > BIG_MESH or box.size.z > BIG_MESH: boxes = _split(mesh, entry.xf, tops)
		for part: AABB in boxes:
			found.append({"owner": "", "rect": Rect2(Vector2(part.position.x, part.position.z), Vector2(part.size.x, part.size.z)).grow(radius + MESH_MARGIN), "low": part.position.y, "high": part.end.y})
	return found

## The visible meshes under the terrain ({id, mesh, xf}), without the batches
## the fold made when `unbatched`.
func _live_meshes(unbatched := false) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var skip: Array = _made.duplicate()
	var waters: Variant = _world.get("waters")
	if waters != null:
		for body: Node in waters.bodies.values(): skip.append(body)
	for name: String in WALL_ROOTS:
		var root: Node = _world.terrain.get_node_or_null(name)
		if root != null: skip.append(root)
	for name: String in MOVING_ROOTS:
		var moving: Node = _world.terrain.get_node_or_null(name)
		if moving != null: skip.append(moving)
	var spinning: Variant = _world.get("_spinning")
	if spinning is Array: skip.append_array(spinning)
	# The pips move: no pipe keeps off where one stood.
	var actors: Variant = _world.get("actors")
	if actors is Dictionary: skip.append_array((actors as Dictionary).values())
	for node: Node in _world.terrain.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null or not mesh_node.is_visible_in_tree() or str(node.name).begins_with("FogCover"): continue
		if unbatched and str(node.name).begins_with("StaticBatch"): continue
		var excluded := false
		for holder: Node in skip:
			if is_instance_valid(holder) and (holder == node or holder.is_ancestor_of(node)): excluded = true
		if excluded: continue
		found.append({"id": node.get_instance_id(), "mesh": mesh_node.mesh, "xf": mesh_node.global_transform})
	return found

## A big mesh (a whole room's walls, a well, a mill) as the boxes of the
## triangles that stand up from its floor, in cells SPLIT wide, so a pipe may
## run across the open ground inside it. Flat floors and ceilings hold nothing.
func _split(mesh: Mesh, to_world: Transform3D, tops: Array) -> Array[AABB]:
	var size := 0
	if mesh is ArrayMesh:
		for surface in range(mesh.get_surface_count()):
			var indices: int = mesh.surface_get_array_index_len(surface)
			size += indices if indices > 0 else mesh.surface_get_array_len(surface)
	# Terrain-sized meshes stay one box (the walk over their triangles costs more than a stage's pipes).
	if size > MAX_SPLIT_INDICES: return [to_world * mesh.get_aabb()]
	var cells: Dictionary = {}
	var faces := mesh.get_faces()
	for index in range(0, faces.size(), 3):
		var a := to_world * faces[index]
		var b := to_world * faces[index + 1]
		var c := to_world * faces[index + 2]
		var low := a.min(b).min(c)
		var high := a.max(b).max(c)
		var first := Vector2i(int(floorf(low.x / SPLIT)), int(floorf(low.z / SPLIT)))
		var last := Vector2i(int(floorf(high.x / SPLIT)), int(floorf(high.z / SPLIT)))
		var count := (last.x - first.x + 1) * (last.y - first.y + 1)
		# A big flat face lying at a floor's top (the room's own floor) holds nothing.
		if high.y - low.y < 0.01 and count > 25 and tops.any(func(top: float) -> bool: return absf(low.y - top) < LinkRoute.ROOF + 0.005): continue
		if count > 6000: continue
		for ix in range(first.x, last.x + 1):
			for iz in range(first.y, last.y + 1):
				var key := Vector2i(ix, iz)
				if cells.has(key): cells[key] = [minf(cells[key][0], low.y), maxf(cells[key][1], high.y)]
				else: cells[key] = [low.y, high.y]
	# Neighbouring cells of one height make one box, along x then along z.
	var keys: Array = cells.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var rows: Array[Dictionary] = []
	for key: Vector2i in keys:
		var low: float = cells[key][0]
		var high: float = cells[key][1]
		var last: Dictionary = rows[-1] if not rows.is_empty() else {}
		if not last.is_empty() and int(last.z) == key.y and int(last.x1) == key.x - 1 and absf(float(last.low) - low) < 0.03 and absf(float(last.high) - high) < 0.03:
			last["x1"] = key.x
			last["low"] = minf(float(last.low), low)
			last["high"] = maxf(float(last.high), high)
		else: rows.append({"z": key.y, "x0": key.x, "x1": key.x, "low": low, "high": high})
	var found: Array[AABB] = []
	var open: Dictionary = {}
	for row: Dictionary in rows:
		var id := "%d,%d" % [row.x0, row.x1]
		var above: Dictionary = open.get(id, {})
		if not above.is_empty() and int(above.z1) == int(row.z) - 1 and absf(float(above.low) - float(row.low)) < 0.03 and absf(float(above.high) - float(row.high)) < 0.03:
			above["z1"] = row.z
		else:
			if not above.is_empty(): found.append(_cell_box(above))
			open[id] = {"x0": row.x0, "x1": row.x1, "z0": row.z, "z1": row.z, "low": row.low, "high": row.high}
	for id: String in open: found.append(_cell_box(open[id]))
	return found

static func _cell_box(run: Dictionary) -> AABB:
	return AABB(Vector3(float(run.x0) * SPLIT, run.low, float(run.z0) * SPLIT), Vector3(float(int(run.x1) - int(run.x0) + 1) * SPLIT, float(run.high) - float(run.low), float(int(run.z1) - int(run.z0) + 1) * SPLIT))

## Lays the link for control `pair` and crossing `route`, or names why not:
## a straight real link when the chooser finds one fit, else the way over the
## floors, along which only a glow runs (style GLOW). `forced`: the reason a
## real link is not wanted here (_settle), so the way is laid at once.
func _lay(view: Dictionary, router: LinkRoute, pair: Dictionary, route: Dictionary, radius: float, forced := "") -> void:
	var control := str(pair.control)
	var gate := str(route.id)
	var anchor: Vector3 = _world.call(&"_pair_control_anchor", pair.entity)
	var start_layer := _floor_at(router, Vector2(anchor.x, anchor.z), anchor.y, str(pair.entity.get("surface_id", "")))
	# A control on no floor (a post, a boat) stands in the water: its link starts there.
	var afloat := false
	if start_layer < 0 and router.water.is_valid() and not (router.water.call(Vector2(anchor.x, anchor.z)) as Dictionary).is_empty():
		start_layer = router.floors.size()
		afloat = true
	var ends: Array = []
	if route.has("spot"):
		ends = _spot_ends(view, router, str(route.spot))
	else:
		for end: Vector3 in _world.call(&"_pair_gate_anchors", route):
			var layer := _floor_at(router, Vector2(end.x, end.z), end.y, "", [str(route.get("from_surface", "")), str(route.get("to_surface", ""))])
			if layer >= 0: ends.append({"pos": Vector3(end.x, float(router.floors[layer].y), end.z), "layer": layer})
	if ends.is_empty():
		# A row of stepping stones shows one link for the whole row.
		var row := _links.any(func(link: Dictionary) -> bool: return link.control == control and link.row == str(route.get("from_surface", "")) + ">" + str(route.get("to_surface", "")))
		_skipped.append({"control": control, "gate": gate, "reason": ROW if row else "the crossing's ends are on no floor"})
		return
	var target := target_of(view, route)
	var why := forced
	var hawse := _winch_height(pair)
	# A control on no floor of its own still stands somewhere a straight link can start.
	var base_y := float(router.floors[start_layer].y) if start_layer >= 0 and start_layer < router.floors.size() else anchor.y
	var from := Vector3(anchor.x, base_y, anchor.z)
	var by_reach := ends.duplicate()
	by_reach.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return (x.pos as Vector3).distance_to(from) < (y.pos as Vector3).distance_to(from))
	for end: Dictionary in by_reach:
		if not forced.is_empty(): break
		var facts := LinkChooser.facts(router, from, end.pos, control, target.get("rect"))
		var pick := LinkChooser.choose(facts, route.has("spot"), hawse > 0.0)
		if str(pick.style) == LinkChooser.GLOW:
			if why.is_empty(): why = str(pick.reason)
			continue
		var run := PackedVector3Array([Vector3(from.x, from.y + LinkRoute.ROOF + radius, from.z), Vector3(end.pos.x, end.pos.y + LinkRoute.ROOF + radius, end.pos.z)])
		var straight := _finish(pair, run, anchor, target)
		if straight.is_empty():
			_skipped.append({"control": control, "gate": gate, "reason": TOUCH})
			return
		_record(pair, route, straight, str(pick.style), "", [], router, radius)
		_links[_links.size() - 1]["src"] = {"pair": pair, "route": route}
		_links[_links.size() - 1]["hawse"] = hawse
		return
	if start_layer < 0 or afloat:
		_skipped.append({"control": control, "gate": gate, "reason": AFLOAT})
		return
	if _enclosed.has(control) and ends.all(func(end: Dictionary) -> bool: return int(end.layer) != start_layer):
		_skipped.append({"control": control, "gate": gate, "reason": "no surface joins them", "detail": "its floor is closed in (%s)" % _enclosed[control]})
		return
	var own := maxf(0.45, float(pair.entity.get("radius_cm", 0)) / 100.0 + 0.3)
	var found := router.route(from, start_layer, ends, own)
	if found.is_empty():
		router.allow_under = true
		found = router.route(from, start_layer, ends, own)
		if found.is_empty():
			router.allow_void = true
			found = router.route(from, start_layer, ends, own)
			if found.is_empty():
				router.goal_reach = WIDE_REACH
				found = router.route(from, start_layer, ends, own)
				router.goal_reach = LinkRoute.GOAL_REACH
			router.allow_void = false
		router.allow_under = false
	if found.is_empty():
		var ends_on: Array = ends.map(func(end: Dictionary) -> String: return "%s@%.1f,%.1f" % [router.floors[end.layer].id if int(end.layer) < router.floors.size() else "water", end.pos.x, end.pos.z])
		if (router.stats.get("reached", []) as Array).size() <= 1: _enclosed[control] = str(router.stats)
		_skipped.append({"control": control, "gate": gate, "reason": "no surface joins them", "detail": "from %s@%.1f,%.1f to %s; %s" % [router.floors[start_layer].id if start_layer < router.floors.size() else "water", from.x, from.z, ends_on, router.stats]})
		return
	var line := _finish(pair, found.pts, anchor, target)
	if line.is_empty():
		_skipped.append({"control": control, "gate": gate, "reason": TOUCH})
		return
	var length := 0.0
	for index in range(1, line.size()): length += line[index - 1].distance_to(line[index])
	_record(pair, route, line, LinkChooser.GLOW, why, found.get("walls", []), router, radius)
	# Where the way mostly leaves open floor (under water, down a wall, under a deck) a pipe fits.
	var laid: Dictionary = _links[_links.size() - 1]
	if LinkChooser.pipe_fits(way_stats(laid), wet_min()):
		laid["style"] = LinkChooser.PIPE
		laid["reason"] = ""

## How high the rope leaves the control of `pair` when it is drawn as a winch (its
## piece style, so a theme or a pin decides; 0 when it is none): its own drum or
## wheel winds the rope of its link.
func _winch_height(pair: Dictionary) -> float:
	if _world == null or not _world.has_method(&"piece_style"): return 0.0
	var slot := "pad" if str(pair.group) in ["pressure_pads", "ball_pads"] else ("selector" if str(pair.entity.get("kind", "")) == "selector" else ("lever" if str(pair.group) == "levers" else ""))
	return 0.0 if slot.is_empty() else LinkChooser.winch_height(slot, str(_world.call(&"piece_style", slot, str(pair.control))))

## Fewer lines: of the real links laid, one control only reaches a crossing, and
## none crosses another (the later one gives way). A link given up is laid again
## as a glow's way.
func _settle(view: Dictionary, router: LinkRoute, radius: float) -> void:
	for _round in range(64):
		var giving := -1
		var why := ""
		var reaching: Dictionary = {}
		for index in range(_links.size()):
			var link: Dictionary = _links[index]
			if str(link.style) != "crank": continue
			if reaching.has(str(link.gate)):
				giving = index
				why = LinkChooser.R_SHARED
				break
			reaching[str(link.gate)] = index
			for other in range(index):
				if str(_links[other].style) == "crank" and _crosses(link, _links[other]):
					giving = index
					why = LinkChooser.R_CROSS
					break
			if giving >= 0: break
		if giving < 0: return
		var src: Dictionary = _links[giving].src
		_links.remove_at(giving)
		_lay(view, router, src.pair, src.route, radius, why)

## Whether two straight real links come within CROSS_GAP of each other seen from
## above (and are at the same height).
static func _crosses(a: Dictionary, b: Dictionary) -> bool:
	var pa: PackedVector3Array = a.pts
	var pb: PackedVector3Array = b.pts
	if absf(pa[0].y - pb[0].y) > 0.6 and absf(pa[pa.size() - 1].y - pb[pb.size() - 1].y) > 0.6: return false
	for i in range(1, pa.size()):
		for j in range(1, pb.size()):
			var p := Vector2(pa[i - 1].x, pa[i - 1].z)
			var q := Vector2(pa[i].x, pa[i].z)
			var r := Vector2(pb[j - 1].x, pb[j - 1].z)
			var t := Vector2(pb[j].x, pb[j].z)
			if _seg_gap(p, q, r, t) < CROSS_GAP: return true
	return false

## Whether two baked links (their "pts" packed) cross, as _crosses does.
static func bake_cross(a: Dictionary, b: Dictionary) -> bool:
	var lines: Array[Dictionary] = []
	for link: Dictionary in [a, b]:
		var flat := Marshalls.base64_to_raw(str(link.pts)).to_float32_array()
		var pts := PackedVector3Array()
		for index in range(0, flat.size(), 3): pts.append(Vector3(flat[index], flat[index + 1], flat[index + 2]))
		lines.append({"pts": pts})
	return _crosses(lines[0], lines[1])

## The nearest two segments come to each other (m).
static func _seg_gap(p: Vector2, q: Vector2, r: Vector2, t: Vector2) -> float:
	if Geometry2D.segment_intersects_segment(p, q, r, t) != null: return 0.0
	var best := INF
	for point: Vector2 in [p, q]:
		best = minf(best, point.distance_to(Geometry2D.get_closest_point_to_segment(point, r, t)))
	for point: Vector2 in [r, t]:
		best = minf(best, point.distance_to(Geometry2D.get_closest_point_to_segment(point, p, q)))
	return best

## `pts` as a link's centre line: from where it leaves the control's footprint,
## smoothed, run on into its target. Empty when the control and target touch.
func _finish(pair: Dictionary, pts: PackedVector3Array, anchor: Vector3, target: Dictionary) -> PackedVector3Array:
	var line := _smooth(_start_after(pts, anchor, foot_of(pair) * START_IN))
	if line.size() >= 2 and not target.is_empty(): line = _join_target(line, target)
	if line.size() < 2 or (not target.is_empty() and in_target(target, Vector2(line[0].x, line[0].z), 0.0)): return PackedVector3Array()
	return line

func _record(pair: Dictionary, route: Dictionary, line: PackedVector3Array, style: String, reason: String, walls: Array, router: LinkRoute, radius: float) -> void:
	var under := PackedByteArray()
	for p: Vector3 in line: under.append(1 if _under_deck(router, p) else 0)
	var length := 0.0
	for index in range(1, line.size()): length += line[index - 1].distance_to(line[index])
	_links.append({"control": str(pair.control), "gate": str(route.id), "pts": line, "under": under, "length": length, "group": pair.group, "kind": pair.kind, "radius": radius, "row": str(route.get("from_surface", "")) + ">" + str(route.get("to_surface", "")), "walls": walls, "floors": router.floors, "style": style, "reason": reason})

## Where a pipe to the item spot `id` ends: on the floor the spot stands on, or
## in the water it floats in (the current's channel).
func _spot_ends(view: Dictionary, router: LinkRoute, id: String) -> Array:
	var spot := CarriedItems.spot(view, id)
	if spot.is_empty(): return []
	var at: Vector3 = _world.call(&"_item_point", CarriedItems.at_spot(spot)) if _world.has_method(&"_item_point") else Vector3.ZERO
	if at == Vector3.ZERO: return []
	var raft := _raft_spot(view, id)
	if not raft.is_empty():
		return (raft.ports as Array).map(func(port: Vector2) -> Dictionary: return {"pos": Vector3(port.x, 0.0, port.y), "layer": router.floors.size()})
	var surface := str(spot.get("surface_id", ""))
	if not surface.is_empty():
		var layer := _floor_at(router, Vector2(at.x, at.z), at.y, surface)
		return [{"pos": Vector3(at.x, float(router.floors[layer].y), at.z), "layer": layer}] if layer >= 0 else []
	if router.water.is_valid() and not (router.water.call(Vector2(at.x, at.z)) as Dictionary).is_empty():
		return [{"pos": Vector3(at.x, 0.0, at.z), "layer": router.floors.size()}]
	return []

## The radius of a control's footprint (m): what a pipe runs into.
static func foot_of(pair: Dictionary) -> float:
	if str(pair.kind) == "pad": return float(pair.entity.get("radius_cm", 30)) / 100.0 + PAD_FOOT
	return float(FOOT.get("receiver" if pair.group == "receivers" else str(pair.kind), 0.4))

## What a pipe to `route` runs into: {"rect"} (a crossing's own rectangle, in
## metres) or {"centre", "radius"} (an item spot); empty when there is none.
func target_of(view: Dictionary, route: Dictionary) -> Dictionary:
	if route.has("spot"):
		var spot := CarriedItems.spot(view, str(route.spot))
		if spot.is_empty() or not _world.has_method(&"_item_point"): return {}
		var at: Vector3 = _world.call(&"_item_point", CarriedItems.at_spot(spot))
		var raft := _raft_spot(view, str(route.spot))
		# A moored raft is solid: the pipe stops at its side, in a ring round it.
		if not raft.is_empty(): return {"centre": raft.centre, "radius": RAFT_RING, "ports": raft.ports, "swept": raft_swept().map(func(rect: Rect2) -> Rect2: return rect.grow(_built_radius + RAFT_GAP))}
		return {"centre": Vector2(at.x, at.z), "radius": SPOT_FOOT}
	if route.has("rect_cm"): return {"rect": _rect(route.rect_cm)}
	return {}

## Whether `at` (x, z) is in `target`, grown by `grow` (m).
static func in_target(target: Dictionary, at: Vector2, grow: float) -> bool:
	if target.has("rect"): return (target.rect as Rect2).grow(grow).has_point(at)
	return at.distance_to(target.centre) <= float(target.radius) + grow

## `line` carried on to run into `target`: from its last point to the nearest
## point of the crossing (a little way in), or to within the spot's ring.
static func _join_target(line: PackedVector3Array, target: Dictionary) -> PackedVector3Array:
	var last := line[line.size() - 1]
	var flat := Vector2(last.x, last.z)
	var goal := flat
	if target.has("rect"):
		var rect: Rect2 = target.rect
		if rect.has_point(flat): return line
		goal = Vector2(clampf(flat.x, rect.position.x, rect.end.x), clampf(flat.y, rect.position.y, rect.end.y))
		goal += (rect.get_center() - goal).normalized() * minf(TARGET_IN, rect.size.length() * 0.25)
	elif target.has("ports"):
		# Stops at the raft's side: the port nearest the line's last point that
		# the last stretch can reach without crossing the raft's footprint.
		var best := INF
		for port: Vector2 in target.ports:
			if flat.distance_to(port) < best and _clear_of(flat, port, target):
				best = flat.distance_to(port)
				goal = port
	else:
		var centre: Vector2 = target.centre
		var reach := float(target.radius) * 0.6
		if flat.distance_to(centre) > reach: goal = centre + (flat - centre).normalized() * reach
	if goal.distance_to(flat) < 0.005: return line
	var out := line.duplicate()
	out.append(Vector3(goal.x, last.y, goal.y))
	return out

## Whether the straight run `a` to `b` stays out of the raft's swept footprint
## (the target's "swept", already grown by the pipe).
static func _clear_of(a: Vector2, b: Vector2, target: Dictionary) -> bool:
	var steps := maxi(1, int(ceilf(a.distance_to(b) / 0.02)))
	for step in range(steps + 1):
		var p := a.lerp(b, float(step) / float(steps))
		for rect: Rect2 in target.swept:
			if rect.has_point(p): return false
	return true

static func _floor_at(router: LinkRoute, at: Vector2, y: float, surface: String, among: Array = []) -> int:
	var best := -1
	var gap := INF
	for index in range(router.floors.size()):
		var floor: Dictionary = router.floors[index]
		if not among.is_empty() and str(floor.id) not in among: continue
		var inside := false
		for piece: Rect2 in floor.pieces:
			if piece.grow(0.1 if among.is_empty() else 0.6).has_point(at): inside = true
		if not inside: continue
		var off := absf(float(floor.y) - y) if among.is_empty() else 0.0
		if str(floor.id) == surface: off = -1.0
		if off < gap and (off < 0.06 or not among.is_empty() or str(floor.id) == surface):
			gap = off
			best = index
	return best

## Whether `p` is under a crossing's deck.
static func _under_deck(router: LinkRoute, p: Vector3) -> bool:
	for crossing: Dictionary in router.crossings:
		if (crossing.rect as Rect2).has_point(Vector2(p.x, p.z)) and p.y < float(crossing.y) - 0.05: return true
	return false

## `pts` from where the line leaves the circle of `port` metres round `from`.
static func _start_after(pts: PackedVector3Array, from: Vector3, port: float) -> PackedVector3Array:
	var flat := Vector2(from.x, from.z)
	var out := PackedVector3Array()
	for index in range(1, pts.size()):
		var a := Vector2(pts[index - 1].x, pts[index - 1].z)
		var b := Vector2(pts[index].x, pts[index].z)
		if b.distance_to(flat) < port: continue
		var begin := pts[index - 1]
		if a.distance_to(flat) < port:
			var low := 0.0
			var high := 1.0
			for _step in range(12):
				var mid := (low + high) * 0.5
				if a.lerp(b, mid).distance_to(flat) < port: low = mid
				else: high = mid
			begin = pts[index - 1].lerp(pts[index], high)
		out.append(begin)
		out.append_array(pts.slice(index))
		return out
	return out

## The line with every corner rounded: wide along a surface, a small elbow
## where it turns down or up a wall.
static func _smooth(pts: PackedVector3Array) -> PackedVector3Array:
	if pts.size() < 3: return pts
	var out := PackedVector3Array([pts[0]])
	for index in range(1, pts.size() - 1):
		var a := pts[index - 1]
		var b := pts[index]
		var c := pts[index + 1]
		var to_a := a - b
		var to_c := c - b
		var steep := absf(to_a.normalized().y) > 0.8 or absf(to_c.normalized().y) > 0.8
		var radius := ELBOW if steep else BEND
		var cut := minf(radius, minf(to_a.length(), to_c.length()) * 0.5)
		if to_a.normalized().dot(to_c.normalized()) < -0.999 or cut < 0.01:
			out.append(b)
			continue
		var p0 := b + to_a.normalized() * cut
		var p1 := b + to_c.normalized() * cut
		for step in range(7):
			var t := float(step) / 6.0
			out.append(p0.lerp(b, t).lerp(b.lerp(p1, t), t))
	out.append(pts[pts.size() - 1])
	return out

# --- Bakes ------------------------------------------------------------------

## A digest of what the routes are worked out from: the stage's plan, the
## world's dressing and water, the pairs the tags skip and the bake version.
func _digest(view: Dictionary, skips: Array, shown: Array = []) -> String:
	var dressing: Variant = _world.get("dressing")
	var waters: Variant = _world.get("waters")
	var shape := [BAKE_VERSION, view, dressing if dressing is Dictionary else {}, skips]
	var swept := raft_swept()
	if not swept.is_empty(): shape.append(swept)
	if not shown.is_empty(): shape.append(shown)
	if waters != null and not (waters.water as Dictionary).is_empty(): shape.append([waters.water, waters.water_levels()])
	return JSON.stringify(shape, "", true).sha256_text()

## The numbers of a bake are the exact floats the router made (base64 of their
## bytes), so a stage opened from its bake draws what the router would.
static func _pack32(values: PackedFloat32Array) -> String:
	return Marshalls.raw_to_base64(values.to_byte_array())

static func _pack64(values: PackedFloat64Array) -> String:
	return Marshalls.raw_to_base64(values.to_byte_array())

## The laid pipes and the pairs left out, as the bake file's text (what a bake
## is rewritten from).
func bake_text() -> String:
	var links: Array = []
	for link: Dictionary in _links:
		var flat := PackedFloat32Array()
		for p: Vector3 in link.pts: flat.append_array(PackedFloat32Array([p.x, p.y, p.z]))
		var under := ""
		for flag: int in (link.under as PackedByteArray): under += str(flag)
		var walls: Array = []
		for wall: Dictionary in link.walls:
			var edge: Vector2 = wall.edge
			var n: Vector2 = wall.n
			var column: Vector2 = wall.column
			var kept := {"k": int(wall.k), "down": bool(wall.down), "v": _pack64(PackedFloat64Array([edge.x, edge.y, n.x, n.y, column.x, column.y, wall.top, wall["in"], wall.bottom]))}
			if wall.has("step"): kept["step"] = true
			walls.append(kept)
		links.append({"control": link.control, "gate": link.gate, "group": str(link.group), "kind": str(link.kind), "row": link.row, "style": str(link.style), "reason": str(link.reason), "hawse": snappedf(float(link.get("hawse", 0.0)), 0.001), "pts": _pack32(flat), "under": under, "walls": walls})
	return JSON.stringify({"digest": digest, "links": links, "skipped": _skipped}, "\t", true) + "\n"

## Whether two bake texts hold the same pipes: the same names and walls, every
## number within BAKE_TOLERANCE.
static func bakes_match(a_text: String, b_text: String) -> bool:
	var a: Variant = JSON.parse_string(a_text)
	var b: Variant = JSON.parse_string(b_text)
	if not (a is Dictionary and b is Dictionary): return false
	if a.get("digest") != b.get("digest") or JSON.stringify(a.get("skipped"), "", true) != JSON.stringify(b.get("skipped"), "", true): return false
	var left: Array = a.get("links", [])
	var right: Array = b.get("links", [])
	if left.size() != right.size(): return false
	for index in range(left.size()):
		var x: Dictionary = left[index]
		var y: Dictionary = right[index]
		for key: String in ["control", "gate", "group", "kind", "row", "under", "style", "reason", "hawse"]:
			if x.get(key) != y.get(key): return false
		if not _close(Marshalls.base64_to_raw(x.pts).to_float32_array(), Marshalls.base64_to_raw(y.pts).to_float32_array()): return false
		if (x.walls as Array).size() != (y.walls as Array).size(): return false
		for at in range((x.walls as Array).size()):
			var u: Dictionary = x.walls[at]
			var v: Dictionary = y.walls[at]
			if u.k != v.k or u.down != v.down or u.get("step", false) != v.get("step", false): return false
			if not _close(Marshalls.base64_to_raw(u.v).to_float64_array(), Marshalls.base64_to_raw(v.v).to_float64_array()): return false
	return true

static func _close(a: Variant, b: Variant) -> bool:
	if a.size() != b.size(): return false
	for index in range(a.size()):
		if absf(float(a[index]) - float(b[index])) > BAKE_TOLERANCE: return false
	return true

## Lays the pipes again from the bake at `from` (a test round-trips a bake).
func reload(from: String) -> bool:
	var before := _links
	var gaps := _skipped
	_links = []
	_skipped = []
	from_bake = false
	if not _load_bake(from, _built_radius, _built_view):
		_links = before
		_skipped = gaps
		return false
	_attach(_built_view, _built_pairs)
	for index in range(mini(before.size(), _links.size())): _links[index]["strip"] = before[index].get("strip")
	return true

## Takes the pipes from the bake at `path` when it was made from this stage.
## False (and logged once in a debug build) when it is missing or stale.
func _load_bake(path: String, radius: float, view: Dictionary) -> bool:
	var baked: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not (baked is Dictionary and str(baked.get("digest", "")) == digest and baked.get("links") is Array and baked.get("skipped") is Array):
		if OS.is_debug_build() and not _unbaked.has(path):
			_unbaked[path] = true
			print("Control links: no current bake at %s; routing from the plan." % path)
		return false
	var floors := _floors(view)
	for entry: Dictionary in baked.links:
		var line := PackedVector3Array()
		var flat := Marshalls.base64_to_raw(str(entry.pts)).to_float32_array()
		for index in range(0, flat.size(), 3): line.append(Vector3(flat[index], flat[index + 1], flat[index + 2]))
		var under := PackedByteArray()
		for flag in (str(entry.under) as String): under.append(int(flag))
		var length := 0.0
		for index in range(1, line.size()): length += line[index - 1].distance_to(line[index])
		var walls: Array = []
		for wall: Dictionary in entry.walls:
			var v := Marshalls.base64_to_raw(str(wall.v)).to_float64_array()
			var kept := {"k": int(wall.k), "down": bool(wall.down), "edge": Vector2(v[0], v[1]), "n": Vector2(v[2], v[3]), "column": Vector2(v[4], v[5]), "top": v[6], "in": v[7], "bottom": v[8]}
			if wall.has("step"): kept["step"] = true
			walls.append(kept)
		_links.append({"control": str(entry.control), "gate": str(entry.gate), "pts": line, "under": under, "length": length, "group": str(entry.group), "kind": str(entry.kind), "radius": radius, "row": str(entry.row), "walls": walls, "floors": floors, "style": str(entry.get("style", LinkChooser.GLOW)), "reason": str(entry.get("reason", "")), "hawse": float(entry.get("hawse", 0.0))})
	for gap: Dictionary in baked.skipped: _skipped.append(gap)
	from_bake = true
	return true

# --- Meshes -----------------------------------------------------------------

func _bake(look: Dictionary) -> void:
	var parts := {}
	for name: String in SURFACES: parts[name] = _Mesh.new()
	for link: Dictionary in _links:
		match str(link.style):
			"crank": _crank(parts, link.pts, float(link.hawse))
			"pipe": _pipe(parts, link)
	var mesh := ArrayMesh.new()
	var named: Array[String] = []
	for name: String in SURFACES:
		var part: _Mesh = parts[name]
		if part.verts.is_empty(): continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = part.verts
		arrays[Mesh.ARRAY_NORMAL] = part.norms
		arrays[Mesh.ARRAY_INDEX] = part.idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		named.append(name)
	if mesh.get_surface_count() == 0: return
	for index in range(named.size()):
		mesh.surface_set_material(index, Primitives.shared_material(look[named[index]], 0.45 if named[index] in ["rope", "pipe"] else 0.6))
	var node := MeshInstance3D.new()
	node.name = "Links"
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holder.add_child(node)

## A pipe: the tube along the way, a closed end (cap) at each end, a collar ring
## where it enters its control and where it meets what it moves, a strap every
## STRAP_EVERY along a run (not under a deck) and brackets down every wall.
func _pipe(parts: Dictionary, link: Dictionary) -> void:
	var pts: PackedVector3Array = link.pts
	var radius: float = link.radius
	var pipe: _Mesh = parts.pipe
	var fit: _Mesh = parts.fitting
	_tube(pipe, pts, radius)
	_cap(pipe, pts[0], (pts[0] - pts[1]).normalized(), radius)
	_cap(pipe, pts[pts.size() - 1], (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized(), radius)
	var anchor: Vector3 = link.get("anchor", pts[0])
	var enter: Array = _leaves(pts, Vector2(anchor.x, anchor.z), float(link.get("foot", 0.0))) if link.has("foot") else []
	if enter.is_empty(): enter = [pts[0], pts[1] - pts[0]]
	_band(fit, enter[0], enter[1], radius * COLLAR, COLLAR_LONG)
	var arrive: Array = _enters(pts, link.target) if not (link.get("target", {}) as Dictionary).is_empty() else []
	if arrive.is_empty(): arrive = [pts[pts.size() - 1], pts[pts.size() - 1] - pts[pts.size() - 2]]
	_band(fit, arrive[0], arrive[1], radius * COLLAR, COLLAR_LONG)
	var run := 0.0
	var next := STRAP_EVERY * 0.5
	for index in range(1, pts.size()):
		run += pts[index - 1].distance_to(pts[index])
		if run >= next and absf((pts[index] - pts[index - 1]).normalized().y) < 0.5 and not bool(link.under[index]):
			next += STRAP_EVERY
			_band(fit, pts[index], pts[index] - pts[index - 1], radius * 1.45, 0.035)
	for wall: Dictionary in link.walls: _brackets(fit, link, wall)

## A closed end: a flat disc facing `out`.
static func _cap(into: _Mesh, at: Vector3, out: Vector3, radius: float) -> void:
	var base := into.verts.size()
	var frame := _frame(out, Vector3.UP)
	into.verts.append(at)
	into.norms.append(out)
	for k in range(SIDES):
		var angle := TAU * float(k) / float(SIDES)
		into.verts.append(at + (frame[0] * cos(angle) + frame[1] * sin(angle)) * radius)
		into.norms.append(out)
	for k in range(SIDES):
		into.idx.append_array([base, base + 1 + (k + 1) % SIDES, base + 1 + k])

## The brackets of one wall run: a strap round the pipe and an arm to the wall
## below the floor's lip, every BRACKET_EVERY down.
func _brackets(into: _Mesh, link: Dictionary, wall: Dictionary) -> void:
	var radius: float = link.radius
	var n: Vector2 = wall.n
	var top: float = wall.top
	var bottom: float = wall.bottom
	var y := top - 0.2
	var column: Vector2 = wall.column
	while y > bottom + 0.15:
		_band(into, Vector3(column.x, y, column.y), Vector3.UP, radius * 1.5, 0.035)
		var reach: float = (column - (wall.edge as Vector2)).length() - 0.012
		var arm_centre := Vector3(column.x, y, column.y) - Vector3(n.x, 0.0, n.y) * (reach * 0.5)
		_box(into, arm_centre, Vector3(n.x, 0.0, n.y), Vector3(n.y, 0.0, -n.x), reach, 0.018, 0.03)
		y -= BRACKET_EVERY

## The point along `pts` where it first reaches `dist` from `centre` (x, z),
## walking from the start; empty when it never does.
static func _leaves(pts: PackedVector3Array, centre: Vector2, dist: float) -> Array:
	for index in range(1, pts.size()):
		var a := Vector2(pts[index - 1].x, pts[index - 1].z).distance_to(centre)
		var b := Vector2(pts[index].x, pts[index].z).distance_to(centre)
		if a < dist and b >= dist:
			return [pts[index - 1].lerp(pts[index], (dist - a) / maxf(b - a, 0.0001)), pts[index] - pts[index - 1]]
	return []

## The point along `pts`, walking back from its end, where it first leaves `target`.
static func _enters(pts: PackedVector3Array, target: Dictionary) -> Array:
	for index in range(pts.size() - 1, 0, -1):
		var a := pts[index - 1]
		var b := pts[index]
		if in_target(target, Vector2(a.x, a.z), 0.0) or not in_target(target, Vector2(b.x, b.z), 0.0): continue
		var low := 0.0
		var high := 1.0
		for _step in range(12):
			var mid := (low + high) * 0.5
			if in_target(target, Vector2(a.lerp(b, mid).x, a.lerp(b, mid).z), 0.0): high = mid
			else: low = mid
		return [a.lerp(b, high), b - a]
	return []

## How a laid way lies, as shares of its length: {"floor" (level on a floor's top),
## "under" (under a deck), "drop" (up or down a wall or stair), "wet" (the rest, over
## water or a gap, and under a deck), "run" (the most metres in one unbroken stretch level on
## a floor)}. The chooser lays a pipe only where "wet" is a fair share and "run" is a short stub.
static func way_stats(link: Dictionary) -> Dictionary:
	var pts: PackedVector3Array = link.pts
	var under: PackedByteArray = link.under
	var total := 0.0
	var on_floor := 0.0
	var below := 0.0
	var steep := 0.0
	var run := 0.0
	var longest := 0.0
	for index in range(1, pts.size()):
		var seg := pts[index - 1].distance_to(pts[index])
		total += seg
		var level_floor := false
		if bool(under[index]) or bool(under[index - 1]): below += seg
		elif absf(pts[index].y - pts[index - 1].y) > 0.05: steep += seg
		elif _lies_on_floor(link, pts[index]) and _lies_on_floor(link, pts[index - 1]):
			on_floor += seg
			level_floor = true
		run = run + seg if level_floor else 0.0
		longest = maxf(longest, run)
	total = maxf(total, 0.001)
	return {"floor": on_floor / total, "under": below / total, "drop": steep / total, "wet": maxf(0.0, 1.0 - (on_floor + steep) / total), "run": longest}

## Where a point of a laid line rests on its floor (the pipe's own height under it).
static func _rest(p: Vector3, link_radius := 0.045) -> Vector3:
	return p - Vector3(0, LinkRoute.ROOF + link_radius, 0)

## A crank's rope: the control is a winch (its own piece look), so the rope comes
## off its own drum or wheel rim, `hawse` m over the floor, and runs on, sagging a
## little, to an iron eye fixed on the crossing it hauls (_eye). A post with a
## wheel to run over carries it half way where the run is long (_sheave).
static func _crank(parts: Dictionary, pts: PackedVector3Array, hawse: float) -> void:
	var first := pts[0]
	var last := pts[pts.size() - 1]
	var along := (last - first).normalized()
	var start := _rest(first) + Vector3(0, hawse, 0)
	var end := _eye(parts, last, along)
	var holds: Array[Vector3] = [start]
	if first.distance_to(last) > POST_RUN:
		var mid := first.lerp(last, 0.5)
		var top := start.lerp(end, 0.5).y - _rest(mid).y
		_sheave(parts, mid, top, along)
		holds.append(_rest(mid) + Vector3(0, top, 0))
	holds.append(end)
	_tube(parts.rope, _sagged(holds), ROPE_RADIUS)

## A timber post on the floor at `at` with an iron wheel at its top, the rope
## running over it `top` m over the floor.
static func _sheave(parts: Dictionary, at: Vector3, top: float, along: Vector3) -> void:
	var foot := _rest(at)
	var across := along.cross(Vector3.UP).normalized() if absf(along.y) < 0.9 else Vector3.RIGHT
	var tall := maxf(0.1, top - 0.1)
	_obox(parts.timber, foot + Vector3(0, tall * 0.5, 0), along, Vector3.UP, across, 0.07, tall, 0.07)
	_band(parts.iron, foot + Vector3(0, tall + 0.02, 0), across, 0.08, 0.035)

## The rope's centre line through `holds`, each leg hanging a little between its two ends.
static func _sagged(holds: Array[Vector3]) -> PackedVector3Array:
	var line := PackedVector3Array()
	for leg in range(1, holds.size()):
		var a: Vector3 = holds[leg - 1]
		var b: Vector3 = holds[leg]
		var sag := minf(SAG * a.distance_to(b) * 0.5, 0.06)
		for step in range(0, 7):
			if leg > 1 and step == 0: continue
			var t := float(step) / 6.0
			line.append(a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0))
	return line

## An eye a line is made fast to, fixed on the crossing at `at` (an iron plate on its
## edge with an upright tab and a ring): returns where the line ties (the ring's middle).
static func _eye(parts: Dictionary, at: Vector3, along: Vector3) -> Vector3:
	var foot := _rest(at)
	var across := along.cross(Vector3.UP).normalized() if absf(along.y) < 0.9 else Vector3.RIGHT
	_obox(parts.iron, foot + Vector3(0, 0.012, 0), along, Vector3.UP, across, 0.16, 0.024, 0.14)
	_obox(parts.iron, foot + Vector3(0, EYE_Y * 0.5, 0), along, Vector3.UP, across, 0.03, EYE_Y, 0.05)
	_band(parts.brass, foot + Vector3(0, EYE_Y, 0), across, 0.06, 0.025)
	return foot + Vector3(0, EYE_Y, 0)

## Growing mesh data.
class _Mesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()

static func _frame(tangent: Vector3, hint: Vector3) -> Array:
	var side := tangent.cross(hint)
	if side.length() < 0.001: side = tangent.cross(Vector3.RIGHT)
	side = side.normalized()
	return [side, tangent.cross(side).normalized()]

static func _tube(into: _Mesh, pts: PackedVector3Array, radius: float) -> void:
	var base := into.verts.size()
	var side := Vector3.ZERO
	for index in range(pts.size()):
		var a := pts[maxi(0, index - 1)]
		var b := pts[mini(pts.size() - 1, index + 1)]
		var tangent := (b - a).normalized()
		# The ring's side is carried along the line, only turned to stay square
		# to the tangent, so the rings never twist between corners.
		if side == Vector3.ZERO: side = _frame(tangent, Vector3.UP)[0]
		else:
			var carried := side - tangent * side.dot(tangent)
			side = carried.normalized() if carried.length() > 0.001 else _frame(tangent, Vector3.UP)[0]
		var up := tangent.cross(side).normalized()
		for k in range(SIDES):
			var angle := TAU * float(k) / float(SIDES)
			var d := side * cos(angle) + up * sin(angle)
			into.verts.append(pts[index] + d * radius)
			into.norms.append(d)
	for index in range(pts.size() - 1):
		for k in range(SIDES):
			var a := base + index * SIDES + k
			var b := base + index * SIDES + (k + 1) % SIDES
			var c := base + (index + 1) * SIDES + k
			var d := base + (index + 1) * SIDES + (k + 1) % SIDES
			into.idx.append_array([a, c, b, b, c, d])

## A short ring (a cap or an eye) round a post or an eye at `at`, along `along`.
static func _band(into: _Mesh, at: Vector3, along: Vector3, radius: float, length: float) -> void:
	var tangent := along.normalized()
	var frame := _frame(tangent, Vector3.UP)
	var base := into.verts.size()
	var half := tangent * length * 0.5
	for end in [-1.0, 1.0]:
		for k in range(SIDES):
			var angle := TAU * float(k) / float(SIDES)
			var d: Vector3 = frame[0] * cos(angle) + frame[1] * sin(angle)
			into.verts.append(at + half * end + d * radius)
			into.norms.append(d)
	for k in range(SIDES):
		var a := base + k
		var b := base + (k + 1) % SIDES
		var c := base + SIDES + k
		var d := base + SIDES + (k + 1) % SIDES
		into.idx.append_array([a, c, b, b, c, d])
	for end in range(2):
		var centre := into.verts.size()
		into.verts.append(at + half * (-1.0 if end == 0 else 1.0))
		into.norms.append(-tangent if end == 0 else tangent)
		for k in range(SIDES):
			into.verts.append(into.verts[base + end * SIDES + k])
			into.norms.append(-tangent if end == 0 else tangent)
		for k in range(SIDES):
			if end == 0: into.idx.append_array([centre, centre + 1 + k, centre + 1 + (k + 1) % SIDES])
			else: into.idx.append_array([centre, centre + 1 + (k + 1) % SIDES, centre + 1 + k])

## A box centred `at`, `length` along `along`, `thick` up and `width` across.
static func _box(into: _Mesh, at: Vector3, along: Vector3, across: Vector3, length: float, thick: float, width: float) -> void:
	_obox(into, at, along, Vector3.UP, across, length, thick, width)

## A box centred `at` with its three sides along `a`, `b` and `c` (any square-on
## directions), `la`, `lb` and `lc` long.
static func _obox(into: _Mesh, at: Vector3, a: Vector3, b: Vector3, c: Vector3, la: float, lb: float, lc: float) -> void:
	var half := [a.normalized() * la * 0.5, b.normalized() * lb * 0.5, c.normalized() * lc * 0.5]
	for axis in range(3):
		var normal: Vector3 = half[axis]
		var v: Vector3 = half[(axis + 1) % 3]
		var w: Vector3 = half[(axis + 2) % 3]
		for sign in [-1.0, 1.0]:
			var out: Vector3 = normal * sign
			var first := into.verts.size()
			var order := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
			if v.cross(w).dot(out) < 0.0: order.reverse()
			for corner: Vector2 in order:
				into.verts.append(at + out + v * corner.x + w * corner.y)
				into.norms.append(out.normalized())
			into.idx.append_array([first, first + 1, first + 2, first, first + 2, first + 3])

# --- The glow -----------------------------------------------------------------

## The glow of a pair with no real link: a flat, wide, soft strip lying on the
## floor (and up a stair) along its way, with a soft ring at the control and one
## at what it moves, all lit by one shared shader whose per-instance "level"
## (0 to 1) fades the whole of it in and out and "swell" grows the rings. Only
## floor lights up (never a drop, a wall or the way under a deck).
## The shader and one material per colour and kind are shared by every glow of
## every stage, made on first use and let go at exit (SessionRelease).
const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.85, 0.4, 0.7);
uniform float ring = 0.0;
instance uniform float level = 0.0;
instance uniform float swell = 1.0;
void fragment() {
	float a;
	float core;
	if (ring > 0.5) {
		float r = length(UV * 2.0 - 1.0);
		float rad = mix(0.55, 0.9, swell);
		float off = abs(r - rad);
		float band = 1.0 - smoothstep(0.0, 0.2, off);
		float fill = (1.0 - smoothstep(0.0, rad, r)) * 0.18;
		a = max(band, fill) * (1.0 - smoothstep(0.88, 1.0, r));
		core = 1.0 - smoothstep(0.0, 0.09, off);
	} else {
		float d = abs(UV.y * 2.0 - 1.0);
		float across = 1.0 - smoothstep(0.2, 1.0, d);
		a = across * smoothstep(0.0, 0.03, UV.x) * (1.0 - smoothstep(0.97, 1.0, UV.x));
		core = 1.0 - smoothstep(0.0, 0.4, d);
	}
	// A bright core inside the tint: the glow reads as light, not as a stain, over pale decks and fog.
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.97, 0.85), core * 0.7);
	ALPHA = clamp(a * level * tint.a * 1.3, 0.0, 1.0);
}
"""
static var _glow_shader: Shader
static var _glow_looks: Dictionary = {}

static func release_glow() -> void:
	_glow_shader = null
	_glow_looks.clear()

## The glow's shader (the GL warm-up draws it: services/gl_warmup.gd shaders()).
static func glow_shader() -> Shader:
	_glow_material(Color.WHITE, false)
	return _glow_shader

static func _glow_material(colour: Color, ring: bool, order := GLOW_PRIORITY) -> ShaderMaterial:
	if _glow_shader == null:
		_glow_shader = Shader.new()
		_glow_shader.code = GLOW_SHADER
		Primitives.SessionRelease.on_exit(Callable(load("res://presentation/kit/control_links.gd"), "release_glow"))
	var key := "%s%s%d" % [colour.to_html(), "r" if ring else "s", order]
	if not _glow_looks.has(key):
		var material := ShaderMaterial.new()
		material.shader = _glow_shader
		material.set_shader_parameter("tint", Color(colour.r, colour.g, colour.b, 0.7))
		material.set_shader_parameter("ring", 1.0 if ring else 0.0)
		material.render_priority = order
		_glow_looks[key] = material
	return _glow_looks[key]

## How long a glow over `length` metres of way takes (s).
static func trip_seconds(length: float, still: bool, bead := false) -> float:
	if still: return GLOW_STILL
	if bead: return clampf(length / BEAD_SPEED, BEAD_MIN, BEAD_MAX)
	return clampf(GLOW_BASE + GLOW_PER_M * length, GLOW_MIN, GLOW_MAX)

## How lit the whole glow is `t` (0 to 1) through its trip: fades in, holds, fades out.
static func envelope(t: float) -> float:
	return minf(smoothstep(0.0, GLOW_IN, t), 1.0 - smoothstep(1.0 - GLOW_OUT, 1.0, t))

## The strip's quads along `link`'s way: {verts, uvs, idx}, empty when no part of
## it lies on floor. A level piece must lie on a floor; a slope (a stair, rise
## over run at most GLOW_SLOPE) is lit when either end does, so it stays lit
## where the way climbs; a drop down a wall, or a way under a deck, never is.
static func _strip_quads(link: Dictionary) -> Dictionary:
	var pts: PackedVector3Array = link.pts
	var under: PackedByteArray = link.under
	var total := maxf(0.001, float(link.length))
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var run := 0.0
	for index in range(1, pts.size()):
		var a := pts[index - 1]
		var b := pts[index]
		var seg := a.distance_to(b)
		var from := run / total
		run += seg
		if seg < 0.001 or bool(under[index]) or bool(under[index - 1]): continue
		var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var rise := absf(a.y - b.y)
		if rise <= 0.05:
			if not (_lies_on_floor(link, a) and _lies_on_floor(link, b)): continue
		else:
			if flat.length() < 0.05 or rise > flat.length() * GLOW_SLOPE: continue
			if not (_lies_on_floor(link, a) or _lies_on_floor(link, b)): continue
		if flat.length() < 0.001: continue
		var side := flat.normalized().cross(Vector3.UP) * GLOW_WIDTH * 0.5
		var lift := Vector3(0, GLOW_LIFT - LinkRoute.ROOF - float(link.radius), 0)
		var first := verts.size()
		verts.append_array(PackedVector3Array([a + lift - side, a + lift + side, b + lift + side, b + lift - side]))
		uvs.append_array(PackedVector2Array([Vector2(from, 0), Vector2(from, 1), Vector2(run / total, 1), Vector2(run / total, 0)]))
		idx.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
	return {"verts": verts, "uvs": uvs, "idx": idx}

## Where the glow's rings lie on link `link`: {at, size (m across)}, the
## control's first and what it moves second, at the floor height of the way's ends.
static func ring_spots(link: Dictionary) -> Array[Dictionary]:
	var pts: PackedVector3Array = link.pts
	var found: Array[Dictionary] = []
	if pts.is_empty(): return found
	var down := Vector3(0, GLOW_LIFT - LinkRoute.ROOF - float(link.radius), 0)
	var anchor: Vector3 = link.get("anchor", pts[0])
	found.append({"at": Vector3(anchor.x, pts[0].y, anchor.z) + down, "size": float(link.get("foot", 0.4)) * RING_SCALE})
	var last := pts[pts.size() - 1]
	var target: Dictionary = link.get("target", {})
	var end := last
	var size := RING_AT
	if target.has("centre"):
		end = Vector3(target.centre.x, last.y, target.centre.y)
		size = maxf(RING_AT, float(target.radius) * 2.2)
	# Control and target close together (a lever at the foot of what it moves) show one ring
	# over both; farther apart, the target's ring is kept off the control's.
	var near := Vector2(end.x - found[0].at.x, end.z - found[0].at.z).length()
	if near < RING_MERGE:
		var mid: Vector3 = (found[0].at as Vector3).lerp(end + down, 0.5)
		found[0] = {"at": mid, "size": maxf(maxf(float(found[0].size), size), near + RING_AT * 0.5)}
		return found
	size = clampf(minf(size, 2.0 * near - float(found[0].size)), RING_AT * 0.7, size)
	found.append({"at": end + down, "size": size})
	return found

## Whether `link`'s glow lays a floor strip: only a short, nearly straight way
## (LinkChooser.strip_fits). Every longer way shows just its two rings, the target
## cue: the control and what it moves light up where they stand.
static func shows_strip(link: Dictionary) -> bool:
	var pts: PackedVector3Array = link.pts
	if pts.size() < 2: return false
	return LinkChooser.strip_fits(float(link.length), pts[0].distance_to(pts[pts.size() - 1]))

## The glow of `link`: a group of the strip (when the way is short and straight and
## some of it lies on floor) and the two rings.
func _strip(look: Dictionary, link: Dictionary) -> Node3D:
	var quads := _strip_quads(link) if shows_strip(link) else {"verts": PackedVector3Array(), "uvs": PackedVector2Array(), "idx": PackedInt32Array()}
	var group := Node3D.new()
	group.name = "Glow"
	group.visible = false
	if not (quads.verts as PackedVector3Array).is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = quads.verts
		arrays[Mesh.ARRAY_TEX_UV] = quads.uvs
		arrays[Mesh.ARRAY_INDEX] = quads.idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		group.add_child(_glow_node(mesh, _glow_material(look.light, false, int(look.get("order", GLOW_PRIORITY))), "Strip"))
	for spot: Dictionary in ring_spots(link):
		var half := float(spot.size) * 0.5
		var at: Vector3 = spot.at
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([at + Vector3(-half, 0, -half), at + Vector3(half, 0, -half), at + Vector3(half, 0, half), at + Vector3(-half, 0, half)])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		var disc := ArrayMesh.new()
		disc.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := _glow_node(disc, _glow_material(look.light, true, int(look.get("order", GLOW_PRIORITY))), "Ring")
		node.set_meta("ring", true)
		group.add_child(node)
	_holder.add_child(group)
	return group

static func _glow_node(mesh: Mesh, material: Material, label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_instance_shader_parameter("level", 0.0)
	return node

## A pipe's bead: a small glowing ball with a soft halo, which runs along the
## pipe from its control to what it moves while the control is used.
func _bead(look: Dictionary) -> MeshInstance3D:
	var bead := MeshInstance3D.new()
	bead.name = "Bead"
	var sphere := SphereMesh.new()
	sphere.radius = BEAD_RADIUS
	sphere.height = BEAD_RADIUS * 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	bead.mesh = sphere
	bead.material_override = _bead_material(look.light, 1.0, int(look.get("order", GLOW_PRIORITY)))
	bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var halo := MeshInstance3D.new()
	var shell := SphereMesh.new()
	shell.radius = BEAD_RADIUS * 2.0
	shell.height = BEAD_RADIUS * 4.0
	shell.radial_segments = 12
	shell.rings = 6
	halo.mesh = shell
	halo.material_override = _bead_material(look.light, 0.28, int(look.get("order", GLOW_PRIORITY)))
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bead.add_child(halo)
	bead.visible = false
	_holder.add_child(bead)
	return bead

static func _bead_material(colour: Color, alpha: float, order := GLOW_PRIORITY) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(colour.r, colour.g, colour.b, alpha)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.render_priority = order
	return material

## Puts pipe `index`'s bead `t` (0 to 1) of the way along, eased, hidden while it is
## under a deck; with reduced motion it rests at the crossing end for the whole trip.
func _place_bead(index: int, t: float) -> void:
	var link: Dictionary = _links[index]
	var bead: Node3D = link.get("strip")
	if bead == null: return
	var pts: PackedVector3Array = link.pts
	var want := float(link.length) * (1.0 if reduced_motion else t * t * (3.0 - 2.0 * t))
	var run := 0.0
	var at := pts[pts.size() - 1]
	var hide := false
	for i in range(1, pts.size()):
		var seg := pts[i - 1].distance_to(pts[i])
		if run + seg >= want and seg > 0.0:
			at = pts[i - 1].lerp(pts[i], (want - run) / seg)
			hide = bool(link.under[i]) and bool(link.under[i - 1])
			break
		run += seg
	bead.position = at
	bead.visible = not hide

## The glow strips, which the static fold must leave whole.
func moving_nodes() -> Array:
	var found: Array = []
	for link: Dictionary in _links:
		if link.get("strip") is Node: found.append(link.strip)
	return found

func moving() -> bool:
	return not _trips.is_empty()

## What a control is doing now, in the snapshot's terms: a lever's or pad's
## on, a selector's value, a receiver's light.
static func _state_of(link: Dictionary, state: Dictionary) -> String:
	var id := str(link.control)
	if str(link.group) == "receivers": return str(bool(state.get("optics", {}).get("signals", {}).get(id, false)))
	match str(link.kind):
		"lever": return str(bool(state.get("levers", {}).get(id, false)))
		"pad": return str(bool(state.get("hold_pads", {}).get(id, false)))
	return str(state.get("controls", {}).get(id, ""))

## Starts the glow along the way of a control that has no real link, whose control changed since the last snapshot.
## The first snapshot only notes where every control stands.
func present(state: Dictionary) -> void:
	_ensure_built()
	if _links.is_empty(): return
	for index in range(_links.size()):
		var link: Dictionary = _links[index]
		var key := "%s>%s" % [link.control, link.gate]
		var now := _state_of(link, state)
		var had: Variant = _last.get(key)
		_last[key] = now
		if had == null or had == now: continue
		# A pad is used when it goes down, a lever either way.
		if str(link.kind) == "pad" and now != "true": continue
		_start(index)

func _start(index: int) -> void:
	var time := trip_seconds(float(_links[index].length), reduced_motion, str(_links[index].style) == LinkChooser.PIPE)
	for trip: Dictionary in _trips:
		if trip.link == index:
			trip.t = 0.0
			trip.time = time
			_place(index, 0.0)
			return
	var strip: Node3D = _links[index].get("strip")
	if strip == null: return
	_trips.append({"link": index, "t": 0.0, "time": time})
	_place(index, 0.0)

func advance(delta: float) -> void:
	var keep: Array[Dictionary] = []
	for trip: Dictionary in _trips:
		trip.t = float(trip.t) + delta / float(trip.time)
		if float(trip.t) >= 1.0:
			var strip: Node3D = _links[trip.link].get("strip")
			if strip != null: strip.visible = false
			continue
		_place(int(trip.link), float(trip.t))
		keep.append(trip)
	_trips = keep

## Lights link `index`'s glow `t` (0 to 1) of its trip: the whole strip and both
## rings fade in, hold and fade out; the rings also swell, except with reduced
## motion, where everything stays still.
func _place(index: int, t: float) -> void:
	if str(_links[index].style) == LinkChooser.PIPE:
		_place_bead(index, t)
		return
	var strip: Node3D = _links[index].get("strip")
	if strip == null: return
	var level := envelope(t)
	var swell := 1.0 if reduced_motion else 1.0 - (1.0 - t) * (1.0 - t)
	for part: Node in strip.get_children():
		(part as MeshInstance3D).set_instance_shader_parameter("level", level)
		if part.has_meta("ring"): (part as MeshInstance3D).set_instance_shader_parameter("swell", swell)
	strip.visible = true

## Every glow and the memory of every control's state let go.
func forget() -> void:
	_trips.clear()
	_last.clear()
	for link: Dictionary in _links:
		var strip: Node3D = link.get("strip")
		if strip != null: strip.visible = false

## The share of a way that must lie over water or a gap for a pipe, in this link style (a marsh pipe needs over half).
func wet_min() -> float:
	return float(LOOKS[_style].get("wet_min", LinkChooser.PIPE_WET_MIN))
