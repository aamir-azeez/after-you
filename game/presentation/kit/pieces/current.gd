extends "res://presentation/kit/pieces/piece.gd"
## World kit: a current's legs (rules 20, core/physical/carried_items.gd) in one
## of its styles (content/dressing/prop_styles.gd "current"; piece_styles.gd
## picks which: a pin by the stage's first leg's `from` spot id, then by its
## control id, then the dressing's pick).
##
##   "ripples": short flat dashes on the water along each leg (the default).
##   "chevrons": small arrowheads pointing the way the leg carries.
##   "bucket" and "sack": a hoist for a leg that lifts an item up to another floor (a
##       wheel winding a bucket up to a ledge): a rope line overhead from a
##       post beside the leg's start to one beside its end, a cream ring on
##       the floor at the start where the item goes in, and a wide bucket
##       (models/hoist_bucket.py) on a trolley that runs along the line. While
##       the leg runs (its wheel shows its value, its `when` holds and its
##       `stop` does not) the bucket is wound up off the start, across under
##       the line and set down at the end; otherwise it rides back down to
##       the start. An item resting in it rides with it (carry). "sack" is
##       the same hoist with a burlap sling (models/hoist_sack.py) hung from
##       the trolley's iron hook, and a hook post at the start: the sack lift
##       the old mill's winding board and gate board haul. Either starts quickly
##       and coasts the rest of the way (coast). A crank always winds its rope
##       in and pulls the hoist out: from a crank nearer the start the rope runs
##       out over the line, round the end's wheel and back to the trolley (_loop).
##       That same rope runs on over the start to a stone on the start's post,
##       which rises as the hoist goes and draws it home when let go.
##   a space set's "pan" (content/space/sets.gd): a frying pan on a spring at a wound leg's start.
##       What nobody caught lands in it, and the pan flips it back to the leg's end.
##
## Each marks leg is a row of marks from its start to its end, laid on the water
## only: never on a floor, a crossing or a wall it passes over (the world's
## `keep` says where water shows). A leg on a body of water rides that body's
## level (set_level, called by the water kit's ride), so its marks sit on the
## water at every level.
## A leg whose wheel shows its value (the way the water runs now) is bright;
## the others are faint, so the screen shows where a float would go before the
## wheel turns. Every leg has its bright and faint rows built once; set_controls
## shows one of each, so a leg's two rows are its moving parts.
## A bucket's pose is a function of how far along its path it is (0 at the
## start, 1 at the end). A wound leg's (no wheel) is the sim's own: the
## snapshot's "hoists" has its ticks along, out of the leg's "ticks"
## (CarriedItems.hoist_ticks), and it is drawn right there on every present, so
## live play, the memory and a replay show it where the sim has it. A wheel
## leg's runs toward where the snapshot says at BUCKET_SPEED, and an immediate
## present snaps it.
## A marks leg carries its items on a raft (add_rafts): an item resting at a
## leg's end spot is drawn on a little log raft, and when the snapshot has it
## at another end spot the raft glides there in a straight line along the leg
## at RAFT_SPEED, never jumping. A leg's end spots lie on open water (a spot
## beside a floor is a mooring, 44 cm off its edge: tests/float_paths.gd keeps
## every end spot and every glide clear of floors), so the raft always sits on
## the water, bobbing with its deck clear of it (kit/floats.gd). Once it has
## shown it stays: taken off, the empty raft finishes its glide and rests
## moored at its end, and only a raft that carries its item away for good
## (a leg that loses it) fades into the fog. An immediate present snaps it, so
## live play, the memory and a replay show it the same.
const LazyScripts = preload("res://services/lazy_scripts.gd")
const Seven = preload("res://core/journey/seven_mechanisms.gd")
const CarriedItems = preload("res://core/physical/carried_items.gd")
const Models = preload("res://presentation/kit/models.gd")
const Primitives = preload("res://presentation/kit/primitives.gd")
const Floats = preload("res://presentation/kit/floats.gd")
const WaterlineFoam = preload("res://presentation/kit/waterline_foam.gd")
const Fade = preload("res://presentation/kit/fade.gd")
const PairTags = preload("res://presentation/kit/pair_tags.gd")
const CarriedItemKit = preload("res://presentation/kit/pieces/carried_item.gd")
const StaticBatch = preload("res://presentation/kit/static_batch.gd")
const DriveLine = preload("res://presentation/kit/drive_line.gd")
const STYLES := ["ripples", "chevrons", "bucket", "sack", PAN]
## The styles that are a hoist, each with the model and part that hangs from
## the trolley and the colours of the model's slots.
const HOISTS := {
	"bucket": {"model": "res://assets/models/hoist_bucket.glb", "part": "hoist_bucket", "colors": {"bucket_wood": Color("a07850"), "metal": Parts.IRON, "wood": Parts.TIMBER}},
	"sack": {"model": "res://assets/models/hoist_sack.glb", "part": "hoist_sack", "colors": {"sack": Color("b99d6a"), "rope": Color("8a6a43")}},
	PAN: {},
}
const SpaceSet = preload("res://presentation/kit/space_set.gd")
const Sets = preload("res://content/space/sets.gd")
## The style every set's pan is drawn in.
const PAN := "sprung_pan"
## A flipped item's arc over the line from the pan to its leg's end (m), and its
## kick: the share of the flight it lasts, how far it jumps (m) and tips (radians).
const FLIP := 1.7
const KICK := Vector3(0.16, 0.09, 0.32)
## The styles that lay marks on the water.
const MARKS := ["ripples", "chevrons"]
## How far apart the marks stand along a leg (m), and how far in from its ends.
const SPACING := 0.3
const INSET := 0.18
const LIVE := Color("eef6f2")
const FAINT := Color("8fb3b4")
## A mark's middle over its leg's water (m), clear of the rings and foam. The
## bright row stands LIVE_LIFT over the faint one, so the two rows never
## share a face.
const MARK_HEIGHT := 0.035
const LIVE_LIFT := 0.012

