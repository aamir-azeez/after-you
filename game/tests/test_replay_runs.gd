extends SceneTree
## What a saved run is (services/replay_run.gd), the runs in a scan of this phone and in a
## friend room (solo_runs.gd, room_runs.gd), where each stage of one starts
## (replay_starts.gd), the card it is listed on (presentation/run_card.gd) and the grid
## of its stages on the Replays page (presentation/replay_stages.gd).
const Canonical = preload("res://core/v2/canonical.gd")
const Chain = preload("res://tests/chapter_chain.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Registry = preload("res://services/chapter_registry.gd")
const ReplayRun = preload("res://services/replay_run.gd")
const ReplayStages = preload("res://presentation/replay_stages.gd")
const ReplayStarts = preload("res://services/replay_starts.gd")
const RoomRuns = preload("res://services/room_runs.gd")
const RunCard = preload("res://presentation/run_card.gd")
const SoloRuns = preload("res://services/solo_runs.gd")
const Visibility = preload("res://services/solo_replay_visibility.gd")
const LEVEL := Registry.LIGHTHOUSE
const STAGES := 6
## 22 December, noon UTC, of this year and of the one before.
var _this_year := 0
var _last_year := 0

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var year := int(Time.get_datetime_dict_from_system().year)
	_this_year = int(Time.get_unix_time_from_datetime_string("%d-12-22T12:00:00" % year))
	_last_year = int(Time.get_unix_time_from_datetime_string("%d-12-22T12:00:00" % (year - 1)))
	_facts()
	_best()
	_solo()
	_rooms()
	_cards()
	_same_day()
	_starts()
	await _grid()
	print("REPLAY RUNS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _of(stages: Array, ticks: int, facts: Dictionary = {}) -> Dictionary:
	return ReplayRun.of_stages(LEVEL, stages.map(func(stage: int) -> Dictionary: return {"stage_index": stage, "ticks": ticks}), facts)

func _facts() -> void:
	var full := _of(range(STAGES), 300, {"at": _this_year})
	_check(full.stage_count == STAGES and ReplayRun.whole(full) and full.ticks == 1800, "A run of every stage is whole and its time is theirs together")
	_check(ReplayRun.stages_text(full) == "All 6 stages" and ReplayRun.day(full) == "22 Dec" and ReplayRun.time_text(full) == "1:00.0", "Its card reads its stages, date and time: %s, %s, %s" % [ReplayRun.stages_text(full), ReplayRun.day(full), ReplayRun.time_text(full)])
	_check(ReplayRun.day(_of([0], 1, {"at": _last_year})).begins_with("22 Dec 2"), "Another year's date names its year")
	var part := _of([0, 1, 2], 300)
	_check(ReplayRun.stages_text(part) == "Got to stage 3 of 6" and ReplayRun.time_text(part).is_empty(), "A run that stopped says how far it got, with no time beside whole ones")
	_check(ReplayRun.day(part).is_empty(), "A run with no date has none")
	_check(ReplayRun.stages_text(_of([0, 2, 5], 300)) == "Got to stage 6 of 6", "A run with stages removed is not whole")
	var old := ReplayRun.of_stages(LEVEL, range(STAGES).map(func(stage: int) -> Dictionary: return {"stage_index": stage, "ticks": 0 if stage == 2 else 300}))
	_check(ReplayRun.whole(old) and old.ticks == 0 and ReplayRun.time_text(old).is_empty(), "One stage without a length leaves the run without a time")
	_check(ReplayRun.stages_text(ReplayRun.of_stages(LEVEL, [])).is_empty(), "A run whose stages are not known yet says nothing about them")

func _best() -> void:
	var runs := [_of(range(STAGES), 400), _of(range(STAGES), 300), _of([0], 10), _of(range(STAGES), 0), _of(range(STAGES), 300)]
	ReplayRun.mark(runs)
	_check(runs.map(func(run: Dictionary) -> bool: return run.best) == [false, false, false, false, true], "Best is the fastest whole run, the earlier of two alike: " + str(runs.map(func(run: Dictionary) -> bool: return run.best)))
	var alone := [_of(range(STAGES), 400), _of([0], 10)]
	ReplayRun.mark(alone)
	_check(not alone[0].best, "The only whole run is not called best")

func _row(attempt: String, stage: int, content: String, at: int, archived: bool = true) -> Dictionary:
	return {"chapter_key": LEVEL, "attempt_id": attempt, "stage_index": stage, "content_id": content, "updated_at": at, "archived": archived, "ticks": 300}

func _solo() -> void:
	var scanned: Array = []
	for stage in range(3): scanned.append(_row("first", stage, "a%d" % stage, 100))
	# Kept when its last stage was tried again: the first two stages are the same turns.
	scanned.append(_row("again", 0, "a0", 200))
	scanned.append(_row("again", 1, "a1", 200))
	for stage in [1, 0]: scanned.append(_row("current", stage, "c%d" % stage, 300, false))
	var runs := SoloRuns.of(scanned, func(_part: Dictionary) -> bool: return false)
	_check(runs.map(func(run: Dictionary) -> Array: return [run.key, run.attempt, run.current]) == [[LEVEL + ":current", 2, true], [LEVEL + ":first", 1, false]], "Newest first, and a start another run holds is no run of its own: " + str(runs.map(func(run: Dictionary) -> String: return run.key)))
	_check(runs[0].stages == [0, 1], "Its stages are in order whatever the scan's")
	for row: Dictionary in scanned: row.content_id = str(row.content_id).sha256_text()
	_deleted(scanned)
	for row: Dictionary in scanned: row.content_id = {"a0".sha256_text(): "a0", "a1".sha256_text(): "a1", "a2".sha256_text(): "a2", "c0".sha256_text(): "c0", "c1".sha256_text(): "c1"}[row.content_id]
	var hidden := SoloRuns.of(scanned, func(part: Dictionary) -> bool: return str(part.content_id) in ["a1", "c0", "c1"])
	_check(hidden.size() == 1 and hidden[0].stages == [0, 2] and hidden[0].playback_rows.size() == 3, "A removed stage is not listed but still leads to the ones after it, and a run with nothing left goes")

## Deleting a run hides what it holds, and no other run that shares its stages.
func _deleted(scanned: Array) -> void:
	var store := Visibility.new("user://replay-runs-%d.json" % Time.get_ticks_usec())
	var runs := SoloRuns.of(scanned, store.is_hidden, store.is_run_hidden)
	_check(store.hide_run(runs[1].playback_rows), "A run is deleted")
	var left := SoloRuns.of(scanned, store.is_hidden, store.is_run_hidden)
	_check(left.size() == 1 and left[0].key == runs[0].key and left[0].stages == runs[0].stages, "Only that run goes")
	_check(SoloRuns.of(scanned, store.is_hidden, Visibility.new(store.path).is_run_hidden).size() == 1, "and stays gone")
	# The run still being played is deleted, then gets one stage further.
	_check(store.hide_run(left[0].playback_rows), "The run being played is deleted")
	var further := scanned + [_row("current", 2, "c2".sha256_text(), 300, false)]
	var after := SoloRuns.of(further, store.is_hidden, store.is_run_hidden)
	_check(after.size() == 1 and after[0].stages == [2] and after[0].playback_rows.size() == 3, "Its deleted stages stay gone when it goes on: " + str(after.map(func(run: Dictionary) -> Array: return run.stages)))
	_check(store.hide_run(after[0].playback_rows) and SoloRuns.of(further, store.is_hidden, store.is_run_hidden).is_empty(), "and what was played since can be deleted too")

func _part(id: String, cached: bool = true) -> Dictionary:
	return {"id": id, "stage_index": int(id.get_slice("-", 1)), "cached": cached}

func _rooms() -> void:
	var ticks := {"p0-0": 300, "p0-1": 300, "p0-2": 300, "p1-1": 200, "p10-2": 100}
	var parts: Array = ticks.keys().map(_part)
	var runs := RoomRuns.of(LEVEL, parts, ticks, _this_year)
	_check(runs.map(func(run: Dictionary) -> int: return run.branch) == [10, 0], "The newest branch comes first, by number")
	_check(runs[0].rows.map(func(row: Dictionary) -> String: return row.id) == ["p0-0", "p1-1", "p10-2"] and runs[0].ticks == 600, "A stage a branch did not play comes from the branch before it: " + str(runs[0].rows))
	_check(runs[1].stages == [0, 1, 2], "A branch ends at its own last stage")
	_check(runs[0].at == _this_year and runs[1].at == 0, "Only the newest run has the room's date")
	var redone := RoomRuns.of(LEVEL, ["p0-0", "p1-1"].map(_part), ticks, 0)
	_check(redone.map(func(run: Dictionary) -> int: return run.branch) == [1], "A branch that plays whole inside a newer one is no run of its own")
	_check(RoomRuns.of(LEVEL, [], {}, 5).is_empty(), "A room with nothing saved has no runs")
	# 0.9.0 deleted p1-1, so the newer run plays the older one's. Deleting the older run
	# keeps that part, and must still take its card away.
	var borrowed := RoomRuns.of(LEVEL, ["p0-1", "p1-0", "p1-2"].map(_part), {}, 0)
	_check(borrowed.map(func(run: Dictionary) -> int: return run.branch) == [1] and borrowed[0].stages == [0, 1, 2], "A run with no part of its own has no card: " + str(borrowed.map(func(run: Dictionary) -> int: return run.branch)))

func _cards() -> void:
	var font: Font = ThemeDB.fallback_font
	var best := _of(range(STAGES), 300, {"at": _this_year, "best": true, "attempt": 2})
	var card: Control = RunCard.build(RunCard.sheet_words(best, false, font), RunCard.Look.SHEET, func() -> void: pass).panel
	_check(_text(card, "RunTitle") == "22 Dec" and _text(card, "RunCaption") == "All 6 stages" and _text(card, "RunTime") == "1:00.0" and _text(card, "RunBest") == PlayerCopy.RUN_BEST, "An older run's card has its date, stages, time and Best")
	card.free()
	card = RunCard.build(RunCard.sheet_words(best, true, font), RunCard.Look.OWN, func() -> void: pass).panel
	_check(_text(card, "RunTitle") == "This run", "The run just played is named so")
	card.free()
	# From before runs kept a date or a turn its length.
	var old := _of([0], 0, {"attempt": 3})
	var opened := [0]
	card = RunCard.build(RunCard.sheet_words(old, false, font), RunCard.Look.SHEET, func() -> void: opened[0] += 1).panel
	_check(_text(card, "RunTitle") == "Attempt 3" and _text(card, "RunCaption") == "Got to stage 1 of 6" and card.find_child("RunResult", true, false) == null, "An old run without a date or time still has its card")
	for target: String in ["RunTitle", "RowTapTarget"]: (card.find_child(target, true, false) as Button).pressed.emit()
	_check(opened[0] == 2, "The whole card opens the run")
	card.free()
	_check(RunCard.list_caption(best, "With Maya") == "With Maya · 22 Dec · All 6 stages", "A list's caption runs together what there is: " + RunCard.list_caption(best, "With Maya"))
	_check(RunCard.list_caption(ReplayRun.of_stages(LEVEL, []), "With Maya") == "With Maya", "and leaves out what there is not")

## Runs of a level from one day show their time too; others do not.
func _same_day() -> void:
	var runs := [_of([0, 1], 300, {"at": _this_year}), _of([0, 1], 300, {"at": _this_year + 60}), _of([0, 1], 300, {"at": _last_year})]
	ReplayRun.mark(runs)
	_check(ReplayRun.day(runs[0]).begins_with("22 Dec, ") and ReplayRun.day(runs[0]) != ReplayRun.day(runs[1]), "Two of one day are told apart: %s, %s" % [ReplayRun.day(runs[0]), ReplayRun.day(runs[1])])
	_check(not "," in ReplayRun.day(runs[2]), "A day of its own has the date alone")
	var two := ReplayRun.of_stages(Registry.FIRST_STEPS, [{"stage_index": 0}, {"stage_index": 1}])
	_check(ReplayRun.stages_text(two) == "Both stages", "A run of both of two stages: " + ReplayRun.stages_text(two))

func _text(card: Control, part: String) -> String:
	var found := card.find_child(part, true, false)
	return str(found.text) if found != null else ""

## The starts the worker finds are the checkpoints the level's own recordings left.
func _starts() -> void:
	var chain := Chain.read(Registry.RELAY)
	var pairs: Array = chain.pairs.map(func(pair: Dictionary) -> Dictionary:
		return {"a": pair.a, "b": pair.b, "passes": pair.turns.slice(1, pair.turns.size() - 1)} if pair.turns.size() > 2 else {"a": pair.a, "b": pair.b})
	var starts := ReplayStarts.new(Registry.RELAY, chain.definition, Registry.simulation_script(Registry.RELAY), pairs)
	_check(starts.ready(0) and not starts.ready(1), "The first stage needs no working out")
	_check(Canonical.same(starts.start(1).get("start", {}), chain.checkpoints[1]), "The second starts where the first one ended")
	_check(starts.ready(1), "and is ready from then on")
	var broken := pairs.duplicate(true)
	broken[0].b.final_state_hash = "0".repeat(64)
	starts = ReplayStarts.new(Registry.RELAY, chain.definition, Registry.simulation_script(Registry.RELAY), broken)
	_check(not str(starts.start(1).get("error", "")).is_empty() and starts.ready(1), "A turn that does not play as saved gives an error, not a wait")
	var own := pairs.duplicate(true)
	own[1]["start"] = chain.checkpoints[1]
	starts = ReplayStarts.new(Registry.RELAY, chain.definition, Registry.simulation_script(Registry.RELAY), own)
	_check(starts.ready(1) and starts.start(1).start == chain.checkpoints[1], "A stage that brings its own start waits for nothing")

## One big, two and three in a row, two by two, then three across; only past six does it scroll.
func _grid() -> void:
	_check(range(1, 9).map(ReplayStages.grid_columns) == [1, 2, 3, 2, 3, 3, 3, 3], "The stages pick the columns: " + str(range(1, 9).map(ReplayStages.grid_columns)))
	# The room the preview card leaves at 16:9, at 20:9 and at 4:3, and a tight one.
	for room: Vector2 in [Vector2(515, 280), Vector2(690, 280), Vector2(515, 520), Vector2(480, 264), Vector2(625, 250), Vector2(494, 250)]:
		var viewport := SubViewport.new()
		viewport.size = Vector2i(800, 600)
		root.add_child(viewport)
		var grid := ReplayStages.new(true)
		viewport.add_child(grid)
		grid.size = room
		for count: int in [1, 2, 3, 4, 5, 6, 8]:
			var key: String = LEVEL
			grid.show_stages(key, range(mini(count, STAGES)) if count <= STAGES else range(count))
			for _frame in 3: await process_frame
			var tiles: Array = grid.stages().map(func(stage: int) -> Rect2: return grid.tile(stage).get_rect())
			var columns := ReplayStages.grid_columns(count)
			var picture: Vector2 = grid.tile(0).get_node("Column/Picture").size
			var where := "%d stages in %s" % [count, room]
			_check(grid.size.y <= room.y, where + " takes no more than its room: " + str(grid.size))
			_check(picture.y <= picture.x * 9.0 / 16.0 + 1.0, where + " is no taller than 16:9: " + str(picture))
			var full: float = grid.size.x - (grid.get_v_scroll_bar().get_combined_minimum_size().x if count > 6 else 0.0)
			var span: float = tiles[columns - 1].end.x - tiles[0].position.x
			_check(tiles[0].position.x <= 2.0 and span >= full - 4.0, where + " fills the width: " + str(tiles))
			var names := grid.stages().map(func(stage: int) -> int: return (grid.tile(stage).get_node("Column/Name") as Label).get_line_count())
			_check(names.max() == 1, where + " names each on one line: " + str(names))
			_check(tiles.filter(func(tile: Rect2) -> bool: return is_equal_approx(tile.position.y, tiles[0].position.y)).size() == columns, where + " has its columns: " + str(tiles))
			var inside := tiles.all(func(tile: Rect2) -> bool: return Rect2(Vector2.ZERO, grid.size).grow(0.5).encloses(tile))
			var overlap := range(tiles.size()).any(func(one: int) -> bool: return range(one).any(func(other: int) -> bool: return tiles[one].intersects(tiles[other])))
			_check(not overlap, where + " has no tile over another: " + str(tiles))
			var bar := grid.get_v_scroll_bar()
			if count <= 6: _check(inside and bar.max_value <= bar.page, where + " shows them all without scrolling: " + str(tiles))
			elif room.y < 300.0: _check(bar.max_value > bar.page, where + " scrolls down to the rest")
		viewport.queue_free()

func _check(okay: bool, message: String) -> void:
	checks += 1
	if okay: return
	failures += 1
	push_error(message)
