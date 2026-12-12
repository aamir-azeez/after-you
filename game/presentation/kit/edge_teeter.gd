extends RefCounted
## The scared teeter at a drop, one rule for every world: a pip whose stick
## asks for a step the world cuts short (at least half of it) with a drop
## beyond (water, a gap, the island's edge) wobbles over the edge
## (SpiritVisual.play_teeter) and again only every REPEAT_SECONDS while it stays
## held there. Levels find the cut from the engine's step and recorded input
## (barrier_refusals.gd); Home finds it from the walk itself (home_stage.gd
## _walk). Either way a world draws it with no code of its own: it hands each
## pip's asked and taken step, and whether ground lies ahead, to one EdgeTeeter.
## Presentation only: nothing here feeds the simulation or a recording.

## A pip held at a drop teeters again only after this long.
const REPEAT_SECONDS := 2.0
## It counts as let go once it goes this long without being held at a drop.
const RELEASE_SECONDS := 0.2

## Seconds since each pip's last teeter and since it was last held: slot -> Vector2.
var _since := {}

## Whether the step `asked` (any unit) came out as `got` cut by at least half,
## and the cut part: Vector2.ZERO when it was not held back.
static func held_back(asked: Vector2, got: Vector2) -> Vector2:
	if asked.is_zero_approx() or got.length_squared() > asked.length_squared(): return Vector2.ZERO
	var cut := asked - got
	return cut if 4.0 * cut.length_squared() >= asked.length_squared() else Vector2.ZERO

## The direction `slot` teeters toward this frame, or Vector2.ZERO: its step
## `asked` came out as `got` (flat, same units), and `drop` says what stopped it
## is a drop, not a wall or a prop. Call it every frame with `delta` seconds.
func check(slot: String, delta: float, asked: Vector2, got: Vector2, drop: bool) -> Vector2:
	var seen: Vector2 = _since.get(slot, Vector2(INF, INF))
	seen += Vector2(delta, delta)
	var cut := held_back(asked, got) if drop else Vector2.ZERO
	if cut == Vector2.ZERO:
		_since[slot] = seen
		return Vector2.ZERO
	var fresh := seen.y > RELEASE_SECONDS or seen.x >= REPEAT_SECONDS
	_since[slot] = Vector2(0.0 if fresh else seen.x, 0.0)
	return cut.normalized() if fresh else Vector2.ZERO

func clear() -> void:
	_since.clear()
