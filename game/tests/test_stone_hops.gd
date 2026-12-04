extends SceneTree
## The hop from stepping stone to stone (kit/stone_hops.gd): a function of the
## drawn position only, so live play, replays and fast-forward draw the same
## hop; it lifts only the body, never the root, and Reduce motion draws none.
const StoneHops = preload("res://presentation/kit/stone_hops.gd")
const Spirit = preload("res://presentation/spirit_visual.gd")
const World = preload("res://presentation/tide_world.gd")
const JourneyCatalog = preload("res://core/journey/stage_catalog.gd")
var checks := 0
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	_arc()
	_body()
	_tide()
	print("STONE HOPS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _row(across_x: bool) -> StoneHops:
	var deck := Node3D.new()
	deck.position = Vector3(10, 0, 4)
	for along: float in [-1.2, 0.0, 1.2]:
		var stone := Node3D.new()
		stone.position = Vector3(along, 0, 0) if across_x else Vector3(0, 0, along)
		deck.add_child(stone)
		StoneHops.mark(stone, "stone", 0.4)
	var hops := StoneHops.new()
	hops.add_row(deck, across_x, -2.0, 2.0)
	deck.free()
	return hops

func _arc() -> void:
	for across_x: bool in [true, false]:
		var hops := _row(across_x)
		var at := func(along: float, aside: float = 0.0) -> Vector2: return Vector2(10 + along, 4 + aside) if across_x else Vector2(10 + aside, 4 + along)
		_check(hops.active() and hops.rows.size() == 1 and hops.rows[0].spots.size() == 5, "A row is its stones and both banks")
		_check(hops.lift(at.call(0.0)) == 0.0 and hops.lift(at.call(1.2)) == 0.0 and hops.lift(at.call(-1.2)) == 0.0, "A pip on a stone's middle is not lifted")
		var peak: float = hops.lift(at.call(0.6))
		_check(is_equal_approx(peak, StoneHops.TYPES.stone.height), "Half way between two stones is the top of the hop")
		_check(hops.lift(at.call(0.5)) > 0.0 and hops.lift(at.call(0.5)) < peak and hops.lift(at.call(0.7)) < peak, "The hop rises and falls either side of the top")
		_check(hops.lift(at.call(0.3)) == 0.0 and hops.lift(at.call(0.39)) == 0.0 and hops.lift(at.call(0.81)) == 0.0 and hops.lift(at.call(0.9)) == 0.0, "Anywhere on a stone's top, rim included, the pip rests: it is never drawn mid-hop on a stone")
		var crouch := hops.apply_probe(at.call(0.35))
		_check(crouch.y > 0.0 and crouch.x == 0.0 and hops.apply_probe(at.call(0.6)).y == 0.0 and hops.apply_probe(at.call(0.0)).y == 0.0, "A pip crouches over the last stretch of a landing and never in the air or mid-stone")
		_check(hops.lift(at.call(1.8)) > 0.0 and hops.lift(at.call(-1.8)) > 0.0, "The first and last stones are hopped to from the banks")
		_check(hops.lift(at.call(-2.5)) == 0.0 and hops.lift(at.call(2.5)) == 0.0, "On the banks there is no hop")
		_check(hops.lift(at.call(0.6, 1.0)) == 0.0, "Far beside the row there is no hop")
		var same: Array = [hops.lift(at.call(0.45)), hops.lift(at.call(0.45))]
		_check(same[0] == same[1], "The same spot always lifts the same")
	_check(not StoneHops.new().active() and StoneHops.new().lift(Vector2.ZERO) == 0.0, "A world with no stones does no work")

func _body() -> void:
	var spirit := Spirit.new()
	root.add_child(spirit)
	spirit.position = Vector3(3, 1, 2)
	var placed := spirit.transform
	var shadow := spirit.ground_shadow.transform
	spirit.hop_lift = 0.1
	spirit.advance_motion(Vector3.ZERO, 1.0 / 60.0, false)
	_check(is_equal_approx(spirit.facing.position.y, 0.1), "The body lifts by the hop")
	_check(spirit.transform == placed and spirit.ground_shadow.transform == shadow, "The root and the shadow never move")
	spirit.advance_motion(Vector3.ZERO, 1.0 / 60.0, true)
	_check(spirit.facing.position.y > 0.0 and spirit.facing.position.y < 0.1, "Reduce motion keeps a tiny lift")
	spirit.hop_lift = 0.0
	spirit.hop_crouch = 1.0
	spirit.motion_blend = 1.0
	spirit.advance_motion(Vector3.ZERO, 1.0 / 60.0, false)
	var crouched: float = spirit.upper_body.scale.y
	spirit.hop_crouch = 0.0
	spirit.advance_motion(Vector3.ZERO, 1.0 / 60.0, false)
	_check(crouched < spirit.upper_body.scale.y, "A walking pip on a landing's rim is squashed down before it springs")
	spirit.advance_motion(Vector3.ZERO, 1.0 / 60.0, true)
	var lifted := 0
	var landed: Array = [0, ""]
	spirit.hop_landed.connect(func(kind: String) -> void:
		landed[0] += 1
		landed[1] = kind)
	var hops := _row(true)
	for along: float in [0.3, 0.5, 0.6, 0.7, 0.9]:
		hops.apply(spirit, Vector2(10 + along, 4))
		if spirit.hop_lift > 0.0: lifted += 1
	_check(lifted == 3 and landed == [1, "stone"], "A hop lands once, naming the piece, as the feet come back to the stone")
	spirit.reset_motion()
	_check(spirit.hop_lift == 0.0 and spirit.facing.position.y == 0.0, "A reset lands the pip")
	spirit.free()

## Real Turn of the Tide stones: collected from the laid decks, lifting between two of them.
func _tide() -> void:
	var level := JourneyCatalog.definition("turn-of-the-tide@3")
	var checkpoint := JourneyCatalog.initial_checkpoint(level)
	var world: Node3D = World.new()
	root.add_child(world)
	world.reduced_motion = true
	world.set_process(false)
	world.load_level(level)
	world.show_stage(level.stages[0])
	world.present_history(checkpoint)
	var hops: StoneHops = world.stone_hops
	_check(hops.active(), "Tide's stepping stones are collected from the laid decks")
	var row: Dictionary = {}
	for each: Dictionary in hops.rows:
		if each.spots.size() >= 3: row = each
	_check(not row.is_empty() and row.kind == "stone", "Each crossing's stones are one row of the stone piece type")
	if not row.is_empty():
		var a: Dictionary = row.spots[1]
		var b: Dictionary = row.spots[2]
		var peak := 0.0
		for step in range(1, 20): peak = maxf(peak, hops.lift(a.at.lerp(b.at, float(step) / 20.0)))
		_check(hops.lift(a.at) == 0.0 and peak > 0.0, "Between two of Tide's stones the pip hops, on a stone it stands")
	world.queue_free()

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(label)
