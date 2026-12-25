extends RefCounted
## World kit: two pips bonking, on any chapter world (presentation/
## cooperative_world.gd hosts one for every world; never a copy). The snapshot's
## "bonk:<how>:<slot>" events (core/physical/pip_contact.gd) name the pip that
## walked into the other ("into") or was walked into ("aside", "off"). Both
## squash and hop back a little (SpiritVisual.play_bonk), the one who gave way
## harder, and a few small stars pop up between them (AbilityFx BONK). The same
## stars pop out from under a pip that jumps off a friend in the air ("boosted:<slot>",
## core/physical/low_gravity.gd); the friend gives under it (kit/impacts.gd). Being
## knocked off is the drowning kit's shove from there. Reads only the snapshot,
## so live play, a friend's replay beside you and a watched replay show it alike.
## Reduce motion keeps the startled faces and still, fading stars.
const AbilityFx = preload("res://presentation/kit/ability_fx.gd")
const EVENT := "bonk:"
const BOOST := "boosted:"
## How hard each is hit: the pip that stops or gives way, and the one that stands or walks on.
const HARD := 1.0
const SOFT := 0.45
## The stars: how high over the pips' feet they start (m, about their brows, clear of both heads as they rise), and the burst's size.
const STARS_AT := 0.85
const SIZE := 1.4

var _world: Node3D
var _bursts: Array[RefCounted] = []
var _tick := -1

func _init(world: Node3D) -> void:
	_world = world

func forget() -> void:
	_bursts.clear()
	_tick = -1

## Shows the snapshot's bonk once, however often its tick is presented. A jump
## (`immediate`, a seek) shows none.
func present(state: Dictionary, immediate: bool) -> void:
	var tick := int(state.get("tick", -1))
	if tick == _tick: return
	_tick = tick
	if immediate: return
	for event: Variant in state.get("events", []):
		if str(event).begins_with(EVENT): _show(str(event).get_slice(":", 2), str(event).get_slice(":", 1))
		elif str(event).begins_with(BOOST) and _world.actor_targets.has(str(event).trim_prefix(BOOST)): _stars(_world.actor_targets[str(event).trim_prefix(BOOST)])

func _show(slot: String, how: String) -> void:
	var targets: Dictionary = _world.actor_targets
	var other := "p1" if slot == "p0" else "p0"
	if not _world.actors.has(slot) or not _world.actors.has(other) or not targets.has(slot) or not targets.has(other): return
	var here: Vector3 = targets[slot]
	var there: Vector3 = targets[other]
	var apart := Vector2(here.x - there.x, here.z - there.z)
	apart = apart.normalized() if apart.length() > 0.01 else Vector2(1.0, 0.0)
	_world.actors[slot].play_bonk(apart * HARD, _world.reduced_motion)
	# A pip walking on over the other (its replay always goes on) only starts.
	_world.actors[other].play_bonk(-apart * (SOFT if how == "into" else 0.0), _world.reduced_motion)
	_stars((here + there) * 0.5 + Vector3(0.0, STARS_AT, 0.0))

func _stars(at: Vector3) -> void:
	_bursts.append(AbilityFx.start(AbilityFx.BONK, _world.terrain, at, SIZE, _world.reduced_motion))

func advance(delta: float) -> void:
	for index in range(_bursts.size() - 1, -1, -1):
		if not _bursts[index].advance(delta): _bursts.remove_at(index)
