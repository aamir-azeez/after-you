extends "res://presentation/island_world.gd"
## The light puzzles' view: beams, mirrors, receivers, decks and the goal bell. Every beam endpoint and gate state comes from
## the simulation; no collider, interaction or chapter progression lives here.

const BEAM_HEIGHT := 1.12
const LIGHT_COLOR := Parts.LIGHT
## What holds a mirror up, by style (kit/pieces/mirror.gd).
const MirrorKit = preload("res://presentation/kit/pieces/mirror.gd")
const GoalStyles = preload("res://content/dressing/goal_styles.gd")
var _tower_lamp: MeshInstance3D
var _deck: Node3D
var _mirror_pivot: Node3D
var _source_lens: MeshInstance3D
var _receiver_lens: MeshInstance3D
var _pad_ring: MeshInstance3D
## The stage's goal (kit/pieces/goal.gd) and the handles a world moves.
var _goal_piece: GoalPiece
var _bell: MeshInstance3D
var _bell_ring: MeshInstance3D
var _court_light: OmniLight3D
var _beam_roots: Array[Node3D] = []
var _cable: Array[MeshInstance3D] = []
var _badges: Dictionary = {}
var _mirror_target := -PI / 4.0
var _wake := false
var _view_center := Vector3(-3.8, 0.1, 0)
var _view_size := 7.5
var _decks: Dictionary = {}
## What else a world lays as a crossing's deck beside _decks (a ramp that is its crossing's only
## deck): {route id: [Node3D]}, so the closing warning fades it too (cooperative_world closing_parts).
var closing_with: Dictionary = {}
var _mirror_nodes: Dictionary = {}
var _source_nodes: Dictionary = {}
var _receiver_nodes: Dictionary = {}
var _receiver_cables: Dictionary = {}
var _prop_nodes: Dictionary = {}
var _socket_nodes: Dictionary = {}
var _memory_markers: Dictionary = {}
var _selector_nodes: Dictionary = {}
var _frame_points: Array[Vector3] = []
var _hold_pad_nodes: Dictionary = {}
var _beacon: Dictionary = {}
## Every hand control of the stage (levers, switches, selectors, mirrors), by
## the id its value goes by in the state, and the value it last showed, so the
## pip that works one turns to face it (_face_hands).
var _hand_controls: Dictionary = {}
var _hand_values: Dictionary = {}

func _beam_height() -> float:
	return BEAM_HEIGHT

func _control_base_height(_entity: Dictionary) -> float:
	return 0.0

func _ready() -> void:
	super._ready()
	relight("night")
	_frame_camera()

func load_level(definition: Dictionary) -> void:
	reset_camera_exploration()
	_reset_seed_pose()
	_clear_object_trails()
	current_level = definition.duplicate(true)
	displayed_stage_id = str(definition.get("stage_id", ""))
	_load_dressing()
	_tower_lamp = null
	if is_instance_valid(terrain):
		remove_child(terrain)
		terrain.queue_free()
	terrain = Node3D.new()
	terrain.name = "BorrowedLightShore"
	add_child(terrain)
	actors.clear()
	sound_anchors.clear()
	sound_places.clear()
	_hand_controls.clear()
	_hand_values.clear()
	actor_targets.clear()
	flowers.clear()
	_beam_roots.clear()
	_cable.clear()
	_badges.clear()
	_decks.clear()
	_routes_seen = {}
	closing_with.clear()
	stone_hops.clear()
	low_hops.clear()
	crossing_pieces.clear()
	_mirror_nodes.clear()
	_source_nodes.clear()
	_receiver_nodes.clear()
	_receiver_cables.clear()
	_prop_nodes.clear()
	_socket_nodes.clear()
	_latched_bridge_ids.clear()
	_memory_markers.clear()
	_selector_nodes.clear()
	_frame_points.clear()
	_hold_pad_nodes.clear()
	_beacon.clear()
	plate = null
	_pad_ring = null
	_goal_piece = null
	goal_pieces.clear()
	_bell = null
	_bell_ring = null
	_court_light = null
	seed = null
	garden = null
	landing_marker = null
	lift = null
	_landed.clear()
	home_view = false
	bloomed = false
	_wake = false
	for island: Dictionary in definition.islands:
		_shore(island, Color("526f79") if island.id == "harbour" else Color("59687d"))
		await _build_step()
	for bridge_definition: Dictionary in definition.bridges:
		var from := _model_from()
		_build_bridge(bridge_definition)
		await _build_step()
		await _finish_bridge(bridge_definition)
		_model_note(str(bridge_definition.id), from)
	for emitter: Dictionary in definition.optics.emitters:
		_build_source(definition.get("plate", {}), emitter)
	await _build_step()
	var controls: Array = definition.get("controls", [definition.mirror_control] if definition.has("mirror_control") else [])
	for control: Dictionary in controls:
		var from := _model_from()
		if control.get("kind", "mirror") == "mirror":
			_build_mirror(control)
		elif control.get("kind", "") == "selector":
			_build_selector(control)
		_model_note(str(control.get("id", "")), from)
		await _build_step()
	for receiver: Dictionary in definition.optics.receivers:
		var from := _model_from()
		_build_receiver(receiver)
		_model_note(str(receiver.id), from)
	for pad: Dictionary in definition.get("hold_pads", []):
		var from := _model_from()
		_build_hold_pad(pad)
		_model_note(str(pad.id), from)
	if definition.get("goal_policy", {}).get("kind", "") == "activate_receivers":
		_build_beacon(definition.goal, definition.optics.receivers)
	elif definition.has("goal"):
		_build_bell(definition.goal)
		_goal_piece.add_needs(definition, func(id: String) -> String: return _piece_style("carried_item", id), _piece_style)
		# The goal with its plate, base and need sign is a big step of its own.
		await _build_step()
	for socket: Dictionary in definition.get("sockets", []):
		_build_socket(socket)
	for prop: Dictionary in definition.get("props", []):
		_build_prop(prop)
	await _build_step()
	# A fixed surface cable, distinct from an optical ray, shows why this
	# receiver controls this bridge. It never extends across the closed gap.
	for receiver: Dictionary in definition.optics.receivers:
		_build_receiver_cable(receiver, definition.bridges)
	for slot: String in ["p0", "p1"]:
		var spirit := _create_spirit(GOLD if slot == "p0" else TEAL, slot)
		# Later-stage positions are supplied by the verified checkpoint in
		# present(), rather than invented starting coordinates in the view.
		spirit.position = point(definition.starts[slot]) if definition.has("starts") else Vector3.ZERO
		spirit.visible = definition.has("starts")
		terrain.add_child(spirit)
		actors[slot] = spirit
		actor_targets[slot] = spirit.position
		_badges[slot] = Badges.make(spirit)
		await _build_step()
	var span: Array = definition.islands[0].rect_cm.duplicate()
	for island: Dictionary in definition.islands:
		span[0] = mini(span[0], island.rect_cm[0])
		span[1] = mini(span[1], island.rect_cm[1])
		span[2] = maxi(span[2], island.rect_cm[2])
		span[3] = maxi(span[3], island.rect_cm[3])
	_view_center = point([(span[0] + span[2]) / 2.0, (span[1] + span[3]) / 2.0])
	_view_size = maxf(7.5, float(span[3] - span[1]) / 100.0 * 0.85 + 3.0)
	for island: Dictionary in definition.islands:
		var bounds: Array = island.rect_cm
		for x in [bounds[0], bounds[2]]:
			for z in [bounds[1], bounds[3]]:
				for height in [-1.65, 1.65]:
					_frame_points.append(Vector3(float(x) / 100.0, height, float(z) / 100.0))
	await _build_step()
	await _build_dressing()
	await _build_step()
	show_keepsake_landmark(str(definition.get("stage_id", "")))
	_frame_camera()

