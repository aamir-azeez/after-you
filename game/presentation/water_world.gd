extends "res://presentation/journey_world.gd"
## A journey world on the water: the chapter's water block (the descriptor's
## "water" file, kit/water_bodies.gd) fills every gap between the floors,
## each floor is a solid deck walled down to the water's bed, and every
## crossing stands at its own height. Turn of the Tide, The Falls and Fog Marsh
## are built on it; what one of them adds (Tide's chamber and sea gates) goes
## in the hooks below. Presentation only: the water reads the snapshot and
## nothing here feeds the simulation, a recording or a checkpoint.
##
## Hooks a world may extend, each called once per stage or snapshot:
##   _forget_stage()          before a new stage's build (clear its own lists)
##   _terrain_name()          the terrain's node name ("" keeps the base's)
##   _build_water_walls()     walls of its own that hold water (register each
##                            with waters.holds_water), before the locks
##   _build_water_scenery()   whatever stands on or by the water, after the locks
##   _present_water(state, immediate)  the water and what reads it
##   _advance_water(delta)    the water each frame
##   _default_ground(height_cm), _wall_color(height_cm), _piers(island, raised)
##
## What every water world shows with no code of its own: boats riding the water
## by the float rule (kit/floats.gd: the dressing's "moored_boats", and any
## dressing "boat" prop standing over water), a drowning or a fall
## (kit/drowning.gd), and stepping stones that sink just under the water while
## they are down (shut, or pushed under), stand tall while their water has
## fallen away (journey stage_catalog.gd tall_stones) and come back again,
## never hidden and never resized. A world never builds its own (test_shared_paths guards it).

const WaterBodies = preload("res://presentation/kit/water_bodies.gd")
const WaterLocks = preload("res://presentation/kit/water_locks.gd")
const Gorge = preload("res://presentation/kit/gorge.gd")
const Models = preload("res://presentation/kit/models.gd")
## Every boat that floats is the rowboat model at this size, so one set of
## float numbers (Floats "rowboat") holds for all of them.
const ROWBOAT_SIZE := 0.83
## A boat's mooring pile: from its water's bed to this far over its highest level.
const PILE_OVER := 0.19
## Where a stone that is down rests: its top this far under the water (m), and
## how fast it sinks and rises (m a second).
const STONE_UNDER := 0.10
const STONE_RATE := 0.45
## How far over its open height a stone its water left high stands (m), clear
## above the floors it joins, so no pip steps on; a pip already on it rides up.
## A world builds each stone once, long enough to stand this tall with its foot
## still STONE_FOOT under its bed.
const STONE_TALL := 0.45
## How far under its bed (m) a stone's foot stands at its highest, so the bed
## always hides the foot and the water only covers more or less of the stone.
const STONE_FOOT := 0.30
const JourneyCatalog = preload("res://core/journey/stage_catalog.gd")
## What line_blocks keeps a fishing line off (m): a wall's coping over its top, how far a wall stands out from its floor, how
## far under a floor's top a wall may end and still be a parapet (kit/water_bodies.gd _build_parapets), and how far a drop of
## more than POUR_DROP between two bodies throws its foam.
const WALL_COPING := 0.05
const WALL_DEEP := 0.2
const WALL_UNDER := 0.2
const POUR_DROP := 0.3
const POUR_REACH := 1.7

## The water kit for the shown stage.
var waters := WaterBodies.new(self)
## Where the spirits stand (plan cm), refilled each snapshot for the locks and
## the wall fade.
var _water_spirits := PackedVector2Array()
## Dressing parts that turn on their own (a kit prop's "Spin" node, whose
## meta "spin" is radians a second, as a mill wheel's): held here, so the
## static fold batches each under itself and it still turns.
var _spinning: Array[Node3D] = []
## Running water in the falls' look (kit/props.gd _falls_material: a falls,
## a pour, a curtain): this world's own copy of the look, gathered once a
## stage, whose clock is the world's, so it runs with the world, holds still
## with Reduce motion and never moves another world's water.
var _flow_looks: Dictionary = {}
var _flows_gathered := false
## The water world's own clock (seconds), for every bob.
var _clock := 0.0
## Boats riding the water (each a node, its keel at its origin).
var _boats: Array[Node3D] = []
## Dressing "boat" props standing over water, built as floating boats once
## the water stands: [{"at": [x, z] cm, "heading": radians, "water": body id}].
var _floating: Array = []
## Stepping stones (crossings standing in the water): id -> {"deck", "rest"
## (its open height), "water" (body id), "down", "tall", "y" (shown height)}.
var _stones: Dictionary = {}
## The water's moves (WaterBodies.moves) every stone was last seen at rest at, -1 while one may still move.
var _stones_rest := -1
## Slack decks that can sink into their water (a crossing hanging slack through it): id -> {"piece", "deck",
## "level" (the water's shown level, m), "shown" (the state last worked out)}.
var _sunk: Dictionary = {}
## The few nodes the rings of every sunk deck spread from (SUNK_MARKS), each stood at a waterline point or lifted off the water.
var _ring_marks: Array[Node3D] = []
## Water that stands over the crossings a draining lever holds shut (_build_drain_pools).
var _drain_pools: Array[Dictionary] = []
## How far over its deck the water stands while the lever holds it (m): a skin of water just
## over it, never a block standing up out of the water round it. How far under the deck it
## drains, how long it takes to drain or fill (s), and how long the stones stay dark after the
## water leaves them (s).
const DRAIN_OVER := 0.06
const DRAIN_UNDER := 0.50
const DRAIN_SECONDS := 2.0
const DRAIN_WET_SECONDS := 2.5
## The dark wet sheen on a crossing's stones and steps.
const DRAIN_WET := Color(0.08, 0.20, 0.27, 0.46)

