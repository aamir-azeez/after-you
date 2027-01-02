extends "res://presentation/kit/pieces/piece.gd"
## World kit: a knee high rail along a floor's edge beside a cart's track (kit/pieces/cart.gd), with a small picket gate and a
## red lipped doorstep at each place the cart's deck comes to (assets/models/track_yard.glb). A gate is shut while the deck is
## away, so nobody stops at an edge for no reason they can see; its two leaves swing in over the floor.
##
## spans() reads where the rails go from the level alone: every floor within REACH_CM of a cart's track, every place its
## deck meets that floor. Drawn only: nothing here stops a pip (core/cooperative/navigation.gd does).
const Navigation = preload("res://core/cooperative/navigation.gd")
const REACH_CM := 200
const Models = preload("res://presentation/kit/models.gd")
const Track = preload("res://presentation/kit/cart_track.gd")
## The longest bay of bar from one post to the next, and how long the model's is (m).
const BAY := 2.0
## How far in from the edge the rail stands, and how far in the doorstep lies.
const IN := 0.06
const STEP_IN := 0.27
## Half a gate's model, and how far its leaves swing.
const GATE_HALF := 0.74
const SWING := 1.35
const OPEN_SECONDS := 0.35

## Each gate: {"leaves": [node, node], "turn": how far each swings, "stops": {stop id: true}, "open", "shown"}.
var _gates: Array[Dictionary] = []

## The rails of `level`'s floors along its carts' tracks: [{"floor", "height" cm, "runs": [[from, to], ...] (cm on the plan),
## "gates": [{"from", "to" (cm), "stops": [ids]}], "ends": [x, x] of the edge, "in": which way along z the floor lies}].
static func spans(level: Dictionary) -> Array:
	var bridges: Dictionary = {}
	for bridge: Dictionary in level.get("bridges", []): bridges[str(bridge.id)] = bridge
	var decks: Array = []
	for stage: Dictionary in level.get("stages", []):
		for platform: Dictionary in stage.get("platforms", []):
			for stop: String in platform.get("cart_cm", {}): decks.append(bridges[stop])
	var found: Array = []
	if decks.is_empty(): return found
	for floor: Dictionary in level.get("islands", []):
		var rect: Array = floor.rect_cm
		var side := _side(rect, decks)
		if side < 0: continue
		var edge := int(rect[side])
		var gates: Array = []
		for deck: Dictionary in decks:
			if absi(int(deck.height_cm) - int(floor.height_cm)) > Navigation.STEP_CM or int(deck.rect_cm[4 - side]) != edge: continue
			var from := maxi(int(deck.rect_cm[0]), int(rect[0]))
			var to := mini(int(deck.rect_cm[2]), int(rect[2]))
			if from >= to: continue
			var same: Array = gates.filter(func(gate: Dictionary) -> bool: return gate.from[0] == from and gate.to[0] == to)
			if same.is_empty(): gates.append({"from": [from, edge], "to": [to, edge], "stops": [str(deck.id)]})
			else: same[0].stops.append(str(deck.id))
		gates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.from[0] < b.from[0])
		var runs: Array = []
		var at := int(rect[0])
		for gate: Dictionary in gates:
			if gate.from[0] > at: runs.append([[at, edge], [gate.from[0], edge]])
			at = gate.to[0]
		if at < int(rect[2]): runs.append([[at, edge], [int(rect[2]), edge]])
		# A floor that goes on beside this one further back: the corner between them is railed too.
		for other: Dictionary in level.islands:
			if other.id == floor.id or int(other.height_cm) != int(floor.height_cm): continue
			for end: int in [0, 2]:
				if int(other.rect_cm[2 - end]) != int(rect[end]): continue
				var back := int(other.rect_cm[side])
				if (edge - back) * (1 if side == 3 else -1) > 0 and (edge - back) * (1 if side == 3 else -1) <= REACH_CM: runs.append([[int(rect[end]), back], [int(rect[end]), edge]])
		found.append({"floor": str(floor.id), "height": int(floor.height_cm), "runs": runs, "gates": gates, "ends": [int(rect[0]), int(rect[2])], "in": -1 if side == 3 else 1})
	return found