## The lighthouse lamp sleeps until the beacon is lit.
func _dressed_prop(prop: Node3D) -> void:
	super._dressed_prop(prop)
	var lamp := prop.find_child("TowerLamp", true, false) as MeshInstance3D
	if lamp == null: return
	_tower_lamp = lamp
	Primitives.own_material(lamp)
	_glow(lamp, LIGHT_COLOR, 0.0)

func _shore(island: Dictionary, color: Color) -> void:
	if _dressed_ground(island, terrain): return
	var bounds := drawn_rect(island)
	var width := float(bounds[2] - bounds[0]) / 100.0
	var depth := float(bounds[3] - bounds[1]) / 100.0
	var center := point([(bounds[0] + bounds[2]) / 2.0, (bounds[1] + bounds[3]) / 2.0])
	# The visible top is the floor's drawn shape (drawn_pieces), at height 0.
	# The tapered lower rock is decorative and remains below the floor.
	var shape := drawn_pieces(island)
	for index in range(shape.size()):
		var piece: Array = shape[index]
		var top := box(Vector3(float(piece[2] - piece[0]) / 100.0, 0.20, float(piece[3] - piece[1]) / 100.0), color, point([(piece[0] + piece[2]) / 2.0, (piece[1] + piece[3]) / 2.0]) + Vector3(0, -0.10, 0), terrain)
		if index == 0: top.name = str(island.id) + "Floor"
	ContactShadows.ground_cm(terrain, shape, center.y, false)
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var top: Array[Vector3] = []
	var bottom: Array[Vector3] = []
	for corner: Vector2 in corners:
		top.append(center + Vector3(corner.x * width * 0.48, -0.20, corner.y * depth * 0.48))
		bottom.append(center + Vector3(corner.x * width * 0.22, -1.45, corner.y * depth * 0.24))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for index in range(4):
		var next := (index + 1) % 4
		var face_color := color.darkened(0.18 + 0.035 * index)
		_shell_triangle(surface, top[index], bottom[index], bottom[next], face_color)
		_shell_triangle(surface, top[index], bottom[next], top[next], face_color)
		_shell_triangle(surface, bottom[index], center + Vector3(0, -1.62, 0), bottom[next], color.darkened(0.35))
	surface.generate_normals()
	var rock_material := material(Color.WHITE)
	rock_material.vertex_color_use_as_albedo = true
	rock_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rock := Primitives.mesh_node(surface.commit(), rock_material, Vector3.ZERO, terrain)
	rock.name = str(island.id) + "LowerRock"
	# Edge strips start at the walking surface, clear of the floor's sides,
	# along the shape's outer edges.
	for edge: Array in WalkReach.outline(shape):
		var length := (float(edge[0][1]) - float(edge[0][0])) / 100.0
		var middle := (float(edge[0][0]) + float(edge[0][1])) / 200.0
		var line := float(edge[1]) / 100.0 - float(edge[2]) * 0.0275
		box(Vector3(length, 0.0175, 0.035) if edge[3] else Vector3(0.035, 0.0175, length), color.lightened(0.12), Vector3(middle, 0.00875, line) if edge[3] else Vector3(line, 0.00875, middle), terrain)
	# Only a few small stones at the outer corners; no invented obstacles or
	# extra stepping-stones through the real gap.
	for x_side in [-1, 1]:
		var stone := sphere(0.13, Color("85949c"), center + Vector3(x_side * (width / 2.0 - 0.25), 0.045, depth / 2.0 - 0.22), terrain)
		stone.scale = Vector3(1.4, 0.5, 0.9)

## What a crossing adds once its deck stands, in steps of its own (a deck's
## big parts each fill a step). Await it.
func _finish_bridge(_definition: Dictionary) -> void:
	pass

func _build_bridge(definition: Dictionary) -> void:
	var rect := drawn_rect(definition)
	var width := float(rect[2] - rect[0]) / 100.0
	var depth := float(rect[3] - rect[1]) / 100.0
	_deck = Node3D.new()
	_deck.name = "ReceiverBridge"
	_deck.position = point([(rect[0] + rect[2]) / 2.0, (rect[1] + rect[3]) / 2.0])
	terrain.add_child(_deck)
	_decks[definition.id] = _deck
	mark_sound("bridge:%s" % definition.id, _deck)
	var across_x := WalkReach.run_axis(definition, WalkReach.walkable(current_level)) == 0
	# The deck spans only the open gap: where a route crosses a floor at its
	# own height, that floor is already drawn there, and two tops at one
	# height z-fight. `low`/`high` bound the gap along the crossing.
	var span := _open_span(definition, across_x)
	var low: float = span[0]
	var high: float = span[1]
	_lay_deck(definition, _deck, width, depth, across_x, low, high)
	# A deck that lands in a notch of its bank's top (WalkReach landings) has its end board let into it.
	for end in range(2):
		if _landed.has("%s:%d" % [definition.id, end]): _land_end(_deck, across_x, low if end == 0 else high, end == 0)
	var memories := Node3D.new()
	memories.name = "KeptMarks"
	_deck.add_child(memories)
	memories.visible = false
	_memory_markers[definition.id] = memories
	_deck.visible = false
	# A crossing that opens and shuts hangs slack while shut and is pulled
	# taut as it opens (kit/pieces/taut_bridge.gd), so it never just shows up.
	if _pulls_deck(definition):
		crossing_pieces[str(definition.id)] = _crossing_piece(definition, across_x, low, high)