func show_stage(stage: Dictionary) -> void:
	if str(stage.get("id", "")) == displayed_stage_id: return
	_spinning.clear()
	_flows_gathered = false
	_boats.clear()
	_floating.clear()
	_stones.clear()
	_stones_rest = -1
	_sunk.clear()
	_ring_marks.clear()
	_drain_pools.clear()
	_forget_stage()
	waters.start(stage, _water_block(), _standing_routes(stage))
	await super.show_stage(stage)
	var name_given := _terrain_name()
	if not name_given.is_empty(): terrain.name = name_given
	await waters.build_bodies()
	await waters.build_walls()
	await _build_step()
	await _build_water_walls()
	await waters.build_locks(WaterLocks.bake_path(_chapter_key(), displayed_stage_id))
	_raise_gates()
	# Every wall now stands: a coil behind one goes.
	drop_unseen_coils(waters.standing_walls())
	await _build_water_scenery()
	_build_drain_pools()
	_build_boats()
	_find_stones(stage)
	_track_sunk_decks()
	# The dressing's gorge: rock behind the floors and rainbows in the spray.
	await Gorge.build(self, dressing.get("gorge", {}))

## A control the dressing lists in "water_driven" (a sluice, a gate the water
## itself moves) has no pipe; its letters show as any other's (kit/pair_tags.gd).
func _build_gate_links(view: Dictionary) -> void:
	_skip_water_links()
	super(view)

## What the water itself shows needs no drawn link (_build_gate_links); a world that draws its
## own gate links (tide_world) calls this too.
func _skip_water_links() -> void:
	for id: Variant in dressing.get("water_driven", []): control_links.skip(str(id))

## A lever the dressing's "drained_by" lists works a sluice: water stands over
## every crossing a gate holds shut on it while it is off, and drains away to show
## the deck while it is on (the water is the visible cause, so the lever has no link:
## list it in "water_driven" too). Zero per-level code; the water takes the look of
## the water round it.
## The levers the last snapshot showed, for pools built after it (a stage still building when it was shown).
var _drain_levers: Dictionary = {}

func _build_drain_pools() -> void:
	for lever: Variant in dressing.get("drained_by", []):
		for gate: Dictionary in current_level.get("gates", []):
			if not (str(lever) in PairTags.predicate_references(gate.get("when", {}))): continue
			var route: Dictionary = {}
			for each: Dictionary in chapter_definition.get("bridges", []) + chapter_definition.get("stairs", []):
				if str(each.id) == str(gate.route_id): route = each
			if route.is_empty(): continue
			var r := waters.crossing_rect(route)
			# A step over no water has no pool to stand over it.
			if waters.body_of(r).is_empty(): continue
			var deck := float(WaterBodies.low_cm(route)) / 100.0
			var full := deck + DRAIN_OVER
			var node := Node3D.new()
			node.name = "DrainPool_" + str(route.id)
			node.position = Vector3(float(r[0] + r[2]) * 0.005, deck - DRAIN_UNDER, float(r[1] + r[3]) * 0.005)
			var wide := float(r[2] - r[0]) / 100.0 - 0.03
			var deep := float(r[3] - r[1]) / 100.0 - 0.03
			# The water is the river's own (kit/water_look.gd): its colour, ripples and sparkle,
			# a box from the bed up to the level the lever leaves it at.
			var fill := Primitives.mesh_node(Primitives.box_mesh(Vector3(wide, 1.0, deep)), _river_material(r), Vector3(0, -0.5, 0), node)
			fill.name = "DrainFill"
			fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			terrain.add_child(node)
			node.visible = false
			var overlay := Primitives.fresh_material(DRAIN_WET)
			overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			overlay.render_priority = 1
			# The crossing's own stones or boards, copied a hair bigger in the wet sheen: they darken while the water
			# stands on them and dry out slowly once it has gone (the deck's own parts are never touched).
			var sheen := Node3D.new()
			sheen.name = "WetSheen"
			terrain.add_child(sheen)
			var parts: Array[MeshInstance3D] = []
			if _decks.has(str(route.id)): _collect_meshes(_decks[str(route.id)], parts)
			var to_terrain := terrain.global_transform.affine_inverse()
			for part: MeshInstance3D in parts:
				if part.mesh == null or not part.visible: continue
				var copy := MeshInstance3D.new()
				copy.mesh = part.mesh
				copy.material_override = overlay
				copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var placed := to_terrain * part.global_transform
				placed.basis = placed.basis * Basis.from_scale(Vector3(1.03, 1.08, 1.03))
				copy.transform = placed
				sheen.add_child(copy)
			var dry := deck - DRAIN_UNDER
			_drain_pools.append({"node": node, "fill": fill, "sheen": sheen, "overlay": overlay, "lever": str(lever), "deck": deck, "full": full, "dry": dry, "rate": (full - dry) / DRAIN_SECONDS, "target": dry, "bottom": waters.seabed(), "wet": 0.0, "level": dry})
	# A pool built after the first snapshot was shown stands at that snapshot.
	_present_drain_pools(_drain_levers, true)