## A bucket's model (tools/blender/models/hoist_bucket.py) and its colours.
const HOIST := "res://assets/models/hoist_bucket.glb"
const HOIST_COLORS := {"bucket_wood": Color("a07850"), "metal": Parts.IRON, "wood": Parts.TIMBER}
const ROPE := Parts.ROPE_PALE
## The line stands this far over the higher of its two floors (a pip passes under it with an item over its head), the bucket
## travels this far over it (clear of the higher floor's edge), and the posts
## stand this far beside the line (m).
const LINE_OVER := 1.5
const TRAVEL_OVER := CarriedItems.HOIST_OVER_CM / 100.0
const POST_SIDE := 0.5
const POST := 0.09
## A hoist's pulley block and rope take up this much (m) under its line: its letters hang lower.
const BLOCK_UNDER := 0.3
## The steps a rope's quarter turn round a wheel is laid in.
const BEND := 4
## The wheel on a windlass's mast is the drive line's disc (kit/drive_line.gd tie_windlass): the rope's middle round it (m).
## A mast's wheel stands this much (m) over the line, so what turns it (a drive line's branch) clears a water wheel's top.
const MAST_RISE := 0.22
const MAST_ROLL := DriveLine.DISC_R + ROPE_RADIUS
## A rope out from a crank further than this (m) along the line from its start meets it on a post of its own.
const GUIDE_APART := 1.0
## The share of its time a hoist takes to get up to speed; from there it slows down all the way to its end.
const PUSH := 0.15
## How round its path turns from going up to going across (m).
const TURN := 0.25
## The stone that draws a hoist home: its size and how far it stays over its post's foot and under its wheel (m).
const WEIGHT := Vector3(0.2, 0.24, 0.2)
const WEIGHT_CLEAR := 0.05
## Where the bucket's rope ties on: its bail's top over its foot, and the
## trolley's hook under the line (m, models/hoist_bucket.py).
const BAIL_TOP := 0.36
const HOOK := 0.205
const ROPE_RADIUS := 0.012
## The iron wheels its rope runs over (m), and the rope's own middle round one.
const WHEEL_RADIUS := 0.07
const WHEEL_THICK := 0.03
const ROLL := WHEEL_RADIUS + ROPE_RADIUS
## How fast a bucket runs along its path (m/s): up, across and down (the
## sim's own pace for a wound leg, CarriedItems.hoist_ticks).
const BUCKET_SPEED := CarriedItems.HOIST_CM_A_SECOND / 100.0
## An item rides on the bucket's floor, this far over its foot (m).
const SEAT := 0.02
## The ring where the item goes in (m), when the leg gives no radius.
const RING := 0.3
## How fast a raft drifts along its leg (m/s).
const RAFT_SPEED := 2.4
## A leg whose `stop` can hold has a sluice gate across it (the pad's gate
## look, Parts.sluice_gate): its plank stands up in the water while the stop
## holds and the leg is shut, and sinks out of sight under the water when it
## is open. This wide, this far past the open water's start, this deep under
## the water when open (m), and the seconds it takes to move.
const GATE_WIDTH := 1.2
const GATE_SPAN := 0.35
const GATE_SUNK := -0.2
const GATE_TALL := 0.62
const GATE_TIME := 0.5
## A raft's swept footprint is taken every this far along its glide (m).
const RAFT_SWEEP_STEP := 0.2
## The gate stands at least this far (m) from the leg's start, past the raft moored there.
const MOORED_CLEAR := 1.0
## A raft carrying its item along a leg that loses it fades out over the last
## this many metres of the drift, into the fog (the item with it).
const LOST_FADE := 2.0

## [{"control", "value", "live": Node3D, "faint": Node3D}] per marks leg;
## [{"control", "value", "when", "stop", "from_id", "to_id", "start", "end",
## "line", "travel", "trolley", "bucket", "rope", "shown", "target", "ticks",
## "wheels", "winders", "side"}] per bucket leg ("ticks": a wound leg's path in sim ticks,
## else 0; "wheels": the wheel at each end of its line; "winders": pad id -> the
## crank pad whose wind() follows the bucket, tie_winders; "side": the way from its line to its posts; with a mast also "mast", with a stone "weight").
var _legs: Array = []
## A bucket style's stage (Seven.predicate reads its pads and controls) and
## whether its controls are open to either pip.
var _stage: Dictionary = {}
var _open := false
## Item id -> the bucket leg it rides in now.
var _riders: Dictionary = {}
## A marks style's rafts: item id -> {"piece": its raft, "at": where the raft
## is (the parent's space), "target": the end spot it drifts to, "on": whether
## it carries the item now, "shown": whether it has appeared (it stays once it
## has)}; and each end spot id -> its place.
var _rafts: Dictionary = {}
var _spots: Dictionary = {}
## A marks style's raft glides: [[from, to]] (the parent's space), one per leg.
var _runs: Array = []
## The end spots of the legs that lose their item (spot id -> true).
var _lost: Dictionary = {}
var _clock := 0.0

## A current in `current_style` under `parent`: `legs` as [{"from": Vector3,
## "to": Vector3, "control_id", "value"}] in the parent's space (a bucket leg
## also "from_id" and "to_id", its spots, "when" and "stop" as the stage
## gives them, and a wound one "ticks", CarriedItems.hoist_ticks). `keep`
## (Callable(Vector3) -> bool, in the parent's space) says where a mark may lie: over open water; an empty one keeps every mark.
## `stage` is the stage the legs belong to, read by a bucket's `when` and `stop`.
static func build(current_style: String, legs: Array, parent: Node3D, keep: Callable = Callable(), stage: Dictionary = {}) -> RefCounted:
	var piece: RefCounted = LazyScripts.fetch("res://presentation/kit/pieces/current.gd").new()
	piece._keep = keep
	piece._stage = stage
	piece._open = stage.get("pressure_pads", []).any(func(pad: Dictionary) -> bool: return str(pad.get("owner_slot", "")).is_empty())
	if Sets.fits("current", current_style):
		piece._pan = Sets.row(current_style).pan
		piece._pan_kind = current_style
		current_style = PAN
	piece._make(current_style if current_style in STYLES else "ripples", legs, parent)
	return piece

var _keep: Callable
## A space set's pan: its row's "pan" and its kind.
var _pan: Dictionary = {}
var _pan_kind := ""
var _shown: Array = []

func _make(current_style: String, legs: Array, parent: Node3D) -> void:
	style = current_style
	_root("Current", Vector3.ZERO, parent, false)
	anchor = root
	for index in range(legs.size()):
		var leg: Dictionary = legs[index]
		var entry := {"control": str(leg.control_id), "value": str(leg.value)}
		for key: String in ["from_id", "to_id"]:
			if not style in HOISTS and not str(leg.get(key, "")).is_empty(): _spots[str(leg[key])] = leg.from if key == "from_id" else leg.to
		if not style in HOISTS and bool(leg.get("loses", false)): _lost[str(leg.get("to_id", ""))] = true
		if not style in HOISTS: _runs.append([leg.from, leg.to])
		# The wheel that turns a marks leg shows on the water itself: its marks light
		# up the way it runs, so no link is drawn to it (kit/control_links.gd shown_by).
		if not style in HOISTS and not str(leg.get("from_id", "")).is_empty() and not str(leg.get("control_id", "")).is_empty(): _shown.append([str(leg.control_id), "current:" + str(leg.from_id)])
		if style in HOISTS:
			_legs.append(_hoist(index, leg, entry))
			continue
		for shade: String in ["live", "faint"]:
			var row := Node3D.new()
			row.name = "Leg%d_%s" % [index, shade]
			root.add_child(row)
			_lay(row, leg.from, leg.to, LIVE if shade == "live" else FAINT, LIVE_LIFT if shade == "live" else 0.0)
			entry[shade] = row
		(entry.live as Node3D).visible = false
		if not (leg.get("stop", {}) as Dictionary).is_empty(): _gate(leg, entry)
		_legs.append(entry)

