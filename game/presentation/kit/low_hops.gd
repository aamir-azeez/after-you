extends RefCounted
## World kit: a pip's jump in low gravity (core/physical/low_gravity.gd), drawn as the stepping stone hop is
## (kit/stone_hops.gd FEEL: its squat, stretch and landing) on the spirit's own hop_lift and hop_crouch. While a pip is
## up, its node stays on whatever it would come down on (the snapshot's "ground"), so its shadow and ring show where it
## will land; over nothing they are hidden. Visual only.
const StoneHops = preload("res://presentation/kit/stone_hops.gd")
const HopPath = preload("res://core/physical/hop_path.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
## How far (m) under the pip its hidden shadow hangs over nothing.
const VOID_DROP := 0.4
## The shadow's size up high: this much wider for each metre up, to a most.
const SPREAD := 0.28
const SPREAD_MOST := 1.5
## Walking speed (m/s) drawn while up: enough to turn, none of the steps.
const DRIFT := 0.03
## Closer to its floor than this (m), a landed pip is down.
const DOWN := 0.012

## Slot -> {"height" (m, null on a floor), "ground" (m or null), "squat" 0 to 1, "real" (m, where it is drawn, null once down),
## "head" (it is on its friend's head)}.
var _pips: Dictionary = {}

func clear() -> void: _pips.clear()

func has(slot: String) -> bool: return _pips.has(slot)

## A snapshot's `player`, of a level with low gravity (it has a "ground").
func take(slot: String, player: Dictionary, immediate: bool = false) -> void:
	if not player.has("ground"): return
	var air: Array = player.get("air", [])
	var pip: Dictionary = _pips.get_or_add(slot, {"height": null, "ground": null, "squat": 0.0, "real": null, "head": false})
	if immediate: pip.real = null
	var up := not air.is_empty() and int(air[0]) >= 0
	pip.squat = float(int(air[0]) + HopPath.SQUAT_TICKS + 1) / float(HopPath.SQUAT_TICKS) if not air.is_empty() and not up else 0.0
	pip.height = float(player.height) / 100.0 if up else null
	pip.head = str(player.get("surface_id", "")) in [LowGravity.ON + "p0", LowGravity.ON + "p1"]
	pip.ground = null if player.ground == null else float(player.ground) / 100.0

## Moves `actor` toward `target` and draws its jump; false when it is on its feet and the world moves it as ever.
func apply(actor: Object, slot: String, target: Vector3, weight: float) -> bool:
	if not _pips.has(slot): return false
	var pip: Dictionary = _pips[slot]
	var up: bool = pip.height != null
	if not up and pip.real == null:
		actor.hop_squat = float(pip.squat) > 0.0
		actor.hop_crouch = lerpf(actor.hop_crouch, float(pip.squat), StoneHops.CROUCH_FOLLOW)
		_shade(actor, 0.0, true)
		return false
	if pip.real == null: pip.real = actor.position.y
	var goal: float = pip.height if up else target.y
	pip.real = lerpf(float(pip.real), goal, weight)
	var over: bool = not up or pip.ground != null
	var floor_y: float = target.y if not up else minf(float(pip.ground), float(pip.real)) if over else float(pip.real) - VOID_DROP
	actor.position = Vector3(lerpf(actor.position.x, target.x, weight), floor_y, lerpf(actor.position.z, target.z, weight))
	actor.hop_busy = true
	actor.hop_true = true
	actor.hop_squat = false
	actor.hop_crouch = 0.0
	actor.hop_kind = "stone"
	actor.hop_lift = maxf(0.0, float(pip.real) - floor_y)
	_shade(actor, actor.hop_lift, over)
	if not up and absf(float(pip.real) - floor_y) <= DOWN:
		pip.real = null
		actor.hop_lift = 0.0
		actor.hop_busy = false
		actor.hop_true = false
		# On the friend's head the sound map's boing is the landing (chapter_sound_map.gd).
		if not pip.head: actor.hop_landed.emit("space")
	return true

## What the spirit's own motion is told it moved: enough to face the way it drifts, no steps and no fall.
static func drift(moved: Vector3, delta: float) -> Vector3:
	var flat := Vector3(moved.x, 0, moved.z)
	return flat.normalized() * DRIFT * delta if flat.length() > DRIFT * delta else Vector3.ZERO

func _shade(actor: Object, lift: float, over: bool) -> void:
	var spread := minf(1.0 + lift * SPREAD, SPREAD_MOST)
	actor.ground_shadow.visible = over
	actor.ground_ring.visible = over
	actor.ground_shadow.scale = Vector3(spread, 1.0, spread)
	actor.ground_ring.scale = Vector3(spread, 1.0, spread)