func _collect_meshes(from: Node, into: Array[MeshInstance3D]) -> void:
	if from is MeshInstance3D: into.append(from)
	for child in from.get_children(): _collect_meshes(child, into)

func _present_drain_pools(levers: Dictionary, immediate: bool) -> void:
	_drain_levers = levers
	for pool: Dictionary in _drain_pools:
		pool.target = pool.dry if bool(levers.get(pool.lever, false)) else pool.full
		# The first look, a seek or a retry, and reduced motion show it settled.
		if immediate or reduced_motion or not bool(pool.get("seen", false)):
			pool.wet = 1.0 if float(pool.target) >= float(pool.full) else 0.0
			_set_pool(pool, float(pool.target))
		pool.seen = true

func _advance_drain_pools(delta: float) -> void:
	for pool: Dictionary in _drain_pools:
		var node: Node3D = pool.node
		if not is_instance_valid(node): continue
		if not is_equal_approx(float(pool.level), float(pool.target)):
			_set_pool(pool, move_toward(float(pool.level), float(pool.target), float(pool.rate) * maxf(delta, 0.0)))
		# The stones stay dark a while after the water leaves them, then dry.
		if float(pool.level) >= float(pool.full) - 0.001: pool.wet = 1.0
		elif float(pool.wet) > 0.0: pool.wet = move_toward(float(pool.wet), 0.0, maxf(delta, 0.0) / DRAIN_WET_SECONDS)
		_show_wet(pool)

## The water stands at `level`: a box from the bed up to it, drawn until it has drained under the deck.
func _set_pool(pool: Dictionary, level: float) -> void:
	var node: Node3D = pool.node
	var height := maxf(level - float(pool.bottom), 0.02)
	pool.level = level
	node.position.y = level
	(pool.fill as Node3D).scale.y = height
	(pool.fill as Node3D).position.y = -height * 0.5
	node.visible = level > float(pool.dry) + 0.001
	_show_wet(pool)

func _show_wet(pool: Dictionary) -> void:
	var overlay: StandardMaterial3D = pool.overlay
	(pool.sheen as Node3D).visible = float(pool.wet) > 0.001 and float(pool.level) < minf(float(pool.full) - 0.001, float(pool.deck) + 0.02)
	overlay.albedo_color = Color(DRAIN_WET.r, DRAIN_WET.g, DRAIN_WET.b, DRAIN_WET.a * float(pool.wet))

## The river's own water material for a crossing's rect (cm), so what runs over it matches the water round it.
func _river_material(rect: Array) -> Material:
	var made: Material = waters.look.flood_material(waters.body_of(rect), Vector2(float(rect[0]) * 0.01, float(rect[1]) * 0.01))
	return made if made != null else Props._falls_material()

## The drawn face of the body of water over terrain point `at` (m), where it stands now; NAN over none.
func water_face(at: Vector3) -> float:
	return _face_of(waters.body_under(Vector2(at.x, at.z) * 100.0))

## Also the walls that hold the water (kit/water_bodies.gd): a parapet round every floor lower than the water can stand
## beside it, and the wall or the pour where two bodies meet.
func line_blocks() -> Dictionary:
	var blocks := super.line_blocks()
	var bodies: Array = _water_block().get("bodies", [])
	var coping: float = waters.wall_top() + WALL_COPING
	for island: Dictionary in current_level.get("islands", []):
		var height := float(island.get("height_cm", 0)) / 100.0
		var floor := PropRules.rect(drawn_rect(island))
		var highest := -INF
		for body: Dictionary in bodies:
			if body.rects.any(func(r: Array) -> bool: return PropRules.rect(r).intersects(floor.grow(WALL_DEEP))): highest = maxf(highest, body.levels.values().max())
		if height < highest and height - WALL_UNDER < waters.wall_top(): blocks.solids.append_array(_rim(floor, coping))
	for one: Dictionary in bodies:
		for other: Dictionary in bodies:
			var here := _face_of(str(one.id))
			var over := _face_of(str(other.id))
			if one == other or is_nan(here) or is_nan(over): continue
			for r: Array in one.rects:
				for next: Array in other.rects:
					# The water of the higher body lands this far into the lower one.
					var reach := POUR_REACH if over > here + POUR_DROP else WALL_DEEP
					var met := PropRules.rect(next).grow(reach).intersection(PropRules.rect(r))
					if met.has_area(): blocks.solids.append({"rect": met, "low": -INF, "high": maxf(maxf(over, here), coping)})
	return blocks

func _face_of(body: String) -> float:
	var drawn: Variant = waters.bodies.get(body)
	return (drawn as Node3D).position.y if drawn is Node3D and is_instance_valid(drawn) else NAN

## The four walls round `floor` (m), up to `top`.
static func _rim(floor: Rect2, top: float) -> Array:
	var round := floor.grow(WALL_DEEP)
	return [Rect2(round.position, Vector2(WALL_DEEP, round.size.y)), Rect2(Vector2(floor.end.x, round.position.y), Vector2(WALL_DEEP, round.size.y)),
		Rect2(round.position, Vector2(round.size.x, WALL_DEEP)), Rect2(Vector2(round.position.x, floor.end.y), Vector2(round.size.x, WALL_DEEP))].map(func(side: Rect2) -> Dictionary: return {"rect": side, "low": -INF, "high": top})

func _forget_stage() -> void:
	pass

func _terrain_name() -> String:
	return ""

func _build_water_walls() -> void:
	pass

func _build_water_scenery() -> void:
	pass