## The sluice gate across a marks leg that can be stopped: where the leg is
## first over open water, past the raft moored at its start, turned across the
## leg. Written into `entry` as "stop", "gate" (the gate's node), "plank" and
## "gate_shown" (0 open to 1 shut) with "gate_target"; none when the leg has no
## open water to stand it in.
func _gate(leg: Dictionary, entry: Dictionary) -> void:
	var from: Vector3 = leg.from
	var flat := Vector3(leg.to.x - from.x, 0, leg.to.z - from.z)
	var length := flat.length()
	if length < 0.01: return
	var along := flat / length
	var side := Vector3(-along.z, 0, along.x)
	var reach := MOORED_CLEAR
	while reach < length - GATE_SPAN:
		var at := from + along * reach
		if _afloat(at) and _afloat(at + side * GATE_WIDTH * 0.5) and _afloat(at - side * GATE_WIDTH * 0.5) and _afloat(at + along * GATE_SPAN):
			var gate := Node3D.new()
			gate.name = "Gate%s" % str(leg.control_id)
			gate.position = Vector3(at.x + along.x * GATE_SPAN, from.y, at.z + along.z * GATE_SPAN)
			gate.basis = Basis(Vector3.UP, atan2(-side.z, side.x))
			root.add_child(gate)
			# Its plank foams where it breaks the water while it sinks or rises (kit/waterline_foam.gd), in the gate's frame
			# whose origin is the surface.
			var foam := WaterlineFoam.build(gate, "GateFoam")
			foam.line(Vector3(0.0, WaterlineFoam.FOAM_LIFT, 0.0), GATE_WIDTH - 0.12, 0.0)
			entry.merge({"from_id": str(leg.get("from_id", "")), "stop": leg.stop, "gate": gate, "plank": Parts.sluice_gate(GATE_WIDTH, Vector3.ZERO, gate, GATE_TALL), "foam": foam, "gate_shown": 0.0, "gate_target": 0.0})
			_pose_gate(entry)
			return
		reach += 0.1

## Every post a letter can hang on, for kit/pair_tags.gd: {ids (what it stands for: "stop:<spot>" for a sluice
## gate's, "current:<spot>" for the one a hoist's load leaves from), node, at (its foot, in the node's space), post}.
func letter_posts() -> Array:
	var found: Array = []
	for leg: Dictionary in _legs:
		if leg.has("gate"): found.append({"ids": ["stop:" + str(leg.from_id)], "node": leg.gate, "at": Vector3(GATE_WIDTH * 0.5 - 0.03, 0, 0), "post": {"top": GATE_TALL, "radius": 0.03}})
		if leg.has("trolley"): found.append({"ids": ["current:" + str(leg.from_id)], "node": root, "at": leg.start + leg.side * POST_SIDE, "post": {"top": float(leg.line) - BLOCK_UNDER, "radius": POST * 0.5}})
	return found

## Puts a leg's gate plank where `gate_shown` has it.
func _pose_gate(entry: Dictionary) -> void:
	var plank_y := lerpf(GATE_SUNK, Parts.SLUICE_SHUT, float(entry.gate_shown))
	(entry.plank as Node3D).position.y = plank_y
	(entry.foam as RefCounted).surface(0.0, plank_y + Parts.SLUICE_PLANK_HEIGHT * 0.5, plank_y - Parts.SLUICE_PLANK_HEIGHT * 0.5)

## One bucket leg: its posts, line and ring (still, folded with the scenery)
## and its trolley, hanging rope and bucket (moving), the bucket at the start.
func _hoist(index: int, leg: Dictionary, entry: Dictionary) -> Dictionary:
	var start: Vector3 = leg.from
	var end: Vector3 = leg.to
	var line_y := maxf(start.y, end.y) + LINE_OVER
	entry.merge({"when": leg.get("when", {}), "stop": leg.get("stop", {}), "from_id": str(leg.get("from_id", "")), "to_id": str(leg.get("to_id", "")),
		"start": start, "end": end, "line": line_y, "travel": maxf(start.y, end.y) + TRAVEL_OVER, "shown": 0.0, "target": 0.0, "ticks": int(leg.get("ticks", 0)), "wheels": [], "winders": {}})
	if style == PAN:
		var seat_at := Node3D.new()
		seat_at.name = "Flip%d" % index
		root.add_child(seat_at)
		entry["bucket"] = seat_at
		var set_script := Sets.of(_pan_kind)
		Models.still(set_script.MODEL, str(_pan.spring), set_script.COLORS, root).position = start
		var pan := Node3D.new()
		pan.name = "Pan%d" % index
		root.add_child(pan)
		# The handle points away from where it throws.
		var away := atan2(-(start.z - end.z), start.x - end.x)
		SpaceSet.build(pan, {"kind": _pan_kind, "whole": true}, 1.0, true)
		pan.get_child(0).rotation.y = away - float(_pan.handle)
		entry["pan"] = pan
		_pose(entry)
		return entry
	var rig := Node3D.new()
	rig.name = "Hoist%d" % index
	root.add_child(rig)
	var flat := Vector3(end.x - start.x, 0, end.z - start.z)
	var along := flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	# The posts stand beside the line, on the camera's right or, for a line
	# across the screen, behind it, so neither hides the bucket.
	var side := Vector3(-along.z, 0, along.x)
	if side.x - side.z < 0.0: side = -side
	entry.side = side
	for point: Vector3 in [start, end]:
		var foot := point + side * POST_SIDE
		var tall := line_y + 0.1 - point.y
		Parts.box(Vector3(POST, tall, POST), Parts.TIMBER, foot + Vector3(0, tall / 2.0, 0), rig)
		Parts.box(Vector3(0.2, 0.06, 0.2), Parts.STONE, foot + Vector3(0, 0.03, 0), rig)
		# The arm from the post's top out over the line's end, and its wheel.
		_arm(foot, point, line_y + 0.06, rig)
		var wheel := _wheel(Vector3(point.x, line_y + 0.06, point.z), side, rig)
		entry.wheels.append(wheel)
	# The line from wheel to wheel.
	var span := Vector3(end.x - start.x, 0, end.z - start.z)
	if span.length() > 0.01:
		var line := Primitives.mesh_node(Primitives.shared_mesh("cylinder", ROPE_RADIUS, span.length(), ROPE_RADIUS), Primitives.shared_material(ROPE), Vector3(start.x, line_y, start.z) + span / 2.0, rig)
		line.basis = Basis(Quaternion(Vector3.UP, span.normalized()))
	# The cream ring where the item goes in.
	Parts.ring(float(leg.get("radius", RING)), Parts.CREAM, start + Vector3(0, 0.03, 0), rig)
	if style == "sack": _hook_post(start, side, rig)
	var trolley := Models.moving(HOIST, "hoist_trolley", HOIST_COLORS, root, false)
	trolley.name = "HoistTrolley%d" % index
	trolley.basis = Basis(Vector3.UP, atan2(along.x, along.z))
	var hung: Dictionary = HOISTS[style]
	var bucket := Models.moving(str(hung.model), str(hung.part), hung.colors, root, false)
	# Its bail across the screen, the way a bucket is drawn.
	bucket.name = "HoistBucket%d" % index
	var rope := Primitives.mesh_node(Primitives.shared_mesh("cylinder", ROPE_RADIUS, 1.0, ROPE_RADIUS), Primitives.shared_material(ROPE), Vector3.ZERO, root)
	rope.name = "HoistRope%d" % index
	entry.merge({"trolley": trolley, "bucket": bucket, "rope": rope})
	_pose(entry)
	# The carriage, what hangs from it and its rope move on their own; the rig stands.
	for part: Node3D in [trolley, bucket, rope, rig]: ContactShadows.raised(part)
	return entry

