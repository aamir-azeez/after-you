extends RefCounted
## How a jump feels, in numbers: a sloppy player, the same one every time. Its stick is off by up to 20 degrees, it presses and lets go
## up to 5 ticks early or late, sees what happens 6 ticks after it does, and keeps the stick pushed for a moment after it is down.
## Each case is one thing to land on; a try counts when the first thing it comes down on is that thing and it still stands there a
## second later. Bare ground far from the level's own, no per-level code. tests/test_space_jump.gd holds the results.
const Play = preload("res://tests/space/play.gd")
const Registry = preload("res://services/chapter_registry.gd")
const LowGravity = preload("res://core/physical/low_gravity.gd")
const PiecesRules = preload("res://core/physical/pieces_rules.gd")
const KEY := "space-01@1"
const X := 4000
## The middle of the bare ground, where the target is.
const MID := Vector2(X + 900, 900)
const LAG := 6
const OFF_BY: Array[int] = [-20, -10, 0, 10, 20]
const LATE_BY: Array[int] = [-5, -3, 0, 3, 5]
const FROM: Array[int] = [180, 215]
## Where a run-up jump is pressed (cm from the target's middle), and what is near enough to let go of the stick.
const PRESS_CM := 200.0
const OVER_IT := 20.0
## Case -> {"from": how far off it starts, "target"}. "beside" and closer: it jumps from standing.
const CASES := {
	"friend, from a run": {"from": 330, "target": "friend"},
	"friend, from standing": {"from": 150, "target": "friend"},
	"friend, from right beside": {"from": 58, "target": "friend"},
	"friend walking toward": {"from": 330, "target": "friend", "walks": 1},
	"friend walking away": {"from": 260, "target": "friend", "walks": -1},
	"tree": {"from": 330, "target": "tree"},
	"crate": {"from": 330, "target": "crate"},
	"moving deck": {"from": 330, "target": "deck"},
}

## [how many of the case's tries land and stay, tries, what the others came down on], of all 50 or `every` so manyth.
static func rate(name: String, every: int = 1) -> Array:
	var row: Dictionary = CASES[name]
	var good := 0
	var tried := 0
	var turn := 0
	var missed: Dictionary = {}
	for from: int in FROM:
		for off: int in OFF_BY:
			for late: int in LATE_BY:
				turn += 1
				if turn % every != 0: continue
				tried += 1
				var end := attempt(row, float(from), off, late)
				if end.is_empty(): good += 1
				else: missed[end] = int(missed.get(end, 0)) + 1
	return [good, tried, missed]

## One try: "" when it lands and stays, else what happened.
static func attempt(row: Dictionary, heading: float, off: int, late: int) -> String:
	var way := Vector2.from_angle(deg_to_rad(heading))
	var play := scene(row, MID + way * float(row.from), way)
	var wanted := {"friend": "on:p0", "tree": "on:tree", "crate": "on:crate", "deck": "raft"}[str(row.target)] as String
	var seen: Array = []
	var pressed := -1
	var let_go := -1
	var release := 0
	var down := -1
	for tick in range(260):
		var at3 := LowGravity.actual(play.sim, "p1")
		var at := Vector2(at3.x, at3.z)
		seen.append([at, target(play, row)])
		var old: Array = seen[maxi(0, tick - LAG)]
		var before: Array = seen[maxi(0, tick - LAG - 1)]
		# It knows how fast it goes, and how fast the other thing does.
		var mine: Vector2 = old[0] + (old[0] - before[0]) * LAG
		var there: Vector2 = old[1] + (old[1] - before[1]) * LAG
		var gap: Vector2 = there - mine
		var push := gap.normalized().rotated(deg_to_rad(off))
		var input: Dictionary = {}
		if down >= 0:
			if tick - down > 45: return ""
			if tick - down <= 3 + absi(late): input = _stick(push if gap.length() > 1.0 else Vector2.ZERO)
		elif pressed < 0:
			var stands: bool = float(row.from) < PRESS_CM
			input = _stick(Vector2.ZERO if stands else push)
			if tick >= 14 + late if stands else at.distance_to(seen[tick][1]) <= PRESS_CM - late * 8.0:
				input = _stick(push).merged({"jump": true})
				pressed = tick
		else:
			# Over it, it lets go, a moment late or not at all in time; past it, it steers back.
			if gap.length() > OVER_IT: release = maxi(0, late)
			elif release > 0: release -= 1
			input = _stick(push if gap.length() > OVER_IT or release > 0 else Vector2.ZERO)
		play.give(input)
		if play.sim.finished: return "fell"
		var on := str(play.me().surface_id)
		if down < 0 and pressed >= 0 and tick > pressed + 5 and not play.me().has("air"):
			if on != wanted: return "missed it: " + on
			down = tick
		elif down >= 0 and on != wanted: return "slipped off"
	return "never landed"