## The chapter's water block: the descriptor's "water" file, or {} for none.
func _water_block() -> Dictionary:
	var path := str(_descriptor().get("water", ""))
	return {} if path.is_empty() else LazyScripts.fetch(path).DATA

## Crossings that stand in the water as they are, never walled: the
## dressing's "stones" decks and the stage's sinking stones.
func _standing_routes(stage: Dictionary) -> Array:
	var decks: Dictionary = DressingCatalog.for_key(_chapter_key()).get("decks", {})
	var standing: Array = decks.keys().filter(func(id: String) -> bool: return decks[id] == "stones")
	for id: Variant in stage.get("sinking", []):
		if str(id) not in standing: standing.append(str(id))
	return standing

## How far (m) either side of a spillway's line its rock and falling water reach under a deck, and how far
## (m) a deck stays clear above the lip.
const SPILL_REACH := 0.6
const SPILL_CLEAR := 0.12

## A crossing whose slack deck would hang into a spillway's rock lip and falling water becomes a gate
## (kit/pieces/taut_bridge.gd raise_leaves): shut, its halves stand raised from their banks, never
## under them. Measured from the real spillways (the lock runs) once they stand; a deck that dips into
## plain water, or has no spillway under it, keeps its sag.
func _raise_gates() -> void:
	if waters.locks == null: return
	for definition: Dictionary in current_level.get("bridges", []):
		var piece: RefCounted = crossing_pieces.get(str(definition.id))
		if piece == null or piece.style != "taut" or piece.raised(): continue
		if _hangs_into_spill(piece, definition): piece.raise_leaves()

func _hangs_into_spill(piece: RefCounted, definition: Dictionary) -> bool:
	var deck: Node3D = piece.deck
	var across_x: bool = piece.runs_along_x()
	var centre := deck.position.x if across_x else deck.position.z
	var rect := drawn_rect(definition)
	var width_from := float(rect[1] if across_x else rect[0])
	var width_to := float(rect[3] if across_x else rect[2])
	var room_above := float(definition.get("height_cm", 0)) / 100.0
	for run: Dictionary in waters.locks.runs:
		if str(run.kind) != WaterLocks.SPILL or bool(run.along_x) == across_x: continue
		if float(run.to) < width_from or float(run.from) > width_to: continue
		var line := (float(run.line) + float(run.get("shift", 0.0))) / 100.0 - centre
		var span: Vector2 = piece.span()
		if line < span.x - SPILL_REACH or line > span.y + SPILL_REACH: continue
		var room: float = room_above - float(run.lip) - SPILL_CLEAR
		var reach := -SPILL_REACH
		while reach <= SPILL_REACH + 0.001:
			if piece.hang_at(line + reach) > room: return true
			reach += 0.2
	return false

## How far (m) under its water's surface a slack deck's middle must hang to count as sunk.
const SUNK_BY := 0.03

## Every slack deck that can hang into the water under it sways while it does (kit/pieces/taut_bridge.gd
## set_sunk, sway_to: the world's clock, never the simulation's), and the deck itself draws the foam
## where its planks and ropes cut the surface (set_waterline). Each deck's water tells it its level (waters.ride).
func _track_sunk_decks() -> void:
	for definition: Dictionary in current_level.get("bridges", []):
		var id := str(definition.id)
		var piece: RefCounted = crossing_pieces.get(id)
		if piece == null or piece.style != "taut": continue
		var deck: Node3D = piece.deck
		var body := waters.body_under(Vector2(deck.position.x, deck.position.z) * 100.0)
		if body.is_empty() or waters.levels_of(body).is_empty(): continue
		_sunk[id] = {"piece": piece, "deck": deck, "level": NAN, "poses": -1, "wet": false, "walled": id in waters.walled, "sunk": false, "shown": Vector3(NAN, NAN, NAN), "id": id}
		waters.ride(body, _deck_level.bind(id))

## Calls `follow` with the level (m) of the water under `at` (the terrain's space), now and whenever it changes: anything
## standing in the water keeps its waterline foam (kit/waterline_foam.gd) on the surface through it. Nothing under a
## spot with no water.
func ride_water_under(at: Vector3, follow: Callable) -> void:
	var body := waters.body_under(Vector2(at.x, at.z) * 100.0)
	if body.is_empty() or waters.levels_of(body).is_empty(): return
	waters.ride(body, follow)

## The waterline foam round something fixed standing in the water (a mooring post, a lamp's pile): a round ring
## `wide` m across where the water under `at` (the terrain's space) cuts it, from `foot` up to `top` (m). It follows
## the water and goes once the thing is under it or clear of it.
func foam_round(at: Vector3, wide: float, top: float, foot: float) -> void:
	var foam := WaterlineFoam.build(terrain, "PostFoam")
	foam.ring(Vector3(at.x, 0.0, at.z), Vector2(wide, wide), 1.0, 0.0)
	ride_water_under(at, func(level: float) -> void: foam.surface(level, top, foot))

func _deck_level(level: float, id: String) -> void:
	if not _sunk.has(id): return
	_sunk[id].level = level
	_refresh_sunk(_sunk[id])

## Each frame: a sunk deck sways with the world's clock (held still under Reduce motion), its foam with it.
func _sway_sunk_decks() -> void:
	for id: String in _sunk:
		var entry: Dictionary = _sunk[id]
		var piece: RefCounted = entry.piece
		if is_nan(entry.level): continue
		# A deck that has not been put anywhere since is as it was told (moving water tells it itself, _deck_level).
		if piece.poses != entry.poses or (entry.walled and _deck_wet(id) != entry.wet): _refresh_sunk(entry)
		if entry.sunk and not reduced_motion: piece.sway_to(time)
		elif not piece.still: piece.sway_to(NAN)