## A post's arm at height `y` from over `foot` to over `to`.
func _arm(foot: Vector3, to: Vector3, y: float, parent: Node3D) -> void:
	var out := Vector3(foot.x - to.x, 0, foot.z - to.z)
	Parts.box(Vector3(0.07, 0.07, out.length() + 0.08), Parts.TIMBER_DARK, Vector3((foot.x + to.x) / 2.0, y, (foot.z + to.z) / 2.0), parent).basis = Basis(Vector3.UP, atan2(out.x, out.z))

## An iron wheel for the rope at `at`, turning about `axis`.
func _wheel(at: Vector3, axis: Vector3, parent: Node3D) -> MeshInstance3D:
	var wheel := Primitives.mesh_node(Primitives.shared_mesh("cylinder", WHEEL_RADIUS, WHEEL_THICK, WHEEL_RADIUS), Primitives.shared_material(Parts.IRON), at, parent)
	wheel.basis = Basis(Quaternion(Vector3.UP, axis))
	return wheel

## Joins each crank pad (kit/pieces/pad.gd, "crank" or "crank_board") a hoist
## leg waits on to that leg: a rope from the pad's drum up over the line's end
## wheel and on as the line, the trolley's rope and the bail: one rope from the
## winder to what it winds, so it needs no pipe, and the drum winds it in just as the
## bucket goes out, whatever moves it. `pads` maps
## pad id -> pad piece. The legs' [pad, "current:<start spot>"] pairs it
## joined are in shown().
func tie_winders(pads: Dictionary) -> void:
	for leg: Dictionary in _legs:
		if not leg.has("trolley"): continue
		var ids: Array = []
		_pads_of(leg.get("when", {}), ids)
		for id: String in ids:
			var pad: Variant = pads.get(id)
			if pad == null or pad.style not in ["crank", "crank_board"]: continue
			var top: Vector3 = pad.rope_point()
			pad.drive()
			leg.winders[id] = pad
			pad.wind(0.0)
			if not leg.has("weight"): _hang_weight(leg)
			_shown.append([id, "current:" + str(leg.from_id)])
			# The drum pulls the hoist to its end: straight from there when the crank stands nearer the end, else by way of the
			# end's wheel and back.
			if Vector2(leg.end.x - top.x, leg.end.z - top.z).length() > Vector2(leg.start.x - top.x, leg.start.z - top.z).length():
				_loop(id, leg, pad)
				continue
			if pad.masted and _mast(id, leg, pad): continue
			if pad.style == "crank_board":
				_over_post(id, leg, pad)
				continue
			# It lands where the line leaves that wheel (the wheel's underside), so
			# drum, wheel, line, trolley and the rope down to the bail read as one rope.
			var span := Vector3(leg.end.x, float(leg.line), leg.end.z) - top
			var rope := Primitives.mesh_node(Primitives.shared_mesh("cylinder", ROPE_RADIUS, span.length(), ROPE_RADIUS), Primitives.shared_material(ROPE), top + span / 2.0, root)
			rope.name = "WinderRope_" + id
			rope.basis = Basis(Quaternion(Vector3.UP, span.normalized()))

## A crank's rope to a hoist whose start is the nearer: up a post of the windlass, over the pips' heads to a flat wheel at
## the line across from the drum (on the start's own post when that is near), out along the line just over it, round the
## end's wheel and back underneath as the line to the trolley: a washing line. The line lies along the drum and behind it;
## a crank that stands otherwise sends its rope straight up to the flat wheel.
func _loop(id: String, leg: Dictionary, pad: RefCounted) -> void:
	var line_y := float(leg.line)
	var over := line_y + ROLL * 2.0
	var along := Vector3(leg.end.x - leg.start.x, 0, leg.end.z - leg.start.z).normalized()
	var line := Vector3(leg.start.x, over, leg.start.z)
	var up: Vector3 = pad.rope_point()
	var gone := (up - line).dot(along)
	var toward := Vector3(up.x - line.x, 0, up.z - line.z) - along * gone
	toward = toward.normalized()
	var rig := Node3D.new()
	rig.name = "Loop_" + id
	root.add_child(rig)
	var points := PackedVector3Array([up])
	if pad.style == "crank_board" and absf(along.z) < 0.001 and toward.z > 0.9:
		var drum: Vector3 = pad.windlass()
		var x: float = drum.x - along.x * pad.COIL_HALF
		points = _rise(pad, x)
		var top := Vector3(x, over - ROLL, drum.z + pad.coil_radius() - ROLL)
		_wheel(top, Vector3.RIGHT, rig)
		var post: float = drum.x - along.x * pad.WINDLASS_POST
		var foot: float = pad.at.y + pad.WINDLASS_TALL
		Parts.box(Vector3(0.05, over - foot, 0.05), Parts.TIMBER_DARK, Vector3(post, (over + foot) / 2.0, drum.z), rig)
		Parts.rod(0.014, absf(post - x) + WHEEL_THICK, Parts.IRON, Vector3((post + x) / 2.0, top.y, top.z), rig).basis = Basis(Quaternion(Vector3.UP, Vector3.RIGHT))
		for step: int in range(BEND + 1):
			var angle := PI / 2.0 * step / BEND
			points.append(top + (toward * cos(angle) + Vector3(0, sin(angle), 0)) * ROLL)
		gone = (points[-1] - line).dot(along)
	# The flat wheel, under an arm of its own.
	var side: Vector3 = leg.side
	var apart := gone > GUIDE_APART
	var centre := line + along * (gone + ROLL if apart else 0.0) + toward * ROLL
	var stand := line + along * (centre - line).dot(along) + side * POST_SIDE
	var low: float = pad.at.y if apart else line_y + 0.1
	_wheel(centre, Vector3.UP, rig)
	_arm(stand, centre, over + 0.08, rig)
	Parts.rod(0.014, 0.06, Parts.IRON, centre + Vector3(0, 0.03, 0), rig).basis = Basis()
	Parts.box(Vector3(POST, over + 0.12 - low, POST), Parts.TIMBER, Vector3(stand.x, (over + 0.12 + low) / 2.0, stand.z), rig)
	if apart: Parts.box(Vector3(0.2, 0.06, 0.2), Parts.STONE, Vector3(stand.x, low + 0.03, stand.z), rig)
	for step: int in range(BEND + 1):
		var angle := PI / 2.0 * step / BEND
		points.append(centre - (along * cos(angle) + toward * sin(angle)) * ROLL)
	# Round the end's wheel, which hangs just high enough to have the line under it and this over it.
	var wheel: Node3D = leg.wheels[1]
	wheel.position.y = line_y + ROLL
	for step: int in range(BEND * 2 + 1):
		var angle := PI * step / (BEND * 2)
		points.append(wheel.position + (along * sin(angle) + Vector3(0, cos(angle), 0)) * ROLL)
	_winder_rope(id, points)
	ContactShadows.raised(rig)

