extends SceneTree
## The fog cover's cleared fog (kit/fog_cover.gd) comes only from the stage's
## recorded history (kit/turn_paths.gd), so every way of showing a turn shows
## the same, on Fog Marsh's witness routes (Catch the Pipsport's turns):
## - an earlier turn read from its kept memory trace, the same turn simulated
##   again (no trace kept) and the squares kept on disk (a restart) are the same,
##   and a turn with no inputs or from another stage is left out;
## - the history holds both starts and every earlier turn's path, and nothing
##   of the turn being played;
## - a cover built again mid-turn paints the same mask as the one that watched
##   every tick, and going back to tick 0 (a retry) paints the history's mask
##   again at once, whatever the turn had opened;
## - the next turn paints only what it added, and then shows what a cover
##   built on its history shows; a new view keeps the old mask on screen
##   until the new one is whole;
## - the turn being played opens more as its pip walks;
## - a lantern opens the fog only while the world shows it lit: put out, the
##   fog comes back over what it cleared, and the mask never holds its light.
const Witness = preload("res://tests/fog_marsh_witness.gd")
const Registry = preload("res://services/chapter_registry.gd")
const TurnPaths = preload("res://presentation/kit/turn_paths.gd")
const FogCover = preload("res://presentation/kit/fog_cover.gd")
const MemoryTrace = preload("res://core/physical/memory_trace.gd")
const PathsStore = preload("res://services/turn_paths_store.gd")
const KEY := "fog-marsh@1"
const STAGE := 1
## The lantern stands on a raised floor (m), so a new view moves where it is seen.
const LANTERN_LIFT := 1.2

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)