## Works out whether the deck is sunk (its middle hanging under the surface) and tells it where the water
## stands, when its sag or its water has moved since last time.
func _refresh_sunk(entry: Dictionary) -> void:
	var piece: RefCounted = entry.piece
	# A gate never hangs into its water.
	if piece.raised(): entry.level = NAN
	var level: float = entry.level
	if is_nan(level): return
	var wet := _deck_wet(entry.id)
	entry.poses = piece.poses
	entry.wet = wet
	var now := Vector3(piece.sag(), level, 1.0 if wet else 0.0)
	if now.is_equal_approx(entry.shown): return
	entry.shown = now
	var drop: float = (entry.deck as Node3D).position.y - level
	entry.sunk = piece.sag() > drop + SUNK_BY
	piece.set_sunk(entry.sunk)
	# Foam only where the surface is seen: a walled crossing is a dry pit unless its flood shows (while shut).
	piece.set_waterline(drop if wet else NAN)

## Whether water stands over the crossing `id` now: always, unless it is walled (a pit kept dry) and its flood is not showing.
func _deck_wet(id: String) -> bool:
	if id not in waters.walled: return true
	var flood: Variant = waters.floods.get(id)
	return flood != null and is_instance_valid(flood.node) and (flood.node as Node3D).visible

## A crossing standing in the water is a row of stones that sink and rise:
## never pulled taut.
func _pulls_deck(definition: Dictionary) -> bool:
	return str(definition.id) not in _standing_routes(current_level) and super._pulls_deck(definition)

# --- Boats: every one by the float rule ---

## The dressing's "moored_boats", and every "boat" prop that stands over
## water, ride their water's level (and bob unless motion is reduced). Each
## sits by the float rule (kit/floats.gd "rowboat"): its keel at its origin,
## solid up to its floorboards, which stay over the water all through its bob,
## and open above them inside its gunwale. A pile it is tied to stands beside it.
func _build_boats() -> void:
	for spec: Dictionary in dressing.get("moored_boats", []) + _floating:
		var at := point(spec.at)
		var boat := Node3D.new()
		boat.name = "MooredBoat"
		boat.position = at
		boat.rotation.y = float(spec.heading)
		boat.set_meta("phase", float(spec.at[0]) * 0.013)
		# A dressing boat prop, floated: still the dressing's (test_dressing_lint counts it).
		if spec.has("dressing"): boat.set_meta("dressing_kind", "boat")
		terrain.add_child(boat)
		# The rowboat model along z, its keel at the node's origin (the float rule).
		var hull := Models.moving(Props.ROWBOAT, "rowboat", Props.rowboat_colors(), boat)
		hull.transform = Transform3D(Basis(Vector3.UP, -PI / 2.0).scaled(Vector3.ONE * ROWBOAT_SIZE), Vector3.ZERO)
		var water := str(spec.water)
		var bottom := waters.bed(water)
		var top: float = float(Array(waters.levels_of(water).values()).max()) + PILE_OVER
		cylinder(0.035, top - bottom, Parts.TIMBER_DARK, Vector3(at.x + 0.32, (top + bottom) * 0.5, at.z - 0.36), terrain).name = "MooringPile"
		_boats.append(boat)
		# Its own foam, as a raft's, rather than the water's printed edge.
		hull.set_meta(WaterBodies.WaterLook.NO_FOOT, true)
		boat.set_meta("foam", WaterlineFoam.rowboat(boat))
		waters.ride(water, _float_boat.bind(boat), true, boat)

func _float_boat(level: float, boat: Node3D) -> void:
	if not is_instance_valid(boat): return
	boat.position.y = Floats.keel("rowboat", level, _clock, float(boat.get_meta("phase")), reduced_motion)
	var foam: RefCounted = boat.get_meta("foam")
	foam.set_clock(NAN if reduced_motion else _clock)
	foam.ride(level - boat.position.y)

## A dressing "boat" standing over water (off every floor, inside a body) is
## not a prop: it floats, built with the moored boats once the water stands.
func _takes_prop(spec: Dictionary) -> bool:
	if str(spec.get("kind", "")) != "boat" or waters.water.is_empty(): return false
	var at: Array = spec.get("at", [])
	if at.size() != 2: return false
	for island: Dictionary in current_level.get("islands", []):
		if WaterBodies._inside(at, island.rect_cm): return false
	var water := waters.body_of([at[0], at[1], at[0], at[1]])
	if water.is_empty(): return false
	_floating.append({"at": at, "heading": deg_to_rad(float(spec.get("rot", 0))) + PI / 2.0, "water": water, "dressing": true})
	return true

# --- Currents: marks on the water ---

## A current's mark lies on open water only: off every floor and crossing and
## inside a body of this world's water.
func _current_water(at: Vector3, view: Dictionary) -> bool:
	if waters.water.is_empty(): return super._current_water(at, view)
	var cm := [at.x * 100.0, at.z * 100.0, at.x * 100.0, at.z * 100.0]
	return super._current_water(at, view) and not waters.body_of(cm).is_empty() and not WaterBodies.covered(cm[0], cm[1], waters.basin_rects())