## A crank board's rope from under the turns lying on its drum up to the drum's front, at `x` along it.
func _rise(pad: RefCounted, x: float) -> PackedVector3Array:
	var drum: Vector3 = pad.windlass()
	var points := PackedVector3Array()
	for step: int in range(pad.COIL_TUCK, -1, -1):
		var angle: float = TAU * step / pad.COIL_STEPS
		points.append(Vector3(x, drum.y, drum.z) + Vector3(0, -sin(angle), cos(angle)) * pad.coil_radius(float(step) / pad.COIL_TUCK))
	return points

func _winder_rope(id: String, points: PackedVector3Array) -> void:
	Primitives.mesh_node(LazyScripts.fetch("res://presentation/kit/control_links.gd").rope_mesh(points, ROPE_RADIUS), Primitives.shared_material(ROPE), Vector3.ZERO, root).name = "WinderRope_" + id

## A crank board's rope to the end of `leg`'s line by way of a mast: the windlass's post on the hoist's side
## goes on up to a wheel that turns with the drum, the rope rises off the drum's front, over it, level over the pips' heads, and round the
## line's own end wheel, laid flat past the line's end, onto the line. False (nothing built) when the line does not
## run square to the drum, or ends too near the rope for that wheel.
func _mast(id: String, leg: Dictionary, pad: RefCounted) -> bool:
	var line_y := float(leg.line)
	var near: Vector3 = leg.end
	var far: Vector3 = leg.start
	var on := Vector3(near.x - far.x, 0, near.z - far.z).normalized()
	var drum: Vector3 = pad.windlass()
	var rope_z: float = drum.z + pad.coil_radius()
	if absf(on.x) > 0.001 or (rope_z - near.z) * on.z < ROLL + WHEEL_RADIUS: return false
	var way := signf(near.x - drum.x)
	var over := Vector3(drum.x + way * pad.WINDLASS_POST, line_y + MAST_RISE - MAST_ROLL, rope_z)
	var rig := Node3D.new()
	rig.name = "Mast_" + id
	root.add_child(rig)
	var foot: float = pad.at.y + pad.WINDLASS_TALL
	var tall := line_y + MAST_RISE + 0.05
	Parts.box(Vector3(0.05, tall - foot, 0.05), Parts.TIMBER_DARK, Vector3(over.x, (tall + foot) / 2.0, drum.z), rig)
	var turning := Node3D.new()
	turning.name = "MastWheel_" + id
	turning.position = over
	root.add_child(turning)
	leg.mast = {"node": turning, "drum": pad.pull_part(), "rate": way * pad.coil_radius() / MAST_ROLL}
	# The line's end wheel, on an arm out past the line's end.
	var turn := Vector3(near.x - way * ROLL, line_y, rope_z - on.z * ROLL)
	var wheel: Node3D = leg.wheels[1]
	wheel.position = turn
	wheel.basis = Basis()
	Parts.box(Vector3(0.06, 0.06, absf(turn.z - near.z) + 0.05), Parts.TIMBER_DARK, Vector3(turn.x, line_y + 0.06, (turn.z + near.z + on.z * 0.05) / 2.0), rig)
	Parts.rod(0.014, 0.08, Parts.IRON, turn + Vector3(0, 0.02, 0), rig).basis = Basis()
	# It comes up out of the turns lying on the drum.
	var points := _rise(pad, over.x - way * MAST_ROLL)
	for step: int in range(BEND + 1):
		var angle := PI / 2.0 * step / BEND
		points.append(over + Vector3(-way * cos(angle), sin(angle), 0) * MAST_ROLL)
	for step: int in range(BEND + 1):
		var angle := PI / 2.0 * step / BEND
		points.append(turn + Vector3(way * sin(angle), 0, on.z * cos(angle)) * ROLL)
	points.append(Vector3(near.x, line_y, near.z))
	_winder_rope(id, points)
	ContactShadows.raised(rig)
	return true

## A crank board's rope to the end of `leg`'s line where no mast fits (the line runs aslant): it rises off the drum
## beside the windlass's post on the hoist's side, rolls over a small wheel up that post at the line's own height, over
## the head of a pip carrying anything, and runs level to the end's wheel.
func _over_post(id: String, leg: Dictionary, pad: RefCounted) -> void:
	var line_y := float(leg.line)
	var drum: Vector3 = pad.windlass()
	var way := signf(leg.end.x - drum.x)
	var up := Vector3(drum.x + way * (pad.WINDLASS_POST - ROLL), line_y - ROLL, drum.z + pad.coil_radius())
	var span := Vector3(leg.end.x, line_y, leg.end.z)
	var toward := Vector3(span.x - up.x, 0, span.z - up.z).normalized()
	var centre := up + toward * ROLL
	var rig := Node3D.new()
	rig.name = "Post_" + id
	root.add_child(rig)
	var foot: float = pad.at.y + pad.WINDLASS_TALL
	var post := Vector3(drum.x + way * pad.WINDLASS_POST, foot, drum.z)
	Parts.box(Vector3(0.05, centre.y + 0.04 - foot, 0.05), Parts.TIMBER_DARK, Vector3(post.x, (centre.y + 0.04 + foot) / 2.0, post.z), rig)
	_wheel(centre, toward.cross(Vector3.UP), rig)
	# Its iron axle runs back into the post.
	var axle := Vector3(post.x, centre.y, post.z) - centre
	Parts.rod(0.014, axle.length() + 0.02, Parts.IRON, centre + axle / 2.0, rig).basis = Basis(Quaternion(Vector3.UP, axle.normalized()))
	var points := _rise(pad, up.x)
	for step: int in range(BEND + 1):
		var angle := PI / 2.0 * step / BEND
		points.append(centre + (-toward * cos(angle) + Vector3.UP * sin(angle)) * ROLL)
	points.append(span)
	_winder_rope(id, points)
	ContactShadows.raised(rig)

