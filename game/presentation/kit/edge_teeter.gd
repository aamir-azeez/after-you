extends RefCounted
## The scared teeter at a drop, one rule for every world: a pip whose stick
## asks for a step the world stops (it gets half of it at most) with a drop
## beyond (water, a gap, the island's edge) wobbles over the edge
## (SpiritVisual.play_teeter) once it has pushed there for HOLD_SECONDS, and again
## only every REPEAT_SECONDS while it stays held there: a pip that runs up and
## jumps, brushes a corner or walks along the edge never does. Levels find the
## stop from the engine's step and recorded input (barrier_refusals.gd); Home
## finds it from the walk itself (home_stage.gd _walk). Either way a world draws
## it with no code of its own: it hands each pip's asked and taken step, and
## whether ground lies ahead, to one EdgeTeeter.
## Presentation only: nothing here feeds the simulation or a recording.

## A pip teeters once it has been held at a drop for this long.
const HOLD_SECONDS := 0.2
## One that comes down from a jump or a hop held there lands first.
const LAND_SECONDS := 0.5
## A pip held at a drop teeters again only after this long.
const REPEAT_SECONDS := 2.0
## It counts as let go once it goes this long without being held at a drop.
const RELEASE_SECONDS := 0.2

## What a second is in the time check() is given: 1 for seconds, a tick rate for ticks.
var _second := 1.0
## Each pip's time since its last teeter, since it was last held, and held in one go: slot -> Vector3.
var _since := {}

func _init(second: float = 1.0) -> void:
	_second = second

## The part of the step `asked` (any unit) that was cut when it came out as
## `got`, half of it at most: Vector2.ZERO when it was not held back.
static func held_back(asked: Vector2, got: Vector2) -> Vector2:
	return asked - got if not asked.is_zero_approx() and 4.0 * got.length_squared() <= asked.length_squared() else Vector2.ZERO

## Whether a pip that asked for `asked` and got `got` walks on: neither standing nor held back.
static func walks_on(asked: Vector2, got: Vector2) -> bool:
	return not asked.is_zero_approx() and held_back(asked, got) == Vector2.ZERO

## `slot` is off its feet (a jump, a hop): no teeter now, and none until it has landed.
func off_its_feet(slot: String) -> void:
	var seen: Vector3 = _since.get(slot, Vector3(INF, INF, 0.0))
	_since[slot] = Vector3(seen.x, 0.0, (HOLD_SECONDS - LAND_SECONDS) * _second)

## The direction `slot` teeters toward this frame, or Vector2.ZERO: its step
## `asked` came out as `got` (flat, same units), and `drop` says what stopped it
## is a drop, not a wall or a prop. Call it every frame with the time since, `delta`.
func check(slot: String, delta: float, asked: Vector2, got: Vector2, drop: bool) -> Vector2:
	var seen: Vector3 = _since.get(slot, Vector3(INF, INF, 0.0))
	seen += Vector3(delta, delta, 0.0)
	var cut := held_back(asked, got) if drop else Vector2.ZERO
	if cut == Vector2.ZERO:
		_since[slot] = seen
		return Vector2.ZERO
	seen.z = 0.0 if seen.y > RELEASE_SECONDS * _second else seen.z + delta
	# Its last teeter was before this hold, or long enough ago.
	var due := seen.z >= HOLD_SECONDS * _second and (seen.x > seen.z or seen.x >= REPEAT_SECONDS * _second)
	_since[slot] = Vector3(0.0 if due else seen.x, 0.0, seen.z)
	return cut.normalized() if due else Vector2.ZERO

func clear() -> void:
	_since.clear()
