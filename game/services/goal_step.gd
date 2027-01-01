extends RefCounted
## A pip stepping onto its half of a stage's goal. One rule for the small move
## the goal draws (presentation/kit/pieces/goal.gd) and the sound it makes
## (services/chapter_sound_map.gd): the half the goal counts (core/goal_plate.gd),
## from the snapshot, not again within REARM ticks of stepping off it.
const GoalPlate = preload("res://core/goal_plate.gd")
## Ticks before a half stepped off and on again answers again.
const REARM := 25
const NONE: Array = []

## Where `stage`'s goal is: {id, surface, centre, half (cm)}, or {} for a stage
## that draws none.
static func spot(stage: Dictionary) -> Dictionary:
	var kind := str(stage.get("goal_policy", {}).get("kind", ""))
	if kind == "activate_receivers": return {}
	# A ball home stage draws its goal at the bell beside the cradle, if any.
	var marker: Dictionary = stage.get("bell" if kind == "ball_home" else "goal", {})
	if not marker.has("position_cm"): return {}
	var plate: Array = marker.get("plate_cm", NONE)
	return {"id": str(marker.get("id", "")), "surface": str(marker.get("surface_id", "")),
		"centre": Vector2i(int(marker.position_cm[0]), int(marker.position_cm[1])),
		"half": Vector2i(int(plate[0]), int(plate[1])) if plate.size() == 2 else GoalPlate.half_cm(int(marker.radius_cm))}

## The slots whose pip has just stepped onto its half of the goal at `at` (a
## spot()). `memory` carries it from snapshot to snapshot; the first snapshot it
## sees is only remembered.
static func stepped(at: Dictionary, memory: Dictionary, state: Dictionary) -> Array:
	var first := not memory.has("on_goal")
	if first:
		memory["on_goal"] = {}
		memory["left_goal"] = {}
	var on: Dictionary = memory.on_goal
	var left: Dictionary = memory.left_goal
	var players: Dictionary = state.get("players", {})
	var tick := int(state.get("tick", 0))
	var found: Array = NONE
	for slot: String in players:
		var player: Dictionary = players[slot]
		var now: bool = str(player.get("surface_id", "")) == at.surface and GoalPlate.on_half(slot, at.centre, at.half, Vector2i(int(player.get("x", 0)), int(player.get("z", 0))))
		if now == bool(on.get(slot, false)): continue
		on[slot] = now
		if not now: left[slot] = tick
		elif not first and tick - int(left.get(slot, -REARM)) >= REARM:
			if found.is_read_only(): found = []
			found.append(slot)
	return found