func _run() -> void:
	var evidence: Dictionary = Witness.new().chapter()
	_check(evidence.error.is_empty(), "the witness routes play: " + str(evidence.error))
	if evidence.error.is_empty(): _paths(evidence)
	print("FOG REVEAL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _sim(evidence: Dictionary, turn: int) -> RefCounted:
	var level: Dictionary = evidence.definition
	var turns: Array = evidence.pairs[STAGE].turns
	var sim: RefCounted = Registry.simulation_script(KEY).new()
	var ok := Registry.reset_simulation(sim, KEY, level, level.stages[STAGE].id, evidence.checkpoints[STAGE], turns[turn - 2], "b", {}, turns.slice(0, turn - 2))
	_check(ok, "turn %d starts: %s" % [turn, sim.error])
	return sim

func _paths(evidence: Dictionary) -> void:
	var level: Dictionary = evidence.definition
	var turns: Array = evidence.pairs[STAGE].turns
	_check(turns.size() >= 3, "Catch the Pipsport takes three turns")
	var sim := _sim(evidence, 3)
	TurnPaths.forget()
	var kept := TurnPaths.of(sim, turns[1], [turns[0]])
	TurnPaths.forget()
	MemoryTrace.enabled = false
	var again := TurnPaths.of(sim, turns[1], [turns[0]])
	MemoryTrace.enabled = true
	_check(kept.points.size() > 300 and kept.points == again.points, "a kept trace and the turn simulated again give the same squares (%d, %d)" % [kept.points.size() / 3, again.points.size() / 3])
	var folder := "user://fog-reveal-%d" % Time.get_ticks_usec()
	PathsStore.attach(folder)
	TurnPaths.forget()
	TurnPaths.of(sim, turns[1], [turns[0]])
	TurnPaths.forget()
	MemoryTrace.enabled = false
	var restarted := TurnPaths.of(sim, turns[1], [turns[0]])
	MemoryTrace.enabled = true
	PathsStore.detach()
	_check(restarted.points == kept.points and DirAccess.get_files_at(folder).size() == 2, "after a restart the kept files give the same, one file a turn")
	for name: String in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	var stripped: Dictionary = turns[1].duplicate()
	stripped.erase("packed")
	stripped.erase("actions")
	var odd := TurnPaths.of(sim, stripped, [evidence.pairs[0].turns[1]])
	_check(odd.points.size() <= 6, "a turn with no inputs or from another stage is left out: only the starts")
	var first := TurnPaths.of(sim, {}, [])
	_check(first.points.size() in [3, 6], "a stage's first turn has only the starts")
	# The second turn, played live over the first.
	var paths := TurnPaths.new()
	paths.set_history(TurnPaths.of(sim, turns[0], []))
	var holder := Node3D.new()
	root.add_child(holder)
	var lanterns := {}
	for lever: Dictionary in level.stages[STAGE].levers:
		if str(lever.id) == "north-lantern": lanterns[lever.id] = Vector3(float(lever.position_cm[0]) / 100.0, LANTERN_LIFT, float(lever.position_cm[1]) / 100.0)
	var watching: RefCounted = FogCover.build("fog", level.islands, lanterns, holder)
	_check(watching != null, "the fog look has a cover")
	if watching == null:
		holder.free()
		return
	_check_smooth_edge(watching)
	_check_trail_edge(level, lanterns, holder)
	watching.show_paths(paths)
	var clock := _settle(watching, 0.0)
	var history_mask: PackedByteArray = watching.mask_bytes().duplicate()
	var history_stamps: int = watching.stamp_count()
	var live := _sim(evidence, 2)
	var inputs: Array = live.expand_recording_inputs(turns[1])
	var half := inputs.size() / 2
	for index in range(half):
		var state: Dictionary = live.step(inputs[index])
		watching.paths_changed(paths.note(state))
		clock += 1.0 / 30.0
		watching.advance(1.0 / 30.0, clock)
	for _frame in range(200):
		clock += 0.1
		watching.advance(0.1, clock)
	_check(watching.stamp_count() > history_stamps, "the turn being played opens more as its pip walks (%d stamps, %d before)" % [watching.stamp_count(), history_stamps])
	var built: RefCounted = FogCover.build("fog", level.islands, lanterns, holder)
	built.show_paths(paths)
	_settle(built, clock)
	_check(built.mask_bytes() == watching.mask_bytes(), "a cover built again mid-turn paints the same mask as the one that watched every tick")
	built.set_clear(0.5)
	_check(built.node.visible and is_equal_approx(float(built.node.material_override.get_shader_parameter("clear_share")), 0.5), "an ending fades the whole cover by a share")
	built.set_clear(1.0)
	_check(not built.node.visible and built.mask_bytes() == watching.mask_bytes(), "a cleared cover is hidden and its mask is left as it was")
	built.set_clear(0.0)
	_check(built.node.visible, "and the cover comes back whole")
	watching.paths_changed(paths.note(_sim(evidence, 2).snapshot()))
	_check(watching.mask_bytes() == history_mask and paths.live_points.is_empty(), "back at tick 0 (a retry) the mask is the history's again, at once")
	_check(built.mask_bytes() != history_mask, "and the walked turn had opened more than the history")
	# The whole turn walked, then the next turn starts over its new history.
	var replayed := _sim(evidence, 2)
	for input: Dictionary in replayed.expand_recording_inputs(turns[1]):
		watching.paths_changed(paths.note(replayed.step(input)))
		clock += 1.0 / 30.0
		watching.advance(1.0 / 30.0, clock)
	clock = _settle(watching, clock)
	paths.set_history(kept)
	watching.show_paths(paths)
	var started := clock
	clock = _settle(watching, clock)
	var fresh: RefCounted = FogCover.build("fog", level.islands, lanterns, holder)
	fresh.show_paths(paths)
	var fresh_frames := roundi((_settle(fresh, clock) - clock) * 60.0)
	var turn_frames := roundi((clock - started) * 60.0)
	_check(watching.mask_bytes() == fresh.mask_bytes() and watching.stamp_count() == fresh.stamp_count(), "a new turn's cover shows the same as one built on its history (%d stamps, %d)" % [watching.stamp_count(), fresh.stamp_count()])
	_check(turn_frames < fresh_frames, "painting only what the turn added (%d frames, %d for the whole)" % [turn_frames, fresh_frames])
	# A new view paints a second mask and shows it once it is whole.
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	holder.add_child(camera)
	camera.look_at_from_position(Vector3(-8, 10, 4), Vector3.ZERO)
	camera.make_current()
	var shown: PackedByteArray = watching.mask_bytes().duplicate()
	clock += 1.0 / 60.0
	watching.advance(1.0 / 60.0, clock)
	_check(watching.painting() and watching.mask_bytes() == shown, "a new view keeps the old mask on screen while the new one paints")
	_settle(watching, clock)
	var viewed: RefCounted = FogCover.build("fog", level.islands, lanterns, holder)
	viewed.show_paths(paths)
	_settle(viewed, clock)
	_check(watching.mask_bytes() == viewed.mask_bytes(), "then shows the same as a cover built under that view")
	_lamps(level, holder, lanterns, paths)
	holder.free()

## A lantern clears the fog only while it is lit: lit, the light reaches, put
## out it eases back to nothing, and none of it is kept on the mask. The same
## snapshots on the same clock give the same light, and a new turn sets it at once.
func _lamps(level: Dictionary, holder: Node3D, lanterns: Dictionary, paths: RefCounted) -> void:
	var id := "north-lantern"
	var cover: RefCounted = FogCover.build("fog", level.islands, lanterns, holder)
	var twin: RefCounted = FogCover.build("fog", level.islands, lanterns, holder)
	cover.show_paths(paths)
	twin.show_paths(paths)
	var clock := _settle(cover, 0.0)
	_settle(twin, 0.0)
	var walked: PackedByteArray = cover.mask_bytes().duplicate()
	var out := {id: false}
	var lit := {id: true}
	cover.present(out)
	_check(cover.lamp_radius(id) == 0.0 and _shader_radius(cover) == 0.0, "a lantern that is out opens no fog")
	cover.present(lit)
	twin.present(out)
	twin.present(lit)
	var halfway := clock + FogCover.LANTERN_GROW * 0.5
	cover.advance(1.0 / 60.0, halfway)
	twin.advance(1.0 / 60.0, halfway)
	var middle: float = cover.lamp_radius(id)
	_check(middle > 0.0 and middle < FogCover.LANTERN_REACH and is_equal_approx(middle, _shader_radius(cover)), "a lit lantern pushes the fog back over a moment (%.2f m)" % middle)
	_check(is_equal_approx(middle, twin.lamp_radius(id)), "the same snapshots on the same clock give the same light")
	clock += FogCover.LANTERN_GROW * 2.0
	cover.advance(1.0 / 60.0, clock)
	_check(is_equal_approx(cover.lamp_radius(id), FogCover.LANTERN_REACH) and cover.mask_bytes() == walked, "lit, it reaches its full radius and keeps nothing on the mask")
	cover.present(out)
	clock += FogCover.LANTERN_GROW * 0.5
	cover.advance(1.0 / 60.0, clock)
	var easing: float = cover.lamp_radius(id)
	_check(easing > 0.0 and easing < FogCover.LANTERN_REACH, "put out, the fog comes back over a moment (%.2f m left)" % easing)
	clock += FogCover.LANTERN_GROW * 2.0
	cover.advance(1.0 / 60.0, clock)
	_check(cover.lamp_radius(id) == 0.0 and _shader_radius(cover) == 0.0 and cover.mask_bytes() == walked, "and covers all it opened: the walked squares are all that is left open")
	# Frame by frame through both fades, past their ends: the light only ever moves
	# one way, never jumps back (no frame where the fog is whole again), and what
	# the shader is given is what the cover says, with the mask never touched.
	for target: Dictionary in [lit, out]:
		cover.present(target)
		var rising: bool = target[id]
		var last: float = cover.lamp_radius(id)
		var smooth := true
		var jump := 0.0
		var steps := roundi(FogCover.LANTERN_GROW * 60.0) + 30
		for _frame in range(steps):
			clock += 1.0 / 60.0
			cover.advance(1.0 / 60.0, clock)
			var now: float = cover.lamp_radius(id)
			var moved := (now - last) if rising else (last - now)
			if moved < -0.0001 or not is_equal_approx(now, _shader_radius(cover)) or cover.mask_bytes() != walked: smooth = false
			jump = maxf(jump, absf(now - last))
			last = now
		_check(smooth and is_equal_approx(last, FogCover.LANTERN_REACH if rising else 0.0), "%s fades in one smooth move with no frame back" % ["lighting" if rising else "putting out"])
		_check(jump < FogCover.LANTERN_REACH * 0.1, "and no frame jumps (largest step %.3f m)" % jump)
	# A turn that starts with the lantern lit (the world carried over) shows it open at once.
	cover.show_paths(paths)
	cover.present(lit)
	_check(is_equal_approx(cover.lamp_radius(id), FogCover.LANTERN_REACH), "a new turn starts with a lit lantern fully open")
	cover.show_paths(paths)
	cover.present(out)
	_check(cover.lamp_radius(id) == 0.0, "and with it out, closed")
	# Whoever speaks stands clear of it for as long as it speaks, and a lit lantern keeps its light.
	cover.advance(1.0 / 60.0, clock)
	cover.open_round({"keeper": Vector3(1, 0, 2)})
	clock += FogCover.SPEAK_GROW
	cover.advance(1.0 / 60.0, clock)
	var spoken: float = _shader_radius(cover)
	_check(spoken >= FogCover.SPEAK_REACH and spoken <= FogCover.SPEAK_REACH * FogCover.LOWEST and cover.mask_bytes() == walked, "the fog clears round whoever speaks (%.2f m) and keeps nothing on the mask" % spoken)
	cover.present(lit)
	clock += FogCover.LANTERN_GROW
	cover.advance(1.0 / 60.0, clock)
	_check(is_equal_approx(_shader_radius(cover), FogCover.LANTERN_REACH), "a lit lantern comes first")
	cover.present(out)
	cover.open_round({})
	clock += FogCover.LANTERN_GROW
	cover.advance(1.0 / 60.0, clock)
	_check(_shader_radius(cover) == 0.0 and cover._speakers.is_empty(), "and it shuts again when nobody speaks")

func _shader_radius(cover: RefCounted) -> float:
	var lamps: PackedVector4Array = cover.node.material_override.get_shader_parameter("lamps")
	return lamps[0].w

## Advances `cover` frame by frame until it owes no paint.
func _settle(cover: RefCounted, clock: float) -> float:
	var frames := 0
	while cover.painting() and frames < 3000:
		clock += 1.0 / 60.0
		cover.advance(1.0 / 60.0, clock)
		frames += 1
	_check(not cover.painting(), "the cover's paint finishes within bounded frames (%d)" % frames)
	return clock

## A stamp walked forward opens the fog in small steps, never a texel (half a
## metre) at a time: the row of texels through a stamp's middle changes by a
## small share between one stamp step (a quarter texel) of the middle and the next, also
## across a texel border (a stamp snapped to a whole texel jumps by most of it).
func _check_smooth_edge(cover: RefCounted) -> void:
	var worst := 0
	var previous := {}
	for step in range(0, 17):
		var middle := 4.0 + step * 0.25
		var cell := floori(middle)
		var kernel: Array = cover._kernel(1.3, Vector2(middle - cell, 0.5))
		var offsets: PackedInt32Array = kernel[0]
		var values: PackedByteArray = kernel[1]
		var row := {}
		for index in range(offsets.size()):
			if absi(offsets[index]) <= int(kernel[2]): row[cell + offsets[index]] = int(values[index])
		for texel: int in range(0, 14):
			var now := int(row.get(texel, 0))
			if not previous.is_empty(): worst = maxi(worst, absi(now - int(previous.get(texel, 0))))
		previous = row
	_check(worst <= 100, "a stamp walked forward changes no texel by more than 100 of 255 a step (worst %d)" % worst)

## The way walked is not a straight tube: a straight walk stamped every
## STAMP_STEP clears a band whose width (the openness summed down each column of
## texels, in texels) varies along the walk, by a bounded amount, and the same
## walk stamped again clears the same.
func _check_trail_edge(level: Dictionary, lanterns: Dictionary, holder: Node3D) -> void:
	var widths: Array = []
	var bands: Array = []
	for pass_number in range(2):
		var cover: RefCounted = FogCover.build("fog", level.islands, lanterns, holder)
		var start: Vector2 = cover._rect.position + Vector2(12.0, cover._rect.size.y * 0.5)
		for step in range(0, 160):
			var at := Vector3(start.x + step * FogCover.STAMP_STEP, cover._base, start.y)
			cover._paint([at, cover._path_radius(at)], false)
		var first := int((start.x + 4.0 - cover._rect.position.x) / FogCover.MASK_CELL)
		var last := int((start.x + 16.0 - cover._rect.position.x) / FogCover.MASK_CELL)
		var columns := PackedFloat32Array()
		for column in range(first, last):
			var total := 0.0
			for row in range(cover._size.y): total += float(cover._bytes[row * cover._size.x + column]) / 255.0
			columns.append(total)
		widths.append(columns)
		bands.append(cover._bytes.duplicate())
	var run: PackedFloat32Array = widths[0]
	var low := run[0]
	var high := run[0]
	var radius_low := 99.0
	var radius_high := 0.0
	var step_worst := 0.0
	var previous := -1.0
	for step in range(0, 400):
		var radius: float = FogCover.new()._path_radius(Vector3(step * FogCover.STAMP_STEP, 0.0, 3.0))
		radius_low = minf(radius_low, radius)
		radius_high = maxf(radius_high, radius)
		if previous >= 0.0: step_worst = maxf(step_worst, absf(radius - previous))
		previous = radius
	for value: float in run:
		low = minf(low, value)
		high = maxf(high, value)
	_check(high - low >= 0.5, "a straight walk clears a band that is not a straight tube: width %.2f to %.2f texels" % [low, high])
	_check(radius_high - radius_low >= 0.3 and step_worst <= 0.11 and radius_low >= FogCover.PATH_RADIUS * 0.55 and radius_high <= FogCover.PATH_RADIUS * 1.45, "the trail's width varies by a bounded amount, slowly (%.2f to %.2f m, worst %.2f a step)" % [radius_low, radius_high, step_worst])
	_check(bands[0] == bands[1], "the same walk clears the same trail every time")