## Each leg rides the body under its middle, so its marks sit on the water at
## every level.
func _ride_current(legs: Array) -> void:
	if waters.water.is_empty(): return
	for index in range(legs.size()):
		var middle: Vector3 = (legs[index].from + legs[index].to) * 50.0
		var water := waters.body_of([middle.x, middle.z, middle.x, middle.z])
		if not water.is_empty(): waters.ride(water, _current_piece.set_level.bind(index))

# --- Stepping stones: down under the water, never hidden ---

## The stage's stepping stones that have a deck: the crossings that stand in
## the water (the dressing's "stones" decks, the stage's sinking stones) and
## every crossing laid in the "stones" deck style.
func _find_stones(stage: Dictionary) -> void:
	var standing := _standing_routes(stage)
	for id: String in _decks:
		var deck: Node3D = _decks[id]
		if id not in standing and (new_pieces == null or new_pieces.deck_style(id) != "stones"): continue
		var water := waters.body_of(_route_rect(id))
		# The deck's stones' waterline foam (kit/waterline_foam.gd, laid with them by kit/pieces/deck.gd), if it has one.
		_stones[id] = {"deck": deck, "rest": deck.position.y, "water": water, "down": false, "tall": false, "y": deck.position.y, "bed": waters.bed(water), "foam": deck.get_meta(WaterlineFoam.META, null)}

func _route_rect(id: String) -> Array:
	for route: Dictionary in current_level.get("bridges", []):
		if str(route.id) == id: return route.rect_cm
	return [0, 0, 0, 0]

## A stone is down while its crossing is shut, or once it is pushed under (a
## drowning on it): it stays in view, sinking to just under its water. A shut
## stone its water has fallen away from stands tall instead, the same rule the
## simulation plays (stage_catalog.gd left_high), and a fall off it leaves it so.
func _present_stones(state: Dictionary, immediate: bool) -> void:
	var routes: Dictionary = state.get("bridges", {})
	var drowned: Dictionary = state.get("drowned", {})
	var sunk := "" if drowned.has("fell") or drowned.has("dropped") or drowned.has("floated") else str(drowned.get("route", ""))
	var controls: Dictionary = state.get("controls", {})
	for id: String in _stones:
		var stone: Dictionary = _stones[id]
		if not is_instance_valid(stone.deck): continue
		var down := not bool(routes.get(id, false)) or id == sunk
		var tall := down and id != sunk and JourneyCatalog.left_high(chapter_definition, id, controls)
		if down != stone.down or tall != stone.tall or immediate: _stones_rest = -1
		stone.down = down
		stone.tall = tall
		stone.deck.visible = true
		if immediate or reduced_motion:
			var y := _stone_target(stone)
			if y != stone.y: _stones_rest = -1
			stone.y = y
			stone.deck.position.y = stone.y

## The length of a stone built once (m), from its top down to its foot: from
## its open height `rest` up STONE_TALL where its water leaves it high, down to
## STONE_FOOT under the bed `bed` of its water. Whatever the water does, a
## stone never changes size: it only moves whole (_stone_target).
static func stone_length(rest: float, bed: float) -> float:
	return rest + STONE_TALL - bed + STONE_FOOT

## stone_length() of crossing `route` (a definition): its open height over the
## bed of the water it stands in.
func stone_drop(route: Dictionary) -> float:
	return stone_length(float(WaterBodies.low_cm(route)) / 100.0, waters.bed(waters.body_of(route.rect_cm)))

## Where the water under crossing `route` (a definition) stands at rest, from its
## open height (m, negative below it): where a fall off the crossing lands.
func pool_drop(route: Dictionary) -> float:
	return waters.rest_level(waters.body_of(route.rect_cm)) - float(WaterBodies.low_cm(route)) / 100.0

## Where a stone heads: its open height, STONE_TALL over it while left high,
## or just under its water while down.
func _stone_target(stone: Dictionary) -> float:
	if stone.tall: return float(stone.rest) + STONE_TALL
	if not stone.down: return float(stone.rest)
	return minf(float(stone.rest), _stone_level(stone) - STONE_UNDER)

## Where the water a stone stands in is now (m), the stone's own height when it has none shown.
func _stone_level(stone: Dictionary) -> float:
	var body: Node3D = waters.bodies.get(str(stone.water))
	return float(body.get_meta("shown")) if is_instance_valid(body) and body.has_meta("shown") else float(stone.rest)

func _sink_stones(delta: float) -> void:
	if _stones_rest == waters.moves: return
	_stones_rest = waters.moves
	for stone: Dictionary in _stones.values():
		if not is_instance_valid(stone.deck): continue
		var target := _stone_target(stone)
		var moving := not is_equal_approx(float(stone.y), target)
		if moving:
			stone.y = target if reduced_motion else move_toward(float(stone.y), target, STONE_RATE * maxf(delta, 0.0))
			stone.deck.position.y = stone.y
			_stones_rest = -1
		_foam_stone(stone, moving)

## A stone's waterline foam (kit/waterline_foam.gd): its rings stand on its water and show by how far the stone's top
## breaks the surface, so a stone sinking or rising foams only while it does. The shared sinking path for every row of
## stones (a tide's logs, the falls' stones); the foam's clock runs only while a stone moves.
func _foam_stone(stone: Dictionary, moving: bool) -> void:
	var foam: RefCounted = stone.foam
	if foam == null: return
	var y := float(stone.y)
	if moving: foam.set_clock(NAN if reduced_motion else time)
	foam.surface(_stone_level(stone) - y, 0.0, float(stone.bed) - STONE_FOOT - y)