## What opens and shuts `definition`'s deck (_deck), a world's own piece for a deck of another kind.
func _crossing_piece(_definition: Dictionary, across_x: bool, low: float, high: float) -> RefCounted:
	return TautBridge.build(_deck, across_x, low, high)

## The longest a deck's board is along the run (m), for the board a landing copies.
const LANDING_BOARD_MAX := 0.5

## Lets the deck's end board into the notch cut in its bank (WalkReach landings,
## Surfaces.build): a copy of the board at the end (`edge`, deck-local m along
## the run; `low_end` for the low side), WalkReach.LAND_CM long, laid beyond it
## in the notch at the same height, so the board's top meets the bank's top. Only
## boards are copied, never rails, ropes or lit edges, whatever the deck's look.
func _land_end(deck: Node3D, across_x: bool, edge: float, low_end: bool) -> void:
	var land := float(WalkReach.LAND_CM) / 100.0
	var board: MeshInstance3D = null
	var best := INF
	for child: Node in deck.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null or mesh.mesh == null: continue
		var box: AABB = mesh.transform * mesh.get_aabb()
		var from := box.position.x if across_x else box.position.z
		var size := box.size.x if across_x else box.size.z
		# A board is short along the run and as thick as a slat; a rail or a lit strip is not.
		if size > LANDING_BOARD_MAX or box.size.y < 0.03: continue
		var gap := absf((from if low_end else from + size) - edge)
		if gap < best:
			best = gap
			board = mesh
	if board == null or best > 0.02: return
	var copy := board.duplicate() as MeshInstance3D
	var box: AABB = board.transform * board.get_aabb()
	var size := box.size.x if across_x else box.size.z
	var scale := Vector3(land / size, 1.0, 1.0) if across_x else Vector3(1.0, 1.0, land / size)
	var moved := board.transform
	moved.basis = moved.basis * Basis.from_scale(scale)
	var centre := (edge - land * 0.5) if low_end else (edge + land * 0.5)
	var here := box.get_center()
	moved.origin += Vector3(centre - here.x, 0.0, 0.0) if across_x else Vector3(0.0, 0.0, centre - here.z)
	copy.name = "Landing%d" % (0 if low_end else 1)
	copy.transform = moved
	deck.add_child(copy)

## A deck that hangs slack lands in a notch cut into each bank it meets, so its
## end plank sits flush in the bank's top (the pulled decks' own rule).
func _landings(crossing: Dictionary) -> Array:
	if not _pulls_deck(crossing): return []
	# The deck's own span (_open_span, deck-local m from the crossing's drawn centre), in cm.
	var axis := WalkReach.run_axis(crossing, WalkReach.walkable(current_level))
	var rect := drawn_rect(crossing)
	var centre := (float(rect[axis]) + float(rect[axis + 2])) * 0.5
	var laid := _open_span(crossing, axis == 0)
	var span := [roundi(centre + float(laid[0]) * 100.0), roundi(centre + float(laid[1]) * 100.0)]
	return WalkReach.landings(current_level, crossing, span, _plan_stones()).filter(func(landing: Dictionary) -> bool: return not _ground_style(str(landing.island)).is_empty())

## Whether crossing `definition`'s deck hangs slack while shut and is pulled
## taut as it opens (kit/pieces/taut_bridge.gd): every one here, so a beam-lit
## deck never just shows up. The cooperative worlds narrow it (stones, a
## platform's stops and the like show their own cause).
func _pulls_deck(_definition: Dictionary) -> bool:
	return true

## Whether crossing `id` stands open as presented: a pulled deck by its piece,
## any other by whether its deck shows.
func _crossing_shown(id: String) -> bool:
	if crossing_pieces.has(id): return crossing_pieces[id].is_open()
	return _decks.has(id) and _decks[id].visible

## Lays a crossing's deck under `deck` (a crossing width by depth metres
## across x and z), before its kept-crossing marks: planks about a
## quarter metre wide (eight over two metres) with seams and a lit edge each
## side over the open span low..high (deck-local metres along the crossing).
## A short span gets few wide planks, so no plank's end lies just past a
## floor's lip under the deck's end. A world that lays its own decks overrides it, so no planks are
## made only to be freed.
func _lay_deck(_definition: Dictionary, deck: Node3D, width: float, depth: float, across_x: bool, low: float, high: float) -> void:
	var length := high - low
	var middle := (low + high) * 0.5
	# Warm chapters lay plank decks; the plain look keeps its pale glass deck.
	var timber := str(dressing.get("bridges", "")) == "timber"
	var plank := Props.TIMBER_LIGHT if timber else Color("bdc9c1")
	var seam := Props.TIMBER_DARK if timber else Color("637886")
	var cuts := _deck_cuts(deck, across_x, low, high)
	for index in range(cuts.size() - 1):
		var size_along: float = cuts[index + 1] - cuts[index]
		var offset: float = (cuts[index] + cuts[index + 1]) * 0.5
		var board := Vector3(size_along, 0.10, depth) if across_x else Vector3(width, 0.10, size_along)
		var at := Vector3(offset, -0.05, 0) if across_x else Vector3(0, -0.05, offset)
		box(board, plank.darkened(0.05 * float(index % 2)) if timber else plank, at, deck)
		if index == cuts.size() - 2 and not _deck_seam_at_end(): continue
		var seam_size := Vector3(0.016, 0.005, depth - 0.06) if across_x else Vector3(width - 0.06, 0.005, 0.016)
		var seam_at := Vector3(cuts[index + 1] - 0.012, 0.003, 0) if across_x else Vector3(0, 0.003, cuts[index + 1] - 0.012)
		box(seam_size, seam, seam_at, deck)
	for side in [-1, 1]:
		var trim_size := Vector3(length, 0.025, 0.035) if across_x else Vector3(0.035, 0.025, length)
		var trim_at := Vector3(middle, 0.015, side * (depth / 2.0 - 0.025)) if across_x else Vector3(side * (width / 2.0 - 0.025), 0.015, middle)
		var trim := box(trim_size, LIGHT_COLOR, trim_at, deck)
		_glow(trim, LIGHT_COLOR, 0.65)

## Where a deck's boards end along its run, low..high (deck-local metres,
## both ends included): even boards about a quarter metre wide. A world whose
## floors carry plank lines in world space returns cuts on those lines, so a
## crossing's boards carry on from the floor's.
func _deck_cuts(_deck_node: Node3D, _across_x: bool, low: float, high: float) -> Array:
	var count := maxi(1, roundi((high - low) / 0.25))
	var cuts: Array = []
	for index in range(count + 1): cuts.append(lerpf(low, high, float(index) / float(count)))
	return cuts

