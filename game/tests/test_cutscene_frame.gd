extends SceneTree
## What every ending scene draws on the screen, on a long phone (20:9) with a camera cutout on its left side:
## - the letterbox bars cover the whole visible screen, under the cutout too (the scene layer sits inside the safe inset, and bars
##   anchored to it stopped short, letting the game show through at the left ends);
## - the Skip button and the Jump card sit wholly inside the safe area (a position read against the visible rect's corner, not the
##   layer's own, pushed them out of the screen by the cutout's width);
## - the water's rings follow what floats for the whole scene: The Falls' raft rings the water where it starts and where it ends up.
const EndingPlayer = preload("res://presentation/ending_player.gd")
const SafeArea = preload("res://presentation/safe_area.gd")
const Registry = preload("res://services/chapter_registry.gd")
const Catalog = preload("res://core/journey/stage_catalog.gd")
const KEY := "the-falls@1"
const LONG := Vector2i(1600, 720)
## The cutout takes this much of the left side (screen pixels).
const CUTOUT := 96.0

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = LONG
	SafeArea.simulate(Rect2(CUTOUT, 0.0, float(LONG.x) - CUTOUT, float(LONG.y)))
	var screen := Rect2(Vector2.ZERO, Vector2(LONG))
	var safe := SafeArea.rect(root)
	_check(safe.position.x > 1.0 and safe.size.x < screen.size.x, "the simulated cutout insets the safe area (%s)" % safe)
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	SafeArea.inset(ui, safe)
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(overlay)
	var level := Registry.definition(KEY)
	var world: Node3D = Registry.world_script(KEY).new()
	root.add_child(world)
	world.reduced_motion = true
	world.load_level(level)
	world.show_stage(level.stages[-1])
	world.present_history(Catalog.initial_checkpoint(level))
	await process_frame
	var data: Dictionary = load("res://content/endings/the_falls.gd").DATA
	var player: Node = EndingPlayer.new()
	player.skippable = true
	player.asked_of = {"carrier": true, "other": true}
	root.add_child(player)
	player.set_process(false)
	_check(player.start(world, data, {"players": {"p0": {"carrying": ""}, "p1": {"carrying": "pipsport"}}}, overlay), "the Falls ending starts")
	await process_frame
	var seen_bars := false
	var seen_jump := false
	var raft_spots: Array[Vector2] = []
	var guard := 0
	var next_sample := 0.3
	while player.playing and guard < 9000:
		guard += 1
		if player.holding():
			if not seen_jump:
				seen_jump = true
				_skip(player, safe)
				var card := Rect2(player._jump.position + player._layer.global_position, player._jump.size)
				_check(screen.encloses(card.grow(-1.0)), "the Jump card is on the screen (%s)" % card)
			player.answer()
		player.advance(1.0 / 30.0)
		if player.t >= next_sample:
			next_sample += 0.5
			_ring_on_raft(world, player, raft_spots)
		if not seen_bars and player._bars[0].visible and player._bars[0].anchor_bottom > 0.05:
			seen_bars = true
			_bars(player, screen)
	_check(seen_bars, "the bars slide in")
	_check(seen_jump, "the Falls ending stops at its Jump")
	var first: Vector2 = raft_spots[0]
	var travelled := 0.0
	for spot: Vector2 in raft_spots: travelled = maxf(travelled, spot.distance_to(first))
	_check(travelled > 0.3, "the raft moves in the scene (%.2f m)" % travelled)
	player.free()
	world.free()
	SafeArea.simulate(Rect2())
	print("CUTSCENE FRAME: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _bars(player: Node, screen: Rect2) -> void:
	for bar: ColorRect in player._bars:
		var box := bar.get_global_rect()
		_check(box.position.x <= screen.position.x + 0.5 and box.end.x >= screen.end.x - 0.5, "the %s bar spans the whole screen width, under the cutout (%s)" % [bar.name, box])
	var top: Rect2 = player._bars[0].get_global_rect()
	var bottom: Rect2 = player._bars[1].get_global_rect()
	_check(absf(top.position.y - screen.position.y) < 0.5 and absf(bottom.end.y - screen.end.y) < 0.5, "the bars meet the top and bottom of the screen (%s, %s)" % [top, bottom])

func _skip(player: Node, safe: Rect2) -> void:
	var skip: Button = player._skip_button
	_check(skip != null and skip.visible, "the Skip button is shown")
	if skip == null: return
	var box := skip.get_global_rect()
	_check(safe.grow(0.5).encloses(box), "the Skip button is wholly inside the safe area (%s in %s)" % [box, safe])

## The nearest ring spot to the raft's middle, in terrain metres, appended to `into` (0.1 m of it counts as ringing it).
func _ring_on_raft(world: Node3D, player: Node, into: Array[Vector2]) -> void:
	var node: Node3D = player._props["raft"]
	var hull: Dictionary = player._hull_of("raft", player.compiled_specs["raft"])
	var at: Vector3 = world.terrain.to_local(node.to_global(hull.centre))
	var middle := Vector2(at.x, at.z)
	var best := INF
	var found := Vector2.ZERO
	for spot: Vector4 in world.waters.look.ring_spots():
		var plan := Vector2(spot.x, spot.y)
		if plan.distance_to(middle) < best:
			best = plan.distance_to(middle)
			found = plan
	if raft_visible(node): _check(best < 0.12, "a ring spreads from the raft's middle at t=%.1f (nearest %.2f m)" % [player.t, best])
	into.append(middle)

func raft_visible(node: Node3D) -> bool:
	return node.visible

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
		print("FAIL: " + message)
