extends RefCounted
## The runs (services/replay_run.gd) in a friend room's replay parts
## (services/shared_replay_collection.gd listed()). A part is one stage of one branch
## ("p<branch>-<stage>"): playing a stage again, or the whole level, starts the next
## branch, and a branch goes on from the stages before it that it did not play itself.
## A run a newer one plays on from is no run of its own (ReplayRun.inside_another), as in solo.
const ReplayRun = preload("res://services/replay_run.gd")

## Newest first, each with its "branch", "attempt" (from 1) and "rows" (its parts in
## stage order; one with "cached" false is not on this phone yet). `ticks`: how long each
## saved part took, by its id. `at`: when the room last changed, the newest run's date.
static func of(chapter_key: String, parts: Array, ticks: Dictionary, at: int) -> Array:
	var branches := {}
	for row: Dictionary in parts:
		var branch := branch_of(row)
		if not branches.has(branch): branches[branch] = {}
		branches[branch][int(row.get("stage_index", 0))] = row
	var order: Array = branches.keys()
	order.sort()
	order.reverse()
	var runs: Array = []
	for place in range(order.size()):
		var rows: Array = []
		for stage in range(int(branches[order[place]].keys().max()) + 1):
			for branch: int in order.slice(place):
				if not branches[branch].has(stage): continue
				rows.append(branches[branch][stage])
				break
		runs.append(ReplayRun.of_stages(chapter_key, rows.map(func(row: Dictionary) -> Dictionary: return {"stage_index": int(row.get("stage_index", 0)), "ticks": int(ticks.get(str(row.id), 0))}),
			{"branch": order[place], "attempt": int(order[place]) + 1, "rows": rows, "at": at if place == 0 else 0}))
	var contents: Array = runs.map(func(run: Dictionary) -> Array: return run.rows.map(func(row: Dictionary) -> String: return str(row.id)))
	return range(runs.size()).filter(func(index: int) -> bool: return not ReplayRun.inside_another(contents[index], contents, index)).map(func(index: int) -> Dictionary: return runs[index])

static func branch_of(row: Dictionary) -> int:
	return int(str(row.get("id", "")).trim_prefix("p").get_slice("-", 0))