## Whether the deck's last board ends in a seam (false where its end is a floor's edge).
func _deck_seam_at_end() -> bool:
	return true

## The part of a route's crossing axis (deck-local metres, from its drawn
## centre) not already covered by a floor at the route's height: where a floor
## reaches over its end (open_span), and where a floor spanning its whole
## width lies over it.
func _open_span(definition: Dictionary, across_x: bool) -> Array:
	var rect := drawn_rect(definition)
	var authored: Array = definition.rect_cm
	var axis := 0 if across_x else 1
	var centre := (float(rect[axis]) + float(rect[axis + 2])) * 0.5
	var span := open_span(definition)
	# Stepping stones stand in open water from end to end: a floor never reaches over them (kit/walk_reach.gd).
	if str(definition.id) in _plan_stones() or definition.has(HopRow.KIND): return [(float(authored[axis]) - centre) / 100.0, (float(authored[axis + 2]) - centre) / 100.0]
	var low := float(span[0])
	var high := float(span[1])
	for island: Dictionary in current_level.get("islands", []):
		if int(island.get("height_cm", 0)) != int(definition.get("height_cm", 0)): continue
		# As drawn (drawn_rect). Only a floor spanning the route's whole width
		# covers the deck there.
		var r := drawn_rect(island)
		if float(r[1 - axis]) > float(authored[1 - axis]) or float(r[3 - axis]) < float(authored[3 - axis]): continue
		if float(r[axis]) <= low and float(r[axis + 2]) > low: low = minf(float(r[axis + 2]), high)
		if float(r[axis + 2]) >= high and float(r[axis]) < high: high = maxf(float(r[axis]), low)
	if high - low < 8.0: return [(float(rect[axis]) - centre) / 100.0, (float(rect[axis + 2]) - centre) / 100.0]
	return [(low - centre) / 100.0, (high - centre) / 100.0]

func _build_source(control: Dictionary, emitter: Dictionary) -> void:
	if not control.is_empty():
		var base := point(control.position_cm) + Vector3(0, _control_base_height(control), 0)
		var radius := float(control.radius_cm) / 100.0
		plate = cylinder(radius, 0.065, Color("927e5a"), base + Vector3(0, 0.033, 0), terrain)
		plate.name = "EmitterPad"
		_pad_ring = ring(radius + 0.02, Color("bba775"), base + Vector3(0, 0.08, 0), terrain)
		box(Vector3(0.18, 0.018, 0.18), Color("ded2a7"), base + Vector3(0, 0.075, 0), terrain).rotation.y = PI / 4.0
	_source_lens = _source_body(point(emitter.position_cm), _control_base_height(emitter), terrain, false)
	_source_nodes[emitter.id] = _source_lens
	_glow(_source_lens, LIGHT_COLOR, 0.0)

func _build_mirror(control: Dictionary) -> void:
	var at := point(control.position_cm)
	var base_height := _control_base_height(control)
	var held := MirrorKit.held(_piece_style("mirror", str(control.get("optical_id", control.id))), _beam_height())
	# A modelled holder has its own foot.
	if not held: cylinder(0.18, 0.07, Color("98a8ad"), at + Vector3(0, base_height + 0.035, 0), terrain)
	ring(float(control.radius_cm) / 100.0, Color("8caab9"), at + Vector3(0, base_height + 0.04, 0), terrain)
	_mirror_pivot = _mirror_body(at, base_height, terrain, false, str(control.get("optical_id", control.id)))
	_mirror_nodes[control.get("optical_id", control.id)] = _mirror_pivot
	_hand_controls[control.get("optical_id", control.id)] = control
	mark_sound("mirror:%s" % control.get("optical_id", control.id), _mirror_pivot)
	_mirror_target = -PI / 4.0
	_mirror_pivot.rotation.y = _mirror_target
	# Discrete engraved arrows show two positions instead of implying free aim.
	for side in [-1, 1]:
		var arrow := box(Vector3(0.10, 0.02, 0.06), Color("d0dce2"), at + Vector3(side * 0.29, base_height + 0.06, 0.18), terrain)
		arrow.rotation.y = side * PI / 4.0

## A receiver's lamp post's radius (its pair tag's plaque clamps round it).
const RECEIVER_POST := 0.06

func _build_receiver(receiver: Dictionary) -> void:
	_receiver_lens = _receiver_body(point(receiver.position_cm), _control_base_height(receiver), terrain, false)
	_receiver_nodes[receiver.id] = _receiver_lens
	_glow(_receiver_lens, LIGHT_COLOR, 0.0)

# The fixtures themselves, live or remembered: a light, a mirror and a receiver
# at `at` on a floor `base_height` up, under `parent`. A remembered one (an
# earlier stage's, present_history) is the same fixture faded (_faded).

## The colour a remembered fixture fades toward, and how far.
const FADED := Color("7d8a90")
const FADE := 0.55

static func _faded(color: Color, faded: bool) -> Color:
	return color.lerp(FADED, FADE) if faded else color

## A light: its post and lantern (kit/pieces/light_posts.gd); returns the glass it shines from.
func _source_body(at: Vector3, base_height: float, parent: Node3D, faded: bool) -> MeshInstance3D:
	return LightPosts.source(at, base_height, _beam_height(), parent, _faded.bind(faded))

## A mirror: its holder (kit/pieces/mirror.gd) and the two-sided glass on its turning pivot (returned).
func _mirror_body(at: Vector3, base_height: float, parent: Node3D, faded: bool, id: String = "") -> Node3D:
	var axis := _beam_height()
	var look := _piece_style("mirror", id)
	if MirrorKit.held(look, axis) and (not faded or MirrorKit.stretches(look)):
		return MirrorKit.build(look, at, base_height, parent, axis, _faded.bind(faded))
	cylinder(0.055, axis - base_height, _faded(Color("819199"), faded), at + Vector3(0, (axis + base_height) / 2.0, 0), parent)
	ContactShadows.post(parent, at + Vector3(0, base_height, 0), 0.055, axis - base_height)
	var pivot := Node3D.new()
	pivot.name = "MirrorOrientation"
	pivot.position = at + Vector3(0, axis, 0)
	parent.add_child(pivot)
	box(Vector3(0.70, 0.54, 0.06), _faded(Color("c3ae78"), faded), Vector3.ZERO, pivot)
	for side in [-1, 1]:
		var glass := box(Vector3(0.62, 0.46, 0.012), _faded(Color("acd6e7"), faded), Vector3(0, 0, side * 0.037), pivot)
		if not faded: _glow(glass, Color("7eadc3"), 0.25)
	if not faded: ContactShadows.raised(pivot)
	return pivot