static func _stick(push: Vector2) -> Dictionary:
	return {"move_x": snappedf(push.x, 0.01), "move_z": snappedf(push.y, 0.01)}

static func target(play: RefCounted, row: Dictionary) -> Vector2:
	if str(row.target) == "friend":
		var friend := LowGravity.actual(play.sim, "p0")
		return Vector2(friend.x, friend.z)
	if str(row.target) == "deck": return Vector2(play.deck_x("raft") + 60, MID.y)
	return MID

## The second pip's turn on bare ground, at `start`; the friend stands in the middle, or walks along `way` past it.
static func scene(row: Dictionary, start: Vector2, way: Vector2) -> RefCounted:
	var level: Dictionary = Registry.definition(KEY).duplicate(true)
	level.islands = [{"id": "ground", "rect_cm": [X, 0, X + 1800, 1800], "height_cm": 0}] + level.islands
	level.turn_limits = {"a_ticks": 900, "b_ticks": 900}
	if str(row.target) == "crate": level.obstacles.append({"id": "crate", "surface_id": "ground", "rect_cm": [int(MID.x) - 27, int(MID.y) - 27, int(MID.x) + 27, int(MID.y) + 27], "top_cm": 60})
	if str(row.target) == "deck":
		level.bridges.append({"id": "raft", "rect_cm": [int(MID.x) - 60, int(MID.y) - 60, int(MID.x) + 60, int(MID.y) + 60], "from_surface": "ground", "to_surface": "ground", "height_cm": 50})
		level.stages[0].platforms.append({"id": "raft", "stops": ["raft"]})
	var walks := int(row.get("walks", 0))
	var friend := MID if str(row.target) == "friend" else MID + Vector2(0, 600)
	if walks != 0: friend -= way * walks * 130.0
	var pips := {"p0": {"x": int(friend.x), "z": int(friend.y), "height": 0, "surface_id": "ground"}, "p1": {"x": int(start.x), "z": int(start.y), "height": 0, "surface_id": "ground"}}
	var first := Play.turn(KEY, "", [], {}, pips, level)
	for tick in range(160): first.give(_stick(way * walks * 0.5) if tick < 120 else {})
	var play := Play.turn(KEY, "", [first.sim.export_recording()], {}, pips, level)
	if str(row.target) == "tree":
		var rect := [int(MID.x) - 40, int(MID.y) - 40, int(MID.x) + 40, int(MID.y) + 40]
		play.sim._low.drums.append({"id": "tree", "rect": rect, "x": int(MID.x), "z": int(MID.y), "radius": 40, "canopy": true, "top": 92})
		var top := {"id": "tree", "rect": rect, "top": 92, "round": true}
		play.sim._low.landings.append(top)
		play.sim._low.tops.append(top)
	if str(row.target) == "deck": play.sim._decks["raft"] = {"from": [int(MID.x) - 60 - 500, int(MID.y) - 60, 50], "done": 0, "ticks": PiecesRules.deck_ticks([int(MID.x) - 560, int(MID.y) - 60, 50], [int(MID.x) - 60, int(MID.y) - 60, 50], false, 0)}
	return play

## Ticks from the press to the first one its feet are off the ground.
static func lift_off() -> int:
	var play := scene({"from": 200, "target": "friend"}, MID + Vector2(300, 0), Vector2.RIGHT)
	play.idle(10)
	for tick in range(20):
		play.give({"jump": true} if tick == 0 else {})
		if int(play.me().height) > 0: return tick
	return -1
