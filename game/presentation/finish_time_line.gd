extends RefCounted
## The time on a finished card, in the duel result's large figure, with how it
## compares with the best earlier time: a faster run is a new best, by the margin
## the duel result words, and any other shows that best. A first finish shows the
## time alone, and so does a run with catch assistance.
## A friend room shows the pair's run the leaderboard ranks (services/board_status.gd
## room_run, compared by Runs.earlier_best), and only the time while offline. A
## duel's room has its time on the duel's own result page.
## A solo card shows a kept stage's or the whole chapter's time, compared with the
## best on this phone (services/solo_bests.gd). The lobby between turns shows the
## time of the stage being played (so_far), beside the last kept stage's where a
## card has both. A stage's time is named and small, never a figure on its own
## that could read as a running clock. No request is made.
const BoardStatus = preload("res://services/board_status.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const Connectivity = preload("res://services/connectivity.gd")
const Kit = preload("res://presentation/duels/duel_kit.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const DuelModel = preload("res://services/duel_model.gd")
const SoloBests = preload("res://services/solo_bests.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")
const Typed = preload("res://services/typed_values.gd")

## Null when the card has no time to show.
static func build(snapshot: Dictionary, chapter_key: String) -> Control:
	if snapshot.get("duel") == true: return null
	var mine: Variant = snapshot.get("host_id") if snapshot.get("player_slot") == "p0" else snapshot.get("guest_id")
	if not mine is String: return null
	var owner := str(mine)
	var run := BoardStatus.room_run(owner, snapshot, chapter_key)
	if run.is_empty(): return null
	var earlier := 0 if bool(run.assisted) or not Connectivity.shared().online() else Runs.earlier_best(owner, run)
	return _line(int(run.ticks), earlier)

## The lobby's line between turns: the turns kept so far in the stage being
## played. A friend room on a stage nobody has played yet shows the stage just
## closed (solo's stage card has that already). Null in a duel and with nothing
## played.
static func so_far(journey: RefCounted, online: bool) -> Control:
	if online and (not journey.has_method("snapshot") or journey.snapshot().get("duel") == true): return null
	var turns: Array = journey.memory_chain()
	var prior: Dictionary = journey.prior_recording()
	if prior.is_empty():
		var closed := Runs.stage_time(journey.full_checkpoint()) if online else {}
		return null if closed.is_empty() else _stage_line(int(closed.ticks), 0)
	turns.append(prior)
	var time := Runs.turns_time(turns)
	if time.is_empty(): return null
	var line := Kit.text(PlayerCopy.STAGE_SO_FAR % Runs.time_text(int(time.ticks)), 22, UiTokens.CREAM, true)
	line.name = "StageTime"
	return line

## A solo card's line: the newest stage a solo journal kept, or (`whole`) the finished chapter.
## Null when there is no time to show.
static func solo(journey: RefCounted, chapter_key: String, hard: bool, whole: bool) -> Control:
	var time := keep_solo(journey, chapter_key, hard, whole)
	if time.is_empty(): return null
	return _line(int(time.ticks), int(time.earlier)) if whole else _stage_line(int(time.ticks), int(time.earlier))

## Adds the so_far line to a card, beside the last stage's time when the card has one.
static func add_so_far(box: Container, line: Control) -> void:
	var kept := box.get_node_or_null("FinishTime") as Control
	if kept == null:
		box.add_child(line)
		return
	var row := HBoxContainer.new()
	row.name = "StageTimes"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kept.add_sibling(row)
	box.remove_child(kept)
	row.add_child(kept)
	line.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(line)

## Counts that time toward this phone's solo best, and returns {ticks, earlier} or {}.
## Counted when the turn is saved too, since not every kept stage draws a card.
static func keep_solo(journey: RefCounted, chapter_key: String, hard: bool, whole: bool) -> Dictionary:
	var board := Runs.board_key(chapter_key)
	var checkpoint: Dictionary = journey.checkpoint()
	if board.is_empty() or not Typed.whole_number(checkpoint.get("stage_index")): return {}
	var hashes: Array = []
	var time := Runs.run_time(chapter_key, checkpoint, hashes) if whole else Runs.stage_time(checkpoint, hashes)
	if time.is_empty(): return {}
	var key := SoloBests.slot(board, -1 if whole else int(checkpoint.stage_index) - 1, hard)
	var earlier := 0 if bool(time.assisted) else SoloBests.note(key, "\n".join(hashes).sha256_text(), int(time.ticks))
	return {"ticks": int(time.ticks), "earlier": earlier}

static func _line(ticks: int, earlier: int) -> Control:
	var line := HBoxContainer.new()
	line.name = "FinishTime"
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 14)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var time := Kit.text(Runs.time_text(ticks), 40, UiTokens.CREAM, true)
	time.name = "FinishTimeValue"
	line.add_child(time)
	if earlier > 0: line.add_child(_compare(ticks, earlier, 24, 18))
	return line

static func _compare(ticks: int, earlier: int, size: int, small: int) -> Control:
	var compare := VBoxContainer.new()
	compare.name = "FinishTimeBest"
	compare.add_theme_constant_override("separation", 0)
	compare.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	compare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ticks < earlier:
		compare.add_child(Kit.text(PlayerCopy.FINISH_NEW_BEST, size, UiTokens.CREAM, true))
		compare.add_child(Kit.text(PlayerCopy.DUEL_FASTER % DuelModel.margin_text(earlier - ticks), small))
	else:
		compare.add_child(Kit.text("%s %s" % [PlayerCopy.LEADERBOARD_YOUR_BEST, Runs.time_text(earlier)], size))
	return compare

## A kept stage's time, named, with how it compares under it.
static func _stage_line(ticks: int, earlier: int) -> Control:
	var line := VBoxContainer.new()
	line.name = "FinishTime"
	line.add_theme_constant_override("separation", 0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var time := Kit.text(PlayerCopy.STAGE_LAST % Runs.time_text(ticks), 22, UiTokens.CREAM, true)
	time.name = "FinishTimeValue"
	line.add_child(time)
	if earlier > 0: line.add_child(_compare(ticks, earlier, 18, 16))
	for label: Node in line.find_children("*", "Label", true, false): (label as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return line