## A receiver: its post and lens eye (returns the lens that lights).
func _receiver_body(at: Vector3, base_height: float, parent: Node3D, faded: bool) -> MeshInstance3D:
	return LightPosts.receiver(at, base_height, _beam_height(), parent, _faded.bind(faded))

func _build_selector(control: Dictionary) -> void:
	# The mirror still follows the exact optical orientation. Three engraved
	# positions distinguish this switch from an ordinary two-way mirror.
	_build_mirror(control)
	# A selector's value is its state, by its own id.
	_hand_controls.erase(control.get("optical_id", control.id))
	_hand_controls[control.id] = control
	var at := point(control.position_cm) + Vector3(0, _control_base_height(control), 0)
	var dial := Node3D.new()
	dial.name = "PathSelector"
	dial.position = at
	terrain.add_child(dial)
	var dots: Array[MeshInstance3D] = []
	for index in range(control.states.size()):
		var x := (float(index) - float(control.states.size() - 1) / 2.0) * 0.30
		var marker := cylinder(0.10, 0.035, Color("738392"), Vector3(x, 0.055, 0.46), dial)
		dots.append(marker)
		# One and two raised bars remain readable without colour or sound.
		for bar in range(index):
			box(Vector3(0.025, 0.02, 0.105), Color("e7dfc7"), Vector3(x + (float(bar) - float(index - 1) / 2.0) * 0.055, 0.084, 0.46), dial)
	var pointer := box(Vector3(0.085, 0.03, 0.085), LIGHT_COLOR, Vector3(-0.30, 0.095, 0.64), dial)
	pointer.rotation.y = PI / 4.0
	_selector_nodes[control.id] = {"root": dial, "dots": dots, "pointer": pointer, "states": control.states.duplicate()}
	mark_sound("control:%s" % control.id, dial)

## The goal in its style (kit/pieces/goal.gd), at its exact centre and radius.
func _build_bell(goal: Dictionary) -> void:
	_goal_piece = _build_goal(str(goal.get("id", "")), point(goal.position_cm), float(goal.radius_cm) / 100.0)
	_bell = _goal_piece.bell
	_bell_ring = _goal_piece.ring
	_court_light = _goal_piece.light

## Whether an owned goal's cradle carries its owner's mark (kit/owner_mark.gd):
## its style says (kit/pieces/goal.gd MARKED). A plate goal (core/goal_plate.gd)
## carries none: its two halves already wear both pips' colours, and a single
## ring beside it would hang loose from the plate.
func _marks_goal(goal: Dictionary) -> bool:
	return not bool(goal.get("plate", false)) and bool(GoalStyles.ROWS.get(_piece_style("goal", str(goal.get("id", ""))), {}).get("marked", false))

## A light receiver's lamp post, for its pair tag's plaque (kit/pair_tags.gd):
## {top (the height its lamp head sits at), radius}.
func _pair_receiver_post(_receiver: Dictionary) -> Dictionary:
	return {"top": _beam_height(), "radius": RECEIVER_POST}

## A piece's style (content/dressing/piece_styles.gd): the dressing's pick here;
## a chapter world pins pieces from its descriptor too.
func _piece_style(slot: String, id: String) -> String:
	return PieceStyles.style(slot, id, {}, dressing)

func _build_receiver_cable(receiver: Dictionary, bridges: Array) -> void:
	var route: Array[Vector3] = []
	for bridge_definition: Dictionary in bridges:
		if bridge_definition.get("receiver_id", "") != receiver.id:
			continue
		var adjacent := false
		for island: Dictionary in current_level.islands:
			if island.id not in [bridge_definition.from_surface, bridge_definition.to_surface]: continue
			var floor: Array = island.rect_cm
			var receiver_at: Array = receiver.position_cm
			if receiver_at[0] >= floor[0] and receiver_at[0] <= floor[2] and receiver_at[1] >= floor[1] and receiver_at[1] <= floor[3]: adjacent = true
		# A distant selector can control another island, but its decorative
		# surface wire must not invent an unsupported rectangle over the void.
		if not adjacent: break
		var rect: Array = bridge_definition.rect_cm
		var at := point(receiver.position_cm) + Vector3(0, 0.045, 0)
		var edge := point([clampf(receiver.position_cm[0], rect[0], rect[2]), clampf(receiver.position_cm[1], rect[1], rect[3])]) + Vector3(0, 0.045, 0)
		route = [at, Vector3(edge.x, at.y, at.z), edge]
		break
	var cables: Array[MeshInstance3D] = []
	for index in range(1, route.size()):
		if route[index - 1].distance_to(route[index]) < 0.005:
			continue
		var cable := _bar_between(route[index - 1], route[index], 0.025, Color("718592"), terrain)
		cable.name = "ReceiverCable%d" % index
		cables.append(cable)
	if not route.is_empty():
		var relay := cylinder(0.12, 0.045, Color("bca778"), route[-1], terrain)
		relay.name = "BridgeSignal"
		cables.append(relay)
	_receiver_cables[receiver.id] = cables
	_cable.append_array(cables)

func _build_hold_pad(definition: Dictionary) -> void:
	var at := point(definition.position_cm)
	var radius := float(definition.radius_cm) / 100.0
	var base := cylinder(radius, 0.05, Color("70858d"), at + Vector3(0, 0.025, 0), terrain)
	base.name = "SourceHoldPad"
	var rim := ring(radius, Color("9fcbd0"), at + Vector3(0, 0.06, 0), terrain)
	# Two engraved footsteps show a standing action, distinct from a mirror.
	for side in [-1, 1]:
		var foot := cylinder(0.048, 0.008, Color("e0e7dd"), at + Vector3(side * 0.085, 0.056, 0), terrain)
		foot.scale = Vector3(0.8, 1.0, 1.7)
	_hold_pad_nodes[definition.id] = {"base": base, "rim": rim}