## A spirit on a stone rides it up while the stone stands over its open
## height (left high), the live pip and the memory alike; a falling or
## drowning spirit is the drowning kit's.
func _carry(role: String, actor: Node3D) -> Vector3:
	var lift := super._carry(role, actor)
	return lift if drowning.slot == role else lift + Vector3(0.0, stone_lift(role), 0.0)

## How high spirit `slot` rides over its snapshot place on a stone left high (m).
func stone_lift(slot: String) -> float:
	var stone: Dictionary = _stones.get(str(_floors.get(slot, "")), {})
	return 0.0 if stone.is_empty() else maxf(0.0, float(stone.y) - float(stone.rest))

# --- Floors: solid decks with walls down to the water ---

func _shore(island: Dictionary, _color: Color) -> void:
	var height := float(island.get("height_cm", 0)) / 100.0
	var raised := Node3D.new()
	raised.name = "Deck_" + str(island.id)
	raised.position.y = height
	terrain.add_child(raised)
	_surface_nodes[str(island.id)] = raised
	raised.set_meta("bounds", island.rect_cm.duplicate())
	var style := _ground_style(str(island.id))
	if style.is_empty(): style = _default_ground(int(island.get("height_cm", 0)))
	var hole: Dictionary = {}
	for drop: Dictionary in current_level.get("drops", []):
		if drop.surface_id == island.id: hole = drop
	# A drop keeps a real opening in its floor; no decal covers it.
	Surfaces.build(island, style, raised, false, _floor_shape(island, hole.get("rect_cm", [])))
	if str(island.id) in waters.water.get("piers", []):
		# A floor on piers: water runs under it, so it gets no walls.
		raised.set_meta("tide_occluder", true)
		_upper_islands.append(raised)
		_piers(island, raised)
	else:
		_deck_walls(island, raised)
	_surface_built(island, raised)

## A floor's ground when the dressing names none, by its height in cm.
func _default_ground(_height_cm: int) -> String:
	return "harbour"

## The wall under a floor, by its height in cm: the water block's masonry.
func _wall_color(_height_cm: int) -> Color:
	return waters.water.get("stone", Parts.STONE)

## What holds up a floor on piers.
func _piers(_island: Dictionary, _raised: Node3D) -> void:
	pass

## The rectangles a floor is drawn as (drawn_pieces), less a drop's `hole`.
func _floor_shape(island: Dictionary, hole: Array) -> Array:
	var shape: Array = []
	for piece: Array in drawn_pieces(island):
		shape.append_array(WalkReach.minus(piece, hole) if not hole.is_empty() else [piece])
	return shape

func _deck_walls(island: Dictionary, raised: Node3D) -> void:
	var shape := drawn_pieces(island)
	for r: Array in shape: _deck_wall(island, raised, r, shape)

## The wall under one piece `r` (cm) of a floor's drawn `shape`: a centimetre
## in from each side the shape's edge runs along, flush where the next piece meets it.
func _deck_wall(island: Dictionary, raised: Node3D, r: Array, shape: Array) -> void:
	var height := raised.position.y
	# Down to the bed of the pool it stands in (WaterBodies.bed_at).
	var bed := waters.bed_at(Vector2(float(r[0] + r[2]), float(r[1] + r[3])) * 0.5)
	var bottom := bed - height
	var color: Color = _wall_color(int(island.get("height_cm", 0)))
	var inset: Array = Surfaces.outer_sides(r, shape).map(func(outer: bool) -> float: return 0.01 if outer else 0.0)
	var low := Vector2(float(r[0]) / 100.0 + inset[0], float(r[1]) / 100.0 + inset[1])
	var high := Vector2(float(r[2]) / 100.0 - inset[2], float(r[3]) / 100.0 - inset[3])
	var size := Vector3(high.x - low.x, -0.20 - bottom, high.y - low.y)
	var wall := box(size, color, Vector3((low.x + high.x) * 0.5, (bottom - 0.20) * 0.5, (low.y + high.y) * 0.5), raised)
	wall.name = str(island.id) + "Wall"
	# One weathered course on the face toward the camera, just under the deck.
	box(Vector3(size.x - 0.012, 0.03, 0.02), color.darkened(0.18), Vector3(wall.position.x, -0.34, float(r[3]) / 100.0 - 0.005), raised)
	# Block courses down the face (the water block's "courses" apart, 0.28 m by
	# default; 0 for plain rock faces), and the water marks round every face.
	var course := float(waters.water.get("courses", 0.28))
	var y := -0.62
	while course > 0.0 and y > bottom + 0.08:
		var clear := true
		for level: float in waters.mark_levels().values(): clear = clear and absf(height + y - level) > 0.06
		if clear: box(Vector3(size.x + 0.016, 0.012, size.z + 0.016), color.darkened(0.10), Vector3(wall.position.x, y, wall.position.z), raised).name = "WallCourse"
		y -= course
	waters.mark_bands(Vector3(wall.position.x, 0, wall.position.z) + Vector3(0, height, 0), Vector2(size.x, size.z), bed, height - 0.20, raised, height)

func _framed_stairs() -> bool:
	return false