## A hoist's stone: the line runs on past its start, along the arm to a wheel at the start's post and down to a banded
## stone that rides that post. The crank lifts it as it pulls the hoist out; let go, it comes down and draws the hoist home.
func _hang_weight(leg: Dictionary) -> void:
	var line_y := float(leg.line)
	var side: Vector3 = leg.side
	var from := Vector3(leg.start.x, line_y, leg.start.z)
	var along := Vector3(leg.end.x - from.x, 0, leg.end.z - from.z).normalized()
	var down: Vector3 = from + side * (POST_SIDE - POST / 2.0 - 0.025)
	var wheel := down - side * ROLL - Vector3(0, ROLL, 0)
	var rig := Node3D.new()
	rig.name = "WeightRig"
	root.add_child(rig)
	_wheel(wheel, along, rig)
	# Its strap up to the arm, on the axle.
	Parts.box(Vector3(0.03, 0.14, 0.03), Parts.IRON, wheel + along * 0.032 + Vector3(0, 0.055, 0), rig)
	var points := PackedVector3Array()
	for step: int in range(BEND + 1):
		var angle := PI / 2.0 * step / BEND
		points.append(from + (along * (1.0 - sin(angle)) + side * (1.0 - cos(angle))) * ROLL)
	for step: int in range(BEND + 1):
		var angle := PI / 2.0 * step / BEND
		points.append(wheel + (side * sin(angle) + Vector3(0, cos(angle), 0)) * ROLL)
	Primitives.mesh_node(LazyScripts.fetch("res://presentation/kit/control_links.gd").rope_mesh(points, ROPE_RADIUS), Primitives.shared_material(ROPE), Vector3.ZERO, rig).name = "WeightLine"
	var stone := Node3D.new()
	stone.name = "HoistWeight"
	root.add_child(stone)
	Parts.box(WEIGHT, Parts.STONE, Vector3.ZERO, stone)
	for y: float in [-0.07, 0.07]: Parts.box(Vector3(WEIGHT.x + 0.012, 0.028, WEIGHT.z + 0.012), Parts.IRON, Vector3(0, y, 0), stone)
	StaticBatch.fold(stone, [])
	var rope := Primitives.mesh_node(Primitives.shared_mesh("cylinder", ROPE_RADIUS, 1.0, ROPE_RADIUS), Primitives.shared_material(ROPE), Vector3.ZERO, root)
	rope.name = "HoistWeightRope"
	var foot: Vector3 = leg.start + side * POST_SIDE
	leg.weight = {"stone": stone, "rope": rope, "top": Vector3(down.x, wheel.y, down.z),
		"low": foot + Vector3(0, 0.06 + WEIGHT_CLEAR + WEIGHT.y / 2.0, 0), "high": Vector3(foot.x, wheel.y - WHEEL_RADIUS - WEIGHT_CLEAR - WEIGHT.y / 2.0, foot.z)}
	_pose(leg)
	for part: Node3D in [stone, rope, rig]: ContactShadows.raised(part)

## The hoist crank pad `pad_id` winds, for a drive line to turn too: {"spot": that hoist's start spot, "way": -1 or 1, the way along x from the pad to it, "mast": the node its mast's
## wheel goes on, or null}, empty when the pad winds none.
func join(pad_id: String) -> Dictionary:
	for leg: Dictionary in _legs:
		if not leg.get("winders", {}).has(pad_id): continue
		var pad: RefCounted = leg.winders[pad_id]
		return {"spot": str(leg.from_id), "way": signf(leg.end.x - pad.at.x), "mast": leg.mast.node if leg.has("mast") else null}
	return {}

## The seconds a wound hoist from `spot` still needs to its end.
func left(spot: String) -> float:
	for leg: Dictionary in _legs:
		if str(leg.from_id) == spot and leg.has("ticks"): return (1.0 - float(leg.shown)) * int(leg.ticks) / CarriedItems.PiecesRules.TICKS_A_SECOND
	return 0.0

## The raft's moorings (end spot id -> where it rests, the parent's space);
## empty for a hoist.
func moorings() -> Dictionary:
	return _spots.duplicate()

## Where a raft's body lies as it rests and glides, one footprint every
## RAFT_SWEEP_STEP along each leg (x, z metres; the parent's space): what
## nothing else of the stage may run through (a link pipe keeps off it, kit/control_links.gd).
## Empty for a hoist.
func raft_swept() -> Array[Rect2]:
	var found: Array[Rect2] = []
	var size: Vector2 = CarriedItemKit.FOOTPRINTS.raft
	for run: Array in _runs:
		var a := Vector2((run[0] as Vector3).x, (run[0] as Vector3).z)
		var b := Vector2((run[1] as Vector3).x, (run[1] as Vector3).z)
		var count := maxi(1, int(ceilf(a.distance_to(b) / RAFT_SWEEP_STEP)))
		for step in range(count + 1): found.append(Rect2(a.lerp(b, float(step) / float(count)) - size / 2.0, size))
	return found

## The [control, crossing] pairs tie_winders joined with a rope.
func shown() -> Array:
	return _shown.duplicate(true)

static func _pads_of(when: Dictionary, found: Array) -> void:
	for key: String in ["all", "any"]:
		for child: Variant in when.get(key, []):
			if child is Dictionary: _pads_of(child, found)
	if when.has("pad_id"): found.append(str(when.pad_id))

## The sack lift's hook post, a short timber post with an iron crook standing
## beside the ring where the item goes in, so the start reads as the hook. The
## crook ends short of the sack, which goes up and down past it.
func _hook_post(start: Vector3, side: Vector3, rig: Node3D) -> void:
	var foot := start - side * POST_SIDE * 0.9
	Parts.box(Vector3(0.1, 0.5, 0.1), Parts.TIMBER, foot + Vector3(0, 0.25, 0), rig)
	Parts.rod(0.02, 0.11, Parts.IRON, foot + side * 0.095 + Vector3(0, 0.42, 0), rig).basis = Basis(Quaternion(Vector3.UP, side))
	Parts.rod(0.02, 0.1, Parts.IRON, foot + side * 0.14 + Vector3(0, 0.45, 0), rig).basis = Basis()

## The marks of one leg along `from` to `to`, each turned along the leg: one
## mesh a row (a mark is a few boxes), so a long current is one node and one
## draw a row, however many marks it has.
func _lay(row: Node3D, from: Vector3, to: Vector3, color: Color, lift: float) -> void:
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	var length := flat.length()
	if length < 0.01: return
	var along := flat / length
	var count := maxi(1, int(floor((length - 2.0 * INSET) / SPACING)) + 1)
	var turn := Basis(Vector3.UP, atan2(along.x, along.z))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var laid := 0
	for index in range(count):
		var t := INSET + (length - 2.0 * INSET) * (float(index) / maxf(1.0, float(count - 1)) if count > 1 else 0.5)
		var at := from + along * t
		if _keep.is_valid() and not bool(_keep.call(at)): continue
		var mark := Transform3D(turn, Vector3(at.x, MARK_HEIGHT + lift, at.z))
		laid += 1
		if style == "chevrons":
			for side: float in [-1.0, 1.0]:
				var arm := Transform3D(Basis(Vector3.UP, side * 0.7), Vector3(side * 0.035, 0.004 * side, -0.03))
				tool.append_from(Parts.Primitives.cached_box(Vector3(0.025, 0.012, 0.11)), 0, mark * arm)
		else:
			tool.append_from(Parts.Primitives.cached_box(Vector3(0.035, 0.01, 0.16)), 0, mark)
	row.position.y = from.y
	if laid == 0: return
	var marks := Parts.Primitives.mesh_node(tool.commit(), Parts.Primitives.shared_material(color), Vector3.ZERO, row)
	marks.name = "Marks"

