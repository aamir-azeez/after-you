extends RefCounted
## What a saved run is to anyone who lists or plays it: which stages it holds, how long
## it took and when it was played. Every replay list draws its cards from this
## (presentation/run_card.gd), so a new list only has to say where its runs come from.
##
## A run is {"chapter_key", "stages" (stage numbers from 0, in order), "stage_count",
## "ticks" (0 when a turn's length is missing), "at" (Unix seconds, 0 when unknown),
## "best"} and whatever else its list keeps on it.
## Pure, so it runs on a worker.
const LeaderboardRuns = preload("res://services/leaderboard_runs.gd")
const OpenTurns = preload("res://core/physical/open_turns.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Registry = preload("res://services/chapter_registry.gd")
const RoomStages = preload("res://services/room_stages.gd")
const Typed = preload("res://services/typed_values.gd")
const WhenLabel = preload("res://presentation/when_label.gd")

## The run of these completed pairs, in stage order (a journal's, a room's or a kept Hard run's).
static func of(chapter_key: String, pairs: Array, facts: Dictionary = {}) -> Dictionary:
	var stages: Array = []
	for index in range(pairs.size()):
		stages.append({"stage_index": Typed.as_int(pairs[index].get("stage_index"), index), "ticks": stage_ticks(pairs[index])})
	return of_stages(chapter_key, stages, facts)

## The same from rows that name their stage and its length ("stage_index", "ticks").
static func of_stages(chapter_key: String, rows: Array, facts: Dictionary = {}) -> Dictionary:
	var stages: Array = []
	var ticks := 0
	var timed := not rows.is_empty()
	for row: Dictionary in rows:
		stages.append(int(row.get("stage_index", stages.size())))
		var length := int(row.get("ticks", 0))
		timed = timed and length > 0
		ticks += length
	var run := {"chapter_key": chapter_key, "stages": stages, "stage_count": RoomStages.count(Registry.definition(chapter_key)), "ticks": ticks if timed else 0, "at": 0, "best": false}
	run.merge(facts, true)
	return run

## How long a completed pair's stage took, or 0 when one of its turns has no length.
static func stage_ticks(pair: Dictionary) -> int:
	return int(LeaderboardRuns.turns_time(OpenTurns.pair_turns(pair)).get("ticks", 0))

## Whether the run holds every stage of its level.
static func whole(run: Dictionary) -> bool:
	return int(run.stage_count) > 0 and run.stages == range(int(run.stage_count))

## Marks each level's fastest whole run "best", where there is another whole run to beat.
static func mark_best(runs: Array) -> void:
	var fastest := {}
	var count := {}
	for run: Dictionary in runs:
		run.best = false
		if not whole(run) or int(run.ticks) <= 0: continue
		var key := str(run.chapter_key)
		count[key] = int(count.get(key, 0)) + 1
		# Lists run newest first: of two alike, the earlier one set the time.
		if not fastest.has(key) or int(run.ticks) <= int(fastest[key].ticks): fastest[key] = run
	for key: String in fastest:
		if count[key] > 1: fastest[key].best = true

## Which of these attempts (each its parts' digests in order) are not worth a card: trying
## a later stage again keeps the whole attempt and plays on from a copy of its start.
static func inside_another(contents: Array, attempts: Array, own: int) -> bool:
	for index in range(attempts.size()):
		var other: Array = attempts[index]
		if index == own or other.size() < contents.size() or other.slice(0, contents.size()) != contents: continue
		# Of two alike, the later one is listed.
		if other.size() > contents.size() or index > own: return true
	return false

static func day(run: Dictionary) -> String:
	return WhenLabel.day(int(run.get("at", 0)))

## "All 6 stages", or how far the run got. "" before its stages are known.
static func stages_text(run: Dictionary) -> String:
	if run.stages.is_empty() or int(run.stage_count) < 1: return ""
	if whole(run): return PlayerCopy.RUN_ALL_STAGES % int(run.stage_count)
	return PlayerCopy.RUN_GOT_TO_STAGE % [int(run.stages.max()) + 1, int(run.stage_count)]

## A run that never got to the end has no time to compare.
static func time_text(run: Dictionary) -> String:
	return LeaderboardRuns.time_text(int(run.ticks)) if int(run.get("ticks", 0)) > 0 and whole(run) else ""

## A stage's name: its own, else its level's words for it, else its id as words (High and Low names none).
static func stage_title(chapter_key: String, index: int) -> String:
	var stages: Array = Registry.definition(chapter_key).get("stages", [])
	if index < 0 or index >= stages.size(): return "Saved stage"
	var stage: Dictionary = stages[index]
	var title := str(stage.get("title", Registry.stage_presentation(chapter_key, stage).get("title", "")))
	return title if not title.is_empty() else str(stage.get("id", "")).replace("-", " ").replace("_", " ").capitalize()
