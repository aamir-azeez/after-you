extends SceneTree
## The drive line (kit/drive_line.gd, the dressing's "drives"): The Falls' old mill board turns the
## mill wheel through one timber line shaft, and the wheel winds the sack lift's rope. Checks it
## is built from the dressing's data (posts, runs, the bend, the uprights in their collars, the pinion, the
## gear, the rope's sheave), that its shafts and gears turn exactly with the wheel's own shown turn (the line RATIO times
## as fast, and the same angle at the same height, so a replay shows the same), that meshing gears turn
## opposite ways with their pegs clear and each upright turns with the cog on its top, that the line starts as the
## pad sinks, that no run goes bare further than SPAN_MAX, that the hoist rope is one straight rope no longer than
## ROPE_MAX, that a drive reaching further than REACH_MAX says why and is on the list below, that nothing lies across the
## floor between the uprights, that no part of it stands where a pip can walk (it has no collision: the published
## level's simulation must not change), and that the floor lays no seam or rim across the pad's channel.
const Registry = preload("res://services/chapter_registry.gd")
const Catalog = preload("res://core/journey/the_falls_catalog.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const DriveLine = preload("res://presentation/kit/drive_line.gd")
const Placement = preload("res://content/dressing/placement.gd")
const PropRules = preload("res://presentation/kit/prop_rules.gd")
const LevelLayout = preload("res://services/level_layout.gd")
const Pad = preload("res://presentation/kit/pieces/pad.gd")
const Runtime = preload("res://core/physical/runtime.gd")
const Look = preload("res://presentation/spirit_look.gd")
## Half the width (m) of a pip's body, under its head (kit/walk_reach.gd).
const BODY_HALF := 0.24
## A part lower than this (m) over a floor is in a pip's way: the top of its head leaf (spirit_look.gd).
const PIP_TOP := 1.0
## The drives allowed to reach past DriveLine.REACH_MAX (pad id -> why). An entry no drive matches fails.
const LONG_ALLOWED := {
	"gate-board": "the old mill's one line shaft: the board is 8.6 m from the wheel, with the pad and the wheel both fixed by the layout",
}
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	MemoryTrace.enabled = false
	root.size = Vector2i(1280, 720)
	var level: Dictionary = Catalog.definition()
	var world: Node3D = Registry.world_script("the-falls@1").new()
	root.add_child(world)
	world.reduced_motion = true
	world.load_level(level)
	for stage: Dictionary in level.stages:
		if stage.id == "the-old-mill": await world.show_stage(stage)
	world.set_process(false)
	var pieces: RefCounted = world.new_pieces
	var drives: Array = world.dressing.get("drives", [])
	_check(drives.size() == 1 and pieces._drives.size() == 1, "The old mill builds its one drive from the dressing")
	var line: RefCounted = pieces._drives[0].line
	var lift: RefCounted = pieces._drives[0].lift
	var data: Dictionary = drives[0]
	# Parts: the gear, the pinion, the bend's two cogs, the rope's sheave, the lip's runs and the two uprights.
	var gears := 0
	var runs := 0
	for spin: Dictionary in line._spin:
		if spin.axis == "x": runs += 1
		else: gears += 1
	_check(gears == 5 and runs >= 6, "The drive has a gear, a pinion, a bend's two cogs and a sheave (%d turning parts) and its shaft runs (%d)" % [gears, runs])
	var ropes := 0
	for child: Node in line.root.get_children():
		if child.name.begins_with("DriveRope"): ropes += 1
	_check(ropes == 2 and line.rope_length > 1.0 and line.rope_length <= DriveLine.ROPE_MAX, "The hoist rope is one straight rope off its winding to its own sheave (%.1f m, most %.1f) and drops from it" % [line.rope_length, DriveLine.ROPE_MAX])
	_check(pieces.moving_nodes().has(line._spin[0].node), "Its turning parts are kept whole by the static fold")
	_check(world.new_pieces.shown_links().any(func(pair: Array) -> bool: return pair[0] == "gate-board"), "The drive is the pad's shown link: no pipe is drawn for it")
	# Reach: past REACH_MAX only with a reason, on the list.
	if line.reach > DriveLine.REACH_MAX:
		_check(LONG_ALLOWED.has(str(data.from)) and not str(data.get("long", "")).is_empty(), "A drive reaching %.1f m (most %.1f) names why in its data and is on LONG_ALLOWED" % [line.reach, DriveLine.REACH_MAX])
	for id: String in LONG_ALLOWED:
		_check(drives.any(func(entry: Dictionary) -> bool: return str(entry.from) == id and line.reach > DriveLine.REACH_MAX), "LONG_ALLOWED %s still matches a drive that reaches that far" % id)
	_check(line.longest_run <= DriveLine.SPAN_MAX, "No run goes bare further than %.1f m (longest %.2f)" % [DriveLine.SPAN_MAX, line.longest_run])
	_check_off_the_floor(line, level)
	# The line turns with the wheel, RATIO times as fast, and always the same at the same height.
	var shaft: Node3D = _turning(line, "drive_shaft")[0]
	var angles: Dictionary = {}
	for height: float in [3.2, 3.8, 4.4, 3.2]:
		_stand(lift, pieces, height)
		if not angles.has(height): angles[height] = shaft.rotation.x
		_check(is_equal_approx(absf(shaft.rotation.x), absf(lift.rim_turn()) * DriveLine.RATIO), "At %.1f m the shaft stands at %.1f times the wheel's turn" % [height, DriveLine.RATIO])
	_check(not is_equal_approx(float(angles[3.2]), float(angles[4.4])), "The shaft has turned between the wheel's two stops")
	_check(is_equal_approx(shaft.rotation.x, float(angles[3.2])), "Back at the first stop the shaft is where it was")
	# A wheel that does not move leaves the line still.
	var held := shaft.rotation.x
	pieces._turn_drives()
	pieces._turn_drives()
	_check(shaft.rotation.x == held, "A line whose wheel stands still does not move")
	_check_meshing(line, lift, pieces)
	_check_press(line, shaft)
	_check_floor(world, line)
	print("DRIVE LINE: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	quit(1 if failures else 0)

## The wheel ride stood at `height`, the drives turned with it.
func _stand(lift: RefCounted, pieces: RefCounted, height: float) -> void:
	lift.set_height(height)
	lift.arrive(0.0)
	pieces._turn_drives()

## The turning parts of model part `part`, as their nodes.
func _turning(line: RefCounted, part: String) -> Array:
	return line._spin.filter(func(spin: Dictionary) -> bool: return spin.part == part).map(func(spin: Dictionary) -> Node3D: return spin.node)

## Meshing gears move the same way where they touch (so they turn opposite ways), an upright turns with the cog on its
## own top, both uprights turn together, and through the whole ride no peg of one bend cog comes nearer another's than a peg is thick.
func _check_meshing(line: RefCounted, lift: RefCounted, pieces: RefCounted) -> void:
	var cogs := _turning(line, "drive_cog")
	var gear: Node3D = _turning(line, "drive_gear")[0]
	var pinion: Node3D = _turning(line, "drive_pinion")[0]
	var uprights := _turning(line, "drive_upright")
	_check(cogs.size() == 2 and uprights.size() == 2, "The bend has two cogs and the line two uprights (%d, %d)" % [cogs.size(), uprights.size()])
	if cogs.size() != 2 or uprights.size() != 2: return
	var near: Node3D = uprights[0] if uprights[0].global_position.distance_to(pinion.global_position) < uprights[1].global_position.distance_to(pinion.global_position) else uprights[1]
	var far: Node3D = uprights[1] if near == uprights[0] else uprights[0]
	var bend: Vector3 = cogs[0].global_position
	var level: Vector3 = -cogs[0].get_parent().global_basis.z
	# Where the bend's cogs touch, and where the gear's bottom pegs meet the pinion's.
	var touches := {"bend": [cogs[0], cogs[1], bend + (level + Vector3.DOWN) * 0.145], "gear": [gear, pinion, pinion.global_position + (gear.global_position - pinion.global_position) * Vector3(1, 0, 1) * 0.262]}
	_stand(lift, pieces, 3.8)
	var before := {}
	for node: Node3D in [cogs[0], cogs[1], gear, pinion, near, far]: before[node] = node.global_transform
	_stand(lift, pieces, 3.81)
	var turned := func(node: Node3D, at: Vector3) -> Vector3: return node.global_transform * ((before[node] as Transform3D).affine_inverse() * at) - at
	for id: String in touches:
		var a: Vector3 = turned.call(touches[id][0], touches[id][2])
		var b: Vector3 = turned.call(touches[id][1], touches[id][2])
		_check(a.length() > 0.001 and a.distance_to(b) < a.length() * 0.1, "The %s's two gears move together where they mesh (%s, %s)" % [id, a, b])
	var side := func(node: Node3D) -> Vector3: return turned.call(node, node.global_position + Vector3(0.1, 0, 0))
	for pair: Array in [["far upright", far, "cog", cogs[1]], ["near upright", near, "pinion", pinion], ["near upright", near, "far upright", far]]:
		var a: Vector3 = side.call(pair[1])
		_check(a.length() > 0.001 and a.distance_to(side.call(pair[3])) < a.length() * 0.05, "The %s turns with the %s" % [pair[0], pair[2]])
	var closest := INF
	for step: int in range(121):
		_stand(lift, pieces, 3.2 + 0.01 * step)
		for one: int in range(8):
			for other: int in range(8): closest = minf(closest, _peg(cogs[0], one).distance_to(_peg(cogs[1], other)))
	_check(closest > 0.036, "The bend's pegs pass between each other (nearest %.3f m, a peg is 0.036 m thick)" % closest)
	_stand(lift, pieces, 3.2)

## The middle of a bend cog's peg `index` (model drive_line.py drive_cog).
func _peg(cog: Node3D, index: int) -> Vector3:
	var angle := TAU * index / 8.0
	return cog.global_transform * Vector3(cos(angle) * 0.145, sin(angle) * 0.145, -0.15)

## The pad's press: the lever dips, the rod slides in to the pad and never past the lip, its far eye on the crank's pin,
## and the crank takes the shaft with it the same way round; then all come back.
func _check_press(line: RefCounted, shaft: Node3D) -> void:
	var rest_lever: float = line._lever.rotation.z
	var rest_crank: float = line._crank.rotation.x
	var rest_shaft := shaft.rotation.x
	var ends: Array[Vector3] = []
	for share: float in [0.0, 0.5, 1.0]:
		line.set_press(share)
		var pin: Vector3 = line._crank.global_transform * Vector3(0, -DriveLine.ARM, 0)
		var eye: Vector3 = line._rod.global_transform * Vector3.RIGHT
		ends.append(eye)
		_check(eye.distance_to(pin) < 0.002, "Pressed %.1f, the rod's eye is on the crank's pin (%s, %s)" % [share, eye, pin])
	_check(is_equal_approx(Vector2(ends[0].x - ends[2].x, ends[0].z - ends[2].z).length(), DriveLine.SLIDE), "A pressed pad slides the rod %.2f m" % DriveLine.SLIDE)
	var lip: float = line._crank.global_position.x - DriveLine.LIP_GAP
	_check(ends.all(func(eye: Vector3) -> bool: return eye.x <= lip + 0.001), "The rod's end stays over the floor's lip (%s, lip %.2f)" % [ends, lip])
	_check(line._lever.rotation.z > rest_lever + 0.05, "A pressed pad dips the lever")
	var crank_turn: Vector3 = line._crank.get_parent().global_basis.x * (line._crank.rotation.x - rest_crank)
	var shaft_turn: Vector3 = shaft.get_parent().global_basis.x * (shaft.rotation.x - rest_shaft)
	_check(crank_turn.length() > 0.05 and crank_turn.is_equal_approx(shaft_turn), "The crank takes the shaft with it as the pad sinks (%s, %s)" % [crank_turn, shaft_turn])
	_check(line._rod_len > 0.8, "The rod runs the channel's length (%.2f m)" % line._rod_len)
	line.set_press(0.0)
	_check(is_equal_approx(line._crank.rotation.x, rest_crank) and is_equal_approx(shaft.rotation.x, rest_shaft), "A pad let go brings the rod, the crank and the shaft back")

## No seam or rim of the deck lies across the pad's channel, and nothing of the drive lies on the floor between the uprights.
func _check_floor(world: Node3D, line: RefCounted) -> void:
	var channel := Rect2()
	for part: Dictionary in line.stands:
		if part.name in ["drive_hood", "drive_channel"]: channel = part.rect if channel.size == Vector2.ZERO else channel.merge(part.rect)
	var across: Array = []
	var strips := 0
	for mesh: MeshInstance3D in world.terrain.find_children("*", "MeshInstance3D", true, false):
		if line.root.is_ancestor_of(mesh) or mesh.mesh == null: continue
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		# A seam or a rim: a thin strip laid on the deck.
		if box.size.y > 0.02 or minf(box.size.x, box.size.z) > 0.05 or absf(box.position.y - line._base) > 0.01: continue
		strips += 1
		if Rect2(box.position.x, box.position.z, box.size.x, box.size.z).intersects(channel.grow(-0.002)): across.append(box)
	_check(channel.size.x > 0.8 and strips > 20 and across.is_empty(), "No floor seam or rim crosses the pad's channel %s (%s, of %d strips)" % [channel, across, strips])
	var collars: Array = line.stands.filter(func(part: Dictionary) -> bool: return part.name == "drive_collar")
	_check(collars.size() == 2, "Each upright has its collar (%d)" % collars.size())
	var pad_side: float = channel.position.y
	for part: Dictionary in line.stands:
		if part.name in ["drive_channel", "drive_hood", "drive_rod"]: _check((part.rect as Rect2).position.y >= pad_side - 0.01, "%s at %s belongs to the pad's channel, none crosses to the wheel" % [part.name, part.rect])

## No part of the drive stands where a pip can walk: the footprint of every part (the gear and the uprights too) that
## reaches a walkable floor (wheel platform and decks too, and whatever crosses one below a pip's height) is clear of the drawn pip, head and body, wherever it can stand on every walking space of the stage (PropRules.walkable, the plan's
## floors, crossings and stairs the movement code runs on, its middle Runtime.PLAYER_RADIUS inside them).
## The drive is dressing with no collision, so a post there would be walked through.
func _check_off_the_floor(line: RefCounted, level: Dictionary) -> void:
	var view := Placement.stage_view("the-falls@1", "the-old-mill", level)
	# The pad's own board is floor pips already step on: its lever may lie inside that footprint, nothing else may.
	var board := Rect2()
	for spot: Dictionary in LevelLayout.spots(view):
		if str(spot.id) == "gate-board":
			var half := Pad.board_half(float(spot.radius_cm) / 100.0)
			board = Rect2(Vector2(float(spot.position_cm[0]), float(spot.position_cm[1])) / 100.0 - Vector2.ONE * half, Vector2.ONE * half * 2.0)
	var stood := 0
	var on_board := 0
	var flush := 0
	for part: Dictionary in line.stands:
		var rect: Rect2 = part.rect
		if part.name == "drive_pad_lever" or part.name == "drive_pad_hinge":
			# The lever lies on the board and its tail reaches over the frame's edge (the model's 0.08 m) into the hood.
			if part.name == "drive_pad_lever": on_board += 1
			_check(board.grow(0.1).encloses(rect), "The pad's %s lies on the pad board and its frame %s (%s)" % [part.name, board, rect])
			continue
		if part.name in ["drive_hood", "drive_channel", "drive_rod", "drive_collar"]:
			# The channel and the collars are dressing sunk flush in the floor: nothing of them stands higher than a hair over the floor.
			flush += 1
			_check(float(part.high) <= line._base + DriveLine.FLUSH, "%s lies flush in the floor (%.3f m over it, most %.2f)" % [part.name, float(part.high) - line._base, DriveLine.FLUSH])
			continue
		# The hoist rope runs slantwise, so it is checked along its line below.
		if part.name == "DriveRope": continue
		# The rope's end off its sheave and the toggle on it are a thread.
		if part.name in ["DriveRopeDrop", "drive_toggle"]: continue
		for space: Dictionary in PropRules.walkable(view):
			var top := float(space.y) + float(space.rise)
			if float(part.low) > top + PIP_TOP or float(part.high) < float(space.y): continue
			stood += 1
			_check(not _reached(space, float(part.low), float(part.high)).intersects(rect.grow(-0.001)), "%s at %s stands clear of a pip on %s" % [part.name, rect, space.name])
	# The crank, up and pressed, by its own corners: it swings, so a level box round it says too much.
	for share: float in [0.0, 1.0]:
		line.set_press(share)
		var corners := _corners(line._crank)
		for space: Dictionary in PropRules.walkable(view):
			var hit := corners.filter(func(at: Vector3) -> bool: return at.y > float(space.y) + 0.04 and at.y < float(space.y) + float(space.rise) + PIP_TOP and _reached(space, at.y, at.y).grow(-0.001).has_point(Vector2(at.x, at.z)))
			_check(hit.is_empty(), "The crank, pressed %.0f, stands clear of a pip on %s (%s)" % [share, space.name, hit.slice(0, 3)])
	line.set_press(0.0)
	# The hoist rope goes over every pip's head.
	var rope: Node3D = line.root.get_node("DriveRope")
	for step: int in range(41):
		var at: Vector3 = rope.position + rope.basis.y.normalized() * line.rope_length * (float(step) / 40.0 - 0.5)
		for space: Dictionary in PropRules.walkable(view):
			if (space.rect as Rect2).grow(0.3).has_point(Vector2(at.x, at.z)): _check(at.y > float(space.y) + float(space.rise) + PIP_TOP, "The hoist rope at %s passes over a pip's head on %s" % [at, space.name])
	_check(on_board == 1, "The pad has its own lever on its board")
	_check(flush >= 5, "The hood, the channel, the rod and the collars were found (%d) and lie flush" % flush)
	_check(stood >= 4, "The drive's floor posts were found (%d) to be checked" % stood)

## What the drawn pip reaches (m) between heights `low` and `high` wherever it can stand on `space`: its middle stays
## Runtime.PLAYER_RADIUS inside, its body is BODY_HALF wide and its head a rounded block (presentation/spirit_look.gd).
func _reached(space: Dictionary, low: float, high: float) -> Rect2:
	var half := 0.0
	for step: int in range(21):
		var up := clampf(lerpf(low, high, step / 20.0) - float(space.y), 0.0, float(space.rise) + PIP_TOP) if float(space.rise) == 0.0 else Look.HEAD_CENTER.y
		var off := absf(up - Look.HEAD_CENTER.y) / Look.HEAD_HALF.y
		half = maxf(half, maxf(BODY_HALF if up < Look.HEAD_CENTER.y else 0.0, Look.HEAD_HALF.x * pow(maxf(0.0, 1.0 - pow(off, Look.HEAD_POWER)), 1.0 / Look.HEAD_POWER)))
	return (space.rect as Rect2).grow(half - float(Runtime.PLAYER_RADIUS) / 100.0)

## Every corner of the meshes under `node`, in the world.
func _corners(node: Node3D) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for mesh: MeshInstance3D in [node] + node.find_children("*", "MeshInstance3D", true, false) if node is MeshInstance3D else node.find_children("*", "MeshInstance3D", true, false):
		for corner: Vector3 in mesh.mesh.get_faces():
			found.append(mesh.global_transform * corner)
	return found

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", what)