func _build_beacon(goal: Dictionary, receivers: Array) -> void:
	# The activation crest lies on its exact authored surface. The small open
	# lantern stays behind the receiver edge, clear of both mirror approaches.
	var at := point(goal.position_cm)
	var crest := Node3D.new()
	crest.name = "BeaconCrest"
	crest.position = at
	terrain.add_child(crest)
	cylinder(float(goal.radius_cm) / 100.0, 0.035, Color("778a94"), Vector3(0, 0.018, 0), crest)
	var rim := ring(float(goal.radius_cm) / 100.0, Color("d0c5a0"), Vector3(0, 0.05, 0), crest)
	var markers: Dictionary = {}
	var lantern_at := Vector3.ZERO
	for index in range(receivers.size()):
		var receiver: Dictionary = receivers[index]
		lantern_at += point(receiver.position_cm)
		var marker := box(Vector3(0.08, 0.02, 0.16), Color("94a7aa"), Vector3((float(index) - 0.5) * 0.18, 0.047, 0), crest)
		marker.rotation.y = PI / 4.0 if index == 0 else -PI / 4.0
		markers[receiver.id] = marker
	lantern_at = lantern_at / float(maxi(receivers.size(), 1)) + Vector3(0.42, 0, 0)
	var lantern := Node3D.new()
	lantern.name = "WelcomeLantern"
	lantern.position = lantern_at
	terrain.add_child(lantern)
	cylinder(0.26, 0.12, Color("859595"), Vector3(0, 0.06, 0), lantern)
	cylinder(0.13, 0.48, Color("9a9986"), Vector3(0, 0.35, 0), lantern)
	cylinder(0.29, 0.07, Color("c4b785"), Vector3(0, 0.63, 0), lantern)
	for side in [-1, 1]:
		box(Vector3(0.035, 0.61, 0.035), Color("b1ab8b"), Vector3(side * 0.20, 0.96, 0), lantern)
	var glass := sphere(0.19, Color("8ba7ad"), Vector3(0, 0.97, 0), lantern)
	glass.scale = Vector3(0.8, 1.35, 0.8)
	var roof := CylinderMesh.new()
	roof.top_radius = 0.03
	roof.bottom_radius = 0.34
	roof.height = 0.22
	roof.radial_segments = 8
	mesh_node(roof, Color("b2a581"), Vector3(0, 1.40, 0), lantern)
	var halo := ring(0.50, LIGHT_COLOR, Vector3(0, 0.98, 0), lantern)
	halo.visible = false
	var glow := OmniLight3D.new()
	glow.light_color = LIGHT_COLOR
	glow.light_energy = 0.0
	glow.omni_range = 5.0
	glow.position = Vector3(0, 1.10, 0)
	lantern.add_child(glow)
	_beacon = {"crest": crest, "rim": rim, "signals": markers, "lantern": lantern, "glass": glass, "halo": halo, "light": glow}

func _present_beacon(state: Dictionary) -> void:
	for id: String in _hold_pad_nodes:
		var held: bool = state.get("hold_pads", {}).get(id, false)
		var pad: Dictionary = _hold_pad_nodes[id]
		Primitives.own_material(pad.base).albedo_color = Color("d2bf8a") if held else Color("70858d")
		_glow(pad.rim, LIGHT_COLOR, 0.9 if held else 0.0)
		pad.base.set_meta("occupied", held)
	if _beacon.is_empty(): return
	var state_beacon: Dictionary = state.get("beacon", {})
	var lit: bool = state_beacon.get("lit", false)
	for id: String in _beacon.signals:
		_glow(_beacon.signals[id], LIGHT_COLOR, 0.9 if state_beacon.get("signals", {}).get(id, false) else 0.0)
	_glow(_beacon.rim, LIGHT_COLOR, 1.0 if state_beacon.get("ready", false) else 0.0)
	_glow(_beacon.glass, LIGHT_COLOR, 1.8 if lit else 0.0)
	_beacon.halo.visible = lit
	_glow(_beacon.halo, LIGHT_COLOR, 0.65 if lit else 0.0)
	_beacon.light.light_energy = Look.lamp_energy(1.6) if lit else 0.0
	_beacon.lantern.set_meta("lit", lit)
	if is_instance_valid(_tower_lamp): _glow(_tower_lamp, LIGHT_COLOR, 2.2 if lit else 0.0)

func _build_prop(definition: Dictionary) -> void:
	var at := point(definition.position_cm)
	# A step-on stand where the lens is taken; its lowest notch rests in the cup.
	var rest := Node3D.new()
	rest.name = "LensPedestal"
	rest.position = at
	terrain.add_child(rest)
	SocketKit.stand(rest, 0.23, 0.20, Color("8995a5"), Color("8995a5"), Color("8995a5"))
	var lens := Node3D.new()
	lens.name = "PortableLens"
	lens.position = at + Vector3(0, 0.44, 0)
	terrain.add_child(lens)
	var frame := ring(0.20, Color("d5b876"), Vector3.ZERO, lens)
	frame.rotation.x = PI / 2.0
	var glass := cylinder(0.18, 0.035, Color("99dfd9"), Vector3.ZERO, lens)
	glass.rotation.x = PI / 2.0
	_glow(glass, Color("99dfd9"), 0.55)
	# A matching three-notch frame distinguishes the lens and cradle without
	# relying on colour alone. It is never a second collectible on the ground.
	for index in range(3):
		var angle := float(index) * TAU / 3.0
		box(Vector3(0.05, 0.07, 0.05), LIGHT_COLOR, Vector3(sin(angle) * 0.21, cos(angle) * 0.21, 0), lens)
	_prop_nodes[definition.id] = lens

func _build_socket(definition: Dictionary) -> void:
	var at := point(definition.position_cm)
	var cradle := Node3D.new()
	cradle.name = "LensCradle"
	cradle.position = at
	terrain.add_child(cradle)
	cylinder(0.31, 0.12, Color("728994"), Vector3(0, 0.06, 0), cradle)
	var marker := ring(float(definition.radius_cm) / 100.0, Color("b5c3b9"), Vector3(0, 0.075, 0), cradle)
	for index in range(3):
		var angle := float(index) * TAU / 3.0
		# Wider and deeper than the lens's own notches, so a fitted lens never
		# shares a face with its cradle.
		box(Vector3(0.075, 0.12, 0.065), Color("d5b876"), Vector3(sin(angle) * 0.22, 0.45 + cos(angle) * 0.22, 0), cradle)
	_socket_nodes[definition.id] = marker

