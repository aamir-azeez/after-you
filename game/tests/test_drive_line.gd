extends SceneTree
## The drive line (kit/drive_line.gd, the dressing's "drives"): The Falls' old mill board turns the
## mill wheel through one timber line shaft, and the wheel's axle winds the sack lift's rope. Checks it
## is built from the dressing's data (posts, runs, at most one bend, the gear, the pinion, the spool's
## sheave), that its shafts and gears turn exactly with the wheel's own shown turn (the line RATIO times
## as fast, and the same angle at the same height, so a replay shows the same), that no run goes bare
## further than SPAN_MAX, that the hoist rope is one straight rope no longer than ROPE_MAX, and that a
## drive reaching further than REACH_MAX says why and is on the list below, and that no part of it stands where
## a pip can walk (the definition of the released level must not change, so the dressing keeps clear of it).
const Registry = preload("res://services/chapter_registry.gd")
const Catalog = preload("res://core/journey/the_falls_catalog.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const DriveLine = preload("res://presentation/kit/drive_line.gd")
const Placement = preload("res://content/dressing/placement.gd")
const PropRules = preload("res://presentation/kit/prop_rules.gd")
const LevelLayout = preload("res://services/level_layout.gd")
const Pad = preload("res://presentation/kit/pieces/pad.gd")
const Runtime = preload("res://core/physical/runtime.gd")
## A part lower than this (m) over a floor is in a pip's way: the top of its head leaf (spirit_look.gd).
const PIP_TOP := 1.0
## The drives allowed to reach past DriveLine.REACH_MAX (pad id -> why). An entry no drive matches fails.
const LONG_ALLOWED := {
	"gate-board": "the old mill's one line shaft: the board is 7.6 m from the wheel, with the pad and the wheel both fixed by the layout",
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
	# Parts: the gear, the pinion, the bend's two cogs, the rope's sheave, and shaft runs.
	var gears := 0
	var runs := 0
	for spin: Dictionary in line._spin:
		if spin.axis == "x": runs += 1
		else: gears += 1
	_check(gears == 5 and runs >= 4, "The drive has a gear, a pinion, a bend's two cogs and a sheave (%d turning parts) and its shaft runs (%d)" % [gears, runs])
	_check(line.bends <= 1, "The shaft turns at most once (%d bends)" % line.bends)
	var ropes := 0
	for child: Node in line.root.get_children():
		if child.name.begins_with("DriveRope"): ropes += 1
	_check(ropes == 2 and line.rope_length > 1.0 and line.rope_length <= DriveLine.ROPE_MAX, "The hoist rope is one straight rope off the spool to its own sheave (%.1f m, most %.1f) and drops from it" % [line.rope_length, DriveLine.ROPE_MAX])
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
	var shaft: Node3D
	for spin: Dictionary in line._spin:
		if spin.axis == "x": shaft = spin.node
	var angles: Dictionary = {}
	for height: float in [3.2, 3.8, 4.4, 3.2]:
		lift.set_height(height)
		lift.arrive(0.0)
		pieces._turn_drives()
		angles[height] = [lift.rim_turn(), shaft.rotation.x] if not angles.has(height) else angles[height]
		_check(is_equal_approx(shaft.rotation.x, lift.rim_turn() * DriveLine.RATIO), "At %.1f m the shaft stands at %.1f times the wheel's turn" % [height, DriveLine.RATIO])
	_check(not is_equal_approx(float(angles[3.2][1]), float(angles[4.4][1])), "The shaft has turned between the wheel's two stops")
	lift.set_height(3.2)
	lift.arrive(0.0)
	pieces._turn_drives()
	_check(is_equal_approx(shaft.rotation.x, float(angles[3.2][1])), "Back at the first stop the shaft is where it was")
	# A wheel that does not move leaves the line still.
	var held := shaft.rotation.x
	pieces._turn_drives()
	pieces._turn_drives()
	_check(shaft.rotation.x == held, "A line whose wheel stands still does not move")
	# The pad's press: the lever dips, the rod slides out toward the lip and the crank swings, then all come back.
	var rest_rod: Vector3 = line._rod.position
	var rest_lever: Vector3 = line._lever.rotation
	line.set_press(1.0)
	_check(is_equal_approx((line._rod.position - rest_rod).length(), DriveLine.SLIDE), "A pressed pad slides the rod %.2f m" % DriveLine.SLIDE)
	_check(line._lever.rotation.z > rest_lever.z + 0.05 and absf(line._crank.rotation.x) > 0.05, "A pressed pad dips the lever and swings the crank")
	_check(line._rod_len > 0.8, "The rod runs the channel's length (%.2f m)" % line._rod_len)
	line.set_press(0.0)
	_check(line._rod.position.is_equal_approx(rest_rod) and is_zero_approx(line._crank.rotation.x), "A pad let go brings the rod and the crank back")
	print("DRIVE LINE: %d checks, %d failures" % [checks, failures])
	world.queue_free()
	quit(1 if failures else 0)

## No part of the drive stands where a pip can walk: the footprint of every part that reaches a walkable floor
## (wheel platform and decks too, and whatever crosses one below a pip's height) lies outside every walking space of the stage (PropRules.walkable, the plan's
## floors, crossings and stairs the movement code runs on), clear of a pip's own body (Runtime.PLAYER_RADIUS).
## The drive is dressing with no collision, so a post there would be walked through.
func _check_off_the_floor(line: RefCounted, level: Dictionary) -> void:
	var view := Placement.stage_view("the-falls@1", "the-old-mill", level)
	var body := float(Runtime.PLAYER_RADIUS) / 100.0
	# The pad's own board is floor pips already step on: its lever may lie inside that footprint, nothing else may.
	var board := Rect2()
	for spot: Dictionary in LevelLayout.spots(view):
		if str(spot.id) == "gate-board":
			var half := Pad.board_half(float(spot.radius_cm) / 100.0)
			board = Rect2(Vector2(float(spot.position_cm[0]), float(spot.position_cm[1])) / 100.0 - Vector2.ONE * half, Vector2.ONE * half * 2.0)
	# The gear on the wheel's axle and the short shaft and pinion under it are one fixture, part of the wheel.
	var fixture := Rect2()
	for part: Dictionary in line.stands:
		if part.name == "drive_gear": fixture = (part.rect as Rect2).grow(0.2)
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
		if part.name in ["drive_hood", "drive_channel", "drive_rod"]:
			# The channel is dressing sunk flush in the floor: nothing of it stands higher than a hair over the floor.
			flush += 1
			_check(float(part.high) <= line._base + DriveLine.FLUSH, "%s lies flush in the floor (%.3f m over it, most %.2f)" % [part.name, float(part.high) - line._base, DriveLine.FLUSH])
			continue
		# The hoist rope and its toggle are a thread; the axle's fixture is the wheel's own.
		if str(part.name).begins_with("DriveRope") or part.name == "drive_toggle" or fixture.encloses(rect): continue
		for space: Dictionary in PropRules.walkable(view):
			var top := float(space.y) + float(space.rise)
			if float(part.low) > top + PIP_TOP or float(part.high) < float(space.y): continue
			stood += 1
			_check(not (space.rect as Rect2).grow(body).intersects(rect.grow(-0.005)), "%s at %s stands clear of %s" % [part.name, rect, space.name])
	_check(on_board == 1, "The pad has its own lever on its board")
	_check(flush >= 3, "The hood, the channel and the rod were found (%d) and lie flush" % flush)
	_check(stood >= 4, "The drive's floor posts were found (%d) to be checked" % stood)

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", what)
