extends RefCounted
## The pair's time on a finished friend room's card: the run the leaderboard
## ranks (services/board_status.gd room_run, written by Runs.time_text) in the
## duel result's large figure, with how it compares with the best earlier time
## (Runs.earlier_best): a faster run is a new best, by the margin the duel
## result words, and any other shows that best. A first clear shows the time
## alone, and so do a run catch assistance keeps off the board and a phone that
## is offline. A duel's
## room has its time on the duel's own result page. No request is made.
const BoardStatus = preload("res://services/board_status.gd")
const Runs = preload("res://services/leaderboard_runs.gd")
const Connectivity = preload("res://services/connectivity.gd")
const Kit = preload("res://presentation/duels/duel_kit.gd")
const UiTokens = preload("res://presentation/ui_tokens.gd")
const DuelModel = preload("res://services/duel_model.gd")
const PlayerCopy = preload("res://presentation/player_copy.gd")

## Null when the card has no time to show.
static func build(snapshot: Dictionary, chapter_key: String) -> Control:
	if snapshot.get("duel") == true: return null
	var mine: Variant = snapshot.get("host_id") if snapshot.get("player_slot") == "p0" else snapshot.get("guest_id")
	if not mine is String: return null
	var owner := str(mine)
	var run := BoardStatus.room_run(owner, snapshot, chapter_key)
	if run.is_empty(): return null
	var line := HBoxContainer.new()
	line.name = "FinishTime"
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 14)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var time := Kit.text(Runs.time_text(int(run.ticks)), 40, UiTokens.CREAM, true)
	time.name = "FinishTimeValue"
	line.add_child(time)
	var earlier := 0 if bool(run.assisted) or not Connectivity.shared().online() else Runs.earlier_best(owner, run)
	if earlier <= 0: return line
	var compare := VBoxContainer.new()
	compare.name = "FinishTimeBest"
	compare.add_theme_constant_override("separation", 0)
	compare.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	compare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if int(run.ticks) < earlier:
		compare.add_child(Kit.text(PlayerCopy.FINISH_NEW_BEST, 24, UiTokens.CREAM, true))
		compare.add_child(Kit.text(PlayerCopy.DUEL_FASTER % DuelModel.margin_text(earlier - int(run.ticks)), 18))
	else:
		compare.add_child(Kit.text("%s %s" % [PlayerCopy.LEADERBOARD_YOUR_BEST, Runs.time_text(earlier)], 24))
	line.add_child(compare)
	return line
