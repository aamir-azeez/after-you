extends SceneTree
## A pip in and out of the bucket at the bottom of the Wishing Well, on the real play screen (tests/steady_walk_rig.gd), measured as
## drawn, frame by frame: it walks in off the rope bridge or comes down the mouth, alone or with its friend in there. It never
## moves faster than on the lawn, never steps up or down by more than onto any pad, and stands on the bucket's boards; the
## bucket never hangs high enough to walk under, and what lies in the well pushes nobody aside.
const Rig = preload("res://tests/steady_walk_rig.gd")
const PadKit = preload("res://presentation/kit/pieces/pad.gd")
const KEY := "the-wishing-well@2"
## The highest a pad's top is a step up onto (the pan's, m), and the most of it one drawn frame takes.
const STEP := PadKit.DISH_Y + PadKit.DISH_THICK
const STEP_FRAME := 0.03
## A frame may be this much quicker than the quickest on the lawn.
const EVEN := 1.03
## The way in's slope: how much height a walked metre of it takes (160 cm over 464).
const SLOPE := 160.0 / 464.0
var checks := 0
var failures := 0
var rig: RefCounted
## Every drawn frame since watch(): where the live pip is, its feet's height, the bucket's boards.
var frames: Array = []

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	rig = Rig.new()
	_check(await rig.open(self, KEY), "The Wishing Well opens")
	var lawn := await _lawn()
	for line: int in [4, 16, 28]: await _walk_in(line, lawn)
	await _drop_in(lawn)
	await _with_friend(lawn)
	await rig.close()
	print("WELL BUCKET: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	print("FAIL: ", what)

func _note() -> void:
	var actor: Node3D = rig.game.world.actors[rig.slot]
	var tub: Node3D = rig.game.world.sound_anchors["motion:bucket"]
	frames.append({"at": actor.position, "feet": actor.position.y + actor.facing.position.y, "boards": tub.global_position.y})

func _walk(stick: Vector2, ticks: int) -> void:
	await rig.walk(stick, ticks, false, _note)

func _put(at: Vector2i, surface: String, height: int = -1) -> void:
	rig.put(at, surface, height)
	frames = []
	_note()

## The quickest frame along the ground, m/s.
func _quickest() -> float:
	var most := 0.0
	for index in range(1, frames.size()):
		var moved: Vector3 = frames[index].at - frames[index - 1].at
		most = maxf(most, Vector2(moved.x, moved.z).length() / Rig.FRAME)
	return most

func _lawn() -> float:
	_put(Vector2i(400, 215), "garden-east")
	await _walk(Vector2(1, 0), 24)
	return _quickest()

func _even(lawn: float, what: String) -> void:
	_check(_quickest() <= lawn * EVEN, "%s: it goes at its walking pace (%.2f m/s, on the lawn %.2f)" % [what, _quickest(), lawn])
	for frame: Dictionary in frames:
		if frame.boards > STEP + 0.001:
			_check(false, "%s: the bucket hangs %.2f m up, over a pip's step" % [what, frame.boards])
			return

## It ends on the boards, with the bucket down.
func _stands(what: String) -> void:
	var last: Dictionary = frames.back()
	_check(absf(last.feet - last.boards) < 0.005, "%s: it stands on the boards (feet %.3f, boards %.3f)" % [what, last.feet, last.boards])

func _walk_in(line: int, lawn: float) -> void:
	var what := "In off the bridge at z %d" % line
	_put(Vector2i(1300, line), "well-ladder", roundi(100 * SLOPE))
	await _walk(Vector2(-1, 0), 26)
	await _walk(Vector2(0, 1), 8)
	await _walk(Vector2(0, -1), 14)
	await _walk(Vector2.ZERO, 20)
	_check(str(rig.game.sim._players[rig.slot].surface_id) == "well-floor", "%s: it is in the well" % what)
	_even(lawn, what)
	_smooth(what)
	_stands(what)

## Beside the slope it walks down, its feet move a step's share a frame at most.
func _smooth(what: String) -> void:
	var worst := 0.0
	for index in range(1, frames.size()): worst = maxf(worst, absf(frames[index].feet - frames[index - 1].feet))
	_check(worst <= STEP_FRAME, "%s: no jump in height (%.3f m in a frame)" % [what, worst])

func _drop_in(lawn: float) -> void:
	var what := "Down the mouth"
	_put(Vector2i(1160, -110), "cliff")
	await _walk(Vector2(0, 1), 26)
	await _walk(Vector2.ZERO, 24)
	_check(str(rig.game.sim._players[rig.slot].surface_id) == "well-floor", "%s: it is in the well" % what)
	_even(lawn, what)
	var up := 0.0
	for index in range(1, frames.size()): up = maxf(up, frames[index].feet - frames[index - 1].feet)
	_check(up <= STEP_FRAME, "%s: nothing lifts it (%.3f m in a frame)" % [what, up])
	_stands(what)

func _with_friend(lawn: float) -> void:
	var other := "p1" if rig.slot == "p0" else "p0"
	rig.game.sim._players[other] = {"x": 1140, "z": -30, "height": 0, "surface_id": "well-floor"}
	for way: String in ["walks", "drops"]:
		var what := "With its friend in there, it %s in" % way
		if way == "walks":
			_put(Vector2i(1300, 28), "well-ladder", roundi(100 * SLOPE))
			await _walk(Vector2(-1, 0), 15)
		else:
			_put(Vector2i(1180, -110), "cliff")
			await _walk(Vector2(0, 1), 22)
		await _walk(Vector2.ZERO, 24)
		_even(lawn, what)
		if way == "walks": _smooth(what)
		_stands(what)
