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
## Home, which has no snapshot, holds its own on its world and asks bonk() and squeeze()
## itself (presentation/home_stage.gd).
## A pip squeezing past the other ("squeeze:<slot>") makes no bonk: the two lean apart, each to
## its own side of the way, as they pass (SpiritVisual.set_pressed, how a swing presses one).
const AbilityFx = preload("res://presentation/kit/ability_fx.gd")
const EVENT := "bonk:"
const BOOST := "boosted:"
const SQUEEZE := "squeeze:"
## How hard each is hit: the pip that stops or gives way, and the one that stands or walks on.
const HARD := 1.0
const SOFT := 0.45
## The stars: how high over the pips' feet they start (m, about their brows, clear of both heads as they rise), and the burst's size.
const STARS_AT := 0.85
const SIZE := 1.4
## Squeezing past: how hard they lean as they are side by side, and how near (m) they start to.
const LEAN := 0.8
const LEAN_NEAR := 0.52
## How long (s) they may take to come near before it is over (a hop onto the other's stone).
const LEAN_WAIT := 1.5
## Longer (s) than any burst lives.
const BURST_OVER := 10.0

var _world: Node3D
var _bursts: Array[RefCounted] = []
var _tick := -1
## Squeezing past: the way p0 leans, straight across the way they pass, unit; ZERO while nobody is.
var _across := Vector2.ZERO
## The two pips leaning: the world's slots for them.
var _pair: Array[String] = ["p0", "p1"]
## How long it still waits for them to come near (s), below 0 once they have.
var _wait := 0.0

func _init(world: Node3D) -> void:
	_world = world

func forget() -> void:
	_bursts.clear()
	_tick = -1
	_stop_leaning()

## Shows the snapshot's bonk once, however often its tick is presented. A jump
## (`immediate`, a seek) shows none.
func present(state: Dictionary, immediate: bool) -> void:
	var tick := int(state.get("tick", -1))
	if tick == _tick: return
	if immediate:
		end()
		_tick = tick
		return
	_tick = tick
	for event: Variant in state.get("events", []):
		if str(event).begins_with(EVENT):
			var slot := str(event).get_slice(":", 2)
			bonk(slot, "p1" if slot == "p0" else "p0", str(event).get_slice(":", 1))
		elif str(event).begins_with(SQUEEZE): squeeze("p0", "p1")
		elif str(event).begins_with(BOOST) and _world.actor_targets.has(str(event).trim_prefix(BOOST)): _stars(_world.actor_targets[str(event).trim_prefix(BOOST)])

## One bonk between the world's pips `slot` and `other`, `how` as in the snapshot's event.
func bonk(slot: String, other: String, how: String = "into") -> void:
	var targets: Dictionary = _world.actor_targets
	if not _world.actors.has(slot) or not _world.actors.has(other) or not targets.has(slot) or not targets.has(other): return
	var here: Vector3 = targets[slot]
	var there: Vector3 = targets[other]
	var apart := Vector2(here.x - there.x, here.z - there.z)
	apart = apart.normalized() if apart.length() > 0.01 else Vector2(1.0, 0.0)
	_world.actors[slot].play_bonk(apart * HARD, _world.reduced_motion)
	# A pip walking on over the other (its replay always goes on) only starts.
	_world.actors[other].play_bonk(-apart * (SOFT if how == "into" else 0.0), _world.reduced_motion)
	_stars((here + there) * 0.5 + Vector3(0.0, STARS_AT, 0.0))

## The world's pips `slot` and `other` lean apart as one passes the other.
func squeeze(slot: String, other: String) -> void:
	if not _world.actors.has(slot) or not _world.actors.has(other): return
	_stop_leaning()
	_pair = [slot, other]
	# Each to the side it is already a little on.
	var gap := _gap()
	_across = Vector2(0.0, -1.0 if gap.y < 0.0 else 1.0) if absf(gap.x) >= absf(gap.y) else Vector2(-1.0 if gap.x < 0.0 else 1.0, 0.0)
	_wait = LEAN_WAIT

func _gap() -> Vector2:
	var apart: Vector3 = _world.actors[_pair[0]].position - _world.actors[_pair[1]].position
	return Vector2(apart.x, apart.z)

## Whether the pips lean out of each other's way now (journey_world.gd's swings leave them be).
func leans() -> bool:
	return _across != Vector2.ZERO

func _lean(delta: float) -> void:
	var near := 1.0 - _gap().length() / LEAN_NEAR
	if near > 0.0:
		_wait = -1.0
		_world.actors[_pair[0]].set_pressed(near * LEAN, _across)
		_world.actors[_pair[1]].set_pressed(near * LEAN, -_across)
		return
	if _wait > 0.0: _wait -= delta
	if _wait <= 0.0: _stop_leaning()

func _stop_leaning() -> void:
	if not leans(): return
	_across = Vector2.ZERO
	for slot: String in _pair:
		if _world.actors.has(slot): _world.actors[slot].set_pressed(0.0)

func _stars(at: Vector3) -> void:
	_bursts.append(AbilityFx.start(AbilityFx.BONK, _world.terrain, at, SIZE, _world.reduced_motion))

## Ends what still plays at once, its stars with it.
func end() -> void:
	_stop_leaning()
	advance(BURST_OVER)
	forget()

func advance(delta: float) -> void:
	if leans(): _lean(delta)
	for index in range(_bursts.size() - 1, -1, -1):
		if not _bursts[index].advance(delta): _bursts.remove_at(index)