## Leg `index`'s marks onto water standing at `level` (m, the parent's space);
## a bucket rides no water.
func set_level(level: float, index: int) -> void:
	if style in HOISTS: return
	for shade: String in ["live", "faint"]: (_legs[index][shade] as Node3D).position.y = level
	if _legs[index].has("gate"): (_legs[index].gate as Node3D).position.y = level

## Each marks leg bright while its control shows its value, faint otherwise.
func set_controls(controls: Dictionary) -> void:
	if style in HOISTS: return
	for leg: Dictionary in _legs:
		var live := str(controls.get(leg.control, "")) == str(leg.value)
		(leg.live as Node3D).visible = live
		(leg.faint as Node3D).visible = not live

## Each snapshot: the marks lit by their wheels, or each bucket sent up while
## its leg runs and back down while it does not; an immediate call snaps. A
## wound bucket stands where the snapshot's "hoists" has it, always.
func present(state: Dictionary, immediate: bool = false) -> void:
	set_controls(state.get("controls", {}))
	if not style in HOISTS:
		for leg: Dictionary in _legs:
			if not leg.has("gate"): continue
			leg.gate_target = 1.0 if _stopped(leg, state) else 0.0
			if immediate or reduced_motion: leg.gate_shown = leg.gate_target
			_pose_gate(leg)
		return
	for leg: Dictionary in _legs:
		if str(leg.control).is_empty() and int(leg.ticks) > 0:
			leg.target = clampf(float(state.get("hoists", {}).get(str(leg.from_id), 0)) / int(leg.ticks), 0.0, 1.0)
			leg.shown = leg.target
		else:
			leg.target = 1.0 if runs(leg, state) else 0.0
			if immediate: leg.shown = leg.target
		_pose(leg)

## Whether a marks leg's `stop` holds in `state` (its gate stands shut).
func _stopped(leg: Dictionary, state: Dictionary) -> bool:
	var mechanisms: Variant = state.get("mechanisms")
	if not mechanisms is Dictionary: return false
	return Seven.predicate(leg.stop, _stage, state.get("players", {}), mechanisms, state.get("optics", {}).get("signals", {}), _open)

## Whether a bucket leg runs in `state`: its wheel shows its value, its
## `when` holds and its `stop` does not (carried_items.gd, the leg's own terms).
func runs(leg: Dictionary, state: Dictionary) -> bool:
	if not str(leg.control).is_empty() and str(state.get("controls", {}).get(leg.control, "")) != str(leg.value): return false
	var mechanisms: Variant = state.get("mechanisms")
	if not mechanisms is Dictionary: return (leg.when as Dictionary).is_empty()
	var players: Dictionary = state.get("players", {})
	var signals: Dictionary = state.get("optics", {}).get("signals", {})
	if not (leg.when as Dictionary).is_empty() and not Seven.predicate(leg.when, _stage, players, mechanisms, signals, _open): return false
	return (leg.stop as Dictionary).is_empty() or not Seven.predicate(leg.stop, _stage, players, mechanisms, signals, _open)

## Where item `id`, resting at spot `spot`, is drawn when a bucket holds it
## (on the bucket's floor), else null: in the bucket at a leg's start, and at
## its end while the leg runs, once the bucket stands there or while it brings
## the item (it rode from the start). An item already resting at the end when
## the leg starts to run waits on the floor there until the bucket arrives.
func carry(id: String, spot: String, immediate: bool = false) -> Variant:
	if not style in HOISTS: return _carry_raft(id, spot, immediate)
	if not spot.is_empty():
		for index in range(_legs.size()):
			var leg: Dictionary = _legs[index]
			var riding := spot == str(leg.from_id) or (spot == str(leg.to_id) and float(leg.target) >= 1.0 and (float(leg.shown) >= 1.0 or (not immediate and int(_riders.get(id, -1)) == index)))
			if riding:
				_riders[id] = index
				return seat(id)
	_riders.erase(id)
	return null

## The floor of the bucket an item set in spot `spot` would ride in now (the parent's space),
## as carry() seats it, without seating anything: null off every hoist's bucket. The Throw's
## aim marks a landing in a bucket there.
func spot_seat(spot: String) -> Variant:
	if not style in HOISTS or spot.is_empty(): return null
	for leg: Dictionary in _legs:
		if spot == str(leg.from_id) or (spot == str(leg.to_id) and float(leg.target) >= 1.0 and float(leg.shown) >= 1.0): return (leg.bucket as Node3D).position + Vector3(0, float(_pan.seat) if style == PAN else SEAT, 0)
	return null

## The floor of the bucket item `id` rides in now (the parent's space), or null.
func seat(id: String) -> Variant:
	if not style in HOISTS: return _raft_seat(id)
	if not _riders.has(id): return null
	return (_legs[int(_riders[id])].bucket as Node3D).position + Vector3(0, float(_pan.seat) if style == PAN else SEAT, 0)

func moving() -> bool:
	if not style in HOISTS: return _legs.any(func(leg: Dictionary) -> bool: return leg.has("gate") and not is_equal_approx(float(leg.gate_shown), float(leg.gate_target))) or _rafts.values().any(func(raft: Dictionary) -> bool: return bool(raft.shown) and (not reduced_motion or raft.at != raft.target))
	return _legs.any(func(leg: Dictionary) -> bool: return not is_equal_approx(float(leg.shown), float(leg.target)))

## A frame: each hoist runs on along its path toward where it is sent.
func advance(delta: float) -> void:
	if not style in HOISTS:
		_clock += delta
		for leg: Dictionary in _legs:
			if not leg.has("gate"): continue
			if not is_equal_approx(float(leg.gate_shown), float(leg.gate_target)): (leg.foam as RefCounted).set_clock(NAN if reduced_motion else _clock)
			leg.gate_shown = move_toward(float(leg.gate_shown), float(leg.gate_target), delta / GATE_TIME)
			_pose_gate(leg)
		for raft: Dictionary in _rafts.values():
			if bool(raft.shown):
				raft.at = (raft.at as Vector3).move_toward(raft.target, delta * RAFT_SPEED)
				_pose_raft(raft)
		return
	for leg: Dictionary in _legs:
		var runs_m := _path(leg)
		leg.shown = move_toward(float(leg.shown), float(leg.target), delta * BUCKET_SPEED / maxf(runs_m.x + runs_m.y + runs_m.z, 0.01))
		_pose(leg)

## A bucket leg's three runs (m): up off its start, across under the line,
## down onto its end.
func _path(leg: Dictionary) -> Vector3:
	var start: Vector3 = leg.start
	var end: Vector3 = leg.end
	return Vector3(float(leg.travel) - start.y, Vector2(end.x - start.x, end.z - start.z).length(), float(leg.travel) - end.y)

## How far along its path a hoist is drawn when it is `share` of its time along: up to speed in PUSH of it, then slowing
## down evenly until it stands at the end, so it coasts home; on the way back it gathers speed.
static func coast(share: float) -> float:
	return share * share / PUSH if share < PUSH else 1.0 - (1.0 - share) * (1.0 - share) / (1.0 - PUSH)