func _present_props(state: Dictionary, immediate: bool=false) -> void:
	var props: Dictionary = state.get("props", {})
	for actor: Node3D in actors.values():
		actor.carrying_seed=false
		actor.carried_radius=0.25
	for id: String in _prop_nodes:
		var lens: Node3D = _prop_nodes[id]
		if not props.has(id):
			lens.visible = false
			lens.set_meta("holder_slot", "")
			lens.set_meta("prop_status", "")
			continue
		var value: Dictionary = props[id]
		var previous_holder := str(lens.get_meta("holder_slot", ""))
		if not immediate and lens.get_meta("prop_status", "")=="carried" and value.status in ["offered","fitted"] and actors.has(previous_holder):
			actors[previous_holder].play_carry_release()
		if value.status=="carried" and actors.has(value.holder_slot):
			actors[value.holder_slot].carrying_seed=true
		lens.visible = value.status in ["pedestal", "carried", "offered", "fitted"]
		lens.set_meta("holder_slot", str(value.holder_slot) if value.status == "carried" else "")
		lens.set_meta("prop_status", str(value.status))
		lens.position = actors[value.holder_slot].carry_point() if value.status == "carried" and actors.has(value.holder_slot) else point([value.x, value.z]) + Vector3(0, 0.44, 0)
	for id: String in _socket_nodes:
		var fitted := false
		for value: Dictionary in props.values():
			if value.status == "fitted" and value.socket_id == id:
				fitted = true
		_glow(_socket_nodes[id], LIGHT_COLOR, 1.0 if fitted else 0.0)

## The piece type of the hop row `player` hops over (its "hop"), or stone. By where the pip is, not its
## surface: the first hop leaves a bank, whose surface is not the row's.
func _hop_kind(player: Dictionary) -> String:
	var x := int(player.x)
	var z := int(player.z)
	for bridge: Dictionary in current_level.get("bridges", []):
		if not bridge.has(HopRow.KIND): continue
		var rect: Array = bridge.rect_cm
		if x >= int(rect[0]) and z >= int(rect[1]) and x <= int(rect[2]) and z <= int(rect[3]): return str(bridge[HopRow.KIND])
	return "stone"

## Whether anything a crossing, hatch, weight or pulley shows itself by is new since it was last shown: which stand
## open, which are kept, the levers, Reduce motion, and the crossings themselves (one laid, or something put on its
## deck, since). A snapshot shown at once always shows them all.
var _routes_moved := true
var _routes_seen := {}

func _note_routes(state: Dictionary, immediate: bool) -> bool:
	var parts := _route_parts()
	var kept: Array = state.get("route_progress", {}).get("kept_bridges", [])
	var levers: Dictionary = state.get("levers", {})
	if not immediate and not _routes_seen.is_empty() and parts == _routes_seen.parts and reduced_motion == _routes_seen.reduced and state.bridges == _routes_seen.bridges and levers == _routes_seen.levers and kept == _routes_seen.kept and _latched_bridge_ids == _routes_seen.latched: return false
	# Copies: a caller may go on writing into the same snapshot.
	_routes_seen = {"parts": parts, "reduced": reduced_motion, "bridges": state.bridges.duplicate(), "levers": levers.duplicate(), "kept": kept.duplicate(), "latched": _latched_bridge_ids.duplicate()}
	return true

## How many pieces the crossings have, with what is laid on their decks: more once a staged build adds one.
func _route_parts() -> int:
	var parts := crossing_pieces.size()
	for id: String in _decks: parts += 1 + (_decks[id] as Node3D).get_child_count()
	return parts

func present(state: Dictionary, immediate: bool = false) -> void:
	if immediate: reset_camera_exploration()
	if not is_instance_valid(terrain) or not state.has("players"):
		return
	for slot: String in actors:
		var player: Dictionary = state.players[slot]
		actors[slot].visible = true
		actor_targets[slot] = Vector3(float(player.x) / 100.0, float(player.get("height", 0)) / 100.0, float(player.z) / 100.0)
		# The simulation's hop, drawn over the ticks it takes (kit/stone_hops.gd).
		stone_hops.fly(slot, player, _hop_kind(player) if player.has("hop") else "", immediate)
		low_hops.take(slot, player, immediate)
		if immediate:
			actors[slot].position = actor_targets[slot]
			actors[slot].reset_motion()
		_badges[slot].text = _role_badge_text(state, slot)
	# Discrete orientation and beam redirect change together. Interpolating the
	# mirror would temporarily depict a reflection the simulation never made.
	# A pulled deck pulls taut and sags itself (_present_crossings).
	_routes_moved = _note_routes(state, immediate)
	if _routes_moved:
		_present_crossings(state.bridges, immediate)
		var kept_now: Array = state.get("route_progress", {}).get("kept_bridges", [])
		for id: String in _decks:
			var open := bool(state.bridges.get(id, false))
			if not crossing_pieces.has(id): _decks[id].visible = open
			_memory_markers[id].visible = open and (id in _latched_bridge_ids or id in kept_now)
	for id: String in _mirror_nodes:
		var orientation: String = state.get("mirrors", {}).get(id, state.mirror_orientation)
		_mirror_target = PI / 4.0 if orientation == "slash" else -PI / 4.0
		_mirror_nodes[id].rotation.y = _mirror_target
	for id: String in _selector_nodes:
		var selector: Dictionary = _selector_nodes[id]
		var index := int(state.get("selectors", {}).get(id, 0))
		selector.root.set_meta("selected_state", index)
		selector.pointer.position.x = (float(index) - float(selector.states.size() - 1) / 2.0) * 0.30
		for marker_index in range(selector.dots.size()):
			_glow(selector.dots[marker_index], LIGHT_COLOR, 0.8 if marker_index == index else 0.0)
	var powered: bool = state.emitter_powered
	if is_instance_valid(plate):
		Primitives.own_material(plate).albedo_color = Color("d4b876") if powered else Color("927e5a")
		_glow(_pad_ring, LIGHT_COLOR, 0.8 if powered else 0.0)
	for id: String in _source_nodes:
		var emitting := false
		for segment: Dictionary in state.optics.segments:
			if segment.get("emitter_id", "") == id:
				emitting = true
		_glow(_source_nodes[id], LIGHT_COLOR, 1.4 if emitting else 0.0)
	for id: String in _receiver_nodes:
		var received: bool = state.optics.signals.get(id, false)
		_glow(_receiver_nodes[id], LIGHT_COLOR, 1.2 if received else 0.0)
		for cable: MeshInstance3D in _receiver_cables.get(id, []):
			_glow(cable, LIGHT_COLOR if received else Color("718592"), 0.7 if received else 0.0)
	_present_props(state, immediate)
	_present_beacon(state)
	_wake = bool(state.objective_done)
	_present_follow(state, immediate)
	if _goal_piece != null and is_instance_valid(_bell):
		_goal_piece.set_lit(GoalPiece.lit(state), immediate or reduced_motion, actors)
		_goal_piece.present(state, immediate or reduced_motion, reduced_motion)
	_present_celebration(immediate)
	_present_beams(state.optics.segments)
	_face_hands(state, immediate)