func _surface_height(id: String) -> float:
	# Markers on a raised crossing (the waiting steps, posts and catwalks) stand
	# at that crossing's own height, not the shared island-only lookup's zero.
	for island: Dictionary in chapter_definition.get("islands", []):
		if island.id == id: return float(island.get("height_cm", 0)) / 100.0
	for route: Dictionary in chapter_definition.get("bridges", []):
		if route.id == id: return float(route.get("height_cm", 0)) / 100.0
	return 0.0

# --- Crossings: decks at their own height ---

func _build_bridge(definition: Dictionary) -> void:
	var before := terrain.get_child_count()
	super._build_bridge(definition)
	var built: Array[Node] = []
	for index in range(before, terrain.get_child_count()): built.append(terrain.get_child(index))
	# The shared deck builder places every deck at the ground; lift all it made.
	for node: Node in built: (node as Node3D).position.y += float(definition.get("height_cm", 0)) / 100.0
	# A row of stones stands in its water from the build (_present_stones only
	# sinks or lifts it), so the ring edges (kit/water_look.gd) see it before the
	# first snapshot.
	var id := str(definition.id)
	if _decks.has(id) and id in _standing_routes(current_level): _decks[id].visible = true

# --- Each snapshot and frame ---

func present(state: Dictionary, immediate: bool = false) -> void:
	super.present(state, immediate)
	if not state.has("players"): return
	_present_stones(state, immediate)
	_present_water(state, immediate)
	var drowned: Dictionary = state.get("drowned", {})
	drowning.show(drowned, _knock_shove(drowned))

## Shown at the end of present, once the water stands at the snapshot's level.
func _present_drowned(_state: Dictionary) -> void:
	pass

## The water at the snapshot's levels, the walled stubs' floods, and the
## doors and wall fade round where the spirits stand.
func _present_water(state: Dictionary, immediate: bool) -> void:
	_present_drain_pools(state.get("levers", {}), immediate)
	waters.present_controls(state.get("controls", {}), immediate)
	waters.show_floods(_crossing_shown)
	_occupy_water(state, immediate)

## Where the spirits stand, from the snapshot's positions, so live play, the
## memory, a retry and a replay all agree: a door dips while one stands in its
## mouth, and the walls in front of one on a walled stub fade.
func _occupy_water(state: Dictionary, immediate: bool) -> void:
	var players: Dictionary = state.get("players", {})
	_water_spirits.resize(players.size())
	var index := 0
	for slot: String in players:
		_water_spirits[index] = Vector2(float(players[slot].x), float(players[slot].z))
		index += 1
	waters.occupy(_water_spirits, state.get("bridges", {}), immediate or reduced_motion)

func _advance_camera(delta: float) -> void:
	_advance_water(delta)
	super._advance_camera(delta)

func advance_ambient(delta: float) -> void:
	super.advance_ambient(delta)
	_advance_water(delta)

func _advance_water(delta: float) -> void:
	_clock += maxf(delta, 0.0)
	waters.advance(delta)
	_advance_drain_pools(delta)
	if not _stones.is_empty(): _sink_stones(delta)
	if not _sunk.is_empty(): _sway_sunk_decks()
	waters.advance_fade(delta)
	if not reduced_motion:
		waters.bob()
		# From the world's clock, so a frame shows the same turn however it is reached.
		for part: Node3D in _spinning:
			if is_instance_valid(part): part.rotation.z = time * float(part.get_meta("spin"))
		if not _flows_gathered: _gather_flows()
		for look: ShaderMaterial in _flow_looks.values(): look.set_shader_parameter(&"clock", time)

## Moves this stage's running water onto the world's own copies of the falls'
## look (the wide one and the narrow stream's).
func _gather_flows() -> void:
	_flows_gathered = true
	var falls: Material = Props._falls_material()
	var stream: Material = Props._stream_material()
	for node: Node in terrain.find_children("*", "MeshInstance3D", true, false):
		var used: Material = (node as MeshInstance3D).material_override
		if used != falls and used != stream: continue
		if not _flow_looks.has(used): _flow_looks[used] = used.duplicate()
		(node as MeshInstance3D).material_override = _flow_looks[used]

func _dressed_prop(prop: Node3D) -> void:
	super._dressed_prop(prop)
	var part := prop.get_node_or_null("Spin") as Node3D
	if part != null and part.has_meta("spin"): _spinning.append(part)
	_waterline(prop)

## A dressing prop standing in the water (Props.stands_in_water(), over a
## body, off every floor: a pole down to the bed, a boat, a wreck) sends out no rings: a
## still thing makes none (only what moves does: WaterLook.ripple_from). It darkens no
## ground: there is none under it, so its contact shadow goes and it is marked "in_water" (test_dressing_lint reads it).
func _waterline(prop: Node3D) -> void:
	var spec: Dictionary = prop.get_meta("dressing_spec", {})
	var at := Vector2(prop.position.x, prop.position.z)
	if not Props.stands_in_water(str(spec.get("kind", ""))) or waters.body_under(at * 100.0).is_empty(): return
	for island: Dictionary in current_level.get("islands", []):
		if PropRules.rect(island.rect_cm).grow(PropRules.LIP).has_point(at): return
	ContactShadows.set_off(prop, true)
	prop.set_meta("in_water", true)

## The water and the floods move with the snapshot, so they stay whole.
func _static_keep() -> Array:
	var keep := super._static_keep()
	keep.append_array(waters.moving_nodes())
	keep.append_array(_boats)
	for pool: Dictionary in _drain_pools: keep.append_array([pool.node, pool.sheen])
	for stone: Dictionary in _stones.values(): keep.append(stone.deck)
	return keep
