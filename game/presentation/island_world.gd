extends Node3D

## `surface`: what the ground under the foot is made of (kit/surfaces.gd STEP_OF), "" on none.
signal footstep(spirit: String, surface: String)
## A pip's feet came down on a stone or log after a hop (kit/stone_hops.gd): its slot and the piece kind.
signal hopped(spirit: String, kind: String)
## Something happening on screen has a sound of its own: the fixed cue `cue` (services/sound_cues.gd) at global point
## `at` (null: nowhere in particular). The screen's soundscape plays it (listen_to, play_at).
signal sounded(cue: String, variant: int, at: Variant)
signal reunion
## A pip teetered at Home's edge (home_stage.gd); levels sound theirs from the sound map.
signal teetered(spirit: String)
## A mechanism started moving (direction 1 up or out, -1 down or in) or
## stopped (0); sent on changes only. The soundscape plays its loop
## (services/sound_cues.gd MOTION). Reduce motion snaps instead of moving.
signal mechanism_moving(kind: String, id: String, direction: int)
## Visuals consume simulation snapshots. No gameplay state is owned here.

const PlayerCopy = preload("res://presentation/player_copy.gd")
const LazyScripts = preload("res://services/lazy_scripts.gd")
const SoundCues = preload("res://services/sound_cues.gd")
const SpiritVisual = preload("res://presentation/spirit_visual.gd")
const StoneHops = preload("res://presentation/kit/stone_hops.gd")
const GoesRound = preload("res://presentation/kit/goes_round.gd")
const PropRules = preload("res://presentation/kit/prop_rules.gd")
const Solid = preload("res://core/solid_footprint.gd")
const LowHops = preload("res://presentation/kit/low_hops.gd")
const HopRow = preload("res://presentation/kit/hop_row.gd")
const CameraExploration = preload("res://presentation/camera_exploration.gd")
const KeepsakeCatalog = preload("res://services/home_keepsake_catalog.gd")
const KeepsakeParts = preload("res://presentation/keepsakes/keepsake_parts.gd")
## The corner keepsake's stand reaches this far past it.
const KEEPSAKE_LIP := 1.06
## The widest that stand may be (m, its radius), clear of a pip beside it; a wider keepsake is drawn smaller.
const KEEPSAKE_STAND_MOST := 0.5
const ChapterIndex = preload("res://content/chapters/index.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const TrailKit = preload("res://presentation/kit/trail_kit.gd")
const SpaceBackdrop = preload("res://presentation/kit/space_backdrop.gd")
const ObjectMotionTrail = preload("res://presentation/object_motion_trail.gd")
## The look of anything thrown: the seed here, carried items on the journey engine.
const ThrowLook = preload("res://presentation/kit/throw_look.gd")
const SeedVisual = preload("res://presentation/seed_visual.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
## The spirits' ownership marks (kit/owner_mark.gd), whose colours are the worlds' spirit colours.
const OwnerMark = preload("res://presentation/kit/owner_mark.gd")
const Badges = preload("res://presentation/kit/badges.gd")
const Look = preload("res://presentation/kit/look.gd")
## The piece kits' palette, shapes and glow (kit/pieces/parts.gd).
const Parts = preload("res://presentation/kit/pieces/parts.gd")
## Where the seed rests, is planted and lands (kit/pieces/socket.gd).
const SocketKit = preload("res://presentation/kit/pieces/socket.gd")
const Props = preload("res://presentation/kit/props.gd")
## Scenery as data (content/dressing) and the ground styles it names.
const DressingCatalog = preload("res://content/dressing/catalog.gd")
const Surfaces = preload("res://presentation/kit/surfaces.gd")
const WalkReach = preload("res://presentation/kit/walk_reach.gd")
## A piece's style (content/dressing/piece_styles.gd) and the pad kit.
const PieceStyles = preload("res://content/dressing/piece_styles.gd")
const PadKit = preload("res://presentation/kit/pieces/pad.gd")
## Every stage goal's look, two pip pads and all (kit/pieces/goal.gd).
const GoalPiece = preload("res://presentation/kit/pieces/goal.gd")
const LightPosts = preload("res://presentation/kit/pieces/light_posts.gd")
const EndingWay = preload("res://services/ending_way.gd")
## A crossing's deck that hangs slack while it is shut and is pulled taut as it opens.
const TautBridge = preload("res://presentation/kit/pieces/taut_bridge.gd")
## Each family's floors, crossings and spots (services/level_layout.gd).
const LevelLayout = preload("res://services/level_layout.gd")
const ThrowMark = preload("res://presentation/kit/throw_mark.gd")
## A piece's move players should notice: the view's shake and the phone's buzz.
const BigChange = preload("res://presentation/kit/big_change.gd")
const Impacts = preload("res://presentation/kit/impacts.gd")
## Gates, stair chains, zone ropes and locks: why a pip is refused.
const RouteBarriers = preload("res://presentation/kit/route_barriers.gd")
## The lettered tiles that tie a control to the gates it works.
const PairTags = preload("res://presentation/kit/pair_tags.gd")
const ControlLinks = preload("res://presentation/kit/control_links.gd")
const CrossingAnchors = preload("res://presentation/kit/crossing_anchors.gd")
const FIREFLY := Color("ffe9a8")
## The props fireflies drift near: planting, lamps and the shore's reeds and grass.
const FIREFLY_HAUNTS := ["tree", "bush", "hedge", "flowers", "fern", "planter", "lantern", "lamp_post", "pile_lamp", "reeds", "reed_bed", "beach_grass", "tide_pool"]
## This chapter's scenery data (content/dressing); empty keeps the plain world.
var dressing: Dictionary = {}
## Walkable surface roots by island id, where props on that surface belong.
var _surface_nodes: Dictionary = {}
## The fireflies: one MultiMeshInstance3D (one draw call whatever the count) in
## the array, with a second of soft glows behind each, so the graphics policy
## shows or hides them all at once, and where each drifts around (its rest spot).
var _fireflies: Array[GeometryInstance3D] = []
var _firefly_rests: Array[Vector3] = []
var _close_up := false
## Dressing props that bob on their water (a spec's "bob"): each holds its rest
## height and a phase in meta, and rides kit/floats.gd's rowboat heave.
var _bobbing: Array[Node3D] = []
## The characters standing in the shown stage who are not pips, by id (kit/talker.gd; the dressing's "talkers").
var talkers: Dictionary = {}
## More of them, in the same shape, from the level's talk file ("cast"; presentation/level_talk.gd).
var talk_cast: Dictionary = {}:
	set(value):
		talk_cast = value
		if _dressed_talkers: _stand_talkers()
## The talks still to come here (level_talk.gd ahead()), for a character who waits for one (content/story/seats.gd "until").
var talks_ahead: Array = []:
	set(value):
		if value == talks_ahead: return
		_talks_had.append_array(talks_ahead.filter(func(id: String) -> bool: return id not in value and id not in _talks_had))
		talks_ahead = value
		if not _moves_on.is_empty(): _reseat(_seat_state)
## Those that were, and were had since this world was built (seats.gd "unless").
var _talks_had: Array = []
## Whether the shown stage's are standing already.
var _dressed_talkers := false
const Talker = preload("res://presentation/kit/talker.gd")
## The far things of a space sky and the level's far landmark (kit/far_sky.gd); null until a look or a dressing names some.
var far_sky: Node3D
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
const Floats = preload("res://presentation/kit/floats.gd")
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const PipLife = preload("res://presentation/kit/pip_life.gd")
const FarSky = preload("res://presentation/kit/far_sky.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const FootprintTrail = preload("res://presentation/kit/footprint_trail.gd")
const PlaybackPace = preload("res://presentation/playback_pace.gd")
## The world's soft contact shadows (kit/contact_shadows.gd).
var contact_shadows: Node3D
## The prints pips leave on the ground (kit/footprint_trail.gd).
var footprints: Node3D
## Every world camera writes its size through this (tall screens keep the authored width).
const ViewFit = preload("res://presentation/kit/view_fit.gd")
const Soundscape = preload("res://services/soundscape.gd")
var _motion_quality := "balanced"
## The kit/look.gd preset the world shows, lit again when the quality changes.
var _look := "day"
var _motion_trails: Array[Node3D] = []
## Every thrown thing's look (throw_look), the seed's among them.
var _throw_looks: Array[RefCounted] = []
var _seed_throw: RefCounted

var terrain: Node3D
var actors: Dictionary = {}
## The hop between stepping stones and logs (kit/stone_hops.gd), drawn on each pip's body.
var stone_hops := StoneHops.new()
## A pip's jump in low gravity (kit/low_hops.gd); empty on every level without it.
var low_hops := LowHops.new()
var actor_targets: Dictionary = {}
## Per role: the last tick target seen, and seconds since it last moved (planar).
var _last_target: Dictionary = {}
var _target_age: Dictionary = {}
var seed: MeshInstance3D
var _seed_holder := ""
var _seed_status := ""
var plate: MeshInstance3D
var lift: Node3D
var landing_marker: Node3D
var garden: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var camera_exploration: Node
var current_level: Dictionary = {}
var time := 0.0
var reduced_motion := false
## Mechanisms moving now: id -> direction.
var _mechanism_motion: Dictionary = {}
var bloomed := false
var flowers: Array[Node3D] = []
## The world's Environment, whose sky is the space backdrop (kit/space_backdrop.gd).
var environment: Environment
## The backdrop's own clock: the world's time while motion is allowed.
var _backdrop_clock := 0.0
## What the backdrop's layout was last read from: Home's owner and the loaded
## level (by reference), so the key is worked out only when one changes.
var _backdrop_from: Array = []
var home_view := true
var home_presentation_owner := 0
var _reunion_pending := false
var goal_ring: MeshInstance3D
var garden_activation: Node3D
var garden_petals: Array[Node3D] = []
var keepsake_landmark: Node3D
var garden_state := "closed"
const GARDEN_BLOOM_SECONDS := 2.6
var garden_bloom_age := GARDEN_BLOOM_SECONDS
var _garden_stable_pose := -1
var _garden_heads: Array[Node3D] = []
var _garden_cover: Array[Node3D] = []
var _garden_bed_bounds := Rect2()
var _garden_has_bounds := false

const CREAM := Parts.CREAM
const TEAL := OwnerMark.TEAL
const GOLD := OwnerMark.GOLD

# Thin wrappers over the world kit. Keepsake art and every world call these.
# material() is a new material of the node's own, for a caller that changes
# it as it builds. The shape helpers give every mesh of one colour the kit's
# one cached material for that look (Primitives.shared_material), so a world
# makes a material per look, not per mesh; code that later recolours, glows
# or fades a mesh takes the mesh's own copy first (Primitives.own_material).
func material(color: Color, roughness: float = 0.9) -> StandardMaterial3D:
	return Primitives.fresh_material(color, roughness)

func mesh_node(mesh: Mesh, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	return Primitives.mesh_node(mesh, Primitives.shared_material(color), pos, parent)

# The shape helpers share one cached mesh per shape too (Primitives.cached_shape);
# code that resizes a mesh in place builds it with its own (Primitives.box_mesh).
func box(size: Vector3, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	return mesh_node(Primitives.cached_box(size), color, pos, parent)

func sphere(radius: float, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	return mesh_node(Primitives.cached_shape(_sphere_mesh(radius)), color, pos, parent)

func _sphere_mesh(radius: float) -> SphereMesh:
	return Primitives.sphere_mesh(radius)

func cylinder(radius: float, height: float, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	return mesh_node(Primitives.cached_shape(Primitives.cylinder_mesh(radius, height)), color, pos, parent)

func ring(radius: float, color: Color, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	return mesh_node(Primitives.cached_shape(Primitives.ring_mesh(radius)), color, pos, parent)

func _ready() -> void:
	# Every world starts in the day look; later lineages relight it. Colours and
	# energies come only from kit/look.gd.
	var environment_node := WorldEnvironment.new()
	environment = SpaceBackdrop.environment()
	environment_node.environment = environment
	add_child(environment_node)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52,-32,0)
	add_child(sun)
	var bounce := DirectionalLight3D.new()
	bounce.rotation_degrees=Vector3(28,145,0)
	add_child(bounce)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = ViewFit.viewport(14.4, self)
	camera.position = Vector3(10,13,15)
	add_child(camera)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	camera_exploration = CameraExploration.new()
	camera_exploration.camera = camera
	camera_exploration.reduced_motion = func() -> bool: return reduced_motion
	add_child(camera_exploration)
	SpaceBackdrop.apply_quality(environment, _motion_quality)
	# Soft contact shadows under everything marked in this world, one draw call.
	contact_shadows = ContactShadows.new()
	contact_shadows.set_quality(_motion_quality)
	add_child(contact_shadows)
	footprints = FootprintTrail.new()
	footprints.set_quality(_motion_quality)
	TrailKit.set_quality(_motion_quality)
	add_child(footprints)
	relight("day")
	get_tree().process_frame.connect(_on_tree_frame)
	get_tree().node_added.connect(_on_node_added)

## Lights the world with a kit/look.gd preset at the current quality.
func relight(look: String) -> void:
	_look = look
	Look.apply(self, look, GraphicsPolicy.fill_light(_motion_quality))
	_dress_far_sky()

## Stands up the far things the look's sky and the dressing's "far" name (kit/far_sky.gd), or none.
func _dress_far_sky() -> void:
	var vista := str(Look.preset(_look).get("vista", ""))
	var far: Dictionary = dressing.get("far", {})
	if far_sky == null:
		if vista.is_empty() and far.is_empty(): return
		far_sky = FarSky.new()
		far_sky.name = "FarSky"
		add_child(far_sky)
	far_sky.dress(vista, far, _dressing_stage_id(), GraphicsPolicy.backdrop_detail(_motion_quality))

## The kit/look.gd preset the world is lit with now.
func look_name() -> String:
	return _look

## The graphics quality the world draws at now (GraphicsPolicy.QUALITIES).
func graphics_quality() -> String:
	return _motion_quality

func apply_graphics_quality(quality: String) -> void:
	_motion_quality = GraphicsPolicy.normalize(quality)
	if is_instance_valid(contact_shadows): contact_shadows.set_quality(_motion_quality)
	if is_instance_valid(footprints): footprints.set_quality(_motion_quality)
	TrailKit.set_quality(_motion_quality)
	for trail: Node3D in _motion_trails:
		if is_instance_valid(trail): trail.set_quality(_motion_quality)
	if not is_node_ready(): return
	relight(_look)
	SpaceBackdrop.apply_quality(environment, _motion_quality)
	pip_life.set_quality(_motion_quality)
	_show_fireflies()
	for lamp: Node in find_children("*", "OmniLight3D", true, false): (lamp as Light3D).visible = GraphicsPolicy.lamp_pools(_motion_quality)

## A lamp added later (a new stage's goal, a lantern) follows the Lamp glow choice.
func _on_node_added(node: Node) -> void:
	if node is OmniLight3D and is_ancestor_of(node): (node as Light3D).visible = GraphicsPolicy.lamp_pools(_motion_quality)

# --- Staged build: the one way a world is built over frames ---
# A chapter screen opened behind its card builds with build_staged; every
# other caller uses load_level, which builds the whole world in one call
# exactly as before. Builders mark the points where a staged build may give
# the frame back with `await _build_step()`, and worlds with stages build
# _opening_stage() first.

## While build_staged runs: the slice of each frame the build may use. 0
## outside it: _build_step never waits.
var build_budget_usec := 0
var _build_mark := 0
## While build_staged runs: the stage it opens on ("" for the first).
var _opening_stage_id := ""
## The stage the last staged build built itself, untouched since; see
## present_stage.
var _built_stage_id := ""

## A staged build's slice when its caller names none: half of the frame the
## device draws (its screen's refresh, or a lower frame cap), so the card keeps
## the frame rate the screen can hold while the build takes the rest. A loading
## card never needs more than 60 frames a second, so a faster screen still
## gets a 60 a second slice. The slice comes from the screen, never from timing
## the build's own frames: a frame the build made long would only lengthen
## the next slice and hold the card at a lower rate.
const BUILD_FRAME_SHARE := 0.5
const BUILD_FASTEST_FRAME_RATE := 60.0
const BUILD_BUDGET_RANGE_USEC := Vector2i(4000, 16000)

## The slice of each frame a staged build uses by default (microseconds) for a
## screen refreshing refresh_rate times a second under a frame cap of max_fps
## (0: none); a refresh rate the screen does not report counts as 60.
static func frame_budget_usec(refresh_rate: float = DisplayServer.screen_get_refresh_rate(), max_fps: int = Engine.max_fps) -> int:
	var rate := refresh_rate if refresh_rate > 0.0 else BUILD_FASTEST_FRAME_RATE
	if max_fps > 0: rate = minf(rate, float(max_fps))
	var frame_usec := 1000000.0 / minf(rate, BUILD_FASTEST_FRAME_RATE)
	return clampi(int(frame_usec * BUILD_FRAME_SHARE), BUILD_BUDGET_RANGE_USEC.x, BUILD_BUDGET_RANGE_USEC.y)

## Builds level over frames straight to the stage opening_stage (a stage id;
## "" for the first): opening on a later stage builds that stage once, never
## the first and then, in one frame, the saved one. Each frame it uses
## budget_usec, or for 0 a slice sized to the screen (frame_budget_usec). The
## world is the same, node for node, as load_level's. Await it.
func build_staged(level: Dictionary, budget_usec: int = 0, opening_stage: String = "") -> void:
	build_budget_usec = budget_usec if budget_usec > 0 else frame_budget_usec()
	_opening_stage_id = opening_stage
	_built_stage_id = ""
	_build_mark = Time.get_ticks_usec()
	await load_level(level)
	build_budget_usec = 0
	_opening_stage_id = ""

## A staged world shows over about this many frames (reveal_staged), a share
## of its meshes, labels and sprites each: drawing a whole chapter for the
## first time took one frame 16 to 35 ms on a desktop, Turn of the Tide the
## longest. A share is never below REVEAL_LEAST meshes, so a small world
## shows in fewer frames.
const REVEAL_FRAMES := 4
const REVEAL_LEAST := 100
var _revealing := false

## The most meshes reveal_staged shows for the first time in one frame, for a
## world that draws drawn of them.
static func reveal_share(drawn: int) -> int:
	return maxi(REVEAL_LEAST, ceili(float(drawn) / REVEAL_FRAMES))

## Shows a world a staged build left hidden, a few parts a frame, so that no
## frame draws the whole world for the first time. A part is a plain node (no
## script) shown when the reveal starts, with no more than reveal_share meshes
## under it, or else its own parts in turn; a node with a script is never
## hidden itself, only its parts are. Every node is left shown or hidden as
## it was before the world was hidden. The caller keeps the world from running meanwhile, as during the
## build. Await it.
func reveal_staged() -> void:
	_revealing = true
	# Shown and parts hidden again in this frame: nothing draws in between.
	visible = true
	var share := reveal_share(_drawn_meshes())
	var parts: Array[Array] = []
	_reveal_parts(self, parts, share)
	for part: Array in parts: (part[0] as Node3D).visible = false
	# Biggest parts first, each frame filled up with whatever still fits: near
	# the fewest frames. What is never hidden shows with the first.
	parts.sort_custom(func(a: Array, b: Array) -> bool: return int(a[1]) > int(b[1]))
	var shown := _drawn_meshes()
	while not parts.is_empty():
		var rest: Array[Array] = []
		for part: Array in parts:
			if shown > 0 and shown + int(part[1]) > share:
				rest.append(part)
				continue
			if is_instance_valid(part[0]): (part[0] as Node3D).visible = true
			shown += int(part[1])
		parts = rest
		if parts.is_empty() or not is_inside_tree(): break
		await get_tree().process_frame
		shown = 0
	for part: Array in parts:
		if is_instance_valid(part[0]): (part[0] as Node3D).visible = true
	_revealing = false
	_regather_scenery()

func _drawn_meshes() -> int:
	var drawn := 0
	for mesh: Node in find_children("*", "GeometryInstance3D", true, false):
		if (mesh as GeometryInstance3D).is_visible_in_tree(): drawn += 1
	return drawn

## Whether reveal_staged is still showing this world's parts.
func revealing() -> bool:
	return _revealing

## The meshes under node (itself too) that draw while the world shows: a
## part's size is what it draws, not what it holds hidden (a pulled deck keeps
## its bent lengths and baked planks hidden), or frames fill short.
func _shown_meshes(node: Node) -> int:
	var drawn := 1 if node is GeometryInstance3D and (node as GeometryInstance3D).is_visible_in_tree() else 0
	for mesh: Node in node.find_children("*", "GeometryInstance3D", true, false):
		if (mesh as GeometryInstance3D).is_visible_in_tree(): drawn += 1
	return drawn

## The parts under node that reveal_staged hides and shows again, as
## [node, meshes].
func _reveal_parts(node: Node, parts: Array[Array], share: int) -> void:
	for child: Node in node.get_children():
		if not child is Node3D or not (child as Node3D).visible: continue
		var meshes := _shown_meshes(child)
		if meshes == 0: continue
		if child.get_script() == null and meshes <= share: parts.append([child, meshes])
		else: _reveal_parts(child, parts, share)

## Called once a staged world shows whole (reveal_staged). A world whose
## presentation reads what is visible (bubble scenery) reads it again here.
func _regather_scenery() -> void:
	pass

## Shows stage as a chapter screen does: through the world's show_stage, except
## a stage the last staged build has just built itself, which stays as built.
## A world whose show_stage builds a stage again even when it shows it
## already also keeps a stage it still shows as built.
func present_stage(stage: Dictionary) -> void:
	var id := str(stage.get("id", ""))
	var kept := (not _built_stage_id.is_empty() and id == _built_stage_id) or _shows_as_built(id)
	_built_stage_id = ""
	if not kept: show_stage(stage)

## Whether stage_id is the stage this world shows, still as its last build
## left it: nothing has been presented on it since but one opening state, so
## building it again and presenting that state would show the same world.
## Only a world that rebuilds a stage it already shows needs to say so.
func _shows_as_built(_stage_id: String) -> bool:
	return false

## Of a chapter's stages, the one load_level builds: a staged build's opening
## stage, else the first; {} for none.
func _opening_stage(stages: Array) -> Dictionary:
	var chosen: Dictionary = stages[0] if not stages.is_empty() and stages[0] is Dictionary else {}
	for stage: Variant in stages:
		if stage is Dictionary and not _opening_stage_id.is_empty() and str(stage.get("id", "")) == _opening_stage_id: chosen = stage
	if build_budget_usec > 0: _built_stage_id = str(chosen.get("id", ""))
	return chosen

## A staged build paced by its owner instead of the tree's frames
## (services/world_prewarm.gd): once the budget is spent each _build_step
## waits for the owner's next build_tick, in or out of the tree. An owner that
## stops ticking and frees the world leaves the build where it was: a world
## freed while it waits on its own signal is never resumed.
signal build_tick
var paced_build := false

## In a staged build, waits one frame (or, paced, one build_tick) once the
## budget is spent. Await it.
func _build_step() -> void:
	if build_budget_usec <= 0 or (not paced_build and not is_inside_tree()): return
	if Time.get_ticks_usec() - _build_mark < build_budget_usec: return
	if paced_build: await build_tick
	else: await get_tree().process_frame
	_build_mark = Time.get_ticks_usec()

func load_level(level: Dictionary) -> void:
	reset_camera_exploration()
	_clear_object_trails()
	_reset_seed_pose()
	current_level = level
	if is_instance_valid(terrain):
		remove_child(terrain)
		terrain.queue_free()
	terrain = Node3D.new()
	add_child(terrain)
	actors.clear()
	actor_targets.clear()
	crossing_pieces.clear()
	pulled_decks.clear()
	bridge_cranks.clear()
	sound_anchors.clear()
	sound_places.clear()
	flowers.clear()
	bloomed = false
	lift = null
	var palettes := [Color("a6c9a0"),Color("9fc8b8"),Color("c5c7a3"),Color("abbfc5"),Color("8ec6b5"),Color("bbb4cd"),Color("d0bdac"),Color("adcbb1")]
	var index := int(level.get("index",0))
	var grass: Color = palettes[index % palettes.size()]
	var bounds: Array = level.get("bounds",[-600,-260,600,260])
	var min_x := float(bounds[0])/100.0
	var max_x := float(bounds[2])/100.0
	var min_z := float(bounds[1])/100.0
	var max_z := float(bounds[3])/100.0
	var gap: Array = level.get("gap",[-100,100])
	var left_edge := float(gap[0])/100.0
	var right_edge := float(gap[1])/100.0
	var z_center := (min_z+max_z)/2.0
	var depth := max_z-min_z
	island_soil = Surfaces.soil(CLASSIC_GROUND)
	_make_island((min_x+left_edge)/2.0, z_center, left_edge-min_x, depth, grass)
	_make_island((right_edge+max_x)/2.0, z_center, max_x-right_edge, depth, grass)
	# Home's bridges are laid with its keepsake ground (home_bridges.gd).
	var p := point(level.get("plate",[-330,0]))
	plate = cylinder(0.52,0.10,Color("ecbe81"),p+Vector3(0,0.055,0),terrain)
	ring(0.56,CREAM,p+Vector3(0,0.115,0),terrain)
	box(Vector3(0.23,0.02,0.23),Color("976f3e"),p+Vector3(0,0.117,0),terrain).rotation.y=PI/4
	var landing := point(level.get("landing",[330,0]))
	landing_marker=Node3D.new()
	landing_marker.name="LandingMarker"
	landing_marker.position=landing
	terrain.add_child(landing_marker)
	SocketKit.landing(landing_marker)
	var goal := point(level.get("goal",[470,120]))
	garden = Node3D.new()
	garden.name="Garden"
	garden.position=goal
	terrain.add_child(garden)
	goal_ring = SocketKit.garden(garden,0.48,Color("dce2b3"))
	_create_garden(SocketKit.PLANTER + 0.02)
	for role in ["a","b"]:
		var actor := _create_spirit(GOLD if role=="a" else TEAL)
		actor.position=point(level.starts[role])
		terrain.add_child(actor)
		actors[role]=actor
		actor_targets[role]=actor.position
	seed = SeedVisual.create(0.13,Color("ffda83"),actors.a.position+Vector3(0,0.8,0),terrain)
	var sm := seed.material_override as StandardMaterial3D
	sm.emission_enabled=true
	sm.emission=Color("e6b767")
	sm.emission_energy_multiplier=1.6
	show_keepsake_landmark(str(level.get("id", "")))

func show_keepsake_landmark(stage_id: String) -> void:
	if is_instance_valid(keepsake_landmark):
		keepsake_landmark.get_parent().remove_child(keepsake_landmark)
		keepsake_landmark.queue_free()
	keepsake_landmark = null
	var descriptor: Dictionary = {}
	for item: Dictionary in KeepsakeCatalog.all():
		if item.stage_id == stage_id:
			descriptor = item
			break
	# A chapter's corner shows its Home keepsake's first look.
	var home: Dictionary = {} if descriptor.is_empty() else ChapterIndex.home_keepsake(str(descriptor.family))
	if home.is_empty() or not is_instance_valid(terrain): return
	var rect: Array = current_level.get("bounds", [-560,-290,560,290]).duplicate()
	var height := 0.0
	if not current_level.get("islands", []).is_empty():
		var island: Dictionary = current_level.islands[0]
		rect = island.rect_cm
		height = float(island.get("height_cm", 0))/100.0
	else:
		rect[2] = current_level.get("gap", [-100,100])[0]
	if rect[2]-rect[0] < 180 or rect[3]-rect[1] < 180: return
	var occupied: Array[Vector2] = []
	_keepsake_points(current_level, occupied)
	var margin := float(dressing.get("keepsake_margin", 70))
	var best := Vector2.ZERO
	var best_distance := -1.0
	for x: float in [float(rect[0])+margin, float(rect[2])-margin]:
		for z: float in [float(rect[1])+margin, float(rect[3])-margin]:
			var candidate := Vector2(x,z)
			var distance := INF
			for point_cm: Vector2 in occupied: distance = minf(distance,candidate.distance_to(point_cm))
			if distance > best_distance:
				best = candidate
				best_distance = distance
	keepsake_landmark = Node3D.new()
	keepsake_landmark.name = "IslandKeepsake"
	keepsake_landmark.position = Vector3(best.x/100.0,height,best.y/100.0)
	terrain.add_child(keepsake_landmark)
	ContactShadows.mark(keepsake_landmark)
	var builder: RefCounted = LazyScripts.fetch(str(home.keepsake.builder)).new()
	# The stand is as round as the keepsake needs, a little lip past it.
	var stand: Vector3 = KeepsakeParts.stand(builder)
	# Home's keepsakes are drawn large; the corner shows one as small as it fits.
	var size := minf(builder.landmark_scale(), KEEPSAKE_STAND_MOST/(stand.y*KEEPSAKE_LIP))
	cylinder(stand.y*size*KEEPSAKE_LIP,0.16,Color("a8a38a"),Vector3(0,0.08,0),keepsake_landmark)
	var prop := Node3D.new()
	prop.name = "Keepsake_" + str(descriptor.family).replace("-", "_")
	builder.build(prop, {})
	prop.position = Vector3(-stand.x*size,0.17,-stand.z*size)
	prop.scale = Vector3.ONE*size
	keepsake_landmark.add_child(prop)

func _keepsake_points(value: Variant, result: Array[Vector2]) -> void:
	if value is Dictionary:
		for child: Variant in value.values(): _keepsake_points(child,result)
	elif value is Array:
		if value.size() == 2 and (value[0] is int or value[0] is float) and (value[1] is int or value[1] is float):
			result.append(Vector2(float(value[0]),float(value[1])))
		else:
			for child: Variant in value: _keepsake_points(child,result)

## How far a spirit whose feet are at `at` (global) stands over its floor: the
## top of the pad under it, a goal's too (kit/pieces/pad.gd footing).
func footing_at(at: Vector3) -> float:
	var rise := 0.0
	if not is_inside_tree(): return rise
	for found: Node in get_tree().get_nodes_in_group(PadKit.FOOTING_GROUP):
		if is_ancestor_of(found): rise = maxf(rise, found.get_meta(PadKit.FOOTING_META).footing(at))
	return rise

func point(coords: Array) -> Vector3:
	return Vector3(float(coords[0])/100.0,0,float(coords[1])/100.0)

## The ground style (kit/surfaces.gd) under the classic islands, Home's:
## grass over soil.
const CLASSIC_GROUND := "grass"
## The soil (kit/surfaces.gd soil) under this world's islands and the islands
## a screen adds to them; {} keeps the plain green shell. Only the classic
## level build sets it.
var island_soil: Dictionary = {}

## The classic island's trees: as tall (Props.extent) as the older code-built pair.
const CLASSIC_TREE_SIZE := 1.1

## variant 0 is the classic island (Home); chapter
## islands pass their index so neighbouring islands are not clones.
func _make_island(cx: float, cz: float, width: float, depth: float, grass: Color, variant: int = 0) -> void:
	_island_shell(cx,cz,width,depth,grass,null,island_soil)
	island_dressing(cx,cz,width,depth,variant,terrain,variant > 0)
	# Scenic edges stay outside the puzzle's readable central routes.
	if variant > 0:
		_vary_island(cx, cz, width, depth, variant)
		return
	# The classic pair: two fruit trees at the back, one dark and one light.
	var props := Node3D.new()
	props.name = "IslandScenery"
	terrain.add_child(props)
	for i in range(2):
		var tx := cx + (-0.85 if i==0 else 0.65)
		Props.build({"kind": "tree", "at": [tx * 100.0, (cz - depth / 2.0 + 0.28) * 100.0], "size": CLASSIC_TREE_SIZE, "variant": i * 3}, props, 0.0, false)

## Rear-edge scenery that differs per island: tree count and placement, fruit
## or blossom, a flowering bush or a bench. Static props share materials.
func _vary_island(cx: float, cz: float, width: float, depth: float, variant: int) -> void:
	var rear := cz - depth / 2.0 + 0.28
	var span := maxf(0.4, width / 2.0 - 0.55)
	var layouts := [[-0.85, 0.65], [-0.35, 0.95], [-1.0], [0.4, -0.95]]
	var trees: Array = layouts[variant % layouts.size()]
	var props := Node3D.new()
	props.name = "IslandScenery"
	terrain.add_child(props)
	for t in range(trees.size()):
		var tx := cx + clampf(float(trees[t]), -span, span)
		Props.build({"kind": "tree", "at": [tx * 100.0, rear * 100.0], "size": 0.95 + 0.08 * float((variant + t) % 2), "variant": variant + t}, props, 0.0, false)
	match variant % 3:
		1: Props.build({"kind": "bush", "at": [(cx + clampf(0.2, -span, span)) * 100.0, (rear - 0.02) * 100.0], "size": 0.85}, props, 0.0, false)
		2:
			Props.build({"kind": "bench", "at": [(cx + clampf(0.35, -span, span)) * 100.0, (rear - 0.04) * 100.0], "size": 0.9}, props, 0.0, false)
			Props.build({"kind": "flowers", "at": [(cx + clampf(1.0, -span, span)) * 100.0, rear * 100.0], "size": 0.8}, props, 0.0, false)
		_: Props.build({"kind": "flowers", "at": [(cx + clampf(-0.1, -span, span)) * 100.0, rear * 100.0], "size": 0.9}, props, 0.0, false)

## An island's pebbles, grass tufts and hanging roots under `parent`: the
## level's islands, and the islands a screen adds (Home's keepsake isles). `ground`
## false leaves the pebbles and tufts to the screen (Home lays its own,
## keepsakes/home_scatter.gd).
func island_dressing(cx: float, cz: float, width: float, depth: float, variant: int, parent: Node3D, ground: bool = true) -> void:
	for n in range(16 if ground else 0):
		var i := n + variant * 5
		var x := cx+sin(i*2.7)*(width/2-0.24)
		var z := cz+cos(i*1.8)*(depth/2-0.18)
		if i % 3 == 0:
			var pebble := sphere(0.09+0.025*(i%4),Color("d7d8bb"),Vector3(x,0.035,z),parent)
			pebble.scale=Vector3(1.4,0.55,1.0)
		else:
			for j in range(3):
				var blade := box(Vector3(0.025,0.13+j*0.05,0.035),Color("638d69"),Vector3(x+j*0.04,0.06+j*0.015,z),parent)
				blade.rotation.z=(j-1)*0.24
	# Small suspended roots make the islands legible as floating worlds.
	var root_color: Color = island_soil.get("root", Color("456b59"))
	# Each hangs from the shell's slanted side (ROOT_RING of the way out, where
	# the side is ROOT_TOP deep), never from the rim, so none floats free.
	for i in range(5):
		var around := Vector2(sin(i*2.8),cos(i))
		around *= ROOT_RING / maxf(absf(around.x),absf(around.y))
		var length := 0.7+i*0.07
		var root := cylinder(0.025,length,root_color,Vector3(cx+around.x*width/2,ROOT_TOP-length/2.0,cz+around.y*depth/2),parent)
		root.rotation.z=sin(i)*0.3

## How far (m) an island's drawn top reaches past its walkable floor (the shell's bevel, _island_shell).
## A deck that starts at the walkable edge lies over this much of the top (keepsakes/home_bridges.gd).
const SHELL_BEVEL := 0.18
## Where a hanging root grips the shell (_island_shell): how far out along its half-size, and how deep (m) the side is there, a little inside the soil.
const ROOT_RING := 0.8
const ROOT_TOP := -1.0

## An island's floating landform under `parent`, for islands a screen adds
## to the level's own (Home's keepsake isles, presentation/keepsakes/home_isles.gd).
## Its sides match the level's islands (island_soil).
func island_shell(cx: float, cz: float, width: float, depth: float, grass: Color, parent: Node3D) -> void:
	_island_shell(cx, cz, width, depth, grass, parent, island_soil)

## `parent`: where the shell goes (the terrain when left out). `soil`
## (kit/surfaces.gd soil): the sides below the grass lip run soil down to a
## darker underside; {} keeps the plain green shell.
func _island_shell(cx: float, cz: float, width: float, depth: float, grass: Color, parent: Node3D = null, soil: Dictionary = {}) -> void:
	# A faceted floating landform encloses the full rectangular simulation floor.
	# Decorative bevels extend outwards; they never remove a walkable corner.
	var hx := width/2.0
	var hz := depth/2.0
	var outline: Array[Vector2] = [Vector2(-hx,-hz-SHELL_BEVEL),Vector2(hx,-hz-SHELL_BEVEL),Vector2(hx+SHELL_BEVEL,-hz),Vector2(hx+SHELL_BEVEL,hz),Vector2(hx,hz+SHELL_BEVEL),Vector2(-hx,hz+SHELL_BEVEL),Vector2(-hx-SHELL_BEVEL,hz),Vector2(-hx-SHELL_BEVEL,-hz)]
	var layers: Array = []
	for layer in range(4):
		var points: Array[Vector3] = []
		for i in range(outline.size()):
			var p: Vector2=outline[i]
			var scale_value := 1.0
			var y := -0.012
			if layer==1:
				scale_value=1.035
				y=-0.25
			elif layer==2:
				scale_value=0.91+sin(i*1.8)*0.025
				y=-0.8+cos(i*2.3)*0.1
			elif layer==3:
				scale_value=0.58+sin(i*2.7)*0.10
				y=-1.66+cos(i*2.0)*0.24
			points.append(Vector3(cx+p.x*scale_value,y,cz+p.y*scale_value))
		layers.append(points)
	var sides: Array = [grass.darkened(0.08),soil.band,soil.soil] if not soil.is_empty() else [grass.darkened(0.08),Color("92a28b"),Color("759487")]
	var underside: Color = soil.get("underside", Color("648175"))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for i in range(outline.size()):
		var next := (i+1)%outline.size()
		_shell_triangle(surface,Vector3(cx,-0.012,cz),layers[0][i],layers[0][next],grass)
		for layer in range(3):
			var color: Color=sides[layer]
			color=color.lightened(0.035*float(i%3))
			_shell_triangle(surface,layers[layer][i],layers[layer+1][i],layers[layer+1][next],color)
			_shell_triangle(surface,layers[layer][i],layers[layer+1][next],layers[layer][next],color)
		_shell_triangle(surface,layers[3][i],Vector3(cx+0.3,-2.32,cz-0.18),layers[3][next],underside.lightened(0.03*float(i%3)))
	surface.generate_normals()
	var shell := MeshInstance3D.new()
	shell.mesh=surface.commit()
	var shell_material := material(Color.WHITE)
	shell_material.vertex_color_use_as_albedo=true
	shell_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	shell.material_override=shell_material
	(parent if parent != null else terrain).add_child(shell)
	# Its grass is a ground what stands on it is baked into (kit/contact_shadows.gd).
	ContactShadows.ground(parent if parent != null else terrain, Rect2(cx-hx, cz-hz, width, depth), 0.0, true).set_meta(ContactShadows.GROUND_STEP_META, "grass")

func _shell_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)

func _role_badge_text(state: Dictionary, slot: String) -> String:
	var viewer: String = str(state.get("viewer_slot", ""))
	if viewer in ["p0", "p1"]: return "You" if slot == viewer else str(state.get("slot_names", {}).get(slot, "Friend"))
	if slot == str(state.active_slot): return "You"
	if not state.players[slot].get("ghost", false): return "Waiting"
	return str(ghost_name.call(slot)) if ghost_name.is_valid() else "Memory"

## What each slot's pip wears ({"p0": look, "p1": look}; presentation/slot_looks.gd).
## Kept here, so every pip a stage builds later wears its slot's look too.
var slot_looks: Dictionary = {}
## What the badge over a pip that walks by itself says, asked of the screen (relay_preview.gd _ghost_badge()).
var ghost_name := Callable()

## Dresses each slot's pip now and on every later stage. A slot left out wears the default look.
func wear_slots(looks: Dictionary) -> void:
	slot_looks = looks.duplicate(true)
	for slot_id: Variant in actors:
		var actor: Variant = actors[slot_id]
		if is_instance_valid(actor) and actor is Node3D and actor.has_method("wear"): actor.wear(slot_looks.get(slot_id, {}))

## A pip for `slot_id` (p0 or p1; "" for one that belongs to no room slot), in its slot's look.
func _create_spirit(color: Color, slot_id: String = "") -> Node3D:
	var spirit := SpiritVisual.new(color)
	if slot_looks.has(slot_id): spirit.wear(slot_looks[slot_id])
	spirit.stepped.connect(func():
		# Name the spirit by its slot so each one keeps its own step sounds.
		var slot: Variant = actors.find_key(spirit)
		if spirit.visible:
			var who := "" if slot == null else str(slot)
			var surface := Surfaces.step_at(get_tree().get_nodes_in_group(ContactShadows.GROUND_GROUP), spirit.global_position) if spirit.is_inside_tree() else ""
			# No registered ground under the foot is a crossing (a bridge, planks): wood. Left "" it played the generic
			# footstep, about 7 dB louder than a grass step at the peak (measured 2026-12-11).
			if surface.is_empty(): surface = "wood"
			# A hop's landing (a keepsake ride, an ending) is a hop sound on that floor; a stride is a footstep.
			if spirit.step_landed: hopped.emit(who, surface)
			else: footstep.emit(who, surface)
		if is_instance_valid(footprints): footprints.step(spirit))
	spirit.hop_landed.connect(func(kind: String):
		var slot: Variant = actors.find_key(spirit)
		if spirit.visible: hopped.emit("" if slot == null else str(slot), kind))
	spirit.feeling_began.connect(func(cue: String):
		if spirit.visible: sounded.emit(cue, 0, spirit.global_position if spirit.is_inside_tree() else null))
	spirit.reunion_started.connect(func():
		if spirit.visible: _reunion_pending=true)
	return spirit

## `leaf_height`: where the four leaves sit, just over the planter's drum
## (a SocketKit planter's is SocketKit.PLANTER, a goal planter's
## GoalPiece.PLANTER_DRUM).
func _create_garden(leaf_height: float = 0.16) -> void:
	# Four leaves make availability readable without relying on color or bloom.
	# Everything stays under the existing planter root, including on a lift.
	_garden_stable_pose = -1
	garden_petals.clear()
	_garden_heads.clear()
	_garden_cover.clear()
	garden_bloom_age = GARDEN_BLOOM_SECONDS
	_find_garden_bounds()
	# A stretched planter keeps its layout; leaves keep their own proportions.
	# A uniform garden scale leaves this at exactly one.
	var footprint := sqrt(absf(garden.scale.x * garden.scale.z))
	var uniform := is_equal_approx(garden.scale.x, garden.scale.y) and is_equal_approx(garden.scale.x, garden.scale.z)
	var unstretch := Vector3.ONE if uniform else Vector3.ONE * footprint / garden.scale
	garden_activation = Node3D.new()
	garden_activation.name = "GardenActivation"
	garden_activation.scale = unstretch
	garden.add_child(garden_activation)
	for index in range(4):
		var angle := PI / 4.0 + float(index) * TAU / 4.0
		var radial := Node3D.new()
		radial.position = Vector3(sin(angle) * 0.33, leaf_height, cos(angle) * 0.33) / unstretch
		radial.rotation.y = angle
		garden_activation.add_child(radial)
		var petal := Node3D.new()
		petal.name = "Petal%d" % index
		radial.add_child(petal)
		SocketKit.sprout_leaf(petal, Color("82927c")).position = Vector3(0, 0, 0.18)
		garden_petals.append(petal)
	# A broad, low bed remains after the celebration. It never conceals the
	# goal or becomes collision, and its perimeter follows the authored island.
	for i in range(24):
		var angle := float(i) * 2.39996
		var radius := 0.78 + float(i % 4) * 0.43
		var at := _garden_bed_point(Vector3(sin(angle) * radius, 0.025, cos(angle) * radius), 0.48, 0.30)
		var occupied := false
		for previous: Node3D in _garden_cover:
			if previous.position.distance_to(at) < 0.22: occupied = true
		if occupied: continue
		var cover := Node3D.new()
		cover.name = "GardenLeafBed%d" % i
		cover.position = at
		garden.add_child(cover)
		var holder := cover
		if unstretch.is_equal_approx(Vector3.ONE): cover.rotation.y = angle
		else:
			holder = Node3D.new()
			holder.scale = unstretch
			cover.add_child(holder)
		var leaf := sphere(0.34, Color("739d76") if i % 2 == 0 else Color("97b982"), Vector3.ZERO, holder)
		if holder != cover: leaf.rotation.y = angle
		leaf.scale = Vector3(0.85, 0.095, 1.35)
		_grow(cover, Vector3.ZERO)
		_garden_cover.append(cover)
	var petal_shape := _sphere_mesh(0.225)
	for i in range(13):
		var flower := Node3D.new()
		flower.name = "GardenFlower%d" % i
		var radius := 0.0 if i == 0 else 0.50 + float(i % 4) * 0.36
		flower.position = _garden_bed_point(Vector3(sin(i * 2.39) * radius, 0, cos(i * 2.39) * radius), 0.50, 0.60)
		garden.add_child(flower)
		# A narrow planter changes the planting layout, not the shape of each
		# blossom. Keep growth on the flower root and normalize its geometry.
		var geometry := Node3D.new()
		geometry.name = "FlowerGeometry"
		geometry.scale = Vector3.ONE * minf(garden.scale.x, garden.scale.y) / garden.scale
		flower.add_child(geometry)
		# Rear blooms create a taller silhouette; the approach stays low enough
		# for both spirits and the bell/cradle to remain readable.
		var camera_side := Vector2(flower.position.x, flower.position.z).dot(Vector2(0.55, 0.83)) > -0.05
		var height := (1.06 + float(i % 3) * 0.17) * (0.34 if camera_side else 1.0)
		cylinder(0.035, height, Color("6e996f"), Vector3(0, height / 2, 0), geometry)
		for side in [-1, 1]:
			var leaf := sphere(0.24, Color("95b987"), Vector3(side * 0.12, height * 0.4, 0), geometry)
			leaf.scale = Vector3(1.0, 0.20, 0.52)
			leaf.rotation.z = side * 0.46
		var head := Node3D.new()
		head.name = "Blossom"
		head.position.y = height
		geometry.add_child(head)
		var color := GOLD if i % 3 == 0 else Color("e6b7c7") if i % 3 == 1 else Color("e8dfab")
		for petal in range(6):
			var a := float(petal) * TAU / 6
			var mesh := mesh_node(petal_shape, color, Vector3(cos(a) * 0.25, 0, sin(a) * 0.25), head)
			mesh.scale = Vector3(1.10, 0.34, 0.70)
			mesh.rotation.y = -a
		sphere(0.145, Color("fff0bf"), Vector3(0, 0.055, 0), head)
		_garden_heads.append(head)
		_grow(flower, Vector3.ZERO)
		flowers.append(flower)
	_present_garden(false, false, true)

func _find_garden_bounds() -> void:
	_garden_has_bounds = false
	var center := Vector2(garden.position.x, garden.position.z)
	var closest_height := INF
	for island: Dictionary in current_level.get("islands", []):
		var r: Array = island.rect_cm
		var rect := Rect2(Vector2(float(r[0]), float(r[1])) / 100.0, Vector2(float(r[2] - r[0]), float(r[3] - r[1])) / 100.0)
		var difference := absf(float(island.get("height_cm", 0)) / 100.0 - garden.position.y)
		if rect.has_point(center) and difference < closest_height:
			_garden_bed_bounds = rect
			_garden_has_bounds = true
			closest_height = difference
	if _garden_has_bounds or not current_level.has("bounds"): return
	var r: Array = current_level.bounds
	var gap: Array = current_level.get("gap", [-100, 100])
	var left := float(r[0]) / 100.0 if center.x < float(gap[0]) / 100.0 else float(gap[1]) / 100.0
	var right := float(gap[0]) / 100.0 if center.x < float(gap[0]) / 100.0 else float(r[2]) / 100.0
	_garden_bed_bounds = Rect2(Vector2(left, float(r[1]) / 100.0), Vector2(right - left, float(r[3] - r[1]) / 100.0))
	_garden_has_bounds = true

func _garden_bed_point(local_point: Vector3, margin: float, clearance: float) -> Vector3:
	# Every existing garden is a child of terrain, including gardens on lifts.
	# Work in that shared space so a decorative root's scale cannot move plants
	# beyond a shore. The optional clear point is also in terrain coordinates.
	var transformed := garden.transform * local_point
	var point_xz := Vector2(transformed.x, transformed.z)
	var clear_point: Variant = garden.get_meta("celebration_clear_point") if garden.has_meta("celebration_clear_point") else Vector2(garden.position.x, garden.position.z)
	if clear_point is Vector2 and point_xz.distance_to(clear_point) < clearance:
		var away: Vector2 = (point_xz - clear_point).normalized()
		if away.is_zero_approx(): away = Vector2(0, -1)
		point_xz = clear_point + away * clearance
	if _garden_has_bounds:
		var padded := _garden_bed_bounds.grow(-margin)
		point_xz.x = clampf(point_xz.x, padded.position.x, padded.end.x)
		point_xz.y = clampf(point_xz.y, padded.position.y, padded.end.y)
	transformed.x = point_xz.x
	transformed.z = point_xz.y
	return garden.transform.affine_inverse() * transformed

func _present_garden(ready: bool, completed: bool, immediate: bool) -> void:
	for actor: SpiritVisual in actors.values():
		actor.set_celebration(completed, immediate, reduced_motion)
	if not is_instance_valid(garden) or not is_instance_valid(garden_activation):
		return
	if not completed:
		garden_bloom_age = 0.0
	elif immediate or reduced_motion:
		garden_bloom_age = GARDEN_BLOOM_SECONDS
	elif not bloomed:
		garden_bloom_age = 0.0
	bloomed = completed
	garden_state = "completed" if completed else "ready" if ready else "closed"
	# Availability has no animation delay: a replay seek and reduced motion show
	# the same readable pose immediately. These leaves never obstruct physics.
	var petal_angle := 0.08 if completed else -0.32 if ready else -2.18
	for petal: Node3D in garden_petals:
		petal.rotation.x = petal_angle
		var leaf := petal.get_node("Leaf") as MeshInstance3D
		var leaf_material := Primitives.own_material(leaf)
		leaf_material.albedo_color = Color("e4bb7a") if ready or completed else Color("82927c")
		leaf_material.emission_enabled = ready or completed
		leaf_material.emission = Color("ffd398")
		leaf_material.emission_energy_multiplier = 0.24 if ready or completed else 0.0
	if is_instance_valid(goal_ring):
		goal_ring.visible = ready or completed
		var ring_material := Primitives.own_material(goal_ring)
		ring_material.albedo_color = Color("f4cc8e")
		ring_material.emission_enabled = ready or completed
		ring_material.emission = Color("ffd398")
		ring_material.emission_energy_multiplier = 0.45 if completed else 1.05 if ready else 0.0
	_advance_garden_bloom(0.0)

func _advance_garden_bloom(delta: float) -> void:
	if not is_instance_valid(garden): return
	if bloomed:
		garden_bloom_age = GARDEN_BLOOM_SECONDS if reduced_motion else minf(GARDEN_BLOOM_SECONDS, garden_bloom_age + delta)
	var settled := garden_bloom_age >= GARDEN_BLOOM_SECONDS
	var stable_pose := 0 if not bloomed else 1 if settled else -1
	if stable_pose >= 0 and stable_pose == _garden_stable_pose: return
	_garden_stable_pose = stable_pose
	for i in range(flowers.size()):
		var flower: Node3D = flowers[i]
		var age := garden_bloom_age - Vector2(flower.position.x, flower.position.z).length() * 0.17 - float(i % 3) * 0.035
		var growth := clampf(age / 0.62, 0.0, 1.0) if bloomed else 0.0
		var opened := clampf((age - 0.23) / 0.48, 0.0, 1.0) if bloomed else 0.0
		var size := 1.0 if settled and bloomed else 1.0 - pow(1.0 - growth, 3.0)
		var width := 1.0 if settled and bloomed else size + sin(growth * PI) * 0.07
		_grow(flower, Vector3(width, size, width))
		var sway := pow(1.0 - clampf(garden_bloom_age / GARDEN_BLOOM_SECONDS, 0.0, 1.0), 2.0)
		flower.rotation.z = sin(maxf(age, 0.0) * 8.0 + float(i) * 0.7) * 0.085 * sway * growth if bloomed and not settled and not reduced_motion else 0.0
		if i < _garden_heads.size():
			_grow(_garden_heads[i], Vector3.ONE * (1.0 - pow(1.0 - opened, 3.0)))
	for cover: Node3D in _garden_cover:
		var delay := Vector2(cover.position.x, cover.position.z).length() * 0.14
		var spread := clampf((garden_bloom_age - delay) / 0.40, 0.0, 1.0) if bloomed else 0.0
		_grow(cover, Vector3.ONE * (1.0 - pow(1.0 - spread, 3.0)))

## The smallest scale a growing garden piece is given (never zero, which a
## basis cannot invert).
const UNGROWN := 0.001

## Sizes a growing garden piece. One not yet grown is hidden, not drawn as a
## speck: a hidden node costs no draw call.
static func _grow(node: Node3D, size: Vector3) -> void:
	node.visible = size.x > UNGROWN and size.y > UNGROWN and size.z > UNGROWN
	node.scale = size.max(Vector3.ONE * UNGROWN)

func present(snapshot: Dictionary, immediate: bool=false) -> void:
	if immediate: reset_camera_exploration()
	if snapshot.is_empty() or not is_instance_valid(seed):
		return
	for role in ["a","b"]:
		var data: Dictionary=snapshot.players[role]
		actor_targets[role]=Vector3(float(data.x)/100.0,float(data.get("height",0))/100.0,float(data.z)/100.0)
		if immediate:
			actors[role].position=actor_targets[role]
			actors[role].reset_motion()
			# A placement is not a walk: the next frame starts from the new target.
			_last_target.erase(role)
			_target_age.erase(role)
		actors[role].visible=not (role=="b" and snapshot.role=="a")
	_present_seed(snapshot.seed,immediate)
	Primitives.own_material(plate).albedo_color=Color("f5d990") if snapshot.plate_active else Color("b5a06e")
	_present_garden(bool(snapshot.get("gate_open", false)) and bool(snapshot.get("lift_ready", false)), bool(snapshot.complete), immediate)

func _reset_seed_pose() -> void:
	if _seed_throw != null: _seed_throw.reset()
	_seed_holder=""
	_seed_status=""

func _clear_object_trails() -> void:
	for trail: Node3D in _motion_trails:
		if is_instance_valid(trail): trail.reset()
	_motion_trails.clear()
	_throw_looks.clear()
	_seed_throw = null

## The look (kit/throw_look.gd) `body` flies with when thrown, its middle at
## `middle` and blurred as wide as `radius`; its blur joins the world's others.
func throw_look(body: Node3D, radius: float, middle: Vector3 = Vector3.ZERO) -> RefCounted:
	var look: RefCounted = ThrowLook.new(self, body, radius, middle)
	terrain.add_child(look.trail)
	look.trail.set_quality(_motion_quality)
	_motion_trails.append(look.trail)
	_throw_looks.append(look)
	return look

## A look whose body is gone (a stage rebuilt without it), and its blur.
func drop_throw_look(look: RefCounted) -> void:
	_throw_looks.erase(look)
	_motion_trails.erase(look.trail)
	if is_instance_valid(look.trail): look.trail.queue_free()

func _present_seed(value: Dictionary, immediate: bool) -> void:
	if _seed_throw == null: _seed_throw = throw_look(seed, 0.13)
	var status := str(value.get("status",""))
	var holder := str(value.get("owner","")) if status=="held" else status.trim_prefix("held_") if status.begins_with("held_") else ""
	var target := Vector3(float(value.x)/100.0,float(value.get("height",0))/100.0+0.16,float(value.z)/100.0)
	var thrown_from: Variant = null
	if immediate:
		_reset_seed_pose()
	elif status=="flying" and _seed_status!="flying" and actors.has(_seed_holder):
		actors[_seed_holder].play_throw()
		# Ease only the visual handoff from the higher head to the existing arc.
		# The recorded trajectory and every catch window remain in simulation.
		thrown_from=seed.position
	var shown := status not in ["planted","missed"]
	_seed_throw.present(status=="flying", target, shown, CREAM, immediate, thrown_from)
	_seed_status=status
	_seed_holder=holder if actors.has(holder) else ""
	var material := seed.material_override as StandardMaterial3D
	var carry_color := GOLD if _seed_holder in ["a", "p0"] else TEAL if _seed_holder in ["b", "p1"] else CREAM
	# The icon's seed is white; the holder only tints it, and the glow carries their colour.
	material.albedo_color = SeedVisual.WHITE.lerp(carry_color, 0.4 if _seed_holder != "" else 0.0)
	material.emission = carry_color
	# A soft glow that keeps the carried hue visible instead of clipping it to white.
	material.emission_energy_multiplier = 0.22
	SeedVisual.tint_glow(seed, carry_color)
	for slot: String in actors:
		actors[slot].carrying_seed=slot==_seed_holder
	seed.visible=shown
	_apply_seed_pose()

func _create_object_trail(object: Node3D, radius: float) -> Node3D:
	var trail := ObjectMotionTrail.new()
	trail.configure(self, object, radius)
	terrain.add_child(trail)
	trail.set_quality(_motion_quality)
	_motion_trails.append(trail)
	return trail

## The seed in flight is its throw look's (kit/throw_look.gd); otherwise
## upright on its holder's carry point or where it rests.
func _apply_seed_pose() -> void:
	if not is_instance_valid(seed) or _seed_status.is_empty() or _seed_throw == null: return
	if not _seed_throw.pose(reduced_motion): _rest_seed()

func _rest_seed() -> void:
	seed.position=actors[_seed_holder].carry_point() if actors.has(_seed_holder) else _seed_throw.at()
	_seed_throw.turn(Quaternion.IDENTITY)

func update_spirit_attention() -> void:
	# Rendered positions drive expression only; no snapshot or input is changed.
	_reunion_pending=false
	for role: String in actors:
		var actor: SpiritVisual=actors[role]
		actor.set_expression_role(role)
		var partner: SpiritVisual=null
		for other: String in actors:
			if other!=role and actors[other].visible:
				partner=actors[other]
				break
		actor.set_partner_offset(actor.to_local(partner.global_position+Vector3(0,partner.hop_lift if partner.hop_true else 0.0,0)) if partner!=null else Vector3.ZERO,actor.visible and partner!=null)

func finish_spirit_motion() -> void:
	# Both spirits greet in the same frame; their pair shares one sound.
	if not _reunion_pending: return
	_reunion_pending=false
	reunion.emit()

func greet_home_spirits() -> bool:
	# Home-only tap flourish. Gameplay and replays never call this.
	if not home_view or home_presentation_owner==0: return false
	var pair: Array[SpiritVisual] = []
	for role: String in actors:
		var actor: SpiritVisual=actors[role]
		if not actor.visible: continue
		# An active greeting or reunion finishes before another can start.
		if actor.is_happy(): return false
		pair.append(actor)
	if pair.is_empty(): return false
	for actor: SpiritVisual in pair:
		actor.play_greeting(reduced_motion)
		if not reduced_motion and is_instance_valid(camera):
			actor.facing_target=viewer_facing(actor,pair)
	# The pair shares one sound through the existing reunion route.
	reunion.emit()
	return true

## The turn that shows a pip to the camera, a little toward its partner in `pair`.
func viewer_facing(actor: SpiritVisual, pair: Array[SpiritVisual]) -> float:
	# Face the viewer, turned a little toward the partner, so the eyes read.
	var inverse := actor.global_basis.inverse()
	var toward := inverse*camera.global_basis.z
	var direction := Vector2(toward.x,toward.z).normalized()
	for other: SpiritVisual in pair:
		if other==actor: continue
		var offset := inverse*(other.global_position-actor.global_position)
		direction+=Vector2(offset.x,offset.z).normalized()*0.6
	return actor.facing_target if direction.is_zero_approx() else atan2(direction.x,direction.y)

## Chapters whose worlds draw their finished terrain as a few batches
## (kit/static_batch.gd), folded from the first frame after a build: a staged
## build cannot process until it is whole, and a new stage builds a new
## terrain. Home folds its island itself (home_stage.gd).
## A registered chapter says so in its descriptor ("fold_static").
static var STATIC_FOLD_CHAPTERS: Array[String] = _static_fold_chapters()

static func _static_fold_chapters() -> Array[String]:
	var result: Array[String] = []
	for key: String in ChapterIndex.every_key():
		if ChapterIndex.data(key).fold_static: result.append(key)
	result.make_read_only()
	return result

## The chapter key this world shows, for STATIC_FOLD_CHAPTERS. Home and the
## older islands have none.
func _fold_key() -> String:
	return ""

func _folds_static_scenery() -> bool:
	return _fold_key() in STATIC_FOLD_CHAPTERS

## A chapter screen sets this so a big world folds over frames instead of in
## one frame; otherwise the fold finishes on its first frame. Over frames it
## takes FOLD_FRAME_USEC a frame while the world runs (play), and while it is
## held still behind a card (the ready and waiting cards, before the first
## turn) the slice a staged build takes at the screen's own rate
## (frame_budget_usec, never stretched by the card's lower frame cap): nothing
## else moves then, so the fold is done in a few frames instead of running on
## for seconds after the card.
var fold_over_frames := false
const FOLD_FRAME_USEC := 3000

## The held slice, worked out once per fold (the screen's rate is a native
## call on a phone).
var _fold_held_usec := FOLD_FRAME_USEC

## The slice of this frame the fold takes (microseconds; 0 for all of it).
func _fold_slice_usec() -> int:
	if not fold_over_frames: return 0
	return FOLD_FRAME_USEC if is_processing() else _fold_held_usec

var _fold_job: Dictionary = {}
## The terrain the fold last waited a frame for (its instance id).
var _fold_seen := 0

## Nodes whose children are looked up or walked one by one after the build;
## they and everything under them stay as built. The route
## barriers' mesh shows and wiggles piece by piece, the ball rings follow the
## balls, and a pad's lit parts change.
func _static_keep() -> Array:
	var keep: Array = [garden] + route_barriers.moving_nodes()
	for piece: RefCounted in pad_pieces.values(): keep += piece.moving_parts()
	# A goal's parts that light, press or swing stay whole.
	for piece: RefCounted in goal_pieces.values(): keep += piece.moving_parts()
	# A pulled deck's planks move as the crossing opens and shuts.
	for piece: RefCounted in crossing_pieces.values(): keep += piece.moving_parts()
	# Home's rope-bridge decks move as a bridge pulls taut.
	keep += pulled_decks
	for crank: Dictionary in bridge_cranks.values():
		for piece: RefCounted in crank.values(): keep += piece.moving_parts()
	if not _marks_fold(): keep += owner_marks.made() + pair_tags.made()
	keep += control_links.made()
	return keep

## Whether the stage's ownership marks and pair tags fold with the scenery:
## only where the terrain is built again with every stage. A world that keeps
## its terrain between stages keeps them whole, so the next stage takes them
## down (_clear_stage_marks).
func _marks_fold() -> bool:
	return false

## Held nodes that are held only to be found: they never move, hide, fade or
## recolour, so their plain leaves fold with the scenery around them
## (StaticBatch "still"). None here; a world adds the ones it owns.
func _still_held() -> Array:
	return []

## How this world's terrain folds (kit/static_batch.gd): every held container's
## plain leaves batch under it, what _static_keep names stays whole, and what
## _still_held names folds with the scenery around it.
func _fold_options() -> Dictionary:
	return {"containers": true, "keep": _static_keep(), "still": _still_held()}

var _fold_frame := -1
## The dressing props a scene puts away for its own moving double (services/ending_scene.gd "stands_for"). Held here, so each
## folds under itself and goes away whole, whoever starts the fold (services/world_prewarm.gd does too).
var _stand_ins: Array[Node3D] = []

## A chapter screen keeps its world from running behind the ready card; the
## scenery folds then too, but never while the world cannot process at all
## (mid-build). The sky follows the place and the view held there as well (its
## clock stays still), so a held world shows the sky it plays under.
func _on_tree_frame() -> void:
	# A world whose screen has left is out of the tree until it is freed.
	if not is_inside_tree() or not can_process(): return
	_fold_static_scenery_once()
	advance_backdrop(0.0)

## Over frames, one fold step per engine frame, from whichever of _process
## and the tree's frame comes first. A fold done in one go needs no guard.
func _fold_static_scenery_once() -> void:
	var frame := Engine.get_process_frames()
	if fold_over_frames and frame == _fold_frame: return
	_fold_frame = frame
	_fold_static_scenery()

## Whether this world's terrain still has a fold to start or finish.
func scenery_folding() -> bool:
	return not _fold_job.is_empty() or (is_instance_valid(terrain) and not terrain.has_meta(StaticBatch.FOLDED_META) and _folds_static_scenery())

## Whether this world's scenery is still being finished behind the card: its
## fold, or its floors' grounding (kit/contact_shadows.gd) still to bake. Two
## worlds compared node for node wait for this.
func scenery_settling() -> bool:
	return scenery_folding() or (is_instance_valid(contact_shadows) and not contact_shadows.settled())

## Starts or continues folding the current terrain. Returns the fold's job
## ({} when there is nothing to fold); its "done" says whether it finished.
func _fold_static_scenery() -> Dictionary:
	if not _fold_job.is_empty() and (not is_instance_valid(terrain) or int(_fold_job.root_id) != terrain.get_instance_id()): _fold_job = {}
	if _fold_job.is_empty():
		if not is_instance_valid(terrain) or terrain.has_meta(StaticBatch.FOLDED_META) or not _folds_static_scenery(): return {}
		# Over frames, a new terrain's first one goes to its shadows, which measure what stands on it (kit/contact_shadows.gd).
		if fold_over_frames and _fold_seen != terrain.get_instance_id():
			_fold_seen = terrain.get_instance_id()
			return {}
		# The screen holding this world may name its nodes as well. Only the
		# nearest scripted holder: further up sit Main and its saves, whose
		# journals and recordings would take seconds to look through and hold
		# none of this world's nodes.
		var owners: Array = [self]
		var holder := get_parent()
		while holder != null and holder.get_script() == null: holder = holder.get_parent()
		if holder != null: owners.append(holder)
		# Pipes still to be laid at the first present read the boxes of the
		# meshes the terrain draws now, before they fold into batches.
		control_links.before_fold()
		_fold_job = StaticBatch.start(terrain, owners, _fold_options())
		if _fold_job.is_empty(): return {}
		_fold_held_usec = frame_budget_usec(DisplayServer.screen_get_refresh_rate(), 0)
	var job := _fold_job
	if StaticBatch.step(job, _fold_slice_usec()): _fold_job = {}
	return job

## A tick target counts as walking for this long after it last moved. Ticks come
## 30 a second, so this is a tick and a half: a frame between two ticks never
## reads as a stop, and a stop lands about one tick after the target stops.
const TARGET_HOLD := 0.05
## Planar move of a tick target that counts as moving (speed counts the same way).
const TARGET_MOVE := 0.001

## Whether a level pip's tick target is still walking (planar, as the drawn speed
## is). Carried motion is left out: a ride is not a walk. A pip whose target has
## never moved, or was just placed, does not walk.
func _target_walking(role: String, target: Vector3, delta: float) -> bool:
	var age: float = _target_age.get(role, INF)
	if _last_target.has(role):
		var last: Vector3 = _last_target[role]
		if Vector2(target.x-last.x,target.z-last.z).length()>TARGET_MOVE: age=0.0
		else: age+=delta
	_last_target[role]=target
	_target_age[role]=age
	return age<TARGET_HOLD

## The way each player's stick points (the snapshot's "sticks", from
## barrier_refusals.gd) and how long ago its tick was shown.
var _sticks: Dictionary = {}
var _stick_age := INF
var _stick_tick := -1
## With no tick for this long nobody plays, and a pip turns the way it is moved again.
const STICK_GONE := 0.5

## Tells `role`'s pip where its player's stick points. Between ticks a stick
## stays as it was (TARGET_HOLD); a turn that stands still leaves the pip facing as it does.
func _tell_stick(role: String, actor: SpiritVisual) -> void:
	if _stick_age >= STICK_GONE or not _sticks.has(role): return
	if _stick_age < TARGET_HOLD: actor.set_stick(_sticks[role].way, _sticks[role].on)
	else: actor.set_stick(Vector2.ZERO, false)

## How fast the turn shown here plays. Everything in _process runs at it, but for what goes with words.
var pace := PlaybackPace.new()

func _process(delta: float) -> void:
	delta *= pace.now()
	_fold_static_scenery_once()
	# A full frame may move anything; the next card settles again.
	_idle_card_settled=false
	if is_instance_valid(camera_exploration): camera_exploration.restore_frame()
	time+=delta
	var weight := minf(delta*14.0,1.0)
	if not (home_view and home_presentation_owner!=0):
		update_spirit_attention()
	_advance_carriers(delta)
	var standing := _standing()
	for role in actors:
		if home_view and home_presentation_owner!=0:
			continue
		var actor: SpiritVisual=actors[role]
		actor.pace=maxf(pace.now(),1.0)
		if home_view:
			actor.visible=true
		var previous := actor.position
		# Whatever carries the spirit takes it along first; its own walk eases on top.
		var carried := _carry(role,actor)
		_rides[role] = carried
		var target: Vector3=actor_targets[role]+carried
		actor.travel_target=target
		_tell_stick(role,actor)
		var ridden := actor.position-previous
		if low_hops.apply(actor,role,target,weight,delta):
			# Its ring or disc lies on what is under it, over a plate or stones there.
			pip_life.step(role,LowHops.drift(actor.position-previous-ridden,delta),delta,false)
			continue
		actor.position=actor.position.lerp(target,weight)
		if not standing.is_empty(): actor.position=GoesRound.past(previous,actor.position,target,standing,delta,has_floor)
		if not low_hops.has(role): stone_hops.apply(actor,Vector2(actor.position.x,actor.position.z),role,delta)
		pip_life.step(role,actor.position-previous-ridden,delta,_target_walking(role,actor_targets[role],delta),weight)
	_stick_age+=delta
	low_hops.mark(actors,delta,reduced_motion)
	if not (home_view and home_presentation_owner!=0):
		finish_spirit_motion()
	# Thrown things fly on (the seed among them), then the seed rests or rides.
	for look: RefCounted in _throw_looks: look.advance(delta, reduced_motion)
	if is_instance_valid(seed) and not _seed_status.is_empty() and _seed_throw != null and not _seed_throw.flying: _rest_seed()
	for trail: Node3D in _motion_trails:
		if is_instance_valid(trail): trail.advance(delta, reduced_motion)
	_advance_ambient(delta)
	advance_backdrop(delta)
	_advance_camera(delta)
	# Home moves its own pips after this and runs the same list then (home_stage.gd).
	if not (home_view and home_presentation_owner!=0): pip_life.advance(delta)

## The world's own clock and what only looks alive on it (the shared pieces, the
## garden, the fireflies). An ending scene, which owns the frame (the spirits, camera
## and space behind), runs this every frame so the world around it keeps moving;
## worlds add their own ambient motion by extending it. Nothing here touches play.
func advance_ambient(delta: float) -> void:
	time+=delta
	_advance_ambient(delta)
	pip_life.scene_frame(delta)

func _advance_ambient(delta: float) -> void:
	for piece: RefCounted in crossing_pieces.values():
		if piece.moving(): piece.advance(delta)
	for piece: RefCounted in pad_pieces.values():
		if piece.moving(): piece.advance(delta)
	for piece: RefCounted in goal_pieces.values():
		if piece.moving(): piece.advance(delta)
	if route_barriers.moving(): route_barriers.advance(delta)
	if control_links.moving(): control_links.advance(delta)
	_advance_garden_bloom(delta)
	_advance_fireflies()
	pip_life.ambient(delta)

## Everything somebody can walk at that the rules keep nobody out of, for kit/goes_round.gd: [[where, how far it reaches]]: every
## character, and the posts and winches while a pip walks.
func _standing() -> Array:
	var found: Array = _posts() if actors.keys().any(func(role: String) -> bool: return actors[role].position.distance_squared_to(actor_targets[role] + _rides.get(role, Vector3.ZERO)) > ARRIVED) else []
	for talker: Node3D in talkers.values():
		if talker.body() > 0.0: found.append([to_local(talker.global_position), talker.body()])
	return found

## A pip farther than this from its place (m, squared) is still on its way there. Its place on a raft or a lift is that far along.
const ARRIVED := 0.0001
var _rides := {}

func _posts() -> Array:
	var found: Array = []
	for piece: RefCounted in pad_pieces.values(): found.append_array(piece.winches())
	for piece: RefCounted in goal_pieces.values(): found.append_array(piece.posts())
	for foot: Node3D in _feet():
		var stand := [to_local(foot.global_position), foot.get_meta(LightPosts.REACHES)]
		var gap: Vector3 = global_basis.inverse() * (foot.global_basis * (foot.get_meta(LightPosts.GAP, Vector3.ZERO) as Vector3))
		if gap != Vector3.ZERO: stand.append_array([Vector2.ZERO, Vector2(gap.x, gap.z)])
		found.append(stand)
	return found

## What stands about here with nothing in the level's data to say so (kit/pieces/light_posts.gd).
func _feet() -> Array:
	if not is_inside_tree(): return []
	return get_tree().get_nodes_in_group(LightPosts.STANDS).filter(func(foot: Node3D) -> bool: return is_ancestor_of(foot) and foot.is_visible_in_tree())

## What a walk in a scene goes round here (services/ending_way.gd): the dressing that stands about, what the rules
## keep a pip out of (core/solid_footprint.gd, core/cooperative/navigation.gd) and what stands up from a goal.
func walk_blocks() -> Array:
	var heights := PropRules.heights(current_level)
	var found: Array = Props.expand(DressingCatalog.stage_props(dressing, _dressing_stage_id())).map(func(spec: Dictionary) -> Dictionary: return PropRules.solid(spec, heights))
	for list: String in ["item_spots", "controls", "levers", "scenery"]:
		for thing: Dictionary in Solid.solids(_stage_plan.get(list, [])):
			var body := float(Solid.of(thing).radius_cm) / 100.0
			var low := float(heights.get(str(thing.get("surface_id", "")), 0.0))
			var at := Vector2(thing.position_cm[0], thing.position_cm[1]) / 100.0
			found.append({"rect": Rect2(at - Vector2.ONE * body, Vector2.ONE * body * 2.0), "round": true, "low": low, "high": low + 1.0})
	for solid: Dictionary in _stage_plan.get("obstacles", []):
		var rect: Array = solid.rect_cm
		var low := float(heights.get(str(solid.get("surface_id", "")), 0.0))
		found.append({"rect": Rect2(rect[0] / 100.0, rect[1] / 100.0, (rect[2] - rect[0]) / 100.0, (rect[3] - rect[1]) / 100.0), "low": low, "high": low + 1.0})
	for piece: RefCounted in goal_pieces.values():
		for rect: Rect2 in piece.stands(): found.append({"rect": rect, "low": piece.root.position.y, "high": piece.root.position.y + 1.0})
	for piece: RefCounted in pad_pieces.values():
		for each: Array in piece.winches():
			var reach := Vector2.ONE * float(each[1])
			found.append({"rect": Rect2(Vector2(each[0].x, each[0].z) - reach, reach * 2.0), "round": true, "low": each[0].y, "high": each[0].y + 1.0})
	for foot: Node3D in _feet(): found.append(EndingWay.somebody(to_local(foot.global_position), foot.get_meta(LightPosts.REACHES)))
	return found.filter(func(block: Dictionary) -> bool: return not block.is_empty())

## How high a crossing's rails stand over its deck, metres.
const RAIL_HIGH := 0.4

## What keeps a fishing line from going in somewhere (kit/open_edge.gd), metres: "grounds", all the land drawn here
## ({rect, top}: floors to their drawn edge, crossings with their rails, and ground that is no floor), "solids", what stands on it
## (walk_blocks), and "water", whether the level draws any.
func line_blocks() -> Dictionary:
	var heights := PropRules.heights(current_level)
	var specs: Array = Props.expand(DressingCatalog.stage_props(dressing, _dressing_stage_id()))
	var grounds: Array = PropRules.grounds({"grounds": _water_block().get("grounds", [])})
	for surface: Dictionary in WalkReach.walkable(current_level):
		var drawn := drawn_rect(surface)
		grounds.append({"rect": PropRules.rect(drawn).grow(PropRules.LIP), "top": WalkReach.highest(surface) / 100.0 + (0.0 if surface in current_level.get("islands", []) else RAIL_HIGH)})
	for spec: Dictionary in specs:
		if str(spec.get("kind", "")) == "bank": grounds.append(PropRules.bank_ground(spec, heights))
		elif str(spec.get("kind", "")) in PropRules.LAID: grounds.append(PropRules.pier_ground(spec, heights))
	return {"grounds": grounds, "solids": walk_blocks(), "water": not _water_block().is_empty() or not _open_water().is_empty()}

## The chapter's water block (water_world.gd), {} for a level without one.
func _water_block() -> Dictionary:
	return {}

## The height (terrain m) of the drawn water's face over terrain point `at`, NAN where this world draws none: a dressing's
## open water here, a level's own bodies in water_world.gd.
func water_face(at: Vector3) -> float:
	for sea: Dictionary in _open_water():
		if (sea.rect as Rect2).has_point(Vector2(at.x, at.z)): return float(sea.face)
	return NAN

## The shown stage's "sea" props as {rect, face} (m), read from its dressing once a stage.
var _seas: Array = []
var _seas_of := ""
func _open_water() -> Array:
	var stage := "%s/%s" % [_chapter_key(), _dressing_stage_id()]
	if _seas_of != stage:
		_seas_of = stage
		var heights := PropRules.heights(current_level)
		_seas = DressingCatalog.stage_props(dressing, _dressing_stage_id()).filter(func(spec: Dictionary) -> bool: return str(spec.get("kind", "")) == Props.SEA).map(func(spec: Dictionary) -> Dictionary:
			return {"rect": Props.extent(spec).rect, "face": float(heights.get(str(spec.get("surface", "")), 0.0)) + float(spec.get("y", 0)) / 100.0})
	return _seas

## Whether a floor of the shown plan is drawn under `spot`.
func has_floor(spot: Vector3) -> bool:
	var at := Vector2(spot.x, spot.z) * 100.0
	return WalkReach.walkable(current_level).any(func(surface: Dictionary) -> bool:
		var drawn := drawn_rect(surface)
		return Rect2(drawn[0], drawn[1], drawn[2] - drawn[0], drawn[3] - drawn[1]).has_point(at) and absf(WalkReach.height_at(surface, at) - spot.y * 100.0) < 60.0)

## On a card over a held world (a chapter's ready and waiting screens) only
## the spirits keep breathing: nothing else in the world moves, and the pose
## is written IDLE_CARD_HZ times a second, so a calm screen that draws only on
## change draws that often. Spirit motion is closed-form in its own clock, so
## coarse steps reach the same pose. Under Reduce motion one step settles
## them and the rest write nothing, so a still card draws nothing. Returns
## whether this call moved them.
const IDLE_CARD_HZ := 12.0
var _idle_card_clock := 0.0
var _idle_card_settled := false

func advance_idle(delta: float) -> bool:
	if home_view and home_presentation_owner!=0: return false
	if not reduced_motion: _idle_card_settled=false
	elif _idle_card_settled: return false
	_idle_card_clock+=maxf(delta,0.0)
	if _idle_card_clock<1.0/IDLE_CARD_HZ: return false
	var step := _idle_card_clock
	_idle_card_clock=0.0
	pose_actors(step)
	_idle_card_settled=reduced_motion
	return true

## The spirits alone, standing where they are: their poses, faces and what they carry.
func pose_actors(delta: float) -> void:
	update_spirit_attention()
	for role in actors:
		var actor: SpiritVisual=actors[role]
		actor.advance_motion(Vector3.ZERO,delta,reduced_motion)
	finish_spirit_motion()
	_idle_card_frame()

## The rest of a card frame: what a spirit carries back on its carry anchor
## (worlds add their own, such as lenses and settled bubbles).
func _idle_card_frame() -> void:
	if is_instance_valid(seed) and not _seed_status.is_empty() and actors.has(_seed_holder):
		seed.position=actors[_seed_holder].carry_point()

## Reports a mechanism's movement on change only. Under Reduce motion an
## animated mechanism snaps into place, so it never starts a loop; `animated`
## false is for running water and the like, which sound either way.
func note_motion(kind: String, id: String, direction: int, animated: bool = true) -> void:
	if animated and reduced_motion: direction = 0
	if int(_mechanism_motion.get(id, 0)) == direction: return
	if direction == 0: _mechanism_motion.erase(id)
	else:
		_mechanism_motion[id] = direction
		if kind == "drawbridge": note_big_change(kind, TautBridge.SECONDS, id, direction)
	mechanism_moving.emit(kind, id, direction)

## How moments land in this world: shake, dust, squash and buzz (kit/impacts.gd).
var impacts := Impacts.new(self)
## Everything show-only that happens to the pips and round them, the same list on Home (kit/pip_life.gd).
var pip_life := PipLife.new(self)

## A talk or a scene has the picture: what would get in its way keeps off until it is over. Counted, so a talk inside a
## scene gives it back only when both are done. `all`: a talk's (journey_world.gd puts the bubbles away too).
var _quiet_for := 0
func set_ending_quiet(on: bool, _all := false) -> void:
	_quiet_for = maxi(0, _quiet_for + (1 if on else -1))
	pip_life.quiet = _quiet_for > 0
## The screen's buzz for an impact (Callable(ms, amplitude)): set only by
## a screen playing its own turn, live or with its memory, so a replay never
## buzzes; unset, nothing buzzes.
var big_change_haptic: Callable
## The Haptics setting, which an impact's shake follows like its buzz.
var big_change_shake := true

## Each tick shown as it happens (memory_wait.gd step, Impacts.note).
func note_impacts(state: Dictionary, own: bool, watching: bool, buzzed: bool) -> void:
	impacts.note(state, own, watching, buzzed)

## A piece of a big change kind (kit/big_change.gd) started to move and
## stops in `seconds`: a soft kick now and a slam or thud then (kit/impacts.gd
## big_change), as strong as the piece is heavy (BigChange.gain from its kind,
## `style` as "slot:style" and `size` in m). `spots`: where it lands (global,
## none: all round). Call it when the piece's pose changes, never on an
## immediate present (a reset, a retry's first frame or a jump), wherever the
## piece is: off screen too.
func note_big_change(kind: String, seconds: float, id: String = "", direction: int = 1, style: String = "", size: float = 0.0, spots: Array = []) -> void:
	if not BigChange.is_big(kind, _chapter_key()): return
	var gain := BigChange.gain(kind, style, size)
	if gain > 0.0: impacts.big_change(kind, id, direction, gain, seconds, spots)

## Each frame before the spirits move: whatever can carry a spirit moves
## first. Nothing does here.
func _advance_carriers(_delta: float) -> void:
	pass

## Each frame: moves `actor` (spirit `role`) with whatever carries it, and
## returns how far its carrier has it from its snapshot place. Nothing here.
func _carry(_role: String, _actor: Node3D) -> Vector3:
	return Vector3.ZERO

## A scrolling world eases its follow camera; Home and the older islands ease
## toward their own framing.
func _advance_camera(delta: float) -> void:
	if _uses_scrolling_camera():
		_ease_follow(delta)
		_frame_camera()
		return
	if is_instance_valid(camera) and not (home_view and home_presentation_owner!=0):
		var desired_size := 15.7 if home_view else 14.4
		camera.size=lerpf(camera.size,ViewFit.viewport(desired_size,self),delta*2)
		var center := Vector3(-2.5,0,0) if home_view else Vector3(0,0,0)
		camera.h_offset=lerpf(camera.h_offset,center.x,delta*2)

## `running_view` (optional): () -> bool, the turn runs though the view is not explored, so impacts still sway it.
func configure_camera_exploration(active_view: Callable, allowed_point: Callable, running_view: Callable = Callable()) -> void:
	camera_exploration.running = running_view
	camera_exploration.active = func() -> bool: return is_visible_in_tree() and home_presentation_owner == 0 and active_view.is_valid() and active_view.call()
	camera_exploration.allowed = allowed_point

func reset_camera_exploration() -> void:
	if is_instance_valid(camera_exploration): camera_exploration.reset_view()

# --- Waiting for the friend's memory (presentation/memory_wait.gd) ---

## How close (metres) a dozing spirit must be to its goal to lean on it.
const DOZE_LEAN_REACH := 1.6
## The spirit the camera follows in place of the live one while the live one
## waits for its friend's memory; empty otherwise. Worlds with a following
## camera read it through _camera_slot().
var camera_focus := ""

## Pieces a turn's sounds come from, by "<kind>:<id>" (Soundscape.source_anchor):
## each world marks them as it builds them (mark_sound).
var sound_anchors: Dictionary = {}
## The live spirit's role and actor key (memory_wait.gd), so a sound caused by
## role "a" or "b" finds its pip in a world that names pips by slot.
var _sound_live_role := ""
var _sound_live_key := ""

func mark_sound(anchor: String, node: Node3D) -> void:
	sound_anchors[anchor] = node

## Looping sounds at places in the level (SoundCues.EMITTERS), from dressing props:
## {sound, at (this world's space), stages}. The soundscape reads them as they stand, and looks again only
## while there are some, so it is told of each new one.
var sound_places: Array[Dictionary] = []
signal sound_places_changed

func has_sound_places() -> bool:
	return not sound_places.is_empty()

func _add_sound_place(place: Dictionary) -> void:
	sound_places.append(place)
	sound_places_changed.emit()

## Notes the place sound of prop `spec` standing at `at`, when it has one.
func place_sound(spec: Dictionary, at: Vector3) -> void:
	var sound := str(spec.get("sound", ""))
	if not sound.is_empty(): _add_sound_place({"sound": sound, "at": at, "stages": spec.get("stages", [])})

## A character's (Talker.at_work) is there only while it does what makes it.
func sound_emitters() -> Array:
	return sound_places if talkers.is_empty() else sound_places.filter(func(place: Dictionary) -> bool: return not place.has("by") or (is_instance_valid(place.by) and place.by.at_work()))

## The stage on screen, for a place sound kept to some stages.
func sound_stage() -> String:
	return displayed_stage_id if not displayed_stage_id.is_empty() else _dressing_stage_id()

## The pip the view follows, whom the world is heard from; null for none.
func _ears_pip() -> Node3D:
	for key: String in [camera_focus, _active_player, _sound_live_key]:
		if actors.has(key): return actors[key]
	return null

func sound_ears() -> Variant:
	var pip := _ears_pip()
	return pip.global_position if pip != null and pip.is_inside_tree() else null

## Whether `anchor` is the ears' own pip: its sounds are never placed.
func sound_is_own(anchor: String) -> bool:
	if not anchor.begins_with("spirit:"): return false
	var pip: Variant = _sound_spirit(anchor.trim_prefix("spirit:"))
	return pip != null and pip == _ears_pip()

func note_live_spirit(role: String, key: String) -> void:
	_sound_live_role = role
	_sound_live_key = key

## Where a sound is (soundscape placing): a marked piece or a pip
## ("spirit:" and its role or actor key); null when this world has no such
## place, and the sound plays unplaced.
func sound_point(anchor: String) -> Variant:
	var node: Variant = _sound_spirit(anchor.trim_prefix("spirit:")) if anchor.begins_with("spirit:") else sound_anchors.get(anchor)
	if not is_instance_valid(node) or not (node as Node3D).is_inside_tree(): return null
	return (node as Node3D).global_position

func _sound_spirit(key: String) -> Variant:
	if actors.has(key): return actors[key]
	if not key in ["a", "b"] or not actors.has(_sound_live_key): return null
	if key == _sound_live_role: return actors[_sound_live_key]
	for other: Variant in actors:
		if other != _sound_live_key: return actors[other]
	return null

## The spirit a following camera tracks: the memory while the live spirit
## waits, otherwise `live`.
func _camera_slot(live: String) -> String:
	return camera_focus if not camera_focus.is_empty() and actors.has(camera_focus) else live

## The live spirit has done its part: it dozes by its goal and the camera
## eases over to the memory. Called every tick of the wait; cheap when unchanged.
func show_memory_wait(live: String, memory: String, immediate: bool = false) -> void:
	camera_focus = memory if actors.has(memory) else ""
	if not actors.has(live) or not actors[live].has_method("set_pose"): return
	var actor: Node3D = actors[live]
	var params := {}
	var anchor: Variant = _doze_anchor(actor)
	if anchor is Vector3: params["toward"] = anchor
	actor.set_pose(&"doze", params, immediate)

## The memory has ended: the dozing spirit wakes with a start.
func wake_from_memory_wait(live: String, reduced: bool) -> void:
	if actors.has(live) and actors[live].has_method("play_wake"): actors[live].play_wake(reduced)

## The wait is over and the goal has rung: the camera returns to its own rules.
func end_memory_wait(live: String) -> void:
	camera_focus = ""
	if not actors.has(live) or not actors[live].has_method("pose"): return
	if actors[live].pose() == &"doze": actors[live].set_pose(&"rest")

## Goal pieces a waiting spirit may lean on; worlds add their bells.
func _doze_anchors() -> Array[Node3D]:
	var anchors: Array[Node3D] = []
	if is_instance_valid(garden): anchors.append(garden)
	return anchors

## The nearest goal piece within reach, as a global point, or null.
func _doze_anchor(actor: Node3D) -> Variant:
	if not actor.is_inside_tree(): return null
	var best: Variant = null
	var reach := DOZE_LEAN_REACH
	for anchor: Node3D in _doze_anchors():
		if not is_instance_valid(anchor) or not anchor.is_inside_tree(): continue
		var at := anchor.global_position
		var distance := Vector2(at.x - actor.global_position.x, at.z - actor.global_position.z).length()
		if distance <= reach:
			reach = distance
			best = at
	return best

# --- What earlier stages left (the checkpoint the shown stage opened from) ---

## The stage this world shows (show_stage), "" before one.
var displayed_stage_id := ""
## The crossings earlier stages left kept, from the checkpoint present_history
## was given.
var _latched_bridge_ids: Array = []

## Shows one stage of the chapter: a staged world builds it, its barriers,
## marks and tags with it. Home and the older islands have none.
func show_stage(_stage: Dictionary) -> void:
	pass

## Supply the checkpoint already verified by the chapter's coordinator (play,
## memories, replays and the level tools all call it before presenting).
## Remembered state is a landmark only: it adds no controls or collision. By
## default it notes the crossings kept; a world that draws more of the past
## (the light world's mirrors) extends it.
func present_history(checkpoint: Dictionary) -> void:
	_latched_bridge_ids = kept_crossings(checkpoint)

## The crossings a checkpoint keeps: its mechanisms' latched_bridges, or the
## top-level list an island family's checkpoint holds them in.
static func kept_crossings(checkpoint: Dictionary) -> Array:
	var mechanisms: Variant = checkpoint.get("mechanisms")
	if mechanisms is Dictionary and mechanisms.has("latched_bridges"): return Array(mechanisms.latched_bridges).duplicate()
	return Array(checkpoint.get("latched_bridges", [])).duplicate()

# --- The follow camera (the scrolling chapters) ---

## A scrolling world's camera follows the live spirit (or the memory it waits
## for, _camera_slot) at SCROLL_SIZE, and eases out to SCROLL_DONE_SIZE over a
## finished stage. Every scrolling world looks from camera_from(): the same
## yaw everywhere (a level's follow data may only lower the pitch), so the
## stick maps alike in all of them.
const SCROLL_SIZE := 9.2
const SCROLL_DONE_SIZE := 10.6
## How fast the camera closes on the spirit: 1 - e^(-rate t) of the way.
const FOLLOW_RATE := 8.0
var _active_player := "p0"
var _follow_center := Vector3.ZERO
var _follow_size := SCROLL_SIZE
var _completion_view := false

## A level opts into the close follow camera with its dressing's
## "camera": {"follow": {...}} (presentation only; nothing reaches the
## simulation or a recording):
##   size   view height in metres while a stage plays (else SCROLL_SIZE)
##   done   view height over a finished stage (else size * 1.15)
##   axes   "x" (the default, the old strip) or "xz": the plan axes it follows
##   lift   how much of the pip's height the view rises with (0 to 1)
##   inset  [x, z] metres the centre stays inside the floors' ends
##   zoom   [closest, farthest] pinch limits, times size
##   rise   metres the view sits higher than the pip, for a level whose sight stands behind it (0)
##   pan    [x, z] how far a drag may push the view, times size
##   from   [x, y, z] where the camera stands from the point it looks at (else
##          ViewFit.CAMERA_FROM): the same yaw, a lower pitch looks up a cliff;
##          stand it far enough back that low fog and tall tiers stay past the
##          orthographic camera's near plane
func _follow_data() -> Dictionary:
	var data: Variant = dressing.get("camera", {})
	return data.get("follow", {}) if data is Dictionary else {}

## Where this world's camera stands from the point it looks at
## (ViewFit.camera_from): what endings, pair tags and label bubbles face.
func camera_from() -> Vector3:
	return ViewFit.camera_from(dressing)

func _scroll_size() -> float:
	return float(_follow_data().get("size", SCROLL_SIZE))

func _scroll_done_size() -> float:
	var data := _follow_data()
	return float(data.get("done", float(data.size) * 1.15)) if data.has("size") else SCROLL_DONE_SIZE

## The pinch and drag limits a level's follow data sets (camera_exploration).
func _apply_follow_limits() -> void:
	var data := _follow_data()
	if data.is_empty() or not is_instance_valid(camera_exploration): return
	var zoom: Array = data.get("zoom", [0.7, 1.6])
	camera_exploration.minimum_zoom = float(zoom[0])
	camera_exploration.maximum_zoom = float(zoom[1])
	var pan: Array = data.get("pan", [0.9, 0.6])
	camera_exploration.maximum_pan = Vector2(float(pan[0]), float(pan[1]))

## Whether this world's camera follows the live spirit (else its own framing).
func _uses_scrolling_camera() -> bool:
	return false

## The z the camera centres on over a finished stage (space_world.gd follows the spirits back).
func _done_depth() -> float:
	return 0.0

## What the follow camera centres on: the live spirit, or the memory it waits for.
func _focus_point() -> Vector3:
	return actors[_camera_slot(_active_player)].position

## Where the follow camera looks: the focus, kept inside _follow_limits()
## while a stage plays; over a finished stage, between both spirits and the
## garden.
func _camera_center() -> Vector3:
	var target := _focus_point()
	if _completion_view:
		var left := target.x
		var right := target.x
		for actor: Node3D in actors.values():
			left = minf(left, actor.position.x)
			right = maxf(right, actor.position.x)
		if is_instance_valid(garden): right = maxf(right, garden.position.x + 1.0)
		target.x = (left + right) * 0.5
		target.z = _done_depth()
	else:
		var limits := _follow_limits()
		target.x = clampf(target.x, limits[0].x, limits[1].x)
		target.z = clampf(target.z, limits[0].y, limits[1].y)
	target.y *= clampf(float(_follow_data().get("lift", 0.0)), 0.0, 1.0)
	return target

## The follow camera's centre stays this far (metres) inside the floors'
## west and east ends while a stage plays.
const FOLLOW_INSET := 4.0

## The lowest and highest centre (x, z in metres) the follow camera takes
## while a stage plays: FOLLOW_INSET inside the floors' west and east ends,
## on the z axis.
func _follow_limits() -> Array[Vector2]:
	return _floors_follow_limits()

## FOLLOW_INSET inside the floors' west and east ends, on the z axis: the
## default limits, also for a world whose family keeps a fixed band but whose
## chapter runs longer (a long journey strip).
func _floors_follow_limits() -> Array[Vector2]:
	var floors := _floors_rect()
	var data := _follow_data()
	if str(data.get("axes", "x")) == "xz":
		var inset: Array = data.get("inset", [3.0, 1.5])
		var low := floors.position + Vector2(float(inset[0]), float(inset[1]))
		var high := floors.end - Vector2(float(inset[0]), float(inset[1]))
		return [low.min(floors.get_center()), high.max(floors.get_center())]
	return [Vector2(floors.position.x + FOLLOW_INSET, 0.0), Vector2(floors.end.x - FOLLOW_INSET, 0.0)]

## The level's floors together (metres, x and z).
func _floors_rect() -> Rect2:
	var found := Rect2()
	for island: Dictionary in current_level.get("islands", []):
		var r: Array = island.rect_cm
		var rect := Rect2(Vector2(float(r[0]), float(r[1])) / 100.0, Vector2(float(r[2] - r[0]), float(r[3] - r[1])) / 100.0)
		found = rect if found.size == Vector2.ZERO else found.merge(rect)
	return found

## The follow camera takes the snapshot's live spirit, and eases out over a
## finished stage; an immediate present puts it there at once.
func _present_follow(state: Dictionary, immediate: bool) -> void:
	_active_player = str(state.get("active_slot", _active_player))
	_completion_view = bool(state.get("complete", false))
	if immediate and _uses_scrolling_camera(): _snap_follow()

## Where a throw from here would land (this world's space, m), while Throw shows; else null (journey_world.present).
var throw_view: Variant = null
## The part of the view, in view heights from its middle, a kept point stays in: clear of the title, the stick and the
## buttons; and of its width, from the middle to each side.
const KEEP_ABOVE := 0.3
const KEEP_BELOW := 0.24
const KEEP_ACROSS := 0.4
## A kept pip is held whole: its head and what it carries, this far over its feet (m).
const KEEP_PIP := 1.2

## What the follow camera holds on screen with its pip: a throw's target where the dressing's follow asks ("keep_throw"), and the line it keeps
## ("keep_line": [z, height] cm, such as a track under the floors) beside the pip, and, while it carries something on a stage
## that names one, the place it is carried to ("keep_carried": {stage id: [x, z] cm}).
func _kept_points() -> Array[Vector3]:
	var found: Array[Vector3] = []
	if throw_view is Vector3 and bool(_follow_data().get("keep_throw", false)): found.append(throw_view)
	var line: Array = dressing.get("keep_line", [])
	if not line.is_empty(): found.append(Vector3(actors[_camera_slot(_active_player)].position.x, float(line[1]) / 100.0, float(line[0]) / 100.0))
	var home: Array = dressing.get("keep_carried", {}).get(str(current_level.get("stage_id", "")), [])
	if not home.is_empty() and actors[_camera_slot(_active_player)].carrying_seed: found.append(Vector3(float(home[0]) / 100.0, 0.0, float(home[1]) / 100.0))
	return found

## The follow camera's [centre, size]: over its pip as ever, moved and pulled back only as far as its kept points need.
func _follow_frame() -> Array:
	var center := _camera_center()
	var size := _scroll_done_size() if _completion_view else _scroll_size()
	var points := _kept_points()
	if _completion_view or points.is_empty(): return [center, size]
	var feet: Vector3 = actors[_camera_slot(_active_player)].position
	points.append_array([feet, feet + Vector3.UP * KEEP_PIP])
	var looking := Basis.looking_at(-camera_from())
	var low := Vector2(INF, INF)
	var high := -low
	for point: Vector3 in points:
		var away := point - center
		var seen := Vector2(away.dot(looking.x), away.dot(looking.y))
		low = low.min(seen)
		high = high.max(seen)
	var screen := get_viewport().get_visible_rect().size
	var across := KEEP_ACROSS * maxf(screen.x / maxf(screen.y, 1.0), 1.0)
	size = maxf(size, maxf((high.y - low.y) / (KEEP_ABOVE + KEEP_BELOW), (high.x - low.x) / (across * 2.0)))
	var move := Vector2(clampf(0.0, high.x - across * size, low.x + across * size), clampf(0.0, high.y - KEEP_ABOVE * size, low.y + KEEP_BELOW * size))
	return [center + looking.x * move.x + looking.y * move.y, size]

## Puts the follow camera on its spirit at once (an immediate present), so a
## kept world and one built again show the same.
func _snap_follow() -> void:
	if actors.has(_active_player):
		var frame := _follow_frame()
		_follow_center = frame[0]
		_follow_size = frame[1]
	else: _follow_size = _scroll_done_size() if _completion_view else _scroll_size()
	_apply_follow_limits()
	_frame_camera()

## Eases the follow camera toward its spirit, once per rendered frame:
## snapshot delivery and pinch zoom never feed back into it.
func _ease_follow(delta: float, rate: float = FOLLOW_RATE) -> void:
	var weight := 1.0 if reduced_motion else 1.0 - exp(-rate * maxf(delta, 0.0))
	var frame := _follow_frame() if actors.has(_active_player) else [_follow_center, _scroll_done_size() if _completion_view else _scroll_size()]
	_follow_center = _follow_center.lerp(frame[0], weight)
	_follow_size = lerpf(_follow_size, frame[1], weight)

## Frames the view: a scrolling world over its follow point (_frame_follow);
## the others frame themselves.
func _frame_camera() -> void:
	if _uses_scrolling_camera(): _frame_follow()

## The camera over the follow point, at the follow size.
func _frame_follow() -> void:
	if not is_instance_valid(camera): return
	camera.position = _follow_center + camera_from()
	camera.look_at(to_global(_follow_center))
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = ViewFit.viewport(_follow_size, self)
	camera.h_offset = 0
	camera.v_offset = 0.2 + float(_follow_data().get("rise", 0.0))

# --- The island build: floors, pads and scenery from the definition ---

## The shown stage's route barriers (kit/route_barriers.gd), from its owned
## crossings, stairs, zones and controls: every world keeps them here.
var route_barriers := RouteBarriers.new(self)

## The level's route barrier look (kit/route_barriers.gd): its dressing's
## "barrier" look slot pick (content/dressing/prop_styles.gd), or "" for the
## default.
func _barrier_style() -> String:
	return str(dressing.get("barrier", ""))

## Scenery of the world's own that pair tags, ownership marks and route
## barriers keep clear of (kit/pair_tags.gd, kit/owner_mark.gd,
## kit/floor_spots.gd): the route barriers by default. A world that adds its
## own appends to this.
func _pair_keep_clear() -> Array:
	return route_barriers.discs() + crossing_anchors.discs() + control_links.keep_clear()

## The floor point a pair tag's control stands on (kit/pair_tags.gd).
func _pair_control_anchor(entity: Dictionary) -> Vector3:
	return _at(entity)

## Offers the pair tags a piece's posts to hang letters on (its letter_posts(): [{ids, node, at, post}]).
func hang_letters(posts: Array) -> void:
	for held: Dictionary in posts: pair_tags.post(held.ids, held.at, held.node, held.post)

## The shown stage's ownership marks (kit/owner_mark.gd) and pair tags
## (kit/pair_tags.gd, from its control-to-gate wiring): every world keeps
## them here, beside its route barriers.
var owner_marks := OwnerMark.new(self)
var pair_tags := PairTags.new(self)
## The shown stage's control links (kit/control_links.gd): a pipe from every
## control to what it moves, laid over the stage's surfaces.
var control_links := ControlLinks.new(self)
## The socket posts the links ask for at the ends of the crossings they move
## (kit/crossing_anchors.gd): one per link that needs one, built by the link.
var crossing_anchors := CrossingAnchors.new(self)

## Takes down the shown stage's barriers, marks and tags (another is coming).
func _clear_stage_marks() -> void:
	owner_marks.clear()
	pair_tags.clear()
	control_links.clear()
	control_links.forget_skips()
	crossing_anchors.clear()
	route_barriers.clear()

## The shown stage's plan.
var _stage_plan := {}

## Puts up the shown stage's route barriers, ownership marks and pair tags
## from its plan (services/level_layout.gd), once the world's own scenery
## stands: the barriers, then what the world adds beside them
## (_build_barrier_extras), then the marks and the tags, which keep clear of
## all of it. `tag_view` is the plan the marks and tags read where it differs.
## A pad either pip holds (open controls) has no owner to mark.
func _build_stage_marks(view: Dictionary, tag_view: Dictionary = {}) -> void:
	_stage_plan = view
	route_barriers.build(view)
	_build_barrier_extras()
	var tagged := view if tag_view.is_empty() else tag_view
	crossing_anchors.prepare(view)
	control_links.prepare(tagged, ControlLinks.bake_path(_chapter_key(), displayed_stage_id))
	owner_marks.build(tagged)
	pair_tags.prepare(tagged)

## Lays the shown stage's links and letters now instead of at the first present, so they fold with its scenery.
func lay_marks() -> void:
	control_links.lay()
	pair_tags.lay()

## What a world adds beside its route barriers before the marks are placed
## (cooperative_world's ball rings). Nothing by default.
func _build_barrier_extras() -> void:
	pass

## Shows the snapshot on the stage's pair tags and route barriers, in the
## shared terms they read (_marks_state).
func _present_stage_marks(state: Dictionary) -> void:
	var shared := _marks_state(state)
	control_links.reduced_motion = reduced_motion
	control_links.present(shared)
	pair_tags.present(shared)
	_present_barriers(shared)

## The snapshot in the terms the barriers and tags read: "bridges" (route id
## -> open) and "hold_pads" (pad id -> held). A family whose engine names
## them otherwise adds them here.
func _marks_state(state: Dictionary) -> Dictionary:
	return state

## The line to show when `event` (one of `state`'s "refused" events) is a push into something the world can say
## more about, such as a ramp the water spoils, or a press that does nothing; "" for none (a world with pieces of its own
## that refuse adds them, and asks this one for the rest).
func refusal_note(_state: Dictionary, event: Dictionary) -> String:
	var lines := {RouteBarriers.PULL: PlayerCopy.PULL_REFUSED, RouteBarriers.THROW: PlayerCopy.THROW_REFUSED}
	return str(lines.get(event.get("kind"), {}).get(str(event.get("why", "")), ""))

## Shows the snapshot on the route barriers; a new push into one (the
## snapshot's "refused") bumps the spirit back, and a step cut at a drop
## (kind EDGE) makes it teeter over the edge. Each pip faces the way its
## player's stick points ("sticks").
func _present_barriers(state: Dictionary) -> void:
	var tick := int(state.get("tick", -1))
	if state.has("sticks"):
		_sticks = state.sticks
		_stick_age = 0.0
	elif tick != _stick_tick: _stick_age = INF # A tick shown without them, as a skip's.
	_stick_tick = tick
	route_barriers.set_reduced_motion(reduced_motion)
	for event: Variant in route_barriers.present(state):
		var slot := str(event.get("slot", "")) if event is Dictionary else ""
		if not actors.has(slot): continue
		if event.kind == RouteBarriers.PULL: continue
		if event.kind == RouteBarriers.EDGE: pip_life.teeter(slot, event.get("push", Vector2.ZERO))
		else: pip_life.bump(slot)

# Where the marks and tags go (kit/owner_mark.gd, kit/pair_tags.gd ask these).

## The floors a crossing's ends are read against: the level's own.
func _route_islands() -> Array:
	return current_level.get("islands", [])

## A floor's walking height (metres) by its id; 0 for none.
func _surface_height(id: String) -> float:
	for island: Dictionary in _route_islands():
		if island.id == id: return float(island.get("height_cm", 0)) / 100.0
	return 0.0

## The cables and ropes the stage lays on its floors ({rect, y, what} each),
## which ownership marks keep off. None by default.
func floor_cables() -> Array:
	return []

## The dressing's flat floor covers (rugs, and paths of stones or boards) on
## the shown stage, as {rect, y, what} on their floors: pair tags and
## ownership marks never lie on them (kit/floor_spots.gd scenery), the same
## in every world and at every graphics level. Gate posts may stand on them.
func floor_covers() -> Array:
	var found: Array = []
	for spec: Dictionary in Props.expand(DressingCatalog.stage_props(dressing, _dressing_stage_id())):
		var kind := str(spec.get("kind", ""))
		if kind not in Props.FLOOR_COVERS: continue
		found.append({"rect": Props.extent(spec).rect, "y": _surface_height(str(spec.get("surface", ""))) + float(spec.get("y", 0)) / 100.0, "what": "the dressing's " + kind})
	return found

## Whether an owned crossing gets an ownership mark at each end. A world that
## shows its owner some other way says no, so no mark is made only to be freed.
func _marks_route_owner(_definition: Dictionary) -> bool:
	return true

## Whether an owned goal carries its owner's mark; a world whose goal piece
## wears one says so.
func _marks_goal(_goal: Dictionary) -> bool:
	return false

## Where an owned stair's mark wants to sit (kit/owner_mark.gd): before its
## foot, stepping away from it, or past its head when the foot has no room.
func _mark_stair(stair: Dictionary) -> Dictionary:
	var r: Array = stair.rect_cm
	var along_x: bool = stair.axis == "x"
	var entrance := point([r[0], (r[1] + r[3]) * 0.5] if along_x else [(r[0] + r[2]) * 0.5, r[1]]) + Vector3(0, float(stair.from_height_cm) / 100.0, 0)
	var top := point([r[2], (r[1] + r[3]) * 0.5] if along_x else [(r[0] + r[2]) * 0.5, r[3]]) + Vector3(0, float(stair.get("to_height_cm", stair.from_height_cm)) / 100.0, 0)
	var reach := float(OwnerMark.KINDS[&"stair"].reach)
	return {"anchor": entrance, "away": Vector3.LEFT if along_x else Vector3.FORWARD, "kind": &"stair", "head": top + (Vector3.RIGHT if along_x else Vector3.BACK) * reach}

## The floor points a gate's pair tags go by, nearest first: before a
## crossing's west end (its end mark's place) then past its east end; a
## stair's foot then its head.
func _pair_gate_anchors(route: Dictionary) -> Array:
	var r: Array = route.rect_cm
	if route.has("axis"):
		var along_x: bool = str(route.get("axis", "x")) == "x"
		var foot := point([r[0], (r[1] + r[3]) * 0.5] if along_x else [(r[0] + r[2]) * 0.5, r[1]]) + Vector3(-0.24 if along_x else 0.0, float(route.from_height_cm) / 100.0, 0.0 if along_x else -0.24)
		var head := point([r[2], (r[1] + r[3]) * 0.5] if along_x else [(r[0] + r[2]) * 0.5, r[3]]) + Vector3(0.24 if along_x else 0.0, float(route.get("to_height_cm", route.from_height_cm)) / 100.0, 0.0 if along_x else 0.24)
		return [foot, head]
	var height := Vector3(0, float(route.get("height_cm", route.get("from_height_cm", 0))) / 100.0, 0)
	var ends := OwnerMark.route_ends_of(route, _route_islands())
	return [ends[0] + height, ends[1] + height]

## What each control and crossing drew, by id: every node its build added under
## the terrain or a floor root (_model_from, _model_note), so a link plugs only into
## its own model (link_models). Kept for the terrain it was noted in, as instance
## ids: a node named by a variable the static fold reads stays whole there
## (kit/static_batch.gd), and these only need finding.
var _models: Dictionary = {}
var _models_terrain: Node3D

## Where every parent a build adds to stands now; pass it to _model_note once the
## control or crossing is built.
func _model_from() -> Dictionary:
	if _models_terrain != terrain:
		_models.clear()
		_models_terrain = terrain
	var counts := {}
	for parent: Node in [terrain] + _surface_nodes.values():
		if is_instance_valid(parent): counts[parent] = parent.get_child_count()
	return counts

## Notes the nodes added since `from` (_model_from) as the model of `id`.
func _model_note(id: String, from: Dictionary) -> void:
	var nodes: Array = _models.get(id, [])
	for parent: Node in from:
		if not is_instance_valid(parent): continue
		for index in range(int(from[parent]), parent.get_child_count()): nodes.append(parent.get_child(index).get_instance_id())
	_models[id] = nodes

## Each control's and crossing's own drawn model, for the link sockets
## (kit/control_links.gd): {id: {"nodes": the roots it drew, "moving": those
## parts of it the static fold keeps whole (they move, show or hide), "pull": the
## part a line leaves (a winch's coil, a rope wheel) or null, "coil": the rope lying on
## it (kit/pieces/piece.gd pull_coil), "line": what that part winds, "rope" or "chain"}}.
func link_models() -> Dictionary:
	var found := {}
	var keep: Array = _static_keep().filter(func(node: Variant) -> bool: return is_instance_valid(node) and node is Node3D)
	var noted := {}
	for id: String in _models: noted[id] = (_models[id] as Array).map(func(at: int) -> Variant: return instance_from_id(at))
	var built := _piece_models()
	for id: String in built: noted[id] = (noted.get(id, []) as Array) + (built[id] as Array)
	var anchored := crossing_anchors.models()
	for id: String in anchored: noted[id] = (noted.get(id, []) as Array) + (anchored[id] as Array)
	for id: String in noted:
		# A pop-up over a control is no part of its model.
		var nodes: Array = (noted[id] as Array).filter(func(node: Variant) -> bool: return is_instance_valid(node) and node is Node3D and not str(node.name).begins_with("LabelBubble"))
		var moving: Array = keep.filter(func(part: Node3D) -> bool: return nodes.any(func(node: Node3D) -> bool: return node == part or node.is_ancestor_of(part) or part.is_ancestor_of(node)))
		var piece: Variant = _pull_piece(id)
		found[id] = {"nodes": nodes, "moving": moving, "pull": piece.pull_part() if piece != null else null, "coil": piece.pull_coil() if piece != null else {}, "line": piece.pull_line() if piece != null else "rope"}
	return found

## The models a world's piece kits draw whole, by id (a lift's or raft's stops).
func _piece_models() -> Dictionary:
	return {}

## The piece of control `id` whose pull part a line leaves (kit/pieces/piece.gd
## pull_part, pull_line), or null.
func _pull_piece(id: String) -> Variant:
	return pad_pieces.get(id)

## The pad pieces by id (_build_pad), for present() to light.
var pad_pieces: Dictionary = {}
## The crossing pieces by id (_build_crossings), for present() to open.
var crossing_pieces: Dictionary = {}
## The decks of rope bridges a screen lays over this world (Home's, keepsakes/home_bridges.gd): their planks
## and ropes move as a bridge pulls taut, so the fold never takes them.
var pulled_decks: Array[Node3D] = []
## The approach plate and winch a screen lays at those bridges (Home's), by bridge id ({"plate", "winch"}): the plate sinks underfoot and the drums turn as the bridge pulls, so the fold never takes them.
var bridge_cranks: Dictionary = {}
## Every goal piece the shown stage draws (_build_goal), by goal id: a world
## draws each of its goals through the goal kit, never a look of its own.
var goal_pieces: Dictionary = {}

## What every island world builds from its definition and dressing alone: the
## chapter's dressing, its floors (_build_floors), its pads (_build_pads), its
## scenery (_build_dressing) and its crossings (_build_crossings). A staged
## build gets the frame back between pieces. Await it.
func _build_island_ground(definition: Dictionary) -> void:
	_load_dressing()
	await _build_floors(definition.get("islands", []))
	await _build_pads(_layout_pads())
	await _build_dressing()
	await _build_crossings(definition.get("bridges", []))

## The planks of a crossing's deck, and the colours of its planks and posts.
const DECK_PLANK := Color("c4b090")
const DECK_POST := Color("8b7964")
const DECK_PLANKS := 7

## Each crossing of the definition as a plank deck pulled taut as it opens
## (kit/pieces/taut_bridge.gd), slack until present() opens it
## (crossing_pieces); its sounds come from its root, which that also holds, so
## the static fold batches the planks under it.
func _build_crossings(bridges: Array) -> void:
	crossing_pieces.clear()
	for bridge: Dictionary in bridges:
		var rect: Array = drawn_rect(bridge)
		var width := float(rect[2] - rect[0]) / 100.0
		var depth := float(rect[3] - rect[1]) / 100.0
		var ends := OwnerMark.route_ends_of(bridge, _route_islands())
		var across_x := absf(ends[1].x - ends[0].x) >= absf(ends[1].z - ends[0].z)
		var deck := Node3D.new()
		deck.name = str(bridge.id)
		deck.position = Vector3(float(rect[0] + rect[2]) / 200.0, float(bridge.get("height_cm", 0)) / 100.0, float(rect[1] + rect[3]) / 200.0)
		terrain.add_child(deck)
		var length := width if across_x else depth
		var lane := depth if across_x else width
		for index in range(DECK_PLANKS):
			var along := -length / 2.0 + (float(index) + 0.5) * length / DECK_PLANKS
			var plank := box(Vector3(length / DECK_PLANKS - 0.012, 0.10, lane) if across_x else Vector3(lane, 0.10, length / DECK_PLANKS - 0.012), DECK_PLANK, Vector3(along, -0.06, 0) if across_x else Vector3(0, -0.06, along), deck)
			for side in [-1, 1]:
				cylinder(0.035, 0.3, DECK_POST, Vector3(0, 0.19, side * (lane / 2.0 - 0.06)) if across_x else Vector3(side * (lane / 2.0 - 0.06), 0.19, 0), plank)
		var piece: RefCounted = TautBridge.build(deck, across_x, -length / 2.0, length / 2.0)
		crossing_pieces[str(bridge.id)] = piece
		mark_sound("bridge:%s" % bridge.id, piece.root)
		await _build_step()

## Opens each crossing the snapshot's bridges hold open. One that starts to
## rise or sink is a "crossing" big change (kit/big_change.gd), off unless a
## chapter turns it on.
func _present_crossings(bridges: Dictionary, immediate: bool) -> void:
	for id: String in crossing_pieces: _open_crossing(id, bool(bridges.get(id, false)), immediate)

## Opens or shuts crossing `id`'s piece (_present_crossings, and a world that
## reads its own cause for some crossings).
func _open_crossing(id: String, open: bool, immediate: bool) -> void:
	if not immediate and open != crossing_pieces[id].is_open(): note_big_change("crossing", TautBridge.SECONDS, id, 1 if open else -1, "", absf(crossing_pieces[id].span().y - crossing_pieces[id].span().x), crossing_pieces[id].ends())
	crossing_pieces[id].reduced_motion = reduced_motion
	crossing_pieces[id].set_open(open, immediate)

## Each floor in the dressing's ground style (kit/surfaces.gd), else as this
## world's plain floor (_plain_floor), under its floor root (_floor_root),
## which is kept as its surface when it is not the terrain itself: dressing
## props and pieces on that floor go under it.
func _build_floors(islands: Array) -> void:
	for index in range(islands.size()):
		var island: Dictionary = islands[index]
		var root := _floor_root(island)
		var shared := terrain
		terrain = root
		if not _dressed_ground(island, root): _plain_floor(island, index)
		terrain = shared
		if root != terrain: _surface_nodes[str(island.id)] = root
		await _build_step()

## Builds `island` in the dressing's ground style under `parent`, to its drawn
## rectangle (drawn_rect); false, with nothing built, when the dressing gives
## it none.
func _dressed_ground(island: Dictionary, parent: Node3D) -> bool:
	var style := _ground_style(str(island.id))
	if style.is_empty(): return false
	var notches: Array = []
	for crossing: Dictionary in current_level.get("bridges", []):
		for landing: Dictionary in _landings(crossing):
			if landing.island != str(island.id): continue
			notches.append(landing.rect)
			_landed["%s:%d" % [crossing.id, int(landing.end)]] = true
	Surfaces.build(island, style, parent, true, drawn_pieces(island), notches, _floor_neighbours(island))
	return true

## The rects (cm) of the crossings and other floors that meet `island` or stand close by it, for a soft lip to keep clear of.
func _floor_neighbours(island: Dictionary) -> Array:
	var mine: Array = island.rect_cm
	var found: Array = []
	for kind: String in ["islands", "bridges", "stairs"]:
		for other: Dictionary in current_level.get(kind, []):
			var r: Variant = other.get("rect_cm")
			if not r is Array or str(other.get("id", "")) == str(island.id): continue
			if r[0] < mine[2] + 60 and r[2] > mine[0] - 60 and r[1] < mine[3] + 60 and r[3] > mine[1] - 60: found.append(r)
	return found

## The ends of crossings whose deck lands in a notch cut into the floor it
## meets ("<crossing id>:<end>", set as the floor is built, _dressed_ground),
## so a deck is laid into a notch only where one was cut.
var _landed: Dictionary = {}

## Where crossing `crossing`'s deck may land in a notch of the floor it meets
## (WalkReach landings). None by default: a world whose crossings hang slack
## between their banks names them.
func _landings(_crossing: Dictionary) -> Array:
	return []

## The rectangle (cm) a walkable surface of the shown plan is drawn to: past
## its walkable edge by what the drawn pip reaches over it (kit/walk_reach.gd).
## A floor cut round a hole names its own shape ("drawn_shape").
func drawn_rect(surface: Dictionary) -> Array:
	if surface.has("drawn_shape"):
		var shape: Array = surface.drawn_shape
		var found: Array = shape[0].duplicate()
		for piece: Array in shape: found = [mini(found[0], piece[0]), mini(found[1], piece[1]), maxi(found[2], piece[2]), maxi(found[3], piece[3])]
		return found
	return WalkReach.rect(current_level, surface, _plan_stones())

## Where a wall that holds water stands round a crossing of the shown plan
## (WalkReach wall_rect).
func wall_rect(surface: Dictionary) -> Array:
	return WalkReach.wall_rect(current_level, surface, _plan_stones())

## The rectangles (cm) a floor of the shown plan is drawn as: its drawn
## rectangle cut round the neighbours that meet it (kit/walk_reach.gd).
func drawn_pieces(surface: Dictionary) -> Array:
	if surface.has("drawn_shape"): return surface.drawn_shape.duplicate(true)
	return WalkReach.pieces(current_level, surface, _plan_stones())

## The stretch (cm along its run) of a crossing of the shown plan that no
## floor reaches over: where its deck is laid (WalkReach open_span).
func open_span(crossing: Dictionary) -> Array:
	return WalkReach.open_span(current_level, crossing, _plan_stones())

## The crossings of the shown plan laid as stepping stones (no floor reaches
## over their ends: WalkReach "open"); a world that lays stones names them.
func _stepping_stones() -> Array:
	return []

## _stepping_stones() of the shown plan, worked out once per plan: a build
## asks for its floors' drawn shapes thousands of times. [plan, stones].
var _stones_memo: Array = []

func _plan_stones() -> Array:
	if _stones_memo.is_empty() or not is_same(_stones_memo[0], current_level): _stones_memo = [current_level, _stepping_stones()]
	return _stones_memo[1]

## Where a floor is built: a root named for it at its height.
func _floor_root(island: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = str(island.id)
	root.position.y = float(island.get("height_cm", 0)) / 100.0
	terrain.add_child(root)
	return root

## A floor with no ground style: the floating island shell and its scenery,
## each island varied by its place in the list (built in `terrain`, here the
## floor's root).
func _plain_floor(island: Dictionary, index: int) -> void:
	var rect := drawn_rect(island)
	_make_island(float(rect[0] + rect[2]) / 200.0, float(rect[1] + rect[3]) / 200.0,
		float(rect[2] - rect[0]) / 100.0, float(rect[3] - rect[1]) / 100.0, _plain_floor_colour(), index + 1)

## The grass of a plain floor.
func _plain_floor_colour() -> Color:
	return Color("a4c9aa")

## The pads as this world's family lays them out (services/level_layout.gd),
## each with its floor and the pip whose part it is.
func _layout_pads() -> Array:
	var stages := LevelLayout.stage_ids(current_level)
	if stages.is_empty(): return []
	return LevelLayout.for_key(_chapter_key(), str(stages[0]), current_level).get("pressure_pads", [])

func _build_pads(pads: Array) -> void:
	for pad: Dictionary in pads:
		var from := _model_from()
		pad_pieces[str(pad.id)] = _build_pad(pad, _floor_point(pad.position_cm, str(pad.get("surface_id", ""))))
		mark_sound("pad:%s" % pad.id, pad_pieces[str(pad.id)].rim)
		_model_note(str(pad.id), from)
	# A pad a pip throws from carries the throw icon (kit/throw_mark.gd).
	for spot: Dictionary in _throw_pads():
		if pad_pieces.has(spot.pad): ThrowMark.on_pad(pad_pieces[spot.pad], spot.to, str(spot.pad))
	await _build_step()

## The pads a pip throws from in this family, each with where its throw lands:
## [{pad (its id), to (terrain space, m)}]. None by default.
func _throw_pads() -> Array:
	return []

## A pad in its style (piece_styles.gd "pad", kit/pieces/pad.gd) in its pip's colour.
func _build_pad(pad: Dictionary, at: Vector3) -> Variant:
	return PadKit.build(_piece_style("pad", str(pad.id)), at, float(pad.radius_cm) / 100.0, terrain, {"owner": str(pad.get("owner_slot", "")), "id": str(pad.id)})

## Goal `id` in its style (piece_styles.gd "goal", kit/pieces/goal.gd) at
## `at` (terrain space, on its floor), `radius_m` across.
func _build_goal(id: String, at: Vector3, radius_m: float) -> RefCounted:
	var piece: RefCounted = GoalPiece.build(_piece_style("goal", id), at, radius_m, terrain, str(ChapterIndex.data(_chapter_key()).get("goal_sides", {}).get(id, "")))
	goal_pieces[id] = piece
	# Only a noise is heard from its goal. A marked root is held out of the scenery fold.
	if GoalPiece.GoalStyles.ROWS.get(piece.style, {}).has("cue"): mark_sound("goal:%s" % id, piece.root)
	return piece

## Each goal's plate from the snapshot `state` (kit/pieces/goal.gd present):
## the halves its pips stand on, its tokens, what is still missing.
func _present_goal_pips(state: Dictionary, immediate: bool) -> void:
	for piece: RefCounted in goal_pieces.values(): piece.present(state, immediate, reduced_motion)

## A piece's style here (content/dressing/piece_styles.gd); a world with its
## own descriptor pins asks with them.
func _piece_style(slot: String, id: String) -> String:
	return PieceStyles.style(slot, id, ChapterIndex.data(_chapter_key()), dressing)

## A piece's style, for what reads it beside the world (control_feels.gd).
func piece_style(slot: String, id: String) -> String:
	return _piece_style(slot, id)

## Each pad and each goal's two halves: {id, at (its floor point, terrain
## space, m), radius (m), held (as shown), and for a goal's half its half
## extents "half"}, for the control haptics (control_feels.gd).
func pad_spots() -> Array:
	var spots: Array = []
	for id: Variant in pad_pieces:
		var piece: RefCounted = pad_pieces[id]
		spots.append({"id": str(id), "at": piece.at, "radius": piece.radius, "held": piece.held()})
	for piece: RefCounted in goal_pieces.values(): spots.append_array(piece.pad_spots())
	return spots

## A placed thing's spot on its floor (its walking height), in metres.
func _at(value: Dictionary) -> Vector3:
	return _floor_point(value.position_cm, str(value.get("surface_id", "")))

## A spot on a floor of the level (its walking height), in metres.
func _floor_point(position_cm: Array, surface: String) -> Vector3:
	for island: Dictionary in current_level.get("islands", []):
		if island.id == surface:
			return Vector3(float(position_cm[0]) / 100.0, float(island.get("height_cm", 0)) / 100.0, float(position_cm[1]) / 100.0)
	return point(position_cm)

# --- Dressing: one host for every world (content/dressing) ---

## The registry key this world's dressing is filed under; "" has none.
func _chapter_key() -> String:
	return ""

## Reads the chapter's dressing and its light; call at the start of a build.
func _load_dressing() -> void:
	dressing = DressingCatalog.for_key(_chapter_key())
	if dressing.has("look"): relight(str(dressing.look))
	_surface_nodes.clear()
	_fireflies.clear()
	_firefly_rests.clear()
	_bobbing.clear()
	_stand_ins.clear()
	talkers.clear()
	_dressed_talkers = false
	_dress_far_sky()
	pip_life.forget()

func _dressing_stage_id() -> String:
	return str(current_level.get("stage_id", ""))

## Height of a surface whose props have no surface root of their own.
func _surface_base(_surface_id: String) -> float:
	return 0.0

## The ground style for an island from the dressing; "" keeps the plain shore.
func _ground_style(island_id: String) -> String:
	var ground: Dictionary = dressing.get("ground", {})
	var style := str(ground.get(island_id, ground.get("*", "")))
	return style if Surfaces.has_style(style) else ""

## Where see-through light on the ground draws in this world: its look's "glow_order" (under a
## fog cover), or null where the look says nothing.
func _glow_order() -> Variant:
	return Look.preset(str(dressing.get("look", ""))).get("glow_order")

## Stands the dressing's characters: "talkers" (content/dressing/catalog.gd).
func _stand_talkers() -> void:
	_dressed_talkers = true
	for id: String in talkers.keys(): _seat(id, {})
	_moves_on.clear()
	var cast: Dictionary = dressing.get("talkers", {}).merged(talk_cast)
	for id: String in cast:
		var here: Variant = Seats.here(cast[id], _dressing_stage_id())
		if here is Array: _moves_on[id] = here
		_seat(id, Seats.pick(here, {}, talks_ahead, _talks_had))
	_seat_state = {}

## The spots of the characters who stand elsewhere as the level goes on (content/story/seats.gd), by id.
var _moves_on := {}
## The state they were last seated for.
var _seat_state := {}
const Seats = preload("res://content/story/seats.gd")

## Everyone with more than one spot stands where `state` has them. `immediate`: there is nothing to see of how they came to.
func _reseat(state: Dictionary, immediate: bool = true) -> void:
	_seat_state = state
	for id: String in _moves_on:
		var spot := Seats.pick(_moves_on[id], state, talks_ahead, _talks_had)
		var stands: Node3D = talkers.get(id)
		if spot.is_empty() if stands == null else is_same(spot, stands.get_meta(&"spot")): continue
		if stands != null and Seats.same_place(spot, stands.get_meta(&"spot")):
			var gave: bool = stands.show_parts(spot.get("parts", {}))
			if immediate: stands.end_action()
			elif gave and spot.has("gives") and not reduced_motion: stands.do_action({"clip": str(spot.gives)}, Vector3.INF, Callable(), false)
			stands.set_meta(&"spot", spot)
		else: _seat(id, spot)

## Whether carried item `id` is inside something a character holds (its spot's "wraps").
func _wrapped(id: String) -> bool:
	for talker: Node3D in talkers.values():
		var wraps: Dictionary = talker.get_meta(&"spot", {}).get("wraps", {})
		if str(wraps.get("item", "")) == id and talker.shows(str(wraps.part)): return true
	return false

## Stands character `id` at `spot` in place of where it stood; {}: nowhere.
func _seat(id: String, spot: Dictionary) -> void:
	if talkers.has(id):
		sound_places = sound_places.filter(func(place: Dictionary) -> bool: return not is_same(place.get("by"), talkers[id]))
		talkers[id].hide()
		talkers[id].queue_free()
		talkers.erase(id)
	# One gone and one come is as many as before: the shadows would keep the old one's.
	ContactShadows.touch()
	if spot.is_empty() or not ResourceLoader.exists(Talker.path(id)): return
	var surface := str(spot.get("surface", ""))
	var talker := Talker.new()
	(_surface_nodes.get(surface, terrain) as Node3D).add_child(talker)
	talker.position = Vector3(float(spot.at[0]) / 100.0, (0.0 if _surface_nodes.has(surface) else _surface_base(surface)) + float(spot.get("y", 0)) / 100.0, float(spot.at[1]) / 100.0)
	talker.setup(id, deg_to_rad(float(spot.get("yaw", 0))))
	talker.set_meta(&"spot", spot)
	for thing: String in spot.get("carries", {}): _hand(talker, thing, spot.carries[thing])
	talker.show_parts(spot.get("parts", {}))
	talkers[id] = talker
	if spot.has("does"): talker.rest(str(spot.does), spot.has("sound"))
	if spot.has("sound"): _add_sound_place({"sound": str(spot.sound), "at": (talker.get_parent() as Node3D).position + talker.position, "stages": [], "by": talker})

## Gives `talker` the thing called `thing`, built of kit/props.gd rows: a part of it like its model's own (show_parts()), and
## no prop of the stage's dressing. A part its model already calls that gives way to it: the thing is where that part was.
func _hand(talker: Node3D, thing: String, rows: Array) -> void:
	var node := Node3D.new()
	var own := talker.find_child(thing, true, false) as Node3D
	if own != null:
		own.name = thing + "Own"
		own.hide()
		# At its size in the level, whatever units the model is made in.
		node.transform = own.transform.scaled_local(Vector3.ONE / LazyScripts.fetch("res://presentation/kit/wear_fit.gd").relative(talker, own).basis.get_scale())
	node.name = thing
	(talker if own == null else own.get_parent()).add_child(node)
	for row: Dictionary in rows: Props.build(row, node, 0.0, true).remove_meta("dressing_kind")

## Props from the dressing data: visual only, never collision or state. A
## staged build gets the frame back between props. Await it.
func _build_dressing() -> void:
	var specs := Props.expand(DressingCatalog.stage_props(dressing, _dressing_stage_id()))
	var lit := bool(dressing.get("lit", true))
	var glow_order: Variant = _glow_order()
	var anchors: Array[Vector3] = []
	for spec: Dictionary in specs:
		await _build_step()
		if glow_order != null:
			spec = spec.duplicate()
			spec["glow_order"] = glow_order
		if not GraphicsPolicy.detail_dressing(_motion_quality) and bool(spec.get("detail", false)): continue
		if _takes_prop(spec): continue
		var surface := str(spec.get("surface", ""))
		var parent: Node3D = _surface_nodes.get(surface, terrain)
		var base := 0.0 if _surface_nodes.has(surface) else _surface_base(surface)
		var prop := Props.build(spec, parent, base, lit)
		if prop == null: continue
		prop.set_meta("dressing", true)
		if str(spec.kind) in FIREFLY_HAUNTS:
			anchors.append(parent.position + prop.position)
		_dressed_prop(prop)
		place_sound(spec, parent.position + prop.position)
	_stand_talkers()
	_unseated = dressing.get("riders", {})
	_seat_riders()
	# The dressing's "firefly_air": [{surface, at [x, z] cm, y cm}]: lamp-high lights hung over the play floors.
	var air: Array[Vector3] = []
	var spreads: Array[float] = []
	for spot: Dictionary in dressing.get("firefly_air", []):
		var surface := str(spot.get("surface", ""))
		var parent: Node3D = _surface_nodes.get(surface, terrain)
		air.append(parent.position + Vector3(float(spot.at[0]), float(spot.get("y", 120)), float(spot.at[1])) / 100.0)
		spreads.append(float(spot.get("spread", 1.0)))
	_build_fireflies(int(dressing.get("fireflies", 0)), anchors, air, spreads)

## The dressing's "riders" {id: {"on": a part's name or its sound mark (mark_sound()), "spec": a prop, "at": [x, y, z] m from its origin}}: somebody small who
## sits on a part of the level and goes wherever it goes; a print of ink is stamped onto it (kit/ink_circle.gd). A part built after the dressing (a pad's own model, the
## well's bucket) takes its rider at the first state shown.
var _unseated: Dictionary = {}

func _seat_riders() -> void:
	var rows := _unseated
	_unseated = {}
	for id: String in rows:
		var row: Dictionary = rows[id]
		var on: Variant = sound_anchors.get(str(row.on), find_child(str(row.on), true, false))
		if not is_instance_valid(on):
			_unseated[id] = row
			continue
		for old: Node in on.find_children("*", "Node3D", true, false):
			if is_instance_valid(old) and old.get_meta(&"rider", "") == id: old.free()
		var rider := Props.build(row.spec, on, 0.0, bool(dressing.get("lit", true)))
		rider.position += Vector3(float(row.at[0]), float(row.at[1]), float(row.at[2]))
		rider.set_meta(&"rider", id)
		pip_life.enliven(rider)
		if str(row.spec.kind) in Props.InkCircle.PRINTS: Props.InkCircle.stamp(rider, on)

## A firefly is a tiny four-sided bead (8 triangles; the shared sphere has 288, and 44 of them were a fifth of a frame's triangles).
static func _firefly_mesh() -> SphereMesh:
	var bead := SphereMesh.new()
	bead.radius = 0.028
	bead.height = 0.056
	bead.radial_segments = 4
	bead.rings = 2
	return bead

## Small warm lights drifting near the planting. GraphicsPolicy.fireflies hides
## them on Low.
func _build_fireflies(count: int, anchors: Array[Vector3], air: Array[Vector3] = [], spreads: Array[float] = []) -> void:
	if count <= 0 or (anchors.is_empty() and air.is_empty()): return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = _firefly_mesh()
	multi.instance_count = count
	var flies := MultiMeshInstance3D.new()
	flies.name = "Fireflies"
	flies.multimesh = multi
	flies.material_override = Primitives.shared_material(FIREFLY, 0.9, FIREFLY, 2.2)
	flies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flies.visible = _fireflies_shown()
	terrain.add_child(flies)
	# The first lights hang over the play floors at lamp height, each in a soft round glow (one more draw
	# call, always facing the camera); the rest drift near the planting.
	var hung := mini(count, air.size() * AIR_FLIES) if not air.is_empty() else 0
	var halo_multi := MultiMesh.new()
	halo_multi.transform_format = MultiMesh.TRANSFORM_3D
	halo_multi.mesh = _firefly_glow_mesh()
	halo_multi.instance_count = hung
	var halo := MultiMeshInstance3D.new()
	halo.name = "FireflyGlow"
	halo.multimesh = halo_multi
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.visible = flies.visible
	if hung > 0: terrain.add_child(halo)
	for index in range(count):
		var at: Vector3
		if index < hung or anchors.is_empty():
			var spread := spreads[index % air.size()] if index % air.size() < spreads.size() else 1.0
			at = air[index % air.size()] + Vector3(sin(index * 2.3) * 0.9 * spread, 0.18 * float(index % 3), cos(index * 1.7) * 0.7 * spread)
		else:
			var anchor: Vector3 = anchors[(index * 7) % anchors.size()]
			at = anchor + Vector3(sin(index * 2.3) * 0.5, 0.45 + 0.25 * float(index % 3), cos(index * 1.7) * 0.35)
		_firefly_rests.append(at)
		multi.set_instance_transform(index, Transform3D(Basis.IDENTITY, at))
		if index < hung: halo_multi.set_instance_transform(index, Transform3D(Basis.IDENTITY, at))
	_fireflies.append(flies)
	if hung > 0: _fireflies.append(halo)
	else: halo.free()

## How many lamp-high lights hang over each "firefly_air" spot.
const AIR_FLIES := 3
static var _glow_mesh: QuadMesh = null

## The glow's quad: a soft warm disc (a radial gradient), added to what it
## lies over, never lit, shared by every world.
static func _firefly_glow_mesh() -> QuadMesh:
	if _glow_mesh != null: return _glow_mesh
	var fade := Gradient.new()
	fade.set_color(0, Color(FIREFLY, 0.55))
	fade.set_color(1, Color(FIREFLY, 0.0))
	var disc := GradientTexture2D.new()
	disc.gradient = fade
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	disc.width = 64
	disc.height = 64
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.albedo_texture = disc
	material.disable_receive_shadows = true
	_glow_mesh = QuadMesh.new()
	_glow_mesh.size = Vector2(0.36, 0.36)
	_glow_mesh.material = material
	return _glow_mesh

## Moves the space backdrop on by delta seconds of the world's time (none
## under Reduce motion) and shifts it with the camera on screen. An ending
## (ending_player.gd) calls it while the world's own frame is paused.
func advance_backdrop(delta: float) -> void:
	if not reduced_motion: _backdrop_clock += delta
	var definition: Variant = get("chapter_definition")
	if _backdrop_from.size() != 3 or _backdrop_from[0] != home_presentation_owner or not is_same(_backdrop_from[1], current_level) or not is_same(_backdrop_from[2], definition):
		_backdrop_from = [home_presentation_owner, current_level, definition]
		SpaceBackdrop.set_layout(environment, backdrop_layout_key())
	SpaceBackdrop.advance(environment, _backdrop_clock, camera, get_viewport() if is_inside_tree() else null, reduced_motion)
	if far_sky != null:
		var shown := get_viewport().get_camera_3d() if is_inside_tree() else null
		far_sky.advance(_backdrop_clock, shown if is_instance_valid(shown) else camera)

## Which far islands and wisps this world shows (SpaceBackdrop.layout_seed):
## Home's own while Home holds the world, else the chapter's, the same on every
## visit.
func backdrop_layout_key() -> String:
	var key := _chapter_key()
	return SpaceBackdrop.HOME if home_presentation_owner != 0 or key.is_empty() else key

## A scene's close shot leaves the fireflies out: that near, one is a white block across a face.
func set_close_up(on: bool) -> void:
	if on == _close_up: return
	_close_up = on
	_show_fireflies()

func _fireflies_shown() -> bool:
	return not _close_up and GraphicsPolicy.fireflies(_motion_quality)

func _show_fireflies() -> void:
	for fly: GeometryInstance3D in _fireflies:
		if is_instance_valid(fly): fly.visible = _fireflies_shown()

func _advance_fireflies() -> void:
	if reduced_motion: return
	for index in range(_bobbing.size()):
		var prop := _bobbing[index]
		if not is_instance_valid(prop): continue
		var heave := Floats.heave("rowboat", time, float(prop.get_meta("phase")))
		prop.position.y = float(prop.get_meta("rest_y")) + heave
		var foam: RefCounted = prop.get_meta("foam")
		foam.set_clock(time)
		foam.ride(float(Floats.kind("rowboat").draft) - heave)
	if _fireflies.is_empty() or not is_instance_valid(_fireflies[0]): return
	var multi: MultiMesh = (_fireflies[0] as MultiMeshInstance3D).multimesh
	var glow: MultiMesh = (_fireflies[1] as MultiMeshInstance3D).multimesh if _fireflies.size() > 1 and is_instance_valid(_fireflies[1]) else null
	for index in range(_firefly_rests.size()):
		var phase := time * 0.7 + float(index) * 1.9
		var moved := Transform3D(Basis.IDENTITY, _firefly_rests[index] + Vector3(sin(phase) * 0.18, sin(phase * 1.3) * 0.08, cos(phase * 0.8) * 0.12))
		multi.set_instance_transform(index, moved)
		if glow != null and index < glow.instance_count: glow.set_instance_transform(index, moved)

## Where the dressing prop whose "anchor" is `anchor_name` stands (its foot,
## in the world's space): an ending scene's origin (services/ending_scene.gd).
## null when the shown stage's dressing names none.
func ending_anchor(anchor_name: String) -> Variant:
	for spec: Dictionary in DressingCatalog.stage_props(dressing, _dressing_stage_id()):
		if str(spec.get("anchor", "")) != anchor_name or not spec.has("at"): continue
		var surface := str(spec.get("surface", ""))
		var base := (_surface_nodes[surface] as Node3D).position.y if _surface_nodes.has(surface) else _surface_base(surface)
		var at := Vector3(float(spec.at[0]) / 100.0, base + float(spec.get("y", 0)) / 100.0, float(spec.at[1]) / 100.0)
		return to_local(terrain.to_global(at))
	return null

## A built dressing prop, for a world that wakes a part of it later.
func _dressed_prop(prop: Node3D) -> void:
	if prop.has_meta("bob"):
		prop.set_meta("rest_y", prop.position.y)
		prop.set_meta("phase", float(prop.position.x) * 0.9)
		prop.set_meta("foam", WaterlineFoam.rowboat(prop))
		_bobbing.append(prop)
	pip_life.dressed(prop)
	if prop.get_meta("dressing_spec", {}).has("stands_for"): _stand_ins.append(prop)

## Whether this world builds dressing prop `spec` its own way instead (a water
## world floats a boat that stands over water); false builds it as a prop.
func _takes_prop(_spec: Dictionary) -> bool:
	return false