## The pip that works a hand control turns to face it, so it stands beside
## it watching the pull (the engines have it work one from beside its solid
## footprint, core/solid_footprint.gd). Read from the snapshot alone: a
## control whose shown value changed (a lever, control, mirror or selector
## value), and the pip within its reach (the live one first; a memory works
## controls too). Presentation only.
func _face_hands(state: Dictionary, immediate: bool) -> void:
	var values: Dictionary = {}
	for key: String in ["levers", "controls", "mirrors", "selectors"]: values.merge(state.get(key, {}))
	var players: Dictionary = state.get("players", {})
	var active := str(state.get("active_slot", "p0"))
	for id: Variant in _hand_controls:
		var now: Variant = values.get(id)
		var was: Variant = _hand_values.get(id)
		_hand_values[id] = now
		if immediate or was == null or now == null or was == now: continue
		var control: Dictionary = _hand_controls[id]
		for slot: String in [active, "p1" if active == "p0" else "p0"]:
			var player: Variant = players.get(slot)
			if not actors.has(slot) or not RouteBarriers.at_control(control, player): continue
			var toward := Vector2(float(control.position_cm[0]) - float(player.x), float(control.position_cm[1]) - float(player.z))
			if not toward.is_zero_approx(): actors[slot].facing_target = atan2(toward.x, toward.y)
			break

## A solved stage makes both spirits jump, sparkle and smile, as in the other
## chapters. The physical worlds celebrate a committed stage themselves.
func _present_celebration(immediate: bool) -> void:
	for actor: SpiritVisual in actors.values(): actor.set_celebration(_wake, immediate, reduced_motion)

func _present_beams(segments: Array) -> void:
	while _beam_roots.size() < segments.size():
		var root := Node3D.new()
		root.name = "OpticalSegment%d" % _beam_roots.size()
		terrain.add_child(root)
		# Their own meshes: a beam's length is set on its mesh as it moves.
		var halo := mesh_node(Primitives.box_mesh(Vector3(0.07, 0.07, 1)), Color(1.0, 0.85, 0.57, 0.18), Vector3.ZERO, root)
		var core := mesh_node(Primitives.box_mesh(Vector3(0.022, 0.022, 1)), LIGHT_COLOR, Vector3.ZERO, root)
		_glow(halo, LIGHT_COLOR, 0.8)
		_glow(core, LIGHT_COLOR, 1.3)
		for side in [-1, 1]:
			var arrow := box(Vector3(0.026, 0.032, 0.15), LIGHT_COLOR, Vector3(side * 0.035, 0.015, 0.045), root)
			arrow.rotation.y = side * PI / 4.0
			_glow(arrow, LIGHT_COLOR, 1.0)
		_beam_roots.append(root)
	for index in range(_beam_roots.size()):
		var root: Node3D = _beam_roots[index]
		root.visible = index < segments.size()
		if not root.visible:
			continue
		var segment: Dictionary = segments[index]
		var height := _beam_height()
		# Endpoints are copied below, so an in-place simulation update cannot
		# make this comparison accidentally reuse stale geometry.
		if root.get_meta("from_cm",[]) == segment.from_cm and root.get_meta("to_cm",[]) == segment.to_cm and root.get_meta("beam_height",-INF) == height and root.get_meta("terrain_frame",Transform3D()) == terrain.global_transform:
			continue
		var from := point(segment.from_cm) + Vector3(0, height, 0)
		var to := point(segment.to_cm) + Vector3(0, height, 0)
		var length := from.distance_to(to)
		root.position = (from + to) / 2.0
		root.look_at(terrain.to_global(to), Vector3.UP)
		for child_index in [0, 1]:
			var child := root.get_child(child_index) as MeshInstance3D
			(child.mesh as BoxMesh).size.z = length
		for child_index in [2, 3]:
			root.get_child(child_index).visible = length >= 0.25
		root.set_meta("from_cm", segment.from_cm.duplicate())
		root.set_meta("to_cm", segment.to_cm.duplicate())
		root.set_meta("beam_height", height)
		root.set_meta("terrain_frame", terrain.global_transform)

func _bar_between(from: Vector3, to: Vector3, width: float, color: Color, parent: Node3D) -> MeshInstance3D:
	return Primitives.bar_between(from, to, width, Primitives.shared_material(color), parent)

func _glow(node: MeshInstance3D, color: Color, energy: float) -> void:
	Parts.glow(node, color, energy)

func _frame_camera() -> void:
	if not is_instance_valid(camera):
		return
	if _uses_scrolling_camera():
		_frame_follow()
		return
	# A higher, less oblique view keeps the short mirror-to-receiver segment
	# visible behind the mirror face without moving either optical endpoint.
	camera.position = _view_center + ViewFit.CAMERA_FROM
	camera.look_at(to_global(_view_center))
	camera.size = _view_size
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	if _frame_points.is_empty(): return
	# Fit the whole authored world (including its height) inside the space
	# between title and touch controls. Depth alone cannot fit a wide chapter.
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for corner: Vector3 in _frame_points:
		var relative := corner - _view_center
		var projected := Vector2(relative.dot(camera.basis.x), relative.dot(camera.basis.y))
		minimum = minimum.min(projected)
		maximum = maximum.max(projected)
	var viewport := get_viewport().get_visible_rect().size
	var aspect := maxf(viewport.x / maxf(viewport.y, 1.0), 1.0)
	var extent := maximum - minimum
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = maxf(extent.y / 0.66, extent.x / (aspect * 0.88))
	camera.h_offset = (minimum.x + maximum.x) / 2.0
	camera.v_offset = (minimum.y + maximum.y) / 2.0 - camera.size * 0.015

## The whole-archipelago frame holds still; the follow camera eases.
func _advance_camera(delta: float) -> void:
	if _uses_scrolling_camera(): super._advance_camera(delta)
	else: _frame_camera()

## A waiting spirit leans on the bell (or the goal standing in for it).
func _doze_anchors() -> Array[Node3D]:
	var anchors := super._doze_anchors()
	if is_instance_valid(_bell): anchors.append(_bell)
	return anchors

## Every stage builds the terrain again, so its marks fold with it.
func _marks_fold() -> bool:
	return true

## The physical chapters on this world name their own key (_chapter_key).
func _fold_key() -> String:
	return _chapter_key()

## Beams resize their parts by child index (_present_beams).
func _static_keep() -> Array:
	var keep := super._static_keep()
	keep.append_array(_beam_roots)
	return keep

func _process(delta: float) -> void:
	super._process(delta)
	_follow_lenses()

func _idle_card_frame() -> void:
	super._idle_card_frame()
	_follow_lenses()

func _follow_lenses() -> void:
	for lens: Node3D in _prop_nodes.values():
		var holder := str(lens.get_meta("holder_slot", ""))
		if actors.has(holder):
			lens.position = actors[holder].carry_point()
