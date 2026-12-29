extends RefCounted
## How fast the turn on screen is going: the ticks shown in the last physics tick, 1 for a turn played or watched as it was. The one
## place that knows: MemoryWait.fast_forward_tick says it, every world has one (island_world.gd `pace`), and whatever a replay sets
## off reads it there. The world's own clock runs at it, so walks, bridges, dust, stars and splashes keep up with the ticks; a
## reaction's bubble does too. Words do not: they stay as long as they take to read (talk_bubbles.gd, chat_bubble.gd).
var _ticks := 1.0
## The physics tick `_ticks` was shown in: once one goes by with no word from the replay, it is over, paused or let go.
var _frame := -1

## Paused: nothing of the turn moves on.
var held := false

func shown(ticks: int) -> void:
	_ticks = maxf(1.0, float(ticks))
	_frame = Engine.get_physics_frames()

func now() -> float:
	return 0.0 if held else _ticks if Engine.get_physics_frames() == _frame else 1.0

## Whether the ticks come quicker than they were played.
func hurried() -> bool:
	return now() > 1.0

## The screen pauses `world`, or goes on with it.
static func hold(world: Variant, on: bool) -> void:
	if is_instance_valid(world) and "pace" in world: world.pace.held = on

## The pace of `world`, 1 for a stand-in without one.
static func of(world: Variant) -> float:
	return world.pace.now() if is_instance_valid(world) and "pace" in world else 1.0