## Puts a bucket leg's trolley, rope and bucket where `shown` has them (coast): wound
## up off the start, round onto the line and across, set down on the end.
func _pose(leg: Dictionary) -> void:
	if style == PAN:
		var gone := float(leg.shown)
		(leg.bucket as Node3D).position = (leg.start as Vector3).lerp(leg.end, gone) + Vector3(0, sin(PI * gone) * FLIP, 0)
		var kick := sin(PI * minf(gone / KICK.x, 1.0)) if float(leg.target) > 0.0 and not reduced_motion else 0.0
		var toward := Vector3(leg.end.x - leg.start.x, 0, leg.end.z - leg.start.z).normalized()
		var pan := leg.pan as Node3D
		pan.position = (leg.start as Vector3) + Vector3(0, kick * KICK.y, 0)
		pan.basis = Basis(Vector3.UP.cross(toward), kick * KICK.z)
		return
	var runs_m := _path(leg)
	var gone := coast(float(leg.shown))
	var walked := gone * maxf(runs_m.x + runs_m.y + runs_m.z, 0.01)
	var start: Vector3 = leg.start
	var end: Vector3 = leg.end
	var across := 0.0
	var foot := float(leg.travel)
	var bend := minf(TURN, minf(runs_m.x, runs_m.y) / 2.0)
	if walked < runs_m.x - bend: foot = start.y + walked
	elif walked < runs_m.x + bend:
		var round_it := (walked - runs_m.x + bend) / maxf(2.0 * bend, 0.001)
		foot -= bend * (1.0 - round_it) * (1.0 - round_it)
		across = bend * round_it * round_it / maxf(runs_m.y, 0.001)
	else:
		across = minf((walked - runs_m.x) / maxf(runs_m.y, 0.001), 1.0)
		foot -= clampf(walked - runs_m.x - runs_m.y, 0.0, runs_m.z)
	var over := Vector3(lerpf(start.x, end.x, across), float(leg.line), lerpf(start.z, end.z, across))
	(leg.trolley as Node3D).position = over
	(leg.bucket as Node3D).position = Vector3(over.x, foot, over.z)
	var top := float(leg.line) - HOOK
	var low := foot + BAIL_TOP
	var rope := leg.rope as Node3D
	rope.scale = Vector3(1, maxf(top - low, 0.01), 1)
	rope.position = Vector3(over.x, (top + low) / 2.0, over.z)
	# What winds it turns as far as the bucket itself has gone, and its stone rises as far.
	for winder: RefCounted in leg.winders.values(): winder.wind(gone)
	if leg.has("mast"): (leg.mast.node as Node3D).rotation.z = float(leg.mast.rate) * (leg.mast.drum as Node3D).rotation.x
	if leg.has("weight"):
		var weight: Dictionary = leg.weight
		var at: Vector3 = (weight.low as Vector3).lerp(weight.high, gone)
		(weight.stone as Node3D).position = at
		var hang: float = weight.top.y - at.y
		(weight.rope as Node3D).scale = Vector3(1, hang, 1)
		(weight.rope as Node3D).position = weight.top - Vector3(0, hang / 2.0, 0)

## One raft for each of `ids` (the items), hidden until it first carries one; a
## bucket style has none.
func add_rafts(ids: Array, parent: Node3D) -> void:
	if style in HOISTS: return
	for id: Variant in ids:
		var piece: RefCounted = CarriedItemKit.build("raft", Vector3.ZERO, parent, {"id": "current_" + str(id)})
		piece.root.visible = false
		_rafts[str(id)] = {"piece": piece, "fader": Fade.new(piece.root), "at": Vector3.ZERO, "target": Vector3.ZERO, "on": false, "shown": false, "top_y": 0.0, "lost": false}

## Item `id`, resting at `spot` (empty while held): on its raft at that end spot,
## the raft drifting there from where it was, else null. Taken off it, the
## empty raft finishes its glide and rests moored there.
func _carry_raft(id: String, spot: String, immediate: bool) -> Variant:
	if not _rafts.has(id): return null
	var raft: Dictionary = _rafts[id]
	if spot.is_empty() or not _spots.has(spot):
		raft.on = false
		if bool(raft.shown): _pose_raft(raft)
		return null
	raft.target = _spots[spot]
	raft.lost = _lost.has(spot)
	if immediate or not bool(raft.shown): raft.at = raft.target
	raft.on = true
	raft.shown = true
	_pose_raft(raft)
	return _raft_seat(id)

## Whether open water is under `at`: as the world says, else anywhere.
func _afloat(at: Vector3) -> bool:
	return not _keep.is_valid() or bool(_keep.call(at))

## Sets the raft's body: drawn from its first showing on, its keel its draft
## under the surface and bobbing (kit/floats.gd), whether it carries the item,
## glides, or rests empty at its mooring. Only a raft losing its item for good
## fades into the fog.
func _pose_raft(raft: Dictionary) -> void:
	var at: Vector3 = raft.at
	var gone := _gone(raft)
	var piece: RefCounted = raft.piece
	piece.root.visible = bool(raft.shown) and gone < 1.0
	var keel := Floats.keel("raft", at.y, _clock, 0.0, reduced_motion)
	raft.top_y = keel + float(Floats.kind("raft").top)
	if not piece.root.visible: return
	# Its hull's waterline foam (carried_item.gd afloat) lies on the surface it floats on, bobbing or gliding.
	piece.afloat(at.y, _clock)
	piece.place(Vector3(at.x, keel, at.z))
	(raft.fader as RefCounted).set_alpha(1.0 - gone)
	piece.fade_foam(1.0 - gone)

## How far a raft that is losing its item has faded into the fog (0 not at
## all, 1 gone): over the last LOST_FADE metres of its drift to the end of a
## leg that loses it, so it is out of sight on arrival.
func _gone(raft: Dictionary) -> float:
	if not bool(raft.lost) or not bool(raft.on): return 0.0
	var left := Vector2((raft.at as Vector3).x - (raft.target as Vector3).x, (raft.at as Vector3).z - (raft.target as Vector3).z).length()
	return 1.0 - clampf(left / LOST_FADE, 0.0, 1.0)

## How far item `id`, riding a raft that is losing it, has faded into the fog.
func item_fade(id: String) -> float:
	return _gone(_rafts[id]) if _rafts.has(id) else 0.0

## Where the item rides: on the raft's deck.
func _raft_seat(id: String) -> Variant:
	if not _rafts.has(id) or not bool(_rafts[id].on): return null
	var raft: Dictionary = _rafts[id]
	var at: Vector3 = raft.at
	return Vector3(at.x, float(raft.top_y), at.z)

func moving_parts() -> Array[Node3D]:
	var parts: Array[Node3D] = []
	for raft: Dictionary in _rafts.values(): parts.append_array((raft.piece as RefCounted).moving_parts())
	for leg: Dictionary in _legs:
		for key: String in ["live", "faint", "trolley", "bucket", "rope", "pan"]:
			if leg.has(key): parts.append(leg[key])
		if leg.has("mast"): parts.append(leg.mast.node)
		if leg.has("weight"): parts.append_array([leg.weight.stone, leg.weight.rope])
		if leg.has("plank"): parts.append(leg.plank)
	return parts
