extends RefCounted
## The Wishing Well's own scenery and moving rig, used by its journey world
## (wishing_well_v2_world.gd). A garden below a stone cliff, an
## open-fronted well sunk into the cliff's east end, a rope-walk to a long
## winch wall, the bucket that lowers on its rope, the folding stairs and the
## rope bridge out of the well. Each world forwards its hooks here; everything is presentation,
## movement and gates come from the snapshot. Where things stand comes from the
## level (the cliff's west edge, the gardens, the tower's east end, the stairs),
## so a shorter level drops what lies off its floors.
const Props = preload("res://presentation/kit/props.gd")
const ContactShadows = preload("res://presentation/kit/contact_shadows.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const OwnerMark = preload("res://presentation/kit/owner_mark.gd")
const GraphicsPolicy = preload("res://services/graphics_policy.gd")
const Look = preload("res://presentation/kit/look.gd")
const WalkReach = preload("res://presentation/kit/walk_reach.gd")
const Deck = preload("res://presentation/kit/pieces/deck.gd")
const TautBridge = preload("res://presentation/kit/pieces/taut_bridge.gd")
const SocketKit = preload("res://presentation/kit/pieces/socket.gd")
const HopPath = preload("res://core/physical/hop_path.gd")
const ThrowMark = preload("res://presentation/kit/throw_mark.gd")
const Parts = preload("res://presentation/kit/pieces/parts.gd")
const WellDressing = preload("res://content/dressing/the_wishing_well_v2.gd")
const STONE := Color("9a8d76")
const STONE_DARK := Color("6d6656")
const STONE_LIGHT := Color("bcae90")
const SAND_TRIM := Color("d2c4a2")
const MOSS := Color("6f8d5a")
const LAMP := Color("ffd894")
const GRASS := Color("6f8b66")
const SOIL := Color("6b5240")
const TIMBER := Parts.TIMBER
const ROPE := Parts.ROPE_PALE
const GOLD := OwnerMark.GOLD
## The open shaft in the cliff top is the drop mouth plus two centimetres, so no
## spirit ever stands over open air. The shaft below is the whole well floor.
const NOTCH := [1130, -38, 1190, -16]
const SHAFT := [1120, -48, 1200, -16]
## The pads at the bottom of the well, one a stage: the bucket on its rope.
const BUCKET_PADS := ["bucket-rope", "still-holding"]
const FOLD_RATE := 2.4
## A folded stair hangs this far (m) off the cliff face, its steps clear of the rock.
const FOLD_OFF := 0.11
## How much of each folded tread's depth its dark front lip takes.
const FOLD_EDGE := 0.34
## How far (m) the lip sits inside each of its step's faces.
const FOLD_TUCK := 0.005
## Cliff face dressing keeps this far (m) from a stair's steps.
const STAIR_CLEAR := 0.05
## The held rope reads as a big wooden bucket the friend stands in: about the
## walkable well floor across, a low lip, an open front and a tall bail.
const BUCKET_RADIUS := 0.26
const BUCKET_LIP := 0.20
## The top of the bucket's floor disc, and the gold ring's reach in from its edge.
const BUCKET_FLOOR := 0.05
const BUCKET_RING := 0.07
## A throw ring stays this far (m) inside the bucket's staves.
const THROW_GAP := 0.06
const BAIL_TOP := 1.30
## The empty bucket hangs this far above the floor, just under its pulley, and
## lowers only while someone stands in it (the rope pad is held). The pad, the
## drop and every position stay the simulation's; only the drawing moves.
const BUCKET_RAISE := 0.90
## The way out of the well (its stair's id), the winch it works, the handle that fits it,
## and how many turns the drum makes as the way out winds in.
const WELL_ROUTE := "well-ladder"
const WINCH_SPOT := "winch"
## The way out's landing: this far (m) back under its foot, this far along the climb, this far past
## each side of the deck; and how far the front rim stops short of the shaft's east edge.
const LANDING_BACK := 0.10
const LANDING_LEN := 0.40
const LANDING_SIDE := 0.07
const LANDING_CLEAR := 0.04
## The way out's four posts stand this far (m) in from the deck's ends, on the deck, not past its ends
## where the well's rim and the tower's edge are.
const POSTS_IN := 0.32
const HANDLE_ITEM := "handle"
const WINCH_TURNS := 3.0
## About three quarters of a second from the top to the floor.
const BUCKET_RATE := 1.35
## A route the rope opens finishes unfolding by this share of the descent.
const ROUTE_LEAD := 0.6
const DRUM_RADIUS := 0.09
## A stage's bell, around its centre: its base, its frame and the floor its
## frame and bell hide from the camera behind them.
const BELL_SHADE := Rect2(-0.53, -1.6, 1.06, 1.94)
## Cliff face blocks and ivy stand this far (m) clear of a swing's crane.
const CRANE_CLEAR := 0.4
## Dressing on the cliff face sinks this far (m) into the rock, so its back never
## shows and never lies on the face (the rock's courses use the same idea).
const FACE_EMBED := 0.01
## Hanging ivy lies right on the face (its stems stand a hair off it themselves).
const IVY_OFF := 0.0
## Ivy keeps this far (m) from a window's centre: the frame's half width plus the ivy's.
const IVY_WINDOW_GAP := 0.56
## The world this draws into (an island world of the cooperative lineage).
var w: Node3D
var _bucket: Node3D
var _bucket_rest := Vector3.ZERO
var _bucket_pad := ""
## 0 hangs at the top, 1 rests on the floor.
var _bucket_shown := 0.0
var _bucket_down := false
var _bucket_fresh := true
var _bucket_rope: MeshInstance3D
var _bucket_rope_top := 0.0
var _windlass: Node3D
## Routes the held rope opens; their stairs settle with the bucket.
var _bucket_routes: Array[String] = []
var _folds: Dictionary = {}
## Each folding stair a "crank" pad lowers: {"bar" (the rope), "pad_piece" (its crank, whose drum it leaves), "local" (the eye, in the stair's space)}.
var _stair_ropes: Dictionary = {}
## The winch drum (found when first turned) and whether the handle is fitted in it.
var _drum: Node3D
var _winch_fitted := false
var _rope_rails: Dictionary = {}
## Where each folding stair's and the way out's mark wants to sit, by stair id.
var _stair_marks: Dictionary = {}
## The shown stage's goal (its bell).
var _shown_goal: Dictionary = {}

func _init(world: Node3D) -> void:
	w = world

## The rig's nodes that move, hide or are looked up later: each world names
## them in a script variable, so its scenery fold (kit/static_batch.gd, which
## reads a world's variables) keeps them as they are.
func held() -> Array:
	return [_bucket, _bucket_rope, _windlass, _folds, _stair_ropes, _rope_rails, _drum]

## Marks keep clear of the notch rim and its hatch, which lie at their height.
func keep_clear() -> void:
	w.owner_marks.keep_clear(Rect2(Vector2(NOTCH[0], NOTCH[1]) / 100.0, Vector2(NOTCH[2] - NOTCH[0], NOTCH[3] - NOTCH[1]) / 100.0))

## A folding stair's mark sits before its foot; the way out's past its foot.
func stair_mark(stair: Dictionary, fallback: Dictionary) -> Dictionary:
	return _stair_marks.get(stair.id, fallback)

## Low keeps the lanterns glowing but leaves out the light they cast.
func apply_graphics_quality(quality: String) -> void:
	for light: OmniLight3D in w.find_children("*", "OmniLight3D", true, false):
		if light.has_meta("lantern"): light.visible = GraphicsPolicy.lamp_pools(quality)

## Before the world builds a new stage: forget the last stage's rig.
func reset(stage: Dictionary) -> void:
	_shown_goal = stage.get("goal", {})
	_folds.clear()
	_stair_ropes.clear()
	_stair_marks.clear()
	_rope_rails.clear()
	_drum = null
	_winch_fitted = false
	_bucket = null
	_bucket_rope = null
	_windlass = null
	_bucket_pad = ""
	_bucket_routes.clear()
	_bucket_shown = 0.0
	_bucket_down = false
	_bucket_fresh = true

## After the world built the stage's floors and pieces: the well, the winch
## house and the cliff garden.
func build(stage: Dictionary) -> void:
	for gate: Dictionary in stage.get("gates", []):
		if not _bucket_pad.is_empty() and _bucket_pad in _gate_pads(gate): _bucket_routes.append(str(gate.route_id))
	w.terrain.name = "WishingWell"
	# The well's rig (bucket, rope, windlass and kerbs) is the pit pad's own model: it stands
	# at the foot of the rope-walk and the way out it holds, so no link is drawn to them.
	var rig: Dictionary = w._model_from()
	_build_well()
	if not _bucket_pad.is_empty(): w._model_note(_bucket_pad, rig)
	_build_winch_house()
	_tie_cranks(stage)
	await w._build_step()
	await _dress()

## Every folding stair whose gate waits on a "crank" pad: the crank's winch turns to face the
## stair's free end and one rope runs from its drum to a brass eye there. The eye rides on the
## stair, so the rope is taut while the stair hangs folded and slackens to a short run as it
## swings down onto the grass; whoever turns the crank is holding the stair's line.
func _tie_cranks(stage: Dictionary) -> void:
	for gate: Dictionary in stage.get("gates", []):
		var id := str(gate.route_id)
		if not _folds.has(id) or _stair_ropes.has(id): continue
		for pad_id: String in _gate_pads(gate):
			var pad: Variant = w.pad_pieces.get(pad_id)
			if pad == null or pad.style != "crank": continue
			var fold: Dictionary = _folds[id]
			var pivot: Node3D = fold.pivot
			# The eye sits on the end of the side bar nearer the crank.
			var free: Vector3 = (fold.free as Vector3) + Vector3(float(fold.half) * signf(pad.at.x - pivot.position.x), 0, 0)
			Parts.ball(pad.ROPE_EYE, Parts.BRASS, free, pivot)
			var bar: MeshInstance3D = pad.tie_rope(pivot.transform * free, w.terrain)
			bar.name = "CrankRope_" + id
			_stair_ropes[id] = {"bar": bar, "pad_piece": pad, "local": free, "pad": pad_id}
			break

## The [pad, stair] pairs a crank's own rope shows (the world's shown_links): no link is drawn for them.
func shown_links() -> Array:
	var found: Array = []
	for id: String in _stair_ropes: found.append([str(_stair_ropes[id].pad), id])
	return found

## The crank's rope from its drum to the stair's eye where the stair is now.
func _pose_rope(id: String) -> void:
	if not _stair_ropes.has(id): return
	var rope: Dictionary = _stair_ropes[id]
	rope.pad_piece.relay_rope(rope.bar, (_folds[id].pivot as Node3D).transform * (rope.local as Vector3))

## The pads a gate waits on: a cooperative gate's pad_id, or every pad in a
## journey gate's when.
static func _gate_pads(gate: Dictionary) -> Array:
	var found: Array = []
	if not str(gate.get("pad_id", "")).is_empty(): found.append(str(gate.pad_id))
	_when_pads(gate.get("when", {}), found)
	return found

static func _when_pads(when: Variant, found: Array) -> void:
	if not when is Dictionary: return
	if when.has("pad_id"): found.append(str(when.pad_id))
	for key: String in ["all", "any"]:
		for child: Variant in when.get(key, []): _when_pads(child, found)
	if when.has("not"): _when_pads(when["not"], found)

func has_completion_garden(stage_id: String) -> bool:
	return stage_id == "back-for-you"

func completion_garden_position(goal: Dictionary) -> Vector3:
	return w._at(goal) + Vector3(1.44, 0, -0.46)

## The camera frame from the world's: follows the active spirit across the
## level and lifts and pulls a little so the cliff top and the pit read together.
func camera_center(target: Vector3) -> Vector3:
	if not w._completion_view:
		var low := INF
		var high := -INF
		for island: Dictionary in w.chapter_definition.get("islands", []):
			low = minf(low, float(island.rect_cm[0]) / 100.0)
			high = maxf(high, float(island.rect_cm[2]) / 100.0)
		if is_finite(low) and is_finite(high):
			target.x = clampf(w.actors[w._active_player].position.x, low + 6.0, high - 6.0)
	# Lift and pull the frame a little so the cliff top and the pit read together.
	target.y = 0.45
	target.z = 0.25
	return target

## Builds the well's own floors; false for one the world's shore draws.
func shore(island: Dictionary) -> bool:
	match str(island.id):
		"cliff": _build_rock(island, NOTCH, SHAFT)
		"tower": _build_rock(island, [], [])
		"well-floor": _build_rock(island, [], [], STONE_DARK, STONE_DARK.darkened(0.1))
		_: return false
	return true

## The colour the world's own shore draws `island` in: a garden is grass.
func shore_color(island: Dictionary, color: Color) -> Color:
	return GRASS if _garden(island) else color

static func _garden(island: Dictionary) -> bool:
	return str(island.get("id", "")).begins_with("garden")

## A raised tier drawn as a solid stone block down past the garden, with the top
## slab and the body cut separately so the well can be an open-fronted shaft.
func _build_rock(island: Dictionary, top_hole: Array, body_hole: Array, top_color: Color = STONE_LIGHT, body_color: Color = STONE) -> void:
	var raised := Node3D.new()
	raised.name = "Rock_" + str(island.id)
	raised.position.y = float(island.get("height_cm", 0)) / 100.0
	w.terrain.add_child(raised)
	raised.set_meta("bounds", island.rect_cm.duplicate())
	if raised.position.y > 0.5: w._upper_islands.append(raised)
	var height := raised.position.y
	var drawn: Array = w.drawn_rect(island)
	var shape: Array = w.drawn_pieces(island)
	for piece: Array in _cut(shape, top_hole):
		_slab(piece, -0.20, -0.012, top_color, raised)
		# The lighter cap ends at the walking surface, so the pair tags and floor
		# lines lying just over it show; its sides never lie on the slab's
		# (coplanar faces flicker as the camera moves).
		_slab(piece, -0.012, 0.0, top_color.lightened(0.12), raised)
	ContactShadows.ground_cm(raised, _cut(shape, top_hole), 0.0, false)
	for piece: Array in _cut(shape, body_hole):
		_slab(piece, -height - 1.45, -0.20, body_color, raised)
	var r := drawn
	var front := float(r[3]) / 100.0
	# Weathered courses across the visible face; none cross the shaft.
	for course: float in [-0.45, -0.85, -1.25]:
		for piece: Array in _cut(shape, body_hole):
			if int(piece[3]) != int(r[3]): continue
			var width := float(piece[2] - piece[0]) / 100.0
			w.box(Vector3(width, 0.025, 0.012), STONE_DARK, Vector3(float(piece[0] + piece[2]) / 200.0, course, front + 0.004), raised)
	w._surface_built(island, raised)

## The z (m) of the front of the rock's drawn pieces of floor `id` at x (m): the
## face a prop standing at x meets.
func _rock_front(id: String, x: float) -> float:
	var front := -INF
	for island: Dictionary in w.chapter_definition.get("islands", []):
		if str(island.id) != id: continue
		for piece: Array in w.drawn_pieces(island):
			if float(piece[0]) / 100.0 <= x and x <= float(piece[2]) / 100.0: front = maxf(front, float(piece[3]) / 100.0)
	return front if is_finite(front) else _face_z(id)

## The z (m) of the rock's drawn front face for floor `id`, read from the same
## drawn rectangle `_build_rock` builds, so dressing never guesses where it is.
func _face_z(id: String) -> float:
	for island: Dictionary in w.chapter_definition.get("islands", []):
		if str(island.id) == id: return float(w.drawn_rect(island)[3]) / 100.0
	return 0.0

## Whether x (m) is too close to one of the level's window frames (the dressing's "frame" props).
static func _near_window(x: float) -> bool:
	for spec: Dictionary in WellDressing.DATA.props["*"]:
		if str(spec.kind) == "frame" and absf(float(spec.at[0]) / 100.0 - x) < IVY_WINDOW_GAP: return true
	return false

## The centre z (m) of a box `depth` deep that hangs on the face at `face`.
static func _on_face(face: float, depth: float) -> float:
	return face + depth * 0.5 - FACE_EMBED

## Every piece of `shape` less `hole`.
static func _cut(shape: Array, hole: Array) -> Array:
	var found: Array = []
	for piece: Array in shape: found.append_array(WalkReach.minus(piece, hole) if not hole.is_empty() else [piece])
	return found

func _slab(rect: Array, bottom: float, top: float, color: Color, parent: Node3D) -> MeshInstance3D:
	var size := Vector3(float(rect[2] - rect[0]) / 100.0, top - bottom, float(rect[3] - rect[1]) / 100.0)
	return w.box(size, color, Vector3(float(rect[0] + rect[2]) / 200.0, (top + bottom) * 0.5, float(rect[1] + rect[3]) / 200.0), parent)

func _build_well() -> void:
	var well := Node3D.new()
	well.name = "OpenWell"
	w.terrain.add_child(well)
	var left := float(SHAFT[0]) / 100.0
	var right := float(SHAFT[2]) / 100.0
	var front := 0.48
	# Low front rim and a west kerb; the east side is the way out's landing.
	# It stops short of the way out's foot, so that foot's posts stand clear of it.
	w.box(Vector3(right - left + 0.06 - LANDING_CLEAR, 0.22, 0.10), STONE_LIGHT, Vector3((left + right - LANDING_CLEAR) * 0.5, 0.11, front + 0.05), well)
	# The west kerb stops a centimetre short of the shaft, off the cliff's side there.
	# It starts at the rock's drawn front there, not inside the rock.
	var rock := _rock_front("cliff", left - 0.055)
	w.box(Vector3(0.09, 0.30, front - rock), STONE_LIGHT, Vector3(left - 0.055, 0.15, (front + rock) * 0.5), well)
	_build_landing(well)
	# The windlass straddles the open mouth; its rope drops straight to the bucket.
	var top: float = w._surface_height("cliff")
	var beam_z := -0.27
	for x: float in [left + 0.05, right - 0.05]:
		w.box(Vector3(0.08, 0.78, 0.08), TIMBER, Vector3(x, top + 0.39, beam_z), well)
	w._bar_between(Vector3(left - 0.04, top + 0.78, beam_z), Vector3(right + 0.04, top + 0.78, beam_z), 0.07, TIMBER, well)
	# The bucket fills the well's floor, so its rope's letter hangs on the windlass's post.
	w.hang_letters([{"ids": BUCKET_PADS, "node": w.terrain, "at": Vector3(right - 0.05, top, beam_z), "post": {"top": top + 0.78, "radius": 0.04}}])
	# The drum turns as rope pays out: dark bands and a crank show it.
	_windlass = Node3D.new()
	_windlass.name = "WindlassDrum"
	_windlass.position = Vector3((left + right) * 0.5, top + 0.66, beam_z)
	well.add_child(_windlass)
	var drum: MeshInstance3D = w.cylinder(DRUM_RADIUS, right - left - 0.18, ROPE.darkened(0.15), Vector3.ZERO, _windlass)
	drum.rotation.z = PI / 2.0
	for turn: float in [0.0, PI]:
		w.box(Vector3(right - left - 0.22, 0.03, 0.03), TIMBER.darkened(0.1), Vector3(0, cos(turn) * DRUM_RADIUS, sin(turn) * DRUM_RADIUS), _windlass)
	var axle: MeshInstance3D = w.cylinder(0.025, right - left + 0.22, TIMBER.darkened(0.2), Vector3.ZERO, _windlass)
	axle.rotation.z = PI / 2.0
	var crank_x := (right - left) * 0.5 + 0.10
	w.box(Vector3(0.04, 0.20, 0.04), TIMBER.darkened(0.2), Vector3(crank_x, 0.10, 0), _windlass)
	w._bar_between(Vector3(crank_x, 0.19, 0), Vector3(crank_x + 0.14, 0.19, 0), 0.03, TIMBER.lightened(0.1), _windlass)
	# A short jib carries a pulley out over the bucket, so its rope hangs plumb.
	var pad: Vector3 = _pit_pad()
	w._bar_between(Vector3(pad.x, top + 0.78, beam_z), Vector3(pad.x, top + 0.78, pad.z + 0.03), 0.06, TIMBER, well)
	var pulley: MeshInstance3D = w.ring(0.06, STONE_DARK.lightened(0.2), Vector3(pad.x, top + 0.70, pad.z - 0.06), well)
	pulley.rotation.z = PI / 2.0
	w._bar_between(Vector3(pad.x, top + 0.66 + DRUM_RADIUS, beam_z), Vector3(pad.x, top + 0.76, pad.z - 0.06), 0.024, ROPE, well)
	_bucket_rope_top = top + 0.70
	_bucket_rope = w.mesh_node(Primitives.box_mesh(Vector3(0.024, 1.0, 0.024)), ROPE, Vector3(pad.x, _bucket_rope_top, pad.z), well)
	_bucket_rope.name = "BucketRope"
	_place_bucket()
	ContactShadows.raised(_windlass)
	ContactShadows.raised(well)

## The way out's foot stands on a small stone landing flush with the well floor, at the
## deck's starting height and as wide as the deck, so its two near posts have ground
## under them rather than the well's rim.
func _build_landing(parent: Node3D) -> void:
	for stair: Dictionary in w.chapter_definition.get("stairs", []):
		if str(stair.id) != WELL_ROUTE: continue
		var r: Array = w.drawn_rect(stair)
		var x0 := float(r[0]) / 100.0 - LANDING_BACK
		var x1 := x0 + LANDING_BACK + LANDING_LEN
		# It starts where the well floor's drawn slab ends, so the two never overlap.
		for island: Dictionary in w.chapter_definition.get("islands", []):
			if str(island.id) == str(stair.from_surface): x0 = maxf(x0, float(w.drawn_rect(island)[2]) / 100.0)
		var z0 := float(r[1]) / 100.0 - LANDING_SIDE
		var z1 := float(r[3]) / 100.0 + LANDING_SIDE
		w.box(Vector3(x1 - x0, 0.20, z1 - z0), STONE_LIGHT, Vector3((x0 + x1) * 0.5, -0.12, (z0 + z1) * 0.5), parent)

## Whether `pad` is the rope at the bottom of the well, which this draws as the bucket.
static func is_bucket_pad(pad: Dictionary) -> bool:
	return str(pad.get("surface_id", "")) == "well-floor"

## The rope pad as the bucket the friend stands in.
func build_bucket(pad: Dictionary) -> void:
	# Visual only: the native pad keeps its 48 cm reach over the whole floor.
	var at: Vector3 = w._at(pad)
	var bucket := Node3D.new()
	bucket.name = "RopeBucket_" + str(pad.id)
	bucket.position = at
	w.terrain.add_child(bucket)
	_bucket = bucket
	w.mark_sound("motion:bucket", bucket)
	_bucket_rest = at
	_bucket_pad = str(pad.id)
	w.cylinder(BUCKET_RADIUS, BUCKET_FLOOR, TIMBER.darkened(0.15), Vector3(0, BUCKET_FLOOR * 0.5, 0), bucket)
	var outline: MeshInstance3D = w.ring(BUCKET_RADIUS - BUCKET_RING, GOLD, Vector3(0, 0.06, 0), bucket)
	w._physical_pads[pad.id] = outline
	# Open controls: a bucket either pip may hold carries no owner's mark.
	if pad.has("owner_slot"): w.owner_marks.mark(str(pad.owner_slot), &"bucket", str(pad.id), Vector3.ZERO, bucket)
	# Staves round the back and sides; the front stays open toward the camera.
	var count := 18
	for index in range(count):
		var angle := TAU * float(index) / float(count)
		var facing := Vector2(sin(angle), cos(angle))
		if facing.y > 0.55: continue
		var stave: MeshInstance3D = w.box(Vector3(0.26 * BUCKET_RADIUS, BUCKET_LIP, 0.035), TIMBER if index % 2 == 0 else TIMBER.lightened(0.08), Vector3(facing.x * BUCKET_RADIUS, BUCKET_LIP * 0.5, facing.y * BUCKET_RADIUS), bucket)
		stave.rotation.y = atan2(facing.x, facing.y)
	var hoop: MeshInstance3D = w.ring(BUCKET_RADIUS + 0.01, STONE_DARK, Vector3(0, BUCKET_LIP * 0.6, 0), bucket)
	hoop.scale = Vector3(1, 1.4, 1)
	# A tall bail arcs over whoever stands inside, up to the rope.
	var previous := Vector3(-BUCKET_RADIUS, BUCKET_LIP, 0)
	for step in range(1, 9):
		var t := float(step) / 8.0
		var point := Vector3(-cos(PI * t) * BUCKET_RADIUS, BUCKET_LIP + sin(PI * t) * (BAIL_TOP - BUCKET_LIP), 0)
		w._bar_between(previous, point, 0.022, STONE_DARK.lightened(0.2), bucket)
		previous = point

## The throw mark of a throw whose mark lies in the rope pad, on the bucket's
## floor (it rides the bucket up and down): the ring is as big as the bucket's
## floor holds round the mark, pointing at `toward`. False with no bucket.
func throw_mark(at: Vector3, toward: Vector3, radius: float, id: String) -> bool:
	if not is_instance_valid(_bucket): return false
	var local := at - _bucket_rest
	var fits := BUCKET_RADIUS - THROW_GAP - Vector2(local.x, local.z).length()
	var ring := clampf(fits, 0.08, radius)
	ThrowMark.mark(ring, Vector3(local.x, BUCKET_FLOOR, local.z), toward - _bucket_rest, _bucket, id)
	var icon := _bucket.find_child(ThrowMark.ICON + "_" + id, false, false) as Node3D
	if icon == null: return true
	# The bucket's own batch would take the icon in and lose it; it stays a mesh of its own.
	icon.set_meta("rides_bucket", true)
	return true

## Where the world draws a spirit standing that the chapter does not list:
## a rider stands in the bucket, on its floor plate. The dressing lint sweeps
## the spirit's ground shadow over it.
func spirit_supports() -> Array:
	if not is_instance_valid(_bucket): return []
	var at := _bucket.position
	return [{"rect": Rect2(at.x - BUCKET_RADIUS, at.z - BUCKET_RADIUS, BUCKET_RADIUS * 2.0, BUCKET_RADIUS * 2.0), "y": at.y, "name": "the bucket"}]

func _pit_pad() -> Vector3:
	for stage: Dictionary in w.chapter_definition.get("stages", []):
		for pad: Dictionary in stage.get("pressure_pads", []):
			if pad.surface_id == "well-floor": return w._at(pad)
	return Vector3(11.6, 0, 0)

## The level's floors this scenery fits, in cm: the cliff, the tower and every garden.
func _floor(id: String) -> Array:
	for island: Dictionary in w.chapter_definition.get("islands", []):
		if str(island.id) == id: return island.rect_cm
	return []

func _gardens() -> Array:
	return w.chapter_definition.get("islands", []).filter(func(island: Dictionary) -> bool: return _garden(island))

## Whether x (m) lies over a garden, at least `inset` (m) in from its ends.
func _over_garden(x: float, inset: float = 0.0) -> bool:
	for island: Dictionary in _gardens():
		if x >= float(island.rect_cm[0]) / 100.0 + inset and x <= float(island.rect_cm[2]) / 100.0 - inset: return true
	return false

## Each stair's middle along x (m), by id, from the level.
func _stair_x(id: String) -> float:
	for stair: Dictionary in w.chapter_definition.get("stairs", []):
		if str(stair.id) == id: return float(int(stair.rect_cm[0]) + int(stair.rect_cm[2])) / 200.0
	return INF

## Whether x (m) is clear of every swing's crane (core/physical/swings.gd).
func _clear_of_cranes(x: float) -> bool:
	for stage: Dictionary in w.chapter_definition.get("stages", []):
		for swing: Dictionary in stage.get("swings", []):
			if absf(x - float(swing.pivot_cm[0]) / 100.0) < CRANE_CLEAR: return false
	return true

func _build_winch_house() -> void:
	var tower: float = w._surface_height("tower")
	var house := Node3D.new()
	house.name = "WinchHouse"
	w.terrain.add_child(house)
	var at := Vector3(float(int(_floor("tower")[2]) - 30) / 100.0, tower, -1.62)
	w.box(Vector3(0.44, 0.9, 0.80), STONE_LIGHT, at + Vector3(0, 0.45, 0), house)
	var roof := PrismMesh.new()
	roof.size = Vector3(0.60, 0.34, 0.92)
	w.mesh_node(roof, TIMBER, at + Vector3(0, 1.07, 0), house)
	var wheel: MeshInstance3D = w.ring(0.36, TIMBER, at + Vector3(-0.26, 0.62, 0.30), house)
	wheel.rotation.z = PI / 2.0
	ContactShadows.raised(house)

## The x ranges (m) the folding stairs hang over, a little wider than their steps.
func _stair_spans() -> Array:
	var spans: Array = []
	for stair: Dictionary in w.chapter_definition.get("stairs", []):
		if stair.axis == "x": continue
		var r: Array = w.drawn_rect(stair)
		spans.append([float(r[0]) / 100.0 - STAIR_CLEAR, float(r[2]) / 100.0 + STAIR_CLEAR])
	return spans

## `from` to `to` (m) less every stair span: [[from, to], ...].
func _less_stairs(from: float, to: float) -> Array:
	var left: Array = [[from, to]]
	for span: Array in _stair_spans():
		var next: Array = []
		for part: Array in left:
			if span[1] <= part[0] or span[0] >= part[1]: next.append(part)
			else:
				if span[0] > part[0]: next.append([part[0], span[0]])
				if span[1] < part[1]: next.append([span[1], part[1]])
		left = next
	return left

## Whether x (m) with `margin` either side lies over a folding stair.
func _on_stair(x: float, margin: float) -> bool:
	return _stair_spans().any(func(span: Array) -> bool: return x + margin > float(span[0]) and x - margin < float(span[1]))

## Whether (x, z) (m) lies within `reach` of a pulley post.
func _near_pulley(x: float, z: float, reach: float) -> bool:
	var posts: Variant = w.get("_pulleys")
	if not posts is Dictionary: return false
	return posts.values().any(func(piece: RefCounted) -> bool: return Vector2(piece.root.position.x, piece.root.position.z).distance_to(Vector2(x, z)) < reach)

## Whether a cliff-top prop `margin` wide at (x, z) (m) lies on a standing stone.
func _on_stone(x: float, z: float, margin: float) -> bool:
	for obstacle: Dictionary in w.chapter_definition.get("obstacles", []):
		if str(obstacle.surface_id) != "cliff": continue
		var r: Array = obstacle.rect_cm
		if x > float(r[0]) / 100.0 - margin and x < float(r[2]) / 100.0 + margin and z > float(r[1]) / 100.0 - margin and z < float(r[3]) / 100.0 + margin: return true
	return false

## Draws a cliff stone, a garden bed or a tower rope drum; false for any other.
func build_obstacle(obstacle: Dictionary) -> bool:
	var r: Array = obstacle.rect_cm
	var at: Vector3 = w.point([(r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5])
	at.y = w._surface_height(str(obstacle.surface_id))
	var width := float(r[2] - r[0]) / 100.0
	var depth := float(r[3] - r[1]) / 100.0
	var surface := str(obstacle.surface_id)
	var first: int = w.terrain.get_child_count()
	if surface == "cliff":
		# Standing stones: the visible footprint is the collision rectangle.
		w.box(Vector3(width, 0.08, depth - 0.01), STONE_DARK, at + Vector3(0, 0.04, 0), w.terrain)
		for index in range(int(depth / 0.4) + 1):
			var z := at.z - depth * 0.5 + 0.2 + float(index) * (depth - 0.4) / maxf(1.0, floor(depth / 0.4))
			var stone: MeshInstance3D = w.box(Vector3(width * 0.9, 0.72 + 0.12 * float(index % 2), 0.32), STONE_LIGHT, Vector3(at.x, at.y + 0.38, z), w.terrain)
			stone.rotation.y = 0.08 * (1 if index % 2 == 0 else -1)
	elif surface.begins_with("garden"):
		# The shared raised bed, on the obstacle's rectangle.
		Props.planter_box(w.terrain, at, width - 0.01, depth - 0.01, 0.2)
		Props.plant_bed(w.terrain, at + Vector3(0, 0.185, 0), width - 0.13, depth - 0.13)
	elif surface == "tower":
		# A rope drum lying across the wall-walk, its ends a centimetre
		# inside the tier's face.
		var drum: MeshInstance3D = w.cylinder(minf(width, 0.6) * 0.5, depth - 0.02, TIMBER, at + Vector3(0, minf(width, 0.6) * 0.5, 0), w.terrain)
		drum.rotation.x = PI / 2.0
		for offset: float in [-0.3, 0.0, 0.3]:
			var band: MeshInstance3D = w.cylinder(minf(width, 0.6) * 0.5 + 0.015, 0.05, ROPE, at + Vector3(0, minf(width, 0.6) * 0.5, offset * depth), w.terrain)
			band.rotation.x = PI / 2.0
	else: return false
	w._stands(first, at)
	return true

func build_stair(stair: Dictionary) -> void:
	if stair.axis == "x":
		_build_way_out(stair)
		return
	var r: Array = w.drawn_rect(stair)
	var width := float(r[2] - r[0]) / 100.0
	var top_z := float(r[1]) / 100.0
	var foot_z := float(r[3]) / 100.0
	var top_y := float(stair.from_height_cm) / 100.0
	# A folding stair hinged at the cliff edge: it hangs against the face while
	# closed and swings down onto the grass when its route opens.
	var pivot := Node3D.new()
	pivot.name = "FoldingStair_" + str(stair.id)
	pivot.position = Vector3(float(r[0] + r[2]) / 200.0, top_y, top_z)
	w.terrain.add_child(pivot)
	var run := foot_z - top_z
	# Folded, the treads overlap into one flat face, so each is built with a dark front lip until it
	# swings open. The two looks never show together and each folds into one batch of its own. The
	# lip stays FOLD_TUCK inside the whole step, so no two looks ever share a face.
	var folded := Node3D.new()
	folded.name = "FoldedSteps"
	pivot.add_child(folded)
	var opened := Node3D.new()
	opened.name = "OpenSteps"
	opened.visible = false
	pivot.add_child(opened)
	var stone := STONE_LIGHT if stair.get("owner_slot", "") == "p0" else Color("b9c7c0")
	var deep := run / 10.0 + 0.02
	var lip := run / 10.0 * FOLD_EDGE
	for index in range(10):
		var along := (float(index) + 0.5) / 10.0
		var at := Vector3(0, -top_y * along - 0.04, run * along)
		w.box(Vector3(width, 0.08, deep), stone, at, opened).name = "Step"
		# The same step in three parts: its lower half, the upper back and the lip.
		w.box(Vector3(width, 0.04 + FOLD_TUCK, deep - FOLD_TUCK), stone, at + Vector3(0, -0.02 + FOLD_TUCK * 0.5, -FOLD_TUCK * 0.5), folded)
		w.box(Vector3(width, 0.04, deep - lip), stone, at + Vector3(0, 0.02, -lip * 0.5), folded)
		w.box(Vector3(width, 0.04, lip) - Vector3.ONE * FOLD_TUCK * 2.0, STONE_DARK, at + Vector3(0, 0.02, (deep - lip) * 0.5), folded)
	for look: Node3D in [folded, opened]:
		for side: int in [-1, 1]:
			w._bar_between(Vector3(side * (width * 0.5 + 0.02), 0.02, 0), Vector3(side * (width * 0.5 + 0.02), -top_y + 0.02, run), 0.04, TIMBER, look)
	# Folded, it leans just off the face rather than through it.
	_folds[stair.id] = {"pivot": pivot, "open": 0.0, "target": 0.0, "fold": atan2(run, top_y) - 0.07, "z": top_z, "free": Vector3(0, -top_y + 0.05, run), "half": width * 0.5 + 0.02, "folded": folded, "opened": opened}
	pivot.rotation.x = _folds[stair.id].fold
	w.mark_sound("motion:%s" % stair.id, pivot)
	pivot.position.z = top_z + FOLD_OFF
	_stair_marks[stair.id] = {"anchor": Vector3(pivot.position.x, 0.0, foot_z), "away": Vector3.BACK, "kind": &"stair"}

## The way out of the well is the shared rope bridge (kit/pieces/deck.gd "rope",
## pulled by kit/pieces/taut_bridge.gd: shut it hangs slack, opening it winds in
## and runs taut from the winch's end), laid along the climb the simulation
## walks: its deck tilted to the stair's slope, the end posts with it, and
## registered with the world's crossings (island_world.gd crossing_pieces) so
## its snapshot opens and shuts it like any rope bridge.
func _build_way_out(stair: Dictionary) -> void:
	var r: Array = w.drawn_rect(stair)
	var low := Vector3(float(r[0]) / 100.0, float(stair.from_height_cm) / 100.0, float(r[1] + r[3]) / 200.0)
	var high := Vector3(float(r[2]) / 100.0, float(stair.to_height_cm) / 100.0, low.z)
	var width := float(r[3] - r[1]) / 100.0
	var slope := atan2(absf(high.y - low.y), absf(high.x - low.x))
	var run := Vector2(high.x - low.x, high.y - low.y).length()
	var deck := Node3D.new()
	deck.name = str(stair.id)
	deck.position = (low + high) * 0.5
	# The deck's own x runs from the winch's end (the higher one) down to the well, so it
	# winds in from the winch: turned about y, then tilted down along the climb.
	deck.basis = Basis(Vector3.UP, PI) * Basis(Vector3.BACK, -slope)
	w.terrain.add_child(deck)
	Deck.lay("rope", deck, run, width, true, -run * 0.5, run * 0.5, Deck.STONE_DROP, 0.0, stair.rect_cm, "stone", Vector2(Deck.POST_OUT, -POSTS_IN))
	var ends := Deck.rope_ends(w.terrain, deck.position, run, width, true, -run * 0.5, run * 0.5, Vector2(Deck.POST_OUT, -POSTS_IN))
	ends.basis = deck.basis
	var piece: RefCounted = TautBridge.build(deck, true, -run * 0.5, run * 0.5)
	w.crossing_pieces[str(stair.id)] = piece
	w.mark_sound("bridge:%s" % stair.id, piece.root)
	# The mark of its foot, and of its head: beside it, or just east of the bell frame when
	# the stage's bell stands over its top and hides the floor there.
	var head := high + Vector3(0.18, 0, -0.36)
	if _shown_goal.has("position_cm"):
		var shade := Rect2(BELL_SHADE.position + Vector2(float(_shown_goal.position_cm[0]), float(_shown_goal.position_cm[1])) / 100.0, BELL_SHADE.size)
		if shade.grow(OwnerMark.REACH).has_point(Vector2(head.x, head.z)): head.x = shade.end.x + OwnerMark.REACH + OwnerMark.CLEAR
	_stair_marks[stair.id] = {"anchor": low, "away": Vector3.LEFT, "kind": &"ladder", "head": head}

## After the world presented `state`: the bucket, its riders, the folding
## stairs and the rope bridge out of the well.
func present(state: Dictionary, immediate: bool) -> void:
	if not state.has("players"): return
	# The held rope pad is the bucket's weight: it lowers only while held.
	_bucket_down = bool(state.get("hold_pads", {}).get(_bucket_pad, false))
	# A new stage, a retry or a jump shows the end state with no movement.
	if immediate or w.reduced_motion or _bucket_fresh: _bucket_shown = 1.0 if _bucket_down else 0.0
	_bucket_fresh = false
	_place_bucket()
	var routes: Dictionary = state.get("bridges", {})
	for id: String in _folds:
		_folds[id].target = 1.0 if bool(routes.get(id, false)) else 0.0
		if immediate or w.reduced_motion: _set_fold(id, _folds[id].target)
	# The handle fitted in the winch works it: the drum and the handle turn as the bridge winds in.
	var handle: Dictionary = state.get("mechanisms", {}).get("items", {}).get(HANDLE_ITEM, {})
	_winch_fitted = not handle.is_empty() and str(handle.get("holder", "x")).is_empty() and str(handle.get("spot", "")) == WINCH_SPOT
	if immediate: _turn_winch()

## One frame of the rig: the bucket lowering or rising, stairs folding, the winch turning.
func advance(delta: float) -> void:
	var goal_shown := 1.0 if _bucket_down else 0.0
	var lowering := not is_equal_approx(_bucket_shown, goal_shown)
	# The windlass pays the rope out as the bucket goes down, and winds it in.
	w.note_motion("bucket", "bucket", (-1 if _bucket_down else 1) if lowering else 0)
	if lowering:
		_bucket_shown = goal_shown if w.reduced_motion else move_toward(_bucket_shown, goal_shown, BUCKET_RATE * delta)
		_place_bucket()
	for id: String in _folds:
		var fold: Dictionary = _folds[id]
		var unfolding := not is_equal_approx(float(fold.open), float(fold.target))
		w.note_motion("fold", id, (1 if float(fold.target) > float(fold.open) else -1) if unfolding else 0)
		if unfolding or (lowering and id in _bucket_routes): _set_fold(id, move_toward(float(fold.open), float(fold.target), FOLD_RATE * delta))
	# The winch turns as long as the bridge it works is winding in or out.
	_turn_winch()

## The bucket, its rope and the drum at the shown height. A spirit is always
## drawn at its simulated height, on the floor: the bucket only comes down to the
## well floor (and goes up empty), it never boards or lifts anyone.
func _place_bucket() -> void:
	if not is_instance_valid(_bucket): return
	var eased := _bucket_shown * _bucket_shown * (3.0 - 2.0 * _bucket_shown)
	var lift := BUCKET_RAISE * (1.0 - eased)
	_bucket.position = _bucket_rest + Vector3(0, lift, 0)
	if is_instance_valid(_bucket_rope):
		var bail := _bucket.position.y + BAIL_TOP
		_bucket_rope.position.y = (_bucket_rope_top + bail) * 0.5
		_bucket_rope.scale.y = maxf(_bucket_rope_top - bail, 0.001)
	if is_instance_valid(_windlass): _windlass.rotation.x = -(BUCKET_RAISE - lift) / DRUM_RADIUS

func _set_fold(id: String, amount: float) -> void:
	var fold: Dictionary = _folds[id]
	fold.open = amount
	# A route the held rope opens unfolds as the bucket settles, not before it.
	var shown := amount
	if _bucket_down and id in _bucket_routes: shown = minf(amount, clampf(_bucket_shown / ROUTE_LEAD, 0.0, 1.0))
	var eased := shown * shown * (3.0 - 2.0 * shown)
	(fold.pivot as Node3D).rotation.x = lerpf(float(fold.fold), 0.0, eased)
	(fold.folded as Node3D).visible = eased < 0.5
	(fold.opened as Node3D).visible = eased >= 0.5
	# Closed, the stair hangs this far off the face; opening, its hinge settles on the edge.
	(fold.pivot as Node3D).position.z = lerpf(float(fold.z) + FOLD_OFF, float(fold.z), eased)
	_pose_rope(id)

## The winch drum and the fitted handle at the turn the bridge's winding has reached.
func _turn_winch() -> void:
	var piece: RefCounted = w.crossing_pieces.get(WELL_ROUTE)
	if piece == null: return
	if not is_instance_valid(_drum): _drum = w.terrain.find_child(SocketKit.WINCH_DRUM, true, false) as Node3D
	var angle: float = piece.progress() * WINCH_TURNS * TAU
	if is_instance_valid(_drum): _drum.rotation.z = angle
	var handle: RefCounted = w._item_pieces.get(HANDLE_ITEM)
	if handle != null and _winch_fitted: handle.turn(angle)

# --- Dressing: visual only, never on a route, never over a spirit or control ---

## In a staged build a few pieces a frame (island_world._build_step): this
## dressing alone took about 25 ms of one frame on a desktop.
func _dress() -> void:
	var props := Node3D.new()
	props.name = "CliffGardenProps"
	w.terrain.add_child(props)
	var cliff: float = w._surface_height("cliff")
	var tower: float = w._surface_height("tower")
	var cliff_rect: Array = _floor("cliff")
	var tower_rect: Array = _floor("tower")
	# The cliff's west edge and the tower's east end, in m (-12.8 and 28.16 on the base level).
	var west := float(cliff_rect[0]) / 100.0
	var tower_east := int(tower_rect[2])
	var tower_west := float(tower_rect[0]) / 100.0
	var steps_x := _stair_x("cliff-steps")
	var stair_x := _stair_x("long-stair")
	var face := _face_z("cliff")
	# Sandstone coping and weathered blocks along the cliff face.
	# The coping sits just under the cliff top and short of its ends.
	for run: Array in [[west, 11.29], [12.10, 12.31]]:
		for span: Array in _less_stairs(run[0], run[1]):
			w.box(Vector3(span[1] - span[0], 0.07, 0.10), SAND_TRIM, Vector3((span[0] + span[1]) * 0.5, cliff - 0.041, _on_face(face, 0.10)), props)
	for index in range(26):
		var x := -12.4 + float(index) * 0.93 + 0.2 * sin(index * 2.3)
		if x > 11.0 and x < 12.2: continue
		if x - 0.21 < west or not _clear_of_cranes(x) or _on_stair(x, 0.26): continue
		var y := cliff - 0.55 - 0.32 * float(index % 4)
		w.box(Vector3(0.34 + 0.08 * float(index % 3), 0.18, 0.03), STONE.lightened(0.06 + 0.04 * float(index % 2)), Vector3(x, y, _on_face(face, 0.03)), props)
	await w._build_step()
	# Ivy hangs down the face between the stair hinges, and inside the shaft.
	for index in range(15):
		var x := -11.3 + float(index) * 1.55
		if absf(x - steps_x) < 0.7 or absf(x - stair_x) < 0.7 or (x > 10.9 and x < 12.3): continue
		if x - 0.2 < west or not _clear_of_cranes(x) or _near_window(x): continue
		_kit_prop({"kind": "ivy", "length": 55 + 25 * (index % 3), "variant": index}, Vector3(x, cliff - 0.02, face + IVY_OFF), props)
	# Inside the shaft they lie flatter, so no leaf reaches out over the pad's floor.
	for shaft: Array in [[90, 1, 11.42], [60, 0, 11.80]]:
		_kit_prop({"kind": "ivy", "length": shaft[0], "variant": shaft[1]}, Vector3(shaft[2], cliff - 0.22, -0.47), props).scale.z = 0.35
	await w._build_step()
	# The notch rim keeps a lighter worn edge so the open mouth reads clearly.
	# Its top stays between the hatch bars and a spirit's ground shadow
	# (SpiritVisual.SHADOW_TOP).
	w.box(Vector3(0.04, 0.03, 0.21), SAND_TRIM, Vector3(11.30, cliff + 0.006, -0.275), props)
	w.box(Vector3(0.04, 0.03, 0.21), SAND_TRIM, Vector3(11.90, cliff + 0.006, -0.275), props)
	w.box(Vector3(0.64, 0.03, 0.04), SAND_TRIM, Vector3(11.60, cliff + 0.006, -0.38), props)
	await w._build_step()
	# A planted bank behind the cliff: trees, bushes, a bench and lanterns.
	var bank_cm := int(cliff_rect[2]) - int(cliff_rect[0])
	var bank_x := float(int(cliff_rect[0]) + int(cliff_rect[2])) / 200.0
	w.box(Vector3(float(bank_cm) / 100.0, 0.30, 0.42), STONE, Vector3(bank_x, cliff + 0.15, -2.29), props)
	w.box(Vector3(float(bank_cm - 2) / 100.0, 0.05, 0.40), MOSS, Vector3(bank_x, cliff + 0.32, -2.29), props)
	ContactShadows.ground(props, Rect2(bank_x - float(bank_cm - 2) / 200.0, -2.49, float(bank_cm - 2) / 100.0, 0.40), cliff + 0.345, true)
	for x: float in [-10.6, -6.4, -2.2, 2.0, 5.6, 9.2]:
		if x - 0.5 < west or _on_stone(x, -2.36, 0.5): continue
		_kit_prop({"kind": "tree", "size": 0.9 + 0.12 * absf(sin(x))}, Vector3(x, cliff + 0.32, -2.36), props)
	await w._build_step()
	for index in range(24):
		var x := -12.4 + float(index) * 1.05
		if x - 0.3 < west or _on_stone(x, -2.18, 0.4): continue
		_kit_prop({"kind": "bush", "size": 0.6, "flowers": index % 4 == 1}, Vector3(x, cliff + 0.32, -2.18), props)
	if -4.2 - 0.5 >= west and not _on_stone(-4.2, -2.30, 0.6): _kit_prop({"kind": "bench"}, Vector3(-4.2, cliff + 0.32, -2.30), props)
	for at: Vector3 in [Vector3(-8.2, cliff + 0.32, -2.20), Vector3(0.2, cliff + 0.32, -2.20), Vector3(11.0, cliff + 0.32, -2.20)]:
		if at.x - 0.3 < west or _on_stone(at.x, at.z, 0.3): continue
		_lantern(at, 0.85, true, props)
	await w._build_step()
	# Low cover on the cliff top: flat, so nothing looks like a new obstacle.
	for index in range(22):
		var x := -12.2 + float(index) * 1.1
		if x > 10.9 and x < 12.4: continue
		if x - 0.3 < west or _on_stone(x, -1.98, 0.25): continue
		_kit_prop({"kind": "tuft"}, Vector3(x, cliff, -1.98 + 0.06 * float(index % 2)), props)
	await w._build_step()
	# Garden: a low picket fence just past the front edge, with lanterns.
	var front := 2.95
	# Rails run just behind the pickets' faces, not level with them; one pair per garden.
	for garden: Dictionary in _gardens():
		var r: Array = garden.rect_cm
		var rail := Vector3(float(int(r[2]) - int(r[0])) / 100.0, 0.035, 0.03)
		var middle := float(int(r[0]) + int(r[2])) / 200.0
		w.box(rail, Color("e8dcc0"), Vector3(middle, 0.13, front - 0.01), props)
		w.box(rail, Color("e8dcc0"), Vector3(middle, 0.27, front - 0.01), props)
	for index in range(49):
		var x := -12.76 + float(index) * 0.48
		if not _over_garden(x, 0.025): continue
		w.box(Vector3(0.05, 0.34, 0.035), Color("efe4c8"), Vector3(x, 0.17, front), props)
	for x: float in [-10.9, -4.9, 1.1, 7.1]:
		if not _over_garden(x, 0.2): continue
		_lantern(Vector3(x, 0.0, front + 0.02), 0.72, absf(x) < 6.0, props)
	await w._build_step()
	for index in range(40):
		var x := -12.6 + float(index) * 0.58
		if not _over_garden(x, 0.15): continue
		if _near_pulley(x, 2.84, 0.32): continue
		_kit_prop({"kind": "tuft"}, Vector3(x, 0.0, 2.84), props)
		if index % 3 == 0 and _over_garden(x + 0.2, 0.05): _flower_dot(Vector3(x + 0.2, 0.08, 2.82), props)
		# A grass fringe softens the back edge above the gap.
		if index % 2 == 0 and absf(x - steps_x) > 0.5 and absf(x - stair_x) > 0.5 and _over_garden(x + 0.1, 0.15): _kit_prop({"kind": "tuft"}, Vector3(x + 0.1, 0.0, 1.47), props)
	await w._build_step()
	# Wall-walk: a crenellated back parapet and a low front kerb.
	var walk_cm := tower_east - int(tower_rect[0])
	var walk_x := float(int(tower_rect[0]) + tower_east) / 200.0
	var east := float(tower_east) / 100.0
	w.box(Vector3(float(walk_cm) / 100.0, 0.34, 0.14), STONE, Vector3(walk_x, tower + 0.17, -2.15), props)
	for index in range(26):
		var x := 15.9 + float(index) * 0.48
		# Only over the tower itself: merlons before its west end would hang over the rope-walk's gap.
		if x + 0.11 > east or x - 0.11 < tower_west: continue
		w.box(Vector3(0.22, 0.15, 0.15), SAND_TRIM, Vector3(x, tower + 0.40, -2.15), props)
	# The front kerb starts past the way out's top end, which now lies open there.
	w.box(Vector3(float(walk_cm - 60) / 100.0, 0.12, 0.10), SAND_TRIM, Vector3(walk_x + 0.30, tower + 0.06, 0.54), props)
	# The first lamp stands on the tower, a little past the rope-walk's end post.
	for x: float in [16.95, 20.6, 24.8]:
		if x + 0.3 > east: continue
		_lantern(Vector3(x, tower + 0.34, -2.15), 0.6, x < 17.5, props)
	# Between two merlons (they stand every 0.48 m from 15.9), not on one.
	for x: float in [17.58, 18.06, 25.74]:
		if x + 0.3 > east: continue
		_kit_prop({"kind": "pot"}, Vector3(x, tower + 0.34, -2.12), props)
	await w._build_step()
	# By the winch: a crate stack and a rope coil, clear of the winch.
	w.box(Vector3(0.30, 0.28, 0.30), TIMBER.lightened(0.15), Vector3(float(tower_east - 106) / 100.0, tower + 0.14, -1.96), props)
	w.box(Vector3(0.22, 0.20, 0.22), TIMBER.lightened(0.25), Vector3(float(tower_east - 104) / 100.0, tower + 0.38, -1.94), props)
	for loop in range(3):
		var coil: MeshInstance3D = w.ring(0.20 - loop * 0.03, ROPE, Vector3(float(tower_east - 16) / 100.0, tower + 0.03 + loop * 0.035, 0.24), props)
		coil.scale.y = 1.6

## A kit prop (kit/props.gd) the well's own cliff garden places at `at`,
## apart from the chapter's dressing.
func _kit_prop(spec: Dictionary, at: Vector3, parent: Node3D) -> Node3D:
	var prop := Props.build(spec, parent, 0.0, true)
	prop.remove_meta("dressing_kind")
	prop.position = at
	return prop

func _flower_dot(at: Vector3, parent: Node3D) -> void:
	var tints := [Color("f1c27d"), Color("e9a3a0"), Color("f4ecd0")]
	w.sphere(0.045, tints[int(absf(at.x * 7.0)) % 3], at, parent)

## The kit lantern `height` tall at `at`; a lit one also casts its light.
func _lantern(at: Vector3, height: float, lit: bool, parent: Node3D) -> void:
	_kit_prop({"kind": "lantern", "size": height / 0.85}, at, parent)
	if not lit: return
	var light := OmniLight3D.new()
	light.light_color = LAMP
	light.light_energy = Look.lamp_energy(0.55)
	light.omni_range = 2.2
	light.position = at + Vector3(0.12, height - 0.05, 0.1)
	light.set_meta("lantern", true)
	light.visible = GraphicsPolicy.lamp_pools(w._motion_quality)
	parent.add_child(light)