## Which of `rect`'s two long sides lies along the decks' track (3 near, 1 far), or -1 for neither.
static func _side(rect: Array, decks: Array) -> int:
	for deck: Dictionary in decks:
		if int(deck.rect_cm[2]) <= int(rect[0]) or int(deck.rect_cm[0]) >= int(rect[2]): continue
		var near := int(deck.rect_cm[1]) - int(rect[3])
		if near >= 0 and near <= REACH_CM: return 3
		var far := int(rect[1]) - int(deck.rect_cm[3])
		if far >= 0 and far <= REACH_CM: return 1
	return -1

## The rail `span` (spans()) under `parent`.
static func build(span: Dictionary, parent: Node3D) -> RefCounted:
	var piece: RefCounted = new()
	piece.style = "edge_rail"
	piece._root("EdgeRail_" + str(span.floor), Vector3(0, float(span.height) / 100.0, 0), parent, false)
	for run: Array in span.runs: piece._run(_at(run[0]), _at(run[1]), float(span["in"]))
	for gate: Dictionary in span.gates: piece._gate(gate, span)
	piece._pose()
	return piece

## Every gate at one of `stops` (stop ids) stands open, the others shut.
func set_open(stops: Array, immediate: bool = false) -> void:
	for gate: Dictionary in _gates:
		gate.open = stops.any(func(stop: String) -> bool: return gate.stops.has(stop))
		if immediate: gate.shown = 1.0 if gate.open else 0.0
	if immediate: _pose()

func moving() -> bool:
	return _gates.any(func(gate: Dictionary) -> bool: return gate.shown != (1.0 if gate.open else 0.0))

func advance(delta: float) -> void:
	for gate: Dictionary in _gates: gate.shown = move_toward(float(gate.shown), 1.0 if gate.open else 0.0, maxf(delta, 0.0) / OPEN_SECONDS)
	_pose()

func moving_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = []
	for gate: Dictionary in _gates: parts.append_array(gate.leaves)
	return parts

static func _at(spot: Array) -> Vector3:
	return Vector3(float(spot[0]) / 100.0, 0, float(spot[1]) / 100.0)

func _run(from: Vector3, to: Vector3, inward: float) -> void:
	var along := to - from
	var long := along.length()
	# A stretch along the track stands a little in from the edge; one round a corner keeps to it.
	var at := from + (Vector3(0, 0, inward * IN) if absf(along.x) > absf(along.z) else Vector3.ZERO)
	var bays := maxi(1, roundi(long / BAY))
	for index: int in bays:
		var bay := Models.still(Track.YARD, "rail_bay", Track.Yard.COLORS, root, false)
		bay.position = at + along * index / bays
		bay.rotation.y = -atan2(along.z, along.x)
		bay.scale.x = long / bays / (BAY - 0.01)
	Parts.box(Vector3(0.13, 0.44, 0.13), Track.Yard.COLORS.wood, at + along + Vector3(0, 0.19, 0), root)

func _gate(gate: Dictionary, span: Dictionary) -> void:
	var inward := float(span["in"])
	var from := _at(gate.from)
	var to := _at(gate.to)
	var half := (to.x - from.x) * 0.5
	var step := Models.still(Track.YARD, "step", Track.Yard.COLORS, root, false)
	step.position = (from + to) * 0.5 + Vector3(0, 0.03, inward * STEP_IN)
	step.scale = Vector3(half / 0.70, 1, -inward)
	if inward > 0.0: step.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3(half / 0.70, 1, 1)), step.position)
	var leaves: Array[Node3D] = []
	for side: int in [0, 1]:
		var leaf: Node3D = Models.moving(Track.YARD, "gate_left" if side == 0 else "gate_right", Track.Yard.COLORS, root, false)
		leaf.name = "GateLeaf"
		leaf.position = (from if side == 0 else to) + Vector3(0, 0, inward * IN)
		leaf.scale.x = half / GATE_HALF
		leaves.append(leaf)
	var stops: Dictionary = {}
	for stop: String in gate.stops: stops[stop] = true
	_gates.append({"leaves": leaves, "turn": [-inward * SWING, inward * SWING], "stops": stops, "open": false, "shown": 0.0})

func _pose() -> void:
	for gate: Dictionary in _gates:
		for side: int in [0, 1]:
			var leaf: Node3D = gate.leaves[side]
			leaf.basis = Basis(Vector3.UP, float(gate.turn[side]) * smoothstep(0.0, 1.0, float(gate.shown))).scaled_local(Vector3(leaf.scale.x, 1, 1))
