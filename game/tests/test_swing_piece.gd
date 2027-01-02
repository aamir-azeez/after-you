extends SceneTree
## The swinging bucket (core/physical/swings.gd, rules 20) on the shared
## journey engine, on the-wishing-well@2's Go On Ahead through the real engine:
## - the shapes: the level and its blocks are sound, a swing counts as a new
##   piece, and a lane off the level, a beat with no time hanging back or an
##   unknown outcome is named;
## - the beat: one counter a tick from the stage's start, a creak warn_ticks
##   before each sweep and the sweep itself, the same every beat, each pass
##   the other way;
## - a hit: a pip on the plank is knocked off only on a sweep tick and only
##   where the bucket is passing, into the sky (no water under the plank: the
##   shared knock-off rule), with the shared fall;
## - the drawn bucket: built by the swing piece from the same beat, its middle
##   is over the lane on exactly the sweep ticks, over a pip exactly when the
##   simulation knocks it off, and low enough to hit it; a knocked pip is
##   shoved past the lane's edge the bucket heads for, and falls from there
##   (kit/drowning.gd), never straight down through the plank;
## - the brake: held, it parks the bucket at the top of its next swing out of
##   the lane, held mid-swing too, a parked bucket never knocks anyone, and
##   letting go always gives the full warning;
## - the world: a stage with a swing saves and hashes its counter, a carry-over
##   turn starts from it, a stage without one saves exactly as before.
const BucketPad = preload("res://presentation/kit/pieces/bucket_pad.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Swings = preload("res://core/physical/swings.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const StageBlocks = preload("res://core/blocks/stage_blocks.gd")
const Catalog = preload("res://core/journey/the_wishing_well_v2_catalog.gd")
const Journey = preload("res://core/journey/stage_catalog.gd")
const Runtime = preload("res://core/physical/runtime.gd")
const SwingPiece = preload("res://presentation/kit/pieces/swing.gd")
const Drowning = preload("res://presentation/kit/drowning.gd")
const KEY := "the-wishing-well@2"
const STAGE := "go-on-ahead"
const ID := "well-crane"
const PLANK := {"x": 200, "z": 220, "height": 0, "surface_id": "garden-plank"}
const BRAKE := {"x": 200, "z": -100, "height": 160, "surface_id": "cliff"}
## The plank's near side, which the first sweep tick hits.
const NEAR := {"x": 200, "z": 190, "height": 0, "surface_id": "garden-plank"}
const AWAY := {"x": 0, "z": -100, "height": 160, "surface_id": "cliff"}
## The beat: the period, the sweep, the warning and the rest hanging back (ticks).
var period := 0
var sweep := 0
var warn := 0
var rest := 0
var checks := 0
var failures := 0
var level: Dictionary
var swing: Dictionary

func _initialize() -> void: _run.call_deferred()

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	level = Registry.definition(KEY)
	swing = level.stages[0].swings[0]
	period = int(swing.period_ticks)
	sweep = int(swing.sweep_ticks)
	warn = int(swing.warn_ticks)
	rest = period - sweep - warn
	_shapes()
	_beat()
	_hit()
	_drawn()
	_press()
	_fall()
	_brake()
	_solo()
	_stairs_solo()
	_world()
	await _well_bucket()
	print("SWING PIECE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _shapes() -> void:
	_check(PiecesRules.problems(level).is_empty(), "The level's pieces are sound: %s" % [PiecesRules.problems(level)])
	_check(StageBlocks.problems(Catalog.source()).is_empty(), "The catalog's blocks are sound: %s" % [StageBlocks.problems(Catalog.source())])
	_check("swings on %s" % STAGE in PiecesRules.uses(level), "A stage's swing counts as a new piece")
	_check(period == Catalog.BUCKET_BEAT.period and sweep == Catalog.BUCKET_BEAT.sweep and warn == Catalog.BUCKET_BEAT.warn and swing.brake == {"pad_id": "brake-board"}, "The block writes the level's beat, braked by its crank: %s" % [swing])
	var broken := level.duplicate(true)
	var bad: Dictionary = broken.stages[0].swings[0]
	bad.lane.surface_id = "nowhere"
	bad.warn_ticks = 60
	bad.outcome = "flew"
	var found := " ".join(Swings.problems(broken))
	_check("lane" in found and "hanging back" in found and "unknown outcome" in found, "A lane off the level, a beat with no rest and an unknown outcome are named: " + found)
	var source := Catalog.source()
	source.stages[0].blocks[4].brake = "no-such-board"
	_check(" ".join(StageBlocks.problems(source)).contains("brakes on no-such-board"), "A brake on a board the stage does not place is named")

## A first turn of Go On Ahead from the level's start, the other pip standing.
func _first() -> RefCounted:
	var sim: RefCounted = Registry.simulation_script(KEY).new()
	_check(Registry.reset_simulation(sim, KEY, level, STAGE, Journey.initial_checkpoint(level), {}, "a"), "The stage's first turn starts: " + str(sim.error))
	return sim

func _place(sim: RefCounted, slot: String, at: Dictionary) -> void:
	var player: Dictionary = sim._players[slot].duplicate()
	player.merge(at, true)
	sim._players[slot] = player

func _count(sim: RefCounted) -> int:
	return int(sim._swing_counts[ID])

func _beat() -> void:
	var sim := _first()
	var creaks: Array = []
	var sweeps: Array = []
	for step in range(1, 4 * period + 1):
		var snap: Dictionary = sim.step({})
		if "swing_creak:" + ID in snap.events: creaks.append(step)
		if "swing:" + ID in snap.events: sweeps.append(step)
		if step == period - 9: _check(snap.swings[ID] == {"phase": period - 9, "pass": 0, "held": false}, "The screen reads where the beat is: %s" % [snap.swings])
		if step == period + 3: _check(snap.swings[ID] == {"phase": 3, "pass": 0, "held": false}, "Its rest still finishes the pass before: %s" % [snap.swings])
		if step == period + period - 9: _check(snap.swings[ID] == {"phase": period - 9, "pass": 1, "held": false}, "The next pass goes the other way: %s" % [snap.swings])
	_check(_count(sim) == 4 * period, "Unbraked, the counter goes up once a tick: %d" % _count(sim))
	_check(creaks == [rest, rest + period, rest + 2 * period, rest + 3 * period] and sweeps == [rest + warn, rest + warn + period, rest + warn + 2 * period, rest + warn + 3 * period], "It creaks warn_ticks before each sweep, every beat: %s, %s" % [creaks, sweeps])
	_check(Swings.resting(swing, 0) and Swings.warning(swing, rest) and Swings.sweeping(swing, rest + warn) and Swings.resting(swing, period), "A beat hangs back, warns, then sweeps")

func _hit() -> void:
	var sim := _first()
	_place(sim, sim.active_slot, NEAR)
	for step in range(rest + warn - 1): sim.step({})
	_check(not sim.finished and sim._drowned.is_empty(), "Hanging back or creaking, the bucket knocks nobody off the plank")
	var snap: Dictionary = sim.step({})
	var knocked: Dictionary = snap.get("drowned", {})
	_check(sim.finished and str(knocked.get("slot", "")) == sim.active_slot and str(knocked.get("swing", "")) == ID and "knocked:" + ID in snap.events and "fell:" + sim.active_slot in snap.events, "On its first sweep tick it knocks the pip on the plank's near side off: %s" % [knocked])
	_check(knocked.get("fell", false) and knocked.get("sky", false) and sim.commit_reason() == Runtime.FELL_YOU, "With no water under the plank it falls into the sky, as any knock-off there does: %s" % [knocked])
	# On the far half it is struck only once the bucket gets there.
	var far := _first()
	_place(far, far.active_slot, {"x": 200, "z": 248, "height": 0, "surface_id": "garden-plank"})
	var struck := -1
	for step in range(1, period + 1):
		far.step({})
		if far.finished:
			struck = step
			break
	var pip: Dictionary = far._players[far.active_slot]
	var expected := range(rest + warn, period).filter(func(count: int) -> bool: return Swings.struck(swing, count, pip))
	_check(not expected.is_empty() and struck == expected[0] and struck > rest + warn, "On the far half of the plank it is struck later in the sweep, where the bucket is: tick %d" % struck)
	# Off the bucket's stretch of the plank, or beside it, the sweep passes by.
	for spot: Dictionary in [{"x": 100, "z": 220, "height": 0, "surface_id": "garden"}, {"x": 300, "z": 220, "height": 0, "surface_id": "garden-east"}]:
		var beside := _first()
		_place(beside, beside.active_slot, spot)
		for step in range(4 * period): beside.step({})
		_check(not beside.finished, "Where the bucket never passes, the sweep passes by: %s" % [spot])

## The swing piece drawn from the simulation's own beat, tick by tick, over
## two passes: the bucket's middle is over the lane exactly on the sweep
## ticks, over a pip exactly when Swings.struck knocks it off, and low enough
## to hit it there.
func _drawn() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var piece: RefCounted = SwingPiece.build("crane_bucket", swing, 0.0, 0.0, holder)
	var lane: Array = swing.lane.rect_cm
	var wrong: Array = []
	var reach := float(int(lane[3]) - int(lane[1])) / 2.0
	var off: Array = []
	for count in range(0, 2 * int(swing.period_ticks) + 5):
		piece.set_beat(Swings.view(swing, count, false), true)
		var at: Vector3 = piece.bucket_point() * 100.0
		var over := at.z > float(lane[1]) and at.z < float(lane[3]) and absf(at.x - 200.0) < 1.0
		if over != Swings.sweeping(swing, count): off.append(count)
		if not Swings.sweeping(swing, count): continue
		if at.y > 80.0: wrong.append("%d high %.0f" % [count, at.y])
		for z in range(190, 252, 6):
			var spot := {"x": 200, "z": z, "surface_id": "garden-plank"}
			var gap := absf(at.z - float(z))
			if Swings.struck(swing, count, spot) and gap > reach + 0.5: wrong.append("%d struck %d away" % [count, gap])
			if not Swings.struck(swing, count, spot) and gap < reach - 0.5: wrong.append("%d passes %d over" % [count, gap])
	_check(off.is_empty(), "The drawn bucket is over the lane on exactly the sweep ticks: off on %s" % [off])
	_check(wrong.is_empty(), "On each sweep tick it is over and low enough to hit exactly the pips the simulation knocks off: %s" % [wrong])
	# Parked by the brake it hangs still at the top of its swing, off the lane.
	var parked := Swings.view(swing, rest - 1, true)
	piece.set_beat(parked, true)
	var still: Vector3 = piece.bucket_point()
	for frame in range(30): piece.advance(1.0 / 60.0)
	_check(parked.held and piece.bucket_point().is_equal_approx(still) and not piece.moving() and still.z * 100.0 < float(lane[1]), "Held, it waits still at the top of its swing, off the lane")
	# Between snapshots it runs on smoothly at the tick rate, never far ahead.
	piece.set_beat(Swings.view(swing, rest + warn + 1, false), true)
	var before: Vector3 = piece.bucket_point()
	piece.advance(1.0 / 60.0)
	var moved: float = piece.bucket_point().distance_to(before)
	_check(moved > 0.0 and moved < 0.05, "Between snapshots it moves on a little each frame: %.3f m" % moved)
	# A knocked pip is shoved past the edge the bucket heads for.
	piece.set_beat(Swings.view(swing, rest + warn, false), true)
	var out: Vector3 = piece.shove(Vector3(2.0, 0.0, 2.2))
	piece.set_beat(Swings.view(swing, rest + warn + period, false), true)
	var back: Vector3 = piece.shove(Vector3(2.0, 0.0, 2.2))
	_check(out.z > float(lane[3]) / 100.0 + 0.2 and back.z < float(lane[1]) / 100.0 - 0.2 and is_equal_approx(out.x, 2.0), "A knocked pip is shoved past the lane's edge the bucket heads for: %s, %s" % [out, back])
	holder.free()

## A pip in the lane is never drawn through: from the first touch until the
## simulation knocks it off the bucket stops at the pip's surface (a solid
## cylinder against the pip's body), the pip strains the whole time, and the
## bucket swings on smoothly once the pip is gone. Without the pip the same
## beat does go through its body (the old drawing), so this guards the fix.
func _press() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var lane: Array = swing.lane.rect_cm
	var checked := 0
	for spot: Vector3 in [Vector3(2.0, 0.0, 1.95), Vector3(2.0, 0.0, 2.2), Vector3(2.0, 0.0, 2.48), Vector3(1.85, 0.0, 2.2), Vector3(2.15, 0.0, 2.0)]:
		var player := {"x": int(spot.x * 100.0), "z": int(spot.z * 100.0), "surface_id": "garden-plank"}
		for from in [rest, rest + period]:
			var free: RefCounted = SwingPiece.build("crane_bucket", swing, 0.0, 0.0, holder)
			var pressed: RefCounted = SwingPiece.build("crane_bucket", swing, 0.0, 0.0, holder)
			var pip := [{"slot": "p0", "at": spot, "live": true}]
			var closest_free := INF
			var closest := INF
			var strained := 0
			var knocked := -1
			for count in range(from, from + 2 * int(swing.period_ticks)):
				if Swings.struck(swing, count, player):
					knocked = count
					break
				var view := Swings.view(swing, count, false)
				free.set_beat(view, true)
				free.press([], 0.0)
				pressed.set_beat(view, true)
				var reaction: Dictionary = pressed.press(pip, 1.0 / 30.0)
				if reaction.has("p0"):
					strained += 1
					_check(float(reaction.p0.amount) > 0.0 and float(reaction.p0.amount) <= 1.0 and float(reaction.p0.away.y) != 0.0, "A touched pip strains, pushed along the jib: %s" % [reaction])
				closest_free = minf(closest_free, _gap(free, spot))
				closest = minf(closest, _gap(pressed, spot))
				checked += 1
			_check(knocked > from, "The pip at %s is knocked off in the window from %d (%d)" % [spot, from, knocked])
			_check(closest_free < 0.1 or spot.x != 2.0, "The bucket comes within a hand of the pip at %s before it is knocked off: %.3f" % [spot, closest_free])
			_check(closest >= -0.001, "Before it is knocked off the drawn bucket never overlaps the pip at %s (from %d): %.3f" % [spot, from, closest])
			_check(strained > 0 or closest_free > -0.02 or spot.x != 2.0, "A pip the bucket would overlap strains before it is knocked off: %s" % [spot])
			# Let go, it swings on to its beat at a steady pace, never popping.
			var before: Vector3 = pressed.bucket_point()
			var worst := 0.0
			pressed.press([], 0.0)
			for frame in range(120):
				pressed.advance(1.0 / 60.0)
				var now: Vector3 = pressed.bucket_point()
				worst = maxf(worst, now.distance_to(before))
				before = now
			_check(worst < 0.1, "Let go, the bucket swings on without a pop: %.3f m a frame" % worst)
			free.set_beat(Swings.view(swing, knocked, false), true)
			pressed.set_beat(Swings.view(swing, knocked, false), true)
			pressed.press([], 0.0)
			for frame in range(240): pressed.advance(1.0 / 60.0)
			_check(not pressed.moving() or pressed._lag < 0.001, "Let go, the bucket is back on its beat")
	_check(checked > 60, "The press windows were checked: %d" % checked)
	holder.free()

## Metres between the drawn bucket and a pip's body standing at `spot` (negative: inside it).
func _gap(piece: RefCounted, spot: Vector3) -> float:
	var at: Vector3 = piece.bucket_point()
	var vertical: bool = spot.y + SwingPiece.PIP_HEIGHT > at.y - piece._bucket_half and spot.y < at.y + piece._bucket_half
	if not vertical: return INF
	return Vector2(at.x - spot.x, at.z - spot.z).length() - SwingPiece.PIP_RADIUS - piece._bucket_radius

## The shared fall with a shove (kit/drowning.gd): the pip goes over the edge
## to where it is shoved first, tipping that way, and only then drops, so it
## never falls straight down through the plank.
func _fall() -> void:
	var world := FallWorld.new()
	root.add_child(world)
	var top := Vector3(2.0, 0.0, 2.2)
	var shoved := Vector3(2.0, 0.0, 2.82)
	world.actor_targets["p0"] = top
	var kit: RefCounted = Drowning.new(world)
	kit.show({"slot": "p0", "route": "garden-plank", "fell": true, "sky": true}, shoved)
	var dropped_on_plank := false
	var reached := false
	var tipped := false
	for frame in range(int(Drowning.SHOVE * 60.0) + 40):
		kit.advance(1.0 / 60.0)
		var at: Vector3 = (world.actors.p0 as Node3D).position
		if at.y < top.y - 0.05 and at.z < 2.52: dropped_on_plank = true
		if kit._age >= Drowning.SHOVE and not reached: reached = absf(at.z - shoved.z) < 0.08
		if (world.actors.p0 as Node3D).rotation.x > 0.3: tipped = true
	_check(reached and tipped and not dropped_on_plank, "Knocked off, the pip is shoved over the edge, tipping that way, and drops only past it")
	world.free()

## The least a world gives the fall kit: its pip, targets and terrain.
class FallWorld extends Node3D:
	var actors := {}
	var actor_targets := {}
	var reduced_motion := false
	var camera_focus := ""
	var terrain: Node3D
	func soft_ground(_at: Vector3) -> Dictionary: return {}
	func _init() -> void:
		terrain = Node3D.new()
		add_child(terrain)
		actors["p0"] = FallPip.new()
		terrain.add_child(actors.p0)
	func sphere(radius: float, color: Color, at: Vector3, parent: Node3D) -> MeshInstance3D:
		var ball := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = radius
		ball.mesh = mesh
		ball.position = at
		var look := StandardMaterial3D.new()
		look.albedo_color = color
		ball.material_override = look
		parent.add_child(ball)
		return ball

class FallPip extends Node3D:
	func pose() -> StringName: return &"rest"
	func set_pose(_pose: StringName, _params: Dictionary, _now: bool) -> void: pass
	func set_expression(_face: Variant, _now: bool) -> void: pass

func _brake() -> void:
	# Held from the start: it swings up out of the lane and parks at the top,
	# and nobody on the plank is hurt.
	var sim := _first()
	_place(sim, sim.memory_slot, BRAKE)
	_place(sim, sim.active_slot, PLANK)
	var events: Array = []
	for step in range(300): events.append_array(sim.step({}).events)
	_check(_count(sim) == rest - 1 and Swings.parked(swing, rest - 1) and not sim.finished and not events.any(func(event: String) -> bool: return event.begins_with("swing")), "Braked, it parks at the top of its swing and the plank is safe: count %d" % _count(sim))
	_check(sim.snapshot().swings[ID].held, "The screen shows it held")
	# Let go: the full warning, then the sweep.
	_place(sim, sim.memory_slot, AWAY)
	_place(sim, sim.active_slot, AWAY)
	var creak := -1
	var sweep := -1
	for step in range(1, period + 1):
		var snap: Dictionary = sim.step({})
		if "swing_creak:" + ID in snap.events: creak = step
		if "swing:" + ID in snap.events: sweep = step
	_check(creak == 1 and sweep == 1 + warn, "Let go, it creaks and swings in through the full warning, and only then sweeps: %d, %d" % [creak, sweep])
	# Held mid-swing: it finishes the swing and parks at the top of the next.
	var late := _first()
	for step in range(period + rest + warn): late.step({})
	_place(late, late.memory_slot, BRAKE)
	for step in range(2 * period): late.step({})
	var parked_at := 2 * period + rest - 1
	_check(_count(late) == parked_at and Swings.phase(swing, parked_at) == rest - 1 and late.snapshot().swings[ID].held, "Braked mid-swing, it parks at the top of its next swing: count %d" % _count(late))

## One pip alone, the other away: the bucket is beatable but tight. For each tick of the
## beat a pip could set off across the plank (from the garden, straight on at the walking
## pace, drifting to one side or the other a tick at a time, the way a thumb dodges), a search
## over the simulation's own rule (Swings.struck, a tick either side too, for a late or early
## thumb) says whether some way across is never struck. The windows are the beat's ticks that
## work. The first and last window are then walked through the real engine, garden to garden.
const SOLO_START := 142
const SOLO_ACROSS := 262
## The windows must stay a share of the beat (hard) and at least this many ticks (possible).
const SOLO_MIN := 8
const SOLO_MAX_SHARE := 0.5
## A tick's walk, straight on or a drift to either side: the engine's rounded steps
## (runtime.gd _walk_frame: a diagonal is 6 and 6).
const SOLO_STEPS := {0: Vector2i(8, 0), -1: Vector2i(6, -6), 1: Vector2i(6, 6)}

func _solo() -> void:
	var windows: Array = []
	var ways: Dictionary = {}
	for start in range(period):
		var way := _way_across(start)
		if not way.is_empty():
			windows.append(start)
			ways[start] = way
	var walked := "%d of %d ticks" % [windows.size(), period]
	_check(windows.size() >= SOLO_MIN, "A pip alone can still cross the plank, with %s of the beat to set off in: %s" % [walked, windows])
	_check(float(windows.size()) <= SOLO_MAX_SHARE * float(period), "Alone it takes timing: %s of the beat work (at most %d%%)" % [walked, int(SOLO_MAX_SHARE * 100.0)])
	for start: int in ([windows[0], windows[-1]] if not windows.is_empty() else []):
		var sim := _first()
		_place(sim, sim.memory_slot, AWAY)
		_place(sim, sim.active_slot, {"x": SOLO_START, "z": ways[start][0], "height": 0, "surface_id": "garden"})
		for step in range(start): sim.step({})
		for dz: int in ways[start].slice(1):
			var drift := float(dz)
			sim.step({"move_x": 1.0, "move_z": drift, "interact": false})
		var pip: Dictionary = sim._players[sim.active_slot]
		_check(not sim.finished and sim._drowned.is_empty() and int(pip.x) >= SOLO_ACROSS, "Set off at tick %d, the real engine walks the plank without a knock: at %s, %s" % [start, pip, sim._drowned])

## The z the pip waits at, then its drifts (-1, 0 or 1, one a tick), of some crossing that is
## never struck when set off at beat tick `start`, or [] when none is.
func _way_across(start: int) -> Array:
	var plank: Dictionary = level.bridges.filter(func(b: Dictionary) -> bool: return b.id == "garden-plank")[0]
	# A pip's body keeps its radius off the plank's sides.
	var low := int(plank.rect_cm[1]) + Runtime.PLAYER_RADIUS
	var high := int(plank.rect_cm[3]) - Runtime.PLAYER_RADIUS
	var frontier: Dictionary = {}
	for z in range(low, high + 1, 2): frontier[Vector2i(SOLO_START, z)] = [z]
	var count := start
	for _tick in range(40):
		count += 1
		var next: Dictionary = {}
		for at: Vector2i in frontier:
			for drift: int in SOLO_STEPS:
				var to: Vector2i = at + SOLO_STEPS[drift]
				if to.y < low or to.y > high or next.has(to): continue
				var safe := true
				for late in [-1, 0, 1]:
					if Swings.struck(swing, count + late, {"x": to.x, "z": to.y, "surface_id": "garden-plank"}): safe = false
				if safe: next[to] = frontier[at] + [drift]
		frontier = next
		if frontier.is_empty(): return []
		for at: Vector2i in frontier:
			if at.x >= SOLO_ACROSS: return frontier[at]
	return []

## The stairs' crank worked alone: a pip that cranks the stairs down, lets go and runs for them
## by the best way never gets up. The same run with the partner holding the crank gives the
## walking time from the crank's edge to the stairs' foot, which must beat the grace the stairs
## keep their floor after the crank is let go (the level's "grace_ticks") by MARGIN ticks, and the
## solo run must not end on the cliff. (The shared LONE probe, test_footing, checks the whole climb.)
const STAIRS_PAD := "gate-step"
const STAIRS_ID := "cliff-steps"
const STAIRS_MARGIN := 7
## The best way: straight at the nearest point of the stairs' foot a pip's centre can step onto (their corner (-464, 144)
## pulled in by the pip's radius), then straight up them.
const STAIRS_WAY := [Vector2(-478, 142), Vector2(-478, -30)]

func _stairs_solo() -> void:
	var pad: Dictionary = level.stages[0].pressure_pads.filter(func(p: Dictionary) -> bool: return p.id == STAIRS_PAD)[0]
	var at := {"x": int(pad.position_cm[0]), "z": int(pad.position_cm[1]), "height": 0, "surface_id": str(pad.surface_id)}
	var stairs: Dictionary = level.stairs.filter(func(s: Dictionary) -> bool: return s.id == STAIRS_ID)[0]
	var grace := int(stairs.get("grace_ticks", Runtime.CLOSING_GRACE_TICKS))
	var alone := _run_stairs(at, pad, false)
	var helped := _run_stairs(at, pad, true)
	var walk: int = int(helped.foot) - int(helped.left)
	_check(helped.top > 0, "With the partner cranking, the pip gets up the stairs: %s" % [helped])
	_check(alone.top < 0, "Cranked and let go by the one pip, the stairs are not climbed: %s" % [alone])
	_check(walk >= grace + STAIRS_MARGIN, "The walk from the crank to the stairs (%d ticks) beats their hold after let go (%d ticks) by %d ticks, at least %d" % [walk, grace, walk - grace, STAIRS_MARGIN])
	print("STAIRS SOLO: walk %d ticks, hold %d ticks, margin %d ticks (up the stairs %d)" % [walk, grace, walk - grace, int(helped.top) - int(helped.left)])

## One run: {"left" (tick the pip's centre passes the crank's radius), "foot" (it steps on the
## stairs, -1 never), "top" (it reaches the cliff, -1 never)}.
func _run_stairs(at: Dictionary, pad: Dictionary, held: bool) -> Dictionary:
	var sim := _first()
	_place(sim, sim.memory_slot, at if held else AWAY)
	_place(sim, sim.active_slot, at)
	var found := {"left": -1, "foot": -1, "top": -1}
	var leg := 0
	for tick in range(1, 200):
		var player: Dictionary = sim._players[sim.active_slot]
		var here := Vector2(float(player.x), float(player.z))
		if leg == 0 and here.x <= STAIRS_WAY[0].x + 1.0: leg = 1
		var aim: Vector2 = (STAIRS_WAY[leg] - here).normalized()
		if tick == 1 and not held: aim = Vector2.ZERO
		sim.step({"move_x": aim.x, "move_z": aim.y, "interact": false})
		player = sim._players[sim.active_slot]
		if found.left < 0 and Vector2(float(player.x), float(player.z)).distance_to(Vector2(float(at.x), float(at.z))) > float(pad.radius_cm): found.left = tick
		if found.foot < 0 and str(player.surface_id) == STAIRS_ID: found.foot = tick
		if found.top < 0 and str(player.surface_id) == "cliff": found.top = tick
		if sim.finished or found.top > 0: break
	return found

func _world() -> void:
	var sim := _first()
	for step in range(17): sim.step({})
	var world: Dictionary = sim.save_world()
	_check(world.get("swings", {}) == {ID: 17}, "A stage with a swing saves its counter in the world: %s" % [world.get("swings")])
	var hash_before: String = sim.state_hash()
	var other := _first()
	world.swings[ID] = 50
	other.load_world(world, 0)
	_check(_count(other) == 50, "A turn starting from a world takes its counter over")
	other.step({})
	_check(_count(other) == 51 and other.state_hash() != hash_before, "The counter is in the state hash")
	var back: RefCounted = Registry.simulation_script(KEY).new()
	var checkpoint := Journey.initial_checkpoint(level)
	checkpoint.next_stage_id = "back-for-you"
	checkpoint.stage_index = 1
	checkpoint.checkpoint_hash = Journey.checkpoint_hash(checkpoint)
	back.simulation_version = int(level.simulation_version)
	back._reset_trusted(level, "back-for-you", checkpoint, {}, "a")
	_check(not back.save_world().has("swings") and not back._state_body().has("swings"), "A stage without a swing saves and hashes its world as before")

## The well's bucket rests on the pit's floor: empty it stands a little higher, never
## high enough to walk under, and with the rope held it sinks onto the floor. The
## rules' floor never moves (a pip's place there is the floor's own height), and the
## live pip and a friend's replayed pip read the same snapshot, so one rule draws both.
func _well_bucket() -> void:
	var world: Node3D = Registry.world_script(KEY).new()
	root.add_child(world)
	world.reduced_motion = true
	world.load_level(level)
	await world.show_stage(level.stages[0])
	world.set_process(false)
	var sim := _first()
	var floor_at := {"x": 1180, "z": 28, "height": 0, "surface_id": "well-floor"}
	_place(sim, "p0", floor_at)
	_place(sim, "p1", {"x": 1140, "z": -20, "height": 0, "surface_id": "well-floor"})
	var well: RefCounted = world.well
	for held: bool in [false, true]:
		var state: Dictionary = sim.snapshot().duplicate(true)
		state.hold_pads = {well._bucket_pad: held}
		world.present(state, true)
		var boards: float = well._bucket.top()
		_check(is_equal_approx(boards, BucketPad.SUNK if held else BucketPad.SUNK + BucketPad.SINK), "The bucket is down on the floor while the rope is held and just over it when not (held %s, boards %.3f)" % [held, boards])
		for slot: String in ["p0", "p1"]:
			var target: Vector3 = world.actor_targets[slot]
			var on_floor: Vector3 = world._at({"position_cm": [state.players[slot].x, state.players[slot].z], "surface_id": "well-floor"})
			_check(is_equal_approx(target.y, on_floor.y), "A pip on the well floor is drawn on it, whatever the bucket does (%s, held %s): %.2f vs %.2f" % [slot, held, target.y, on_floor.y])
	world.queue_free()
	await process_frame
